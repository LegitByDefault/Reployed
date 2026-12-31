extends Node

const SAVE_PATH := "user://deployed_stash.json"
const BACKUP_PATH := "user://deployed_stash.bak"

var cash: int = 2500
var stash_items: Array[Dictionary] = [
	{"id": "rifle_m4", "name": "M4A1", "type": "weapon", "attachments": ["iron_sight"], "condition": 100},
	{"id": "vest_lv1", "name": "Ballistic Vest Lv1", "type": "armor", "condition": 100},
	{"id": "radio_ht", "name": "HT Radio", "type": "comms", "tier": "HT", "channel": 1}
]
var active_loadout: Array[Dictionary] = []

func _ready() -> void:
	load_stash()

func on_match_lost() -> void:
	active_loadout.clear()
	save_stash()

func on_match_won(extracted_loot: Array[Dictionary], reward_cash: int) -> void:
	cash += maxi(reward_cash, 0)
	for entry in extracted_loot:
		stash_items.append(entry.duplicate(true))
	active_loadout.clear()
	save_stash()

func save_stash() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var prev := FileAccess.get_file_as_string(SAVE_PATH)
		var bak := FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
		if bak:
			bak.store_string(prev)
	var payload := JSON.stringify({"version": 1, "cash": cash, "stash": stash_items})
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(payload)

func load_stash() -> void:
	var parsed = _read_json_file(SAVE_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		parsed = _read_json_file(BACKUP_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	cash = maxi(int(parsed.get("cash", cash)), 0)
	var raw_items = parsed.get("stash", stash_items)
	if typeof(raw_items) == TYPE_ARRAY:
		var clean: Array[Dictionary] = []
		for item in raw_items:
			if typeof(item) == TYPE_DICTIONARY:
				clean.append(item)
		stash_items = clean

func _read_json_file(path: String):
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		return null
	return JSON.parse_string(f.get_as_text())
