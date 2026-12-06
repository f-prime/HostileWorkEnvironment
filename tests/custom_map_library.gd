extends SceneTree

const Arena = preload("res://remake/office_arena.gd")
const Ballot = preload("res://remake/arena_ballot.gd")
const MapLibrary = preload("res://remake/custom_map_library.gd")
const GameScene = preload("res://remake/Rumble.tscn")

var failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var map_data := {
		"name": "Library Test",
		"width": 32.0,
		"depth": 24.0,
		"fixtures": [
			{"kind": "spawn", "position": Vector3(-5, 0, 0), "yaw": 0.0},
			{"kind": "spawn", "position": Vector3(5, 0, 0), "yaw": PI},
		],
		"structure": [
			{"kind": "stair", "position": Vector3(-10, 1.8, 0), "size": Vector3(2.6, 3.6, 5), "yaw": 0.0},
			{"kind": "stair", "position": Vector3(10, 5.4, 0), "size": Vector3(2.6, 3.6, 5), "yaw": 0.0},
		],
	}
	check(MapLibrary.validate_map_data(map_data).is_empty(), "valid multi-floor map passes schema validation")
	var missing_stairs := map_data.duplicate(true)
	missing_stairs.structure.pop_back()
	check(not MapLibrary.validate_map_data(missing_stairs).is_empty(),
		"publishing requires a stair connection between both floor pairs")
	var stations: Array[Dictionary] = MapLibrary.default_workstation_sites(32, 24)
	check(stations.size() == 8, "custom maps receive setup and voting workstations")
	var ground_area := 0.0
	for section: Rect2 in MapLibrary.floor_sections(32, 24, 0, map_data.structure):
		ground_area += section.size.x * section.size.y
	var upper_area := 0.0
	for section: Rect2 in MapLibrary.floor_sections(32, 24, 1, map_data.structure):
		upper_area += section.size.x * section.size.y
	check(is_equal_approx(ground_area, 32.0 * 24.0) and upper_area < ground_area,
		"stair openings are cut into upper-floor geometry")

	var file_name := "test_%d_%d.cfg" % [OS.get_process_id(), Time.get_unix_time_from_system()]
	var path := MapLibrary.SERVER_LIBRARY_PATH.path_join(file_name)
	var save_error: Error = MapLibrary.save_published_map(map_data, path)
	check(save_error == OK, "valid map is saved to the published library")
	var loaded_library: Dictionary = MapLibrary.load_server_library()
	var map_id := "custom_" + file_name.get_basename()
	check(loaded_library.has(map_id), "published file is loaded under a stable custom map ID")
	var loaded_map: Dictionary = loaded_library.get(map_id, {})
	check(loaded_map.get("name", "") == map_data.name, "published map name survives file round-trip")

	var map_names := {map_id: map_data.name}
	var counts: Dictionary = Ballot.tally({1: map_id}, map_names)
	check(counts.get(map_id, 0) == 1, "custom map receives votes in the ballot tally")
	check(Ballot.decide({1: map_id}, "office", map_names) == map_id,
		"custom map can win the round ballot")
	check(Ballot.decide({1: "stay"}, map_id, map_names) == map_id,
		"stay vote preserves a custom current map")

	var arena := Arena.new()
	arena.map_id = map_id
	arena.custom_map = map_data
	root.add_child(arena)
	for _frame in 3:
		await physics_frame
	check(arena.spawn_points.size() == 2, "runtime arena uses authored combat spawns")
	check(arena.workstation_chairs.size() == stations.size(),
		"runtime arena creates map-vote workstations")
	check(arena.navigation_ready, "custom arena builds navigation")
	var ground_node := arena._nearest(arena.spawn_points[0])
	var top_floor_node := arena._nearest(Vector3(10, 7.2, 0))
	check(ground_node >= 0 and top_floor_node >= 0
			and not arena._graph.get_id_path(ground_node, top_floor_node).is_empty(),
		"custom stair links connect navigation across all three floors (nodes %d, %d; chains %s)"
		% [ground_node, top_floor_node, str(arena._stairs)])
	var room := arena.room_name(Vector3(0, 3.6, 0))
	check(room == "Library Test / FLOOR 2",
		"custom arena reports its map name and floor: " + room)
	arena.free()
	var game: Node = GameScene.instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.ui.private_session_requested.emit()
	var options: OptionButton = game.menu._private_map
	for index in options.item_count:
		if options.get_item_metadata(index) == map_id:
			options.select(index)
			break
	game.menu._private_apply.pressed.emit()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for _frame in 3:
		await physics_frame
	check(game.private_session and game.map_id == map_id and game.arena.navigation_ready,
		"Private Session can load and navigate a locally published map")
	game.queue_free()
	await process_frame
	print("CUSTOM MAP LIBRARY: %s (%d failures)" % [
		"PASS" if failures.is_empty() else "FAIL", failures.size()])
	quit(0 if failures.is_empty() else 1)


func check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
		push_error("FAIL: " + label)
