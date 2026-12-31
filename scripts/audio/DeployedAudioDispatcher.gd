class_name DeployedAudioDispatcher
extends Node

signal sound_emitted(category: String, position: Vector3, loudness: float, meta: Dictionary)

@export var max_3d_players := 24
@export var default_bus := "SFX"
@export var gun_max_distance := 320.0
@export var foley_max_distance := 65.0
@export var bot_brain_sink: Node

# Category -> Array[AudioStream]
# Expected keys:
#   "gun_rifle", "gun_pistol", "gun_flare",
#   "step_dirt", "step_snow", "step_mud", "step_sand", "step_concrete", "step_wood", "step_steel",
#   "crawl_normal", "crawl_drag",
#   "door_open", "door_close", "door_locked", "glass_break",
#   "impact_wood", "impact_stud", "impact_rock", "impact_concrete", "impact_steel", "impact_glass",
#   "tub_clank", "tub_shatter", "ricochet"
@export var stream_pools: Dictionary = {}

var _players: Array[AudioStreamPlayer3D] = []
var _next_player_idx := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_init_player_pool()


func _init_player_pool() -> void:
	for i in range(max_3d_players):
		var p := AudioStreamPlayer3D.new()
		p.bus = default_bus
		p.max_distance = gun_max_distance
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_players.append(p)


func register_stream_pool(category: String, streams: Array[AudioStream]) -> void:
	stream_pools[category] = streams.duplicate()


func play_gunfire(weapon_class: String, position: Vector3, loudness: float = 1.0, shooter_team: int = -1) -> void:
	var pool_key := "gun_%s" % weapon_class.to_lower()
	if not stream_pools.has(pool_key):
		pool_key = "gun_rifle"
	_play_from_pool(pool_key, position, loudness, 0.94, 1.06, gun_max_distance, {"weapon": weapon_class, "team": shooter_team})


func play_footstep(terrain: String, position: Vector3, sprint: bool = false, shooter_team: int = -1) -> void:
	var t := terrain.to_lower()
	var pool_key := "step_%s" % t
	if not stream_pools.has(pool_key):
		pool_key = "step_dirt"
	var loudness := 0.52 if sprint else 0.28
	_play_from_pool(pool_key, position, loudness, 0.90, 1.12, foley_max_distance, {"terrain": t, "team": shooter_team})


func play_crawl(is_sniper_drag: bool, position: Vector3, shooter_team: int = -1) -> void:
	var pool_key := "crawl_drag" if is_sniper_drag else "crawl_normal"
	var loudness := 0.10 if is_sniper_drag else 0.20
	_play_from_pool(pool_key, position, loudness, 0.88, 1.05, foley_max_distance * 0.65, {"drag": is_sniper_drag, "team": shooter_team})


func play_door(action: String, position: Vector3, shooter_team: int = -1) -> void:
	var key := "door_%s" % action.to_lower()
	if not stream_pools.has(key):
		key = "door_open"
	_play_from_pool(key, position, 0.42, 0.95, 1.05, foley_max_distance, {"action": action, "team": shooter_team})


func play_glass_break(position: Vector3, shooter_team: int = -1) -> void:
	_play_from_pool("glass_break", position, 0.78, 0.92, 1.14, foley_max_distance * 1.4, {"team": shooter_team})


func play_impact(surface: String, position: Vector3, hit_stud: bool = false, ricocheted: bool = false) -> void:
	var s := surface.to_lower()
	var pool_key := "impact_concrete"
	if s == "wood_wall" or s == "wood":
		pool_key = "impact_stud" if hit_stud and stream_pools.has("impact_stud") else "impact_wood"
	elif s == "bathtub":
		pool_key = "tub_clank" if stream_pools.has("tub_clank") else "impact_steel"
	elif stream_pools.has("impact_%s" % s):
		pool_key = "impact_%s" % s

	_play_from_pool(pool_key, position, 0.58, 0.92, 1.15, foley_max_distance * 1.2, {"surface": s, "stud": hit_stud})
	if ricocheted:
		_play_from_pool("ricochet", position, 0.66, 0.95, 1.25, gun_max_distance * 0.75, {"surface": s})


func play_bathtub_shatter(position: Vector3) -> void:
	var key := "tub_shatter" if stream_pools.has("tub_shatter") else "glass_break"
	_play_from_pool(key, position, 0.92, 0.86, 1.02, foley_max_distance * 1.6, {"event": "tub_shatter"})


func _play_from_pool(
	pool_key: String,
	position: Vector3,
	loudness: float,
	pitch_min: float,
	pitch_max: float,
	max_dist: float,
	meta: Dictionary
) -> void:
	var player := _acquire_player()
	player.global_position = position
	player.max_distance = max_dist
	player.pitch_scale = _rng.randf_range(pitch_min, pitch_max)
	player.volume_db = linear_to_db(clampf(loudness, 0.02, 2.0))

	var pool: Array = stream_pools.get(pool_key, [])
	if not pool.is_empty():
		var stream := pool[_rng.randi_range(0, pool.size() - 1)] as AudioStream
		if stream != null:
			player.stream = stream
			player.play()

	emit_signal("sound_emitted", pool_key, position, loudness, meta)
	if is_instance_valid(bot_brain_sink) and bot_brain_sink.has_method("ingest_sound_cue"):
		bot_brain_sink.call(
			"ingest_sound_cue",
			"%s_%d" % [pool_key, Time.get_ticks_msec()],
			position,
			loudness,
			int(meta.get("team", -1))
		)


func _acquire_player() -> AudioStreamPlayer3D:
	var p := _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	return p
