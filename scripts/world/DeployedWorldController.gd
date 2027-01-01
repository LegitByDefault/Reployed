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
var _raid_over := false
var _is_down := false

func _ready() -> void:
	if GameConfig.match_settings.get("mode", "") == "Hostage Rescue":
		var bot := get_node_or_null("BotPatrol")
		if bot:
			bot.queue_free()
		add_child(load("res://scripts/modes/HostageRescueMode.gd").new())
	else:
		_spawn_bots()
	if player:
		player.add_to_group("players")
		player.add_to_group("player")
		player.set_meta("peer_id", multiplayer.get_unique_id())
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
		extraction_pad.extraction_tick.connect(_on_extract_tick)
		extraction_pad.extraction_cancelled.connect(_on_extract_cancelled)
		extraction_pad.extraction_completed.connect(_on_extract_completed)

	if multiplayer.is_server() and drop_and_zone:
		var ids: Array[int] = [1]
		for peer_id in NetworkManager.players.keys():
			if peer_id != 1 and peer_id not in ids:
				ids.append(peer_id)
		drop_and_zone.start_drop_plane(ids)

func _process(delta: float) -> void:
	if _raid_over:
		return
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

func _spawn_bots() -> void:
	var count := int(GameConfig.match_settings.get("bot_count", 4))
	if not bool(GameConfig.match_settings.get("bots_enabled", true)):
		count = 0
	var first := get_node_or_null("BotPatrol")
	if first and count == 0:
		first.queue_free()
	var scene: PackedScene = load("res://scenes/DeployedBot.tscn")
	for i in range(count - 1):
		var bot: Node3D = scene.instantiate()
		var angle := TAU * float(i) / float(maxi(count - 1, 1))
		bot.position = Vector3(cos(angle) * 60.0, 1.5, sin(angle) * 60.0)
		add_child(bot)

func _on_extract_tick(_zone_id: String, remaining: float) -> void:
	_extract_ratio = clampf(1.0 - remaining / extraction_pad.extract_duration_sec, 0.0, 1.0)

func _on_extract_cancelled(_zone_id: String, _reason: String) -> void:
	_extract_ratio = 0.0

func _on_extract_completed(_zone_id: String, _peer_id: int) -> void:
	finish_raid("EXTRACTED. Loot secured, +$850.", 850)

func finish_raid(text: String, reward: int) -> void:
	if _raid_over or not player:
		return
	_raid_over = true
	if reward > 0:
		player.on_extracted(reward)
	hud_label.text = text
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(3.0).timeout
	get_tree().change_scene_to_file("res://scenes/Splash.tscn")

func _on_local_player_died() -> void:
	if _is_down or _raid_over:
		return
	_is_down = true
	player.carry_system.backpack_items.clear()
	player.remove_from_group("players")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var stash := get_node_or_null("/root/StashManager")
	if stash:
		stash.on_match_lost()
	var my_id := multiplayer.multiplayer_peer.get_unique_id() if multiplayer.multiplayer_peer else 1
	drop_and_zone.queue_respawn(my_id)
	hud_label.text = "DOWN — Respawning from next plane in %ds..." % int(GameConfig.match_settings["respawn_delay_sec"])

func _on_respawn_ready(peer_id: int) -> void:
	var my_id := multiplayer.multiplayer_peer.get_unique_id() if multiplayer.multiplayer_peer else 1
	if peer_id == my_id and player:
		_is_down = false
		player.limb_damage.health = 100.0
		for zone in player.limb_damage.hit_counts:
			player.limb_damage.hit_counts[zone] = 0
		player.limb_damage.severed_limbs.clear()
		player.limb_damage.movement_penalty_changed.emit(1.0, true)
		player.add_to_group("players")
		player.process_mode = Node.PROCESS_MODE_INHERIT
		player.global_position = Vector3(0, 2.0, 0)
		drop_and_zone.start_drop_plane([my_id])
