extends SceneTree
## Verify the Atrium finish layers keep a gap, so the large floor slabs never z-fight.

const Arena = preload("res://remake/office_arena.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stone_bottom := Arena.ATRIUM_STONE_Y - Arena.ATRIUM_STONE_THICKNESS * 0.5
	var stone_top := Arena.ATRIUM_STONE_Y + Arena.ATRIUM_STONE_THICKNESS * 0.5
	var inlay_bottom := Arena.ATRIUM_INLAY_Y - Arena.ATRIUM_INLAY_THICKNESS * 0.5
	var inlay_top := Arena.ATRIUM_INLAY_Y + Arena.ATRIUM_INLAY_THICKNESS * 0.5
	var carpet_bottom := Arena.ATRIUM_CARPET_Y - Arena.ATRIUM_CARPET_THICKNESS * 0.5
	var carpet_top := Arena.ATRIUM_CARPET_Y + Arena.ATRIUM_CARPET_THICKNESS * 0.5
	var door_bottom := Arena.ATRIUM_DOOR_Y - Arena.ATRIUM_DOOR_THICKNESS * 0.5
	var door_top := Arena.ATRIUM_DOOR_Y + Arena.ATRIUM_DOOR_THICKNESS * 0.5
	check(stone_bottom >= 0.004, "stone slab clears the structural floor")
	check(carpet_bottom > 0.0, "carpet clears the structural floor")
	check(inlay_bottom - stone_top >= 0.001, "steel inlays float clear of the stone slab")
	check(door_bottom - carpet_top >= 0.003, "door thresholds clear the room carpet")
	check(maxf(inlay_top, door_top) < Arena.CONTACT_SHADOW_Y, "contact shadows stay above every finish")

	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var arena := Arena.new()
	arena.map_id = "annex"
	world.add_child(arena)
	await physics_frame
	# _ready() flushes the batching cache; rebuild it so the authored geometry can be inspected.
	arena._build_annex()
	var stone := _match(arena, Arena.ANNEX_STONE, func(size: Vector3, at: Vector3) -> bool:
		return size.x > 15.0 and size.z > 15.0)
	check(not stone.is_empty(), "the annex builds the atrium stone slab")
	if not stone.is_empty():
		check(absf(stone.origin.y - Arena.ATRIUM_STONE_Y) < 0.0005, "built slab uses the authored stone height")
		check(absf(stone.size.y - Arena.ATRIUM_STONE_THICKNESS) < 0.0005, "built slab uses the authored stone thickness")
	var inlay := _match(arena, Arena.ANNEX_STEEL, func(size: Vector3, at: Vector3) -> bool:
		return absf(at.x) > 9.5 and size.y < 0.02 and size.z > 15.0)
	check(not inlay.is_empty(), "steel inlays frame the atrium")
	if not inlay.is_empty():
		var top: float = inlay.origin.y + inlay.size.y * 0.5
		check(top < Arena.CONTACT_SHADOW_Y, "built inlay stays below the contact shadow layer")
	var door := _match(arena, Arena.ANNEX_STEEL, func(size: Vector3, at: Vector3) -> bool:
		return size.y < 0.02 and size.x < 5.0 and size.z < 5.0 and minf(size.x, size.z) > 0.4)
	check(not door.is_empty(), "the annex builds steel door thresholds")
	if not door.is_empty():
		var bottom: float = door.origin.y - door.size.y * 0.5
		check(bottom > Arena.ATRIUM_CARPET_Y + Arena.ATRIUM_CARPET_THICKNESS * 0.5, "built thresholds sit above the carpet")
	var carpet := _match(arena, Arena.BAY_CARPET, func(size: Vector3, at: Vector3) -> bool:
		return absf(absf(at.x) - 18.01) < 0.01 and size.x > 5.0)
	check(not carpet.is_empty(), "the annex builds side carpets")
	if not carpet.is_empty():
		var top: float = carpet.origin.y + carpet.size.y * 0.5
		check(top < Arena.ATRIUM_DOOR_Y - Arena.ATRIUM_DOOR_THICKNESS * 0.5, "built carpet ends below the thresholds")

	world.queue_free()
	await process_frame
	print("ATRIUM SURFACES: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)


func _match(arena: Node, color: Color, predicate: Callable) -> Dictionary:
	var batch: Array = arena._batches.get(color, [])
	for transform: Transform3D in batch:
		var size := transform.basis.get_scale()
		if predicate.call(size, transform.origin):
			return {"origin": transform.origin, "size": size}
	return {}


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
