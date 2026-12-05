extends RefCounted
## Desktop Web pointer lock can be denied when a network update opens a view.
## Retry from a real mouse press, and never feed that click into gameplay.
var capture_button := MOUSE_BUTTON_NONE
var awaiting_motion := false
var button_transition := false


func consumes(event: InputEvent) -> bool:
	if not OS.has_feature("web"):
		return false
	if event is InputEventMouseButton:
		button_transition = true
		if not event.pressed and event.button_index == capture_button:
			capture_button = MOUSE_BUTTON_NONE
			return true
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				capture_button = event.button_index
				awaiting_motion = true
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return true
	if event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return true
		return discard_locked_motion(event.screen_relative, DisplayServer.window_get_size())
	return false


func discard_locked_motion(delta: Vector2, window_size: Vector2) -> bool:
	var after_button := button_transition
	button_transition = false
	if awaiting_motion:
		# The first event after locking may span the page cursor and canvas center.
		awaiting_motion = false
		return true
	# Pointer-lock implementations can report a page-sized warp on a
	# button chord change. Keep ordinary aiming while either button is down.
	return after_button and delta.length() > window_size.length() * 0.35
