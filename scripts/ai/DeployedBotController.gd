class_name DeployedBotController
extends CharacterBody3D

@export var patrol_radius: float = 35.0
@export var move_speed: float = 4.2
@export var arrive_threshold: float = 2.0
@export var bounty_cash: int = 250
@export var aggro_range: float = 42.0
@export var fire_interval: float = 0.85
@export var shot_damage: float = 14.0
@export var view_half_angle_deg: float = 60.0
@export var gunshot_hearing_range: float = 120.0
@export var footstep_hearing_range: float = 12.0

@onready var limb_damage: LimbDamageComponent = $LimbDamageComponent
@onready var nav_agent: NavigationAgent3D = get_node_or_null("NavigationAgent3D")

var alerted := false
var _origin: Vector3
var _dead := false
var _target: Vector3
var _speed_mult: float = 1.0
var _fire_timer: float = 0.0
var _seen_for := 0.0
var _lead := Vector3.ZERO
var _has_lead := false
var _ammo := {}
var _gun: AudioStreamPlayer3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

func _ready() -> void:
	_origin = global_position
	_pick_new_target()
	_gun = AudioStreamPlayer3D.new()
	_gun.stream = _make_bang()
	_gun.unit_size = 20.0
	add_child(_gun)
	if limb_damage:
		limb_damage.movement_penalty_changed.connect(_on_limb_penalty)
		limb_damage.player_died.connect(_on_bot_died)

func _make_bang() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(4410)
	for i in data.size():
		var fade := 1.0 - float(i) / float(data.size())
		data[i] = int(randf_range(-127.0, 127.0) * fade * fade) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.data = data
	return wav

func apply_shot(damage: float, is_explosive: bool = false) -> void:
	if limb_damage and not _dead:
		alerted = true
		limb_damage.apply_hit("torso", damage, is_explosive)

func _pick_new_target() -> void:
	var angle := randf() * TAU
	var dist := randf_range(6.0, patrol_radius)
	_target = _origin + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	if nav_agent:
		nav_agent.target_position = _target

func _can_see(player: DeployedPlayer) -> bool:
	var to := player.global_position - global_position
	var distance := to.length()
	if distance > aggro_range:
		return false
	to.y = 0.0
	if not alerted and distance > 3.0 and (-global_basis.z).angle_to(to) > deg_to_rad(view_half_angle_deg):
		return false
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.4, player.global_position + Vector3.UP * 1.1)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider") == player

## Returns a visible player, and remembers where noises came from.
func _sense(delta: float) -> DeployedPlayer:
	var seen: DeployedPlayer = null
	for node in get_tree().get_nodes_in_group("players"):
		if not node is DeployedPlayer:
			continue
		var player: DeployedPlayer = node
		var distance := global_position.distance_to(player.global_position)
		var ammo: int = player.weapon_controller.ammo_in_mag if player.weapon_controller else 0
		var fired: bool = ammo < int(_ammo.get(player.get_instance_id(), ammo))
		_ammo[player.get_instance_id()] = ammo
		var running := Vector2(player.velocity.x, player.velocity.z).length() > 3.0
		if (fired and distance < gunshot_hearing_range) or (running and distance < footstep_hearing_range):
			_lead = player.global_position
			_has_lead = true
			if fired:
				alerted = true
		if _can_see(player):
			seen = player
	_seen_for = _seen_for + delta if seen else 0.0
	if _seen_for > 0.8:
		alerted = true
	if seen and alerted:
		_lead = seen.global_position
		_has_lead = true
		return seen
	return null

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var enemy := _sense(delta)
	if enemy:
		_fire_timer -= delta
		if _fire_timer <= 0.0:
			_fire_timer = fire_interval
			_try_shoot_at(enemy)

	var move_goal := _lead if _has_lead else _target
	var next_pos := move_goal
	if nav_agent and not nav_agent.is_navigation_finished():
		nav_agent.target_position = move_goal
		next_pos = nav_agent.get_next_path_position()

	var to_target := next_pos - global_position
	to_target.y = 0.0
	if enemy == null and to_target.length() <= arrive_threshold:
		if _has_lead:
			_has_lead = false
		else:
			_pick_new_target()

	var dir := to_target.normalized() if to_target.length() > 0.5 else Vector3.ZERO
	var spd := move_speed * _speed_mult
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if dir.length_squared() > 0.001:
		rotation.y = atan2(-dir.x, -dir.z)
	move_and_slide()

func _try_shoot_at(enemy: DeployedPlayer) -> void:
	_gun.play()
	if enemy.limb_damage and randf() < 0.6:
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
