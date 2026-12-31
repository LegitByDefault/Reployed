class_name DeployedLanLobby
extends Node

signal lobby_updated(peers: Dictionary)
signal match_countdown(seconds_left: int)
signal match_starting(seed: int, map_id: String, weather: String)

const DEFAULT_PORT := 24570
const DISCOVERY_PORT := 24571

var peers_ready: Dictionary = {}
var _udp_peer := PacketPeerUDP.new()
var _listening: bool = false

func start_discovery_listener(port: int = DISCOVERY_PORT) -> int:
	if _listening:
		return OK
	var err := _udp_peer.bind(port)
	if err == OK:
		_listening = true
	return err

func broadcast_host_beacon(host_name: String, player_count: int, max_players: int = 8, port: int = DISCOVERY_PORT) -> void:
	var packet := JSON.stringify({
		"game": "Deployed",
		"host": host_name,
		"players": player_count,
		"max": max_players,
		"game_port": DEFAULT_PORT
	}).to_utf8_buffer()
	_udp_peer.set_broadcast_enabled(true)
	_udp_peer.set_dest_address("255.255.255.255", port)
	_udp_peer.put_packet(packet)

func poll_beacons() -> Array:
	var found: Array = []
	if not _listening:
		return found
	while _udp_peer.get_available_packet_count() > 0:
		var raw := _udp_peer.get_packet().get_string_from_utf8()
		var parsed = JSON.parse_string(raw)
		if typeof(parsed) == TYPE_DICTIONARY and parsed.get("game", "") == "Deployed":
			parsed["ip"] = _udp_peer.get_packet_ip()
			found.append(parsed)
	return found

@rpc("any_peer", "reliable")
func rpc_set_ready(peer_id: int, is_ready: bool) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	peers_ready[peer_id] = is_ready
	rpc("rpc_sync_ready_state", peers_ready)

@rpc("authority", "reliable")
func rpc_sync_ready_state(state: Dictionary) -> void:
	peers_ready = state.duplicate(true)
	emit_signal("lobby_updated", peers_ready)

func host_start_match(map_id: String = "ridge_basin", weather: String = "overcast", countdown_sec: int = 5) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var seed := int(Time.get_unix_time_from_system()) ^ randi()
	for i in range(countdown_sec, 0, -1):
		emit_signal("match_countdown", i)
	rpc("rpc_begin_match", seed, map_id, weather)

@rpc("authority", "reliable")
func rpc_begin_match(seed: int, map_id: String, weather: String) -> void:
	emit_signal("match_starting", seed, map_id, weather)

func stop_discovery() -> void:
	if _listening:
		_udp_peer.close()
		_listening = false
