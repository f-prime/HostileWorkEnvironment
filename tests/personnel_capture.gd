extends SceneTree
## Run with a graphics renderer to compare two wardrobe silhouettes.


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	root.size = Vector2i(720, 480)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("dfc2e8")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_energy = 0.55
	camera.environment.ambient_light_color = Color.WHITE
	camera.position = Vector3(1.5, 1.65, -4.2)
	camera.look_at(Vector3(0, 1.02, 0))
	camera.fov = 32
	camera.make_current()
	var key := DirectionalLight3D.new()
	root.add_child(key)
	key.rotation_degrees = Vector3(-35, -140, 0)
	key.shadow_enabled = true
	for i in 2:
		var actor := RumbleActor.new()
		actor.simulation_enabled = false
		actor.position.x = -0.65 if i == 0 else 0.65
		root.add_child(actor)
		actor.process_mode = Node.PROCESS_MODE_DISABLED
		actor._nameplate.hide()
		var choices := actor.personnel.duplicate()
		choices[0] = i * 2
		choices[1] = i * 2
		choices[2] = 1 if i == 0 else 3
		choices[3] = i * 2
		choices[4] = 1 - i
		choices[7] = i
		actor.set_personnel(choices)
	await process_frame
	await RenderingServer.frame_post_draw
	var path := "/tmp/opencode/personnel-lineup.png"
	var result := root.get_texture().get_image().save_png(path)
	print("Personnel lineup: ", path, " (", error_string(result), ")")
	quit(result)
