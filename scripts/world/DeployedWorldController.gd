class_name DeployedWorldController
extends Node3D

@onready var drop_and_zone: DeployedDropAndZone = $DropAndZone
@onready var player: DeployedPlayer = $Player
@onready var touch_controls: DeployedTouchControls = $TouchControls
@onready var extraction_pad: DeployedExtractionZone = $ExtractionPad
@onready var hud_label: Label = $HUD/StatusLabel

var _extract_ratio: float = 0.0

func _ready() -> void:
	if player:
		player.limb_damage.player_died.connect(_on_local_player_died)
	if drop_and_zone:
		drop_and_zone.player_respawn_ready.connect(_on_respawn_ready)
	if touch_controls and player:
		touch_controls.look_delta.connect(player.apply_touch_look)
		touch_controls.interact_pressed.connect(player.try_interact)
		touch_controls.toggle_camera_pressed.connect(player.toggle_camera_mode)
		touch_controls.fire_pressed.connect(player.try_fire)
	if extraction_pad:
		extraction_pad.extraction_progress.connect(_on_extract_progress)

	if multiplayer.is_server() and drop_and_zone:
		var ids: Array[int] = [1]
		for peer_id in NetworkManager.players.keys():
			if peer_id != 1 and peer_id not in ids:
				ids.append(peer_id)
		drop_and_zone.start_drop_plane(ids)

func _process(_delta: float) -> void:
	if not hud_label or not player or not drop_and_zone:
		return
	var zone_state := "ON (%.0fm)" % drop_and_zone.zone_radius if GameConfig.match_settings["zone_enabled"] else "OFF"
	var ext_text := " | EXTRACT: %d%%" % int(_extract_ratio * 100.0) if _extract_ratio > 0.01 else ""
	hud_label.text = "HP: %.0f | Zone: %s | Hands Free: %s | Bag: %.1fkg%s" % [
		player.limb_damage.health,
		zone_state,
		str(player.carry_system.can_fire_two_handed()),
		player.carry_system.current_backpack_weight(),
		ext_text
	]

func _on_extract_progress(ratio: float) -> void:
	_extract_ratio = ratio

func _on_local_player_died() -> void:
	var stash := get_node_or_null("/root/StashManager")
	if stash:
		stash.on_match_lost()
	var my_id := multiplayer.multiplayer_peer.get_unique_id() if multiplayer.multiplayer_peer else 1
	drop_and_zone.queue_respawn(my_id)
	hud_label.text = "DOWN — Respawning from next plane in %ds..." % int(GameConfig.match_settings["respawn_delay_sec"])

func _on_respawn_ready(peer_id: int) -> void:
	var my_id := multiplayer.multiplayer_peer.get_unique_id() if multiplayer.multiplayer_peer else 1
	if peer_id == my_id and player:
		player.limb_damage.health = 100.0
		player.global_position = Vector3(0, 2.0, 0)
		drop_and_zone.start_drop_plane([my_id])
