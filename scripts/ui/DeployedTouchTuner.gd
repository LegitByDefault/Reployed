class_name DeployedTouchTuner
extends RefCounted

const PREFS_PATH := "user://touch_prefs.cfg"

static func load_prefs() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(PREFS_PATH) != OK:
		return {"look_sens": 0.22, "deadzone": 0.14, "invert_y": false}
	return {
		"look_sens": float(cfg.get_value("touch", "look_sens", 0.22)),
		"deadzone": float(cfg.get_value("touch", "deadzone", 0.14)),
		"invert_y": bool(cfg.get_value("touch", "invert_y", false))
	}

static func save_prefs(look_sens: float, deadzone: float, invert_y: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("touch", "look_sens", clampf(look_sens, 0.05, 1.0))
	cfg.set_value("touch", "deadzone", clampf(deadzone, 0.02, 0.4))
	cfg.set_value("touch", "invert_y", invert_y)
	cfg.save(PREFS_PATH)

static func apply_deadzone(raw: Vector2, deadzone: float) -> Vector2:
	if raw.length() < deadzone:
		return Vector2.ZERO
	return raw.normalized() * ((raw.length() - deadzone) / (1.0 - deadzone))
