class_name DeployedCrawlingAndFootprintsSystem
extends Node

signal crawl_mode_changed(peer_id: int, mode_name: String)
signal footprint_spawned(footprint_id: int, peer_id: int, terrain: String, is_drag: bool, position: Vector3, yaw: float)
signal footprint_washed_out(footprint_id: int, reason: String)

enum CrawlMode {
	NONE,
	CRAWL_NORMAL,
	CRAWL_SNIPER_DRAG
}

enum WeatherState {
	CLEAR,
	RAIN,
	SNOWFALL
}

@export var normal_crawl_speed := 1.85
@export var sniper_drag_speed := 1.05
@export var normal_stride_distance := 0.85
@export var drag_stride_distance := 0.62
@export var max_stored_footprints := 600
@export var footprint_decal_scene: PackedScene

@export_group("Weather Washout")
@export var weather_state: WeatherState = WeatherState.CLEAR
@export_range(0.0, 1.0, 0.01) var weather_intensity := 0.0
@export var rain_wash_rate := 0.14
@export var snow_fill_rate := 0.16
@export var overlap_wash_radius := 0.42
@export var overlap_wear_amount := 0.45

# peer_id -> Dictionary { "mode": CrawlMode, "last_print_pos": Vector3, "has_print": bool, "step_toggle": bool }
var _peer_state: Dictionary = {}

# Footprint records: Array[Dictionary]
# { "id": int, "peer_id": int, "terrain": String, "pos": Vector3, "yaw": float,
#   "is_drag": bool, "leg_side": String, "opacity": float, "fill": float, "age": float, "node": Node3D }
var _footprints: Array[Dictionary] = []
var _next_footprint_id := 1


func _ready() -> void:
	set_process(true)


func set_weather(state: WeatherState, intensity: float) -> void:
	weather_state = state
	weather_intensity = clampf(intensity, 0.0, 1.0)


func set_crawl_mode(peer_id: int, mode: CrawlMode) -> void:
	var st := _ensure_peer(peer_id)
	if int(st["mode"]) == mode:
		return
	st["mode"] = mode
	_peer_state[peer_id] = st
	emit_signal("crawl_mode_changed", peer_id, _mode_name(mode))


func get_crawl_mode(peer_id: int) -> CrawlMode:
	var st := _ensure_peer(peer_id)
	return int(st["mode"]) as CrawlMode


func compute_crawl_velocity(peer_id: int, wish_dir: Vector3, stamina_ratio: float = 1.0) -> Vector3:
	var flat_dir := Vector3(wish_dir.x, 0.0, wish_dir.z)
	if flat_dir.length_squared() < 0.0001:
		return Vector3.ZERO
	flat_dir = flat_dir.normalized()

	var mode := get_crawl_mode(peer_id)
	var base_speed := normal_crawl_speed
	match mode:
		CrawlMode.CRAWL_SNIPER_DRAG:
			base_speed = sniper_drag_speed
		CrawlMode.CRAWL_NORMAL:
			base_speed = normal_crawl_speed
		_:
			base_speed = normal_crawl_speed * 0.75

	var stamina_scale := lerpf(0.55, 1.0, clampf(stamina_ratio, 0.0, 1.0))
	return flat_dir * (base_speed * stamina_scale)


func get_noise_multiplier(peer_id: int) -> float:
	match get_crawl_mode(peer_id):
		CrawlMode.CRAWL_SNIPER_DRAG:
			return 0.22
		CrawlMode.CRAWL_NORMAL:
			return 0.45
		_:
			return 1.0


func update_peer_movement(
	peer_id: int,
	world_pos: Vector3,
	yaw: float,
	terrain_type: String,
	surface_normal: Vector3 = Vector3.UP
) -> void:
	var terrain := terrain_type.to_lower()
	if not _supports_footprints(terrain):
		return

	var st := _ensure_peer(peer_id)
	var mode: CrawlMode = int(st["mode"]) as CrawlMode
	var stride_req := drag_stride_distance if mode == CrawlMode.CRAWL_SNIPER_DRAG else normal_stride_distance

	var last_pos: Vector3 = st["last_print_pos"]
	var has_print := bool(st["has_print"])
	if has_print and last_pos.distance_to(world_pos) < stride_req:
		return

	var step_toggle := not bool(st["step_toggle"])
	st["step_toggle"] = step_toggle
	st["last_print_pos"] = world_pos
	st["has_print"] = true
	_peer_state[peer_id] = st

	_apply_overlap_wear(world_pos, peer_id)
	_spawn_footprint(peer_id, world_pos, yaw, terrain, mode, step_toggle, surface_normal)


func _process(delta: float) -> void:
	if _footprints.is_empty():
		return

	var washing := weather_state != WeatherState.CLEAR and weather_intensity > 0.001
	var i := _footprints.size() - 1
	while i >= 0:
		var fp: Dictionary = _footprints[i]
		fp["age"] = float(fp["age"]) + delta

		var remove_it := false
		var reason := ""

		if washing:
			if weather_state == WeatherState.RAIN:
				fp["opacity"] = float(fp["opacity"]) - rain_wash_rate * weather_intensity * delta
				if float(fp["opacity"]) <= 0.04:
					remove_it = true
					reason = "rain_washout"
			elif weather_state == WeatherState.SNOWFALL:
				fp["fill"] = float(fp["fill"]) + snow_fill_rate * weather_intensity * delta
				fp["opacity"] = maxf(0.0, 1.0 - float(fp["fill"]))
				if float(fp["fill"]) >= 0.96:
					remove_it = true
					reason = "snow_buried"

		_sync_footprint_visual(fp)

		if remove_it:
			_remove_footprint_at(i, reason)
		else:
			_footprints[i] = fp
		i -= 1


func _apply_overlap_wear(pos: Vector3, actor_peer_id: int) -> void:
	var i := _footprints.size() - 1
	while i >= 0:
		var fp: Dictionary = _footprints[i]
		var fp_pos: Vector3 = fp["pos"]
		if fp_pos.distance_to(pos) <= overlap_wash_radius:
			# Newer prints or traffic over existing tracks degrade/erase the older impression.
			var wear := overlap_wear_amount * (0.65 if int(fp["peer_id"]) == actor_peer_id else 1.0)
			fp["opacity"] = float(fp["opacity"]) - wear
			fp["fill"] = minf(1.0, float(fp["fill"]) + wear * 0.75)
			if float(fp["opacity"]) <= 0.08 or float(fp["fill"]) >= 0.95:
				_remove_footprint_at(i, "overwritten")
			else:
				_sync_footprint_visual(fp)
				_footprints[i] = fp
		i -= 1


func _spawn_footprint(
	peer_id: int,
	world_pos: Vector3,
	yaw: float,
	terrain: String,
	mode: CrawlMode,
	step_toggle: bool,
	normal: Vector3
) -> void:
	var is_drag := mode == CrawlMode.CRAWL_SNIPER_DRAG
	var side := "right_push_left_drag" if is_drag else ("L" if step_toggle else "R")
	var fp_id := _next_footprint_id
	_next_footprint_id += 1

	var node: Node3D = null
	if footprint_decal_scene != null:
		var inst := footprint_decal_scene.instantiate()
		if inst is Node3D:
			node = inst
			node.global_position = world_pos + normal.normalized() * 0.015
			node.rotation.y = yaw
			node.set_meta("terrain", terrain)
			node.set_meta("is_drag", is_drag)
			node.set_meta("leg_side", side)
			add_child(node)

	var record := {
		"id": fp_id,
		"peer_id": peer_id,
		"terrain": terrain,
		"pos": world_pos,
		"yaw": yaw,
		"is_drag": is_drag,
		"leg_side": side,
		"opacity": 1.0,
		"fill": 0.0,
		"age": 0.0,
		"node": node
	}
	_footprints.append(record)
	_sync_footprint_visual(record)

	while _footprints.size() > max_stored_footprints:
		_remove_footprint_at(0, "cap_evicted")

	emit_signal("footprint_spawned", fp_id, peer_id, terrain, is_drag, world_pos, yaw)


func _sync_footprint_visual(fp: Dictionary) -> void:
	var node: Node3D = fp.get("node")
	if not is_instance_valid(node):
		return
	var alpha := clampf(float(fp.get("opacity", 1.0)), 0.0, 1.0)
	node.visible = alpha > 0.03
	if node.has_method("set_footprint_weather_state"):
		node.call("set_footprint_weather_state", alpha, float(fp.get("fill", 0.0)), bool(fp.get("is_drag", false)))


func _remove_footprint_at(index: int, reason: String) -> void:
	var fp: Dictionary = _footprints[index]
	var node: Node3D = fp.get("node")
	if is_instance_valid(node):
		node.queue_free()
	var fp_id := int(fp.get("id", -1))
	_footprints.remove_at(index)
	emit_signal("footprint_washed_out", fp_id, reason)


func _ensure_peer(peer_id: int) -> Dictionary:
	if not _peer_state.has(peer_id):
		_peer_state[peer_id] = {
			"mode": CrawlMode.NONE,
			"last_print_pos": Vector3.ZERO,
			"has_print": false,
			"step_toggle": false
		}
	return _peer_state[peer_id]


func _supports_footprints(terrain: String) -> bool:
	return terrain in ["dirt", "snow", "mud", "sand"]


func _mode_name(mode: CrawlMode) -> String:
	match mode:
		CrawlMode.CRAWL_NORMAL:
			return "CRAWL_NORMAL"
		CrawlMode.CRAWL_SNIPER_DRAG:
			return "CRAWL_SNIPER_DRAG"
		_:
			return "NONE"
