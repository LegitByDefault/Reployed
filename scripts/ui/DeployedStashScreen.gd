class_name DeployedStashScreen
extends Control

@onready var cash_label: Label = $TopBar/CashLabel
@onready var items_list: ItemList = $Content/ItemsList
@onready var craft_status: Label = $Content/CraftPanel/CraftStatus

var craft_manager := DeployedSalvageCraft.new()

func _ready() -> void:
	add_child(craft_manager)
	_refresh_ui()

func _refresh_ui() -> void:
	items_list.clear()
	var stash := get_node_or_null("/root/StashManager")
	if not stash:
		cash_label.text = "Cash: $0"
		return
	cash_label.text = "Stash Cash: $%d" % int(stash.cash)
	for item in stash.stash_items:
		items_list.add_item("%s (%s)" % [item.get("name", "Item"), item.get("type", "gear")])

func _on_craft_feedline_pressed() -> void:
	var stash := get_node_or_null("/root/StashManager")
	if not stash:
		return
	var counts := _count_stash_ids(stash.stash_items)
	if craft_manager.can_craft("radio_boost_kit", counts, true):
		stash.stash_items.append({"id": "radio_boost_kit", "name": "Antenna Feedline Kit", "type": "comms"})
		stash.save_stash()
		craft_status.text = "Crafted Antenna Feedline Kit in stash."
		_refresh_ui()
	else:
		craft_status.text = "Need 4x copper_wire in stash."

func _count_stash_ids(items: Array) -> Dictionary:
	var counts := {}
	for entry in items:
		var item_id: String = str(entry.get("id", ""))
		if item_id != "":
			counts[item_id] = int(counts.get(item_id, 0)) + 1
	return counts

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
