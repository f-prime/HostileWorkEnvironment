extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var game = load("res://remake/Rumble.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	preload("res://tests/match_fixture.gd").stage(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.phase = "running"
	var actor: RumbleActor = game.actors[1]
	game._release_hold(1, false)
	var shelf: RumblePickup
	for prop: RumblePickup in game.pickups.values():
		if prop.kind == "bookcase":
			shelf = prop
			break
	shelf.reset_home(Transform3D(Basis.IDENTITY, Vector3(0, 50, -2)), WeaponCatalog.component_ids("bookcase"))
	shelf.freeze = true
	actor.reset_at(Vector3(0, 50, 0))
	await physics_frame
	var book := "book_3_1"
	var point := shelf.to_global(WeaponCatalog.component("bookcase",book).bounds.get_center())
	var direction := actor.camera.global_position.direction_to(point)
	actor.aim_yaw = atan2(-direction.x,-direction.z)
	actor.aim_pitch = asin(direction.y)
	var hit: Dictionary = game._aim_query(actor, 3.4)
	if hit.get("collider") != shelf or game._shelved_book(shelf, hit) != book:
		push_error("Crosshair missed book: %s" % hit)
		quit(1)
		return
	game.perform_action(1, "pickup", {"id":shelf.pickup_id,"book":book})
	if actor.remaining_parts != PackedStringArray([book]) or book in shelf.remaining_parts:
		push_error("Selected book did not transfer to the player's hand")
		quit(1)
		return
	game._drive_holds()
	game.perform_action(1, "quick_throw", {})
	if not actor.weapon_kind.is_empty() or game.projectiles.is_empty():
		push_error("Loose book did not launch")
		quit(1)
		return
	game.perform_action(1, "pickup", {"id":shelf.pickup_id})
	game._drive_holds()
	var low_ceiling := StaticBody3D.new()
	var ceiling_shape := CollisionShape3D.new()
	var ceiling_box := BoxShape3D.new()
	ceiling_box.size = Vector3(8.0, 0.6, 8.0)
	ceiling_shape.shape = ceiling_box
	low_ceiling.add_child(ceiling_shape)
	game.add_child(low_ceiling)
	low_ceiling.position = Vector3(0.0, 51.95, 0.0)
	await physics_frame
	game.attack_ready.erase(1)
	game.perform_action(1, "quick_throw", {})
	if not shelf.freeze or shelf.holder_id != 1 or shelf.wind_owner != 0:
		push_error("Bookcase released at full size in a space too small for it")
		quit(1)
		return
	low_ceiling.free()
	await physics_frame
	game.attack_ready.erase(1)
	game.perform_action(1, "quick_throw", {})
	if shelf.holder_id != 0 or shelf.wind_owner != 1 or shelf.remaining_parts.size() != 32 or book in shelf.remaining_parts:
		push_error("Loaded bookcase did not launch intact")
		quit(1)
		return
	if not await check_office_doors(game, actor):
		quit(1)
		return
	print("OFFICE FIXTURES: PASS")
	quit()


func check_office_doors(game: Node3D, actor: RumbleActor) -> bool:
	var doors: Array[RumblePickup] = []
	var floors := [0, 0]
	for prop: RumblePickup in game.pickups.values():
		if prop.kind == WeaponCatalog.OFFICE_DOOR:
			doors.append(prop)
			floors[1 if prop.home_position.y > 3.0 else 0] += 1
	if floors != [8, 8]:
		push_error("Expected eight doors per floor, got %s" % str(floors))
		return false
	while not game.arena.navigation_ready:
		await physics_frame
	var plates: Dictionary = {}
	for child in game.arena.get_children():
		if child is Label3D and child.name.begins_with("OfficeNameplate"):
			plates[child.text] = child
	if plates.size() != 8:
		push_error("Expected eight fixed office nameplates")
		return false
	for i in RumbleArena.OFFICE_OCCUPANTS.size():
		var nameplate := "%s\n%s" % RumbleArena.OFFICE_OCCUPANTS[i]
		var plate: Label3D = plates.get(nameplate)
		var door := doors[i + (4 if i >= 4 else 0)]
		if not plate or not plate.position.is_equal_approx(door.home_position + Vector3(2.03, 1.5, 0.142)):
			push_error("Nameplate is not mounted alongside its office door: %s" % nameplate)
			return false
	await physics_frame
	for door in doors:
		var center := door.interaction_point()
		var normal := door.global_basis.z
		var query := PhysicsRayQueryParameters3D.create(center + normal * 0.65, center - normal * 0.65, 1 | 4)
		var hit := game.get_world_3d().direct_space_state.intersect_ray(query)
		if not door.planted or not door.freeze or hit.get("collider") != door:
			push_error("Door does not start closed and solid: %s" % door.home_position)
			return false
	var first := doors[0]
	actor.reset_at(first.home_position + Vector3.BACK * 1.55)
	await physics_frame
	if game.ui:
		game._update_local_ui(0.0)
		if not game.ui._room.text.is_empty():
			push_error("Hostile HQ still displays the room name in the HUD")
			return false
	game.perform_action(1, "pickup", {"id": first.pickup_id})
	if first.holder_id != 1:
		push_error("Closed office door could not be grabbed")
		return false
	actor.aim_yaw = PI
	actor.aim_pitch = 0
	game._drive_holds()
	game.attack_ready.erase(1)
	game.perform_action(1, "quick_throw", {})
	var shot: RumbleProjectile = game.projectiles.get(game.projectile_serial)
	if first.available or actor.weapon_kind != "" or not shot or shot.kind != WeaponCatalog.OFFICE_DOOR or not shot.armed:
		push_error("Office door did not launch as one projectile: held=%s position=%s door=%s carry blocked=%s" \
			% [actor.weapon_kind, actor.position, first.position, first.carry_blocked])
		return false
	shot.armed = false
	if game._recoverable(shot):
		push_error("Spent office door can be picked up again")
		return false
	game._remove_shot(shot)
	var upper := doors[8]
	var bot: RumbleActor = game._spawn_actor(-30, "Door Test", true)
	for employee: RumbleActor in game.actors.values():
		if employee != actor and employee != bot:
			employee.reset_at(Vector3(0, 50, 0))
	bot.reset_at(upper.home_position + Vector3.BACK * 1.4)
	bot.aim_yaw = PI
	actor.reset_at(upper.home_position + Vector3.FORWARD * 2.0)
	actor.protected_until = 0
	game._drive_holds()
	await physics_frame
	var brain: RumbleBot = game.brains[bot.actor_id]
	for _step in 48:
		brain.think(0.1, bot, game)
		game._drive_holds()
		await physics_frame
		if not upper.available:
			break
	if upper.available:
		push_error("Bot did not throw the door: weapon=%s target=%s route=%s direction=%s reach=%s drop=%s" \
			% [bot.weapon_kind, brain._enemy_id, brain._route, brain._door_throw_direction, game._can_reach_pickup(bot, upper), game._can_drop_held(bot)])
		return false
	# Check both live return paths, including an already queued return.
	var broken := doors[1]
	game._break_piece(broken, broken.remaining_parts[0])
	game.pickup_returns[first.pickup_id] = 0.0
	game.next_event = 0.0
	game._process(0.0)
	if first.available or upper.available or broken.available or game.pickup_returns.has(first.pickup_id) \
			or game.pickup_returns.has(broken.pickup_id):
		push_error("An office door returned during the live round")
		return false
	game._begin_round()
	for door in doors:
		if not door.available or not door.planted or not door.position.is_equal_approx(door.home_position):
			push_error("New round did not reinstall all office doors")
			return false
	for plate in plates.values():
		if not is_instance_valid(plate) or plate.get_parent() != game.arena:
			push_error("An office nameplate moved with its door")
			return false
	return true
