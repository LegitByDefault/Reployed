extends "res://scripts/modes/ModeDirector.gd"

## The alarm goes up only when a living guard has actually seen or heard gunfire.

func _spotted(_delta: float) -> bool:
	for guard in guards:
		if is_instance_valid(guard) and guard.alerted:
			return true
	return false
