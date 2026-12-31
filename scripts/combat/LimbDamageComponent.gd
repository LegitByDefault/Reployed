class_name LimbDamageComponent
extends Node

signal movement_penalty_changed(speed_multiplier: float, can_sprint: bool)
signal limb_severed(zone_name: String)
signal player_died()

var health: float = 100.0
var hit_counts := {
    "head": 0, "torso": 0,
    "left_knee": 0, "right_knee": 0,
    "left_arm": 0, "right_arm": 0
}
var severed_limbs: Array[String] = []

func apply_hit(zone: String, raw_damage: float, is_explosive: bool = false) -> void:
    var dmg := raw_damage * GameConfig.dev_settings["global_damage_mult"]
    if zone == "head":
        dmg *= 2.2
    health -= dmg
    if hit_counts.has(zone):
        hit_counts[zone] += 1

    _evaluate_limb_state(zone, dmg, is_explosive)

    if health <= 0.0:
        emit_signal("player_died")

func _evaluate_limb_state(zone: String, dmg: float, is_explosive: bool) -> void:
    if zone in ["left_knee", "right_knee"]:
        var hits: int = hit_counts[zone]
        if hits == 1:
            # First hit weakens movement
            emit_signal("movement_penalty_changed", 0.70, true)
        elif hits >= GameConfig.dev_settings["knee_cripple_hits"]:
            # Second hit cripples leg from the knee down
            emit_signal("movement_penalty_changed", 0.30, false)

    var allow_gore: bool = GameConfig.dev_settings["limb_dismemberment_enabled"]
    var threshold: float = GameConfig.dev_settings["dismember_damage_threshold"]
    if allow_gore and (is_explosive or dmg >= threshold) and zone in ["left_arm", "right_arm", "left_knee", "right_knee"]:
        if zone not in severed_limbs:
            severed_limbs.append(zone)
            emit_signal("limb_severed", zone)
