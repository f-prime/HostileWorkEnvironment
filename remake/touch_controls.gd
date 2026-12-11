extends Control
## Mobile web input. A finger owns its original control until it is lifted.

signal action(name: String, pressed: bool)
signal look(delta: Vector2)
signal interrupted
signal tapped(point: Vector2)

const LABELS := {"attack":"Throw", "charged_throw":"Block", "interact":"Grab", "jump":"Jump", "slide":"Crouch", "shove":"Special", "menu":"Menu", "scoreboard":"Review", "back":"Back", "place_shield":"Place", "sprint":"Sprint"}
const STICK_RADIUS := 1.45
# Strokes on a 20 × 20 grid, independent of platform fonts.
const GLYPHS := {
	"menu": [[3,5,17,5],[3,10,17,10],[3,15,17,15]],
	"scoreboard": [[4,16,4,10],[10,16,10,3],[16,16,16,7]],
	"back": [[9,3,2,10,9,17],[2,10,18,10]],
	"jump": [[3,10,10,3,17,10],[10,3,10,15],[3,18,17,18]],
	"crouch": [[3,8,10,15,17,8],[10,2,10,15],[3,18,17,18]],
	"down": [[3,4,10,10,17,4],[3,11,10,17,17,11]],
	"escape": [[7,3,2,10,7,17],[13,3,18,10,13,17]],
	"swap": [[2,6,17,6,13,2],[18,14,3,14,7,18]],
	"drop": [[10,1,10,13],[5,8,10,13,15,8],[2,13,2,18,18,18,18,13]],
	"release": [[3,3,17,17],[3,17,17,3]],
	"exit": [[10,2,3,2,3,18,10,18],[7,10,19,10],[14,5,19,10,14,15]],
	"use": [[10,2,17,2,17,18,10,18],[1,10,13,10],[8,5,13,10,8,15]],
	"block": [[10,2,18,5,16,13,10,18,4,13,2,5,10,2]],
	"place": [[4,2,16,2,16,12,10,15,4,12,4,2],[2,18,18,18]],
	"secondary": [[10,1,10,7],[10,13,10,19],[1,10,7,10],[13,10,19,10]],
	"special": [[11,1,3,12,9,12,8,19,17,8,11,8,11,1]],
	"shove": [[3,4,9,10,3,16],[10,4,16,10,10,16]],
	"sprint": [[3,10,10,4,17,10],[3,17,10,11,17,17]],
}

static func supported() -> bool:
	return OS.has_feature("web") and DisplayServer.is_touchscreen_available()

var fingers := {}
var movement := Vector2.ZERO
var last_point := Vector2.ZERO
var swiping := false
var holding := false
var elapsed := 0.0
var hold_delay := 0.15
var can_throw := false
var icons := {}
var mode := ""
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
	holding = false
	jump_pending = false
	if was_active:
		interrupted.emit()
	queue_redraw()

func held(key: String) -> bool:
	if key == "sprint":
		return movement.y <= -0.92
	if key == "attack" and holding:
		return true
	return fingers.values().has(key)

func _unit() -> float:
	return minf(size.x / 11.0, size.y / 9.0)

func _process(delta: float) -> void:
	if held("look") and not swiping and not holding and can_throw and mode == "play" and not held("attack"):
		elapsed += delta
		if elapsed >= hold_delay:
			holding = true
			action.emit("attack", true)
			queue_redraw()

func _buttons() -> Dictionary:
	var u := _unit()
	var result := {"menu": Vector2(1.1*u, 0.7*u)}
	if mode == "screen":
		result["back"] = Vector2(0.95*u, size.y - 0.75*u)
		return result
	var base := size - Vector2(1.15, 1.25)*u
	var col := Vector2.LEFT*1.5*u
	var row := Vector2.UP*1.5*u
	result["jump"] = base + row
	if icons.has("interact"):
		result["interact"] = base + col + row
	if mode == "play":
		result["move"] = Vector2(2.1*u, size.y - 2.1*u)
		result["slide"] = base
		result["scoreboard"] = Vector2(3.1*u, 0.7*u)
		if icons.has("shove"):
			result["shove"] = base + 2*col + row
		for key in ["charged_throw", "place_shield"]:
			if icons.has(key):
				result[key] = base + col
	return result

func _bar(key: String) -> bool:
	return key in ["menu", "scoreboard", "back"]

func _bar_rect(center: Vector2, key: String) -> Rect2:
	var half := Vector2(0.82, 0.4) * _unit()
	return Rect2(center - half, half * 2)

func _hits(key: String, point: Vector2, center: Vector2) -> bool:
	return _bar_rect(center, key).has_point(point) if _bar(key) else point.distance_to(center) <= _unit()*(STICK_RADIUS if key == "move" else 0.7)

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
			key = "look"
		if key != "" and not held(key):
			fingers[event.index] = key
			if key == "look":
				last_point = point
				swiping = false
				elapsed = 0.0
			elif key == "move":
				movement = _axis(point, buttons.move)
			else:
				if key == "jump" and mode == "play":
					jump_pending = true
				action.emit(key, true)
	elif fingers.has(event.index):
		var key: String = fingers[event.index]
		if event is InputEventScreenDrag:
			if key == "look":
				if swiping or point.distance_to(last_point) > _unit()*0.14:
					swiping = true
					look.emit(point - last_point)
					last_point = point
			elif key == "move":
				movement = _axis(point, _buttons().move)
		else:
			if event.canceled:
				clear()
				get_viewport().set_input_as_handled()
				return
			fingers.erase(event.index)
			if key == "look":
				if holding:
					holding = false
					action.emit("attack", false)
				elif not swiping and not held("attack") and point.distance_to(last_point) <= _unit()*0.14:
					tapped.emit(event.position)
			elif key == "move":
				movement = Vector2.ZERO
			else:
				action.emit(key, false)
	elif mode == "screen":
		return
	queue_redraw()
	get_viewport().set_input_as_handled()

func _axis(point: Vector2, center: Vector2) -> Vector2:
	var value := ((point - center) / (_unit()*STICK_RADIUS)).limit_length()
	return Vector2.ZERO if value.length() < 0.12 else value

func _draw_stick(center: Vector2) -> void:
	var u := _unit()*STICK_RADIUS
	draw_circle(center, u, Color(0.04, 0.07, 0.11, 0.30), true, -1, true)
	draw_arc(center, u, 0, TAU, 48, Color(1,1,1,0.44), 1.5, true)
	draw_circle(center + movement*u*0.60, u*0.40, Color(0.78,0.84,0.9,0.52), true, -1, true)
	if held("sprint"):
		_draw_icon(center + Vector2.UP*u*1.25, "sprint")

func _draw() -> void:
	var u := _unit()
	var buttons := _buttons()
	for key: String in buttons:
		var center: Vector2 = buttons[key]
		var pressed := held(key)
		var fill := Color(0.21, 0.28, 0.36, 0.78) if pressed else Color(0.04, 0.07, 0.11, 0.34)
		if _bar(key):
			var rect := _bar_rect(center, key)
			draw_rect(rect, fill)
			draw_rect(rect, Color(0.75,0.8,0.87,0.7), false, 1.0)
		elif key == "move":
			_draw_stick(center)
			continue
		else:
			draw_circle(center, u*0.60, fill, true, -1, true)
			draw_arc(center, u*0.60, 0, TAU, 32, Color(1,1,1,0.44), 1.2, true)
		_draw_icon(center, icons.get(key, "crouch" if key == "slide" else key))

func _draw_icon(center: Vector2, icon: String) -> void:
	var scale_px := _unit() * 0.037
	var tint := Color("#ffd17a") if icon == "special" else Color(1, 1, 1, 0.88)
	for stroke: Array in GLYPHS[icon]:
		var points := PackedVector2Array()
		for i in range(0, stroke.size(), 2):
			points.append(center + Vector2(stroke[i] - 10, stroke[i+1] - 10) * scale_px)
		draw_polyline(points, tint, maxf(1.6, scale_px*2.2), true)
