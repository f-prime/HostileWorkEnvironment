extends SceneTree

const Catalog = preload("res://remake/weapon_catalog.gd")
const Scene = preload("res://remake/Rumble.tscn")
var game: Node
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("Atrium throws: " + message)


func check_parapet_caps() -> void:
	var caps: Array[Rect2] = []
	var art := RumbleArena.new()
	var footprints: Array[Rect2] = []
	for wall: Dictionary in RumbleArena.annex_architecture():
		if wall.kind == "parapet":
			art._build_annex_parapet(wall.position, wall.size, footprints)
	for pane: Transform3D in art._batches.get(RumbleArena.ANNEX_STEEL, []):
		var size := pane.basis.get_scale()
		if absf(size.y - 0.05) > 0.001 or absf(pane.origin.y - 4.415) > 0.001:
			continue
		var footprint := Vector2(size.x, size.z)
		var section := Rect2(Vector2(pane.origin.x, pane.origin.z) - footprint * 0.5, footprint)
		for previous in caps:
			var overlap := previous.intersection(section).size
			check(overlap.x < 0.001 or overlap.y < 0.001, "cap top faces do not overlap at corners")
		caps.append(section)
	check(caps.size() >= 6, "the mezzanine has visible cap sections")
	art.free()


func throw_toward_wall(actor: RumbleActor, kind: String, pitch: float) -> RumbleProjectile:
	actor.reset_at(Vector3(-11.05, 3.65, -4.0))
	actor.aim_yaw = -PI * 0.5
	actor.aim_pitch = pitch
	actor.camera.global_position = actor.position + Vector3.UP * 1.48
	actor.camera.look_at(actor.camera.global_position + actor.get_aim_direction())
	var prop: RumblePickup = game._new_pickup(kind, Catalog.component_ids(kind),
		Transform3D(Basis.IDENTITY, Vector3(-10.75, 3.70, -4.0)))
	game._take_hold(actor, prop)
	prop.drive_hold(prop.transform)
	game.attack_ready.erase(1)
	game.perform_action(1, "quick_throw", {"yaw": actor.aim_yaw, "pitch": pitch})
	var projectile: RumbleProjectile = game.projectiles.get(game.projectile_serial)
	game._release_hold(1, false)
	return projectile


func _run() -> void:
	game = Scene.instantiate()
	root.add_child(game)
	current_scene = game
	game.music = null
	game.audio.playback_enabled = false
	game._apply_private_options("annex", 0, false)
	game.set_physics_process(false)
	for frame in 4:
		await physics_frame
	check_parapet_caps()
	var actor: RumbleActor = game.actors[1]
	actor.camera.make_current()
	for kind: String in ["keyboard", "chair", "table"]:
		var shot := throw_toward_wall(actor, kind, 0.0)
		if is_instance_valid(shot):
			for frame in 5:
				await physics_frame
			check(is_instance_valid(shot) and shot.global_position.x > -9.65, "%s crosses the half-wall when aimed above it" % kind)
		else:
			check(false, "%s launches a projectile" % kind)
		if is_instance_valid(shot):
			game._remove_shot(shot)
	var blocked := throw_toward_wall(actor, "chair", -0.8)
	for frame in 5:
		await physics_frame
	check(is_instance_valid(blocked) and blocked.global_position.x < -9.9, "aiming into the wall still stops the throw")
	game.queue_free()
	await process_frame
	print("ATRIUM THROWS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures > 0))
