extends SceneTree
## Keyboard ammunition: one key per tap, ten-key charged blasts, carcass last.
## godot --headless --path . --script tests/keyboard_volley.gd

const Catalog = preload("res://remake/weapon_catalog.gd")
var game: Node
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error("Keyboard volley: " + message)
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
	print("KEYBOARD VOLLEY: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)


func arm(actor: Node, kind: String) -> void:
	var prop = game._new_pickup(kind, Catalog.component_ids(kind), Transform3D(Basis.IDENTITY, actor.position + Vector3(0, 1.0, -1.2)))
	game._take_hold(actor, prop)
	await wait_real(0.4)


func charge_and_fire(actor: Node) -> void:
	var id: int = actor.actor_id
	game.attack_ready.erase(id)
	game.charge_starts[id] = game._now() - 1.0
	game.perform_action(id, "fire", {"yaw": actor.aim_yaw, "pitch": actor.aim_pitch})


func quick_throw(actor: Node) -> void:
	var id: int = actor.actor_id
	game.attack_ready.erase(id)
	game.perform_action(id, "quick_throw", {"yaw": actor.aim_yaw, "pitch": actor.aim_pitch})


func spent_keys(before: PackedStringArray, after: PackedStringArray) -> PackedStringArray:
	var spent := PackedStringArray()
	for id in before:
		if not after.has(id):
			spent.append(id)
	return spent


func snapshot_actor(id: int) -> Dictionary:
	for data: Dictionary in game._snapshot().actors:
		if int(data.id) == id:
			return data
	return {}


## A standalone pellet that shares one volley dictionary with its siblings.
func pellet(owner: int, component: String, at: Vector3, from: Vector3, volley: Dictionary) -> Node:
	game.projectile_serial += 1
	var travel := at - from
	var shot = game._spawn_shot(game.projectile_serial, owner, "keyboard", component, 1.0,
		Transform3D(Basis.IDENTITY, at), travel.normalized() * 12.0)
	shot.damage = Catalog.KEYBOARD_PELLET_DAMAGE * 1.5
	shot.knockback = float(Catalog.component("keyboard", component).knockback)
	shot.impact_velocity = travel.normalized() * 12.0
	shot.set_meta("keyboard_pellet", true)
	shot.set_meta("volley_origin", from)
	shot.set_meta("volley", volley)
	return shot


func _run() -> void:
	game = load("res://remake/Rumble.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await wait_real(0.5)
	preload("res://tests/match_fixture.gd").stage(game)
	for employee in game.actors.values():
		employee.is_bot = false
	game.set_process(false)
	game.set_physics_process(false)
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
		employee.protected_until = 0.0
	actor.reset_at(Vector3(0, 50.05, 0))
	victim.reset_at(Vector3(0, 50.05, -30))
	actor.aim_yaw = PI
	actor.aim_pitch = 0.0
	await wait_real(0.3)

	# A complete keyboard is twenty keys followed by the empty carcass.
	await arm(actor, "keyboard")
	var full := Catalog.component_ids("keyboard")
	check(full.size() == 21 and full[0] == "k00" and full[19] == "k19" and full[20] == "case", "keyboard recipes list twenty keys then the case")
	check(actor.remaining_parts == full and actor.ammo == 21, "a fresh keyboard holds all twenty keys and its case")
	check(Catalog.KEYBOARD_VOLLEY_SIZE == 10, "a charged blast spends ten keys")

	# Two full-charge blasts empty every key and leave only the carcass.
	var first_before: PackedStringArray = actor.remaining_parts.duplicate()
	var serial_before: int = game.projectile_serial
	charge_and_fire(actor)
	var first_spent := spent_keys(first_before, actor.remaining_parts)
	check(actor.remaining_parts.size() == 11 and actor.remaining_parts[0] == "k10" and actor.remaining_parts[-1] == "case", "first blast leaves ten keys and the case")
	check(first_spent == full.slice(0, 10), "first blast spends the first ten keys in order")
	check(game.projectile_serial == serial_before + 10, "first blast spawns ten pellets")
	check(absf(float(game.attack_ready[actor.actor_id]) - game._now() - Catalog.KEYBOARD_VOLLEY_RECOVERY) < 0.1, "a blast uses the volley recovery")
	check(PackedStringArray(snapshot_actor(actor.actor_id).get("parts", [])).size() == 11, "the snapshot carries a partial keyboard inventory")
	var first_shots: Array = []
	for index in range(serial_before + 1, game.projectile_serial + 1):
		var shot = game.projectiles.get(index)
		if shot:
			first_shots.append(shot)
	check(first_shots.size() == 10, "all ten first-blast pellets exist")
	for shot in first_shots:
		check(shot.has_meta("keyboard_pellet") and shot.vanishes_on_impact and shot.damage > 2.0, "blast pellets vanish on impact and carry full-charge damage")

	var second_before: PackedStringArray = actor.remaining_parts.duplicate()
	serial_before = game.projectile_serial
	charge_and_fire(actor)
	var second_spent := spent_keys(second_before, actor.remaining_parts)
	check(actor.remaining_parts == PackedStringArray(["case"]), "second blast leaves only the case")
	check(second_spent == full.slice(10, 20), "second blast spends the remaining ten keys")
	check(game.projectile_serial == serial_before + 10, "second blast spawns ten pellets")

	quick_throw(actor)
	check(actor.remaining_parts.is_empty() and actor.weapon_kind.is_empty(), "the case is the last throwable and leaves an empty hand")
	check(PackedStringArray(snapshot_actor(actor.actor_id).get("parts", [])).is_empty(), "the snapshot carries a fully depleted keyboard")
	var last_shot = game.projectiles.get(game.projectile_serial)
	check(last_shot != null and last_shot.component_id == "case" and not last_shot.vanishes_on_impact, "the final throw is the persistent keyboard carcass")

	# A tap still spends exactly one key, and charged blasts then finish the rest.
	await arm(actor, "keyboard")
	serial_before = game.projectile_serial
	quick_throw(actor)
	check(actor.remaining_parts.size() == 20 and actor.remaining_parts[0] == "k01", "a quick tap spends exactly one key")
	check(game.projectile_serial == serial_before + 1 and game.projectiles[game.projectile_serial].component_id == "k00", "the tap throws the exact leading key")
	charge_and_fire(actor)
	check(actor.remaining_parts.size() == 10 and actor.remaining_parts[0] == "k11", "a blast after a tap still spends ten keys")
	charge_and_fire(actor)
	check(actor.remaining_parts == PackedStringArray(["case"]), "the closing blast spends the remaining nine keys")
	game._release_hold(actor.actor_id)

	# Pellet damage falls from full value at three metres to a third at twelve.
	await wait_real(0.3)
	victim.health = 100.0
	var at: Vector3 = victim.position + Vector3.UP
	var near = pellet(actor.actor_id, "k00", at, at - Vector3(0, 0, 3), {"knock": {}, "shield": {}})
	game._keyboard_pellet_hit(victim, near, at)
	check(is_equal_approx(victim.health, 100.0 - 3.0), "point-blank pellets deal full damage")
	var far = pellet(actor.actor_id, "k01", at, at - Vector3(0, 0, 12), {"knock": {}, "shield": {}})
	game._keyboard_pellet_hit(victim, far, at)
	check(absf(victim.health - (100.0 - 3.0 - 1.05)) < 0.01, "pellet damage falls to thirty-five percent at twelve metres")

	# Only the first pellet on a victim knocks back; every pellet still hurts.
	victim.health = 100.0
	victim.velocity = Vector3.ZERO
	var volley := {"knock": {}, "shield": {}}
	var first = pellet(actor.actor_id, "k02", at, at - Vector3(0, 0, 3), volley)
	game._keyboard_pellet_hit(victim, first, at)
	check(is_equal_approx(victim.health, 97.0) and volley.knock.has(victim.actor_id), "the first pellet damages and records knockback")
	victim.velocity = Vector3.ZERO
	var later = pellet(actor.actor_id, "k03", at, at - Vector3(0, 0, 3), volley)
	game._keyboard_pellet_hit(victim, later, at)
	check(is_equal_approx(victim.health, 94.0), "later pellets still deal damage")
	check(victim.velocity.length() < 0.01, "later pellets add no knockback")

	# A carried shield spends at most one piece per victim per volley.
	victim.health = 100.0
	game.loadouts[victim.actor_id] = PackedStringArray(["desk"])
	victim.reset_at(Vector3(20, 50.05, 20))
	await wait_real(0.3)
	await arm(victim, "desk")
	victim.aim_yaw = 0.0
	victim.aim_pitch = 0.0
	await wait_real(0.2)
	var pieces: int = victim.remaining_parts.size()
	check(game.is_shielding(victim) and pieces == Catalog.component_ids("desk").size(), "the victim raises a full desk shield")
	var shield_at: Vector3 = victim.position + Vector3.UP
	var shield_from: Vector3 = victim.position + Vector3(0, 0, -4)
	var shield_volley := {"knock": {}, "shield": {}}
	game._shot_contact(pellet(actor.actor_id, "k04", shield_at, shield_from, shield_volley), victim, shield_at, Vector3.BACK)
	check(victim.remaining_parts.size() == pieces - 1 and victim.health == 100.0, "the first blocked pellet costs one shield piece")
	game._shot_contact(pellet(actor.actor_id, "k05", shield_at, shield_from, shield_volley), victim, shield_at, Vector3.BACK)
	check(victim.remaining_parts.size() == pieces - 1 and victim.health == 100.0, "later pellets in the same volley waste no more shield pieces")
	game._shot_contact(pellet(actor.actor_id, "k06", shield_at, shield_from, {"knock": {}, "shield": {}}), victim, shield_at, Vector3.BACK)
	check(victim.remaining_parts.size() == pieces - 2 and victim.health == 100.0, "a new volley costs another single shield piece")
	game.loadouts[victim.actor_id] = PackedStringArray()
	game._release_hold(victim.actor_id)

	await finish()
