extends RefCounted

const Catalog = preload("res://remake/weapon_catalog.gd")
const SERVER_LIBRARY_PATH := "user://custom_maps/published"
const MAX_MAPS := 24
const MAX_MAP_BYTES := 524288
const MAX_LIBRARY_BYTES := 2097152
const MAX_ENTRIES := 1000
const MAP_FLOOR_HEIGHT := 3.6
const MAP_FLOOR_COUNT := 3
const DEFAULT_WORKSTATION_ROWS := 2
const DEFAULT_WORKSTATION_COLUMNS := 4
const EXCLUDED_KINDS := [
	"helicopter_key", "cuck_chair", "helicopter_wreck", "rpg", "chainsaw",
	"felled_tree", "leaf_blower", "smoke_grenade", "explosive_grenade", "keycap", "vape_pen", "coffee",
]


static func load_server_library() -> Dictionary:
	var absolute_path := ProjectSettings.globalize_path(SERVER_LIBRARY_PATH)
	var make_error := DirAccess.make_dir_recursive_absolute(absolute_path)
	if make_error != OK and make_error != ERR_ALREADY_EXISTS:
		push_error("Unable to create custom map library: %s" % error_string(make_error))
		return {}
	var directory := DirAccess.open(SERVER_LIBRARY_PATH)
	if directory == null:
		push_error("Unable to open custom map library: %s" % SERVER_LIBRARY_PATH)
		return {}
	var files := directory.get_files()
	files.sort()
	var library := {}
	var library_bytes := 0
	for file_name: String in files:
		if not file_name.ends_with(".cfg"):
			continue
		if library.size() >= MAX_MAPS:
			push_error("Custom map library exceeds the %d-map limit." % MAX_MAPS)
			break
		var path := SERVER_LIBRARY_PATH.path_join(file_name)
		var file_bytes := _file_length(path)
		if file_bytes < 0 or file_bytes > MAX_MAP_BYTES:
			push_error("Ignoring custom map with invalid file size: %s" % path)
			continue
		if library_bytes + file_bytes > MAX_LIBRARY_BYTES:
			push_error("Custom map library exceeds the %d-byte limit." % MAX_LIBRARY_BYTES)
			break
		var map_data := _load_map(path)
		if map_data.is_empty():
			continue
		var slug := file_name.get_basename().to_snake_case()
		if slug.is_empty():
			push_error("Ignoring custom map with an empty filename: %s" % file_name)
			continue
		var map_id := "custom_" + slug
		if library.has(map_id):
			push_error("Ignoring duplicate custom map ID: %s" % map_id)
			continue
		map_data["id"] = map_id
		library[map_id] = map_data
		library_bytes += file_bytes
	return library


static func validate_map_data(data: Variant) -> String:
	if not data is Dictionary:
		return "Map data is not a dictionary."
	var map_name: Variant = data.get("name", "")
	var width: Variant = data.get("width", 0.0)
	var depth: Variant = data.get("depth", 0.0)
	var fixtures: Variant = data.get("fixtures", [])
	var structure: Variant = data.get("structure", [])
	if not map_name is String or map_name.strip_edges().is_empty() or map_name.length() > 64:
		return "Map name must contain 1 to 64 characters."
	if not _valid_number(width) or not _valid_number(depth) \
			or float(width) < 8.0 or float(width) > 100.0 \
			or float(depth) < 8.0 or float(depth) > 100.0:
		return "Map dimensions must be between 8 and 100 metres."
	if not fixtures is Array or not structure is Array \
			or fixtures.size() + structure.size() > MAX_ENTRIES:
		return "Map has an invalid or excessive number of pieces."
	var spawn_count := 0
	var stair_floors := [false, false]
	for fixture in fixtures:
		if not fixture is Dictionary:
			return "Map contains an invalid fixture."
		var kind: Variant = fixture.get("kind", "")
		var position: Variant = fixture.get("position")
		var yaw: Variant = fixture.get("yaw")
		if not kind is String or (kind != "spawn" and (kind not in Catalog.KINDS or kind in EXCLUDED_KINDS)):
			return "Map contains an unsupported fixture."
		if not _valid_map_position(position, float(width), float(depth)) \
				or not _valid_number(yaw):
			return "Fixture positions or rotations are invalid."
		var fixture_bounds: AABB
		if kind == "spawn":
			fixture_bounds = AABB(position + Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 1.7, 0.6))
		else:
			var local_bounds: AABB = Catalog.assembly_bounds(kind, Catalog.component_ids(kind))
			fixture_bounds = Transform3D(Basis(Vector3.UP, float(yaw)), position) * local_bounds
		if not _inside_bounds(fixture_bounds, float(width), float(depth)):
			return "Fixtures must fit inside the map boundary."
		if kind == "spawn":
			spawn_count += 1
	for piece in structure:
		if not piece is Dictionary:
			return "Map contains an invalid structure piece."
		var kind: Variant = piece.get("kind", "")
		var position: Variant = piece.get("position")
		var size: Variant = piece.get("size")
		var yaw: Variant = piece.get("yaw")
		if not kind is String or kind not in ["wall", "rail", "door", "stair"]:
			return "Map contains an unsupported structure piece."
		if not position is Vector3 or not position.is_finite() \
				or not size is Vector3 or not size.is_finite() \
				or minf(size.x, minf(size.y, size.z)) <= 0.0 \
				or not _valid_number(yaw):
			return "Structure positions, sizes, or rotations are invalid."
		var floor_bottom: float = position.y - size.y * 0.5
		var floor_index := roundi(floor_bottom / MAP_FLOOR_HEIGHT)
		if floor_index < 0 or floor_index >= MAP_FLOOR_COUNT \
				or absf(floor_bottom - floor_index * MAP_FLOOR_HEIGHT) > 0.05:
			return "Structure pieces must sit on a map floor."
		if kind == "stair" and floor_index >= MAP_FLOOR_COUNT - 1:
			return "Staircases must connect to a floor above."
		if kind == "stair":
			if absf(size.y - MAP_FLOOR_HEIGHT) > 0.05 or size.x < 1.4 or size.z < 2.0:
				return "Staircases must span a floor and be wide enough to walk on."
			stair_floors[floor_index] = true
		var half_width: float = absf(cos(float(yaw))) * size.x * 0.5 + absf(sin(float(yaw))) * size.z * 0.5
		var half_depth: float = absf(sin(float(yaw))) * size.x * 0.5 + absf(cos(float(yaw))) * size.z * 0.5
		if absf(position.x) + half_width > float(width) * 0.5 \
				or absf(position.z) + half_depth > float(depth) * 0.5:
			return "Structure pieces must fit inside the map boundary."
	if spawn_count < 2:
		return "Map needs at least two combat spawns."
	if not stair_floors[0] or not stair_floors[1]:
		return "Map needs a staircase connecting each floor."
	return ""


static func save_published_map(data: Dictionary, path: String) -> Error:
	var validation_error := validate_map_data(data)
	if not validation_error.is_empty():
		push_error("Cannot publish custom map: " + validation_error)
		return ERR_INVALID_DATA
	if FileAccess.file_exists(path):
		return ERR_ALREADY_EXISTS
	var directory_path := path.get_base_dir()
	var absolute_path := ProjectSettings.globalize_path(directory_path)
	var make_error := DirAccess.make_dir_recursive_absolute(absolute_path)
	if make_error != OK and make_error != ERR_ALREADY_EXISTS:
		return make_error
	var file := ConfigFile.new()
	file.set_value("map", "name", data.name.strip_edges())
	file.set_value("map", "width", float(data.width))
	file.set_value("map", "depth", float(data.depth))
	file.set_value("map", "fixtures", data.fixtures)
	file.set_value("map", "structure", data.structure)
	return file.save(path)


static func default_workstation_sites(width: float, depth: float) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	var first_x := -width * 0.5 + 1.3
	var last_x := width * 0.5 - 1.3
	var first_z := -depth * 0.5 + 1.3
	var last_z := depth * 0.5 - 1.3
	for row in DEFAULT_WORKSTATION_ROWS:
		var z := lerpf(first_z, last_z, float(row) / float(DEFAULT_WORKSTATION_ROWS - 1))
		var yaw := 0.0 if row == 0 else PI
		for column in DEFAULT_WORKSTATION_COLUMNS:
			var x := lerpf(first_x, last_x, float(column) / float(DEFAULT_WORKSTATION_COLUMNS - 1))
			sites.append({"position": Vector3(x, 0.0, z), "yaw": yaw})
	return sites


static func floor_sections(width: float, depth: float, floor_index: int,
		structure: Array) -> Array[Rect2]:
	var openings: Array[Rect2] = []
	for piece: Dictionary in structure:
		if piece.get("kind", "") != "stair":
			continue
		var floor_below := roundi((piece.position.y - piece.size.y * 0.5) / MAP_FLOOR_HEIGHT)
		if floor_below + 1 != floor_index:
			continue
		var yaw := float(piece.yaw)
		var rotation := Basis(Vector3.UP, yaw)
		var stair_end: Vector3 = piece.position + rotation * Vector3(0, 0, piece.size.z * 0.5 - 0.2)
		var opening_size := Vector2(piece.size.x + 0.8, 1.8)
		var opening := Transform3D(Basis(Vector3.UP, yaw), Vector3(stair_end.x, 0, stair_end.z)) \
			* AABB(Vector3(-opening_size.x * 0.5, 0, -opening_size.y * 0.5),
				Vector3(opening_size.x, 0, opening_size.y))
		openings.append(Rect2(Vector2(opening.position.x, opening.position.z),
			Vector2(opening.size.x, opening.size.z)))

	var x_marks: Array[float] = [-width * 0.5, width * 0.5]
	for opening: Rect2 in openings:
		x_marks.append(clampf(opening.position.x, -width * 0.5, width * 0.5))
		x_marks.append(clampf(opening.end.x, -width * 0.5, width * 0.5))
	x_marks.sort()
	var sections: Array[Rect2] = []
	for index in range(x_marks.size() - 1):
		var left := x_marks[index]
		var right := x_marks[index + 1]
		if right - left <= 0.01:
			continue
		var cuts: Array[Vector2] = []
		for opening: Rect2 in openings:
			if opening.position.x < right and opening.end.x > left:
				var start := maxf(-depth * 0.5, opening.position.y)
				var finish := minf(depth * 0.5, opening.end.y)
				if finish > start:
					cuts.append(Vector2(start, finish))
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var next_depth := -depth * 0.5
		for cut: Vector2 in cuts:
			if cut.x > next_depth:
				sections.append(Rect2(Vector2(left, next_depth), Vector2(right - left, cut.x - next_depth)))
			next_depth = maxf(next_depth, cut.y)
		if next_depth < depth * 0.5:
			sections.append(Rect2(Vector2(left, next_depth), Vector2(right - left, depth * 0.5 - next_depth)))
	return sections


static func _load_map(path: String) -> Dictionary:
	if _file_length(path) > MAX_MAP_BYTES:
		push_error("Ignoring custom map larger than %d bytes: %s" % [MAX_MAP_BYTES, path])
		return {}
	var file := ConfigFile.new()
	var error := file.load(path)
	if error != OK:
		push_error("Unable to load custom map %s: %s" % [path, error_string(error)])
		return {}
	var data := {
		"name": file.get_value("map", "name", ""),
		"width": file.get_value("map", "width", 0.0),
		"depth": file.get_value("map", "depth", 0.0),
		"fixtures": file.get_value("map", "fixtures", []),
		"structure": file.get_value("map", "structure", []),
	}
	var validation_error := validate_map_data(data)
	if not validation_error.is_empty():
		push_error("Ignoring invalid custom map %s: %s" % [path, validation_error])
		return {}
	return data


static func _file_length(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return -1
	var length := file.get_length()
	file.close()
	return length


static func _valid_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _valid_map_position(position: Variant, width: float, depth: float) -> bool:
	if not position is Vector3 or not position.is_finite():
		return false
	var floor_index := roundi(position.y / MAP_FLOOR_HEIGHT)
	return floor_index >= 0 and floor_index < MAP_FLOOR_COUNT \
			and absf(position.y - floor_index * MAP_FLOOR_HEIGHT) <= 0.05 \
			and absf(position.x) <= width * 0.5 and absf(position.z) <= depth * 0.5


static func _inside_bounds(bounds: AABB, width: float, depth: float) -> bool:
	return bounds.position.x >= -width * 0.5 and bounds.end.x <= width * 0.5 \
			and bounds.position.z >= -depth * 0.5 and bounds.end.z <= depth * 0.5
