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

func can_fire_two_handed() -> bool:
	return left_hand_duffle.is_empty() and right_hand_duffle.is_empty()
