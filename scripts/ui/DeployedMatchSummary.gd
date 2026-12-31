class_name DeployedMatchSummary
extends Control

@onready var title_label: Label = $Panel/VBox/TitleLabel
@onready var stats_label: Label = $Panel/VBox/StatsLabel

func _ready() -> void:
	var stash := get_node_or_null("/root/StashManager")
	var cash := int(stash.cash) if stash else 0
	var count := int(stash.stash_items.size()) if stash else 0
	title_label.text = "MATCH DEBRIEF"
	stats_label.text = "Current Stash Cash: $%d\nStored Items: %d" % [cash, count]

func _on_return_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")

func _on_open_stash_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/DeployedStashScreen.tscn")
