class_name DeployedWeaponController
extends Node

@export var damage: float = 28.0
@export var max_range: float = 140.0
@export var fire_cooldown: float = 0.14

var _cooldown_left: float = 0.0

func _process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left -= delta

func try_fire(player: DeployedPlayer) -> bool:
	if _cooldown_left > 0.0:
		return false
	if player == null or player.carry_system == null:
		return false
	if not player.carry_system.can_fire_two_handed():
		return false

	_cooldown_left = fire_cooldown
	var cam := player.camera
	if cam == null:
		return false

	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * max_range
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.exclude = [player.get_rid()]

	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true

	var collider: Object = hit.get("collider")
	if collider and collider.has_method("apply_shot"):
		collider.apply_shot(damage, false)
	elif collider and collider.has_method("apply_hit"):
		collider.apply_hit("torso", damage, false)

	return true
