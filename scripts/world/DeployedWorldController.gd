class_name DeployedWorldController
extends Node3D

@onready var drop_and_zone: DeployedDropAndZone = $DropAndZone
@onready var carry_system: CarrySystem = $CarrySystem
@onready var limb_damage: LimbDamageComponent = $LimbDamageComponent
@onready var hud_label: Label = $HUD/StatusLabel

var match_active: bool = true
var extracted_loot: Array[Dictionary] = []

func _ready() -> void:
	carry_system.carry_state_changed.connect(_on_carry_changed)
	limb_damage.movement_penalty_changed.connect(_on_limb_penalty)
	limb_damage.player_died.connect(_on_local_player_died)
	drop_and_zone.player_respawn_ready.connect(_on_respawn_ready)

	if multiplayer.is_server():
		var ids: Array[int] = [1]
		for peer_id in NetworkManager.players.keys():
			if peer_id != 1 and peer_id not in ids:
				ids.append(peer_id)
		drop_and_zone.start_drop_plane(ids)

func _process(_delta: float) -> void:
	var zone_state := "ON (%.0fm)" % drop_and_zone.zone_radius if GameConfig.match_settings["zone_enabled"] else "OFF"
	hud_label.text = "HP: %.0f | Zone: %s | Hands Free: %s" % [
		limb_damage.health,
		zone_state,
		str(carry_system.can_fire_two_handed())
	]

func _on_carry_changed(speed_mult: float, left_busy: bool, right_busy: bool) -> void:
	# Apply to your CharacterBody3D movement speed here
	hud_label.set_meta("carry_speed_mult", speed_mult)
	hud_label.set_meta("hands_busy", left_busy or right_busy)

func _on_limb_penalty(speed_mult: float, _can_sprint: bool) -> void:
	hud_label.set_meta("limb_speed_mult", speed_mult)

func _on_local_player_died() -> void:
	var stash := get_node_or_null("/root/StashManager")
	if stash:
		stash.on_match_lost()
	var my_id := multiplayer.multiplayer_peer.get_unique_id() if multiplayer.multiplayer_peer else 1
	drop_and_zone.queue_respawn(my_id)
	hud_label.text = "DOWN — Respawning from next plane in %ds..." % int(GameConfig.match_settings["respawn_delay_sec"])

func _on_respawn_ready(peer_id: int) -> void:
	var my_id := multiplayer.multiplayer_peer.get_unique_id() if multiplayer.multiplayer_peer else 1
	if peer_id == my_id:
		limb_damage.health = 100.0
		drop_and_zone.start_drop_plane([my_id])

func finish_win_and_extract(bonus_cash: int = 1000) -> void:
	if not match_active:
		return
	match_active = false
	var stash := get_node_or_null("/root/StashManager")
	if stash:
		stash.on_match_won(extracted_loot, bonus_cash)
