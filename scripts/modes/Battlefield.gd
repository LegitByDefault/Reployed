extends Node3D

## Map types, penetration and ricochets, grenades, mines, dirt cover and fuel cans.

const SOFT := {"wood": 0.6, "drywall": 0.85, "block": 0.35}
const HARD := ["concrete", "rock", "steel", "tree"]
const COLORS := {
	"wood": Color(0.42, 0.28, 0.15), "drywall": Color(0.82, 0.8, 0.74), "block": Color(0.5, 0.5, 0.5),
	"concrete": Color(0.34, 0.35, 0.37), "rock": Color(0.3, 0.29, 0.27), "tree": Color(0.25, 0.17, 0.1),
	"soil": Color(0.33, 0.24, 0.14), "steel": Color(0.7, 0.1, 0.08), "leaf": Color(0.13, 0.27, 0.1),
}
# Keep the mission sites and the drop point clear.
const CLEAR := [Vector3(0, 0, 0), Vector3(0, 0, -45), Vector3(60, 0, -90), Vector3(-80, 0, -90), Vector3(80, 0, -90), Vector3(0, 0, -115)]

var world: DeployedWorldController
var paints := {}
var built := false
var frags := 1
var mines_left := 1
var aiming := -1
var dots: Array[MeshInstance3D] = []
var mines := {}
var mine_count := 0
var digging := 0.0
var dig_spot := Vector3.ZERO
var ask := 0.0
var buttons := {}
var note: Label
var ready_to_run := false

func _ready() -> void:
	set_physics_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	for item in StashManager.stash_items:
		if item.get("id") == "frag":
			frags += 1
		elif item.get("id") == "claymore":
			mines_left += 1
	var layer := CanvasLayer.new()
	add_child(layer)
	var x := -420.0
	for id in ["NADE", "MINE", "DIG"]:
		var b := Button.new()
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.anchor_left = 1.0
		b.anchor_right = 1.0
		b.offset_left = x
		b.offset_top = 64.0
		b.custom_minimum_size = Vector2(120, 56)
		layer.add_child(b)
		buttons[id] = b
		x += 132.0
	note = Label.new()
	note.anchor_left = 1.0
	note.anchor_right = 1.0
	note.offset_left = -420.0
	note.offset_top = 126.0
	layer.add_child(note)
	_labels()
	for i in 24:
		var dot := _ball(0.07, Vector3.ZERO, Color(1, 0.8, 0.2))
		dot.visible = false
		dots.append(dot)
	world.player.weapon_controller.shot_fired.connect(_on_shot)
	ready_to_run = true
	set_physics_process(true)
	if multiplayer.is_server():
		_build_map(str(GameConfig.match_settings.get("map", "Countryside")))

func _labels() -> void:
	buttons["NADE"].text = "NADE %d" % frags
	buttons["MINE"].text = "MINE %d" % mines_left
	buttons["DIG"].text = "DIG"

func _paint(color: Color) -> StandardMaterial3D:
	if not paints.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		paints[color] = material
	return paints[color]

func _ball(radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _paint(color)
	node.position = pos
	add_child(node)
	return node

func _solid(size: Vector3, pos: Vector3, kind: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.set_meta("material", kind)
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	body.add_child(shape)
	var cube := BoxMesh.new()
	cube.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = cube
	mesh.material_override = _paint(COLORS[kind])
	body.add_child(mesh)
	add_child(body)
	return body

func _hut(at: Vector3, kind: String, height: float) -> void:
	_solid(Vector3(8, height, 0.25), at + Vector3(0, height / 2.0, -3), kind)
	_solid(Vector3(0.25, height, 6), at + Vector3(-4, height / 2.0, 0), kind)
	_solid(Vector3(0.25, height, 6), at + Vector3(4, height / 2.0, 0), kind)
	_solid(Vector3(3, height, 0.25), at + Vector3(-2.5, height / 2.0, 3), kind)
	_solid(Vector3(3, height, 0.25), at + Vector3(2.5, height / 2.0, 3), kind)

func _spot(dice: RandomNumberGenerator) -> Vector3:
	for attempt in 20:
		var at := Vector3(dice.randf_range(-170, 170), 0, dice.randf_range(-170, 170))
		var free := true
		for keep in CLEAR:
			if at.distance_to(keep) < 28.0:
				free = false
		if free:
			return at
	return Vector3(180, 0, 180)

## The same seed on both phones gives the same map.
func _build_map(kind: String) -> void:
	if built:
		return
	built = true
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(kind)
	var huts: int = {"Countryside": 5, "Village": 16, "City": 34, "Mountains": 3}.get(kind, 5)
	var trees: int = {"Countryside": 90, "Village": 45, "City": 8, "Mountains": 70}.get(kind, 90)
	for i in huts:
		var walls: String = ["wood", "drywall", "block", "concrete"][dice.randi() % 4]
		_hut(_spot(dice), walls, dice.randf_range(8.0, 18.0) if kind == "City" else 3.0)
	for i in trees:
		var at := _spot(dice)
		_solid(Vector3(0.6, 5, 0.6), at + Vector3(0, 2.5, 0), "tree")
		_ball(dice.randf_range(1.6, 2.6), at + Vector3(0, 5.8, 0), COLORS["leaf"])
	for i in 25:
		var size := Vector3(dice.randf_range(1, 3), dice.randf_range(0.6, 2), dice.randf_range(1, 3))
		_solid(size, _spot(dice) + Vector3(0, size.y / 2.0, 0), "rock")
	if kind == "Mountains":
		for i in 12:
			var radius := dice.randf_range(14.0, 26.0)
			var body := StaticBody3D.new()
			body.position = _spot(dice) + Vector3(0, -radius * 0.65, 0)
			body.set_meta("material", "rock")
			var sphere := SphereShape3D.new()
			sphere.radius = radius
			var shape := CollisionShape3D.new()
			shape.shape = sphere
			body.add_child(shape)
			add_child(body)
			_ball(radius, body.position, COLORS["soil"])
	for i in 10:
		var can := _solid(Vector3(0.5, 0.8, 0.5), _spot(dice) * 0.6 + Vector3(0, 0.4, 0), "steel")
		can.set_meta("fuel", true)
		can.name = "Fuel%d" % i

func _linked() -> bool:
	var net := world.get_node_or_null("Net")
	return net != null and net.get("other_in") == true

@rpc("any_peer", "call_remote", "reliable")
func ask_map() -> void:
	if ready_to_run and multiplayer.is_server():
		use_map.rpc(str(GameConfig.match_settings.get("map", "Countryside")))

@rpc("authority", "call_remote", "reliable")
func use_map(kind: String) -> void:
	if ready_to_run:
		_build_map(kind)

func _ray(from: Vector3, to: Vector3, skip: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(query)

## Rounds pass through soft walls and glance off hard ones.
func _on_shot(point: Vector3, _zone: String) -> void:
	var from: Vector3 = world.player.camera.global_position
	var dir := (point - from).normalized()
	var hit := _ray(from, point + dir * 0.2, [world.player.get_rid()])
	var collider: Object = hit.get("collider")
	if not collider:
		return
	if collider.has_meta("fuel"):
		_blow_can(str(collider.name))
		if _linked():
			blow_can.rpc(str(collider.name))
		return
	if not collider.has_meta("material"):
		return
	var kind: String = collider.get_meta("material")
	var damage: float = world.player.weapon_controller.damage
	var next := Vector3.ZERO
	var strength := 0.0
	# Stud framing inside a drywall can still deflect the round.
	if kind in HARD or (kind == "drywall" and randf() < 0.25):
		next = dir.bounce(hit["normal"])
		strength = 0.35
	elif SOFT.has(kind):
		next = (dir + Vector3(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05), randf_range(-0.05, 0.05))).normalized()
		strength = SOFT[kind]
	if strength <= 0.0:
		return
	var start: Vector3 = hit["position"] + next * 0.45
	var second := _ray(start, start + next * 60.0, [world.player.get_rid()])
	var end: Vector3 = second.get("position", start + next * 20.0)
	_tracer(start, end)
	var struck: Object = second.get("collider")
	if struck and struck.has_method("apply_shot"):
		struck.apply_shot(damage * strength, false)

func _tracer(from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 0.1:
		return
	var cube := BoxMesh.new()
	cube.size = Vector3(0.03, 0.03, from.distance_to(to))
	var line := MeshInstance3D.new()
	line.mesh = cube
	line.material_override = _paint(Color(1, 0.85, 0.4))
	add_child(line)
	line.look_at_from_position((from + to) / 2.0, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	get_tree().create_timer(0.08).timeout.connect(line.queue_free)

func _input(event: InputEvent) -> void:
	if not ready_to_run or not event is InputEventScreenTouch:
		return
	if event.pressed:
		for id in buttons:
			if buttons[id].get_global_rect().has_point(event.position):
				if id == "NADE" and frags > 0:
					aiming = event.index
				elif id == "MINE":
					place_mine()
				elif id == "DIG":
					digging = 4.0
					dig_spot = world.player.global_position
				get_viewport().set_input_as_handled()
	elif event.index == aiming:
		aiming = -1
		throw_grenade()

func _launch() -> Array[Vector3]:
	var cam: Camera3D = world.player.camera
	var forward := -cam.global_transform.basis.z
	return [world.player.global_position + Vector3.UP * 1.5, forward * 17.0 + Vector3.UP * 5.0]

func throw_grenade() -> void:
	for dot in dots:
		dot.visible = false
	if frags <= 0:
		return
	frags -= 1
	_labels()
	var start := _launch()
	_fly(start[0], start[1])
	if _linked():
		remote_grenade.rpc(start[0], start[1])

@rpc("any_peer", "call_remote", "reliable")
func remote_grenade(pos: Vector3, velocity: Vector3) -> void:
	if ready_to_run:
		_fly(pos, velocity)

func _fly(pos: Vector3, velocity: Vector3) -> void:
	var ball := _ball(0.12, pos, Color(0.15, 0.2, 0.1))
	var age := 0.0
	while age < 3.5 and is_inside_tree():
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		var step := get_physics_process_delta_time()
		age += step
		velocity.y -= 9.8 * step
		var hit := _ray(ball.position, ball.position + velocity * step, [world.player.get_rid()])
		if hit.is_empty():
			ball.position += velocity * step
		else:
			velocity = velocity.bounce(hit["normal"]) * 0.45
	_explode(ball.position)
	ball.queue_free()

func _shielded(at: Vector3, target: Node3D) -> bool:
	var hit := _ray(at + Vector3.UP * 0.4, target.global_position + Vector3.UP, [])
	var collider: Object = hit.get("collider")
	return collider != null and collider != target and collider.get_meta("material", "") in ["concrete", "rock", "soil", "block"]

func _explode(at: Vector3) -> void:
	var flash := _ball(0.5, at, Color(1, 0.6, 0.15))
	var tween := create_tween()
	tween.tween_property(flash, "scale", Vector3.ONE * 8.0, 0.18)
	tween.tween_callback(flash.queue_free)
	for bot in world.find_children("*", "CharacterBody3D", true, false):
		if bot is DeployedBotController and bot.global_position.distance_to(at) < 8.0 and not _shielded(at, bot):
			bot.apply_shot(140.0 * (1.0 - bot.global_position.distance_to(at) / 8.0), true)
	var player := world.player
	var distance := player.global_position.distance_to(at)
	if distance < 8.0 and not _shielded(at, player):
		player.limb_damage.apply_hit("torso", 120.0 * (1.0 - distance / 8.0), true)
	# Wood and drywall near the blast come apart.
	for child in get_children():
		if child is StaticBody3D and child.get_meta("material", "") in ["wood", "drywall"] and child.position.distance_to(at) < 5.0:
			child.queue_free()

func _blow_can(id: String) -> void:
	var can := get_node_or_null(id)
	if can and not can.is_queued_for_deletion():
		var at: Vector3 = can.position
		can.queue_free()
		_explode(at)

@rpc("any_peer", "call_remote", "reliable")
func blow_can(id: String) -> void:
	if ready_to_run:
		_blow_can(id)

func place_mine() -> void:
	if mines_left <= 0:
		return
	mines_left -= 1
	mine_count += 1
	_labels()
	var id := "%d-%d" % [multiplayer.get_unique_id(), mine_count]
	var at := world.player.global_position
	_add_mine(id, at, true)
	if _linked():
		remote_mine.rpc(id, at)

func _add_mine(id: String, at: Vector3, own: bool) -> void:
	# Only a patch of disturbed soil shows.
	var patch := _ball(0.45, at, Color(0.22, 0.15, 0.08))
	patch.scale.y = 0.08
	mines[id] = {"pos": at, "own": own, "arm": 3.0, "patch": patch}

@rpc("any_peer", "call_remote", "reliable")
func remote_mine(id: String, at: Vector3) -> void:
	if ready_to_run:
		_add_mine(id, at, false)

@rpc("any_peer", "call_remote", "reliable")
func trip_mine(id: String) -> void:
	if ready_to_run:
		_trip(id)

func _trip(id: String) -> void:
	if mines.has(id):
		var mine: Dictionary = mines[id]
		mines.erase(id)
		mine["patch"].queue_free()
		_explode(mine["pos"])

## No terrain carving yet: digging throws up a ring of dirt to lie behind.
func dig() -> void:
	var at := world.player.global_position
	for side in [Vector3(0, 0, -1.3), Vector3(0, 0, 1.3), Vector3(-1.3, 0, 0), Vector3(1.3, 0, 0)]:
		var size := Vector3(2.0, 0.6, 0.5) if side.x == 0.0 else Vector3(0.5, 0.6, 2.0)
		_solid(size, at + side + Vector3(0, 0.3, 0), "soil")

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() and not built and _linked():
		ask -= delta
		if ask <= 0.0:
			ask = 1.0
			ask_map.rpc_id(1)
	if aiming >= 0:
		var start := _launch()
		for i in dots.size():
			var t := float(i) * 0.08
			dots[i].position = start[0] + start[1] * t + Vector3.DOWN * 4.9 * t * t
			dots[i].visible = dots[i].position.y > 0.0
	if digging > 0.0:
		if world.player.global_position.distance_to(dig_spot) > 0.4:
			digging = 0.0
			note.text = "Digging stopped: you moved."
		else:
			digging -= delta
			note.text = "Digging... %ds" % ceili(digging)
			if digging <= 0.0:
				dig()
				note.text = "Dug in."
	for id in mines.keys():
		if not mines.has(id):
			continue
		var mine: Dictionary = mines[id]
		mine["arm"] -= delta
		if mine["arm"] > 0.0:
			continue
		var tripped := false
		if mine["own"]:
			for bot in world.find_children("*", "CharacterBody3D", true, false):
				if bot is DeployedBotController and bot.global_position.distance_to(mine["pos"]) < 1.6:
					tripped = true
		elif world.player.global_position.distance_to(mine["pos"]) < 1.4:
			tripped = true
		if tripped:
			_trip(id)
			if _linked():
				trip_mine.rpc(id)
