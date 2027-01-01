extends "res://scripts/ui/DeployedSplash.gd"

## Game lobby: tabs down the left, options in the middle, a big DEPLOY button.

const GOLD := Color(0.96, 0.7, 0.12)
const GUNS := [
	["carbine", "", "M4 CARBINE", "Accurate all-rounder. Single, burst, full auto."],
	["pistol", "pistol", "1911 PISTOL", "Quick sidearm. 7 rounds."],
	["sniper", "sniper", "SNIPER RIFLE", "Long range. One heavy round at a time."],
	["ak47", "ak47", "AK-47", "Hits hard. Kicks harder."],
	["smg", "smg", "THOMPSON .45", "Close-range spray."],
]

var cash_label: Label
var pages := {}

func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.border_width_left = 4
	box.set_corner_radius_all(4)
	box.set_content_margin_all(12)
	return box

func _lobby_theme() -> Theme:
	var look := Theme.new()
	look.default_font_size = 20
	for type in ["Button", "OptionButton"]:
		look.set_stylebox("normal", type, _style(Color(0.08, 0.1, 0.09, 0.85), Color(1, 1, 1, 0.15)))
		look.set_stylebox("hover", type, _style(Color(0.14, 0.17, 0.15, 0.9), GOLD))
		look.set_stylebox("pressed", type, _style(Color(0.35, 0.27, 0.05, 0.95), GOLD))
		look.set_stylebox("focus", type, StyleBoxEmpty.new())
		look.set_color("font_pressed_color", type, GOLD)
	look.set_stylebox("normal", "LineEdit", _style(Color(0, 0, 0, 0.7), GOLD))
	return look

func _label(parent: Node, text: String, size: int = 20, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _show_menu() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.025, 0.8)
	_fill(shade)
	var margin := MarginContainer.new()
	_fill(margin)
	margin.theme = _lobby_theme()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	_label(top, "DEPLOYED", 38, GOLD).autowrap_mode = TextServer.AUTOWRAP_OFF
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	cash_label = _label(top, "", 26, Color(0.6, 0.9, 0.5))
	cash_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 24)
	column.add_child(middle)
	var tabs := VBoxContainer.new()
	tabs.custom_minimum_size.x = 230.0
	middle.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	middle.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	var group := ButtonGroup.new()
	for title in ["MISSION", "LOADOUT", "WORLD", "DUAL-PLAYER"]:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 10)
		page.visible = title == "MISSION"
		stack.add_child(page)
		pages[title] = page
		var tab := _card(tabs, title, group, title == "MISSION")
		tab.pressed.connect(func() -> void:
			for key in pages:
				pages[key].visible = key == title)
	var store := Button.new()
	store.text = "SAFEHOUSE / STORE"
	store.custom_minimum_size.y = 62.0
	store.pressed.connect(func() -> void: add_child(load("res://scripts/economy/SafehouseScreen.gd").new()))
	tabs.add_child(store)
	_mission_page(pages["MISSION"])
	_loadout_page(pages["LOADOUT"])
	_world_page(pages["WORLD"])
	_squad_page(pages["DUAL-PLAYER"])
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(bottom)
	var deploy := Button.new()
	deploy.text = "DEPLOY"
	deploy.custom_minimum_size = Vector2(340, 86)
	deploy.add_theme_font_size_override("font_size", 36)
	deploy.add_theme_color_override("font_color", Color.BLACK)
	deploy.add_theme_color_override("font_hover_color", Color.BLACK)
	for state in ["normal", "hover", "pressed"]:
		deploy.add_theme_stylebox_override(state, _style(GOLD, Color.WHITE))
	deploy.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/BattlefieldMain.tscn"))
	bottom.add_child(deploy)

func _process(_delta: float) -> void:
	if is_instance_valid(cash_label):
		cash_label.text = "$%d" % StashManager.cash

func _card(parent: Node, text: String, group: ButtonGroup, on: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.button_pressed = on
	b.custom_minimum_size.y = 62.0
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b

## A row of tap-to-pick choices.
func _segment(page: Node, title: String, key: String, names: Array, values: Array, start: int) -> void:
	_label(page, title, 16, GOLD)
	var row := HBoxContainer.new()
	page.add_child(row)
	var group := ButtonGroup.new()
	var current := values.find(GameConfig.match_settings.get(key, values[start]))
	if current < 0:
		current = start
	GameConfig.match_settings[key] = values[current]
	for i in names.size():
		var choice := _card(row, names[i], group, i == current)
		choice.pressed.connect(func() -> void: GameConfig.match_settings[key] = values[i])

func _mission_page(page: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	page.add_child(grid)
	var group := ButtonGroup.new()
	var chosen := str(GameConfig.match_settings.get("mode", "Solo Raid"))
	var start := 0
	for i in MODES.size():
		if MODES[i]["name"] == chosen:
			start = i
	for i in MODES.size():
		var choice := _card(grid, MODES[i]["name"].to_upper(), group, i == start)
		choice.custom_minimum_size.y = 90.0
		choice.pressed.connect(_on_mode.bind(i))
	_brief = _label(page, "", 18, Color(0.8, 0.84, 0.8))
	_on_mode(start)
	_segment(page, "BOTS", "bots_enabled", ["On", "Off"], [true, false], 0)
	_segment(page, "BOT COUNT", "bot_count", ["2", "4", "8", "12", "16"], [2, 4, 8, 12, 16], 1)
	_segment(page, "TEAM SPLIT", "team_a_percent", ["30/70", "40/60", "50/50", "60/40", "70/30"], [30, 40, 50, 60, 70], 2)

func _loadout_page(page: VBoxContainer) -> void:
	var group := ButtonGroup.new()
	var chosen := str(GameConfig.match_settings.get("primary", "carbine"))
	for gun in GUNS:
		var owned: bool = gun[1] == "" or DevAccess.dev_on or StashManager.stash_items.any(func(item: Variant) -> bool: return item.get("id") == gun[1])
		var card := _card(page, "%s\n%s" % [gun[2], gun[3] if owned else "LOCKED: buy it or carry one out of a raid"], group, owned and chosen == gun[0])
		card.disabled = not owned
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.custom_minimum_size.y = 78.0
		card.pressed.connect(func() -> void: GameConfig.match_settings["primary"] = gun[0])

func _world_page(page: VBoxContainer) -> void:
	var maps := ["Countryside", "Village", "City", "Mountains"]
	_segment(page, "MAP", "map", maps, maps, 0)
	_segment(page, "TIME", "start_hour", ["Dawn", "Morning", "Noon", "Dusk", "Midnight"], [6.0, 9.0, 12.0, 18.0, 0.0], 1)
	var skies := ["Clear", "Rain", "Fog", "Snow", "Storm", "Random"]
	_segment(page, "WEATHER", "weather", skies, skies, 0)
	_segment(page, "FULL DAY LASTS", "day_minutes", ["12 min", "24 min", "48 min"], [12.0, 24.0, 48.0], 1)

func _squad_page(page: VBoxContainer) -> void:
	var status := _label(page, "Both phones must be on the same Wi-Fi.")
	LanSession.status.connect(func(text: String) -> void:
		if is_instance_valid(status):
			status.text = text)
	_menu = page
	_button("HOST: ENTER TOGETHER", func() -> void: LanSession.host(true))
	_button("HOST: I GO FIRST", func() -> void: LanSession.host(false))
	var ip := LineEdit.new()
	ip.placeholder_text = "Host's IP address"
	_add("Join a friend", ip)
	_button("JOIN", func() -> void: LanSession.join(ip.text.strip_edges()))
