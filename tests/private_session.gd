extends SceneTree

const Scene = preload("res://remake/Rumble.tscn")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error("Private Session: " + message)


func _run() -> void:
	var game = Scene.instantiate()
	root.add_child(game)
	current_scene = game
	await physics_frame
	game.ui.private_session_requested.emit()
	var menu = game.menu
	check(menu.is_open and menu._private_options.visible, "the main menu opens the private game options")
	menu._private_apply.pressed.emit()
	var actor: RumbleActor = game.actors.get(1)
	var arena: RumbleArena = game.arena
	check(game.phase == "running" and game.desk_kits.is_empty() and game.private_session,
		"the session starts in combat without Morning Brief")
	check(game.actors.size() == 1 and actor != null and actor.weapon_kind.is_empty(),
		"the default session spawns one player and no bots or starter equipment")
	check(game.multiplayer.multiplayer_peer is OfflineMultiplayerPeer and not menu.is_open,
		"starting resumes play without a network connection")
	game._process(300.0)
	check(game.phase == "running" and not game.ui._clock.visible, "private play has no round countdown")
	await physics_frame
	await physics_frame
	check(not is_instance_valid(game.floor_manager), "zero-bot play does not spawn a Floor Manager")

	menu.open_menu()
	menu._private_button.pressed.emit()
	menu._private_bots.select(7)
	menu._private_apply.pressed.emit()
	check(game.actors.size() == 8 and game.brains.size() == 7, "all seven bots can join the active map")
	check(game.actors[1] == actor and game.arena == arena, "adding bots preserves the map and player")
	menu._private_button.pressed.emit()
	check(menu._private_bots.selected == 7, "reopening options reflects the current count")
	menu._private_bots.select(2)
	var maps: OptionButton = menu._private_map
	for index in maps.item_count:
		if maps.get_item_metadata(index) == "annex":
			maps.select(index)
			break
	menu._private_apply.pressed.emit()
	check(game.map_id == "annex" and game.phase == "running" and game.desk_kits.is_empty(),
		"changing to The Atrium goes straight into play")
	check(game.actors.size() == 3 and not game.pickups.is_empty(), "switching maps loads new props and the selected roster")
	game.actors[1].score = 12
	menu._private_button.pressed.emit()
	menu._private_restart.pressed.emit()
	check(game.map_id == "annex" and game.actors[1].score == 0 and game.actors.size() == 3,
		"restarting reloads the current map and keeps its chosen roster")
	menu._private_button.pressed.emit()
	menu._private_bots.select(0)
	menu._private_apply.pressed.emit()
	check(game.actors.size() == 1 and game.brains.is_empty(), "the live roster can shrink back to zero bots")
	for map_id in ["focus_group", "junkyard"]:
		game._apply_private_options(map_id, 0, false)
		await physics_frame
		await physics_frame
		check(game.map_id == map_id and game.phase == "running" and game.actors.size() == 1,
			"%s also loads directly into solo play" % map_id)
	game.leave_session()
	check(game.phase == "lobby" and not game.private_session and game.actors.is_empty()
		and not menu._private_button.visible, "leaving restores the regular lobby")

	game._add_human(1, "Public Tester")
	game._begin_round()
	check(game.phase == "setup" and game.desk_kits.has(1) and game.brains.size() == game.MIN_ENTITIES - 1,
		"ordinary games still use Morning Brief and the automatic roster")
	var bot: RumbleActor = game.actors[-1]
	bot.reset_at(Vector3(0, 50, 0))
	var origin := bot.interaction_eye()
	var prop = game.pickups.values().front()
	bot.is_bot = false
	var exact: Vector3 = game._throw_direction(bot, prop, origin, Vector3.FORWARD)
	check(exact.is_equal_approx(Vector3.FORWARD), "human aim is unchanged")
	bot.is_bot = true
	var max_error := 0.0
	for sample in 16:
		var launch: Vector3 = game._throw_direction(bot, prop, origin, Vector3.FORWARD)
		max_error = maxf(max_error, launch.angle_to(exact))
	check(max_error > deg_to_rad(2.0) and max_error <= game.BOT_THROW_SPREAD + 0.001,
		"public bot throws vary within the intended angular spread")
	game.queue_free()
	await process_frame
	print("PRIVATE SESSION: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures > 0))
