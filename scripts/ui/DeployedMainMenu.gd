class_name DeployedMainMenu
extends Control

@onready var status_label: Label = $StatusLabel
@onready var info_panel: PanelContainer = $InfoPanel
@onready var info_text: RichTextLabel = $InfoPanel/InfoText
@onready var dev_code_input: LineEdit = $DevBar/DevCodeEdit
@onready var cash_label: Label = $CashLabel

func _ready() -> void:
	info_panel.visible = false
	_refresh_cash()

func _refresh_cash() -> void:
	var stash := get_node_or_null("/root/StashManager")
	if stash:
		cash_label.text = "Cash: $%d" % int(stash.cash)

func _on_about_pressed() -> void:
	info_text.text = GameConfig.ABOUT_TEXT
	info_panel.visible = true

func _on_help_pressed() -> void:
	info_text.text = GameConfig.HELP_TEXT
	info_panel.visible = true

func _on_close_info_pressed() -> void:
	info_panel.visible = false

func _on_unlock_dev_pressed() -> void:
	if GameConfig.unlock_dev_mode(dev_code_input.text.strip_edges()):
		status_label.text = "Dev access active (%s)." % GameConfig.DEV_NAME
	else:
		status_label.text = "Invalid dev code."

func _on_open_lobby_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/DeployedLobby.tscn")

func _on_open_stash_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/DeployedStashScreen.tscn")

func _on_open_store_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/DeployedStoreScreen.tscn")
