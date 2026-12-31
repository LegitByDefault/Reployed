class_name DeployedLoadoutUiController
extends Control

signal loadout_changed(loadout_state: Dictionary)
signal stash_changed(cache_stacks: Dictionary, backpack_stacks: Dictionary)
signal transfer_rejected(reason: String)
signal camo_changed(camo_id: String, is_dev_camo: bool)

const DEV_CAMO_ID := "camo_predator_dev"
const EQUIPMENT_SLOTS := [
	"main_arm",
	"sidearm",
	"melee",
	"armor",
	"helmet",
	"nvg",
	"flare_gun",
	"comms"
]

const STANDARD_CAMOS := [
	{"id": "camo_woodland", "label": "Woodland"},
	{"id": "camo_arctic", "label": "Arctic"},
	{"id": "camo_white", "label": "White"},
	{"id": "camo_black", "label": "Black"},
	{"id": "camo_midnight", "label": "Midnight / Subdued Blue"}
]

@export var cache_list: ItemList
@export var backpack_list: ItemList
@export var quantity_spin: SpinBox
@export var add_button: Button
@export var remove_button: Button
@export var camo_option: OptionButton
@export var status_label: Label

# item_id -> Dictionary { "name": String, "slot": String, "icon_path": String, "skin": String, "stackable": bool }
var _item_catalog: Dictionary = {}

# Current loadout slots: slot_name -> Dictionary { "item_id": String, "skin_id": String, "optic_id": String } or {}
var _loadout: Dictionary = {}

# Stack inventories: item_id -> int
var _cache_stacks: Dictionary = {}
var _backpack_stacks: Dictionary = {}

var _selected_item_id := ""
var _selected_source := "cache" # "cache" | "backpack"
var _dev_predator_unlocked := false
var _active_camo_id := "camo_woodland"


func _ready() -> void:
	_init_default_catalog()
	_reset_to_default_loadout()
	_wire_controls()
	_rebuild_camo_dropdown()
	refresh_all_views()


func set_dev_predator_unlocked(unlocked: bool) -> void:
	_dev_predator_unlocked = unlocked
	if not _dev_predator_unlocked and _active_camo_id == DEV_CAMO_ID:
		_active_camo_id = "camo_woodland"
		emit_signal("camo_changed", _active_camo_id, false)
	_rebuild_camo_dropdown()
	_refresh_status()


func set_inventory_state(cache_stacks: Dictionary, backpack_stacks: Dictionary, loadout_state: Dictionary = {}) -> void:
	_cache_stacks = cache_stacks.duplicate(true)
	_backpack_stacks = backpack_stacks.duplicate(true)
	if not loadout_state.is_empty():
		_loadout = loadout_state.duplicate(true)
	refresh_all_views()


func get_loadout_state() -> Dictionary:
	return _loadout.duplicate(true)


func get_cache_stacks() -> Dictionary:
	return _cache_stacks.duplicate(true)


func get_backpack_stacks() -> Dictionary:
	return _backpack_stacks.duplicate(true)


func transfer_quantity(from_zone: String, to_zone: String, item_id: String, qty: int) -> bool:
	if item_id.is_empty() or qty <= 0 or from_zone == to_zone:
		emit_signal("transfer_rejected", "Invalid transfer parameters.")
		return false

	var src := _get_zone_dict(from_zone)
	var dst := _get_zone_dict(to_zone)
	if src == null or dst == null:
		emit_signal("transfer_rejected", "Unknown inventory zone.")
		return false

	var available := int(src.get(item_id, 0))
	if available < qty:
		emit_signal("transfer_rejected", "Only %d of %s available in %s." % [available, item_id, from_zone])
		return false

	var remaining := available - qty
	if remaining <= 0:
		src.erase(item_id)
	else:
		src[item_id] = remaining

	dst[item_id] = int(dst.get(item_id, 0)) + qty
	refresh_all_views()
	emit_signal("stash_changed", _cache_stacks.duplicate(true), _backpack_stacks.duplicate(true))
	return true


func equip_item_to_slot(slot_name: String, item_id: String, from_zone: String = "cache") -> bool:
	if not EQUIPMENT_SLOTS.has(slot_name):
		emit_signal("transfer_rejected", "Unknown slot: %s" % slot_name)
		return false

	var meta: Dictionary = _item_catalog.get(item_id, {})
	var expected_slot := str(meta.get("slot", ""))
	if not expected_slot.is_empty() and expected_slot != slot_name:
		emit_signal("transfer_rejected", "%s cannot be equipped in %s." % [item_id, slot_name])
		return false

	if item_id == "nvg_gen3" and slot_name != "nvg":
		emit_signal("transfer_rejected", "NVGs only fit the NVG mount slot.")
		return false

	var src := _get_zone_dict(from_zone)
	if src != null:
		var count := int(src.get(item_id, 0))
		if count <= 0:
			emit_signal("transfer_rejected", "%s not available in %s." % [item_id, from_zone])
			return false
		if count == 1:
			src.erase(item_id)
		else:
			src[item_id] = count - 1

	# Return any previously equipped item to cache so nothing is lost.
	var prev: Dictionary = _loadout.get(slot_name, {})
	var prev_id := str(prev.get("item_id", ""))
	if not prev_id.is_empty():
		_cache_stacks[prev_id] = int(_cache_stacks.get(prev_id, 0)) + 1

	_loadout[slot_name] = {
		"item_id": item_id,
		"skin_id": str(meta.get("skin", "skin_default")),
		"optic_id": "optic_iron" if slot_name == "main_arm" else ""
	}
	refresh_all_views()
	emit_signal("loadout_changed", _loadout.duplicate(true))
	emit_signal("stash_changed", _cache_stacks.duplicate(true), _backpack_stacks.duplicate(true))
	return true


func unequip_slot_to_cache(slot_name: String) -> bool:
	if not EQUIPMENT_SLOTS.has(slot_name):
		return false
	var current: Dictionary = _loadout.get(slot_name, {})
	var item_id := str(current.get("item_id", ""))
	if item_id.is_empty():
		return false
	_cache_stacks[item_id] = int(_cache_stacks.get(item_id, 0)) + 1
	_loadout[slot_name] = {}
	refresh_all_views()
	emit_signal("loadout_changed", _loadout.duplicate(true))
	emit_signal("stash_changed", _cache_stacks.duplicate(true), _backpack_stacks.duplicate(true))
	return true


func select_camo(camo_id: String) -> bool:
	if camo_id == DEV_CAMO_ID and not _dev_predator_unlocked:
		emit_signal("transfer_rejected", "Predator camo is restricted to developer builds.")
		_rebuild_camo_dropdown()
		return false
	_active_camo_id = camo_id
	_loadout["camo_id"] = camo_id
	_refresh_status()
	emit_signal("camo_changed", camo_id, camo_id == DEV_CAMO_ID)
	emit_signal("loadout_changed", _loadout.duplicate(true))
	return true


func get_item_icon(item_id: String) -> Texture2D:
	var meta: Dictionary = _item_catalog.get(item_id, {})
	var path := str(meta.get("icon_path", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var res := ResourceLoader.load(path)
	return res as Texture2D


# Godot Control drag-and-drop hooks for backpack / cache drop targets.
func build_drag_payload(zone: String, item_id: String, qty: int) -> Dictionary:
	return {
		"type": "deployed_item_transfer",
		"from_zone": zone,
		"item_id": item_id,
		"qty": max(1, qty)
	}


func can_accept_drop(target_zone: String, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = data
	if str(d.get("type", "")) != "deployed_item_transfer":
		return false
	return str(d.get("from_zone", "")) != target_zone


func accept_drop(target_zone: String, data: Variant) -> bool:
	if not can_accept_drop(target_zone, data):
		return false
	var d: Dictionary = data
	return transfer_quantity(str(d["from_zone"]), target_zone, str(d["item_id"]), int(d.get("qty", 1)))


func refresh_all_views() -> void:
	_populate_item_list(cache_list, _cache_stacks, "cache")
	_populate_item_list(backpack_list, _backpack_stacks, "backpack")
	_refresh_status()


func _wire_controls() -> void:
	if is_instance_valid(add_button) and not add_button.pressed.is_connected(_on_add_pressed):
		add_button.pressed.connect(_on_add_pressed)
	if is_instance_valid(remove_button) and not remove_button.pressed.is_connected(_on_remove_pressed):
		remove_button.pressed.connect(_on_remove_pressed)
	if is_instance_valid(cache_list) and not cache_list.item_selected.is_connected(_on_cache_selected):
		cache_list.item_selected.connect(_on_cache_selected)
	if is_instance_valid(backpack_list) and not backpack_list.item_selected.is_connected(_on_backpack_selected):
		backpack_list.item_selected.connect(_on_backpack_selected)
	if is_instance_valid(camo_option) and not camo_option.item_selected.is_connected(_on_camo_selected):
		camo_option.item_selected.connect(_on_camo_selected)


func _init_default_catalog() -> void:
	_item_catalog = {
		"rifle_carbine_mk1": {"name": "Carbine Mk1", "slot": "main_arm", "icon_path": "res://assets/icons/carbine.png", "skin": "field_drab"},
		"pistol_9mm": {"name": "9mm Sidearm", "slot": "sidearm", "icon_path": "res://assets/icons/pistol.png", "skin": "matte_black"},
		"knife_utility": {"name": "Utility Knife", "slot": "melee", "icon_path": "res://assets/icons/knife.png", "skin": "steel"},
		"rig_light": {"name": "Light Rig", "slot": "armor", "icon_path": "res://assets/icons/rig.png", "skin": "olive"},
		"helmet_patrol": {"name": "Patrol Helmet", "slot": "helmet", "icon_path": "res://assets/icons/helmet.png", "skin": "olive"},
		"nvg_gen3": {"name": "Gen-3 NVG", "slot": "nvg", "icon_path": "res://assets/icons/nvg.png", "skin": "matte_black"},
		"flare_gun_m8": {"name": "Flare Gun (1x)", "slot": "flare_gun", "icon_path": "res://assets/icons/flare_gun.png", "skin": "signal_orange"},
		"radio_ht_basic": {"name": "HT Radio", "slot": "comms", "icon_path": "res://assets/icons/radio.png", "skin": "od_green"},
		"grenade_frag": {"name": "Frag Grenade", "slot": "backpack", "icon_path": "res://assets/icons/frag.png", "skin": "olive"},
		"ammo_556": {"name": "5.56mm Stack", "slot": "backpack", "icon_path": "res://assets/icons/ammo_556.png", "skin": "brass"}
	}


func _reset_to_default_loadout() -> void:
	# Starting loadout intentionally excludes NVG and flare guns.
	_loadout = {
		"main_arm": {"item_id": "rifle_carbine_mk1", "skin_id": "field_drab", "optic_id": "optic_iron"},
		"sidearm": {"item_id": "pistol_9mm", "skin_id": "matte_black", "optic_id": ""},
		"melee": {"item_id": "knife_utility", "skin_id": "steel", "optic_id": ""},
		"armor": {"item_id": "rig_light", "skin_id": "olive", "optic_id": ""},
		"helmet": {"item_id": "helmet_patrol", "skin_id": "olive", "optic_id": ""},
		"nvg": {},
		"flare_gun": {},
		"comms": {"item_id": "radio_ht_basic", "skin_id": "od_green", "optic_id": ""},
		"camo_id": _active_camo_id
	}
	_cache_stacks = {
		"grenade_frag": 40,
		"ammo_556": 300,
		"nvg_gen3": 1,
		"flare_gun_m8": 1
	}
	_backpack_stacks = {
		"ammo_556": 90
	}


func _rebuild_camo_dropdown() -> void:
	if not is_instance_valid(camo_option):
		return
	camo_option.clear()
	var selected_idx := 0
	for c in STANDARD_CAMOS:
		var cid := str(c["id"])
		camo_option.add_item(str(c["label"]))
		camo_option.set_item_metadata(camo_option.item_count - 1, cid)
		if cid == _active_camo_id:
			selected_idx = camo_option.item_count - 1

	if _dev_predator_unlocked:
		camo_option.add_item("Predator Camo (DEV)")
		camo_option.set_item_metadata(camo_option.item_count - 1, DEV_CAMO_ID)
		if _active_camo_id == DEV_CAMO_ID:
			selected_idx = camo_option.item_count - 1

	camo_option.select(selected_idx)


func _populate_item_list(target: ItemList, stacks: Dictionary, zone: String) -> void:
	if not is_instance_valid(target):
		return
	target.clear()
	var keys := stacks.keys()
	keys.sort()
	for k in keys:
		var item_id := str(k)
		var qty := int(stacks[k])
		if qty <= 0:
			continue
		var meta: Dictionary = _item_catalog.get(item_id, {"name": item_id})
		var label := "%s  x%d" % [str(meta.get("name", item_id)), qty]
		var icon := get_item_icon(item_id)
		var idx := target.add_item(label, icon)
		target.set_item_metadata(idx, {"zone": zone, "item_id": item_id, "qty": qty})


func _get_zone_dict(zone: String) -> Dictionary:
	if zone == "cache":
		return _cache_stacks
	if zone == "backpack":
		return _backpack_stacks
	return {}


func _on_cache_selected(index: int) -> void:
	if not is_instance_valid(cache_list):
		return
	var meta: Dictionary = cache_list.get_item_metadata(index)
	_selected_source = "cache"
	_selected_item_id = str(meta.get("item_id", ""))
	_sync_spinbox_max(int(meta.get("qty", 1)))


func _on_backpack_selected(index: int) -> void:
	if not is_instance_valid(backpack_list):
		return
	var meta: Dictionary = backpack_list.get_item_metadata(index)
	_selected_source = "backpack"
	_selected_item_id = str(meta.get("item_id", ""))
	_sync_spinbox_max(int(meta.get("qty", 1)))


func _sync_spinbox_max(max_qty: int) -> void:
	if not is_instance_valid(quantity_spin):
		return
	quantity_spin.max_value = max(1, max_qty)
	quantity_spin.value = min(quantity_spin.value, quantity_spin.max_value)


func _get_requested_qty() -> int:
	if is_instance_valid(quantity_spin):
		return int(quantity_spin.value)
	return 1


func _on_add_pressed() -> void:
	if _selected_item_id.is_empty():
		return
	var qty := _get_requested_qty()
	var meta: Dictionary = _item_catalog.get(_selected_item_id, {})
	var slot := str(meta.get("slot", "backpack"))
	if EQUIPMENT_SLOTS.has(slot) and _selected_source == "cache":
		equip_item_to_slot(slot, _selected_item_id, "cache")
	else:
		transfer_quantity("cache", "backpack", _selected_item_id, qty)


func _on_remove_pressed() -> void:
	if _selected_item_id.is_empty():
		return
	var qty := _get_requested_qty()
	transfer_quantity("backpack", "cache", _selected_item_id, qty)


func _on_camo_selected(index: int) -> void:
	if not is_instance_valid(camo_option):
		return
	var camo_id := str(camo_option.get_item_metadata(index))
	select_camo(camo_id)


func _refresh_status() -> void:
	if not is_instance_valid(status_label):
		return
	var dev_tag := "DEV UNLOCKED" if _dev_predator_unlocked else "STANDARD"
	status_label.text = "Camo: %s (%s) | Cache: %d stacks | Pack: %d stacks" % [
		_active_camo_id,
		dev_tag,
		_cache_stacks.size(),
		_backpack_stacks.size()
	]
