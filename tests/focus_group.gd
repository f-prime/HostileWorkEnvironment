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
	var hot: int = focus.index_at(actor.position)
	for x: float in [-1.99,1.99]:
		for z: float in [-1.99,1.99]:
			actor.reset_at(focus.center(hot)+Vector3(x,0,z))
			focus.move_hazard(game,0.016)
			check(actor.health == 0,"All four fire corners are lethal")
	check(focus.flames[hot].visible and focus.flames[hot].mesh.size == Vector3(4,3,4),"Flame footprint covers exactly one tile")
	focus.apply([focus.TANK,27.0,Vector3(1,-0.35,2),0.5])
	check(focus.water.visible and focus.tile_height(0) < -1.5,"Tank floods sunken floor")
	var island: Vector3 = focus.safe_sites()[0] + Vector3.RIGHT
	actor.reset_at(island)
	check(focus.at_launcher(actor.position),"Dry island has a harpoon station")
	game.perform_action(1,"harpoon")
	check(float(game.attack_ready.get(1,0)) > game._now(),"Island harpoon fires through combat input")
	var pool: Vector3 = focus.center(0)
	actor.set_pose(pool+Vector3.DOWN*1.6,0,0)
	focus.subject = pool + Vector3(1.8,-0.55,0)
	focus.step(game,0.05)
	check(actor.swimming and actor._wish_velocity({"move":Vector2.UP}).length() < 2,"Swimmers move slowly")
	check(focus.subject.x < pool.x+1.8,"Piranha pursues swimmer")
	focus.subject = pool
	focus.move_hazard(game,0.016)
	check(actor.health == 0,"Piranha contact is lethal")
	var saved: Array = game._snapshot().focus
	var baseline: Dictionary = game._snapshot()
	focus.reset()
	game._apply_snapshot(baseline,true)
	check(saved == focus.capture() and focus.subjects[focus.TANK].visible,"Late join restores tank and piranha")
	actor.reset_at(focus.center(1)+Vector3.DOWN*1.6)
	focus.elapsed = 4
	# From channel (0,2) to (1,0), the direct diagonal crosses dry (1,1).
	focus.subject = focus.center(16)+Vector3.DOWN*0.55
	for i in 240:
		focus.move_hazard(game,1.0/60)
		check(focus.tile_height(focus.index_at(focus.subject)) < -1,"Piranha stays in connected water")
		if actor.health == 0:
			break
	check(actor.health == 0,"Piranha reaches swimmer around dry island")
	var rival = game._spawn_actor(2,"Second panelist",false)
	actor.reset_at(focus.center(2)+Vector3.DOWN*1.6)
	rival.reset_at(focus.center(7)+Vector3.DOWN*1.6)
	var fork: Vector3 = focus.center(3)+Vector3.DOWN*0.55
	focus.subject = fork
	focus.move_hazard(game,0.1)
	check(focus.subject.x < fork.x,"Fish selects nearer swimmer over farther swimmer")
	actor.reset_at(focus.center(2))
	focus.subject = fork
	focus.move_hazard(game,0.1)
	check(focus.subject.x > fork.x,"Fish switches target when nearer player leaves water")
	rival.reset_at(Vector3(-8,0,8))
	actor.reset_at(Vector3(5,0.1,7))
	var before: Vector3 = actor.position
	var chair = game.pickups[3]
	chair.holder_id = 1
	var shot = game._spawn_shot(100,1,"chair","base",0,Transform3D(Basis.IDENTITY,Vector3.UP*2),Vector3.RIGHT*8)
	var desk = game.pickups[0]
	desk.position += Vector3.RIGHT*3
	focus.elapsed = 29.99
	focus.step(game,0.02)
	check(focus.mode == focus.WHITE and not focus.water and focus.subjects.is_empty() and focus.tile_height(0) == 0,"Boundary unloads tank")
	check(actor.position == before and chair.holder_id == 1 and not actor.at_workstation,"Intermission preserves position and carried chair")
	check(not game.pickups[focus.extra_supplies[0]].available,"Only desk sets return")
	check(desk.position.is_equal_approx(desk.home_position),"Displaced desk returns to the circle")
	check(game.projectiles[100] == shot and shot.velocity.x == 8,"Thrown furniture stays in flight")
	game._damage(actor,-99,5.0,Vector3.ZERO,"chair")
	check(actor.health == 95 and game.phase == "running","White interval keeps combat live")
	focus.step(game,9.9)
	var white_state: Array = game._snapshot().focus
	focus.reset()
	focus.apply(white_state)
	check(focus.mode == focus.WHITE and focus.signs[0].text.ends_with("1"),"Late join sees the remaining white countdown")
	focus.step(game,0.11)
	check(focus.mode >= 0 and actor.position == before,"Next scenario starts without moving the player")
	chair.holder_id = 0
	game.set_physics_process(false)
	game.set_process(false)
	for id: int in [focus.HELL,focus.BOXING,focus.STROBE]:
		focus.apply([id,PI*2 + PI/12,Vector3.ZERO,0.0])
		var at := Vector3.ZERO
		if id == focus.STROBE:
			focus.move_hazard(game,0.016)
			at = focus.subject
		elif id == focus.BOXING:
			check(focus.tile_height(27) > 0.7 and focus.ring.visible,"Ring rises above the floor")
			actor.reset_at(Vector3(1.55,0.8,0))
			await physics_frame
			await physics_frame
			focus.elapsed = 2*PI
			focus.move_hazard(game,0.016)
			check(actor.health > 0,"Nearby player outside the boxer mesh survives")
			at = Vector3.UP*0.8
		actor.reset_at(at)
		await physics_frame
		await physics_frame
		focus.move_hazard(game,0.016)
		check(actor.health == 0,"Lethal contact with %s" % focus.TITLES[id])
	game._switch_arena("office")
	check(game.arena.focus == null,"Map switch removes show")
	game.free()
	await process_frame
	await process_frame
	print("Focus Group: %d failures" % failures)
	quit(1 if failures else 0)
