extends SceneTree
## Isolated physical acceptance test, independent of main/network gameplay.
const Actor = preload("res://remake/rumble_actor.gd")
var actor: Actor
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
	if not condition:
		failures += 1


func box(pos: Vector3, size: Vector3, tilt: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	body.position = pos
	body.rotation.z = tilt
	return body


func frames(count: int, input: Dictionary = {}) -> void:
	for i: int in count:
		actor.simulate(1.0 / 60.0, input)
		await physics_frame


func run() -> void:
	var forward := Vector3.FORWARD * Actor.RUN_SPEED
	var strafe := Actor.ActiveRagdoll.accelerate(forward, Vector3.RIGHT * Actor.RUN_SPEED, Actor.ActiveRagdoll.AIR_ACCEL, 1.0 / 60)
	check(strafe.x > 0.0 and strafe.z == forward.z, "air strafe preserves forward momentum")
	check(Actor.ActiveRagdoll.accelerate(strafe, Vector3.ZERO, Actor.ActiveRagdoll.AIR_ACCEL, 1.0 / 60) == strafe, "releasing movement in flight adds no braking")
	box(Vector3(0, -0.25, 0), Vector3(160, 0.5, 160))
	box(Vector3(4, 0.225, 15), Vector3(4, 0.45, 4))
	box(Vector3(5, 0.8, 25), Vector3(6, 0.25, 4), 0.3)
	actor = Actor.new()
	root.add_child(actor)
	actor.reset_at(Vector3.ZERO)
	await frames(600)
	var state := actor.capture_physics()
	print("Idle feet: ", actor.global_position, " up: ", state[0][0].basis.y)
	check(actor.global_position.distance_to(Vector3.ZERO) < 0.35 and state[0][0].basis.y.y > 0.9, "10s upright idle")
	check(state.size() == 11 and actor.collision_rids().size() == 11, "11 collidable rigid limbs")
	var standing_eye := actor.grapple_eye().y
	await frames(60, {"slide": true})
	check(actor._rig.low and actor.grapple_eye().y < standing_eye - 0.2, "holding Ctrl physically lowers the head")
	var largest_error := 0.0
	for i in 100:
		largest_error = maxf(largest_error, actor.shot_direction().angle_to(actor.get_aim_direction()))
	check(largest_error <= deg_to_rad(0.201), "crouched shots stay in the precision cone")
	var ceiling := box(Vector3(0, 1.47, 0), Vector3(2, 0.1, 2))
	await frames(3, {"slide": true})
	await frames(3)
	check(actor._rig.low, "releasing crouch under a low ceiling waits for clearance")
	ceiling.queue_free()
	await frames(40, {"sprint": true, "move": Vector2.UP})
	check(not actor._rig.low, "releasing Ctrl stands up")
	var slide_at := actor.position
	var sliding := {"sprint": true, "move": Vector2.UP, "slide": true}
	await frames(8, sliding)
	check(actor._rig.knee_slide and actor._wish_velocity(sliding).is_equal_approx(Vector3.FORWARD * Actor.RUN_SPEED * 1.05), "sprint into Ctrl targets 105% sprint speed")
	sliding.yaw = PI / 2.0
	sliding.move = Vector2.ZERO
	await frames(1, sliding)
	check(actor.shot_direction().angle_to(actor.get_aim_direction()) <= deg_to_rad(0.801), "can aim a shot while sliding")
	await frames(60, sliding)
	check(not actor._rig.low and absf(actor.position.z - slide_at.z + Actor.SLIDE_DISTANCE) < 0.8, "slide keeps its heading and ends standing after four meters with Ctrl held")
	actor.set_pose(Vector3.ZERO, 0.0, 0.0)
	await frames(60)
	var idle_view_position: Vector3 = actor._view.position
	var idle_view_rotation: Vector3 = actor._view.rotation
	await frames(3, {"move": Vector2.RIGHT})
	check(actor._view.position.is_equal_approx(idle_view_position) and actor._view.rotation.is_equal_approx(idle_view_rotation), "first-person view stays steady while walking")
	check(actor.velocity.x > 2.0 and actor.velocity.x < 3.5, "walk eases up to speed over several ticks")
	check(actor._rig.gait_speed < actor.velocity.x * 0.25, "gait eases into a sudden speed change")
	await frames(27, {"move": Vector2.RIGHT})
	var release_x := actor.position.x
	await frames(8)
	check(absf(actor.velocity.x) < 0.3 and actor.position.x - release_x < 0.30, "walking stops smoothly within eight ticks on release")
	await frames(30, {"move": Vector2.LEFT})
	await frames(5, {"move": Vector2.RIGHT})
	check(actor.velocity.x > 2.0, "counter-strafe reverses walking direction within five ticks")
	await frames(150, {"move": Vector2(1, 0), "sprint": true})
	check(actor.global_position.x > 10.0, "move beyond 10m")
	check(Vector2(actor.velocity.x, actor.velocity.z).length() <= Actor.RUN_SPEED + 0.5, "sprint settles near the shared speed limit")
	release_x = actor.position.x
	await frames(8)
	check(absf(actor.velocity.x) < 0.3 and actor.position.x - release_x < 0.40, "sprint stops smoothly within eight ticks on release")
	var before := actor.global_position.y
	await frames(1, {"jump": true})
	check(actor.velocity.y > 6.0, "jump gets its upward kick on the first physics tick")
	var apex := 0.0
	var apex_tick := 0
	var land_tick := 0
	for tick in range(1, 61):
		await frames(1)
		var height := actor.position.y - before
		if height > apex:
			apex = height
			apex_tick = tick
		if apex > 0.7 and height < 0.12:
			land_tick = tick
			break
	print("Jump: %.2fm apex at %.2fs; landing at %.2fs" % [apex, apex_tick / 60.0, land_tick / 60.0])
	check(apex > 0.7 and apex < 1.25 and apex_tick <= 22, "jump clears low obstacles and peaks quickly")
	check(land_tick > apex_tick and land_tick <= 40, "jump returns to floor within two thirds of a second")
	await frames(20)
	await frames(1, {"jump": true})
	for tick in 40:
		await frames(1)
		if actor.velocity.y < 0.0 and actor.position.y - before < 0.55:
			break
	check(not actor.is_on_floor(), "second jump is tapped while still airborne")
	await frames(1, {"jump": true})
	var buffered_takeoff := false
	for tick in 8:
		await frames(1)
		if actor.velocity.y > 6.0:
			buffered_takeoff = true
			break
	check(buffered_takeoff, "a tap just before landing triggers the next jump")
	await frames(150)
	await frames(1, {"jump": false, "jump_tick": 200})
	check(actor.velocity.y > 6.0, "next movement packet recovers a lost jump press")
	await frames(55, {"jump": false, "jump_tick": 200})
	check(actor.is_on_floor(), "retransmitted jump tick cannot jump twice")
	actor.reset_at(Vector3(0, 0, 15))
	var step_height := 0.0
	for i: int in 150:
		await frames(1, {"move": Vector2(1, 0)})
		if actor.global_position.x > 2.5 and actor.global_position.x < 5.5:
			step_height = maxf(step_height, actor.global_position.y)
	print("Step feet: ", actor.global_position)
	check(actor.global_position.x > 6.0 and step_height > 0.4, "traverse 0.45m step")
	actor.reset_at(Vector3(0, 0, 25))
	await frames(100, {"move": Vector2(1, 0)})
	print("Ramp feet: ", actor.global_position)
	check(actor.global_position.x > 3.5 and actor.global_position.y > 0.3, "climb 0.3rad slope")
	actor.reset_at(Vector3(0, 0, -15))
	await frames(60)
	actor.apply_impulse(Vector3(180, 40, 0), actor._rig.bodies[2].global_position)
	var lowest_up := 1.0
	for i: int in 20:
		await frames(1)
		lowest_up = minf(lowest_up, actor._rig.bodies[1].global_basis.y.y)
	print("Impact minimum chest up: ", lowest_up)
	check(lowest_up < 0.7, "impact knocks torso off balance")
	check(actor._rig.stagger > 0.0 and actor.velocity.length() > 0.3, "mass-responsive impact and stagger")
	await frames(400)
	check(actor._rig.bodies[0].global_basis.y.y > 0.85 and actor.is_on_floor(), "force-only recovery")
	var ids := actor.collision_rids()
	actor.health = 0.0
	actor.spawn_knockout(Vector3.RIGHT)
	await frames(150)
	state = actor.capture_physics()
	check(actor._rig.bodies[2].global_position.y < 0.8, "KO collapses")
	check(state[3][0].basis.y.distance_to(state[7][0].basis.y) > 0.1, "KO limbs articulate independently")
	check(actor.collision_rids() == ids, "KO retains same collidable bodies")
	actor.reset_at(Vector3(0, 0, -25))
	await frames(180)
	check(actor.collision_rids() == ids and actor._rig.bodies[0].global_basis.y.y > 0.9, "respawn reuses and balances rig")
	var finite := true
	for i: int in 100:
		await frames(1, {"move": Vector2(sin(i), cos(i)), "yaw": i * 0.1})
		for limb: Array in actor.capture_physics():
			finite = finite and limb[0].is_finite() and limb[1].is_finite() and limb[2].is_finite()
	check(finite, "100 adversarial-input frames finite")
	actor.reset_at(Vector3(0, 0, -40))
	box(Vector3(2, 1.5, -40), Vector3(0.5, 3, 4))
	await frames(2)
	var probe_start := actor._rig.bodies[0].global_transform
	check(actor.test_motion(Vector3.RIGHT * 3.0) and not actor.test_motion(Vector3.LEFT), "steering capsule detects wall and excludes own rig")
	check(actor._rig.bodies[0].global_transform == probe_start, "steering query never moves body")
	# Drive diagonally into the panel, slide along it and clear its end.
	await frames(100, {"move": Vector2(1, 0.6), "yaw": 0.0, "sprint": true})
	check(actor.global_position.z > -37.0 and actor.global_position.x > 2.5, "sprint slides past wall end without snagging")
	actor.reset_at(Vector3(0, 0, -61))
	box(Vector3(2, 1.5, -60), Vector3(0.2, 3, 8))
	box(Vector3(0, 1.5, -57), Vector3(4, 3, 0.2))
	await frames(60, {"move": Vector2.ONE, "sprint": true})
	check(actor.position.x <= 1.6 and actor.position.z <= -57.4, "sprinting into a thin corner cannot carry the core through either wall")
	check(actor.position.z >= -58.0, "glancing contact preserves movement along the first wall")
	await frames(25, {"move": Vector2.LEFT})
	check(actor.position.x < 0.2, "reversing immediately escapes a tight corner")
	var overlap := Vector3(1.67, 0.8, -60)
	var escape := actor._rig.slide_motion(overlap, Vector3.LEFT * 0.15, actor.collision_rids())
	check(escape.x < -0.14, "an overlapping collider still permits motion away from its surface")
	var deeper := actor._rig.slide_motion(overlap, Vector3.RIGHT * 0.15, actor.collision_rids())
	check(deeper.x < 0.005, "an overlap cannot be used to push farther into the wall")
	for yaw: float in [0.0, PI * 0.5, PI, -PI * 0.5]:
		var left_step := actor._rig.slide_motion(Vector3(1.0, 0.8, -61), Vector3(1.0, 0.0, 0.5), actor.collision_rids(), yaw)
		var right_step := actor._rig.slide_motion(Vector3(3.0, 0.8, -61), Vector3(-1.0, 0.0, 0.5), actor.collision_rids(), yaw)
		check(left_step.x < 0.6 and right_step.x > -0.6 and left_step.z > 0.45 and right_step.z > 0.45,
			"glancing contact preserves slide from either side at yaw %.2f" % yaw)
	actor.reset_at(Vector3(0, 0, -55))
	await frames(45, {"move": Vector2.UP, "sprint": true})
	check(actor.position.z > -56.3 and absf(actor.velocity.z) < 0.25, "hands stop a forward sprint before the core reaches the wall")
	await frames(20, {"move": Vector2.RIGHT})
	check(actor.position.x > 0.9, "hands against the wall still let the player slide sideways")
	actor.reset_at(Vector3(0, 0, -70))
	var debris: Array[RumbleProjectile] = []
	for i in 8:
		var piece := RumbleProjectile.new()
		piece.kind = "desk"
		piece.component_id = "drawer_0"
		piece.simulation_enabled = false
		piece.armed = false
		piece.position = Vector3(0.6 + i * 0.6, 0.18, -70)
		root.add_child(piece)
		debris.append(piece)
	await frames(52, {"move": Vector2.RIGHT, "sprint": true})
	print("Debris crossing: ", actor.position, " velocity: ", actor.velocity)
	check(actor.position.x > 5.5 and actor.velocity.x > 7.0 and absf(actor.position.y) < 0.12, "sprint crosses spent debris without snagging or stepping onto it")
	for piece in debris:
		piece.queue_free()
	await frames(50)
	actor.set_weapon("keyboard")
	var inventory := actor.remaining_parts.duplicate()
	actor.set_meta("physical_hold", true)
	actor._update_visibility()
	check(not actor._world_carry.visible and not actor._view_carry.visible and actor.remaining_parts == inventory and actor.ammo > 0, "physical hold hides duplicate models but retains inventory")
	var replica := Actor.new()
	replica.simulation_enabled = false
	root.add_child(replica)
	replica.apply_physics(actor.capture_physics(), true)
	check(replica._rig.bodies[0].freeze and replica.global_position.distance_to(actor.global_position) < 0.1, "frozen client snapshot proxy")
	var frozen := replica.capture_physics()
	replica.simulate(1.0 / 60.0, {"move": Vector2.ONE, "jump": true})
	await frames(20)
	check(replica.capture_physics()[0][0].is_equal_approx(frozen[0][0]), "client input cannot simulate gameplay")
	var platform := RumblePickup.new()
	platform.kind = "keyboard"
	platform.simulation_enabled = false
	platform.position = Vector3(0, 4, -55)
	root.add_child(platform)
	replica.set_pose(platform.position + Vector3.UP * 0.1, 0, 0)
	replica._rig.held_pickup = platform
	await frames(2)
	check(not replica.is_on_floor(), "own held item cannot provide midair support")
	replica._rig.held_pickup = null
	await frames(2)
	check(replica.is_on_floor(), "released item is valid support again")
	replica.is_local = true
	replica.actor_id = 42
	replica.camera.make_current()
	replica.set_pose(Vector3(0, 5, -25), 0.0, 0.0)
	var chair := RumblePickup.new()
	chair.kind = "chair"
	chair.simulation_enabled = false
	root.add_child(chair)
	chair.begin_hold(replica.actor_id, replica.collision_rids())
	replica._rig.held_pickup = chair
	for charge in [false, true, false]:
		replica.aim_yaw = -0.65 if charge else 0.65
		replica.set_meta("charging", charge)
		replica._process(0.2)
		var right: Dictionary = replica._view_arms[1]
		var nominal: Vector3 = right.target.to_global(right.palm)
		var grip := chair.visible_grip(nominal, replica.camera.global_position)
		var gap: float = right.hand.global_position.distance_to(grip)
		for arm in replica._view_arms:
			var seam: Vector3 = arm.cuff.to_global(Vector3.BACK * 0.5)
			check(seam.distance_to(arm.lower.to_global(Vector3.UP * 0.5)) < 0.002
				and arm.hand.global_basis.x.is_equal_approx(arm.lower.global_basis.x),
				"wrist and sleeve stay aligned while turning with a chair")
		check(replica._view.visible and gap < 0.02,
			"right hand follows the held chair (charge=%s, gap=%.3f m, visible=%s)" % [charge, gap, replica._view.visible])
	var remote := Actor.new()
	root.add_child(remote)
	var remote_camera_position := Vector3(30, 20, 10)
	var remote_camera_rotation := Vector3(0.3, 0.2, 0.1)
	remote._camera_position = remote_camera_position
	remote.camera.global_position = remote_camera_position
	remote.camera.rotation = remote_camera_rotation
	remote._view.position = Vector3.ONE
	remote._process(1.0 / 60.0)
	check(remote._camera_position == remote_camera_position
		and remote.camera.global_position.is_equal_approx(remote_camera_position)
		and remote.camera.rotation.is_equal_approx(remote_camera_rotation)
		and remote._view.position == Vector3.ONE, "remote actor skips unused first-person camera updates")
	chair.queue_free()
	platform.queue_free()
	replica.queue_free()
	remote.queue_free()
	actor.queue_free()
	await process_frame
	print("ACTIVE_RAGDOLL failures=", failures)
	quit(1 if failures else 0)
