extends Node3D
## Owns sessions and the authoritative match. Models and cosmetics never decide hits.

const Arena = preload("res://remake/office_arena.gd")
const Actor = preload("res://remake/rumble_actor.gd")
const Pickup = preload("res://remake/rumble_pickup.gd")
const Catalog = preload("res://remake/weapon_catalog.gd")
const Shot = preload("res://remake/rumble_projectile.gd")
const Bot = preload("res://remake/rumble_bot.gd")
const PaperPlane = preload("res://remake/rumble_paper_plane.gd")
const Interface = preload("res://remake/rumble_ui.gd")
const Effects = preload("res://remake/rumble_effects.gd")
const RoofAccess = preload("res://remake/roof_access.gd")
const Minion = preload("res://remake/rumble_minion.gd")
const FloorManager = preload("res://remake/rumble_floor_manager.gd")
const LoadoutRules = preload("res://remake/loadouts.gd")
const Personnel = preload("res://remake/personnel.gd")
const ArenaBallot = preload("res://remake/arena_ballot.gd")
const CustomMapLibrary = preload("res://remake/custom_map_library.gd")
const StudioSplash = preload("res://remake/studio_splash.gd")
const PROTOCOL := 48
const KO_POINTS := 100
const ASSIST_POINTS := 25
const ASSIST_DAMAGE := 40.0
const COFFEE_SECONDS := 30.0
const RIFLE_RECOVERY := 0.16
const SalvageCrane = preload("res://remake/salvage_crane.gd")
var crane: SalvageCrane
const DESK_GRENADE_SECONDS := DeskSupplies.RESET_SECONDS
const DESK_GRENADE_REACH := 2.4
const FOOD_POISON_SECONDS := 5.0
const FOOD_POISON_PER_SECOND := 4.0
const CHAT_LIMIT := 40
const MESSAGE_LENGTH := 240
const POWER_TOOLS := ["chainsaw", "leaf_blower"]
const GUST_RANGE := 9.0
const Segway = preload("res://remake/segway.gd")
var segway := Segway.new()
const GRAPPLE_REACH := 1.5
const PICKUP_REACH := 3.4
const PICKUP_ASSIST_ANGLE := 22.0
var _pickup_search := SphereShape3D.new()
var _mirror_sphere := SphereShape3D.new()
const GRAPPLE_BREAK_DISTANCE := 2.1
const RPG_BLAST_RADIUS := 8.0
const RPG_FULL_DAMAGE_RADIUS := 2.0
const RPG_BLAST_DAMAGE := 110.0
## Throwing a monitor component deploys a walking CRT instead of a projectile.
const MINION_KIND := "monitor"
## Most CRT bots in the office at once; a monitor throw past the cap fires a normal piece.
const MAX_MINIONS := 4
## Chance that an NPC employee's throw or shove actually lands on a CRT bot.
const NPC_MINION_HIT_CHANCE := 0.5
const MIN_ENTITIES := 5
const SETUP_SECONDS := 45.0
const MAX_EMPLOYEES := 12
const PORT := 7777
const SNAPSHOT_FRAGMENT_BYTES := 960
const SNAPSHOT_PARITY_HEADER_BYTES := 2
const SNAPSHOT_PARITY_PACKET_BYTES := SNAPSHOT_FRAGMENT_BYTES + SNAPSHOT_PARITY_HEADER_BYTES
const ROUND_SECONDS := 240.0
const KILLSTREAK_PLANE := 3
const KILLSTREAK_RADAR := 6
const KILLSTREAK_HR := 9
const KILLSTREAK_RIFLE := 12
const PLANE_SECONDS := 20.0
const PLANE_BLAST_RADIUS := 5.0
const PLANE_BLAST_DAMAGE := 100.0
const RADAR_SECONDS := 36.0
const RADAR_PING_INTERVAL := 4.0
const HR_BURN_SECONDS := 10.0
const HR_BURN_TICKS := 10
const RIFLE_ROUNDS := 60
const RIFLE_DAMAGE := 50.0
const HEAD_HIT_DAMAGE_SCALE := 1.5
const LIMB_HIT_DAMAGE_SCALE := 0.75
## Attack must be held this long before a throw starts charging. Shorter taps
## throw one normal piece immediately, so rapid clicks never build power.
const THROW_HOLD_DELAY := 0.15
const BOT_THROW_SPREAD := deg_to_rad(6.0)
const ONLINE_BOT_ACCURACY := 0.8
const BOT_NAMES := ["Pat from Payroll", "The Intern", "Reply All", "Lunch Thief", "Middle Management", "HR Representative", "Last-Minute Larry"]

var arena: RumbleArena
var map_id := "office"
var next_map := ""
var map_votes: Dictionary = {}
var _custom_maps: Dictionary = {}
var local_personnel := Personnel.clean(null)
var roof: RoofAccess
var active_round_play := 0.0
var actors: Dictionary = {}
var pickups: Dictionary = {}
var projectiles: Dictionary = {}
var planes: Dictionary = {}
var minions: Dictionary = {}
## Server-owned janitor who sweeps up dropped furniture and spent debris.
var floor_manager
## Actor ID -> upgrades purchased for this round.
var loadouts: Dictionary = {}
var desk_slots: Dictionary = {}
const DeskSupplies = preload("res://remake/desk_supplies.gd")
var desk_kits: Dictionary = {}
var desk_blast_returns: Dictionary[int, float] = {}
var desk_blast_props: Dictionary[int, PackedInt32Array] = {}
var desk_smoke_until := 0.0
var desk_fire_until := 0.0
var desk_input_clock := 0.0
const WorkstationView = preload("res://remake/workstation_view.gd")
var desk_view: WorkstationView
var wait_for_desk_keys := false
var chat_history: Array = []
var chat_ready: Dictionary = {}
var minion_serial := 0
var minion_batch_serial := 0
## Smoke Break drop chance; tests pin it to 0 or 1.
var vape_drop_chance := LoadoutRules.VAPE_DROP_CHANCE
var brains: Dictionary = {}
var commands: Dictionary = {}
var command_times: Dictionary = {}
var charge_starts: Dictionary = {}
var buffered_taps: Dictionary = {}
var attack_ready: Dictionary = {}
var killstreaks: Dictionary = {}
var burn_effects: Dictionary = {}
var pickup_returns: Dictionary = {}
var pending_peers: Dictionary = {}
var ui: RumbleUI
const TouchControls = preload("res://remake/touch_controls.gd")
var touch: TouchControls
var menu: SessionMenu
var audio: GameAudio
@onready var music := get_node_or_null("Music") as AudioStreamPlayer
var effects: RumbleEffects
var lobby_camera: Camera3D
var lobby_caster: Node3D
var private_session := false
var private_bot_difficulty: int = Bot.Difficulty.NORMAL
var phase := "lobby":
	set(value):
		if phase == value:
			return
		if phase == "setup":
			if value == "running" and multiplayer.is_server():
				for kit: DeskSupplies in desk_kits.values():
					kit.finish_grenades()
				for id: int in desk_kits:
					_convert_desk_grenades(desk_kits[id], desk_slots[id])
			for kit: DeskSupplies in desk_kits.values():
				kit.free()
			desk_kits.clear()
			if desk_view:
				wait_for_desk_keys = value == "running"
				desk_view.stop()
			for id: int in desk_slots:
				actors[id].leave_workstation(arena.workstation_chairs[desk_slots[id]])
			desk_slots.clear()
			commands.clear()
			if ui:
				ui.close_desktop()
				if value == "running" and not menu.is_open and DisplayServer.get_name() != "headless":
					_capture_play_pointer()
		phase = value
		if value == "running" and multiplayer.is_server():
			for prop: RumblePickup in pickups.values():
				if not prop.dynamic_drop and Catalog.FOOD.has(prop.kind):
					_restore_supply(prop, true)
		if music and not dedicated and DisplayServer.get_name() != "headless":
			if value in ["setup", "running", "overtime"]:
				if not music.playing:
					music.play()
			else:
				music.stop()
var remaining := 0.0
var round_number := 0
var dedicated := false
var connecting := false
var connection_deadline := 0.0
var projectile_serial := 0
var snapshot_clock := 0.0
var input_clock := 0.0
var input_tick := 0
var last_sent_input: Dictionary = {}
var local_pose_frame := -1
var local_yaw := 0.0
var local_pitch := 0.0
var _browser_mouse := preload("res://remake/browser_mouse_look.gd").new()
var local_charge := -1.0
## Start time of a throw press that has not yet become a charge.
var local_hold_start := -1.0
var local_radar_pings: Array[Vector3] = []
var local_radar_until := 0.0
var local_radar_seq := 0
var local_throw_ready := 0.0
var last_jump_tick := -100
var local_release_serial := 0
var release_previews: Dictionary = {}
var minimap_clock := 0.0
var hovered: RumblePickup
var hovered_book := ""
var next_event := 42.0
var event_remaining := 0.0
var event_name := ""
var supply_warning := false
var match_duration := ROUND_SECONDS
var listen_port := PORT
var web_port := 0
const PublicServerPeer = preload("res://remake/public_server_peer.gd")
var footsteps := 0.0
var last_second := -1
var remote_targets: Dictionary = {}
var held_bodies: Dictionary = {}
var hold_lift: Dictionary = {}
var hovered_piece: RumbleProjectile
var sprint_latched := false
var snapshot_serial := 0
var sent_supplies: Dictionary = {}
var last_snapshot := -1
var snapshot_parts: Dictionary = {}
var _punch_shape := CapsuleShape3D.new()


func _ready() -> void:
	_punch_shape.radius = RumbleActor.PUNCH_ARM_RADIUS
	_punch_shape.height = RumbleActor.PUNCH_ARM_LENGTH
	_register_inputs()
	if music and music.stream is AudioStreamMP3:
		(music.stream as AudioStreamMP3).loop = true
	# This game is a server-authoritative star, never a client-to-client relay.
	(multiplayer as SceneMultiplayer).server_relay = false
	var args := OS.get_cmdline_user_args()
	dedicated = "--dedicated-server" in args
	var join_address := ""
	for arg in args:
		if arg.begins_with("--port="):
			listen_port = clampi(arg.get_slice("=", 1).to_int(), 1024, 65535)
		elif arg.begins_with("--web-port="):
			web_port = clampi(arg.get_slice("=", 1).to_int(), 1024, 65535)
		elif arg.begins_with("--join="):
			join_address = arg.trim_prefix("--join=")
	if dedicated:
		_custom_maps = CustomMapLibrary.load_server_library()
	var start_map := "office"
	if "--focus-group" in args:
		start_map = "focus_group"
	elif "--junkyard" in args:
		start_map = "junkyard"
	elif "--atrium" in args or "--annex" in args:
		start_map = "annex"
	_build_arena(start_map)
	add_child(segway)
	roof = RoofAccess.new()
	roof.game = self
	roof.arena = arena
	add_child(roof)
	roof.visible = map_id == "office"
	effects = Effects.new()
	effects.add_to_group("rumble_effects")
	add_child(effects)
	audio = preload("res://scripts/audio/game_audio.gd").new()
	add_child(audio)
	if DisplayServer.get_name() == "headless":
		audio.playback_enabled = false
	lobby_camera = Camera3D.new()
	lobby_camera.position = Vector3(-7.8, 1.32, -12.65)
	lobby_camera.fov = 47
	add_child(lobby_camera)
	lobby_camera.look_at(Vector3(-6.88, 0.77, -15.14))
	lobby_camera.make_current()
	if not dedicated:
		# Silent title vignette: an orphaned caster rocks on the carpet. The
		# mesh belongs to the lobby only and never becomes networked debris.
		var base := Catalog.make_component_model("chair", "base", false)
		var wheel := base.get_node("Caster") as MeshInstance3D
		base.remove_child(wheel)
		base.free()
		lobby_caster = Node3D.new()
		add_child(lobby_caster)
		lobby_caster.position = Vector3(-7.03, 0.073, -14.18)
		lobby_caster.add_child(wheel)
		wheel.position = Vector3.ZERO
		ui = Interface.new()
		add_child(ui)
		ui.set_custom_maps(_custom_map_names())
		menu = preload("res://scripts/ui/session_menu.gd").new()
		menu.hide_lobby_shortcut = true
		menu.touch_pointer = TouchControls.supported()
		add_child(menu)
		menu.leave_requested.connect(leave_session)
		menu.open_changed.connect(_menu_changed)
		desk_view = WorkstationView.new()
		desk_view.ui = ui
		desk_view.menu = menu
		add_child(desk_view)
		if menu.touch_pointer:
			var layer := CanvasLayer.new()
			layer.layer = 80
			add_child(layer)
			touch = TouchControls.new()
			touch.hold_delay = THROW_HOLD_DELAY
			layer.add_child(touch)
			desk_view.touch = touch
			touch.action.connect(_touch_action)
			touch.look.connect(_touch_look)
			touch.tapped.connect(_touch_tap)
			touch.interrupted.connect(_cancel_touch)
		desk_view.prop_action.connect(func(action: String, index: int) -> void:
			_send_action(action, {"index": index, "round": round_number, "desk_y": desk_view.yaw, "desk_p": desk_view.pitch,
				"peek": desk_view.peeking(), "lean": desk_view.leaning()}))
		ui.name_input.text = menu.player_name
		ui.join_requested.connect(join_game)
		ui.private_session_requested.connect(_open_private_options)
		menu.private_options_requested.connect(_open_private_options)
		menu.private_options_applied.connect(_apply_private_options)
		ui.map_editor_requested.connect(_open_map_editor)
		ui.leave_requested.connect(leave_session)
		ui.settings_requested.connect(menu.open_menu.bind(true))
		ui.lobby_personnel_opened.connect(func(open: bool) -> void: menu.set_process_input(not open))
		ui.purchase_requested.connect(func(kind: String, buy: bool) -> void:
			_send_action("purchase", {"kind": kind, "buy": buy, "round": round_number}))
		ui.chat_requested.connect(func(text: String) -> void:
			_send_action("chat", {"text": text, "round": round_number}))
		local_personnel = Personnel.load_profile()
		ui.set_personnel(local_personnel)
		ui.personnel_changed.connect(_save_personnel)
		ui.map_vote_requested.connect(func(option: String) -> void:
			_send_action("map_vote", {"option": option, "round": round_number}))
		ui.show_lobby()
		if DisplayServer.get_name() != "headless" and "--skip-studio" not in args and join_address.is_empty():
			var splash := StudioSplash.new()
			ui.hide()
			menu.set_process_input(false)
			splash.finished.connect(func() -> void:
				menu.set_process_input(true)
				ui.show()
				ui.show_lobby())
			add_child(splash)
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_left)
	multiplayer.connected_to_server.connect(func() -> void:
		register_employee.rpc_id(1, PROTOCOL, _nickname(), local_personnel))
	multiplayer.connection_failed.connect(func() -> void: leave_session("Could not connect to the server. Please try again."))
	multiplayer.server_disconnected.connect(func() -> void: leave_session("Disconnected from the server. Please try again."))
	if dedicated:
		call_deferred("_start_dedicated_server")
	elif not join_address.is_empty():
		call_deferred("join_game", join_address)


func _build_arena(id: String) -> void:
	map_id = id
	arena = Arena.new()
	arena.name = "Arena"
	arena.map_id = id
	if _custom_maps.has(id):
		arena.custom_map = _custom_maps[id].duplicate(true)
	add_child(arena)
	if id == "junkyard":
		crane = SalvageCrane.new()
		crane.game = self
		arena.add_child(crane)
	for index in arena.pickup_spawns.size():
		var entry: Dictionary = arena.pickup_spawns[index]
		var prop := Pickup.new()
		if dedicated:
			prop.simulation_enabled = false
		prop.pickup_id = index
		prop.kind = entry.kind
		prop.position = entry.position
		prop.home_position = prop.position
		prop.set_meta("home_pose", Transform3D(Basis(Vector3.UP, float(entry.yaw)), prop.position))
		prop.support_id = int(entry.get("support_id", -1))
		prop.set_meta("home_support", prop.support_id)
		if entry.has("coffee_maker"):
			prop.set_meta("coffee_maker", int(entry.coffee_maker))
		prop.rotation.y = float(entry.yaw)
		prop.name = "Supply%d" % index
		add_child(prop)
		if Catalog.FOOD.has(prop.kind) or (arena.focus and arena.focus.stage_supplies.has(index)):
			prop.set_available(false)
		pickups[index] = prop
		arena.track_pickup(prop)
	pickup_serial = arena.pickup_spawns.size()


func _switch_arena(id: String) -> void:
	if id == map_id or not ArenaBallot.available_maps(_custom_map_names()).has(id):
		return
	if phase == "setup":
		phase = "results"
	_clear_desk_grenades()
	roof.reset()
	segway.park(actors, true)
	for holder: int in held_bodies.keys():
		_release_hold(holder, false)
	_clear_drops()
	hovered = null
	for prop: RumblePickup in pickups.values():
		prop.free()
	pickups.clear()
	pickup_returns.clear()
	sent_supplies.clear()
	remote_targets.clear()
	if crane:
		crane.exit_seat()
		crane = null
	arena.free()
	_build_arena(id)
	roof.arena = arena
	roof.visible = id == "office"


func _save_personnel(choices: PackedByteArray) -> void:
	local_personnel = Personnel.clean(choices)
	ui.set_personnel(local_personnel, Personnel.save_profile(local_personnel) == OK)
	if phase == "setup":
		_send_action("personnel", {"choices": local_personnel, "round": round_number})


func _register_inputs() -> void:
	var keys := {"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D, "jump": KEY_SPACE, "sprint": KEY_SHIFT, "interact": KEY_E, "slide": KEY_CTRL, "shove": KEY_F, "scoreboard": KEY_TAB, "place_shield": KEY_R}
	for action: String in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var event := InputEventKey.new()
		event.physical_keycode = keys[action]
		InputMap.action_add_event(action, event)
	for action: String in ["attack", "charged_throw"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT if action == "attack" else MOUSE_BUTTON_RIGHT
		InputMap.action_add_event(action, event)
	# B is the slide action during play; reserve Start for session controls.
	for event in InputMap.action_get_events("ui_cancel"):
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			InputMap.action_erase_event("ui_cancel", event)
	var menu_button := InputEventJoypadButton.new()
	menu_button.button_index = JOY_BUTTON_START
	InputMap.action_add_event("ui_cancel", menu_button)
	# Godot 4.7 ships ui_accept without a controller button; A presses menu buttons.
	var has_accept := false
	for event in InputMap.action_get_events("ui_accept"):
		has_accept = has_accept or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A)
	if not has_accept:
		var accept := InputEventJoypadButton.new()
		accept.button_index = JOY_BUTTON_A
		InputMap.action_add_event("ui_accept", accept)


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


func _nickname() -> String:
	return ui.name_input.text.strip_edges().left(20) if ui and not ui.name_input.text.strip_edges().is_empty() else "New Employee"


func _open_private_options() -> void:
	if not private_session and (phase != "lobby" or connecting):
		return
	if not private_session:
		_custom_maps = CustomMapLibrary.load_server_library()
	menu.open_private_options(ArenaBallot.available_maps(_custom_map_names()), map_id,
		brains.size() if private_session else 0, BOT_NAMES.size(), private_bot_difficulty)


func _apply_private_options(destination: String, bots: int, restart: bool, difficulty: int = Bot.Difficulty.NORMAL) -> void:
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer or connecting or (not private_session and phase != "lobby"):
		return
	if restart:
		destination = map_id
	if not ArenaBallot.available_maps(_custom_map_names()).has(destination):
		return
	if not private_session:
		menu.remember_player_name(ui.name_input.text)
	private_bot_difficulty = clampi(difficulty, Bot.Difficulty.EASY, Bot.Difficulty.HARD)
	if not private_session or destination != map_id or restart:
		private_session = true
		_switch_arena(destination)
		_reset_round_world()
		for id: int in actors.keys():
			_remove_actor(id)
		phase = "running"
		remaining = 0.0
		map_votes.clear()
		next_map = ""
		_spawn_round_tools()
		_spawn_actor(1, _nickname(), false).set_personnel(local_personnel)
	_set_bot_count(clampi(bots, 0, BOT_NAMES.size()))
	for brain: RumbleBot in brains.values():
		brain.difficulty = private_bot_difficulty
	menu.set_private_session(true)
	_enter_match()
	menu.close_menu()


func _open_map_editor() -> void:
	if phase != "lobby" or connecting:
		return
	var error := get_tree().change_scene_to_file("res://tools/MapWorkshop.tscn")
	if error != OK:
		push_error("Unable to open map editor: %s" % error_string(error))


func _start_dedicated_server() -> void:
	if not dedicated or phase != "lobby":
		return
	var peer: MultiplayerPeer
	var error: Error
	if web_port:
		peer = PublicServerPeer.new()
		error = peer.listen(listen_port, web_port, MAX_EMPLOYEES)
	else:
		peer = ENetMultiplayerPeer.new()
		error = peer.create_server(listen_port, MAX_EMPLOYEES)
	if error != OK:
		push_error("Unable to start dedicated server on UDP %d: %s" % [listen_port, error_string(error)])
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	phase = "idle"
	print("Dedicated server ready on UDP %d" % listen_port)


func join_game(address: String = SessionMenu.DEFAULT_SERVER_ADDRESS) -> void:
	if phase != "lobby" or connecting:
		return
	var peer: MultiplayerPeer
	var error: Error
	if OS.has_feature("web") or address.begins_with("ws://") or address.begins_with("wss://"):
		peer = PublicServerPeer.web_client()
		if OS.has_feature("web"):
			var location = JavaScriptBridge.get_interface("window").location
			address = ("wss://" if location.protocol == "https:" else "ws://") + str(location.host) + "/game"
		error = peer.create_client(address)
	else:
		peer = ENetMultiplayerPeer.new()
		error = peer.create_client(address.strip_edges(), listen_port)
	if error != OK:
		ui.show_lobby("Unable to connect: %s" % error_string(error))
		return
	menu.remember_player_name(ui.name_input.text)
	multiplayer.multiplayer_peer = peer
	connecting = true
	connection_deadline = _now() + 12.0
	ui.set_connecting(true)


func leave_session(message: String = "") -> void:
	_clear_desk_grenades()
	segway.park(actors, true)
	roof.reset()
	for id: int in held_bodies.keys():
		_release_hold(id, false)
	var peer := multiplayer.multiplayer_peer
	if peer:
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	private_session = false
	private_bot_difficulty = Bot.Difficulty.NORMAL
	phase = "lobby"
	map_votes.clear()
	next_map = ""
	loadouts.clear()
	chat_history.clear()
	chat_ready.clear()
	connecting = false
	local_charge = -1.0
	local_hold_start = -1.0
	input_clock = 0.0
	input_tick = 0
	last_sent_input.clear()
	local_pose_frame = -1
	local_radar_pings.clear()
	local_radar_until = 0.0
	local_radar_seq += 1
	local_throw_ready = 0.0
	last_jump_tick = -100
	for id: int in release_previews.keys():
		_finish_preview(id)
	buffered_taps.clear()
	for actor: RumbleActor in actors.values():
		actor.free()
	actors.clear()
	for shot: RumbleProjectile in projectiles.values():
		shot.free()
	projectiles.clear()
	for plane: PaperPlane in planes.values():
		plane.free()
	planes.clear()
	for data: Dictionary in [brains, commands, command_times, charge_starts, attack_ready, pickup_returns, pending_peers, remote_targets, snapshot_parts]:
		data.clear()
	killstreaks.clear()
	burn_effects.clear()
	last_snapshot = -1
	snapshot_serial = 0
	sent_supplies.clear()
	_clear_drops()
	_clear_floor_manager()
	_switch_arena("office")
	_custom_maps.clear()
	pickup_serial = arena.pickup_spawns.size()
	arena.set_felled_mask(0)
	for prop: RumblePickup in pickups.values():
		_restore_supply(prop, true)
		prop.holder_id = 0
	if is_instance_valid(hovered):
		hovered.set_highlight(false)
	hovered = null
	audio.set_ambience(false)
	audio.stop_all()
	lobby_camera.make_current()
	if lobby_caster:
		lobby_caster.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if menu:
		menu.set_private_session(false)
		menu.set_match_active(false)
		ui.set_custom_maps({})
		ui.show_lobby(message)


func _exit_tree() -> void:
	if touch:
		Input.emulate_mouse_from_touch = true
	var peer := multiplayer.multiplayer_peer
	if peer:
		peer.close()


func _enter_match() -> void:
	connecting = false
	if dedicated:
		return
	ui.show_match()
	lobby_caster.hide()
	menu.set_match_active(true)
	if DisplayServer.get_name() != "headless" and not menu.is_open:
		_capture_play_pointer()
	audio.set_ambience(true)
	_update_local_ui(0.0)


func _peer_connected(id: int) -> void:
	pending_peers[id] = _now() + 12.0


@rpc("any_peer", "reliable")
func register_employee(version: int, nickname: String, choices := PackedByteArray()) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not pending_peers.has(id):
		return
	if version != PROTOCOL:
		reject_version.rpc_id(id)
		return
	pending_peers.erase(id)
	if actors.size() >= MAX_EMPLOYEES:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	_add_human(id, nickname.strip_edges().left(20))
	actors[id].set_personnel(choices)
	var baseline := _snapshot()
	baseline["chat"] = chat_history if phase == "setup" else []
	custom_map_catalog.rpc_id(id, _custom_maps)
	initial_state.rpc_id(id, baseline)
	_broadcast("announce", ["%s clocked in" % actors[id].nickname, "info"])


@rpc("authority", "reliable")
func reject_version() -> void:
	leave_session("Incompatible game build. Client and server versions must match.")


@rpc("authority", "reliable")
func custom_map_catalog(library: Dictionary) -> void:
	var validated: Dictionary = {}
	for map_id_variant: Variant in library:
		if not map_id_variant is String or not map_id_variant.begins_with("custom_"):
			continue
		var map_data: Variant = library[map_id_variant]
		if CustomMapLibrary.validate_map_data(map_data).is_empty():
			var entry: Dictionary = map_data.duplicate(true)
			entry["id"] = map_id_variant
			validated[map_id_variant] = entry
	_custom_maps = validated
	if ui:
		ui.set_custom_maps(_custom_map_names())


func _custom_map_names() -> Dictionary:
	var names := {}
	for map_id_variant: Variant in _custom_maps:
		var entry: Dictionary = _custom_maps[map_id_variant]
		names[map_id_variant] = str(entry.get("name", map_id_variant))
	return names


func _peer_left(id: int) -> void:
	if not multiplayer.is_server():
		return
	pending_peers.erase(id)
	if actors.has(id):
		_broadcast("announce", ["%s clocked out" % actors[id].nickname, "info"])
		_remove_actor(id)
		_balance_roster()
		if dedicated and actors.is_empty():
			phase = "idle"
			map_votes.clear()
			next_map = ""
			remaining = 0.0
			snapshot_clock = 0.0
			sent_supplies.clear()
			_reset_round_world()


func _add_human(id: int, nickname: String) -> void:
	if dedicated and phase == "idle":
		_begin_round()
	_spawn_actor(id, nickname, false)
	_balance_roster()


func _balance_roster() -> void:
	var humans := 0
	for id: int in actors:
		if id > 0:
			humans += 1
	var needed := maxi(0, MIN_ENTITIES - humans) if humans > 0 else 0
	_set_bot_count(needed)


func _set_bot_count(needed: int) -> void:
	for index in BOT_NAMES.size():
		var id := -index - 1
		if index >= needed and actors.has(id):
			if private_session:
				_recall_belongings(id)
			_remove_actor(id)
		elif index < needed and not actors.has(id):
			_spawn_actor(id, BOT_NAMES[index], true)


func _remove_actor(id: int) -> void:
	if phase == "setup":
		map_votes.erase(id)
	if desk_kits.has(id):
		desk_kits[id].free()
		desk_kits.erase(id)
	desk_slots.erase(id)
	chat_ready.erase(id)
	for prop: RumblePickup in pickups.values():
		if prop.wind_owner == id:
			prop.clear_wind()
	if segway.rider == id:
		segway.park(actors)
	for other: RumbleActor in actors.values():
		other.damage_credit.erase(id)
		if other._rig.gust_owner == id:
			other._rig.clear_gust()
	_end_grapple(id)
	if multiplayer.is_server() and roof.pilot == id:
		roof.dismount(false)
	_release_hold(id)
	for shot: RumbleProjectile in projectiles.values():
		if shot.owner_id == id:
			shot.arm(0, [])
			shot.armed = false
	if planes.has(id):
		_remove_plane(id)
	for minion: Minion in minions.values():
		if minion.owner_id == id:
			_destroy_minion(minion, 0)
	if actors.has(id):
		actors[id].free()
		actors.erase(id)
	for data: Dictionary in [brains, commands, command_times, charge_starts, attack_ready, remote_targets, killstreaks, burn_effects, loadouts]:
		data.erase(id)


func _spawn_actor(id: int, nickname: String, bot: bool) -> RumbleActor:
	var actor := Actor.new()
	actor.actor_id = id
	killstreaks[id] = _new_killstreak()
	actor.nickname = nickname if not nickname.is_empty() else "New Employee"
	actor.is_bot = bot
	actor.is_local = not dedicated and id == multiplayer.get_unique_id()
	actor.name = "Employee_%s" % str(id).replace("-", "Bot")
	add_child(actor)
	actors[id] = actor
	if phase == "setup" and multiplayer.is_server():
		_assign_desk(actor)
	elif phase != "setup":
		actor.reset_at(_safe_spawn(id))
	if phase in ["running", "overtime"]:
		actor.protected_until = _now() + 2.0
	if multiplayer.is_server() and not private_session and phase in ["running", "overtime"]:
		_give_starter(actor)
	if bot:
		var brain := Bot.new()
		brain.aim_spread_scale = bot_aim_spread_scale()
		brains[id] = brain
		if multiplayer.is_server():
			loadouts[id] = LoadoutRules.random_npc()
	if actor.is_local:
		local_yaw = actor.aim_yaw
		local_pitch = 0.0
	return actor


func _assign_desk(actor: RumbleActor) -> void:
	for slot in arena.workstation_chairs.size():
		if slot not in desk_slots.values():
			desk_slots[actor.actor_id] = slot
			var key: RumblePickup = pickups[arena.workstation_keyboards[slot]]
			var home: Transform3D = key.get_meta("home_pose")
			actor.sit_at_workstation(arena.workstation_chairs[slot], home.basis.get_euler().y)
			_make_desk_kit(actor.actor_id, slot)
			return


func _make_desk_kit(id: int, slot: int) -> DeskSupplies:
	var kit := DeskSupplies.new()
	if desk_kits.has(id):
		desk_kits[id].free()
	add_child(kit)
	var color_index := randi_range(0, DeskSupplies.STRAW_COLORS.size() - 1) if multiplayer.is_server() else 0
	kit.build(pickups[arena.workstation_keyboards[slot]], arena.workstation_chairs[slot], actors[id], color_index)
	desk_kits[id] = kit
	if multiplayer.is_server():
		kit.grenade_pop.connect(_desk_grenade.bind(id))
	if not dedicated:
		kit.thunk.connect(func(at: Vector3) -> void: audio.play_impact("plastic", at, 0.45))
	return kit


func _desk_grenade(kind: int, at: Vector3, id: int) -> void:
	if phase not in ["setup", "running", "overtime"]:
		return
	desk_smoke_until = _now() + DESK_GRENADE_SECONDS
	if kind == DeskSupplies.SMOKE_GRENADE:
		_broadcast("combat_event", ["desk_smoke", id, 0, at, ""])
		return
	desk_fire_until = desk_smoke_until
	_focus_blast(at,id,DESK_GRENADE_REACH,45)
	_broadcast("combat_event", ["desk_blast", id, 0, at, ""])
	var nearest := DESK_GRENADE_REACH
	var target := -1
	for slot: int in arena.workstation_desks.size():
		if phase == "setup" and slot not in desk_slots.values():
			continue
		var desk: RumblePickup = pickups[arena.workstation_desks[slot]]
		var center := desk.global_position + Vector3.UP * 0.65
		var distance := center.distance_to(at)
		if desk.available and distance < nearest and _line_clear(at, center):
			nearest = distance
			target = slot
	if target < 0:
		return
	var desk: RumblePickup = pickups[arena.workstation_desks[target]]
	desk.set_available(false)
	var cleared := PackedInt32Array()
	for prop: RumblePickup in pickups.values():
		if not prop.available or prop.holder_id != 0:
			continue
		if prop.support_id != desk.pickup_id and int(prop.get_meta("desk_grenade_slot", -1)) != target:
			continue
		var home: Transform3D = prop.get_meta("home_pose", prop.global_transform)
		if prop.global_position.distance_to(home.origin) > 0.9:
			continue
		_broadcast("combat_event", ["desk_scatter", id, 0, prop.global_position, prop.kind])
		prop.set_available(false)
		cleared.append(prop.pickup_id)
	desk_blast_props[target] = cleared
	for actor_id: int in desk_slots:
		if desk_slots[actor_id] == target and desk_kits.has(actor_id):
			desk_kits[actor_id].scatter(at)
	desk_blast_returns[target] = _now() + DESK_GRENADE_SECONDS


func _convert_desk_grenades(kit: DeskSupplies, slot: int) -> void:
	for index in [DeskSupplies.SMOKE_GRENADE, DeskSupplies.EXPLOSIVE_GRENADE]:
		if kit.modes[index] not in [DeskSupplies.ON_DESK, DeskSupplies.IN_HAND]:
			continue
		var kind: String = Catalog.DESK_GRENADES[index - DeskSupplies.SMOKE_GRENADE]
		var at := kit.rest_position(index)
		var pickup := _new_pickup(kind, Catalog.component_ids(kind), Transform3D(Basis.IDENTITY, at))
		pickup.set_meta("desk_grenade_slot", slot)


func _restore_blasted_desks(now: float) -> void:
	for slot: int in desk_blast_returns.keys():
		if desk_blast_returns[slot] > now:
			continue
		var desk: RumblePickup = pickups[arena.workstation_desks[slot]]
		if not _restore_supply(desk, phase == "setup"):
			# Once combat starts, give an employee time to move out of the footprint.
			desk_blast_returns[slot] = now + 0.25
			continue
		for pickup_id in desk_blast_props.get(slot, PackedInt32Array()):
			var prop: RumblePickup = pickups.get(pickup_id)
			if prop:
				_restore_supply(prop, true)
		desk_blast_props.erase(slot)
		desk_blast_returns.erase(slot)


func _clear_desk_grenades() -> void:
	desk_smoke_until = 0.0
	desk_fire_until = 0.0
	desk_blast_returns.clear()
	desk_blast_props.clear()
	arena.set_workstation_smoke(false, Vector3.ZERO)
	arena.set_office_fire(false)


func _desk_command(id: int, command: Dictionary) -> void:
	if command.get("round") != round_number or not desk_kits.has(id):
		return
	var y: Variant = command.get("desk_y")
	var p: Variant = command.get("desk_p")
	if not y is float or not p is float or not is_finite(y) or not is_finite(p):
		return
	var kit: DeskSupplies = desk_kits[id]
	kit.yaw = wrapf(y, -PI, PI)
	kit.pitch = clampf(p, -1.4, 1.4)
	if command.has("peek"):
		kit.want_peek = command.peek == true
	if command.has("lean"):
		kit.want_lean = command.lean == true


func _safe_spawn(id: int) -> Vector3:
	var sites := arena.focus.safe_sites() if arena.focus else arena.spawn_points
	var best: Vector3 = sites[posmod(id, sites.size())]
	var best_score := -INF
	for index in sites.size():
		var at: Vector3 = sites[(index + absi(id)) % sites.size()]
		var shape := CapsuleShape3D.new()
		shape.radius = 0.36
		shape.height = 1.7
		var clearance := PhysicsShapeQueryParameters3D.new()
		clearance.shape = shape
		clearance.transform.origin = at + Vector3.UP * 0.9
		clearance.collision_mask = 15
		if actors.has(id):
			clearance.exclude = actors[id].collision_rids()
		if not get_world_3d().direct_space_state.intersect_shape(clearance, 1).is_empty():
			continue
		var score := 100.0
		for other: RumbleActor in actors.values():
			if other.actor_id == id or other.health <= 0.0:
				continue
			var distance := at.distance_to(other.position)
			score = minf(score, distance)
			if distance < 15.0 and _line_clear(at + Vector3.UP, other.position + Vector3.UP):
				score -= 12.0
		if score > best_score:
			best = at
			best_score = score
	return best + Vector3.UP * 0.05


func _reset_round_world() -> void:
	if arena.focus:
		arena.focus.reset()
	if crane:
		crane.reset()
	_clear_desk_grenades()
	local_radar_pings.clear()
	local_radar_until = 0.0
	local_radar_seq += 1
	arena.set_felled_mask(0)
	segway.park(actors, true)
	local_throw_ready = 0.0
	local_charge = -1.0
	local_hold_start = -1.0
	last_jump_tick = -100
	for id: int in release_previews.keys():
		_finish_preview(id)
	buffered_taps.clear()
	for id: int in actors:
		_end_grapple(id)
	roof.reset()
	active_round_play = 0.0
	for id: int in held_bodies.keys():
		_release_hold(id, false)
	for id: int in planes.keys():
		_remove_plane(id)
	next_event = 42.0
	event_remaining = 0.0
	event_name = ""
	supply_warning = false
	for shot: RumbleProjectile in projectiles.values():
		shot.free()
	projectiles.clear()
	_clear_minions()
	_clear_floor_manager()
	for data: Dictionary in [charge_starts, attack_ready, pickup_returns]:
		data.clear()
	burn_effects.clear()
	for actor: RumbleActor in actors.values():
		actor.set_burning(false)
	_clear_drops()
	for prop: RumblePickup in pickups.values():
		_restore_supply(prop, true)


func _begin_round() -> void:
	var destination := next_map
	next_map = ""
	map_votes.clear()
	round_number += 1
	if not destination.is_empty():
		_switch_arena(destination)
	phase = "setup"
	desk_slots.clear()
	chat_history.clear()
	chat_ready.clear()
	loadouts.clear()
	for employee: RumbleActor in actors.values():
		employee.set_meta("munchies_until", 0.0)
	remaining = SETUP_SECONDS
	_reset_round_world()
	_spawn_round_tools()
	for actor: RumbleActor in actors.values():
		killstreaks[actor.actor_id] = _new_killstreak()
		actor.set_rifle_active(false)
		actor.score = 0
		actor.kills = 0
		actor.assists = 0
		actor.deaths = 0
		_assign_desk(actor)
		if actor.is_bot:
			loadouts[actor.actor_id] = LoadoutRules.random_npc()
		actor.set_weapon("")
		actor.set_meta("charging", false)
		if actor.is_local:
			local_pitch = 0.0
	_broadcast("announce", ["NEW QUARTER. SAME GRIEVANCES.", "info"])
	if ui:
		ui.show_match()
		if not menu.is_open and DisplayServer.get_name() != "headless":
			_capture_play_pointer()


func _spawn_round_tools() -> void:
	var location: Vector3 = arena.spawn_points.pick_random()
	_new_pickup("chainsaw", Catalog.component_ids("chainsaw"), Transform3D(Basis.IDENTITY, arena.power_tool_site("chainsaw")))
	var blower := _new_pickup("leaf_blower", Catalog.component_ids("leaf_blower"), Transform3D(Basis.IDENTITY, arena.power_tool_site("leaf_blower")))
	blower.gusts_left = Pickup.BLOWER_CAPACITY
	_new_pickup("rpg", Catalog.component_ids("rpg"), Transform3D(Basis.IDENTITY, location + Vector3.UP * 0.2))


func _capture_play_pointer() -> void:
	# Web joins and round changes run outside a trusted input callback.
	if OS.has_feature("web") and not touch:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if touch else Input.MOUSE_MODE_CAPTURED


func _update_touch() -> void:
	var mode := ""
	var actor: RumbleActor
	if phase in ["setup", "running", "overtime"] and not actors.is_empty():
		actor = actors.get(multiplayer.get_unique_id())
	if actor and not menu.is_open and get_window().has_focus():
		if phase == "setup" and desk_view.actor:
			mode = "screen" if desk_view.focused else "desk"
		elif phase in ["running", "overtime"] and actor.health > 0:
			mode = "play"
	var icons := {}
	if mode == "desk" and desk_view.kit and desk_view.kit.modes[DeskSupplies.STRAW] == DeskSupplies.IN_HAND:
		icons.interact = "drop"
	if mode == "play":
		icons.slide = "escape" if actor.grapple_holder else ("down" if actor.piloting else "crouch")
		var carrying := not actor.weapon_kind.is_empty()
		var free: bool = not actor.piloting and not actor.riding and not actor.grapple_holder and not actor.grapple_target
		touch.can_throw = free and carrying and not is_shielding(actor)
		if actor.grapple_target:
			icons.interact = "release"
		elif actor.riding or actor.piloting:
			icons.interact = "exit"
		elif free and (not roof.interaction(actor).is_empty() or segway.can_board(actor) or (crane and not crane.prompt(actor).is_empty())):
			icons.interact = "use"
		elif free and carrying:
			icons.interact = "swap" if is_instance_valid(hovered) or is_instance_valid(hovered_piece) else "drop"
		var carried := actor._rig.held_pickup
		if roof.pilot == actor.actor_id:
			icons.charged_throw = "secondary"
		elif free and is_shielding(actor):
			icons.place_shield = "place"
		elif free and is_instance_valid(carried) and carried.can_block():
			icons.charged_throw = "block"
		var streak := _get_killstreak(actor.actor_id)
		var special: bool = _top_killstreak(streak) > 0 or streak.hr_targets > 0 or streak.rifle_ammo > 0 or streak.plane_ready or streak.plane_active
		if free and special:
			icons.shove = "special"
		elif free:
			for target: RumbleActor in actors.values():
				if target != actor and target.health > 0 and actor.position.distance_squared_to(target.position) < 2.1 * 2.1:
					icons.shove = "shove"
					break
	if touch.icons != icons:
		touch.icons = icons
		touch.queue_redraw()
	touch.set_mode(mode)
	Input.emulate_mouse_from_touch = mode in ["", "screen"]


func _cancel_touch() -> void:
	if phase in ["running", "overtime"]:
		local_charge = -1
		local_hold_start = -1.0
		audio.stop_charge()
		_send_action("cancel")


func _touch_look(offset: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = offset
	if phase == "setup":
		desk_view._input(motion)
	else:
		_unhandled_input(motion)


func _touch_tap(point: Vector2) -> void:
	if menu.is_open:
		return
	if phase == "setup":
		desk_view.tap(point)
		return
	var actor: RumbleActor = actors.get(multiplayer.get_unique_id())
	if not actor or not _input_active():
		return
	var direction := actor.camera.project_ray_normal(point)
	if not actor.piloting and not actor.riding and not roof.interaction(actor, direction).is_empty():
		_send_action("roof_interact", {}, direction)
	elif actor.grapple_target or actor.piloting or planes.has(actor.actor_id) or not actor.weapon_kind.is_empty():
		_touch_action("attack", true)
		_touch_action("attack", false)
	else:
		var hit := _aim_query(actor, PICKUP_REACH, direction, Shot.FLIGHT_LAYER | Shot.DEBRIS_LAYER)
		var collider: Object = hit.get("collider")
		var prop := _pickup_for(collider)
		var piece := collider as RumbleProjectile
		if prop and prop.available and not prop.holder_id:
			_send_action("pickup", {"id": prop.pickup_id, "book": _shelved_book(prop, hit)}, direction)
		elif _recoverable(piece):
			_send_action("pickup_piece", {"id": piece.projectile_id})
		elif _actor_for(collider):
			_send_action("grapple", {}, direction)
		elif _can_punch(actor):
			_send_action("bare_attack", {}, direction)


func _touch_action(key: String, pressed: bool) -> void:
	if menu.is_open:
		return
	if key == "menu" and pressed:
		menu.open_menu()
	elif key == "back" and pressed:
		desk_view.set_focus(false)
	elif key in ["attack", "charged_throw", "interact", "place_shield", "shove"]:
		var event := InputEventAction.new()
		event.action = key
		event.pressed = pressed
		if phase == "setup":
			desk_view._input(event)
		else:
			_unhandled_input(event)
			if key == "attack" and pressed and touch.holding and local_hold_start >= 0.0:
				# The gesture already waited through the normal hold window.
				local_hold_start -= touch.elapsed
				_tick_throw_hold()


func _menu_changed(open: bool) -> void:
	if touch:
		_update_touch()
	if open:
		sprint_latched = false
		local_charge = -1.0
		local_hold_start = -1.0
		_send_action("cancel")
	elif phase == "setup" and desk_view and desk_view.actor:
		desk_view.set_focus(desk_view.focused)
	elif phase == "results":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input_active() -> bool:
	if wait_for_desk_keys:
		for action in ["move_forward", "move_back", "move_left", "move_right", "jump", "attack", "interact", "slide", "sprint"]:
			if Input.is_action_pressed(action):
				return false
		wait_for_desk_keys = false
	return not dedicated and phase in ["running", "overtime"] and not menu.is_open and ((touch and touch.mode == "play") or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)


func _unhandled_input(event: InputEvent) -> void:
	if not touch and not dedicated and phase in ["running", "overtime"] and not menu.is_open and _browser_mouse.consumes(event):
		get_viewport().set_input_as_handled()
		return
	if not _input_active():
		return
	if event is InputEventMouseMotion:
		var delta: Vector2 = event.screen_relative if OS.has_feature("web") and not touch else event.relative
		local_yaw -= delta.x * menu.mouse_sensitivity
		local_pitch = clampf(local_pitch - delta.y * menu.mouse_sensitivity, -1.45, 1.45)
		var viewer: RumbleActor = actors.get(multiplayer.get_unique_id())
		if viewer and not viewer.at_workstation and (not viewer.piloting or roof.pilot == viewer.actor_id):
			viewer.aim_yaw = local_yaw
			viewer.aim_pitch = local_pitch
		var plane: PaperPlane = planes.get(multiplayer.get_unique_id())
		if plane:
			plane.set_pilot_aim(local_yaw, local_pitch)
	var actor: RumbleActor = actors.get(multiplayer.get_unique_id())
	if event.is_action_pressed("interact") and not event.is_echo():
		local_charge = -1.0
		local_hold_start = -1.0
		if actor and actor.grapple_target:
			return # Releasing Interact ends the grapple, including a tap-started one.
		if actor and crane and not actor.riding and not crane.prompt(actor).is_empty():
			_send_action("crane_interact")
		elif actor and (actor.riding or segway.can_board(actor)):
			_send_action("segway")
		elif actor and not roof.interaction(actor).is_empty():
			_send_action("roof_interact")
		elif actor and _grapple_candidate(actor):
			_send_action("grapple")
		elif is_instance_valid(hovered):
			_send_action("pickup", {"id": hovered.pickup_id, "book": hovered_book})
		elif is_instance_valid(hovered_piece):
			_send_action("pickup_piece", {"id": hovered_piece.projectile_id})
		else:
			_send_action("drop")
	if event.is_action_released("interact"):
		_send_action("release_grapple")
	if actor and roof.pilot == actor.actor_id and not event.is_echo():
		var left_pod := event.is_action_pressed("attack")
		var right_pod := event.is_action_pressed("charged_throw")
		if event is InputEventMouseButton:
			left_pod = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
			right_pod = event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
		if left_pod or right_pod:
			var action := "charged_throw" if right_pod else "attack"
			if not (event is InputEventJoypadMotion) or Input.is_action_just_pressed_by_event(action, event):
				_send_action("roof_fire", {"pod": RoofAccess.MissilePod.RIGHT if right_pod else RoofAccess.MissilePod.LEFT})
			return
	if event.is_action_pressed("attack") and local_charge < 0.0 and local_hold_start < 0.0:
		if event is InputEventJoypadMotion and not Input.is_action_just_pressed_by_event("attack", event):
			return
		var active_plane: PaperPlane = planes.get(multiplayer.get_unique_id())
		if active_plane:
			_send_action("plane_detonate")
			return
		if actor and actor.riding:
			return
		if actor and crane and actor.actor_id == crane.pilot:
			_send_action("crane_toggle")
			return
		if actor and is_shielding(actor):
			# Riot Shield replaces the table's throw.
			return
		elif actor and actor.weapon_kind in POWER_TOOLS:
			_send_action("power_tool")
		elif actor and not actor.weapon_kind.is_empty() and phase != "setup" and actor.health > 0.0:
			if actor.remaining_parts.is_empty() or actor.grapple_holder or actor.grapple_target or actor.piloting:
				return
			# Hold before charging; a short tap is resolved on release.
			_begin_throw_hold(actor)
		else:
			_send_action("bare_attack" if actor and actor.weapon_kind.is_empty() else "shove")
	if event.is_action_released("attack") and (local_charge >= 0.0 or local_hold_start >= 0.0):
		_release_throw(actor)
	if event.is_action_pressed("shove"):
		local_charge = -1.0
		local_hold_start = -1.0
		audio.stop_charge()
		if actor and actor._rifle_active and not multiplayer.is_server() and phase in ["running", "overtime"] \
				and not planes.has(actor.actor_id) and actor.health > 0.0 and not actor.piloting \
				and not actor.riding and not actor.grapple_holder and not actor.grapple_target:
			if _now() < local_throw_ready:
				return
			local_throw_ready = _now() + RIFLE_RECOVERY / actor.coffee_speed()
			actor.kick_launcher_view()
			var aim := Basis(Vector3.UP, local_yaw) * Basis(Vector3.RIGHT, local_pitch)
			effects.burst(actor.camera.global_position + aim * Vector3(0.16, -0.16, -0.82), Color("fff1c2"), 0.18)
		_send_action("killstreak")
	if event.is_action_pressed("place_shield") and actor and is_shielding(actor):
		_send_action("place_shield")


## Starts the hold window for a throwable. Charging only begins once the press
## has lasted THROW_HOLD_DELAY, so quick taps stay ordinary throws.
func _begin_throw_hold(actor: RumbleActor) -> void:
	actor.set_meta("charging", false)
	local_charge = -1.0
	local_hold_start = _now()


## Arms a held throw after the tap window. Called once per physics tick.
func _tick_throw_hold() -> void:
	if local_hold_start < 0.0 or local_charge >= 0.0:
		return
	if _now() - local_hold_start < THROW_HOLD_DELAY:
		return
	var actor: RumbleActor = actors.get(multiplayer.get_unique_id())
	if not actor or actor.health <= 0.0 or actor.weapon_kind.is_empty() \
			or actor.remaining_parts.is_empty() or actor.grapple_holder or actor.grapple_target \
			or actor.piloting or is_shielding(actor):
		local_hold_start = -1.0
		return
	var start := local_hold_start
	local_hold_start = -1.0
	local_charge = maxf(local_throw_ready, start + THROW_HOLD_DELAY)
	actor.set_meta("charging", true)
	audio.play_part(actor.camera.global_position, Catalog.component(actor.weapon_kind, actor.remaining_parts[0]), false, true)
	_send_action("charge")


## Ends a held Attack. Short taps send a charge-free quick throw; longer holds
## send the power they built. The server queues a tap that arrives in recovery.
func _release_throw(actor: RumbleActor) -> void:
	var charged := local_charge >= 0.0
	var power := _charge_fraction(local_charge) if charged else 0.0
	local_charge = -1.0
	local_hold_start = -1.0
	audio.stop_charge()
	if actor:
		actor.set_meta("charging", false)
	if not actor or actor.health <= 0.0 or actor.remaining_parts.is_empty() or is_shielding(actor):
		_send_action("cancel")
		return
	var release_id := 0
	var now := _now()
	if now >= local_throw_ready:
		var recovery := float(Catalog.component(actor.weapon_kind, actor.remaining_parts[0]).recovery)
		var keys := keyboard_keys_left(actor)
		if keys > 0:
			recovery = LoadoutRules.KEY_BLAST_RECOVERY if keys > 1 and power >= LoadoutRules.KEY_BLAST_CHARGE else LoadoutRules.KEY_SHOT_INTERVAL
		elif not multiplayer.is_server():
			release_id = _predict_throw(actor, power)
		local_throw_ready = now + recovery / actor.coffee_speed()
	_send_action("fire" if charged else "quick_throw", {"release_id": release_id})


func _predict_throw(actor: RumbleActor, charge: float) -> int:
	var prop: RumblePickup = pickups.get(held_bodies.get(actor.actor_id, -1))
	if not prop or prop.remaining_parts.is_empty():
		return 0
	var part := prop.remaining_parts[0]
	var spec := Catalog.component(prop.kind, part)
	var art := prop.component_art(part)
	if not art or not art.visible:
		return 0
	var whole := prop.throws_whole(part)
	var source := art.global_transform
	var center: Vector3 = source * spec.bounds.get_center()
	var frame := Transform3D(source.basis.orthonormalized(), source.origin)
	if prop.kind == Catalog.OFFICE_DOOR:
		frame.basis = Basis(Vector3.UP, local_yaw)
	frame.origin = center - frame.basis * spec.bounds.get_center()
	var release_frame := frame
	if whole:
		release_frame = prop.full_size_pose()
		frame = release_frame.translated(source.origin - prop.global_position)
		center = release_frame * Catalog.assembly_bounds(prop.kind, prop.remaining_parts).get_center()
	var direction := Basis(Vector3.UP, local_yaw) * Basis(Vector3.RIGHT, local_pitch) * Vector3.FORWARD
	var offset := _throw_release_offset(actor, prop, release_frame, center, whole, direction)
	if not offset.is_finite():
		return 0
	local_release_serial += 1
	actor.animate_action("fire")
	audio.play_part(actor.camera.global_position, spec, true, true)
	if part == "memo":
		actor.kick_launcher_view()
	var ghost := Node3D.new()
	add_child(ghost)
	ghost.global_transform = frame
	var unscale := frame * source.affine_inverse()
	var originals: Array[Node3D] = []
	for id in (prop.remaining_parts if whole else PackedStringArray([part])):
		var original := prop.component_art(id)
		if original:
			var copy := original.duplicate() as Node3D
			ghost.add_child(copy)
			copy.global_transform = unscale * original.global_transform
			originals.append(original)
			original.hide()
	ghost.global_position += offset
	center += offset
	direction = _throw_direction(actor, prop, center, direction)
	if part == "memo" or prop.kind == "helicopter_key":
		charge = 0.0
	var speed := lerpf(12, 20, charge) if whole else float(spec.speed) * lerpf(1.0, 1.45, charge)
	var motion := direction * speed * 0.18
	var query := PhysicsRayQueryParameters3D.create(center, center + motion, 1 | 4, actor.collision_rids() + _pickup_rids(prop))
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = hit.get("position", center + motion)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "position", ghost.position + end - center, center.distance_to(end) / speed)
	tween.tween_interval(0.3)
	tween.tween_callback(_finish_preview.bind(local_release_serial))
	release_previews[local_release_serial] = [ghost, originals]
	return local_release_serial


func _finish_preview(id: int) -> void:
	if not release_previews.has(id):
		return
	var preview: Array = release_previews[id]
	release_previews.erase(id)
	for original in preview[1]:
		if is_instance_valid(original):
			original.show()
	if is_instance_valid(preview[0]):
		preview[0].hide()
		preview[0].queue_free()


func _send_action(action: String, payload: Dictionary = {}, direction := Vector3.ZERO) -> void:
	if phase == "lobby":
		return
	payload["yaw"] = local_yaw if direction.is_zero_approx() else atan2(-direction.x, -direction.z)
	payload["pitch"] = local_pitch if direction.is_zero_approx() else asin(clampf(direction.y, -1.0, 1.0))
	if action == "roof_fire":
		payload.merge(roof.rendered_sight())
	if multiplayer.is_server():
		perform_action(1, action, payload)
	else:
		action_request.rpc_id(1, action, payload)


@rpc("any_peer", "call_remote", "reliable", 1)
func action_request(action: String, payload: Dictionary) -> void:
	if multiplayer.is_server():
		var id := multiplayer.get_remote_sender_id()
		perform_action(id, action, payload)
		var release_id := int(payload.get("release_id", 0))
		var actor: RumbleActor = actors.get(id)
		if action in ["quick_throw", "fire"] and release_id > 0 and actor and actor.get_meta("last_release", 0) != release_id:
			release_unconfirmed.rpc_id(id, release_id)


@rpc("authority", "call_remote", "reliable", 1)
func release_unconfirmed(release_id: int) -> void:
	_finish_preview(release_id)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func input_command(command: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if phase == "setup":
		_desk_command(id, command)
		return
	if not actors.has(id):
		return
	var move: Variant = command.get("move")
	if not move is Vector2 or not move.is_finite():
		return
	var plane_move: Variant = command.get("plane_move", Vector2.ZERO)
	if not plane_move is Vector2 or not plane_move.is_finite():
		return
	var yaw := float(command.get("yaw", 0.0))
	var pitch := float(command.get("pitch", 0.0))
	var plane_yaw := float(command.get("plane_yaw", yaw))
	var plane_pitch := float(command.get("plane_pitch", pitch))
	if not is_finite(yaw) or not is_finite(pitch) or not is_finite(plane_yaw) or not is_finite(plane_pitch):
		return
	commands[id] = {"move": move.limit_length(), "yaw": fposmod(yaw, TAU), "pitch": clampf(pitch, -1.45, 1.45), "sprint": bool(command.get("sprint", false)), "jump": bool(command.get("jump", false)), "slide": bool(command.get("slide", false)), "plane_move": plane_move.limit_length(), "plane_yaw": fposmod(plane_yaw, TAU), "plane_pitch": clampf(plane_pitch, -PaperPlane.MAX_PITCH, PaperPlane.MAX_PITCH), "power_tool": bool(command.get("power_tool", false))}
	var tick: Variant = command.get("input_tick", 0)
	commands[id]["block"] = bool(command.get("block", false))
	commands[id]["input_tick"] = maxi(tick, 0) if tick is int else 0
	var edge: Variant = command.get("jump_tick", -1)
	if edge is int and edge > 0 and edge <= commands[id].input_tick and commands[id].input_tick - edge <= 6:
		commands[id]["jump_tick"] = edge
	command_times[id] = _now()


func _physics_process(delta: float) -> void:
	if phase in ["lobby", "idle"]:
		return
	if arena.focus:
		arena.focus.step(self, delta)
	var local_id := multiplayer.get_unique_id()
	_tick_throw_hold()
	if phase == "setup" and desk_view and desk_view.actor:
		desk_input_clock -= delta
		if desk_input_clock <= 0:
			desk_input_clock = 0.05
			var seated := {"round": round_number, "desk_y": desk_view.yaw, "desk_p": desk_view.pitch,
				"peek": desk_view.peeking(), "lean": desk_view.leaning()}
			if multiplayer.is_server():
				_desk_command(local_id, seated)
			else:
				input_command.rpc_id(1, seated)
	var input := {"move": Vector2.ZERO, "yaw": local_yaw, "pitch": local_pitch}
	if _input_active():
		# The existing power_tool input bit carries the held Attack button.
		input.power_tool = Input.is_action_pressed("attack") or (touch and touch.held("attack"))
		var flying := roof.pilot == local_id
		# Keep the original secondary binding so saved mouse/controller remaps still work.
		input.block = (Input.is_action_pressed("charged_throw") or (touch and touch.held("charged_throw"))) and not flying and not planes.has(local_id) and (not crane or crane.pilot != local_id)
		if not flying and menu.toggle_sprint and Input.is_action_just_pressed("sprint"):
			sprint_latched = not sprint_latched
		for device in Input.get_connected_joypads():
			var look := Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y))
			if look.length() > 0.18:
				look = look.normalized() * (look.length() - 0.18) / 0.82
				local_yaw -= look.x * delta * 2.8
				local_pitch = clampf(local_pitch - look.y * delta * 2.3, -1.45, 1.45)
		input.merge({"move": Input.get_vector("move_left", "move_right", "move_forward", "move_back"), "yaw": local_yaw, "pitch": local_pitch, "sprint": sprint_latched if menu.toggle_sprint and not flying else Input.is_action_pressed("sprint"), "jump": Input.is_action_pressed("jump"), "slide": Input.is_action_pressed("slide")}, true)
		if (Input.is_action_just_pressed("jump") or (touch and touch.jump_pending)) and not flying and not planes.has(local_id):
			input.jump = true
			last_jump_tick = input_tick + 1
		if not multiplayer.is_server() and input_tick + 1 - last_jump_tick <= 6:
			input.jump_tick = last_jump_tick
		if touch:
			touch.jump_pending = false
			input.move = (input.move + touch.movement).limit_length()
			input.sprint = input.sprint or touch.held("sprint")
			input.jump = input.jump or touch.held("jump")
			input.slide = input.slide or touch.held("slide")
		var local_plane: PaperPlane = planes.get(local_id)
		if local_plane:
			input.merge({"move": Vector2.ZERO, "jump": false, "slide": false, "sprint": false, "plane_move": input.move, "plane_yaw": local_yaw, "plane_pitch": local_pitch}, true)
			local_plane.set_pilot_aim(local_yaw, local_pitch)
	if multiplayer.is_server():
		if not dedicated:
			commands[1] = input
		var pilot_command: Dictionary = {}
		for id: int in actors:
			var actor: RumbleActor = actors[id]
			if crane and crane.pilot == id:
				continue
			if phase == "setup":
				if desk_kits.has(id):
					desk_kits[id].step(delta, actor, actors)
				continue
			if buffered_taps.has(id) and _now() >= float(attack_ready.get(id, 0.0)):
				var queued: Dictionary = buffered_taps[id].pop_front()
				if buffered_taps[id].is_empty():
					buffered_taps.erase(id)
				var yaw := actor.aim_yaw
				var pitch := actor.aim_pitch
				perform_action(id, "quick_throw", queued)
				actor.aim_yaw = yaw
				actor.aim_pitch = pitch
			if actor.health <= 0.0 and _now() >= actor.dead_until:
				_release_hold(id)
				# Respawning clears your placed shields and CRT bots, like going back to HR.
				_recall_belongings(id)
				actor.reset_at(_safe_spawn(id))
				actor.protected_until = _now() + 2.0
				if not private_session:
					_give_starter(actor)
			var command: Dictionary = commands.get(id, {})
			if phase == "results":
				command = {"yaw": actor.aim_yaw, "pitch": actor.aim_pitch, "input_tick": command.get("input_tick", actor.last_input_tick)}
			elif actor.is_bot and phase != "setup" and arena.navigation_ready:
				command = brains[id].think(delta, actor, self)
			elif id > 1 and _now() - float(command_times.get(id, 0.0)) > 0.3:
				command = {"yaw": actor.aim_yaw, "pitch": actor.aim_pitch}
			_step_guard(actor, command, delta)
			if actor.seated_until > _now():
				# Hot Seat: pinned to the spot; aiming still works.
				command = command.duplicate()
				command["move"] = Vector2.ZERO
				command["jump"] = false
				command["sprint"] = false
			else:
				command = _carry_movement(actor, command)
			if actor.grapple_holder != 0:
				actor.escape_time = actor.escape_time + delta if actor.is_bot or command.get("slide", false) else 0.0
				if actor.escape_time >= 1.0:
					_end_grapple(id)
			var plane: PaperPlane = planes.get(id)
			var actor_command := command
			if plane:
				actor_command = command.duplicate()
				actor_command["move"] = Vector2.ZERO
				actor_command["jump"] = false
				actor_command["plane_control"] = true
				actor_command["slide"] = false
				actor_command["sprint"] = false
			actor.simulate(delta, actor_command)
			_step_punch(actor, delta, command.get("power_tool", false))
			if actor._rig.gust_time > 0:
				_check_gust_crash(actor, delta)
			if actor.weapon_kind in POWER_TOOLS and command.get("power_tool", false):
				perform_action(id, "power_tool")
			if plane and plane.simulate(delta, command.get("plane_move", Vector2.ZERO), float(command.get("plane_yaw", actor.aim_yaw)), float(command.get("plane_pitch", actor.aim_pitch))):
				_detonate_plane(id)
			if id == roof.pilot:
				pilot_command = command
			actor.set_meta("charging", charge_starts.has(id))
			actor.set_meta("charge_progress", _charge_fraction(float(charge_starts.get(id, _now()))))
			if roof.outside(actor.position):
				if actor.riding:
					segway.park(actors, true)
				_end_grapple(id)
				_release_hold(id)
				actor.reset_at(_safe_spawn(id))
		segway.step(self)
		if crane and phase in ["running","overtime"]:
			crane.step(delta)
		roof.step(delta, pilot_command)
		for actor: RumbleActor in actors.values():
			if actor.grapple_target != 0:
				var target: RumbleActor = actors[actor.grapple_target]
				if _grapple_intact(actor, target):
					actor.drive_grapple(target)
				else:
					_end_grapple(actor.actor_id)
		_drive_holds(delta)
		for shot: RumbleProjectile in projectiles.values():
			if is_instance_valid(shot):
				if shot.kind in Catalog.OBJECTIVE_ITEMS and roof.outside(shot.position):
					roof.return_lost_shot(shot)
					_remove_shot(shot)
				else:
					shot.simulate(delta)
		for minion: Minion in minions.values():
			if phase in ["running", "overtime"]:
				minion.simulate(delta, self)
			if minion.life <= 0.0 or minion.position.y < -8.0:
				_destroy_minion(minion, 0)
		if not private_session and phase in ["running", "overtime"]:
			if not is_instance_valid(floor_manager):
				_spawn_floor_manager()
			floor_manager.simulate(delta, self)
		snapshot_clock += delta
		if snapshot_clock >= 0.05:
			snapshot_clock = 0.0
			if not multiplayer.get_peers().is_empty():
				_send_snapshot()
	else:
		if phase == "setup":
			return
		input_tick += 1
		input["input_tick"] = input_tick
		if actors.has(local_id):
			var actor: RumbleActor = actors[local_id]
			var local_command := {"input_tick": input_tick} if phase == "results" else _carry_movement(actor, input)
			if crane and crane.pilot == local_id:
				crane.seat(actor)
			else:
				actor.simulate(delta, local_command)
		input_clock += delta
		if input_clock >= 1.0 / 30.0 or _movement_changed(input):
			input_clock = 0.0
			last_sent_input = input
			input_command.rpc_id(1, input)


func _movement_changed(input: Dictionary) -> bool:
	return input.move != last_sent_input.get("move", Vector2.ZERO) \
		or input.get("sprint", false) != last_sent_input.get("sprint", false) \
		or input.get("jump", false) != last_sent_input.get("jump", false) \
		or input.get("power_tool", false) != last_sent_input.get("power_tool", false) \
		or input.get("block", false) != last_sent_input.get("block", false) \
		or input.get("slide", false) != last_sent_input.get("slide", false)


func _carry_movement(actor: RumbleActor, input: Dictionary) -> Dictionary:
	var carried := actor._rig.held_pickup
	var shielding := is_shielding(actor)
	if not shielding and not is_instance_valid(carried):
		return input
	var scale := LoadoutRules.SHIELD_MOVE_SCALE if shielding else Catalog.carry_speed_scale(carried.kind, carried.remaining_parts)
	if is_instance_valid(carried) and carried.can_block() and actor.wants_block(input) and not planes.has(actor.actor_id):
		scale *= 0.6
	var limited := input.duplicate()
	limited["move"] = Vector2(input.get("move", Vector2.ZERO)) * scale
	if shielding or Catalog.is_heavy_hold(carried.kind, carried.remaining_parts):
		limited["sprint"] = false
	return limited


func perform_action(id: int, action: String, payload: Dictionary = {}) -> void:
	if not multiplayer.is_server() or not actors.has(id):
		return
	var actor: RumbleActor = actors[id]
	if action in ["map_vote", "personnel"]:
		if phase != "setup" or actor.is_bot or not desk_slots.has(id) or payload.get("round") != round_number:
			return
		if action == "personnel" and payload.get("choices") is PackedByteArray:
			actor.set_personnel(payload.choices)
		elif action == "map_vote":
			var option: Variant = payload.get("option")
			if option is String and (ArenaBallot.available_maps(_custom_map_names()).has(option) or ArenaBallot.SPECIAL.has(option)):
				if option == map_id:
					option = "stay"
				if map_votes.get(id, "") == option:
					map_votes.erase(id)
				else:
					map_votes[id] = option
		return
	if action in ["desk_grab", "desk_toss"]:
		if phase == "setup" and payload.get("round") == round_number and desk_kits.has(id):
			_desk_command(id, payload)
			if action == "desk_grab":
				desk_kits[id].grab(int(payload.get("index", -1)))
			else:
				desk_kits[id].toss(actors)
		return
	if action == "cancel":
		charge_starts.erase(id)
	if action in ["release_grapple", "cancel"]:
		if actor.grapple_target != 0:
			_end_grapple(id)
		return
	if action in ["purchase", "chat"]:
		if phase != "setup" or not desk_slots.has(id) or payload.get("round") != round_number:
			return
		if action == "chat":
			var raw: Variant = payload.get("text")
			if raw is String and _now() >= float(chat_ready.get(id, 0.0)):
				var text := String(raw).left(MESSAGE_LENGTH).strip_escapes().strip_edges()
				if not text.is_empty():
					chat_ready[id] = _now() + 0.4
					var stamp := Time.get_time_string_from_system(true).left(5)
					_broadcast("desk_message", [round_number, stamp, actor.nickname.strip_escapes(), text])
		else:
			var kind: Variant = payload.get("kind")
			var buy: Variant = payload.get("buy")
			if not kind is String or not buy is bool or not LoadoutRules.has_alt(kind):
				return
			var owned: PackedStringArray = loadouts.get(id, PackedStringArray())
			if buy and kind not in owned and owned.size() < LoadoutRules.DESK_CREDITS:
				owned.append(kind)
			elif not buy and kind in owned:
				owned.remove_at(owned.find(kind))
			loadouts[id] = owned
		return
	if phase not in ["running", "overtime"] or actor.health <= 0.0:
		return
	if crane and (crane.pilot == id or action == "crane_interact"):
		if actor.riding or actor.grapple_holder or actor.grapple_target or planes.has(id):
			return
		if action == "crane_interact":
			crane.interact(actor)
		elif action == "crane_toggle" and crane.pilot == id:
			crane.toggle()
		return
	if payload.has("yaw"):
		var yaw := float(payload.yaw)
		var pitch := float(payload.get("pitch", 0.0))
		if not is_finite(yaw) or not is_finite(pitch):
			return
		actor.aim_yaw = fposmod(yaw, TAU)
		actor.aim_pitch = clampf(pitch, -1.45, 1.45)
	if action == "segway":
		if actor.riding:
			segway.park(actors)
			for side in [1.0, -1.0]:
				var step_off := actor.global_basis.x * float(side) * 0.95
				if not actor.test_motion(step_off):
					actor.set_pose(actor.position + step_off, actor.aim_yaw, actor.aim_pitch)
					break
		elif segway.can_board(actor) and actor.seated_until <= _now():
			_release_hold(id)
			charge_starts.erase(id)
			buffered_taps.erase(id)
			actor.set_pose(segway.position + Vector3.UP * Segway.DECK_HEIGHT, actor.aim_yaw, actor.aim_pitch)
			segway.rider = id
			actor.riding = true
		return
	if actor.riding or actor.grapple_holder != 0:
		return
	if actor.grapple_target != 0:
		if action == "bare_attack" and _now() >= float(attack_ready.get(id, 0.0)):
			var target: RumbleActor = actors[actor.grapple_target]
			if _grapple_intact(actor, target):
				attack_ready[id] = _now() + 0.4
				actor.drive_grapple(target, true)
				_damage(target, id, 10.0, (target.position - actor.position).normalized() * 2.0, "fists")
			else:
				_end_grapple(id)
		return
	if action == "bare_attack":
		if _can_punch(actor):
			actor.punch_queued = true
		return
	if action == "roof_interact":
		charge_starts.erase(id)
		roof.interact(actor)
		return
	if roof.pilot == id:
		if action == "roof_fire":
			roof.fire(actor, payload)
		return
	if actor.weapon_kind == "helicopter_key" and action not in ["charge", "fire", "quick_throw"]:
		return
	var now := _now()
	if actor.weapon_kind in POWER_TOOLS and action in ["power_tool", "charge", "fire"]:
		var tool: RumblePickup = pickups.get(held_bodies.get(id, -1))
		if tool and tool.kind == actor.weapon_kind and tool.holder_id == id and now >= float(attack_ready.get(id, 0.0)):
			if tool.kind == "leaf_blower":
				if tool.gusts_left == 0:
					return
				tool.gusts_left -= 1
			attack_ready[id] = now + (0.32 if tool.kind == "leaf_blower" else 0.26) / actor.coffee_speed()
			actor.protected_until = 0
			if tool.kind == "leaf_blower":
				_blow(actor, tool)
			else:
				_saw_contact(actor, tool)
		return
	match action:
		"killstreak":
			if Catalog.FOOD.has(actor.weapon_kind):
				if not planes.has(id):
					_consume_food(actor)
				else:
					_use_active_killstreak(id, payload)
				return
			if not planes.has(id):
				var held_prop: RumblePickup = pickups.get(int(held_bodies.get(id, -1)))
				if held_prop and held_prop.holder_id == id and held_prop.kind == "vape_pen":
					_take_vape_hit(actor, held_prop)
					return
				if held_prop and held_prop.holder_id == id and can_munch(actor, held_prop):
					_munch(actor, held_prop)
					return
			if _use_active_killstreak(id, payload):
				return
			if _activate_killstreak(id, actor):
				return
			perform_action(id, "shove", payload)
		"plane_launch":
			var streak := _get_killstreak(id)
			if not bool(streak.get("plane_ready", false)) or not _launch_plane(actor):
				return
			streak["plane_ready"] = false
			streak["plane_active"] = true
			killstreaks[id] = streak
		"plane_detonate":
			if planes.has(id):
				_detonate_plane(id)
		"hr_target":
			var hr_streak := _get_killstreak(id)
			if int(hr_streak.get("hr_targets", 0)) <= 0 or now < float(attack_ready.get(id, 0.0)):
				return
			var hr_sight := _aim_query(actor, 65.0)
			if hr_sight.is_empty():
				return
			var hr_target_actor := _actor_for(hr_sight.get("collider"))
			if not hr_target_actor or hr_target_actor.actor_id == id or hr_target_actor.health <= 0.0 or hr_target_actor.protected_until > now:
				return
			var selected_targets: Array = hr_streak.get("hr_selected", [])
			if hr_target_actor.actor_id in selected_targets:
				return
			selected_targets.append(hr_target_actor.actor_id)
			hr_streak["hr_selected"] = selected_targets
			hr_streak["hr_targets"] = int(hr_streak.hr_targets) - 1
			killstreaks[id] = hr_streak
			var burns: Array = burn_effects.get(hr_target_actor.actor_id, [])
			burns.append({"attacker": id, "remaining": HR_BURN_SECONDS, "tick": 1.0, "ticks": 0})
			burn_effects[hr_target_actor.actor_id] = burns
			hr_target_actor.set_burning(true)
			attack_ready[id] = now + 0.25
			actor.protected_until = 0.0
			_broadcast("combat_event", ["hr_burn", id, hr_target_actor.actor_id, hr_target_actor.position + Vector3.UP, "hr_fire"])
		"rifle_fire":
			var rifle_streak := _get_killstreak(id)
			var ammo := int(rifle_streak.get("rifle_ammo", 0))
			if ammo <= 0 or now < float(attack_ready.get(id, 0.0)):
				return
			rifle_streak["rifle_ammo"] = ammo - 1
			actor.set_rifle_active(ammo > 1)
			killstreaks[id] = rifle_streak
			charge_starts.erase(id)
			attack_ready[id] = now + RIFLE_RECOVERY / actor.coffee_speed()
			actor.protected_until = 0.0
			var direction := actor.shot_direction()
			var origin := actor.interaction_eye()
			var rifle_sight := _aim_query(actor, 75.0, direction, Shot.BOSS_LAYER)
			_hit_focus_boss(rifle_sight.get("collider"),id,RIFLE_DAMAGE)
			var at: Vector3 = rifle_sight.get("position", origin + direction * 75.0)
			var rifle_supply := _pickup_for(rifle_sight.get("collider")) if not rifle_sight.is_empty() else null
			if rifle_supply and rifle_supply.blocking and rifle_supply.holder_id != id:
				var holder_id := rifle_supply.holder_id
				var absorbed := _held_shield_impact(rifle_supply, holder_id, id, 0.0, 0.0, "bullet", at)
				if bool(absorbed.get("block", false)):
					_broadcast("combat_event", ["rifle_fire", id, 0, at, "m16"])
					return
				# Light clutter loses a piece but does not stop the round; it reaches the holder.
				var holder_actor: RumbleActor = actors.get(holder_id)
				if holder_actor and _can_damage(holder_actor, id):
					_damage(holder_actor, id, RIFLE_DAMAGE, direction * 4.0, "m16", at)
				_broadcast("combat_event", ["rifle_fire", id, holder_id, at, "m16"])
				return
			var rifle_collider: Object = rifle_sight.get("collider")
			if crane and rifle_collider and rifle_collider.has_meta("salvage_crane"):
				crane.strike(RIFLE_DAMAGE)
			var rifle_target := _actor_for(rifle_collider)
			if rifle_target and rifle_target.actor_id != id and rifle_target.health > 0.0:
				var zone := _direct_hit_zone(rifle_collider)
				_damage(rifle_target, id, RIFLE_DAMAGE * _direct_hit_scale(zone), direction * 4.0, "m16", at,
					"", true, false, zone == Actor.ActiveRagdoll.HitZone.HEAD)
			_broadcast("combat_event", ["rifle_fire", id, rifle_target.actor_id if rifle_target else 0, at, "m16"])
		"grapple":
			var target := _grapple_candidate(actor)
			if target:
				actor.grapple_target = target.actor_id
				target.grapple_holder = id
				target.escape_time = 0.0
				actor.protected_until = 0.0
				charge_starts.erase(target.actor_id)
		"pickup":
			_expire_drops()
			var prop: RumblePickup = pickups.get(int(payload.get("id", -1)))
			if not prop or not prop.available or prop.holder_id != 0 or not _can_reach_pickup(actor, prop):
				return
			if not _can_drop_held(actor):
				return
			var book := str(payload.get("book", ""))
			if not book.is_empty():
				var hit := _aim_query(actor, 3.4)
				if hit.get("collider") != prop or _shelved_book(prop, hit) != book or not _make_body_room():
					return
				var remaining := prop.remaining_parts.duplicate()
				remaining.remove_at(remaining.find(book))
				var loose := _new_pickup(prop.kind, PackedStringArray([book]), prop.global_transform)
				prop.set_parts(remaining)
				prop = loose
			if Catalog.FOOD.has(prop.kind) and not prop.dynamic_drop:
				if not _make_body_room():
					_action_notice(id, "Too many loose items nearby.")
					return
				var serving := _new_pickup(prop.kind, prop.remaining_parts, prop.global_transform)
				serving.walk_through = true
				prop.set_available(false)
				pickup_returns[prop.pickup_id] = now + float(Catalog.FOOD[prop.kind].respawn)
				prop = serving
			_take_hold(actor, prop)
			_broadcast("combat_event", ["pickup", id, 0, actor.position, prop.kind])
		"pickup_piece":
			var piece: RumbleProjectile = projectiles.get(int(payload.get("id", -1)))
			if not _recoverable(piece) or actor.position.distance_to(piece.position) > PICKUP_REACH:
				return
			if not _line_clear(actor.interaction_eye(), piece.global_position):
				return
			if not _can_drop_held(actor):
				return
			if piece.kind not in Catalog.OBJECTIVE_ITEMS and not _make_body_room():
				_action_notice(id, "Too much loose furniture nearby. Try a standing supply.")
				return
			var spec := Catalog.component(piece.kind, piece.component_id)
			var pose := piece.global_transform * Transform3D(Basis.IDENTITY, -spec.bounds.get_center())
			var prop := _new_pickup(piece.kind, PackedStringArray([piece.component_id]), pose)
			prop.walk_through = true
			prop.linear_velocity = piece.linear_velocity
			prop.angular_velocity = piece.angular_velocity
			_remove_shot(piece)
			_take_hold(actor, prop)
		"drop":
			if _can_drop_held(actor):
				_release_hold(id, false)
		"place_shield":
			if is_shielding(actor) and held_bodies.has(id):
				_place_shield(actor)
		"charge":
			var ready := float(attack_ready.get(id, 0.0))
			if not actor.remaining_parts.is_empty() and not charge_starts.has(id) and not is_shielding(actor):
				charge_starts[id] = maxf(now, ready)
				_broadcast("combat_event", ["charge", id, 0, actor.position, actor.weapon_kind, actor.remaining_parts[0]])
		"fire", "quick_throw":
			var quick := action == "quick_throw"
			if actor.weapon_kind.is_empty() or actor.weapon_kind in POWER_TOOLS or is_shielding(actor):
				return
			if not quick and not charge_starts.has(id):
				return
			var elapsed := 0.0 if quick else now - float(charge_starts[id])
			if not quick:
				charge_starts.erase(id)
			if now < float(attack_ready.get(id, 0.0)):
				# A tap or release that arrives early waits out the current recovery.
				var queue: Array = buffered_taps.get(id, [])
				if queue.size() < actor.remaining_parts.size():
					queue.append({"yaw": actor.aim_yaw, "pitch": actor.aim_pitch})
					buffered_taps[id] = queue
				return
			if not held_bodies.has(id):
				return
			var prop: RumblePickup = pickups.get(held_bodies[id])
			if not prop or prop.holder_id != id or prop.remaining_parts.is_empty():
				return
			var charge := clampf(elapsed / Catalog.FULL_CHARGE_SECONDS, 0.0, 1.0)
			var keys := keyboard_keys_left(actor)
			if keys > 0:
				var count := mini(keys, LoadoutRules.KEY_BLAST_SIZE) if charge >= LoadoutRules.KEY_BLAST_CHARGE else 1
				_fire_keyboard(actor, prop, count, now)
				return
			var component_id := prop.remaining_parts[0]
			var release_id := int(payload.get("release_id", 0))
			if release_id > 0:
				actor.set_meta("last_release", release_id)
			var deploys_minion := actor.weapon_kind == MINION_KIND and uses_alt(id, MINION_KIND) \
				and minions.size() < MAX_MINIONS and not _other_minion_batch_alive(id, prop)
			var spec := Catalog.component(actor.weapon_kind, component_id)
			if prop.kind == "helicopter_key" or component_id == "memo":
				charge = 0.0
			var direction := actor.shot_direction() if component_id == "memo" else actor.get_aim_direction()
			var source := prop.component_world_transform(component_id)
			var release := Transform3D(source.basis.orthonormalized(), source * spec.bounds.get_center())
			if prop.kind == Catalog.OFFICE_DOOR:
				release.basis = Basis(Vector3.UP, actor.aim_yaw)
			var whole := prop.throws_whole(component_id)
			var frame := prop.full_size_pose() if whole else Transform3D(release.basis, release.origin - release.basis * spec.bounds.get_center())
			if whole:
				release.origin = frame * Catalog.assembly_bounds(prop.kind, prop.remaining_parts).get_center()
			var offset := _throw_release_offset(actor, prop, frame, release.origin, whole)
			if not offset.is_finite():
				_action_notice(id, "There is no room to throw this here.")
				return
			release.origin += offset
			direction = _throw_direction(actor, prop, release.origin, direction)
			var inherited := prop.component_velocity(component_id)
			if whole:
				# Launch the same rigid body so every remaining book travels with it.
				prop.drive_hold(frame.translated(offset))
				_release_hold(id, false)
				if not prop.wind_hit.is_connected(_wind_object_hit):
					prop.wind_hit.connect(_wind_object_hit)
				prop.blow_loose(id, direction, lerpf(12, 20, charge), prop.kind)
				attack_ready[id] = now + float(spec.recovery) / actor.coffee_speed()
				actor.protected_until = 0.0
				_broadcast("combat_event", ["fire", id, 0, release.origin, prop.kind, component_id, "hard", 0.55, release_id])
				return
			if component_id == "memo":
				release.basis = Basis.looking_at(direction, Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP)
				inherited = Vector3.ZERO
			var remaining_parts := prop.remaining_parts.slice(1)
			prop.set_parts(remaining_parts)
			if deploys_minion:
				# Each monitor part becomes a little walking CRT that hops out toward the aim.
				var hop := Vector3(direction.x, 0.0, direction.z).normalized() * lerpf(3.0, 6.0, charge) + Vector3.UP * 3.0
				var bot := _spawn_minion(minion_serial + 1, id, Transform3D(Basis(Vector3.UP, actor.aim_yaw), release.origin - Vector3.UP * 0.3), hop)
				bot.set_meta("batch", _minion_batch(prop))
			else:
				_make_throw_room()
				projectile_serial += 1
				var shot := _spawn_shot(projectile_serial, id, actor.weapon_kind, component_id, charge, release, inherited + direction * float(spec.speed) * lerpf(1.0, 1.45, charge))
				shot.arm(id, actor.collision_rids() + _pickup_rids(prop))
				if component_id == "memo":
					shot.enable_handheld_drift()
				if actor.weapon_kind == "chair" and uses_alt(id, "chair"):
					shot.damage *= LoadoutRules.HOT_SEAT_DAMAGE_SCALE
					shot.set_meta("hot_seat", true)
				actor.apply_impulse(-direction * shot.mass * lerpf(0.6, 1.8, charge))
			attack_ready[id] = now + float(spec.recovery) / actor.coffee_speed()
			actor.protected_until = 0.0
			_broadcast("combat_event", ["fire", id, 0, release.origin, actor.weapon_kind, component_id, "hard", 0.55, release_id])
			if remaining_parts.is_empty():
				_release_hold(id)
				# A returning monitor counts as a new computer.
				prop.remove_meta("minion_batch")
				prop.set_available(false)
				if prop.dynamic_drop:
					_remove_drop(prop.pickup_id)
				elif prop.kind != Catalog.OFFICE_DOOR:
					pickup_returns[prop.pickup_id] = now + 18.0
			else:
				actor.set_weapon(prop.kind, remaining_parts)
		"shove":
			if now < float(attack_ready.get(id, 0.0)):
				return
			charge_starts.erase(id)
			attack_ready[id] = now + 0.65
			actor.protected_until = 0.0
			_broadcast("combat_event", ["shove", id, 0, actor.position, ""])
			for target: RumbleActor in actors.values():
				var offset := target.position - actor.position
				if target.actor_id != id and offset.length() < 2.1 and actor.get_aim_direction().dot(offset.normalized()) > 0.45 and _line_clear(actor.position + Vector3.UP, target.position + Vector3.UP):
					if _shield_blocks(target, actor.global_position):
						_shield_hit(target, id, target.position + Vector3.UP)
					else:
						_damage(target, id, 18.0, offset.normalized() * 9.0, "shove")
			# Shoves flatten enemy CRT bots; they sit low, so compare horizontally.
			var facing := actor.get_aim_direction()
			facing.y = 0.0
			for minion: Minion in minions.values():
				var offset := minion.position - actor.position
				var flat := Vector3(offset.x, 0.0, offset.z)
				if minion.owner_id != id and flat.length() < 2.1 and absf(offset.y) < 1.2 and facing.normalized().dot(flat.normalized()) > 0.3:
					_hit_minion(minion, id)


func _can_punch(actor: RumbleActor) -> bool:
	return phase in ["running", "overtime"] and actor.health > 0.0 and actor.weapon_kind.is_empty() \
		and not actor.at_workstation and not actor.piloting and not actor.riding \
		and actor.grapple_holder == 0 and actor.grapple_target == 0 \
		and not planes.has(actor.actor_id)


func _step_punch(actor: RumbleActor, delta: float, attack_held: bool) -> void:
	if not _can_punch(actor):
		actor.punch_left = 0.0
		actor.punch_queued = false
		return
	var previous := actor.punch_left
	actor.punch_left = maxf(0.0, previous - delta)
	var impact_time := RumbleActor.PUNCH_DURATION - RumbleActor.PUNCH_EXTENSION_TIME
	if previous > impact_time and actor.punch_left <= impact_time:
		_punch_contact(actor)
	if actor.punch_left <= 0.0 and (attack_held or actor.punch_queued):
		actor.punch_left = RumbleActor.PUNCH_DURATION
		actor.punch_queued = false
		actor.protected_until = 0.0
		_broadcast("combat_event", ["punch", actor.actor_id, 0, actor.position, ""])


func _punch_contact(actor: RumbleActor) -> void:
	var arm := actor.punch_arm_pose()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _punch_shape
	query.transform = arm.translated_local(Vector3.DOWN * RumbleActor.PUNCH_ARM_LENGTH * 0.5)
	query.collision_mask = 2 | Shot.BOSS_LAYER
	query.exclude = actor.collision_rids()
	var space := get_world_3d().direct_space_state
	var victim: RumbleActor
	var contact := Vector3.ZERO
	var closest := INF
	for hit: Dictionary in space.intersect_shape(query, 64):
		var limb := hit.collider as Node3D
		if arena.focus and limb == arena.focus.boss_body:
			var sight := _aim_query(actor, RumbleActor.PUNCH_ARM_LENGTH+0.7, actor.get_aim_direction(), Shot.BOSS_LAYER)
			if _hit_focus_boss(sight.get("collider"),actor.actor_id,10):
				return
			continue
		var target := _actor_for(limb)
		if not target or not _can_damage(target, actor.actor_id):
			continue
		var at := limb.global_position
		var distance := arm.origin.distance_squared_to(at)
		if distance >= closest:
			continue
		var blocker := PhysicsRayQueryParameters3D.create(arm.origin, at, RumblePickup.CARRY_SOLIDS, query.exclude)
		if not space.intersect_ray(blocker).is_empty():
			continue
		victim = target
		contact = at
		closest = distance
	if victim:
		if _shield_blocks(victim, actor.global_position):
			_shield_hit(victim, actor.actor_id, contact)
		else:
			_damage(victim, actor.actor_id, 10.0, actor.get_aim_direction() * 2.0, "fists", contact, "", false)


func _grapple_candidate(actor: RumbleActor) -> RumbleActor:
	if not actor.weapon_kind.is_empty() or actor.health <= 0.0 or actor.piloting or actor.grapple_holder != 0 or actor.grapple_target != 0 or phase not in ["running", "overtime"]:
		return null
	var eye := actor.grapple_eye()
	var query := PhysicsRayQueryParameters3D.create(eye, eye + actor.get_aim_direction() * GRAPPLE_REACH, 1 | 2 | 4)
	query.exclude = actor.collision_rids()
	var target := _actor_for(get_world_3d().direct_space_state.intersect_ray(query).get("collider"))
	if target and target.grapple_holder == 0 and target.grapple_target == 0 and _can_damage(target, actor.actor_id):
		return target
	return null


func _grapple_intact(actor: RumbleActor, target: RumbleActor) -> bool:
	return _can_damage(target, actor.actor_id) and actor.health > 0.0 and not actor.piloting and actor.position.distance_to(target.position) <= GRAPPLE_BREAK_DISTANCE and _line_clear(actor.position + Vector3.UP, target.position + Vector3.UP)


func _end_grapple(id: int) -> void:
	var actor: RumbleActor = actors.get(id)
	if not actor:
		return
	var other: RumbleActor = actors.get(actor.grapple_target if actor.grapple_target != 0 else actor.grapple_holder)
	for participant: RumbleActor in [actor, other]:
		if participant:
			participant.grapple_target = 0
			participant.grapple_holder = 0
			participant.escape_time = 0.0


func _action_notice(id: int, message: String, kind := "warning") -> void:
	if id == multiplayer.get_unique_id():
		announce(message, kind)
	elif id in _connected_recipients():
		announce.rpc_id(id, message, kind)


func _can_reach_pickup(actor: RumbleActor, prop: RumblePickup) -> bool:
	var eye := actor.interaction_eye()
	var bounds := Catalog.assembly_bounds(prop.kind, prop.remaining_parts)
	var points: Array[Vector3] = [prop.nearest_point_to(eye), prop.interaction_point()]
	if prop.kind.begins_with("yard_"):
		# The top face of a tire or car can be covered by the next one up.
		# Test the exposed sides before rejecting a grab on the lower item.
		for side: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
			points.append(prop.to_global(bounds.get_center()+side*bounds.size*0.5))
	# A monitor can hide a desk's centre without hiding the whole desktop.
	for x in [-0.45, 0.0, 0.45]:
		for z in [-0.45, 0.0, 0.45]:
			points.append(prop.to_global(bounds.get_center() + Vector3(bounds.size.x * float(x), bounds.size.y * 0.48, bounds.size.z * float(z))))
	for point in points:
		if eye.distance_to(point) > PICKUP_REACH:
			continue
		var query := PhysicsRayQueryParameters3D.create(eye, point, 1 | 4)
		query.exclude = actor.collision_rids() + _pickup_rids(prop)
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			return true
	return false


func _pickup_rids(prop: RumblePickup) -> Array[RID]:
	return prop.collision_rids()


func _recoverable(piece: RumbleProjectile) -> bool:
	return piece != null and not piece.armed and not Catalog.FOOD.has(piece.kind) \
		and piece.kind not in Catalog.DESK_GRENADES and piece.kind not in ["keycap", Catalog.OFFICE_DOOR]


func _pickup_focus(actor: RumbleActor) -> Dictionary:
	var eye := actor.camera.global_position
	var aim := actor.get_aim_direction()
	var space := get_world_3d().direct_space_state
	var layers := 4 | Shot.FLIGHT_LAYER | Shot.DEBRIS_LAYER
	var ray := PhysicsRayQueryParameters3D.create(eye, eye + aim * PICKUP_REACH, 1 | layers)
	ray.exclude = actor.collision_rids()
	var held: RumblePickup = pickups.get(int(held_bodies.get(actor.actor_id, -1)))
	if held:
		ray.exclude = ray.exclude + _pickup_rids(held)
	var direct := space.intersect_ray(ray)
	var surface := _pickup_for(direct.get("collider"))
	if surface and (not surface.available or surface.holder_id != 0):
		surface = null
	var direct_piece := direct.get("collider") as RumbleProjectile
	if _recoverable(direct_piece) and actor.position.distance_to(direct_piece.position) <= PICKUP_REACH:
		return direct
	if surface and not _shelved_book(surface, direct).is_empty():
		return direct

	# Gather nearby shapes once, then rank their owners by angle to the crosshair.
	var nearby := PhysicsShapeQueryParameters3D.new()
	if _pickup_search.radius != PICKUP_REACH:
		_pickup_search.radius = PICKUP_REACH
	nearby.shape = _pickup_search
	nearby.transform.origin = eye
	nearby.collision_mask = layers
	nearby.exclude = ray.exclude
	var seen := {}
	var best := direct if surface else {}
	var best_score := INF
	for entry in space.intersect_shape(nearby, 256):
		var prop := _pickup_for(entry.collider)
		var piece := entry.collider as RumbleProjectile
		var target: Node3D = prop if prop else piece
		if not target or seen.has(target):
			continue
		seen[target] = true
		if prop:
			if not prop.available or prop.holder_id != 0:
				continue
			# A desktop hit can yield to an item sitting on that desktop.
			if surface and prop.support_id != surface.pickup_id and not (prop.dynamic_drop and prop.interaction_point().distance_to(direct.position) < 0.65):
				continue
		elif not _recoverable(piece) or actor.position.distance_to(piece.position) > PICKUP_REACH:
			continue
		var point := prop.interaction_point() if prop else piece.global_position
		var offset := point - eye
		var distance := offset.length()
		var alignment := aim.dot(offset.normalized())
		if distance > PICKUP_REACH or alignment < cos(deg_to_rad(PICKUP_ASSIST_ANGLE)):
			continue
		var score := 1.0 - alignment + distance * 0.001
		if score >= best_score:
			continue
		ray.to = point
		var blocker := space.intersect_ray(ray).get("collider") as Node3D
		if blocker and blocker != target and (not prop or _pickup_for(blocker) != prop):
			continue
		best_score = score
		best = {"collider": target}
	return best


func _pickup_for(collider: Object) -> RumblePickup:
	if collider is RumblePickup:
		return collider
	return collider.get_meta("pickup_ref") as RumblePickup if collider is Node and collider.has_meta("pickup_ref") else null


func _shelved_book(prop: RumblePickup, hit: Dictionary) -> String:
	if prop.kind != "bookcase" or "frame" not in prop.remaining_parts or not hit.has("shape"):
		return ""
	var owner := prop.shape_owner_get_owner(prop.shape_find_owner(int(hit.shape)))
	var part := str(owner.get_meta("component_id", "")) if owner else ""
	return part if part.begins_with("book_") else ""


func _actor_for(collider: Object) -> RumbleActor:
	if collider is RumbleActor:
		return collider
	return collider.get_meta("actor") as RumbleActor if collider is Node and collider.has_meta("actor") else null


func _direct_hit_zone(collider: Object) -> int:
	return int(collider.get_meta("hit_zone", Actor.ActiveRagdoll.HitZone.BODY))


func _direct_hit_scale(zone: int) -> float:
	match zone:
		Actor.ActiveRagdoll.HitZone.HEAD:
			return HEAD_HIT_DAMAGE_SCALE
		Actor.ActiveRagdoll.HitZone.LIMB:
			return LIMB_HIT_DAMAGE_SCALE
	return 1.0


func _aim_query(actor: RumbleActor, distance: float, direction := Vector3.ZERO, extra_mask := 0) -> Dictionary:
	var origin := actor.interaction_eye()
	if direction.is_zero_approx():
		direction = actor.get_aim_direction()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * distance, 1 | 2 | 4 | RumblePickup.HELD_SHIELD_LAYER | extra_mask)
	query.exclude = actor.collision_rids()
	# Never let your own carried furniture block your aiming ray.
	var held: RumblePickup = pickups.get(int(held_bodies.get(actor.actor_id, -1)))
	if held and held.holder_id == actor.actor_id:
		query.exclude.append_array(held.collision_rids())
	return get_world_3d().direct_space_state.intersect_ray(query)


func bot_aim_spread_scale() -> float:
	# Spread is sampled over a disk, so its area grows with the square of the radius.
	return 1.0 / sqrt(ONLINE_BOT_ACCURACY) if dedicated and not private_session else 1.0


func _throw_direction(actor: RumbleActor, prop: RumblePickup, center: Vector3, direction: Vector3, bot_spread := true) -> Vector3:
	var eye := actor.interaction_eye()
	var query := PhysicsRayQueryParameters3D.create(eye, eye + direction * 75.0, 1 | 2 | 4 | RoofAccess.HELICOPTER_LAYER | Shot.BOSS_LAYER, actor.collision_rids() + _pickup_rids(prop))
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var aim_at: Vector3 = hit.get("position", eye + direction * 75.0)
	var offset := aim_at - center
	var launch := offset.normalized() if offset.dot(direction) > 0.0 else direction
	if actor.is_bot and bot_spread:
		# Sample a cone around the actual release direction; close throws stay tighter.
		var spread: float = BOT_THROW_SPREAD * smoothstep(2.0, 10.0, aim_at.distance_to(eye)) \
			* Bot.AIM_SCALE[private_bot_difficulty if private_session else Bot.Difficulty.NORMAL] * bot_aim_spread_scale()
		var up := Vector3.RIGHT if absf(launch.y) > 0.99 else Vector3.UP
		var basis := Basis.looking_at(launch, up)
		var lateral := Vector2.from_angle(randf() * TAU) * tan(spread * sqrt(randf()))
		launch = basis * Vector3(lateral.x, lateral.y, -1.0).normalized()
	return launch


## Detach at the physical component unless the grip has clipped or lagged behind.
## A whole assembly must have room to regain its full size before it can launch.
func _throw_release_offset(actor: RumbleActor, prop: RumblePickup, frame: Transform3D, center: Vector3, whole: bool, aim := Vector3.ZERO) -> Vector3:
	var eye := actor.interaction_eye()
	if aim.is_zero_approx():
		aim = actor.get_aim_direction()
	var parts := prop.remaining_parts if whole else prop.remaining_parts.slice(0, 1)
	var shapes := Catalog.physics_shapes(prop.kind, parts)
	var excluded := prop.collision_rids()
	var space := get_world_3d().direct_space_state
	var chest := actor.global_position + Vector3.UP * 1.2
	var candidates: Array[Vector3] = [center, chest + aim * 0.35, chest, chest - aim * 0.4, eye]
	var door := prop.kind == Catalog.OFFICE_DOOR
	if whole:
		candidates = [center, chest + aim * 1.25, chest + aim * 1.75]
	elif door:
		var release_height := actor.global_position + Vector3.UP * 1.36
		var forward := -frame.basis.z
		candidates = [center, release_height + forward * 1.25, release_height + forward * 1.75]
	var raised: Array[Vector3] = []
	var parapet_span := 0.0
	if map_id == "annex" and actor.position.y > Arena.SECOND_FLOOR_Y - 0.15:
		var level_aim := Vector3(aim.x, 0, aim.z).normalized()
		var probe := actor.position + Vector3.UP * 0.5
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe, probe + level_aim * 1.5, 1))
		if not wall.is_empty() and wall.collider.has_meta("annex_parapet") and _line_clear(eye, eye + aim * 1.5):
			parapet_span = probe.distance_to(wall.position) + 0.55
			raised = [eye, eye + Vector3.UP * 0.22, eye + Vector3.UP * 0.44]
			candidates = raised + candidates
	for candidate: Vector3 in candidates:
		if actor.position.distance_to(candidate) > 4.5 or not _line_clear(eye, candidate):
			continue
		var offset := candidate - center
		var lifted := candidate in raised
		if whole:
			if not _clear_release(actor, prop, frame.translated(offset)):
				continue
			if not lifted:
				return offset
		var clear := true
		var travel := _throw_direction(actor, prop, candidate, aim, false) * parapet_span if lifted else Vector3.ZERO
		for entry in shapes:
			var fraction := RumblePickup.clear_visual_travel(space, entry.shape, frame.translated(offset) * entry.transform, travel, excluded)
			if fraction < (0.999 if lifted else 0.0):
				clear = false
				break
		if clear:
			return offset
	return Vector3.INF if whole or door else eye - center


func _hold_pose(actor: RumbleActor, prop: RumblePickup) -> Transform3D:
	return prop.carry_pose(actor.global_position + Vector3.UP * 1.2, actor.aim_yaw, actor.aim_pitch,
		float(hold_lift.get(actor.actor_id, 0.0)), actor.guard_amount if prop.can_block() else 0.0, is_shielding(actor))


## True when this employee has this item's upgrade.
func uses_alt(id: int, kind: String) -> bool:
	return kind in PackedStringArray(loadouts.get(id, PackedStringArray()))


func is_shielding(actor: RumbleActor) -> bool:
	return actor.weapon_kind in LoadoutRules.SHIELD_KINDS and actor.health > 0.0 and uses_alt(actor.actor_id, actor.weapon_kind)


func is_blocking(actor: RumbleActor) -> bool:
	var prop := actor._rig.held_pickup
	return phase in ["running", "overtime"] and actor.health > 0.0 and is_instance_valid(prop) \
		and prop.holder_id == actor.actor_id and (is_shielding(actor) or (actor.blocking and not actor.guard_exhausted and prop.can_block()))


func _step_guard(actor: RumbleActor, input: Dictionary, delta: float) -> void:
	if phase not in ["running", "overtime"] or actor.health <= 0.0:
		return
	if not bool(input.get("block", false)):
		actor.guard_stamina = move_toward(actor.guard_stamina, 1.0, delta / 2.0)
		if actor.guard_stamina >= 1.0:
			actor.guard_exhausted = false
		return
	var prop := actor._rig.held_pickup
	if not is_instance_valid(prop) or not prop.can_block() or is_shielding(actor) \
			or planes.has(actor.actor_id) or not actor.wants_block(input):
		return
	var mass := Catalog.physics_mass(prop.kind, prop.remaining_parts)
	var duration := lerpf(5.0, 2.0, clampf(inverse_lerp(1.0, 35.0, mass), 0.0, 1.0))
	_spend_guard(actor, prop, delta / duration)


func _spend_guard(actor: RumbleActor, prop: RumblePickup, amount: float) -> void:
	actor.guard_stamina = maxf(0.0, actor.guard_stamina - amount)
	if actor.guard_stamina <= 0.0:
		actor.guard_exhausted = true
		actor.blocking = false
		prop.blocking = false


func keyboard_keys_left(actor: RumbleActor) -> int:
	var parts := actor.remaining_parts
	if actor.weapon_kind != "keyboard" or parts.is_empty() or not LoadoutRules.is_key_row(parts[0]):
		return 0
	return parts.size() - int(parts[-1] == "case")


func _fire_keyboard(actor: RumbleActor, prop: RumblePickup, count: int, now: float) -> void:
	var id := actor.actor_id
	var first_key := prop.remaining_parts[0]
	var first_source := prop.component_world_transform(first_key)
	var first_origin: Vector3 = first_source * Catalog.component(prop.kind, first_key).bounds.get_center()
	var release := _throw_release_offset(actor, prop, Transform3D(first_source.basis.orthonormalized(), first_source.origin), first_origin, false)
	first_origin += release
	var origin := first_origin
	var direction := _throw_direction(actor, prop, first_origin, actor.get_aim_direction())
	var blast := count > 1
	var up := Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP
	var basis := Basis.looking_at(direction, up)
	var volley := {"hits": {}, "blocks": {}, "origin": origin}
	var exclusions := actor.collision_rids() + _pickup_rids(prop)
	for index in count:
		# Spray each key from its own spot on the keyboard, not one shared point.
		var key := prop.remaining_parts[index]
		var key_origin: Vector3 = (prop.component_world_transform(key)
			* Catalog.component(prop.kind, key).bounds.get_center()) + release
		var pellet := direction
		if blast:
			var radius := LoadoutRules.KEY_BLAST_SPREAD * lerpf(0.35, 1.0, float(index) / float(count - 1))
			var lateral := Vector2.from_angle(TAU * float(index) / float(count)) * radius
			pellet = (basis * Vector3(lateral.x, lateral.y, -1.0)).normalized()
		_make_throw_room()
		projectile_serial += 1
		var velocity := prop.component_velocity(key) + pellet * LoadoutRules.KEY_SHOT_SPEED
		var shot := _spawn_shot(projectile_serial, id, "keycap", "key", 0.0, Transform3D(basis, key_origin), velocity)
		shot.arm(id, exclusions)
		shot.damage = LoadoutRules.KEY_SHOT_DAMAGE
		shot.knockback = LoadoutRules.KEY_SHOT_KNOCKBACK
		if blast:
			shot.set_meta("key_volley", volley)
	attack_ready[id] = now + (LoadoutRules.KEY_BLAST_RECOVERY if blast else LoadoutRules.KEY_SHOT_INTERVAL) / actor.coffee_speed()
	actor.protected_until = 0.0
	_broadcast("combat_event", ["fire", id, 0, origin, "keycap", "key"])
	var remaining := prop.remaining_parts.slice(count)
	prop.set_parts(remaining)
	if remaining.is_empty():
		_release_hold(id)
		prop.set_available(false)
		if prop.dynamic_drop:
			_remove_drop(prop.pickup_id)
		else:
			pickup_returns[prop.pickup_id] = now + 18.0
	else:
		actor.set_weapon(prop.kind, remaining)


## Sets the carried Riot Shield down upright in front of its holder as cover.
func _place_shield(actor: RumbleActor) -> void:
	var prop: RumblePickup = pickups.get(int(held_bodies.get(actor.actor_id, -1)))
	if not prop:
		return
	# Leave it exactly where it was held, as it looked on screen.
	var pose := prop.shield_pose(actor.global_position, actor.aim_yaw)
	if not _clear_release(actor, prop, pose):
		_action_notice(actor.actor_id, "There is no room to place the shield here.")
		return
	# Move it while still held so the hinged parts follow, then let go.
	prop.drive_hold(pose)
	prop.planted = true
	prop.planted_by = actor.actor_id
	_release_hold(actor.actor_id, false)
	for body: RigidBody3D in prop._bodies.values():
		body.freeze = true
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
	prop.freeze = true
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	if prop.dynamic_drop:
		drop_expirations.erase(prop.pickup_id)
	_broadcast("combat_event", ["place", actor.actor_id, 0, pose.origin, prop.kind])


func _recall_belongings(id: int) -> void:
	for minion: Minion in minions.values():
		if minion.owner_id == id:
			_destroy_minion(minion, 0)
	for prop: RumblePickup in pickups.values():
		if prop.planted and prop.planted_by == id and prop.available:
			prop.planted = false
			prop.planted_by = 0
			prop.set_available(false)
			if prop.dynamic_drop:
				_remove_drop(prop.pickup_id)
			else:
				pickup_returns[prop.pickup_id] = _now() + 18.0


## A blocked hit knocks one piece off the shield; the last piece breaks it.
func _shield_hit(target: RumbleActor, attacker: int, at: Vector3) -> void:
	_broadcast("combat_event", ["block", target.actor_id, attacker, at, target.weapon_kind])
	var prop: RumblePickup = pickups.get(int(held_bodies.get(target.actor_id, -1)))
	if prop and prop.holder_id == target.actor_id and not prop.remaining_parts.is_empty():
		_break_piece(prop, prop.remaining_parts[0])


## A raised Riot Shield stops hits arriving from in front of its holder.
func _shield_blocks(target: RumbleActor, source: Vector3) -> bool:
	if not is_shielding(target) or not is_blocking(target):
		return false
	var toward := source - target.global_position
	toward.y = 0.0
	var facing := target.get_aim_direction()
	facing.y = 0.0
	return toward.length_squared() > 0.0001 and facing.normalized().dot(toward.normalized()) > LoadoutRules.SHIELD_FACING


## Hot Seat: the target sits pinned in a chair for a moment.
func _seat(target: RumbleActor) -> void:
	if target.health <= 0.0:
		return
	_end_grapple(target.actor_id)
	target.seated_until = _now() + LoadoutRules.SEAT_SECONDS
	_broadcast("combat_event", ["seat", 0, target.actor_id, target.global_position + Vector3.UP * 0.6, "chair"])


@rpc("authority", "reliable")
func desk_message(quarter: int, stamp: String, sender: String, text: String) -> void:
	if quarter < round_number:
		return
	var entry := {"round": quarter, "sender": sender, "stamp": stamp, "text": text}
	chat_history.append(entry)
	if chat_history.size() > CHAT_LIMIT:
		chat_history.pop_front()
	if ui and quarter == round_number:
		ui.receive_message(entry)


func _blow(actor: RumbleActor, tool: RumblePickup) -> void:
	var eye := actor.grapple_eye()
	var aim := actor.get_aim_direction()
	var exclusions := actor.collision_rids() + tool.collision_rids()
	_broadcast("combat_event", ["gust", actor.actor_id, 0, eye, "leaf_blower"])
	for victim: RumbleActor in actors.values():
		if not _can_damage(victim, actor.actor_id):
			continue
		var chest := victim._rig.bodies[1].global_position
		if not _gust_reaches(eye, aim, chest, exclusions + victim.collision_rids()):
			continue
		_end_grapple(victim.actor_id)
		if victim.riding:
			segway.park(actors)
		var launch := (aim + Vector3.UP * 0.20).normalized()
		victim._rig.launch_gust(actor.actor_id, launch, lerpf(16, 9, eye.distance_to(chest) / GUST_RANGE))
	# Give even floor-level props enough lift to clear the carpet.
	var flow := Vector3(aim.x, maxf(0.20, aim.y + 0.20), aim.z).normalized()
	for prop: RumblePickup in pickups.values():
		if prop.freeze or not prop.available or eye.distance_squared_to(prop.position) > (GUST_RANGE + 4.0) ** 2:
			continue
		var center := prop.global_transform * prop.center_of_mass
		if not _gust_reaches(eye, aim, center, exclusions + prop.collision_rids()):
			continue
		var mass_kg := Catalog.physics_mass(prop.kind, prop.remaining_parts)
		var speed := _gust_object_speed(mass_kg, eye.distance_to(center))
		if not prop.wind_hit.is_connected(_wind_object_hit):
			prop.wind_hit.connect(_wind_object_hit)
		prop.blow_loose(actor.actor_id, flow, speed)
		_settle_supported_props(prop)
	for piece: RumbleProjectile in projectiles.values():
		if piece.armed or piece.is_office_rocket() or Catalog.FOOD.has(piece.kind) or not _gust_reaches(eye, aim, piece.position, exclusions):
			continue
		piece.linear_velocity = flow * _gust_object_speed(piece.mass, eye.distance_to(piece.position))
		var spec := Catalog.component(piece.kind, piece.component_id)
		piece.damage = spec.damage
		piece.knockback = spec.knockback
		piece.charged = 0.0
		if piece.has_meta("hot_seat"):
			piece.remove_meta("hot_seat")
		piece.arm(actor.actor_id, actor.collision_rids())


func _gust_reaches(eye: Vector3, aim: Vector3, point: Vector3, exclusions: Array[RID]) -> bool:
	var offset := point - eye
	if offset.length_squared() > GUST_RANGE * GUST_RANGE or aim.dot(offset.normalized()) < 0.87:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, point, 1 | 2 | 4)
	query.exclude = exclusions
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _gust_object_speed(mass_kg: float, distance: float) -> float:
	return clampf(25.0 / (1.0 + 0.20 * sqrt(mass_kg)), 6.0, 22.0) * lerpf(1.0, 0.72, distance / GUST_RANGE)


func _wind_object_hit(victim: Node, owner_id: int, speed: float, motion: Vector3, point: Vector3, source := "leaf_blower") -> void:
	var damage := clampf(speed * 2.6, 8, 55)
	if _hit_focus_boss(victim,owner_id,damage):
		return
	if victim is RumbleActor and actors.has(owner_id) and _can_damage(victim, owner_id):
		_damage(victim, owner_id, damage, motion.normalized() * minf(speed, 10), source, point)
		_broadcast("combat_event", ["gust_crash", owner_id, victim.actor_id, point, "leaf_blower"])


func _check_gust_crash(victim: RumbleActor, delta: float) -> void:
	var rig := victim._rig
	if not _can_damage(victim, rig.gust_owner):
		rig.clear_gust()
		return
	var mirror_launch := rig.gust_owner == 0 and arena.focus != null
	var impact := rig.gust_contact(delta,mirror_launch)
	if impact.is_empty():
		return
	if mirror_launch:
		_damage(victim,0,victim.health,Vector3.ZERO,"mirror_ball",impact.point)
		return
	var prop := _pickup_for(impact.obstacle)
	if prop and prop.available and prop.holder_id == 0 and not _reserved_tool(prop) and prop.kind not in Catalog.OBJECTIVE_ITEMS:
		for part in prop.remaining_parts.slice(0, clampi(int(impact.speed / 3.5), 1, 4)):
			if projectiles.size() >= 64:
				break
			_break_piece(prop, part, impact.motion * 0.8 + Vector3.UP)
		if prop.available:
			prop.apply_central_impulse(impact.motion * prop.mass * 0.8)
	_damage(victim, impact.owner, clampf(impact.speed * 3.0, 12, 55), Vector3.ZERO, "leaf_blower", impact.point)
	_broadcast("combat_event", ["gust_crash", impact.owner, victim.actor_id, impact.point, "leaf_blower"])


func _saw_contact(actor: RumbleActor, saw: RumblePickup) -> void:
	var eye := actor.grapple_eye()
	var direction := actor.get_aim_direction()
	var query := PhysicsRayQueryParameters3D.create(eye, eye + direction * 2.35, 1 | 2 | 4 | 32 | Shot.BOSS_LAYER)
	query.exclude = actor.collision_rids() + saw.collision_rids()
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_broadcast("combat_event", ["saw", actor.actor_id, 0, eye, "chainsaw"])
	if hit.is_empty():
		return
	var collider: Node = hit.collider
	if _hit_focus_boss(collider,actor.actor_id,23):
		return
	if collider.has_meta("tree_index"):
		var index := int(collider.get_meta("tree_index"))
		if arena.felled_mask & (1 << index):
			return
		if not _make_body_room():
			_action_notice(actor.actor_id, "Too much loose furniture for another tree.")
			return
		var pose := arena.yard_trees[index].global_transform
		arena.set_felled_mask(arena.felled_mask | (1 << index))
		var log := _new_pickup("felled_tree", Catalog.component_ids("felled_tree"), pose)
		var fall := Vector3(direction.x, 0, direction.z).normalized()
		log.linear_velocity = fall * 1.6 + Vector3.UP * 0.65
		log.angular_velocity = Vector3.UP.cross(fall) * 2.7
		_broadcast("combat_event", ["timber", actor.actor_id, 0, hit.position, "felled_tree"])
	elif collider is Minion:
		_hit_minion(collider, actor.actor_id)
	else:
		var victim := _actor_for(collider)
		if victim:
			if _shield_blocks(victim, eye):
				_shield_hit(victim, actor.actor_id, hit.position)
			else:
				_damage(victim, actor.actor_id, 23, direction * 1.5, "chainsaw", hit.position)


func _new_pickup(kind: String, parts: PackedStringArray, pose: Transform3D) -> RumblePickup:
	pickup_serial += 1
	var prop := Pickup.new()
	prop.pickup_id = pickup_serial
	prop.kind = kind
	prop.dynamic_drop = true
	prop.simulation_enabled = multiplayer.is_server()
	prop.set_parts(parts)
	prop.transform = pose
	add_child(prop)
	prop.set_meta("home_pose", pose)
	pickups[prop.pickup_id] = prop
	drop_expirations[prop.pickup_id] = _now() + 60.0
	if kind in Catalog.OBJECTIVE_ITEMS:
		roof.items[kind] = prop
	return prop


func _make_body_room() -> bool:
	_expire_drops()
	# Keep a slot for each unique objective, plus room to scatter an airborne wreck.
	var reserved := Catalog.OBJECTIVE_ITEMS.size() - roof.items.size()
	if roof.health > 0.0:
		reserved += Catalog.component_ids("helicopter_wreck").size()
	if drop_expirations.size() < 32 - reserved:
		return true
	for id: int in drop_expirations.keys():
		var prop: RumblePickup = pickups.get(id)
		if prop and not _reserved_tool(prop) and prop.kind not in Catalog.OBJECTIVE_ITEMS and prop.holder_id == 0 and prop.sleeping:
			var nearby := false
			for actor: RumbleActor in actors.values():
				nearby = nearby or actor.position.distance_to(prop.position) < 5.0
			if not nearby:
				_remove_drop(id)
				return true
	return false


func _give_starter(actor: RumbleActor) -> void:
	_release_hold(actor.actor_id)
	if not multiplayer.is_server() or not _make_body_room():
		return
	var prop := _new_pickup("chair", Catalog.component_ids("chair"), Transform3D(Basis(Vector3.UP, actor.aim_yaw), actor.position))
	# Spawning a new loadout is explicit; normal grabs never relocate an object.
	prop.reset_home(_hold_pose(actor, prop), prop.remaining_parts)
	_take_hold(actor, prop)


func _take_hold(actor: RumbleActor, prop: RumblePickup) -> void:
	_release_hold(actor.actor_id)
	prop.begin_hold(actor.actor_id, actor.collision_rids())
	actor._rig.held_pickup = prop
	held_bodies[actor.actor_id] = prop.pickup_id
	pickup_returns.erase(prop.pickup_id)
	actor.set_meta("physical_hold", true)
	actor.set_weapon(prop.kind, prop.remaining_parts)
	prop.blocking = is_blocking(actor)
	actor._world_carry.visible = false
	actor._view_carry.visible = false
	_settle_supported_props(prop)


func _consume_food(actor: RumbleActor) -> void:
	var prop: RumblePickup = pickups.get(int(held_bodies.get(actor.actor_id, -1)))
	if not prop or not prop.dynamic_drop or prop.holder_id != actor.actor_id or not Catalog.FOOD.has(prop.kind):
		return
	var food: Dictionary = Catalog.FOOD[prop.kind]
	if prop.kind == "rotten_banana":
		actor.poison_doses.append(FOOD_POISON_SECONDS)
		actor.poisoned = true
		_action_notice(actor.actor_id, "That banana was rotten.")
	elif prop.kind == "coffee":
		actor.coffee_until = _now() + COFFEE_SECONDS
	else:
		actor.health = minf(100.0, actor.health + float(food.heal))
	_remove_drop(prop.pickup_id)


## Smoke Break: a hit from the vape pen starts the munchies.
func _take_vape_hit(actor: RumbleActor, pen: RumblePickup) -> void:
	actor.set_meta("munchies_until", _now() + LoadoutRules.MUNCHIES_SECONDS)
	_broadcast("combat_event", ["vape", actor.actor_id, 0, actor.position + Vector3.UP * 1.6, "vape_pen"])
	_action_notice(actor.actor_id, "Munchies! Eat what you're holding.")
	_remove_drop(pen.pickup_id)


func has_munchies(actor: RumbleActor) -> bool:
	return float(actor.get_meta("munchies_until", 0.0)) > _now()


## With the munchies, any ordinary held item can be eaten (food keeps its own effect).
func can_munch(actor: RumbleActor, prop: RumblePickup) -> bool:
	return has_munchies(actor) and actor.health > 0.0 and not Catalog.FOOD.has(prop.kind) 		and prop.kind not in Catalog.OBJECTIVE_ITEMS and prop.kind not in POWER_TOOLS 		and prop.kind not in Catalog.DESK_GRENADES and prop.kind not in ["rpg", "vape_pen"]


func _munch(actor: RumbleActor, prop: RumblePickup) -> void:
	actor.health = minf(100.0, actor.health + LoadoutRules.MUNCH_HEAL)
	_broadcast("combat_event", ["munch", actor.actor_id, 0, actor.position + Vector3.UP * 1.6, prop.kind])
	charge_starts.erase(actor.actor_id)
	if prop.dynamic_drop:
		_remove_drop(prop.pickup_id)
		return
	# Office furniture comes back later, like a used-up supply.
	_release_hold(actor.actor_id)
	prop.set_available(false)
	if prop.kind != Catalog.OFFICE_DOOR:
		pickup_returns[prop.pickup_id] = _now() + 18.0


## Smoke Break: knocked-out enemies sometimes drop a vape pen.
func _drop_vape(target: RumbleActor) -> void:
	if not _make_body_room():
		return
	var pen := _new_pickup("vape_pen", Catalog.component_ids("vape_pen"), Transform3D(Basis.IDENTITY, target.position + Vector3.UP))
	pen.walk_through = true
	drop_expirations[pen.pickup_id] = _now() + LoadoutRules.VAPE_DROP_SECONDS


func _update_food_poison(delta: float) -> void:
	for actor: RumbleActor in actors.values():
		if actor.actor_id == roof.pilot or actor.poison_doses.is_empty():
			continue
		var seconds := 0.0
		for i in range(actor.poison_doses.size() - 1, -1, -1):
			seconds += minf(delta, actor.poison_doses[i])
			actor.poison_doses[i] -= delta
			if actor.poison_doses[i] <= 0.000001:
				actor.poison_doses.remove_at(i)
		actor.poisoned = not actor.poison_doses.is_empty()
		_damage(actor, 0, seconds * FOOD_POISON_PER_SECOND, Vector3.ZERO, "food_poison")


func _clear_release(actor: RumbleActor, prop: RumblePickup, pose: Transform3D) -> bool:
	var center := pose * Catalog.assembly_bounds(prop.kind, prop.remaining_parts).get_center()
	return _line_clear(actor.position + Vector3.UP * 1.2, center) and prop.release_is_clear(pose)


func _can_drop_held(actor: RumbleActor) -> bool:
	var prop: RumblePickup = pickups.get(int(held_bodies.get(actor.actor_id, -1)))
	if not prop or (not prop.carry_blocked and _clear_release(actor, prop, prop.full_size_pose())):
		return true
	_action_notice(actor.actor_id, "There is no room to drop this here.")
	return false


func _release_hold(id: int, check_clearance: bool = true) -> void:
	buffered_taps.erase(id)
	charge_starts.erase(id)
	hold_lift.erase(id)
	var prop: RumblePickup = pickups.get(int(held_bodies.get(id, -1)))
	var actor: RumbleActor = actors.get(id)
	held_bodies.erase(id)
	if prop:
		if check_clearance and multiplayer.is_server() and actor and prop.available and not prop.remaining_parts.is_empty():
			var pose := prop.full_size_pose()
			if prop.carry_blocked or not _clear_release(actor, prop, pose):
				_release_blocked_prop(actor, prop)
			else:
				prop.drive_hold(pose)
		prop.end_hold()
		if prop.dynamic_drop:
			drop_expirations[prop.pickup_id] = _now() + 60.0
	if actor:
		actor._rig.held_pickup = null
		actor.set_meta("physical_hold", false)
		actor.set_weapon("")


func _release_blocked_prop(actor: RumbleActor, prop: RumblePickup) -> void:
	var pose := prop.global_transform
	var bounds := Catalog.assembly_bounds(prop.kind, prop.remaining_parts)
	var anchor := actor.position + Vector3.UP * maxf(1.1, bounds.size.y * 0.6)
	var distance := clampf(Vector2(bounds.size.x, bounds.size.z).length() * 0.5 + 0.5, 0.9, 2.5)
	var facing := Basis(Vector3.UP, actor.aim_yaw)
	for direction: Vector3 in [-facing.z, facing.x, -facing.x, facing.z]:
		pose.origin = anchor + direction * distance - pose.basis * bounds.get_center()
		if _clear_release(actor, prop, pose):
			prop.drive_hold(pose)
			return
	# A forced release (for example a KO) must not trap a revived player
	# inside a solid prop. Reuse the supply return when the space is too tight.
	prop.set_available(false)
	if prop.kind in Catalog.OBJECTIVE_ITEMS:
		prop.set_meta("home_pose", roof._home(prop.kind))
	elif prop.kind in POWER_TOOLS:
		prop.set_meta("home_pose", Transform3D(Basis.IDENTITY, arena.power_tool_site(prop.kind)))
	if (not prop.dynamic_drop and prop.kind != Catalog.OFFICE_DOOR) or prop.kind in Catalog.OBJECTIVE_ITEMS or _reserved_tool(prop):
		pickup_returns[prop.pickup_id] = _now() + 2.0


func _drive_holds(delta: float = 0.0) -> void:
	for id: int in held_bodies.keys():
		var actor: RumbleActor = actors.get(id)
		var prop: RumblePickup = pickups.get(int(held_bodies[id]))
		if not actor or not prop or actor.health <= 0.0 or not prop.available or prop.remaining_parts.is_empty():
			_release_hold(id)
			continue
		prop.blocking = is_blocking(actor)
		var lift := 0.0
		if not is_shielding(actor):
			var target := _charge_fraction(float(charge_starts[id])) if charge_starts.has(id) else 0.0
			lift = move_toward(float(hold_lift.get(id, 0.0)), target, delta * 6.0)
			hold_lift[id] = lift
		prop.drive_clear_hold(_hold_pose(actor, prop), actor.position + Vector3.UP * 1.2)
		prop.set_component_highlight(prop.remaining_parts[0], charge_starts.has(id))
		if actor.remaining_parts != prop.remaining_parts:
			actor.set_weapon(prop.kind, prop.remaining_parts)


func _settle_supported_props(support: RumblePickup) -> void:
	for child: RumblePickup in pickups.values():
		if child.support_id != support.pickup_id or not child.available:
			continue
		child.sleeping = false
		for body: RigidBody3D in child._bodies.values():
			body.sleeping = false
		child.support_id = -1


func _focus_supplies(white: bool) -> void:
	if white:
		for prop: RumblePickup in pickups.values():
			if prop.has_meta("focus_prop") and prop.holder_id == 0 and prop.wind_owner == 0:
				_remove_drop(prop.pickup_id)
	elif arena.focus.mode not in [arena.focus.PLAY,arena.focus.HELL]:
		# Permanent dry islands in the aquarium, spaced around the arena.
		var sites := [9,12,17,20,41,44]
		var kinds: Array = arena.focus.PROPS[arena.focus.mode]
		for i in sites.size():
			if not _make_body_room():
				break
			var kind: String = kinds[i%kinds.size()]
			var at := arena.focus.center(sites[i])+Vector3.UP*0.25
			var item := _new_pickup(kind,Catalog.component_ids(kind),Transform3D(Basis.IDENTITY,at))
			item.set_meta("focus_prop",true)
	# Only map-authored furniture belongs to the set. Never recall a player's
	# weapon, a moving throw, a dynamic drop, or a projectile during live play.
	arena.focus.pending_desks.clear()
	for index in arena.pickup_spawns.size():
		var prop: RumblePickup = pickups[index]
		if prop.holder_id != 0 or prop.wind_owner != 0:
			continue
		if arena.focus.stage_supplies.has(index):
			if not white and arena.focus.mode == arena.focus.stage_supplies[index]:
				if not _restore_supply(prop,true,2|Pickup.HELD_SHIELD_LAYER):
					prop.set_available(false)
					pickup_returns[index] = _now()+0.4
			else:
				prop.set_available(false)
				pickup_returns.erase(index)
		elif index in arena.focus.extra_supplies:
			if white:
				prop.set_available(false)
			elif not prop.available:
				pickup_returns[index] = _now()
		elif white:
			arena.focus.pending_desks.append(index)
	if white:
		_restore_focus_desks()


func _crush_focus_furniture(at: Vector3) -> void:
	_mirror_sphere.radius = arena.focus.BALL_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _mirror_sphere
	query.transform.origin = at
	query.collision_mask = 4 | Shot.DEBRIS_LAYER | Pickup.HELD_SHIELD_LAYER
	for hit in get_world_3d().direct_space_state.intersect_shape(query,128):
		var debris := hit.collider as RumbleProjectile
		if debris and not debris.armed and projectiles.has(debris.projectile_id) and not debris.kind in Catalog.OBJECTIVE_ITEMS:
			_remove_shot(debris)
			continue
		var prop := _pickup_for(hit.collider)
		if not prop or not prop.available or _reserved_tool(prop) or prop.kind in Catalog.OBJECTIVE_ITEMS:
			continue
		if prop.wind_owner and not prop._wind_hits.has(arena.focus.boss_body.get_instance_id()):
			var speed := prop.linear_velocity.length()
			if speed >= 3:
				_hit_focus_boss(arena.focus.boss_body,prop.wind_owner,clampf(speed*2.6,8,55))
				if arena.focus.hp <= 0:
					return
		if prop.holder_id:
			_release_hold(prop.holder_id,false)
		_broadcast("combat_event",["desk_scatter",0,0,prop.position,prop.kind])
		prop.set_available(false)
		_settle_supported_props(prop)
		if prop.dynamic_drop:
			_remove_drop(prop.pickup_id)
		else:
			pickup_returns[prop.pickup_id] = _now()+18.0


func _focus_blast(at: Vector3, owner_id: int, radius: float, damage: float) -> void:
	if not arena.focus or not arena.focus.boss_body:
		return
	var center := arena.focus.subject
	if arena.focus.mode != arena.focus.TANK:
		center.y += 2.1 if arena.focus.mode == arena.focus.STROBE else 1.3
	var scale_factor := 1.0-smoothstep(2.0,radius,at.distance_to(center))
	if scale_factor > 0 and _line_clear(at,center):
		_hit_focus_boss(arena.focus.boss_body,owner_id,damage*scale_factor)


func _hit_focus_boss(collider: Object, owner_id: int, damage: float) -> bool:
	if not collider or not arena.focus or collider != arena.focus.boss_body or not multiplayer.is_server():
		return false
	if phase not in ["running","overtime"] or arena.focus.hp <= 0 or not arena.focus.boss_body.collision_layer or not actors.has(owner_id):
		return false
	arena.focus.hp = maxf(0,arena.focus.hp-damage)
	if arena.focus.hp == 0:
		arena.focus.refresh()
		_award_kills(owner_id,3)
		_broadcast("announce",["%s defeated %s  /  +%d PTS" % [actors[owner_id].nickname,arena.focus.TITLES[arena.focus.mode], 3 * KO_POINTS],"ko"])
		_check_overtime_lead()
	return true


func _restore_focus_desks() -> void:
	var pending := arena.focus.pending_desks
	for index: int in pending.duplicate():
		var prop: RumblePickup = pickups[index]
		if prop.holder_id != 0 or prop.wind_owner != 0:
			pending.erase(index)
			continue
		var support: int = prop.get_meta("home_support",-1)
		if support >= 0:
			if pending.has(support):
				continue
			var desk: RumblePickup = pickups[support]
			if desk.holder_id != 0 or desk.wind_owner != 0 or desk.position.distance_to(desk.home_position) > 0.5:
				pending.erase(index)
				continue
		# If someone is standing in the original desk space, wait rather than
		# materializing a desk through their ragdoll or carried shield.
		if _restore_supply(prop,true,2 | RumblePickup.HELD_SHIELD_LAYER):
			pending.erase(index)
			pickup_returns.erase(index)


func _restore_supply(prop: RumblePickup, force: bool = false, clearance_mask := 0) -> bool:
	# Installed doors are restored by the round reset, never by live restocks.
	if prop.kind == Catalog.OFFICE_DOOR and not force:
		return true
	if arena.focus and arena.focus.stage_supplies.has(prop.pickup_id) and arena.focus.stage_supplies[prop.pickup_id] != arena.focus.mode:
		if prop.holder_id == 0 and prop.wind_owner == 0:
			prop.set_available(false)
		return true
	if not force and arena.focus and arena.focus.mode == arena.focus.WHITE and prop.pickup_id in arena.focus.extra_supplies:
		return true
	if not force and (prop.available or prop.holder_id != 0):
		return true
	if not force and prop.kind == "coffee":
		var maker: RumblePickup = pickups.get(int(prop.get_meta("coffee_maker", -1)))
		if not maker or not maker.available or maker.holder_id != 0 or maker.position.distance_to(maker.home_position) > 0.30:
			return false
	var pose: Transform3D = prop.get_meta("home_pose", Transform3D(Basis.IDENTITY, prop.home_position))
	if prop.kind == "apple":
		pose.origin.x += randf_range(-0.11, 0.11)
		pose.origin.z += randf_range(-0.07, 0.07)
	var parts := prop.remaining_parts if prop.dynamic_drop else Catalog.component_ids(prop.kind)
	if not force or clearance_mask:
		var query := PhysicsShapeQueryParameters3D.new()
		query.collision_mask = clearance_mask if clearance_mask else 15
		query.exclude = _pickup_rids(prop)
		for item: Dictionary in Catalog.physics_shapes(prop.kind, parts):
			query.shape = item.shape
			query.transform = pose * item.transform
			if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				return false
	prop.support_id = int(prop.get_meta("home_support", -1))
	prop.simulation_enabled = multiplayer.is_server() and phase != "idle"
	prop.reset_home(pose, parts)
	if Catalog.FOOD.has(prop.kind) and phase not in ["running", "overtime"]:
		prop.set_available(false)
	return true


var pickup_serial: int = 0
var drop_expirations: Dictionary = {}


func _remove_drop(id: int) -> void:
	drop_expirations.erase(id)
	pickup_returns.erase(id)
	var prop: RumblePickup = pickups.get(id)
	if not prop or not prop.dynamic_drop:
		return
	if roof.items.get(prop.kind) == prop:
		roof.items.erase(prop.kind)
	if prop.holder_id != 0:
		_release_hold(prop.holder_id, false)
	if hovered == prop:
		hovered = null
	pickups.erase(id)
	prop.set_available(false)
	prop.queue_free()


func _clear_drops() -> void:
	for id: int in pickups.keys():
		if pickups[id].dynamic_drop:
			_remove_drop(id)
	drop_expirations.clear()
	if get_tree().process_frame.is_connected(_expire_drops):
		get_tree().process_frame.disconnect(_expire_drops)


func _reserved_tool(prop: RumblePickup) -> bool:
	return prop.kind in POWER_TOOLS or prop.kind in Catalog.DESK_GRENADES or (prop.kind == "rpg" and "memo" in prop.remaining_parts)


func _expire_drops() -> void:
	if not multiplayer.is_server():
		return
	for id: int in drop_expirations.keys():
		if pickup_returns.has(id):
			continue
		var prop: RumblePickup = pickups.get(id)
		if prop and prop.kind in POWER_TOOLS and prop.holder_id == 0 and roof.outside(prop.position):
			prop.reset_home(Transform3D(Basis.IDENTITY, arena.power_tool_site(prop.kind)), Catalog.component_ids(prop.kind))
		if prop and (prop.holder_id != 0 or prop.kind in Catalog.OBJECTIVE_ITEMS or _reserved_tool(prop)):
			continue
		if not prop or not prop.available or (_now() >= float(drop_expirations[id]) and prop.sleeping):
			_remove_drop(id)


func _break_piece(prop: RumblePickup, id: String, scatter := Vector3.ZERO) -> void:
	if prop.kind in Catalog.DESK_GRENADES:
		return
	var descriptor := Catalog.component(prop.kind, id)
	var source := prop.component_world_transform(id)
	var pose := Transform3D(source.basis.orthonormalized(), source * descriptor.bounds.get_center())
	var motion := prop.linear_velocity + prop.angular_velocity.cross(pose.origin - prop.global_transform * prop.center_of_mass)
	var angular := prop.angular_velocity
	var parts := prop.remaining_parts.duplicate()
	parts.remove_at(parts.find(id))
	var holder := prop.holder_id
	prop.set_parts(parts)
	projectile_serial += 1
	var piece := _spawn_shot(projectile_serial, 0, prop.kind, id, 0.0, pose, motion + scatter)
	piece.angular_velocity = angular
	piece.armed = false
	if parts.is_empty():
		_release_hold(holder)
		prop.set_available(false)
		if prop.dynamic_drop:
			_remove_drop(prop.pickup_id)
		elif prop.kind != Catalog.OFFICE_DOOR:
			pickup_returns[prop.pickup_id] = _now() + 18.0
	elif actors.has(holder):
		actors[holder].set_weapon(prop.kind, parts)
	_settle_supported_props(prop)


func _spawn_shot(serial: int, owner: int, kind: String, component_id: String, charge: float, pose: Transform3D, motion: Vector3) -> RumbleProjectile:
	var shot := Shot.new()
	shot.projectile_id = serial
	shot.owner_id = owner
	shot.owner_body = actors.get(owner)
	shot.kind = kind
	shot.component_id = component_id
	shot.charged = charge
	shot.transform = pose
	shot.velocity = motion
	var spec := Catalog.component(kind, component_id)
	shot.heavy = bool(spec.heavy)
	shot.damage = float(spec.damage) if kind in Catalog.OBJECTIVE_ITEMS or Catalog.FOOD.has(kind) else float(spec.damage) * lerpf(1.0, 1.5, charge)
	shot.knockback = float(spec.knockback) * lerpf(1.0, 1.4, charge)
	# Loose keycaps are one-use ammunition: they puff and vanish on impact.
	shot.vanishes_on_impact = kind == "keycap" or (kind == "keyboard" and component_id.begins_with("k"))
	shot.simulation_enabled = multiplayer.is_server()
	shot.contacted.connect(_shot_contact)
	if kind in Catalog.DESK_GRENADES:
		shot.expired.connect(_detonate_desk_shot)
	else:
		shot.expired.connect(_remove_shot)
	add_child(shot)
	if multiplayer.is_server():
		var actor: RumbleActor = actors.get(owner)
		var exclusions: Array[RID] = []
		if actor:
			exclusions = actor.collision_rids()
		shot.arm(owner, exclusions)
		if component_id != "memo":
			shot.angular_velocity = Vector3(2.0, 1.0, -1.5) / maxf(1.0, sqrt(shot.mass))
	projectiles[serial] = shot
	return shot


func _detonate_desk_shot(shot: RumbleProjectile) -> void:
	var kind := DeskSupplies.SMOKE_GRENADE + Catalog.DESK_GRENADES.find(shot.kind)
	_desk_grenade(kind, shot.global_position, shot.owner_id)
	_remove_shot(shot)


func _make_throw_room() -> void:
	if projectiles.size() < 64:
		return
	# Dictionary order is spawn order. Prefer spent debris over active shots;
	# objective items must stay recoverable.
	var oldest: RumbleProjectile
	for shot: RumbleProjectile in projectiles.values():
		if shot.kind in Catalog.OBJECTIVE_ITEMS or shot.kind in Catalog.DESK_GRENADES:
			continue
		if not shot.armed:
			_remove_shot(shot)
			return
		if not oldest:
			oldest = shot
	if oldest:
		_remove_shot(oldest)


func _remove_shot(shot: RumbleProjectile) -> void:
	projectiles.erase(shot.projectile_id)
	shot.armed = false
	shot.queue_free()


func _spawn_minion(serial: int, owner: int, pose: Transform3D, motion: Vector3) -> Minion:
	minion_serial = maxi(minion_serial, serial)
	var minion := Minion.new()
	minion.minion_id = serial
	minion.owner_id = owner
	minion.simulation_enabled = multiplayer.is_server()
	minion.name = "CRTBot_%d" % serial
	minion.transform = pose
	minion.velocity = motion
	add_child(minion)
	minions[serial] = minion
	return minion


## Server-only tag for the monitor a set of CRT bots came from.
func _minion_batch(prop: RumblePickup) -> int:
	if not prop.has_meta("minion_batch"):
		minion_batch_serial += 1
		prop.set_meta("minion_batch", minion_batch_serial)
	return int(prop.get_meta("minion_batch"))


## True while this employee still has CRT bots out from a different monitor than the one held.
func _other_minion_batch_alive(owner: int, prop: RumblePickup) -> bool:
	var held := int(prop.get_meta("minion_batch", 0))
	for minion: Minion in minions.values():
		if minion.owner_id == owner and minion.health > 0.0 and int(minion.get_meta("batch", 0)) != held:
			return true
	return false


## Looks up an actor or a CRT bot by combat ID (bots use negative IDs below -1000).
func combatant(id: int) -> Node3D:
	if actors.has(id):
		return actors[id]
	if id <= -1000:
		return minions.get(-1000 - id)
	return null


func minion_attack(minion: Minion, target: Node3D) -> void:
	var at := target.global_position + Vector3.UP * 0.4
	if target is Minion:
		_hit_minion(target, minion.owner_id)
		return
	if _shield_blocks(target as RumbleActor, minion.global_position):
		_shield_hit(target as RumbleActor, minion.owner_id, at)
		return
	var push := (target.global_position - minion.global_position)
	push.y = 0.0
	_damage(target as RumbleActor, minion.owner_id, Minion.ATTACK_DAMAGE, push.normalized() * 0.6, MINION_KIND, at)


## True when an attack from this employee should count against a CRT bot.
## NPC employees land only half of their throws and shoves on them.
func _minion_hit_lands(attacker: int) -> bool:
	var actor: RumbleActor = actors.get(attacker)
	if actor and actor.is_bot:
		return randf() < NPC_MINION_HIT_CHANCE
	return true


## One hit dents a CRT bot; the second (Minion.HITS) knocks it out.
func _hit_minion(minion: Minion, attacker: int) -> void:
	if not minions.has(minion.minion_id) or not _minion_hit_lands(attacker):
		return
	if minion.take_hit():
		_destroy_minion(minion, attacker)
	else:
		_broadcast("combat_event", ["impact", attacker, 0, minion.global_position + Vector3.UP * 0.3, MINION_KIND, "bezel"])


func _destroy_minion(minion: Minion, _killer: int) -> void:
	if not minions.has(minion.minion_id):
		return
	minions.erase(minion.minion_id)
	minion.health = 0.0
	if multiplayer.is_server():
		_broadcast("combat_event", ["impact", minion.owner_id, 0, minion.global_position + Vector3.UP * 0.3, MINION_KIND, "screen"])
	minion.queue_free()


func _clear_minions() -> void:
	for minion: Minion in minions.values():
		minion.queue_free()
	minions.clear()


func _spawn_floor_manager() -> void:
	_clear_floor_manager()
	if not multiplayer.is_server():
		return
	floor_manager = FloorManager.new()
	floor_manager.name = "FloorManager"
	floor_manager.simulation_enabled = true
	add_child(floor_manager)
	if not arena.spawn_points.is_empty():
		floor_manager.global_position = arena.spawn_points.pick_random() + Vector3.UP * 0.05
	floor_manager.reset_physics_interpolation()


func _clear_floor_manager() -> void:
	if is_instance_valid(floor_manager):
		floor_manager.queue_free()
	floor_manager = null


## Server-only: nearest resting litter she can legally sweep up. Reserved tools
## and objective items stay recoverable, and moving bodies are left to land first.
func floor_manager_target(from: Vector3) -> Dictionary:
	var best := INF
	var pick: Dictionary = {}
	for prop: RumblePickup in pickups.values():
		if not is_instance_valid(prop) or not prop.dynamic_drop or prop.holder_id != 0:
			continue
		if prop.kind in Catalog.OBJECTIVE_ITEMS or _reserved_tool(prop):
			continue
		if not prop.sleeping and prop.linear_velocity.length_squared() > 0.36:
			continue
		var distance := from.distance_squared_to(prop.global_position)
		if absf(prop.global_position.y - from.y) > 2.0:
			distance += 36.0
		if distance < best:
			best = distance
			pick = {"kind": "drop", "id": prop.pickup_id}
	for shot: RumbleProjectile in projectiles.values():
		if not is_instance_valid(shot) or shot.armed:
			continue
		if shot.kind in Catalog.OBJECTIVE_ITEMS or shot.kind in Catalog.DESK_GRENADES:
			continue
		if not shot.sleeping and shot.linear_velocity.length_squared() > 0.36:
			continue
		var span := from.distance_squared_to(shot.global_position)
		if absf(shot.global_position.y - from.y) > 2.0:
			span += 36.0
		if span < best:
			best = span
			pick = {"kind": "debris", "id": shot.projectile_id}
	return pick


## Server-only: sweep one validated piece of litter off the floor.
func floor_manager_clean(kind: String, id: int) -> bool:
	if not multiplayer.is_server():
		return false
	match kind:
		"drop":
			var prop: RumblePickup = pickups.get(id)
			if not prop or not prop.dynamic_drop or prop.holder_id != 0:
				return false
			_remove_drop(id)
			return true
		"debris":
			var shot: RumbleProjectile = projectiles.get(id)
			if not shot or shot.armed:
				return false
			_remove_shot(shot)
			return true
	return false


func _shot_contact(shot: RumbleProjectile, collider: Object, at: Vector3, _normal: Vector3) -> void:
	if phase not in ["running", "overtime"] or not is_instance_valid(shot) or not shot.armed or shot.kind in Catalog.DESK_GRENADES:
		return
	var supply := _pickup_for(collider)
	if supply and supply.holder_id != 0:
		var holder: RumbleActor = actors.get(supply.holder_id)
		if not holder or holder.actor_id == shot.owner_id or not is_blocking(holder):
			return
		# A carried object absorbs the hit first. Rockets still detonate, but the
		# holder only takes the fraction that penetrates the furniture.
		var shielded := supply.holder_id
		if shot.is_office_rocket():
			var absorbed := _held_shield_impact(supply, shielded, shot.owner_id, shot.mass, shot.impact_velocity.length(), "rocket", at + _normal * 0.08)
			shot.armed = false
			_detonate_memo(shot, at + _normal * 0.08, shielded, float(absorbed.get("penetration", 0.35)))
			return
		_block_thrown_shot(supply, actors[shielded], shot, at)
		return
	if crane and collider.has_meta("salvage_crane") and not shot.is_office_rocket():
		crane.strike(clampf(shot.damage,4,35))
		shot.armed = false
		if shot.vanishes_on_impact:
			_remove_shot(shot)
		return
	if not shot.is_office_rocket() and _hit_focus_boss(collider,shot.owner_id,shot.damage):
		shot.armed = false
		return
	if shot.is_office_rocket():
		var origin := at + _normal * 0.08
		if collider.has_meta("exterior_panel"):
			var panel := int(collider.get_meta("exterior_panel"))
			if arena.breach_panel(panel):
				roof.breached.append(panel)
				origin = at - _normal * 0.26
		_detonate_memo(shot, origin, 0, 0.0, collider.has_meta("salvage_crane"))
		return
	if roof.hit_helicopter(shot, collider):
		shot.armed = false
		if shot.vanishes_on_impact:
			_remove_shot(shot)
		return
	if collider is Minion:
		var minion: Minion = collider
		if minion.owner_id != shot.owner_id and minions.has(minion.minion_id):
			if shot.kind == "keycap":
				# Keycaps only chip CRT bots: several count as one hit.
				shot.armed = false
				var chips := int(minion.get_meta("key_chips", 0)) + 1
				if chips < LoadoutRules.KEYS_PER_MINION_HIT:
					minion.set_meta("key_chips", chips)
					return
				minion.set_meta("key_chips", 0)
			_hit_minion(minion, shot.owner_id)
		if shot.vanishes_on_impact:
			_remove_shot(shot)
		return
	var target := _actor_for(collider)
	if shot.kind in Catalog.OBJECTIVE_ITEMS:
		if target and _can_damage(target, shot.owner_id):
			shot.armed = false
			_thrown_hit(target, shot, collider, at)
		elif not target:
			_part_impact(shot, collider, _pickup_for(collider), at, _normal)
		return
	if target and target.health > 0.0 and not shot.has_hit(target.actor_id):
		shot.record_hit(target.actor_id)
		if _shield_blocks(target, target.global_position - shot.impact_velocity):
			var held: RumblePickup = pickups.get(held_bodies.get(target.actor_id, -1))
			if held and held.holder_id == target.actor_id:
				_block_thrown_shot(held, target, shot, at)
			else:
				shot.armed = false
				_shield_hit(target, shot.owner_id, at)
			return
		var landed := _can_damage(target, shot.owner_id)
		_thrown_hit(target, shot, collider, at)
		if landed and shot.has_meta("hot_seat"):
			_seat(target)
		if shot.vanishes_on_impact:
			_remove_shot(shot)
			return
	if shot.charged >= 0.8 and not shot.has_meta("burst_spent") and str(Catalog.component(shot.kind, shot.component_id).special) == "rocket":
		shot.set_meta("burst_spent", true)
		for nearby: RumbleActor in actors.values():
			var offset := nearby.position + Vector3.UP - at
			if nearby != target and offset.length() < 3.5 and _line_clear(at + _normal * 0.12, nearby.position + Vector3.UP):
				_damage(nearby, shot.owner_id, 28.0 * (1.0 - offset.length() / 3.5), offset.normalized() * 12.0, shot.kind)
		_broadcast("combat_event", ["burst", shot.owner_id, 0, at, shot.kind])
	if supply and supply.planted and supply.available and not target:
		# A planted Riot Shield soaks the hit and loses a piece.
		shot.armed = false
		_broadcast("combat_event", ["block", 0, shot.owner_id, at, supply.kind])
		if not supply.remaining_parts.is_empty() and shot.kind != "keycap":
			_break_piece(supply, supply.remaining_parts[0])
		if shot.vanishes_on_impact:
			_remove_shot(shot)
		return
	if not target:
		_part_impact(shot, collider, supply, at, _normal)
		if shot.vanishes_on_impact:
			_remove_shot(shot)
			return
	if supply and supply.available and not _reserved_tool(supply) and not Catalog.FOOD.has(supply.kind) \
			and supply.kind not in Catalog.OBJECTIVE_ITEMS and projectiles.size() < 64:
		var momentum := shot.mass * shot.impact_velocity.length()
		var part := supply.break_candidate(momentum)
		if not part.is_empty() and momentum > 45.0:
			_break_piece(supply, part)


func _detonate_memo(shot: RumbleProjectile, at: Vector3, shielded_id: int = 0, penetration: float = 0.0, direct_crane_hit := false) -> void:
	_focus_blast(at,shot.owner_id,RPG_BLAST_RADIUS,RPG_BLAST_DAMAGE)
	_remove_shot(shot)
	var scored_ko := false
	for actor: RumbleActor in actors.values():
		var center := actor.position + Vector3.UP
		var force := 1.0 - smoothstep(RPG_FULL_DAMAGE_RADIUS, RPG_BLAST_RADIUS, at.distance_to(center))
		if actor.actor_id == shielded_id:
			# The furniture took the blast; only penetration reaches its holder.
			if penetration <= 0.0 or not _can_damage(actor, shot.owner_id):
				continue
			_damage(actor, shot.owner_id, RPG_BLAST_DAMAGE * penetration, (at.direction_to(center) + Vector3.UP * 0.4) * 20.0 * penetration, "rpg", center, "memo")
			scored_ko = scored_ko or actor.health <= 0.0
			continue
		if force > 0 and _line_clear(at, center):
			if not _can_damage(actor, shot.owner_id):
				continue
			# A guard can absorb part of a nearby blast.
			var blast := force
			if held_bodies.has(actor.actor_id):
				blast *= _shielded_blast(actor, at)
			_damage(actor, shot.owner_id, RPG_BLAST_DAMAGE * blast, (at.direction_to(center) + Vector3.UP * 0.4) * 20.0 * blast, "rpg", center, "memo")
			scored_ko = scored_ko or actor.health <= 0.0
	# Resolve the blast against players before ejecting the protected occupant.
	if crane:
		var distance := at.distance_to(SalvageCrane.BASE + Vector3.UP * 1.6)
		var force := 1.0 if direct_crane_hit else 1.0 - smoothstep(3.0, RPG_BLAST_RADIUS, distance)
		if force > 0.0:
			crane.strike(120.0 * force)
	for bot: Minion in minions.values():
		if bot.position.distance_to(at) < RPG_BLAST_RADIUS and _line_clear(at, bot.position + Vector3.UP * 0.3):
			_destroy_minion(bot, shot.owner_id)
	for prop: RumblePickup in pickups.values():
		if not prop.available or prop.holder_id != 0 or prop.kind in Catalog.OBJECTIVE_ITEMS or prop.kind in POWER_TOOLS or prop.kind == "rpg":
			continue
		var center := prop.global_transform * prop.center_of_mass
		var force := 1.0 - at.distance_to(center) / RPG_BLAST_RADIUS
		if force <= 0 or not _line_clear(at, center):
			continue
		var outward := (at.direction_to(center) * 19.0 + Vector3.UP * 8.0) / clampf(pow(prop.mass / 8.0, 0.25), 0.65, 1.8)
		for part in prop.remaining_parts.slice(0, ceili(3 * force)):
			if projectiles.size() >= 64:
				break
			_break_piece(prop, part, (outward + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * 2.0) * force)
		if prop.available and not prop.freeze:
			prop.sleeping = false
			prop.apply_central_impulse(outward * prop.mass * force)
			prop.angular_velocity += Vector3(2.0, -1.0, 3.0).rotated(Vector3.UP, randf() * TAU) * force
	for piece: RumbleProjectile in projectiles.values():
		if piece.armed or piece.is_office_rocket():
			continue
		var force := 1.0 - at.distance_to(piece.position) / RPG_BLAST_RADIUS
		if force > 0 and _line_clear(at, piece.position):
			piece.sleeping = false
			piece.apply_central_impulse((at.direction_to(piece.position) * 9 + Vector3.UP * 4) * force * piece.mass)
			piece.angular_velocity += Vector3(4, 2, -7).rotated(Vector3.UP, randf() * TAU) * force
	_broadcast("combat_event", ["memo_delivered", shot.owner_id, 0, at, "rpg"])
	if scored_ko:
		_check_overtime_lead()


func _part_impact(shot: RumbleProjectile, collider: Object, supply: RumblePickup, at: Vector3, normal: Vector3) -> void:
	var surface := "hard"
	if supply:
		var part_id := str(collider.get_meta("component_id", ""))
		surface = str(Catalog.spec(supply.kind).material) if part_id.is_empty() else str(Catalog.component(supply.kind, part_id).material)
	else:
		surface = arena.impact_surface(collider, at, normal)
	var speed := absf(shot.impact_velocity.dot(normal))
	var strength := clampf(sqrt(shot.mass) * speed / 50.0, 0.08, 1.0)
	_broadcast("combat_event", ["impact", shot.owner_id, 0, at, shot.kind, shot.component_id, surface, strength])


func _block_thrown_shot(supply: RumblePickup, holder: RumbleActor, shot: RumbleProjectile, at: Vector3) -> void:
	shot.armed = false
	var volley: Dictionary = shot.get_meta("key_volley", {})
	var id := holder.actor_id
	if volley.is_empty() or not volley.blocks.has(id):
		if not volley.is_empty():
			volley.blocks[id] = true
		if shot.kind == "keycap" and is_shielding(holder):
			# A Riot Shield shrugs off keycaps without losing a piece.
			_broadcast("combat_event", ["block", id, shot.owner_id, at, supply.kind])
		else:
			_held_shield_impact(supply, id, shot.owner_id, shot.mass, shot.impact_velocity.length(), "impact", at,
				shot.damage, shot.knockback, shot.kind)
	if shot.vanishes_on_impact:
		_remove_shot(shot)


## Resolves one hit against carried furniture. Rockets use the returned
## penetration for their subsequent blast.
func _held_shield_impact(supply: RumblePickup, holder_id: int, attacker_id: int, hit_mass: float, speed: float, hit_class: String, at: Vector3, damage: float = 0.0, knockback: float = 0.0, weapon := "impact") -> Dictionary:
	var holder: RumbleActor = actors.get(holder_id)
	if not holder or not is_instance_valid(supply) or not is_blocking(holder):
		return {}
	var absorbed := supply.shield_absorb(hit_mass, speed, hit_class)
	if is_shielding(holder) and hit_class == "impact" and int(absorbed.parts) < 1:
		# The Riot Shield alt keeps its per-block piece loss even against light hits.
		absorbed.parts = 1
	var penetration := float(absorbed.penetration)
	var partial := penetration > 0.0 and (damage > 0.0 or hit_class == "rocket") and _can_damage(holder, attacker_id)
	if hit_class != "bullet" or bool(absorbed.get("block", true)):
		_broadcast("combat_event", ["partial_block" if partial else "block", holder_id, attacker_id, at, supply.kind])
		if not is_shielding(holder):
			var mass := maxf(0.01, Catalog.physics_mass(supply.kind, supply.remaining_parts))
			var cost := 0.10 if hit_class == "bullet" else clampf(0.18 * hit_mass / mass, 0.04, 0.50)
			_spend_guard(holder, supply, cost)
	_apply_shield_damage(supply, holder, absorbed)
	if partial and damage > 0.0:
		var direction := at - holder.global_position
		if direction.length_squared() < 0.0001:
			direction = Vector3.UP
		_damage(holder, attacker_id, damage * penetration, direction.normalized() * knockback * penetration, weapon, at)
	return absorbed


func _apply_shield_damage(supply: RumblePickup, _holder: RumbleActor, absorbed: Dictionary) -> void:
	if not is_instance_valid(supply):
		return
	var parts := int(absorbed.get("parts", 0))
	if parts <= 0:
		return
	for part in supply.remaining_parts.slice(0, parts):
		if not is_instance_valid(supply) or supply.remaining_parts.is_empty() or projectiles.size() >= 64:
			break
		_break_piece(supply, part)


## Explosions still hurt a holder, but carried furniture soaks most of it and
## loses a piece. Returns the fraction of blast damage that reaches the holder.
func _shielded_blast(target: RumbleActor, at: Vector3) -> float:
	var supply: RumblePickup = pickups.get(int(held_bodies.get(target.actor_id, -1)))
	if not supply or supply.holder_id != target.actor_id or not is_blocking(target):
		return 1.0
	var absorbed := supply.shield_absorb(0.0, 0.0, "blast")
	if not is_shielding(target):
		_spend_guard(target, supply, 0.20)
	_apply_shield_damage(supply, target, absorbed)
	_broadcast("combat_event", ["partial_block", target.actor_id, 0, at, supply.kind])
	return clampf(float(absorbed.penetration), 0.35, 1.0)


func _can_damage(target: RumbleActor, attacker: int) -> bool:
	return phase in ["running", "overtime"] and target.health > 0.0 and target.protected_until <= _now() \
		and target.actor_id != attacker and not target.piloting


func _thrown_hit(target: RumbleActor, shot: RumbleProjectile, collider: Object, at: Vector3) -> void:
	var impulse := shot.impact_velocity.normalized() * shot.knockback
	var zone := _direct_hit_zone(collider)
	var damage := shot.damage * _direct_hit_scale(zone)
	var repeat_hit := false
	var volley: Dictionary = shot.get_meta("key_volley", {})
	if not volley.is_empty() and _can_damage(target, shot.owner_id):
		repeat_hit = volley.hits.has(target.actor_id)
		volley.hits[target.actor_id] = true
		var origin: Vector3 = volley.origin
		damage *= lerpf(1.0, 0.35, clampf((origin.distance_to(at) - 3.0) / 9.0, 0.0, 1.0))
		if repeat_hit:
			impulse = Vector3.ZERO
	_damage(target, shot.owner_id, damage, impulse, shot.kind, at, "", false, repeat_hit, zone == Actor.ActiveRagdoll.HitZone.HEAD)


func _damage(target: RumbleActor, attacker: int, amount: float, impulse: Vector3, weapon: String, at: Vector3 = Vector3.INF, component: String = "", can_stagger := true, repeat_hit := false, headshot := false) -> void:
	var food_poison := attacker == 0 and weapon == "food_poison"
	if food_poison:
		if phase not in ["running", "overtime"] or target.health <= 0.0:
			return
	elif not _can_damage(target, attacker):
		return
	var damage := clampf(amount, 0.0, target.health)
	target.health -= damage
	if attacker != target.actor_id and actors.has(attacker):
		target.damage_credit[attacker] = target.damage_credit.get(attacker, 0.0) + damage
	if food_poison and target.health > 0.0:
		return
	if impulse.length_squared() > 0.0001:
		target.apply_impulse(impulse.limit_length(20.0) * 8.0 + Vector3.UP * 12.0, at, can_stagger)
	var lethal := target.health <= 0.0
	if lethal and weapon == "rpg" and component == "memo":
		target._rig.scatter(impulse)
	if lethal or not repeat_hit:
		_broadcast("combat_event", ["ko" if lethal else "hit", attacker, target.actor_id,
			at if at.is_finite() else target.position + Vector3.UP, weapon, component, "hard", 0.0 if repeat_hit else 0.55, 0, lethal and headshot])
	if lethal:
		target.coffee_until = 0.0
		if target.riding:
			segway.park(actors)
		_end_grapple(target.actor_id)
		target.motor_enabled = false
		target.deaths += 1
		target.dead_until = _now() + 3.0
		var victim_streak := _get_killstreak(target.actor_id)
		victim_streak["kills"] = 0
		killstreaks[target.actor_id] = victim_streak
		burn_effects.erase(target.actor_id)
		target.set_burning(false)
		target.poison_doses.clear()
		target.poisoned = false
		target.set_meta("munchies_until", 0.0)
		if planes.has(target.actor_id):
			_remove_plane(target.actor_id)
		_release_hold(target.actor_id)
		charge_starts.erase(target.actor_id)
		if actors.has(attacker):
			_award_kills(attacker,1)
			for helper: int in target.damage_credit:
				if helper != attacker and actors.has(helper) and target.damage_credit[helper] >= ASSIST_DAMAGE:
					actors[helper].score += ASSIST_POINTS
					actors[helper].assists += 1
			if attacker != target.actor_id and uses_alt(attacker, "smoke_break") and randf() < vape_drop_chance:
				_drop_vape(target)
		target.damage_credit.clear()
		if component != "memo": # Resolve the whole blast before awarding an overtime win.
			_check_overtime_lead()


func _check_overtime_lead() -> void:
	if phase == "overtime":
		var entries := standings()
		if entries.size() < 2 or entries[0].score > entries[1].score:
			_finish_round()


func _award_kills(id: int, count: int) -> void:
	actors[id].score += count * KO_POINTS
	actors[id].kills += count
	# Process every threshold crossed by a three-kill award.
	for i in count:
		var streak := _get_killstreak(id)
		streak.kills += 1
		killstreaks[id] = streak
		_grant_killstreak(id)


func _charge_fraction(start: float) -> float:
	return clampf((_now() - start) / Catalog.FULL_CHARGE_SECONDS, 0.0, 1.0)


func _new_killstreak() -> Dictionary:
	return {"kills": 0, "available": [], "plane_ready": false, "plane_active": false, "radar_until": 0.0, "radar_next": 0.0, "hr_targets": 0, "hr_selected": [], "rifle_ammo": 0}


func _get_killstreak(id: int) -> Dictionary:
	var state: Variant = killstreaks.get(id)
	return state.duplicate(true) if state is Dictionary else _new_killstreak()


func _killstreak_name(tier: int) -> String:
	match tier:
		KILLSTREAK_PLANE: return "Explosive Paper Airplane"
		KILLSTREAK_RADAR: return "SECURITY CAMERAS"
		KILLSTREAK_HR: return "HUMAN RESOURCE FIRING"
		KILLSTREAK_RIFLE: return "ACTIVE SHOOTER"
	return ""


func _grant_killstreak(id: int) -> void:
	var state := _get_killstreak(id)
	var tier := int(state.get("kills", 0))
	if tier not in [KILLSTREAK_PLANE, KILLSTREAK_RADAR, KILLSTREAK_HR, KILLSTREAK_RIFLE]:
		return
	var available: Array = state.get("available", [])
	available.append(tier)
	available.sort()
	state["available"] = available
	match tier:
		KILLSTREAK_RADAR:
			_broadcast("announce", ["The walls have ears", "kill"])
		KILLSTREAK_HR:
			_broadcast("announce", ["You're fired!", "kill"])
		KILLSTREAK_RIFLE:
			_broadcast("announce", ["There's an active shooter in the buildling.", "kill"])
	killstreaks[id] = state


func _top_killstreak(state: Dictionary) -> int:
	var available: Array = state.get("available", [])
	return int(available[available.size() - 1]) if not available.is_empty() else 0


func _activate_killstreak(id: int, actor: RumbleActor) -> bool:
	var state := _get_killstreak(id)
	var tier := _top_killstreak(state)
	if tier == 0:
		return false
	if tier == KILLSTREAK_PLANE and not _launch_plane(actor):
		# Consume the input, not the banked reward, so it won't fall through to shove.
		return true
	var available: Array = state.get("available", [])
	available.erase(tier)
	state["available"] = available
	var now := _now()
	match tier:
		KILLSTREAK_PLANE:
			state["plane_ready"] = false
			state["plane_active"] = true
		KILLSTREAK_RADAR:
			state["radar_until"] = now + RADAR_SECONDS
			state["radar_next"] = now
		KILLSTREAK_HR:
			state["hr_targets"] = 3
			state["hr_selected"] = []
		KILLSTREAK_RIFLE:
			state["rifle_ammo"] = RIFLE_ROUNDS
			actor.set_rifle_active(true)
			_broadcast("announce", ["ACTIVE SHOOTER / M16 READY", "kill"])
	killstreaks[id] = state
	return true


func _use_active_killstreak(id: int, payload: Dictionary) -> bool:
	var state := _get_killstreak(id)
	if planes.has(id):
		perform_action(id, "plane_detonate", payload)
		return true
	if int(state.get("rifle_ammo", 0)) > 0:
		perform_action(id, "rifle_fire", payload)
		return true
	if int(state.get("hr_targets", 0)) > 0:
		perform_action(id, "hr_target", payload)
		return true
	return false


func _update_radar_pings() -> void:
	var now := _now()
	for owner_id: int in killstreaks.keys():
		var streak := _get_killstreak(owner_id)
		var radar_until := float(streak.get("radar_until", 0.0))
		if radar_until <= 0.0:
			continue
		if now >= radar_until:
			streak["radar_until"] = 0.0
			streak["radar_next"] = 0.0
			killstreaks[owner_id] = streak
			_send_radar_ping(owner_id, [], 0.0)
			continue
		if now < float(streak.get("radar_next", 0.0)):
			continue
		var positions: Array[Vector3] = []
		for target: RumbleActor in actors.values():
			if target.actor_id != owner_id and target.health > 0.0:
				positions.append(target.position)
		streak["radar_next"] = now + RADAR_PING_INTERVAL
		killstreaks[owner_id] = streak
		_send_radar_ping(owner_id, positions, minf(RADAR_PING_INTERVAL, radar_until - now))


func _send_radar_ping(owner_id: int, positions: Array[Vector3], duration: float) -> void:
	if owner_id == multiplayer.get_unique_id():
		radar_ping(positions, duration)
	elif owner_id in _connected_recipients():
		radar_ping.rpc_id(owner_id, positions, duration)


@rpc("authority", "call_remote", "reliable")
func radar_ping(positions: Array, duration: float) -> void:
	local_radar_pings.clear()
	for position: Variant in positions:
		if position is Vector3 and position.is_finite():
			local_radar_pings.append(position)
	local_radar_until = _now() + maxf(0.0, duration)
	local_radar_seq += 1


func _launch_plane(actor: RumbleActor) -> bool:
	var id := actor.actor_id
	if planes.has(id):
		return false
	var eye := actor.interaction_eye()
	var direction := actor.get_aim_direction()
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = PaperPlane.COLLISION_RADIUS
	query.shape = sphere
	query.transform.origin = eye
	query.motion = direction * 1.1
	query.collision_mask = 1 | 2 | 4 | RumblePickup.HELD_SHIELD_LAYER
	var excluded := actor.collision_rids()
	var prop: RumblePickup = pickups.get(held_bodies.get(id, -1))
	if prop:
		excluded.append_array(prop.collision_rids())
	query.exclude = excluded
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty() or space.cast_motion(query)[0] < 1.0:
		_action_notice(id, "Launch Blocked", "banner")
		return false
	charge_starts.erase(id)
	actor.protected_until = 0.0
	var command: Dictionary = commands.get(id, {})
	command.merge({"plane_yaw": actor.aim_yaw, "plane_pitch": actor.aim_pitch, "plane_move": Vector2.ZERO}, true)
	commands[id] = command
	_spawn_plane(id, eye + direction * 0.8, actor.aim_yaw, actor.aim_pitch, true)
	return true


func _spawn_plane(id: int, position: Vector3, yaw: float, pitch: float, authoritative: bool) -> PaperPlane:
	var aircraft := PaperPlane.new()
	aircraft.owner_id = id
	aircraft.remaining = PLANE_SECONDS
	aircraft.simulation_enabled = authoritative
	add_child(aircraft)
	var owner: RumbleActor = actors.get(id)
	if authoritative and owner:
		for limb: RigidBody3D in owner._rig.bodies:
			aircraft.add_collision_exception_with(limb)
	aircraft.global_position = position
	aircraft.set_pilot_aim(yaw, pitch)
	planes[id] = aircraft
	return aircraft


func _detonate_plane(id: int) -> void:
	var plane: PaperPlane = planes.get(id)
	if not plane:
		return
	var at := plane.global_position
	_focus_blast(at,id,PLANE_BLAST_RADIUS,PLANE_BLAST_DAMAGE)
	_broadcast("combat_event", ["burst", id, 0, at, "plane_grenade"])
	for target: RumbleActor in actors.values():
		if target.actor_id == id or not _can_damage(target, id):
			continue
		var center := target.position + Vector3.UP
		var offset := center - at
		var direct := target.actor_id == plane.impact_actor_id
		var distance := offset.length()
		if not direct and (distance >= PLANE_BLAST_RADIUS or not _line_clear(at, center)):
			continue
		var falloff := 1.0 if direct else 1.0 - distance / PLANE_BLAST_RADIUS
		var damage := PLANE_BLAST_DAMAGE * falloff * _shielded_blast(target, at)
		_damage(target, id, damage, offset.normalized() * 8.0, "plane_grenade", at)
	_remove_plane(id)


func _remove_plane(id: int) -> void:
	var plane: PaperPlane = planes.get(id)
	if plane:
		planes.erase(id)
		plane.queue_free()
	var streak := _get_killstreak(id)
	streak["plane_active"] = false
	killstreaks[id] = streak
	var actor: RumbleActor = actors.get(id)
	if actor and actor.is_local:
		actor.camera.make_current()


func _burn_remaining(target_id: int) -> float:
	var longest := 0.0
	for burn: Dictionary in burn_effects.get(target_id, []):
		longest = maxf(longest, float(burn.remaining))
	return longest


func _update_burn_effects(delta: float) -> void:
	for target_id: int in burn_effects.keys():
		var target: RumbleActor = actors.get(target_id)
		if not target or target.health <= 0.0:
			burn_effects.erase(target_id)
			if target:
				target.set_burning(false)
			continue
		var active: Array = []
		for burn: Dictionary in burn_effects[target_id]:
			burn["remaining"] = float(burn.remaining) - delta
			burn["tick"] = float(burn.tick) - delta
			while float(burn.tick) <= 0.0 and int(burn.ticks) < HR_BURN_TICKS:
				burn["tick"] = float(burn.tick) + 1.0
				burn["ticks"] = int(burn.ticks) + 1
				_damage(target, int(burn.attacker), 100.0 * 0.5 / float(HR_BURN_TICKS), Vector3.ZERO, "hr_fire", target.position + Vector3.UP)
			if float(burn.remaining) > 0.0 and target.health > 0.0:
				active.append(burn)
		if active.is_empty():
			burn_effects.erase(target_id)
			target.set_burning(false)
		else:
			burn_effects[target_id] = active


func _line_clear(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


@rpc("authority", "call_remote", "reliable")
func combat_event(kind: String, who: int, victim: int, at: Vector3, weapon: String, component_id: String = "", surface: String = "hard", strength: float = 0.55, release_id := 0, headshot := false) -> void:
	var actor: RumbleActor = actors.get(who)
	var predicted := actor and actor.is_local and not multiplayer.is_server() and (kind == "charge" or (kind == "fire" and release_id > 0))
	if actor and not predicted and kind in ["charge", "fire", "shove", "punch"]:
		actor.animate_action(kind)
	if dedicated:
		return
	var material := "soft"
	if Catalog.kinds().has(weapon):
		material = str(Catalog.spec(weapon).get("material", "plastic"))
	elif weapon in ["m16", "plane_grenade"]:
		material = "metal"
	if not component_id.is_empty() and Catalog.kinds().has(weapon):
		material = str(Catalog.component(weapon, component_id).get("material", material))
	match kind:
		"desk_blast":
			effects.burst(at, Color("e8ae68"), 1.3)
			audio.play_impact("wood", at, 0.9)
		"desk_scatter":
			effects.scatter_desk_prop(at, weapon)
		"desk_smoke":
			audio.play_impact("soft", at, 0.45)
		"vape":
			effects.burst(at + (actor.get_aim_direction() * 0.4 if actor else Vector3.ZERO), Color("d9d9d4"), 0.6)
			audio.play_impact("soft", at, 0.3)
		"munch":
			effects.burst(at, Color("c9a46a"), 0.35)
			audio.play_impact("soft", at, 0.5)
		"gust":
			audio.play_blower(at)
			if actor:
				actor.animate_action("shove")
				var aim := actor.get_aim_direction()
				effects.wind(at + aim * 1.5 - Vector3.UP * 0.22, aim)
		"gust_crash":
			effects.burst(at, Color("b2a18c"), 1.6)
			audio.play_impact("wood", at, 1.0)
		"saw":
			if actor:
				actor.animate_action("shove")
			audio.play_saw(at)
		"timber":
			effects.burst(at, Color("c49a68"), 1.4)
			audio.play_impact("wood", at, 1.0)
			if who == multiplayer.get_unique_id():
				ui.notify("BRANCH MANAGER AVAILABLE FOR REASSIGNMENT", "info")
		"memo_delivered":
			effects.memo_blast(at)
			audio.play_impact("metal", at, 1.0)
			if who == multiplayer.get_unique_id():
				ui.notify("MEMO DELIVERED. Reply All has been disabled.", "info")
		"missile_launch":
			audio.play_launch(at, "metal", 1.0)
		"missile_blast":
			effects.burst(at, Color("ffbd76"), 3.2)
			audio.play_impact("metal", at, 1.0)
		"burst":
			if weapon == "plane_grenade":
				effects.plane_blast(at)
			else:
				effects.burst(at, Color("d8e9e2") if weapon == "extinguisher" else Color("fff6da"), 1.8)
			audio.play_impact("metal" if weapon == "plane_grenade" else "soft", at, 1.0)
		"hr_burn":
			effects.fire_burst(at, 1.0)
			audio.play_impact("soft", at, 0.5)
			if victim == multiplayer.get_unique_id():
				ui.notify("YOU ARE ON FIRE", "kill")
			if who == multiplayer.get_unique_id():
				ui.notify("PERFORMANCE REVIEW INITIATED", "info")
		"rifle_fire":
			var muzzle: Vector3 = actor.muzzle_point() if actor else at
			var heading := (at - muzzle).normalized() if at.distance_to(muzzle) > 0.05 else Vector3.FORWARD
			effects.muzzle_flash(muzzle, heading)
			effects.tracer(muzzle, at)
			audio.play_gunshot(at, actor != null and actor.is_local)
			if actor and actor.is_local:
				actor.kick_launcher_view()
				actor.impact_feedback(0.35)
		"charge":
			if not actor or not actor.is_local:
				audio.play_part(at, Catalog.component(weapon, component_id), false, false)
		"fire":
			if actor and actor.is_local and not predicted and component_id == "memo" and who != roof.pilot:
				actor.kick_launcher_view()
			if not predicted:
				audio.play_part(at, Catalog.component(weapon, component_id), true, actor != null and actor.is_local)
		"pickup": audio.play_pickup(at, material, who == multiplayer.get_unique_id())
		"impact":
			effects.burst(at, Color("e9b45e"), 0.6)
			audio.play_part_contact(at, material, surface, strength)
		"place":
			audio.play_part_contact(at, "wood", "hard", 0.5)
		"block", "partial_block":
			effects.block(at)
			audio.play_part_contact(at, "wood", "hard", 0.6)
			if who == multiplayer.get_unique_id():
				var partial := kind == "partial_block"
				audio.play_shield_block()
				ui.block_feedback(partial)
				ui.notify("PARTIAL BLOCK" if partial else "BLOCKED", "info")
		"seat":
			effects.burst(at, Color("e9b45e"), 0.9)
			audio.play_part_contact(at, "fabric", "soft", 0.7)
			if victim == multiplayer.get_unique_id():
				ui.notify("HAVE A SEAT", "damage")
		"hit", "ko":
			if kind == "ko" and weapon == "rpg" and component_id == "memo":
				effects.blood_burst(at)
			var target: RumbleActor = actors.get(victim)
			if target:
				target.impact_feedback(0.6)
				if kind == "ko" and actor:
					ui.show_knockout(actor.nickname, target.nickname, weapon, headshot)
			audio.play_body_contact(at, kind == "ko", victim == multiplayer.get_unique_id())
			if who == multiplayer.get_unique_id():
				if strength > 0.0:
					audio.play_hitmarker(kind == "ko")
				ui.hit_feedback(kind == "ko")
			if victim == multiplayer.get_unique_id():
				if target and actor:
					var local_direction := Basis(Vector3.UP, target.aim_yaw).inverse() * (actor.position - target.position)
					ui.damage_feedback(Vector2(local_direction.x, local_direction.z))
				if kind == "hit":
					ui.notify("Incoming complaint!", "damage")


func _connected_recipients() -> PackedInt32Array:
	var recipients := PackedInt32Array()
	var peer := multiplayer.multiplayer_peer
	if not peer:
		return recipients
	for id in multiplayer.get_peers():
		if actors.has(id) and ((peer is PublicServerPeer and peer.is_live(id)) or
				(peer is ENetMultiplayerPeer and peer.get_peer(id).get_state() == ENetPacketPeer.STATE_CONNECTED)):
			recipients.append(id)
	return recipients


func _broadcast(method: String, arguments: Array) -> void:
	callv(method, arguments)
	# ENet can already have closed other peers when a disconnect callback fires.
	for id in _connected_recipients():
		callv("rpc_id", [id, method] + arguments)


@rpc("authority", "call_remote", "reliable")
func announce(text: String, kind: String = "info") -> void:
	if kind == "roof_reveal":
		roof.reveal_banner_until = _now() + RoofAccess.REVEAL_BANNER_SECONDS
		return
	if ui:
		if kind == "banner":
			ui.show_banner(text)
		else:
			ui.notify(text, kind)


func _process(delta: float) -> void:
	if touch:
		_update_touch()
	if not multiplayer.is_server() and actors.has(segway.rider):
		segway.follow(actors[segway.rider])
	if connecting and _now() > connection_deadline:
		leave_session("Connection timed out. Please try again.")
	if phase == "lobby":
		if lobby_caster and menu and not menu.reduced_motion:
			lobby_caster.rotation.y = sin(Time.get_ticks_msec()*0.0013)*0.32
		return
	if multiplayer.is_server():
		if phase in ["running", "overtime"]:
			_update_radar_pings()
			_update_burn_effects(delta)
			_update_food_poison(delta)
		for id: int in pending_peers.keys():
			if _now() > float(pending_peers[id]):
				pending_peers.erase(id)
				multiplayer.multiplayer_peer.disconnect_peer(id)
		if phase == "idle":
			return
		_restore_blasted_desks(_now())
		if phase in ["running", "overtime"] and not actors.is_empty():
			active_round_play += delta
		if not private_session:
			remaining -= delta
			if phase == "running" and arena.focus and not arena.focus.rotation_complete:
				remaining = maxf(remaining, 0.01)
		if not private_session and remaining <= 0.0:
			match phase:
				"setup":
					next_map = ArenaBallot.decide(map_votes, map_id, _custom_map_names())
					phase = "running"
					remaining = match_duration
					if arena.focus:
						var count := arena.focus.SCENES.size()
						remaining = maxf(remaining,count*arena.focus.PERIOD+(count-1)*arena.focus.WHITE_SECONDS)
					_broadcast("announce", ["OFFICE RUMBLE / OPEN FOR BUSINESS", "info"])
					_broadcast("announce", ["NEXT QUARTER / " + str(ArenaBallot.available_maps(_custom_map_names())[next_map]), "info"])
				"running":
					var entries := standings()
					if entries.size() > 1 and entries[0].score == entries[1].score and entries[0].score > 0:
						phase = "overtime"
						remaining = 30.0
						_broadcast("announce", ["OVERTIME / TAKE THE OUTRIGHT LEAD", "info"])
					else:
						_finish_round()
				"overtime": _finish_round()
				"results": _begin_round()
		if phase == "running":
			next_event -= delta
			event_remaining = maxf(0.0, event_remaining - delta)
			if event_remaining <= 0.0:
				event_name = ""
			if next_event <= 5.0 and not supply_warning:
				supply_warning = true
				event_name = "SUPPLY DROP IN 5 / FIND YOUR NEXT WEAPON"
			if next_event <= 0.0:
				for prop: RumblePickup in pickups.values():
					if not prop.dynamic_drop and not Catalog.FOOD.has(prop.kind):
						if not _restore_supply(prop):
							pickup_returns[prop.pickup_id] = _now() + 2.0
				next_event = 45.0
				supply_warning = false
				event_remaining = 4.0
				event_name = "BUDGET APPROVED / ALL SUPPLIES RESTOCKED"
				_broadcast("announce", [event_name, "info"])
		for id: int in pickup_returns.keys():
			if _now() >= float(pickup_returns[id]):
				if pickups.has(id):
					if not _restore_supply(pickups[id]):
						pickup_returns[id] = _now() + 2.0
						continue
				pickup_returns.erase(id)
	else:
		remaining = maxf(0.0, remaining - delta)
	if ui:
		if phase == "setup":
			for kit: DeskSupplies in desk_kits.values():
				kit.update_desk(remaining, kit.owner_actor.personnel)
		_update_local_ui(delta)
		var camera := get_viewport().get_camera_3d()
		if camera:
			var now := _now()
			var burning := desk_fire_until > now
			arena.set_office_fire(burning, menu.reduced_flashes or menu.reduced_motion)
			arena.set_workstation_smoke(desk_smoke_until > now, camera.global_position, burning)


func _finish_round() -> void:
	for id: int in actors:
		_end_grapple(id)
	roof.stop_combat()
	phase = "results"
	remaining = 12.0
	charge_starts.clear()
	burn_effects.clear()
	for actor: RumbleActor in actors.values():
		actor.poison_doses.clear()
		actor.poisoned = false
		actor.set_burning(false)
	for id: int in planes.keys():
		_remove_plane(id)
	for shot: RumbleProjectile in projectiles.values():
		shot.simulation_enabled = false
		shot.queue_free()
	projectiles.clear()
	_clear_minions()
	_clear_floor_manager()
	_broadcast("announce", ["PERFORMANCE REVIEWS ARE IN", "info"])
	if ui:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_update_local_ui(0.0)


func standings() -> Array:
	var entries: Array = []
	for actor: RumbleActor in actors.values():
		entries.append({"id": actor.actor_id, "name": actor.nickname, "score": actor.score,
			"kills": actor.kills, "assists": actor.assists, "deaths": actor.deaths})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score if a.score != b.score else a.id < b.id)
	return entries


func _update_local_ui(delta: float) -> void:
	var actor: RumbleActor = actors.get(multiplayer.get_unique_id())
	if not actor:
		return
	if phase == "setup":
		var slot := int(actor.get_meta("desk_slot", desk_slots.get(actor.actor_id, -1)))
		if slot < 0 or slot >= arena.workstation_monitors.size():
			return
		ui.update_desktop(remaining, loadouts.get(actor.actor_id, PackedStringArray()), chat_history, round_number)
		ui.update_map_vote(map_id, ArenaBallot.tally(map_votes, _custom_map_names()), map_votes.get(actor.actor_id, ""))
		if desk_view.actor != actor:
			desk_view.kit = desk_kits.get(actor.actor_id)
			desk_view.start(actor, arena.workstation_chairs[slot], pickups[arena.workstation_monitors[slot]])
		desk_view.update_eye(delta)
		var names := PackedStringArray()
		for employee: RumbleActor in actors.values():
			names.append(employee.nickname)
		ui.update_members(actor.nickname, names)
		return
	# The local view draws its own held object; tell it when that is an upright shield.
	actor.set_meta("shielding", is_shielding(actor))
	if phase == "results":
		var entries := standings()
		var winner := "%s / EMPLOYEE OF THE MONTH" % entries[0].name if not entries.is_empty() else "NO EMPLOYEE OF THE MONTH"
		if entries.size() > 1 and entries[0].score == entries[1].score:
			winner = "SHARED CREDIT / A DRAW"
		ui.show_results(entries, winner, remaining)
		local_charge = -1.0
		local_hold_start = -1.0
		return
	if local_charge >= 0.0 and (actor.health <= 0.0 or actor.weapon_kind.is_empty() or phase == "setup"):
		local_charge = -1.0
	if local_hold_start >= 0.0 and (actor.health <= 0.0 or actor.weapon_kind.is_empty() or phase == "setup"):
		local_hold_start = -1.0
	var selected: RumblePickup
	hovered_book = ""
	var selected_piece: RumbleProjectile
	var roof_action := roof.interaction(actor) if _input_active() and actor.health > 0.0 else ""
	if _input_active() and actor.health > 0.0 and roof_action.is_empty() and actor.weapon_kind != "helicopter_key":
		var hit := _pickup_focus(actor)
		selected = _pickup_for(hit.get("collider"))
		if selected and (selected.holder_id != 0 or not selected.available):
			selected = null
		if selected:
			hovered_book = _shelved_book(selected, hit)
		selected_piece = hit.get("collider") as RumbleProjectile
	if is_instance_valid(hovered_piece) and hovered_piece != selected_piece:
		hovered_piece.set_highlight(false)
	if selected_piece and selected_piece != hovered_piece:
		selected_piece.set_highlight(true)
	hovered_piece = selected_piece
	if selected != hovered:
		if is_instance_valid(hovered):
			hovered.set_highlight(false)
		hovered = selected
	if hovered:
		hovered.set_highlight(true, hovered_book)
	var charge := _charge_fraction(local_charge) if local_charge >= 0.0 else 0.0
	if local_charge >= 0.0:
		audio.update_charge(charge)
	if not multiplayer.is_server():
		actor.set_meta("charging", local_charge >= 0.0)
		actor.set_meta("charge_progress", charge)
	var attack_binding := ui._binding("attack", "LMB")
	var prompt := "%s  GRAB %s" % [ui._binding("interact", "E"), Catalog.spec(hovered.kind).title] if hovered else ""
	if not hovered_book.is_empty() or (hovered and hovered.kind == "bookcase" and "frame" not in hovered.remaining_parts):
		prompt = "%s  GRAB Archive Book" % ui._binding("interact", "E")
	if hovered_piece:
		prompt = "%s  RECOVER %s" % [ui._binding("interact", "E"), Catalog.component(hovered_piece.kind, hovered_piece.component_id).title]
	var interact_key := ui._binding("interact", "E")
	var grapple_prompt := true
	if actor.grapple_target != 0:
		prompt = "%s PUNCH  /  RELEASE %s TO LET GO" % [ui._binding("attack", "LMB"), interact_key]
	elif actor.grapple_holder != 0:
		prompt = "HOLD %s TO BREAK FREE" % ui._binding("slide", "Ctrl")
	elif _input_active() and _grapple_candidate(actor):
		prompt = "HOLD %s TO GRAPPLE" % interact_key
	else:
		grapple_prompt = false
	var piloting := roof.pilot == actor.actor_id
	var crane_pilot := crane != null and crane.pilot == actor.actor_id
	var pilot_status := ""
	var missile_reload := 0.0
	match roof_action:
		"door":
			prompt = "%s  ENTER ROOF ACCESS" % interact_key
		"return":
			prompt = "%s  RETURN TO OFFICE" % interact_key
		"board":
			prompt = "%s  BOARD HELICOPTER" % interact_key if roof.unlocked or actor.weapon_kind == "helicopter_key" else "LOCKED / FIND THE HELICOPTER KEY"
		"exit":
			var cooldown := (roof.missile_ready - Vector2.ONE * _now()).max(Vector2.ZERO)
			missile_reload = maxf(cooldown.x, cooldown.y) / RoofAccess.MISSILE_COOLDOWN
			pilot_status = "LEFT %s  /  RIGHT %s" % [
				"%.1fs" % cooldown.x if cooldown.x > 0.0 else "READY",
				"%.1fs" % cooldown.y if cooldown.y > 0.0 else "READY"]
			if roof.lift < 0.97:
				pilot_status = "ROTOR SPIN-UP"
			prompt = "%s CLIMB  /  %s DESCEND  /  ALT %d m\n%s" % [
				ui._binding("jump", "Space"), ui._binding("slide", "Ctrl"), roundi(roof.flight_at.y - RumbleArena.GROUNDS_Y),
				interact_key + " EXIT" if roof.grounded else "LAND TO EXIT"]

	var active_plane: PaperPlane = planes.get(actor.actor_id)
	var streak := _get_killstreak(actor.actor_id)
	var available_tiers: Array[int] = []
	for tier: Variant in streak.get("available", []):
		var value := int(tier)
		if value in [KILLSTREAK_PLANE, KILLSTREAK_RADAR, KILLSTREAK_HR, KILLSTREAK_RIFLE]:
			available_tiers.append(value)
	var active_tiers: Array[int] = []
	if active_plane or bool(streak.get("plane_active", false)):
		active_tiers.append(KILLSTREAK_PLANE)
	var radar_remaining := maxf(0.0, float(streak.get("radar_until", 0.0)) - _now())
	if radar_remaining > 0.0:
		active_tiers.append(KILLSTREAK_RADAR)
	if int(streak.get("hr_targets", 0)) > 0:
		active_tiers.append(KILLSTREAK_HR)
	if int(streak.get("rifle_ammo", 0)) > 0:
		active_tiers.append(KILLSTREAK_RIFLE)
	var next_tier := available_tiers[available_tiers.size() - 1] if not available_tiers.is_empty() else 0
	var killstreak_binding := ui._binding("shove", "F")
	if active_plane:
		streak["plane_remaining"] = active_plane.remaining
		prompt = "%s / %s DETONATE / WASD STEER / %02d SECONDS" % [attack_binding, killstreak_binding, ceili(active_plane.remaining)]
	elif int(streak.get("rifle_ammo", 0)) > 0:
		prompt = "%s  FIRE M16 / %d ROUNDS" % [killstreak_binding, int(streak.rifle_ammo)]
	elif int(streak.get("hr_targets", 0)) > 0:
		prompt = "AIM AT AN EMPLOYEE / %s  FIRE THEM / %d LEFT" % [killstreak_binding, int(streak.hr_targets)]
	elif next_tier > 0 and roof_action.is_empty() and actor.grapple_target == 0 and actor.grapple_holder == 0:
		prompt = "%s  ACTIVATE %s" % [killstreak_binding, _killstreak_name(next_tier)]
	var held: RumblePickup = pickups.get(int(held_bodies.get(actor.actor_id, -1)))
	if held and not held.remaining_parts.is_empty():
		held.set_component_highlight(held.remaining_parts[0], local_charge >= 0.0)
	var event := event_name
	var clock := remaining
	if phase == "overtime":
		event = "OVERTIME / TAKE THE OUTRIGHT LEAD"
	if roof.reveal_banner_until > _now():
		event = RoofAccess.REVEAL_BANNER
	var next_part := str(Catalog.component(actor.weapon_kind, actor.remaining_parts[0]).title) if not actor.remaining_parts.is_empty() else ""
	if actor.weapon_kind == "chainsaw" and prompt.is_empty():
		prompt = "HOLD %s  /  SAW EMPLOYEE OR TREE" % ui._binding("attack", "LMB")
	if is_shielding(actor) and prompt.is_empty():
		prompt = "%s  PLACE SHIELD" % ui._binding("place_shield", "R")
	var ride_prompt := phase in ["running", "overtime"] and (actor.riding or segway.can_board(actor))
	if ride_prompt:
		prompt = "%s  %s SEGWAY" % [interact_key, "DISMOUNT" if actor.riding else "RIDE"]
	var vape_prompt := held != null and held.kind == "vape_pen"
	var munch_prompt := held != null and can_munch(actor, held)
	var food_prompt := held and (Catalog.FOOD.has(held.kind) or vape_prompt or munch_prompt) and not active_plane and not grapple_prompt and roof_action.is_empty() and not ride_prompt
	if food_prompt:
		if vape_prompt:
			prompt = "%s  TAKE A HIT" % killstreak_binding
		elif munch_prompt:
			prompt = "%s  EAT %s (MUNCHIES %ds)" % [killstreak_binding, Catalog.spec(held.kind).title.to_upper(), ceili(float(actor.get_meta("munchies_until", 0.0)) - _now())]
		else:
			prompt = "%s  EAT %s" % [killstreak_binding, Catalog.spec(held.kind).title]
		prompt += "  /  %s THROW" % attack_binding
	if crane and not actor.riding and phase in ["running","overtime"]:
		match crane.prompt(actor):
			"key": prompt = "%s  TAKE CRANE KEY" % interact_key
			"board": prompt = "%s  %s CRANE" % [interact_key, "ENTER" if crane.unlocked else "UNLOCK & ENTER"]
			"locked": prompt = "CRANE LOCKED / KEY AT DISPATCH"
			"exit": prompt = "MOVE: SWING / EXTEND   %s: MAGNET   %s: EXIT" % [attack_binding, interact_key]
			_:
				if crane.carrier == actor.actor_id and prompt.is_empty():
					prompt = "CRANE KEY / APPROACH THE YELLOW CAB" if crane.hp > 0.0 else "CRANE OUT OF SERVICE"
	ui.update_killstreaks(available_tiers, active_tiers, next_tier)
	if OS.has_feature("web") and not touch and not menu.is_open and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		prompt = "CLICK TO LOOK AROUND"
	var guard_prop := actor._rig.held_pickup
	var show_guard := phase in ["running", "overtime"] and actor.health > 0.0 and not actor.piloting \
		and not is_shielding(actor) and (actor.guard_stamina < 1.0 or (is_instance_valid(guard_prop) and guard_prop.can_block()))
	ui.update_hud({"kind": actor.weapon_kind, "parts": actor.remaining_parts, "keyboard_keys": keyboard_keys_left(actor), "private_session": private_session,
		"pilot_status": pilot_status, "missile_reload": missile_reload, "gusts_left": held.gusts_left if held and held.kind == "leaf_blower" else -1,
		"health": crane.hp if crane_pilot else (roof.health if piloting else actor.health),
		"health_max": SalvageCrane.MAX_HP if crane_pilot else (RoofAccess.HELICOPTER_HEALTH if piloting else 100.0),
		"piloting": piloting, "crane_pilot": crane_pilot, "guard": actor.guard_stamina if show_guard else -1.0, "guard_exhausted": actor.guard_exhausted,
		"poisoned": actor.poisoned, "score": actor.score, "time": clock, "phase": phase, "room": "" if map_id == "office" else arena.room_name(actor.position), "weapon": Catalog.display_name(actor.weapon_kind), "ammo": actor.ammo, "next_part": next_part, "charge": charge, "protected": actor.protected_until > _now() or phase == "setup", "prompt": prompt, "event": event, "alive": actor.health > 0.0, "streak": streak, "radar_remaining": radar_remaining, "burn_remaining": _burn_remaining(actor.actor_id), "coffee_remaining": actor.coffee_remaining()})
	minimap_clock += delta
	if minimap_clock >= 1.0 / 30.0:
		minimap_clock = 0.0
		var map_pings: Array[Vector3] = []
		if _now() < local_radar_until:
			map_pings = local_radar_pings
		else:
			local_radar_pings.clear()
		ui.update_minimap(arena, actor.position, actor.aim_yaw, map_pings, local_radar_seq)
	if food_prompt or ride_prompt or not roof_action.is_empty() or grapple_prompt:
		ui.place_prompt(get_viewport().get_visible_rect().size * Vector2(0.5, 0.80 if roof_action == "exit" else 0.6))
	elif hovered_piece or hovered:
		var target := hovered_piece.global_position if hovered_piece else hovered.interaction_point()
		if not actor.camera.is_position_behind(target):
			ui.place_prompt(actor.camera.unproject_position(target))
	var board_visible := (Input.is_action_pressed("scoreboard") or (touch and touch.held("scoreboard"))) and not menu.is_open
	ui.set_scoreboard(standings() if board_visible else [], board_visible)
	var speed := Vector2(actor.velocity.x, actor.velocity.z).length()
	if not actor.riding and speed > 1.0 and actor.is_on_floor() and actor.health > 0.0:
		footsteps += delta * speed
		if footsteps >= 2.8:
			footsteps = 0.0
			audio.play_footstep("carpet", actor.position, true, speed > 6.0)


func _snapshot(incremental: bool = false) -> Dictionary:
	_expire_drops()
	var people: Array = []
	var shots: Array = []
	var flying_planes: Array = []
	var supplies: Array = []
	var drops: Array = []
	var now := _now()
	for actor: RumbleActor in actors.values():
		var streak := _get_killstreak(actor.actor_id)
		streak["radar_remaining"] = maxf(0.0, float(streak.get("radar_until", 0.0)) - now)
		people.append({"id": actor.actor_id, "name": actor.nickname, "bot": actor.is_bot, "rig": actor.capture_physics(), "held": int(held_bodies.get(actor.actor_id, -1)), "y": actor.aim_yaw, "a": actor.aim_pitch, "hp": actor.health, "s": actor.score, "d": actor.deaths, "w": actor.weapon_kind, "parts": actor.remaining_parts.duplicate(), "protect": maxf(0.0, actor.protected_until - now), "dead": maxf(0.0, actor.dead_until - now), "charging": charge_starts.has(actor.actor_id), "charge": _charge_fraction(float(charge_starts.get(actor.actor_id, now))), "alts": PackedStringArray(loadouts.get(actor.actor_id, PackedStringArray())), "seat": maxf(0.0, actor.seated_until - now), "ks": streak, "munch": maxf(0.0, float(actor.get_meta("munchies_until", 0.0)) - now)})
		people.back().merge({"kills": actor.kills, "assists": actor.assists, "coffee": actor.coffee_remaining()})
		people.back()["roof_warp"] = int(actor.get_meta("roof_warp", 0))
		people.back()["poisoned"] = actor.poisoned
		people.back()["burn"] = _burn_remaining(actor.actor_id)
		if not actor.is_bot:
			people.back()["guard"] = actor.guard_stamina
			people.back()["guard_exhausted"] = actor.guard_exhausted
			people.back()["last_release"] = actor.get_meta("last_release", 0)
			people.back()["personnel"] = actor.personnel
		if phase == "setup":
			people.back()["desk_slot"] = desk_slots.get(actor.actor_id, -1)
			if desk_kits.has(actor.actor_id):
				people.back()["stationery"] = desk_kits[actor.actor_id].capture()
		people.back()["grip"] = actor.grapple_target
		people.back()["grabbed"] = actor.grapple_holder
		if not actor.is_bot:
			people.back()["movement"] = {"input_tick": actor.last_input_tick, "grounded": actor.is_on_floor(), "staggered": actor._rig.stagger > 0.0,
				"low": actor._rig.low, "slide_direction": actor.slide_direction if actor._rig.knee_slide else Vector3.ZERO,
				"jumping": actor._rig.in_jump, "jump_buffer": actor._rig.jump_buffer, "coyote": actor._rig.coyote}
	for owner_id: int in planes:
		var plane: PaperPlane = planes[owner_id]
		flying_planes.append({"owner": owner_id, "transform": plane.global_transform, "yaw": plane.aim_yaw, "pitch": plane.aim_pitch, "remaining": plane.remaining})
	for shot: RumbleProjectile in projectiles.values():
		var item := shot.capture_physics()
		item.merge({"id": shot.projectile_id, "owner": shot.owner_id, "kind": shot.kind, "component": shot.component_id, "charge": shot.charged})
		shots.append(item)
	for prop: RumblePickup in pickups.values():
		# The reliable join baseline includes everything. Thereafter spread loose
		# furniture across four frames; held objects and availability changes
		# still travel with the players. Refresh even unchanged objects after loss.
		var previous: Dictionary = sent_supplies.get(prop.pickup_id, {})
		if incremental and not prop.dynamic_drop and not previous.is_empty() and prop.holder_id == 0 and previous.holder == prop.holder_id and previous.available == prop.available and previous.parts == prop.remaining_parts and (prop.pickup_id + snapshot_serial) % 4 != 0:
			continue
		var item := prop.capture_physics()
		item.merge({"id": prop.pickup_id, "kind": prop.kind, "parts": prop.remaining_parts.duplicate(), "available": prop.available, "support": prop.support_id, "holder": prop.holder_id})
		if prop.dynamic_drop:
			drops.append(item)
		else:
			if incremental:
				if previous == item and (prop.pickup_id + snapshot_serial) % 20 != 0:
					continue
				sent_supplies[prop.pickup_id] = item
			supplies.append(item)
	var bots: Array = []
	for minion: Minion in minions.values():
		bots.append(minion.capture_physics())
	var janitor: Dictionary = floor_manager.capture_physics() if is_instance_valid(floor_manager) else {}
	return {"frame": snapshot_serial, "sim_time": float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second, "round": round_number, "phase": phase, "time": remaining, "actors": people, "shots": shots, "planes": flying_planes, "supplies": supplies, "drops": drops, "minions": bots, "floor_manager": janitor, "event": event_name, "roof": roof.capture(now), "trees": arena.felled_mask, "segway": [segway.rider, segway.transform],
		"desk_smoke": maxf(0.0, desk_smoke_until - now), "desk_fire": maxf(0.0, desk_fire_until - now),
		"map": map_id, "focus": arena.focus.capture() if arena.focus else [], "crane": crane.capture() if crane else {}, "map_votes": map_votes.duplicate() if phase == "setup" else {}}


@rpc("authority", "reliable")
func initial_state(state: Dictionary) -> void:
	chat_history = state.get("chat", [])
	snapshot_parts.clear()
	# The reliable baseline can overtake older motion packets on channel 3.
	last_snapshot = int(state.frame)
	_apply_snapshot(state, true)
	_enter_match()
	print("Rumble joined: %d employees, round %d" % [actors.size(), round_number])


func _send_snapshot() -> void:
	# Keep UDP datagrams below the MTU. A lost partial frame never blocks the next.
	snapshot_serial += 1
	var state := _snapshot(true)
	for actor: Dictionary in state.actors:
		actor.rig = Actor.ActiveRagdoll.pack_pose(actor.rig)
	var supplies: Array = state.supplies
	state.supplies = []
	var recipients := _connected_recipients()
	# A missing furniture or projectile fragment must not stall the local
	# player's pose and input acknowledgements. Old clients ignore this dictionary.
	for data: Dictionary in state.actors:
		var id := int(data.id)
		if id in recipients and data.hp > 0.0 and data.seat <= 0.0 and data.grip == 0 and data.grabbed == 0 and id != state.roof.pilot and id != state.crane.get("pilot",0) and id != state.segway[0] and phase != "results":
			var local_pose := {"rig": data.rig, "movement": data.movement, "sim_time": state.sim_time, "warp": data.roof_warp}
			supply_batch.rpc_id(id, round_number, snapshot_serial, var_to_bytes(local_pose).compress(FileAccess.COMPRESSION_DEFLATE))
	for offset in range(0, supplies.size(), 8):
		_send_supply_batch(supplies.slice(offset, offset + 8), recipients)
	var encoded := var_to_bytes(state)
	set_meta("snapshot_decoded_bytes", encoded.size())
	if encoded.size() > 262144:
		push_error("Physics snapshot exceeds decoded frame budget: %d / 262144 bytes" % encoded.size())
		return
	var packet := encoded.compress(FileAccess.COMPRESSION_DEFLATE)
	var count := ceili(float(packet.size()) / SNAPSHOT_FRAGMENT_BYTES)
	set_meta("snapshot_compressed_bytes", packet.size())
	var parity := _make_snapshot_parity(packet, count) if count < 64 else PackedByteArray()
	set_meta("snapshot_fragments", count + int(not parity.is_empty()))
	if count < 1 or count > 64:
		push_error("Physics snapshot exceeds fragment budget: %d / 64 fragments, %d bytes" % [count, packet.size()])
		return
	for index in count:
		var fragment := packet.slice(index * SNAPSHOT_FRAGMENT_BYTES, (index + 1) * SNAPSHOT_FRAGMENT_BYTES)
		for id in recipients:
			world_snapshot.rpc_id(id, snapshot_serial, index, count, fragment)
	if not parity.is_empty():
		for id in recipients:
			world_snapshot.rpc_id(id, snapshot_serial, count, count, parity)


# XOR parity recovers one dropped data fragment without waiting for retransmission.
static func _make_snapshot_parity(packet: PackedByteArray, count: int) -> PackedByteArray:
	if packet.is_empty() or count < 1 or count > 64 \
			or ceili(float(packet.size()) / SNAPSHOT_FRAGMENT_BYTES) != count:
		return PackedByteArray()
	var parity := PackedByteArray()
	parity.resize(SNAPSHOT_PARITY_PACKET_BYTES)
	var final_fragment_size := packet.size() - (count - 1) * SNAPSHOT_FRAGMENT_BYTES
	parity[0] = final_fragment_size & 0xff
	parity[1] = (final_fragment_size >> 8) & 0xff
	for index in count:
		var start := index * SNAPSHOT_FRAGMENT_BYTES
		var fragment_size := mini(SNAPSHOT_FRAGMENT_BYTES, packet.size() - start)
		for offset in fragment_size:
			parity[SNAPSHOT_PARITY_HEADER_BYTES + offset] = (
				parity[SNAPSHOT_PARITY_HEADER_BYTES + offset] ^ packet[start + offset]
			)
	return parity


static func _recover_snapshot_fragment(
	parity: PackedByteArray, fragments: Dictionary, count: int, missing_index: int
) -> PackedByteArray:
	if parity.size() != SNAPSHOT_PARITY_PACKET_BYTES or count < 1 or count > 64 \
			or missing_index < 0 or missing_index >= count:
		return PackedByteArray()
	var final_fragment_size := int(parity[0]) | (int(parity[1]) << 8)
	if final_fragment_size < 1 or final_fragment_size > SNAPSHOT_FRAGMENT_BYTES:
		return PackedByteArray()
	var recovered := parity.slice(SNAPSHOT_PARITY_HEADER_BYTES, SNAPSHOT_PARITY_PACKET_BYTES)
	for index in count:
		if index == missing_index:
			continue
		if not fragments.has(index):
			return PackedByteArray()
		var fragment: Variant = fragments[index]
		if not fragment is PackedByteArray:
			return PackedByteArray()
		var expected_size := final_fragment_size if index == count - 1 else SNAPSHOT_FRAGMENT_BYTES
		if fragment.size() != expected_size:
			return PackedByteArray()
		for offset in fragment.size():
			recovered[offset] = recovered[offset] ^ fragment[offset]
	if missing_index == count - 1:
		recovered.resize(final_fragment_size)
	return recovered


# Each furniture datagram stands alone: a missing chair cannot stall actors.
func _send_supply_batch(items: Array, recipients: PackedInt32Array) -> void:
	var packet := var_to_bytes(items).compress(FileAccess.COMPRESSION_DEFLATE)
	if packet.size() > 960 and items.size() > 1:
		var mid := items.size() >> 1
		_send_supply_batch(items.slice(0, mid), recipients)
		_send_supply_batch(items.slice(mid), recipients)
		return
	for id in recipients:
		supply_batch.rpc_id(id, round_number, snapshot_serial, packet)


@rpc("authority", "call_remote", "unreliable", 3)
func supply_batch(round_id: int, frame: int, packet: PackedByteArray) -> void:
	if connecting or phase == "lobby" or round_id != round_number or packet.is_empty() or packet.size() > 4096:
		return
	var decoded := packet.decompress_dynamic(16384, FileAccess.COMPRESSION_DEFLATE)
	var items: Variant = bytes_to_var(decoded) if not decoded.is_empty() else null
	if items is Array:
		_apply_supplies(items, frame, false)
	elif items is Dictionary:
		_apply_local_pose(frame, items)


func _apply_local_pose(frame: int, data: Dictionary) -> void:
	if frame <= maxi(last_snapshot, local_pose_frame) or phase == "results" or not data.has("rig"):
		return
	var actor: RumbleActor = actors.get(multiplayer.get_unique_id())
	if not actor or actor.health <= 0.0 or actor.riding or actor.piloting or actor.grapple_holder != 0 or actor.grapple_target != 0 or actor.seated_until > _now():
		return
	if int(data.warp) != int(actor.get_meta("roof_warp", 0)):
		return
	var rig := Actor.ActiveRagdoll.unpack_pose(data.rig)
	if rig.is_empty():
		return
	local_pose_frame = frame
	actor.apply_physics(rig, false, float(data.sim_time), data.movement)


@rpc("authority", "call_remote", "unreliable", 3)
func world_snapshot(frame: int, index: int, count: int, packet: PackedByteArray) -> void:
	if connecting or phase == "lobby" or frame <= last_snapshot or count < 1 or count > 64 \
			or index < 0 or index > count or packet.is_empty() or packet.size() > SNAPSHOT_PARITY_PACKET_BYTES:
		return
	if index == count:
		if packet.size() != SNAPSHOT_PARITY_PACKET_BYTES:
			return
	elif packet.size() > SNAPSHOT_FRAGMENT_BYTES \
			or (index < count - 1 and packet.size() != SNAPSHOT_FRAGMENT_BYTES):
		return
	for old: int in snapshot_parts.keys():
		if frame < old - 3:
			return
	if not snapshot_parts.has(frame):
		snapshot_parts[frame] = {"count": count}
	if snapshot_parts[frame]["count"] != count:
		return
	snapshot_parts[frame][index] = packet
	if snapshot_parts[frame].size() >= count + 1:
		var missing_index := -1
		for part in count:
			if not snapshot_parts[frame].has(part):
				if missing_index >= 0:
					missing_index = -2
					break
				missing_index = part
		var complete := PackedByteArray()
		var ready := missing_index == -1
		if ready:
			for part in count:
				complete.append_array(snapshot_parts[frame][part])
		elif missing_index >= 0 and snapshot_parts[frame].has(count):
			var recovered := _recover_snapshot_fragment(
				snapshot_parts[frame][count], snapshot_parts[frame], count, missing_index)
			ready = not recovered.is_empty()
			if ready:
				for part in count:
					complete.append_array(recovered if part == missing_index else snapshot_parts[frame][part])
		if ready:
			var decoded := complete.decompress_dynamic(262144, FileAccess.COMPRESSION_DEFLATE)
			var state: Variant = bytes_to_var(decoded) if not decoded.is_empty() else null
			if state is Dictionary and state.get("frame") == frame:
				last_snapshot = frame
				_apply_snapshot(state)
	for old: int in snapshot_parts.keys():
		if old <= last_snapshot or old < frame - 3:
			snapshot_parts.erase(old)


func _apply_snapshot(state: Dictionary, force_snap: bool = false) -> void:
	var map_changed: bool = state.get("map", "office") != map_id
	if map_changed:
		_switch_arena(state.map)
	if arena.focus:
		arena.focus.apply(state.focus)
	if crane:
		crane.apply(state.crane)
	arena.set_felled_mask(int(state.get("trees", 0)))
	var new_round := round_number != int(state.round)
	if new_round:
		local_radar_pings.clear()
		local_radar_until = 0.0
		local_radar_seq += 1
		local_pose_frame = -1
	var previous_phase := phase
	round_number = state.round
	phase = state.phase
	if ui and previous_phase != phase:
		if phase == "results":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif phase == "setup":
			ui.show_match()
			if not menu.is_open and DisplayServer.get_name() != "headless":
				_capture_play_pointer()
	remaining = state.time
	map_votes = state.get("map_votes", {})
	event_name = state.event
	desk_smoke_until = _now() + float(state.get("desk_smoke", 0.0))
	desk_fire_until = _now() + float(state.get("desk_fire", 0.0))
	if new_round:
		roof.reveal_banner_until = 0.0
	roof.apply(state.roof, _now())
	segway.rider = state.segway[0]
	segway.transform = state.segway[1]
	held_bodies.clear()
	var present: Array = []
	for data: Dictionary in state.actors:
		var id := int(data.id)
		present.append(id)
		var fresh := not actors.has(id)
		var actor: RumbleActor = actors.get(id)
		if fresh:
			actor = _spawn_actor(id, data.name, data.bot)
		if not actor.is_bot:
			actor.set_personnel(data.get("personnel"))
		if phase == "setup":
			actor.set_meta("desk_slot", int(data.get("desk_slot", -1)))
			var slot := int(actor.get_meta("desk_slot"))
			if slot >= 0 and data.has("stationery"):
				var new_kit := not desk_kits.has(id) or new_round
				var kit: DeskSupplies = _make_desk_kit(id, slot) if new_kit else desk_kits[id]
				kit.apply(data.stationery, new_kit, float(state.get("sim_time", -1.0)))
		var revived := actor.health <= 0.0 and float(data.hp) > 0.0
		var warped := int(actor.get_meta("roof_warp", 0)) != int(data.roof_warp)
		actor.set_meta("roof_warp", int(data.roof_warp))
		actor.simulation_enabled = false
		var in_vehicle := roof.pilot == id or (crane != null and crane.pilot == id)
		var boarding := in_vehicle and not actor.piloting
		actor.set_piloting(in_vehicle)
		actor.riding = segway.rider == id
		if force_snap or fresh or new_round or revived or boarding:
			if actor.is_local:
				local_yaw = data.y
				local_pitch = data.a
		if not actor.is_local:
			actor.aim_yaw = data.y
			actor.aim_pitch = data.a
		actor.health = data.hp
		actor.guard_stamina = float(data.get("guard", 1.0))
		actor.guard_exhausted = bool(data.get("guard_exhausted", false))
		actor.poisoned = bool(data.get("poisoned", false))
		actor.grapple_target = int(data.grip)
		actor.grapple_holder = int(data.grabbed)
		actor.motor_enabled = float(data.hp) > 0.0
		actor.score = data.s
		actor.kills = int(data.get("kills", 0))
		actor.assists = int(data.get("assists", 0))
		actor.coffee_until = _now() + float(data.get("coffee", 0.0))
		actor.deaths = data.d
		actor.protected_until = _now() + float(data.protect)
		actor.dead_until = _now() + float(data.dead)
		var streak_data: Variant = data.get("ks", _new_killstreak())
		var replicated_streak: Dictionary = streak_data.duplicate(true) if streak_data is Dictionary else _new_killstreak()
		replicated_streak["radar_until"] = _now() + float(replicated_streak.get("radar_remaining", 0.0))
		killstreaks[id] = replicated_streak
		actor.set_rifle_active(int(replicated_streak.get("rifle_ammo", 0)) > 0)
		actor.set_burning(float(data.get("burn", 0.0)) > 0.0)
		var held := int(data.held)
		if actor.is_local:
			for pending: int in release_previews.keys():
				if pending <= int(data.get("last_release", 0)) or new_round or revived or force_snap or actor.health <= 0:
					_finish_preview(pending)
		actor.set_meta("physical_hold", held >= 0)
		if held >= 0:
			held_bodies[id] = held
		if actor.weapon_kind != data.w or actor.remaining_parts != PackedStringArray(data.parts):
			actor.set_weapon(data.w, PackedStringArray(data.parts))
		if not actor.is_local:
			actor.set_meta("charging", bool(data.get("charging", false)))
			actor.set_meta("charge_progress", float(data.get("charge", 0.0)))
		loadouts[id] = LoadoutRules.sanitize(data.get("alts", []))
		actor.seated_until = _now() + float(data.get("seat", 0.0))
		actor.set_meta("munchies_until", _now() + float(data.get("munch", 0.0)))
		var snap := force_snap or fresh or map_changed or new_round or revived or warped or previous_phase == "setup" and phase != "setup"
		if snap or not actor.is_local or int(state.frame) > local_pose_frame:
			var rig: Array = Actor.ActiveRagdoll.unpack_pose(data.rig) if data.rig is PackedByteArray else data.rig
			actor.apply_physics(rig, snap, float(state.get("sim_time", float(state.frame) * 0.05)), data.get("movement", {}))
	for id: int in actors.keys():
		if id not in present:
			_remove_actor(id)
	var shot_ids: Array = []
	for data: Dictionary in state.shots:
		shot_ids.append(int(data.id))
		var shot: RumbleProjectile = projectiles.get(int(data.id))
		var fresh := not is_instance_valid(shot)
		if not shot:
			shot = _spawn_shot(data.id, data.owner, data.kind, data.component, data.charge, data.t, data.v)
		shot.simulation_enabled = false
		shot.apply_physics(data, force_snap or fresh or new_round)
		shot.owner_id = data.owner
		shot.owner_body = actors.get(int(data.owner))
	for id: int in projectiles.keys():
		if id not in shot_ids:
			_remove_shot(projectiles[id])
	var active_planes: Array[int] = []
	for plane_data: Dictionary in state.get("planes", []):
		var owner_id := int(plane_data.owner)
		if not actors.has(owner_id):
			continue
		active_planes.append(owner_id)
		var pose: Transform3D = plane_data.transform
		var plane: PaperPlane = planes.get(owner_id)
		if not plane:
			plane = _spawn_plane(owner_id, pose.origin, float(plane_data.yaw), float(plane_data.pitch), false)
		plane.simulation_enabled = false
		plane.apply_network_state({"transform": pose, "yaw": plane_data.yaw, "pitch": plane_data.pitch, "remaining": plane_data.remaining})
	for owner_id: int in planes.keys():
		if owner_id not in active_planes:
			_remove_plane(owner_id)
	var minion_ids: Array = []
	for data: Dictionary in state.get("minions", []):
		var id := int(data.id)
		minion_ids.append(id)
		var minion: Minion = minions.get(id)
		var fresh := not is_instance_valid(minion)
		if fresh:
			minion = _spawn_minion(id, int(data.owner), data.t, data.v)
		minion.simulation_enabled = false
		minion.apply_physics(data, force_snap or fresh or new_round)
	for id: int in minions.keys():
		if id not in minion_ids:
			_destroy_minion(minions[id], 0)
	if not multiplayer.is_server():
		var janitor: Variant = state.get("floor_manager", {})
		if janitor is Dictionary and not janitor.is_empty():
			var fresh_janitor := not is_instance_valid(floor_manager)
			if fresh_janitor:
				floor_manager = FloorManager.new()
				floor_manager.name = "FloorManager"
				add_child(floor_manager)
			floor_manager.simulation_enabled = false
			floor_manager.apply_physics(janitor, force_snap or new_round or fresh_janitor)
		elif is_instance_valid(floor_manager):
			floor_manager.queue_free()
			floor_manager = null
	var drop_ids: Array = []
	for data: Dictionary in state.drops:
		var id := int(data.id)
		drop_ids.append(id)
		var prop: RumblePickup = pickups.get(id)
		var fresh := not is_instance_valid(prop)
		if not prop:
			prop = Pickup.new()
			prop.pickup_id = id
			prop.kind = data.kind
			prop.dynamic_drop = true
			prop.simulation_enabled = false
			prop.set_parts(PackedStringArray(data.parts))
			add_child(prop)
			pickups[id] = prop
		prop.simulation_enabled = false
		var changed := prop.remaining_parts != PackedStringArray(data.parts)
		if changed:
			prop.set_parts(PackedStringArray(data.parts))
		prop.holder_id = int(data.holder)
		prop.support_id = int(data.support)
		prop.set_available(bool(data.available))
		prop.apply_physics(data, force_snap or fresh or new_round or changed)
	_apply_supplies(state.supplies, int(state.frame), force_snap or new_round)
	for prop: RumblePickup in pickups.values():
		if prop.dynamic_drop:
			if prop.pickup_id not in drop_ids:
				_remove_drop(prop.pickup_id)
	for actor: RumbleActor in actors.values():
		var previous := actor._rig.held_pickup
		actor._rig.held_pickup = pickups.get(int(held_bodies.get(actor.actor_id, -1)))
		if actor.is_local and is_instance_valid(previous) and previous != actor._rig.held_pickup:
			previous.local_grip = false


func _apply_supplies(items: Array, frame: int, snap: bool) -> void:
	for data: Dictionary in items:
		var prop: RumblePickup = pickups.get(int(data.id))
		if prop and (snap or frame > int(prop.get_meta("supply_frame", -1))):
			prop.set_meta("supply_frame", frame)
			prop.simulation_enabled = false
			prop.support_id = int(data.support)
			prop.holder_id = int(data.holder)
			var changed := prop.remaining_parts != PackedStringArray(data.parts)
			var restored := not prop.available and bool(data.available)
			if changed:
				prop.set_parts(PackedStringArray(data.parts))
			if prop.available != bool(data.available):
				prop.set_available(bool(data.available))
			prop.apply_physics(data, snap or changed or restored)
