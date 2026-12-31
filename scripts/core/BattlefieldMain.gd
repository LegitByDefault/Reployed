class_name BattlefieldMain
extends Node3D

signal match_cash_changed(new_total: int)
signal player_extracted(peer_id: int, cash_banked: int)
signal player_kia(peer_id: int)

@export var match_seed := 1337
@export var local_peer_id := 1
@export var local_team := 1
@export var enable_dev_predator_camo := false

@export var supply_system: DeployedSupplyAndSuitcaseSystem
@export var ballistics_system: DeployedBallisticsAndDestructibles
@export var comms_system: DeployedCommsAndFeedlineSystem
@export var movement_system: DeployedCrawlingAndFootprintsSystem
@export var optics_system: DeployedOpticsAndLaserSystem
@export var audio_dispatcher: DeployedAudioDispatcher
@export var loadout_ui: DeployedLoadoutUiController
@export var bots_root: Node3D
@export var players_root: Node3D

@export var hideout_spots: Array[Dictionary] = []

var _bot_brains: Array[DeployedSensoryBotBrain] = []
var _match_cash := 0
var _active_loadout: Dictionary = {}
var _active_backpack: Dictionary = {}


func _ready() -> void:
	_collect_bot_brains()
	_configure_audio_routing()
	_connect_system_signals()
	_initialize_match_state()


func _collect_bot_brains() -> void:
	_bot_brains.clear()
	if not is_instance_valid(bots_root):
		return
	for child in bots_root.get_children():
		if child is DeployedSensoryBotBrain:
			_bot_brains.append(child as DeployedSensoryBotBrain)
		else:
			var brain := child.get_node_or_null("SensoryBotBrain") as DeployedSensoryBotBrain
			if brain != null:
				_bot_brains.append(brain)


func _configure_audio_routing() -> void:
	if not is_instance_valid(audio_dispatcher):
		return
	# Route sound cues to a hub callback on BattlefieldMain so ALL bots hear, not just one.
	audio_dispatcher.bot_brain_sink = self


func ingest_sound_cue(source_tag: String, estimated_pos: Vector3, loudness: float, cue_team: int = -1) -> void:
	for brain in _bot_brains:
		if is_instance_valid(brain):
			brain.ingest_sound_cue(source_tag, estimated_pos, loudness, cue_team)


func _connect_system_signals() -> void:
	if is_instance_valid(supply_system):
		supply_system.flare_fired.connect(_on_flare_fired)
		supply_system.cargo_drop_landed.connect(_on_cargo_drop_landed)
		supply_system.suitcase_claimed.connect(_on_suitcase_claimed)

	if is_instance_valid(ballistics_system):
		ballistics_system.ricochet_occurred.connect(_on_ricochet_occurred)
		ballistics_system.bathtub_shattered.connect(_on_bathtub_shattered)

	if is_instance_valid(comms_system):
		comms_system.radio_message_received.connect(_on_radio_message_received)
		comms_system.eavesdrop_intercept.connect(_on_eavesdrop_intercept)

	if is_instance_valid(movement_system):
		movement_system.footprint_spawned.connect(_on_footprint_spawned)

	if is_instance_valid(loadout_ui):
		loadout_ui.loadout_changed.connect(_on_loadout_changed)
		loadout_ui.stash_changed.connect(_on_stash_changed)
		loadout_ui.camo_changed.connect(_on_camo_changed)

	for brain in _bot_brains:
		brain.bot_radio_report.connect(_on_bot_radio_report)
		brain.bot_fire_requested.connect(_on_bot_fire_requested)


func _initialize_match_state() -> void:
	if is_instance_valid(comms_system):
		comms_system.configure_peer(local_peer_id, local_team, "", "NET_1")

	if is_instance_valid(loadout_ui):
		loadout_ui.set_dev_predator_unlocked(enable_dev_predator_camo)
		_active_loadout = loadout_ui.get_loadout_state()
		_active_backpack = loadout_ui.get_backpack_stacks()
		_apply_loadout_to_optics_and_gear(_active_loadout)

	if is_instance_valid(supply_system):
		supply_system.initialize_match_suitcase(match_seed, hideout_spots)


func _physics_process(_delta: float) -> void:
	_feed_bot_vision_candidates()


func fire_player_weapon(
	weapon_class: String,
	origin: Vector3,
	direction: Vector3,
	damage: float,
	penetration: float,
	muzzle_vel: float,
	zero_dist_m: float = 100.0
) -> Dictionary:
	if is_instance_valid(audio_dispatcher):
		audio_dispatcher.play_gunfire(weapon_class, origin, 1.0, local_team)

	if not is_instance_valid(ballistics_system):
		return {"hit": false}

	var result := ballistics_system.trace_bullet(origin, direction, 450.0, damage, penetration)
	if result.get("hit", false):
		var hit_pos: Vector3 = result.get("position", origin)
		var surface := str(result.get("surface", "concrete"))
		var hit_stud := bool(result.get("hit_stud", false))
		var bounced := int(result.get("bounces", 0)) > 0
		if is_instance_valid(audio_dispatcher):
			audio_dispatcher.play_impact(surface, hit_pos, hit_stud, bounced)

		if is_instance_valid(optics_system):
			var dist := origin.distance_to(hit_pos)
			var _hold := optics_system.compute_bdc_holdover_mils(dist, muzzle_vel, zero_dist_m)
	return result


func detonate_grenade_at(grenade_pos: Vector3, bathtub_ids: Array[String]) -> void:
	if not is_instance_valid(ballistics_system):
		return
	for tub_id in bathtub_ids:
		ballistics_system.apply_grenade_to_bathtub(tub_id, grenade_pos, "frag_grenade")


func handle_player_kia(peer_id: int) -> void:
	if peer_id == local_peer_id:
		_active_loadout.clear()
		_active_backpack.clear()
		if is_instance_valid(optics_system):
			optics_system.set_has_nvg_or_ir_gear(false)
			optics_system.set_raised(false)
	emit_signal("player_kia", peer_id)


func handle_player_extraction(peer_id: int) -> void:
	if peer_id == local_peer_id:
		var banked := _match_cash
		emit_signal("player_extracted", peer_id, banked)


func _feed_bot_vision_candidates() -> void:
	if _bot_brains.is_empty() or not is_instance_valid(players_root):
		return
	var candidates: Array[Dictionary] = []
	for p in players_root.get_children():
		if not (p is Node3D):
			continue
		var node := p as Node3D
		var p_team := int(node.get_meta("team", local_team))
		var p_id := int(node.get_meta("peer_id", node.get_instance_id()))
		var camo := str(node.get_meta("camo_id", "camo_woodland"))
		var stance := float(node.get_meta("stance_factor", 1.0))
		var vel := node.get_meta("velocity", Vector3.ZERO) as Vector3
		candidates.append({
			"key": "peer_%d" % p_id,
			"team": p_team,
			"pos": node.global_position + Vector3(0.0, 1.2, 0.0),
			"vel": vel,
			"camo_id": camo,
			"stance_factor": stance
		})

	var weather_vis := 1.0
	if is_instance_valid(movement_system):
		weather_vis = clampf(1.0 - movement_system.weather_intensity * 0.35, 0.45, 1.0)

	for brain in _bot_brains:
		if is_instance_valid(brain):
			brain.evaluate_visual_candidates(candidates, weather_vis)


func _apply_loadout_to_optics_and_gear(loadout: Dictionary) -> void:
	if not is_instance_valid(optics_system):
		return
	var nvg_slot: Dictionary = loadout.get("nvg", {})
	var has_nvg := not str(nvg_slot.get("item_id", "")).is_empty()
	optics_system.set_has_nvg_or_ir_gear(has_nvg)

	var main_arm: Dictionary = loadout.get("main_arm", {})
	var optic_id := str(main_arm.get("optic_id", "optic_iron"))
	if not optic_id.is_empty():
		optics_system.equip_optic(optic_id)


func _on_flare_fired(_shooter_peer_id: int, origin: Vector3, _drop_pos: Vector3, _drop_id: String) -> void:
	if is_instance_valid(audio_dispatcher):
		audio_dispatcher.play_gunfire("flare", origin, 0.85, local_team)


func _on_cargo_drop_landed(_drop_id: String, pos: Vector3) -> void:
	if is_instance_valid(audio_dispatcher):
		audio_dispatcher.play_impact("concrete", pos, false, false)


func _on_suitcase_claimed(_suitcase_id: String, claimer_peer_id: int, cash_amount: int) -> void:
	if claimer_peer_id == local_peer_id:
		_match_cash += cash_amount
		emit_signal("match_cash_changed", _match_cash)


func _on_ricochet_occurred(hit_pos: Vector3, _bounce_dir: Vector3, surface: String, hit_stud: bool, _speed_ratio: float) -> void:
	if is_instance_valid(audio_dispatcher):
		audio_dispatcher.play_impact(surface, hit_pos, hit_stud, true)


func _on_bathtub_shattered(_tub_id: String, _cause: String, pos: Vector3) -> void:
	if is_instance_valid(audio_dispatcher):
		audio_dispatcher.play_bathtub_shatter(pos)


func _on_footprint_spawned(_fp_id: int, peer_id: int, terrain: String, is_drag: bool, pos: Vector3, _yaw: float) -> void:
	if not is_instance_valid(audio_dispatcher):
		return
	var mode := DeployedCrawlingAndFootprintsSystem.CrawlMode.NONE
	if is_instance_valid(movement_system):
		mode = movement_system.get_crawl_mode(peer_id)

	if mode == DeployedCrawlingAndFootprintsSystem.CrawlMode.CRAWL_SNIPER_DRAG:
		audio_dispatcher.play_crawl(true, pos, local_team)
	elif mode == DeployedCrawlingAndFootprintsSystem.CrawlMode.CRAWL_NORMAL:
		audio_dispatcher.play_crawl(false, pos, local_team)
	else:
		audio_dispatcher.play_footstep(terrain, pos, false, local_team)


func _on_bot_radio_report(_bot_id: String, team: int, channel: String, report: Dictionary) -> void:
	if not is_instance_valid(comms_system):
		return
	# Deliver reports only to same-team bot brains (and any tapped/captured feedline listeners).
	for brain in _bot_brains:
		if is_instance_valid(brain) and brain.team == team and brain.radio_channel == channel:
			brain.ingest_radio_report(team, report)


func _on_bot_fire_requested(bot_id: String, aim_point: Vector3, confidence: float) -> void:
	if is_instance_valid(audio_dispatcher):
		audio_dispatcher.play_gunfire("rifle", aim_point, clampf(confidence, 0.35, 1.0), -1)
	# Hook your bot weapon/tracer spawner here using bot_id and aim_point.


func _on_radio_message_received(sender_peer_id: int, channel: String, feedline_only: bool, payload: Dictionary) -> void:
	if payload.has("pos"):
		for brain in _bot_brains:
			if is_instance_valid(brain) and brain.radio_channel == channel and not feedline_only:
				brain.ingest_radio_report(local_team, payload)
	var _unused_sender := sender_peer_id


func _on_eavesdrop_intercept(_tapper_peer_id: int, _segment_id: String, _channel: String, _payload: Dictionary) -> void:
	# Hook HUD tap-alert indicator here when an enemy feedline tap intercepts traffic.
	pass


func _on_loadout_changed(loadout_state: Dictionary) -> void:
	_active_loadout = loadout_state.duplicate(true)
	_apply_loadout_to_optics_and_gear(_active_loadout)


func _on_stash_changed(_cache_stacks: Dictionary, backpack_stacks: Dictionary) -> void:
	_active_backpack = backpack_stacks.duplicate(true)


func _on_camo_changed(camo_id: String, _is_dev_camo: bool) -> void:
	if is_instance_valid(players_root):
		for p in players_root.get_children():
			if int(p.get_meta("peer_id", -1)) == local_peer_id:
				p.set_meta("camo_id", camo_id)
