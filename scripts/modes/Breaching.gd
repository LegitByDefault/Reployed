extends Node3D

## See-through bullet holes in drywall and wood, and hut doors that open.

const MAX_HOLES := 32
const CODE := """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : source_color, repeat_enable;
uniform vec3 holes[32];
uniform int count = 0;
varying vec3 at;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float rim = 1.0;
	for (int i = 0; i < count; i++) {
		float d = distance(at, holes[i]);
		if (d < 0.06) {
			discard;
		}
		if (d < 0.1) {
			rim = 0.35;
		}
	}
	ALBEDO = texture(grain, vec2(at.x + at.z, at.y) * 0.4).rgb * rim;
	ROUGHNESS = 0.9;
}"""

var world: DeployedWorldController
var shader := Shader.new()
var walls := {}
var doors: Array[StaticBody3D] = []
var button: Button
var scan := 0.0
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	shader.code = CODE
	var layer := CanvasLayer.new()
	add_child(layer)
	button = Button.new()
	button.text = "DOOR"
	button.anchor_left = 0.5
	button.anchor_right = 0.5
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = 90.0
	button.offset_top = -240.0
	button.custom_minimum_size = Vector2(120, 52)
	button.visible = false
	button.pressed.connect(_use_door)
	layer.add_child(button)
	world.player.weapon_controller.shot_fired.connect(_on_shot)
	ready_to_run = true
	set_process(true)

## Hut fronts are two 3 m panels with a gap between them. Hang a door there.
func _hang_doors() -> void:
	var field := world.get_node_or_null("Battlefield")
	if not field or not doors.is_empty():
		return
	var fronts: Array = []
	for body in field.get_children():
		if body is StaticBody3D and body.get_child_count() > 0 and body.get_child(0) is CollisionShape3D:
			var shape: Shape3D = body.get_child(0).shape
			if shape is BoxShape3D and is_equal_approx(shape.size.x, 3.0) and is_equal_approx(shape.size.z, 0.25):
				fronts.append(body)
	for left in fronts:
		for right in fronts:
			if right.position.distance_to(left.position + Vector3(5, 0, 0)) < 0.1:
				_add_door(Vector3(left.position.x + 1.5, 0, left.position.z))

func _add_door(hinge: Vector3) -> void:
	var size := Vector3(2.0, 2.3, 0.08)
	var body := StaticBody3D.new()
	body.position = hinge
	body.set_meta("material", "wood")
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = Vector3(1.0, 1.15, 0)
	body.add_child(shape)
	var cube := BoxMesh.new()
	cube.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.36, 0.22, 0.11)
	var mesh := MeshInstance3D.new()
	mesh.mesh = cube
	mesh.material_override = paint
	mesh.position = shape.position
	body.add_child(mesh)
	add_child(body)
	doors.append(body)

func _near_door() -> int:
	for i in doors.size():
		if is_instance_valid(doors[i]) and world.player.global_position.distance_to(doors[i].position + Vector3(1, 0, 0)) < 2.2:
			return i
	return -1

func _use_door() -> void:
	var index := _near_door()
	if index < 0:
		return
	_swing(index)
	var net := world.get_node_or_null("Net")
	if net and net.get("other_in") == true:
		_swing.rpc(index)

@rpc("any_peer", "call_remote", "reliable")
func _swing(index: int) -> void:
	if index < doors.size() and is_instance_valid(doors[index]):
		var door := doors[index]
		var open: bool = door.rotation.y < 0.5
		create_tween().tween_property(door, "rotation:y", PI * 0.55 if open else 0.0, 0.35)

func _on_shot(point: Vector3, _zone: String) -> void:
	var from: Vector3 = world.player.camera.global_position
	var dir := (point - from).normalized()
	_pierce(point - dir * 0.3, dir)
	var net := world.get_node_or_null("Net")
	if net and net.get("other_in") == true:
		shared_hole.rpc(point - dir * 0.3, dir)

@rpc("any_peer", "call_remote", "unreliable")
func shared_hole(from: Vector3, dir: Vector3) -> void:
	if ready_to_run:
		_pierce(from, dir)

func _cast(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))

## Cuts an entry hole, and an exit hole on the far face.
func _pierce(from: Vector3, dir: Vector3) -> void:
	var hit := _cast(from, from + dir * 0.8)
	if hit.is_empty():
		return
	var wall: Node3D = hit["collider"]
	if wall.get_meta("material", "") not in ["drywall", "wood"]:
		return
	var entry: Vector3 = hit["position"]
	var back := _cast(entry + dir * 0.6, entry)
	var exit: Vector3 = back["position"] if back.get("collider") == wall else entry + dir * 0.25
	if not walls.has(wall):
		walls[wall] = _cut_material(wall)
	var data: Dictionary = walls[wall]
	for point in [entry, exit]:
		data["holes"].append(point)
		if data["holes"].size() > MAX_HOLES:
			data["holes"].pop_front()
	data["material"].set_shader_parameter("holes", PackedVector3Array(data["holes"]))
	data["material"].set_shader_parameter("count", data["holes"].size())
	_clear_marks.call_deferred(wall, entry)

## A flat bullet mark would cover the hole, so take it off.
func _clear_marks(wall: Variant, at: Vector3) -> void:
	if not is_instance_valid(wall):
		return
	for child in wall.get_children():
		if child is MeshInstance3D and child.mesh is QuadMesh and child.global_position.distance_to(at) < 0.15:
			child.queue_free()

func _cut_material(wall: Node3D) -> Dictionary:
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var base := Color(0.8, 0.77, 0.7) if wall.get_meta("material") == "drywall" else Color(0.4, 0.27, 0.15)
	for x in 64:
		for y in 64:
			image.set_pixel(x, y, base.darkened(randf() * 0.12 + (0.2 if x % 16 == 0 and base.r < 0.5 else 0.0)))
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("grain", ImageTexture.create_from_image(image))
	for child in wall.get_children():
		if child is MeshInstance3D and child.mesh is BoxMesh:
			child.material_override = material
	return {"material": material, "holes": []}

func _process(delta: float) -> void:
	scan -= delta
	if scan <= 0.0:
		scan = 1.0
		_hang_doors()
	button.visible = _near_door() >= 0
