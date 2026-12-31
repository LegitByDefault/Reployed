class_name CarrySystem
extends Node

enum BackpackSize { NONE = 0, SMALL = 1, MEDIUM = 2, LARGE = 3 }
enum DuffleSize { SMALL = 1, MEDIUM = 2, LARGE_BLACK = 3 }

const BACKPACK_CAPACITIES := {
	BackpackSize.NONE: 4.0,
	BackpackSize.SMALL: 12.0,
	BackpackSize.MEDIUM: 22.0,
	BackpackSize.LARGE: 36.0
}

signal carry_state_changed(speed_mult: float, left_hand_busy: bool, right_hand_busy: bool)

var backpack_size: BackpackSize = BackpackSize.SMALL
var backpack_items: Array[Dictionary] = []

var left_hand_duffle: Dictionary = {}
var right_hand_duffle: Dictionary = {}
var shoulder_duffle: Dictionary = {}

var equipped_radio_tier: DeployedRadioComms.RadioTier = DeployedRadioComms.RadioTier.HT

func current_backpack_weight() -> float:
	var total := 0.0
	for item in backpack_items:
		total += float(item.get("weight", 0.0))
	return total

func can_add_to_backpack(item: Dictionary) -> bool:
	var cap: float = BACKPACK_CAPACITIES.get(backpack_size, 4.0)
	return current_backpack_weight() + float(item.get("weight", 0.0)) <= cap

func equip_duffle(duffle_data: Dictionary, slot: String) -> bool:
	if slot == "shoulder" and shoulder_duffle.is_empty():
		shoulder_duffle = duffle_data.duplicate(true)
		_emit_state()
		return true
	if slot == "left_hand" and left_hand_duffle.is_empty():
		left_hand_duffle = duffle_data.duplicate(true)
		_emit_state()
		return true
	if slot == "right_hand" and right_hand_duffle.is_empty():
		right_hand_duffle = duffle_data.duplicate(true)
		_emit_state()
		return true
	return false

func drop_duffle(slot: String) -> Dictionary:
	var dropped := {}
	if slot == "shoulder":
		dropped = shoulder_duffle
		shoulder_duffle = {}
	elif slot == "left_hand":
		dropped = left_hand_duffle
		left_hand_duffle = {}
	elif slot == "right_hand":
		dropped = right_hand_duffle
		right_hand_duffle = {}
	_emit_state()
	return dropped

func transfer_to_container(container_items: Array[Dictionary], index: int) -> bool:
	if index < 0 or index >= backpack_items.size():
		return false
	var item: Dictionary = backpack_items[index]
	backpack_items.remove_at(index)
	container_items.append(item)
	_emit_state()
	return true

func can_fire_two_handed() -> bool:
	return left_hand_duffle.is_empty() and right_hand_duffle.is_empty()

func _emit_state() -> void:
	var mult := 1.0
	if not shoulder_duffle.is_empty():
		mult *= 0.88
	if not left_hand_duffle.is_empty():
		mult *= 0.82
	if not right_hand_duffle.is_empty():
		mult *= 0.82
	var drag_large := int(left_hand_duffle.get("size", 0)) == DuffleSize.LARGE_BLACK or int(right_hand_duffle.get("size", 0)) == DuffleSize.LARGE_BLACK
	if drag_large:
		mult *= 0.72
	emit_signal("carry_state_changed", mult, not left_hand_duffle.is_empty(), not right_hand_duffle.is_empty())
