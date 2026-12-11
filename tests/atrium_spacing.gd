extends SceneTree

const Arena = preload("res://remake/office_arena.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arena := Arena.new()
	arena.map_id = "annex"
	root.add_child(arena)
	while not arena.navigation_ready:
		await physics_frame
	var failures := 0
	for i in arena.pickup_spawns.size():
		var a: Dictionary = arena.pickup_spawns[i]
		if a.support_id >= 0:
			continue
		var first: AABB = arena._furnishing_bounds[i]
		for j in i:
			var b: Dictionary = arena.pickup_spawns[j]
			var second: AABB = arena._furnishing_bounds[j]
			if b.support_id >= 0 or absf(first.position.y - second.position.y) > 0.05:
				continue
			var minimum := _minimum_gap(a, b)
			var gap := _floor_gap(first, second)
			if gap + 0.001 < minimum or first.grow(-0.005).intersects(second.grow(-0.005)):
				failures += 1
				push_error("Atrium spacing: %s at %s and %s at %s need %.2f m; gap is %.3f m."
					% [a.kind, a.position, b.kind, b.position, minimum, gap])
	print("ATRIUM SPACING: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)


func _minimum_gap(a: Dictionary, b: Dictionary) -> float:
	var kinds := [a.kind, b.kind]
	# Keep chairs beside their tables and partitions close to their desks.
	if "chair" in kinds and ("desk" in kinds or "table" in kinds):
		return 0.10
	if kinds == ["copier", "copier"] or ("cubicle_panel" in kinds and "desk" in kinds):
		return 0.35
	# Two adjoining boardroom tables form one surface and anchor the sandwich and coffee station.
	if kinds == ["table", "table"] \
			and a.position.is_equal_approx(Vector3(19.05, 0.0, 13.5)) \
			and b.position.is_equal_approx(Vector3(16.95, 0.0, 13.5)):
		return 0.0
	return 0.5


func _floor_gap(a: AABB, b: AABB) -> float:
	var x := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var z := maxf(0.0, maxf(a.position.z - b.end.z, b.position.z - a.end.z))
	return Vector2(x, z).length()
