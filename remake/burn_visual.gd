extends Node3D
## Client-visible HR fire: flickering flame billboards, an ember plume, and a light.

const FLAMES := 5
const EMBER_INTERVAL := 0.22

var _light: OmniLight3D
var _flames: Array[MeshInstance3D] = []
var _materials: Array[StandardMaterial3D] = []
var _clock := 0.0
var _ember_clock := 0.0


func _ready() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color("ff8a3c")
	_light.light_energy = 1.5
	_light.omni_range = 4.6
	_light.shadow_enabled = false
	_light.position = Vector3(0, 0.35, 0)
	add_child(_light)
	for i in FLAMES:
		var flame := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.15
		sphere.height = 0.44
		sphere.radial_segments = 8
		sphere.rings = 4
		flame.mesh = sphere
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.albedo_color = Color("ffb14ae0")
		glow.emission_enabled = true
		glow.emission = Color("ff7a2e")
		glow.emission_energy_multiplier = 2.4
		flame.material_override = glow
		var angle := TAU * float(i) / float(FLAMES)
		flame.position = Vector3(cos(angle) * 0.2, 0.2, sin(angle) * 0.2)
		add_child(flame)
		_flames.append(flame)
		_materials.append(glow)


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	var flicker := 0.85 + 0.22 * sin(_clock * 17.0) + 0.1 * sin(_clock * 29.0)
	_light.light_energy = 1.6 * flicker
	for i in _flames.size():
		var flame := _flames[i]
		var phase := _clock * 6.5 + float(i) * 1.7
		flame.position.y = 0.2 + 0.06 * sin(phase)
		flame.scale = Vector3(
			0.8 + 0.18 * sin(phase * 1.3),
			1.05 + 0.3 * sin(phase),
			0.8 + 0.18 * cos(phase))
		_materials[i].albedo_color.a = 0.62 + 0.22 * sin(phase * 1.1)
	if DisplayServer.get_name() == "headless":
		return
	_ember_clock -= delta
	if _ember_clock <= 0.0:
		_ember_clock = EMBER_INTERVAL
		_ember()


func _ember() -> void:
	var ember := MeshInstance3D.new()
	var spark := SphereMesh.new()
	spark.radius = 0.032
	spark.height = 0.064
	spark.radial_segments = 5
	spark.rings = 2
	ember.mesh = spark
	ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("ffcf7a")
	glow.emission_enabled = true
	glow.emission = Color("ff7a2e")
	glow.emission_energy_multiplier = 2.8
	ember.material_override = glow
	add_child(ember)
	var origin := Vector3(randf_range(-0.22, 0.22), 0.35, randf_range(-0.22, 0.22))
	ember.position = origin
	var drift := origin + Vector3(randf_range(-0.25, 0.25), randf_range(0.8, 1.4), randf_range(-0.25, 0.25))
	var tween := ember.create_tween().set_parallel(true)
	tween.tween_property(ember, "position", drift, randf_range(0.4, 0.7))
	tween.tween_property(ember, "scale", Vector3.ONE * 0.05, randf_range(0.4, 0.7))
	tween.chain().tween_callback(ember.queue_free)
