class_name DeployedSensoryBotBrain
extends Node

signal bot_decision_changed(bot_id: String, action: String, target_belief_pos: Vector3)
signal bot_radio_report(bot_id: String, team: int, channel: String, report: Dictionary)
signal bot_fire_requested(bot_id: String, aim_point: Vector3, confidence: float)

enum ThoughtAction {
	PATROL,
	INVESTIGATE_SOUND,
	SEARCH_LAST_KNOWN,
	SEEK_COVER,
	RELAY_REPORT,
	ENGAGE
}

@export var bot_id := "bot_1"
@export var team := 2
@export var radio_channel := "NET_2"
@export var body_node: Node3D
@export var eye_origin: Node3D

@export_group("Vision & Camo")
@export var sight_range := 140.0
@export var fov_deg := 95.0
@export var sight_check_interval := 0.2
@export var camo_visibility_map: Dictionary = {
	"camo_woodland": 0.72,
	"camo_arctic": 0.72,
	"camo_white": 0.75,
	"camo_black": 0.70,
	"camo_midnight": 0.68,
	"camo_predator_dev": 0.04
}

@export_group("Memory & Decay")
@export var belief_decay_per_sec := 0.08
@export var sound_hearing_radius := 180.0
@export var report_cooldown_sec := 6.0

# Local belief blackboard — NEVER stores live ground-truth enemy references.
# target_key -> Dictionary {
#   "pos": Vector3, "velocity_est": Vector3, "confidence": float,
#   "source": String, "age": float, "confirmed_visual": bool
# }
var _beliefs: Dictionary = {}

# Patrol waypoints (local map hints, not player locations).
var _patrol_points: Array[Vector3] = []
var _patrol_index := 0

var _current_action: ThoughtAction = ThoughtAction.PATROL
var _active_goal_pos := Vector3.ZERO
var _sight_timer := 0.0
var _report_cooldown := 0.0
var _hp_ratio := 1.0
var _ammo_ratio := 1.0


func _ready() -> void:
	set_process(true)


func set_patrol_route(points: Array[Vector3]) -> void:
	_patrol_points = points.duplicate()
	_patrol_index = 0
	if not _patrol_points.is_empty() and _current_action == ThoughtAction.PATROL:
		_active_goal_pos = _patrol_points[0]


func set_vitals(hp_ratio: float, ammo_ratio: float) -> void:
	_hp_ratio = clampf(hp_ratio, 0.0, 1.0)
	_ammo_ratio = clampf(ammo_ratio, 0.0, 1.0)


func ingest_sound_cue(
	source_tag: String,
	estimated_pos: Vector3,
	loudness: float,
	cue_team: int = -1
) -> void:
	if cue_team == team:
		return
	var origin := _get_eye_pos()
	var dist := origin.distance_to(estimated_pos)
	if dist > sound_hearing_radius * clampf(loudness, 0.1, 2.5):
		return

	# Sound gives a noisy bearing/estimate, not an exact locked coordinate.
	var jitter_radius := clampf(dist * 0.14, 2.0, 26.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() ^ hash(source_tag))
	var noisy_pos := estimated_pos + Vector3(
		rng.randf_range(-jitter_radius, jitter_radius),
		0.0,
		rng.randf_range(-jitter_radius, jitter_radius)
	)
	var conf := clampf((loudness * 0.55) * (1.0 - dist / maxf(1.0, sound_hearing_radius * 1.4)), 0.15, 0.72)
	_record_belief("sound_%s" % source_tag, noisy_pos, Vector3.ZERO, conf, "sound:" + source_tag, false)


func ingest_radio_report(sender_team: int, report: Dictionary) -> void:
	if sender_team != team:
		return
	if not report.has("pos"):
		return
	var pos: Vector3 = report["pos"]
	var conf := clampf(float(report.get("confidence", 0.45)) * 0.75, 0.1, 0.65)
	var key := str(report.get("contact_key", "radio_contact"))
	_record_belief(key, pos, report.get("vel", Vector3.ZERO), conf, "radio", false)


func evaluate_visual_candidates(candidates: Array[Dictionary], weather_visibility: float = 1.0) -> void:
	# Each candidate Dictionary should only pass public sensory observables:
	# { "key": String, "team": int, "pos": Vector3, "vel": Vector3, "camo_id": String, "stance_factor": float }
	var eye_pos := _get_eye_pos()
	var forward := _get_forward_dir()
	var half_fov_rad := deg_to_rad(fov_deg * 0.5)
	var world := get_world_3d()
	var space := world.direct_space_state if world != null else null

	for c in candidates:
		if int(c.get("team", team)) == team:
			continue
		var pos: Vector3 = c.get("pos", Vector3.ZERO)
		var to_target := pos - eye_pos
		var dist := to_target.length()
		if dist <= 0.01 or dist > sight_range:
			continue

		var dir := to_target / dist
		if forward.angle_to(dir) > half_fov_rad:
			continue

		var camo_id := str(c.get("camo_id", ""))
		var camo_mult := float(camo_visibility_map.get(camo_id, 1.0))
		var stance_mult := clampf(float(c.get("stance_factor", 1.0)), 0.25, 1.35)
		var effective_range := sight_range * camo_mult * stance_mult * clampf(weather_visibility, 0.2, 1.2)
		if dist > effective_range:
			continue

		if space != null and not _has_line_of_sight(space, eye_pos, pos):
			continue

		var key := str(c.get("key", "contact_%d" % pos.hash()))
		var conf := clampf(1.15 - (dist / maxf(1.0, effective_range)), 0.35, 1.0)
		_record_belief(key, pos, c.get("vel", Vector3.ZERO), conf, "sight", true)


func _process(delta: float) -> void:
	_report_cooldown = maxf(0.0, _report_cooldown - delta)
	_decay_beliefs(delta)

	_sight_timer += delta
	if _sight_timer >= sight_check_interval:
		_sight_timer = 0.0
		_run_thought_tree()


func _decay_beliefs(delta: float) -> void:
	var keys_to_erase: Array = []
	for k in _beliefs.keys():
		var b: Dictionary = _beliefs[k]
		b["age"] = float(b.get("age", 0.0)) + delta
		b["confidence"] = float(b.get("confidence", 0.0)) - belief_decay_per_sec * delta
		if float(b["confidence"]) <= 0.02:
			keys_to_erase.append(k)
		else:
			_beliefs[k] = b
	for k in keys_to_erase:
		_beliefs.erase(k)


func _run_thought_tree() -> void:
	var best_belief := _get_strongest_belief()
	var has_belief := not best_belief.is_empty()
	var belief_pos: Vector3 = best_belief.get("pos", _active_goal_pos)
	var belief_conf := float(best_belief.get("confidence", 0.0))
	var is_visual := bool(best_belief.get("confirmed_visual", false))
	var source := str(best_belief.get("source", ""))

	var next_action := ThoughtAction.PATROL

	if _hp_ratio < 0.35 and has_belief:
		next_action = ThoughtAction.SEEK_COVER
		_active_goal_pos = _compute_cover_offset(belief_pos)
	elif is_visual and belief_conf >= 0.45 and _ammo_ratio > 0.05:
		next_action = ThoughtAction.ENGAGE
		_active_goal_pos = belief_pos
		emit_signal("bot_fire_requested", bot_id, belief_pos, belief_conf)
		_maybe_emit_radio_report(belief_pos, belief_conf, source)
	elif has_belief and source.begins_with("sound:") and belief_conf >= 0.25:
		next_action = ThoughtAction.INVESTIGATE_SOUND
		_active_goal_pos = belief_pos
	elif has_belief and belief_conf >= 0.12:
		next_action = ThoughtAction.SEARCH_LAST_KNOWN
		_active_goal_pos = belief_pos
	else:
		next_action = ThoughtAction.PATROL
		if not _patrol_points.is_empty():
			_active_goal_pos = _patrol_points[_patrol_index]
			if _get_body_pos().distance_to(_active_goal_pos) < 3.0:
				_patrol_index = (_patrol_index + 1) % _patrol_points.size()
				_active_goal_pos = _patrol_points[_patrol_index]

	if next_action != _current_action:
		_current_action = next_action
		emit_signal("bot_decision_changed", bot_id, _action_name(next_action), _active_goal_pos)


func _maybe_emit_radio_report(pos: Vector3, conf: float, source: String) -> void:
	if _report_cooldown > 0.0:
		return
	_report_cooldown = report_cooldown_sec
	emit_signal("bot_radio_report", bot_id, team, radio_channel, {
		"contact_key": "bot_%s_contact" % bot_id,
		"pos": pos,
		"confidence": conf * 0.8,
		"source": source
	})


func _record_belief(
	key: String,
	pos: Vector3,
	vel: Vector3,
	confidence: float,
	source: String,
	confirmed_visual: bool
) -> void:
	var prev: Dictionary = _beliefs.get(key, {})
	var prev_conf := float(prev.get("confidence", 0.0))
	_beliefs[key] = {
		"pos": pos,
		"velocity_est": vel,
		"confidence": maxf(prev_conf * 0.7, confidence),
		"source": source,
		"age": 0.0,
		"confirmed_visual": confirmed_visual
	}


func _get_strongest_belief() -> Dictionary:
	var best: Dictionary = {}
	var best_score := -1.0
	for k in _beliefs.keys():
		var b: Dictionary = _beliefs[k]
		var score := float(b.get("confidence", 0.0)) + (0.25 if bool(b.get("confirmed_visual", false)) else 0.0)
		if score > best_score:
			best_score = score
			best = b
	return best


func _compute_cover_offset(threat_pos: Vector3) -> Vector3:
	var origin := _get_body_pos()
	var away := origin - threat_pos
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = Vector3.BACK
	return origin + away.normalized() * 14.0


func _has_line_of_sight(space: PhysicsDirectSpaceState3D, from_pos: Vector3, to_pos: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return true
	var hit_pos: Vector3 = hit.get("position", to_pos)
	return from_pos.distance_to(hit_pos) >= from_pos.distance_to(to_pos) - 0.75


func _get_eye_pos() -> Vector3:
	if is_instance_valid(eye_origin):
		return eye_origin.global_position
	return _get_body_pos() + Vector3(0.0, 1.55, 0.0)


func _get_body_pos() -> Vector3:
	if is_instance_valid(body_node):
		return body_node.global_position
	return Vector3.ZERO


func _get_forward_dir() -> Vector3:
	if is_instance_valid(eye_origin):
		return -eye_origin.global_transform.basis.z.normalized()
	if is_instance_valid(body_node):
		return -body_node.global_transform.basis.z.normalized()
	return Vector3.FORWARD


func _action_name(action: ThoughtAction) -> String:
	match action:
		ThoughtAction.INVESTIGATE_SOUND:
			return "INVESTIGATE_SOUND"
		ThoughtAction.SEARCH_LAST_KNOWN:
			return "SEARCH_LAST_KNOWN"
		ThoughtAction.SEEK_COVER:
			return "SEEK_COVER"
		ThoughtAction.RELAY_REPORT:
			return "RELAY_REPORT"
		ThoughtAction.ENGAGE:
			return "ENGAGE"
		_:
			return "PATROL"
