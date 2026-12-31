class_name DeployedLanLobbyHelper
extends Node

signal lobby_hosting_started(port: int)
signal lobby_joined(server_ip: String, port: int)
signal lobby_disconnected(reason: String)
signal lobby_roster_changed(roster: Dictionary)
signal reconnect_snapshot_received(snapshot: Dictionary)

@export var default_port := 24567
@export var max_clients := 7 # 1 host + 7 clients = 8-player LAN lobby
@export var reconnect_grace_sec := 25.0

@export var supply_system: DeployedSupplyAndSuitcaseSystem
@export var comms_system: DeployedCommsAndFeedlineSystem
@export var lan_sync_helper: DeployedLanSyncHelper

# peer_id -> Dictionary { "callsign": String, "team": int, "camo_id": String, "connected": bool, "last_seen_unix": float }
var _roster: Dictionary = {}

# Permanent match state cached on the authoritative host for reconnect/late-join resync.
var _shattered_bathtubs: Dictionary = {} # tub_id -> { "cause": String, "pos": Vector3 }
var _local_profile: Dictionary = {"callsign": "Operator", "team": 1, "camo_id": "camo_woodland"}
var _peer: ENetMultiplayerPeer = null


func _ready() -> void:
	if multiplayer != null:
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		multiplayer.connected_to_server.connect(_on_connected_to_server)
		multiplayer.connection_failed.connect(_on_connection_failed)
		multiplayer.server_disconnected.connect(_on_server_disconnected)

	if is_instance_valid(lan_sync_helper) and is_instance_valid(lan_sync_helper.ballistics_system):
		var bal := lan_sync_helper.ballistics_system
		if not bal.bathtub_shattered.is_connected(_on_bathtub_shattered):
			bal.bathtub_shattered.connect(_on_bathtub_shattered)


func set_local_profile(callsign: String, team: int, camo_id: String = "camo_woodland") -> void:
	_local_profile = {
		"callsign": callsign.strip_edges() if not callsign.strip_edges().is_empty() else "Operator",
		"team": team,
		"camo_id": camo_id
	}
	if multiplayer.has_multiplayer_peer():
		var my_id := multiplayer.get_unique_id()
		if multiplayer.is_server():
			_upsert_roster_entry(my_id, _local_profile, true)
			rpc("rpc_sync_roster", _roster)
		else:
			rpc_id(1, "rpc_register_profile", _local_profile)


func host_lan(port: int = default_port) -> Error:
	leave_lobby("rehosting")
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_clients)
	if err != OK:
		push_error("DeployedLanLobbyHelper: create_server failed on port %d (err %d)" % [port, err])
		return err

	_peer = peer
	multiplayer.multiplayer_peer = _peer
	_upsert_roster_entry(1, _local_profile, true)
	emit_signal("lobby_hosting_started", port)
	emit_signal("lobby_roster_changed", _roster.duplicate(true))
	return OK


func join_lan(address: String, port: int = default_port) -> Error:
	leave_lobby("reconnecting")
	var clean_addr := address.strip_edges()
	if clean_addr.is_empty():
		return ERR_INVALID_PARAMETER

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_addr, port)
	if err != OK:
		push_error("DeployedLanLobbyHelper: create_client failed to %s:%d (err %d)" % [clean_addr, port, err])
		return err

	_peer = peer
	multiplayer.multiplayer_peer = _peer
	emit_signal("lobby_joined", clean_addr, port)
	return OK


func leave_lobby(reason: String = "left") -> void:
	if multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	_peer = null
	_roster.clear()
	emit_signal("lobby_disconnected", reason)
	emit_signal("lobby_roster_changed", {})


func request_resync() -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	rpc_id(1, "rpc_server_send_snapshot")


func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_upsert_roster_entry(peer_id, {"callsign": "Peer_%d" % peer_id, "team": 0, "camo_id": "camo_woodland"}, true)
	rpc("rpc_sync_roster", _roster)
	_send_snapshot_to_peer(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if _roster.has(peer_id):
		var entry: Dictionary = _roster[peer_id]
		entry["connected"] = false
		entry["last_seen_unix"] = Time.get_unix_time_from_system()
		_roster[peer_id] = entry
	rpc("rpc_sync_roster", _roster)
	emit_signal("lobby_roster_changed", _roster.duplicate(true))


func _on_connected_to_server() -> void:
	var my_id := multiplayer.get_unique_id()
	_upsert_roster_entry(my_id, _local_profile, true)
	rpc_id(1, "rpc_register_profile", _local_profile)
	rpc_id(1, "rpc_server_send_snapshot")


func _on_connection_failed() -> void:
	leave_lobby("connection_failed")


func _on_server_disconnected() -> void:
	leave_lobby("host_closed")


func _on_bathtub_shattered(tub_id: String, cause: String, pos: Vector3) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	_shattered_bathtubs[tub_id] = {"cause": cause, "pos": pos}


func _upsert_roster_entry(peer_id: int, profile: Dictionary, connected: bool) -> void:
	var existing: Dictionary = _roster.get(peer_id, {})
	_roster[peer_id] = {
		"callsign": str(profile.get("callsign", existing.get("callsign", "Operator"))),
		"team": int(profile.get("team", existing.get("team", 1))),
		"camo_id": str(profile.get("camo_id", existing.get("camo_id", "camo_woodland"))),
		"connected": connected,
		"last_seen_unix": Time.get_unix_time_from_system()
	}


func _send_snapshot_to_peer(peer_id: int) -> void:
	var markers: Array = []
	if is_instance_valid(supply_system):
		markers = supply_system.get_map_markers()

	var tubs: Array = []
	for tub_id in _shattered_bathtubs.keys():
		var t: Dictionary = _shattered_bathtubs[tub_id]
		tubs.append({
			"tub_id": str(tub_id),
			"cause": str(t.get("cause", "grenade")),
			"pos": t.get("pos", Vector3.ZERO)
		})

	var snapshot := {
		"shattered_bathtubs": tubs,
		"cargo_markers": markers,
		"roster": _roster.duplicate(true)
	}
	rpc_id(peer_id, "rpc_client_apply_snapshot", snapshot)


@rpc("any_peer", "call_remote", "reliable")
func rpc_register_profile(profile: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	_upsert_roster_entry(sender_id, profile, true)
	rpc("rpc_sync_roster", _roster)
	emit_signal("lobby_roster_changed", _roster.duplicate(true))


@rpc("any_peer", "call_remote", "reliable")
func rpc_server_send_snapshot() -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	_send_snapshot_to_peer(sender_id)


@rpc("authority", "call_remote", "reliable")
func rpc_sync_roster(roster: Dictionary) -> void:
	_roster = roster.duplicate(true)
	emit_signal("lobby_roster_changed", _roster.duplicate(true))


@rpc("authority", "call_remote", "reliable")
func rpc_client_apply_snapshot(snapshot: Dictionary) -> void:
	if typeof(snapshot) != TYPE_DICTIONARY:
		return

	var roster_val: Variant = snapshot.get("roster")
	if typeof(roster_val) == TYPE_DICTIONARY:
		_roster = roster_val.duplicate(true)
		emit_signal("lobby_roster_changed", _roster.duplicate(true))

	var tubs_val: Variant = snapshot.get("shattered_bathtubs")
	if typeof(tubs_val) == TYPE_ARRAY and is_instance_valid(lan_sync_helper) and is_instance_valid(lan_sync_helper.ballistics_system):
		var bal := lan_sync_helper.ballistics_system
		for item in tubs_val:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var tub_id := str(item.get("tub_id", ""))
			var cause := str(item.get("cause", "grenade"))
			var pos: Vector3 = item.get("pos", Vector3.ZERO)
			_shattered_bathtubs[tub_id] = {"cause": cause, "pos": pos}
			if bal.is_bathtub_intact(tub_id):
				bal.apply_grenade_to_bathtub(tub_id, pos, cause)

	var markers_val: Variant = snapshot.get("cargo_markers")
	if typeof(markers_val) == TYPE_ARRAY and is_instance_valid(supply_system):
		for m in markers_val:
			if typeof(m) != TYPE_DICTIONARY:
				continue
			var drop_id := str(m.get("id", ""))
			var looted := bool(m.get("looted", false))
			if looted and not drop_id.is_empty():
				supply_system.mark_cargo_drop_looted(drop_id)

	emit_signal("reconnect_snapshot_received", snapshot.duplicate(true))
