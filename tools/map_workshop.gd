extends Node3D

const Catalog = preload("res://remake/weapon_catalog.gd")
const CustomMapLibrary = preload("res://remake/custom_map_library.gd")
const Pickup = preload("res://remake/rumble_pickup.gd")
const GRID := 0.5
const FLOOR_HEIGHT := 3.6
const FLOOR_COUNT := 3
const DEFAULT_SAVE_PATH := "user://custom_maps/new_map.cfg"
const SIDEBAR_WIDTH := 320.0
const PLAN_SHARE := 0.58
const SPLIT_GAP := 8.0
const CANVAS_RIGHT_MARGIN := 12.0
const SPLIT_OFFSET := (
	(SIDEBAR_WIDTH + SPLIT_GAP) * (1.0 - PLAN_SHARE)
	- CANVAS_RIGHT_MARGIN * PLAN_SHARE
)
const EXCLUDED_KINDS := [
	"helicopter_key", "cuck_chair", "helicopter_wreck", "rpg", "chainsaw",
	"felled_tree", "leaf_blower", "smoke_grenade", "explosive_grenade", "keycap", "vape_pen",
]


class PaletteDragButton extends Button:
	var item_kind := ""

	func _get_drag_data(_position: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = text
		set_drag_preview(preview)
		return {"kind": item_kind}


class MapPlan extends Control:
	var editor: Node

	func _draw() -> void:
		if is_instance_valid(editor):
			editor.call("_draw_plan")

	func _can_drop_data(_position: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("kind")

	func _drop_data(position: Vector2, data: Variant) -> void:
		var kind := str(data.get("kind", ""))
		editor.call("_place_kind_at", kind, editor.call("_position_on_plan", position), false)


class PreviewDropContainer extends SubViewportContainer:
	var editor: Node

	func _can_drop_data(_position: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("kind")

	func _drop_data(position: Vector2, data: Variant) -> void:
		editor.call("_place_kind_in_preview", str(data.get("kind", "")), position)


var _map_name := "New Map"
var _map_size := Vector2(32.0, 24.0)
var _floor_index := 0
var _objects: Array[Dictionary] = []
var _structure: Array[Dictionary] = []
var _palette: Array[String] = []
var _show_other_floors := true
var _selected_object := -1
var _selected_structure := -1
var _dragging := false
var _drag_changed := false
var _preview_visible := false
var _current_path := DEFAULT_SAVE_PATH
var _touch := preload("res://remake/touch_controls.gd").supported()
var _has_file := false
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _restoring_state := false
var _preview_dirty := true
var _preview_elapsed := 0.0

var _plan := MapPlan.new()
var _sidebar := PanelContainer.new()
var _hint := Label.new()
var _status := Label.new()
var _name_field := LineEdit.new()
var _width_field := SpinBox.new()
var _depth_field := SpinBox.new()
var _palette_picker := OptionButton.new()
var _drag_source := PaletteDragButton.new()
var _floor_picker := OptionButton.new()
var _other_floors_toggle := CheckButton.new()
var _preview_button := Button.new()
var _preview_container := PreviewDropContainer.new()
var _preview_viewport := SubViewport.new()
var _preview_world := Node3D.new()
var _save_dialog: FileDialog
var _load_dialog: FileDialog


func _ready() -> void:
	get_window().title = "Custom Map Workshop"
	_objects = [
		{"kind": "spawn", "position": Vector3(-4.0, 0.0, 0.0), "yaw": 0.0},
		{"kind": "spawn", "position": Vector3(4.0, 0.0, 0.0), "yaw": PI},
	]
	_create_interface()
	_refresh_status()


func _create_interface() -> void:
	var overlay := CanvasLayer.new()
	add_child(overlay)

	_plan.editor = self
	_plan.anchor_right = PLAN_SHARE
	_plan.anchor_bottom = 1.0
	_plan.offset_left = SIDEBAR_WIDTH + 8.0
	_plan.offset_top = 12.0
	_plan.offset_right = SPLIT_OFFSET
	_plan.offset_bottom = -12.0
	_plan.mouse_filter = Control.MOUSE_FILTER_STOP
	_plan.gui_input.connect(_on_plan_input)
	_plan.resized.connect(_plan.queue_redraw)
	overlay.add_child(_plan)

	_preview_container.editor = self
	_preview_container.anchor_left = PLAN_SHARE
	_preview_container.anchor_right = 1.0
	_preview_container.anchor_bottom = 1.0
	_preview_container.offset_left = SPLIT_OFFSET + SPLIT_GAP
	_preview_container.offset_top = 12.0
	_preview_container.offset_right = -12.0
	_preview_container.offset_bottom = -12.0
	_preview_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_preview_container.stretch = true
	_preview_viewport.size = Vector2i(1280, 720)
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_preview_viewport.world_3d = World3D.new()
	_preview_viewport.add_child(_preview_world)
	_preview_container.add_child(_preview_viewport)
	overlay.add_child(_preview_container)

	_sidebar.anchor_bottom = 1.0
	_sidebar.offset_left = 12.0
	_sidebar.offset_top = 12.0
	_sidebar.offset_right = SIDEBAR_WIDTH
	_sidebar.offset_bottom = -12.0
	_sidebar.custom_minimum_size.x = SIDEBAR_WIDTH - 12.0
	overlay.add_child(_sidebar)
	var margins := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 12)
	_sidebar.add_child(margins)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margins.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var title := Label.new()
	title.text = "Map Editor"
	title.add_theme_font_size_override("font_size", 22)
	content.add_child(title)
	_add_button(content, "Back to Main Menu", _return_to_main_menu)
	_hint.text = (
		"Choose an item, drag it onto either view, or click the plan to place it. "
		+ "Plan markers can be dragged; items snap to a 0.5 m grid. "
		+ "Other floors appear faded for alignment; only the selected floor is editable. "
		+ "Teal markers show the eight setup and map-voting workstations added to every published map."
	)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_hint)
	content.add_child(HSeparator.new())
	_add_section(content, "MAP SETUP")
	content.add_child(_label("Map name"))
	_name_field.text = _map_name
	_name_field.placeholder_text = "Enter a map name"
	_name_field.text_changed.connect(func(value: String) -> void:
		_map_name = value.strip_edges()
		_refresh_status())
	content.add_child(_name_field)
	content.add_child(_label("Map size (metres)"))
	var size_row := HBoxContainer.new()
	_configure_dimension_field(_width_field, _map_size.x)
	_width_field.value_changed.connect(func(value: float) -> void:
		if not _restoring_state and not is_equal_approx(_map_size.x, value):
			_record_undo()
		_map_size.x = value
		_redraw_map())
	size_row.add_child(_label("Width"))
	size_row.add_child(_width_field)
	_configure_dimension_field(_depth_field, _map_size.y)
	_depth_field.value_changed.connect(func(value: float) -> void:
		if not _restoring_state and not is_equal_approx(_map_size.y, value):
			_record_undo()
		_map_size.y = value
		_redraw_map())
	size_row.add_child(_label("Depth"))
	size_row.add_child(_depth_field)
	content.add_child(size_row)
	content.add_child(_label("Floor to edit"))
	_floor_picker.add_item("Level 1 - Ground")
	_floor_picker.add_item("Level 2")
	_floor_picker.add_item("Level 3")
	_floor_picker.select(0)
	_floor_picker.item_selected.connect(_set_floor)
	content.add_child(_floor_picker)
	_other_floors_toggle.text = "Show other floors"
	_other_floors_toggle.tooltip_text = "Ghost other levels (orange below, blue above); only the selected level is editable."
	_other_floors_toggle.button_pressed = _show_other_floors
	_other_floors_toggle.toggled.connect(_set_other_floors_visible)
	content.add_child(_other_floors_toggle)
	content.add_child(HSeparator.new())
	_add_section(content, "PLACE AND EDIT")
	content.add_child(_label("Item to place"))
	_build_palette()
	content.add_child(_palette_picker)
	_palette_picker.item_selected.connect(_update_drag_source)
	_update_drag_source(_palette_picker.selected)
	content.add_child(_drag_source)
	var edit_row := HBoxContainer.new()
	_add_button(edit_row, "Rotate", _rotate_selection)
	_add_button(edit_row, "Delete", _delete_selection)
	content.add_child(edit_row)
	var history_row := HBoxContainer.new()
	_add_button(history_row, "Undo", _undo_edit)
	_add_button(history_row, "Redo", _redo_edit)
	content.add_child(history_row)
	content.add_child(HSeparator.new())
	_add_section(content, "PREVIEW AND SAVE")
	content.add_child(_label("The 3D view updates as you edit."))
	_preview_button.text = "Expand 3D Preview"
	_preview_button.pressed.connect(_toggle_preview)
	content.add_child(_preview_button)
	_add_button(content, "Validate Map", _validate_map)
	var save_row := HBoxContainer.new()
	_add_button(save_row, "Save", _save_current)
	_add_button(save_row, "Save As", _show_save_dialog)
	content.add_child(save_row)
	_add_button(content, "Publish Map File", _publish_map)
	var publish_note := _label(
		"Published maps are available in Private Session. To make one playable online, copy its .cfg file "
		+ "to the dedicated server's user://custom_maps/published/ folder and restart the server."
	)
	publish_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(publish_note)
	_add_button(content, "Load Another Map", _show_load_dialog)
	_status.custom_minimum_size.x = SIDEBAR_WIDTH - 48.0
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_status)

	_create_file_dialogs(overlay)


func _add_section(parent: VBoxContainer, title: String) -> void:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 14)
	parent.add_child(label)


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _configure_dimension_field(field: SpinBox, value: float) -> void:
	field.min_value = 8.0
	field.max_value = 100.0
	field.step = 2.0
	field.value = value
	field.suffix = " m"
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _add_button(parent: Control, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 52.0 if _touch else 34.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)


func _build_palette() -> void:
	_palette = ["spawn", "wall", "rail", "door", "stair"]
	for kind: String in Catalog.KINDS:
		if kind not in EXCLUDED_KINDS:
			_palette.append(kind)
	for kind: String in _palette:
		_palette_picker.add_item(_display_name(kind))
	_palette_picker.select(0)
	_palette_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _update_drag_source(index: int) -> void:
	if index < 0 or index >= _palette.size():
		return
	_drag_source.item_kind = _palette[index]
	_drag_source.text = "Drag %s into the map" % _display_name(_drag_source.item_kind)


func _create_file_dialogs(parent: Node) -> void:
	var map_directory := OS.get_user_data_dir().path_join("custom_maps")
	DirAccess.make_dir_recursive_absolute(map_directory)
	if _touch:
		return
	_save_dialog = FileDialog.new()
	_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.access = FileDialog.ACCESS_USERDATA
	_save_dialog.add_filter("*.cfg ; Custom map")
	_save_dialog.current_dir = "user://custom_maps"
	_save_dialog.current_file = "new_map.cfg"
	_save_dialog.file_selected.connect(_save_map)
	parent.add_child(_save_dialog)
	_load_dialog = FileDialog.new()
	_load_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_load_dialog.access = FileDialog.ACCESS_USERDATA
	_load_dialog.add_filter("*.cfg ; Custom map")
	_load_dialog.current_dir = "user://custom_maps"
	_load_dialog.file_selected.connect(_load_map)
	parent.add_child(_load_dialog)


func _map_scale() -> float:
	var usable := _plan.size - Vector2(32.0, 32.0)
	return maxf(1.0, minf(usable.x / _map_size.x, usable.y / _map_size.y))


func _map_point(point: Vector2) -> Vector2:
	return _plan.size * 0.5 + point * _map_scale()


func _draw_plan() -> void:
	_plan.draw_rect(Rect2(Vector2.ZERO, _plan.size), Color("211e25"))
	var scale := _map_scale()
	_draw_plan_rect(Vector2.ZERO, _map_size, Color("38363c"))
	var step := GRID * scale
	var top_left := _map_point(-_map_size * 0.5)
	var bottom_right := _map_point(_map_size * 0.5)
	for x in range(int(_map_size.x / GRID) + 1):
		var px := top_left.x + x * step
		_plan.draw_line(Vector2(px, top_left.y), Vector2(px, bottom_right.y), Color(1, 1, 1, 0.07))
	for z in range(int(_map_size.y / GRID) + 1):
		var py := top_left.y + z * step
		_plan.draw_line(Vector2(top_left.x, py), Vector2(bottom_right.x, py), Color(1, 1, 1, 0.07))
	_draw_structure()
	if _floor_index == 0 or _show_other_floors:
		for site: Dictionary in CustomMapLibrary.default_workstation_sites(_map_size.x, _map_size.y):
			var marker := _map_point(Vector2(site.position.x, site.position.z))
			var color := Color("56b6b0") if _floor_index == 0 else Color(0.34, 0.71, 0.69, 0.28)
			_plan.draw_rect(Rect2(marker - Vector2(6, 6), Vector2(12, 12)), color)
	_draw_objects()


func _draw_plan_rect(center: Vector2, dimensions: Vector2, color: Color, filled := true) -> void:
	var half := dimensions * _map_scale() * 0.5
	var rect := Rect2(_map_point(center) - half, half * 2.0)
	_plan.draw_rect(rect, color, filled)


func _draw_structure() -> void:
	for floor_index in FLOOR_COUNT:
		if floor_index != _floor_index and _plan_shows_floor(floor_index):
			_draw_structure_floor(floor_index)
	_draw_structure_floor(_floor_index)


func _draw_structure_floor(floor_index: int) -> void:
	for index in _structure.size():
		var piece: Dictionary = _structure[index]
		if _structure_floor_index(piece) != floor_index:
			continue
		var center: Vector3 = piece.position
		var size: Vector3 = piece.size
		var half := Vector2(size.x, size.z).abs() * _map_scale() * 0.5
		var color: Color = {
			"wall": Color("d7d0c3"),
			"rail": Color("81c9d0"),
			"door": Color("70b49e"),
		}.get(piece.kind, Color("d7d0c3"))
		if floor_index != _floor_index:
			color = _ghost_floor_color(floor_index)
		elif index == _selected_structure:
			color = Color("ffca80")
		_draw_rotated_rect(Vector2(center.x, center.z), half, float(piece.yaw), color)


func _draw_objects() -> void:
	for floor_index in FLOOR_COUNT:
		if floor_index != _floor_index and _plan_shows_floor(floor_index):
			_draw_objects_floor(floor_index)
	_draw_objects_floor(_floor_index)


func _draw_objects_floor(floor_index: int) -> void:
	for index in _objects.size():
		var entry: Dictionary = _objects[index]
		var at: Vector3 = entry.position
		if _object_floor_index(at) != floor_index:
			continue
		var point := _map_point(Vector2(at.x, at.z))
		var color := Color("78d0aa") if entry.kind == "spawn" else Color("afa1c8")
		if floor_index != _floor_index:
			color = _ghost_floor_color(floor_index)
		elif index == _selected_object:
			color = Color("ffca80")
		if entry.kind == "spawn":
			_plan.draw_circle(point, 7.0, color)
			_plan.draw_line(point + Vector2(-11, 0), point + Vector2(11, 0), color, 2.0)
			_plan.draw_line(point + Vector2(0, -11), point + Vector2(0, 11), color, 2.0)
		else:
			var bounds: AABB = Catalog.assembly_bounds(entry.kind, Catalog.component_ids(entry.kind))
			var half := Vector2(bounds.size.x, bounds.size.z) * _map_scale() * 0.5
			_draw_rotated_rect(Vector2(at.x, at.z), half, float(entry.yaw), color)


func _draw_rotated_rect(center: Vector2, half: Vector2, yaw: float, color: Color) -> void:
	var point := _map_point(center)
	var corners := PackedVector2Array()
	for offset: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
			Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
		corners.append(point + offset.rotated(-yaw))
	_plan.draw_colored_polygon(corners, Color(color, 0.42))
	corners.append(corners[0])
	_plan.draw_polyline(corners, color, 2.0)


func _on_plan_input(event: InputEvent) -> void:
	if _preview_visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_select_or_place(event.position)
		else:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		_move_selection(_position_on_plan(event.position))


func _select_or_place(point: Vector2) -> void:
	_selected_object = _object_at(point)
	_selected_structure = -1
	if _selected_object >= 0:
		_dragging = true
		_drag_changed = false
		_refresh_status()
		_plan.queue_redraw()
		return
	_selected_structure = _structure_at(point)
	if _selected_structure >= 0:
		_dragging = true
		_drag_changed = false
		_refresh_status()
		_plan.queue_redraw()
		return
	var position := _position_on_plan(point)
	if not _inside_map(position):
		_status.text = "Place items inside the map boundary."
		return
	var kind := _palette[_palette_picker.selected]
	_place_kind_at(kind, position, true)


func _place_kind_at(kind: String, position: Vector3, start_drag := false) -> void:
	if kind not in _palette or not _inside_map(position):
		_status.text = "Place items inside the map boundary."
		return
	if kind in ["wall", "rail", "door", "stair"]:
		var size := Vector3(3.0, 3.2, 0.18)
		if kind == "rail":
			size = Vector3(3.0, 1.0, 0.15)
		elif kind == "door":
			size = Vector3(1.5, 0.08, 0.2)
		elif kind == "stair":
			size = Vector3(2.6, FLOOR_HEIGHT, 5.0)
		var height := size.y
		_record_undo()
		_structure.append({
			"kind": kind,
			"position": Vector3(position.x, _floor_y() + height * 0.5, position.z),
			"size": size,
			"yaw": 0.0,
		})
		_selected_structure = _structure.size() - 1
		_selected_object = -1
	else:
		_record_undo()
		_objects.append({
			"kind": kind,
			"position": Vector3(position.x, _floor_y(), position.z),
			"yaw": 0.0,
		})
		_selected_object = _objects.size() - 1
		_selected_structure = -1
	_dragging = start_drag
	_drag_changed = true
	_refresh_status()
	_redraw_map()


func _place_kind_in_preview(kind: String, point: Vector2) -> void:
	var camera := _preview_viewport.get_camera_3d()
	if camera == null or _preview_container.size.x <= 0.0 or _preview_container.size.y <= 0.0:
		return
	var view_point := point * Vector2(_preview_viewport.size) / _preview_container.size
	var origin := camera.project_ray_origin(view_point)
	var direction := camera.project_ray_normal(view_point)
	if absf(direction.y) < 0.0001:
		_status.text = "Drop closer to the middle of the 3D view."
		return
	var distance := (_floor_y() - origin.y) / direction.y
	if distance < 0.0:
		return
	var hit := origin + direction * distance
	_place_kind_at(kind, Vector3(snappedf(hit.x, GRID), _floor_y(), snappedf(hit.z, GRID)))


func _object_at(point: Vector2) -> int:
	for index in range(_objects.size() - 1, -1, -1):
		var entry: Dictionary = _objects[index]
		var at: Vector3 = entry.position
		if not is_equal_approx(at.y, _floor_y()):
			continue
		var radius := 10.0
		if entry.kind != "spawn":
			var bounds: AABB = Catalog.assembly_bounds(entry.kind, Catalog.component_ids(entry.kind))
			radius = maxf(10.0, maxf(bounds.size.x, bounds.size.z) * _map_scale() * 0.5)
		if _map_point(Vector2(at.x, at.z)).distance_to(point) <= radius:
			return index
	return -1


func _structure_at(point: Vector2) -> int:
	for index in range(_structure.size() - 1, -1, -1):
		var piece: Dictionary = _structure[index]
		if not _structure_on_floor(piece):
			continue
		var at: Vector3 = piece.position
		var half := Vector2(piece.size.x, piece.size.z).abs() * _map_scale() * 0.5
		var delta := (point - _map_point(Vector2(at.x, at.z))).abs() - half
		if maxf(delta.x, 0.0) + maxf(delta.y, 0.0) < 10.0:
			return index
	return -1


func _position_on_plan(point: Vector2) -> Vector3:
	var meters := (point - _map_point(Vector2.ZERO)) / _map_scale()
	return Vector3(snappedf(meters.x, GRID), _floor_y(), snappedf(meters.y, GRID))


func _move_selection(at: Vector3) -> void:
	if not _inside_map(at):
		return
	if _selected_object >= 0:
		if not _drag_changed:
			_record_undo()
			_drag_changed = true
		_objects[_selected_object].position = at
	elif _selected_structure >= 0:
		if not _drag_changed:
			_record_undo()
			_drag_changed = true
		var piece: Dictionary = _structure[_selected_structure]
		var height: float = piece.size.y
		piece.position = Vector3(at.x, _floor_y() + height * 0.5, at.z)
	_redraw_map()


func _inside_map(at: Vector3) -> bool:
	return absf(at.x) <= _map_size.x * 0.5 and absf(at.z) <= _map_size.y * 0.5


func _structure_on_floor(piece: Dictionary) -> bool:
	return _structure_floor_index(piece) == _floor_index


func _structure_floor_index(piece: Dictionary) -> int:
	var at: Vector3 = piece.position
	var floor_bottom: float = at.y - piece.size.y * 0.5
	return roundi(floor_bottom / FLOOR_HEIGHT)


func _object_floor_index(at: Vector3) -> int:
	return roundi(at.y / FLOOR_HEIGHT)


func _plan_shows_floor(floor_index: int) -> bool:
	return floor_index == _floor_index or _show_other_floors


func _ghost_floor_color(floor_index: int) -> Color:
	return Color(0.35, 0.72, 0.95, 0.42) if floor_index > _floor_index else Color(1.0, 0.62, 0.32, 0.42)


func _floor_y() -> float:
	return float(_floor_index) * FLOOR_HEIGHT


func _set_floor(floor_index: int) -> void:
	_floor_index = clampi(floor_index, 0, FLOOR_COUNT - 1)
	_selected_object = -1
	_selected_structure = -1
	_refresh_status()
	_redraw_map()


func _set_other_floors_visible(visible: bool) -> void:
	_show_other_floors = visible
	_redraw_map()


func _rotate_selection() -> void:
	if _selected_object >= 0:
		_record_undo()
		_objects[_selected_object].yaw = fposmod(float(_objects[_selected_object].yaw) + PI / 4.0, TAU)
	elif _selected_structure >= 0:
		_record_undo()
		_structure[_selected_structure].yaw = fposmod(float(_structure[_selected_structure].yaw) + PI / 2.0, TAU)
	_redraw_map()


func _delete_selection() -> void:
	if _selected_object >= 0:
		_record_undo()
		_objects.remove_at(_selected_object)
		_selected_object = -1
	elif _selected_structure >= 0:
		_record_undo()
		_structure.remove_at(_selected_structure)
		_selected_structure = -1
	_dragging = false
	_refresh_status()
	_redraw_map()


func _toggle_preview() -> void:
	_preview_visible = not _preview_visible
	_plan.visible = not _preview_visible
	if _preview_visible:
		_preview_container.anchor_left = 0.0
		_preview_container.offset_left = SIDEBAR_WIDTH + 8.0
		_preview_button.text = "Back to Split View"
	else:
		_preview_container.anchor_left = PLAN_SHARE
		_preview_container.offset_left = SPLIT_OFFSET + SPLIT_GAP
		_preview_button.text = "Expand 3D Preview"
	_preview_container.anchor_right = 1.0
	_preview_container.anchor_bottom = 1.0
	_preview_container.offset_top = 12.0
	_preview_container.offset_right = -12.0
	_preview_container.offset_bottom = -12.0
	_redraw_map()


func _return_to_main_menu() -> void:
	var error := get_tree().change_scene_to_file("res://remake/Rumble.tscn")
	if error != OK:
		push_error("Unable to return to the main menu: %s" % error_string(error))


func _process(delta: float) -> void:
	if not _preview_dirty:
		return
	_preview_elapsed += delta
	if _preview_elapsed < 0.08:
		return
	_preview_elapsed = 0.0
	_preview_dirty = false
	_rebuild_preview()


func _rebuild_preview() -> void:
	for child in _preview_world.get_children():
		_preview_world.remove_child(child)
		child.free()

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("25272b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b8bec2")
	environment.ambient_light_energy = 0.65
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_preview_world.add_child(world_environment)

	var floor_material := _material(Color("706b67"))
	for index in FLOOR_COUNT:
		var floor_y := float(index) * FLOOR_HEIGHT - 0.1
		for section: Rect2 in CustomMapLibrary.floor_sections(_map_size.x, _map_size.y, index, _structure):
			var center := section.position + section.size * 0.5
			_add_preview_box(_preview_world, Vector3(center.x, floor_y, center.y),
				Vector3(section.size.x, 0.2, section.size.y), floor_material, true)
	for piece: Dictionary in _structure:
		var color: Color = {"wall": Color("d8d1c5"), "rail": Color("82bdc4"),
			"door": Color("70b49e"), "stair": Color("7d756e")}.get(piece.kind, Color("d8d1c5"))
		if piece.kind == "door":
			var marker := _add_preview_box(_preview_world, piece.position, piece.size, _material(color), false)
			marker.rotation.y = float(piece.yaw)
			continue
		if piece.kind == "stair":
			_add_preview_stairs(piece, color)
			continue
		var box := _add_preview_box(_preview_world, piece.position, piece.size, _material(color), true)
		box.rotation.y = float(piece.yaw)
	for entry: Dictionary in _objects:
		if entry.kind == "spawn":
			_add_spawn_preview(entry.position)
		else:
			var prop: RumblePickup = Pickup.new()
			prop.simulation_enabled = false
			prop.kind = entry.kind
			prop.position = entry.position
			prop.rotation.y = float(entry.yaw)
			_preview_world.add_child(prop)
	for site: Dictionary in CustomMapLibrary.default_workstation_sites(_map_size.x, _map_size.y):
		var at: Vector3 = site.position
		var yaw := float(site.yaw)
		var facing := Basis(Vector3.UP, yaw)
		_add_preview_pickup("desk", at, yaw + PI)
		_add_preview_pickup("monitor", at + facing * Vector3(-0.08, 0.0, -0.17), yaw + PI)
		_add_preview_pickup("keyboard", at + facing * Vector3(0.0, 0.0, 0.25), yaw)
		_add_preview_pickup("chair", at + facing * Vector3(0.0, 0.0, 0.95), yaw)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	light.light_energy = 1.1
	_preview_world.add_child(light)
	var camera := Camera3D.new()
	var span := maxf(_map_size.x, _map_size.y)
	camera.position = Vector3(span * 0.65, span * 0.9, span * 0.85)
	_preview_world.add_child(camera)
	camera.look_at(Vector3(0, FLOOR_HEIGHT, 0), Vector3.UP)
	camera.make_current()


func _add_preview_pickup(kind: String, at: Vector3, yaw: float) -> void:
	var prop: RumblePickup = Pickup.new()
	prop.simulation_enabled = false
	prop.kind = kind
	prop.position = at
	prop.rotation.y = yaw
	_preview_world.add_child(prop)


func _add_preview_stairs(piece: Dictionary, color: Color) -> void:
	var stairs := Node3D.new()
	stairs.position = piece.position
	stairs.rotation.y = float(piece.yaw)
	_preview_world.add_child(stairs)
	var count := 16
	var tread_depth: float = piece.size.z / count
	var tread_height: float = piece.size.y / count
	for index in count:
		var top: float = -piece.size.y * 0.5 + float(index + 1) * tread_height
		var at := Vector3(0.0, top - 0.08, piece.size.z * 0.5 - (float(index) + 0.5) * tread_depth)
		_add_preview_box(stairs, at, Vector3(piece.size.x, 0.16, tread_depth + 0.04),
			_material(color), true)


func _add_spawn_preview(at: Vector3) -> void:
	var marker := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.38
	mesh.bottom_radius = 0.38
	mesh.height = 0.035
	mesh.material = _material(Color("78d0aa"))
	marker.mesh = mesh
	marker.position = at + Vector3.UP * 0.03
	_preview_world.add_child(marker)


func _add_preview_box(parent: Node3D, at: Vector3, size: Vector3,
		material: Material, solid: bool) -> Node3D:
	var root := StaticBody3D.new() if solid else Node3D.new()
	root.position = at
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	box_mesh.material = material
	mesh.mesh = box_mesh
	root.add_child(mesh)
	if solid:
		var collision := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		collision.shape = box_shape
		root.add_child(collision)
	parent.add_child(root)
	return root


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


func _validate_map() -> void:
	var warnings := PackedStringArray()
	var spawn_count := 0
	var stair_floors := [false, false]
	var fixture_bounds: Array[Dictionary] = []
	for index in _objects.size():
		var entry: Dictionary = _objects[index]
		var at: Vector3 = entry.position
		if entry.kind == "spawn":
			spawn_count += 1
		if not at.is_finite():
			warnings.append("Fixture %d is outside the map boundary." % index)
			continue
		if entry.kind != "spawn":
			var local_bounds: AABB = Catalog.assembly_bounds(entry.kind, Catalog.component_ids(entry.kind))
			var world_bounds := Transform3D(Basis(Vector3.UP, float(entry.yaw)), at) * local_bounds
			fixture_bounds.append({"index": index, "kind": entry.kind, "bounds": world_bounds})
		else:
			var spawn_bounds := AABB(at + Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 1.7, 0.6))
			fixture_bounds.append({"index": index, "kind": entry.kind, "bounds": spawn_bounds})
	for first in fixture_bounds.size():
		var first_bounds: AABB = fixture_bounds[first].bounds
		if first_bounds.position.x < -_map_size.x * 0.5 or first_bounds.end.x > _map_size.x * 0.5 \
				or first_bounds.position.z < -_map_size.y * 0.5 or first_bounds.end.z > _map_size.y * 0.5:
			warnings.append("Fixture %d extends beyond the map boundary." % fixture_bounds[first].index)
		for second in range(first):
			var second_bounds: AABB = fixture_bounds[second].bounds
			if first_bounds.intersects(second_bounds):
				warnings.append("Fixtures %d and %d overlap." % [
					fixture_bounds[first].index, fixture_bounds[second].index])
	for index in _structure.size():
		var piece: Dictionary = _structure[index]
		var at: Vector3 = piece.position
		var size: Vector3 = piece.size
		var bounds := Transform3D(Basis(Vector3.UP, float(piece.yaw)), at) * AABB(-size * 0.5, size)
		if piece.kind == "stair" and is_equal_approx(size.y, FLOOR_HEIGHT):
			var lower_floor := roundi((at.y - size.y * 0.5) / FLOOR_HEIGHT)
			if lower_floor >= 0 and lower_floor < stair_floors.size():
				stair_floors[lower_floor] = true
		if not at.is_finite() or not size.is_finite() or size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0 \
				or bounds.position.x < -_map_size.x * 0.5 or bounds.end.x > _map_size.x * 0.5 \
				or bounds.position.z < -_map_size.y * 0.5 or bounds.end.z > _map_size.y * 0.5:
			warnings.append("Structure %d is invalid or outside the map boundary." % index)
		if piece.kind in ["wall", "rail"]:
			for fixture: Dictionary in fixture_bounds:
				if bounds.intersects(fixture.bounds):
					warnings.append("Structure %d intersects fixture %d." % [index, fixture.index])
					break
	for lower_floor in stair_floors.size():
		if not stair_floors[lower_floor]:
			warnings.append("Add a staircase between levels %d and %d." % [lower_floor + 1, lower_floor + 2])
	if spawn_count < 2:
		warnings.append("Add at least two combat spawns.")
	if warnings.is_empty():
		_status.text = "Validation passed: %d fixtures, %d structure pieces, and %d spawns." % [
			_objects.size(), _structure.size(), spawn_count]
	else:
		_status.text = "Validation found %d issue%s. %s" % [
			warnings.size(), "" if warnings.size() == 1 else "s", warnings[0]]


func _refresh_status() -> void:
	_status.text = "%s | %d fixtures | %d structure pieces | saved separately from The Atrium." % [
		_map_name if not _map_name.is_empty() else "Untitled Map", _objects.size(), _structure.size()]


func _redraw_map() -> void:
	_plan.queue_redraw()
	_preview_dirty = true


func _display_name(kind: String) -> String:
	var special_names := {
		"spawn": "Combat spawn",
		"wall": "Full-height wall",
		"rail": "Low rail",
		"door": "Doorway marker",
		"stair": "Staircase",
	}
	if special_names.has(kind):
		return str(special_names[kind])
	return Catalog.display_name(kind)


func _save_current() -> void:
	if _touch and not _has_file:
		_show_save_dialog()
	else:
		_save_map()


func _show_save_dialog() -> void:
	var file_name := _map_name.to_snake_case() if not _map_name.is_empty() else "untitled"
	if _touch:
		_touch_files(true, file_name.validate_filename())
		return
	_save_dialog.current_file = file_name + ".cfg"
	_save_dialog.popup_centered_ratio(0.55)


func _show_load_dialog() -> void:
	if _touch:
		_touch_files(false)
		return
	_load_dialog.popup_centered_ratio(0.55)


func _touch_files(saving: bool, initial := "") -> void:
	# A single tap selects a local draft; no desktop file browser or double-click.
	var dialog := ConfirmationDialog.new()
	dialog.title = "Save map" if saving else "Load map"
	dialog.ok_button_text = "Save" if saving else "Load"
	dialog.dialog_hide_on_ok = false
	for button in [dialog.get_ok_button(), dialog.get_cancel_button()]:
		button.custom_minimum_size = Vector2(120, 52)
	add_child(dialog)
	dialog.canceled.connect(dialog.queue_free)
	var content := VBoxContainer.new()
	dialog.add_child(content)
	var name_field := LineEdit.new()
	name_field.placeholder_text = "Map file name"
	name_field.custom_minimum_size.y = 52
	name_field.text = initial
	name_field.editable = saving
	content.add_child(name_field)
	var message := _label("Saved on this device")
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	var files := VBoxContainer.new()
	files.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(files)
	for file in DirAccess.get_files_at("user://custom_maps"):
		if file.ends_with(".cfg"):
			_add_button(files, file.get_basename(), func(): name_field.text = file.get_basename())
	if not saving:
		dialog.get_ok_button().disabled = files.get_child_count() == 0
		message.text = "Tap a map to select it." if files.get_child_count() else "No saved maps on this device."
	dialog.confirmed.connect(func():
		var stem := name_field.text.strip_edges().trim_suffix(".cfg")
		if stem.is_empty() or not stem.is_valid_filename():
			message.text = "Enter a valid file name."
			return
		var path := "user://custom_maps".path_join(stem + ".cfg")
		if saving:
			if FileAccess.file_exists(path) and dialog.get_meta("overwrite", "") != path:
				dialog.set_meta("overwrite", path)
				message.text = "Tap Save again to replace %s." % stem
				return
			_save_map(path)
		else:
			_load_map(path)
		dialog.queue_free()
	)
	var bounds := get_viewport().get_visible_rect().size
	dialog.popup_centered(Vector2i(minf(520, bounds.x - 40), minf(460, bounds.y - 100)))


func _save_map(path := _current_path) -> void:
	var file := ConfigFile.new()
	file.set_value("map", "name", _map_name if not _map_name.is_empty() else "Untitled Map")
	file.set_value("map", "width", _map_size.x)
	file.set_value("map", "depth", _map_size.y)
	file.set_value("map", "fixtures", _objects)
	file.set_value("map", "structure", _structure)
	var error := file.save(path)
	if error == OK:
		_current_path = path
		_has_file = true
		_status.text = "Saved custom map to %s. The Atrium files were not changed." % path
	else:
		_status.text = "Could not save map: %s" % error_string(error)


func _publish_map() -> void:
	var map_data := {
		"name": _map_name if not _map_name.is_empty() else "Untitled Map",
		"width": _map_size.x,
		"depth": _map_size.y,
		"fixtures": _objects.duplicate(true),
		"structure": _structure.duplicate(true),
	}
	var validation_error := CustomMapLibrary.validate_map_data(map_data)
	if not validation_error.is_empty():
		_status.text = "Cannot publish: %s" % validation_error
		return
	var slug: String = str(map_data.get("name", "Untitled Map")).to_lower().strip_edges().replace(" ", "_")
	var safe_name := RegEx.new()
	safe_name.compile("[^a-z0-9_-]+")
	slug = safe_name.sub(slug, "_", true).trim_prefix("_").trim_suffix("_")
	if slug.is_empty():
		slug = "custom_map"
	var path := CustomMapLibrary.SERVER_LIBRARY_PATH.path_join(slug + ".cfg")
	if FileAccess.file_exists(path):
		_status.text = "A published map named '%s' already exists." % slug
		return
	var error := CustomMapLibrary.save_published_map(map_data, path)
	if error != OK:
		_status.text = "Could not publish map file: %s" % error_string(error)
		return
	_status.text = (
		"Published %s for Private Session. Copy it to the dedicated server's user://custom_maps/published/ "
		+ "folder and restart the server to make it playable online."
	) % path


func _load_map(path: String) -> void:
	var file := ConfigFile.new()
	var error := file.load(path)
	if error != OK:
		_status.text = "Could not load map: %s" % error_string(error)
		return
	var width: Variant = file.get_value("map", "width", 32.0)
	var depth: Variant = file.get_value("map", "depth", 24.0)
	var fixtures: Variant = file.get_value("map", "fixtures", [])
	var structure: Variant = file.get_value("map", "structure", [])
	if typeof(width) not in [TYPE_INT, TYPE_FLOAT] or typeof(depth) not in [TYPE_INT, TYPE_FLOAT] \
			or float(width) < 8.0 or float(width) > 100.0 or float(depth) < 8.0 or float(depth) > 100.0 \
			or not fixtures is Array or fixtures.size() > 1000 \
			or not structure is Array or structure.size() > 1000:
		_status.text = "Invalid custom map file."
		return
	var checked_fixtures: Array[Dictionary] = []
	for entry in fixtures:
		if not entry is Dictionary:
			_status.text = "Invalid fixture in custom map file."
			return
		var kind := str(entry.get("kind", ""))
		var position: Variant = entry.get("position")
		var yaw: Variant = entry.get("yaw")
		if (kind != "spawn" and (kind not in Catalog.KINDS or kind in EXCLUDED_KINDS)) \
				or not position is Vector3 or not position.is_finite() \
				or typeof(yaw) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(yaw)):
			_status.text = "Invalid fixture in custom map file."
			return
		checked_fixtures.append({"kind": kind, "position": position, "yaw": float(yaw)})
	var checked_structure: Array[Dictionary] = []
	for piece in structure:
		if not piece is Dictionary:
			_status.text = "Invalid structure in custom map file."
			return
		var kind := str(piece.get("kind", ""))
		var position: Variant = piece.get("position")
		var size: Variant = piece.get("size")
		var yaw: Variant = piece.get("yaw")
		if kind not in ["wall", "rail", "door", "stair"] or not position is Vector3 or not position.is_finite() \
				or not size is Vector3 or not size.is_finite() \
				or minf(size.x, minf(size.y, size.z)) <= 0.0 \
				or typeof(yaw) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(yaw)):
			_status.text = "Invalid structure in custom map file."
			return
		checked_structure.append({
			"kind": kind, "position": position, "size": size, "yaw": float(yaw),
		})
	_map_name = str(file.get_value("map", "name", "Untitled Map")).strip_edges()
	_map_size = Vector2(float(width), float(depth))
	_objects = checked_fixtures
	_structure = checked_structure
	_current_path = path
	_has_file = true
	_floor_index = 0
	_floor_picker.select(0)
	_undo.clear()
	_redo.clear()
	_name_field.text = _map_name
	_width_field.value = _map_size.x
	_depth_field.value = _map_size.y
	_refresh_status()
	_redraw_map()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		match key_event.keycode:
			KEY_Z:
				if Input.is_key_pressed(KEY_SHIFT):
					_redo_edit()
				else:
					_undo_edit()
			KEY_Y:
				_redo_edit()
			KEY_S:
				_save_current()


func _capture_state() -> Dictionary:
	return {
		"name": _map_name,
		"size": _map_size,
		"objects": _objects.duplicate(true),
		"structure": _structure.duplicate(true),
	}


func _record_undo() -> void:
	_undo.append(_capture_state())
	if _undo.size() > 100:
		_undo.pop_front()
	_redo.clear()


func _restore_state(state: Dictionary) -> void:
	_restoring_state = true
	_map_name = state.name
	_map_size = state.size
	_objects.assign(state.objects)
	_structure.assign(state.structure)
	_name_field.text = _map_name
	_width_field.value = _map_size.x
	_depth_field.value = _map_size.y
	_restoring_state = false
	_selected_object = -1
	_selected_structure = -1
	_refresh_status()
	_redraw_map()


func _undo_edit() -> void:
	if _undo.is_empty():
		return
	_redo.append(_capture_state())
	_restore_state(_undo.pop_back())


func _redo_edit() -> void:
	if _redo.is_empty():
		return
	_undo.append(_capture_state())
	_restore_state(_redo.pop_back())
