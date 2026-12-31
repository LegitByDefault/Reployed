class_name DeployedVoiceRouter
extends Node

@export var voice_bus_name: String = "Voice"
@export var ptt_active: bool = false
@export var open_mic: bool = false

func can_transmit() -> bool:
	return ptt_active or open_mic

func apply_link_profile(profile: Dictionary, voice_player: AudioStreamPlayer3D = null) -> void:
	var mode := str(profile.get("mode", "NONE"))
	var clarity := clampf(float(profile.get("clarity", 0.0)), 0.0, 1.0)
	var bus_idx := AudioServer.get_bus_index(voice_bus_name)
	if bus_idx >= 0:
		if mode == "NONE" or mode == "OUT_OF_RANGE":
			AudioServer.set_bus_volume_db(bus_idx, -80.0)
		else:
			var db := lerpf(-24.0, 0.0, clarity)
			AudioServer.set_bus_volume_db(bus_idx, db)
	if voice_player:
		voice_player.volume_db = -80.0 if clarity <= 0.01 else lerpf(-26.0, 0.0, clarity)
