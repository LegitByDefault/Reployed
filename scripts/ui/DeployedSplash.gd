extends Control

## Title screen, then pregame mode selection.

const MODES := [
	{"name": "Solo Raid", "ready": true, "brief": "Drop in, fight the bots, reach the extraction pad."},
	{"name": "Hostage Rescue", "ready": true, "brief": "Captors hold a blindfolded hostage in a forest house. Rescuers get them out."},
	{"name": "Intel Recovery", "ready": false, "brief": "Take intel from two compounds. Stay unseen and the $50,000 safe is left open."},
	{"name": "Base Recon", "ready": false, "brief": "Sniper, spotter and infiltrator quietly scout a compound."},
	{"name": "Covert Release", "ready": false, "brief": "Rescue or silence the hostage before they give up your team's intel."},
	{"name": "Evade & Extract", "ready": false, "brief": "Escape may not be an option. Shake your trackers and reach the Hueys."},
]

var _menu: VBoxContainer
var _brief: Label
var _deploy: Button

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	_fill(bg)
	_picture("res://assets/branding/splash_art.svg", 0.0, 0.0, 1.0, 1.0)
	_picture("res://assets/branding/download.png", 0.37, 0.27, 0.63, 0.73)
	var start := Button.new()
	start.flat = true
	_fill(start)
	var prompt := Label.new()
	prompt.text = "TAP TO START"
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.anchor_top = 0.92
	prompt.anchor_right = 1.0
	prompt.anchor_bottom = 1.0
	start.add_child(prompt)
	start.pressed.connect(func() -> void:
		start.queue_free()
		_show_menu())

func _fill(node: Control) -> void:
	add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _picture(path: String, left: float, top: float, right: float, bottom: float) -> void:
	var rect := TextureRect.new()
	rect.texture = load(path)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	rect.anchor_left = left
	rect.anchor_top = top
	rect.anchor_right = right
	rect.anchor_bottom = bottom

func _show_menu() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.03, 0.94)
	_fill(shade)
	var scroll := ScrollContainer.new()
	_fill(scroll)
	_menu = VBoxContainer.new()
	_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_menu)

	var picker := OptionButton.new()
	for mode in MODES:
		picker.add_item(mode["name"] if mode["ready"] else "%s (in development)" % mode["name"])
	_add("SELECT MODE", picker)
	_brief = Label.new()
	_brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu.add_child(_brief)

	var bots := CheckButton.new()
	bots.text = "Bots"
	bots.button_pressed = bool(GameConfig.match_settings.get("bots_enabled", true))
	bots.toggled.connect(func(on: bool) -> void: GameConfig.match_settings["bots_enabled"] = on)
	_menu.add_child(bots)

	var count := SpinBox.new()
	count.min_value = 1
	count.max_value = 16
	count.value = int(GameConfig.match_settings["bot_count"])
	count.value_changed.connect(func(v: float) -> void: GameConfig.match_settings["bot_count"] = int(v))
	_add("Bot count", count)

	var ratio := HSlider.new()
	ratio.min_value = 10
	ratio.max_value = 90
	ratio.step = 10
	ratio.value = int(GameConfig.match_settings.get("team_a_percent", 50))
	var ratio_label := _add("Team split: %d / %d" % [ratio.value, 100 - ratio.value], ratio)
	ratio.value_changed.connect(func(v: float) -> void:
		GameConfig.match_settings["team_a_percent"] = int(v)
		ratio_label.text = "Team split: %d / %d" % [int(v), 100 - int(v)])

	_deploy = _button("DEPLOY", func() -> void: get_tree().change_scene_to_file("res://scenes/BattlefieldMain.tscn"))
	_button("LOADOUT / LAN MENU", func() -> void: get_tree().change_scene_to_file("res://scenes/MainMenu.tscn"))
	picker.item_selected.connect(_on_mode)
	_on_mode(0)

func _add(title: String, control: Control) -> Label:
	var label := Label.new()
	label.text = title
	_menu.add_child(label)
	control.custom_minimum_size.y = 56
	_menu.add_child(control)
	return label

func _button(title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 72
	b.pressed.connect(action)
	_menu.add_child(b)
	return b

func _on_mode(index: int) -> void:
	GameConfig.match_settings["mode"] = MODES[index]["name"]
	_brief.text = MODES[index]["brief"]
	_deploy.disabled = not MODES[index]["ready"]
