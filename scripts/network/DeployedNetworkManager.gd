extends Node

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 11

signal player_connected(peer_id: int, player_info: Dictionary)
signal player_disconnected(peer_id: int)
signal lobby_chat_received(sender_name: String, message: String)

enum MatchPhase { PREGAME, LOBBY, IN_MATCH }
var current_phase: MatchPhase = MatchPhase.PREGAME

var peer: ENetMultiplayerPeer = null
var players: Dictionary = {}
var local_player_name: String = "Operator"
var local_radio_on: bool = true
var local_radio_channel: int = 1

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)

func host_game(port: int = DEFAULT_PORT) -> Error:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	if GameConfig.local_role < GameConfig.Role.HOST:
		GameConfig.local_role = GameConfig.Role.HOST
	players[1] = _build_local_info()
	emit_signal("player_connected", 1, players[1])
	return OK

func join_game(host_ip: String, port: int = DEFAULT_PORT) -> Error:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(host_ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK

func leave_game() -> void:
	if peer:
		peer.close()
		peer = null
	multiplayer.multiplayer_peer = null
	players.clear()

func send_lobby_chat(message: String) -> void:
	if message.strip_edges().is_empty():
		return
	if current_phase == MatchPhase.IN_MATCH:
		return
	rpc("_rpc_receive_lobby_chat", local_player_name, message)

@rpc("any_peer", "call_local", "reliable")
func _rpc_receive_lobby_chat(sender_name: String, message: String) -> void:
	emit_signal("lobby_chat_received", sender_name, message)

func set_match_phase(phase: MatchPhase) -> void:
	if not multiplayer.is_server():
		return
	rpc("_rpc_sync_phase", int(phase))

@rpc("authority", "call_local", "reliable")
func _rpc_sync_phase(phase_int: int) -> void:
	current_phase = phase_int as MatchPhase

func _build_local_info() -> Dictionary:
	return {
		"name": local_player_name,
		"role": GameConfig.local_role,
		"radio_on": local_radio_on,
		"radio_channel": local_radio_channel
	}

@rpc("any_peer", "reliable")
func _rpc_register_player(info: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	players[id] = info
	emit_signal("player_connected", id, info)

func _on_peer_connected(id: int) -> void:
	rpc_id(id, "_rpc_register_player", _build_local_info())

func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	emit_signal("player_disconnected", id)

func _on_connected_to_server() -> void:
	var my_id := multiplayer.get_unique_id()
	players[my_id] = _build_local_info()

func _on_connection_failed() -> void:
	leave_game()
