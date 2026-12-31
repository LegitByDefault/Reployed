class_name DeployedBattlefieldExit
extends Node

@export var menu_scene_path: String = "res://scenes/MainMenu.tscn"
@export var hud_layer_path: NodePath = NodePath("HudLayer")

func _ready() -> void:
	var hud_layer := get_node_or_null(hud_layer_path) as CanvasLayer
	if hud_layer == null:
		return

	var btn := Button.new()
	btn.name = "ReturnToMenuButton"
	btn.text = "← Menu"
	btn.position = Vector2(18, 18)
	btn.custom_minimum_size = Vector2(110, 42)
	btn.pressed.connect(return_to_menu)
	hud_layer.add_child(btn)

func return_to_menu() -> void:
	# Keep multiplayer.multiplayer_peer active so LAN connection & host state survive.
	if ResourceLoader.exists(menu_scene_path):
		get_tree().change_scene_to_file(menu_scene_path)
	else:
		push_warning("DeployedBattlefieldExit: menu scene not found at %s" % menu_scene_path)
