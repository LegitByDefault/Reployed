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

const DUFFLE_CAPACITIES := {
    DuffleSize.SMALL: 10.0,
    DuffleSize.MEDIUM: 18.0,
    DuffleSize.LARGE_BLACK: 35.0
}

signal carry_state_changed(speed_mult: float, left_hand_busy: bool, right_hand_busy: bool)

var backpack_size: BackpackSize = BackpackSize.SMALL
var backpack_items: Array[Dictionary] = []

# Hand and shoulder slots
var left_hand_duffle: Dictionary = {}   # Small (carry) or Large Black (drag)
var right_hand_duffle: Dictionary = {}  # Small (carry) or Large Black (drag)
var shoulder_duffle: Dictionary = {}    # Medium only (frees both hands!)

func get_backpack_used_weight() -> float:
    var total := 0.0
    for item in backpack_items:
        total += item.get("weight", 1.0)
    return total

func can_add_to_backpack(item: Dictionary) -> bool:
    return get_backpack_used_weight() + item.get("weight", 1.0) <= BACKPACK_CAPACITIES[backpack_size]

func equip_duffle(duffle: Dictionary, slot: String) -> bool:
    var size: DuffleSize = duffle.get("size", DuffleSize.SMALL)
    if slot == "shoulder":
        if size != DuffleSize.MEDIUM or not shoulder_duffle.is_empty():
            return false
        shoulder_duffle = duffle
    elif slot == "left_hand":
        if size == DuffleSize.MEDIUM or not left_hand_duffle.is_empty():
            return false
        left_hand_duffle = duffle
    elif slot == "right_hand":
        if size == DuffleSize.MEDIUM or not right_hand_duffle.is_empty():
            return false
        right_hand_duffle = duffle
    else:
        return false

    _recalculate_mobility()
    return true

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
    _recalculate_mobility()
    return dropped

func can_fire_two_handed() -> bool:
    return left_hand_duffle.is_empty() and right_hand_duffle.is_empty()

func _recalculate_mobility() -> void:
    var mult := 1.0
    if not shoulder_duffle.is_empty():
        mult -= 0.10
    for hand in [left_hand_duffle, right_hand_duffle]:
        if not hand.is_empty():
            var size: DuffleSize = hand.get("size", DuffleSize.SMALL)
            if size == DuffleSize.SMALL:
                mult -= 0.08
            elif size == DuffleSize.LARGE_BLACK:
                mult -= 0.28 # Dragging a large black duffle slows you heavily
    mult = clampf(mult, 0.35, 1.0)
    emit_signal("carry_state_changed", mult, not left_hand_duffle.is_empty(), not right_hand_duffle.is_empty())
