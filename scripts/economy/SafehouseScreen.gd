extends Control

## Safehouse and store. Prices are set high against typical mission pay.

const SAVE_PATH := "user://safehouse.json"
const SAFE_CAPACITY := 100000
const SAFE_PRICE := 25000
const RAID_FIND_CHANCE := 0.18
const CATALOG := [
	{"id": "mag_556", "name": "5.56 magazine", "price": 250},
	{"id": "frag", "name": "Frag grenade", "price": 1200},
	{"id": "claymore", "name": "Claymore", "price": 2500},
	{"id": "pistol", "name": "1911 pistol", "price": 3500},
	{"id": "helmet", "name": "Steel helmet", "price": 4500},
	{"id": "vest_lv1", "name": "Ballistic vest Lv1", "price": 6000},
	{"id": "pack_medium", "name": "Medium backpack", "price": 6000},
	{"id": "helmet_kevlar", "name": "Kevlar helmet", "price": 8000},
	{"id": "radio_manpack", "name": "Manpack radio", "price": 9000},
	{"id": "smg", "name": "Thompson .45", "price": 11000},
	{"id": "ak47", "name": "AK-47", "price": 12000},
	{"id": "rifle_m4", "name": "M4A1", "price": 14000},
	{"id": "pack_large", "name": "Large backpack", "price": 14000},
	{"id": "nvg", "name": "Night vision", "price": 22000},
	{"id": "sniper", "name": "Sniper rifle", "price": 30000},
	{"id": "thermal", "name": "Infrared goggles", "price": 35000},
]

var safes := 1
var wall_cash := 0
var _list: VBoxContainer
var _status: Label

func _ready() -> void:
	_load()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.05, 0.04, 1.0)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_status = Label.new()
	_list.add_child(_status)
	_button("BACK", queue_free)
	_button("SELL / OFFERS", func() -> void: add_child(load("res://scripts/economy/Market.gd").new()))
	_button("Buy another safe  $%d" % SAFE_PRICE, _buy_safe)
	_button("Hide $10,000 in the walls", _hide.bind(10000))
	_button("Take $10,000 out of the walls", _hide.bind(-10000))
	for item in CATALOG:
		_button("%s  $%d" % [item["name"], item["price"]], _buy.bind(item))
	_refresh("")

func _button(title: String, action: Callable) -> void:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 60
	b.pressed.connect(action)
	_list.add_child(b)

func _spend(price: int) -> bool:
	if StashManager.cash < price:
		_refresh("Not enough cash.")
		return false
	StashManager.cash -= price
	return true

func _buy(item: Dictionary) -> void:
	if _spend(item["price"]):
		StashManager.stash_items.append({"id": item["id"], "name": item["name"]})
		StashManager.save_stash()
		_refresh("Bought %s." % item["name"])

func _buy_safe() -> void:
	if _spend(SAFE_PRICE):
		safes += 1
		StashManager.save_stash()
		_save()
		_refresh("Safe installed.")

func _hide(amount: int) -> void:
	if amount > StashManager.cash or -amount > wall_cash:
		_refresh("Not enough to move.")
		return
	StashManager.cash -= amount
	wall_cash += amount
	StashManager.save_stash()
	_save()
	_refresh("Done.")

## For multiplayer: only someone you killed may call this against your home.
func attempt_raid() -> int:
	_load()
	if wall_cash <= 0 or randf() >= RAID_FIND_CHANCE:
		return 0
	var taken := wall_cash
	wall_cash = 0
	_save()
	return taken

func _refresh(message: String) -> void:
	var room := safes * SAFE_CAPACITY
	var cash: int = StashManager.cash
	_status.text = "In safes: $%d of $%d (%d safe)\nLoose cash: $%d\nIn the walls: $%d\n%s" % [
		mini(cash, room), room, safes, maxi(cash - room, 0), wall_cash, message]

func _save() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"safes": safes, "wall_cash": wall_cash}))

func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		safes = int(data.get("safes", 1))
		wall_cash = int(data.get("wall_cash", 0))
