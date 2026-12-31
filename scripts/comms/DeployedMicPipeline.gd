class_name DeployedMicPipeline
extends Node

signal mic_level_changed(rms_db: float, transmitting: bool)

@export var bus_name: String = "MicCapture"
@export var tx_threshold_db: float = -38.0

var mic_player: AudioStreamPlayer
var capture_effect: AudioEffectCapture
var is_recording: bool = false
var push_to_talk_held: bool = false

func _ready() -> void:
	_ensure_bus()
	mic_player = AudioStreamPlayer.new()
	mic_player.stream = AudioStreamMicrophone.new()
	mic_player.bus = bus_name
	add_child(mic_player)

func _ensure_bus() -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_mute(idx, true)
	var has_capture := false
	for i in range(AudioServer.get_bus_effect_count(idx)):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectCapture:
			capture_effect = AudioServer.get_bus_effect(idx, i)
			has_capture = true
			break
	if not has_capture:
		capture_effect = AudioEffectCapture.new()
		AudioServer.add_bus_effect(idx, capture_effect)

func set_transmitting(active: bool, can_transmit_comms: bool) -> void:
	push_to_talk_held = active and can_transmit_comms
	var idx := AudioServer.get_bus_index(bus_name)
	if idx != -1:
		AudioServer.set_bus_mute(idx, not push_to_talk_held)
	if push_to_talk_held and not is_recording:
		mic_player.play()
		is_recording = true
	elif not push_to_talk_held and is_recording:
		mic_player.stop()
		is_recording = false
	emit_signal("mic_level_changed", 0.0 if push_to_talk_held else -80.0, push_to_talk_held)

func pop_pcm_chunk(max_frames: int = 1024) -> PackedVector2Array:
	if not capture_effect or not push_to_talk_held:
		return PackedVector2Array()
	var avail := capture_effect.get_frames_available()
	if avail <= 0:
		return PackedVector2Array()
	return capture_effect.get_buffer(mini(avail, max_frames))
