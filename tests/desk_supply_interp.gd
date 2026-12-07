extends SceneTree
## Buffered smoothing for thrown desk supplies on a snapping client.
## godot --headless --path . --script tests/desk_supply_interp.gd

const Game = preload("res://remake/rumble_game.gd")
const DeskSupplies = preload("res://remake/desk_supplies.gd")
const Fixture = preload("res://tests/match_fixture.gd")
const ITEM := 1
const SPEED := 4.0
const STEP := 1.0 / 60.0

var game: Game
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Desk supply interpolation: " + message)


func sample(index: int, mode: int, pose: Transform3D, visible := true) -> Array:
	return [index, mode, pose, visible]


func payload(entries: Array) -> Array:
	return [entries, 0, Vector3.ZERO, 0, null, PackedVector3Array()]


func resting_at(x: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, 1.0, 0.0))


func _run() -> void:
	game = load("res://remake/Rumble.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await physics_frame
	Fixture.stage(game)
	await physics_frame

	var source: DeskSupplies = game.desk_kits[1]
	var kit: DeskSupplies = DeskSupplies.new()
	game.add_child(kit)
	kit.build(source.keyboard, source.chair, game.actors[1], 0)
	kit.set_process(false)
	await process_frame

	# A fresh snapshot snaps straight to the authoritative pose.
	kit.apply(payload([sample(ITEM, DeskSupplies.IN_FLIGHT, resting_at(0.0))]), true, 0.0)
	check(kit.items[ITEM].global_position.is_equal_approx(Vector3(0.0, 1.0, 0.0)),
		"a fresh snapshot snaps the supply into place")

	# Feed 20 Hz samples while rendering at 60 Hz, dropping one packet midway.
	var previous: Vector3 = kit.items[ITEM].global_position
	var max_step := 0.0
	var stalls := 0
	var warm := 6
	for frame in 30:
		if frame % 3 == 0 and frame > 0:
			var stamp := float(frame / 3) * 0.05
			# Deliberately lose the packet at 0.15 s; the delay must absorb it.
			if not is_equal_approx(stamp, 0.15):
				kit.apply(payload([sample(ITEM, DeskSupplies.IN_FLIGHT, resting_at(stamp * SPEED))]),
					false, stamp)
		kit._animate_supplies(STEP)
		var position: Vector3 = kit.items[ITEM].global_position
		var step := position.distance_to(previous)
		max_step = maxf(max_step, step)
		if frame >= warm and step < 0.00005:
			stalls += 1
		previous = position
	check(max_step > 0.0, "a thrown supply keeps moving between snapshots")
	check(max_step < 0.15, "a thrown supply never snaps between render frames")
	# One lost 20 Hz packet can hold the tail for a frame or two at an 80 ms
	# delay, but it must never freeze or jump like the old per-packet tween.
	check(stalls <= 2, "a dropped packet does not freeze the supply")

	# A late final snapshot still lands, and the render clock catches up.
	kit.apply(payload([sample(ITEM, DeskSupplies.IN_FLIGHT, resting_at(0.55 * SPEED))]), false, 0.55)
	for frame in 20:
		kit._animate_supplies(STEP)
	var settled: Vector3 = kit.items[ITEM].global_position
	check(settled.distance_to(resting_at(0.55 * SPEED).origin) < 0.001,
		"the supply converges on the newest sample")

	# A stale packet cannot rewind the buffer.
	kit.apply(payload([sample(ITEM, DeskSupplies.IN_FLIGHT, resting_at(1.0))]), false, 0.30)
	kit._animate_supplies(STEP)
	check(kit.items[ITEM].global_position.distance_to(resting_at(1.0).origin) > 0.1,
		"a stale packet does not rewind a moving supply")

	# Resting props snap normally; only flight is buffered.
	kit.apply(payload([sample(ITEM, DeskSupplies.ON_DESK, resting_at(3.0))]), false, 0.60)
	check(kit.items[ITEM].global_position.is_equal_approx(resting_at(3.0).origin),
		"a resting supply applies immediately")

	kit.queue_free()
	await process_frame
	game.leave_session()
	print("DESK SUPPLY INTERP: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
