extends Node3D

## Builds the objective for the selected mode. These are solo first versions.

var world: DeployedWorldController
var mode := ""
var label: Label
var guards: Array[Node] = []
var points: Array[Vector3] = []
var trail: Array[Vector3] = []
var seen_time := 0.0
var alarm := false
var clock := 0.0
var smoke_left := -1.0
var dispatched := false
var trail_index := 0

func _ready() -> void:
	_setup.call_deferred()
	set_physics_process(false)

func _setup() -> void:
	world = get_parent()
	mode = str(GameConfig.match_settings.get("mode", ""))
	if mode not in ["Intel Recovery", "Base Recon", "Covert Release", "Evade & Extract"]:
		return
	for child in world.get_children():
		if child is DeployedBotController:
			child.queue_free()
	if mode == "Covert Release":
		world.add_child(load("res://scripts/modes/CovertReleaseMode.gd").new())
		return
	world.extraction_pad.monitoring = false
	world.drop_and_zone.min_zone_radius = world.drop_and_zone.zone_radius
	var layer := CanvasLayer.new()
	add_child(layer)
	label = Label.new()
	label.position = Vector2(24, 90)
	layer.add_child(label)
	if mode == "Intel Recovery":
		for spot in [Vector3(-80, 0, -90), Vector3(80, 0, -90)]:
			_compound(spot)
			_marker(spot + Vector3(0, 0.6, 0), Color.YELLOW)
			points.append(spot)
			_guards(spot, 2)
		_guards(Vector3(0, 0, -130), 2)
	elif mode == "Base Recon":
		_compound(Vector3(0, 0, -110))
		for offset in [Vector3(-8, 2, -108), Vector3(8, 2, -112), Vector3(0, 2, -122)]:
			_marker(offset, Color.CYAN)
			points.append(offset)
		_guards(Vector3(0, 0, -110), 3)
	else:
		world.extraction_pad.global_position = Vector3(0, 1.5, -500)
		_marker(Vector3(0, 6, -500), Color.GREEN)
		var smoke := Button.new()
		smoke.text = "POP SMOKE"
		smoke.position = Vector2(24, 170)
		smoke.custom_minimum_size = Vector2(220, 64)
		smoke.pressed.connect(_pop_smoke)
		layer.add_child(smoke)
	set_physics_process(true)

func _pop_smoke() -> void:
	if smoke_left < 0.0 and world.player.global_position.distance_to(world.extraction_pad.global_position) < 10.0:
		smoke_left = 20.0

func _marker(pos: Vector3, color: Color, size: float = 1.0) -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	var mesh := MeshInstance3D.new()
	mesh.mesh = cube
	mesh.material_override = paint
	mesh.position = pos
	add_child(mesh)

func _compound(center: Vector3) -> void:
	for wall in [[Vector3(30, 3, 0.4), Vector3(0, 1.5, -15)], [Vector3(0.4, 3, 30), Vector3(-15, 1.5, 0)], [Vector3(0.4, 3, 30), Vector3(15, 1.5, 0)]]:
		var box := BoxShape3D.new()
		box.size = wall[0]
		var shape := CollisionShape3D.new()
		shape.shape = box
		var body := StaticBody3D.new()
		body.position = center + wall[1]
		var cube := BoxMesh.new()
		cube.size = wall[0]
		var mesh := MeshInstance3D.new()
		mesh.mesh = cube
		body.add_child(shape)
		body.add_child(mesh)
		add_child(body)

func _guards(center: Vector3, amount: int) -> void:
	if not bool(GameConfig.match_settings.get("bots_enabled", true)):
		return
	var scene: PackedScene = load("res://scenes/DeployedBot.tscn")
	for i in amount:
		var bot: Node3D = scene.instantiate()
		bot.set("patrol_radius", 10.0)
		bot.position = center + Vector3(i * 4 - 4, 1.5, 4)
		add_child(bot)
		guards.append(bot)

func _spotted(delta: float) -> bool:
	var near := false
	for guard in guards:
		if is_instance_valid(guard) and guard.global_position.distance_to(world.player.global_position) < 25.0:
			near = true
	seen_time = seen_time + delta if near else 0.0
	return seen_time > 4.0

func _physics_process(delta: float) -> void:
	if world._raid_over:
		return
	var player := world.player
	var pos := player.global_position
	var home := pos.distance_to(world.extraction_pad.global_position) < 6.0
	if mode == "Evade & Extract":
		_evade(delta, pos)
		return
	if not alarm and _spotted(delta):
		alarm = true
		_guards(Vector3(0, 0, -160), 3)
	if mode == "Intel Recovery":
		for i in range(points.size() - 1, -1, -1):
			if pos.distance_to(points[i]) < 3.0:
				points.remove_at(i)
		label.text = "Intel left: %d | %s" % [points.size(), "ALARM" if alarm else "Quiet"]
		if points.is_empty() and home:
			var reward := 2000 if alarm else 50000
			world.finish_raid("Intel recovered. +$%d" % reward, reward)
	else:
		var cam: Camera3D = player.camera
		var forward := -cam.global_transform.basis.z
		var watching := -1
		for i in points.size():
			var to := points[i] - cam.global_position
			if to.length() < 120.0 and forward.angle_to(to) < 0.1:
				watching = i
		clock = clock + delta if watching >= 0 else 0.0
		if clock >= 3.0:
			points.remove_at(watching)
			clock = 0.0
		label.text = "Targets to observe: %d | %s\nHold your aim on a blue marker for 3s, then return to the pad." % [points.size(), "ALARM" if alarm else "Unseen"]
		if points.is_empty() and home:
			var reward := 800 if alarm else 2500
			world.finish_raid("Recon complete. +$%d" % reward, reward)

func _evade(delta: float, pos: Vector3) -> void:
	clock += delta
	if trail.is_empty() or pos.distance_to(trail[-1]) > 3.0:
		trail.append(pos)
		_marker(Vector3(pos.x, 0.02, pos.z), Color(0.2, 0.12, 0.05), 0.35)
	if not dispatched and clock > 45.0:
		dispatched = true
		_guards(trail[0] + Vector3(0, 0, 30), int(GameConfig.match_settings.get("bot_count", 4)))
	for guard in guards:
		if is_instance_valid(guard):
			if guard.global_position.distance_to(trail[trail_index]) < 5.0 and trail_index < trail.size() - 1:
				trail_index += 1
			guard._target = trail[trail_index]
	var status := "Hunters on your trail" if dispatched else "Hunters dispatch in %ds" % ceili(45.0 - clock)
	var distance := pos.distance_to(world.extraction_pad.global_position)
	label.text = "LZ %.0fm | %s" % [distance, status]
	if smoke_left >= 0.0:
		smoke_left -= delta
		label.text += " | Huey in %ds, hold the LZ" % ceili(maxf(smoke_left, 0.0))
		if smoke_left <= 0.0 and distance < 10.0:
			world.finish_raid("Extracted by Huey. +$3000", 3000)
		elif smoke_left <= 0.0:
			smoke_left = -1.0
