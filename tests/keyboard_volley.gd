extends SceneTree
## Keyboard ammunition: standard key spraying, shield blocks, and the empty
## carcass. Spraying never requires a Powerups purchase.
## godot --headless --path . --script tests/keyboard_volley.gd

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


func key_fire(actor: Node) -> void:
	var id: int = actor.actor_id
	game.attack_ready.erase(id)
	game.perform_action(id, "key_fire", {})


func quick_throw(actor: Node) -> void:
	var id: int = actor.actor_id
	game.attack_ready.erase(id)
	game.perform_action(id, "quick_throw", {"yaw": actor.aim_yaw, "pitch": actor.aim_pitch})


func snapshot_actor(id: int) -> Dictionary:
	for data: Dictionary in game._snapshot().actors:
		if int(data.id) == id:
			return data
	return {}


## A standalone keycap travelling in `direction`, for direct contact checks.
func keycap(owner: int, at: Vector3, direction: Vector3) -> Node:
	game.projectile_serial += 1
	var shot = game._spawn_shot(game.projectile_serial, owner, "keycap", "key", 0.0,
		Transform3D(Basis.IDENTITY, at), direction * Rules.KEY_SHOT_SPEED)
	shot.damage = Rules.KEY_SHOT_DAMAGE
	shot.knockback = Rules.KEY_SHOT_KNOCKBACK
	shot.impact_velocity = direction * Rules.KEY_SHOT_SPEED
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
	game.loadouts.erase(actor.actor_id)
	await arm(actor, "keyboard")
	var full := Catalog.component_ids("keyboard")
	check(full.size() == 21 and full[0] == "k00" and full[19] == "k19" and full[20] == "case", "keyboard recipes list twenty keys then the case")
	check(actor.remaining_parts == full and actor.ammo == 21, "a fresh keyboard holds all twenty keys and its case")
	check(game.loadouts.get(actor.actor_id, PackedStringArray()).is_empty(), "the test employee has not bought any keyboard upgrade")
	check(game.is_key_spraying(actor), "every keyboard sprays keys without a purchase")

	# Holding Attack fires one key per tick at the standard interval.
	var serial_before: int = game.projectile_serial
	key_fire(actor)
	check(game.projectile_serial == serial_before + 1, "one held-Attack tick fires one keycap")
	check(actor.remaining_parts.size() == 20 and actor.remaining_parts[0] == "k01", "a sprayed key is spent from the front")
	var keycap = game.projectiles.get(game.projectile_serial)
	check(keycap != null and keycap.kind == "keycap" and keycap.component_id == "key", "sprayed keys replicate as keycap projectiles")
	check(is_equal_approx(keycap.damage, Rules.KEY_SHOT_DAMAGE), "a keycap deals its standard damage")
	check(absf(float(game.attack_ready[actor.actor_id]) - game._now() - Rules.KEY_SHOT_INTERVAL) < 0.03, "key spraying uses the short shot interval")
	var queued: int = game.projectile_serial
	game.perform_action(actor.actor_id, "key_fire", {})
	check(game.projectile_serial == queued, "a second tick during recovery fires nothing")
	check(PackedStringArray(snapshot_actor(actor.actor_id).get("parts", [])).size() == 20, "the snapshot carries the partial keyboard inventory")

	# Twenty ticks empty the keyboard and leave only the carcass.
	for index in 19:
		key_fire(actor)
	check(actor.remaining_parts == PackedStringArray(["case"]), "twenty sprayed keys leave only the case")
	check(game.projectile_serial == serial_before + 20, "twenty ticks spawn exactly twenty keycaps")
	check(not game.is_key_spraying(actor), "the bare case is no longer spraying")

	# The carcass still throws normally.
	quick_throw(actor)
	check(actor.remaining_parts.is_empty() and actor.weapon_kind.is_empty(), "the case is the last throwable and leaves an empty hand")
	check(PackedStringArray(snapshot_actor(actor.actor_id).get("parts", [])).is_empty(), "the snapshot carries a fully depleted keyboard")
	var last_shot = game.projectiles.get(game.projectile_serial)
	check(last_shot != null and last_shot.component_id == "case" and last_shot.kind == "keyboard", "the final throw is the persistent keyboard carcass")

	# A keycap hit lands for its standard damage.
	victim.reset_at(Vector3(0, 50.05, -6))
	victim.health = 100.0
	victim.protected_until = 0.0
	await wait_real(0.3)
	var at: Vector3 = victim.position + Vector3.UP
	var hit = keycap(actor.actor_id, at + Vector3.BACK * 3.0, Vector3.FORWARD)
	game._shot_contact(hit, victim, at, Vector3.BACK)
	check(is_equal_approx(victim.health, 100.0 - Rules.KEY_SHOT_DAMAGE), "a keycap damages the victim once")

	# A carried Riot Shield blocks keycaps without spending a piece.
	victim.health = 100.0
	game.loadouts[victim.actor_id] = PackedStringArray(["desk"])
	victim.reset_at(Vector3(0, 50.05, -6))
	await wait_real(0.3)
	await arm(victim, "desk")
	victim.aim_yaw = PI
	victim.aim_pitch = 0.0
	await wait_real(0.2)
	var pieces: int = victim.remaining_parts.size()
	check(game.is_shielding(victim) and pieces == Catalog.component_ids("desk").size(), "the victim raises a full desk shield")
	var shielded = keycap(actor.actor_id, victim.position + Vector3(0, 1.0, 3.0), Vector3.FORWARD)
	game._shot_contact(shielded, victim, victim.position + Vector3.UP, Vector3.BACK)
	check(victim.remaining_parts.size() == pieces and victim.health == 100.0, "a facing Riot Shield blocks keycaps without losing a piece")
	game.loadouts[victim.actor_id] = PackedStringArray()
	game._release_hold(victim.actor_id)

	await finish()
