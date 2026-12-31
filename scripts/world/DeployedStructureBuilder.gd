class_name DeployedStructureBuilder
extends Node3D

func build_compound_layout() -> void:
	_build_hut("Hut_North", Vector3(-18, 0, -24), Color(0.36, 0.27, 0.19))
	_build_hut("Hut_East", Vector3(32, 0, -14), Color(0.32, 0.25, 0.18))
	_build_bunker("Bunker_Command", Vector3(0, 0, -68))
	_build_radio_tower("Relay_Tower", Vector3(14, 0, -64))

func _build_hut(node_name: String, origin: Vector3, wood_color: Color) -> void:
	var hut := Node3D.new()
	hut.name = node_name
	hut.position = origin

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = wood_color
	wall_mat.roughness = 0.9

	var floor_box := _make_box(Vector3(7.0, 0.3, 6.0), Vector3(0, 0.15, 0), wall_mat)
	var back_wall := _make_box(Vector3(7.0, 2.8, 0.35), Vector3(0, 1.55, -2.85), wall_mat)
	var left_wall := _make_box(Vector3(0.35, 2.8, 6.0), Vector3(-3.35, 1.55, 0), wall_mat)
	var right_wall := _make_box(Vector3(0.35, 2.8, 4.0), Vector3(3.35, 1.55, -1.0), wall_mat)
	var roof := _make_box(Vector3(7.8, 0.35, 6.8), Vector3(0, 3.1, 0), wall_mat)

	var prop_mat := StandardMaterial3D.new()
	prop_mat.albedo_color = Color(0.22, 0.25, 0.2)
	var bunk := _make_box(Vector3(2.1, 0.7, 1.0), Vector3(-2.0, 0.65, -1.9), prop_mat)
	var crate := _make_box(Vector3(1.1, 0.9, 1.1), Vector3(1.9, 0.75, -1.7), prop_mat)
	var lantern := OmniLight3D.new()
	lantern.position = Vector3(0, 2.4, 0)
	lantern.light_color = Color(1.0, 0.72, 0.42)
	lantern.light_energy = 2.4
	lantern.omni_range = 9.0

	for n in [floor_box, back_wall, left_wall, right_wall, roof, bunk, crate, lantern]:
		hut.add_child(n)
	add_child(hut)

func _build_bunker(node_name: String, origin: Vector3) -> void:
	var bunker := Node3D.new()
	bunker.name = node_name
	bunker.position = origin

	var conc := StandardMaterial3D.new()
	conc.albedo_color = Color(0.28, 0.30, 0.31)
	conc.roughness = 0.88

	var slab := _make_box(Vector3(12.0, 0.6, 10.0), Vector3(0, 0.3, 0), conc)
	var roof := _make_box(Vector3(12.8, 1.2, 10.8), Vector3(0, 3.8, 0), conc)
	var rear := _make_box(Vector3(12.0, 3.2, 0.9), Vector3(0, 1.9, -4.5), conc)
	var rack := _make_box(Vector3(3.2, 1.8, 0.7), Vector3(-3.8, 1.5, -3.6), conc)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2.8, 0)
	light.light_color = Color(0.75, 0.9, 0.85)
	light.light_energy = 1.8

	for n in [slab, roof, rear, rack, light]:
		bunker.add_child(n)
	add_child(bunker)

func _build_radio_tower(node_name: String, origin: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.48, 0.5)
	mat.metallic = 0.7
	mat.roughness = 0.4
	var mast := _make_box(Vector3(1.1, 18.0, 1.1), origin + Vector3(0, 9.0, 0), mat)
	add_child(mast)

func _make_box(size: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(mi)
	body.add_child(cs)
	return body
