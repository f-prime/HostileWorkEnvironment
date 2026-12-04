extends SceneTree

var failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Node = load("res://remake/Rumble.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	await process_frame
	var editor_button: Button
	for button: Button in game.ui._connect_buttons:
		if button.text == "Map Editor":
			editor_button = button
			break
	check(editor_button != null, "main menu includes a Map Editor button")
	if editor_button:
		var screen_rect := Rect2(Vector2.ZERO, root.get_viewport().get_visible_rect().size)
		check(editor_button.is_visible_in_tree() and screen_rect.encloses(editor_button.get_global_rect()),
			"Map Editor button is visible within the game window")
		editor_button.pressed.emit()
		await process_frame
		await process_frame
	check(current_scene.scene_file_path == "res://tools/MapWorkshop.tscn",
		"Map Editor button opens the editor scene")
	if current_scene.scene_file_path == "res://tools/MapWorkshop.tscn":
		current_scene.call("_return_to_main_menu")
		await process_frame
		await process_frame
		check(current_scene.scene_file_path == "res://remake/Rumble.tscn",
			"editor returns to the main menu")
	print("MAP EDITOR NAVIGATION: %s (%d failures)" % [
		"PASS" if failures.is_empty() else "FAIL", failures.size()])
	quit(0 if failures.is_empty() else 1)


func check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
		push_error("FAIL: " + label)
