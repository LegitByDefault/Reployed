class_name DeployedLogOverlay
extends CanvasLayer

var _panel: PanelContainer
var _text: TextEdit

func _ready() -> void:
	layer = 100
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	_panel.add_child(vbox)

	var bar := HBoxContainer.new()
	vbox.add_child(bar)

	var refresh := Button.new()
	refresh.text = "Refresh Log"
	refresh.pressed.connect(_refresh_log)
	bar.add_child(refresh)

	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func(): _panel.visible = false)
	bar.add_child(close)

	_text = TextEdit.new()
	_text.editable = false
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_text)

func toggle() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		_refresh_log()

func _refresh_log() -> void:
	var logger := get_tree().root.get_node_or_null("CrashLogger")
	if logger and logger.has_method("read_recent_log"):
		_text.text = logger.call("read_recent_log", 120)
	else:
		_text.text = "CrashLogger autoload not active."
