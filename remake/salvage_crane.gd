extends Node3D
## The server owns the seat, key, magnet and loose loads. Clients display snapshots.
const Finish = preload("res://remake/grounds_finishes.gd")
const BASE := Vector3(6,0,1)
const ENTRY := BASE + Vector3(-2.4,0,0)
const DISPATCH := Vector3(-16,0.9,-10)
const HOMES := [Vector3(6,0.8,-5),Vector3(13,0.8,1),Vector3(6,0.8,9),Vector3(-1,0.8,1),Vector3(1,0.55,-4),Vector3(12,0.55,6)]
const PAINT := Color("dd9c31")
const IRON := Color("454846")
var game
var pilot := 0
var carrier := 0
var key_live := false
var unlocked := false
var hp := 120.0
var yaw := 0.0
var reach := 6.0
var load_id := -1
var velocity := Vector3.ZERO
var key := Node3D.new()
var turret := Node3D.new()
var boom: MeshInstance3D
var cable: MeshInstance3D
var magnet: MeshInstance3D
var loads: Array[RigidBody3D] = []
var arm_body := AnimatableBody3D.new()
var head_body := AnimatableBody3D.new()
var hit_until := {}
var warning: MeshInstance3D
var smoke: CPUParticles3D

func _mesh(parent: Node3D, at: Vector3, size: Vector3, color: Color, round_shape := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	if round_shape:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.5
		cylinder.bottom_radius = 0.5
		cylinder.height = 1
		node.mesh = cylinder
	else:
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		node.mesh = box
	node.material_override = Finish.material(color)
	parent.add_child(node)
	node.position = at
	node.scale = size
	return node

func _shape(parent: CollisionObject3D, at: Vector3, size: Vector3) -> void:
	var node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	node.shape = box
	parent.add_child(node)
	node.position = at

func _ready() -> void:
	var chassis := StaticBody3D.new()
	add_child(chassis)
	chassis.position = BASE
	chassis.set_meta("salvage_crane",true)
	_shape(chassis,Vector3.UP*1.65,Vector3(3.2,3.3,3.4))
	for x: float in [-1.25,1.25]:
		_mesh(chassis,Vector3(x,0.46,0),Vector3(0.85,0.92,4),Finish.FELT)
	_mesh(chassis,Vector3.UP,Vector3(3.2,1.1,3.4),PAINT)
	add_child(turret)
	turret.position = BASE
	_mesh(turret,Vector3(0,2.1,0),Vector3(2.9,1.2,2.9),PAINT)
	_mesh(turret,Vector3(0,3.2,0.75),Vector3(2.5,1.45,0.15),Finish.GLASS)
	for x: float in [-1.2,1.2]:
		_mesh(turret,Vector3(x,3.2,-0.8),Vector3(0.12,1.5,0.12),PAINT)
	_mesh(turret,Vector3(0,4,0),Vector3(2.75,0.16,2.3),PAINT)
	boom = _mesh(turret,Vector3.ZERO,Vector3.ONE,PAINT)
	cable = _mesh(turret,Vector3.ZERO,Vector3.ONE,IRON)
	magnet = _mesh(turret,Vector3.ZERO,Vector3(2.1,0.65,2.1),Finish.ENAMEL,true)
	for part: AnimatableBody3D in [arm_body,head_body]:
		turret.add_child(part)
		part.sync_to_physics = false
		part.set_meta("salvage_crane",true)
		_shape(part,Vector3.ZERO,Vector3.ONE)
	warning = _mesh(turret,Vector3(0,4.22,0),Vector3(0.4,0.36,0.4),Color.ORANGE_RED,true)
	if DisplayServer.get_name() != "headless":
		smoke = CPUParticles3D.new()
		smoke.mesh = SphereMesh.new()
		smoke.material_override = Finish.material(Color("55534e"))
		smoke.amount = 10
		smoke.lifetime = 1.6
		smoke.direction = Vector3.UP
		smoke.gravity = Vector3(0.5,1.6,0)
		smoke.initial_velocity_min = 0.6
		smoke.initial_velocity_max = 1.2
		smoke.scale_amount_min = 0.3
		smoke.scale_amount_max = 0.7
		turret.add_child(smoke)
		smoke.position = Vector3(1.2,2.6,1)
	add_child(key)
	_mesh(key,Vector3.ZERO,Vector3(0.22,0.34,0.15),Color.DARK_ORANGE)
	_mesh(key,Vector3(0,-0.26,0),Vector3(0.08,0.32,0.07),Color.GOLD)
	_mesh(key,Vector3(0.07,-0.36,0),Vector3(0.19,0.07,0.07),Color.GOLD)
	for i in HOMES.size():
		var body := RigidBody3D.new()
		body.mass = 150
		body.freeze = true
		body.continuous_cd = true
		add_child(body)
		loads.append(body)
		if i >= 4:
			_shape(body,Vector3.ZERO,Vector3(1.4,1,2.5))
			for j in 4:
				var at := Vector3((j%2-0.5)*0.72,(j/2-0.5)*0.45,0)
				_mesh(body,at,Vector3(0.28,0.42,2.6),IRON)
				for sign_y: float in [-1,1]:
					_mesh(body,at+Vector3.UP*sign_y*0.19,Vector3(0.67,0.09,2.6),Finish.ZINC)
			continue
		_shape(body,Vector3.ZERO,Vector3(1.8,1.15,3.8))
		var paint: Color = [Finish.ENAMEL, Finish.ZINC, Finish.GLASS, Color("687457")][i]
		_mesh(body,Vector3(0,-0.08,0),Vector3(1.85,0.68,3.9),paint)
		_mesh(body,Vector3(0,0.42,0.18),Vector3(1.58,0.48,1.85),Finish.GLASS)
		_mesh(body,Vector3(0,0.69,0.18),Vector3(1.65,0.08,1.9),paint)
		for x: float in [-0.84,0.84]:
			for z: float in [-1.25,1.25]:
				_mesh(body,Vector3(x,-0.32,z),Vector3(0.62,0.27,0.62),Finish.FELT,true).rotation.z = PI/2
	reset()

func reset() -> void:
	exit_seat()
	carrier = 0
	key_live = false
	unlocked = false
	key.position = DISPATCH
	hp = 120
	yaw = 0
	reach = 6
	load_id = -1
	hit_until.clear()
	for i in loads.size():
		loads[i].freeze = true
		loads[i].transform = Transform3D(Basis.IDENTITY,HOMES[i])
		loads[i].linear_velocity = Vector3.ZERO
		loads[i].angular_velocity = Vector3.ZERO
		loads[i].set_meta("thrown_by",0)
	visuals()

func visuals() -> void:
	turret.rotation.y = yaw
	key.visible = key_live and not carrier and not unlocked
	var h := 0.42 if hp <= 0 else (3.0 if load_id >= 0 else 1.55)
	var tip := Vector3(0,5.7,-reach)
	var start := Vector3(0,3.9,-1)
	boom.position = (start+tip)/2
	boom.rotation.x = atan2(tip.y-start.y,reach-1)
	boom.scale = Vector3(0.46,0.52,start.distance_to(tip))
	cable.position = Vector3(0,(tip.y+h)/2,-reach)
	cable.scale = Vector3(0.09,tip.y-h,0.09)
	magnet.position = Vector3(0,h,-reach)
	arm_body.position = boom.position
	arm_body.rotation = boom.rotation
	(arm_body.get_child(0).shape as BoxShape3D).size = boom.scale
	head_body.position = magnet.position
	(head_body.get_child(0).shape as BoxShape3D).size = magnet.scale
	warning.visible = hp < 60
	if smoke:
		smoke.emitting = hp < 60

func prompt(actor: RumbleActor) -> String:
	if actor.actor_id == pilot:
		return "exit"
	if key.visible and actor.position.distance_to(key.position)<2.1:
		return "key"
	if hp > 0 and pilot == 0 and actor.position.distance_to(ENTRY)<2.3:
		return "board" if unlocked or carrier == actor.actor_id else "locked"
	return ""

func interact(actor: RumbleActor) -> void:
	match prompt(actor):
		"key":
			carrier = actor.actor_id
			game._action_notice(carrier,"Crane key / take it to the yellow cab")
		"board":
			unlocked = true
			carrier = 0
			pilot = actor.actor_id
			actor.set_meta("roof_warp",int(actor.get_meta("roof_warp",0))+1)
			game._release_hold(pilot,false)
			game.charge_starts.erase(pilot)
			game.buffered_taps.erase(pilot)
			actor.set_piloting(true)
			seat(actor)
		"exit": exit_seat()
	visuals()

func seat(actor: RumbleActor) -> void:
	actor.set_pose(BASE+Vector3(-0.8,2.25,-1.05).rotated(Vector3.UP,yaw),yaw,-0.34)

func exit_seat() -> void:
	if pilot and game.actors.has(pilot):
		var actor: RumbleActor = game.actors[pilot]
		actor.set_piloting(false)
		actor.set_pose(ENTRY,yaw,0)
		actor.set_meta("roof_warp",int(actor.get_meta("roof_warp",0))+1)
	if load_id >= 0:
		release()
	pilot = 0

func release() -> void:
	var body := loads[load_id]
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = velocity.limit_length(18)
	body.set_meta("thrown_by",pilot)
	load_id = -1

func toggle() -> void:
	if load_id >= 0:
		release()
	else:
		var best := 3.05
		for i in loads.size():
			var distance := magnet.global_position.distance_to(loads[i].position)
			if distance < best:
				best = distance
				load_id = i
		if load_id >= 0:
			loads[load_id].freeze = true
	visuals()

func strike(amount: float) -> void:
	if hp <= 0:
		return
	hp = maxf(0,hp-amount)
	if hp == 0:
		exit_seat()
		game._broadcast("announce",["CRANE OUT OF SERVICE","info"])
	visuals()

func step(delta: float) -> void:
	if not key_live and game.active_round_play >= minf(42,game.match_duration*0.5):
		key_live = true
		game._broadcast("announce",["DORIS: Crane key's in dispatch. Come get it!","info"])
	if carrier:
		var holder: RumbleActor = game.actors.get(carrier)
		if holder:
			key.position = holder.position + Vector3.UP*0.8
		if not holder or holder.health <= 0:
			carrier = 0
			if game.roof.outside(key.position):
				key.position = DISPATCH
	if pilot:
		var actor: RumbleActor = game.actors.get(pilot)
		if not actor or actor.health <= 0:
			exit_seat()
		else:
			var motion: Vector2 = game.commands.get(pilot,{}).get("move",Vector2.ZERO)
			if pilot > 1 and game._now()-float(game.command_times.get(pilot,0))>0.3:
				motion = Vector2.ZERO
			var before := magnet.global_position
			yaw = wrapf(yaw-motion.x*delta*1.35,-PI,PI)
			reach = clampf(reach-motion.y*delta*4,3,10)
			visuals()
			velocity = (magnet.global_position-before)/delta
			seat(actor)
			if load_id >= 0:
				loads[load_id].transform = Transform3D(Basis(Vector3.UP,yaw),magnet.global_position-Vector3.UP)
			if velocity.length()>1:
				hit_near(magnet.global_position,velocity,pilot,1.65)
				if load_id >= 0:
					hit_near(loads[load_id].position,velocity,pilot,2.4)
	for i in loads.size():
		var body := loads[i]
		if not body.freeze and body.linear_velocity.length()>2.5:
			hit_near(body.position,body.linear_velocity,int(body.get_meta("thrown_by",0)),2.2)
		if game.roof.outside(body.position):
			body.freeze = true
			body.transform = Transform3D(Basis.IDENTITY,HOMES[i])
	visuals()

func hit_near(center: Vector3, v: Vector3, owner_id: int, radius: float) -> void:
	for actor: RumbleActor in game.actors.values():
		if actor.actor_id == owner_id or not game._can_damage(actor,owner_id):
			continue
		if center.distance_to(actor.position+Vector3.UP)<radius and game._now()>=float(hit_until.get(actor.actor_id,0)):
			hit_until[actor.actor_id] = game._now()+0.65
			game._damage(actor,owner_id,clampf(v.length()*5,16,75),v,"magnet")

func capture() -> Dictionary:
	var poses := []
	for body in loads:
		poses.append(body.transform)
	return {"pilot":pilot,"carrier":carrier,"key":key.position,"live":key_live,"open":unlocked,
		"hp":hp,"yaw":yaw,"reach":reach,"load":load_id,"poses":poses}

func apply(data: Dictionary) -> void:
	pilot = data.pilot
	carrier = data.carrier
	key.position = data.key
	key_live = data.live
	unlocked = data.open
	hp = data.hp
	yaw = data.yaw
	reach = data.reach
	load_id = data.load
	for i in loads.size():
		loads[i].transform = data.poses[i]
	visuals()
