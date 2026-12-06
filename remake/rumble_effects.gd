class_name RumbleEffects
extends Node3D

const MAX_PARTICLES: int = 24
const BURST_PARTICLES: int = 12


func scatter_desk_prop(at: Vector3, kind: String) -> void:
	var menu := get_tree().get_first_node_in_group("session_menu")
	if DisplayServer.get_name() == "headless" or (menu and menu.get("reduced_motion")):
		return
	var prop := WeaponCatalog.make_model(kind)
	add_child(prop)
	prop.global_position = at
	var drift := Vector3(randf_range(-2.4, 2.4), 2.0, randf_range(1.4, 3.2))
	var tween := prop.create_tween()
	tween.tween_method(func(t: float) -> void:
		prop.global_position = at + drift * t - Vector3.UP * (2.9 * t * t)
		prop.rotation = Vector3(3.0, 5.0, -2.0) * t
		prop.scale = Vector3.ONE * (1.0 - 0.95 * t * t)
	, 0.0, 1.0, 0.65)
	tween.tween_callback(prop.queue_free)


func burst(at: Vector3, color: Color, strength: float = 1.0) -> void:
	if not is_inside_tree() or strength <= 0.0:
		return
	var menu := get_tree().get_first_node_in_group("session_menu")
	var reduced_motion := menu != null and bool(menu.get("reduced_motion"))
	var reduced_flashes := menu != null and bool(menu.get("reduced_flashes"))
	var count := mini(4 if reduced_motion or reduced_flashes else BURST_PARTICLES, MAX_PARTICLES - get_child_count())
	var power := clampf(strength, 0.1, 2.0)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color.lerp(Color("777d79"), 0.5) if reduced_flashes else color
	paint.albedo_color.a = 1.0
	paint.roughness = 1.0
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color("aaa797") if reduced_flashes else Color("ddd5bc")
	paper.roughness = 1.0
	for i in range(count):
		var piece := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.12, 0.012, 0.085) if i % 2 == 0 else Vector3(0.055, 0.065, 0.05)
		piece.mesh = mesh
		piece.material_override = paper if i % 2 == 0 else paint
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)
		piece.global_position = at
		piece.rotation = Vector3(randf_range(-1.0, 1.0), randf_range(-PI, PI), randf_range(-1.0, 1.0))
		var drift := Vector3(randf_range(-1.0, 1.0), randf_range(0.3, 1.1), randf_range(-1.0, 1.0)) * power
		if reduced_motion:
			drift *= 0.08
		var origin := at
		var duration := randf_range(0.35, 0.6)
		# Mesh-only debris works with the headless renderer; each tween dies with its node.
		var tween := piece.create_tween()
		tween.tween_method(func(t: float) -> void:
			piece.global_position = origin + drift * t - Vector3.UP * (0.08 if reduced_motion else 1.5) * t * t
			piece.scale = Vector3.ONE * maxf(0.001, 1.0 - t * t)
		, 0.0, 1.0, duration)
		tween.tween_callback(piece.queue_free)


func block(at: Vector3) -> void:
	burst(at, Color("69aaa4"), 1.3)


func wind(at: Vector3, direction: Vector3) -> void:
	var menu := get_tree().get_first_node_in_group("session_menu")
	if DisplayServer.get_name() == "headless" or (menu and menu.get("reduced_motion")):
		return
	var windlines := CPUParticles3D.new()
	windlines.one_shot = true
	windlines.amount = 14
	windlines.lifetime = 0.32
	windlines.explosiveness = 0.6
	windlines.direction = direction
	windlines.spread = 14
	windlines.initial_velocity_min = 12
	windlines.initial_velocity_max = 21
	windlines.gravity = Vector3.ZERO
	windlines.particle_flag_align_y = true
	var streak := BoxMesh.new()
	streak.size = Vector3(0.025, 0.38, 0.025)
	var mist := StandardMaterial3D.new()
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.albedo_color = Color("e1eddc60")
	streak.material = mist
	windlines.mesh = streak
	add_child(windlines)
	windlines.global_position = at
	windlines.finished.connect(windlines.queue_free)
	windlines.restart()


func blood_burst(at: Vector3) -> void:
	var menu := get_tree().get_first_node_in_group("session_menu")
	var reduced := menu != null and bool(menu.get("reduced_motion"))
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("ab1024")
	paint.roughness = 0.42
	var drop := SphereMesh.new()
	drop.radius = 0.047
	drop.height = 0.14
	drop.radial_segments = 6
	drop.rings = 2
	drop.material = paint
	var spray := CPUParticles3D.new()
	spray.mesh = drop
	spray.amount = 24 if reduced else 110
	spray.one_shot = true
	spray.explosiveness = 0.97
	spray.lifetime = 0.65
	spray.direction = Vector3.UP
	spray.spread = 130
	spray.gravity = Vector3.DOWN * 14
	spray.initial_velocity_min = 2
	spray.initial_velocity_max = 4 if reduced else 9
	spray.scale_amount_min = 0.45
	spray.scale_amount_max = 1.6
	spray.particle_flag_align_y = true
	add_child(spray)
	spray.global_position = at
	spray.finished.connect(spray.queue_free)
	spray.restart()
	# Leave short-lived spots only on surfaces actually reached by the spray.
	var spot := CylinderMesh.new()
	spot.height = 0.006
	spot.top_radius = 1
	spot.bottom_radius = 1
	spot.radial_segments = 9
	spot.material = paint
	var stains := Node3D.new()
	add_child(stains)
	for i in range(6 if reduced else 18):
		var direction := Vector3(cos(i * 2.4), randf_range(-1.8, 0.3), sin(i * 2.4)).normalized()
		var query := PhysicsRayQueryParameters3D.create(at, at + direction * 4.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		var splat := MeshInstance3D.new()
		splat.mesh = spot
		splat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stains.add_child(splat)
		var normal: Vector3 = hit.normal
		var radius := randf_range(0.07, 0.23)
		splat.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)).scaled_local(
			Vector3(radius, 1, radius * randf_range(0.6, 1.45))), hit.position + normal * 0.008)
	var cleanup := stains.create_tween()
	cleanup.tween_interval(3.0)
	cleanup.tween_callback(stains.queue_free)


func memo_blast(at: Vector3) -> void:
	burst(at, Color("ffa331"), 2.0)
	var menu := get_tree().get_first_node_in_group("session_menu")
	if menu and (menu.get("reduced_motion") or menu.get("reduced_flashes")):
		return
	var cloud := MeshInstance3D.new()
	cloud.mesh = SphereMesh.new()
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color("fff0b8ed")
	cloud.material_override = paint
	add_child(cloud)
	cloud.global_position = at
	var tween := cloud.create_tween().set_parallel(true)
	tween.tween_property(cloud, "scale", Vector3(5.5, 4, 5.5), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(paint, "albedo_color", Color("9a7a6500"), 0.18)
	tween.chain().tween_callback(cloud.queue_free)


func plane_trail(at: Vector3) -> void:
	if not is_inside_tree():
		return
	var puff := MeshInstance3D.new()
	var square := QuadMesh.new()
	square.size = Vector2(0.16, 0.11)
	puff.mesh = square
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paper := StandardMaterial3D.new()
	paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paper.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paper.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paper.albedo_color = Color("f5eedbcc")
	puff.material_override = paper
	add_child(puff)
	puff.global_position = at
	puff.rotation = Vector3(randf_range(-0.6, 0.6), randf_range(-PI, PI), randf_range(-0.6, 0.6))
	var tween := puff.create_tween().set_parallel(true)
	tween.tween_property(puff, "global_position", at + Vector3(0, 0.18, 0), 0.42)
	tween.tween_property(paper, "albedo_color", Color("f5eedb00"), 0.42)
	tween.chain().tween_callback(puff.queue_free)


func plane_blast(at: Vector3) -> void:
	if not is_inside_tree():
		return
	var menu := get_tree().get_first_node_in_group("session_menu")
	var reduced_motion := menu != null and bool(menu.get("reduced_motion"))
	var reduced_flashes := menu != null and bool(menu.get("reduced_flashes"))
	burst(at, Color("ffd7a1"), 2.4)
	burst(at, Color("efe4c8"), 1.7)
	# Expanding fireball plus a hard white flash so the blast reads at distance.
	var fire := MeshInstance3D.new()
	fire.mesh = SphereMesh.new()
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flame := StandardMaterial3D.new()
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame.albedo_color = Color("ffb14a") if reduced_flashes else Color("fff0b0")
	flame.emission_enabled = true
	flame.emission = Color("ff8a3c")
	flame.emission_energy_multiplier = 2.6
	fire.material_override = flame
	add_child(fire)
	fire.global_position = at
	var flicker := fire.create_tween().set_parallel(true)
	flicker.tween_property(fire, "scale", Vector3(6.5, 5.2, 6.5) * (0.35 if reduced_motion else 1.0), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flicker.tween_property(flame, "albedo_color", Color("ff6a2a00"), 0.34)
	flicker.chain().tween_callback(fire.queue_free)
	if not reduced_flashes:
		var smoke := Node3D.new()
		add_child(smoke)
		smoke.global_position = at
		for i in range(5):
			var billow := MeshInstance3D.new()
			billow.mesh = SphereMesh.new()
			billow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var soot := StandardMaterial3D.new()
			soot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			soot.albedo_color = Color("4a423dcc")
			soot.roughness = 1.0
			billow.material_override = soot
			smoke.add_child(billow)
			billow.position = Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 0.9), randf_range(-0.6, 0.6))
			var drift := billow.position + Vector3(randf_range(-1.2, 1.2), 1.6, randf_range(-1.2, 1.2))
			var swell := billow.create_tween().set_parallel(true)
			swell.tween_property(billow, "position", drift, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			swell.tween_property(billow, "scale", Vector3.ONE * randf_range(2.2, 3.6), 1.1)
			swell.tween_property(soot, "albedo_color", Color("4a423d00"), 1.1)
		var cleanup := smoke.create_tween()
		cleanup.tween_interval(1.15)
		cleanup.tween_callback(smoke.queue_free)
	# Flat shockwave ring skimming the floor.
	var wave := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.72
	torus.rings = 24
	torus.ring_segments = 6
	wave.mesh = torus
	wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dust := StandardMaterial3D.new()
	dust.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust.albedo_color = Color("ffe0b090")
	wave.material_override = dust
	add_child(wave)
	wave.global_position = at + Vector3.DOWN * 0.85
	var ring := wave.create_tween().set_parallel(true)
	ring.tween_property(wave, "scale", Vector3(9.0, 1.0, 9.0), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ring.tween_property(dust, "albedo_color", Color("ffe0b000"), 0.4)
	ring.chain().tween_callback(wave.queue_free)


func fire_burst(at: Vector3, strength: float = 1.0) -> void:
	if not is_inside_tree():
		return
	burst(at, Color("ff9a45"), strength)
	if DisplayServer.get_name() == "headless":
		return
	var menu := get_tree().get_first_node_in_group("session_menu")
	if menu and menu.get("reduced_flashes"):
		return
	var lick := MeshInstance3D.new()
	lick.mesh = SphereMesh.new()
	lick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flame := StandardMaterial3D.new()
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame.albedo_color = Color("ffc768e6")
	flame.emission_enabled = true
	flame.emission = Color("ff8a3c")
	flame.emission_energy_multiplier = 1.8
	lick.material_override = flame
	add_child(lick)
	lick.global_position = at
	var tween := lick.create_tween().set_parallel(true)
	tween.tween_property(lick, "scale", Vector3(1.4, 2.2, 1.4) * strength, 0.22)
	tween.tween_property(flame, "albedo_color", Color("ffc76800"), 0.24)
	tween.chain().tween_callback(lick.queue_free)


func tracer(from: Vector3, to: Vector3) -> void:
	if not is_inside_tree():
		return
	var travel := to - from
	var length := travel.length()
	if length < 0.05:
		return
	var menu := get_tree().get_first_node_in_group("session_menu")
	if menu and menu.get("reduced_flashes"):
		burst(to, Color("fff1c2"), 0.4)
		return
	var streak := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.032, 0.032, length)
	streak.mesh = box
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color("ffe9a8e6")
	glow.emission_enabled = true
	glow.emission = Color("ffcf5c")
	glow.emission_energy_multiplier = 3.0
	streak.material_override = glow
	add_child(streak)
	streak.global_transform = Transform3D(Basis.looking_at(travel.normalized(), Vector3.UP), from + travel * 0.5)
	var tween := streak.create_tween().set_parallel(true)
	tween.tween_property(glow, "albedo_color", Color("ffe9a800"), 0.08)
	tween.tween_property(streak, "scale", Vector3(0.35, 0.35, 1.0), 0.08)
	tween.chain().tween_callback(streak.queue_free)


func muzzle_flash(at: Vector3, direction: Vector3) -> void:
	if not is_inside_tree():
		return
	var menu := get_tree().get_first_node_in_group("session_menu")
	if menu and menu.get("reduced_flashes"):
		burst(at, Color("fff1c2"), 0.35)
		return
	var flash := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.09
	ball.height = 0.18
	ball.radial_segments = 8
	ball.rings = 4
	flash.mesh = ball
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	white.albedo_color = Color("fff6d8f2")
	white.emission_enabled = true
	white.emission = Color("ffd27a")
	white.emission_energy_multiplier = 3.4
	flash.material_override = white
	add_child(flash)
	flash.global_position = at + direction.normalized() * 0.12
	var pop := flash.create_tween().set_parallel(true)
	pop.tween_property(flash, "scale", Vector3.ONE * 2.6, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	pop.tween_property(white, "albedo_color", Color("fff6d800"), 0.1)
	pop.chain().tween_callback(flash.queue_free)
	var light := OmniLight3D.new()
	light.light_color = Color("ffcf8a")
	light.light_energy = 2.4
	light.omni_range = 4.5
	light.shadow_enabled = false
	add_child(light)
	light.global_position = at + direction.normalized() * 0.3
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.09)
	fade.tween_callback(light.queue_free)
	var wisp := CPUParticles3D.new()
	wisp.one_shot = true
	wisp.amount = 5
	wisp.lifetime = 0.25
	wisp.explosiveness = 0.9
	wisp.direction = direction.normalized()
	wisp.spread = 18
	wisp.initial_velocity_min = 1.2
	wisp.initial_velocity_max = 2.6
	wisp.gravity = Vector3.DOWN * 2.0
	var puff := SphereMesh.new()
	puff.radius = 0.035
	puff.height = 0.07
	puff.radial_segments = 5
	puff.rings = 2
	var smoke := StandardMaterial3D.new()
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke.albedo_color = Color("d8d2c4a0")
	puff.material = smoke
	wisp.mesh = puff
	add_child(wisp)
	wisp.global_position = at + direction.normalized() * 0.2
	wisp.finished.connect(wisp.queue_free)
	wisp.restart()

