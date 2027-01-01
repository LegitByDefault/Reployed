extends "res://scripts/ui/DeployedSplash.gd"

const PORT := 24567

var _net_status: Label

func _show_menu() -> void:
	super()
	_button("SAFEHOUSE / STORE", func() -> void:
		add_child(load("res://scripts/economy/SafehouseScreen.gd").new()))
	_net_status = Label.new()
	_net_status.text = "TWO PLAYERS (same Wi-Fi)"
	_menu.add_child(_net_status)
	_button("HOST", _host)
	var ip := LineEdit.new()
	ip.placeholder_text = "Host's IP address"
	_add("Or join a host", ip)
	_button("JOIN", func() -> void: _join(ip.text.strip_edges()))
	if not multiplayer.peer_connected.is_connected(_on_peer):
		multiplayer.peer_connected.connect(_on_peer)

func _host() -> void:
	var peer := ENetMultiplayerPeer.new()
	multiplayer.multiplayer_peer = null
	if peer.create_server(PORT, 1) != OK:
		_net_status.text = "Could not host."
		return
	multiplayer.multiplayer_peer = peer
	var found: Array[String] = []
	for address in IP.get_local_addresses():
		if address.begins_with("192.") or address.begins_with("10.") or address.begins_with("172."):
			found.append(address)
	_net_status.text = "Waiting. Your IP: %s" % ", ".join(found)

func _join(address: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	multiplayer.multiplayer_peer = null
	if peer.create_client(address, PORT) != OK:
		_net_status.text = "Check the IP address."
		return
	multiplayer.multiplayer_peer = peer
	_net_status.text = "Connecting..."

func _on_peer(_id: int) -> void:
	if multiplayer.is_server():
		start_match.rpc()

@rpc("authority", "call_local", "reliable")
func start_match() -> void:
	GameConfig.match_settings["mode"] = "Solo Raid"
	GameConfig.match_settings["bots_enabled"] = false
	get_tree().change_scene_to_file("res://scenes/BattlefieldMain.tscn")
