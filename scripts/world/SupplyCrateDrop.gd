class_name SupplyCrateDrop
extends RigidBody3D

@export var max_capacity_weight: float = 25.0
@export var parachute_drag: float = 4.5
var contents: Array[Dictionary] = []
var wind_vector: Vector3 = Vector3(3.2, 0.0, -1.8) # Host configures wind strength/direction
var is_landed: bool = false

func _physics_process(delta: float) -> void:
    if is_landed:
        return
    # Slow descent under parachute + apply wind drift
    linear_velocity.y = maxf(linear_velocity.y, -parachute_drag)
    linear_velocity.x = lerpf(linear_velocity.x, wind_vector.x, delta * 0.6)
    linear_velocity.z = lerpf(linear_velocity.z, wind_vector.z, delta * 0.6)

func _on_body_entered(_body: Node) -> void:
    if not is_landed:
        is_landed = true
        freeze = true
        # Trigger smoke flare / crate unlock here
