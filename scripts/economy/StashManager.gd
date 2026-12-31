extends Node

const SAVE_PATH := "user://deployed_stash.json"

var cash: int = 2500
var stash_items: Array[Dictionary] = [
    {"id": "rifle_m4", "name": "M4A1", "type": "weapon", "attachments": ["iron_sight"], "condition": 100},
    {"id": "vest_lv1", "name": "Ballistic Vest Lv1", "type": "armor", "condition": 100},
    {"id": "radio_std", "name": "Tactical Radio", "type": "comms", "channel": 1}
]
var active_loadout: Array[Dictionary] = []

const STORE_CATALOG := {
    "rifle_m4": {"name": "M4A1", "type": "weapon", "price": 1200},
    "shotgun_m870": {"name": "M870 Tactical", "type": "weapon", "price": 900},
    "scope_4x": {"name": "4x Optic", "type": "attachment", "price": 450},
    "grip_vert": {"name": "Vertical Grip", "type": "attachment", "price": 300},
    "vest_lv2": {"name": "Ballistic Vest Lv2", "type": "armor", "price": 800},
    "medkit": {"name": "Field Medkit", "type": "consumable", "price": 250},
    "radio_std": {"name": "Tactical Radio", "type": "comms", "price": 200},
    "car_battery": {"name": "Salvaged Battery", "type": "salvage", "price": 350},
    "copper_wire": {"name": "Wiring Harness", "type": "salvage", "price": 150}
}

func _ready() -> void:
    load_stash()

func buy_item(item_id: String) -> bool:
    if not STORE_CATALOG.has(item_id):
        return false
    var entry: Dictionary = STORE_CATALOG[item_id]
    if cash < entry["price"]:
        return false
    cash -= entry["price"]
    stash_items.append({"id": item_id, "name": entry["name"], "type": entry["type"], "attachments": [], "condition": 100})
    save_stash()
    return true

func attach_to_weapon(weapon_index: int, attachment_id: String) -> bool:
    if weapon_index < 0 or weapon_index >= stash_items.size():
        return false
    if stash_items[weapon_index]["type"] != "weapon":
        return false
    stash_items[weapon_index]["attachments"].append(attachment_id)
    save_stash()
    return true

func on_match_lost() -> void:
    # Lost gear is permanently gone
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
