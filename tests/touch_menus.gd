extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func run() -> void:
	var menu := preload("res://scripts/ui/session_menu.gd").new()
	menu.touch_pointer = true
	root.add_child(menu)
	menu.open_menu(true)
	await process_frame
	await process_frame
	check(menu._binding_buttons.is_empty(), "Touch settings cannot enter desktop binding capture")
	menu._touch_footer.get_child(1).pressed.emit()
	await process_frame
	check(menu._scroll.scroll_vertical > 0, "Down button scrolls settings")
	check(root.get_visible_rect().encloses(menu._back.get_global_rect()), "Save & Back remains on screen")
	menu._show_settings(false)
	check(not menu._touch_footer.visible and menu._scroll.scroll_vertical == 0, "Returning resets settings navigation")
	menu.queue_free()
	await process_frame

	var editor := preload("res://tools/map_workshop.gd").new()
	editor._touch = true
	root.add_child(editor)
	var stem := "touch_test_%d" % Time.get_ticks_usec()
	var path := "user://custom_maps/" + stem + ".cfg"
	if FileAccess.file_exists(path):
		quit(1)
		return
	editor._map_name = stem
	editor._save_current()
	await process_frame
	var dialog := editor.get_child(-1) as ConfirmationDialog
	check(dialog.visible and dialog.get_cancel_button().is_visible_in_tree(), "First save offers a visible cancel button")
	dialog.confirmed.emit()
	await process_frame
	check(FileAccess.file_exists(path), "First save uses the map name")
	editor._map_name = "Unsaved changes"
	editor._touch_files(true, stem)
	dialog = editor.get_child(-1)
	dialog.confirmed.emit()
	check(not dialog.is_queued_for_deletion(), "Overwriting a draft requires confirmation")
	dialog.canceled.emit()
	await process_frame
	editor._show_load_dialog()
	await process_frame
	dialog = editor.get_child(-1)
	for button: Button in dialog.find_children("*", "Button", true, false):
		if button.text == stem:
			button.pressed.emit()
			break
	dialog.confirmed.emit()
	check(editor._map_name == stem, "Single-tap selection loads the original draft")
	DirAccess.remove_absolute(path)
	editor.queue_free()
	await process_frame
	print("TOUCH MENUS: %d failures" % failures)
	quit(1 if failures else 0)
