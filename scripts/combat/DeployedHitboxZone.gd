class_name DeployedHitboxZone
extends Area3D

@export var zone_name: String = "torso"
@export var limb_component_path: NodePath

func apply_shot(damage: float, is_explosive: bool = false) -> void:
	var limb_comp := get_node_or_null(limb_component_path) as LimbDamageComponent
	if limb_comp:
		limb_comp.apply_hit(zone_name, damage, is_explosive)
