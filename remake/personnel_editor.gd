extends PanelContainer

signal changed(choices: PackedByteArray)

const Personnel = preload("res://remake/personnel.gd")
const DeskSupplies = preload("res://remake/desk_supplies.gd")
var choices := Personnel.clean(null)
var _values: Array[Button] = []
var _rows: Array[Control] = []
var _status: Label
var _preview: RumbleActor
var _desk_preview: DeskSupplies
var _show_desk := false
var _preview_camera: Camera3D
var _viewport: SubViewport
var _preview_parent: Control
var _preview_image: TextureRect
var _dress_tab: Button


func build(workstation: bool) -> void:
	var column := VBoxContainer.new()
	add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_dress_tab = Button.new()
	_dress_tab.text = "Dress Code"
	header.add_child(_dress_tab)
	_dress_tab.pressed.connect(_section.bind(false))
	if workstation:
		var desk := Button.new()
		desk.text = "Desk Décor"
		header.add_child(desk)
		desk.pressed.connect(_section.bind(true))
	var reset := Button.new()
	reset.text = "Reset"
	header.add_child(reset)
	reset.pressed.connect(_reset_section)
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(fields)
	for field: String in Personnel.FIELDS:
		var i := _values.size()
		var row := HBoxContainer.new()
		fields.add_child(row)
		_rows.append(row)
		var title := Label.new()
		title.text = field
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		var previous := Button.new()
		previous.text = "‹"
		previous.accessibility_name = "Previous " + field
		previous.pressed.connect(_cycle.bind(i, -1))
		row.add_child(previous)
		var next := Button.new()
		next.custom_minimum_size.x = 140
		next.pressed.connect(_cycle.bind(i, 1))
		row.add_child(next)
		_values.append(next)
	_preview_parent = content
	visibility_changed.connect(_refresh_preview)
	_status = Label.new()
	_status.text = "Changes are saved as you go."
	column.add_child(_status)
	_section(false)
	set_choices(choices)


func focus_editor() -> void:
	_dress_tab.grab_focus()


func _build_preview(parent: Control) -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(252, 380)
	_viewport.own_world_3d = true
	add_child(_viewport)
	_preview_image = TextureRect.new()
	_preview_image.texture = _viewport.get_texture()
	_preview_image.custom_minimum_size = Vector2(220, 0)
	_preview_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_preview_image)
	var camera := Camera3D.new()
	_preview_camera = camera
	_viewport.add_child(camera)
	camera.position = Vector3(1.10, 1.36, -3.30)
	camera.fov = 39
	camera.look_at(Vector3(0, 1.04, 0))
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -140, 0)
	light.shadow_enabled = true
	light.light_energy = 0.95
	_viewport.add_child(light)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("d6bade")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.55
	camera.environment = environment
	_preview = RumbleActor.new()
	_preview.simulation_enabled = false
	_viewport.add_child(_preview)
	_preview.process_mode = Node.PROCESS_MODE_DISABLED
	_preview.set_personnel(choices)


func _refresh_preview() -> void:
	if not is_visible_in_tree():
		if _viewport:
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if not _viewport:
		_build_preview(_preview_parent)
	if _show_desk and not _desk_preview:
		_desk_preview = DeskSupplies.new()
		_viewport.add_child(_desk_preview)
		var menu := get_tree().get_first_node_in_group("session_menu") as SessionMenu
		_desk_preview.build_decor_preview(menu.player_name if menu else "Employee", choices)
		_desk_preview.set_process(false)
	_preview.visible = not _show_desk
	if _desk_preview:
		_desk_preview.visible = _show_desk
		_desk_preview.update_desk(45.0, choices)
	_preview_camera.position = Vector3(1.0, 1.55, 2.6) if _show_desk else Vector3(1.10, 1.36, -3.30)
	_preview_camera.look_at(Vector3(0, 0.79 if _show_desk else 1.04, 0))
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _exit_tree() -> void:
	if is_instance_valid(_preview_image):
		_preview_image.texture = null


func set_choices(value: PackedByteArray) -> void:
	choices = Personnel.clean(value)
	var fields := Personnel.FIELDS.values()
	for i in _values.size():
		_values[i].text = fields[i][choices[i]]
		_values[i].accessibility_name = "%s: %s. Change option" % [Personnel.FIELDS.keys()[i], _values[i].text]
	if _preview:
		_preview.set_personnel(choices)
	_refresh_preview()


func set_save_status(ok: bool) -> void:
	_status.text = "Changes are saved as you go." if ok else "Could not save changes on this device."


func _section(desk: bool) -> void:
	_show_desk = desk
	for i in _rows.size():
		_rows[i].visible = (i >= Personnel.DRESS_FIELDS) == desk
	_refresh_preview()


func _cycle(index: int, direction: int) -> void:
	choices[index] = posmod(choices[index] + direction, Personnel.FIELDS.values()[index].size())
	set_choices(choices)
	changed.emit(choices)


func _reset_section() -> void:
	for i in _rows.size():
		if _rows[i].visible:
			choices[i] = 0
	set_choices(choices)
	changed.emit(choices)
