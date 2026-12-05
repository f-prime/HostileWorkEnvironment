extends Control
## Mobile web input. A finger owns its original control until it is lifted.

signal action(name: String, pressed: bool)
signal look(delta: Vector2)
signal interrupted

const LABELS := {"attack":"Attack", "charged_throw":"Aim", "interact":"Grab", "jump":"Jump", "slide":"Crouch", "shove":"Special", "menu":"Menu", "scoreboard":"Score", "back":"Back", "place_shield":"Place"}

static func supported() -> bool:
	return OS.has_feature("web") and DisplayServer.is_touchscreen_available()

var fingers := {}
var movement := Vector2.ZERO
var mode := ""
var shield := false
var slide_label := "Crouch"
var jump_pending := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_window().focus_exited.connect(clear)
	resized.connect(clear)
	hide()

func set_mode(next: String) -> void:
	if next != mode:
		clear()
		mode = next
		visible = not mode.is_empty()
		queue_redraw()

func clear() -> void:
	var was_active := not fingers.is_empty()
	fingers.clear()
	movement = Vector2.ZERO
	jump_pending = false
	if was_active:
		interrupted.emit()
	queue_redraw()

func held(key: String) -> bool:
	return fingers.values().has(key)

func _unit() -> float:
	return minf(size.x / 11.0, size.y / 6.4)

func _stick() -> Vector2:
	return Vector2(1.55 * _unit(), size.y - 1.55 * _unit())

func _buttons() -> Dictionary:
	var u := _unit()
	var edge := Vector2(size.x, size.y)
	var result := {"menu": Vector2(size.x - 0.7*u, 0.7*u)}
	if mode == "screen":
		result["back"] = Vector2(0.75*u, size.y - 0.75*u)
		return result
	result["attack"] = edge - Vector2(0.85, 1.55)*u
	result["interact"] = edge - Vector2(2.12, 0.76)*u
	result["jump"] = edge - Vector2(2.12, 2.18)*u
	if mode == "play":
		result["charged_throw"] = edge - Vector2(3.45, 2.18)*u
		result["slide"] = edge - Vector2(3.45, 0.76)*u
		result["shove"] = edge - Vector2(0.85, 2.95)*u
		result["scoreboard"] = Vector2(size.x - 2.0*u, 0.7*u)
		if shield:
			result["place_shield"] = edge - Vector2(4.78, 0.76)*u
	return result

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		var key := ""
		var buttons := _buttons()
		for candidate: String in buttons:
			if point.distance_to(buttons[candidate]) <= _unit()*0.64:
				key = candidate
				break
		if key == "":
			if mode == "screen":
				return # Let Godot emulate ordinary clicks on the workstation.
			key = "move" if mode == "play" and point.x < size.x*0.45 else "look"
		if not held(key):
			fingers[event.index] = key
			if key == "move":
				_move(point)
			else:
				if key == "jump" and mode == "play":
					jump_pending = true
				action.emit(key, true)
	elif fingers.has(event.index):
		var key: String = fingers[event.index]
		if event is InputEventScreenDrag:
			if key in ["look", "attack", "charged_throw"] and mode != "screen":
				look.emit(event.relative)
			elif key == "move":
				_move(point)
		else:
			if event.canceled:
				clear()
				get_viewport().set_input_as_handled()
				return
			fingers.erase(event.index)
			if key == "move":
				movement = Vector2.ZERO
			else:
				action.emit(key, false)
	elif mode == "screen":
		return
	queue_redraw()
	get_viewport().set_input_as_handled()

func _move(point: Vector2) -> void:
	movement = ((point - _stick()) / _unit()).limit_length()
	if movement.length() < 0.12:
		movement = Vector2.ZERO

func _draw() -> void:
	var u := _unit()
	if mode == "play":
		draw_circle(_stick(), u, Color(0.05, 0.09, 0.12, 0.46), true, -1, true)
		draw_circle(_stick() + movement*u*0.68, u*0.32, Color(1,1,1,0.65), true, -1, true)
	var buttons := _buttons()
	for key: String in buttons:
		var center: Vector2 = buttons[key]
		draw_circle(center, u*0.58, Color(0.10, 0.22, 0.27, 0.85 if held(key) else 0.58), true, -1, true)
		draw_string(ThemeDB.fallback_font, center + Vector2(-u*0.58,u*0.08), slide_label if key == "slide" else LABELS[key], HORIZONTAL_ALIGNMENT_CENTER, u*1.16, maxi(12,int(u*0.24)), Color.WHITE)
