class_name DeployedLobbyController
extends Control

@onready var ip_input: LineEdit = $HostBar/IpInput
@onready var chat_log: RichTextLabel = $ChatBox/ChatLog
@onready var chat_input: LineEdit = $ChatBox/ChatInput
@onready var host_controls: Control = $HostControls
@onready var dev_controls: Control = $DevControls
@onready var zone_toggle: CheckButton = $HostControls/ZoneToggle
@onready var hitbox_toggle: CheckButton = $DevControls/HitboxToggle

var discovery := DeployedLanDiscovery.new()

func _ready() -> void:
	add_child(discovery)
	NetworkManager.lobby_chat_received.connect(_on_chat_received)
	discovery.host_found.connect(_on_host_found)
	discovery.start_listening()
	_sync_permission_panels()

func _sync_permission_panels() -> void:
	host_controls.visible = GameConfig.can_edit_host_settings()
	dev_controls.visible = GameConfig.can_edit_dev_settings()
	zone_toggle.button_pressed = bool(GameConfig.match_settings["zone_enabled"])
	hitbox_toggle.button_pressed = bool(GameConfig.dev_settings["debug_hitboxes"])

func _on_host_pressed() -> void:
	discovery.start_broadcasting("%s's Deployed Room" % NetworkManager.local_player_name)
	var err := NetworkManager.host_game()
	chat_log.append_text("[color=gold]Host status: %s[/color]\n" % error_string(err))
	_sync_permission_panels()

func _on_join_pressed() -> void:
	var target_ip := ip_input.text.strip_edges()
	if target_ip.is_empty():
		return
	discovery.stop()
	var err := NetworkManager.join_game(target_ip)
	chat_log.append_text("[color=cyan]Join status: %s[/color]\n" % error_string(err))

func _on_host_found(host_ip: String, room_name: String, player_count: int) -> void:
	if ip_input.text.is_empty():
		ip_input.text = host_ip
	chat_log.append_text("[color=gray]Found LAN room: %s (%s, %d/12)[/color]\n" % [room_name, host_ip, player_count])

func _on_send_chat_pressed() -> void:
	var msg := chat_input.text.strip_edges()
	if msg.is_empty():
		return
	NetworkManager.send_lobby_chat(msg)
	chat_input.clear()

func _on_chat_received(sender_name: String, message: String) -> void:
	chat_log.append_text("[b]%s:[/b] %s\n" % [sender_name, message])

func _on_zone_toggled(enabled: bool) -> void:
	if GameConfig.can_edit_host_settings():
		GameConfig.match_settings["zone_enabled"] = enabled

func _on_hitbox_toggled(enabled: bool) -> void:
	if GameConfig.can_edit_dev_settings():
		GameConfig.dev_settings["debug_hitboxes"] = enabled

func _on_deploy_pressed() -> void:
	if multiplayer.is_server():
		NetworkManager.set_match_phase(NetworkManager.MatchPhase.IN_MATCH)
		get_tree().change_scene_to_file("res://scenes/DeployedWorldMap.tscn")
