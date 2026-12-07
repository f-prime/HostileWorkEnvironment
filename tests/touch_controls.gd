extends SceneTree

const Controls = preload("res://remake/touch_controls.gd")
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
	var aim := pad._look_stick()
	var attack: Vector2 = pad._buttons().attack
	var blank := pad.size * Vector2(0.5, 0.1)
	finger(3, blank, true)
	drag(3, aim)
	drag(3, stick)
	check(pad.fingers.is_empty() and pad.movement == Vector2.ZERO and pad.turning == Vector2.ZERO, "Swiping from blank space cannot take either stick")
	finger(3, stick, false)
	finger(0, stick, true)
	drag(0, aim)
	pad._process(0.1)
	check(pad.movement == Vector2.UP and looks.is_empty(), "Holding Move walks forward even if the finger drifts")
	finger(1, aim, true)
	drag(1, aim + Vector2.UP*pad._unit()*0.5)
	pad._process(0.05)
	pad._process(0.1)
	check(looks.size() == 2 and looks[0].y < 0 and looks[1].is_equal_approx(looks[0]*2), "Held Look stick turns continuously at a frame-independent rate")
	finger(2, attack, true)
	check(pad.held("attack") and pad.movement == Vector2.UP and pad.turning.y < 0, "Action button works while moving and turning")
	finger(2, attack, false)
	finger(0, aim, false)
	check(pad.movement == Vector2.ZERO and pad.turning.y < 0, "Releasing Move leaves Look active")
	finger(1, aim, false)
	pad._process(0.1)
	check(looks.size() == 2 and pad.turning == Vector2.ZERO, "Releasing Look stops camera immediately")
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
		check(pad._look_stick().x > pad.size.x*0.84, "Camera stick sits under the right thumb")
		for key: String in buttons:
			var center: Vector2 = buttons[key]
			var radius := Vector2.ONE * pad._unit()*(1.0 if key == "move" else 0.62)
			targets[key] = pad._bar_rect(center, key) if pad._bar(key) else Rect2(center-radius, radius*2)
			check(targets[key].end.x < pad.size.x*0.5, "%s stays entirely on the left at %s" % [key, viewport_size])
		var stick_radius := Vector2.ONE * pad._unit()
		targets["look"] = Rect2(pad._look_stick()-stick_radius, stick_radius*2)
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
	quit(1 if failed else 0)
