extends SceneTree
## Keyboard taps, charged volleys, shield blocks, and the empty carcass.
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


func charge_and_release(actor: Node, seconds: float) -> void:
	var id: int = actor.actor_id
	game.attack_ready.erase(id)
	game.perform_action(id, "charge")
	game.charge_starts[id] = game._now() - seconds
	game.perform_action(id, "fire")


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
	check(game.keyboard_keys_left(actor) == 20, "every keyboard fires keys without a purchase")

	# A tap fires once without charging.
	var serial_before: int = game.projectile_serial
	quick_throw(actor)
	check(game.projectile_serial == serial_before + 1 and not game.charge_starts.has(1), "a tap fires one keycap without charging")
	check(actor.remaining_parts.size() == 20 and actor.remaining_parts[0] == "k01", "a fired key is spent from the front")
	var tap = game.projectiles.get(game.projectile_serial)
	check(tap != null and tap.kind == "keycap" and tap.component_id == "key", "keys replicate as keycap projectiles")
	check(is_equal_approx(tap.damage, Rules.KEY_SHOT_DAMAGE), "a keycap deals its standard damage")
	check(absf(float(game.attack_ready[actor.actor_id]) - game._now() - Rules.KEY_SHOT_INTERVAL) < 0.03, "single keys use the short shot interval")
	var queued: int = game.projectile_serial
	game.perform_action(actor.actor_id, "quick_throw", {})
	check(game.projectile_serial == queued, "a second tick during recovery fires nothing")
	check(PackedStringArray(snapshot_actor(actor.actor_id).get("parts", [])).size() == 20, "the snapshot carries the partial keyboard inventory")

	game.buffered_taps.erase(actor.actor_id)
	charge_and_release(actor, 0.2)
	check(game.projectile_serial == serial_before + 2, "an early release fires one key")

	game.attack_ready.erase(1)
	game.perform_action(1, "charge")
	game.charge_starts[1] = game._now() - 0.6
	game._physics_process(1.0 / 60.0)
	check(game.projectile_serial == serial_before + 2, "holding a full charge does not fire")
	game.perform_action(1, "fire")
	check(game.projectile_serial == serial_before + 12 and actor.remaining_parts[0] == "k12", "charged release fires a ten-key blast")
	var blast: Array = []
	for id in range(serial_before + 3, serial_before + 13):
		blast.append(game.projectiles[id])
	check(blast[0].linear_velocity.normalized().angle_to(blast[9].linear_velocity.normalized()) > 0.03,
		"volley keys fan out in different directions")
	# Every pellet must launch from its own key and pass through its siblings.
	var spread_origin: float = blast[0].global_position.distance_to(blast[9].global_position)
	check(spread_origin > 0.05, "volley keys launch from their own spots on the keyboard")
	var hit_shape: Shape3D
	for child in blast[0].get_children():
		if child is CollisionShape3D:
			hit_shape = child.shape
			break
	check(hit_shape is SphereShape3D and is_equal_approx(hit_shape.radius, RumbleProjectile.KEYCAP_HIT_RADIUS),
		"a keycap uses the forgiving flight hitbox")
	var siblings_clear := true
	for shot in blast:
		if shot.collision_mask & RumbleProjectile.FLIGHT_LAYER:
			siblings_clear = false
	check(siblings_clear, "volley keycaps ignore other flying pieces")
	# Lift the pellets into open air so arena geometry cannot end the check early.
	var anchor: Vector3 = blast[0].global_position
	for shot in blast:
		shot.global_position = Vector3(0.0, 500.0, 0.0) + (shot.global_position - anchor)
	await wait_real(0.06)
	var survivors := 0
	for shot in blast:
		if is_instance_valid(shot) and shot.armed and game.projectiles.has(shot.projectile_id):
			survivors += 1
	check(survivors == blast.size(), "no volley keycap destroys a sibling in flight")
	victim.health = 24.0
	game.audio.playback_enabled = true
	game.audio.stop_all()
	var cues: int = game.audio.events_played
	var point: Vector3 = blast[0].get_meta("key_volley").origin
	game._shot_contact(blast[0], victim._rig.bodies[2], point, Vector3.BACK)
	game._shot_contact(blast[1], victim._rig.bodies[3], point, Vector3.BACK)
	check(is_equal_approx(victim.health, 6.0) and game.audio.events_played == cues + 2,
		"head and limb pellets use their own damage scales but only the first plays feedback")
	game._shot_contact(blast[2], victim._rig.bodies[1], point, Vector3.BACK)
	check(victim.health == 0.0 and game.ui._crosshair.lethal and game.audio.events_played == cues + 3,
		"a later lethal pellet upgrades the marker without a second hit click")
	game.audio.playback_enabled = false

	charge_and_release(actor, 0.6)
	check(actor.remaining_parts == PackedStringArray(["case"]), "a short final volley leaves the empty case")
	check(game.projectile_serial == serial_before + 20, "the keyboard releases exactly its twenty available keys")
	check(game.keyboard_keys_left(actor) == 0, "the bare case no longer fires keys")

	# The carcass still throws normally.
	quick_throw(actor)
	check(actor.remaining_parts.is_empty() and actor.weapon_kind.is_empty(), "the case is the last throwable and leaves an empty hand")
	check(PackedStringArray(snapshot_actor(actor.actor_id).get("parts", [])).is_empty(), "the snapshot carries a fully depleted keyboard")
	var last_shot = game.projectiles.get(game.projectile_serial)
	check(last_shot != null and last_shot.component_id == "case" and last_shot.kind == "keyboard", "the final throw is the persistent keyboard carcass")
	for shot in game.projectiles.values():
		game._remove_shot(shot)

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
	game.loadouts[victim.actor_id] = PackedStringArray(["table"])
	victim.reset_at(Vector3(0, 50.05, -6))
	await wait_real(0.3)
	await arm(victim, "table")
	victim.aim_yaw = PI
	victim.aim_pitch = 0.0
	await wait_real(0.2)
	var pieces: int = victim.remaining_parts.size()
	check(game.is_shielding(victim) and pieces == Catalog.component_ids("table").size(), "the victim raises a full table shield")
	var shielded = keycap(actor.actor_id, victim.position + Vector3(0, 1.0, 3.0), Vector3.FORWARD)
	game._shot_contact(shielded, victim, victim.position + Vector3.UP, Vector3.BACK)
	check(victim.remaining_parts.size() == pieces and victim.health == 100.0, "a facing Riot Shield blocks keycaps without losing a piece")
	game.loadouts[victim.actor_id] = PackedStringArray()
	game._release_hold(victim.actor_id)

	await finish()
