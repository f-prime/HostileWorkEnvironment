extends SceneTree

const Game = preload("res://remake/Rumble.tscn")
var errors := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)

func run() -> void:
	var game = Game.instantiate()
	root.add_child(game)
	game._switch_arena("junkyard")
	for i in 5:
		await physics_frame
	var crane = game.crane
	check(game.arena.validate_navigation(),"Every junkyard start connects to a playable route")
	game.phase = "running"
	var driver = game._spawn_actor(1,"Driver",false)
	var rival = game._spawn_actor(2,"Mechanic",false)
	var tested := {}
	for prop: RumblePickup in game.pickups.values():
		if not prop.kind.begins_with("yard_") or tested.has(prop.kind):
			continue
		driver.set_pose(prop.position+Vector3.BACK*2.25,0,-0.25)
		game.perform_action(1,"pickup",{"id":prop.pickup_id})
		check(prop.holder_id == 1,"Player can take "+prop.kind)
		if prop.kind == "yard_heap":
			game.perform_action(1,"quick_throw")
			var thrown := false
			for shot: RumbleProjectile in game.projectiles.values():
				if shot.kind == prop.kind and shot.owner_id == 1:
					thrown = true
			check(thrown,"Attack throws the whole scrap heap")
		else:
			game._release_hold(1,false)
		tested[prop.kind] = true
	check(tested.size() == 6,"Every salvage type exercised")
	driver.set_pose(crane.BASE + Vector3.RIGHT * 2.45, 0, 0)
	check(crane.prompt(driver) == "locked", "The far side of the cab is an interaction point")
	game.perform_action(1,"crane_interact")
	check(crane.pilot == 0,"Cab starts locked")
	game.active_round_play = 60
	crane.step(0.05)
	driver.set_pose(crane.DISPATCH,0,0)
	rival.set_pose(crane.DISPATCH,0,0)
	game.perform_action(2,"crane_interact")
	game.perform_action(1,"crane_interact")
	check(crane.carrier == 2,"Exactly one player wins a contested key")
	rival.health = 0
	crane.step(0.05)
	game.perform_action(1,"crane_interact")
	check(crane.carrier == 1,"A fallen key carrier drops the key")
	driver.set_pose(crane.BASE + Vector3.RIGHT * 2.45, 0, 0)
	check(crane.prompt(driver) == "board", "The key carrier can enter from the far side of the cab")
	game.perform_action(1,"crane_interact")
	driver.health = 65.0
	driver.protected_until = 0.0
	driver.camera.cull_mask = 0
	driver._process(1.0 / 60.0)
	check(driver.camera.current and driver.camera.cull_mask == driver._normal_cull_mask
		and driver.camera.global_position.is_equal_approx(driver.position + Vector3.UP * 1.53),
		"Boarding restores the first-person view from the cab")
	game._update_local_ui(0.0)
	check(game.ui._health_bar.value == 300.0 and game.ui._status.text == "CRANE"
		and not game.ui._health.visible, "The cab shows a crane health bar without numeric HP")
	check(not game._can_damage(driver, 2), "The seated pilot is protected by the crane")
	game.perform_action(1,"crane_toggle")
	var car: RumblePickup = game.pickups.get(crane.load_id)
	check(crane.pilot == 1 and car != null and car.kind == "yard_car","Key unlocks cab; magnet lifts first car")
	if not car:
		quit(1)
		return
	var car_id := car.pickup_id
	game.commands[1] = {"move":Vector2.RIGHT}
	rival.health = 100
	rival.protected_until = 0
	rival.set_pose(car.position+Vector3.UP*0.6,0,0)
	crane.step(0.05)
	check(rival.health < 100 and crane.yaw != 0,"Rotating load hits opponent")
	var reach: float = crane.reach
	game.commands[1] = {"move": Vector2.UP}
	crane.step(0.05)
	check(crane.reach > reach, "Forward movement extends the boom")
	game.commands[1] = {"move": Vector2.DOWN}
	crane.step(0.05)
	check(is_equal_approx(crane.reach, reach), "Backward movement retracts the boom")
	game.perform_action(1,"crane_toggle")
	check(crane.load_id == -1 and car.wind_owner == 1 and not car.freeze,"Released shell is launched with operator credit")
	game.perform_action(1,"crane_toggle")
	var state: Dictionary = game._snapshot().crane
	crane.apply(state)
	check(crane.pilot == 1 and crane.load_id == car_id,"Occupied crane and load round-trip in match snapshot")
	var panel: Node = crane.arm_body
	var shot = game._spawn_shot(100,2,"chair","base",0,Transform3D.IDENTITY,Vector3.RIGHT*8)
	game._shot_contact(shot,panel,panel.global_position,Vector3.UP)
	check(crane.hp < crane.MAX_HP and crane.hp > 0,"Thrown furniture chips the boom")
	var damaged_hp: float = crane.hp
	var chassis: Node3D = crane.get_child(0)
	for id in range(101, 104):
		var rocket = game._spawn_shot(id,2,"rpg","memo",0,Transform3D.IDENTITY,Vector3.RIGHT*48)
		game._shot_contact(rocket,chassis,crane.BASE + Vector3.UP * 1.6,Vector3.UP)
		if id == 101:
			game._update_local_ui(0.0)
			check(is_equal_approx(crane.hp, damaged_hp - 120.0) and is_equal_approx(game.ui._health_bar.value, crane.hp)
				and driver.piloting and driver.health == 65.0, "A direct rocket damages the crane once and updates the bar")
	check(crane.hp == 0 and not driver.piloting and crane.load_id == -1 and driver.health == 65.0,
		"Zero crane HP ejects the protected operator and releases the load")
	driver._process(1.0 / 60.0)
	game._update_local_ui(0.0)
	check(game.ui._health.visible and game.ui._health_bar.value == 65.0 and game._can_damage(driver, 2)
		and driver._eye_history, "Ejection restores personal health, vulnerability, and camera clearance")
	game.perform_action(1,"crane_interact")
	check(crane.pilot == 0,"Wreck cannot be boarded")
	game._reset_round_world()
	check(not crane.key.visible and not crane.unlocked and crane.hp == crane.MAX_HP and car.position == car.home_position,"New round restores the objective")
	game.free()
	for i in 3:
		await process_frame
	print("DORIS'S JUNK YARD: ", "PASS" if not errors else "FAIL")
	quit(1 if errors else 0)
