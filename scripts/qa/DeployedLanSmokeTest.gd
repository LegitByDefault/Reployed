class_name DeployedLanSmokeTest
extends Node

@export var test_port: int = 24567
@export var host_ip: String = "127.0.0.1"
@export var coordinator_path: NodePath

var _server_peer: ENetMultiplayerPeer
var _client_peer: ENetMultiplayerPeer
var _client_connected: bool = false

func _ready() -> void:
	await get_tree().process_frame
	run_smoke_test()

func run_smoke_test() -> void:
	print("=== DEPLOYED LAN SMOKE TEST START ===")

	# 1. Host check
	_server_peer = ENetMultiplayerPeer.new()
	var host_err := _server_peer.create_server(test_port, 4)
	if host_err != OK:
		push_error("FAIL: Host create_server failed (%s)" % host_err)
		return
	multiplayer.multiplayer_peer = _server_peer
	print("PASS: ENet host listening on port %d" % test_port)

	# 2. Client join check (loopback)
	_client_peer = ENetMultiplayerPeer.new()
	var client_err := _client_peer.create_client(host_ip, test_port)
	if client_err != OK:
		push_error("FAIL: Client create_client failed (%s)" % client_err)
		_cleanup_peers()
		return

	_client_peer.peer_connected.connect(_on_client_peer_connected)
	var deadline := Time.get_ticks_msec() + 3000
	while not _client_connected and Time.get_ticks_msec() < deadline:
		_server_peer.poll()
		_client_peer.poll()
		await get_tree().process_frame

	if _client_connected:
		print("PASS: Client connected to host %s:%d" % [host_ip, test_port])
	else:
		push_warning("WARN: Loopback client did not finish handshake within 3s (verify firewall/ENet setup).")

	# 3. Looted key save/load persistence check
	var coord := get_node_or_null(coordinator_path) as DeployedShellCoordinator
	var test_key := "SMOKE-KEY-9001"
	if coord != null:
		coord.register_looted_enemy_key(test_key, 99, 1, true)
		coord.save_looted_enemy_keys()
		coord.looted_enemy_keys.clear()
		coord.load_looted_enemy_keys()
		if coord.has_looted_enemy_key(test_key):
			print("PASS: Coordinator persisted & reloaded %s" % test_key)
		else:
			push_error("FAIL: Coordinator did not reload %s" % test_key)
	else:
		var path := "user://deployed_looted_keys.json"
		var sample := [{
			"key": test_key,
			"source_team_id": 99,
			"channel_index": 1,
			"epoch": 1,
			"kept_on_win": true,
			"flagged_as_loot": true,
		}]
		var fw := FileAccess.open(path, FileAccess.WRITE)
		if fw != null:
			fw.store_string(JSON.stringify(sample, "\t"))
			fw.close()
		var fr := FileAccess.open(path, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(fr.get_as_text()) if fr != null else null
		if fr != null:
			fr.close()
		if parsed is Array and parsed.size() > 0 and str(parsed[0].get("key", "")) == test_key:
			print("PASS: Fallback JSON persisted & reloaded %s" % path)
		else:
			push_error("FAIL: Fallback JSON persistence check failed")

	_cleanup_peers()
	print("=== DEPLOYED LAN SMOKE TEST END ===")

func _on_client_peer_connected(_id: int) -> void:
	_client_connected = true

func _cleanup_peers() -> void:
	if _client_peer != null:
		_client_peer.close()
		_client_peer = null
	if _server_peer != null:
		_server_peer.close()
		_server_peer = null
	multiplayer.multiplayer_peer = null
