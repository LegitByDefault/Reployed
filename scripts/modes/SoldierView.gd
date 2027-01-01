extends Node3D

## Jointed soldier models, stances, going limp, rifle, camera, impacts and dust.

const SPEEDS := [5.5, 2.4, 1.0]
const EYES := [1.55, 1.1, 0.5]
# The hitbox keeps at least 1.2 m so that bot sight lines can still find the player.
const HEIGHTS := [1.8, 1.35, 1.2]

var world: DeployedWorldController
var body: Node3D
var gun: Node3D
var flash: Node3D
var cords: Node3D
var shape: CollisionShape3D
var paints := {}
var scoped := false
var stance := 0
var limp := false
var limp_kind := 0
var roll := 0.0
var ready_to_run := false
var raised_for := 0.0
var step := 0.0
var scan := 0.0
var other_pose := Vector2i.ZERO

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
	body = _soldier(Color(0.27, 0.33, 0.19))
	body.name = "Body"
	player.add_child(body)
	cords = Node3D.new()
	for x in [-1.6, -0.6, 0.6, 1.6]:
		var cord := _box(cords, Vector3(0.02, 3.6, 0.02), Vector3(x * 0.6, 3.2, 0), Color.BLACK)
		cord.rotation.z = -x * 0.3
	body.add_child(cords)
	shape = player.get_node("CollisionShape3D")
	shape.shape = shape.shape.duplicate()
	gun = _rifle()
	player.camera_pivot.add_child(gun)
	flash = _box(gun, Vector3(0.14, 0.14, 0.2), Vector3(0, 0.02, -0.82), Color(1, 0.8, 0.2))
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.7, 0.3)
	light.omni_range = 6.0
	flash.add_child(light)
	flash.visible = false
	player.weapon_controller.shot_fired.connect(_on_shot)
	ready_to_run = true
	set_process(true)

func _paint(color: Color) -> StandardMaterial3D:
	if not paints.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.85
		paints[color] = material
	return paints[color]

func _add(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, color: Color) -> MeshInstance3D:
	mesh.material = _paint(color)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	parent.add_child(node)
	return node

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, pos, color)

func _limb(parent: Node3D, radius: float, length: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = length
	return _add(parent, mesh, pos, color)

func _ball(parent: Node3D, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	return _add(parent, mesh, pos, color)

func _joint(parent: Node3D, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	parent.add_child(node)
	return node

## Feet at zero, facing -Z. Hips, knees, shoulders and elbows are real joints.
func _soldier(uniform: Color) -> Node3D:
	var root := Node3D.new()
	var gear := uniform.darkened(0.4)
	var skin := Color(0.74, 0.55, 0.42)
	var boot := Color(0.1, 0.07, 0.05)
	var hips: Array[Node3D] = []
	var knees: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var hip := _joint(root, Vector3(0.11 * side, 0.94, 0))
		_limb(hip, 0.095, 0.52, Vector3(0, -0.22, 0), uniform)
		var knee := _joint(hip, Vector3(0, -0.45, 0))
		_limb(knee, 0.075, 0.48, Vector3(0, -0.21, 0), uniform)
		_box(knee, Vector3(0.15, 0.13, 0.28), Vector3(0, -0.44, -0.05), boot)
		_box(knee, Vector3(0.13, 0.12, 0.05), Vector3(0, -0.02, -0.08), gear)
		hips.append(hip)
		knees.append(knee)
		var shoulder := _joint(root, Vector3(0.25 * side, 1.46, 0))
		_ball(shoulder, 0.09, Vector3.ZERO, uniform)
		_limb(shoulder, 0.065, 0.36, Vector3(0, -0.15, 0), uniform)
		shoulder.rotation = Vector3(0.55, 0, -0.08 * side)
		var elbow := _joint(shoulder, Vector3(0, -0.3, 0))
		_limb(elbow, 0.052, 0.32, Vector3(0, -0.13, 0), uniform)
		_ball(elbow, 0.055, Vector3(0, -0.3, 0), skin)
		elbow.rotation = Vector3(1.0, 0, -0.55 * side)
	_limb(root, 0.15, 0.36, Vector3(0, 0.98, 0), uniform).scale = Vector3(1.15, 1.0, 0.8)
	_limb(root, 0.19, 0.62, Vector3(0, 1.26, 0), uniform).scale = Vector3(1.15, 1.0, 0.75)
	_box(root, Vector3(0.4, 0.34, 0.32), Vector3(0, 1.28, 0), gear)
	for x in [-0.13, 0.0, 0.13]:
		_box(root, Vector3(0.1, 0.13, 0.06), Vector3(x, 1.17, -0.18), gear.darkened(0.2))
	_box(root, Vector3(0.36, 0.07, 0.28), Vector3(0, 0.98, 0), boot)
	_box(root, Vector3(0.3, 0.42, 0.16), Vector3(0, 1.28, 0.23), gear)
	_limb(root, 0.06, 0.16, Vector3(0, 1.57, 0), skin)
	_ball(root, 0.12, Vector3(0, 1.69, 0), skin)
	_ball(root, 0.025, Vector3(0, 1.68, -0.125), skin.darkened(0.1))
	for x in [-0.045, 0.045]:
		_ball(root, 0.015, Vector3(x, 1.72, -0.11), boot)
	var helmet := SphereMesh.new()
	helmet.radius = 0.15
	helmet.height = 0.15
	helmet.is_hemisphere = true
	_add(root, helmet, Vector3(0, 1.72, 0.01), gear)
	root.set_meta("hips", hips)
	root.set_meta("knees", knees)
	return root

func _rifle() -> Node3D:
	var root := Node3D.new()
	var metal := Color(0.09, 0.09, 0.1)
	_box(root, Vector3(0.07, 0.11, 0.42), Vector3(0, 0, -0.12), metal)
	var barrel := _limb(root, 0.016, 0.4, Vector3(0, 0.02, -0.57), metal)
	barrel.rotation.x = PI / 2.0
	_box(root, Vector3(0.075, 0.08, 0.22), Vector3(0, 0, -0.43), Color(0.24, 0.21, 0.15))
	_box(root, Vector3(0.055, 0.1, 0.24), Vector3(0, -0.02, 0.2), metal)
	var magazine := _box(root, Vector3(0.045, 0.22, 0.09), Vector3(0, -0.15, -0.17), metal)
	magazine.rotation.x = 0.25
	var grip := _box(root, Vector3(0.045, 0.13, 0.065), Vector3(0, -0.1, 0.03), metal)
	grip.rotation.x = -0.3
	_box(root, Vector3(0.025, 0.06, 0.12), Vector3(0, 0.085, -0.08), metal)
	return root

func _speed() -> float:
	return Vector2(world.player.velocity.x, world.player.velocity.z).length()

func set_stance(value: int) -> void:
	if limp:
		return
	stance = value
	var player := world.player
	player.base_speed = SPEEDS[value]
	player.sprint_speed = 8.5 if value == 0 else SPEEDS[value]
	player.camera_pivot.position.y = EYES[value]
	shape.shape.height = HEIGHTS[value]
	shape.position.y = HEIGHTS[value] / 2.0

## Only from a run, a moving crouch, or prone.
func set_limp(on: bool) -> void:
	var player := world.player
	if on:
		var speed := _speed()
		if (stance == 0 and speed < 4.0) or (stance == 1 and speed < 0.5):
			return
		limp = true
		limp_kind = stance
		roll = 0.0
		player.base_speed = 0.0
		player.sprint_speed = 0.0
		player.set_touch_move(Vector2.ZERO)
		player.camera_pivot.position.y = 0.6
	else:
		limp = false
		player.add_to_group("players")
		set_stance(0 if limp_kind == 0 else limp_kind)

## Blend a model toward a stance or a limp pose.
func _pose(model: Node3D, kind: int, is_limp: bool, swing: float, tumble: float, delta: float) -> void:
	var hip := [swing, -swing]
	var knee := [-maxf(0.0, -swing) * 1.4, -maxf(0.0, swing) * 1.4]
	var turn := Vector3.ZERO
	var lift := 0.0
	if is_limp:
		if kind == 0:
			# Running: pitch forward and keep tumbling while momentum lasts.
			turn = Vector3(-PI / 2.0 - tumble, 0.0, 0.25)
			lift = 0.25 + absf(sin(tumble)) * 0.5
			hip = [0.5, -0.3]
			knee = [-0.9, -0.2]
		elif kind == 1:
			turn = Vector3(0.0, 0.0, PI / 2.0)
			lift = 0.25
			hip = [2.0, 1.8]
			knee = [-2.2, -2.0]
		else:
			turn = Vector3(PI / 2.0, 0.0, 0.2)
			lift = 0.2
	elif kind == 1:
		hip = [1.2 + swing, 0.1 - swing]
		knee = [-1.7, -1.6]
		lift = -0.38
	elif kind == 2:
		turn = Vector3(-PI / 2.0, 0.0, 0.0)
		lift = 0.22
		hip = [swing * 0.4, -swing * 0.4]
		knee = [0.0, 0.0]
	var t := minf(delta * 9.0, 1.0)
	model.rotation = model.rotation.lerp(turn, t)
	model.position.y = lerpf(model.position.y, lift, t)
	var hips: Array = model.get_meta("hips")
	var knees: Array = model.get_meta("knees")
	for i in 2:
		hips[i].rotation.x = lerpf(hips[i].rotation.x, hip[i], t)
		knees[i].rotation.x = lerpf(knees[i].rotation.x, knee[i], t)

func _puff(at: Vector3, color: Color, size: float, drift: Vector3, life: float) -> void:
	var chip := _ball(self, size, at, color)
	var tween := create_tween()
	tween.tween_property(chip, "position", at + drift, life)
	tween.parallel().tween_property(chip, "scale", Vector3.ONE * 0.1, life).set_ease(Tween.EASE_IN)
	tween.tween_callback(chip.queue_free)

func _on_shot(point: Vector3, _zone: String) -> void:
	raised_for = 3.0
	flash.visible = true
	gun.position.z += 0.07
	for i in 9:
		var spread := Vector3(randf_range(-0.5, 0.5), randf_range(0.1, 0.7), randf_range(-0.5, 0.5))
		_puff(point, Color(1, 0.85, 0.35) if i < 3 else Color(0.35, 0.28, 0.2), 0.02 if i < 3 else 0.05, spread, 0.3)
	# Muzzle blast close to the ground throws up dirt, unless it is raining.
	var muzzle := flash.global_position
	if muzzle.y < 0.9 and not bool(GameConfig.match_settings.get("rain", false)):
		for i in 14:
			var drift := Vector3(randf_range(-0.9, 0.9), randf_range(0.2, 0.9), randf_range(-0.9, 0.9))
			_puff(Vector3(muzzle.x, 0.05, muzzle.z), Color(0.5, 0.41, 0.29), randf_range(0.06, 0.16), drift, 0.9)
	await get_tree().create_timer(0.05).timeout
	if is_instance_valid(flash):
		flash.visible = false

func _others() -> void:
	var targets: Array[Node] = []
	for node in world.find_children("*", "CharacterBody3D", true, false):
		if node is DeployedBotController:
			targets.append(node)
	var net := world.get_node_or_null("Net")
	if net and is_instance_valid(net.get("avatar")):
		targets.append(net.get("avatar"))
	for target in targets:
		if target.has_meta("model"):
			continue
		for child in target.get_children():
			if child is MeshInstance3D:
				child.visible = false
		var color := Color(0.5, 0.42, 0.28) if target is DeployedBotController else Color(0.2, 0.25, 0.32)
		var model := _soldier(color)
		var weapon := _rifle()
		weapon.position = Vector3(0.12, 1.15, -0.32)
		model.add_child(weapon)
		target.add_child(model)
		target.set_meta("model", model)
	if net and net.get("other_in") == true:
		pose_changed.rpc(stance, limp)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func pose_changed(value: int, is_limp: bool) -> void:
	other_pose = Vector2i(value, int(is_limp))

func _process(delta: float) -> void:
	var player := world.player
	raised_for -= delta
	scan -= delta
	if scan <= 0.0:
		scan = 0.2
		_others()
	var speed := _speed()
	step += delta * speed * 1.8
	var swing := sin(step) * clampf(speed / 5.0, 0.0, 1.0) * 0.7
	var fallen := limp or world._is_down
	if limp:
		player.velocity.x = move_toward(player.velocity.x, 0.0, 6.0 * delta)
		player.velocity.z = move_toward(player.velocity.z, 0.0, 6.0 * delta)
		roll += speed * delta * 1.6 if speed > 2.0 else 0.0
		if speed <= 2.0:
			roll = lerpf(roll, roundf(roll / TAU) * TAU, minf(delta * 6.0, 1.0))
		# Lying still, you look dead to the bots.
		if speed < 0.5:
			player.remove_from_group("players")
	_pose(body, limp_kind if limp else stance, fallen, swing, roll, delta)
	var net := world.get_node_or_null("Net")
	if net and is_instance_valid(net.get("avatar")) and net.avatar.has_meta("model"):
		_pose(net.avatar.get_meta("model"), other_pose.x, other_pose.y == 1, 0.0, 0.0, delta)
	var extras := world.get_node_or_null("Extras")
	cords.visible = extras != null and extras.get("dropping") == true
	player.is_tpp = not bool(DevAccess.config.get_value("user", "first_person", false))
	var first_person := scoped or not player.is_tpp
	body.visible = not first_person
	gun.visible = not fallen
	# Weapon up when aiming or just fired, otherwise carried low.
	var up := scoped or raised_for > 0.0 or stance == 2
	var rest := Vector3(0.0, -0.17, -0.38) if scoped else Vector3(0.24, -0.3 if up else -0.42, -0.35)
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
