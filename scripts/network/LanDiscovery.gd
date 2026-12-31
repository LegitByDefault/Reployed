class_name LanDiscovery
extends Node

const BROADCAST_PORT := 7778
const MAGIC := "DEPLOYED_HOST_V1"

signal host_found(host_ip: String, room_name: String, player_count: int)

var udp := PacketPeerUDP.new()
var is_broadcasting: bool = false
var is_listening: bool = false
var broadcast_timer: float = 0.0
var room_name: String = "Deployed Match"

func start_broadcasting(match_name: String) -> void:
    room_name = match_name
    udp.close()
    udp.set_broadcast_enabled(true)
    udp.set_dest_address("255.255.255.255", BROADCAST_PORT)
    is_broadcasting = true
    is_listening = false

func start_listening() -> void:
    udp.close()
    udp.bind(BROADCAST_PORT)
    is_listening = true
    is_broadcasting = false

func stop() -> void:
    is_broadcasting = false
    is_listening = false
    udp.close()

func _process(delta: float) -> void:
    if is_broadcasting:
        broadcast_timer += delta
        if broadcast_timer >= 1.5:
            broadcast_timer = 0.0
            var packet := JSON.stringify({
                "magic": MAGIC,
                "room": room_name,
                "count": NetworkManager.players.size()
            }).to_utf8_buffer()
            udp.put_packet(packet)
    elif is_listening:
        while udp.get_available_packet_count() > 0:
            var raw := udp.get_packet().get_string_from_utf8()
            var sender_ip := udp.get_packet_ip()
            var parsed = JSON.parse_string(raw)
            if typeof(parsed) == TYPE_DICTIONARY and parsed.get("magic") == MAGIC:
                emit_signal("host_found", sender_ip, parsed.get("room", "Match"), parsed.get("count", 1))
