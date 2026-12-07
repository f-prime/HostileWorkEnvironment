extends SceneTree
## Tap-fired keyboard keys, armor, and CRT-bot interactions.

const Catalog = preload("res://remake/weapon_catalog.gd")
const Rules = preload("res://remake/loadouts.gd")
var game: Node
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error("Hotkeys: " + message)
	return value


func wait_real(seconds: float) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await physics_frame
	await process_frame


func finish() -> void:
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
	print("HOTKEYS: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)


func arm(actor: Node, kind: String) -> Node:
	var prop = game._new_pickup(kind, Catalog.component_ids(kind), Transform3D(Basis.IDENTITY, actor.position + Vector3(0, 1.0, -1.2)))
	game._take_hold(actor, prop)
	await wait_real(0.4)
	return prop


func aim_at(actor: Node, at: Vector3) -> void:
	var offset: Vector3 = at - actor.position
	actor.aim_yaw = atan2(-offset.x, -offset.z)
	actor.aim_pitch = 0.0


func keycaps() -> Array:
	var result := []
	for shot in game.projectiles.values():
		if shot.kind == "keycap":
			result.append(shot)
	return result


func fire_key(id: int) -> void:
	game.attack_ready.erase(id)
	game.perform_action(id, "quick_throw")


func _run() -> void:
	# Catalog: twenty individual keycaps, then the bare case.
	var ids := Catalog.component_ids("keyboard")
	check(ids.size() == 21 and ids[0] == "k00" and ids[19] == "k19" and ids[20] == "case", "keyboard part order is twenty keys then the case")
	var key_model := Catalog.make_component_model("keyboard", "k00")
	check(key_model.get_child_count() == 1, "each key part holds one keycap")
	key_model.free()
	check(not Rules.has_alt("keyboard"), "keyboard is not a purchasable Powerup")
	check("keyboard" not in Rules.locker_kinds(), "the Powerups menu omits the keyboard")
	check("keyboard" not in Rules.NPC_ALTS, "NPCs never roll a keyboard upgrade")

	game = load("res://remake/Rumble.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await wait_real(0.5)
	preload("res://tests/match_fixture.gd").stage(game)
	for employee in game.actors.values():
		employee.is_bot = false
	game.phase = "running"
	game.remaining = 120.0
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(80, 1, 80)
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, 49.5, 0)
	game.add_child(floor_body)
	var actor = game.actors[1]
	var victim = game.actors[-1]
	for employee in game.actors.values():
		game._release_hold(employee.actor_id)
		employee.set_weapon("")
		employee.reset_at(Vector3(30 + employee.actor_id * 3, 50.05, 30))
	actor.reset_at(Vector3(0, 50.05, 0))
	victim.reset_at(Vector3(0, 50.05, -6))
	await wait_real(0.4)
	for id: int in game.actors:
		game.loadouts[id] = PackedStringArray()
		game.actors[id].protected_until = 0.0

	# Key fire is standard: no Powerups purchase or alt is required.
	check(game.loadouts.get(1, PackedStringArray()).is_empty(), "the test employee has not bought the keyboard")
	var board = await arm(actor, "keyboard")
	check(game.keyboard_keys_left(actor) == 20, "holding any keyboard enables key shots")

	# One shot: a weak, fast keycap; the key vanishes from the held keyboard.
	aim_at(actor, victim.position + Vector3.UP * 0.9)
	var start_health: float = victim.health
	fire_key(1)
	var fired := keycaps()
	check(fired.size() == 1, "a tap launches one keycap")
	if fired.size() == 1:
		check(is_equal_approx(fired[0].damage, Rules.KEY_SHOT_DAMAGE), "a keycap deals KEY_SHOT_DAMAGE")
		check(fired[0].linear_velocity.length() > Rules.KEY_SHOT_SPEED * 0.8, "keycaps fly fast")
	check(not board.remaining_parts.has("k00") and board.remaining_parts[0] == "k01", "the fired key is spent from the held keyboard")
	var art = board.component_art("k01")
	check(art != null and art.get_child_count() == 1 and art.get_child(0).visible, "the next key is visible on the held keyboard")
	game.perform_action(1, "quick_throw")
	check(keycaps().size() == 1, "keys wait KEY_SHOT_INTERVAL between shots")
	game.buffered_taps.erase(1)
	var deadline := Time.get_ticks_msec() + 2000
	while victim.health >= start_health and Time.get_ticks_msec() < deadline:
		await physics_frame
	var damage: float = start_health - victim.health
	var valid_damage := [Rules.KEY_SHOT_DAMAGE * 0.75, Rules.KEY_SHOT_DAMAGE, Rules.KEY_SHOT_DAMAGE * 1.5]
	check(damage in valid_damage, "one physical keycap hits for a valid body-zone damage amount (%.2f)" % damage)
	await wait_real(Rules.KEY_SHOT_LIFE + 0.3)
	check(keycaps().is_empty(), "keycaps expire after KEY_SHOT_LIFE")

	# Spent keycaps are never recoverable pickups.
	fire_key(1)
	var loose = keycaps()[0] if not keycaps().is_empty() else null
	if loose:
		loose.armed = false
		check(not game._recoverable(loose), "a keycap cannot be picked up")

	# Holding Attack (the power_tool input bit) no longer auto-fires keys.
	game._release_hold(1)
	var npc_board = await arm(victim, "keyboard")
	aim_at(victim, Vector3(0, 50.9, -30))
	var before: int = npc_board.remaining_parts.size()
	game.attack_ready.erase(-1)
	var hold_until := Time.get_ticks_msec() + 520
	while Time.get_ticks_msec() < hold_until:
		game.commands[-1] = {"yaw": victim.aim_yaw, "pitch": 0.0, "power_tool": true}
		await physics_frame
	game.commands[-1] = {"yaw": victim.aim_yaw, "pitch": 0.0}
	var held_shots: int = before - npc_board.remaining_parts.size()
	check(held_shots == 0, "holding Attack doesn't spend keys before release")

	# Every key is spent individually; only the bare carcass remains.
	for i in 20:
		if game.keyboard_keys_left(victim) == 0:
			break
		fire_key(-1)
	check(victim.remaining_parts == PackedStringArray(["case"]), "all twenty keys are spent")
	check(game.keyboard_keys_left(victim) == 0, "the bare case has no key shots")
	game.perform_action(-1, "charge", {})
	check(game.charge_starts.has(-1), "the case throws normally afterwards")
	game.charge_starts.erase(-1)
	game._release_hold(-1)
	victim.set_weapon("")

	# Riot Shield blocks keycaps without losing a piece.
	game.loadouts[-1] = PackedStringArray(["table"])
	var desk = await arm(victim, "table")
	var desk_parts: int = desk.remaining_parts.size()
	actor.reset_at(Vector3(0, 50.05, 0))
	victim.reset_at(Vector3(0, 50.05, -5))
	await wait_real(0.3)
	aim_at(victim, actor.position)
	# The stored command keeps the shield facing the shooter.
	game.commands[-1] = {"yaw": victim.aim_yaw, "pitch": 0.0}
	game._take_hold(actor, board)
	await wait_real(0.3)
	aim_at(actor, victim.position + Vector3.UP * 0.9)
	victim.protected_until = 0.0
	var shield_health: float = victim.health
	for i in 3:
		fire_key(1)
		await wait_real(0.15)
	await wait_real(0.4)
	check(desk.remaining_parts.size() == desk_parts, "Riot Shield blocks keycaps without breaking")
	check(victim.health == shield_health, "keycaps do not get through a facing Riot Shield (%.1f -> %.1f, shielding %s)" % [shield_health, victim.health, game.is_shielding(victim)])
	game._release_hold(-1)

	# CRT bots: KEYS_PER_MINION_HIT keycaps count as one hit.
	var minion = game._spawn_minion(game.minion_serial + 1, -1, Transform3D(Basis.IDENTITY, Vector3(20, 50.05, 20)), Vector3.ZERO)
	for i in Rules.KEYS_PER_MINION_HIT:
		game.projectile_serial += 1
		var shot = game._spawn_shot(game.projectile_serial, 1, "keycap", "key", 0.0, Transform3D(Basis.IDENTITY, minion.position + Vector3.UP), Vector3.ZERO)
		game._shot_contact(shot, minion, minion.position, Vector3.UP)
		if i == Rules.KEYS_PER_MINION_HIT - 2:
			check(minion.health == 2.0, "fewer than five keycaps leave a CRT bot unhurt")
	check(minion.health == 1.0, "five keycaps dent a CRT bot once")
	await finish()
