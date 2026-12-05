extends SceneTree

const Game = preload("res://remake/Rumble.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var game = Game.instantiate()
	root.add_child(game)
	game._switch_arena("focus_group")
	var focus = game.arena.focus
	for i in 5:
		await physics_frame
	check(focus.mode == -1 and game.arena.workstation_chairs.size() == 12,"White room has the full desk circle")
	check(game.arena.validate_navigation(),"Navigable desk arena")
	for i in game.arena.workstation_chairs.size():
		var chair: Vector3 = game.arena.workstation_chairs[i]
		var keyboard = game.pickups[game.arena.workstation_keyboards[i]]
		check((-keyboard.basis.z).dot(chair.direction_to(Vector3.ZERO)) > 0.99,"Desk faces center")
	if DisplayServer.get_name() != "headless":
		var camera := Camera3D.new()
		focus.add_child(camera)
		camera.position = Vector3(0,3.5,13)
		camera.look_at(Vector3.ZERO)
		camera.make_current()
		for scene in 5:
			focus.apply([scene,6.2,Vector3.ZERO,0.0])
			await RenderingServer.frame_post_draw
		focus.reset()
	var previous := -1
	for cycle in 3:
		var seen := {}
		for slot in 5:
			focus.advance()
			check(not seen.has(focus.mode) and previous != focus.mode,"Shuffle without repeats")
			seen[focus.mode] = true
			previous = focus.mode
	game.phase = "running"
	var actor = game._spawn_actor(1,"Panelist",false)
	focus.apply([focus.COLORS,6.1,Vector3.ZERO,0.0])
	var spawn: Vector3 = game._safe_spawn(1)
	check(focus.color_index(focus.index_at(spawn)) == focus.cue(),"Respawn on named color")
	actor.set_pose(spawn,0,0)
	actor.protected_until = 0
	focus.move_hazard(game,0.016)
	check(actor.health == 100,"Called color survives fire")
	actor.set_pose(focus.center((focus.index_at(spawn)+1)%64),0,0)
	focus.move_hazard(game,0.016)
	check(actor.health == 0,"Other color is lethal")
	focus.apply([focus.TANK,27.0,Vector3(1,-0.35,2),0.5])
	check(focus.water.visible and focus.tile_height(0) < -1.5,"Tank floods sunken floor")
	var island: Vector3 = focus.safe_sites()[0] + Vector3.RIGHT
	actor.reset_at(island)
	check(focus.at_launcher(actor.position),"Dry island has a harpoon station")
	game.perform_action(1,"harpoon")
	check(float(game.attack_ready.get(1,0)) > game._now(),"Island harpoon fires through combat input")
	var pool: Vector3 = focus.center(0)
	actor.set_pose(pool+Vector3.DOWN*1.6,0,0)
	focus.subject = actor.position + Vector3.RIGHT*2
	focus.step(game,0.05)
	check(actor.swimming and actor._wish_velocity({"move":Vector2.UP}).length() < 2,"Swimmers move slowly")
	check(focus.subject.x < pool.x+2,"Piranha pursues swimmer")
	focus.subject = pool
	focus.move_hazard(game,0.016)
	check(actor.health == 0,"Piranha contact is lethal")
	var saved: Array = game._snapshot().focus
	var baseline: Dictionary = game._snapshot()
	focus.reset()
	game._apply_snapshot(baseline,true)
	check(saved == focus.capture() and focus.subjects[focus.TANK].visible,"Late join restores tank and piranha")
	focus.elapsed = 29.99
	focus.step(game,0.02)
	check(focus.mode != focus.TANK and not focus.water.visible and focus.tile_height(0) == 0,"Boundary clears water and restores floor")
	for id: int in [focus.HELL,focus.BOXING,focus.STROBE]:
		focus.apply([id,PI*2 + PI/12,Vector3.ZERO,0.0])
		var at := Vector3.ZERO
		if id == focus.STROBE:
			focus.move_hazard(game,0.016)
			at = focus.subject
		elif id == focus.BOXING:
			check(focus.tile_height(27) > 0.7 and focus.ring.visible,"Ring rises above the floor")
			actor.reset_at(Vector3.UP*0.8)
			focus.elapsed = 2*PI
			focus.move_hazard(game,0.016)
			check(actor.health > 0,"Boxer contact between punches is safe")
			focus.elapsed += PI/12
		actor.reset_at(at)
		focus.move_hazard(game,0.016)
		check(actor.health == 0,"Lethal contact with %s" % focus.TITLES[id])
	game._switch_arena("office")
	check(game.arena.focus == null,"Map switch removes show")
	game.free()
	await process_frame
	await process_frame
	print("Focus Group: %d failures" % failures)
	quit(1 if failures else 0)
