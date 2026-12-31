class_name DeployedWeaponTuning
extends RefCounted

const GLOBAL_DAMAGE_MULT := 1.0
const GLOBAL_SPREAD_MULT := 1.0
const HEADSHOT_MULT := 2.2
const TORSO_MULT := 1.0
const KNEE_MULT := 0.65

static func scale_damage(base_damage: float, limb: String) -> float:
	var limb_mult := TORSO_MULT
	match limb:
		"head":
			limb_mult = HEADSHOT_MULT
		"knee", "knees":
			limb_mult = KNEE_MULT
	return base_damage * GLOBAL_DAMAGE_MULT * limb_mult

static func scale_spread(base_spread: float, is_ads: bool, is_moving: bool) -> float:
	var s := base_spread * GLOBAL_SPREAD_MULT
	if is_ads:
		s *= 0.45
	if is_moving:
		s *= 1.35
	return s
