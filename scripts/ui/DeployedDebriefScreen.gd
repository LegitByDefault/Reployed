class_name DeployedDebriefScreen
extends CanvasLayer

signal return_to_lobby_pressed()

var _panel: PanelContainer
var _title: Label
var _details: Label

func _ready() -> void:
	layer = 90
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(360, 200)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	_panel.add_child(vbox)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title)

	_details = Label.new()
	_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_details)

	var btn := Button.new()
	btn.text = "Return to Lobby"
	btn.pressed.connect(func():
		_panel.visible = false
		emit_signal("return_to_lobby_pressed")
	)
	vbox.add_child(btn)

func show_summary(summary: Dictionary) -> void:
	var outcome := str(summary.get("outcome", "KIA"))
	_title.text = "EXTRACTED" if outcome == "EXTRACTED" else "KIA"
	_details.text = "Cash: $%d  |  Items Saved: %d" % [
		int(summary.get("cash_gained", 0)),
		int(summary.get("item_count", 0))
	]
	_panel.visible = true
