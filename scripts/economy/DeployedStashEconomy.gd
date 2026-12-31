class_name DeployedStashEconomy
extends Node

signal stash_changed(cash: int, item_count: int)

const STASH_PATH := "user://deployed_stash.json"

var cash: int = 1500
var items: Array = []
var active_loadout: Dictionary = {"weapon": "carbine_556", "backpack_tier": 1, "radio_tier": 1}

func _ready() -> void:
	load_stash()

func load_stash() -> void:
	if not FileAccess.file_exists(STASH_PATH):
		save_stash()
		return
	var f := FileAccess.open(STASH_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		cash = int(parsed.get("cash", 1500))
		items = parsed.get("items", []).duplicate(true)
		active_loadout = parsed.get("active_loadout", active_loadout).duplicate(true)
	emit_signal("stash_changed", cash, items.size())

func save_stash() -> void:
	var f := FileAccess.open(STASH_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"cash": cash,
		"items": items,
		"active_loadout": active_loadout
	}, "\t"))
	f.close()

func buy_item(item_id: String, price: int) -> bool:
	if price < 0 or cash < price:
		return false
	cash -= price
	items.append({"id": item_id, "qty": 1})
	save_stash()
	emit_signal("stash_changed", cash, items.size())
	return true

func sell_item(index: int, value: int) -> bool:
	if index < 0 or index >= items.size() or value < 0:
		return false
	items.remove_at(index)
	cash += value
	save_stash()
	emit_signal("stash_changed", cash, items.size())
	return true

func add_cash(amount: int) -> void:
	cash = max(0, cash + amount)
	save_stash()
	emit_signal("stash_changed", cash, items.size())

func store_items(extracted_items: Array) -> void:
	for it in extracted_items:
		items.append(it)
	save_stash()
	emit_signal("stash_changed", cash, items.size())

func clear_active_loadout() -> void:
	active_loadout = {"weapon": "", "backpack_tier": 1, "radio_tier": 1}
	save_stash()
