extends SceneTree

const Game = preload("res://remake/Rumble.tscn")
const Personnel = preload("res://remake/personnel.gd")
const Ballot = preload("res://remake/arena_ballot.gd")
const Splash = preload("res://remake/studio_splash.gd")
const Workshop = preload("res://tools/AnnexWorkshop.tscn")
const Arena = preload("res://remake/office_arena.gd")
const Layout = preload("res://tools/annex_layout.gd")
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
	game.ui._show_workstation_app("personnel")
	check(game.ui._personnel_editor._preview != null, "the CRT Personnel File has its own preview")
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
		if spawn.kind != "ceiling_light":
			built_kinds.append(str(spawn.kind))
	check(built_kinds == expected_kinds,
		"the multiplayer Atrium builds the bundled fixtures and pickup order")
	var state: Dictionary = game._snapshot()
	var snapshot: Dictionary = bytes_to_var(var_to_bytes(state))
	check(snapshot.map == "annex" and snapshot.map_votes.is_empty()
		and snapshot.actors[0].personnel[3] == 2, "arena and wardrobe survive snapshot encoding")
	check(Ballot.decide({1: "stay"}, "annex") == "annex", "an extension vote retains the current map")
	check(Ballot.MAPS.has(Ballot.decide({}, "annex")), "an empty ballot selects an available map")
	game.leave_session()
	check(game.map_id == "office" and game.actors.is_empty(), "leaving The Atrium safely restores the original lobby")
	game.queue_free()
	await process_frame
	var workshop = Workshop.instantiate()
	root.add_child(workshop)
	await process_frame
	var initial_fixtures: int = workshop._layout.size()
	workshop._kind.select(5)
	click_plan_at(workshop, Vector2(0, -5))
	check(workshop._layout.size() == initial_fixtures + 1 and workshop._on_floor(workshop._layout.back().position),
		"a ground click adds and displays a fixture on the schematic")
	workshop._toggle_floor()
	click_plan_at(workshop, Vector2(0, 0))
	check(workshop._layout.size() == initial_fixtures + 1, "the mezzanine editor rejects the open atrium")
	click_plan_at(workshop, Vector2(-2, -10))
	check(workshop._layout.size() == initial_fixtures + 2 and workshop._on_floor(workshop._layout.back().position),
		"a mezzanine click adds a visible fixture at the gallery height")
	await process_frame
	click_plan_at(workshop, Vector2(-2, -10))
	check(workshop._layout.size() == initial_fixtures + 2 and workshop._selected == initial_fixtures + 1,
		"clicking a mezzanine fixture selects it instead of placing a duplicate")
	workshop._fresh_layout()
	check(workshop._layout.size() == initial_fixtures and workshop._floor == 0.0,
		"Fresh Layout restores the default design in memory")
	workshop._set_structure_mode(true)
	workshop._toggle_floor()
	click_plan_at(workshop, Vector2(-10, -4))
	check(workshop._selected_structure >= 0 and workshop._architecture[workshop._selected_structure].kind == "parapet",
		"the mezzanine half-wall can be selected in structure mode")
	workshop._toggle_floor()
	drag_plan_to(workshop, Vector2(5, -15), Vector2(5.5, -15))
	var moved_index: int = workshop._selected_structure
	check(moved_index >= 0 and is_equal_approx(workshop._architecture[moved_index].position.x, 5.5),
		"dragging a default wall translates it on the half-metre grid")
	var save_path := "user://annex_test_%d.cfg" % OS.get_process_id()
	workshop._save(save_path)
	workshop._fresh_layout()
	check(is_equal_approx(workshop._architecture[moved_index].position.x, 5.0),
		"fresh layout also restores the original walls")
	workshop._load(save_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	check(is_equal_approx(workshop._architecture[moved_index].position.x, 5.5), "the moved wall survives save and load")
	workshop._start_walk()
	await physics_frame
	await physics_frame
	await process_frame
	check(workshop._world.validate_navigation() and workshop._eye.is_current(),
		"the editable blockout starts a first-person walk-through with valid routes")
	check(Layout.warnings(workshop._layout, workshop._architecture, workshop._world, true).is_empty(),
		"the walk-through layout has no fixture collisions or blocked routes")
	var space: PhysicsDirectSpaceState3D = workshop.get_world_3d().direct_space_state
	var moved_wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(4.5, 1.5, -15), Vector3(6, 1.5, -15), 1))
	check(not moved_wall.is_empty() and is_equal_approx(moved_wall.position.x, 5.41),
		"walking the layout uses the moved wall for collision")
	check(space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-11, 4.95, -4), Vector3(11, 4.95, 4), 1)).is_empty(),
		"the corner mezzanines retain a clear view across the atrium")
	for z in [-8.5, -4.0, 0.0, 1.8]:
		check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-11, 4, z), Vector3(-9, 4, z), 1)).is_empty(),
			"the mezzanine wall has no gaps along its exposed edge")
	var roof_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 7, 0), Vector3(0, 12, 0), 1))
	check(not roof_hit.is_empty() and roof_hit.position.y > 10, "the atrium has overhead glass at the full ceiling height")
	var arena: RumbleArena = workshop._world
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
	var walk = workshop._walk
	check(walk != null and is_instance_valid(walk), "the walk editor stays active for direct editing")
	walk.reset_to_saved()
	await physics_frame
	var before_place: int = workshop._layout.size()
	walk.selected_kind_index = Layout.TYPES.keys().find("plant")
	walk.rig.global_position = Vector3(0, 0.08, 7)
	walk.rig.rotation.y = 0.0
	walk.eye.rotation.x = 0.0
	await physics_frame
	await physics_frame
	walk.place_selected_kind()
	check(workshop._layout.size() == before_place + 1 and workshop._layout.back().kind == "plant",
		"the walk editor places a new fixture in front of the player")
	var placed_index: int = workshop._layout.size() - 1
	var placed_at: Vector3 = workshop._layout[placed_index].position
	walk.eye.rotation.x = -0.4
	await physics_frame
	await physics_frame
	walk.select_target()
	check(walk.selected_fixture == placed_index,
		"aiming at a placed fixture selects it in the walk editor")
	walk.eye.rotation.x = 0.0
	walk.move_selected_to(Vector3(2.0, placed_at.y, placed_at.z))
	check(is_equal_approx(workshop._layout[placed_index].position.x, 2.0)
		and is_equal_approx(workshop._layout[placed_index].position.z, placed_at.z),
		"the walk editor moves the selected fixture on the grid")
	var yaw_before: float = workshop._layout[placed_index].yaw
	walk.rotate_selection()
	check(not is_equal_approx(workshop._layout[placed_index].yaw, yaw_before),
		"the walk editor rotates the selected fixture")
	walk.undo()
	check(is_equal_approx(workshop._layout[placed_index].yaw, yaw_before),
		"Undo restores a rotated fixture")
	walk.redo()
	check(not is_equal_approx(workshop._layout[placed_index].yaw, yaw_before),
		"Redo reapplies a rotated fixture")
	walk.select_fixture(placed_index)
	walk.delete_selection()
	check(workshop._layout.size() == before_place, "the walk editor deletes the selected fixture")
	walk.undo()
	check(workshop._layout.size() == before_place + 1, "Undo restores a deleted fixture")
	var parapet_index := -1
	for i in workshop._architecture.size():
		if workshop._architecture[i].kind == "parapet":
			parapet_index = i
			break
	check(parapet_index >= 0, "the mezzanine half-walls are editable structure pieces")
	var parapet_size: Vector3 = workshop._architecture[parapet_index].size
	walk.select_structure(parapet_index)
	walk.rotate_selection()
	var rotated_size: Vector3 = workshop._architecture[parapet_index].size
	check(is_equal_approx(rotated_size.x, parapet_size.z) and is_equal_approx(rotated_size.z, parapet_size.x),
		"the walk editor rotates a selected wall or half-wall")
	walk.undo()
	check(workshop._architecture[parapet_index].size.is_equal_approx(parapet_size),
		"Undo restores a rotated structure piece")
	var walk_save := "user://annex_walk_%d.cfg" % OS.get_process_id()
	walk.save_to(walk_save)
	check(FileAccess.file_exists(walk_save), "the walk editor saves to a chosen layout file")
	workshop._fresh_layout()
	workshop._load(walk_save)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(walk_save))
	check(workshop._layout.size() == before_place + 1 and workshop._architecture.size() >= parapet_index,
		"a walk-editor save reloads its fixtures and structure")
	await workshop.validate_layout()
	check(workshop._warning.text.is_empty(),
		"the workshop Validate command accepts an edited layout with clear routes and collisions")
	workshop.queue_free()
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


func click_plan_at(workshop: Node3D, at: Vector2) -> void:
	drag_plan_to(workshop, at, at)


func drag_plan_to(workshop: Node3D, from: Vector2, to: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = workshop._map_point(from)
	click.global_position = click.position
	click.pressed = true
	root.push_input(click, true)
	if from != to:
		var drag := InputEventMouseMotion.new()
		drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		drag.position = workshop._map_point(to)
		drag.global_position = drag.position
		drag.relative = drag.position - click.position
		root.push_input(drag, true)
		click.position = drag.position
		click.global_position = drag.global_position
	click.pressed = false
	root.push_input(click, true)
