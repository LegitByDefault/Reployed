class_name DeployedLimbBridge
extends Node

static func apply_ballistic_hit(limb_node: DeployedLimbDamage, hit_zone: String, base_damage: float, armor_pen: float = 1.0) -> Dictionary:
	if limb_node == null:
		return {"applied": false}
	var zone := hit_zone.to_lower()
	var mult := 1.0
	match zone:
		"head":
			mult = 1.65 * clampf(armor_pen, 0.5, 1.5)
		"knee", "knees":
			mult = 1.15
		_:
			mult = 1.0 * clampf(armor_pen, 0.4, 1.35)
	var final_dmg := base_damage * mult
	limb_node.apply_hit(zone, final_dmg)
	return {
		"applied": true,
		"zone": zone,
		"damage": final_dmg,
		"speed_mult": limb_node.get_mobility_multiplier(),
		"dead": limb_node.is_dead()
	}
