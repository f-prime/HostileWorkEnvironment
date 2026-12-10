extends Control
## Mobile web input. A finger owns its original control until it is lifted.

signal action(name: String, pressed: bool)
signal look(delta: Vector2)
signal interrupted

const LABELS := {"attack":"Throw", "charged_throw":"Block", "interact":"Grab", "jump":"Jump", "slide":"Crouch", "shove":"Special", "menu":"Start", "scoreboard":"Select", "back":"Back", "place_shield":"Place", "sprint":"Sprint"}
const FACE := {"sprint":"△", "slide":"○", "jump":"×", "interact":"□"}
const FACE_COLORS := {"sprint":Color("#80e6b5"), "slide":Color("#ffa190"), "jump":Color("#96c5ff"), "interact":Color("#ffafd9")}
const SHOULDERS := {"attack":"R2", "charged_throw":"L2", "shove":"R1", "place_shield":"L1"}
# Full deflection in virtual mouse pixels/second, using the game's look sensitivity.
const LOOK_SPEED := 1000.0

static func supported() -> bool:
	return OS.has_feature("web") and DisplayServer.is_touchscreen_available()

var fingers := {}
var movement: Vector2:
	get:
		return Vector2.UP if held("move") else Vector2.ZERO
var turning := Vector2.ZERO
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
	turning = Vector2.ZERO
	jump_pending = false
	if was_active:
		interrupted.emit()
	queue_redraw()

func held(key: String) -> bool:
	return fingers.values().has(key)

func _unit() -> float:
	return minf(size.x / 15.0, size.y / 10.0)

func _look_stick() -> Vector2:
	return size - Vector2(1.6, 1.4)*_unit()

func _process(delta: float) -> void:
	if not turning.is_zero_approx():
		look.emit(turning * LOOK_SPEED * delta)

func _buttons() -> Dictionary:
	var u := _unit()
	var result := {"menu": Vector2(1.1*u, 0.7*u)}
	if mode == "screen":
		result["back"] = Vector2(0.95*u, size.y - 0.75*u)
		return result
	var base := Vector2(1.4*u, size.y - 1.4*u)
	var col := Vector2.RIGHT*1.5*u
	var row := Vector2.UP*1.5*u
	result["attack"] = base + 1.4*col
	result["jump"] = base + 2.4*col
	result["interact"] = base + 3.4*col
	if mode == "play":
		result["move"] = base
		result["sprint"] = base + 1.25*row
		result["charged_throw"] = result.attack + row
		result["slide"] = result.jump + row
		result["shove"] = result.interact + row
		result["scoreboard"] = Vector2(3.1*u, 0.7*u)
		if shield:
			result["place_shield"] = result.charged_throw + row
	return result

func _bar(key: String) -> bool:
	return key in ["menu", "scoreboard", "back"]

func _bar_rect(center: Vector2, key: String) -> Rect2:
	var half := Vector2(0.82, 0.4) * _unit()
	return Rect2(center - half, half * 2)

func _hits(key: String, point: Vector2, center: Vector2) -> bool:
	return _bar_rect(center, key).has_point(point) if _bar(key) else point.distance_to(center) <= _unit()*(1.0 if key == "move" else 0.62)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if mode in ["play", "desk"] and event is InputEventMouseMotion:
		# Some mobile browsers deliver mouse motion alongside a touch drag.
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		var key := ""
		var buttons := _buttons()
		for candidate: String in buttons:
			if _hits(candidate, point, buttons[candidate]):
				key = candidate
				break
		if key == "":
			if mode == "screen":
				return # Let Godot emulate ordinary clicks on the workstation.
			if point.distance_to(_look_stick()) <= _unit():
				key = "look"
		if key != "" and not held(key):
			fingers[event.index] = key
			if key == "look":
				turning = _axis(point, _look_stick())
			elif key != "move":
				if key == "jump" and mode == "play":
					jump_pending = true
				action.emit(key, true)
	elif fingers.has(event.index):
		var key: String = fingers[event.index]
		if event is InputEventScreenDrag:
			if key == "look":
				turning = _axis(point, _look_stick())
		else:
			if event.canceled:
				clear()
				get_viewport().set_input_as_handled()
				return
			fingers.erase(event.index)
			if key == "look":
				turning = Vector2.ZERO
			elif key != "move":
				action.emit(key, false)
	elif mode == "screen":
		return
	queue_redraw()
	get_viewport().set_input_as_handled()

func _axis(point: Vector2, center: Vector2) -> Vector2:
	var value := ((point - center) / _unit()).limit_length()
	return Vector2.ZERO if value.length() < 0.12 else value

func _draw_stick(center: Vector2, axis: Vector2, caption: String) -> void:
	var u := _unit()
	draw_circle(center, u, Color(0.04, 0.07, 0.11, 0.30), true, -1, true)
	draw_arc(center, u, 0, TAU, 48, Color(1,1,1,0.44), 1.5, true)
	draw_circle(center + axis*u*0.60, u*0.40, Color(0.78,0.84,0.9,0.52), true, -1, true)
	draw_string(ThemeDB.fallback_font, center + Vector2(-u, 0.72*u), caption, HORIZONTAL_ALIGNMENT_CENTER, 2*u, maxi(12,int(u*0.23)), Color.WHITE)

func _draw() -> void:
	var u := _unit()
	if mode in ["play", "desk"]:
		_draw_stick(_look_stick(), turning, "Look")
	var buttons := _buttons()
	for key: String in buttons:
		var center: Vector2 = buttons[key]
		var pressed := held(key)
		var fill := Color(0.21, 0.28, 0.36, 0.78) if pressed else Color(0.04, 0.07, 0.11, 0.34)
		if _bar(key):
			var rect := _bar_rect(center, key)
			draw_rect(rect, fill)
			draw_rect(rect, Color(0.75,0.8,0.87,0.7), false, 1.0)
			_caption(center, LABELS[key], 0.28, rect.size.x)
		elif key == "move":
			draw_circle(center, u, fill, true, -1, true)
			draw_arc(center, u, 0, TAU, 48, Color(1,1,1,0.44), 1.5, true)
			_caption(center - Vector2.DOWN*0.18*u, "↑", 0.65, 2*u)
			_caption(center + Vector2.DOWN*0.4*u, "Move", 0.32, 2*u)
		else:
			draw_circle(center, u*0.60, fill, true, -1, true)
			draw_arc(center, u*0.60, 0, TAU, 32, Color(1,1,1,0.44), 1.2, true)
			if key in FACE:
				_caption(center - Vector2.DOWN*0.12*u, FACE[key], 0.53, u*1.2, FACE_COLORS[key])
			else:
				_caption(center - Vector2.DOWN*0.12*u, SHOULDERS[key], 0.37, u*1.2)
			_caption(center + Vector2.DOWN*0.30*u, slide_label if key == "slide" else LABELS[key], 0.24, u*1.2)

func _caption(center: Vector2, text: String, scale_factor: float, width: float, color := Color.WHITE) -> void:
	var font_size := maxi(9, roundi(_unit()*scale_factor))
	draw_string(ThemeDB.fallback_font, center + Vector2(-width*0.5, font_size*0.34), text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
