extends RefCounted

static func material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	return mat


static func piece(parent: Node3D, mesh: Mesh, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.scale = size
	parent.add_child(node)
	return node


static func box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	return piece(parent, BoxMesh.new(), at, size, mat)


static func orb(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	return piece(parent, _unit_sphere(), at, size, material(color))


static func _unit_sphere() -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 14
	sphere.rings = 8
	return sphere


static func cone(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.0
	cone_mesh.height = 1.0
	return piece(parent, cone_mesh, at, size, material(color))


static func hazard(mode: int) -> Node3D:
	var root := Node3D.new()
	var dark := Color("211c31")
	var silver := Color("d2e8f3")
	match mode:
		0:
			orb(root,Vector3.ZERO,Vector3(1.5,1.25,2.6),Color("397b80"))
			orb(root,Vector3(0,-0.24,-0.44),Vector3(1.36,0.68,1.78),Color("e44832"))
			cone(root,Vector3(0,0.55,0.05),Vector3(0.18,0.72,0.85),dark)
			cone(root,Vector3(0,0,1.4),Vector3(0.22,1.25,1.1),Color("cb503b")).rotation.x = PI/2
			for side: int in [-1,1]:
				orb(root,Vector3(side*0.51,0.19,-0.78),Vector3.ONE*0.30,Color.GOLD)
				orb(root,Vector3(side*0.60,0.19,-0.85),Vector3.ONE*0.14,dark)
				for i in 4:
					cone(root,Vector3(side*(0.23+i*0.09),-0.17,-1.22+i*0.10),Vector3.ONE*0.19,Color.WHITE).rotation.z = PI
		2:
			var ball := orb(root,Vector3.UP*2.1,Vector3.ONE*4.2,silver)
			var mirrors := ShaderMaterial.new()
			mirrors.shader = preload("res://remake/focus_mirrors.gdshader")
			ball.material_override = mirrors
		3:
			cone(root,Vector3.UP*1.32,Vector3(1.9,2.65,1.48),dark)
			orb(root,Vector3(0,2.44,0),Vector3(1.14,1.20,0.94),dark)
			orb(root,Vector3(0,2.4,-0.38),Vector3(0.75,0.78,0.41),Color("e3ddc8"))
			for side: int in [-1,1]:
				orb(root,Vector3(side*0.16,2.46,-0.56),Vector3(0.17,0.21,0.10),dark)
			box(root,Vector3(0.86,1.55,-0.2),Vector3(0.09,3.1,0.09),material(Color.SADDLE_BROWN))
			cone(root,Vector3(0.36,2.92,-0.2),Vector3(0.17,1.19,0.39),silver).rotation.z = 1.79
		4:
			var skin := Color("b86d48")
			var trunks := Color("173d8a")
			orb(root,Vector3.UP*1.49,Vector3(1.12,1.16,0.75),skin)
			orb(root,Vector3.UP*2.34,Vector3(0.64,0.74,0.66),skin)
			box(root,Vector3.UP*0.99,Vector3(0.92,0.49,0.65),material(trunks))
			for side: int in [-1,1]:
				orb(root,Vector3(side*0.28,0.55,0),Vector3(0.38,0.85,0.42),skin)
				box(root,Vector3(side*0.28,0.18,-0.10),Vector3(0.40,0.35,0.64),material(dark))
				orb(root,Vector3(side*0.59,1.63,-0.14),Vector3(0.42,0.58,0.5),skin)
				var glove := orb(root,Vector3(side*0.55,1.75,-0.52),Vector3.ONE*0.62,Color.CRIMSON)
				if side == 1:
					glove.name = "Jab"
		5:
			_crawling_baby(root, material(dark))
	return root


static func _crawling_baby(root: Node3D, dark: Material) -> void:
	var skin := material(Color("eba77e"))
	var diaper := material(Color("f4f2dd"))
	var trim := material(Color("8dd4e0"))
	var pacifier := material(Color.TURQUOISE)
	# Keep each original part's pose and scale so the boss uses the same hitboxes.
	box(root, Vector3(0, 0.96, -0.05), Vector3(1.27, 1.15, 1.72), skin).name = "Torso"
	box(root, Vector3(0, 0.85, 0.63), Vector3(1.38, 1.04, 1.05), diaper).name = "Diaper"
	var head := box(root, Vector3(0, 1.51, -0.91), Vector3(1.21, 1.24, 1.07), skin)
	head.name = "Head"
	(head.mesh as BoxMesh).size = Vector3(1, 0.9, 0.82)
	box(head, Vector3(0.02, 0.46, -0.15), Vector3(0.24, 0.09, 0.21), dark)
	box(root, Vector3(0, 1.51, -1.43), Vector3(0.18, 0.17, 0.18), skin).name = "Nose"
	var soother := box(root, Vector3(0, 1.28, -1.42), Vector3(0.36, 0.21, 0.13), pacifier)
	soother.name = "Pacifier"
	box(soother, Vector3(0, 0, -0.53), Vector3(0.40, 0.46, 0.3), trim)
	var tabs: Array[MeshInstance3D] = []
	for side: int in [-1, 1]:
		var eye := box(root, Vector3(side * 0.23, 1.69, -1.38), Vector3(0.11, 0.15, 0.09), diaper)
		(eye.mesh as BoxMesh).size.x = 1.75
		box(eye, Vector3(-side * 0.10, -0.03, -0.5), Vector3(0.78, 0.74, 0.2), dark)
		tabs.append(box(root, Vector3(side * 0.63, 0.91, 0.49), Vector3(0.09, 0.17, 0.31), trim))
		for front: int in [-1, 1]:
			var limb := box(root, Vector3(side * 0.5, 0.38, front * 0.83), Vector3(0.46, 0.74, 0.63), skin)
			limb.set_meta("rest_z", limb.position.z)
			limb.set_meta("crawl_phase", PI if front == side else 0)
	var sphere := _unit_sphere()
	for part: MeshInstance3D in root.get_children():
		if part not in tabs:
			part.set_meta("collision_mesh", sphere)
