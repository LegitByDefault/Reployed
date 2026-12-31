class_name DeployedWorldController
extends Node3D

@export var match_time_remaining: float = 1200.0

@onready var drop_and_zone: DeployedDropAndZone = $DropAndZone
@onready var player: DeployedPlayer = $Player
@onready var touch_controls: DeployedTouchControls = $TouchControls
@onready var extraction_pad: DeployedExtractionZone = $ExtractionPad
@onready var hud_label: Label = $HUD/StatusLabel

var _extract_ratio: float = 0.0
var _zone_tick: float = 0.0

func _ready() -> void:
	var integration := DeployedWorldIntegration.new()
	add_child(integration)
	integration.bind_world(self)
	if player:
		player.limb_damage.player_died.connect(_on_local_player_died)
	if drop_and_zone:
		drop_and_zone.player_respawn_ready.connect(_on_respawn_ready)
	if touch_controls and player:
		touch_controls.move_vector_changed.connect(player.set_touch_move)
		touch_controls.look_delta.connect(player.apply_touch_look)
		touch_controls.interact_pressed.connect(player.try_interact)
		touch_controls.toggle_camera_pressed.connect(player.toggle_camera_mode)
		touch_controls.fire_pressed.connect(player.try_fire)
		touch_controls.reload_pressed.connect(func() -> void:
			if player.weapon_controller: player.weapon_controller.start_reload()
		)
		touch_controls.jump_pressed.connect(func() -> void:
			if player.is_on_floor(): player.velocity.y = player.jump_velocity
		)
		touch_controls.drop_duffle_pressed.connect(func() -> void:
			if player.carry_system:
				if not player.carry_system.left_hand_duffle.is_empty(): player.carry_system.drop_duffle("left_hand")
				elif not player.carry_system.right_hand_duffle.is_empty(): player.carry_system.drop_duffle("right_hand")
				elif not player.carry_system.shoulder_duffle.is_empty(): player.carry_system.drop_duffle("shoulder")
		)
	if extraction_pad:
		extraction_pad.extraction_progress.connect(_on_extract_progress)

	if multiplayer.is_server() and drop_and_zone:
		var ids: Array[int] = [1]
		for peer_id in NetworkManager.players.keys():
			if peer_id != 1 and peer_id not in ids:
				ids.append(peer_id)
		drop_and_zone.start_drop_plane(ids)

func _process(delta: float) -> void:
	match_time_remaining = maxf(0.0, match_time_remaining - delta)
	_apply_zone_damage(delta)

	if not hud_label or not player or not drop_and_zone:
		return
	var zone_state := "ON (%.0fm)" % drop_and_zone.zone_radius if GameConfig.match_settings["zone_enabled"] else "OFF"
	var ext_text := " | EXTRACT: %d%%" % int(_extract_ratio * 100.0) if _extract_ratio > 0.01 else ""
	var ammo_txt := "%d/%d" % [player.weapon_controller.ammo_in_mag, player.weapon_controller.reserve_ammo] if player.weapon_controller else "0/0"
	hud_label.text = "HP: %.0f | Ammo: %s | Zone: %s | Bag: %.1fkg | T-%.0fs%s" % [
		player.limb_damage.health,
		ammo_txt,
		zone_state,
		player.carry_system.current_backpack_weight(),
		match_time_remaining,
		ext_text
	]

func _apply_zone_damage(delta: float) -> void:
	if not bool(GameConfig.match_settings.get("zone_enabled", true)) or not player or not drop_and_zone:
		return
	var flat_pos := Vector2(player.global_position.x, player.global_position.z)
	var center_pos := Vector2(drop_and_zone.zone_center.x, drop_and_zone.zone_center.z)
	if flat_pos.distance_to(center_pos) <= drop_and_zone.zone_radius:
		return
	_zone_tick += delta
	if _zone_tick >= 1.0:
		_zone_tick -= 1.0
		var dps := float(GameConfig.match_settings.get("zone_damage_per_sec", 4.0))
		player.limb_damage.apply_hit("torso", dps, false)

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
