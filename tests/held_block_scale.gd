extends SceneTree

const Catalog = preload("res://remake/weapon_catalog.gd")
const Pickup = preload("res://remake/rumble_pickup.gd")
const Fixture = preload("res://tests/match_fixture.gd")

var game: Node
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("Held block and scale: " + message)


func set_block(actor: RumbleActor, active: bool) -> void:
	actor.simulate(1.0 / 60.0, {"block": active})
	game._drive_holds()


func fire_at(owner: int, target: Vector3, kind: String, part: String) -> RumbleProjectile:
	game.projectile_serial += 1
	return game._spawn_shot(game.projectile_serial, owner, kind, part, 0.0,
		Transform3D(Basis.IDENTITY, target + Vector3.BACK * 3.0), Vector3.FORWARD * 30.0)


func corridor_wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 4.0, 8.0)
	collision.shape = box
	wall.add_child(collision)
	wall.position = at
	game.add_child(wall)
	return wall


func _run() -> void:
	game = load("res://remake/Rumble.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.music = null
	Fixture.stage(game)
	for actor: RumbleActor in game.actors.values():
		actor.is_bot = false
	game.phase = "running"
	game.remaining = 120.0
	await physics_frame
	var player: RumbleActor = game.actors[1]
	player.reset_at(Vector3(0, 50, 0))
	player.aim_yaw = 0.0
	player.protected_until = 0.0

	var ids := Catalog.component_ids("yard_car")
	var home := Transform3D(Basis.IDENTITY, Vector3(4, 51, -4))
	var car: RumblePickup = game._new_pickup("yard_car", ids, home)
	var mass := car.mass
	var original_shape: Shape3D = car._shapes[0].shape
	check(car.hold_scale == 1.0, "loose car starts at full size")
	game._take_hold(player, car)
	game._drive_holds()
	check(is_equal_approx(car.hold_scale, 0.35) and car.mass == mass, "held car shrinks to 35% with the same mass")
	var art := car.component_art(ids[0])
	check(art.global_basis.get_scale().is_equal_approx(Vector3.ONE * 0.35), "car art uses the carry scale")
	check((car._shapes[0].shape as ConvexPolygonShape3D).points[0].is_equal_approx(
		(original_shape as ConvexPolygonShape3D).points[0] * 0.35), "car collision hull uses the carry scale")
	var hull: BoxShape3D = car.carry_boundary().shape
	check(is_equal_approx(hull.size.z, Catalog.assembly_bounds("yard_car", ids).size.z * 0.35 + 0.024),
		"carry clearance only requires space for the scaled car")
	var doorway := Vector3(25, 51, -4)
	var left_wall := corridor_wall(doorway + Vector3.LEFT * 0.65)
	var right_wall := corridor_wall(doorway + Vector3.RIGHT * 0.65)
	game.set_physics_process(false)
	await physics_frame
	var carry_target := Transform3D(Basis.IDENTITY, doorway + Vector3.FORWARD)
	car.drive_clear_hold(carry_target, doorway)
	check(not car.carry_blocked and car.global_transform.is_equal_approx(carry_target),
		"scaled car can be carried through a passage narrower than its full hull")
	check(not car.release_is_clear(car.full_size_pose()), "the full-size car cannot be dropped into the passage walls")
	var chassis := carry_target.origin + Vector3.UP * (0.44 * car.hold_scale)
	var ray := PhysicsRayQueryParameters3D.create(chassis + Vector3.BACK * 3.0, chassis + Vector3.FORWARD * 3.0, Pickup.HELD_SHIELD_LAYER)
	var space := car.get_world_3d().direct_space_state
	await physics_frame
	check(space.intersect_ray(ray).is_empty(), "idle car is invisible to shield collision queries")
	car.blocking = true
	await physics_frame
	check(space.intersect_ray(ray).get("collider") == car, "the scaled chassis intercepts hits when blocking")
	left_wall.free()
	right_wall.free()
	game.set_physics_process(true)
	game._drive_holds()
	var moving := {"move": Vector2.UP, "sprint": true}
	var normal: Dictionary = game._carry_movement(player, moving)
	var guard: Dictionary = game._carry_movement(player, {"move": Vector2.UP, "sprint": true, "block": true})
	check(normal.move.is_equal_approx(Vector2.UP * Catalog.carry_speed_scale("yard_car", ids)) and not normal.sprint,
		"shrinking keeps the heavy carry speed and sprint limit")
	check(guard.move.is_equal_approx(normal.move * 0.6) and not guard.sprint, "block stacks a 60 percent movement multiplier")

	set_block(player, true)
	var replica := Pickup.new()
	replica.kind = "yard_car"
	replica.simulation_enabled = false
	game.add_child(replica)
	replica.holder_id = player.actor_id
	replica.apply_physics(car.capture_physics(), true)
	check(replica.component_art(ids[0]).global_transform.is_equal_approx(art.global_transform)
		and replica.collision_layer == car.collision_layer, "replica derives scale and receives block state")
	replica.holder_id = 0
	check(replica.hold_scale == 1.0 and not replica.blocking, "replica restores full size and clears guard on release")
	replica.free()

	set_block(player, false)
	game._release_hold(player.actor_id)
	check(car.hold_scale == 1.0 and car._shapes[0].shape == original_shape and car.mass == mass and not car.freeze,
		"dropping restores original collision and mass before simulation")
	game._take_hold(player, car)
	game._drive_holds()
	var preview_id: int = game._predict_throw(player, 0.0)
	var preview: Node3D = game.release_previews[preview_id][0]
	var preview_art: Node3D = preview.get_child(0)
	check(preview_art.global_basis.get_scale().is_equal_approx(Vector3.ONE), "predicted throw also renders at full size")
	game._finish_preview(preview_id)
	game.attack_ready.erase(player.actor_id)
	game.perform_action(player.actor_id, "quick_throw", {"yaw": 0.0, "pitch": 0.0})
	var wreck: RumbleProjectile = game.projectiles.get(game.projectile_serial)
	var spec := Catalog.component("yard_car", ids[0])
	check(wreck != null and wreck.kind == "yard_car" and wreck.global_basis.get_scale().is_equal_approx(Vector3.ONE)
		and is_equal_approx(wreck.mass, float(spec.mass)) and is_equal_approx(wreck.velocity.length(), float(spec.speed))
		and is_equal_approx(wreck.damage, float(spec.damage)), "throw launches a full-size wreck with original stats")
	if wreck:
		game._remove_shot(wreck)
	await physics_frame

	var book_ids := Catalog.component_ids("bookcase")
	var bookcase: RumblePickup = game._new_pickup("bookcase", book_ids, home)
	game._take_hold(player, bookcase)
	game._drive_holds()
	check(bookcase.hold_scale < 1.0, "whole bookcase shrinks while held")
	game.attack_ready.erase(player.actor_id)
	game.perform_action(player.actor_id, "quick_throw", {"yaw": 0.0, "pitch": 0.0})
	check(bookcase.hold_scale == 1.0 and not bookcase.freeze and bookcase.wind_owner == player.actor_id
		and bookcase.remaining_parts == book_ids and bookcase._model.scale.is_equal_approx(Vector3.ONE),
		"throwing the same rigid body restores its complete full-size assembly")
	game._remove_drop(bookcase.pickup_id)

	var fridge: RumblePickup = game._new_pickup("fridge", Catalog.component_ids("fridge"), home)
	var door: RigidBody3D = fridge._bodies["door_0"]
	door.global_position += Vector3.RIGHT * 0.15
	game._take_hold(player, fridge)
	check((door.global_position - fridge.global_position).is_equal_approx(Vector3.RIGHT * 0.15 * fridge.hold_scale)
		and fridge.component_art("door_0").scale.is_equal_approx(Vector3.ONE * fridge.hold_scale),
		"articulated pieces shrink with their offsets")
	fridge.set_parts(fridge.remaining_parts.slice(0, -1))
	check(fridge.component_art("door_0").scale.is_equal_approx(Vector3.ONE * fridge.hold_scale),
		"rebuilding held geometry reapplies the scale")
	game._release_hold(player.actor_id, false)
	check((fridge._bodies["door_0"].global_position - fridge.global_position).is_equal_approx(Vector3.RIGHT * 0.15),
		"release restores the articulated offset")

	var phone: RumblePickup = game._new_pickup("phone", Catalog.component_ids("phone"), home)
	game._take_hold(player, phone)
	set_block(player, false)
	var parts := phone.remaining_parts.duplicate()
	var at := player.global_position + Vector3.UP
	var shot := fire_at(-1, at, "chair", "base")
	shot.mass = 10.0
	shot.damage = 20.0
	shot.impact_velocity = Vector3.FORWARD * 30.0
	game._shot_contact(shot, phone, at, Vector3.BACK)
	check(phone.collision_layer == 0 and phone.collision_mask == 0 and shot.armed and phone.remaining_parts == parts,
		"ordinary carry cannot collide with or absorb an incoming throw")
	check(game._shielded_blast(player, at) == 1.0, "ordinary carry gives no blast protection")
	var health := player.health
	set_block(player, true)
	check(phone.collision_layer == Pickup.HELD_SHIELD_LAYER, "active block enables interception")
	game._shot_contact(shot, phone, at, Vector3.BACK)
	check(not shot.armed and player.health < health and player.health > health - shot.damage,
		"a small blocking prop reduces damage from a heavier throw")
	var light_guard: RumblePickup = game._new_pickup("phone", Catalog.component_ids("phone"), home)
	game._take_hold(player, light_guard)
	player.guard_stamina = 1.0
	game._step_guard(player, {"block": true}, 1.0)
	var light_hold_stamina := player.guard_stamina
	set_block(player, true)
	game._held_shield_impact(light_guard, 1, -1, 1.0, 0.0, "impact", at)
	var light_hit_cost := light_hold_stamina - player.guard_stamina
	var before_heavy_hit := player.guard_stamina
	game._held_shield_impact(light_guard, 1, -1, 10.0, 0.0, "impact", at)
	check(before_heavy_hit - player.guard_stamina > light_hit_cost, "heavier hits cost more stamina")
	game._take_hold(player, fridge)
	check(player.guard_stamina < before_heavy_hit, "swapping props does not replenish stamina")
	player.guard_stamina = 1.0
	game._step_guard(player, {"block": true}, 1.0)
	check(player.guard_stamina < light_hold_stamina, "a heavy prop takes more stamina to keep raised")
	set_block(player, true)
	var before_fridge_hit := player.guard_stamina
	game._held_shield_impact(fridge, 1, -1, 1.0, 0.0, "impact", at)
	check(before_fridge_hit - player.guard_stamina < light_hit_cost, "a heavier held prop braces the same hit better")
	player.guard_stamina = 0.01
	var final_hit: Dictionary = game._held_shield_impact(fridge, 1, -1, 1.0, 0.0, "impact", at)
	check(not final_hit.is_empty() and player.guard_exhausted and not game.is_blocking(player)
		and fridge.collision_layer == 0, "the final hit blocks and immediately drops the guard")
	game._step_guard(player, {"block": true}, 3.0)
	set_block(player, true)
	check(player.guard_stamina == 0.0 and not player.blocking, "holding block while exhausted cannot recover")
	game._step_guard(player, {"block": false}, 1.0)
	var state: Dictionary = game._snapshot()
	game._apply_snapshot(state, true)
	check(player.guard_exhausted and player.guard_stamina == 0.5, "snapshot preserves partial recovery and exhaustion")
	game._step_guard(player, {"block": false}, 1.0)
	set_block(player, true)
	check(player.guard_stamina == 1.0 and game.is_blocking(player), "releasing block restores the guard")
	set_block(player, false)
	game.loadouts[1] = PackedStringArray(["table"])
	var table: RumblePickup = game._new_pickup("table", Catalog.component_ids("table"), home)
	game._take_hold(player, table)
	check(game.is_blocking(player) and table.collision_layer == Pickup.HELD_SHIELD_LAYER,
		"Riot Shield still blocks without input")
	game._held_shield_impact(table, 1, -1, 10.0, 0.0, "impact", at)
	check(player.guard_stamina == 1.0, "Riot Shield impacts keep their part loss without costing stamina")

	game.queue_free()
	await process_frame
	print("HELD BLOCK SCALE: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
