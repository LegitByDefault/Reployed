class_name DeployedRadioComms
extends Node

signal comms_message(sender_name: String, message: String, channel: int)

func can_transmit(sender_has_radio: bool, sender_radio_on: bool) -> bool:
	if NetworkManager.current_phase != NetworkManager.MatchPhase.IN_MATCH:
		return bool(GameConfig.match_settings.get("open_mic_pregame", true))
	if not bool(GameConfig.match_settings.get("radio_only_in_match", true)):
		return true
	return sender_has_radio and sender_radio_on

func can_receive(sender_channel: int, receiver_has_radio: bool, receiver_radio_on: bool, receiver_channel: int) -> bool:
	if NetworkManager.current_phase != NetworkManager.MatchPhase.IN_MATCH:
		return true
	if not (receiver_has_radio and receiver_radio_on):
		return false
	return sender_channel == receiver_channel

func send_radio_text(sender_name: String, message: String, channel: int, has_radio: bool, radio_on: bool) -> bool:
	if message.strip_edges().is_empty():
		return false
	if not can_transmit(has_radio, radio_on):
		return false
	emit_signal("comms_message", sender_name, message, channel)
	return true
