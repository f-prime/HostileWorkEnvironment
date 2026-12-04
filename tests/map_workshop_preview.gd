extends SceneTree

var failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var editor: Node = load("res://tools/MapWorkshop.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.call("_toggle_preview")
	await process_frame
	var preview: SubViewport = editor.get("_preview_viewport")
	check(preview.get_camera_3d() != null, "3D preview creates an active camera")
	check(editor.get("_preview_container").visible, "3D preview is shown")
	editor.free()
	print("MAP WORKSHOP PREVIEW: %s (%d failures)" % [
		"PASS" if failures.is_empty() else "FAIL", failures.size()])
	quit(0 if failures.is_empty() else 1)


func check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
		push_error("FAIL: " + label)
