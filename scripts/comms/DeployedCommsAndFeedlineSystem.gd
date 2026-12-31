class_name DeployedCommsAndFeedlineSystem
extends Node

signal tx_state_changed(peer_id: int, transmitting: bool, mode_name: String, channel_id: String)
signal radio_message_received(sender_peer_id: int, channel_id: String, feedline_only: bool, payload: Dictionary)
signal feedline_segment_changed(segment_id: String, state: String)
signal eavesdrop_intercept(tapper_peer_id: int, segment_id: String, channel_id: String, payload: Dictionary)

enum TxMode {
	NONE,
	PTT,
	VOX
}

@export var double_tap_window_sec := 0.35
@export var vox_activation_threshold := 0.18
@export var default_channel := "NET_1"

# peer_id -> Dictionary { "mode": TxMode, "active": bool, "last_tap_usec": int, "holding": bool, "channel": String }
var _peer_tx: Dictionary = {}

# station_id -> Dictionary { "owner_team": int, "channel": String, "position": Vector3, "linked_peers": Array }
var _stations: Dictionary = {}

# segment_id -> Dictionary {
#   "from_station": String, "to_station": String, "channel": String,
#   "cut": bool, "tapped_by_teams": Dictionary (team_id -> true)
# }
var _feedlines: Dictionary = {}

# peer_id -> Dictionary { "team": int, "station_id": String, "radio_channel": String }
var _peer_meta: Dictionary = {}


func configure_peer(peer_id: int, team: int, station_id: String = "", radio_channel: String = default_channel) -> void:
	_peer_meta[peer_id] = {
		"team": team,
		"station_id": station_id,
		"radio_channel": radio_channel
	}
	if not _peer_tx.has(peer_id):
		_peer_tx[peer_id] = {
			"mode": TxMode.NONE,
			"active": false,
			"last_tap_usec": 0,
			"holding": false,
			"channel": radio_channel
		}
	else:
		_peer_tx[peer_id]["channel"] = radio_channel


func register_station(station_id: String, owner_team: int, position: Vector3, channel: String = default_channel) -> void:
	_stations[station_id] = {
		"owner_team": owner_team,
		"channel": channel,
		"position": position
	}


func set_station_owner(station_id: String, new_owner_team: int) -> void:
	if not _stations.has(station_id):
		return
	var st: Dictionary = _stations[station_id]
	st["owner_team"] = new_owner_team
	_stations[station_id] = st


func craft_and_lay_feedline(
	segment_id: String,
	from_station: String,
	to_station: String,
	wire_craft_cost: int,
	available_wire_count: int,
	channel: String = default_channel
) -> int:
	if wire_craft_cost <= 0 or available_wire_count < wire_craft_cost:
		return 0
	_feedlines[segment_id] = {
		"from_station": from_station,
		"to_station": to_station,
		"channel": channel,
		"cut": false,
		"tapped_by_teams": {}
	}
	emit_signal("feedline_segment_changed", segment_id, "ACTIVE")
	return available_wire_count - wire_craft_cost


func cut_feedline(segment_id: String) -> void:
	if not _feedlines.has(segment_id):
		return
	var seg: Dictionary = _feedlines[segment_id]
	seg["cut"] = true
	_feedlines[segment_id] = seg
	emit_signal("feedline_segment_changed", segment_id, "CUT")


func set_feedline_tap(segment_id: String, team: int, tapped: bool) -> void:
	if not _feedlines.has(segment_id):
		return
	var seg: Dictionary = _feedlines[segment_id]
	if bool(seg.get("cut", false)):
		return
	var taps: Dictionary = seg.get("tapped_by_teams", {})
	if tapped:
		taps[team] = true
		emit_signal("feedline_segment_changed", segment_id, "TAPPED")
	else:
		taps.erase(team)
		emit_signal("feedline_segment_changed", segment_id, "ACTIVE")
	seg["tapped_by_teams"] = taps
	_feedlines[segment_id] = seg


func on_mic_button_pressed(peer_id: int, now_usec: int = -1) -> void:
	if now_usec < 0:
		now_usec = Time.get_ticks_usec()
	if not _peer_tx.has(peer_id):
		configure_peer(peer_id, 0)

	var st: Dictionary = _peer_tx[peer_id]
	var last_tap := int(st.get("last_tap_usec", 0))
	var elapsed_sec := float(now_usec - last_tap) / 1_000_000.0
	var is_double_tap := last_tap > 0 and elapsed_sec <= double_tap_window_sec

	st["last_tap_usec"] = now_usec
	st["holding"] = true

	if is_double_tap:
		# Double-tap + hold enters VOX mode.
		st["mode"] = TxMode.VOX
		st["active"] = true
	else:
		# Single tap + hold uses PTT.
		st["mode"] = TxMode.PTT
		st["active"] = true

	_peer_tx[peer_id] = st
	emit_signal("tx_state_changed", peer_id, bool(st["active"]), _mode_to_string(st["mode"]), str(st["channel"]))


func on_mic_button_released(peer_id: int) -> void:
	if not _peer_tx.has(peer_id):
		return
	var st: Dictionary = _peer_tx[peer_id]
	st["holding"] = false
	# Both PTT and VOX disengage once the hold is released (prevents stuck open mics).
	st["active"] = false
	st["mode"] = TxMode.NONE
	_peer_tx[peer_id] = st
	emit_signal("tx_state_changed", peer_id, false, "NONE", str(st["channel"]))


func update_vox_level(peer_id: int, rms_level: float) -> void:
	if not _peer_tx.has(peer_id):
		return
	var st: Dictionary = _peer_tx[peer_id]
	if int(st.get("mode", TxMode.NONE)) != TxMode.VOX or not bool(st.get("holding", false)):
		return
	var should_tx := rms_level >= vox_activation_threshold
	if bool(st.get("active", false)) != should_tx:
		st["active"] = should_tx
		_peer_tx[peer_id] = st
		emit_signal("tx_state_changed", peer_id, should_tx, "VOX", str(st["channel"]))


func transmit_voice_packet(sender_peer_id: int, audio_meta: Dictionary, all_peers: Array[int]) -> void:
	if not _peer_tx.has(sender_peer_id):
		return
	var tx: Dictionary = _peer_tx[sender_peer_id]
	if not bool(tx.get("active", false)):
		return

	var channel := str(tx.get("channel", default_channel))
	var sender_meta: Dictionary = _peer_meta.get(sender_peer_id, {"team": 0, "station_id": ""})
	var sender_team := int(sender_meta.get("team", 0))
	var sender_station := str(sender_meta.get("station_id", ""))
	var feedline_linked := not sender_station.is_empty() and _is_station_network_live(sender_station, sender_team)

	for listener_id in all_peers:
		var l_meta: Dictionary = _peer_meta.get(listener_id, {"team": 0, "station_id": "", "radio_channel": default_channel})
		var l_team := int(l_meta.get("team", 0))
		var l_station := str(l_meta.get("station_id", ""))
		var l_channel := str(l_meta.get("radio_channel", default_channel))

		if l_channel != channel:
			continue

		if feedline_linked:
			var can_hear_hardwired := _can_receive_hardwired(sender_station, sender_team, l_station, l_team, channel)
			if can_hear_hardwired:
				_deliver_packet(listener_id, sender_peer_id, channel, true, audio_meta)
			elif l_team != sender_team and _has_active_tap_on_channel(l_team, channel):
				emit_signal("eavesdrop_intercept", listener_id, _find_tapped_segment(l_team, channel), channel, audio_meta)
				_deliver_packet(listener_id, sender_peer_id, channel, true, audio_meta)
		else:
			# Unlinked RF/HT traffic can be heard by same-channel radios (degraded/jammed if enemy).
			_deliver_packet(listener_id, sender_peer_id, channel, false, audio_meta)


func _deliver_packet(listener_id: int, sender_peer_id: int, channel: String, feedline_only: bool, payload: Dictionary) -> void:
	if multiplayer.has_multiplayer_peer() and listener_id != multiplayer.get_unique_id():
		rpc_id(listener_id, "rpc_receive_radio_packet", sender_peer_id, channel, feedline_only, payload)
	else:
		emit_signal("radio_message_received", sender_peer_id, channel, feedline_only, payload)


@rpc("authority", "call_remote", "unreliable")
func rpc_receive_radio_packet(sender_peer_id: int, channel: String, feedline_only: bool, payload: Dictionary) -> void:
	emit_signal("radio_message_received", sender_peer_id, channel, feedline_only, payload)


func _is_station_network_live(station_id: String, team: int) -> bool:
	if not _stations.has(station_id):
		return false
	var st: Dictionary = _stations[station_id]
	# Captured stations immediately change ownership and stop serving the old team.
	return int(st.get("owner_team", -1)) == team


func _can_receive_hardwired(
	sender_station: String,
	sender_team: int,
	listener_station: String,
	listener_team: int,
	channel: String
) -> bool:
	if listener_station.is_empty():
		return false
	if not _is_station_network_live(listener_station, listener_team):
		return false
	if sender_station == listener_station:
		return true

	# BFS across intact, non-captured feedline segments.
	var queue: Array[String] = [sender_station]
	var visited: Dictionary = {sender_station: true}
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if cur == listener_station:
			return true
		for seg_id in _feedlines.keys():
			var seg: Dictionary = _feedlines[seg_id]
			if bool(seg.get("cut", false)):
				continue
			if str(seg.get("channel", default_channel)) != channel:
				continue
			var a := str(seg.get("from_station", ""))
			var b := str(seg.get("to_station", ""))
			var nxt := ""
			if a == cur and not visited.has(b):
				nxt = b
			elif b == cur and not visited.has(a):
				nxt = a
			if not nxt.is_empty() and _is_station_network_live(nxt, sender_team):
				visited[nxt] = true
				queue.append(nxt)
	return false


func _has_active_tap_on_channel(team: int, channel: String) -> bool:
	return not _find_tapped_segment(team, channel).is_empty()


func _find_tapped_segment(team: int, channel: String) -> String:
	for seg_id in _feedlines.keys():
		var seg: Dictionary = _feedlines[seg_id]
		if bool(seg.get("cut", false)):
			continue
		if str(seg.get("channel", default_channel)) != channel:
			continue
		var taps: Dictionary = seg.get("tapped_by_teams", {})
		if taps.has(team):
			return str(seg_id)
	return ""


func _mode_to_string(mode_val: int) -> String:
	match mode_val:
		TxMode.PTT:
			return "PTT"
		TxMode.VOX:
			return "VOX"
		_:
			return "NONE"
