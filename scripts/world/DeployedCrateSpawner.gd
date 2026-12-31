class_name DeployedCrateSpawner
extends Node3D

@export var crate_scene: PackedScene
@export var drop_altitude: float = 140.0
@export var crate_cost: int = 750
@export var max_crates_per_deploy: int = 2

func deploy_paid_crates(target_pos: Vector3, count: int, wind_vector: Vector3, stash: Node) -> Array[Node]:
	var spawned: Array[Node] = []
	if crate_scene == null or stash == null:
		return spawned

	var clamped := mini(maxi(count, 0), max_crates_per_deploy)
	for i in range(clamped):
		if int(stash.cash) < crate_cost:
			break
		stash.cash -= crate_cost
		var crate := crate_scene.instantiate()
		add_child(crate)
		var jitter := Vector3(randf_range(-8.0, 8.0), i * 14.0, randf_range(-8.0, 8.0))
		crate.global_position = Vector3(target_pos.x, drop_altitude, target_pos.z) + jitter
		if "wind_vector" in crate:
			crate.wind_vector = wind_vector + Vector3(randf_range(-1.2, 1.2), 0.0, randf_range(-1.2, 1.2))
		spawned.append(crate)

	if clamped > 0:
		stash.save_stash()
	return spawned
