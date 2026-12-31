class_name DeployedRadioHud
extends Control

@onready var tier_select: OptionButton = $Bar/TierSelect
@onready var channel_spin: SpinBox = $Bar/ChannelSpin
@onready var power_toggle: CheckButton = $Bar/PowerToggle
@onready var radio_input: LineEdit = $Bar/RadioInput
@onready var radio_log: RichTextLabel = $RadioLog

var comms := DeployedRadioComms.new()
var current_tier: DeployedRadioComms.RadioTier = DeployedRadioComms.RadioTier.HT

func _ready() -> void:
	add_child(comms)
	comms.comms_message.connect(_on_comms_message)
	tier_select.clear()
	tier_select.add_item("HT", DeployedRadioComms.RadioTier.HT)
	tier_select.add_item("Manpack", DeployedRadioComms.RadioTier.MANPACK)
	tier_select.add_item("Base", DeployedRadioComms.RadioTier.BASE)
	tier_select.select(0)
	channel_spin.value = NetworkManager.local_radio_channel
	power_toggle.button_pressed = NetworkManager.local_radio_on

func _on_tier_selected(index: int) -> void:
	current_tier = tier_select.get_item_id(index) as DeployedRadioComms.RadioTier

func _on_channel_changed(value: float) -> void:
	NetworkManager.local_radio_channel = int(value)

func _on_power_toggled(pressed: bool) -> void:
	NetworkManager.local_radio_on = pressed

func _on_send_pressed() -> void:
	var msg := radio_input.text.strip_edges()
	if msg.is_empty():
		return
	var world := get_viewport().world_3d
	var ok := comms.transmit_message(
		world,
		NetworkManager.local_player_name,
		msg,
		Vector3.ZERO,
		Vector3(12, 0, -12),
		current_tier,
		NetworkManager.local_radio_on,
		NetworkManager.local_radio_channel,
		current_tier,
		NetworkManager.local_radio_on,
		NetworkManager.local_radio_channel
	)
	if not ok:
		radio_log.append_text("[color=red]Comms lost (no LOS/range, channel mismatch, or radio off).[/color]\n")
	radio_input.clear()

func _on_comms_message(sender_name: String, message: String, mode_label: String, signal_quality: float) -> void:
	radio_log.append_text("[color=lime][%s %.0f%%] %s:[/color] %s\n" % [mode_label, signal_quality * 100.0, sender_name, message])
