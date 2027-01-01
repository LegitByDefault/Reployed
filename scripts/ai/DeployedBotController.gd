class_name DeployedBotController
extends CharacterBody3D

@export var patrol_radius: float = 35.0
@export var move_speed: float = 4.2
@export var arrive_threshold: float = 2.0
@export var bounty_cash: int = 250
@export var aggro_range: float = 42.0
@export var fire_interval: float = 0.85
@export var shot_damage: float = 14.0

@onready var limb_damage: LimbDamageComponent = $LimbDamageComponent
@onready var nav_agent: NavigationAgent3D = get_node_or_null("NavigationAgent3D")

var _origin: Vector3
var _dead := false
var _target: Vector3
var _speed_mult: float = 1.0
var _fire_timer: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

func _ready() -> void:
	_origin = global_position
	_pick_new_target()
	if limb_damage:
		limb_damage.movement_penalty_changed.connect(_on_limb_penalty)
		limb_damage.player_died.connect(_on_bot_died)

func apply_shot(damage: float, is_explosive: bool = false) -> void:
	if limb_damage and not _dead:
		limb_damage.apply_hit("torso", damage, is_explosive)

func _pick_new_target() -> void:
	var angle := randf() * TAU
	var dist := randf_range(6.0, patrol_radius)
	_target = _origin + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	if nav_agent:
		nav_agent.target_position = _target

func _find_nearest_player() -> DeployedPlayer:
	var best: DeployedPlayer = null
	var best_dist := aggro_range
	for node in get_tree().get_nodes_in_group("players"):
		if node is DeployedPlayer:
			var d := global_position.distance_to(node.global_position)
			if d < best_dist:
				best_dist = d
				best = node
	return best

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var enemy := _find_nearest_player()
	var move_goal := _target
	if enemy:
		move_goal = enemy.global_position
		_fire_timer -= delta
		if _fire_timer <= 0.0:
			_fire_timer = fire_interval
			_try_shoot_at(enemy)

	var next_pos := move_goal
	if nav_agent and not nav_agent.is_navigation_finished():
		nav_agent.target_position = move_goal
		next_pos = nav_agent.get_next_path_position()

	var to_target := next_pos - global_position
	to_target.y = 0.0
	if enemy == null and to_target.length() <= arrive_threshold:
		_pick_new_target()
		to_target = _target - global_position
		to_target.y = 0.0

	var dir := to_target.normalized() if to_target.length_squared() > 0.001 else Vector3.ZERO
	var spd := move_speed * _speed_mult
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if dir.length_squared() > 0.001:
		rotation.y = atan2(-dir.x, -dir.z)
	move_and_slide()

func _try_shoot_at(enemy: DeployedPlayer) -> void:
	var from := global_position + Vector3.UP * 1.4
	var to := enemy.global_position + Vector3.UP * 1.1
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.get("collider") != enemy or not enemy.limb_damage:
		return
	var zone := "left_knee" if randf() < 0.25 else "torso"
	enemy.limb_damage.apply_hit(zone, shot_damage, false)

func _on_limb_penalty(speed_mult: float, _can_sprint: bool) -> void:
	_speed_mult = speed_mult

func _on_bot_died() -> void:
	if _dead:
		return
	_dead = true
	var stash := get_node_or_null("/root/StashManager")
	if stash:
		stash.cash += bounty_cash
		stash.save_stash()
	queue_free()
