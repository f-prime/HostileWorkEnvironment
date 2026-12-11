extends SceneTree
## Confirmed hitmarkers, the block cue, and the throw hold window.
## godot --headless --path . --script tests/combat_feedback.gd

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
		push_error("Combat feedback: " + message)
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
	print("COMBAT FEEDBACK: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)


func arm(actor: Node, kind: String) -> Node:
	var prop = game._new_pickup(kind, Catalog.component_ids(kind), Transform3D(Basis.IDENTITY, actor.position + Vector3(0, 1.0, -1.2)))
	game._take_hold(actor, prop)
	await wait_real(0.4)
	return prop


func _run() -> void:
	game = load("res://remake/Rumble.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.music = null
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
		employee.protected_until = 0.0
	actor.reset_at(Vector3(0, 50.05, 0))
	victim.reset_at(Vector3(0, 50.05, -6))
	await wait_real(0.4)
	victim.protected_until = 0.0
	victim.health = 100.0

	# Direct throws use the first contacted rig body, even if they later touch the head.
	for sample: Vector2 in [Vector2(2, 75), Vector2(1, 50), Vector2(0, 50), Vector2(3, 37.5), Vector2(8, 37.5)]:
		var body: RigidBody3D = victim._rig.bodies[int(sample.x)]
		victim.health = 100.0
		game.projectile_serial += 1
		var zoned_shot = game._spawn_shot(game.projectile_serial, 1, "chair", "base", 0.0,
			Transform3D(Basis.IDENTITY, body.global_position), Vector3.FORWARD)
		zoned_shot.damage = 50.0
		zoned_shot.knockback = 0.0
		game._shot_contact(zoned_shot, body, body.global_position, Vector3.BACK)
		var head: RigidBody3D = victim._rig.bodies[2]
		game._shot_contact(zoned_shot, head, head.global_position, Vector3.BACK)
		check(is_equal_approx(victim.health, 100.0 - sample.y), "%s takes %s damage once from a 50-damage throw" % [body.name, sample.y])
		game._remove_shot(zoned_shot)
	victim.health = 100.0

	# Headless disables playback; re-enable it for the routing assertions.
	var audio_was_enabled: bool = game.audio.playback_enabled
	game.audio.playback_enabled = true

	# A non-lethal confirmed hit shows the ordinary hitmarker and clicks.
	game.ui._crosshair.clear()
	game.audio.stop_all()
	var before_audio: int = game.audio.events_played
	game._damage(victim, 1, 10.0, Vector3.ZERO, "chair")
	check(game.ui._crosshair.hit_left > 0.0, "non-lethal damage restores the hitmarker")
	check(not game.ui._crosshair.lethal, "non-lethal damage uses the ordinary marker")
	check(game.audio.events_played == before_audio + 2, "the attacker hears a hit click alongside the body impact")

	game.ui._crosshair.clear()
	before_audio = game.audio.events_played
	victim.protected_until = game._now() + 1.0
	game._damage(victim, actor.actor_id, 10.0, Vector3.ZERO, "chair")
	check(game.ui._crosshair.hit_left == 0.0 and game.audio.events_played == before_audio,
		"contact that deals no damage gives no hit cue")
	victim.protected_until = 0.0

	# An incoming shot hitting the held prop confirms a block without a hitmarker.
	var shield = await arm(actor, "chair")
	actor.blocking = true
	game.ui._crosshair.clear()
	game.audio.stop_all()
	before_audio = game.audio.events_played
	var at: Vector3 = shield.global_position
	game.projectile_serial += 1
	var shot = game._spawn_shot(game.projectile_serial, victim.actor_id, "keycap", "key", 0.0,
		Transform3D(Basis.IDENTITY, at), Vector3.BACK * 60.0)
	var health_before: float = actor.health
	game._shot_contact(shot, shield, at, Vector3.FORWARD)
	check(game.ui._crosshair.block_left > 0.0 and not game.ui._crosshair.block_cracked, "a full block shows the intact shield")
	check(game.audio.events_played == before_audio + 2, "the defender hears a clack alongside the prop impact")
	check(actor.health == health_before and game.ui._crosshair.hit_left == 0.0, "a full block deals no damage and shows no hitmarker")

	# An unattended shield still makes its world impact sound.
	game._release_hold(actor.actor_id, false)
	shield.planted = true
	game.ui._crosshair.clear()
	game.audio.stop_all()
	before_audio = game.audio.events_played
	game.projectile_serial += 1
	shot = game._spawn_shot(game.projectile_serial, victim.actor_id, "keycap", "key", 0.0,
		Transform3D(Basis.IDENTITY, at), Vector3.BACK * 60.0)
	game._shot_contact(shot, shield, at, Vector3.FORWARD)
	check(game.ui._crosshair.block_left == 0.0 and game.ui._crosshair.hit_left == 0.0, "unattended cover gives neither reticle cue")
	check(game.audio.events_played == before_audio + 1, "unattended cover only plays its world impact")

	# A heavy component overmatches a small prop without dealing its full damage.
	var light_shield = await arm(actor, "phone")
	actor.blocking = true
	game.ui._crosshair.clear()
	actor.protected_until = 0.0
	at = light_shield.global_position
	game.projectile_serial += 1
	shot = game._spawn_shot(game.projectile_serial, victim.actor_id, "chair", "base", 0.0,
		Transform3D(Basis.IDENTITY, at), Vector3.BACK * 12.0)
	shot.mass = 10.0
	shot.damage = 20.0
	health_before = actor.health
	game._shot_contact(shot, light_shield, at, Vector3.FORWARD)
	check(actor.health < health_before and actor.health > health_before - 20.0,
		"a lighter held prop reduces damage without stopping it")
	check(game.ui._crosshair.block_left > 0.0 and game.ui._crosshair.block_cracked,
		"penetrating damage shows a cracked shield to the defender")
	game.audio.playback_enabled = audio_was_enabled

	# A short press throws one normal piece and never starts a charge.
	check(is_equal_approx(game.THROW_HOLD_DELAY, 0.15), "the hold window is 0.15 seconds")
	await arm(actor, "chair")
	game.attack_ready.erase(1)
	var parts_before: int = actor.remaining_parts.size()
	var serial_before: int = game.projectile_serial
	game._begin_throw_hold(actor)
	check(game.local_charge < 0.0 and not game.charge_starts.has(1), "a fresh press does not start a charge")
	game._release_throw(actor)
	check(game.projectile_serial == serial_before + 1, "a quick tap throws one piece")
	check(actor.remaining_parts.size() == parts_before - 1, "a quick tap spends exactly one piece")
	check(not game.charge_starts.has(1), "a quick tap never starts an authoritative charge")

	# Two rapid taps wait out recovery, then throw in order at normal power.
	game.attack_ready[1] = game._now() + 1.0
	for tap in 2:
		game._begin_throw_hold(actor)
		game._release_throw(actor)
	check(game.projectile_serial == serial_before + 1 and game.buffered_taps.get(1, []).size() == 2,
		"rapid taps buffer without firing during recovery")
	check(not game.charge_starts.has(1), "buffered taps never start an authoritative charge")
	for tap in 2:
		game.attack_ready.erase(1)
		await wait_real(0.04)
		var queued = game.projectiles.get(serial_before + 2 + tap)
		check(queued != null and queued.charged == 0.0, "each queued tap fires a normal projectile")
	check(not game.buffered_taps.has(1), "both taps leave the queue")

	# Holding past the window arms the charge and releases it on button-up.
	await arm(actor, "chair")
	game.attack_ready.erase(1)
	serial_before = game.projectile_serial
	game._begin_throw_hold(actor)
	game.local_hold_start -= game.THROW_HOLD_DELAY + 0.02
	game._tick_throw_hold()
	check(game.local_charge >= 0.0 and game.charge_starts.has(1), "holding past the window arms the charge")
	game.charge_starts[1] = game._now() - 0.3
	game._release_throw(actor)
	check(game.projectile_serial == serial_before + 1, "releasing a held throw launches one piece")
	check(game.projectiles[serial_before + 1].charged > 0.5, "the server applies charge to a deliberate throw")
	check(not game.charge_starts.has(1), "releasing a held throw clears the charge")

	# A lethal component hit shows the whole object between player names.
	victim.health = 5.0
	game.ui._clear_notices()
	game.ui._crosshair.clear()
	at = victim.position + Vector3.UP
	game.projectile_serial += 1
	shot = game._spawn_shot(game.projectile_serial, 1, "chair", "base", 0.0,
		Transform3D(Basis.IDENTITY, at), Vector3.FORWARD * 12.0)
	shot.damage = 25.0
	game._shot_contact(shot, victim, at, Vector3.BACK)
	check(game.ui._crosshair.hit_left > 0.0 and game.ui._crosshair.lethal, "lethal damage keeps the KO marker")
	if check(game.ui._notices.size() == 1, "a lethal hit produces one killfeed row"):
		var row: HBoxContainer = game.ui._notices.back().node.get_child(0)
		var icon: TextureRect = row.get_child(1)
		check(row.get_child(0).text == actor.nickname and row.get_child(2).text == victim.nickname,
			"the names frame the icon without a text description")
		var thumbnail: SubViewport = icon.get_child(0)
		var model := thumbnail.get_node_or_null("ChairModel")
		check(model != null and model.get_child_count() == Catalog.component_ids("chair").size(),
			"a chair base KO uses the full chair model")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var image := icon.texture.get_image()
			check(image != null and image.get_used_rect().has_area(), "the icon renders visible pixels")
	game.ui._clear_notices()
	game.ui.show_knockout(actor.nickname, victim.nickname, "keycap")
	var key_icon: TextureRect = game.ui._notices.back().node.get_child(0).get_child(1)
	check(key_icon.get_child(0).has_node("KeyboardModel"), "a keycap KO uses a keyboard icon")

	for limb in [2, 1]:
		victim.reset_at(Vector3(0, 50, -6))
		victim.health = 10.0
		var body: RigidBody3D = victim._rig.bodies[limb]
		game.projectile_serial += 1
		var finishing_shot = game._spawn_shot(game.projectile_serial, 1, "chair", "base", 0.0,
			Transform3D(Basis.IDENTITY, body.global_position), Vector3.FORWARD)
		game._shot_contact(finishing_shot, body, body.global_position, Vector3.BACK)
		var card: Node = game.ui._notices.back().node
		check(card.get_child(0).accessibility_name.ends_with("(headshot)") == (limb == 2),
			"only a finishing hit on the head is labeled a headshot")
		game._remove_shot(finishing_shot)
	check_scoring(actor, victim)
	game.phase = "results"
	game._update_local_ui(0.0)
	check(game.ui._results_title.text.ends_with("/ EMPLOYEE OF THE MONTH"), "the winner award appears at the top of the results")
	check_online_bot_spread(actor)
	await finish()


func check_online_bot_spread(actor: RumbleActor) -> void:
	var prop: RumblePickup = game._new_pickup("chair", Catalog.component_ids("chair"), Transform3D(Basis.IDENTITY, Vector3(7, 51, 3)))
	var center := actor.interaction_eye()
	actor.is_bot = true
	var hits: Array[int] = []
	for online in [false, true]:
		game.dedicated = online
		seed(2720)
		var landed := 0
		for i in 5000:
			var direction: Vector3 = game._throw_direction(actor, prop, center, Vector3.UP)
			if direction.dot(Vector3.UP) >= cos(deg_to_rad(4.0)):
				landed += 1
		hits.append(landed)
	game.dedicated = false
	actor.is_bot = false
	game._remove_drop(prop.pickup_id)
	check(hits[0] > 0 and absf(float(hits[1]) / float(hits[0]) - 0.8) < 0.04,
		"online bot spread lands about 20%% fewer throws in a fixed target cone (%d vs %d)" % [hits[1], hits[0]])


func check_scoring(killer: RumbleActor, victim: RumbleActor) -> void:
	var helper: RumbleActor = game.actors[-2]
	var other: RumbleActor = game.actors[-3]
	victim.reset_at(Vector3(0, 50, -6))
	game._damage(victim, helper.actor_id, 45.0, Vector3.ZERO, "chair")
	victim.health += 10.0
	game._damage(victim, helper.actor_id, 20.0, Vector3.ZERO, "chair")
	game._damage(victim, other.actor_id, 40.0, Vector3.ZERO, "chair")
	var points := killer.score
	var kills := killer.kills
	game._damage(victim, killer.actor_id, 500.0, Vector3.ZERO, "chair")
	check(killer.score == points + 100 and killer.kills == kills + 1, "a player KO awards 100 points and one kill")
	check(helper.score == 0 and helper.assists == 0, "healing erases earlier assist credit")
	check(other.score == 25 and other.assists == 1 and other.kills == 0, "40 damage earns one assist and 25 points")
	check(victim.damage_credit.is_empty() and game.standings()[0].id == killer.actor_id, "a KO clears the ledger and placement is by points")
	game.ui.update_hud({"health": 37.5, "health_max": 100, "weapon": Catalog.display_name("water_cooler")})
	check(game.ui._health.text == "37.5" and is_equal_approx(game.ui._health_bar.ratio, 0.375)
		and game.ui._health_bar.get_theme_stylebox("fill").get_minimum_size() == Vector2.ZERO,
		"health fill is proportional and agrees with the fractional label")
	check(game.ui._weapon.text == "Water Cooler", "held props use their catalog display names")
