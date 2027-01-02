extends Node3D

## Vault walls, mantle onto rocks, and climb watchtower ladders.

const TOWERS := [Vector3(-40, 0, -25), Vector3(45, 0, -35), Vector3(0, 0, 70)]
const TOWER_TOP := 6.0
const REACH_UP := 3.3

var world: DeployedWorldController
var button: Button
var stick := Vector2.ZERO
var ladder := Vector3.INF
var busy := false
var ledge := Vector3.INF
var paint := StandardMaterial3D.new()
var ready_to_run := false

func _ready() -> void:
	set_physics_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	paint.albedo_color = Color(0.38, 0.26, 0.14)
	for at in TOWERS:
		_build_tower(at)
	var layer := CanvasLayer.new()
	add_child(layer)
	button = Button.new()
	button.anchor_left = 0.5
	button.anchor_right = 0.5
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = -70.0
	button.offset_top = -300.0
	button.custom_minimum_size = Vector2(140, 52)
	button.visible = false
	button.pressed.connect(_pressed)
	layer.add_child(button)
	world.touch_controls.move_vector_changed.connect(func(vec: Vector2) -> void: stick = vec)
	ready_to_run = true
	set_physics_process(true)

func _solid(size: Vector3, pos: Vector3, collide: bool = true) -> void:
	var cube := BoxMesh.new()
	cube.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = cube
	mesh.material_override = paint
	if not collide:
		mesh.position = pos
		add_child(mesh)
		return
	var body := StaticBody3D.new()
	body.position = pos
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	body.add_child(shape)
	body.add_child(mesh)
	add_child(body)

func _build_tower(at: Vector3) -> void:
	for x in [-1.5, 1.5]:
		for z in [-1.5, 1.5]:
			_solid(Vector3(0.25, TOWER_TOP, 0.25), at + Vector3(x, TOWER_TOP / 2.0, z))
	_solid(Vector3(3.5, 0.25, 3.5), at + Vector3(0, TOWER_TOP, 0))
	# Low rails on three sides; the ladder side stays open.
	_solid(Vector3(3.5, 0.5, 0.12), at + Vector3(0, TOWER_TOP + 0.55, -1.7))
	_solid(Vector3(0.12, 0.5, 3.5), at + Vector3(-1.7, TOWER_TOP + 0.55, 0))
	_solid(Vector3(0.12, 0.5, 3.5), at + Vector3(1.7, TOWER_TOP + 0.55, 0))
	for x in [-0.35, 0.35]:
		_solid(Vector3(0.08, TOWER_TOP + 1.0, 0.08), at + Vector3(x, (TOWER_TOP + 1.0) / 2.0, 1.95), false)
	for i in 16:
		_solid(Vector3(0.7, 0.06, 0.06), at + Vector3(0, 0.35 + i * 0.4, 1.95), false)

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [world.player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)

func _forward() -> Vector3:
	var dir: Vector3 = -world.player.camera.global_basis.z
	dir.y = 0.0
	return dir.normalized()

## Finds the top of whatever is in front, if it is low enough to get over.
func _find_ledge() -> Vector3:
	var feet := world.player.global_position
	var dir := _forward()
	var wall := _ray(feet + Vector3.UP * 0.5, feet + Vector3.UP * 0.5 + dir * 1.2)
	if wall.is_empty():
		return Vector3.INF
	var over: Vector3 = wall["position"] + dir * 0.1
	var top := _ray(Vector3(over.x, feet.y + REACH_UP + 0.2, over.z), Vector3(over.x, feet.y + 0.4, over.z))
	if top.is_empty():
		return Vector3.INF
	var height: float = top["position"].y - feet.y
	return top["position"] if height > 0.45 and height <= REACH_UP else Vector3.INF

func _near_ladder() -> Vector3:
	var at := world.player.global_position
	for tower in TOWERS:
		var foot: Vector3 = tower + Vector3(0, 0, 2.4)
		if Vector2(at.x - foot.x, at.z - foot.z).length() < 1.2 and at.y < 1.5:
			return foot
	return Vector3.INF

func _blocked() -> bool:
	var view := world.get_node_or_null("SoldierView")
	var rides := world.get_node_or_null("Vehicles")
	return world._is_down or (view and view.get("limp") == true) or (view and view.get("stance") == 2) or (rides and rides.get("driving") != null and rides.driving >= 0)

func _pressed() -> void:
	if busy or _blocked():
		return
	var player := world.player
	if ladder != Vector3.INF:
		_let_go()
	elif _near_ladder() != Vector3.INF:
		ladder = _near_ladder()
		player.set_physics_process(false)
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(ladder.x, player.global_position.y, ladder.z)
	elif ledge != Vector3.INF:
		busy = true
		player.set_physics_process(false)
		player.velocity = Vector3.ZERO
		var dir := _forward()
		var up := Vector3(player.global_position.x, ledge.y + 0.15, player.global_position.z)
		var climb_time := 0.25 + (ledge.y - player.global_position.y) * 0.25
		var tween := create_tween()
		tween.tween_property(player, "global_position", up, climb_time)
		tween.tween_property(player, "global_position", up + dir * 1.1, 0.3)
		tween.tween_callback(func() -> void:
			busy = false
			player.set_physics_process(true))

func _let_go() -> void:
	ladder = Vector3.INF
	world.player.set_physics_process(true)

func _physics_process(delta: float) -> void:
	var player := world.player
	if ladder != Vector3.INF:
		if _blocked():
			_let_go()
			return
		player.global_position.y = maxf(0.0, player.global_position.y - stick.y * 2.2 * delta)
		if player.global_position.y >= TOWER_TOP + 0.2:
			# Step off the ladder onto the platform.
			player.global_position = ladder + Vector3(0, TOWER_TOP + 0.3, -1.6)
			_let_go()
		button.text = "LET GO"
		return
	ledge = Vector3.INF if busy or _blocked() else _find_ledge()
	var by_ladder := _near_ladder() != Vector3.INF
	button.visible = not busy and not _blocked() and (by_ladder or ledge != Vector3.INF)
	button.text = "LADDER" if by_ladder else "CLIMB"
