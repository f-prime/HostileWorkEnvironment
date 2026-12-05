extends SceneTree


func _initialize() -> void:
	var mouse := preload("res://remake/browser_mouse_look.gd").new()
	var window := Vector2(1280, 720)
	var ok := true
	for size in [window, window * 2.0]:
		mouse.awaiting_motion = true
		ok = mouse.discard_locked_motion(size * 0.5, size) and ok
		# The release of LMB while RMB is held can be followed by a cursor warp.
		mouse.button_transition = true
		ok = mouse.discard_locked_motion(Vector2.DOWN * size.y, size) and ok
		ok = not mouse.discard_locked_motion(Vector2(3, 5), size) and ok
		# Don't cap continuous fast turns or swallow real motion on a normal click.
		ok = not mouse.discard_locked_motion(Vector2.RIGHT * size.x, size) and ok
		mouse.button_transition = true
		ok = not mouse.discard_locked_motion(Vector2(4, -7), size) and ok
	if not ok:
		push_error("Pointer-lock discontinuity leaked into aim or swallowed normal look")
	else:
		print("FOCUSED MOUSE LOOK: PASS")
	quit(0 if ok else 1)
