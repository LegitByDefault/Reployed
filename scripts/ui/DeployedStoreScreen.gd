class_name DeployedStoreScreen
extends Control

const CATALOG := [
	{"id": "copper_wire", "name": "Copper Wire (5m)", "type": "salvage", "price": 180},
	{"id": "car_battery", "name": "Car Battery", "type": "salvage", "price": 420},
	{"id": "fuel_can", "name": "Fuel Can", "type": "salvage", "price": 250},
	{"id": "radio_std", "name": "Tactical Radio", "type": "comms", "price": 600},
	{"id": "vest_lv2", "name": "Ballistic Vest Lv2", "type": "armor", "price": 950}
]

@onready var cash_label: Label = $TopBar/CashLabel
@onready var catalog_list: ItemList = $Content/CatalogList
@onready var status_label: Label = $StatusLabel

var trade_market := DeployedTradeMarket.new()

func _ready() -> void:
	add_child(trade_market)
	_refresh()

func _refresh() -> void:
	catalog_list.clear()
	for entry in CATALOG:
		catalog_list.add_item("%s — $%d" % [entry["name"], entry["price"]])
	var stash := get_node_or_null("/root/StashManager")
	cash_label.text = "Cash: $%d" % (int(stash.cash) if stash else 0)

func _on_buy_pressed() -> void:
	var sel := catalog_list.get_selected_items()
	if sel.is_empty():
		status_label.text = "Select an item first."
		return
	var entry: Dictionary = CATALOG[sel[0]]
	var stash := get_node_or_null("/root/StashManager")
	if not stash:
		return
	if int(stash.cash) < int(entry["price"]):
		status_label.text = "Not enough cash."
		return
	stash.cash -= int(entry["price"])
	stash.stash_items.append({
		"id": entry["id"],
		"name": entry["name"],
		"type": entry["type"]
	})
	stash.save_stash()
	status_label.text = "Bought %s." % entry["name"]
	_refresh()

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
