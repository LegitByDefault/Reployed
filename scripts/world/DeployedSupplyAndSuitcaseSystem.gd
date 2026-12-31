class_name DeployedSupplyAndSuitcaseSystem
extends Node

signal flare_fired(shooter_peer_id: int, origin: Vector3, drop_position: Vector3, drop_id: String)
signal cargo_drop_landed(drop_id: String, position: Vector3)
signal cargo_marker_updated(drop_id: String, position: Vector3, looted: bool, color_hex: String)
signal suitcase_spawned(suitcase_id: String, hiding_spot_tag: String, position: Vector3)
signal suitcase_claimed(suitcase_id: String, peer_id: int, cash_amount: int)

const SUITCASE_CASH_VALUE := 25000
const COLOR_UNLOOTED_RED := "#D92B2B"
const COLOR_LOOTED_BLACK := "#141414"

@export var plane_altitude := 140.0
@export var plane_speed := 65.0
@export var plane_pass_half_span := 420.0
@export var drop_scatter_radius := 48.0
@export var crate_fall_speed := 14.0
@export var ground_ray_length := 300.0
@export var suitcase_scene: PackedScene
@export var cargo_crate_scene: PackedScene
@export var plane_scene: PackedScene

# Tracks remaining flare charges by gun instance/item key -> int (max 1 when found).
var _flare_charges: Dictionary = {}

# drop_id -> Dictionary {
#   "id": String, "position": Vector3, "map_xz": Vector2,
#   "looted": bool, "color": String, "label": String, "node": Node3D
# }
var _cargo_drops: Dictionary = {}

# Active plane passes being simulated on the authoritative host.
var _active_planes: Array[Dictionary] = []

# Match-unique hidden suitcase state.
var _suitcase_id := ""
var _suitcase_spot_tag := ""
var _suitcase_position := Vector3.ZERO
var _suitcase_claimed := false
var _suitcase_node: Node3D = null

# Candidate hideout entries: Array[Dictionary] with keys:
#   "position": Vector3, "tag": String ("closet" | "behind_cover" | "half_buried" | "bathtub")
var _hideout_candidates: Array[Dictionary] = []


func _ready() -> void:
	set_process(true)


func register_found_flare_gun(weapon_uid: String) -> void:
	if weapon_uid.is_empty():
		return
	# Found flare guns always start with exactly 1 flare available.
	_flare_charges[weapon_uid] = 1


func get_flare_charges(weapon_uid: String) -> int:
	return int(_flare_charges.get(weapon_uid, 0))


func set_hideout_candidates(candidates: Array[Dictionary]) -> void:
	_hideout_candidates = candidates.duplicate(true)


func initialize_match_suitcase(match_seed: int, fallback_spots: Array[Dictionary] = []) -> void:
	_clear_suitcase_node()
	_suitcase_claimed = false

	var pool := _hideout_candidates if not _hideout_candidates.is_empty() else fallback_spots
	if pool.is_empty():
		push_warning("DeployedSupplyAndSuitcaseSystem: No suitcase hideout candidates registered.")
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed
	var chosen: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]

	_suitcase_id = "suitcase_%d" % match_seed
	_suitcase_spot_tag = str(chosen.get("tag", "hidden_spot"))
	_suitcase_position = chosen.get("position", Vector3.ZERO)

	_spawn_suitcase_visual(_suitcase_position, _suitcase_spot_tag)
	emit_signal("suitcase_spawned", _suitcase_id, _suitcase_spot_tag, _suitcase_position)


func request_fire_flare(shooter_peer_id: int, weapon_uid: String, origin: Vector3, sky_dir: Vector3, match_seed: int = 0) -> bool:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return _host_fire_flare(shooter_peer_id, weapon_uid, origin, sky_dir, match_seed)

	rpc_id(1, "rpc_server_fire_flare", weapon_uid, origin, sky_dir.normalized())
	return true


@rpc("any_peer", "call_local", "reliable")
func rpc_server_fire_flare(weapon_uid: String, origin: Vector3, sky_dir: Vector3) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_host_fire_flare(sender_id, weapon_uid, origin, sky_dir, Time.get_ticks_usec())


func _host_fire_flare(shooter_peer_id: int, weapon_uid: String, origin: Vector3, sky_dir: Vector3, seed_hint: int) -> bool:
	var charges := get_flare_charges(weapon_uid)
	if charges <= 0:
		return false

	# Consume the single flare charge permanently.
	_flare_charges[weapon_uid] = 0

	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash(weapon_uid) ^ seed_hint ^ Time.get_ticks_usec())

	var angle := rng.randf_range(0.0, TAU)
	var radius := rng.randf_range(0.0, drop_scatter_radius)
	var aim_offset := Vector3(sky_dir.x, 0.0, sky_dir.z).limit_length(18.0)
	var target_xz := Vector2(origin.x + aim_offset.x + cos(angle) * radius, origin.z + aim_offset.z + sin(angle) * radius)
	var ground_y := _resolve_ground_y(target_xz.x, origin.y, target_xz.y)
	var drop_pos := Vector3(target_xz.x, ground_y, target_xz.y)

	var drop_id := "drop_%d_%d" % [shooter_peer_id, Time.get_ticks_msec()]
	var heading := rng.randf_range(0.0, TAU)
	var flight_dir := Vector3(cos(heading), 0.0, sin(heading)).normalized()

	_register_cargo_drop(drop_id, drop_pos, false)
	_start_plane_pass(drop_id, drop_pos, flight_dir)

	emit_signal("flare_fired", shooter_peer_id, origin, drop_pos, drop_id)
	if multiplayer.has_multiplayer_peer():
		rpc("rpc_client_flare_drop", drop_id, shooter_peer_id, origin, drop_pos, flight_dir)
	return true


@rpc("authority", "call_remote", "reliable")
func rpc_client_flare_drop(drop_id: String, shooter_peer_id: int, origin: Vector3, drop_pos: Vector3, flight_dir: Vector3) -> void:
	_register_cargo_drop(drop_id, drop_pos, false)
	_start_plane_pass(drop_id, drop_pos, flight_dir)
	emit_signal("flare_fired", shooter_peer_id, origin, drop_pos, drop_id)


func _register_cargo_drop(drop_id: String, drop_pos: Vector3, looted: bool) -> void:
	var color := COLOR_LOOTED_BLACK if looted else COLOR_UNLOOTED_RED
	_cargo_drops[drop_id] = {
		"id": drop_id,
		"position": drop_pos,
		"map_xz": Vector2(drop_pos.x, drop_pos.z),
		"looted": looted,
		"color": color,
		"label": "[X]",
		"node": null
	}
	emit_signal("cargo_marker_updated", drop_id, drop_pos, looted, color)


func _start_plane_pass(drop_id: String, drop_pos: Vector3, flight_dir: Vector3) -> void:
	var start_pos := Vector3(drop_pos.x, plane_altitude, drop_pos.z) - flight_dir * plane_pass_half_span
	var end_pos := Vector3(drop_pos.x, plane_altitude, drop_pos.z) + flight_dir * plane_pass_half_span

	var plane_node: Node3D = null
	if plane_scene != null:
		var inst := plane_scene.instantiate()
		if inst is Node3D:
			plane_node = inst
			plane_node.global_position = start_pos
			plane_node.look_at(end_pos, Vector3.UP)
			add_child(plane_node)

	_active_planes.append({
		"drop_id": drop_id,
		"start": start_pos,
		"end": end_pos,
		"drop_pos": drop_pos,
		"progress": 0.0,
		"duration": maxf(1.0, (plane_pass_half_span * 2.0) / maxf(1.0, plane_speed)),
		"dropped_crate": false,
		"plane_node": plane_node,
		"crate_node": null,
		"crate_y": plane_altitude
	})


func _process(delta: float) -> void:
	for i in range(_active_planes.size() - 1, -1, -1):
		var p: Dictionary = _active_planes[i]
		p["progress"] = float(p["progress"]) + delta / float(p["duration"])
		var t: float = clampf(float(p["progress"]), 0.0, 1.0)
		var pos: Vector3 = (p["start"] as Vector3).lerp(p["end"] as Vector3, t)

		var plane_node: Node3D = p.get("plane_node")
		if is_instance_valid(plane_node):
			plane_node.global_position = pos

		if not bool(p["dropped_crate"]) and t >= 0.5:
			p["dropped_crate"] = true
			var drop_pos: Vector3 = p["drop_pos"]
			var crate_node: Node3D = null
			if cargo_crate_scene != null:
				var c := cargo_crate_scene.instantiate()
				if c is Node3D:
					crate_node = c
					crate_node.global_position = Vector3(drop_pos.x, plane_altitude, drop_pos.z)
					add_child(crate_node)
			p["crate_node"] = crate_node
			p["crate_y"] = plane_altitude

		if bool(p["dropped_crate"]):
			var drop_pos: Vector3 = p["drop_pos"]
			var crate_y := maxf(drop_pos.y, float(p["crate_y"]) - crate_fall_speed * delta)
			p["crate_y"] = crate_y
			var crate_node: Node3D = p.get("crate_node")
			if is_instance_valid(crate_node):
				crate_node.global_position = Vector3(drop_pos.x, crate_y, drop_pos.z)
				if is_equal_approx(crate_y, drop_pos.y):
					emit_signal("cargo_drop_landed", str(p["drop_id"]), drop_pos)

		if t >= 1.0:
			if is_instance_valid(plane_node):
				plane_node.queue_free()
			_active_planes.remove_at(i)


func mark_cargo_drop_looted(drop_id: String) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		rpc_id(1, "rpc_server_mark_cargo_looted", drop_id)
		return
	_apply_cargo_looted(drop_id)


@rpc("any_peer", "call_local", "reliable")
func rpc_server_mark_cargo_looted(drop_id: String) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	_apply_cargo_looted(drop_id)
	if multiplayer.has_multiplayer_peer():
		rpc("rpc_client_cargo_looted", drop_id)


@rpc("authority", "call_remote", "reliable")
func rpc_client_cargo_looted(drop_id: String) -> void:
	_apply_cargo_looted(drop_id)


func _apply_cargo_looted(drop_id: String) -> void:
	if not _cargo_drops.has(drop_id):
		return
	var entry: Dictionary = _cargo_drops[drop_id]
	entry["looted"] = true
	entry["color"] = COLOR_LOOTED_BLACK
	_cargo_drops[drop_id] = entry
	emit_signal("cargo_marker_updated", drop_id, entry["position"], true, COLOR_LOOTED_BLACK)


func get_map_markers() -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	for drop_id in _cargo_drops.keys():
		var e: Dictionary = _cargo_drops[drop_id]
		var looted := bool(e.get("looted", false))
		markers.append({
			"id": drop_id,
			"glyph": "[X]",
			"world_pos": e.get("position", Vector3.ZERO),
			"map_xz": e.get("map_xz", Vector2.ZERO),
			"looted": looted,
			"color_hex": COLOR_LOOTED_BLACK if looted else COLOR_UNLOOTED_RED
		})
	return markers


func claim_suitcase(claimer_peer_id: int) -> int:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		rpc_id(1, "rpc_server_claim_suitcase")
		return 0
	return _host_claim_suitcase(claimer_peer_id)


@rpc("any_peer", "call_local", "reliable")
func rpc_server_claim_suitcase() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_host_claim_suitcase(sender_id)


func _host_claim_suitcase(claimer_peer_id: int) -> int:
	if _suitcase_claimed or _suitcase_id.is_empty():
		return 0
	_suitcase_claimed = true
	_clear_suitcase_node()
	emit_signal("suitcase_claimed", _suitcase_id, claimer_peer_id, SUITCASE_CASH_VALUE)
	if multiplayer.has_multiplayer_peer():
		rpc("rpc_client_suitcase_claimed", _suitcase_id, claimer_peer_id, SUITCASE_CASH_VALUE)
	return SUITCASE_CASH_VALUE


@rpc("authority", "call_remote", "reliable")
func rpc_client_suitcase_claimed(suitcase_id: String, claimer_peer_id: int, cash_amount: int) -> void:
	_suitcase_claimed = true
	_clear_suitcase_node()
	emit_signal("suitcase_claimed", suitcase_id, claimer_peer_id, cash_amount)


func _spawn_suitcase_visual(pos: Vector3, spot_tag: String) -> void:
	_clear_suitcase_node()
	if suitcase_scene != null:
		var inst := suitcase_scene.instantiate()
		if inst is Node3D:
			_suitcase_node = inst
			_suitcase_node.global_position = pos
			_suitcase_node.set_meta("hideout_tag", spot_tag)
			_suitcase_node.set_meta("cash_value", SUITCASE_CASH_VALUE)
			_suitcase_node.set_meta("trim", "silver")
			add_child(_suitcase_node)


func _clear_suitcase_node() -> void:
	if is_instance_valid(_suitcase_node):
		_suitcase_node.queue_free()
	_suitcase_node = null


func _resolve_ground_y(x: float, fallback_y: float, z: float) -> float:
	var world := get_world_3d()
	if world == null:
		return fallback_y
	var space := world.direct_space_state
	if space == null:
		return fallback_y
	var from := Vector3(x, fallback_y + plane_altitude, z)
	var to := Vector3(x, fallback_y - ground_ray_length, z)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return fallback_y
	return (hit["position"] as Vector3).y
