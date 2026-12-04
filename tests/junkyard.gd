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
	driver.set_pose(crane.ENTRY,0,0)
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
	driver.set_pose(crane.ENTRY,0,0)
	game.perform_action(1,"crane_interact")
	game.perform_action(1,"crane_toggle")
	check(crane.pilot == 1 and crane.load_id == 0,"Key unlocks cab; magnet lifts first car")
	game.commands[1] = {"move":Vector2.RIGHT}
	rival.health = 100
	rival.protected_until = 0
	rival.set_pose(crane.HOMES[0],0,0)
	crane.step(0.05)
	check(rival.health < 100 and crane.yaw != 0,"Rotating load hits opponent")
	game.perform_action(1,"crane_toggle")
	check(crane.load_id == -1 and crane.loads[0].linear_velocity.length()>1,"Released shell retains swing momentum")
	game.perform_action(1,"crane_toggle")
	var state: Dictionary = game._snapshot().crane
	crane.apply(state)
	check(crane.pilot == 1 and crane.load_id == 0,"Occupied crane and load round-trip in match snapshot")
	var panel: Node = crane.arm_body
	var shot = game._spawn_shot(100,2,"chair","base",0,Transform3D.IDENTITY,Vector3.RIGHT*8)
	game._shot_contact(shot,panel,panel.global_position,Vector3.UP)
	check(crane.hp < 120 and crane.hp > 0,"Thrown furniture chips the boom")
	var rocket = game._spawn_shot(101,2,"rpg","memo",0,Transform3D.IDENTITY,Vector3.RIGHT*48)
	game._shot_contact(rocket,panel,panel.global_position,Vector3.UP)
	check(crane.hp == 0 and not driver.piloting and crane.load_id == -1,"Rocket breaks crane and releases operator and load")
	game.perform_action(1,"crane_interact")
	check(crane.pilot == 0,"Wreck cannot be boarded")
	crane.reset()
	check(not crane.key.visible and not crane.unlocked and crane.hp == 120 and crane.loads[0].position == crane.HOMES[0],"New round restores the objective")
	game.free()
	for i in 3:
		await process_frame
	print("DORIS'S JUNK YARD: ", "PASS" if not errors else "FAIL")
	quit(1 if errors else 0)
