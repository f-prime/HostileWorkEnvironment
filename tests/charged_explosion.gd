extends SceneTree

var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)


func run() -> void:
	var game := preload("res://remake/Rumble.tscn").instantiate() as Node3D
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.phase = "running"
	var at := Vector3(0, 80, 0)
	var wall := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.2, 5, 5)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	wall.add_child(collision)
	wall.position = at + Vector3.LEFT
	game.add_child(wall)
	var pieces: Array[RumbleProjectile] = []
	for x: float in [2.0, -2.0, 5.0]:
		var pose := Transform3D(Basis.IDENTITY, at + Vector3.RIGHT * x)
		var piece: RumbleProjectile = game._spawn_shot(pieces.size() + 1, 0, "chair", "seat", 0.0, pose, Vector3.ZERO)
		piece.armed = false
		pieces.append(piece)
	var shot: RumbleProjectile = game._spawn_shot(4, 0, "chair", "seat", 0.99, Transform3D(Basis.IDENTITY, at), Vector3.ZERO)
	await physics_frame
	await physics_frame
	game._shot_contact(shot, wall, at, Vector3.UP)
	await physics_frame
	await physics_frame
	check(not shot.burst_spent and is_zero_approx(pieces[0].velocity.x), "Partial charge should not push debris")
	shot.charged = 1.0
	game._shot_contact(shot, wall, at, Vector3.UP)
	await physics_frame
	await physics_frame
	var speed := pieces[0].velocity.x
	check(speed > 0 and not pieces[0].armed, "Blast should push exposed debris without rearming it")
	check(is_zero_approx(pieces[1].velocity.x) and is_zero_approx(pieces[2].velocity.x), "Walls and distance should block the blast")
	game._shot_contact(shot, wall, at, Vector3.UP)
	await physics_frame
	await physics_frame
	check(pieces[0].velocity.x <= speed + 0.01 and not shot.is_queued_for_deletion(), "A second contact should preserve the piece without another blast")
	game.queue_free()
	await process_frame
	print("CHARGED EXPLOSION ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
