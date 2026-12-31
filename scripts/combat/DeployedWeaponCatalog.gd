class_name DeployedWeaponCatalog
extends Node

const WEAPONS := {
	"m16a4": { "class": "rifle", "caliber": "5.56x45", "pen_power": 0.68, "audible_m": 950.0, "suppressed_mult": 0.28 },
	"ar15_carbine": { "class": "rifle", "caliber": "5.56x45", "pen_power": 0.66, "audible_m": 900.0, "suppressed_mult": 0.28 },
	"ak47": { "class": "rifle", "caliber": "7.62x39", "pen_power": 0.76, "audible_m": 1050.0, "suppressed_mult": 0.32 },
	"hunting_308": { "class": "sniper", "caliber": "7.62x51", "pen_power": 0.92, "audible_m": 1500.0, "suppressed_mult": 0.38 },
	"pistol_9mm": { "class": "sidearm", "caliber": "9x19", "pen_power": 0.32, "audible_m": 420.0, "suppressed_mult": 0.22 },
	"smg_45": { "class": "smg", "caliber": ".45ACP", "pen_power": 0.40, "audible_m": 520.0, "suppressed_mult": 0.24 },
	"lmg_249": { "class": "mg", "caliber": "5.56x45", "pen_power": 0.74, "audible_m": 1250.0, "suppressed_mult": 0.35 },
	"flintlock_musket": { "class": "blackpowder", "caliber": ".69_ball", "pen_power": 0.58, "audible_m": 1150.0, "suppressed_mult": 1.0 },
	"rpg7": { "class": "launcher", "caliber": "85mm_HEAT", "pen_power": 1.0, "audible_m": 1800.0, "suppressed_mult": 1.0 },
	"artillery_beacon": { "class": "support", "caliber": "155mm_HE", "pen_power": 1.0, "audible_m": 3200.0, "suppressed_mult": 1.0 },
}

func get_weapon_spec(weapon_id: String) -> Dictionary:
	return WEAPONS.get(weapon_id, WEAPONS["ar15_carbine"]).duplicate(true)

func compute_shot_audible_radius(weapon_id: String, is_suppressed: bool) -> float:
	var spec := get_weapon_spec(weapon_id)
	var base_m := float(spec.get("audible_m", 800.0))
	if not is_suppressed:
		return base_m
	return base_m * float(spec.get("suppressed_mult", 0.3))
