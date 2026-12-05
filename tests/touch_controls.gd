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

func run() -> void:
	root.add_child(pad)
	pad.set_mode("play")
	pad.action.connect(func(key, pressed): actions.append([key, pressed]))
	pad.look.connect(func(delta): looks.append(delta))
	var stick := pad._stick() + Vector2.RIGHT*pad._unit()
	var aim := pad.size*Vector2(0.6,0.35)
	var attack: Vector2 = pad._buttons().attack
	finger(0, stick, true)
	finger(1, aim, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.relative = Vector2(20, -8)
	drag.position = aim + drag.relative
	pad._input(drag)
	check(pad.movement.is_equal_approx(Vector2.RIGHT) and looks == [drag.relative], "Independent move and look fingers")
	actions.clear()
	finger(2, attack, true)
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
	finger(0, stick, true)
	pad.set_mode("")
	check(not pad.visible and pad.movement == Vector2.ZERO, "Leaving gameplay releases the stick")
	quit(1 if failed else 0)
