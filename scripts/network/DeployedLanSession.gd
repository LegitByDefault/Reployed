extends Node

## Survives scene changes, so friends can join after the host is already in.

const PORT := 24567
const MAX_FRIENDS := 10

signal status(text: String)

var together := true

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer)

func host(go_together: bool) -> void:
	var peer := ENetMultiplayerPeer.new()
	multiplayer.multiplayer_peer = null
	if peer.create_server(PORT, MAX_FRIENDS) != OK:
		status.emit("Could not host.")
		return
	multiplayer.multiplayer_peer = peer
	together = go_together
	var found: Array[String] = []
	for address in IP.get_local_addresses():
		if address.begins_with("192.") or address.begins_with("10.") or address.begins_with("172."):
			found.append(address)
	status.emit("Your IP: %s" % ", ".join(found))
	if not together:
		_enter()

func join(address: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	multiplayer.multiplayer_peer = null
	if peer.create_client(address, PORT) != OK:
		status.emit("Check the IP address.")
		return
	multiplayer.multiplayer_peer = peer
	status.emit("Connecting...")

func _on_peer(id: int) -> void:
	if not multiplayer.is_server():
		return
	start_match.rpc_id(id, str(GameConfig.match_settings.get("mode", "Solo Raid")))
	var scene := get_tree().current_scene
	if together and not (scene and scene.name == "BattlefieldMain"):
		_enter()

## The host keeps their own mode and bot settings.
func _enter() -> void:
	get_tree().change_scene_to_file("res://scenes/BattlefieldMain.tscn")

## Friends play the host's mode. The host's bots are copied over.
@rpc("authority", "call_remote", "reliable")
func start_match(mode: String) -> void:
	GameConfig.match_settings["mode"] = mode
	GameConfig.match_settings["bots_enabled"] = false
	_enter()
