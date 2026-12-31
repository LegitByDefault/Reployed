class_name DeployedShellCoordinator
extends Node

@export var shell_path: NodePath
@export var lobby_path: NodePath
@export var offers_board_path: NodePath
@export var radio_system_path: NodePath
@export var default_lan_port: int = 24567
@export var default_match_scene: String = "res://scenes/BattlefieldMain.tscn"

var shell: DeployedFrontendShell
var lobby: Node
var offers_board: DeployedOffersBoard
var radio_system: DeployedRadioSystem

var _last_launch_config: Dictionary = {}

func _ready() -> void:
	shell = get_node_or_null(shell_path) as DeployedFrontendShell
	lobby = get_node_or_null(lobby_path)
	offers_board = get_node_or_null(offers_board_path) as DeployedOffersBoard
	radio_system = get_node_or_null(radio_system_path) as DeployedRadioSystem

	if shell == null:
		push_error("DeployedShellCoordinator: shell_path is not assigned.")
		return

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

	_on_role_selected(shell.current_role)

func _on_role_selected(role: DeployedFrontendShell.AccessRole) -> void:
	var is_dev := (role == DeployedFrontendShell.AccessRole.DEV_INFINITE)

	if offers_board != null:
		offers_board.is_dev_profile = is_dev
		if is_dev:
			offers_board.balance_changed.emit(999999999, true)
		else:
			offers_board.balance_changed.emit(offers_board.player_cash, false)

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
		radio_system.rotate_team_key_via_keypad(code)
	else:
		radio_system.encryption_paid_for_match = true

	radio_system.enable_channel_encryption(channel_index, true)
	_sync_offers_if_host()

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

func _on_peer_connected(_peer_id: int) -> void:
	if offers_board == null:
		return
	if multiplayer.is_server():
		offers_board.host_merge_player_offers(offers_board.local_offers)
		_broadcast_synced_offers()
	elif multiplayer.has_multiplayer_peer():
		rpc_id(1, "_rpc_submit_local_offers", offers_board.local_offers)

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
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(default_lan_port, max_players) == OK:
		multiplayer.multiplayer_peer = peer

func _start_lan_client() -> void:
	var host_ip := "127.0.0.1"
	if lobby != null and lobby.has_method("get_discovered_host_ip"):
		host_ip = str(lobby.call("get_discovered_host_ip"))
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
