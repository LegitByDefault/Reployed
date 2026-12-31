class_name DeployedSalvageWreck
extends StaticBody3D

@export var wreck_label: String = "Disabled Humvee"
@export var salvage_pool: Array[String] = ["copper_wire", "car_battery", "fuel_can"]
@export var charges_left: int = 3

signal salvaged(item_id: String, remaining: int)

func on_interact(player: Node) -> void:
	if charges_left <= 0:
		return
	var carry := player.get_node_or_null("CarrySystem") as CarrySystem
	if carry == null:
		return
	var item_id: String = salvage_pool[randi() % salvage_pool.size()]
	var item := {"id": item_id, "name": item_id.replace("_", " ").capitalize(), "type": "salvage", "weight": 2.0}
	if carry.can_add_to_backpack(item):
		carry.backpack_items.append(item)
		charges_left -= 1
		emit_signal("salvaged", item_id, charges_left)
