extends Node3D

## Lasting bullet marks per material, shotgun pellets, rockets, silent weapons and the knife.

const MAX_MARKS := 200
# Surface colour of the mark, centre colour, size, debris colour.
const LOOKS := {
	"wood": [Color(0.72, 0.55, 0.32), Color(0.08, 0.05, 0.02), 0.16, Color(0.6, 0.45, 0.25)],
	"stone": [Color(0.72, 0.7, 0.66), Color(0.18, 0.17, 0.16), 0.22, Color(0.55, 0.53, 0.5)],
	"metal": [Color(0.85, 0.87, 0.9), Color(0.05, 0.05, 0.06), 0.11, Color(1.0, 0.8, 0.3)],
	"drywall": [Color(0.97, 0.96, 0.93), Color(0.2, 0.18, 0.16), 0.17, Color(0.95, 0.94, 0.9)],
	"dirt": [Color(0.24, 0.17, 0.09), Color(0.08, 0.05, 0.02), 0.26, Color(0.4, 0.3, 0.18)],
	"body": [Color(0.38, 0.02, 0.02), Color(0.12, 0.0, 0.0), 0.1, Color(0.45, 0.03, 0.03)],
}

var world: DeployedWorldController
var textures := {}
var marks: Array[Node] = []
var shot_sound: AudioStream
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	for kind in LOOKS:
		textures[kind] = _mark_texture(kind)
	var layer := CanvasLayer.new()
	add_child(layer)
	var knife := Button.new()
	knife.text = "KNIFE"
	knife.anchor_left = 0.5
	knife.anchor_right = 0.5
	knife.anchor_top = 1.0
	knife.anchor_bottom = 1.0
	knife.offset_left = -300.0
	knife.offset_top = -150.0
	knife.custom_minimum_size = Vector2(110, 52)
	knife.pressed.connect(_stab)
	layer.add_child(knife)
	world.player.weapon_controller.shot_fired.connect(_on_shot)
	ready_to_run = true
	set_process(true)

func _mark_texture(kind: String) -> ImageTexture:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var ring: Color = LOOKS[kind][0]
	for x in 64:
		for y in 64:
			var offset := Vector2(x - 32, y - 32)
			var reach := 22.0 + sin(offset.angle() * 7.0) * 6.0 + randf_range(-4.0, 4.0)
			if offset.length() < 9.0:
				image.set_pixel(x, y, LOOKS[kind][1])
			elif offset.length() < reach:
				image.set_pixel(x, y, Color(ring.darkened(randf() * 0.35), 0.9))
	# Stone, drywall and wood crack or splinter outward from the hole.
	if kind in ["stone", "drywall", "wood"]:
		for i in 5:
			var angle := randf() * TAU
			for step in range(9, 31):
				var at := Vector2(32, 32) + Vector2(step, sin(step * 0.6) * 1.5).rotated(angle)
				image.set_pixel(clampi(int(at.x), 0, 63), clampi(int(at.y), 0, 63), LOOKS[kind][1])
	return ImageTexture.create_from_image(image)

func _kind(collider: Object) -> String:
	if collider is DeployedBotController or collider.get("peer") != null or collider.get("sync") != null:
		return "body"
	if collider.get("bike") != null:
		return "metal"
	var material: String = collider.get_meta("material", "soil")
	if material in ["rock", "concrete", "block"]:
		return "stone"
	if material in ["wood", "tree"]:
		return "wood"
	if material == "steel":
		return "metal"
	return "drywall" if material == "drywall" else "dirt"

func _mark(parent: Node, kind: String, at: Vector3, normal: Vector3) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = textures[kind]
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	if kind == "metal":
		paint.metallic = 0.8
		paint.roughness = 0.3
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * float(LOOKS[kind][2])
	quad.material = paint
	var mark := MeshInstance3D.new()
	mark.mesh = quad
	parent.add_child(mark)
	mark.look_at_from_position(at + normal * 0.012, at - normal, Vector3.UP if absf(normal.y) < 0.99 else Vector3.RIGHT)
	mark.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	marks.append(mark)
	if marks.size() > MAX_MARKS:
		var old: Variant = marks.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	_debris(kind, at, normal)

func _debris(kind: String, at: Vector3, normal: Vector3) -> void:
	var view := world.get_node_or_null("SoldierView")
	if not view or view.get("ready_to_run") != true:
		return
	for i in 5:
		var drift := normal * randf_range(0.15, 0.6) + Vector3(randf_range(-0.25, 0.25), randf_range(-0.1, 0.35), randf_range(-0.25, 0.25))
		view._puff(at, LOOKS[kind][3], 0.012 if kind == "metal" else 0.03, drift, 0.35)

func _linked() -> bool:
	var net := world.get_node_or_null("Net")
	return net != null and net.get("other_in") == true

func _cast(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [world.player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)

func _leave_mark(hit: Dictionary) -> void:
	if hit.is_empty():
		return
	var collider: Node = hit["collider"]
	var kind := _kind(collider)
	# Marks ride along with whatever they are on.
	_mark(collider, kind, hit["position"], hit["normal"])
	if kind != "body" and _linked():
		shared_mark.rpc(kind, hit["position"], hit["normal"])

@rpc("any_peer", "call_remote", "unreliable")
func shared_mark(kind: String, at: Vector3, normal: Vector3) -> void:
	if ready_to_run and LOOKS.has(kind):
		_mark(self, kind, at, normal)

func _gun() -> String:
	var arsenal := world.get_node_or_null("Arsenal")
	return arsenal.slots[arsenal.held] if arsenal and arsenal.get("ready_to_run") == true else ""

func _on_shot(point: Vector3, _zone: String) -> void:
	var from: Vector3 = world.player.camera.global_position
	var dir := (point - from).normalized()
	_leave_mark(_cast(from, point + dir * 0.2))
	if _gun() == "shotgun":
		for i in 8:
			var spread := (dir + Vector3(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05), randf_range(-0.05, 0.05))).normalized()
			var hit := _cast(from, from + spread * 45.0)
			_leave_mark(hit)
			if not hit.is_empty() and hit["collider"].has_method("apply_shot"):
				hit["collider"].apply_shot(world.player.weapon_controller.damage, false)
	elif _gun() == "rpg":
		rocket(point)
		if _linked():
			rocket.rpc(point)

@rpc("any_peer", "call_remote", "reliable")
func rocket(at: Vector3) -> void:
	var field := world.get_node_or_null("Battlefield") if ready_to_run else null
	if field:
		field._explode(at)

## From behind, the knife kills outright. It makes no noise bots can hear.
func _stab() -> void:
	var player := world.player
	var forward: Vector3 = -player.camera.global_basis.z
	forward.y = 0.0
	for node in world.find_children("*", "CollisionObject3D", true, false):
		if _kind(node) != "body":
			continue
		var to: Vector3 = node.global_position - player.global_position
		if to.length() > 2.0 or forward.angle_to(Vector3(to.x, 0, to.z)) > 0.9:
			continue
		var behind: bool = (-node.global_basis.z).dot(to.normalized()) > 0.3
		node.apply_shot(250.0 if behind else 55.0, false)
		_debris("body", node.global_position + Vector3.UP * 1.2, -to.normalized())
		return

func _process(_delta: float) -> void:
	var feel := world.get_node_or_null("WeaponFeel")
	if not feel or feel.get("ready_to_run") != true:
		return
	if not shot_sound:
		shot_sound = feel.sounds["shot"]
	var silent := _gun() in ["bow", "crossbow"]
	feel.sounds["shot"] = feel.sounds["click"] if silent else shot_sound
	if silent:
		for bot in world.find_children("*", "CharacterBody3D", true, false):
			if bot is DeployedBotController:
				bot.gunshot_hearing_range = 8.0
