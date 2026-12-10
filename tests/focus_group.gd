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
	game.audio.playback_enabled = false
	game.music = null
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
		for scene in focus.SCENES:
			focus.apply([scene,6.2,Vector3.ZERO,0.0,300.0])
			await RenderingServer.frame_post_draw
		# Sample the same wall tile between beats without the player's HUD.
		var view := SubViewport.new()
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		view.world_3d = focus.get_world_3d()
		view.size = Vector2i(64,64)
		focus.add_child(view)
		var wall_camera := Camera3D.new()
		view.add_child(wall_camera)
		wall_camera.position = Vector3(0.21,8.61,-15)
		game.set_physics_process(false)
		focus.apply([focus.STROBE,6.2,Vector3.ZERO,0.0,300.0])
		for reduced: bool in [false,true]:
			var samples: Array[Color] = []
			for clock: float in [6.2,6.4]:
				focus.screens.set_shader_parameter("gentle",reduced)
				focus.screens.set_shader_parameter("clock",clock)
				await RenderingServer.frame_post_draw
				samples.append(view.get_texture().get_image().get_pixel(32,32))
			check(samples[0].s > 0.25,"Disco wall uses colored hallway tiles")
			check((absf(samples[0].h-samples[1].h) < 0.03) == reduced,"Tile changes hue on the beat unless flashes are reduced")
		view.free()
		game.set_physics_process(true)
		focus.reset()
	var previous := -1
	for cycle in 3:
		var seen := {}
		for slot in focus.SCENES.size():
			focus.advance()
			check(not seen.has(focus.mode) and previous != focus.mode,"Shuffle without repeats")
			seen[focus.mode] = true
			previous = focus.mode
	game.phase = "running"
	var actor = game._spawn_actor(1,"Panelist",false)
	check(focus.SCENES.size() == 5,"Five scenarios before reshuffle")
	for scene in focus.SCENES:
		focus.apply([scene,6.0,focus.center(0),0.0,300.0])
		check(focus.signs[0].text == focus.TITLES[scene] and focus.health_bars[0].visible
			and focus.health_fills[0].visible and focus.health_fills[0].scale.x == focus.HEALTH_BAR_WIDTH,
			"Each encounter starts with a full health bar and a boss name")
		game._focus_supplies(false)
		var kinds := {}
		for prop: RumblePickup in game.pickups.values():
			if prop.has_meta("focus_prop") or (prop.available and focus.stage_supplies.get(prop.pickup_id,-1) == scene and prop.kind != "chair"):
				kinds[prop.kind] = true
				check(prop.available and prop.ammo > 0 and prop.kind in focus.PROPS[scene],"Usable scenario pickup")
		check(kinds.size() == focus.PROPS[scene].size(),"All themed props spawned")
		if scene == focus.BOXING:
			var seats := 0
			for prop: RumblePickup in game.pickups.values():
				if prop.available and focus.stage_supplies.get(prop.pickup_id,-1) == scene:
					seats += 1
			check(seats >= 36,"Boxing has rows of throwable audience chairs")
		var points: int = actor.score
		var kind: String = focus.PROPS[scene][0]
		var missile = game._spawn_shot(10,1,kind,WeaponCatalog.component_ids(kind)[0],1,Transform3D.IDENTITY,Vector3.RIGHT*12)
		game._shot_contact(missile,focus.boss_body,focus.subject,Vector3.UP)
		check(focus.hp == 300-missile.damage and not missile.armed,"Thrown themed prop damages boss once")
		game._remove_shot(missile)
		var state: Array = focus.capture()
		focus.reset()
		focus.apply(state)
		check(focus.hp == state[4],"Boss damage survives snapshot")
		for fill: MeshInstance3D in focus.health_fills:
			check(is_equal_approx(fill.scale.x / focus.HEALTH_BAR_WIDTH, focus.hp / focus.MAX_HP),
				"Replicated damage reduces the bar on each wall")
		game._hit_focus_boss(focus.boss_body,1,300)
		game._hit_focus_boss(focus.boss_body,1,300)
		check(actor.score == points + 300 and not focus.subjects[scene].visible and not focus.boss_body.collision_layer,"Boss KO removes hazard and awards 300 points")
		check(focus.health_bars[0].visible and not focus.health_fills[0].visible, "Defeated boss leaves an empty bar")
		game._focus_supplies(true)
	focus.apply([focus.WHITE, 2.0, Vector3.ZERO, 0.0, 0.0])
	check(not focus.health_bars[0].visible and not focus.health_fills[0].visible
		and focus.signs[0].text == "Next Idea in:" and focus.numbers[0].text == "8",
		"The countdown replaces the boss bar between encounters")
	focus.apply([focus.TANK,27.0,Vector3(1,-0.35,2),0.5,300.0])
	check(focus.water.visible and focus.tile_height(0) < -1.5,"Tank floods sunken floor")
	check(focus.islands.has(9) and not focus.islands.has(0),"Sand and palms only decorate islands")
	var island: Vector3 = focus.safe_sites()[0] + Vector3.RIGHT
	actor.reset_at(island)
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
	check(focus.mode == focus.WHITE and focus.signs[0].text == "Next Idea in:" and focus.numbers[0].text == "1","Late join sees the two-line countdown")
	focus.step(game,0.11)
	check(focus.mode >= 0 and actor.position == before,"Next scenario starts without moving the player")
	chair.holder_id = 0
	game.set_physics_process(false)
	game.set_process(false)
	focus.apply([focus.HELL,6.0,Vector3.ZERO,0.0,300.0])
	game._focus_supplies(false)
	actor.reset_at(Vector3(0,0.05,3))
	actor.set_pose(actor.position,0,0)
	var skull: RumblePickup
	for prop: RumblePickup in game.pickups.values():
		if prop.kind == "skull" and prop.available:
			skull = prop
			break
	if skull:
		skull.reset_home(Transform3D(Basis.IDENTITY,actor.interaction_eye()+Vector3.FORWARD),WeaponCatalog.component_ids("skull"))
		await physics_frame
		await physics_frame
		game.perform_action(1,"pickup",{"id":skull.pickup_id})
		check(actor.weapon_kind == "skull","Player can pick up the skull")
		game.perform_action(1,"quick_throw",{"yaw":0.0,"pitch":0.0})
		for i in 30:
			await physics_frame
			if focus.hp < 300:
				break
		check(focus.hp < 300 and actor.weapon_kind.is_empty(),"Thrown skull physically strikes the Reaper")
	else:
		check(false,"Hell supplies include a skull")
	for id: int in [focus.HELL,focus.BOXING,focus.PLAY,focus.STROBE]:
		focus.apply([id,PI*2 + PI/12,Vector3.ZERO,0.0,300.0])
		var at := Vector3.ZERO
		if id == focus.STROBE:
			focus.elapsed = 4.99
			focus.move_hazard(game,0.016)
			check(focus.subject.is_equal_approx(Vector3.UP*5),"Ball hangs at center for five seconds")
			focus.elapsed = 5.5
			focus.move_hazard(game,0.016)
			check(focus.subject.y > 0 and focus.subject.y < 5 and focus.subject.x == 0,"Ball drops before rolling")
			focus.elapsed = 6.6
			focus.move_hazard(game,0.016)
			at = focus.subject+Vector3(0,0,0.6)
			actor.simulation_enabled = true
			desk.position = focus.subject
			desk.set_available(true)
		elif id == focus.PLAY:
			await physics_frame
			await physics_frame
			var baby: Node3D = focus.subjects[focus.PLAY]
			check(baby.get_node("Head").mesh is BoxMesh and baby.get_node("Torso").mesh is BoxMesh
				and baby.get_node("Diaper").mesh is BoxMesh and baby.get_node("Pacifier").mesh is BoxMesh,
				"The crawling baby uses the employees' blocky style with recognizable baby details")
			var head: MeshInstance3D = baby.get_node("Head")
			var head_collider: CollisionShape3D = focus.boss_body.get_child(head.get_index())
			var sphere := SphereMesh.new()
			sphere.radial_segments = 14
			sphere.rings = 8
			var original_points := sphere.get_faces()
			for index in original_points.size():
				original_points[index] *= Vector3(1.21, 1.24, 1.07)
			check(focus.touch_shapes.size() == 13 and head_collider.position == Vector3(0, 1.51, -0.91)
				and head_collider.shape.points == original_points, "The blocky model preserves the original boss hitboxes")
			var limbs := 0
			for part: MeshInstance3D in baby.get_children():
				if not part.has_meta("crawl_phase"):
					continue
				var collision: CollisionShape3D = focus.boss_body.get_child(part.get_index())
				if part.mesh is BoxMesh and collision.position.is_equal_approx(part.position):
					limbs += 1
			check(limbs == 4, "All four blocky limbs crawl with their original collision poses")
			actor.reset_at(Vector3(0,0.65,0))
			actor.play_surface = focus.surface_under(actor.position)
			check(actor.play_surface == "bounce" and actor._jump_speed() > 10,"Inflatable bed boosts jump")
			var slide_at := Vector3(5.6,1.05,0)
			actor.play_surface = focus.surface_under(slide_at)
			check(actor.play_surface == "slide" and actor._wish_velocity({}).z > 6,"Slide carries players toward pit")
			check(focus.terrain_y(Vector3(5.6,0,-5)) > 2,"Castle has a climbable platform")
			at = Vector3(0,0.65,0)
		elif id == focus.BOXING:
			check(focus.tile_height(27) > 1.5 and focus.ring.visible,"Elevated ring")
			actor.reset_at(Vector3(1.55,1.7,0))
			await physics_frame
			await physics_frame
			focus.elapsed = 2*PI
			focus.move_hazard(game,0.016)
			check(actor.health > 0,"Nearby player outside the boxer mesh survives")
			for side in 4:
				var stair := Vector3(2.9,0,5.46).rotated(Vector3.UP,side*PI/2)
				check(absf(focus.terrain_y(stair)-0.825) < 0.12,"Usable corner stair")
			at = Vector3.UP*1.7
		elif id == focus.HELL:
			await physics_frame
			await physics_frame
			at.y = focus.terrain_y(Vector3.ZERO)
			check(at.y < -1.0 and focus.terrain_y(Vector3(0,0,6)) > at.y,"Shallow pit with sloped exit")
		actor.reset_at(at)
		await physics_frame
		await physics_frame
		focus.move_hazard(game,0.016)
		if id == focus.STROBE:
			check(not desk.available,"Mirror ball destroys furniture in its path")
			check(actor.health > 0 and actor._rig.gust_time > 0,"Ball launches player alive")
			for i in 75:
				await physics_frame
				game._check_gust_crash(actor,1.0/60)
				if actor.health <= 0:
					break
		check(actor.health == 0,"Lethal contact with %s" % focus.TITLES[id])
	game._switch_arena("office")
	check(game.arena.focus == null,"Map switch removes show")
	game.free()
	await process_frame
	await process_frame
	print("Focus Group: %d failures" % failures)
	quit(1 if failures else 0)
