class_name DeployedMatchDirector
extends Node

const MAX_PLAYERS := 10
const RESPAWN_DELAY_SEC := 30.0

signal parachute_drop_started(peer_id: int, drop_pos: Vector3)
signal respawn_timer_tick(peer_id: int, seconds_remaining: float)
signal match_outcome_applied(peer_id: int, extracted: bool)

@export var bot_fill_target: int = 6

var _respawn_timers: Dictionary = {} # peer_id -> remaining_sec
var active_bots: Array[Dictionary] = []

func _process(delta: float) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	for peer_id in _respawn_timers.keys():
		var rem := float(_respawn_timers[peer_id]) - delta
		if rem <= 0.0:
			_respawn_timers.erase(peer_id)
			trigger_parachute_drop(int(peer_id), _pick_drop_zone(int(peer_id)))
		else:
			_respawn_timers[peer_id] = rem
			respawn_timer_tick.emit(int(peer_id), rem)

func start_match(host_peer_id: int, human_count: int, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	active_bots.clear()

	var needed_bots := maxi(0, min(bot_fill_target, MAX_PLAYERS - maxi(1, human_count)))
	for i in range(needed_bots):
		active_bots.append({
			"bot_id": 9000 + i,
			"team": i % 2,
			"skill": rng.randf_range(0.35, 0.9),
			"state": "parachuting",
		})

	trigger_parachute_drop(host_peer_id, Vector3(0, 260, 0))

func trigger_parachute_drop(peer_id: int, drop_pos: Vector3) -> void:
	parachute_drop_started.emit(peer_id, drop_pos)

func report_player_kia(peer_id: int, stash_node: Node) -> void:
	if stash_node != null and stash_node.has_method("clear_active_loadout"):
		stash_node.call("clear_active_loadout")
	_respawn_timers[peer_id] = RESPAWN_DELAY_SEC
	match_outcome_applied.emit(peer_id, false)

func report_player_extracted(peer_id: int, stash_node: Node) -> void:
	if stash_node != null and stash_node.has_method("commit_extracted_loot"):
		stash_node.call("commit_extracted_loot")
	match_outcome_applied.emit(peer_id, true)

func _pick_drop_zone(peer_id: int) -> Vector3:
	var angle := float(peer_id % 10) * 0.6283
	return Vector3(cos(angle) * 85.0, 260.0, sin(angle) * 85.0)
