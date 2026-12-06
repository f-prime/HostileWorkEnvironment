extends SceneTree
## Cosmetic killstreak feedback: paper-plane scale, blast, and HR burn visuals.

const GameScene = preload("res://remake/Rumble.tscn")

var game: Node
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = GameScene.instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game._add_human(1, "Test Employee")
	game._begin_round()
	game._enter_match()
	await process_frame
	game.phase = "running"
	var player = game.actors[1]
	check(game.effects.has_method("plane_blast"), "effects expose a dedicated paper-plane explosion")
	check(game.effects.has_method("plane_trail"), "effects expose a paper-plane trail puff")
	check(game.effects.has_method("fire_burst"), "effects expose an HR flame burst")
	var plane = game._spawn_plane(1, Vector3(0, 30, 0), 0.0, 0.0, false)
	check(is_instance_valid(plane), "client-side plane replica is created")
	check(plane._model != null and plane._model.scale.x >= 2.0, "paper plane is scaled up for visibility")
	check(plane._beacon != null and plane._beacon.light_energy > 0.0, "paper plane carries a visible beacon")
	plane.queue_free()
	game.planes.erase(1)
	var before: int = game.effects.get_child_count()
	game.combat_event("burst", 1, 0, Vector3(0, 2, 0), "plane_grenade")
	check(game.effects.get_child_count() > before, "plane detonation spawns the fireball and debris")
	check(not player._burn_visual or not player._burn_visual.visible, "employees start unburned")
	player.set_burning(true)
	check(player._burn_visual != null and player._burn_visual.is_visible_in_tree(), "burning attaches visible flames")
	player.set_burning(false)
	check(not player._burn_visual.visible, "flames clear when the burn ends")
	check(game.effects.has_method("tracer") and game.effects.has_method("muzzle_flash"), "effects expose M16 tracers and muzzle flashes")
	var muzzle: Vector3 = player.muzzle_point()
	check(muzzle.is_finite(), "muzzle point resolves for tracers")
	var shot_before: int = game.effects.get_child_count()
	game.combat_event("rifle_fire", 1, -1, Vector3(0, 1.4, -6), "m16")
	check(game.effects.get_child_count() > shot_before, "M16 fire draws a tracer and muzzle flash")
	game.burn_effects[player.actor_id] = [{"attacker": -1, "remaining": 4.0, "tick": 1.0, "ticks": 0}]
	check(is_equal_approx(game._burn_remaining(player.actor_id), 4.0), "burn timer is available for the HUD")
	var rows: Array = game._snapshot().actors
	var row: Dictionary = rows[rows.map(func(person): return person.id).find(player.actor_id)]
	check(is_equal_approx(float(row.get("burn", 0.0)), 4.0), "snapshot replicates the burn timer")
	game.burn_effects.erase(player.actor_id)
	player.set_burning(false)
	game.leave_session()
	game.queue_free()
	await process_frame
	print("KILLSTREAK VISUALS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
