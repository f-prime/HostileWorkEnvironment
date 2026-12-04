extends SceneTree

var failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var editor: Node = load("res://tools/MapWorkshop.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	var plan: Control = editor.get("_plan")
	var preview_container: Control = editor.get("_preview_container")
	var floor_overlay: CheckButton = editor.get("_other_floors_toggle")
	var starting_count: int = editor.get("_objects").size()
	check(preview_container.visible, "3D preview stays visible while editing")
	check(plan.size.x > preview_container.size.x,
		"floor plan gets more workspace than the live 3D preview")
	check(floor_overlay.button_pressed, "other floors are shown by default")
	var stair := {
		"position": Vector3(0.0, 5.4, 0.0),
		"size": Vector3(2.6, 3.6, 5.0),
	}
	check(editor.call("_structure_floor_index", stair) == 1,
		"staircase is associated with its starting floor")
	editor.call("_set_floor", 1)
	check(editor.call("_plan_shows_floor", 0), "other levels remain visible while editing level 2")
	editor.call("_set_other_floors_visible", false)
	check(not editor.call("_plan_shows_floor", 0), "other floor overlay can be hidden")
	editor.call("_set_other_floors_visible", true)
	editor.call("_set_floor", 0)
	check(plan.call("_can_drop_data", Vector2.ZERO, {"kind": "chair"}),
		"plan accepts a dragged palette item")
	plan.call("_drop_data", plan.size * 0.5, {"kind": "chair"})
	check(editor.get("_objects").size() == starting_count + 1,
		"dropping on the plan creates an item")
	editor.call("_rebuild_preview")
	await process_frame
	check(preview_container.call("_can_drop_data", Vector2.ZERO, {"kind": "chair"}),
		"3D view accepts a dragged palette item")
	preview_container.call("_drop_data", preview_container.size * 0.5, {"kind": "chair"})
	check(editor.get("_objects").size() == starting_count + 2,
		"dropping on the 3D view creates an item")
	editor.call("_toggle_preview")
	await create_timer(0.2).timeout
	var preview: SubViewport = editor.get("_preview_viewport")
	check(preview.get_camera_3d() != null, "3D preview creates an active camera")
	check(not plan.visible, "expanded 3D preview hides the plan")
	editor.call("_toggle_preview")
	check(plan.visible, "split view returns to the plan")
	editor.free()
	print("MAP WORKSHOP PREVIEW: %s (%d failures)" % [
		"PASS" if failures.is_empty() else "FAIL", failures.size()])
	quit(0 if failures.is_empty() else 1)


func check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
		push_error("FAIL: " + label)
