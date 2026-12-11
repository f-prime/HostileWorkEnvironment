extends Node3D
## The server owns the seat, key, magnet and loose loads. Clients display snapshots.
const Finish = preload("res://remake/grounds_finishes.gd")
const BASE := Vector3(6,0,1)
const ENTRY := BASE + Vector3(-2.4,0,0)
const CHASSIS_SIZE := Vector3(3.2, 3.3, 3.4)
const BOARD_REACH := 1.5
const DISPATCH := Vector3(-16,0.9,-10)
const MAGNET_HOLDER := -2147483648 # Distinct from both player and bot IDs.
const MAX_HP := 300.0
const PAINT := Color("dd9c31")
const IRON := Color("454846")
var game
var pilot := 0
var carrier := 0
var key_live := false
var unlocked := false
var hp := MAX_HP
var yaw := 0.0
var reach := 6.0
var load_id := -1
var velocity := Vector3.ZERO
var key := Node3D.new()
var turret := Node3D.new()
var boom: MeshInstance3D
var cable: MeshInstance3D
var magnet: MeshInstance3D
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
	_shape(chassis, Vector3.UP * CHASSIS_SIZE.y * 0.5, CHASSIS_SIZE)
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
	reset()

func reset() -> void:
	exit_seat()
	carrier = 0
	key_live = false
	unlocked = false
	key.position = DISPATCH
	hp = MAX_HP
	yaw = 0
	reach = 6
	load_id = -1
	hit_until.clear()
	velocity = Vector3.ZERO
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
	warning.visible = hp < MAX_HP * 0.5
	if smoke:
		smoke.emitting = warning.visible

func prompt(actor: RumbleActor) -> String:
	if actor.actor_id == pilot:
		return "exit"
	if key_live and carrier == 0 and not unlocked and hp > 0.0 and actor.position.distance_to(key.position) < 2.1:
		return "key"
	if hp <= 0.0 or pilot != 0:
		return ""
	# Approach any reachable side of the cab rather than a point off its left flank.
	var offset := actor.position - BASE
	var outside := (Vector2(absf(offset.x), absf(offset.z)) - Vector2(CHASSIS_SIZE.x, CHASSIS_SIZE.z) * 0.5).max(Vector2.ZERO)
	if absf(offset.y) > 1.5 or outside.length() > BOARD_REACH:
		return ""
	return "board" if unlocked or carrier == actor.actor_id else "locked"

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
	var body: RumblePickup = game.pickups.get(load_id)
	load_id = -1
	if body and body.holder_id == MAGNET_HOLDER:
		body.end_hold()
		if not body.wind_hit.is_connected(game._wind_object_hit):
			body.wind_hit.connect(game._wind_object_hit)
		body.blow_loose(pilot,velocity.normalized(),minf(18,velocity.length()),"magnet")

func toggle() -> void:
	if load_id >= 0:
		release()
	else:
		var best := 3.05
		for prop: RumblePickup in game.pickups.values():
			if not prop.kind.begins_with("yard_") or not prop.available or prop.holder_id != 0:
				continue
			var distance := magnet.global_position.distance_to(prop.to_global(prop.center_of_mass))
			if distance < best:
				best = distance
				load_id = prop.pickup_id
		if load_id >= 0:
			var prop: RumblePickup = game.pickups[load_id]
			game._settle_supported_props(prop)
			prop.begin_hold(MAGNET_HOLDER,[])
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
	if load_id >= 0:
		var held: RumblePickup = game.pickups.get(load_id)
		if not held or not held.available or held.holder_id != MAGNET_HOLDER:
			load_id = -1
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
				var prop: RumblePickup = game.pickups[load_id]
				var center := magnet.global_position-Vector3.UP
				var basis := Basis(Vector3.UP,yaw)
				prop.drive_hold(Transform3D(basis,center-basis*prop.center_of_mass))
			if velocity.length()>1:
				hit_near(magnet.global_position,velocity,pilot,1.65)
				if load_id >= 0:
					hit_near(magnet.global_position-Vector3.UP,velocity,pilot,2.4)
	visuals()

func hit_near(center: Vector3, v: Vector3, owner_id: int, radius: float) -> void:
	for actor: RumbleActor in game.actors.values():
		if actor.actor_id == owner_id or not game._can_damage(actor,owner_id):
			continue
		if center.distance_to(actor.position+Vector3.UP)<radius and game._now()>=float(hit_until.get(actor.actor_id,0)):
			hit_until[actor.actor_id] = game._now()+0.65
			game._damage(actor,owner_id,clampf(v.length()*5,16,75),v,"magnet")

func capture() -> Dictionary:
	return {"pilot":pilot,"carrier":carrier,"key":key.position,"live":key_live,"open":unlocked,
		"hp":hp,"yaw":yaw,"reach":reach,"load":load_id}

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
	visuals()
