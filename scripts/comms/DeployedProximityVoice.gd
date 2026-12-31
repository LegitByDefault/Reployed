class_name DeployedProximityVoice
extends Node

@export var base_radius_m: float = 18.0
@export var yell_max_radius_m: float = 68.0
@export var yell_rms_threshold: float = 0.35

signal voice_radius_updated(radius_m: float, is_yelling: bool)

func compute_voice_radius(rms_level: float, is_prone_muffled: bool = false) -> float:
	var clamped := clampf(rms_level, 0.0, 1.0)
	var is_yelling := clamped >= yell_rms_threshold
	var t := inverse_lerp(0.05, 1.0, clamped) if clamped > 0.05 else 0.0
	var radius := lerpf(base_radius_m, yell_max_radius_m, clampf(t, 0.0, 1.0))
	if is_prone_muffled and not is_yelling:
		radius *= 0.65
	voice_radius_updated.emit(radius, is_yelling)
	return radius
