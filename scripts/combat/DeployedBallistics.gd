class_name DeployedBallistics
extends Node

# Material penetration/ricochet multipliers
const MATERIAL_TABLE := {
	"rock":  { "penetration": 0.05, "ricochet_angle_deg": 42.0, "sound": "impact_rock" },
	"steel": { "penetration": 0.12, "ricochet_angle_deg": 48.0, "sound": "impact_steel" },
	"studs": { "penetration": 0.45, "ricochet_angle_deg": 18.0, "sound": "impact_wood" },
	"trees": { "penetration": 0.35, "ricochet_angle_deg": 22.0, "sound": "impact_wood" },
	"earth": { "penetration": 0.18, "ricochet_angle_deg": 10.0, "sound": "impact_dirt" },
}

signal impact_resolved(hit_pos: Vector3, normal: Vector3, did_ricochet: bool, did_penetrate: bool, sound_tag: String)
signal mine_planted(mine_id: String, position: Vector3, soil_tell_radius_m: float)

func resolve_impact(hit_pos: Vector3, surface_normal: Vector3, incoming_dir: Vector3, material_key: String, caliber_pen_power: float) -> Dictionary:
	var props: Dictionary = MATERIAL_TABLE.get(material_key, MATERIAL_TABLE["earth"])
	var dir_n := incoming_dir.normalized()
	var norm_n := surface_normal.normalized()
	# Angle between incoming ray and surface plane
	var graze_dot := absf(dir_n.dot(norm_n))
	var incidence_deg := rad_to_deg(acos(clampf(graze_dot, 0.0, 1.0)))
	var graze_angle_from_surface := 90.0 - incidence_deg

	var did_ricochet := graze_angle_from_surface <= float(props["ricochet_angle_deg"]) and caliber_pen_power < 0.9
	var did_penetrate := not did_ricochet and (caliber_pen_power * float(props["penetration"])) >= 0.15

	impact_resolved.emit(hit_pos, norm_n, did_ricochet, did_penetrate, str(props["sound"]))

	return {
		"ricochet": did_ricochet,
		"penetrate": did_penetrate,
		"exit_dir": dir_n.bounce(norm_n) if did_ricochet else dir_n,
		"sound": str(props["sound"]),
		"remaining_power": caliber_pen_power * (0.6 if did_ricochet else float(props["penetration"])),
	}

func compute_mine_placement(world_pos: Vector3, mine_type: String = "anti_personnel") -> Dictionary:
	var mine_id := "mine_%d_%d" % [Time.get_ticks_msec(), randi() % 9999]
	var tell_radius := 0.55 if mine_type == "anti_personnel" else 0.95
	mine_planted.emit(mine_id, world_pos, tell_radius)
	return {
		"id": mine_id,
		"type": mine_type,
		"position": world_pos,
		"disturbed_soil_decal": true,
		"tell_radius_m": tell_radius,
		"armed": true,
	}
