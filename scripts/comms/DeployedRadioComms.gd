class_name DeployedRadioComms
extends Node

enum RadioTier { NONE = 0, HT = 1, MANPACK = 2, BASE = 3 }

const TIER_RANGES := {
	RadioTier.NONE: 0.0,
	RadioTier.HT: 900.0,
	RadioTier.MANPACK: 2600.0,
	RadioTier.BASE: 6500.0
}

const PROXIMITY_RANGE := 28.0

signal comms_message(sender_name: String, message: String, mode_label: String, signal_quality: float)

func evaluate_radio_link(
	world: World3D,
	sender_pos: Vector3,
	receiver_pos: Vector3,
	sender_tier: RadioTier,
	sender_on: bool,
	sender_ch: int,
	receiver_tier: RadioTier,
	receiver_on: bool,
	receiver_ch: int,
	exclude_rids: Array[RID] = []
) -> Dictionary:
	if NetworkManager.current_phase != NetworkManager.MatchPhase.IN_MATCH:
		if bool(GameConfig.match_settings.get("open_mic_pregame", true)):
			return {"connected": true, "mode": "PREGAME", "quality": 1.0}

	# Proximity check works regardless of radio power/channel
	var dist := sender_pos.distance_to(receiver_pos)
	if dist <= PROXIMITY_RANGE:
		var prox_q := clampf(1.0 - (dist / PROXIMITY_RANGE) * 0.45, 0.4, 1.0)
		return {"connected": true, "mode": "PROX", "quality": prox_q}

	if not bool(GameConfig.match_settings.get("radio_only_in_match", true)):
		return {"connected": true, "mode": "OPEN", "quality": 1.0}

	if not sender_on or not receiver_on:
		return {"connected": false, "mode": "OFF", "quality": 0.0}
	if sender_tier == RadioTier.NONE or receiver_tier == RadioTier.NONE:
		return {"connected": false, "mode": "NO_RADIO", "quality": 0.0}
	if sender_ch != receiver_ch:
		return {"connected": false, "mode": "CHANNEL_MISMATCH", "quality": 0.0}

	var max_range := minf(float(TIER_RANGES[sender_tier]), float(TIER_RANGES[receiver_tier]))
	if dist > max_range:
		return {"connected": false, "mode": "OUT_OF_RANGE", "quality": 0.0}

	var obstruction_penalty := _compute_obstruction_penalty(world, sender_pos + Vector3.UP * 1.4, receiver_pos + Vector3.UP * 1.4, exclude_rids)
	var dist_ratio := dist / maxf(max_range, 1.0)
	var quality := clampf(1.0 - (dist_ratio * 0.65) - obstruction_penalty, 0.0, 1.0)

	# Base stations and wired antennas resist terrain loss better than handheld HTs
	if sender_tier == RadioTier.BASE or receiver_tier == RadioTier.BASE:
		quality = clampf(quality + 0.18, 0.0, 1.0)
	elif sender_tier == RadioTier.MANPACK or receiver_tier == RadioTier.MANPACK:
		quality = clampf(quality + 0.08, 0.0, 1.0)

	if quality < 0.12:
		return {"connected": false, "mode": "LOST_COMMS", "quality": 0.0}

	return {"connected": true, "mode": "CH %d (%s)" % [sender_ch, RadioTier.keys()[sender_tier]], "quality": quality}

func _compute_obstruction_penalty(world: World3D, from_pos: Vector3, to_pos: Vector3, exclude_rids: Array[RID]) -> float:
	if world == null:
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.exclude = exclude_rids
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return 0.0
	# One terrain/building obstruction degrades rather than hard-kills; test midpoint for deep cover
	var mid := from_pos.lerp(to_pos, 0.5)
	var q2 := PhysicsRayQueryParameters3D.create(mid, to_pos)
	q2.exclude = exclude_rids
	var hit2 := world.direct_space_state.intersect_ray(q2)
	return 0.55 if not hit2.is_empty() else 0.28

func degrade_message(message: String, quality: float) -> String:
	if quality >= 0.72:
		return message
	var chars := message.split("")
	var drop_chance := clampf((0.72 - quality) * 1.15, 0.0, 0.75)
	for i in range(chars.size()):
		if chars[i] != " " and randf() < drop_chance:
			chars[i] = "•" if randf() < 0.6 else "#"
	var suffix := " [STATIC]" if quality >= 0.35 else " [BREAKUP]"
	return "".join(chars) + suffix

func transmit_message(
	world: World3D,
	sender_name: String,
	message: String,
	sender_pos: Vector3,
	receiver_pos: Vector3,
	sender_tier: RadioTier,
	sender_on: bool,
	sender_ch: int,
	receiver_tier: RadioTier,
	receiver_on: bool,
	receiver_ch: int,
	exclude_rids: Array[RID] = []
) -> bool:
	if message.strip_edges().is_empty():
		return false
	var link := evaluate_radio_link(
		world, sender_pos, receiver_pos,
		sender_tier, sender_on, sender_ch,
		receiver_tier, receiver_on, receiver_ch,
		exclude_rids
	)
	if not bool(link["connected"]):
		return false
	var q := float(link["quality"])
	var rendered := degrade_message(message.strip_edges(), q)
	emit_signal("comms_message", sender_name, rendered, str(link["mode"]), q)
	return true
