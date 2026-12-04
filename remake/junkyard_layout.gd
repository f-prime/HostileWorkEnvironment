extends RefCounted

const Finish = preload("res://remake/grounds_finishes.gd")
const RUST := Color("935537")
const RUBBER := Color("302f2b")
const IRON_WIRE := Color("68695e")
const DIRT := Color("78694e")

static func dirt_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.055
	noise.fractal_octaves = 4
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color("3f392d"), Color("74644e"), Color("a39478")])
	ramp.offsets = PackedFloat32Array([0,0.54,1])
	var texture := NoiseTexture2D.new()
	texture.noise = noise
	texture.color_ramp = ramp
	texture.seamless = true
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE*0.17
	return mat

static func build(a) -> void:
	a._box(Vector3(0,-0.13,0), Vector3(51,0.26,37), DIRT, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1974
	# More salvage beyond the playable fence replaces the empty horizon.
	a._box(Vector3(0,-0.36,0),Vector3(240,0.18,240),DIRT)
	for side: float in [-1,1]:
		for i in 20:
			var p := Vector3(-46+i*4.8,0,side*rng.randf_range(22,30))
			for j in rng.randi_range(2,5):
				var offset := Vector3(rng.randf_range(-0.3,0.3),0.45+j*0.78,0)
				var color: Color = [RUST,Finish.ZINC,Finish.ENAMEL,Finish.GLASS][rng.randi_range(0,3)]
				a._box(p+offset,Vector3(4,0.72,1.9),color,false,0,rng.randf_range(-0.16,0.16))
				a._box(p+offset+Vector3.UP*0.47,Vector3(2.2,0.29,1.7),RUBBER)
	# Patchwork fence: alternating corrugated sheets, rails and galvanized posts.
	for side: float in [-1,1]:
		for axis in 2:
			var count := 25 if axis == 0 else 18
			var yaw := 0.0 if axis == 0 else PI/2
			for i in count:
				var d := float(2*i-count+1)
				var p := Vector3(d,0,18*side) if axis == 0 else Vector3(25*side,0,d)
				var h := rng.randf_range(2.85,3.15)
				if i%8 in [2,3,4]:
					# Open mesh panels between the opaque windbreaks.
					a._box(p+Vector3.UP*1.6,Vector3(2.02,3.2,0.12),Color.TRANSPARENT,true,0,yaw)
					for line in 8:
						for slant: float in [-1,1]:
							var offset := Vector3((line-3.5)*0.25,1.52,0).rotated(Vector3.UP,yaw)
							# Shallow zig-zag strips keep every diamond inside its panel.
							for segment in 6:
								var angle := slant*(0.42 if segment%2 else -0.42)
								var mesh_basis := Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,angle)
								var at := p+offset+Vector3.UP*(segment-2.5)*0.5
								if not a._batches.has(IRON_WIRE):
									a._batches[IRON_WIRE] = []
								a._batches[IRON_WIRE].append(Transform3D(mesh_basis*Basis.from_scale(Vector3(0.022,0.56,0.022)),at))
					a._box(p+Vector3.UP*3.05,Vector3(2.02,0.08,0.08),Finish.ZINC,false,0,yaw)
					a._box(p+Vector3.RIGHT.rotated(Vector3.UP,yaw)+Vector3.UP*1.55,Vector3(0.09,3.1,0.09),Finish.ZINC,false,0,yaw)
					continue
				a._box(p+Vector3.UP*h/2, Vector3(2.02,h,0.12), RUST if i%7 == 0 else Finish.ZINC,true,0,yaw)
				for rib in 5:
					a._box(p+Vector3.UP*h/2+Vector3((rib-2)*0.4,0,0).rotated(Vector3.UP,yaw),Vector3(0.045,h,0.18),Finish.ZINC,false,0,yaw)
				if i%2 == 0:
					a._box(p+Vector3.UP*1.6,Vector3(0.16,3.2,0.28),RUBBER,false,0,yaw)
	a._box(Vector3(0,3.2,-17.8),Vector3(9,1.45,0.2),Finish.ENAMEL)
	a._label("Doris's Junk Yard",Vector3(0,3.2,-17.68),86,Color.WHEAT)
	# Long, skinned site trailer with two open doors and a dispatch window.
	a._box(Vector3(-13,0.02,-10),Vector3(18,0.04,8),Finish.FELT,true)
	a._box(Vector3(-13,3.18,-10),Vector3(18.5,0.25,8.4),Finish.ZINC,true)
	a._box(Vector3(-8,3.7,-11),Vector3(2,0.78,1.6),Finish.CAST)
	for i in 8:
		a._box(Vector3(-8.82+i*0.23,3.7,-10.18),Vector3(0.095,0.55,0.06),RUBBER)
	# Exposed tow tongue and jack at the short end of the mobile office.
	for side: float in [-1,1]:
		a._box(Vector3(-2.96,0.38,-10+side*0.55),Vector3(2.4,0.16,0.15),Finish.ZINC,false,0,side*0.47)
	a._box(Vector3(-1.91,0.22,-10),Vector3(0.22,0.44,0.22),IRON_WIRE,true)
	for z: float in [-14,-6]:
		for span: Array in [[-22,-18],[-16,-12],[-8,-4]]:
			a._box(Vector3((span[0]+span[1])*0.5,1.55,z),Vector3(span[1]-span[0],3.1,0.18),Finish.MARK,true)
		a._box(Vector3(-17,2.8,z),Vector3(2,0.6,0.18),Finish.MARK,true)
		a._box(Vector3(-10,0.65,z),Vector3(4,1.3,0.18),Finish.ENAMEL,true)
		a._box(Vector3(-10,2.78,z),Vector3(4,0.64,0.18),Finish.MARK,true)
		for h: float in [0.27,0.52,2.97]:
			a._box(Vector3(-13,h,z),Vector3(18,0.06,0.21) if h>2.9 else Vector3(1,0.06,0.21),Finish.ENAMEL)
	for x: float in [-22,-4]:
		a._box(Vector3(x,1.55,-10),Vector3(0.18,3.1,8),Finish.MARK,true)
	a._label("DISPATCH  /  SCALE OFFICE",Vector3(-13.9,2.64,-5.88),29, RUBBER)
	for x: float in [-13.1,-11.8]:
		a._landscape_cylinder(Vector3(x,0.33,-5.97),0.53,0.24,RUBBER,12)
		var wheel: MeshInstance3D = a.get_child(-1)
		wheel.rotation.x = PI/2
	# Wheel stacks and shallow oily patches beside the salvage lanes.
	for p: Vector3 in [Vector3(-18,0,7),Vector3(16,0,-6),Vector3(10,0,12)]:
		for i in 4:
			a._landscape_cylinder(p+Vector3.UP*(0.14+i*0.28),0.57,0.27,RUBBER,12,true)
			a._landscape_cylinder(p+Vector3.UP*(0.28+i*0.28),0.28,0.016,Finish.FELT,12)
		a._box(p+Vector3(2,0.012,0),Vector3(1.3,0.015,3.6),Finish.GLASS,false,0,0.35)
	for x: float in [-20.5,-18.6,-15,-12.4,-9.5,-6.3]:
		for side: float in [-1,1]:
			a._desk(Vector3(x,0.04,-10+side*2.8), PI if side>0 else 0.0,true)
	a._box(Vector3(-16,0.4,-10),Vector3(0.86,0.8,0.6),Finish.ENAMEL,true)
	a._label("KEYS",Vector3(-16,0.57,-9.68),20,Color.WHEAT)
	for p: Vector3 in [Vector3(-20,0,2),Vector3(-18,0,14),Vector3(0,0,16),Vector3(18,0,14),Vector3(22,0,0),Vector3(20,0,-13),Vector3(0,0,-14),Vector3(-16,0,-16),Vector3(-2,0,6),Vector3(9,0,14),Vector3(-10,0,-2),Vector3(8,0,-12)]:
		a.spawn_points.append(a.to_global(p))
	# Crushed shells stacked in rows, with mismatched paint and exposed grilles.
	for base: Vector3 in [Vector3(-14,0,5),Vector3(-8,0,12),Vector3(14,0,-12),Vector3(18,0,8)]:
		for i in 4:
			var p := base+Vector3((i%2)*2.1,i/2*0.95,0)
			var color: Color = [Finish.ENAMEL,Finish.GLASS,RUST,Finish.ZINC][rng.randi_range(0,3)]
			a._box(p+Vector3.UP*0.38,Vector3(1.95,0.76,4.2),color,true)
			a._box(p+Vector3(0,0.86,0.2),Vector3(1.74,0.33,2.15),Finish.GLASS,true)
			a._box(p+Vector3(0,0.38,2.12),Vector3(1.55,0.2,0.08),RUBBER)
			for x: float in [-0.78,0.78]:
				a._box(p+Vector3(x,0.5,2.13),Vector3(0.24,0.17,0.08),Finish.MARK)
				a._box(p+Vector3(x,0.47,-2.13),Vector3(0.28,0.18,0.08),Finish.ENAMEL)
			for x: float in [-0.95,0.95]:
				for z: float in [-1.25,1.25]:
					a._landscape_cylinder(p+Vector3(x,0.28,z),0.31,0.16,RUBBER,10)
					var tire: MeshInstance3D = a.get_child(-1)
					tire.rotation.z = PI/2
	for base: Vector3 in [Vector3(-21,0,10),Vector3(0,0,-9),Vector3(19,0,-5)]:
		for i in 22:
			var p := base+Vector3(rng.randf_range(-1.5,1.5),rng.randf_range(0.15,1.0),rng.randf_range(-1.8,1.8))
			a._box(p,Vector3(0.45,0.24,rng.randf_range(1,3)), RUST if i%2 else Finish.ZINC,false,rng.randf_range(-0.5,0.5),rng.randf_range(0,PI))
		a._box(base+Vector3.UP*0.48,Vector3(2.7,0.96,3),RUBBER,true)
	for i in 18:
		var p := Vector3(-20 + (i%6)*7,0,[-2,4,14][i/6])
		a._pickup(["microwave","bin","cabinet","extinguisher","fridge","monitor"][i%6],p,rng.randf_range(-PI,PI))
