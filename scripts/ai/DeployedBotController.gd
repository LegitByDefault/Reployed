class_name DeployedBotController
extends CharacterBody3D

@export var patrol_radius: float = 35.0
@export var move_speed: float = 4.2
@export var arrive_threshold: float = 2.0
@export var bounty_cash: int = 250

@onready var limb_damage: LimbDamageComponent = $LimbDamageComponent

var _origin: Vector3
var _target: Vector3
var _speed_mult: float = 1.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

func _ready() -> void:
	_origin = global_position
	_pick_new_target()
	if limb_damage:
		limb_damage.movement_penalty_changed.connect(_on_limb_penalty)
		limb_damage.player_died.connect(_on_bot_died)

func _pick_new_target() -> void:
	var angle := randf() * TAU
	var dist := randf_range(6.0, patrol_radius)
	_target = _origin + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var to_target := _target - global_position
	to_target.y = 0.0
	if to_target.length() <= arrive_threshold:
		_pick_new_target()
		to_target = _target - global_position
		to_target.y = 0.0

	var dir := to_target.normalized()
	var spd := move_speed * _speed_mult
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if dir.length_squared() > 0.001:
		rotation.y = atan2(-dir.x, -dir.z)
	move_and_slide()

func _on_limb_penalty(speed_mult: float, _can_sprint: bool) -> void:
	_speed_mult = speed_mult

func _on_bot_died() -> void:
	var stash := get_node_or_null("/root/StashManager")
	if stash:
		stash.cash += bounty_cash
		stash.save_stash()
	queue_free()
