extends Node3D

## Replaces plain blocks with textured, organic scenery: trees, rocks, grass, bushes, roofs.

var world: DeployedWorldController
var dice := RandomNumberGenerator.new()
var materials := {}
var leaf_meshes: Array[ArrayMesh] = []
var rock_meshes: Array[ArrayMesh] = []
var scan := 0.0
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	dice.seed = 77
	var leaf := _leaf_material()
	for i in 3:
		leaf_meshes.append(_leaf_cluster(leaf))
		rock_meshes.append(_rock(i))
	_dress_ground()
	_grow_grass()
	_grow_bushes()
	get_viewport().msaa_3d = Viewport.MSAA_2X
	ready_to_run = true
	set_process(true)

## Smoothly mottled surface with bumps, mapped by world position so nothing stretches.
func _textured(key: String, dark: Color, light: Color, scale: float, bump: float) -> StandardMaterial3D:
	if materials.has(key):
		return materials[key]
	var noise := FastNoiseLite.new()
	noise.seed = hash(key)
	noise.frequency = 0.02
	noise.fractal_octaves = 5
	var ramp := Gradient.new()
	ramp.set_color(0, dark)
	ramp.set_color(1, light)
	var albedo := NoiseTexture2D.new()
	albedo.seamless = true
	albedo.noise = noise
	albedo.color_ramp = ramp
	var normals := NoiseTexture2D.new()
	normals.seamless = true
	normals.noise = noise
	normals.as_normal_map = true
	normals.bump_strength = bump
	var material := StandardMaterial3D.new()
	material.albedo_texture = albedo
	material.normal_enabled = true
	material.normal_texture = normals
	material.roughness = 0.92
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * scale
	materials[key] = material
	return material

func _surface(kind: String) -> StandardMaterial3D:
	match kind:
		"wood": return _textured(kind, Color(0.27, 0.17, 0.09), Color(0.52, 0.36, 0.2), 0.7, 5.0)
		"drywall": return _textured(kind, Color(0.68, 0.65, 0.57), Color(0.85, 0.82, 0.74), 0.35, 1.5)
		"block": return _textured(kind, Color(0.35, 0.34, 0.33), Color(0.58, 0.55, 0.5), 0.9, 6.0)
		"concrete": return _textured(kind, Color(0.27, 0.28, 0.29), Color(0.46, 0.47, 0.47), 0.4, 3.0)
		"rock": return _textured(kind, Color(0.17, 0.16, 0.14), Color(0.46, 0.43, 0.38), 0.35, 9.0)
		"tree": return _textured(kind, Color(0.12, 0.08, 0.05), Color(0.34, 0.24, 0.15), 1.4, 12.0)
		"soil": return _textured(kind, Color(0.16, 0.11, 0.06), Color(0.4, 0.3, 0.18), 0.6, 8.0)
	return _textured("roof", Color(0.2, 0.09, 0.07), Color(0.42, 0.2, 0.14), 1.2, 7.0)

func _leaf_material() -> StandardMaterial3D:
	var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for i in 70:
		var center := Vector2(64, 64) + Vector2(dice.randf_range(0, 50), 0).rotated(dice.randf() * TAU)
		var turn := dice.randf() * TAU
		var color := Color(0.1, 0.22, 0.06).lerp(Color(0.34, 0.47, 0.16), dice.randf())
		for x in range(-11, 12):
			for y in range(-5, 6):
				if x * x / 121.0 + y * y / 25.0 <= 1.0:
					var p := center + Vector2(x, y).rotated(turn)
					if p.x >= 0 and p.x < 128 and p.y >= 0 and p.y < 128:
						image.set_pixel(int(p.x), int(p.y), color.darkened(0.25) if y == 0 else color)
	image.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	return material

## A ball of individual leaf cards, about 2 m across.
func _leaf_cluster(material: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 55:
		var at := Vector3(dice.randfn(), dice.randfn() * 0.7, dice.randfn()).limit_length(1.6) * 0.65
		var face := Basis.from_euler(Vector3(dice.randf() * TAU, dice.randf() * TAU, dice.randf() * TAU))
		var corners := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
		for uv in corners:
			tool.set_uv(uv)
			tool.set_normal((at + Vector3.UP * 0.4).normalized())
			tool.add_vertex(at + face * Vector3(uv.x - 0.5, uv.y - 0.5, 0) * 0.8)
	var mesh := tool.commit()
	mesh.surface_set_material(0, material)
	return mesh

func _rock(index: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 14
	sphere.rings = 8
	var arrays := sphere.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var noise := FastNoiseLite.new()
	noise.seed = index + 5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in points:
		tool.add_vertex(point * (1.0 + noise.get_noise_3dv(point * 160.0) * 0.6))
	for i in order:
		tool.add_index(i)
	tool.generate_normals()
	return tool.commit()

func _instance(parent: Node3D, mesh: Mesh, pos: Vector3, size: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.scale = size
	parent.add_child(node)
	return node

func _dress_ground() -> void:
	var ground := _textured("ground", Color(0.13, 0.17, 0.06), Color(0.4, 0.37, 0.18), 0.06, 4.0)
	for mesh in world.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh is BoxMesh and mesh.mesh.size.x > 500.0:
			mesh.mesh = mesh.mesh.duplicate()
			mesh.mesh.material = ground
			if str(GameConfig.match_settings.get("weather", "")) != "Snow":
				mesh.material_override = null

func _grow_grass() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var base := Vector3(dice.randf_range(-0.35, 0.35), 0, dice.randf_range(-0.35, 0.35))
		var side := Vector3(0.025, 0, 0).rotated(Vector3.UP, dice.randf() * TAU)
		var tip := base + Vector3(dice.randf_range(-0.15, 0.15), dice.randf_range(0.25, 0.6), dice.randf_range(-0.15, 0.15))
		for point in [base - side, base + side, tip]:
			tool.set_normal(Vector3.UP)
			tool.add_vertex(point)
	var blade := tool.commit()
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_disabled;
varying float height;
void vertex() {
	height = VERTEX.y;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.7 + at.x * 0.4 + at.z * 0.3) * 0.12 * height;
}
void fragment() {
	ALBEDO = mix(vec3(0.05, 0.09, 0.02), vec3(0.35, 0.42, 0.13), clamp(height * 2.0, 0.0, 1.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}"""
	var paint := ShaderMaterial.new()
	paint.shader = shader
	blade.surface_set_material(0, paint)
	# Square patches, so only the grass near the player is drawn.
	for cx in range(-5, 5):
		for cz in range(-5, 5):
			var patch := MultiMesh.new()
			patch.transform_format = MultiMesh.TRANSFORM_3D
			patch.mesh = blade
			patch.instance_count = 220
			for i in patch.instance_count:
				var at := Vector3(dice.randf_range(-16, 16), 0, dice.randf_range(-16, 16))
				var grow := Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * dice.randf_range(0.6, 1.4))
				patch.set_instance_transform(i, Transform3D(grow, at))
			var node := MultiMeshInstance3D.new()
			node.multimesh = patch
			node.position = Vector3(cx * 32 + 16, 0, cz * 32 + 16)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 70.0
			add_child(node)

func _grow_bushes() -> void:
	for i in 160:
		var at := Vector3(dice.randf_range(-160, 160), 0.35, dice.randf_range(-160, 160))
		if at.length() < 10.0:
			continue
		var bush := _instance(self, leaf_meshes[i % 3], at, Vector3.ONE * dice.randf_range(0.4, 0.9))
		bush.visibility_range_end = 120.0

func _tree(body: Node3D) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.14
	trunk.bottom_radius = 0.42
	trunk.height = 5.6
	trunk.material = _surface("tree")
	_instance(body, trunk, Vector3(0, 0.3, 0), Vector3.ONE)
	for i in 7:
		var spread := Vector3(dice.randf_range(-1.5, 1.5), dice.randf_range(1.6, 4.2), dice.randf_range(-1.5, 1.5))
		_instance(body, leaf_meshes[i % 3], spread, Vector3.ONE * dice.randf_range(0.9, 1.5))

func _roof(wall: Node3D, height: float) -> void:
	var prism := PrismMesh.new()
	prism.size = Vector3(8.8, 1.8, 6.8)
	prism.material = _surface("roof")
	_instance(wall, prism, Vector3(0, height / 2.0 + 0.9, 3.0), Vector3.ONE)

func _dress_map() -> void:
	var field := world.get_node_or_null("Battlefield")
	if not field:
		return
	for child in field.get_children():
		if child is MeshInstance3D and child.mesh is SphereMesh and child.mesh.radius > 1.5:
			# Old ball treetops go; big mountain domes get a rock texture.
			if child.mesh.radius < 3.0:
				child.visible = false
			else:
				child.material_override = _surface("rock")
		if not child is StaticBody3D or child.has_meta("pretty") or not child.has_meta("material"):
			continue
		child.set_meta("pretty", true)
		var kind: String = child.get_meta("material")
		if child.has_meta("fuel"):
			continue
		for part in child.get_children():
			if not part is MeshInstance3D or not part.mesh is BoxMesh:
				continue
			var size: Vector3 = part.mesh.size
			if kind == "tree":
				part.visible = false
				_tree(child)
			elif kind == "rock":
				part.visible = false
				var stone := _instance(child, rock_meshes[dice.randi() % 3], Vector3.ZERO, size * 1.3)
				stone.material_override = _surface("rock")
			else:
				part.material_override = _surface(kind)
				if is_equal_approx(size.x, 8.0):
					_roof(child, size.y)

## Filmic light, a soft glow and a camouflage mottle on uniforms.
func _polish() -> void:
	for holder in world.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = holder.environment
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.glow_enabled = true
	var view := world.get_node_or_null("SoldierView")
	if view and view.get("ready_to_run") == true:
		var camo: StandardMaterial3D = _textured("camo", Color(0.5, 0.48, 0.4), Color(1.25, 1.2, 1.05), 2.5, 2.0)
		for color in view.paints:
			var material: StandardMaterial3D = view.paints[color]
			if color.g > color.b and color.r < 0.6 and not material.albedo_texture:
				material.albedo_texture = camo.albedo_texture
				material.uv1_triplanar = true
				material.uv1_scale = Vector3.ONE * 2.5

func _process(delta: float) -> void:
	scan -= delta
	if scan <= 0.0:
		scan = 1.0
		_dress_map()
		_polish()
