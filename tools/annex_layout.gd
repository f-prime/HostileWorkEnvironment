extends RefCounted
## Shared layout rules for The Atrium plan and the walk-around editor.

const Arena = preload("res://remake/office_arena.gd")

const TYPES := {
	"workstation": "Workstation", "combat_spawn": "Combat spawn", "filing_wall": "Static wall",
	"cubicle_panel": "Cubicle panel", "plant": "Plant", "table": "Table", "chair": "Chair",
	"copier": "Copier", "water_cooler": "Water cooler", "couch": "Couch",
	"cabinet": "Cabinet", "lamp": "Lamp", "whiteboard": "Whiteboard", "bin": "Bin", "fridge": "Fridge",
}
const STRUCTURE_KINDS := ["wall", "rail", "parapet", "door", "gallery", "office roof", Arena.ANNEX_STAIR_KIND]
const EDITABLE_STRUCTURES := ["wall", "rail", "parapet", "gallery", "office roof", Arena.ANNEX_STAIR_KIND]
const GRID := 0.5


static func fixture_bounds(kind: String, at: Vector3, yaw: float) -> AABB:
	var local: AABB
	match kind:
		"workstation":
			local = AABB(Vector3(-0.75, 0.0, -0.83), Vector3(1.5, 1.7, 1.66))
		"combat_spawn":
			local = AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 1.7, 0.6))
		"filing_wall":
			local = AABB(Vector3(-0.09, 0.0, -1.25), Vector3(0.18, 1.7, 2.5))
		_:
			local = Arena.Catalog.assembly_bounds(kind, Arena.Catalog.component_ids(kind))
	return Transform3D(Basis(Vector3.UP, yaw), at) * local


static func structure_bounds(piece: Dictionary) -> AABB:
	var center: Vector3 = piece.position
	var size: Vector3 = piece.size
	if piece.kind == Arena.ANNEX_STAIR_KIND:
		# Stair size stores the signed run. Widen it to the fixed tread width so
		# selection boxes work for both x- and z-oriented runs.
		var run := Vector2(size.x, size.z)
		var across := run.normalized().orthogonal().abs() * (Arena.ANNEX_STAIR_WIDTH * 0.5)
		var half := run.abs() * 0.5 + across
		var extents := Vector3(half.x, Arena.SECOND_FLOOR_Y * 0.5, half.y)
		return AABB(center - extents, extents * 2.0)
	var half: Vector3 = size.abs() * 0.5
	return AABB(center - half, size.abs())


static func _overlap_bounds(kind: String, at: Vector3, yaw: float) -> AABB:
	# Ignore tiny touching tolerances, but never let a small prop collapse to a
	# negative-size AABB (AABB.intersects rejects those).
	var bounds: AABB = fixture_bounds(kind, at, yaw)
	var shrink := Vector3(minf(0.12, bounds.size.x * 0.4), 0.0,
		minf(0.12, bounds.size.z * 0.4))
	bounds.position += shrink
	bounds.size -= shrink * 2.0
	return bounds


static func placement_valid(at: Vector3, structure: Array) -> bool:
	var floor_y: float = at.y
	if floor_y > Arena.SECOND_FLOOR_Y * 0.5:
		return Arena.annex_on_gallery(Vector2(at.x, at.z), structure)
	return absf(at.x) < Arena.ANNEX_HALF_SIZE.x and absf(at.z) < Arena.ANNEX_HALF_SIZE.y


static func warnings(layout: Array, structure: Array, arena: RumbleArena = null, deep := false) -> PackedStringArray:
	var result := PackedStringArray()
	for i in layout.size():
		var entry: Dictionary = layout[i]
		var at: Vector3 = entry.get("position", Vector3.ZERO)
		if not at.is_finite():
			result.append("Fixture %d has an invalid position." % i)
			continue
		if at.y > 0.1 and not Arena.annex_on_gallery(Vector2(at.x, at.z), structure):
			result.append("Fixture %d (%s) is off the mezzanine deck." % [i, entry.get("kind", "?")])
		if str(entry.get("kind", "")) not in TYPES:
			result.append("Fixture %d has an unknown type." % i)
	for i in layout.size():
		var first: Dictionary = layout[i]
		if str(first.get("kind", "")) == "combat_spawn":
			continue
		var a: Vector3 = first.get("position", Vector3.ZERO)
		if not a.is_finite():
			continue
		var bounds_a: AABB = _overlap_bounds(str(first.get("kind", "")), a, float(first.get("yaw", 0.0)))
		for j in range(i):
			var second: Dictionary = layout[j]
			if str(second.get("kind", "")) == "combat_spawn":
				continue
			var b: Vector3 = second.get("position", Vector3.ZERO)
			if not b.is_finite() or absf(a.y - b.y) > 0.2:
				continue
			var bounds_b: AABB = _overlap_bounds(str(second.get("kind", "")), b, float(second.get("yaw", 0.0)))
			if bounds_a.intersects(bounds_b):
				result.append("Fixtures %d and %d overlap." % [i, j])
	for i in layout.size():
		var entry: Dictionary = layout[i]
		if str(entry.get("kind", "")) == "combat_spawn":
			continue
		var at: Vector3 = entry.get("position", Vector3.ZERO)
		if not at.is_finite():
			continue
		var fixture: AABB = _overlap_bounds(str(entry.get("kind", "")), at, float(entry.get("yaw", 0.0)))
		for piece: Dictionary in structure:
			if str(piece.get("kind", "")) not in ["wall", "rail", "parapet"]:
				continue
			var solid: AABB = structure_bounds(piece)
			var inset := Vector3(minf(0.04, solid.size.x * 0.3), 0.0,
				minf(0.04, solid.size.z * 0.3))
			solid.position += inset
			solid.size -= inset * 2.0
			if fixture.intersects(solid):
				result.append("Fixture %d (%s) intersects a wall or rail." % [i, entry.get("kind", "?")])
				break
	for piece: Dictionary in structure:
		if piece.kind != Arena.ANNEX_STAIR_KIND:
			continue
		var half: Vector2 = Vector2(piece.size.x, piece.size.z) * 0.5
		var center: Vector2 = Vector2(piece.position.x, piece.position.z)
		var top: Vector2 = center + half
		var bottom: Vector2 = center - half
		if not Arena.annex_on_gallery(top, structure):
			result.append("A stair no longer lands on the mezzanine deck.")
		if absf(bottom.x) > Arena.ANNEX_HALF_SIZE.x or absf(bottom.y) > Arena.ANNEX_HALF_SIZE.y:
			result.append("A stair foot is outside the building.")
	if deep and arena != null:
		if not arena.validate_navigation():
			result.append("One or more combat routes or stair chains are blocked.")
	return result
