extends CanvasLayer

## Settings button available on every screen. Developer tools are hidden inside it.

const SAVE_PATH := "user://settings.cfg"
const HOLD_SECONDS := 30.0
const ITEMS := ["Frag grenade", "Claymore", "5.56 magazine", "Manpack radio", "Night vision"]
const SETTLE_SECONDS := 2.5

var config := ConfigFile.new()
var unlocked := false
var dev_on := false
var holding := false
var held := 0.0
var camo := false
var other_camo_on := false
var settings: PanelContainer
var rows: VBoxContainer
var dev_panel: VBoxContainer
var dev_button: Button
var infinity: Button
var code: LineEdit
var info: Label
var fps: Label
var picker: OptionButton
var cloaks := {}
var send_timer := 0.0
var last_view := Vector3.ZERO
var shader: Shader

func _ready() -> void:
	layer = 100
	shader = load("res://assets/shaders/predator_camo.gdshader")
	config.load(SAVE_PATH)
	unlocked = bool(config.get_value("dev", "unlocked", false))
	dev_on = unlocked and bool(config.get_value("dev", "on", false))
	_build()
	get_tree().node_added.connect(func(node: Node) -> void: _hide_old_button.call_deferred(node))

func _hide_old_button(node: Variant) -> void:
	if is_instance_valid(node) and node is Button and node.text.begins_with("DEV ("):
		node.hide()

func _store(section: String, key: String, value: Variant) -> void:
	config.set_value(section, key, value)
	config.save(SAVE_PATH)

func _button(parent: Node, title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(260, 48)
	if action.is_valid():
		b.pressed.connect(action)
	parent.add_child(b)
	return b

func _slider(title: String, key: String, apply: Callable) -> void:
	var label := Label.new()
	label.text = title
	rows.add_child(label)
	var slider := HSlider.new()
	slider.max_value = 100.0
	slider.custom_minimum_size = Vector2(260, 32)
	slider.value = float(config.get_value("user", key, 100.0))
	slider.value_changed.connect(func(value: float) -> void:
		apply.call(value)
		_store("user", key, value))
	rows.add_child(slider)
	apply.call(slider.value)

func _toggle(title: String, key: String, start: bool, apply: Callable) -> void:
	var check := CheckButton.new()
	check.text = title
	check.button_pressed = bool(config.get_value("user", key, start))
	check.toggled.connect(func(on: bool) -> void:
		apply.call(on)
		_store("user", key, on))
	rows.add_child(check)
	apply.call(check.button_pressed)

func _build() -> void:
	var gear := _button(self, "SETTINGS", func() -> void:
		settings.visible = not settings.visible
		code.visible = false
		dev_panel.visible = false)
	gear.custom_minimum_size = Vector2(130, 44)
	gear.anchor_left = 0.5
	gear.anchor_right = 0.5
	gear.offset_left = -65.0
	gear.offset_top = 8.0
	fps = Label.new()
	fps.position = Vector2(8, 4)
	add_child(fps)
	settings = PanelContainer.new()
	settings.position = Vector2(340, 58)
	settings.visible = false
	add_child(settings)
	rows = VBoxContainer.new()
	settings.add_child(rows)
	_slider("Volume", "volume", func(value: float) -> void:
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(value / 100.0, 0.001))))
	_toggle("Battery saver (30 FPS)", "battery", false, func(on: bool) -> void:
		Engine.max_fps = 30 if on else 60)
	_toggle("Keep screen on", "awake", true, func(on: bool) -> void:
		DisplayServer.screen_set_keep_on(on))
	_toggle("Show FPS", "fps", false, func(on: bool) -> void:
		fps.visible = on)
	# The way in is disguised as an ordinary "About" line.
	var about := HBoxContainer.new()
	rows.add_child(about)
	var icon := Button.new()
	icon.icon = load("res://assets/branding/download.png")
	icon.expand_icon = true
	icon.flat = true
	icon.custom_minimum_size = Vector2(36, 36)
	icon.button_down.connect(func() -> void: holding = true)
	icon.button_up.connect(func() -> void:
		holding = false
		held = 0.0)
	about.add_child(icon)
	var version := Label.new()
	version.text = "Deployed 0.1.0"
	about.add_child(version)
	infinity = Button.new()
	infinity.text = "[ ∞ ]"
	infinity.toggle_mode = true
	infinity.button_pressed = dev_on
	infinity.visible = unlocked
	infinity.toggled.connect(_set_dev)
	about.add_child(infinity)
	code = LineEdit.new()
	code.secret = true
	code.visible = false
	code.text_submitted.connect(_try_code)
	rows.add_child(code)
	dev_button = _button(rows, "Developer", func() -> void: dev_panel.visible = not dev_panel.visible)
	dev_button.visible = dev_on
	dev_panel = VBoxContainer.new()
	dev_panel.position = Vector2(660, 58)
	dev_panel.visible = false
	add_child(dev_panel)
	picker = OptionButton.new()
	for item in ITEMS:
		picker.add_item(item)
	dev_panel.add_child(picker)
	_button(dev_panel, "Add item to pack", _add_item)
	_button(dev_panel, "Show hidden cash on/off", _toggle_hidden)
	_button(dev_panel, "God mode on/off", _toggle_god)
	_button(dev_panel, "Predator camo on/off", func() -> void:
		camo = not camo
		info.text = "Camo %s" % ("on" if camo else "off"))
	_button(dev_panel, "Add $10,000", func() -> void:
		StashManager.cash += 10000
		StashManager.save_stash()
		info.text = "Added.")
	info = Label.new()
	dev_panel.add_child(info)

func _try_code(text: String) -> void:
	code.clear()
	if text != GameConfig.dev_pin_hash:
		return
	unlocked = true
	code.visible = false
	infinity.visible = true
	infinity.button_pressed = true
	_store("dev", "unlocked", true)

func _set_dev(on: bool) -> void:
	dev_on = on
	dev_button.visible = on
	_store("dev", "on", on)
	if on:
		return
	# Switching developer mode off also switches its cheats off.
	dev_panel.visible = false
	camo = false
	var extras := _extras()
	if extras:
		extras.god = false
		extras.show_hidden = false
		for cache in extras.caches:
			if is_instance_valid(cache):
				cache.get_node("Beacon").visible = false

func _world() -> DeployedWorldController:
	return get_tree().current_scene as DeployedWorldController

func _extras() -> Node:
	var world := _world()
	return world.get_node_or_null("Extras") if world else null

func _add_item() -> void:
	var world := _world()
	if not world:
		info.text = "Only during a match."
		return
	var title: String = ITEMS[picker.selected]
	var item := {"id": title, "name": title, "weight": 1.0}
	if world.player.carry_system.can_add_to_backpack(item):
		world.player.carry_system.backpack_items.append(item)
		info.text = "Added."
	else:
		info.text = "No room in pack."

func _toggle_hidden() -> void:
	var extras := _extras()
	if not extras:
		info.text = "Only during a match."
		return
	extras.show_hidden = not extras.show_hidden
	for cache in extras.caches:
		if is_instance_valid(cache):
			cache.get_node("Beacon").visible = extras.show_hidden

func _toggle_god() -> void:
	var extras := _extras()
	if extras:
		extras.god = not extras.god
		info.text = "God mode %s" % ("on" if extras.god else "off")

func _process(delta: float) -> void:
	fps.text = "%d FPS" % Engine.get_frames_per_second()
	if holding and not unlocked:
		held += delta
		if held >= HOLD_SECONDS:
			code.visible = true
			holding = false
	var world := _world()
	if not world or not world.player:
		cloaks.clear()
		return
	if not world.player.has_node("Body"):
		var body := MeshInstance3D.new()
		body.name = "Body"
		body.mesh = CapsuleMesh.new()
		body.position.y = 1.0
		world.player.add_child(body)
	_update_cloak(world.player, camo, delta)
	var net := world.get_node_or_null("Net")
	if net and is_instance_valid(net.get("avatar")):
		_update_cloak(net.get("avatar"), other_camo_on, delta)
	last_view = -world.player.camera.global_basis.z
	send_timer -= delta
	if send_timer <= 0.0 and multiplayer.multiplayer_peer is ENetMultiplayerPeer and not multiplayer.get_peers().is_empty():
		send_timer = 0.5
		other_camo.rpc(camo)

@rpc("any_peer", "call_remote", "reliable")
func other_camo(value: bool) -> void:
	other_camo_on = value

## Moving, turning your view, or something moving behind the cloak breaks it up.
func _update_cloak(target: Node3D, active: bool, delta: float) -> void:
	var key := target.get_instance_id()
	if not active:
		if cloaks.has(key):
			_paint(target, null)
			cloaks.erase(key)
			_set_bot_sight(42.0)
		return
	if not cloaks.has(key):
		var material := ShaderMaterial.new()
		material.shader = shader
		cloaks[key] = {"material": material, "pos": target.global_position, "disturb": 1.0}
		_paint(target, material)
	var state: Dictionary = cloaks[key]
	var world := _world()
	var cam: Camera3D = world.player.camera
	var moved := target.global_position.distance_to(state["pos"]) / maxf(delta, 0.001) > 0.3
	var turned := last_view != Vector3.ZERO and last_view.angle_to(-cam.global_basis.z) > 0.01
	var behind := false
	var to_target := target.global_position - cam.global_position
	for bot in world.find_children("*", "CharacterBody3D", true, false):
		if bot is DeployedBotController and bot.velocity.length() > 0.3:
			var to_bot: Vector3 = bot.global_position - cam.global_position
			if to_bot.length() > to_target.length() and to_target.angle_to(to_bot) < 0.14:
				behind = true
	var level: float = state["disturb"]
	level = 1.0 if moved or turned or behind else maxf(0.0, level - delta / SETTLE_SECONDS)
	state["disturb"] = level
	state["pos"] = target.global_position
	state["material"].set_shader_parameter("disturb", level)
	if target == world.player:
		_set_bot_sight(lerpf(1.7, 18.0, level))

func _paint(target: Node, material: Material) -> void:
	for mesh in target.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material

func _set_bot_sight(distance: float) -> void:
	var world := _world()
	for bot in world.find_children("*", "CharacterBody3D", true, false):
		if bot is DeployedBotController:
			bot.aggro_range = distance
