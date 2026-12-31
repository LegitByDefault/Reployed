class_name LoadoutCatalog
extends RefCounted

const DEV_CAMO_ID := "camo_predator_dev"

static func get_default_starting_loadout() -> Dictionary:
	return {
		"main_arm": {"item_id": "rifle_carbine_mk1", "skin_id": "skin_field_drab", "optic_id": "optic_iron"},
		"sidearm": {"item_id": "pistol_9mm", "skin_id": "skin_matte_black", "optic_id": "optic_none"},
		"melee": {"item_id": "knife_utility", "skin_id": "skin_steel"},
		"armor": {"item_id": "rig_light", "camo_id": "camo_woodland"},
		"helmet": {"item_id": "helmet_patrol", "nvg_id": ""},
		"backpack_stacks": {
			"ammo_556": 90,
			"ammo_9mm": 45,
			"bandage": 2
		},
		"comms": {"radio_id": "radio_ht_basic", "feedline_linked": false}
	}

static func can_equip_camo(camo_id: String, is_dev_unlocked: bool) -> bool:
	if camo_id == DEV_CAMO_ID:
		return is_dev_unlocked
	return true

static func transfer_stack(cache: Dictionary, backpack: Dictionary, item_id: String, amount: int) -> bool:
	if amount <= 0:
		return false
	var available: int = int(cache.get(item_id, 0))
	if available < amount:
		return false
	cache[item_id] = available - amount
	if cache[item_id] <= 0:
		cache.erase(item_id)
	backpack[item_id] = int(backpack.get(item_id, 0)) + amount
	return true
