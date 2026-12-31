class_name DeployedLootItem
extends StaticBody3D

@export var item_id: String = "copper_wire"
@export var item_name: String = "Copper Wire (5m)"
@export var weight: float = 1.5
@export var is_duffle: bool = false
@export var duffle_size: int = 1 # 1=SMALL, 2=MEDIUM, 3=LARGE_BLACK

func on_interact(player: Node) -> void:
	var carry: CarrySystem = player.get_node_or_null("CarrySystem")
	if not carry:
		return

	if is_duffle:
		var duffle_data := {"id": item_id, "name": item_name, "size": duffle_size}
		var slot := "shoulder" if duffle_size == 2 else "left_hand"
		if slot == "left_hand" and not carry.left_hand_duffle.is_empty():
			slot = "right_hand"
		if carry.equip_duffle(duffle_data, slot):
			queue_free()
	else:
		if carry.can_add_to_backpack({"id": item_id, "name": item_name, "weight": weight}):
			carry.backpack_items.append({"id": item_id, "name": item_name, "weight": weight})
			queue_free()
