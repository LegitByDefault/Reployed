extends Node

const SAVE_PATH := "user://deployed_stash.json"

var cash: int = 2500
var stash_items: Array[Dictionary] = [
	{"id": "rifle_m4", "name": "M4A1", "type": "weapon", "attachments": ["iron_sight"], "condition": 100},
	{"id": "vest_lv1", "name": "Ballistic Vest Lv1", "type": "armor", "condition": 100},
	{"id": "radio_std", "name": "Tactical Radio", "type": "comms", "channel": 1}
]
var active_loadout: Array[Dictionary] = []

func _ready() -> void:
	load_stash()

func on_match_lost() -> void:
	active_loadout.clear()
	save_stash()

func on_match_won(extracted_loot: Array[Dictionary], reward_cash: int) -> void:
	cash += reward_cash
	stash_items.append_array(extracted_loot)
	active_loadout.clear()
	save_stash()

func save_stash() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"cash": cash, "stash": stash_items}))

func load_stash() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			cash = parsed.get("cash", cash)
			stash_items = parsed.get("stash", stash_items)
