extends SceneTree

const Game = preload("res://remake/rumble_game.gd")
const Catalog = preload("res://remake/weapon_catalog.gd")
const Roof = preload("res://remake/roof_access.gd")

var failures := 0
var game: Game
var player: RumbleActor
var opponent: RumbleActor


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func aim(actor: RumbleActor, feet: Vector3, target: Vector3) -> void:
	var offset := target - (feet + Vector3.UP * 1.48)
	actor.set_pose(feet, atan2(-offset.x, -offset.z), atan2(offset.y, Vector2(offset.x, offset.z).length()))


func _run() -> void:
	game = load("res://remake/Rumble.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while not game.arena.navigation_ready:
		await physics_frame
	check(game.arena.validate_navigation(), "Office navigation and authored supplies remain valid")
	check(not game.arena.get_route(Vector3(8, 0, 17), Vector3(20, RumbleArena.GROUNDS_Y, 35)).is_empty(),
		"Lobby stairs join the outdoor and indoor bot routes")
	var ground := RumbleArena.GROUNDS_Y
	var top := RumbleArena.ROOF_Y
	var first := lerpf(ground, top, 1.0 / 3.0)
	var second := lerpf(ground, top, 2.0 / 3.0)
	var stairs := PackedVector3Array([Vector3(-20.4, ground, -22.5), Vector3(-18.4, ground, -22.5),
		Vector3(-10.4, first, -22.5), Vector3(-5.8, first, -22.5), Vector3(2.2, second, -22.5),
		Vector3(6.8, second, -22.5), Vector3(14.8, top, -22.5), Vector3(17.1, top, -22.5),
		Vector3(17.1, top, -16.5)])
	for index in stairs.size() - 1:
		check(game.arena._clear(stairs[index], stairs[index + 1]), "Stairwell segment %d has support and player clearance" % index)
	check(game.arena._clear(stairs[-1], stairs[-2]), "Roof exit has support and clearance on the return trip")
	var shell: Array[RID] = []
	for panel in game.arena.exterior_panels:
		shell.append(panel.get_rid())
	for x in [14.8, 17.1, 19.4]:
		var at := Vector3(x, top, -17.8)
		var probe := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 0.3, 1, shell)
		check(game.get_world_3d().direct_space_state.intersect_ray(probe).is_empty(),
			"Stair landing and rails stay outside the office roof at x=%s" % x)
	check(game.roof.flight_at.is_equal_approx(RumbleArena.HELIPAD_CENTER), "Helicopter parks at the painted helipad center")
	var flashes := game.menu.reduced_flashes
	var motion := game.menu.reduced_motion
	game.menu.reduced_flashes = true
	game.menu.settings_changed.emit()
	check(game.arena._disco_material.get_shader_parameter("animate_tiles") == false, "Reduced Flashes freezes the disco tiles")
	game.menu.reduced_flashes = false
	game.menu.reduced_motion = false
	game.menu.settings_changed.emit()
	check(game.arena._disco_material.get_shader_parameter("animate_tiles") == true, "Normal settings animate the disco tiles")
	game.menu.reduced_flashes = flashes
	game.menu.reduced_motion = motion
	game.menu.settings_changed.emit()
	player = game._spawn_actor(1, "Helicopter pilot", false)
	opponent = game._spawn_actor(2, "Ground defender", false)
	opponent.protected_until = 0.0
	game.phase = "setup"
	game.remaining = 200.0
	game.active_round_play = 60.0
	game.roof.step(0.0)
	check(game.roof.door_index == -1, "Setup cannot reveal a roof door")
	game.phase = "running"
	game.active_round_play = 59.99
	game.roof.step(0.0)
	check(game.roof.door_index == -1 and game.roof.items.is_empty(), "Roof objectives wait for one minute of play")
	game.active_round_play = 60.0
	game.roof.step(0.0)
	check(game.roof.door_index >= 0 and game.roof.items.has("helicopter_key"), "Door and key reveal at one minute")
	var first_surface: String = game.arena.roof_door_sites[game.roof.door_index].surface
	var first_key_home := game.roof.key_home
	check(game.roof.capture(game._now()).banner > 0.0, "Reveal banner is shared with joining clients")
	var stale := game.roof.capture(game._now())
	stale.banner = 0.0
	game.roof.apply(stale, game._now())
	game._update_local_ui(0.0)
	check(game.ui._event.text == Roof.REVEAL_BANNER, "A stale motion frame cannot clear the reveal banner")
	check(not game.roof.items.has("cuck_chair"), "Chair does not spawn until a player opens the door")

	var surfaces: Dictionary = {}
	for index in game.arena.roof_door_sites.size():
		game.roof.door_index = index
		var site: Dictionary = game.arena.roof_door_sites[index]
		surfaces[site.surface] = true
		var pose: Transform3D = site.pose
		var approach: Vector3 = site.approach
		aim(player, approach + Vector3.UP * 0.055, pose.origin)
		check(game.roof.interaction(player) == "door", "Roof door of type %s is visible from its approach" % site.surface)
		game.perform_action(1, "roof_interact")
		check(player.position.distance_to(RumbleArena.STAIRWELL_ENTRY) < 0.25, "Door enters physical stairwell: " + str(site.surface))
		aim(player, RumbleArena.STAIRWELL_ENTRY, RumbleArena.STAIRWELL_RETURN)
		game.perform_action(1, "roof_interact")
		check(player.position.distance_to(approach) < 0.2, "Stairwell returns to a clear office landing: " + str(site.surface))
	check(surfaces.size() == 6 and game.roof.opened and game.roof.items.has("cuck_chair"), "Six surfaces and one outdoors chair")

	aim(player, Roof.PAD + Vector3(2.4, 0.07, 0), Roof.PAD + Vector3.UP)
	game.perform_action(1, "roof_interact")
	check(game.roof.pilot == 0 and not game.roof.unlocked, "The roof helicopter starts locked")

	var key: RumblePickup = game.roof.items["helicopter_key"]
	player.set_pose(key.position + Vector3(0.0, 0.03, 1.3), 0, -0.6)
	await physics_frame
	game.perform_action(1, "pickup", {"id": key.pickup_id})
	check(player.weapon_kind == "helicopter_key", "Normal interaction can grab the indoor key")
	if player.weapon_kind != "helicopter_key":
		_finish()
		return
	game.perform_action(1, "drop")
	game.perform_action(1, "shove")
	check(key.holder_id == 1 and player.ammo == 1, "Key can only be thrown while held")
	var office := Vector3(-4.2, 0.08, -7.6)
	opponent.set_pose(office + Vector3(3.2, 0, 0), 0, 0)
	opponent.simulation_enabled = false
	aim(player, office, opponent.position + Vector3.UP * 1.38)
	key.global_position = office + Vector3(0.84, 1.37, 0)
	key.linear_velocity = Vector3.ZERO
	game.perform_action(1, "charge")
	game.charge_starts[1] = game._now() - 2.0
	game.perform_action(1, "fire")
	var key_shot: RumbleProjectile = game.projectiles.get(game.projectile_serial)
	check(is_instance_valid(key_shot) and player.weapon_kind.is_empty(), "Throw spends the only held key")
	if not is_instance_valid(key_shot):
		_finish()
		return
	for tick in 30:
		await physics_frame
		if not key_shot.armed:
			break
	check(not key_shot.armed and is_equal_approx(opponent.health, 50.0), "A fully charged key throw deals exactly 50 damage")
	aim(player, key_shot.position * Vector3(1, 0, 1) + Vector3(0, 0.08, 1), key_shot.position)
	game.perform_action(1, "pickup_piece", {"id": key_shot.projectile_id})
	key = game.roof.items.get("helicopter_key")
	check(is_instance_valid(key) and key.holder_id == 1, "Spent key is recoverable")
	if not is_instance_valid(key):
		_finish()
		return
	var site: Dictionary = game.arena.roof_door_sites[game.roof.door_index]
	var pose: Transform3D = site.pose
	aim(player, site.approach + Vector3.UP * 0.055, pose.origin)
	game.perform_action(1, "roof_interact")
	check(key.holder_id == 1 and key.position.distance_to(player.position) < 1.5, "Carried key crosses the portal")
	aim(player, Roof.PAD + Vector3(2.4, 0.07, 0), Roof.PAD + Vector3.UP)
	player.health = 63.0
	game.perform_action(1, "roof_interact")
	check(game.roof.unlocked and player.piloting and not game.roof.items.has("helicopter_key"), "Boarding consumes the key and seats the pilot")
	check(game.roof.health == 250.0 and player.health == 63.0, "The gunship starts with 250 HP and keeps the pilot's own HP")
	game._update_local_ui(0.0)
	check(game.ui._health_bar.max_value == 250.0 and game.ui._health.text == "250", "Pilot HUD displays airframe HP")
	for tick in 150:
		game.roof.step(1.0/60, {"jump": true})
	check(game.roof.lift == 1.0 and game.roof.flight_at.y > Roof.PAD.y + 1, "Collective lifts off from pad")
	for tick in 36:
		game.roof.step(1.0/60, {"move": Vector2.UP})
	var drift := game.roof.flight_at.z
	game.roof.step(0.1)
	check(game.roof.tilt.x < 0 and game.roof.flight_at.z < drift, "Cyclic pitches forward and released controls preserve momentum")
	for tick in 180:
		game.roof.step(1.0/60)
	check(game.roof.airspeed.length() < 0.05 and game.roof.tilt.length() < 0.002, "Released controls settle into a level hover")
	player.aim_yaw = PI / 2.0
	for tick in 28:
		game.roof.step(1.0/60, {"move": Vector2.UP})
	check(game.roof.airspeed.x < -8.0 and absf(game.roof.airspeed.z) < 0.05, "Forward follows the pilot's horizontal view")
	game.roof.step(1.0/60, {"move": Vector2.DOWN})
	check(game.roof.airspeed.x < 0.0, "Reversing does not instantly reverse velocity")
	for tick in 28:
		game.roof.step(1.0/60, {"move": Vector2.DOWN})
	check(game.roof.airspeed.x > 8.0, "The helicopter responds to the reversed input")
	for tick in 28:
		game.roof.step(1.0/60, {"move": Vector2.RIGHT, "sprint": true})
	check(game.roof.airspeed.z < -8.0 and is_zero_approx(game.roof.flight_yaw), "Right input strafes relative to the view even with Sprint held")
	player.aim_yaw = 0.0
	game.roof._process(0)
	check(game.roof._cockpit.visible and not game.roof._helicopter.visible and player.camera.position.y > game.roof._cockpit.position.y + 0.2, "Pilot looks over the coaming on boarding")
	var hover_height := game.roof.flight_at.y
	for tick in 60:
		game.roof.step(1.0/60, {"slide": true})
	check(game.roof.flight_at.y < hover_height - 1 and player.aim_pitch > -0.1, "Descend lowers the aircraft without pitching the sight")
	for tick in 60:
		game.roof.step(1.0/60, {"jump": true})
	check(game.roof.airspeed.y > 1, "Climb reverses descent independently of aim")
	if OS.get_environment("COCKPIT_PREVIEW") != "":
		game.menu.hide()
		game.ui.hide()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("COCKPIT_PREVIEW"))
	opponent.health = 100.0
	var tile: StaticBody3D = game.arena.roof_panels[35]
	var sight := PhysicsRayQueryParameters3D.create(tile.position + Vector3.UP, tile.position + Vector3.DOWN, 1)
	var space := game.get_world_3d().direct_space_state
	check(space.intersect_ray(sight).get("collider") == tile, "Intact roof blocks sight into upper office")
	game.roof.flight_at = tile.position + Vector3.UP*3 - Roof.SEAT
	game.roof.airspeed = Vector3.ZERO
	game.roof.collective = 0
	game.roof.step(1.0/60)
	player.aim_pitch = -1.45
	game.roof._process(1.0)
	check(player.camera.position.z < game.roof._cockpit.position.z - 1, "Steep down-look clears the cockpit nose")
	var rendered: Dictionary = game.roof.rendered_sight()
	var reticle_ray := PhysicsRayQueryParameters3D.create(rendered.eye, rendered.eye + rendered.look * 60, 1)
	var seen := space.intersect_ray(reticle_ray)
	check(seen.get("collider") == tile, "Roof tile is under the rendered reticle")
	# The authoritative frame may advance between render and fire.
	game.roof.flight_yaw += 0.08
	_fire_pod(MOUSE_BUTTON_LEFT, Roof.MissilePod.LEFT)
	var aimed: RumbleProjectile = game.projectiles.get(game.projectile_serial)
	var left_muzzle: Vector3 = game.roof.flight_at + game.roof._attitude() * Roof.MISSILE_MUZZLES[Roof.MissilePod.LEFT]
	check(aimed != null and aimed.position.is_equal_approx(left_muzzle), "Left click fires the left pod")
	check(aimed != null and aimed.velocity.normalized().dot(aimed.position.direction_to(seen.position)) > 0.9999, "Rocket from authoritative muzzle converges on rendered sight")
	game.roof.flight_yaw -= 0.08
	for tick in 60:
		await physics_frame
		if not tile.visible:
			break
	check(not tile.visible and space.intersect_ray(sight).is_empty(), "Downward gunship rocket opens a real sightline through the roof")
	var next: StaticBody3D = game.arena.roof_panels[36]
	sight.from = next.position + Vector3.UP
	sight.to = next.position + Vector3.DOWN
	check(space.intersect_ray(sight).get("collider") == next, "Neighboring roof tile still shields its room")
	# Place a defender under the opening after the initial blast. Only a
	# follow-up projectile passing through the missing tile can damage them.
	opponent.set_pose(Vector3(tile.position.x, RumbleArena.SECOND_FLOOR_Y + 0.05, tile.position.z - 0.95), 0, 0)
	opponent.protected_until = 0.0
	game.local_yaw = 0.0
	game.local_pitch = -1.45
	player.aim_yaw = game.local_yaw
	player.aim_pitch = game.local_pitch
	game.roof._process(1.0)
	_fire_pod(MOUSE_BUTTON_RIGHT, Roof.MissilePod.RIGHT)
	var right_rocket: RumbleProjectile = game.projectiles.get(game.projectile_serial)
	var right_muzzle: Vector3 = game.roof.flight_at + game.roof._attitude() * Roof.MISSILE_MUZZLES[Roof.MissilePod.RIGHT]
	check(right_rocket != null and right_rocket.position.is_equal_approx(right_muzzle), "Right click fires the right pod while the left pod reloads")
	for tick in 90:
		await physics_frame
		if opponent.health < 100:
			break
	check(opponent.health < 100, "Follow-up rocket reaches a defender on the exposed upper floor")
	opponent.reset_at(next.position)
	game.roof.missile_ready = Vector2.ZERO
	var panel: StaticBody3D
	for wall: StaticBody3D in game.arena.exterior_panels:
		if wall.position.x == -25.0 and wall.position.y > 0.0 and absf(wall.position.z - Roof.PAD.z) < 2.3:
			panel = wall
			break
	var impact := panel.position + Vector3.UP * 1.2
	opponent.set_pose(impact + Vector3(1.1, -1.1, 0), 0, 0)
	game.perform_action(1, "roof_fire", {"yaw": 0.0, "pitch": 0.0})
	var rocket: RumbleProjectile = game.projectiles.get(game.projectile_serial)
	check(rocket != null and rocket.is_office_rocket() and is_equal_approx(rocket.velocity.length(),48), "Gunship launches the same powered RPG body")
	var first_ready := game.roof.missile_ready
	var fired_serial := game.projectile_serial
	game.perform_action(1, "roof_fire")
	check(game.projectile_serial == fired_serial and game.roof.missile_ready == first_ready, "Reload prevents firing the same pod again immediately")
	game._shot_contact(rocket, panel, impact, Vector3.LEFT)
	check(not panel.visible and panel.collision_layer == 0, "Missile removes both the wall mesh and its collider")
	check(opponent.health == 0, "The exposed player takes RPG splash through the breach")
	check(game.roof.missile_ready.x > game._now() and game.roof.missile_ready.y == 0.0, "Firing reloads only the pod that fired")
	var captured_at := game._now()
	var pod_state := game.roof.capture(captured_at)
	var pod_reload: Vector2 = pod_state.ready
	game.roof.apply(pod_state, captured_at)
	check(pod_reload.x > 0.0 and pod_reload.y == 0.0 and is_equal_approx(game.roof.missile_ready.x, captured_at + pod_reload.x),
		"Snapshots preserve each pod's remaining reload independently")

	var opened_floors := await _test_floor_breaches()
	var heli: StaticBody3D = game.roof.get_node("Helicopter")
	game.projectile_serial += 1
	var incoming := game._spawn_shot(game.projectile_serial, 2, "rpg", "memo", 0.0,
		Transform3D(Basis.IDENTITY, heli.position + Vector3.LEFT * 3.2 + Vector3.UP), Vector3.RIGHT * 48.0)
	game._shot_contact(incoming, heli, heli.position + Vector3.LEFT * 2.2 + Vector3.UP, Vector3.LEFT)
	check(game.roof.health == Roof.HELICOPTER_HEALTH and player.health == 63.0, "A missile impact does not damage the helicopter or its pilot")
	game.projectile_serial += 1
	game._spawn_shot(game.projectile_serial, 2, "fence_board", "board", 0.0,
		Transform3D(Basis.IDENTITY, heli.position + Vector3(-3.2, 1, 0)), Vector3(27, 0, 0))
	for tick in 32:
		await physics_frame
		if game.roof.health < Roof.HELICOPTER_HEALTH:
			break
	check(game.roof.health > 0.0 and game.roof.health < Roof.HELICOPTER_HEALTH, "Thrown outdoor scenery damages the helicopter")
	game._update_local_ui(0.0)
	check(game.ui._health.text == str(int(game.roof.health)) and player.health == 63.0,
		"The HUD follows airframe damage without changing the pilot's HP")
	var chair: RumblePickup = game.roof.items["cuck_chair"]
	var chair_component := chair.remaining_parts[0]
	game._remove_drop(chair.pickup_id)
	game.projectile_serial += 1
	var shot := game._spawn_shot(game.projectile_serial, 2, "cuck_chair", chair_component, 0.0,
		Transform3D(Basis.IDENTITY, heli.position + Vector3(-3.2, 1, 0)), Vector3(29, 0, 0))
	check(is_equal_approx(shot.damage, 99.0), "The Cuck Chair deals 99 damage to players")
	for tick in 32:
		await physics_frame
		if game.roof.health <= 0.0:
			break
	check(game.roof.health == 0.0 and not heli.visible and game.roof.pilot == 0, "A physical chair hit destroys the helicopter and ejects the pilot")
	check(player.health == 63.0, "Ejection preserves the pilot's original health")
	check(not shot.armed, "A lethal chair hit spends the throw")
	var wreckage: Dictionary = {}
	for prop: RumblePickup in game.pickups.values():
		if prop.kind == "helicopter_wreck":
			wreckage[prop.remaining_parts[0]] = prop
	check(wreckage.size() == 3, "Destroying an airborne helicopter scatters three unique throwable pieces")
	for prop: RumblePickup in wreckage.values():
		check(prop.available and prop.dynamic_drop and prop.ammo == 1, "Wreck is a one-throw physical pickup")
	game.roof.step(5.0)
	check(game.roof.health == 0.0 and not heli.visible and heli.collision_layer == 0, "Destroyed helicopter stays down for the whole round")
	var state: Dictionary = bytes_to_var(var_to_bytes(game._snapshot()))
	check(state.roof.hp == 0.0 and state.roof.opened and state.roof.breached.has(panel.get_meta("exterior_panel")),
		"Join baseline includes rotorcraft destruction, open access and the exact breach")

	game._begin_round()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	for floor_panel: StaticBody3D in opened_floors:
		check(floor_panel.visible and floor_panel.collision_layer == 1, "Round reset restores the floor panel and collider")
		if DisplayServer.get_name() != "headless":
			for art: Array in game.arena._panel_art[int(floor_panel.get_meta("exterior_panel"))]:
				var batch: MultiMesh = game.arena._panel_batches[art[0]]
				check(batch.get_instance_transform(art[1]).is_equal_approx(art[2]), "Round reset restores the floor and its coverings in the render batch")
	check(game.roof.door_index == -1 and game.roof.items.is_empty() and not game.roof.unlocked and heli.visible and panel.visible and tile.visible and tile.collision_layer == 1,
		"Next round resets roof objectives, helicopter, and exterior")
	game.roof.reveal()
	game.phase = "running"
	game.roof.unlocked = true
	player.reset_at(Roof.PAD)
	player.health = 47.0
	game.roof._board(player)
	game.perform_action(1, "roof_interact")
	check(not player.piloting and player.health == 47.0, "Exiting a grounded helicopter preserves player health")
	game._update_local_ui(0.0)
	check(game.ui._health_bar.max_value == 100.0 and game.ui._health.text == "47", "Exiting switches the HUD back to player HP")
	game.roof._board(player)
	game.roof.lift = 1
	game.roof.flight_at = Roof.PAD + Vector3.UP
	game.roof.airspeed = Vector3.DOWN * 1.5
	for tick in 90:
		game.roof.step(1.0/60, {"slide": true})
		if game.roof.grounded and tick > 0:
			break
	check(game.roof.grounded and player.health > 0 and game.roof.health > 0, "Gentle touchdown preserves pilot and airframe")
	game.roof.flight_at = Roof.PAD + Vector3.UP
	game.roof.airspeed = Vector3.DOWN * 14
	game.roof.grounded = false
	for tick in 16:
		game.roof.step(1.0/60)
	check(game.roof.grounded and player.health == 47.0 and game.roof.health == Roof.HELICOPTER_HEALTH and game.roof.pilot == 1,
		"A hard landing stops descent without hurting the airframe or pilot")
	game.roof.flight_at = Vector3(-31, 0, 2)
	game.roof.airspeed = Vector3.RIGHT * 16.0
	game.roof.grounded = false
	for tick in 60:
		game.roof.step(1.0/60, {"move": Vector2.RIGHT})
	check(game.roof.flight_at.x < -26.0 and absf(game.roof.airspeed.x) < 0.05 and player.health == 47.0 and game.roof.health == Roof.HELICOPTER_HEALTH,
		"Flying into the building stops the helicopter without hurting it or the pilot")
	game.roof.flight_at = Roof.PAD
	game.roof.airspeed = Vector3.ZERO
	game.roof.lift = 0.0
	game.roof.grounded = true
	game.roof.tilt = Vector2.ZERO
	game.roof.collective = 0.0
	for tick in 150:
		game.roof.step(1.0/60, {"jump": true, "move": Vector2.RIGHT})
	check(game.roof.flight_at.y > Roof.PAD.y + 1.0 and game.roof.flight_at.x > Roof.PAD.x + 2.0 and player.health == 47.0 and game.roof.health == Roof.HELICOPTER_HEALTH,
		"Holding climb and strafe from the pad takes off safely")
	check(game.arena.roof_door_sites[game.roof.door_index].surface != first_surface and game.roof.key_home != first_key_home,
		"Consecutive rounds change both the door's surface type and the key's location")
	_finish()


func _test_floor_breaches() -> Array[StaticBody3D]:
	var opened: Array[StaticBody3D] = []
	var space := game.get_world_3d().direct_space_state
	var original_flight := game.roof.flight_at
	for direction: Vector3 in [Vector3.DOWN, Vector3.UP]:
		var x := 1.0 if direction.y < 0.0 else -2.5
		var center := Vector3(x, RumbleArena.SECOND_FLOOR_Y - 0.12, -5.0)
		var probe := PhysicsRayQueryParameters3D.create(center - direction, center + direction, 1)
		var slab: StaticBody3D = space.intersect_ray(probe).get("collider")
		check(slab in game.arena.floor_panels, "The floor above and ceiling below are both missile targets")
		if slab not in game.arena.floor_panels:
			continue
		if direction.y < 0.0:
			game.roof.flight_at = Vector3(x, 11.5, 1.0)
			game.roof.airspeed = Vector3.ZERO
			game.roof.tilt = Vector2.ZERO
			game.roof.collective = 0.0
			game.roof.missile_ready = Vector2.ZERO
			var roof_panel := game.arena.roof_panels[25]
			game.perform_action(1, "roof_fire", {"yaw": 0.0, "pitch": -1.45, "pod": Roof.MissilePod.LEFT})
			await _wait_for_breach(roof_panel)
			check(not roof_panel.visible, "The gunship opens the roof above the target floor")
			game.perform_action(1, "roof_fire", {"yaw": 0.0, "pitch": -1.45, "pod": Roof.MissilePod.RIGHT})
		else:
			game.projectile_serial += 1
			game._spawn_shot(game.projectile_serial, 1, "rpg", "memo", 0.0,
				Transform3D(Basis.looking_at(direction, Vector3.RIGHT), probe.from), direction * 48.0)
		await _wait_for_breach(slab)
		check(not slab.visible and slab.collision_layer == 0 and space.intersect_ray(probe).is_empty(),
			"A missile opens an unobstructed passage through the slab from either side")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var slots: Array = game.arena._panel_art[int(slab.get_meta("exterior_panel"))]
			check(slots.size() > 1, "The selected floor slab owns its floor covering")
			for art: Array in slots:
				var batch: MultiMesh = game.arena._panel_batches[art[0]]
				check(batch.get_instance_transform(art[1]).basis == Basis.from_scale(Vector3.ZERO), "The slab and its covering disappear together")
		opened.append(slab)
		var side := Vector3(5.0 if x > 0.0 else -5.0, 0.0, 0.0)
		var neighbor := PhysicsRayQueryParameters3D.create(probe.from + side, probe.to + side, 1)
		check(space.intersect_ray(neighbor).get("collider") in game.arena.floor_panels, "Neighboring panels stay intact")
		check(game.roof.capture(game._now()).breached.has(slab.get_meta("exterior_panel")), "Floor holes are shared with joining players")
		opponent.reset_at(Vector3(x, 0.1 if direction.y > 0.0 else RumbleArena.SECOND_FLOOR_Y + 0.15, center.z))
		if direction.y > 0.0:
			check(not opponent.test_motion(Vector3.UP * 4.1), "A player-sized body fits upward through the hole")
		else:
			opponent.simulation_enabled = true
			for tick in 60:
				await physics_frame
				if opponent.position.y < RumbleArena.SECOND_FLOOR_Y - 0.5:
					break
			check(opponent.position.y < RumbleArena.SECOND_FLOOR_Y - 0.5,
				"A player drops to the story below through the hole (feet: %s)" % opponent.position)
			opponent.simulation_enabled = false
	game.roof.flight_at = original_flight
	game.roof.step(0.0)
	return opened


func _wait_for_breach(panel: StaticBody3D) -> void:
	for tick in 30:
		await physics_frame
		if not panel.visible:
			return


func _fire_pod(button: MouseButton, pod: Roof.MissilePod) -> void:
	if DisplayServer.get_name() == "headless":
		game._send_action("roof_fire", {"pod": pod})
		return
	game.menu.is_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.pressed = true
	game._unhandled_input(click)


func _finish() -> void:
	game.leave_session()
	print("ROOF ACCESS: %d failures" % failures)
	quit(0 if failures == 0 else 1)
