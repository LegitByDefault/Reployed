class_name DeployedPlayer
extends CharacterBody3D

@export var base_speed: float = 5.5
@export var sprint_speed: float = 8.5
@export var jump_velocity: float = 4.8
@export var mouse_sensitivity: float = 0.003

@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var interact_ray: RayCast3D = $CameraPivot/Camera3D/InteractRay
@onready var carry_system: CarrySystem = $CarrySystem
@onready var limb_damage: LimbDamageComponent = $LimbDamageComponent

var is_tpp: bool = true
var carry_speed_mult: float = 1.0
var limb_speed_mult: float = 1.0
var can_sprint: bool = true
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

func _ready() -> void:
	carry_system.carry_state_changed.connect(_on_carry_changed)
	limb_damage.movement_penalty_changed.connect(_on_limb_changed)
	_update_camera_mode()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera_pivot.rotate_x(-event.relative.y * mouse_sensitivity)
		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x, -1.2, 1.2)
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_V:
			is_tpp = not is_tpp
			_update_camera_mode()
		elif event.keycode == KEY_E:
			_try_interact()
		elif event.keycode == KEY_ESCAPE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _update_camera_mode() -> void:
	if is_tpp:
		camera.position = Vector3(0.6, 0.4, 3.2)
	else:
		camera.position = Vector3(0.0, 0.0, 0.0)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_key_pressed(KEY_SPACE) and is_on_floor():
		velocity.y = jump_velocity

	var input_dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W): input_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S): input_dir.y += 1.0
	if Input.is_key_pressed(KEY_A): input_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D): input_dir.x += 1.0
	input_dir = input_dir.normalized()

	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var sprinting := Input.is_key_pressed(KEY_SHIFT) and can_sprint and carry_system.can_fire_two_handed()
	var speed := (sprint_speed if sprinting else base_speed) * carry_speed_mult * limb_speed_mult

	if direction:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()

func _try_interact() -> void:
	if interact_ray.is_colliding():
		var collider := interact_ray.get_collider()
		if collider and collider.has_method("on_interact"):
			collider.on_interact(self)

func _on_carry_changed(speed_mult: float, _left_busy: bool, _right_busy: bool) -> void:
	carry_speed_mult = speed_mult

func _on_limb_changed(speed_mult: float, sprint_allowed: bool) -> void:
	limb_speed_mult = speed_mult
	can_sprint = sprint_allowed
