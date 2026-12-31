class_name DeployedBallisticsAndDestructibles
extends Node

signal ricochet_occurred(hit_pos: Vector3, bounce_dir: Vector3, surface_type: String, hit_stud: bool, speed_ratio: float)
signal bathtub_damaged(tub_id: String, hp_remaining: float, shattered: bool)
signal bathtub_shattered(tub_id: String, cause: String, position: Vector3)

enum SurfaceType {
	WOOD_WALL,
	ROCK,
	STEEL,
	CONCRETE,
	GLASS,
	DIRT,
	UNKNOWN
}

const STUD_SPACING_16_IN := 0.4064
const STUD_SPACING_24_IN := 0.6096
const STUD_WIDTH_M := 0.0381 # Standard 2x4 nominal thickness (~1.5 in)

@export var max_ricochets := 3
@export var wood_deflection_min_deg := 2.0
@export var wood_deflection_max_deg := 11.0
@export var hard_deflection_min_deg := 22.0
@export var hard_deflection_max_deg := 68.0
@export var bathtub_default_hp := 260.0
@export var bathtub_grenade_blast_radius := 3.25

# tub_id -> Dictionary { "hp": float, "max_hp": float, "shattered": bool, "position": Vector3, "node": Node }
var _bathtubs: Dictionary = {}


func register_bathtub(tub_id: String, node: Node, position: Vector3, max_hp: float = bathtub_default_hp) -> void:
	if tub_id.is_empty():
		return
	_bathtubs[tub_id] = {
		"hp": max_hp,
		"max_hp": max_hp,
		"shattered": false,
		"position": position,
		"node": node
	}


func is_bathtub_intact(tub_id: String) -> bool:
	if not _bathtubs.has(tub_id):
		return false
	return not bool(_bathtubs[tub_id].get("shattered", true))


func apply_grenade_to_bathtub(tub_id: String, grenade_pos: Vector3, cause: String = "grenade") -> bool:
	if not _bathtubs.has(tub_id):
		return false
	var tub: Dictionary = _bathtubs[tub_id]
	var tub_pos: Vector3 = tub.get("position", grenade_pos)
	if grenade_pos.distance_to(tub_pos) > bathtub_grenade_blast_radius:
		return false
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		rpc_id(1, "rpc_server_shatter_bathtub", tub_id, cause, grenade_pos)
		return true
	_shatter_bathtub_authority(tub_id, cause, grenade_pos)
	return true


@rpc("any_peer", "call_local", "reliable")
func rpc_server_shatter_bathtub(tub_id: String, cause: String, grenade_pos: Vector3) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	_shatter_bathtub_authority(tub_id, cause, grenade_pos)
	if multiplayer.has_multiplayer_peer():
		rpc("rpc_client_shatter_bathtub", tub_id, cause, grenade_pos)


@rpc("authority", "call_remote", "reliable")
func rpc_client_shatter_bathtub(tub_id: String, cause: String, grenade_pos: Vector3) -> void:
	_shatter_bathtub_authority(tub_id, cause, grenade_pos)


func _shatter_bathtub_authority(tub_id: String, cause: String, pos: Vector3) -> void:
	if not _bathtubs.has(tub_id):
		return
	var tub: Dictionary = _bathtubs[tub_id]
	if bool(tub.get("shattered", false)):
		return
	tub["hp"] = 0.0
	tub["shattered"] = true
	_bathtubs[tub_id] = tub

	var node: Node = tub.get("node")
	if is_instance_valid(node):
		node.set_meta("bullet_protection", 0.0)
		node.set_meta("shattered", true)
		if node.has_method("on_bathtub_shattered"):
			node.call("on_bathtub_shattered", cause, pos)

	emit_signal("bathtub_damaged", tub_id, 0.0, true)
	emit_signal("bathtub_shattered", tub_id, cause, pos)


func trace_bullet(
	origin: Vector3,
	direction: Vector3,
	max_distance: float = 450.0,
	damage: float = 34.0,
	penetration_power: float = 1.0,
	exclude_rids: Array[RID] = []
) -> Dictionary:
	var world := get_world_3d()
	if world == null:
		return {"hit": false}
	var space := world.direct_space_state
	if space == null:
		return {"hit": false}

	var cur_origin := origin
	var cur_dir := direction.normalized()
	var remaining_dist := max_distance
	var cur_damage := damage
	var cur_pen := penetration_power
	var excluded := exclude_rids.duplicate()
	var bounces := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() ^ hash(origin))

	while remaining_dist > 0.05 and cur_damage > 0.5:
		var query := PhysicsRayQueryParameters3D.create(cur_origin, cur_origin + cur_dir * remaining_dist)
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break

		var collider: Object = hit.get("collider")
		var hit_pos: Vector3 = hit.get("position", cur_origin)
		var normal: Vector3 = (hit.get("normal", Vector3.UP) as Vector3).normalized()
		var traveled := cur_origin.distance_to(hit_pos)
		remaining_dist = maxf(0.0, remaining_dist - traveled)

		var surface := _classify_surface(collider)
		var tub_id := _extract_bathtub_id(collider)
		var hit_stud := false

		if not tub_id.is_empty():
			var tub_res := _resolve_bathtub_bullet(tub_id, cur_damage, cur_pen)
			if tub_res.get("absorbed", false):
				emit_signal("bathtub_damaged", tub_id, float(tub_res.get("hp", 0.0)), false)
				return {
					"hit": true,
					"position": hit_pos,
					"normal": normal,
					"collider": collider,
					"surface": "bathtub",
					"absorbed": true,
					"damage_dealt": 0.0
				}
			cur_damage = float(tub_res.get("damage_out", cur_damage))
			cur_pen = float(tub_res.get("pen_out", cur_pen))

		if surface == SurfaceType.WOOD_WALL:
			hit_stud = _is_hitting_wall_stud(collider, hit_pos)
			if hit_stud:
				cur_pen *= 0.55
				cur_damage *= 0.72
			else:
				cur_pen *= 0.85
				cur_damage *= 0.90

		var incident_cos := clampf(-cur_dir.dot(normal), 0.0, 1.0)
		var impact_angle_deg := rad_to_deg(acos(incident_cos))
		var should_ricochet := bounces < max_ricochets and _rolls_ricochet(surface, hit_stud, impact_angle_deg, cur_pen, rng)

		if should_ricochet:
			bounces += 1
			var bounce_dir := _compute_ricochet_direction(cur_dir, normal, surface, hit_stud, rng)
			var speed_ratio := _ricochet_energy_ratio(surface, hit_stud)
			cur_damage *= speed_ratio
			cur_pen *= speed_ratio * 0.85
			cur_origin = hit_pos + bounce_dir * 0.03
			cur_dir = bounce_dir
			emit_signal("ricochet_occurred", hit_pos, bounce_dir, _surface_name(surface), hit_stud, speed_ratio)
			continue

		return {
			"hit": true,
			"position": hit_pos,
			"normal": normal,
			"collider": collider,
			"surface": _surface_name(surface),
			"hit_stud": hit_stud,
			"bounces": bounces,
			"damage_dealt": cur_damage,
			"absorbed": false
		}

	return {"hit": false}


func _resolve_bathtub_bullet(tub_id: String, damage: float, pen: float) -> Dictionary:
	if not _bathtubs.has(tub_id):
		return {"absorbed": false, "damage_out": damage, "pen_out": pen}
	var tub: Dictionary = _bathtubs[tub_id]
	if bool(tub.get("shattered", false)):
		# Shattered tub offers zero bullet protection.
		return {"absorbed": false, "damage_out": damage, "pen_out": pen}

	var hp := float(tub.get("hp", bathtub_default_hp))
	var absorbed_dmg := minf(hp, damage * 0.85)
	hp = maxf(0.0, hp - absorbed_dmg)
	tub["hp"] = hp
	_bathtubs[tub_id] = tub

	# Heavy armor-piercing rounds can still punch through an intact tub with reduced damage.
	if pen >= 1.85 and hp > 0.0:
		return {"absorbed": false, "damage_out": damage * 0.35, "pen_out": pen * 0.5, "hp": hp}
	return {"absorbed": true, "damage_out": 0.0, "pen_out": 0.0, "hp": hp}


func _is_hitting_wall_stud(collider: Object, hit_pos: Vector3) -> bool:
	if collider == null or not (collider is Node3D):
		return false
	var node := collider as Node3D
	var spacing := STUD_SPACING_16_IN
	if node.has_meta("stud_spacing_m"):
		spacing = maxf(0.1, float(node.get_meta("stud_spacing_m")))
	var local_pos := node.to_local(hit_pos)
	var offset_from_origin := absf(local_pos.x)
	var nearest_stud := roundf(offset_from_origin / spacing) * spacing
	return absf(offset_from_origin - nearest_stud) <= (STUD_WIDTH_M * 0.5)


func _rolls_ricochet(surface: SurfaceType, hit_stud: bool, angle_deg: float, pen: float, rng: RandomNumberGenerator) -> bool:
	var grazing_factor := clampf(angle_deg / 90.0, 0.0, 1.0)
	match surface:
		SurfaceType.WOOD_WALL:
			if hit_stud:
				return rng.randf() < (0.18 + grazing_factor * 0.32)
			return rng.randf() < (0.04 + grazing_factor * 0.12)
		SurfaceType.ROCK, SurfaceType.CONCRETE:
			return rng.randf() < clampf((0.15 + grazing_factor * 0.65) / maxf(0.6, pen), 0.05, 0.85)
		SurfaceType.STEEL:
			return rng.randf() < clampf((0.25 + grazing_factor * 0.65) / maxf(0.8, pen), 0.10, 0.92)
		_:
			return false


func _compute_ricochet_direction(
	incoming_dir: Vector3,
	normal: Vector3,
	surface: SurfaceType,
	hit_stud: bool,
	rng: RandomNumberGenerator
) -> Vector3:
	var reflected := incoming_dir.bounce(normal).normalized()
	var min_deg := hard_deflection_min_deg
	var max_deg := hard_deflection_max_deg

	if surface == SurfaceType.WOOD_WALL:
		# Shallow deflection margin in framing wood / studs compared to hard surfaces.
		min_deg = wood_deflection_min_deg if hit_stud else 1.0
		max_deg = wood_deflection_max_deg if hit_stud else 6.0

	var yaw := deg_to_rad(rng.randf_range(-max_deg, max_deg))
	var pitch := deg_to_rad(rng.randf_range(-min_deg, min_deg))
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var deflected := (basis * reflected).normalized()
	if deflected.dot(normal) < 0.05:
		deflected = (deflected + normal * 0.35).normalized()
	return deflected


func _ricochet_energy_ratio(surface: SurfaceType, hit_stud: bool) -> float:
	match surface:
		SurfaceType.WOOD_WALL:
			return 0.55 if hit_stud else 0.72
		SurfaceType.STEEL:
			return 0.78
		SurfaceType.ROCK, SurfaceType.CONCRETE:
			return 0.66
		_:
			return 0.5


func _extract_bathtub_id(collider: Object) -> String:
	if collider == null or not collider.has_meta("bathtub_id"):
		return ""
	return str(collider.get_meta("bathtub_id"))


func _classify_surface(collider: Object) -> SurfaceType:
	if collider == null:
		return SurfaceType.UNKNOWN
	if collider.has_meta("surface_type"):
		match str(collider.get_meta("surface_type")).to_lower():
			"wood", "wood_wall", "stud_wall":
				return SurfaceType.WOOD_WALL
			"rock", "stone":
				return SurfaceType.ROCK
			"steel", "metal", "armor":
				return SurfaceType.STEEL
			"concrete":
				return SurfaceType.CONCRETE
			"glass":
				return SurfaceType.GLASS
			"dirt", "mud", "sand", "snow":
				return SurfaceType.DIRT
	if collider is Node:
		var n := collider as Node
		if n.is_in_group("wood_wall"):
			return SurfaceType.WOOD_WALL
		if n.is_in_group("steel"):
			return SurfaceType.STEEL
		if n.is_in_group("concrete"):
			return SurfaceType.CONCRETE
		if n.is_in_group("rock"):
			return SurfaceType.ROCK
	return SurfaceType.UNKNOWN


func _surface_name(surface: SurfaceType) -> String:
	match surface:
		SurfaceType.WOOD_WALL:
			return "wood_wall"
		SurfaceType.ROCK:
			return "rock"
		SurfaceType.STEEL:
			return "steel"
		SurfaceType.CONCRETE:
			return "concrete"
		SurfaceType.GLASS:
			return "glass"
		SurfaceType.DIRT:
			return "dirt"
		_:
			return "unknown"
