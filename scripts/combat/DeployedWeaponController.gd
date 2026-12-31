class_name DeployedWeaponController
extends Node

@export var damage: float = 28.0
@export var max_range: float = 140.0
@export var fire_cooldown: float = 0.14
@export var magazine_size: int = 30
@export var reload_time: float = 1.8
@export var base_spread: float = 0.012

signal ammo_changed(mag: int, reserve: int, reloading: bool)
signal shot_fired(hit_point: Vector3, hit_zone: String)

var ammo_in_mag: int = 30
var reserve_ammo: int = 90
var is_reloading: bool = false

var _cooldown_left: float = 0.0
var _reload_left: float = 0.0

func _ready() -> void:
	ammo_in_mag = magazine_size
	emit_signal("ammo_changed", ammo_in_mag, reserve_ammo, false)

func _process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left -= delta
	if is_reloading:
		_reload_left -= delta
		if _reload_left <= 0.0:
			var needed := magazine_size - ammo_in_mag
			var load_count := mini(needed, reserve_ammo)
			ammo_in_mag += load_count
			reserve_ammo -= load_count
			is_reloading = false
			emit_signal("ammo_changed", ammo_in_mag, reserve_ammo, false)

func start_reload() -> void:
	if is_reloading or ammo_in_mag >= magazine_size or reserve_ammo <= 0:
		return
	is_reloading = true
	_reload_left = reload_time
	emit_signal("ammo_changed", ammo_in_mag, reserve_ammo, true)

func try_fire(player: DeployedPlayer) -> bool:
	if is_reloading or _cooldown_left > 0.0 or ammo_in_mag <= 0:
		if ammo_in_mag <= 0:
			start_reload()
		return false
	if player == null or player.carry_system == null:
		return false
	if not player.carry_system.can_fire_two_handed():
		return false

	_cooldown_left = fire_cooldown
	ammo_in_mag -= 1
	emit_signal("ammo_changed", ammo_in_mag, reserve_ammo, false)

	var cam := player.camera
	if cam == null:
		return false

	var dir := -cam.global_transform.basis.z
	dir = (dir + Vector3(
		randf_range(-base_spread, base_spread),
		randf_range(-base_spread, base_spread),
		randf_range(-base_spread, base_spread)
	)).normalized()

	var from := cam.global_position
	var to := from + dir * max_range
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.exclude = [player.get_rid()]

	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	var hit_pos: Vector3 = hit.get("position", to)
	var hit_zone := "none"

	if not hit.is_empty():
		var collider: Object = hit.get("collider")
		if collider and collider.has_method("apply_shot"):
			collider.apply_shot(damage, false)
			hit_zone = str(collider.get("zone_name")) if "zone_name" in collider else "limb"
		elif collider and collider.has_method("apply_hit"):
			collider.apply_hit("torso", damage, false)
			hit_zone = "torso"

	emit_signal("shot_fired", hit_pos, hit_zone)
	return true
