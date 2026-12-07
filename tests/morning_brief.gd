extends SceneTree

const Game = preload("res://remake/Rumble.tscn")
const Personnel = preload("res://remake/personnel.gd")
const Ballot = preload("res://remake/arena_ballot.gd")
const Splash = preload("res://remake/studio_splash.gd")
const Arena = preload("res://remake/office_arena.gd")
const Actor = preload("res://remake/rumble_actor.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, what: String) -> void:
	if not condition:
		failures += 1
		push_error(what)


func run() -> void:
	var splash := Splash.new()
	var splash_done := [false]
	splash.finished.connect(func() -> void: splash_done[0] = true)
	root.add_child(splash)
	check(splash._art.texture == Splash.ART and splash._art.offset_bottom == 0,
		"the studio image fills the available area without a footer")
	splash._sequence.custom_step(1.0)
	check(is_equal_approx(splash._art.modulate.a, 0.5), "the studio image fades in")
	root.push_input(InputEventMouseMotion.new(), true)
	check(not splash_done[0], "mouse movement leaves the intro playing")
	splash._sequence.custom_step(10.0)
	check(splash_done[0], "the intro finishes automatically")
	await process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_Q
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_RIGHT_SHOULDER
	for event in [key, click, pad, InputEventScreenTouch.new()]:
		splash = Splash.new()
		root.add_child(splash)
		root.push_input(event, true)
		check(not splash.is_queued_for_deletion(), "%s release leaves the intro playing" % event.get_class())
		event.pressed = true
		root.push_input(event, true)
		check(splash.is_queued_for_deletion() and root.is_input_handled(), "%s skips the intro" % event.get_class())
		await process_frame
	var game = Game.instantiate()
	root.add_child(game)
	game.music = null
	game.audio.playback_enabled = false
	await physics_frame
	await physics_frame
	game.ui._open_lobby_personnel()
	check(game.ui._lobby_editor._preview != null, "Appearance shows a 3D character preview")
	var preview: RumbleActor = game.ui._lobby_editor._preview
	var face := preview._head.get_child(0) as MeshInstance3D
	check(face.mesh is BoxMesh and face.scale.x > preview._torso.scale.x
		and preview._head.get_parent() == preview._rig.bodies[2],
		"the preview uses the oversized block head attached to the physical rig")
	var bun_profile := Personnel.clean(null)
	bun_profile[0] = 2
	bun_profile[1] = 2
	bun_profile[3] = 2
	preview.set_personnel(bun_profile)
	preview._update_visibility()
	check(preview._haircuts[2].is_visible_in_tree() and not preview._haircuts[0].visible
		and not preview._ties[0].is_visible_in_tree(),
		"refreshing a visible actor preserves the bun and tieless outfit")
	game.ui._close_lobby_personnel()
	game._add_human(1, "Map Tester")
	game._begin_round()
	game._process(0.25)
	var actor: RumbleActor = game.actors[1]
	var kit = game.desk_kits[1]
	var quarter: int = game.round_number
	check(kit._clock.text == "00:45", "the physical clock shows 45 seconds")
	var smoke: Node3D = kit.items[kit.SMOKE_GRENADE]
	check(kit._clock.global_position.distance_to(smoke.global_position) > 0.5,
		"the smoke grenade is clear of the clock")
	game.ui._show_workstation_app("personnel")
	check(game.ui._personnel_editor._preview != null, "the CRT Personnel File has its own preview")
	var editor = game.ui._personnel_editor
	editor._section(true)
	check(is_instance_valid(editor._desk_preview) and editor._desk_preview.visible and not editor._preview.visible,
		"Desk Décor replaces the worker with a desk preview")
	var decor := Personnel.clean(null)
	decor[9] = 1
	decor[10] = 1
	decor[11] = 2
	editor.set_choices(decor)
	check(editor._desk_preview._finish.visible and editor._desk_preview._plate.visible and editor._desk_preview._accessories[1].visible,
		"Desk Décor previews the selected finish, nameplate, and accessory")
	editor._section(false)
	check(editor._preview.visible and not editor._desk_preview.visible, "Dress Code returns to the worker")
	game.ui._show_workstation_app("vote")
	check(game.ui._vote_buttons["stay"].visible and not game.ui._vote_buttons["office"].visible,
		"Stay Here is the single vote tile for the current map")
	var profile := Personnel.clean(null)
	profile[0] = 3
	profile[2] = 4
	profile[3] = 2
	profile[4] = 1
	profile[9] = 2
	profile[10] = 1
	profile[11] = 2
	game.perform_action(1, "personnel", {"round": quarter, "choices": profile})
	game._process(1.0)
	check(actor.personnel == profile and actor._torso.material_override == actor._jacket_cloth
		and not actor._ties[0].visible and not actor._haircuts[0].visible,
		"the authority applies the selected outfit to the actor")
	check(kit._clock.text == "00:44" and kit._finish.visible and kit._plate.visible and kit._accessories[1].visible,
		"the clock counts down and desk selections appear on the physical desk")
	profile[0] = 255
	check(Personnel.clean(profile)[0] == 0, "out-of-range appearances fall back to defaults")
	game.perform_action(1, "map_vote", {"round": quarter, "option": "random"})
	check(game.map_votes.get(1) == "random", "Random registers as a vote")
	game.perform_action(1, "map_vote", {"round": quarter, "option": "random"})
	check(not game.map_votes.has(1), "clicking a selected option retracts it")
	game.perform_action(1, "map_vote", {"round": quarter - 1, "option": "office"})
	check(not game.map_votes.has(1), "a delayed vote cannot change a later ballot")
	game.perform_action(1, "map_vote", {"round": quarter, "option": "annex"})
	game._process(game.remaining)
	check(game.map_id == "office" and game.next_map == "annex" and game.phase == "running",
		"the closing vote selects The Atrium for the next round only")
	check_health_tint(game.ui)
	game._finish_round()
	game._process(game.remaining)
	await physics_frame
	await physics_frame
	await process_frame
	check(game.phase == "setup" and game.map_id == "annex" and game.arena.workstation_chairs.size() >= 12,
		"the next Morning Brief opens in the voted arena with enough desks")
	check(game.arena.validate_navigation() and game.arena._stairs.size() == 4,
		"The Atrium has four working stair approaches and connected combat spawns")
	check(FileAccess.file_exists(Arena.ANNEX_LAYOUT_PATH), "the playable Atrium layout ships with the game")
	var bundle: Dictionary = Arena.bundled_annex_layout()
	check(not bundle.is_empty(), "the bundled Atrium layout loads and validates")
	var shipped_fixtures: Array = bundle.get("fixtures", [])
	var shipped_structure: Array = bundle.get("architecture", [])
	check(Arena.annex_defaults().size() == shipped_fixtures.size()
		and Arena.annex_architecture().size() == shipped_structure.size(),
		"the arena defaults come from the bundled Atrium layout")
	var expected_kinds: PackedStringArray = []
	for entry: Dictionary in shipped_fixtures:
		match entry.kind:
			"workstation":
				for kind in ["desk", "monitor", "keyboard", "chair"]:
					expected_kinds.append(kind)
			"combat_spawn", "filing_wall":
				pass
			_:
				expected_kinds.append(str(entry.kind))
	var built_kinds: PackedStringArray = []
	for spawn: Dictionary in game.arena.pickup_spawns:
		if spawn.kind not in ["ceiling_light", "apple", "sandwich", "coffee_machine", "coffee"]:
			built_kinds.append(str(spawn.kind))
	check(built_kinds == expected_kinds,
		"the multiplayer Atrium builds the bundled fixtures and pickup order")
	var state: Dictionary = game._snapshot()
	var snapshot: Dictionary = bytes_to_var(var_to_bytes(state))
	check(snapshot.map == "annex" and snapshot.map_votes.is_empty()
		and snapshot.actors[0].personnel[3] == 2, "arena and wardrobe survive snapshot encoding")
	check(Ballot.decide({1: "stay"}, "annex") == "annex", "an extension vote retains the current map")
	check(Ballot.MAPS.has(Ballot.decide({}, "annex")), "an empty ballot selects an available map")
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	check(space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-11, 4.95, -4), Vector3(11, 4.95, 4), 1)).is_empty(),
		"the corner mezzanines retain a clear view across the atrium")
	for z in [-8.5, -4.0, 0.0, 1.8]:
		check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-11, 4, z), Vector3(-9, 4, z), 1)).is_empty(),
			"the mezzanine wall has no gaps along its exposed edge")
	var roof_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 7, 0), Vector3(0, 12, 0), 1))
	check(not roof_hit.is_empty() and roof_hit.position.y > 10, "the atrium has overhead glass at the full ceiling height")
	var arena: RumbleArena = game.arena
	for side: float in [-1.0, 1.0]:
		var deck_route := arena.get_route(Vector3(side * 11, 3.6, 0), Vector3(side, 3.6, side * 10))
		var stays_upstairs := not deck_route.is_empty()
		for point: Vector3 in deck_route:
			stays_upstairs = stays_upstairs and is_equal_approx(point.y, 3.6)
		check(stays_upstairs, "each L has a continuous upstairs route through the bend")
	for room: Vector3 in [
		Vector3(-19.5, 0, -12.5), Vector3(-18, 0, -4.5), Vector3(-18, 0, 2),
		Vector3(-18, 0, 11), Vector3(18, 0, -12.5), Vector3(18, 0, -5),
		Vector3(17.5, 0, 5), Vector3(18, 0, 10), Vector3(-8, 0, -14),
		Vector3(-3.5, 0, -14), Vector3(12, 0, -14), Vector3(-12, 0, 14),
		Vector3(3.5, 0, 14), Vector3(8, 0, 14),
	]:
		check(not arena.get_route(Vector3(0, 0, 7), room).is_empty(),
			"the atrium has a route into %s" % arena.room_name(room))
	var jumper := Actor.new()
	root.add_child(jumper)
	jumper.reset_at(Vector3(-11.5, 3.6, -4))
	for i in range(20):
		jumper.simulate(1.0 / 60.0, {})
		await physics_frame
	for i in range(5):
		jumper.simulate(1.0 / 60.0, {"move": Vector2.RIGHT})
		await physics_frame
	for i in range(105):
		jumper.simulate(1.0 / 60.0, {"move": Vector2.RIGHT, "jump": i == 0})
		await physics_frame
	check(jumper.global_position.x > -9.65 and jumper.global_position.y < 1.0,
		"a normal multiplayer jump clears the solid half-wall and lands in the atrium: %s" % jumper.global_position)
	jumper.queue_free()
	game.leave_session()
	check(game.map_id == "office" and game.actors.is_empty(), "leaving The Atrium safely restores the original lobby")
	game.queue_free()
	await process_frame
	print("MORNING BRIEF: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(int(failures != 0))


func check_health_tint(ui: RumbleUI) -> void:
	var tint := ui._low_health_tint
	var previous_opacity := 0.0
	for tier: Vector2 in [Vector2(51.0, 0.30), Vector2(41.0, 0.40), Vector2(31.0, 0.50),
		Vector2(21.0, 0.60), Vector2(11.0, 0.72)]:
		var threshold := tier.x
		ui.update_hud({"health": threshold})
		check(is_equal_approx(tint.color.a, previous_opacity),
			"exactly %s%% health keeps the previous tint level" % threshold)
		ui.update_hud({"health": threshold - 0.1})
		check(tint.is_visible_in_tree() and is_equal_approx(tint.color.a, tier.y),
			"just below %s%% health applies the stronger edge tint" % threshold)
		previous_opacity = tier.y
	ui.update_hud({"health": 10.0})
	check(is_equal_approx(tint.color.a, 0.72) and tint.get_index() < ui._crosshair.get_index(),
		"critical health has the strongest tint behind the reticle")
	ui.update_hud({"health": 0.0})
	check(not tint.is_visible_in_tree(), "the tint clears on knockout")
	ui.update_hud({"health": 50.0})
	check(tint.is_visible_in_tree() and tint.color.a < previous_opacity,
		"recovering health brings back a lighter tint")
	ui.update_hud({"health": 51.0})
	check(not tint.is_visible_in_tree(), "healing to 51% clears the tint")
	ui.update_hud({})
