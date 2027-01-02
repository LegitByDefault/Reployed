extends Node3D

## Jeeps and bicycles: get in, drive with the move stick, run enemies over.

class Ride extends CharacterBody3D:
	var owner_node: Node
	var index := 0
	var bike := false
	var speed := 0.0
	var hp := 200.0
	func apply_shot(damage: float, _explosive: bool = false) -> void:
		owner_node.damage_ride(index, damage)

var world: DeployedWorldController
var rides := {}
var driving := -1
var stick := Vector2.ZERO
var button: Button
var engine: AudioStreamPlayer3D
var send_timer := 0.0
var ready_to_run := false

func _ready() -> void:
	set_physics_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	var spots := [Vector3(9, 0, 4), Vector3(-9, 0, 5), Vector3(5, 0, 9), Vector3(-5, 0, 9), Vector3(40, 0, -30)]
	for i in spots.size():
		_build_ride(i, spots[i], i >= 2)
	var layer := CanvasLayer.new()
	add_child(layer)
	button = Button.new()
	button.anchor_left = 0.5
	button.anchor_right = 0.5
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = -70.0
	button.offset_top = -240.0
	button.custom_minimum_size = Vector2(140, 52)
	button.visible = false
	button.pressed.connect(_toggle)
	layer.add_child(button)
	world.touch_controls.move_vector_changed.connect(func(vec: Vector2) -> void: stick = vec)
	engine = AudioStreamPlayer3D.new()
	engine.stream = _hum()
	engine.max_distance = 80.0
	add_child(engine)
	ready_to_run = true
	set_physics_process(true)

func _hum() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(11025)
	for i in data.size():
		data[i] = int(sin(i * 0.04) * 40.0 + sin(i * 0.013) * 30.0 + randf_range(-12.0, 12.0)) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = data.size()
	return wav

func _mesh(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.6
	mesh.material = paint
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	parent.add_child(node)
	return node

func _tube(parent: Node3D, from: Vector3, to: Vector3, radius: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to)
	var node := _mesh(parent, mesh, (from + to) / 2.0, color)
	node.quaternion = Quaternion(Vector3.UP, (to - from).normalized())

func _build_ride(index: int, at: Vector3, bike: bool) -> void:
	var ride := Ride.new()
	ride.owner_node = self
	ride.index = index
	ride.bike = bike
	ride.position = at + Vector3(0, 0.1, 0)
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.8, 1.7) if bike else Vector3(1.8, 0.9, 3.4)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = box.size.y / 2.0 + 0.15
	ride.add_child(shape)
	var black := Color(0.05, 0.05, 0.05)
	if bike:
		var red := Color(0.6, 0.08, 0.06)
		for z in [-0.6, 0.6]:
			var tyre := TorusMesh.new()
			tyre.inner_radius = 0.3
			tyre.outer_radius = 0.37
			_mesh(ride, tyre, Vector3(0, 0.38, z), black).rotation.z = PI / 2.0
		for line in [[Vector3(0, 0.38, 0.6), Vector3(0, 0.4, 0)], [Vector3(0, 0.4, 0), Vector3(0, 0.8, 0.22)], [Vector3(0, 0.4, 0), Vector3(0, 0.85, -0.42)], [Vector3(0, 0.8, 0.22), Vector3(0, 0.85, -0.42)], [Vector3(0, 0.38, -0.6), Vector3(0, 1.0, -0.4)], [Vector3(-0.25, 1.0, -0.4), Vector3(0.25, 1.0, -0.4)], [Vector3(0, 0.8, 0.22), Vector3(0, 0.38, 0.6)]]:
			_tube(ride, line[0], line[1], 0.028, red)
	else:
		var olive := Color(0.22, 0.27, 0.13)
		var hull := CapsuleMesh.new()
		hull.radius = 0.5
		hull.height = 3.3
		var body := _mesh(ride, hull, Vector3(0, 0.72, 0), olive)
		body.rotation.x = PI / 2.0
		body.scale = Vector3(1.75, 1.0, 0.7)
		for x in [-0.95, 0.95]:
			for z in [-1.15, 1.15]:
				var wheel := CylinderMesh.new()
				wheel.top_radius = 0.44
				wheel.bottom_radius = 0.44
				wheel.height = 0.34
				_mesh(ride, wheel, Vector3(x, 0.44, z), black).rotation.z = PI / 2.0
		for x in [-0.75, 0.75]:
			_tube(ride, Vector3(x, 0.9, -0.5), Vector3(x, 1.75, -0.35), 0.04, black)
			_tube(ride, Vector3(x, 0.9, 0.9), Vector3(x, 1.75, 0.6), 0.04, black)
			_tube(ride, Vector3(x, 1.75, -0.35), Vector3(x, 1.75, 0.6), 0.04, black)
	add_child(ride)
	rides[index] = ride

func _near() -> int:
	for index in rides:
		if world.player.global_position.distance_to(rides[index].global_position) < 3.0:
			return index
	return -1

func _toggle() -> void:
	var view := world.get_node_or_null("SoldierView")
	var player := world.player
	if driving >= 0:
		var ride: Ride = rides.get(driving)
		driving = -1
		player.set_physics_process(true)
		if ride:
			ride.speed = 0.0
			player.global_position = ride.global_position + ride.global_basis.x * 2.0 + Vector3.UP * 0.5
		engine.stop()
		if view:
			view.set_stance(0)
	elif _near() >= 0:
		driving = _near()
		rides[driving].add_collision_exception_with(player)
		player.set_physics_process(false)
		player.velocity = Vector3.ZERO
		if view:
			view.set_stance(1)
		if not rides[driving].bike:
			engine.play()

func damage_ride(index: int, damage: float) -> void:
	_hurt(index, damage)
	if _linked():
		ride_hit.rpc(index, damage)

func _hurt(index: int, damage: float) -> void:
	var ride: Ride = rides.get(index)
	if not ride or ride.bike:
		return
	ride.hp -= damage
	if ride.hp <= 0.0:
		if driving == index:
			_toggle()
		var at := ride.global_position
		rides.erase(index)
		ride.queue_free()
		var field := world.get_node_or_null("Battlefield")
		if field:
			field._explode(at + Vector3.UP)

func _linked() -> bool:
	var net := world.get_node_or_null("Net")
	return net != null and net.get("other_in") == true

@rpc("any_peer", "call_remote", "reliable")
func ride_hit(index: int, damage: float) -> void:
	if ready_to_run:
		_hurt(index, damage)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func ride_moved(index: int, pos: Vector3, yaw: float) -> void:
	if ready_to_run and rides.has(index) and driving != index:
		rides[index].global_position = pos
		rides[index].rotation.y = yaw

func _physics_process(delta: float) -> void:
	var player := world.player
	if driving >= 0 and (world._is_down or not rides.has(driving)):
		_toggle()
	button.visible = driving >= 0 or _near() >= 0
	button.text = "GET OUT" if driving >= 0 else "DRIVE"
	if driving < 0:
		return
	var ride: Ride = rides[driving]
	var top := 9.0 if ride.bike else 20.0
	ride.speed = move_toward(ride.speed, -stick.y * top, (6.0 if ride.bike else 11.0) * delta)
	if absf(ride.speed) > 0.5:
		ride.rotation.y -= stick.x * 1.8 * delta * signf(ride.speed)
	var forward := -ride.global_basis.z
	ride.velocity = Vector3(forward.x * ride.speed, ride.velocity.y - 9.8 * delta, forward.z * ride.speed)
	ride.move_and_slide()
	if ride.is_on_wall():
		ride.speed *= 0.5
	player.global_position = ride.global_position + Vector3(0, 0.45, 0)
	engine.global_position = ride.global_position
	engine.pitch_scale = 0.8 + absf(ride.speed) / top
	for bot in world.find_children("*", "CharacterBody3D", true, false):
		if bot is DeployedBotController:
			var distance: float = bot.global_position.distance_to(ride.global_position)
			if absf(ride.speed) > 7.0 and distance < 2.4:
				bot.apply_shot(200.0)
			# Engines are loud; pedalling is not.
			elif not ride.bike and distance < 60.0:
				bot._lead = ride.global_position
				bot._has_lead = true
	send_timer -= delta
	if send_timer <= 0.0 and _linked():
		send_timer = 0.06
		ride_moved.rpc(driving, ride.global_position, ride.rotation.y)
