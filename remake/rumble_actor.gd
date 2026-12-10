class_name RumbleActor
extends Node3D
## Main owns input, snapshots, damage, and respawning; this node drives physics motors.

const WeaponCatalog = preload("res://remake/weapon_catalog.gd")
const Personnel = preload("res://remake/personnel.gd")
const ActiveRagdoll = preload("res://remake/active_ragdoll.gd")
const BurnVisualScript = preload("res://remake/burn_visual.gd")
const WALK_SPEED := 4.8
var swimming := false
var play_surface := ""
const RUN_SPEED := ActiveRagdoll.RUN_SPEED
const SLIDE_SPEED := RUN_SPEED * 1.05
const SLIDE_DISTANCE := 4.0
var slide_direction := Vector3.ZERO
var _slide_start := Vector3.ZERO
var _slide_time := 0.0
var _ctrl_held := false
var _slide_consumed := false
const VIEW_INPUT_LIMIT := 12
const VIEW_STALE_SECONDS := 0.25
const MAX_VIEW_LEAD := 0.95
const PUNCH_DURATION := 0.24
const PUNCH_EXTENSION_TIME := 0.10
const PUNCH_ARM_LENGTH := 0.52
const PUNCH_ARM_RADIUS := 0.09
const PALM_DEPTH := 0.14
const CUFF_LENGTH := 0.045

var actor_id: int = 0
var nickname: String = ""
var personnel := Personnel.clean(null)
var _uniform: StandardMaterial3D
var _sleeve_cloth: StandardMaterial3D
var _cuff_cloth: StandardMaterial3D
var _trouser_cloth: StandardMaterial3D
var _shoe_cloth: StandardMaterial3D
var _tie_cloth: StandardMaterial3D
var _jacket_cloth: StandardMaterial3D
var _torso: MeshInstance3D
var _shirt_front: MeshInstance3D
var _haircuts: Array[Node3D] = []
var _skin := StandardMaterial3D.new()
var _unit_block := BoxMesh.new()
var _ties: Array[MeshInstance3D] = []
var _lapels: Array[MeshInstance3D] = []
var _shirt_details: Array[MeshInstance3D] = []
var _world_sleeves: Array[MeshInstance3D] = []
var _trousers: Array[MeshInstance3D] = []
var _shoes: Array[MeshInstance3D] = []
var _soles: Array[MeshInstance3D] = []
var is_bot: bool = false
var is_local: bool = false
var damage_credit: Dictionary[int, float] = {}
var health: float = 100.0:
	set(value):
		if value > health:
			damage_credit.clear()
		health = value
var poisoned := false
var poison_doses: Array[float] = []
var score: int = 0
var kills: int = 0
var assists: int = 0
var deaths: int = 0
const COFFEE_SPEED := 1.2
var coffee_until := 0.0
var weapon_kind: String = ""
var remaining_parts: PackedStringArray = PackedStringArray()
var ammo: int:
	get:
		return remaining_parts.size()
var protected_until: float = 0.0
var dead_until: float = 0.0
## Hot Seat: until this time the employee sits pinned in a conjured chair.
var seated_until: float = 0.0
var aim_yaw: float = 0.0
var aim_pitch: float = 0.0
var camera: Camera3D
var motor_enabled: bool = true
var piloting := false
var at_workstation := false
const PEEK_RISE := 0.34
const DESK_LEAN := 0.40
var seated_pose: Array[Transform3D] = []
var _seat_yaw := 0.0
var desk_straw_held := false
var last_input_tick := 0
var simulation_enabled: bool = true:
	set(value):
		if _simulation_explicit and simulation_enabled == value:
			return
		simulation_enabled = value
		_simulation_explicit = true
		if is_instance_valid(_rig):
			_rig.set_authoritative(value and not piloting)
var velocity: Vector3:
	get:
		return _rig.bodies[0].linear_velocity if is_instance_valid(_rig) else Vector3.ZERO
	set(value):
		if is_instance_valid(_rig) and not _rig.bodies.is_empty():
			_rig.bodies[0].linear_velocity = value
var _simulation_explicit := false
var _rig: ActiveRagdoll
var _motor_input: Dictionary = {}
var _camera_position := Vector3.ZERO
var _eye_shape := SphereShape3D.new()
var _eye_history := false
var _eye_snap := false
var _normal_cull_mask := 0
var _view_lead := Vector3.ZERO
var _view_inputs: Array = []
var _view_age := INF
var _view_origin := Vector3.ZERO
var _view_position := Vector3.ZERO
var _view_velocity := Vector3.ZERO
var _view_error := Vector3.ZERO
var _view_grounded := false
var _view_jumping := false
var _view_buffer := 0.0
var _view_coyote := 0.0
var _view_staggered := false
var _view_jump_held := false
var _movement_shape := CapsuleShape3D.new()

var _avatar: Node3D
var _head: Node3D
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _view: Node3D
var _view_arms: Array[Dictionary] = []
var _arm_point_shape := SphereShape3D.new()
var _throw_arm := Node3D.new()
var _world_throw_pivots: Array[Node3D] = []
var _rifle_bounds: AABB
var _rifle_shape := BoxShape3D.new()
var _rifle_rest_basis := Basis.IDENTITY
var _rifle_safe_pose: Transform3D
var _rifle_pose_valid := false
var _world_carry: Node3D
var _view_carry: Node3D
var _rifle_art: Node3D
var _rifle_active := false
var _burn_visual: Node3D
var _nameplate: Label3D
var _seat_art: Node3D
var _protection_ring: MeshInstance3D
var _component_roots: Array[Dictionary] = []
var _charge_material: StandardMaterial3D
var _highlighted_component: String = ""
var _action: String = ""
var _action_left: float = 0.0
var _action_duration: float = 0.38
var _charge_elapsed: float = 0.0
var _charge_pose: float = 0.0
var blocking := false
var guard_amount := 0.0
var guard_stamina := 1.0
var guard_exhausted := false
var _impact: float = 0.0
var _camera_gait_speed := 0.0
var _launcher_kick := 0.0
var _jump_held: bool = false
var _last_jump_tick := -1
var _settings_clock: float = 0.0
var _base_fov: float = 78.0
var _reduced_motion: bool = false


func kick_launcher_view() -> void:
	_launcher_kick = deg_to_rad(3.5)


func _ready() -> void:
	if not _simulation_explicit:
		simulation_enabled = multiplayer.is_server()
	rotation.y = aim_yaw
	_build_avatar()
	_rig = ActiveRagdoll.new()
	add_child(_rig)
	_rig.build(self, simulation_enabled)
	_movement_shape.radius = 0.34
	_movement_shape.height = 1.6
	_bind_physical_art()
	_camera_position = global_position + Vector3.UP * 1.53
	camera = Camera3D.new()
	camera.top_level = true
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.position.y = 1.53
	camera.near = 0.035
	camera.fov = _base_fov
	add_child(camera)
	camera.global_position = _camera_position
	_normal_cull_mask = camera.cull_mask
	if is_local:
		camera.make_current()
	_view = Node3D.new()
	camera.add_child(_view)
	_view.add_child(_throw_arm)
	_cuff_cloth = _material(_uniform.albedo_color.lightened(0.2))
	var skin := _skin
	_arm_point_shape.radius = 0.108
	for side: float in [-1.0, 1.0]:
		var wrist := Vector3(side*0.23, -0.305, -0.61)
		var elbow := Vector3(side*0.39, -0.52, -0.16)
		var axis := (wrist-elbow).normalized()
		var hand_root := Node3D.new()
		_view.add_child(hand_root)
		_block(hand_root, Vector3.ZERO, Vector3(0.102,0.082,PALM_DEPTH), skin)
		_block(hand_root, Vector3(-side*0.040,0.017,-0.026), Vector3(0.051,0.046,0.077), skin)
		var cuff := _block(hand_root, Vector3.BACK * (PALM_DEPTH + CUFF_LENGTH) * 0.5,
			Vector3(0.121, 0.121, CUFF_LENGTH), _cuff_cloth)
		_view_arms.append({
			"target": _throw_arm if side > 0.0 else _view,
			"shoulder": Vector3(side * 0.27, -0.39, -0.07), "elbow": elbow, "palm": wrist + axis * 0.066,
			"upper": _sleeve(0.09, 0.084, _sleeve_cloth), "lower": _sleeve(0.084, 0.057, _sleeve_cloth),
			"cuff": cuff, "hand": hand_root
		})
	_view_carry = Node3D.new()
	_view_carry.position = Vector3(0.24, -0.18, -0.84)
	_throw_arm.add_child(_view_carry)
	set_weapon(weapon_kind, remaining_parts)
	rotation.y = aim_yaw
	camera.rotation.x = aim_pitch
	_update_settings()
	if is_bot:
		personnel[0] = posmod(actor_id, 4)
		personnel[2] = posmod(actor_id, Personnel.SHIRTS.size())
		personnel[4] = posmod(actor_id, Personnel.JACKETS.size())
	_apply_personnel()
	_update_visibility()


func simulate(delta: float, input: Dictionary) -> void:
	if delta <= 0.0 or not is_inside_tree():
		return
	aim_yaw = float(input.get("yaw", aim_yaw))
	blocking = wants_block(input)
	guard_amount = move_toward(guard_amount, 1.0 if blocking else 0.0, delta * 9.0)
	aim_pitch = clampf(float(input.get("pitch", aim_pitch)), -1.45, 1.45)
	rotation.y = aim_yaw
	if is_instance_valid(camera):
		camera.rotation = Vector3(aim_pitch, aim_yaw, 0.0)
	if simulation_enabled:
		_motor_input = input.duplicate()
	elif is_local:
		_view_age += delta
		var jump := bool(input.get("jump", false))
		var jump_started := jump and not _view_jump_held
		if input.has("jump_tick"):
			jump_started = int(input.jump_tick) == int(input.get("input_tick", -1))
		jump_started = jump_started and grapple_target == 0 and not bool(input.get("plane_control", false))
		_view_jump_held = jump
		if not _can_predict_view() or not input.has("input_tick"):
			_view_inputs.clear()
			return
		var wish := _wish_velocity(input)
		_view_inputs.append([int(input.input_tick), wish, delta, jump_started, aim_yaw, aim_pitch])
		if _view_inputs.size() > VIEW_INPUT_LIMIT:
			_view_inputs.pop_front()
		_advance_view(wish, delta, jump_started, aim_yaw, aim_pitch)


func _can_predict_view() -> bool:
	return _view_age <= VIEW_STALE_SECONDS and not _view_staggered and not piloting and not riding \
		and motor_enabled and health > 0.0 and grapple_holder == 0 and seated_until <= Time.get_ticks_msec() * 0.001


func _advance_view(wish: Vector3, delta: float, jump_started: bool, yaw: float, pitch: float) -> void:
	var excluded := _rig.movement_exclusions()
	if not _view_grounded and _view_velocity.y <= 0.0:
		var floor_y := _rig.support_floor(_view_position, wish, excluded)
		_view_grounded = _view_position.y - floor_y < (0.92 if _view_jumping else 1.12)
	_view_buffer = ActiveRagdoll.JUMP_BUFFER if jump_started else maxf(0.0, _view_buffer - delta)
	_view_coyote = ActiveRagdoll.COYOTE_TIME if _view_grounded else maxf(0.0, _view_coyote - delta)
	if _view_grounded:
		_view_jumping = false
	if _view_buffer > 0.0 and _view_coyote > 0.0:
		_view_velocity.y = maxf(0.0, _view_velocity.y) + _jump_speed()
		_view_buffer = 0.0
		_view_coyote = 0.0
		_view_jumping = true
		_view_grounded = false
	var horizontal := Vector3(_view_velocity.x, 0, _view_velocity.z)
	if _view_grounded:
		_view_velocity = ActiveRagdoll.ground_velocity(horizontal, wish, delta)
	else:
		var gravity := 9.8 + (ActiveRagdoll.jump_gravity(_view_velocity.y) if _view_jumping else 0.0)
		_view_velocity = ActiveRagdoll.accelerate(horizontal, wish, ActiveRagdoll.AIR_ACCEL, delta) + Vector3.UP * (_view_velocity.y - gravity * delta)
	var destination := _view_origin + (_view_position + _view_velocity * delta - _view_origin).limit_length(MAX_VIEW_LEAD)
	var motion := destination - _view_position
	if not motion.is_zero_approx():
		var slide := _rig.slide_motion(_view_position, motion, excluded, yaw, pitch)
		_view_position += slide
		if not slide.is_equal_approx(motion):
			_view_velocity = slide / delta


func _reconcile_view(movement: Dictionary, snap: bool) -> void:
	if movement.is_empty():
		return
	var previous := _view_position + _view_error
	var was_predicting := _can_predict_view()
	var applied_tick := int(movement.input_tick)
	while not _view_inputs.is_empty() and int(_view_inputs.front()[0]) <= applied_tick:
		_view_inputs.pop_front()
	_view_age = 0.0
	_view_grounded = bool(movement.grounded)
	_view_jumping = movement.get("jumping", false)
	_view_buffer = movement.get("jump_buffer", 0.0)
	_view_coyote = movement.get("coyote", 0.0)
	_view_staggered = bool(movement.staggered)
	_view_origin = _rig.targets[0][0].origin
	_view_position = _view_origin
	_view_velocity = _rig.targets[0][1]
	# Reapply only the inputs that haven't reached this server pose. This
	# changes the eye position; the replica rig stays on the server timeline.
	if _can_predict_view():
		for command: Array in _view_inputs:
			_advance_view(command[1], command[2], command[3], command[4], command[5])
	_view_error = Vector3.ZERO
	if was_predicting and not snap:
		_view_error = (previous - _view_position).limit_length(0.25)


var grapple_target := 0
var riding := false
var grapple_holder := 0
var punch_left := 0.0
var punch_queued := false
var escape_time := 0.0


func grapple_eye() -> Vector3:
	return _rig.bodies[2].global_position + Vector3.UP * 0.05


func interaction_eye() -> Vector3:
	# Only the local player's camera follows the rig between teleports.
	return camera.global_position if is_local else grapple_eye()


func drive_grapple(target: RumbleActor, punching: bool = false) -> void:
	var chest: RigidBody3D = target._rig.bodies[1]
	var hand: RigidBody3D = _rig.bodies[6 if punching else 4]
	var offset := chest.global_position - hand.global_position
	if punching:
		hand.apply_central_impulse(offset.normalized() * 7.0)
	else:
		var force := (offset * 230.0 + (chest.linear_velocity - hand.linear_velocity) * 18.0).limit_length(250.0)
		hand.apply_central_force(force)
		chest.apply_central_force(-force)


func _wish_velocity(input: Dictionary) -> Vector3:
	if grapple_holder != 0:
		return Vector3.ZERO
	var move: Vector2 = input.get("move", Vector2.ZERO)
	move = move.limit_length()
	var wish := Basis(Vector3.UP, aim_yaw) * Vector3(move.x, 0, move.y)
	var boost := coffee_speed()
	if swimming:
		return wish * 1.45 * boost
	if riding:
		return wish * 12.0
	if play_surface == "slide":
		return Vector3(wish.x*2,0,7+wish.z)
	if _rig.knee_slide:
		return slide_direction * SLIDE_SPEED * boost
	if _rig.low:
		return wish * WALK_SPEED * 0.5 * boost
	wish *= (RUN_SPEED if bool(input.get("sprint", false)) else WALK_SPEED) * boost
	return wish * 0.45 if grapple_target != 0 else wish


func coffee_remaining() -> float:
	return maxf(0.0, coffee_until - Time.get_ticks_msec() * 0.001)


func coffee_speed() -> float:
	return COFFEE_SPEED if coffee_remaining() > 0.0 else 1.0


func _jump_speed() -> float:
	if play_surface == "bounce":
		return ActiveRagdoll.JUMP_SPEED*1.75
	return ActiveRagdoll.SWIM_JUMP_SPEED if swimming else ActiveRagdoll.JUMP_SPEED


func _update_stance(delta: float, enabled: bool) -> void:
	var held := bool(_motor_input.get("slide", false))
	var pressed := held and not _ctrl_held
	_ctrl_held = held
	if not held:
		_slide_consumed = false
	if not enabled:
		_rig.low = false
		_rig.knee_slide = false
		return
	var forward := Basis(Vector3.UP, aim_yaw) * Vector3.FORWARD
	var move: Vector2 = _motor_input.get("move", Vector2.ZERO)
	if pressed and not _rig.low and _rig.grounded and _motor_input.get("sprint", false) and move.y < 0.0 and velocity.dot(forward) > WALK_SPEED:
		_rig.knee_slide = true
		slide_direction = forward
		_slide_start = _rig.bodies[0].global_position
		_slide_time = 0.0
	if _rig.knee_slide:
		_slide_time += delta
		var distance := (_rig.bodies[0].global_position - _slide_start).dot(slide_direction)
		if distance >= SLIDE_DISTANCE or _slide_time > SLIDE_DISTANCE / SLIDE_SPEED + 0.12 or not _rig.grounded:
			_rig.knee_slide = false
			_slide_consumed = held
	var wants_low := _rig.knee_slide or (held and not _slide_consumed and _rig.grounded)
	_rig.low = wants_low or (_rig.low and not _rig.can_stand())


func _physics_process(delta: float) -> void:
	if at_workstation:
		return
	if simulation_enabled:
		var jump := bool(_motor_input.get("jump", false))
		var now := Time.get_ticks_msec() * 0.001
		var can_jump := grapple_holder == 0 and grapple_target == 0 and not riding \
			and seated_until <= now and not bool(_motor_input.get("plane_control", false))
		var motors := not piloting and motor_enabled and health > 0.0 and dead_until <= now
		_update_stance(delta, motors and can_jump)
		var wish := _wish_velocity(_motor_input)
		var jump_edge := jump and not _jump_held
		if _motor_input.has("jump_tick"):
			var edge := int(_motor_input.jump_tick)
			jump_edge = edge > _last_jump_tick
			_last_jump_tick = maxi(edge, _last_jump_tick)
		_rig.step(delta, wish, aim_yaw, jump_edge, motors, riding, aim_pitch, can_jump and not _rig.low, _jump_speed())
		last_input_tick = int(_motor_input.get("input_tick", last_input_tick))
		_jump_held = jump
	else:
		# Replica floor queries serve UI/bots only; no client forces or integration.
		_rig.step(delta, Vector3.ZERO, aim_yaw, false, false)
	_sync_root()


func _sync_root() -> void:
	global_position = _rig.bodies[0].global_position - Vector3.UP * ActiveRagdoll.PELVIS_HEIGHT
	rotation.y = aim_yaw


func collision_rids() -> Array[RID]:
	return _rig.collision_rids() if is_instance_valid(_rig) else []


func is_on_floor() -> bool:
	return is_instance_valid(_rig) and _rig.grounded


func test_motion(motion: Vector3) -> bool:
	if not is_inside_tree() or not motion.is_finite():
		return false
	return _movement_fraction(global_position + Vector3.UP * 0.86, motion) < 1.0


func _movement_fraction(origin: Vector3, motion: Vector3) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _movement_shape
	query.transform = Transform3D(Basis.IDENTITY, origin)
	query.motion = motion
	query.collision_mask = 1 | 2 | 4 | 8
	query.exclude = _rig.movement_exclusions()
	return get_world_3d().direct_space_state.cast_motion(query)[0]


func apply_impulse(impulse: Vector3, at: Vector3 = Vector3.INF, can_stagger := true) -> void:
	if simulation_enabled and is_instance_valid(_rig) and impulse.is_finite():
		_rig.impulse(impulse, at, can_stagger)


func capture_physics() -> Array:
	return _rig.capture() if is_instance_valid(_rig) else []


func apply_physics(states: Array, snap: bool = false, sample_time := 0.0, movement: Dictionary = {}) -> void:
	if not simulation_enabled and is_instance_valid(_rig):
		_rig.low = movement.get("low", false)
		slide_direction = movement.get("slide_direction", Vector3.ZERO)
		_rig.knee_slide = not slide_direction.is_zero_approx()
		_rig.receive(states, snap, sample_time)
		if snap:
			_sync_root()
			_rifle_pose_valid = false
			_view_lead = Vector3.ZERO
			_view_inputs.clear()
			_view_age = INF
			_eye_history = false
			_camera_position = _guard_eye(_rig.bodies[2].global_position + Vector3.UP * 0.05)
			camera.global_position = _camera_position
		if is_local and not _rig.targets.is_empty():
			_reconcile_view(movement, snap)


func set_piloting(value: bool) -> void:
	if piloting == value:
		return
	piloting = value
	_rig.set_authoritative(simulation_enabled and not value)
	for body in _rig.bodies:
		body.collision_layer = 0 if value else 2
		body.collision_mask = 0 if value else 1 | 2 | 4 | 8 | 16


func get_aim_direction() -> Vector3:
	return (Basis(Vector3.UP, aim_yaw) * Basis(Vector3.RIGHT, aim_pitch) * Vector3.FORWARD).normalized()


func shot_direction() -> Vector3:
	var cone := deg_to_rad(0.2 if _rig.low and not _rig.knee_slide else 0.8)
	var offset := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * tan(cone)
	var aim := Basis(Vector3.UP, aim_yaw) * Basis(Vector3.RIGHT, aim_pitch)
	return (aim * Vector3(offset.x, offset.y, -1.0)).normalized()


## Visual muzzle position for tracers and flashes, near the carried rifle.
func muzzle_point() -> Vector3:
	var direction := get_aim_direction()
	var right := direction.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	return interaction_eye() + right * 0.2 + Vector3.DOWN * 0.12 + direction * 0.55


func punch_arm_pose() -> Transform3D:
	var direction := get_aim_direction()
	var shoulder := _rig.bodies[5].to_global(Vector3.UP * 0.12)
	return Transform3D(Basis(Quaternion(Vector3.DOWN, direction)), shoulder)


func set_pose(pos: Vector3, yaw: float, pitch: float) -> void:
	punch_left = 0.0
	punch_queued = false
	global_position = pos
	aim_yaw = yaw
	aim_pitch = clampf(pitch, -1.45, 1.45)
	rotation.y = aim_yaw
	if is_instance_valid(_rig):
		_ctrl_held = false
		_slide_consumed = false
		_rig.low = false
		_rig.knee_slide = false
		_rig.teleport(pos, yaw)
	_camera_position = pos + Vector3.UP * 1.53
	_rifle_pose_valid = false
	_view_lead = Vector3.ZERO
	_view_inputs.clear()
	_view_age = INF
	_eye_history = false
	_eye_snap = true
	if is_instance_valid(camera):
		camera.rotation = Vector3(aim_pitch, aim_yaw, 0.0)
		camera.global_position = _camera_position
	reset_physics_interpolation()


## Freeze the authority's rig in the existing chair; replicas receive this limb pose.
func sit_at_workstation(chair: Vector3, yaw := 0.0) -> void:
	_seat_yaw = yaw
	var facing := Basis(Vector3.UP, yaw)
	reset_at(chair - Vector3.UP * 0.23)
	set_pose(position, yaw, -0.12)
	at_workstation = true
	_rig.set_authoritative(false)
	# A frozen ragdoll must not push the movable chair out from under itself.
	for body: RigidBody3D in _rig.bodies:
		body.collision_layer = 0
		body.collision_mask = 0
	for i in [7, 9]:
		var thigh: RigidBody3D = _rig.bodies[i]
		thigh.global_basis = facing * Basis(Vector3.RIGHT, PI / 2)
		thigh.global_position += facing * Vector3(0, 0.20, -0.17)
		_rig.bodies[i + 1].global_position += facing * Vector3(0, 0.24, -0.34)
	seated_pose.clear()
	for body: RigidBody3D in _rig.bodies:
		seated_pose.append(body.global_transform)


func desk_posture(rise: float, yaw: float, pitch: float, straw_held := false, lean := 0.0) -> void:
	desk_straw_held = straw_held
	var facing := Basis(Vector3.UP, _seat_yaw)
	# These frozen limb transforms already travel in the normal ragdoll snapshots.
	for i in _rig.bodies.size():
		var pose := seated_pose[i]
		if i < 7:
			pose.origin.y += rise
			if i != 0:
				pose.origin += facing.z * lean * (1.0 if i == 2 else 0.7)
		else:
			var standing := seated_pose[0].origin + facing * (_rig.rest[i] - _rig.rest[0]) + Vector3.UP * 0.23
			pose = pose.interpolate_with(Transform3D(facing, standing), rise / PEEK_RISE)
		if i == 2:
			pose.basis = Basis.from_euler(Vector3(pitch, yaw, 0), EULER_ORDER_YXZ)
		elif i == 1:
			var turn := clampf(angle_difference(_seat_yaw, yaw) * 0.3, -0.48, 0.48)
			pose.basis = Basis(Vector3.UP, turn) * pose.basis
		_rig.bodies[i].global_transform = pose
	if straw_held:
		var straw := desk_straw_pose()
		var grip := straw * Vector3(0.052, -0.025, -0.12)
		var shoulder := _rig.bodies[5].global_position + Vector3.UP * 0.14
		var elbow := shoulder.lerp(grip, 0.40) + Vector3.DOWN * 0.09 + straw.basis.x * 0.075
		var upper := Basis(Quaternion(Vector3.UP, elbow.direction_to(shoulder)))
		_rig.bodies[5].global_transform = Transform3D(upper, shoulder.lerp(elbow, 0.5))
		_rig.bodies[6].global_transform = Transform3D(straw.basis, grip + straw.basis.y * 0.05)


func desk_straw_pose(rendered := false) -> Transform3D:
	var head := _rig.bodies[2]
	var pose := head.get_global_transform_interpolated() if rendered else head.global_transform
	return pose.translated_local(Vector3(0.032, -0.145, -0.21))


func make_desk_straw_hand() -> Node3D:
	var hand := Node3D.new()
	var palm := _block(hand, Vector3(0.056, -0.028, -0.135), Vector3(0.112, 0.08, 0.11), _skin)
	palm.rotation.z = -0.45
	_block(hand, Vector3(0.018, 0.009, -0.146), Vector3(0.041, 0.032, 0.053), _skin)
	var sleeve := _block(hand, Vector3(0.126, -0.121, -0.105), Vector3(0.105, 0.21, 0.114), _sleeve_cloth)
	sleeve.rotation.z = 0.56
	return hand


func leave_workstation(chair: Vector3) -> void:
	desk_straw_held = false
	set_pose(chair + Basis(Vector3.UP, _seat_yaw) * Vector3(0.96, 0.06, 0), aim_yaw, 0.0)
	at_workstation = false
	for body: RigidBody3D in _rig.bodies:
		body.collision_layer = 2
		body.collision_mask = 1 | 2 | 4 | 8 | 16
	_rig.set_authoritative(simulation_enabled)


func wants_block(input: Dictionary) -> bool:
	return bool(input.get("block", false)) and health > 0.0 and not guard_exhausted \
		and not (piloting or riding or at_workstation or grapple_holder or grapple_target or bool(input.get("plane_control", false)))


func reset_at(pos: Vector3) -> void:
	swimming = false
	play_surface = ""
	health = 100.0
	damage_credit.clear()
	coffee_until = 0.0
	poison_doses.clear()
	poisoned = false
	motor_enabled = true
	_motor_input.clear()
	dead_until = 0.0
	protected_until = 0.0
	velocity = Vector3.ZERO
	_jump_held = false
	_action_left = 0.0
	_action = ""
	_charge_elapsed = 0.0
	_charge_pose = 0.0
	blocking = false
	guard_amount = 0.0
	guard_stamina = 1.0
	guard_exhausted = false
	remove_meta("charging")
	remove_meta("charge_progress")
	_impact = 0.0
	_camera_gait_speed = 0.0
	set_pose(pos, aim_yaw, 0.0)
	if is_instance_valid(_avatar):
		_update_visibility()


func set_rifle_active(active: bool) -> void:
	if active == _rifle_active:
		return
	_rifle_active = active
	_rig.rifle_active = active
	_rifle_pose_valid = false
	if active and not is_instance_valid(_rifle_art):
		_rifle_art = preload("res://remake/m16_art.gd").new()
		if is_local:
			_view.add_child(_rifle_art)
			_rifle_art.position = Vector3(0.23, -0.28, -0.67)
			_rifle_art.rotation.y = 0.14
			_rifle_rest_basis = _rifle_art.basis
			for piece: MeshInstance3D in _rifle_art.get_children():
				var bounds := piece.transform * piece.get_aabb()
				_rifle_bounds = bounds if not _rifle_bounds.has_volume() else _rifle_bounds.merge(bounds)
			_rifle_shape.size = _rifle_bounds.size
		else:
			_world_carry.get_parent().add_child(_rifle_art)
			_rifle_art.transform = _world_carry.transform
	_update_visibility()


func set_burning(active: bool) -> void:
	if active:
		if _burn_visual == null:
			_burn_visual = BurnVisualScript.new()
			_burn_visual.name = "BurnVisual"
			_burn_visual.position = Vector3(0, 0.62, 0)
			add_child(_burn_visual)
		_burn_visual.visible = true
	elif _burn_visual != null:
		_burn_visual.visible = false


func set_weapon(kind: String, remaining: Variant = null) -> void:
	assert(remaining == null or remaining is PackedStringArray, "Weapon parts must be explicit component IDs")
	var next_parts: PackedStringArray = WeaponCatalog.component_ids(kind) if remaining == null and not kind.is_empty() else PackedStringArray()
	if remaining is PackedStringArray and not kind.is_empty():
		next_parts = remaining.duplicate()
	var changed := weapon_kind != kind
	# Snapshots own removal; fire events only pose the hands, regardless of arrival order.
	if not changed or (kind.is_empty() and remaining_parts.size() == 1):
		for id: String in remaining_parts:
			if not next_parts.has(id):
				_detach_component(id)
	weapon_kind = kind
	remaining_parts = next_parts
	if not is_instance_valid(_view_carry):
		return
	if not changed and (_view_carry.get_child_count() > 0 or kind.is_empty()):
		_update_component_visuals()
		return
	_component_roots.clear()
	_highlighted_component = ""
	# Authored fronts face -Z; turn them back toward the local camera, not the target.
	_view_carry.rotation = Vector3(-0.20, PI - 0.35, 0.06)
	match kind:
		"rpg":
			_view_carry.rotation = Vector3.ZERO
		"phone", "keyboard":
			_view_carry.rotation = Vector3(-0.65, PI - 0.20, 0.06)
		"desk", "table", "sink", "bin":
			_view_carry.rotation = Vector3(-0.35, PI - 0.35, 0.06)
	for mount: Node3D in [_world_carry, _view_carry]:
		for child: Node in mount.get_children():
			mount.remove_child(child)
			child.queue_free()
		if kind.is_empty():
			continue
		var model: Node3D = WeaponCatalog.make_model(kind)
		if model == null:
			continue
		mount.add_child(model)
		var bounds: AABB = WeaponCatalog.assembly_bounds(kind, WeaponCatalog.component_ids(kind))
		var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		if longest > 0.001:
			var fit := (0.46 if mount == _view_carry else 0.58) / longest
			model.scale *= fit
			model.position = model.position * fit - bounds.get_center() * fit
		var roots: Dictionary = {}
		for part: Node in model.find_children("*", "Node3D", true, false):
			if part.has_meta("component_id"):
				roots[String(part.get_meta("component_id"))] = part
		_component_roots.append(roots)
	_update_component_visuals()


func get_next_component_name() -> String:
	return remaining_parts[0] if not remaining_parts.is_empty() else ""


func _update_component_visuals() -> void:
	for roots: Dictionary in _component_roots:
		for id: String in roots:
			roots[id].visible = remaining_parts.has(id)


func _highlight_component(id: String, charging: bool = false) -> void:
	if _charge_material == null:
		_charge_material = _material(Color(1.0, 0.64, 0.16, 0.08))
		_charge_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_charge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_material.albedo_color.a = 0.32 if charging else 0.08
	if id == _highlighted_component:
		return
	_highlighted_component = id
	for roots: Dictionary in _component_roots:
		for component_id: String in roots:
			var root: Node3D = roots[component_id]
			var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
			if root is MeshInstance3D:
				meshes.append(root)
			for mesh: MeshInstance3D in meshes:
				# Instance overlays never change the catalog's shared mesh materials.
				mesh.material_overlay = _charge_material if component_id == id else null


func _detach_component(id: String) -> void:
	if bool(get_meta("physical_hold", false)) or not is_local or _component_roots.size() < 2 or not _component_roots[1].has(id):
		return
	var root: Node3D = _component_roots[1][id]
	if not root.visible:
		return
	var outgoing := root.duplicate() as Node3D
	_view.add_child(outgoing)
	outgoing.global_transform = root.global_transform
	for node: Node in outgoing.find_children("*", "CollisionObject3D", true, false):
		node.queue_free()
	var tween := outgoing.create_tween()
	tween.set_parallel(true)
	tween.tween_property(outgoing, "position", outgoing.position + Vector3(0.12, 0.045, -0.42), 0.08)
	tween.tween_property(outgoing, "rotation", outgoing.rotation + Vector3(0.2, 0.3, -0.15), 0.08)
	tween.chain().tween_callback(outgoing.queue_free)


func animate_action(kind: String) -> void:
	_action = kind
	match kind:
		"charge":
			_charge_elapsed = 0.0
			_action_duration = 0.0
		"fire", "throw": _action_duration = 0.30
		"shove": _action_duration = 0.32
		"punch": _action_duration = PUNCH_DURATION
		_: _action_duration = 0.0
	_action_left = _action_duration


func impact_feedback(strength: float) -> void:
	_impact = clampf(_impact + maxf(strength, 0.0), 0.0, 1.0)


func _guard_eye(desired: Vector3) -> Vector3:
	if not is_local:
		return desired
	# A vehicle seat can put the rig's sweep origin inside its own hull.
	if piloting:
		camera.cull_mask = _normal_cull_mask
		_eye_history = false
		return desired
	# Enclose all four corners of the near plane, even at wide aspect ratios.
	var viewport_size := get_viewport().get_visible_rect().size
	var half_height := camera.near * tan(deg_to_rad(camera.fov * 0.5))
	var half_width := half_height * viewport_size.aspect()
	_eye_shape.radius = maxf(0.12, Vector3(half_width, half_height, camera.near).length() + 0.025)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _eye_shape
	query.collision_mask = 1 | 4
	query.exclude = _rig.movement_exclusions()
	var space := get_world_3d().direct_space_state
	# Sweep from the body as well as the last clear eye; a head or its online
	# lead can already be on the far side of a thin panel.
	var anchors := [_rig.bodies[0].global_position]
	# Large server corrections may put the whole rig on a different floor.
	# Re-anchor there rather than trapping the eye below the old ceiling.
	if _eye_history and _camera_position.distance_squared_to(_rig.bodies[0].global_position) < 4.0:
		anchors.append(_camera_position)
	var clear := false
	for anchor: Vector3 in anchors:
		query.transform = Transform3D(Basis.IDENTITY, anchor)
		query.motion = Vector3.ZERO
		if not space.intersect_shape(query, 1).is_empty():
			continue
		clear = true
		query.motion = desired - anchor
		if not query.motion.is_zero_approx():
			desired = anchor + query.motion * space.cast_motion(query)[0]
	# If a closing door encloses both anchors, hide the world until a clear
	# origin returns rather than rendering a frame from inside the geometry.
	camera.cull_mask = _normal_cull_mask if clear else 0
	_eye_history = clear
	return desired


func _process(delta: float) -> void:
	if not simulation_enabled:
		_rig.advance_playback(delta)
		_sync_root()
	_update_seat()
	_update_visibility()
	_settings_clock -= delta
	if is_local and _settings_clock <= 0.0:
		_update_settings()
		_settings_clock = 0.35
	_action_left = maxf(0.0, _action_left - delta)
	if is_local:
		_impact = move_toward(_impact, 0.0, delta * 3.5)
	# Metadata is authoritative when present; charge events also work before main wires it.
	var charging := bool(get_meta("charging", false)) if has_meta("charging") else _action == "charge"
	charging = charging and health > 0.0 and dead_until <= Time.get_ticks_msec() * 0.001
	_highlight_component(get_next_component_name(), charging)
	_charge_elapsed = _charge_elapsed + delta if charging else 0.0
	var progress := clampf(float(get_meta("charge_progress", _charge_elapsed / WeaponCatalog.FULL_CHARGE_SECONDS)), 0.0, 1.0)
	var charge_target := 0.4 + 0.6 * progress if charging else 0.0
	_charge_pose = lerpf(_charge_pose, charge_target, 1.0 - exp(-delta * 14.0))
	var reach := 0.0
	if _action in ["fire", "throw"] and _action_left > 0.0 and health > 0.0:
		var t := 1.0 - _action_left / _action_duration
		reach = smoothstep(0.0, 0.24, t) * (1.0 - smoothstep(0.24, 1.0, t))
	var windup := _charge_pose * (1.0 - reach)
	var punch_extension := 0.0
	if _action == "punch" and _action_left > 0.0 and health > 0.0:
		var elapsed := PUNCH_DURATION - _action_left
		punch_extension = smoothstep(0.0, PUNCH_EXTENSION_TIME, elapsed) * (1.0 - smoothstep(PUNCH_EXTENSION_TIME, PUNCH_DURATION, elapsed))
	if not is_local:
		_pose_world_throw(windup, reach)
		if punch_extension > 0.0:
			var extended := punch_arm_pose()
			for i in _world_throw_pivots.size():
				var pivot := _world_throw_pivots[i]
				var limb_pose := pivot.get_parent_node_3d().global_transform
				var distance := 0.12 + i * 0.26
				var punch_pose := extended.translated_local(Vector3.DOWN * distance)
				pivot.global_transform = limb_pose.interpolate_with(punch_pose, punch_extension)
	if is_local:
		var speed := Vector2(velocity.x, velocity.z).length()
		var gait_target := speed if health > 0.0 and motor_enabled else 0.0
		_camera_gait_speed = lerpf(_camera_gait_speed, gait_target, 1.0 - exp(-delta * ActiveRagdoll.GAIT_RESPONSE))
		var action := sin((1.0 - _action_left / _action_duration) * PI) if _action_left > 0.0 else 0.0
		var gesture := 0.35 if _reduced_motion else 1.0
		var offset := (Vector3(0.095, 0.095, 0.20) * windup + Vector3(-0.14, 0.045, -0.23) * reach) * gesture
		var twist := Basis.from_euler((Vector3(0.28, -0.20, -0.16) * windup + Vector3(-0.12, 0.30, 0.12) * reach) * gesture)
		var grip := _view_carry.position
		_throw_arm.transform = Transform3D(twist, grip + offset - twist * grip)
		var shove := action if _action == "shove" else 0.0
		var motion := 0.0 if _reduced_motion else 1.0
		var head := _rig.bodies[2]
		var eye := head.global_position + Vector3.UP * 0.05
		if simulation_enabled:
			if _eye_snap:
				# A teleport must not leave the camera interpolating from the old spot.
				eye = head.global_position + Vector3.UP * 0.05
				_eye_snap = false
			else:
				var rendered_eye := head.get_global_transform_interpolated().origin + Vector3.UP * 0.05
				# Discard discontinuous interpolation samples from the top-level head.
				if rendered_eye.distance_squared_to(eye) < 1.0:
					eye = rendered_eye
					var follow := 32.0 if _rig.in_jump else 16.0
					eye.y = lerpf(_camera_position.y, eye.y, 1.0 - exp(-delta * follow))
		else:
			var blend := 1.0 - exp(-24.0 * delta)
			if _can_predict_view():
				_view_error = _view_error.lerp(Vector3.ZERO, blend)
				_view_lead = _view_position + _view_error - _rig.bodies[0].global_position
			else:
				_view_lead = _view_lead.lerp(Vector3.ZERO, blend)
			eye += _view_lead
		_camera_position = _guard_eye(eye)
		camera.global_position = _camera_position
		# Move the local replica with the final rendered eye, not last tick's pelvis.
		var held := _rig.held_pickup
		if is_instance_valid(held) and held.holder_id == actor_id:
			if not simulation_enabled:
				held.local_grip = true
				var anchor := _camera_position - Vector3.UP * 0.33
				var pose := held.carry_pose(anchor, aim_yaw, aim_pitch, _charge_pose,
					guard_amount if held.can_block() else 0.0, bool(get_meta("shielding", false)))
				held.drive_clear_hold(pose, anchor)
			held.pose_clear_art(Basis.from_euler(Vector3(aim_pitch, aim_yaw, 0.0), EULER_ORDER_YXZ) * offset)
		# Feedback never modifies authoritative aim, and settles to the exact aim pose.
		camera.rotation = Vector3(aim_pitch, aim_yaw, sin(_impact * 15.0) * _impact * 0.025 * motion)
		var standard_fov := clampf(_base_fov + maxf(_camera_gait_speed - WALK_SPEED, 0.0) * 1.1 * motion, 60.0, 120.0)
		camera.fov = lerpf(camera.fov, standard_fov, 1.0 - exp(-delta * 8.0))
		_view.position = Vector3(0.0, 0.0, _impact * 0.045) * motion
		_view.rotation = Vector3(_launcher_kick * motion, 0, 0)
		_launcher_kick = move_toward(_launcher_kick, 0.0, delta * 0.45)
		# Keep readable held poses with reduced motion, without shake or camera aim changes.
		_view.position += Vector3(-0.075, 0.015, -0.15) * shove * gesture
		_view.rotation += Vector3(-0.06, 0.0, -0.08) * shove * gesture
		var size := get_viewport().get_visible_rect().size
		var aspect := size.x / maxf(size.y, 1.0)
		# The compact HUD occupies the bottom corners; lift the silhouette above it.
		var compact := clampf((1.65 - aspect) / 0.32, 0.0, 1.0)
		_view.position.y += 0.22 * compact
		_view.rotation.x += 0.18 * compact
		# Gestures pivot at the grip, not at the camera where yaw sweeps the prop offscreen.
		_view.position += _view_carry.position - _view.basis * _view_carry.position
		# Move the whole grip in depth: uniform scaling about the camera cannot change framing.
		var distance_factor := maxf(0.95, tan(deg_to_rad(39.0)) / tan(deg_to_rad(camera.fov * 0.5)))
		distance_factor *= maxf(1.0, 1.25 / maxf(aspect, 0.1))
		_view.position.z -= 0.84 * (distance_factor - 1.0)
		if _view.visible:
			_guard_view_arms(punch_extension, held)


func _guard_view_arms(punch_extension: float, held: RumblePickup) -> void:
	const UPPER_REACH := 0.35
	const FOREARM_REACH := 0.57
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _arm_point_shape
	query.margin = 0.003
	query.collision_mask = RumblePickup.CARRY_SOLIDS
	query.exclude = _rig.movement_exclusions()
	for arm: Dictionary in _view_arms:
		var target: Node3D = arm.target
		# A shoulder follows the camera, never the recoil/sway of the grip.
		# Sweeping the two connected segments independently lets one elbow
		# fold against a side wall without moving the other arm.
		var shoulder := _clear_arm_point(space, query, camera.global_position, camera.to_global(arm.shoulder))
		var elbow_target := shoulder + (target.to_global(arm.elbow) - shoulder).limit_length(UPPER_REACH)
		var punching := punch_extension > 0.0 and target == _throw_arm
		var palm_target := target.to_global(arm.palm)
		if target == _throw_arm and not _rifle_active and not punching \
				and is_instance_valid(held) and held.holder_id == actor_id and held.available:
			var grip := held.visible_grip(palm_target, camera.global_position)
			if not camera.is_position_behind(grip):
				palm_target = grip
				var reach := elbow_target.distance_to(grip)
				if reach > FOREARM_REACH:
					# Extend the elbow just enough to reach the grip without moving the shoulder.
					var extended := shoulder.move_toward(grip, UPPER_REACH)
					var available := reach - extended.distance_to(grip)
					if available > 0.0:
						elbow_target = elbow_target.lerp(extended, minf(1.0, (reach - FOREARM_REACH) / available))
		if punching:
			elbow_target = elbow_target.lerp(shoulder + get_aim_direction() * (PUNCH_ARM_LENGTH * 0.5), punch_extension)
		var elbow := _clear_arm_point(space, query, shoulder, elbow_target)
		palm_target = elbow + (palm_target - elbow).limit_length(FOREARM_REACH)
		if punching:
			palm_target = palm_target.lerp(elbow + get_aim_direction() * (PUNCH_ARM_LENGTH * 0.5 - PUNCH_ARM_RADIUS * 0.5), punch_extension)
		var palm := _clear_arm_point(space, query, elbow, palm_target)
		if _rifle_active and Vector3(arm.shoulder).x > 0.0:
			palm = _pose_view_rifle(space, query, elbow, palm)
		# Aim in grip-local space so the square sleeve and wrist also share roll during turns.
		var hand_basis := target.global_basis.orthonormalized()
		var direction := elbow.direction_to(palm)
		if not direction.is_zero_approx():
			hand_basis *= Basis(Quaternion(Vector3.FORWARD, hand_basis.inverse() * direction))
		arm.hand.global_transform = Transform3D(hand_basis, palm)
		var cuff_start := palm + hand_basis.z * (PALM_DEPTH * 0.5 + CUFF_LENGTH)
		_pose_sleeve(arm.upper, shoulder, elbow)
		var length := elbow.distance_to(palm) - (PALM_DEPTH * 0.5 + CUFF_LENGTH)
		arm.lower.visible = length > 0.001
		var sleeve_basis := Basis(hand_basis.x, -hand_basis.z * maxf(length, 0.001), hand_basis.y)
		arm.lower.global_transform = Transform3D(sleeve_basis, cuff_start - sleeve_basis.y * 0.5)


func _clear_arm_point(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, start: Vector3, target: Vector3) -> Vector3:
	query.transform = Transform3D(Basis.IDENTITY, start)
	query.motion = target - start
	if query.motion.is_zero_approx():
		return start
	return start + query.motion * space.cast_motion(query)[0]


func _pose_view_rifle(space: PhysicsDirectSpaceState3D, arm_query: PhysicsShapeQueryParameters3D, elbow: Vector3, palm: Vector3) -> Vector3:
	var aim := _view.global_basis * _rifle_rest_basis
	# The rifle stays rigid. Raise or lower it against a barrier rather
	# than pulling the shoulder or shrinking the weapon with the view.
	var tucked := _clear_arm_point(space, arm_query, elbow, camera.to_global(Vector3(0.07, -0.29, -0.25)))
	for grip: Vector3 in [palm, palm.lerp(elbow, 0.45), tucked]:
		for angles: Vector2 in [Vector2.ZERO, Vector2(0.85, 0), Vector2(-0.85, 0), Vector2(1.35, 0), Vector2(-1.35, 0), Vector2(0, 1.45), Vector2(0, -1.45)]:
			var basis := aim * Basis(Vector3.UP, angles.y) * Basis(Vector3.RIGHT, angles.x)
			var center := Transform3D(basis, grip + basis * _rifle_bounds.get_center())
			if RumblePickup.clear_visual_travel(space, _rifle_shape, center, Vector3.ZERO, arm_query.exclude) >= 0.0:
				_rifle_safe_pose = Transform3D(basis, grip)
				_rifle_pose_valid = true
				_rifle_art.global_transform = _rifle_safe_pose
				return grip
	if _rifle_pose_valid:
		_rifle_art.global_transform = _rifle_safe_pose
		return _clear_arm_point(space, arm_query, elbow, _rifle_safe_pose.origin)
	_rifle_art.global_transform = Transform3D(aim, palm)
	return palm


func _update_visibility() -> void:
	var alive := health > 0.0 and dead_until <= Time.get_ticks_msec() * 0.001
	_avatar.visible = not piloting and (not is_local or not alive)
	for body: RigidBody3D in _rig.bodies:
		var show_fist := grapple_target != 0 and body in [_rig.bodies[4], _rig.bodies[6]]
		body.visible = not piloting and (not is_local or not alive or show_fist)
	_view.visible = alive and is_local and not piloting and camera.is_current()
	_world_carry.visible = alive and not is_local and not _rifle_active and not bool(get_meta("physical_hold", false))
	_view_carry.visible = alive and not _rifle_active and not bool(get_meta("physical_hold", false))
	if is_instance_valid(_rifle_art):
		_rifle_art.visible = alive and not piloting and _rifle_active
	_nameplate.visible = alive and not is_local and not piloting
	_nameplate.text = nickname
	_protection_ring.visible = alive and protected_until > Time.get_ticks_msec() * 0.001
	# The same collidable rig remains visible during KO; main owns respawn timing.


func _update_seat() -> void:
	var seated := seated_until > Time.get_ticks_msec() * 0.001 and health > 0.0
	if seated and not is_instance_valid(_seat_art):
		_seat_art = WeaponCatalog.make_model("chair")
		_seat_art.top_level = true
		add_child(_seat_art)
	if is_instance_valid(_seat_art):
		_seat_art.visible = seated
		if seated:
			# Sit the chair under the pelvis, facing where the employee faces.
			var pelvis := _rig.bodies[0].global_position
			var floor_y := minf(global_position.y, pelvis.y - 0.45)
			_seat_art.global_transform = Transform3D(Basis(Vector3.UP, aim_yaw), Vector3(pelvis.x, floor_y, pelvis.z) + Basis(Vector3.UP, aim_yaw).z * 0.12)


func _update_settings() -> void:
	var menu := get_tree().get_first_node_in_group("session_menu")
	if menu == null:
		return
	var settings: Variant = menu.get("settings")
	if settings is Dictionary:
		_base_fov = clampf(float(settings.get("fov", 78.0)), 60.0, 110.0)
		_reduced_motion = bool(settings.get("reduced_motion", false))


func _build_avatar() -> void:
	_avatar = Node3D.new()
	add_child(_avatar)
	_uniform = _material(Personnel.SHIRTS[0])
	_sleeve_cloth = _uniform.duplicate() as StandardMaterial3D
	_trouser_cloth = _material(Color(0.10, 0.14, 0.21))
	var tones := [Color("e5b38a"), Color("ba815b"), Color("875338"), Color("f0caa2")]
	_skin.albedo_color = tones[posmod(actor_id, tones.size())] if is_bot else tones[0]
	_skin.roughness = 0.9
	var skin := _skin
	var dark := _material(Color(0.035, 0.045, 0.055))
	var white := _material(Color(0.95, 0.94, 0.84))
	_tie_cloth = _material(Color("78464d"))
	_jacket_cloth = _material(Color("34373e"))
	_shoe_cloth = _material(dark.albedo_color)
	_torso = _block(_avatar, Vector3(0, 1.02, 0), Vector3(0.54, 0.62, 0.34), _uniform)
	_shirt_front = _block(_avatar, Vector3(0, 1.15, -0.16), Vector3(0.24, 0.31, 0.045), _uniform)
	_shirt_front.hide()
	_block(_avatar, Vector3(0, 0.71, 0), Vector3(0.46, 0.19, 0.30), _trouser_cloth)
	_ties.append(_block(_avatar, Vector3(0, 1.05, -0.185), Vector3(0.075, 0.33, 0.035), _tie_cloth))
	_ties.append(_block(_avatar, Vector3(0, 1.24, -0.19), Vector3(0.095, 0.075, 0.05), _tie_cloth))
	for side: float in [-1.0, 1.0]:
		var lapel := _block(_avatar, Vector3(side * 0.14, 1.09, -0.174), Vector3(0.09, 0.41, 0.04), _jacket_cloth)
		lapel.rotation.z = -side * 0.22
		lapel.hide()
		_lapels.append(lapel)
	for button in 3:
		var detail := _block(_avatar, Vector3(0, 1.21 - button * 0.045, -0.18),
			Vector3(0.025, 0.025, 0.026), white)
		detail.hide()
		_shirt_details.append(detail)
	_block(_avatar, Vector3(0.19, 1.08, -0.20), Vector3(0.105, 0.12, 0.018), white)
	_block(_avatar, Vector3(0.19, 1.10, -0.21), Vector3(0.065, 0.028, 0.01), _uniform)
	_head = Node3D.new()
	_head.position.y = 1.40
	_avatar.add_child(_head)
	_block(_head, Vector3(0, 0.22, 0), Vector3(0.68, 0.59, 0.55), skin)
	for style in 3:
		var hair := Node3D.new()
		_head.add_child(hair)
		_haircuts.append(hair)
		_block(hair, Vector3(0, 0.515, 0), Vector3(0.70, 0.045 if style == 1 else 0.10, 0.57), dark)
		if style != 1:
			_block(hair, Vector3(0, 0.37, 0.236), Vector3(0.69, 0.25, 0.092), dark)
		if style == 0:
			_block(hair, Vector3(-0.115, 0.455, -0.25), Vector3(0.48, 0.13, 0.085), dark)
			_block(hair, Vector3(-0.313, 0.375, -0.08), Vector3(0.08, 0.20, 0.39), dark)
		elif style == 2:
			_block(hair, Vector3(-0.10, 0.615, 0.22), Vector3(0.29, 0.23, 0.26), dark)
	_block(_head, Vector3(0, 0.17, -0.30), Vector3(0.082, 0.090, 0.082), skin)
	_block(_head, Vector3(0, 0.065, -0.278), Vector3(0.12, 0.033, 0.018), dark)
	for side: float in [-1.0, 1.0]:
		_block(_head, Vector3(side * 0.347, 0.18, 0), Vector3(0.05, 0.12, 0.078), skin)
		_block(_head, Vector3(side * 0.147, 0.26, -0.278), Vector3(0.123, 0.084, 0.023), white)
		_block(_head, Vector3(side * 0.137, 0.253, -0.293), Vector3(0.044, 0.049, 0.011), dark)
		var brow := _block(_head, Vector3(side * 0.147, 0.334, -0.281), Vector3(0.135, 0.033, 0.031), dark)
		brow.rotation.z = side * 0.055
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.35, 1.22, 0)
		_avatar.add_child(arm)
		_arms.append(arm)
		_world_sleeves.append(_block(arm, Vector3(0, -0.19, 0), Vector3(0.16, 0.40, 0.19), _sleeve_cloth))
		_block(arm, Vector3(0, -0.353, 0), Vector3(0.14, 0.30, 0.16), skin)
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.145, 0.72, 0)
		_avatar.add_child(leg)
		_legs.append(leg)
		_block(leg, Vector3(0, -0.29, 0), Vector3(0.21, 0.58, 0.22), _trouser_cloth)
		_shoes.append(_block(leg, Vector3(0, -0.63, -0.055), Vector3(0.24, 0.17, 0.35), _shoe_cloth))
		var sole := _block(leg, Vector3(0, -0.685, -0.065), Vector3(0.255, 0.055, 0.375), white)
		sole.hide()
		_soles.append(sole)
	_world_carry = Node3D.new()
	_world_carry.position = Vector3(0, -0.48, -0.13)
	_arms[1].add_child(_world_carry)
	_nameplate = Label3D.new()
	_nameplate.position.y = 2.25
	_nameplate.font_size = 32
	_nameplate.pixel_size = 0.006
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.modulate = Color(0.95, 0.94, 0.84)
	add_child(_nameplate)
	_protection_ring = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.43
	ring.outer_radius = 0.46
	ring.rings = 32
	ring.ring_segments = 6
	_protection_ring.mesh = ring
	_protection_ring.position.y = 0.04
	var protection := _material(Color(0.35, 0.72, 0.76) if is_local else Color(0.88, 0.64, 0.25))
	protection.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_protection_ring.material_override = protection
	_protection_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Normal depth testing, no emission or light: protection never shines through walls.
	add_child(_protection_ring)


func _bind_physical_art() -> void:
	for child: Node in _avatar.get_children():
		if child is MeshInstance3D:
			child.reparent(_rig.bodies[0 if child.position.y < 0.85 else 1], true)
	_head.reparent(_rig.bodies[2], true)
	for i: int in range(2):
		var arm := _arms[i]
		var sleeve := arm.get_child(0) as MeshInstance3D
		sleeve.position.y = -0.12
		sleeve.scale.y = 0.27
		for segment: int in range(2):
			var mount: Node3D = _rig.bodies[3 + i * 2 + segment]
			if i == 1:
				var pivot := Node3D.new()
				mount.add_child(pivot)
				_world_throw_pivots.append(pivot)
				mount = pivot
			for child: Node3D in arm.get_children():
				if (child.position.y < -0.3) == (segment == 1):
					child.reparent(mount, true)
		var leg := _legs[i]
		# Split the original trousers so the knee visibly articulates with its collider.
		var trouser := leg.get_child(0) as MeshInstance3D
		trouser.position.y = -0.16
		trouser.scale.y = 0.32
		var shin := trouser.duplicate() as MeshInstance3D
		leg.add_child(shin)
		shin.position.y = -0.49
		_trousers.append(trouser)
		_trousers.append(shin)
		for child: Node in leg.get_children():
			child.reparent(_rig.bodies[7 + i * 2 + (1 if child.position.y < -0.3 else 0)], true)


func set_personnel(value: Variant) -> void:
	var choices := Personnel.clean(value)
	if personnel != choices:
		personnel = choices
		if is_instance_valid(_uniform) and not is_bot:
			_apply_personnel()


func _apply_personnel() -> void:
	personnel = Personnel.clean(personnel)
	for i in _haircuts.size():
		_haircuts[i].visible = i == personnel[0]
	_uniform.albedo_color = Personnel.SHIRTS[personnel[2]]
	_sleeve_cloth.albedo_color = _uniform.albedo_color if personnel[4] == 0 else Personnel.JACKETS[personnel[4]]
	_cuff_cloth.albedo_color = _sleeve_cloth.albedo_color.lightened(0.2)
	_tie_cloth.albedo_color = Color("78464d") if personnel[3] == 0 else Color("34496d")
	for piece in _ties:
		piece.visible = personnel[3] != 2
	_jacket_cloth.albedo_color = Personnel.JACKETS[personnel[4]]
	_torso.material_override = _uniform if personnel[4] == 0 else _jacket_cloth
	_shirt_front.visible = personnel[4] != 0
	for piece in _lapels:
		piece.visible = personnel[4] != 0
	for piece in _shirt_details:
		piece.visible = personnel[1] != 0 and personnel[3] == 2
	for sleeve in _world_sleeves:
		sleeve.scale.y = [0.27, 0.17, 0.22][personnel[1]] if personnel[4] == 0 else 0.27
	_trouser_cloth.albedo_color = Personnel.PANTS[personnel[6]]
	for piece in _trousers:
		piece.scale.x = [0.21, 0.19, 0.26][personnel[5]]
	_shoe_cloth.albedo_color = Personnel.SHOES[personnel[8]]
	for shoe in _shoes:
		shoe.scale = [Vector3(0.24, 0.17, 0.35), Vector3(0.25, 0.18, 0.36), Vector3(0.22, 0.135, 0.33)][personnel[7]]
	for sole in _soles:
		sole.visible = personnel[7] == 1


func _pose_world_throw(windup: float, reach: float) -> void:
	# Swing both pieces of art around the same shoulder, over the current ragdoll pose.
	var shoulder := _rig.bodies[5].to_global(Vector3.UP * 0.12)
	var facing := Basis(Vector3.UP, aim_yaw)
	var swing := facing * Basis.from_euler(Vector3(reach * 1.35 - windup * 0.85, reach * 0.30, windup * 0.35)) * facing.inverse()
	for pivot in _world_throw_pivots:
		var limb := pivot.get_parent_node_3d()
		var local_swing := limb.global_basis.inverse() * swing * limb.global_basis
		var anchor := limb.to_local(shoulder)
		pivot.transform = Transform3D(local_swing, anchor - local_swing * anchor)


func _sleeve(lower: float, upper: float, cloth: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	var width := lower + upper
	mesh.size = Vector3(width, 1.0, width)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = cloth
	_view.add_child(piece)
	return piece


func _pose_sleeve(piece: MeshInstance3D, start: Vector3, end: Vector3) -> void:
	var segment := end - start
	var length := segment.length()
	var basis := Basis(Quaternion(Vector3.UP, segment / length)) if length > 0.001 else Basis.IDENTITY
	basis.y *= maxf(0.001, length)
	piece.global_transform = Transform3D(basis, (start + end) * 0.5)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.86
	return material


func _block(parent: Node3D, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = _unit_block
	piece.material_override = material
	piece.position = pos
	piece.scale = size
	parent.add_child(piece)
	return piece


func spawn_knockout(direction: Vector3) -> void:
	if simulation_enabled:
		motor_enabled = false
		apply_impulse(direction.limit_length(1.0) * 45.0, _rig.bodies[1].global_position + Vector3.UP * 0.15)
