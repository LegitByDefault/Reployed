class_name DeployedFortificationSystem
extends Node3D

enum DigType { FOXHOLE, TRENCH_SEGMENT, BUNKER_BERM }

@export var shovel_stamina_cost: float = 22.0
@export var max_works_per_match: int = 48

var stamina: float = 100.0
var stamina_regen_per_sec: float = 14.0
var placed_works: Array[Node3D] = []

signal work_excavated(dig_type: DigType, pos: Vector3)

func _process(delta: float) -> void:
	stamina = minf(100.0, stamina + stamina_regen_per_sec * delta)

func excavate(world_pos: Vector3, yaw: float, dig_type: DigType = DigType.FOXHOLE) -> Node3D:
	if placed_works.size() >= max_works_per_match or stamina < shovel_stamina_cost:
		return null
	stamina -= shovel_stamina_cost

	var root := Node3D.new()
	root.global_position = Vector3(world_pos.x, 0.0, world_pos.z)
	root.rotation.y = yaw

	var parapet := StaticBody3D.new()
	var mesh_inst := MeshInstance3D.new()
	var shape_inst := CollisionShape3D.new()

	var box := BoxMesh.new()
	var shape := BoxShape3D.new()
	match dig_type:
		DigType.FOXHOLE:
			box.size = Vector3(2.8, 0.95, 0.75)
		DigType.TRENCH_SEGMENT:
			box.size = Vector3(5.5, 1.1, 0.85)
		DigType.BUNKER_BERM:
			box.size = Vector3(4.2, 1.45, 1.3)
	shape.size = box.size

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.27, 0.22, 0.16)
	mat.roughness = 0.95
	box.material = mat

	mesh_inst.mesh = box
	mesh_inst.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	shape_inst.shape = shape
	shape_inst.position = mesh_inst.position

	parapet.add_child(mesh_inst)
	parapet.add_child(shape_inst)
	root.add_child(parapet)
	add_child(root)
	placed_works.append(root)
	emit_signal("work_excavated", dig_type, root.global_position)
	return root
