class_name DeployedLanSyncHelper
extends Node

@export var ballistics_system: DeployedBallisticsAndDestructibles
@export var movement_system: DeployedCrawlingAndFootprintsSystem
@export var audio_dispatcher: DeployedAudioDispatcher

@export var footprint_sync_interval := 0.08
@export var impact_sync_interval := 0.04
@export var max_footprint_batch := 16

var _shattered_bathtubs: Dictionary = {} # tub_id -> { "cause": String, "pos": Vector3 }
var _pending_footprints: Array[Dictionary] = []
var _footprint_flush_timer := 0.0
var _last_impact_usec := 0
var _connected := false


func _ready() -> void:
	set_process(true)
	_bind_local_systems()
	if multiplayer != null:
		multiplayer.peer_connected.connect(_on_peer_connected)


func bind_systems(
	ballistics: DeployedBallisticsAndDestructibles,
	movement: DeployedCrawlingAndFootprintsSystem,
	audio: DeployedAudioDispatcher
) -> void:
	ballistics_system = ballistics
	movement_system = movement
	audio_dispatcher = audio
	_bind_local_systems()


func _bind_local_systems() -> void:
	if is_instance_valid(ballistics_system):
		if not ballistics_system.bathtub_shattered.is_connected(_on_local_bathtub_shattered):
			ballistics_system.bathtub_shattered.connect(_on_local_bathtub_shattered)
		if not ballistics_system.ricochet_occurred.is_connected(_on_local_ricochet):
			ballistics_system.ricochet_occurred.connect(_on_local_ricochet)

	if is_instance_valid(movement_system):
		if not movement_system.footprint_spawned.is_connected(_on_local_footprint_spawned):
			movement_system.footprint_spawned.connect(_on_local_footprint_spawned)


func broadcast_impact_audio(surface: String, pos: Vector3, hit_stud: bool = false, ricocheted: bool = false) -> void:
	var now := Time.get_ticks_usec()
	if now - _last_impact_usec < int(impact_sync_interval * 1_000_000.0):
		return
	_last_impact_usec = now

	if not _has_remote_peers():
		return
	if multiplayer.is_server():
		rpc("rpc_client_impact_audio", surface, pos, hit_stud, ricocheted)
	else:
		rpc_id(1, "rpc_server_impact_audio", surface, pos, hit_stud, ricocheted)


func _process(delta: float) -> void:
	if _pending_footprints.is_empty():
		return
	_footprint_flush_timer += delta
	if _footprint_flush_timer < footprint_sync_interval:
		return
	_footprint_flush_timer = 0.0

	if not _has_remote_peers():
		_pending_footprints.clear()
		return

	var batch: Array = []
	while not _pending_footprints.is_empty() and batch.size() < max_footprint_batch:
		batch.append(_pending_footprints.pop_front())

	if multiplayer.is_server():
		rpc("rpc_client_footprint_batch", batch)
	else:
		rpc_id(1, "rpc_server_footprint_batch", batch)


func _on_local_bathtub_shattered(tub_id: String, cause: String, pos: Vector3) -> void:
	_shattered_bathtubs[tub_id] = {"cause": cause, "pos": pos}
	if not _has_remote_peers():
		return
	if multiplayer.is_server():
		rpc("rpc_client_bathtub_shattered", tub_id, cause, pos)
	else:
		rpc_id(1, "rpc_server_request_bathtub_shatter", tub_id, cause, pos)


func _on_local_ricochet(hit_pos: Vector3, _bounce_dir: Vector3, surface: String, hit_stud: bool, _speed_ratio: float) -> void:
	broadcast_impact_audio(surface, hit_pos, hit_stud, true)


func _on_local_footprint_spawned(
	_fp_id: int,
	peer_id: int,
	terrain: String,
	is_drag: bool,
	pos: Vector3,
	yaw: float
) -> void:
	# Only broadcast tracks owned by this peer so peers don't echo foreign tracks.
	if multiplayer.has_multiplayer_peer() and peer_id != multiplayer.get_unique_id() and not multiplayer.is_server():
		return
	_pending_footprints.append({
		"peer_id": peer_id,
		"terrain": terrain,
		"is_drag": is_drag,
		"pos": pos,
		"yaw": yaw
	})


func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if _shattered_bathtubs.is_empty():
		return
	var ids: PackedStringArray = PackedStringArray()
	var causes: PackedStringArray = PackedStringArray()
	var positions: PackedVector3Array = PackedVector3Array()
	for tub_id in _shattered_bathtubs.keys():
		var info: Dictionary = _shattered_bathtubs[tub_id]
		ids.append(str(tub_id))
		causes.append(str(info.get("cause", "grenade")))
		positions.append(info.get("pos", Vector3.ZERO))
	rpc_id(peer_id, "rpc_client_sync_shattered_bathtubs", ids, causes, positions)


@rpc("any_peer", "call_remote", "reliable")
func rpc_server_request_bathtub_shatter(tub_id: String, cause: String, pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	_shattered_bathtubs[tub_id] = {"cause": cause, "pos": pos}
	if is_instance_valid(ballistics_system):
		ballistics_system.apply_grenade_to_bathtub(tub_id, pos, cause)
	rpc("rpc_client_bathtub_shattered", tub_id, cause, pos)


@rpc("authority", "call_remote", "reliable")
func rpc_client_bathtub_shattered(tub_id: String, cause: String, pos: Vector3) -> void:
	_shattered_bathtubs[tub_id] = {"cause": cause, "pos": pos}
	if is_instance_valid(ballistics_system) and ballistics_system.is_bathtub_intact(tub_id):
		ballistics_system.apply_grenade_to_bathtub(tub_id, pos, cause)
	if is_instance_valid(audio_dispatcher):
		audio_dispatcher.play_bathtub_shatter(pos)


@rpc("authority", "call_remote", "reliable")
func rpc_client_sync_shattered_bathtubs(ids: PackedStringArray, causes: PackedStringArray, positions: PackedVector3Array) -> void:
	for i in range(ids.size()):
		var tub_id := ids[i]
		var cause := causes[i] if i < causes.size() else "grenade"
		var pos := positions[i] if i < positions.size() else Vector3.ZERO
		_shattered_bathtubs[tub_id] = {"cause": cause, "pos": pos}
		if is_instance_valid(ballistics_system) and ballistics_system.is_bathtub_intact(tub_id):
			ballistics_system.apply_grenade_to_bathtub(tub_id, pos, cause)


@rpc("any_peer", "call_remote", "unreliable")
func rpc_server_footprint_batch(batch: Array) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	_apply_footprint_batch(batch, sender)
	for peer_id in multiplayer.get_peers():
		if peer_id != sender:
			rpc_id(peer_id, "rpc_client_footprint_batch", batch)


@rpc("authority", "call_remote", "unreliable")
func rpc_client_footprint_batch(batch: Array) -> void:
	_apply_footprint_batch(batch, -1)


func _apply_footprint_batch(batch: Array, sender_override: int) -> void:
	if not is_instance_valid(movement_system):
		return
	var local_id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	for item in batch:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		var peer_id := int(d.get("peer_id", sender_override))
		if peer_id == local_id:
			continue
		var mode := DeployedCrawlingAndFootprintsSystem.CrawlMode.CRAWL_SNIPER_DRAG if bool(d.get("is_drag", false)) else DeployedCrawlingAndFootprintsSystem.CrawlMode.NONE
		movement_system.set_crawl_mode(peer_id, mode)
		movement_system.update_peer_movement(
			peer_id,
			d.get("pos", Vector3.ZERO),
			float(d.get("yaw", 0.0)),
			str(d.get("terrain", "dirt"))
		)


@rpc("any_peer", "call_remote", "unreliable")
func rpc_server_impact_audio(surface: String, pos: Vector3, hit_stud: bool, ricocheted: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if is_instance_valid(audio_dispatcher):
		audio_dispatcher.play_impact(surface, pos, hit_stud, ricocheted)
	for peer_id in multiplayer.get_peers():
		if peer_id != sender:
			rpc_id(peer_id, "rpc_client_impact_audio", surface, pos, hit_stud, ricocheted)


@rpc("authority", "call_remote", "unreliable")
func rpc_client_impact_audio(surface: String, pos: Vector3, hit_stud: bool, ricocheted: bool) -> void:
	if is_instance_valid(audio_dispatcher):
		audio_dispatcher.play_impact(surface, pos, hit_stud, ricocheted)


func _has_remote_peers() -> bool:
	if not multiplayer.has_multiplayer_peer():
		return false
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return not multiplayer.get_peers().is_empty()
