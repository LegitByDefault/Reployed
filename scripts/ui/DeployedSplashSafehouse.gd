extends "res://scripts/ui/DeployedSplash.gd"

func _show_menu() -> void:
	super()
	for child in _menu.get_children():
		if child is Button and child.text == "LOADOUT / LAN MENU":
			child.hide()
	_weapon_choice()
	_choice("Map", "map", ["Countryside", "Village", "City", "Mountains"], ["Countryside", "Village", "City", "Mountains"], 0)
	_choice("Time of day", "start_hour", ["Dawn", "Morning", "Noon", "Dusk", "Midnight"], [6.0, 9.0, 12.0, 18.0, 0.0], 1)
	_choice("Weather", "weather", ["Clear", "Rain", "Fog", "Snow", "Storm", "Random"], ["Clear", "Rain", "Fog", "Snow", "Storm", "Random"], 0)
	_choice("Length of a full day", "day_minutes", ["12 minutes", "24 minutes", "48 minutes"], [12.0, 24.0, 48.0], 1)
	_button("SAFEHOUSE / STORE", func() -> void:
		add_child(load("res://scripts/economy/SafehouseScreen.gd").new()))
	var net_status := Label.new()
	net_status.text = "DUAL-PLAYER (same Wi-Fi)"
	_menu.add_child(net_status)
	LanSession.status.connect(func(text: String) -> void:
		if is_instance_valid(net_status):
			net_status.text = text)
	_button("HOST: ENTER TOGETHER", func() -> void: LanSession.host(true))
	_button("HOST: I GO FIRST", func() -> void: LanSession.host(false))
	var ip := LineEdit.new()
	ip.placeholder_text = "Host's IP address"
	_add("Or join a host", ip)
	_button("JOIN", func() -> void: LanSession.join(ip.text.strip_edges()))

## Carbine is free; the rest must be bought or carried out of a raid. Developers get all.
func _weapon_choice() -> void:
	var names := ["M4 Carbine"]
	var values := ["carbine"]
	for entry in [["pistol", "1911 pistol"], ["sniper", "Sniper rifle"], ["ak47", "AK-47"], ["smg", "Thompson .45"]]:
		if DevAccess.dev_on or StashManager.stash_items.any(func(item: Variant) -> bool: return item.get("id") == entry[0]):
			values.append(entry[0])
			names.append(entry[1])
	_choice("Primary weapon", "primary", names, values, 0)

func _choice(title: String, key: String, names: Array, values: Array, start: int) -> void:
	var picker := OptionButton.new()
	for entry in names:
		picker.add_item(entry)
	var current := values.find(GameConfig.match_settings.get(key, values[start]))
	picker.select(current if current >= 0 else start)
	picker.item_selected.connect(func(index: int) -> void: GameConfig.match_settings[key] = values[index])
	GameConfig.match_settings[key] = values[picker.selected]
	_add(title, picker)
