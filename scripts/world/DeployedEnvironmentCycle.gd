class_name DeployedEnvironmentCycle
extends Node

@export var game_minutes_per_real_sec: float = 0.5
@export var time_of_day_hours: float = 6.0
@export var nvg_drain_per_sec: float = 1.25
@export var flashlight_drain_per_sec: float = 0.65

var battery_pct: float = 100.0
var nvg_active: bool = false
var flashlight_active: bool = false

signal time_ticked(hour_24: float, is_night: bool)
signal battery_changed(battery_pct: float)

func _process(delta: float) -> void:
	time_of_day_hours = fmod(time_of_day_hours + (delta * game_minutes_per_real_sec) / 60.0, 24.0)
	var is_night := time_of_day_hours < 5.5 or time_of_day_hours > 19.5
	time_ticked.emit(time_of_day_hours, is_night)

	var drain := 0.0
	if nvg_active:
		drain += nvg_drain_per_sec * delta
	if flashlight_active:
		drain += flashlight_drain_per_sec * delta
	if drain > 0.0:
		battery_pct = maxf(0.0, battery_pct - drain)
		if battery_pct <= 0.0:
			nvg_active = false
			flashlight_active = false
		battery_changed.emit(battery_pct)

func compute_visual_detection_multiplier(has_ghillie: bool, is_prone_camo_blanket: bool, distance_m: float) -> float:
	var mult := 1.0
	if has_ghillie:
		mult *= 0.45
	if is_prone_camo_blanket:
		mult *= 0.35
	if distance_m > 120.0:
		mult *= 0.7
	return clampf(mult, 0.15, 1.0)
