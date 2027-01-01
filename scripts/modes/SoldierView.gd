extends Node3D

## Soldier models, the visible rifle, camera views, muzzle flash and bullet impacts.

var world: DeployedWorldController
var body: Node3D
var gun: Node3D
var flash: Node3D
var cords: Node3D
var legs: Array[Node3D] = []
var scoped := false
var crouched := false
var ready_to_run := false
var raised_for := 0.0
var step := 0.0
var scan := 0.0

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	var player := world.player
	var old := player.get_node_or_null("Body")
	if old:
		player.remove_child(old)
		old.queue_free()
	body = _soldier(Color(0.25, 0.32, 0.18), legs)
	body.name = "Body"
	player.add_child(body)
	cords = Node3D.new()
	for x in [-1.6, -0.6, 0.6, 1.6]:
		var cord := _part(cords, Vector3(0.02, 3.6, 0.02), Vector3(x * 0.6, 3.2, 0), Color.BLACK)
		cord.rotation.z = -x * 0.3
	body.add_child(cords)
	gun = _rifle()
	player.camera_pivot.add_child(gun)
	flash = _part(gun, Vector3(0.14, 0.14, 0.2), Vector3(0, 0.02, -0.82), Color(1, 0.8, 0.2), true)
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.7, 0.3)
	light.omni_range = 6.0
	flash.add_child(light)
	flash.visible = false
	player.weapon_controller.shot_fired.connect(_on_shot)
	ready_to_run = true
	set_process(true)

func _part(parent: Node3D, size: Vector3, pos: Vector3, color: Color, glow: bool = false) -> MeshInstance3D:
	var cube := BoxMesh.new()
	cube.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.85
	if glow:
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cube.material = paint
	var mesh := MeshInstance3D.new()
	mesh.mesh = cube
	mesh.position = pos
	parent.add_child(mesh)
	return mesh

## Feet at zero, facing -Z.
func _soldier(uniform: Color, leg_list: Array[Node3D]) -> Node3D:
	var root := Node3D.new()
	var dark := uniform.darkened(0.45)
	var skin := Color(0.72, 0.53, 0.4)
	for side in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(0.13 * side, 0.9, 0)
		_part(hip, Vector3(0.2, 0.75, 0.22), Vector3(0, -0.38, 0), uniform)
		_part(hip, Vector3(0.22, 0.16, 0.34), Vector3(0, -0.82, -0.05), Color(0.08, 0.06, 0.04))
		root.add_child(hip)
		leg_list.append(hip)
		var arm := _part(root, Vector3(0.14, 0.62, 0.16), Vector3(0.33 * side, 1.22, -0.08), uniform)
		arm.rotation.x = 0.5
		_part(root, Vector3(0.11, 0.11, 0.11), Vector3(0.3 * side, 0.94, -0.24), skin)
	_part(root, Vector3(0.48, 0.62, 0.28), Vector3(0, 1.21, 0), uniform)
	_part(root, Vector3(0.52, 0.4, 0.34), Vector3(0, 1.24, 0), dark)
	_part(root, Vector3(0.36, 0.44, 0.18), Vector3(0, 1.22, 0.24), dark)
	_part(root, Vector3(0.24, 0.24, 0.24), Vector3(0, 1.66, 0), skin)
	_part(root, Vector3(0.31, 0.14, 0.31), Vector3(0, 1.81, 0), dark)
	_part(root, Vector3(0.2, 0.05, 0.02), Vector3(0, 1.69, -0.125), Color(0.05, 0.05, 0.05))
	return root

func _rifle() -> Node3D:
	var root := Node3D.new()
	var metal := Color(0.09, 0.09, 0.1)
	_part(root, Vector3(0.08, 0.13, 0.42), Vector3(0, 0, -0.12), metal)
	_part(root, Vector3(0.035, 0.035, 0.34), Vector3(0, 0.02, -0.55), metal)
	_part(root, Vector3(0.075, 0.08, 0.22), Vector3(0, 0, -0.42), Color(0.22, 0.2, 0.15))
	_part(root, Vector3(0.06, 0.1, 0.24), Vector3(0, -0.02, 0.2), metal)
	var magazine := _part(root, Vector3(0.05, 0.22, 0.1), Vector3(0, -0.16, -0.17), metal)
	magazine.rotation.x = 0.2
	_part(root, Vector3(0.05, 0.13, 0.07), Vector3(0, -0.11, 0.03), metal)
	_part(root, Vector3(0.03, 0.07, 0.1), Vector3(0, 0.1, -0.08), metal)
	return root

func set_crouch(on: bool) -> void:
	crouched = on
	world.player.base_speed = 2.0 if on else 5.5
	world.player.sprint_speed = 2.0 if on else 8.5
	world.player.camera_pivot.position.y = 1.05 if on else 1.55
	body.scale.y = 0.68 if on else 1.0

func _on_shot(point: Vector3, _zone: String) -> void:
	raised_for = 3.0
	flash.visible = true
	gun.position.z += 0.07
	_impact(point)
	await get_tree().create_timer(0.05).timeout
	if is_instance_valid(flash):
		flash.visible = false

## Sparks and dust thrown off whatever the round hits.
func _impact(point: Vector3) -> void:
	for i in 9:
		var spark := i < 3
		var chip := _part(self, Vector3.ONE * (0.03 if spark else 0.07), point,
			Color(1, 0.85, 0.35) if spark else Color(0.35, 0.28, 0.2), spark)
		var drift := Vector3(randf_range(-0.5, 0.5), randf_range(0.1, 0.7), randf_range(-0.5, 0.5))
		var tween := create_tween()
		tween.tween_property(chip, "position", point + drift, 0.25)
		tween.parallel().tween_property(chip, "scale", Vector3.ONE * 0.1, 0.35)
		tween.tween_callback(chip.queue_free)

## Swap the plain capsules of bots and the other player for soldiers.
func _dress_others() -> void:
	var targets: Array[Node] = []
	for node in world.find_children("*", "CharacterBody3D", true, false):
		if node is DeployedBotController:
			targets.append(node)
	var net := world.get_node_or_null("Net")
	if net and is_instance_valid(net.get("avatar")):
		targets.append(net.get("avatar"))
	for target in targets:
		if target.has_meta("dressed"):
			continue
		target.set_meta("dressed", true)
		for child in target.get_children():
			if child is MeshInstance3D:
				child.visible = false
		var spare: Array[Node3D] = []
		var color := Color(0.5, 0.42, 0.28) if target is DeployedBotController else Color(0.2, 0.24, 0.3)
		var model := _soldier(color, spare)
		var weapon := _rifle()
		weapon.position = Vector3(0.2, 1.15, -0.3)
		model.add_child(weapon)
		target.add_child(model)

func _process(delta: float) -> void:
	var player := world.player
	raised_for -= delta
	scan -= delta
	if scan <= 0.0:
		scan = 0.5
		_dress_others()
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	step += delta * speed * 1.8
	var swing := sin(step) * clampf(speed / 5.0, 0.0, 1.0) * 0.6
	legs[0].rotation.x = swing
	legs[1].rotation.x = -swing
	var extras := world.get_node_or_null("Extras")
	cords.visible = extras != null and extras.get("dropping") == true
	var first_person := scoped or not player.is_tpp
	body.visible = not first_person
	# Weapon up when aiming or just fired, otherwise carried low.
	var up := scoped or raised_for > 0.0
	var rest := Vector3(0.0, -0.17, -0.38) if scoped else Vector3(0.26, -0.3 if up else -0.42, -0.35)
	gun.position = gun.position.lerp(rest, minf(delta * 12.0, 1.0))
	gun.rotation.x = lerpf(gun.rotation.x, 0.0 if up else -0.55, minf(delta * 8.0, 1.0))
	var wanted := Vector3.ZERO if first_person else Vector3(0.75, 0.3, 2.7)
	if not first_person:
		# Keep the third-person camera from clipping through walls.
		var from := player.camera_pivot.global_position
		var query := PhysicsRayQueryParameters3D.create(from, player.camera_pivot.to_global(wanted))
		query.exclude = [player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			wanted *= clampf(from.distance_to(hit["position"]) / wanted.length() - 0.1, 0.1, 1.0)
	player.camera.position = player.camera.position.lerp(wanted, minf(delta * 14.0, 1.0))
	player.camera.fov = lerpf(player.camera.fov, 35.0 if scoped else 75.0, minf(delta * 14.0, 1.0))
