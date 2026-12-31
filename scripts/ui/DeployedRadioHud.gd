class_name DeployedRadioHud
extends Control

@onready var channel_spin: SpinBox = $Bar/ChannelSpin
@onready var power_toggle: CheckButton = $Bar/PowerToggle
@onready var radio_input: LineEdit = $Bar/RadioInput
@onready var radio_log: RichTextLabel = $RadioLog

var comms := DeployedRadioComms.new()

func _ready() -> void:
	add_child(comms)
	comms.comms_message.connect(_on_comms_message)
	channel_spin.value = NetworkManager.local_radio_channel
	power_toggle.button_pressed = NetworkManager.local_radio_on

func _on_channel_changed(value: float) -> void:
	NetworkManager.local_radio_channel = int(value)

func _on_power_toggled(pressed: bool) -> void:
	NetworkManager.local_radio_on = pressed

func _on_send_pressed() -> void:
	var msg := radio_input.text.strip_edges()
	if msg.is_empty():
		return
	var ok := comms.send_radio_text(
		NetworkManager.local_player_name,
		msg,
		NetworkManager.local_radio_channel,
		true,
		NetworkManager.local_radio_on
	)
	if not ok:
		radio_log.append_text("[color=red]Radio blocked (check power or match rules).[/color]\n")
	radio_input.clear()

func _on_comms_message(sender_name: String, message: String, channel: int) -> void:
	radio_log.append_text("[color=lime][CH %d] %s:[/color] %s\n" % [channel, sender_name, message])
