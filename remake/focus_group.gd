extends Node3D

const Art = preload("res://remake/focus_art.gd")
enum { TANK = 0, STROBE = 2, HELL, BOXING }
const SCENES := [TANK, STROBE, HELL, BOXING]
const TITLES := {TANK:"PIRANHA", STROBE:"MIRROR BALL", HELL:"GRIM REAPER", BOXING:"BOXER"}
const PROPS := {TANK:["dive_mask","swim_fin"], STROBE:["record","tambourine"], HELL:["skull","bone"], BOXING:["boxing_glove","boxing_shoe"]}
const MAX_HP := 300.0
const BALL_RADIUS := 2.1
var hp := MAX_HP
var boss_body: StaticBody3D
const PERIOD := 30.0
const WHITE := -2
const WHITE_SECONDS := 10.0
const DEPTH := 1.64
var mode := -1
var previous_scene := -1
var loaded_scene := -99
var scenery: Node3D
var patrol_tile := -1
var extra_supplies: Array[int] = []
var pending_desks: Array[int] = []
var desk_retry := 0.0
var elapsed := 0.0
var deck: Array = []
var subject := Vector3.ZERO
var heading := 0.0
var gentle := false
var screens := ShaderMaterial.new()
var signs: Array[Label3D] = []
var numbers: Array[Label3D] = []
var tiles: Array[StaticBody3D] = []
var lids: Array[MeshInstance3D] = []
var subjects := {}
var water: MeshInstance3D
var ring: Node3D
var boxer_shapes: Array[ConvexPolygonShape3D] = []
var canvas := Art.material(Color("6d93ba"))
var last_surface := -99


func slab(at: Vector3, size: Vector3, movable := false) -> StaticBody3D:
	var body := AnimatableBody3D.new() if movable else StaticBody3D.new()
	if body is AnimatableBody3D:
		body.sync_to_physics = false
	body.position = at
	add_child(body)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	return body


func build(arena) -> void:
	screens.shader = preload("res://remake/focus_screens.gdshader")
	for side in 4:
		var yaw := side * PI * 0.5
		var wall := slab(Vector3(0, 4.5, -16.12).rotated(Vector3.UP,yaw),Vector3(32.4,13,0.24))
		wall.rotation.y = yaw
		wall.set_meta("focus_wall",true)
		Art.box(wall,Vector3.ZERO,Vector3(32.4,13,0.24),screens)
		var sign_node := Label3D.new()
		sign_node.position = Vector3(0,2,0.18)
		sign_node.pixel_size = 0.018
		sign_node.font_size = 100
		sign_node.outline_size = 18
		wall.add_child(sign_node)
		signs.append(sign_node)
		var number := sign_node.duplicate() as Label3D
		number.position.y = 0
		number.font_size = 320
		wall.add_child(number)
		numbers.append(number)
	var ceiling := slab(Vector3.UP*11,Vector3(32.4,0.2,32.4))
	Art.box(ceiling,Vector3.ZERO,Vector3(32.4,0.2,32.4),screens)
	slab(Vector3.DOWN*(DEPTH+0.51),Vector3(32,1,32))
	for i in 64:
		var at := center(i)
		var body := slab(at-Vector3.UP*0.2,Vector3(4,0.4,4),true)
		tiles.append(body)
		lids.append(Art.box(body,Vector3.ZERO,Vector3(4,0.4,4),screens))
	for seat in 12:
		var yaw := seat * TAU / 12
		arena._desk(Vector3(0,0.02,9.7).rotated(Vector3.UP,yaw),yaw,true)
		arena.spawn_points.append(Vector3(0,0.05,13).rotated(Vector3.UP,yaw))
		extra_supplies.append(arena._pickup(["bin","cabinet","plant","extinguisher"][seat%4],Vector3(0,0.02,14.6).rotated(Vector3.UP,yaw+0.18)))
	refresh()


func load_scene_props() -> void:
	if scenery:
		scenery.free()
		scenery = null
	subjects.clear()
	boss_body = null
	boxer_shapes.clear()
	water = null
	ring = null
	loaded_scene = mode
	if mode < 0:
		return
	scenery = Node3D.new()
	add_child(scenery)
	var model := Art.hazard(mode)
	subjects[mode] = model
	scenery.add_child(model)
	if mode == TANK:
		water = Art.box(scenery,Vector3.DOWN*0.32,Vector3(32,0.05,32),Art.material(Color("2086ae")))
	boss_body = StaticBody3D.new()
	boss_body.collision_layer = RumbleProjectile.BOSS_LAYER
	boss_body.collision_mask = 0
	boss_body.set_meta("focus_boss",true)
	scenery.add_child(boss_body)
	# Bake the actual mesh scales into the convex shapes (Jolt queries use unit bases).
	for part: MeshInstance3D in model.get_children():
		var shape := ConvexPolygonShape3D.new()
		var points := part.mesh.get_faces()
		for i in points.size():
			points[i] *= part.scale
		shape.points = points
		shape.margin = 0.001
		var collision := CollisionShape3D.new()
		collision.position = part.position
		collision.rotation = part.rotation
		collision.shape = shape
		boss_body.add_child(collision)
		if mode == BOXING:
			boxer_shapes.append(shape)
	if mode != BOXING:
		return
	ring = Node3D.new()
	scenery.add_child(ring)
	for x: int in [-1,1]:
		for z: int in [-1,1]:
			Art.box(ring,Vector3(3.86*x,0.86,3.86*z),Vector3(0.24,1.72,0.24),Art.material(Color("22346b")))
	for side in 4:
		var ropes := Node3D.new()
		ring.add_child(ropes)
		ropes.rotation.y = side*PI/2
		for tier in 3:
			Art.box(ropes,Vector3(0,0.56+tier*0.44,3.86),Vector3(7.7,0.06,0.06),Art.material([Color.CRIMSON,Color.WHITE,Color.NAVY_BLUE][tier]))


static func center(i: int) -> Vector3:
	return Vector3((i%8)*4-14,0,floori(i/8.0)*4-14)


static func index_at(p: Vector3) -> int:
	return clampi(floori((p.z+16)/4),0,7)*8 + clampi(floori((p.x+16)/4),0,7)


func tile_height(i: int) -> float:
	if mode == TANK:
		# Lift the submerged players and their loose furniture before the next set.
		var depth := DEPTH * (1.0-smoothstep(PERIOD-1.5,PERIOD,elapsed))
		# Connected channels, with additional islands joining them as they sink.
		if (i%8)%3 == 0 or floori(i/8.0)%3 == 0:
			return -depth * smoothstep(0,1.2,elapsed)
		if i%3 == 1:
			var start := 7.0 + posmod(i*3,18)
			return -depth * smoothstep(start,start+1.6,elapsed)
	if mode == BOXING and i in [27,28,35,36]:
		return 0.76*smoothstep(0,2.8,elapsed)*(1.0-smoothstep(PERIOD-1.5,PERIOD,elapsed))
	return 0.0


func safe_sites() -> Array[Vector3]:
	var sites: Array[Vector3] = []
	for i in 64:
		var at := center(i)
		at.y = tile_height(i)+0.06
		if at.y < 0 or (hp > 0 and subjects.has(mode) and subject.distance_to(at) < 5):
			continue
		sites.append(at)
	return sites


func reset() -> void:
	mode = -1
	previous_scene = -1
	pending_desks.clear()
	elapsed = 0
	deck.clear()
	refresh()


func advance() -> void:
	if mode >= 0:
		previous_scene = mode
	if deck.is_empty():
		deck = SCENES.duplicate()
		deck.shuffle()
		if deck.back() == previous_scene:
			deck[-1] = deck[0]
			deck[0] = previous_scene
	mode = deck.pop_back()
	hp = MAX_HP
	subject = center(27)+Vector3.DOWN*0.55 if mode == TANK else Vector3.ZERO
	patrol_tile = -1
	heading = 0
	elapsed = 0


func step(game, delta: float) -> void:
	var live: bool = game.phase in ["running","overtime"]
	var server := multiplayer.is_server()
	gentle = game.menu != null and (game.menu.reduced_flashes or game.menu.reduced_motion)
	if live:
		var duration := WHITE_SECONDS if mode == WHITE else PERIOD
		elapsed = minf(elapsed+delta,duration)
		if server:
			if mode == -1 or (mode == WHITE and elapsed >= duration):
				advance()
				game._focus_supplies(false)
			elif mode >= 0 and elapsed >= duration:
				previous_scene = mode
				mode = WHITE
				elapsed = 0
				game._focus_supplies(true)
				desk_retry = 0.3
			elif mode == WHITE and not pending_desks.is_empty():
				desk_retry -= delta
				if desk_retry <= 0:
					game._restore_focus_desks()
					desk_retry = 0.3
		if loaded_scene != mode:
			load_scene_props()
		if server and mode >= 0:
			move_hazard(game,delta)
	for actor: RumbleActor in game.actors.values():
		actor.swimming = live and is_swimmer(actor.position)
	refresh()


func move_hazard(game, delta: float) -> void:
	if hp <= 0:
		return
	if mode == TANK:
		swim(game,delta)
		return
	var nearest: RumbleActor
	var best := INF
	for actor: RumbleActor in game.actors.values():
		if actor.health <= 0 or actor.protected_until > game._now():
			continue
		var distance := subject.distance_squared_to(actor.position)
		if distance < best:
			nearest = actor
			best = distance
	if mode == STROBE:
		subject = Vector3(13*sin(elapsed*0.72),0,13*sin(elapsed*1.12))
		game._crush_focus_furniture(subject+Vector3.UP*BALL_RADIUS)
		if hp <= 0:
			return
		for actor: RumbleActor in game.actors.values():
			if not game._can_damage(actor,0) or (actor._rig.gust_time > 0 and actor._rig.gust_owner == 0):
				continue
			if (actor.position+Vector3.UP*0.95).distance_to(subject+Vector3.UP*BALL_RADIUS) <= BALL_RADIUS+0.38:
				var away := actor.position-subject
				away.y = 0
				if away.length_squared() < 0.01:
					away = Vector3(cos(elapsed*0.72),0,cos(elapsed*1.12))
				if actor.riding:
					game.segway.park(game.actors)
				game._end_grapple(actor.actor_id)
				actor._rig.launch_gust(0,(away.normalized()+Vector3.UP*0.15).normalized(),46,1.6)
	elif mode in [HELL,BOXING]:
		var goal := nearest.position if nearest else Vector3(11*sin(elapsed*0.55),0,11*cos(elapsed*0.55))
		goal.y = 0
		var flat := Vector3(subject.x,0,subject.z)
		var direction := flat.direction_to(goal)
		if direction.length_squared() > 0.01:
			heading = atan2(-direction.x,-direction.z)
		if mode != BOXING or elapsed > 2.8:
			flat = flat.move_toward(goal,delta*(5.3 if mode == BOXING else 3.85))
		subject = flat
		subject.y = tile_height(index_at(flat))
		if mode == BOXING:
			boxer_contact(game)
		elif nearest and elapsed > 1.5:
			if flat.distance_to(goal) < 1.15 and absf(nearest.position.y-subject.y) < 2.15:
				game._damage(nearest,0,nearest.health,Vector3.ZERO,TITLES[mode])


func jab() -> float:
	return maxf(0,sin(elapsed*6.0))


func is_swimmer(p: Vector3) -> bool:
	return mode == TANK and p.y < -0.55 and tile_height(index_at(p)) < -0.55


func swim(game, delta: float) -> void:
	var start := index_at(subject)
	if tile_height(start) > -1.0:
		return
	# For every reachable water tile, remember the first cardinal step from here.
	var first := {start:start}
	var queue: Array[int] = [start]
	var cursor := 0
	while cursor < queue.size():
		var tile := queue[cursor]
		cursor += 1
		for offset: int in [-8,8,-1,1]:
			var next := tile+offset
			if next < 0 or next >= 64 or absi(next%8-tile%8) > 1 or first.has(next):
				continue
			if tile_height(next) > -1.0:
				continue
			first[next] = next if tile == start else first[tile]
			queue.append(next)
	var target: RumbleActor
	var best := INF
	for actor: RumbleActor in game.actors.values():
		if not is_swimmer(actor.position) or not first.has(index_at(actor.position)) or not game._can_damage(actor,0):
			continue
		var distance := subject.distance_squared_to(actor.position)
		if distance < best:
			best = distance
			target = actor
	if patrol_tile == start or not first.has(patrol_tile):
		patrol_tile = queue.pick_random()
	var destination := index_at(target.position) if target else patrol_tile
	var waypoint := center(first[destination])
	var here := center(start)
	if start == destination and target:
		# Keep the fish's body off the banks even when a swimmer hugs a corner.
		waypoint += (target.position-here).clamp(Vector3(-0.8,0,-0.8),Vector3(0.8,0,0.8))
	elif start != destination:
		# Line up in the channel before turning; never cut diagonally over a bank.
		if waypoint.x != here.x and absf(subject.z-here.z) > 0.02:
			waypoint = Vector3(subject.x,0,here.z)
		elif waypoint.z != here.z and absf(subject.x-here.x) > 0.02:
			waypoint = Vector3(here.x,0,subject.z)
	waypoint.y = -0.55
	var direction := subject.direction_to(waypoint)
	if direction.length_squared() > 0.01:
		heading = atan2(-direction.x,-direction.z)
	subject = subject.move_toward(waypoint,delta*3.85)
	if target and index_at(subject) == destination:
		var flat := Vector2(subject.x-target.position.x,subject.z-target.position.z)
		if flat.length() < 1.75:
			game._damage(target,0,target.health,Vector3.ZERO,"piranha")


func pose_boxer() -> void:
	var model: Node3D = subjects[BOXING]
	model.position = subject
	model.rotation.y = heading
	model.get_node("Jab").position.z = -0.52-jab()


func boxer_contact(game) -> void:
	pose_boxer()
	var model: Node3D = subjects[BOXING]
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 2 # Live ragdoll limbs.
	for i in boxer_shapes.size():
		query.shape = boxer_shapes[i]
		query.transform = (model.get_child(i) as Node3D).global_transform.orthonormalized()
		for hit in space.intersect_shape(query):
			var actor: RumbleActor = game._actor_for(hit.collider)
			if actor and actor.health > 0:
				game._damage(actor,0,actor.health,Vector3.ZERO,"boxer")


func capture() -> Array:
	return [mode,elapsed,subject,heading,hp]


func apply(data: Array) -> void:
	mode = data[0]
	elapsed = data[1]
	subject = data[2]
	heading = data[3]
	hp = data[4]
	refresh()


func refresh() -> void:
	if loaded_scene != mode:
		load_scene_props()
	screens.set_shader_parameter("scene",mode)
	screens.set_shader_parameter("clock",elapsed)
	screens.set_shader_parameter("gentle",gentle)
	if mode != last_surface:
		last_surface = mode
		for i in lids.size():
			lids[i].material_override = canvas if mode in [BOXING,STROBE] else screens
	var text := "%s   /   %d HP" % [TITLES[mode],ceili(hp)] if mode >= 0 else ""
	if mode == WHITE:
		text = "Next Idea in:"
	for number in numbers:
		number.text = str(maxi(1,ceili(WHITE_SECONDS-elapsed))) if mode == WHITE else ""
	for sign_node in signs:
		sign_node.position.y = 3.6 if mode == WHITE else 2.0
		if sign_node.text != text:
			sign_node.text = text
	for i in tiles.size():
		var height := tile_height(i)
		if tiles[i].position.y != height-0.2:
			tiles[i].position.y = height-0.2
	if ring:
		ring.position.y = tile_height(27)
	if subjects.has(mode):
		var model: Node3D = subjects[mode]
		model.position = subject
		model.rotation.y = heading
		model.visible = hp > 0 and (mode != TANK or tile_height(index_at(subject)) <= -1.0)
		boss_body.transform = model.transform
		boss_body.collision_layer = RumbleProjectile.BOSS_LAYER if model.visible else 0
		if mode == STROBE:
			model.get_child(0).rotation = Vector3(elapsed*2.8,elapsed*1.7,0)
		elif mode == BOXING:
			pose_boxer()
			boss_body.get_child(model.get_node("Jab").get_index()).position.z = model.get_node("Jab").position.z
