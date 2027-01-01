extends Node3D

## Solo prototype: you are the rescue team, bots are the captors.

const HOUSE := Vector3(60, 0, -90)

var world: DeployedWorldController
var hostage: CharacterBody3D
var blindfold: MeshInstance3D
var captors: Array[Node] = []
var label: Label
var tied := true
var following := false
var ordered := false
var target := Vector3.ZERO
var alarm_left := 30.0
var done := false

func _ready() -> void:
	world = get_parent()
	world.extraction_pad.monitoring = false
	world.drop_and_zone.min_zone_radius = world.drop_and_zone.zone_radius
	_build_house()
	_build_hostage()
	var scene: PackedScene = load("res://scenes/DeployedBot.tscn")
	var count := 3 if bool(GameConfig.match_settings.get("bots_enabled", true)) else 0
	for i in count:
		var bot: Node3D = scene.instantiate()
		bot.set("patrol_radius", 8.0)
		bot.position = HOUSE + Vector3(-8 + i * 8, 1.5, 7)
		add_child(bot)
		captors.append(bot)
	_build_hud()

func _box(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	body.add_child(shape)
	var cube := BoxMesh.new()
	cube.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = cube
	body.add_child(mesh)
	add_child(body)

func _build_house() -> void:
	_box(Vector3(10, 3, 0.3), HOUSE + Vector3(0, 1.5, -4))
	_box(Vector3(0.3, 3, 8), HOUSE + Vector3(-5, 1.5, 0))
	_box(Vector3(0.3, 3, 8), HOUSE + Vector3(5, 1.5, 0))
	_box(Vector3(3.8, 3, 0.3), HOUSE + Vector3(-3.1, 1.5, 4))
	_box(Vector3(3.8, 3, 0.3), HOUSE + Vector3(3.1, 1.5, 4))
	for i in 60:
		var offset := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(16.0, 45.0)
		_box(Vector3(0.7, 7, 0.7), HOUSE + offset + Vector3(0, 3.5, 0))

func _build_hostage() -> void:
	hostage = CharacterBody3D.new()
	hostage.position = HOUSE + Vector3(0, 1.0, -2)
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	hostage.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = CapsuleMesh.new()
	hostage.add_child(mesh)
	var band := BoxMesh.new()
	band.size = Vector3(0.7, 0.18, 0.7)
	blindfold = MeshInstance3D.new()
	blindfold.mesh = band
	blindfold.position.y = 0.65
	var black := StandardMaterial3D.new()
	black.albedo_color = Color.BLACK
	blindfold.material_override = black
	hostage.add_child(blindfold)
	add_child(hostage)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bar := VBoxContainer.new()
	bar.position = Vector2(24, 90)
	layer.add_child(bar)
	label = Label.new()
	bar.add_child(label)
	for entry in [["UNTIE / PUSH", _grab], ["REMOVE BLINDFOLD", _unmask], ["VC", _voice]]:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(220, 64)
		b.pressed.connect(entry[1])
		bar.add_child(b)

func _near() -> bool:
	return world.player.global_position.distance_to(hostage.global_position) < 2.5

func _grab() -> void:
	if done or not _near():
		return
	tied = false
	if blindfold.visible:
		var push := hostage.global_position - world.player.global_position
		push.y = 0.0
		target = hostage.global_position + push.normalized() * 2.0
		ordered = true

func _unmask() -> void:
	if not done and _near():
		blindfold.visible = false

## Aim at ground to send him there; aim at him or the sky to call him to you.
func _voice() -> void:
	if done or tied or blindfold.visible:
		return
	var cam: Camera3D = world.player.camera
	var from := cam.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - cam.global_transform.basis.z * 80.0)
	query.exclude = [world.player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	ordered = not hit.is_empty() and hit["collider"] != hostage
	following = not ordered
	if ordered:
		target = hit["position"]

func _physics_process(delta: float) -> void:
	if done:
		return
	var player := world.player
	if not tied and not blindfold.visible and not ordered and _near():
		following = true
	var goal := hostage.global_position
	if ordered:
		goal = target
	elif following:
		goal = player.global_position
	var move := goal - hostage.global_position
	move.y = 0.0
	var stop := 1.5 if following else 0.3
	var velocity := move.normalized() * 2.0 if move.length() > stop else Vector3.ZERO
	velocity.y = -4.0
	hostage.velocity = velocity
	hostage.move_and_slide()

	var alive := captors.filter(func(c: Variant) -> bool: return is_instance_valid(c)).size()
	if alive > 0 and player.global_position.distance_to(HOUSE) < 20.0:
		alarm_left -= delta
		if alarm_left <= 0.0:
			_finish("The captors killed the hostage. Mission failed.", 0)
			return
	var state := "tied" if tied else ("blindfolded" if blindfold.visible else "free")
	var warning := " | Captors act in %ds" % ceili(alarm_left) if alarm_left < 30.0 and alive > 0 else ""
	label.text = "Hostage: %s, %.0fm | Captors: %d%s\nGet him to the extraction pad." % [
		state, player.global_position.distance_to(hostage.global_position), alive, warning]

	var pad := world.extraction_pad.global_position
	if hostage.global_position.distance_to(pad) < 5.0 and player.global_position.distance_to(pad) < 8.0:
		_finish("Hostage rescued! +$1500", 1500)

func _finish(text: String, reward: int) -> void:
	done = true
	world.finish_raid(text, reward)
