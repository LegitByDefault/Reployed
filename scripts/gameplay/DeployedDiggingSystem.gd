class_name DeployedDiggingSystem
extends Node

signal dig_progress(progress: float, stamina: float)
signal fortification_ready(kind: String, world_pos: Vector3, cover_height: float)

@export var max_stamina: float = 100.0
@export var drain_per_second: float = 24.0
@export var regen_per_second: float = 16.0
@export var dig_seconds_foxhole: float = 4.0
@export var dig_seconds_trench: float = 8.0

var stamina: float = 100.0
var _progress: float = 0.0
var _active_kind: String = "foxhole"

func set_kind(kind: String) -> void:
	var k := kind.to_lower()
	_active_kind = "trench" if k == "trench" else "foxhole"
	_progress = 0.0

func update_digging(delta: float, is_holding_dig: bool, world_pos: Vector3) -> void:
	if not is_holding_dig or stamina <= 1.0:
		stamina = minf(max_stamina, stamina + regen_per_second * delta)
		emit_signal("dig_progress", _progress, stamina)
		return
	var target_secs := dig_seconds_trench if _active_kind == "trench" else dig_seconds_foxhole
	stamina = maxf(0.0, stamina - drain_per_second * delta)
	_progress = clampf(_progress + (delta / target_secs), 0.0, 1.0)
	emit_signal("dig_progress", _progress, stamina)
	if _progress >= 1.0:
		var cover_h := 1.25 if _active_kind == "trench" else 0.85
		_progress = 0.0
		emit_signal("fortification_ready", _active_kind, world_pos, cover_h)
