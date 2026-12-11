extends SceneTree

const Controls = preload("res://remake/touch_controls.gd")
const Game = preload("res://remake/rumble_game.gd")
const Catalog = preload("res://remake/weapon_catalog.gd")
var pad := Controls.new()
var actions := []
var looks := []
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func finger(index: int, position: Vector2, down: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = down
	event.canceled = canceled
	pad._input(event)

func drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	pad._input(event)

func run() -> void:
	root.add_child(pad)
	pad.set_mode("play")
	pad.action.connect(func(key, pressed): actions.append([key, pressed]))
	pad.look.connect(func(delta): looks.append(delta))
	var stick: Vector2 = pad._buttons().move
	var taps := []
	pad.tapped.connect(func(point): taps.append(point))
	var aim := pad.size * Vector2(0.7, 0.32)
	var attack: Vector2 = pad._buttons().attack
	finger(3, aim, true)
	drag(3, aim + Vector2.ONE)
	finger(3, aim, false)
	check(taps == [aim], "Small finger jitter still taps the world at the actual screen position")
	finger(0, stick, true)
	check(pad.movement == Vector2.ZERO, "Stick has a dead zone")
	drag(0, stick + Vector2.RIGHT*pad._unit())
	check(pad.movement.x > 0 and pad.movement.x < 1 and not pad.held("sprint"), "Partial stick strafes")
	drag(0, stick + Vector2.DOWN*pad._unit()*2)
	check(pad.movement == Vector2.DOWN and not pad.held("sprint"), "Backward never sprints")
	drag(0, stick + Vector2.UP*pad._unit()*2)
	check(pad.held("sprint"), "Fully forward sprints")
	finger(1, aim, true)
	drag(1, aim + Vector2.UP*pad._unit()*0.5)
	pad._process(0.05)
	pad._process(0.1)
	check(looks.size() == 1 and looks[0].y < 0, "Camera only turns while dragging")
	finger(2, attack, true)
	check(pad.held("attack") and pad.movement == Vector2.UP and pad.held("look"), "Action button works while moving and turning")
	finger(2, attack, false)
	finger(0, aim, false)
	check(pad.movement == Vector2.ZERO and pad.held("look"), "Releasing Move leaves Look active")
	drag(1, aim)
	finger(1, aim, false)
	check(looks.size() == 2 and taps.size() == 1, "Returning to swipe origin does not tap")
	actions.clear()
	pad.can_throw = true
	finger(3, aim, true)
	pad._process(0.16)
	check(pad.held("attack"), "World hold starts charge")
	finger(3, aim, false)
	check(actions == [["attack", true], ["attack", false]] and taps.size() == 1, "Charge releases exactly once")
	actions.clear()
	finger(2, attack, true)
	drag(2, aim)
	pad._process(0.1)
	check(looks.size() == 2 and pad.held("attack") and pad.LABELS.attack == "Throw", "Dragging Throw does not aim")
	finger(2, attack, false)
	check(actions == [["attack", true], ["attack", false]], "Tap throws exactly once")
	actions.clear()
	finger(2, attack, true)
	check(actions == [["attack", true]] and pad.held("attack"), "Holding Attack starts the normal game charge")
	finger(2, attack, false)
	check(actions == [["attack", true], ["attack", false]], "Release ends the same attack")
	finger(2, attack, true)
	finger(2, attack, false, true)
	check(pad.movement == Vector2.ZERO and pad.fingers.is_empty() and actions.size() == 3, "Cancellation stops all input without releasing a throw")
	var buttons := pad._buttons()
	finger(0, stick, true)
	pad.set_mode("")
	check(not pad.visible and pad.movement == Vector2.ZERO, "Leaving gameplay releases the stick")
	pad.set_mode("play")
	pad.shield = true
	pad.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	for viewport_size: Vector2 in [Vector2(568,320), Vector2(844,390), Vector2(390,844), Vector2(1024,768)]:
		pad.size = viewport_size
		buttons = pad._buttons()
		var bounds := Rect2(Vector2.ZERO, pad.size)
		var targets := {}
		for key: String in buttons:
			var center: Vector2 = buttons[key]
			var radius := Vector2.ONE * pad._unit()*(pad.STICK_RADIUS if key == "move" else 0.7)
			targets[key] = pad._bar_rect(center, key) if pad._bar(key) else Rect2(center-radius, radius*2)
			if not pad._bar(key):
				check((center.x < pad.size.x*0.5) == (key == "move"), "Movement left, actions right")
		for key: String in targets:
			check(bounds.encloses(targets[key]), "%s fits %s" % [key, viewport_size])
			for other: String in targets:
				if other <= key:
					continue
				# Round controls can be closer diagonally than their bounding boxes.
				if not pad._bar(key) and not pad._bar(other):
					var a: Rect2 = targets[key]
					var b: Rect2 = targets[other]
					check(a.get_center().distance_to(b.get_center()) >= (a.size.x+b.size.x)*0.5, "%s and %s have distinct hits" % [key, other])
				else:
					check(not targets[key].intersects(targets[other]), "%s and %s have distinct hits" % [key, other])
	await gameplay()
	quit(1 if failed else 0)

func gameplay() -> void:
	var game: Game = load("res://remake/Rumble.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while not game.arena.navigation_ready:
		await physics_frame
	game.phase = "running"
	game.private_session = true
	game.menu.is_open = false
	game.touch = pad
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.tapped.connect(game._touch_tap)
	pad.action.connect(game._touch_action)
	pad.interrupted.connect(game._cancel_touch)
	pad.can_throw = false
	var actor := game._spawn_actor(1, "Touch", false)
	actor.set_pose(Vector3(0, 50, 0), 0, 0)
	var at := actor.interaction_eye() + Vector3(0.75, -0.3, -1.6)
	var prop := game._new_pickup("monitor", Catalog.component_ids("monitor"), Transform3D(Basis.IDENTITY, at))
	var point := actor.camera.unproject_position(prop.interaction_point())
	finger(0, point, true)
	finger(0, point, false)
	check(actor.weapon_kind == "monitor", "Tap picks up an off-center object without crosshair hover")
	pad.can_throw = true
	var center := pad.size * 0.5
	finger(0, center, true)
	pad._process(0.16)
	check(game.local_charge >= 0, "World hold starts gameplay charge after one hold window")
	finger(0, center, false)
	check(game.local_charge < 0 and not game.projectiles.is_empty(), "Releasing a world hold throws the item")
	game.queue_free()
	await process_frame
