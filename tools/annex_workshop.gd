extends Node3D

const Arena = preload("res://remake/office_arena.gd")
const Layout = preload("res://tools/annex_layout.gd")
const WalkEditor = preload("res://tools/annex_walk_editor.gd")
const SAVE_PATH := "user://annex_layout.cfg"
const TYPES := Layout.TYPES
const GRID := Layout.GRID

var _layout := Arena.annex_defaults()
var _architecture := Arena.annex_architecture()
var _footprints: Dictionary[String, Vector2] = {}
var _selected := -1
var _selected_structure := -1
var _edit_structure := false
var _drag_origin := Vector2.ZERO
var _structure_origin := Vector3.ZERO
var _floor := 0.0
var _dragging := false
var _show_routes := true
var _plan := Control.new()
var _toolbar := VBoxContainer.new()
var _kind := OptionButton.new()
var _floor_button := Button.new()
var _structure_button := CheckButton.new()
var _status := Label.new()
var _warning := Label.new()
var _save_dialog: FileDialog
var _world: RumbleArena
var _walk: Node
var _eye: Camera3D
var _saved_layout: Array = []
var _saved_architecture: Array = []


func _ready() -> void:
	get_window().title = "The Atrium — Blockout Workshop"
	var overlay := CanvasLayer.new()
	add_child(overlay)
	overlay.add_child(_plan)
	_plan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_plan.draw.connect(_draw_plan)
	_plan.gui_input.connect(_plan_input)
	_plan.resized.connect(_plan.queue_redraw)
	overlay.add_child(_toolbar)
	_toolbar.position = Vector2(16, 12)
	var title := Label.new()
	title.text = "THE ATRIUM / BLOCKOUT WORKSHOP"
	title.add_theme_font_size_override("font_size", 23)
	_toolbar.add_child(title)
	var bar := HBoxContainer.new()
	_toolbar.add_child(bar)
	bar.add_child(_kind)
	for kind: String in TYPES:
		_kind.add_item(TYPES[kind])
	_kind.select(0)
	_floor_button.text = "Level: Ground"
	_floor_button.pressed.connect(_toggle_floor)
	bar.add_child(_floor_button)
	_structure_button.text = "Edit Walls & Rails"
	_structure_button.toggled.connect(_set_structure_mode)
	bar.add_child(_structure_button)
	var routes := CheckButton.new()
	routes.text = "Routes"
	routes.button_pressed = true
	routes.toggled.connect(func(active: bool) -> void:
		_show_routes = active
		_plan.queue_redraw())
	bar.add_child(routes)
	_button(bar, "Rotate", _rotate)
	_button(bar, "Delete", _delete)
	_button(bar, "Walk Editor", _start_walk)
	_button(bar, "Validate", validate_layout)
	_button(bar, "Save Layout", _save)
	_button(bar, "Save As", save_as)
	_button(bar, "Load Layout", _load)
	_button(bar, "Fresh Layout", _fresh_layout)
	_button(bar, "Reset to Saved", reset_to_saved)
	_toolbar.add_child(_status)
	_warning.add_theme_color_override("font_color", Color("ffb28a"))
	_toolbar.add_child(_warning)
	_save_dialog = FileDialog.new()
	_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.access = FileDialog.ACCESS_USERDATA
	_save_dialog.add_filter("*.cfg ; Atrium layout")
	_save_dialog.current_path = SAVE_PATH
	_save_dialog.file_selected.connect(func(path: String) -> void: _save(path))
	overlay.add_child(_save_dialog)
	if DisplayServer.get_name() != "headless" and "--workshop-fresh" not in OS.get_cmdline_user_args():
		_load(SAVE_PATH)
	_saved_layout = _layout.duplicate(true)
	_saved_architecture = _architecture.duplicate(true)
	if _status.text.is_empty():
		_set_status("Click empty space to place; click and drag a marker to move it.")
	_structure_button.button_pressed = "--edit-structure" in OS.get_cmdline_user_args()
	_refresh_warnings()


func _button(parent: Control, text: String, pressed: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(pressed)
	parent.add_child(button)


func _set_status(text: String) -> void:
	_status.text = "%s  |  %s" % ["Ground floor" if _floor == 0.0 else "Galleries", text]


func get_layout() -> Array:
	return _layout


func set_layout(layout: Array) -> void:
	_layout = layout
	_plan.queue_redraw()


func get_architecture() -> Array:
	return _architecture


func set_architecture(structure: Array) -> void:
	_architecture = structure
	_plan.queue_redraw()


func select_fixture(index: int) -> void:
	_selected = index
	_selected_structure = -1
	_plan.queue_redraw()


func select_structure(index: int) -> void:
	_selected_structure = index
	_selected = -1
	_plan.queue_redraw()


func clear_selection() -> void:
	_clear_selection()


func _refresh_warnings(deep := false) -> void:
	var world: RumbleArena = _world if deep and is_instance_valid(_world) else null
	var found: PackedStringArray = Layout.warnings(_layout, _architecture, world, world != null)
	if found.is_empty():
		_warning.text = ""
		return
	_warning.text = "WARNINGS: " + found[0]
	if found.size() > 1:
		_warning.text += "  (+%d more)" % (found.size() - 1)


func validate_layout() -> void:
	_world = rebuild_arena()
	# Navigation is assembled after the physics server has seen the new shapes.
	for _frame in 12:
		if is_instance_valid(_world) and _world.navigation_ready:
			break
		await get_tree().physics_frame
	if not is_instance_valid(_world):
		return
	var found: PackedStringArray = Layout.warnings(_layout, _architecture, _world, true)
	_refresh_warnings(true)
	if found.is_empty():
		_set_status("Validated: no fixture collisions, blocked routes, broken stairs, or off-deck props.")
	else:
		_set_status("Validation found %d issue%s. First: %s" % [found.size(),
			"" if found.size() == 1 else "s", found[0]])
	_plan.queue_redraw()


func _map_scale() -> float:
	var span := Vector2(Arena.ANNEX_HALF_SIZE) * 2.0
	return maxf(1.0, minf((_plan.size.x - 48) / span.x, (_plan.size.y - 136) / span.y))


func _map_point(at: Vector2) -> Vector2:
	return _plan.size * 0.5 + Vector2(0, 38) + at * _map_scale()


func _rect(at: Vector2, size: Vector2, color: Color, filled := true) -> void:
	_plan.draw_rect(Rect2(_map_point(at - size * 0.5), size * _map_scale()), color, filled)


func _draw_plan() -> void:
	_plan.draw_rect(Rect2(Vector2.ZERO, _plan.size), Color("211e25"))
	var half := Arena.ANNEX_HALF_SIZE
	_rect(Vector2.ZERO, Vector2(half) * 2, Color("392f35"))
	_rect(Vector2.ZERO, Arena.ANNEX_ATRIUM, Color("38434b"))
	for piece: Dictionary in _architecture:
		if piece.kind == "gallery":
			var at: Vector3 = piece.position
			_rect(Vector2(at.x, at.z), Vector2(piece.size.x, piece.size.z), Color("637579") if _floor > 0.0 else Color("473d43"))
	for x in range(-half.x, half.x + 1):
		_plan.draw_line(_map_point(Vector2(x, -half.y)), _map_point(Vector2(x, half.y)), Color(1, 1, 1, 0.09))
	for z in range(-half.y, half.y + 1):
		_plan.draw_line(_map_point(Vector2(-half.x, z)), _map_point(Vector2(half.x, z)), Color(1, 1, 1, 0.09))
	_rect(Vector2.ZERO, Arena.ANNEX_SKYLIGHT, Color(0.56, 0.78, 0.86, 0.72), false)
	_draw_structure()
	for stair: Array in Arena.annex_stairs(_architecture):
		var bottom: Vector2 = stair[0]
		var top: Vector2 = stair[1]
		var width: float = Arena.ANNEX_STAIR_WIDTH
		var across := (top - bottom).normalized().orthogonal()
		_rect((bottom + top) * 0.5, (top - bottom).abs() + across.abs() * width, Color("46575c"))
		for step in range(1, 20):
			var center := bottom.lerp(top, float(step) / 20.0)
			_plan.draw_line(_map_point(center - across * width * 0.5),
				_map_point(center + across * width * 0.5), Color("a0a8a6"))
		for side: int in [-1, 1]:
			var offset := across * side * width * 0.5
			_plan.draw_line(_map_point(bottom + offset), _map_point(top + offset), Color("80c5d1"), 2.0)
		if _show_routes:
			_plan.draw_dashed_line(_map_point(bottom), _map_point(top), Color("f0b56f"), 3.0, 8.0)
	_draw_markers()


func _draw_structure() -> void:
	for index in _architecture.size():
		var piece: Dictionary = _architecture[index]
		var at: Vector3 = piece.position
		var size: Vector3 = piece.size
		if _structure_on_floor(piece):
			var selected := index == _selected_structure
			var color := Color("9cdae0") if piece.kind in ["rail", "parapet"] else Color("e7e7de")
			var width := maxf(absf(size.x), 4.0 / _map_scale()) if selected else absf(size.x)
			var depth := maxf(absf(size.z), 4.0 / _map_scale()) if selected else absf(size.z)
			_rect(Vector2(at.x, at.z), Vector2(width, depth), Color("ffca80") if selected else color)
		elif piece.kind == "door" and _floor == 0.0:
			_rect(Vector2(at.x, at.z), Vector2(size.x, size.z), Color("6ca89c"))
		elif piece.kind == Arena.ANNEX_STAIR_KIND and _floor == 0.0:
			var bottom := Vector2(at.x, at.z) - Vector2(size.x, size.z) * 0.5
			var top := Vector2(at.x, at.z) + Vector2(size.x, size.z) * 0.5
			var across := (top - bottom).normalized().orthogonal()
			var selected := index == _selected_structure
			_rect((bottom + top) * 0.5, (top - bottom).abs() + across.abs() * Arena.ANNEX_STAIR_WIDTH,
				Color("ffca80") if selected else Color("46575c"))


func _structure_on_floor(piece: Dictionary) -> bool:
	if piece.kind not in ["wall", "rail", "parapet"]:
		return false
	var center: Vector3 = piece.position
	var half_height: float = piece.size.y * 0.5
	return center.y - half_height <= _floor + 0.05 and center.y + half_height > _floor + 0.1


func _draw_markers() -> void:
	for i in _layout.size():
		var entry: Dictionary = _layout[i]
		var at: Vector3 = entry.position
		if not _on_floor(at):
			continue
		var pos := _map_point(Vector2(at.x, at.z))
		var color := Color("7fcaa6") if entry.kind in ["plant", "combat_spawn"] else Color("aaa0c6")
		if not _edit_structure and i == _selected:
			color = Color("ffca80")
		var half := _fixture_size(entry.kind) * _map_scale() * 0.5
		var outline := PackedVector2Array()
		for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]:
			outline.append(pos + corner.rotated(-entry.yaw))
		_plan.draw_colored_polygon(outline, Color(color, 0.42))
		outline.append(outline[0])
		_plan.draw_polyline(outline, color, 2.0 if i == _selected else 1.25)
		_plan.draw_circle(pos, 4.0, color)
		_plan.draw_line(pos, pos + Vector2.UP.rotated(-entry.yaw) * 9, color, 2.0)
		if not _edit_structure and i == _selected:
			var label: String = TYPES.get(entry.kind, entry.kind)
			_plan.draw_string_outline(ThemeDB.fallback_font, pos + Vector2(10, -10), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color("24222a"))
			_plan.draw_string(ThemeDB.fallback_font, pos + Vector2(10, -10), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)


func _fixture_size(kind: String) -> Vector2:
	if not _footprints.has(kind):
		match kind:
			"workstation":
				_footprints[kind] = Vector2(1.5, 1.65)
			"combat_spawn":
				_footprints[kind] = Vector2(0.62, 0.62)
			"filing_wall":
				_footprints[kind] = Vector2(0.18, 2.5)
			_:
				var bounds: AABB = Arena.Catalog.assembly_bounds(kind, Arena.Catalog.component_ids(kind))
				_footprints[kind] = Vector2(bounds.size.x, bounds.size.z)
	return _footprints[kind]


func _on_floor(at: Vector3) -> bool:
	return is_equal_approx(at.y, _floor)


func _can_place(at: Vector3) -> bool:
	return Layout.placement_valid(at, _architecture)


func _plan_input(event: InputEvent) -> void:
	if _edit_structure:
		_structure_input(event)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if not event.pressed:
			return
		_selected = -1
		for i in _layout.size():
			var at: Vector3 = _layout[i].position
			if _on_floor(at) and _map_point(Vector2(at.x, at.z)).distance_to(event.position) <= 9.0:
				_selected = i
				break
		if _selected < 0:
			var at := _position_on_plan(event.position)
			if not _can_place(at):
				_dragging = false
				_set_status("Place mezzanine fixtures on a shaded gallery deck." if _floor > 0.0 else "Place fixtures inside the exterior walls.")
				_plan.queue_redraw()
				return
			_layout.append({"kind": TYPES.keys()[_kind.selected], "position": at, "yaw": 0.0})
			_selected = _layout.size() - 1
		var entry: Dictionary = _layout[_selected]
		_set_status("%s selected · %d fixtures" % [TYPES.get(entry.kind, entry.kind), _layout.size()])
		_refresh_warnings()
		_plan.queue_redraw()
	elif event is InputEventMouseMotion and _dragging and _selected >= 0:
		var at := _position_on_plan(event.position)
		if _can_place(at):
			_layout[_selected].position = at
			_refresh_warnings()
			_plan.queue_redraw()


func _set_structure_mode(enabled: bool) -> void:
	_edit_structure = enabled
	_kind.disabled = enabled
	_clear_selection()
	_set_status("Click a wall or half-wall and drag to move it." if enabled else
		"Click empty space to place; click and drag a fixture to move it.")
	_plan.queue_redraw()


func _structure_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = false
		if not event.pressed:
			return
		_selected_structure = _structure_at(event.position)
		if _selected_structure >= 0:
			_dragging = true
			_drag_origin = event.position
			_structure_origin = _architecture[_selected_structure].position
			var piece: Dictionary = _architecture[_selected_structure]
			_set_status("%s selected · Drag to move, Rotate to turn 90°, or Delete to remove." % str(piece.kind).capitalize())
		else:
			_set_status("Click one of the white walls or blue half-walls on this floor.")
		_plan.queue_redraw()
	elif event is InputEventMouseMotion and _dragging and _selected_structure >= 0:
		var delta: Vector2 = (event.position - _drag_origin) / _map_scale()
		var target := _structure_origin + Vector3(snappedf(delta.x, GRID), 0.0, snappedf(delta.y, GRID))
		if absf(target.x) <= Arena.ANNEX_HALF_SIZE.x and absf(target.z) <= Arena.ANNEX_HALF_SIZE.y:
			_architecture[_selected_structure].position = target
			_refresh_warnings()
			_plan.queue_redraw()


func _structure_at(point: Vector2) -> int:
	var closest := -1
	var best := 7.0
	for i in _architecture.size():
		var piece: Dictionary = _architecture[i]
		if not _structure_on_floor(piece) and not (piece.kind == Arena.ANNEX_STAIR_KIND and _floor == 0.0):
			continue
		var center := _map_point(Vector2(piece.position.x, piece.position.z))
		var half := Vector2(absf(piece.size.x), absf(piece.size.z)) * _map_scale() * 0.5
		if piece.kind == Arena.ANNEX_STAIR_KIND:
			half = Vector2(Arena.ANNEX_STAIR_WIDTH, absf(piece.size.z)) * _map_scale() * 0.5
		var delta := (point - center).abs() - half
		var distance := Vector2(maxf(0, delta.x), maxf(0, delta.y)).length()
		if distance < best:
			best = distance
			closest = i
	return closest


func _clear_selection() -> void:
	_selected = -1
	_selected_structure = -1
	_dragging = false


func _position_on_plan(point: Vector2) -> Vector3:
	var meters := (point - _map_point(Vector2.ZERO)) / _map_scale()
	return Vector3(snappedf(meters.x, GRID), _floor, snappedf(meters.y, GRID))


func _toggle_floor() -> void:
	_floor = Arena.SECOND_FLOOR_Y if _floor == 0.0 else 0.0
	_floor_button.text = "Level: Ground" if _floor == 0.0 else "Level: Mezzanine"
	_clear_selection()
	_set_status("White: walls · Teal: doorways · Blue: half-walls · Gold: stairs up")
	_plan.queue_redraw()


func _rotate() -> void:
	if _edit_structure and _selected_structure >= 0:
		var piece: Dictionary = _architecture[_selected_structure]
		var size: Vector3 = piece.size
		if piece.kind == Arena.ANNEX_STAIR_KIND:
			piece.size = Vector3(-size.z, 0.0, size.x)
		else:
			piece.size = Vector3(size.z, size.y, size.x)
		_refresh_warnings()
		_plan.queue_redraw()
	elif _selected >= 0:
		_layout[_selected].yaw = fposmod(_layout[_selected].yaw + PI / 4, TAU)
		_refresh_warnings()
		_plan.queue_redraw()


func _delete() -> void:
	if _edit_structure and _selected_structure >= 0:
		_architecture.remove_at(_selected_structure)
		_clear_selection()
		_set_status("Structure removed from this layout.")
		_refresh_warnings()
		_plan.queue_redraw()
	elif _selected >= 0:
		_layout.remove_at(_selected)
		_selected = -1
		_refresh_warnings()
		_plan.queue_redraw()


func _fresh_layout() -> void:
	_layout = Arena.annex_defaults()
	_architecture = Arena.annex_architecture()
	_clear_selection()
	if _floor != 0.0:
		_toggle_floor()
	_set_status("Fresh layout loaded. Saved layout is still available under Load Layout.")
	_refresh_warnings()
	_plan.queue_redraw()


func reset_to_saved() -> void:
	_layout = _saved_layout.duplicate(true)
	_architecture = _saved_architecture.duplicate(true)
	_clear_selection()
	_set_status("Restored the layout saved when the workshop opened.")
	_refresh_warnings()
	_plan.queue_redraw()


func save_as() -> void:
	_save_dialog.popup_centered_ratio(0.55)


func _save(path := SAVE_PATH) -> void:
	var file := ConfigFile.new()
	file.set_value("annex", "fixtures", _layout)
	file.set_value("annex", "architecture", _architecture)
	var error := file.save(path)
	if error == OK:
		_saved_layout = _layout.duplicate(true)
		_saved_architecture = _architecture.duplicate(true)
	_set_status("Saved to " + ProjectSettings.globalize_path(path) if error == OK else error_string(error))


func _load(path := SAVE_PATH) -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		_set_status("No saved layout found.")
		return
	var layout: Variant = file.get_value("annex", "fixtures", [])
	if not layout is Array or layout.size() > 400:
		_set_status("Invalid layout.")
		return
	for entry in layout:
		if not entry is Dictionary or not TYPES.has(entry.get("kind")) or not entry.get("position") is Vector3 \
				or not entry.position.is_finite() or not entry.get("yaw") is float or not is_finite(entry.yaw):
			_set_status("Invalid fixture in saved layout.")
			return
	var architecture: Variant = file.get_value("annex", "architecture", Arena.annex_legacy_architecture())
	if not architecture is Array or architecture.size() > 400:
		_set_status("Invalid architecture in saved layout.")
		return
	for piece in architecture:
		var kind: String = str(piece.get("kind", ""))
		if not piece is Dictionary or kind not in Layout.STRUCTURE_KINDS \
				or not piece.get("position") is Vector3 or not piece.position.is_finite() \
				or not piece.get("size") is Vector3 or not piece.size.is_finite():
			_set_status("Invalid structure in saved layout.")
			return
		var size: Vector3 = piece.size
		if kind == Arena.ANNEX_STAIR_KIND:
			if is_equal_approx(size.x, 0.0) and is_equal_approx(size.z, 0.0):
				_set_status("Invalid structure in saved layout.")
				return
		elif minf(size.x, minf(size.y, size.z)) <= 0.0:
			_set_status("Invalid structure in saved layout.")
			return
	_layout = layout
	_architecture.assign(architecture)
	_upgrade_legacy_stairs()
	_saved_layout = _layout.duplicate(true)
	_saved_architecture = _architecture.duplicate(true)
	_clear_selection()
	_refresh_warnings()
	_plan.queue_redraw()
	_set_status("Loaded your saved layout.")


func _upgrade_legacy_stairs() -> void:
	# Old saves predate editable stair records. Add pieces that reproduce their
	# fallback runs so those stairs can be selected and moved in the editor.
	if not Arena.annex_is_legacy_structure(_architecture):
		return
	for piece: Dictionary in _architecture:
		if piece.kind == Arena.ANNEX_STAIR_KIND:
			return
	for stair: Array in Arena.annex_stairs(_architecture):
		_architecture.append(Arena._annex_stair_piece(stair[0], stair[1]))


func rebuild_arena() -> RumbleArena:
	var new_world := Arena.new()
	new_world.map_id = "annex"
	new_world.annex_layout = _layout.duplicate(true)
	new_world.annex_structure = _architecture.duplicate(true)
	add_child(new_world)
	for id in new_world.pickup_spawns.size():
		var entry: Dictionary = new_world.pickup_spawns[id]
		var prop := RumblePickup.new()
		prop.simulation_enabled = false
		prop.pickup_id = id
		prop.kind = entry.kind
		prop.position = entry.position
		prop.rotation.y = entry.yaw
		prop.support_id = entry.support_id
		new_world.add_child(prop)
		new_world.track_pickup(prop)
	if is_instance_valid(_world):
		if is_instance_valid(_walk):
			_walk.rebind(new_world)
		_world.queue_free()
	_world = new_world
	_refresh_warnings()
	return _world


func _start_walk() -> void:
	rebuild_arena()
	_walk = WalkEditor.new()
	_walk.setup(self, _world)
	_walk.exit_requested.connect(_stop_walk)
	add_child(_walk)
	_eye = _walk.eye
	_plan.hide()
	_toolbar.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _stop_walk() -> void:
	var layout_warnings: PackedStringArray = Layout.warnings(_layout, _architecture)
	var navigation_ok: bool = is_instance_valid(_world) and _world.validate_navigation()
	if is_instance_valid(_walk):
		_walk.queue_free()
	_walk = null
	_eye = null
	if is_instance_valid(_world):
		_world.queue_free()
	_world = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_plan.show()
	_toolbar.show()
	_plan.queue_redraw()
	_refresh_warnings()
	if not navigation_ok:
		_set_status("Validation found a blocked route or missing spawn.")
	elif not layout_warnings.is_empty():
		_set_status("Returned to plan. Layout has warnings: " + layout_warnings[0])
	else:
		_set_status("Back to the plan. Changes made while walking are preserved.")


func save_layout(path := SAVE_PATH) -> void:
	_save(path)