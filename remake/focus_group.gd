extends Node3D

const Art = preload("res://remake/focus_art.gd")
enum { TANK, COLORS, STROBE, HELL, BOXING }
const TITLES := ["FISH TANK", "COLOR TEST", "MIRROR BALL", "INFERNO", "MAIN EVENT"]
const WORDS := ["RED", "BLUE", "GREEN", "YELLOW"]
const PALETTE := [Color("ed3045"), Color("277df9"), Color("1bc268"), Color("ffdb38")]
const PERIOD := 30.0
const DEPTH := 1.64
var mode := -1
var elapsed := 0.0
var deck: Array = []
var subject := Vector3.ZERO
var heading := 0.0
var gentle := false
var screens := ShaderMaterial.new()
var disco := ShaderMaterial.new()
var walls: Array[MeshInstance3D] = []
var signs: Array[Label3D] = []
var palette: Array[Material] = []
var tiles: Array[StaticBody3D] = []
var lids: Array[MeshInstance3D] = []
var flames: Array[MeshInstance3D] = []
var launchers: Array[Node3D] = []
var subjects := {}
var water: MeshInstance3D
var ring := Node3D.new()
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
	disco.shader = preload("res://remake/disco_tiles.gdshader")
	disco.set_shader_parameter("use_show_clock", true)
	for color: Color in PALETTE:
		var mat := Art.material(color)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		palette.append(mat)
	for side in 4:
		var yaw := side * PI * 0.5
		var wall := slab(Vector3(0, 4.5, -16.12).rotated(Vector3.UP,yaw),Vector3(32.4,13,0.24))
		wall.rotation.y = yaw
		walls.append(Art.box(wall,Vector3.ZERO,Vector3(32.4,13,0.24),screens))
		var sign_node := Label3D.new()
		sign_node.position = Vector3(0,2,0.18)
		sign_node.pixel_size = 0.018
		sign_node.font_size = 100
		sign_node.outline_size = 18
		wall.add_child(sign_node)
		signs.append(sign_node)
	var ceiling := slab(Vector3.UP*11,Vector3(32.4,0.2,32.4))
	walls.append(Art.box(ceiling,Vector3.ZERO,Vector3(32.4,0.2,32.4),screens))
	slab(Vector3.DOWN*(DEPTH+0.51),Vector3(32,1,32))
	var fire := ShaderMaterial.new()
	fire.shader = preload("res://remake/office_fire.gdshader")
	var flame := QuadMesh.new()
	flame.size = Vector2(5.8,4.3)
	var launcher := Node3D.new()
	Art.box(launcher,Vector3.UP*0.28,Vector3(0.18,0.56,0.18),Art.material(Color("385269")))
	Art.box(launcher,Vector3(0,0.57,0),Vector3(0.2,0.18,0.85),Art.material(Color("f69923")))
	Art.cone(launcher,Vector3(0,0.57,-0.50),Vector3(0.20,0.38,0.20),Color.SILVER).rotation.x = -PI/2
	for i in 64:
		var at := center(i)
		var body := slab(at-Vector3.UP*0.2,Vector3(4,0.4,4),true)
		tiles.append(body)
		lids.append(Art.box(body,Vector3.ZERO,Vector3(4,0.4,4),screens))
		flames.append(Art.piece(body,flame,Vector3.UP*2.15,Vector3.ONE,fire))
		var mount := launcher.duplicate() as Node3D
		body.add_child(mount)
		mount.position = Vector3(1.0,0.2,0)
		launchers.append(mount)
	launcher.free()
	for seat in 12:
		var yaw := seat * TAU / 12
		arena._desk(Vector3(0,0.02,9.7).rotated(Vector3.UP,yaw),yaw,true)
		arena.spawn_points.append(Vector3(0,0.05,13).rotated(Vector3.UP,yaw))
		arena._pickup(["bin","cabinet","plant","extinguisher"][seat%4],Vector3(0,0.02,14.6).rotated(Vector3.UP,yaw+0.18))
	water = Art.box(self,Vector3.DOWN*0.32,Vector3(32,0.05,32),Art.material(Color("2086ae")))
	add_child(ring)
	for x: int in [-1,1]:
		for z: int in [-1,1]:
			Art.box(ring,Vector3(3.86*x,0.86,3.86*z),Vector3(0.24,1.72,0.24),Art.material(Color("22346b")))
	for side in 4:
		var ropes := Node3D.new()
		ring.add_child(ropes)
		ropes.rotation.y = side*PI/2
		for tier in 3:
			Art.box(ropes,Vector3(0,0.56+tier*0.44,3.86),Vector3(7.7,0.06,0.06),Art.material([Color.CRIMSON,Color.WHITE,Color.NAVY_BLUE][tier]))
	for id: int in [TANK,STROBE,HELL,BOXING]:
		subjects[id] = Art.hazard(id)
		add_child(subjects[id])
	refresh()


static func center(i: int) -> Vector3:
	return Vector3((i%8)*4-14,0,floori(i/8.0)*4-14)


static func index_at(p: Vector3) -> int:
	return clampi(floori((p.z+16)/4),0,7)*8 + clampi(floori((p.x+16)/4),0,7)


func color_index(i: int) -> int:
	return (i%8 + 2*floori(i/8.0) + floori(elapsed/7.5)) % 4


func cue() -> int:
	return [2,0,3,1][clampi(floori(elapsed/7.5),0,3)]


func burning() -> bool:
	return mode == COLORS and fmod(elapsed,7.5) >= 5.7


func tile_height(i: int) -> float:
	if mode == TANK:
		# Lift the submerged players and their loose furniture before the next set.
		var depth := DEPTH * (1.0-smoothstep(PERIOD-1.5,PERIOD,elapsed))
		var group := posmod(i*13+floori(i/8.0)*2,7)
		if group < 3:
			return -depth * smoothstep(0,1.2,elapsed)
		if group < 5:
			var start := 7.0 + posmod(i*3,18)
			return -depth * smoothstep(start,start+1.6,elapsed)
	if mode == BOXING and i in [27,28,35,36]:
		return 0.76*smoothstep(0,2.8,elapsed)
	return 0.0


func at_launcher(p: Vector3) -> bool:
	if mode != TANK or p.y < -0.3 or p.y > 1.4:
		return false
	var i := index_at(p)
	return tile_height(i) > -0.1 and p.distance_to(center(i)+Vector3.RIGHT) < 1.75


func safe_sites() -> Array[Vector3]:
	var sites: Array[Vector3] = []
	for i in 64:
		if mode == COLORS and color_index(i) != cue():
			continue
		var at := center(i)
		at.y = tile_height(i)+0.06
		if at.y < 0 or (subjects.has(mode) and subject.distance_to(at) < 5):
			continue
		sites.append(at)
	return sites


func reset() -> void:
	mode = -1
	elapsed = 0
	deck.clear()
	refresh()


func advance() -> void:
	if deck.is_empty():
		deck = [TANK,COLORS,STROBE,HELL,BOXING]
		deck.shuffle()
		if deck.back() == mode:
			deck[4] = deck[0]
			deck[0] = mode
	mode = deck.pop_back()
	subject = Vector3.ZERO
	heading = 0
	elapsed = 0


func step(game, delta: float) -> void:
	var live: bool = game.phase in ["running","overtime"]
	var server := multiplayer.is_server()
	gentle = game.menu != null and (game.menu.reduced_flashes or game.menu.reduced_motion)
	if live:
		elapsed = minf(elapsed+delta,PERIOD)
		if server and (mode < 0 or elapsed >= PERIOD):
			var was_tank := mode == TANK
			advance()
			if was_tank:
				for actor: RumbleActor in game.actors.values():
					if actor.position.y < 0:
						actor.set_pose(Vector3(actor.position.x,0.1,actor.position.z),actor.aim_yaw,actor.aim_pitch)
		if server:
			move_hazard(game,delta)
	for actor: RumbleActor in game.actors.values():
		actor.swimming = live and mode == TANK and actor.position.y < -0.55
	refresh()


func move_hazard(game, delta: float) -> void:
	var nearest: RumbleActor
	var best := INF
	for actor: RumbleActor in game.actors.values():
		if actor.health <= 0 or actor.protected_until > game._now():
			continue
		if mode == COLORS:
			if burning() and color_index(index_at(actor.position)) != cue():
				game._damage(actor,0,actor.health,Vector3.ZERO,"color_fire")
			continue
		if mode == TANK and actor.position.y >= -0.55:
			continue
		var distance := subject.distance_squared_to(actor.position)
		if distance < best:
			nearest = actor
			best = distance
	if mode == STROBE:
		subject = Vector3(13*sin(elapsed*0.72),0,13*sin(elapsed*1.12))
		for actor: RumbleActor in game.actors.values():
			if (actor.position+Vector3.UP*0.95).distance_to(subject+Vector3.UP*2.1) <= 2.48:
				game._damage(actor,0,actor.health,Vector3.ZERO,"mirror_ball")
	elif mode in [TANK,HELL,BOXING]:
		var goal := nearest.position if nearest else Vector3(11*sin(elapsed*0.55),0,11*cos(elapsed*0.55))
		goal.y = 0
		var flat := Vector3(subject.x,0,subject.z)
		var direction := flat.direction_to(goal)
		if direction.length_squared() > 0.01:
			heading = atan2(-direction.x,-direction.z)
		if mode != BOXING or elapsed > 2.8:
			flat = flat.move_toward(goal,delta*(5.3 if mode == BOXING else 3.85))
		subject = flat
		subject.y = -0.35 if mode == TANK else tile_height(index_at(flat))
		if nearest and elapsed > 1.5:
			var reach := 1.75 if mode == BOXING else 1.15
			var striking := mode != BOXING or jab() > 0.78
			if striking and flat.distance_to(goal) < reach and absf(nearest.position.y-subject.y) < 2.15:
				game._damage(nearest,0,nearest.health,Vector3.ZERO,TITLES[mode])


func jab() -> float:
	return maxf(0,sin(elapsed*6.0))


func capture() -> Array:
	return [mode,elapsed,subject,heading]


func apply(data: Array) -> void:
	mode = data[0]
	elapsed = data[1]
	subject = data[2]
	heading = data[3]
	refresh()


func refresh() -> void:
	screens.set_shader_parameter("scene",mode)
	screens.set_shader_parameter("clock",elapsed)
	screens.set_shader_parameter("gentle",gentle)
	disco.set_shader_parameter("animate_tiles",not gentle and elapsed > 2)
	disco.set_shader_parameter("show_clock",maxf(0,elapsed-2))
	var sections := mode == COLORS and elapsed >= 2.0
	var surface := 10+floori(elapsed/7.5) if sections else mode
	if surface != last_surface:
		last_surface = surface
		for wall in walls:
			wall.material_override = disco if mode == COLORS else screens
		for i in lids.size():
			var mat: Material = screens
			if mode == COLORS:
				mat = palette[color_index(i)] if sections else disco
			elif mode == BOXING:
				mat = canvas
			lids[i].material_override = mat
		for id: int in subjects:
			subjects[id].visible = mode == id
		water.visible = mode == TANK
		ring.visible = mode == BOXING
	var text: String = TITLES[mode] if mode >= 0 else ""
	if sections:
		text = "%s   /   %s" % [WORDS[cue()], "FIRE" if burning() else str(ceili(5.7-fmod(elapsed,7.5)))]
	for sign_node in signs:
		if sign_node.text != text:
			sign_node.text = text
	for i in tiles.size():
		var height := tile_height(i)
		if tiles[i].position.y != height-0.2:
			tiles[i].position.y = height-0.2
		launchers[i].visible = mode == TANK and height > -0.1
		flames[i].visible = burning() and color_index(i) != cue()
	ring.position.y = tile_height(27)
	if subjects.has(mode):
		var model: Node3D = subjects[mode]
		model.position = subject
		model.rotation.y = heading
		if mode == STROBE:
			model.get_child(0).rotation = Vector3(elapsed*2.8,elapsed*1.7,0)
		elif mode == BOXING:
			model.get_node("Jab").position.z = -0.52-jab()*1.0


func show_shot(origin: Vector3, hit: Vector3) -> void:
	var dart := Art.box(self,origin,Vector3(0.055,0.055,0.92),Art.material(Color.SILVER))
	if origin.distance_squared_to(hit) > 0.0001:
		var direction := origin.direction_to(hit)
		dart.quaternion = Basis.looking_at(direction,Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP).get_rotation_quaternion()
	var flight := dart.create_tween()
	flight.tween_property(dart,"position",hit,origin.distance_to(hit)/80.0)
	flight.tween_callback(dart.queue_free)
