extends CharacterBody3D
## Server-simulated pilotable paper plane carrying a single grenade.

const MODEL_SCALE := 2.2
const COLLISION_RADIUS := 0.32
const MAX_PITCH := 1.45
const TRAIL_INTERVAL := 0.055

var owner_id := 0
var remaining := 20.0
var simulation_enabled := false
var pilot_camera: Camera3D
var aim_yaw := 0.0
var aim_pitch := 0.0
var impact_actor_id := 0
var _model: Node3D
var _beacon: OmniLight3D
var _clock := 0.0
var _trail_clock := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = COLLISION_RADIUS
	shape.shape = sphere
	add_child(shape)
	_build_model()
	pilot_camera = Camera3D.new()
	pilot_camera.position = Vector3(0, 0.32, 0.54)
	pilot_camera.near = 0.025
	pilot_camera.fov = 84.0
	add_child(pilot_camera)
	if owner_id == multiplayer.get_unique_id():
		pilot_camera.make_current()


func _build_model() -> void:
	_model = Node3D.new()
	_model.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model)
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color("f8f2e3")
	paper.roughness = 0.82
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color("173c43")
	ink.roughness = 0.75
	var beacon_ink := StandardMaterial3D.new()
	beacon_ink.albedo_color = Color("ffb14a")
	beacon_ink.emission_enabled = true
	beacon_ink.emission = Color("ff8a3c")
	beacon_ink.emission_energy_multiplier = 2.2
	beacon_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for piece: Dictionary in [
		{"size": Vector3(0.055, 0.025, 0.38), "at": Vector3(0, 0, -0.08), "material": paper},
		{"size": Vector3(0.38, 0.014, 0.20), "at": Vector3(0, 0.015, 0.02), "material": paper},
		{"size": Vector3(0.16, 0.012, 0.11), "at": Vector3(0, 0.03, 0.12), "material": ink},
		{"size": Vector3(0.10, 0.055, 0.08), "at": Vector3(0, -0.045, -0.30), "material": ink},
		{"size": Vector3(0.20, 0.018, 0.09), "at": Vector3(0, 0.05, 0.17), "material": beacon_ink}
	]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = piece.size
		mesh.mesh = box
		mesh.position = piece.at
		mesh.material_override = piece.material
		_model.add_child(mesh)
	_beacon = OmniLight3D.new()
	_beacon.light_color = Color("ff9147")
	_beacon.light_energy = 1.4
	_beacon.omni_range = 5.0
	_beacon.shadow_enabled = false
	_beacon.position = Vector3(0, 0.12, 0.28)
	add_child(_beacon)


func _process(delta: float) -> void:
	_clock += delta
	if _model:
		_model.rotation.z = sin(_clock * 2.4) * 0.10
		_model.position.y = sin(_clock * 3.1) * 0.015
	if _beacon:
		_beacon.light_energy = 1.1 + 0.5 * absf(sin(_clock * 5.0))
	if DisplayServer.get_name() == "headless" or not visible or not is_inside_tree():
		return
	_trail_clock -= delta
	if _trail_clock <= 0.0:
		_trail_clock = TRAIL_INTERVAL
		var effects := get_tree().get_first_node_in_group("rumble_effects")
		if effects and effects.has_method("plane_trail"):
			effects.plane_trail(global_position + global_basis.z * 0.3)


func set_pilot_aim(yaw: float, pitch: float) -> void:
	aim_yaw = fposmod(yaw, TAU)
	aim_pitch = clampf(pitch, -MAX_PITCH, MAX_PITCH)
	rotation.y = aim_yaw
	_model.rotation.x = aim_pitch
	pilot_camera.rotation.x = aim_pitch


func simulate(delta: float, move: Vector2, yaw: float, pitch: float) -> bool:
	if not simulation_enabled:
		return false
	set_pilot_aim(yaw - move.x * delta * 0.8, pitch + move.y * delta * 0.5)
	var direction := (Basis(Vector3.UP, aim_yaw) * Basis(Vector3.RIGHT, aim_pitch) * Vector3.FORWARD).normalized()
	velocity = direction * 13.0
	var collision := move_and_collide(velocity * delta)
	if collision:
		var collider := collision.get_collider()
		if is_instance_valid(collider):
			impact_actor_id = int(collider.get_meta("actor_id", 0))
	remaining = maxf(0.0, remaining - delta)
	return collision != null or remaining <= 0.0


func apply_network_state(state: Dictionary) -> void:
	global_transform = state.get("transform", global_transform)
	remaining = float(state.get("remaining", remaining))
	set_pilot_aim(float(state.get("yaw", aim_yaw)), float(state.get("pitch", aim_pitch)))
