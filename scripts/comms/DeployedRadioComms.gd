class_name DeployedRadioComms
extends Node

enum RadioTier { HT = 1, MANPACK = 2, BASE = 3 }

const TIER_RANGE := {
	RadioTier.HT: 120.0,
	RadioTier.MANPACK: 420.0,
	RadioTier.BASE: 1200.0
}
const PROXIMITY_RANGE := 28.0

@export var active_tier: RadioTier = RadioTier.HT
@export var channel: int = 1

func evaluate_link(distance: float, same_channel: bool, terrain_blocked: bool, other_tier: RadioTier) -> Dictionary:
	if distance <= PROXIMITY_RANGE:
		return {"mode": "PROXIMITY", "clarity": clampf(1.0 - (distance / PROXIMITY_RANGE) * 0.35, 0.4, 1.0), "static": 0.0}
	if not same_channel:
		return {"mode": "NONE", "clarity": 0.0, "static": 1.0}
	var max_range := minf(float(TIER_RANGE.get(active_tier, 120.0)), float(TIER_RANGE.get(other_tier, 120.0)))
	if terrain_blocked:
		max_range *= 0.45
	if distance > max_range:
		return {"mode": "OUT_OF_RANGE", "clarity": 0.0, "static": 1.0}
	var ratio := distance / max_range
	var clarity := clampf(1.0 - (ratio * ratio) - (0.2 if terrain_blocked else 0.0), 0.1, 1.0)
	return {
		"mode": "RADIO",
		"clarity": clarity,
		"static": clampf(1.0 - clarity, 0.0, 0.9)
	}
