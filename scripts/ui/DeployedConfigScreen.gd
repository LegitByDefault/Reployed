class_name DeployedConfigScreen
extends Control

@onready var role_label: Label = $Panel/VBox/RoleLabel
@onready var quality_option: OptionButton = $Panel/VBox/QualityRow/QualityOption
@onready var fov_slider: HSlider = $Panel/VBox/FovRow/FovSlider
@onready var ptt_toggle: CheckButton = $Panel/VBox/PttToggle
@onready var host_box: VBoxContainer = $Panel/VBox/HostBox
@onready var dev_box: VBoxContainer = $Panel/VBox/DevBox
@onready var status_label: Label = $Panel/VBox/StatusLabel

func _ready() -> void:
	quality_option.clear()
	quality_option.add_item("Balanced Android", 0)
	quality_option.add_item("High Tactical", 1)
	quality_option.add_item("Ultra Preview", 2)
	quality_option.select(1)
	_refresh_permissions()

func _refresh_permissions() -> void:
	var role_name: String = GameConfig.Role.keys()[GameConfig.local_role]
	role_label.text = "Active Role: %s" % role_name
	host_box.visible = GameConfig.can_edit_host_settings()
	dev_box.visible = GameConfig.can_edit_dev_settings()

func _on_quality_selected(idx: int) -> void:
	var gfx := get_node_or_null("/root/GraphicsConfig")
	if gfx and gfx.has_method("set_preset"):
		gfx.set_preset(idx)
	status_label.text = "Graphics preset updated."

func _on_zone_toggled(pressed: bool) -> void:
	if GameConfig.can_edit_host_settings():
		GameConfig.match_settings["zone_enabled"] = pressed

func _on_gore_toggled(pressed: bool) -> void:
	if GameConfig.can_edit_dev_settings():
		GameConfig.dev_settings["limb_dismemberment_enabled"] = pressed

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
