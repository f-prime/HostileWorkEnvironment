extends SceneTree
## Smoke Break perk: KOs may drop a vape pen; a hit gives the munchies, which let
## you eat the item you are holding for apple-sized healing.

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
		push_error("Smoke Break: " + message)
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
	print("SMOKE BREAK: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)


func pens() -> Array:
	var result := []
	for prop in game.pickups.values():
		if prop.kind == "vape_pen" and prop.available:
			result.append(prop)
	return result


func knock_out(attacker: int, target: Node) -> void:
	target.protected_until = 0.0
	target.health = 5.0
	game._damage(target, attacker, 50.0, Vector3.ZERO, "chair")


func revive(target: Node, at: Vector3) -> void:
	target.reset_at(at)
	target.dead_until = 0.0
	target.protected_until = 0.0
	await wait_real(0.2)


func _run() -> void:
	check(Rules.has_alt("smoke_break") and Rules.is_perk("smoke_break"), "Smoke Break is a purchasable perk")
	check("smoke_break" in Rules.locker_kinds(), "Smoke Break is listed in Powerups")
	check(Rules.item_label("smoke_break") == "PERK", "the shop row is labelled PERK")
	check(Rules.sanitize(["smoke_break", "bogus"]) == PackedStringArray(["smoke_break"]), "loadout sanitizing keeps the perk")
	check(is_equal_approx(Rules.VAPE_DROP_CHANCE, 0.2), "vape pens drop 20% of the time")
	check(is_equal_approx(Rules.MUNCH_HEAL, float(Catalog.FOOD.apple.heal)), "munching heals as much as an apple")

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
	await revive(actor, Vector3(0, 50.05, 0))
	await revive(victim, Vector3(0, 50.05, -2))
	for id: int in game.actors:
		game.loadouts[id] = PackedStringArray()

	# Without the perk, a KO never drops a pen even at a 100% roll.
	game.vape_drop_chance = 1.0
	knock_out(1, victim)
	check(pens().is_empty(), "no pen without Smoke Break")
	await revive(victim, Vector3(0, 50.05, -2))

	# With the perk: a successful roll drops a pen at the body; a failed one does not.
	game.loadouts[1] = PackedStringArray(["smoke_break"])
	game.vape_drop_chance = 0.0
	knock_out(1, victim)
	check(pens().is_empty(), "a failed roll drops nothing")
	await revive(victim, Vector3(0, 50.05, -2))
	game.vape_drop_chance = 1.0
	knock_out(1, victim)
	var dropped := pens()
	check(dropped.size() == 1, "a KO by a Smoke Break owner can drop a vape pen")
	if dropped.is_empty():
		await finish()
		return
	var pen = dropped[0]
	check(pen.position.distance_to(victim.position) < 2.0, "the pen drops at the downed enemy")
	check(float(game.drop_expirations[pen.pickup_id]) - game._now() <= Rules.VAPE_DROP_SECONDS + 0.1, "an untouched pen expires after 20 s")
	await revive(victim, Vector3(0, 50.05, -6))

	# Pick it up and take a hit: the pen is used up and the munchies start.
	game._take_hold(actor, pen)
	await wait_real(0.3)
	check(actor.weapon_kind == "vape_pen", "the pen can be picked up")
	check(not game.has_munchies(actor), "no munchies before taking a hit")
	game.perform_action(1, "killstreak", {})
	check(game.has_munchies(actor), "taking a hit gives the munchies")
	check(not game.pickups.has(pen.pickup_id), "the pen is used up")
	check(actor.weapon_kind == "", "hands are empty after vaping")
	var left: float = float(actor.get_meta("munchies_until")) - game._now()
	check(left > Rules.MUNCHIES_SECONDS - 1.0 and left <= Rules.MUNCHIES_SECONDS, "munchies last 30 s")

	# Eat the held item for +20 HP; office furniture returns later.
	var chair = game._new_pickup("chair", Catalog.component_ids("chair"), Transform3D(Basis.IDENTITY, actor.position + Vector3(0, 1.0, -1.2)))
	chair.dynamic_drop = false
	game._take_hold(actor, chair)
	await wait_real(0.3)
	actor.health = 50.0
	check(game.can_munch(actor, chair), "a held chair can be munched")
	game.perform_action(1, "killstreak", {})
	check(is_equal_approx(actor.health, 70.0), "munching heals 20 HP")
	check(actor.weapon_kind == "" and not chair.available, "the eaten chair leaves your hands")
	check(game.pickup_returns.has(chair.pickup_id), "eaten office furniture comes back later")

	# Healing is capped at 100.
	var keyboard = game._new_pickup("keyboard", Catalog.component_ids("keyboard"), Transform3D(Basis.IDENTITY, actor.position + Vector3(0, 1.0, -1.2)))
	game._take_hold(actor, keyboard)
	await wait_real(0.3)
	actor.health = 95.0
	game.perform_action(1, "killstreak", {})
	check(actor.health == 100.0, "munching caps health at 100")
	check(not game.pickups.has(keyboard.pickup_id), "an eaten loose drop is gone")

	# Objective items cannot be eaten.
	var key = game._new_pickup("helicopter_key", Catalog.component_ids("helicopter_key"), Transform3D(Basis.IDENTITY, actor.position + Vector3(0, 1.0, -1.2)))
	check(not game.can_munch(actor, key), "objective items cannot be munched")
	game._remove_drop(key.pickup_id)

	# Without munchies, F does not eat furniture.
	var other = game._new_pickup("monitor", Catalog.component_ids("monitor"), Transform3D(Basis.IDENTITY, actor.position + Vector3(0, 1.0, -1.2)))
	actor.set_meta("munchies_until", 0.0)
	check(not game.can_munch(actor, other), "no munching without the munchies")
	game._remove_drop(other.pickup_id)

	# Dying ends the munchies.
	actor.set_meta("munchies_until", game._now() + 10.0)
	knock_out(-1, actor)
	check(not game.has_munchies(actor), "dying ends the munchies")
	await finish()
