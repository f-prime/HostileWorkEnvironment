extends MultiplayerPeerExtension
## Server-only adapter. Both listeners feed the same SceneMultiplayer, so RPC
## authorization, registration and all game state use the original peer IDs.

var udp := ENetMultiplayerPeer.new()
var web := WebSocketMultiplayerPeer.new()
var routes: Dictionary[int, MultiplayerPeer] = {}
var capacity: int
var target := 0
var channel := 0
var mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE


static func web_client() -> WebSocketMultiplayerPeer:
	var socket := WebSocketMultiplayerPeer.new()
	configure_socket(socket)
	return socket


static func configure_socket(socket: WebSocketMultiplayerPeer) -> void:
	# Initial state and custom map catalog are reliable, unfragmented RPCs.
	socket.inbound_buffer_size = 4 * 1024 * 1024
	socket.outbound_buffer_size = 4 * 1024 * 1024


func listen(port: int, web_port: int, limit: int) -> Error:
	capacity = limit
	configure_socket(web)
	var error := udp.create_server(port, limit)
	if error != OK:
		return error
	error = web.create_server(web_port, "127.0.0.1")
	if error != OK:
		udp.close()
		return error
	for transport: MultiplayerPeer in [udp, web]:
		transport.peer_connected.connect(_joined.bind(transport))
		transport.peer_disconnected.connect(_left.bind(transport))
	return OK


func _joined(id: int, transport: MultiplayerPeer) -> void:
	if routes.has(id) or routes.size() >= capacity:
		transport.disconnect_peer(id, true)
		return
	routes[id] = transport
	peer_connected.emit(id)


func _left(id: int, transport: MultiplayerPeer) -> void:
	if routes.get(id) == transport:
		routes.erase(id)
		peer_disconnected.emit(id)


func is_live(id: int) -> bool:
	if routes.get(id) == udp:
		return udp.get_peer(id).get_state() == ENetPacketPeer.STATE_CONNECTED
	if routes.get(id) == web:
		return web.get_peer(id).get_ready_state() == WebSocketPeer.STATE_OPEN
	return false


func _poll() -> void:
	udp.poll()
	web.poll()


func _next() -> MultiplayerPeer:
	return udp if udp.get_available_packet_count() > 0 else web


func _get_available_packet_count() -> int:
	return udp.get_available_packet_count() + web.get_available_packet_count()


func _get_packet_script() -> PackedByteArray:
	return _next().get_packet()


func _get_packet_peer() -> int:
	return _next().get_packet_peer()


func _get_packet_channel() -> int:
	return _next().get_packet_channel()


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return _next().get_packet_mode()


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if target > 0:
		return _send(target, buffer)
	for id: int in routes:
		if id != -target:
			var error := _send(id, buffer)
			if error != OK:
				return error
	return OK


func _send(id: int, buffer: PackedByteArray) -> Error:
	var transport: MultiplayerPeer = routes.get(id)
	if not transport:
		return ERR_DOES_NOT_EXIST
	# A client may close mid-snapshot before the next poll emits peer_disconnected.
	if not is_live(id):
		return OK
	transport.set_target_peer(id)
	if transport == udp:
		udp.transfer_channel = channel
		udp.transfer_mode = mode
	return transport.put_packet(buffer)


func _set_target_peer(id: int) -> void:
	target = id

func _set_transfer_channel(value: int) -> void:
	channel = value

func _get_transfer_channel() -> int:
	return channel

func _set_transfer_mode(value: MultiplayerPeer.TransferMode) -> void:
	mode = value

func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return mode

func _get_max_packet_size() -> int:
	return mini(web.get_max_packet_size(), udp.get_max_packet_size())

func _get_unique_id() -> int:
	return 1

func _is_server() -> bool:
	return true

func _is_server_relay_supported() -> bool:
	return false

func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return udp.get_connection_status()

func _set_refuse_new_connections(value: bool) -> void:
	udp.refuse_new_connections = value
	web.refuse_new_connections = value

func _is_refusing_new_connections() -> bool:
	return udp.refuse_new_connections

func _disconnect_peer(id: int, force: bool) -> void:
	if routes.has(id):
		routes[id].disconnect_peer(id, force)
		if force:
			routes.erase(id)

func _close() -> void:
	routes.clear()
	udp.close()
	web.close()
