extends "res://scripts/ui/DeployedSplash.gd"

func _show_menu() -> void:
	super()
	_button("SAFEHOUSE / STORE", func() -> void:
		add_child(load("res://scripts/economy/SafehouseScreen.gd").new()))
