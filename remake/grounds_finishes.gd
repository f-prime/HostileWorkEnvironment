extends RefCounted
## Molded colors shared by the yard, facade, roof and moving vehicle sections.
const LAWN := Color("8daa75")
const CAST := Color("ccbeab")
const FELT := Color("626479")
const LEAVES := Color("538968")
const BOARD := Color("a07958")
const ENAMEL := Color("b26877")
const ZINC := Color("a3b5bf")
const MARK := Color("eed69d")
const GLASS := Color("607f94")
const FINISHES := [LAWN, CAST, FELT, LEAVES, BOARD, ENAMEL, ZINC, MARK, GLASS]
static var cache := {}

static func material(color: Color) -> StandardMaterial3D:
	if not cache.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.52 if color == GLASS else 0.86
		mat.metallic = 0.08 if color == ZINC else 0.0
		cache[color] = mat
	return cache[color]
