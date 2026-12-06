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
	var stick := pad._stick()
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
	check(pad.movement.x > 0.9 and looks.is_empty(), "Move thumb crossing Look never turns camera")
	finger(1, aim, true)
	drag(1, aim + Vector2.UP*pad._unit()*0.5)
	pad._process(0.05)
	pad._process(0.1)
	check(looks.size() == 2 and looks[0].y < 0 and looks[1].is_equal_approx(looks[0]*2), "Held Look stick turns continuously at a frame-independent rate")
	finger(2, attack, true)
	check(pad.held("attack") and pad.movement.x > 0.9 and pad.turning.y < 0, "Shoulder press leaves both thumbs on their sticks")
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
	finger(4, buttons.up, true)
	check(pad.movement.is_equal_approx(Vector2.UP), "D-pad up moves forward")
	drag(4, buttons.up + Vector2.RIGHT * pad._unit())
	check(pad.movement.distance_to(Vector2(1,-1).normalized()) < 0.002, "One thumb can steer diagonally on the D-pad")
	finger(4, buttons.up, false)
	check(pad.movement == Vector2.ZERO, "Releasing D-pad stops digital movement")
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
		check(pad._stick().x < pad.size.x*0.16 and pad._look_stick().x > pad.size.x*0.84, "Both sticks sit under the outer thumbs at %s" % viewport_size)
		var sightline := Rect2(pad.size * Vector2(0.32, 0.12), pad.size * Vector2(0.36, 0.55))
		for key: String in buttons:
			var center: Vector2 = buttons[key]
			var radius := Vector2.ONE * pad._unit()*0.62
			targets[key] = pad._bar_rect(center, key) if pad._bar(key) else Rect2(center-radius, radius*2)
		for key: String in ["move","look"]:
			var center := pad._stick() if key == "move" else pad._look_stick()
			var radius := Vector2.ONE * pad._unit()
			targets[key] = Rect2(center-radius, radius*2)
		for key: String in targets:
			check(bounds.encloses(targets[key]), "%s fits %s" % [key, viewport_size])
			check(not sightline.intersects(targets[key]), "%s leaves the central view clear at %s" % [key, viewport_size])
			if key in pad.SHOULDERS:
				check(targets[key].get_center().y > pad.size.y*0.6, "%s is reachable from the lower grip" % key)
			for other: String in targets:
				if other <= key:
					continue
				# Diagonal neighbours on the two diamonds have circular hit areas.
				if not pad._bar(key) and not pad._bar(other):
					var a: Rect2 = targets[key]
					var b: Rect2 = targets[other]
					check(a.get_center().distance_to(b.get_center()) >= (a.size.x+b.size.x)*0.5, "%s and %s have distinct hits" % [key, other])
				else:
					check(not targets[key].intersects(targets[other]), "%s and %s have distinct hits" % [key, other])
	quit(1 if failed else 0)
