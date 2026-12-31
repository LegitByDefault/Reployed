class_name DeployedShellCoordinator
extends Node

const BEACON_MAGIC := "DEPLOYED_LAN_V1"

signal discovered_hosts_changed(hosts: Array)
signal encryption_resynced(channel_index: int, key_epoch: int, is_encrypted: bool, has_looted_enemy_key: bool)
signal looted_enemy_key_flagged(key_code: String, source_team_id: int, channel_index: int)

@export var shell_path: NodePath
@export var lobby_path: NodePath
@export var offers_board_path: NodePath
@export var radio_system_path: NodePath
@export var default_lan_port: int = 24567
@export var beacon_port: int = 24568
@export var beacon_interval_sec: float = 1.0
@export var host_ttl_sec: float = 4.0
@export var default_match_scene: String = "res://scenes/BattlefieldMain.tscn"

var shell: DeployedFrontendShell
var lobby: Node
var offers_board: DeployedOffersBoard
var radio_system: DeployedRadioSystem

var discovered_hosts: Dictionary = {} # ip -> { ip, port, map_id, players, max_players, key_epoch, last_seen }
var key_epoch: int = 1
var team_key_code: String = ""
var looted_enemy_keys: Array = [] # Array of { key, source_team_id, channel_index, epoch, kept_on_win }

var _last_launch_config: Dictionary = {}
var _beacon_broadcaster := PacketPeerUDP.new()
var _beacon_listener := PacketPeerUDP.new()
var _beacon_timer: float = 0.0
var _is_broadcasting: bool = false
var _is_listening: bool = false
var _known_peers: Dictionary = {} # peer_id -> disconnect_count

func _ready() -> void:
	shell = get_node_or_null(shell_path) as DeployedFrontendShell
	lobby = get_node_or_null(lobby_path)
	offers_board = get_node_or_null(offers_board_path) as DeployedOffersBoard
	radio_system = get_node_or_null(radio_system_path) as DeployedRadioSystem

	if shell == null:
		push_error("DeployedShellCoordinator: shell_path is not assigned.")
		return

	shell.bind_coordinator(self)
	shell.role_selected.connect(_on_role_selected)
	shell.match_launch_requested.connect(_on_match_launch_requested)
	shell.encryption_purchase_requested.connect(_on_encryption_purchase_requested)
	shell.cache_waypoint_selected.connect(_on_cache_waypoint_selected)
	shell.offer_claim_requested.connect(_on_offer_claim_requested)

	if offers_board != null:
		offers_board.offers_updated.connect(_on_offers_updated)
		offers_board.balance_changed.connect(_on_balance_changed)

	if lobby != null and lobby.has_signal("peer_connected"):
		lobby.peer_connected.connect(_on_peer_connected)

	multiplayer.peer_connected.connect(_on_multiplayer_peer_connected)
	multiplayer.peer_disconnected.connect(_on_multiplayer_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)

	_start_beacon_listener()
	_on_role_selected(shell.current_role)

func _exit_tree() -> void:
	_stop_beacons()

func _process(delta: float) -> void:
	_poll_beacon_listener()
	_prune_stale_hosts()

	if _is_broadcasting and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_beacon_timer += delta
		if _beacon_timer >= beacon_interval_sec:
			_beacon_timer = 0.0
			_send_host_beacon()

func get_discovered_host_ip() -> String:
	var best_ip := "127.0.0.1"
	var best_seen := -1.0
	for ip in discovered_hosts.keys():
		var entry: Dictionary = discovered_hosts[ip]
		var seen := float(entry.get("last_seen", 0.0))
		if seen > best_seen:
			best_seen = seen
			best_ip = str(ip)
	return best_ip

func register_looted_enemy_key(key_code: String, source_team_id: int, channel_index: int = -1, keep_on_win: bool = true) -> void:
	if key_code.is_empty():
		return
	var local_team := radio_system.team_id if radio_system != null else 0
	if source_team_id == local_team or key_code == team_key_code:
		return

	for existing in looted_enemy_keys:
		if existing is Dictionary and str(existing.get("key", "")) == key_code:
			existing["kept_on_win"] = bool(existing.get("kept_on_win", false)) or keep_on_win
			return

	var ch := channel_index if channel_index >= 0 else (radio_system.active_channel if radio_system != null else 0)
	var entry := {
		"key": key_code,
		"source_team_id": source_team_id,
		"channel_index": ch,
		"epoch": key_epoch,
		"kept_on_win": keep_on_win,
		"flagged_as_loot": true,
	}
	looted_enemy_keys.append(entry)
	looted_enemy_key_flagged.emit(key_code, source_team_id, ch)

func has_looted_enemy_key(key_code: String = "") -> bool:
	if looted_enemy_keys.is_empty():
		return false
	if key_code.is_empty():
		return true
	for entry in looted_enemy_keys:
		if entry is Dictionary and str(entry.get("key", "")) == key_code:
			return true
	return false

func get_shareable_looted_key() -> Dictionary:
	if looted_enemy_keys.is_empty():
		return {}
	return looted_enemy_keys[looted_enemy_keys.size() - 1]

func _start_beacon_listener() -> void:
	if _is_listening:
		return
	if _beacon_listener.bind(beacon_port) == OK:
		_is_listening = true

func _start_beacon_broadcaster() -> void:
	if _is_broadcasting:
		return
	_beacon_broadcaster.set_broadcast_enabled(true)
	_is_broadcasting = true
	_beacon_timer = beacon_interval_sec

func _stop_beacons() -> void:
	if _is_listening:
		_beacon_listener.close()
		_is_listening = false
	if _is_broadcasting:
		_beacon_broadcaster.close()
		_is_broadcasting = false

func _send_host_beacon() -> void:
	var payload := {
		"magic": BEACON_MAGIC,
		"port": default_lan_port,
		"map_id": str(_last_launch_config.get("map_id", shell.default_map_id if shell != null else "ridge_creek_01")),
		"players": multiplayer.get_peers().size() + 1,
		"max_players": int(_last_launch_config.get("max_players", shell.max_lan_players if shell != null else 10)),
		"key_epoch": key_epoch,
	}
	var bytes := JSON.stringify(payload).to_utf8_buffer()
	_beacon_broadcaster.set_dest_address("255.255.255.255", beacon_port)
	_beacon_broadcaster.put_packet(bytes)

func _poll_beacon_listener() -> void:
	if not _is_listening:
		return
	while _beacon_listener.get_available_packet_count() > 0:
		var pkt := _beacon_listener.get_packet()
		var sender_ip := _beacon_listener.get_packet_ip()
		var parsed: Variant = JSON.parse_string(pkt.get_string_from_utf8())
		if not (parsed is Dictionary):
			continue
		var d: Dictionary = parsed
		if str(d.get("magic", "")) != BEACON_MAGIC:
			continue
		discovered_hosts[sender_ip] = {
			"ip": sender_ip,
			"port": int(d.get("port", default_lan_port)),
			"map_id": str(d.get("map_id", "ridge_creek_01")),
			"players": int(d.get("players", 1)),
			"max_players": int(d.get("max_players", 10)),
			"key_epoch": int(d.get("key_epoch", 1)),
			"last_seen": Time.get_unix_time_from_system(),
		}
		discovered_hosts_changed.emit(discovered_hosts.values())

func _prune_stale_hosts() -> void:
	var now := Time.get_unix_time_from_system()
	var changed := false
	for ip in discovered_hosts.keys():
		var entry: Dictionary = discovered_hosts[ip]
		if now - float(entry.get("last_seen", 0.0)) > host_ttl_sec:
			discovered_hosts.erase(ip)
			changed = true
	if changed:
		discovered_hosts_changed.emit(discovered_hosts.values())

func _on_role_selected(role: DeployedFrontendShell.AccessRole) -> void:
	var is_dev := (role == DeployedFrontendShell.AccessRole.DEV_INFINITE)

	if offers_board != null:
		offers_board.is_dev_profile = is_dev
		offers_board.balance_changed.emit(999999999 if is_dev else offers_board.player_cash, is_dev)

	if radio_system != null and is_dev and radio_system.current_tier == DeployedRadioSystem.RadioTier.BASIC_FRS:
		radio_system.current_tier = DeployedRadioSystem.RadioTier.HT_GMRS

	if shell != null:
		shell.is_dev_unlocked = is_dev
		shell.cash_display = 999999999 if is_dev else (offers_board.player_cash if offers_board != null else shell.cash_display)
		shell._apply_role(role) if shell.has_method("_apply_role") else null

func _on_encryption_purchase_requested(channel_index: int, rotate_key: bool) -> void:
	if radio_system == null:
		push_warning("DeployedShellCoordinator: radio_system missing; cannot apply encryption.")
		return

	if not radio_system.can_encrypt():
		radio_system.current_tier = DeployedRadioSystem.RadioTier.HT_GMRS

	var fee := 0
	if offers_board != null:
		fee = offers_board.team_key_rotation_fee if rotate_key else offers_board.encryption_match_fee
		if not offers_board.try_spend(fee):
			push_warning("Insufficient funds for encryption action (cost: %d)." % fee)
			return

	var code := _generate_key_code(channel_index, rotate_key)
	if rotate_key or radio_system.active_encryption_key.is_empty():
		key_epoch += 1
		team_key_code = code
		radio_system.rotate_team_key_via_keypad(code)
	else:
		team_key_code = radio_system.active_encryption_key
		radio_system.encryption_paid_for_match = true

	radio_system.enable_channel_encryption(channel_index, true)
	_sync_offers_if_host()
	_broadcast_encryption_state_to_all()

func _on_offer_claim_requested(offer_id: String) -> void:
	if offers_board == null:
		return
	var local_peer_id := _get_local_peer_id()

	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		rpc_id(1, "_rpc_request_claim_offer", offer_id, local_peer_id)
		return

	_host_process_offer_claim(offer_id, local_peer_id)

@rpc("any_peer", "call_local", "reliable")
func _rpc_request_claim_offer(offer_id: String, buyer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_host_process_offer_claim(offer_id, buyer_id)

func _host_process_offer_claim(offer_id: String, buyer_id: int) -> void:
	if offers_board == null:
		return
	var target_offer := _find_offer(offer_id)
	if target_offer.is_empty():
		return

	var price := int(target_offer.get("price", 0))
	var offer_type := str(target_offer.get("type", "buy"))
	if offer_type == "sell" and not offers_board.try_spend(price):
		return

	if offers_board.host_try_claim_offer(offer_id, buyer_id):
		if offer_type == "buy" and buyer_id == _get_local_peer_id():
			offers_board.add_cash(price)
		_broadcast_synced_offers()

func _on_peer_connected(peer_id: int) -> void:
	_on_multiplayer_peer_connected(peer_id)

func _on_multiplayer_peer_connected(peer_id: int) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return

	var is_reconnect := _known_peers.get(peer_id, 0) > 0
	if is_reconnect:
		push_info("DeployedShellCoordinator: resyncing encryption & offers to reconnected peer %d" % peer_id)

	_sync_peer_encryption_state(peer_id)

	if offers_board != null:
		offers_board.host_merge_player_offers(offers_board.local_offers)
		rpc_id(peer_id, "_rpc_receive_synced_offers", offers_board.synced_offers)

func _on_multiplayer_peer_disconnected(peer_id: int) -> void:
	_known_peers[peer_id] = int(_known_peers.get(peer_id, 0)) + 1

func _on_connected_to_server() -> void:
	if offers_board != null and not offers_board.local_offers.is_empty():
		rpc_id(1, "_rpc_submit_local_offers", offers_board.local_offers)
	rpc_id(1, "_rpc_request_encryption_resync", _get_local_peer_id(), key_epoch)

@rpc("any_peer", "reliable")
func _rpc_request_encryption_resync(requester_peer_id: int, client_epoch: int) -> void:
	if not multiplayer.is_server():
		return
	if client_epoch != key_epoch:
		_sync_peer_encryption_state(requester_peer_id)

func _sync_peer_encryption_state(peer_id: int) -> void:
	if radio_system == null:
		return
	var host_team_id := radio_system.team_id
	var team_key := team_key_code if not team_key_code.is_empty() else radio_system.active_encryption_key
	var paid := radio_system.encryption_paid_for_match
	var channel_states := radio_system.channel_encryption_enabled.duplicate()
	var active_ch := radio_system.active_channel
	rpc_id(peer_id, "_rpc_apply_encryption_resync", key_epoch, host_team_id, active_ch, team_key, paid, channel_states)

func _broadcast_encryption_state_to_all() -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server() or radio_system == null:
		return
	var team_key := team_key_code if not team_key_code.is_empty() else radio_system.active_encryption_key
	rpc("_rpc_apply_encryption_resync", key_epoch, radio_system.team_id, radio_system.active_channel, team_key, radio_system.encryption_paid_for_match, radio_system.channel_encryption_enabled.duplicate())

@rpc("authority", "call_remote", "reliable")
func _rpc_apply_encryption_resync(
	server_epoch: int,
	server_team_id: int,
	active_ch: int,
	team_key: String,
	paid: bool,
	channel_states: Array
) -> void:
	if radio_system == null:
		return
	if server_epoch < key_epoch and not team_key_code.is_empty():
		return

	var prev_key := radio_system.active_encryption_key
	var prev_team_id := radio_system.team_id
	# Flag any non-matching active key before resyncing the team epoch
	if not prev_key.is_empty() and not team_key.is_empty() and prev_key != team_key and prev_key != team_key_code:
		var enemy_team := prev_team_id if prev_team_id != server_team_id else (server_team_id + 1)
		register_looted_enemy_key(prev_key, enemy_team, active_ch, true)

	key_epoch = server_epoch
	team_key_code = team_key

	if radio_system.can_encrypt():
		radio_system.active_encryption_key = team_key
		radio_system.encryption_paid_for_match = paid
		for i in range(min(channel_states.size(), radio_system.channel_encryption_enabled.size())):
			radio_system.channel_encryption_enabled[i] = bool(channel_states[i])
		radio_system.encryption_state_changed.emit(active_ch, bool(radio_system.channel_encryption_enabled[active_ch]))

	encryption_resynced.emit(active_ch, key_epoch, paid and not team_key.is_empty(), has_looted_enemy_key())

@rpc("any_peer", "reliable")
func _rpc_submit_local_offers(incoming_offers: Array) -> void:
	if not multiplayer.is_server() or offers_board == null:
		return
	offers_board.host_merge_player_offers(incoming_offers)
	_broadcast_synced_offers()

func _broadcast_synced_offers() -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server() or offers_board == null:
		return
	rpc("_rpc_receive_synced_offers", offers_board.synced_offers)

@rpc("authority", "call_remote", "reliable")
func _rpc_receive_synced_offers(synced: Array) -> void:
	if offers_board == null:
		return
	offers_board.synced_offers = synced
	offers_board.offers_updated.emit(synced)

func _on_offers_updated(all_offers: Array) -> void:
	var list := shell.get_node_or_null("VBoxContainer/TabContainer/Offers Store/ItemList") as ItemList
	if list == null:
		return
	list.clear()
	for o in all_offers:
		var status := "" if bool(o.get("active", true)) else " [CLAIMED]"
		list.add_item("[%s] %s — $%d%s" % [
			str(o.get("type", "trade")).to_upper(),
			str(o.get("item_id", "item")),
			int(o.get("price", 0)),
			status,
		])

func _on_balance_changed(new_balance: int, is_infinite: bool) -> void:
	if shell == null:
		return
	shell.cash_display = new_balance
	shell.is_dev_unlocked = is_infinite
	var cash_label := shell.get_node_or_null("VBoxContainer/HBoxContainer/Label") as Label
	if cash_label != null:
		cash_label.text = "∞" if is_infinite else "$%d" % new_balance

func _on_cache_waypoint_selected(cache_id: String, coords_xz: Vector2) -> void:
	_last_launch_config["waypoint_cache_id"] = cache_id
	_last_launch_config["waypoint_xz"] = coords_xz

func _on_match_launch_requested(role: DeployedFrontendShell.AccessRole, seed_value: int, max_players: int, map_id: String) -> void:
	_last_launch_config = {
		"role": role,
		"seed": seed_value,
		"max_players": max_players,
		"map_id": map_id,
		"radio_tier": radio_system.current_tier if radio_system != null else DeployedRadioSystem.RadioTier.BASIC_FRS,
		"encryption_key": radio_system.active_encryption_key if radio_system != null else "",
	}

	if offers_board != null:
		offers_board.host_merge_player_offers(offers_board.local_offers)

	match role:
		DeployedFrontendShell.AccessRole.HOST_LAN, DeployedFrontendShell.AccessRole.DEV_INFINITE:
			_start_lan_host(max_players)
		DeployedFrontendShell.AccessRole.CLIENT_LAN:
			_start_lan_client()
		DeployedFrontendShell.AccessRole.PLAYER:
			pass

	if lobby != null and lobby.has_method("set_match_config"):
		lobby.call("set_match_config", _last_launch_config)

	if ResourceLoader.exists(default_match_scene):
		get_tree().change_scene_to_file(default_match_scene)

func _start_lan_host(max_players: int) -> void:
	if lobby != null and lobby.has_method("host_game"):
		lobby.call("host_game", default_lan_port, max_players)
	else:
		var peer := ENetMultiplayerPeer.new()
		if peer.create_server(default_lan_port, max_players) == OK:
			multiplayer.multiplayer_peer = peer
	_start_beacon_broadcaster()

func _start_lan_client() -> void:
	var host_ip := get_discovered_host_ip()
	if lobby != null and lobby.has_method("discovered_host_ip"):
		var lobby_ip := str(lobby.get("discovered_host_ip"))
		if not lobby_ip.is_empty():
			host_ip = lobby_ip
	if lobby != null and lobby.has_method("join_game"):
		lobby.call("join_game", host_ip, default_lan_port)
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(host_ip, default_lan_port) == OK:
		multiplayer.multiplayer_peer = peer

func _sync_offers_if_host() -> void:
	if offers_board == null:
		return
	offers_board.host_merge_player_offers(offers_board.local_offers)
	_broadcast_synced_offers()

func _find_offer(offer_id: String) -> Dictionary:
	if offers_board == null:
		return {}
	for o in offers_board.synced_offers:
		if str(o.get("id", "")) == offer_id:
			return o
	return {}

func _generate_key_code(channel_index: int, rotate_key: bool) -> String:
	var nonce := Time.get_ticks_msec() % 10000
	return "CH%d-%s-%04d" % [channel_index, "ROT" if rotate_key else "ENC", nonce]

func _get_local_peer_id() -> int:
	if multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1
