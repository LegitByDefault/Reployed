class_name DropPlaneAndZone
extends Node3D

signal force_eject_player(peer_id: int)
signal player_respawn_ready(peer_id: int)
signal zone_updated(center: Vector3, radius: float)

@export var map_half_size: float = 600.0
@export var plane_altitude: float = 180.0
@export var plane_speed: float = 45.0

var plane_active: bool = false
var plane_pos: Vector3 = Vector3.ZERO
var plane_dir: Vector3 = Vector3.RIGHT
var passengers: Array[int] = []

var zone_center: Vector3 = Vector3.ZERO
var zone_radius: float = 600.0
var min_zone_radius: float = 18.0

var respawn_queue: Dictionary = {} # peer_id -> seconds_remaining

func start_drop_plane(player_ids: Array[int]) -> void:
    passengers = player_ids.duplicate()
    var angle := randf() * TAU
    plane_dir = Vector3(cos(angle), 0.0, sin(angle)).normalized()
    plane_pos = -plane_dir * (map_half_size + 80.0) + Vector3(0, plane_altitude, 0)
    plane_active = true

func queue_respawn(peer_id: int) -> void:
    respawn_queue[peer_id] = float(GameConfig.match_settings["respawn_delay_sec"])

func _physics_process(delta: float) -> void:
    _process_plane(delta)
    _process_zone(delta)
    _process_respawns(delta)

func _process_plane(delta: float) -> void:
    if not plane_active:
        return
    plane_pos += plane_dir * plane_speed * delta
    # Force-eject remaining passengers once the plane reaches the outer perimeter
    if absf(plane_pos.x) >= map_half_size or absf(plane_pos.z) >= map_half_size:
        for pid in passengers:
            emit_signal("force_eject_player", pid)
        passengers.clear()
        plane_active = false

func _process_zone(delta: float) -> void:
    if not GameConfig.match_settings["zone_enabled"]:
        return # Zone can be completely disabled by Host/Dev
    if zone_radius > min_zone_radius:
        var shrink_rate: float = 2.5 * float(GameConfig.match_settings["zone_shrink_speed"])
        zone_radius = maxf(min_zone_radius, zone_radius - shrink_rate * delta)
        emit_signal("zone_updated", zone_center, zone_radius)

func _process_respawns(delta: float) -> void:
    var ready_ids: Array[int] = []
    for pid in respawn_queue.keys():
        respawn_queue[pid] -= delta
        if respawn_queue[pid] <= 0.0:
            ready_ids.append(pid)
    for pid in ready_ids:
        respawn_queue.erase(pid)
        emit_signal("player_respawn_ready", pid)
