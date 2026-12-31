class_name DeployedExtractionZone
extends Area3D

signal extraction_started(zone_id: String, peer_id: int, duration_sec: float)
signal extraction_tick(zone_id: String, remaining_sec: float)
signal extraction_cancelled(zone_id: String, reason: String)
signal extraction_signal_fired(zone_id: String, signal_type: String, position: Vector3)
signal extraction_completed(zone_id: String, peer_id: int)

@export var zone_id := "extract_alpha"
@export var extract_duration_sec := 25.0
@export var cancel_on_exit := true
@export var allowed_team := -1 # -1 = any team
@export var signal_type := "smoke_flare" # "smoke" | "flare" | "smoke_flare"
@export var smoke_scene: PackedScene
@export var flare_scene: PackedScene
@export var signal_spawn_marker: Node3D

var _inside_peers: Dictionary = {} # peer_id -> team
var _active_peer_id := -1
var _remaining_sec := 0.0
var _is_extracting := false
var _signal_spawned := false
var _signal_nodes: Array[Node3D] = []


func _ready() -> void:
	monitoring = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	set_process(true)


func get_remaining_time() -> float:
	return _remaining_sec


func is_extracting() -> bool:
	return _is_extracting


func _is_authoritative() -> bool:
	if not multiplayer.has_multiplayer_peer():
		return true
	return multiplayer.is_server()


func _on_body_entered(body: Node) -> void:
	if not _is_authoritative():
		return
	var peer_id := _extract_peer_id(body)
	if peer_id <= 0:
		return
	var team := int(body.get_meta("team", -1))
	if allowed_team >= 0 and team != allowed_team:
		return

	_inside_peers[peer_id] = team
	if not _is_extracting:
		_begin_extraction(peer_id)


func _on_body_exited(body: Node) -> void:
	if not _is_authoritative():
		return
	var peer_id := _extract_peer_id(body)
	if peer_id <= 0:
		return

	_inside_peers.erase(peer_id)
	if _is_extracting and peer_id == _active_peer_id:
		if _inside_peers.is_empty():
			if cancel_on_exit:
				_cancel_extraction("exited_zone")
		else:
			# Hand off timer to another eligible peer still inside the zone.
			var keys := _inside_peers.keys()
			_active_peer_id = int(keys[0])


func _begin_extraction(peer_id: int) -> void:
	_is_extracting = true
	_active_peer_id = peer_id
	_remaining_sec = maxf(1.0, extract_duration_sec)
	_spawn_signal_vfx()

	emit_signal("extraction_started", zone_id, peer_id, _remaining_sec)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("rpc_client_extraction_started", peer_id, _remaining_sec)


func _cancel_extraction(reason: String) -> void:
	_is_extracting = false
	_active_peer_id = -1
	_remaining_sec = 0.0
	_clear_signal_vfx()

	emit_signal("extraction_cancelled", zone_id, reason)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("rpc_client_extraction_cancelled", reason)


func _process(delta: float) -> void:
	if not _is_authoritative() or not _is_extracting:
		return

	_remaining_sec = maxf(0.0, _remaining_sec - delta)
	emit_signal("extraction_tick", zone_id, _remaining_sec)

	if _remaining_sec <= 0.0:
		var completed_peer := _active_peer_id
		_is_extracting = false
		_active_peer_id = -1
		_clear_signal_vfx()

		emit_signal("extraction_completed", zone_id, completed_peer)
		if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			rpc("rpc_client_extraction_completed", completed_peer)


func _spawn_signal_vfx() -> void:
	if _signal_spawned:
		return
	_signal_spawned = true

	var origin := global_position
	if is_instance_valid(signal_spawn_marker):
		origin = signal_spawn_marker.global_position

	if smoke_scene != null and ("smoke" in signal_type):
		var s := smoke_scene.instantiate()
		if s is Node3D:
			var sn := s as Node3D
			sn.global_position = origin
			get_tree().current_scene.add_child(sn)
			_signal_nodes.append(sn)

	if flare_scene != null and ("flare" in signal_type):
		var f := flare_scene.instantiate()
		if f is Node3D:
			var fn := f as Node3D
			fn.global_position = origin + Vector3(0.0, 0.35, 0.0)
			get_tree().current_scene.add_child(fn)
			_signal_nodes.append(fn)

	emit_signal("extraction_signal_fired", zone_id, signal_type, origin)


func _clear_signal_vfx() -> void:
	_signal_spawned = false
	for node in _signal_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_signal_nodes.clear()


func _extract_peer_id(body: Node) -> int:
	if body == null:
		return -1
	if body.has_meta("peer_id"):
		return int(body.get_meta("peer_id"))
	if body.is_in_group("player"):
		return 1
	return -1


@rpc("authority", "call_remote", "reliable")
func rpc_client_extraction_started(peer_id: int, duration_sec: float) -> void:
	_is_extracting = true
	_active_peer_id = peer_id
	_remaining_sec = duration_sec
	_spawn_signal_vfx()
	emit_signal("extraction_started", zone_id, peer_id, duration_sec)


@rpc("authority", "call_remote", "reliable")
func rpc_client_extraction_cancelled(reason: String) -> void:
	_is_extracting = false
	_active_peer_id = -1
	_remaining_sec = 0.0
	_clear_signal_vfx()
	emit_signal("extraction_cancelled", zone_id, reason)


@rpc("authority", "call_remote", "reliable")
func rpc_client_extraction_completed(peer_id: int) -> void:
	_is_extracting = false
	_active_peer_id = -1
	_remaining_sec = 0.0
	_clear_signal_vfx()
	emit_signal("extraction_completed", zone_id, peer_id)
