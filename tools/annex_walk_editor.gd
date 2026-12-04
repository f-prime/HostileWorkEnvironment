extends Node3D
## First-person editor for The Atrium. Aim at furniture or structure, pick it up,
## walk it to a new spot, rotate/delete it, or place a new fixture. Esc returns
## to the overhead plan. This tool is workshop-only; matches never load it.

signal exit_requested

const Arena = preload("res://remake/office_arena.gd")
const Layout = preload("res://tools/annex_layout.gd")
const SAVE_PATH := "user://annex_layout.cfg"
const REACH := 8.0

var host: Node
var world: RumbleArena
var rig: CharacterBody3D
var eye: Camera3D
var mode_label: Label
var detail_label: Label
var hint: Label
var warning_label: Label
var selected_fixture := -1
var selected_structure := -1
var carrying := false
var carry_distance := 2.6
var selected_kind_index := 0
var status_text := "Aim at an object and press E to select or pick it up."
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _place_preview: MeshInstance3D
var _preview_material: StandardMaterial3D
var _selection_box: MeshInstance3D
var _selection_material: StandardMaterial3D
var _show_help := false


func setup(target_host: Node, target_world: RumbleArena) -> void:
	host = target_host
	world = target_world
	rig = CharacterBody3D.new()
	rig.collision_layer = 0
	rig.collision_mask = 1 | 4
	rig.floor_snap_length = 0.3
	add_child(rig)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = Arena.ACTOR_RADIUS
	capsule.height = Arena.ACTOR_HEIGHT
	collision.shape = capsule
	collision.position.y = Arena.ACTOR_HEIGHT * 0.5
	rig.add_child(collision)
	eye = Camera3D.new()
	eye.position.y = 1.54
	rig.add_child(eye)
	eye.make_current()
	rig.position = Vector3(0, 0.08, 7)

	var overlay := CanvasLayer.new()
	add_child(overlay)
	mode_label = Label.new()
	mode_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mode_label.add_theme_font_size_override("font_size", 19)
	overlay.add_child(mode_label)
	detail_label = Label.new()
	detail_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	detail_label.position.y = 30
	detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay.add_child(detail_label)
	warning_label = Label.new()
	warning_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	warning_label.position.y = 56
	warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning_label.add_theme_color_override("font_color", Color("ffb28a"))
	overlay.add_child(warning_label)
	hint = Label.new()
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay.add_child(hint)
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.position = Vector2(-6, -13)
	crosshair.add_theme_font_size_override("font_size", 26)
	crosshair.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	overlay.add_child(crosshair)

	_preview_material = _outline_material(Color(0.45, 0.95, 0.72, 0.26))
	var preview_shape := BoxMesh.new()
	preview_shape.size = Vector3.ONE
	_place_preview = MeshInstance3D.new()
	_place_preview.mesh = preview_shape
	_place_preview.material_override = _preview_material
	_place_preview.visible = false
	add_child(_place_preview)

	_selection_material = _outline_material(Color(1.0, 0.72, 0.25, 0.20))
	_selection_box = MeshInstance3D.new()
	_selection_box.mesh = preview_shape.duplicate()
	_selection_box.material_override = _selection_material
	_selection_box.visible = false
	add_child(_selection_box)
	_refresh_hint()


func _outline_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.35
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	material.render_priority = 10
	return material


func rebind(new_world: RumbleArena) -> void:
	world = new_world


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rig.rotate_y(-event.relative.x * 0.003)
		eye.rotation.x = clampf(eye.rotation.x - event.relative.y * 0.003, -1.4, 1.4)
		return
	if event.is_action_pressed("ui_cancel"):
		if carrying:
			_drop()
		else:
			exit_requested.emit()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif carrying:
			_drop()
		else:
			grab()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if carrying:
			_drop()
		else:
			select_target()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E:
				if carrying:
					_drop()
				else:
					grab()
			KEY_Q:
				select_target()
			KEY_R:
				rotate_selection()
			KEY_DELETE, KEY_BACKSPACE:
				delete_selection()
			KEY_G:
				place_selected_kind()
			KEY_TAB:
				selected_kind_index = (selected_kind_index + 1) % Layout.TYPES.size()
				status_text = "Placeable: " + Layout.TYPES.values()[selected_kind_index]
				_refresh_hint()
			KEY_EQUAL, KEY_KP_ADD:
				carry_distance = clampf(carry_distance + 0.25, 1.0, REACH)
			KEY_MINUS, KEY_KP_SUBTRACT:
				carry_distance = clampf(carry_distance - 0.25, 1.0, REACH)
			KEY_H:
				_show_help = not _show_help
				_refresh_hint()
			KEY_Z:
				if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
					if Input.is_key_pressed(KEY_SHIFT):
						redo()
					else:
						undo()
			KEY_Y:
				if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
					redo()
			KEY_S:
				if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
					if Input.is_key_pressed(KEY_SHIFT):
						save_as()
					else:
						save()
			KEY_F5:
				reset_to_saved()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(world):
		return
	var input: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var speed: float = RumbleActor.RUN_SPEED if Input.is_physical_key_pressed(KEY_SHIFT) else RumbleActor.WALK_SPEED
	var move: Vector3 = rig.basis * Vector3(input.x, 0, input.y) * speed
	rig.velocity.x = move.x
	rig.velocity.z = move.z
	if rig.is_on_floor() and Input.is_action_just_pressed("jump"):
		rig.velocity.y = 6.0
	else:
		rig.velocity.y -= 18.0 * delta
	rig.move_and_slide()
	_update_preview()
	_update_highlight()
	var origin: Vector3 = eye.global_position
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin, origin - eye.global_basis.z * 35.0, 1 | 4)
	var sight: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	var distance: String = "35m+" if sight.is_empty() else "%.1fm" % origin.distance_to(sight.position)
	mode_label.text = "THE ATRIUM / WALK EDITOR   |   " + world.room_name(rig.global_position)
	detail_label.text = status_text if _target_info().is_empty() else "%s   |   %s" % [status_text, _target_info()]
	hint.text = "WASD walk · Shift sprint · Space jump · Sightline %s" % distance
	if _show_help:
		hint.text += "\nE grab/drop · Q select · R rotate · Del delete · G place · Tab fixture · +/- reach · H hide"
		hint.text += "\nCtrl+S save · Ctrl+Shift+S Save As · Ctrl+Z undo · Ctrl+Y redo · F5 reset · Esc plan"


func _target_info() -> String:
	if carrying:
		return "carrying " + _selection_name()
	if selected_fixture >= 0:
		return "selected " + _fixture_name(selected_fixture)
	if selected_structure >= 0:
		return "selected " + _structure_name(selected_structure)
	var hit: Dictionary = _ray_hit()
	if hit.is_empty():
		return ""
	var collider: Object = hit.get("collider") as Object
	if collider != null and collider.has_meta("pickup_ref"):
		var prop: Node3D = collider.get_meta("pickup_ref") as Node3D
		if prop != null and prop.has_meta("kind"):
			return "aiming at " + str(prop.get_meta("kind"))
	return "aiming at geometry"


func _selection_name() -> String:
	if selected_fixture >= 0:
		return _fixture_name(selected_fixture)
	if selected_structure >= 0:
		return _structure_name(selected_structure)
	return "nothing"


func _fixture_name(index: int) -> String:
	var layout: Array = host.call("get_layout") as Array
	if index < 0 or index >= layout.size():
		return "fixture"
	var entry: Dictionary = layout[index]
	var kind: String = str(entry.get("kind", ""))
	return Layout.TYPES.get(kind, kind)


func _structure_name(index: int) -> String:
	var structure: Array = host.call("get_architecture") as Array
	if index < 0 or index >= structure.size():
		return "structure"
	return str((structure[index] as Dictionary).get("kind", "structure")).capitalize()


func _ray_hit(max_distance := REACH) -> Dictionary:
	var origin: Vector3 = eye.global_position
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin, origin - eye.global_basis.z * max_distance, 1 | 4)
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _snapshot() -> Dictionary:
	var layout: Array = host.call("get_layout") as Array
	var structure: Array = host.call("get_architecture") as Array
	return {"fixtures": layout.duplicate(true), "architecture": structure.duplicate(true)}


func _push_undo() -> void:
	_undo.append(_snapshot())
	if _undo.size() > 50:
		_undo.pop_front()
	_redo.clear()


func _discard_undo() -> void:
	if not _undo.is_empty():
		_undo.pop_back()


func _restore(snapshot: Dictionary) -> void:
	host.call("set_layout", (snapshot.get("fixtures") as Array).duplicate(true))
	host.call("set_architecture", (snapshot.get("architecture") as Array).duplicate(true))
	selected_fixture = -1
	selected_structure = -1
	carrying = false
	world = host.call("rebuild_arena") as RumbleArena
	_check_warnings()


func undo() -> void:
	if _undo.is_empty():
		status_text = "Nothing to undo."
		return
	_redo.append(_snapshot())
	_restore(_undo.pop_back())
	status_text = "Undid the last layout change."


func redo() -> void:
	if _redo.is_empty():
		status_text = "Nothing to redo."
		return
	_undo.append(_snapshot())
	_restore(_redo.pop_back())
	status_text = "Redid the layout change."


func select_fixture(index: int) -> void:
	selected_fixture = index
	selected_structure = -1
	host.call("select_fixture", index)
	status_text = "Selected " + _fixture_name(index) + "."


func select_structure(index: int) -> void:
	selected_structure = index
	selected_fixture = -1
	host.call("select_structure", index)
	status_text = "Selected " + _structure_name(index) + "."


func select_target() -> void:
	selected_fixture = -1
	selected_structure = -1
	host.call("clear_selection")
	var hit: Dictionary = _ray_hit()
	if not hit.is_empty():
		var collider: Object = hit.get("collider") as Object
		if collider != null and collider.has_meta("layout_index"):
			var index: int = int(collider.get_meta("layout_index"))
			var layout: Array = host.call("get_layout") as Array
			if index >= 0 and index < layout.size():
				select_fixture(index)
				status_text = "Selected " + _fixture_name(index) + ". Press E to carry it."
				return
	var point: Vector3 = hit.get("position", eye.global_position - eye.global_basis.z * 3.0)
	var fixture := _nearest_fixture(point)
	if fixture >= 0:
		select_fixture(fixture)
		status_text = "Selected " + _fixture_name(fixture) + ". Press E to carry it."
		return
	var structure := _nearest_structure(point)
	if structure >= 0:
		select_structure(structure)
		status_text = "Selected " + _structure_name(structure) + ". Press E to carry it."
		return
	status_text = "No editable target under the crosshair."


func _nearest_fixture(point: Vector3) -> int:
	var layout: Array = host.call("get_layout") as Array
	var best := 1.15
	var found := -1
	for i in layout.size():
		var entry: Dictionary = layout[i]
		var at: Vector3 = entry.get("position", Vector3.ZERO)
		if not at.is_finite():
			continue
		var bounds: AABB = Layout.fixture_bounds(str(entry.get("kind", "")), at, float(entry.get("yaw", 0.0)))
		var distance: float = point.distance_to(point.clamp(bounds.position, bounds.end))
		if distance < best:
			best = distance
			found = i
	return found


func _nearest_structure(point: Vector3) -> int:
	var structure: Array = host.call("get_architecture") as Array
	var best := 1.0
	var found := -1
	for i in structure.size():
		var piece: Dictionary = structure[i]
		if str(piece.get("kind", "")) not in Layout.EDITABLE_STRUCTURES:
			continue
		var bounds: AABB = Layout.structure_bounds(piece)
		var distance: float = point.distance_to(point.clamp(bounds.position, bounds.end))
		if distance < best:
			best = distance
			found = i
	return found


func grab() -> void:
	if carrying:
		_drop()
		return
	_push_undo()
	select_target()
	if selected_fixture >= 0 or selected_structure >= 0:
		carrying = true
		status_text = "Carrying " + _selection_name() + ". Walk and press E or click to drop."
	else:
		_discard_undo()
		status_text = "Nothing under the crosshair to carry."


func _drop_location() -> Vector2:
	var at: Vector3 = eye.global_position - eye.global_basis.z * carry_distance
	var local: Vector3 = world.to_local(at)
	return Vector2(snappedf(local.x, Layout.GRID), snappedf(local.z, Layout.GRID))


func move_selected_to(at: Vector3) -> void:
	if selected_fixture < 0 and selected_structure < 0:
		return
	_push_undo()
	var target := Vector3(snappedf(at.x, Layout.GRID), at.y, snappedf(at.z, Layout.GRID))
	var layout: Array = host.call("get_layout") as Array
	var structure: Array = host.call("get_architecture") as Array
	var valid := false
	if selected_fixture >= 0:
		var entry: Dictionary = layout[selected_fixture]
		target.y = float(entry.get("position", Vector3.ZERO).y)
		valid = Layout.placement_valid(target, structure)
		if valid:
			entry.position = target
	elif selected_structure >= 0:
		var piece: Dictionary = structure[selected_structure]
		target.y = float(piece.get("position", Vector3.ZERO).y)
		valid = absf(target.x) <= Arena.ANNEX_HALF_SIZE.x and absf(target.z) <= Arena.ANNEX_HALF_SIZE.y
		if valid:
			piece.position = target
	if not valid:
		_discard_undo()
		status_text = "Move rejected: keep the object inside the building or on its deck."
		return
	_commit("Moved " + _selection_name() + " to " + str(target) + ".")


func _drop() -> void:
	if not carrying:
		return
	var location: Vector2 = _drop_location()
	move_selected_to(Vector3(location.x, 0.0, location.y))
	carrying = false


func rotate_selection() -> void:
	if selected_fixture < 0 and selected_structure < 0:
		return
	_push_undo()
	var name: String = _selection_name()
	var layout: Array = host.call("get_layout") as Array
	var structure: Array = host.call("get_architecture") as Array
	if selected_fixture >= 0:
		var entry: Dictionary = layout[selected_fixture]
		entry.yaw = fposmod(float(entry.get("yaw", 0.0)) + PI / 4.0, TAU)
	else:
		var piece: Dictionary = structure[selected_structure]
		var size: Vector3 = piece.get("size", Vector3.ONE)
		if str(piece.get("kind", "")) == Arena.ANNEX_STAIR_KIND:
			piece.size = Vector3(-size.z, 0.0, size.x)
		else:
			piece.size = Vector3(size.z, size.y, size.x)
	_commit("Rotated " + name + ".")


func delete_selection() -> void:
	if selected_fixture < 0 and selected_structure < 0:
		return
	_push_undo()
	var name: String = _selection_name()
	var layout: Array = host.call("get_layout") as Array
	var structure: Array = host.call("get_architecture") as Array
	if selected_fixture >= 0:
		layout.remove_at(selected_fixture)
		selected_fixture = -1
	else:
		structure.remove_at(selected_structure)
		selected_structure = -1
	host.call("clear_selection")
	carrying = false
	_commit("Deleted " + name + ".")


func place_selected_kind() -> void:
	var kind: String = Layout.TYPES.keys()[selected_kind_index]
	var floor_y: float = Arena.SECOND_FLOOR_Y if eye.global_position.y > 2.2 else 0.0
	var location: Vector2 = _drop_location()
	var at := Vector3(location.x, floor_y, location.y)
	var structure: Array = host.call("get_architecture") as Array
	if not Layout.placement_valid(at, structure):
		status_text = "Cannot place here. Move over the floor or mezzanine deck."
		return
	_push_undo()
	var layout: Array = host.call("get_layout") as Array
	layout.append({"kind": kind, "position": at, "yaw": -rig.rotation.y})
	selected_fixture = layout.size() - 1
	selected_structure = -1
	host.call("select_fixture", selected_fixture)
	_commit("Placed " + Layout.TYPES[kind] + " at " + str(at) + ".")


func save() -> void:
	save_to(SAVE_PATH)


func save_to(path: String) -> void:
	host.call("save_layout", path)
	status_text = "Saved the edited layout to " + path + "."


func save_as() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	host.call("save_as")
	status_text = "Save As is open. Choose a new layout file."


func reset_to_saved() -> void:
	host.call("reset_to_saved")
	_undo.clear()
	_redo.clear()
	selected_fixture = -1
	selected_structure = -1
	carrying = false
	host.call("clear_selection")
	world = host.call("rebuild_arena") as RumbleArena
	_check_warnings()
	status_text = "Restored the layout saved when the workshop opened."


func _commit(message: String) -> void:
	world = host.call("rebuild_arena") as RumbleArena
	status_text = message
	_check_warnings()


func _check_warnings() -> void:
	var layout: Array = host.call("get_layout") as Array
	var structure: Array = host.call("get_architecture") as Array
	var found: PackedStringArray = Layout.warnings(layout, structure)
	if found.is_empty():
		warning_label.text = ""
		return
	warning_label.text = "LAYOUT WARNINGS: %s" % found[0]
	if found.size() > 1:
		warning_label.text += "  (+%d more)" % (found.size() - 1)


func _update_preview() -> void:
	if not carrying or (selected_fixture < 0 and selected_structure < 0):
		_place_preview.visible = false
		return
	_place_preview.visible = true
	var bounds: AABB
	if selected_fixture >= 0:
		var layout: Array = host.call("get_layout") as Array
		var entry: Dictionary = layout[selected_fixture]
		var at: Vector3 = entry.get("position", Vector3.ZERO)
		bounds = Layout.fixture_bounds(str(entry.get("kind", "")), at, float(entry.get("yaw", 0.0)))
	else:
		var structure: Array = host.call("get_architecture") as Array
		bounds = Layout.structure_bounds(structure[selected_structure])
	var location: Vector2 = _drop_location()
	var target: Vector3 = Vector3(location.x, bounds.get_center().y, location.y)
	_place_preview.position = world.to_global(target)
	_place_preview.scale = bounds.size.maxf(0.18)
	var valid: bool = Layout.placement_valid(Vector3(location.x, bounds.position.y, location.y),
		host.call("get_architecture") as Array)
	_preview_material.albedo_color = Color(0.45, 0.95, 0.72, 0.26) if valid else Color(1.0, 0.35, 0.35, 0.26)


func _update_highlight() -> void:
	if selected_fixture < 0 and selected_structure < 0:
		_selection_box.visible = false
		return
	var bounds: AABB
	if selected_fixture >= 0:
		var layout: Array = host.call("get_layout") as Array
		if selected_fixture >= layout.size():
			_selection_box.visible = false
			return
		var entry: Dictionary = layout[selected_fixture]
		var at: Vector3 = entry.get("position", Vector3.ZERO)
		bounds = Layout.fixture_bounds(str(entry.get("kind", "")), at, float(entry.get("yaw", 0.0)))
	else:
		var structure: Array = host.call("get_architecture") as Array
		if selected_structure >= structure.size():
			_selection_box.visible = false
			return
		bounds = Layout.structure_bounds(structure[selected_structure])
	_selection_box.visible = true
	_selection_box.position = world.to_global(bounds.get_center())
	_selection_box.scale = bounds.size.maxf(0.18)


func _refresh_hint() -> void:
	if hint == null:
		return
	hint.text = "WASD walk · Shift sprint · Space jump · Sightline live"
	if _show_help:
		hint.text += "\nE grab/drop · Q select · R rotate · Del delete · G place · Tab fixture · +/- reach · H hide"
		hint.text += "\nCtrl+S save · Ctrl+Shift+S Save As · Ctrl+Z undo · Ctrl+Y redo · F5 reset · Esc plan"
