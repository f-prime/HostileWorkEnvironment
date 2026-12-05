extends RefCounted
## Playable set pieces use the same dimensions for their art and support surfaces.

const Art = preload("res://remake/focus_art.gd")
const RED := Color("dd3449")
const BLUE := Color("326ddd")
const GOLD := Color("ffcb38")
const GREEN := Color("43bd84")
const PURPLE := Color("9263bb")
const RING_HEIGHT := 1.65
const PIT_DEPTH := 1.12


static func block(parent: Node3D, at: Vector3, size: Vector3, color: Color, surface := "") -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.position = at
	parent.add_child(body)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	Art.box(body,Vector3.ZERO,size,Art.material(color))
	if not surface.is_empty():
		body.set_meta("focus_surface",surface)
	return body


## Walkable top runs from (z1,y1) to (z2,y2). Rotation is about the top midpoint.
static func ramp(parent: Node3D, x: float, z1: float, y1: float, z2: float, y2: float, width: float, color: Color, surface := "") -> Node3D:
	var slope := Node3D.new()
	slope.position = Vector3(x,(y1+y2)*0.5,(z1+z2)*0.5)
	slope.rotation.x = -atan2(y2-y1,z2-z1)
	parent.add_child(slope)
	block(slope,Vector3.DOWN*0.075,Vector3(width,0.15,Vector2(z2-z1,y2-y1).length()),color,surface)
	return slope


static func islands(parent: Node3D) -> Dictionary:
	var islands_by_tile := {}
	var sand := Art.material(Color("ebc57b"))
	for i in 64:
		if (i%8)%3 == 0 or floori(i/8.0)%3 == 0:
			continue
		var island := Node3D.new()
		island.position = Vector3(i%8*4-14,0,floori(i/8.0)*4-14)
		parent.add_child(island)
		islands_by_tile[i] = island
		# A flared sand skirt runs down into the water around the tiled walkable top.
		var shore := CylinderMesh.new()
		shore.radial_segments = 4
		shore.top_radius = 2.82
		shore.bottom_radius = 3.16
		shore.height = 0.42
		Art.piece(island,shore,Vector3.DOWN*0.20,Vector3.ONE,sand).rotation.y = PI/4
		var palm := Node3D.new()
		island.add_child(palm)
		palm.position = Vector3(0.84,0,0.62)
		palm.rotation.y = float(i)*1.3
		var trunk := CylinderMesh.new()
		trunk.bottom_radius = 0.16
		trunk.top_radius = 0.105
		trunk.height = 2.18
		Art.piece(palm,trunk,Vector3(0.1,1.08,0),Vector3.ONE,Art.material(Color("976039"))).rotation.z = -0.09
		for leaf in 6:
			var stem := Node3D.new()
			palm.add_child(stem)
			stem.position = Vector3(0.2,2.12,0)
			stem.rotation.y = leaf*TAU/6
			Art.orb(stem,Vector3(0,0.02,0.66),Vector3(0.44,0.15,1.55),Color("358b48")).rotation.x = 0.19
	return islands_by_tile


static func ring_stairs(ring: Node3D) -> void:
	for side in 4:
		var corner := Node3D.new()
		ring.add_child(corner)
		corner.rotation.y = side*PI/2
		ramp(corner,2.9,3.96,0,6.96,-RING_HEIGHT,1.7,Color("314864"))
		for i in 9:
			var top := -RING_HEIGHT*(i+0.5)/9
			Art.box(corner,Vector3(2.9,top-0.09,4.13+i/3.0),Vector3(1.72,0.18,0.34),Art.material(Color("abbac4")))


static func hell_ramps(parent: Node3D) -> void:
	for side in 4:
		var edge := Node3D.new()
		parent.add_child(edge)
		edge.rotation.y = side*PI/2
		ramp(edge,0,4,-PIT_DEPTH,8,0,8,Color("623a36"))


static func play_place(parent: Node3D) -> Node3D:
	var play := Node3D.new()
	parent.add_child(play)
	# Inflatable: front opening and low entry wedge, ribbed vinyl and corner turrets.
	block(play,Vector3(0,0.31,0),Vector3(6.3,0.62,5.4),BLUE,"bounce")
	ramp(play,0,2.69,0.62,4.05,0,2.4,GOLD)
	for rib in 8:
		Art.orb(play,Vector3(-2.73+rib*0.78,0.58,0),Vector3(0.82,0.19,5.28),BLUE.lightened(0.08*(rib%2)))
	for x: int in [-3,3]:
		block(play,Vector3(x,1.12,0),Vector3(0.36,1.0,5.4),RED)
		for z: float in [-2.5,2.5]:
			Art.orb(play,Vector3(x,1.55,z),Vector3(0.79,3.15,0.79),GOLD)
			Art.cone(play,Vector3(x,3.13,z),Vector3(1.02,0.85,1.02),PURPLE)
	block(play,Vector3(0,1.12,-2.5),Vector3(6.0,1,0.4),GREEN)
	# Stacked foam steps climb to a crenellated castle and the mouth of the slide.
	for step in 7:
		var h := (step+1)*0.33
		block(play,Vector3(5.6,h/2,-10.1+step*0.62),Vector3(2.35,h,0.64),[BLUE,GOLD,RED,GREEN][step%4])
	block(play,Vector3(5.6,1.155,-5.0),Vector3(3.1,2.31,2.85),PURPLE)
	for x: float in [4.16,7.04]:
		for z: float in [-6.0,-5.0,-4.0]:
			block(play,Vector3(x,2.58,z),Vector3(0.36,0.54,0.57),GOLD)
	var chute := ramp(play,5.6,-3.58,2.31,2.4,0.14,2.0,RED,"slide")
	for side: int in [-1,1]:
		block(chute,Vector3(side*1.05,0.12,0),Vector3(0.15,0.28,6.36),GOLD)
	# Low padded rails leave the chute outlet and a ground-level exit open.
	for x: float in [3.2,8.0]:
		block(play,Vector3(x,0.33,4.65),Vector3(0.23,0.66,5.0),GREEN)
	for x: float in [3.85,7.35]:
		block(play,Vector3(x,0.33,7.1),Vector3(1.4,0.66,0.25),BLUE)
		block(play,Vector3(x,0.33,2.2),Vector3(1.15,0.66,0.25),PURPLE)
	return play
