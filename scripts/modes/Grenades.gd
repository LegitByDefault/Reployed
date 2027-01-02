extends "res://scripts/modes/Battlefield.gd"

## Smoke, flashbang and incendiary grenades alongside the frag.

const KINDS := ["frag", "smoke", "flash", "fire"]
const COSTS := {"frag": 0, "smoke": 400, "flash": 800, "fire": 1500}

var kind := 0
var clouds: Array[Vector3] = []
var kind_button: Button

func _setup() -> void:
	super()
	var layer := CanvasLayer.new()
	add_child(layer)
	kind_button = Button.new()
	kind_button.anchor_left = 1.0
	kind_button.anchor_right = 1.0
	kind_button.offset_left = -420.0
	kind_button.offset_top = 150.0
	kind_button.custom_minimum_size = Vector2(160, 48)
	kind_button.pressed.connect(func() -> void:
		kind = (kind + 1) % KINDS.size()
		_labels())
	layer.add_child(kind_button)
	_labels()

func _labels() -> void:
	super()
	if not kind_button:
		return
	var current: String = KINDS[kind]
	kind_button.text = "%s %s" % [current.to_upper(), "" if current == "frag" else "$%d" % COSTS[current]]
	if current != "frag":
		buttons["NADE"].text = current.to_upper()

func _input(event: InputEvent) -> void:
	# Special grenades are paid for per throw, so they work with no frags left.
	if ready_to_run and kind != 0 and event is InputEventScreenTouch and event.pressed and buttons["NADE"].get_global_rect().has_point(event.position):
		aiming = event.index
		get_viewport().set_input_as_handled()
		return
	super(event)

func throw_grenade() -> void:
	var current: String = KINDS[kind]
	if current == "frag":
		super()
		return
	for dot in dots:
		dot.visible = false
	if StashManager.cash < COSTS[current]:
		note.text = "Not enough cash."
		return
	StashManager.cash -= COSTS[current]
	StashManager.save_stash()
	var start := _launch()
	_toss(current, start[0], start[1])
	if _linked():
		remote_special.rpc(current, start[0], start[1])

@rpc("any_peer", "call_remote", "reliable")
func remote_special(what: String, pos: Vector3, velocity: Vector3) -> void:
	if ready_to_run and COSTS.has(what):
		_toss(what, pos, velocity)

func _toss(what: String, pos: Vector3, velocity: Vector3) -> void:
	var ball := _ball(0.12, pos, Color(0.6, 0.62, 0.65))
	var age := 0.0
	while age < 2.5:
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
	var at := ball.position
	ball.queue_free()
	if what == "smoke":
		_smoke(at)
	elif what == "flash":
		_flashbang(at)
	else:
		_fire(at)

func _cloud(at: Vector3, color: Color, amount: int, size: float, rise: float, seconds: float) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var puff := SphereMesh.new()
	puff.radius = size
	puff.height = size * 2.0
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = paint
	var cloud := CPUParticles3D.new()
	cloud.mesh = puff
	cloud.amount = amount
	cloud.lifetime = 2.5
	cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	cloud.emission_sphere_radius = 2.0
	cloud.direction = Vector3.UP
	cloud.gravity = Vector3(0, rise, 0)
	cloud.initial_velocity_max = 0.6
	cloud.position = at
	add_child(cloud)
	get_tree().create_timer(seconds).timeout.connect(cloud.queue_free)

func _smoke(at: Vector3) -> void:
	_cloud(at, Color(0.75, 0.76, 0.78, 0.55), 70, 1.1, 0.25, 20.0)
	clouds.append(at)
	await get_tree().create_timer(20.0).timeout
	clouds.erase(at)

func _flashbang(at: Vector3) -> void:
	if world.player.global_position.distance_to(at) < 12.0 and not _shielded(at, world.player):
		var layer := CanvasLayer.new()
		layer.layer = 8
		add_child(layer)
		var white := ColorRect.new()
		white.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(white)
		white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var tween := create_tween()
		tween.tween_property(white, "modulate:a", 0.0, 3.5).set_ease(Tween.EASE_IN)
		tween.tween_callback(layer.queue_free)
	for bot in world.find_children("*", "CharacterBody3D", true, false):
		if bot is DeployedBotController and bot.global_position.distance_to(at) < 10.0 and not _shielded(at, bot):
			bot.set_physics_process(false)
			get_tree().create_timer(4.0).timeout.connect(func() -> void:
				if is_instance_valid(bot):
					bot.set_physics_process(true))

func _fire(at: Vector3) -> void:
	_cloud(at, Color(1.0, 0.45, 0.05, 0.8), 60, 0.3, 2.5, 8.0)
	for tick in 16:
		await get_tree().create_timer(0.5).timeout
		if world.player.global_position.distance_to(at) < 3.5:
			world.player.limb_damage.apply_hit("torso", 6.0, false)
		for bot in world.find_children("*", "CharacterBody3D", true, false):
			if bot is DeployedBotController and bot.global_position.distance_to(at) < 3.5:
				bot.apply_shot(8.0)

func _physics_process(delta: float) -> void:
	super(delta)
	# Bots cannot see through smoke.
	for at in clouds:
		for bot in world.find_children("*", "CharacterBody3D", true, false):
			if bot is DeployedBotController and (bot.global_position.distance_to(at) < 7.0 or world.player.global_position.distance_to(at) < 5.0):
				bot.aggro_range = 2.0
