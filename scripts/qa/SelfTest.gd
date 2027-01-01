extends Node

## Only runs in the automated build check: walks through every mode so errors get reported.

const MODES := ["Solo Raid", "Hostage Rescue", "Intel Recovery", "Base Recon", "Covert Release", "Evade & Extract"]
const MAPS := ["Countryside", "Village", "City", "Mountains", "Countryside", "Village"]

var frames := 0

func _ready() -> void:
	set_process(DisplayServer.get_name() == "headless")

func _process(_delta: float) -> void:
	frames += 1
	var world := get_parent()
	var view := world.get_node_or_null("SoldierView")
	var arsenal := world.get_node_or_null("Arsenal")
	var field := world.get_node_or_null("Battlefield")
	if frames == 40 and view and view.ready_to_run:
		view.set_stance(2)
		world.player.try_fire()
	if frames == 60 and arsenal and arsenal.ready_to_run:
		arsenal._equip(1)
		world.player.try_fire()
		view.set_stance(0)
	if frames == 70 and field and field.ready_to_run:
		field.throw_grenade()
		field.place_mine()
		field.dig()
		field._explode(Vector3(40, 0.5, 40))
	if frames == 110:
		var step := int(GameConfig.match_settings.get("test_step", 0)) + 1
		if step < MODES.size():
			GameConfig.match_settings["test_step"] = step
			GameConfig.match_settings["mode"] = MODES[step]
			GameConfig.match_settings["map"] = MAPS[step]
			print("selftest ", MODES[step])
			get_tree().reload_current_scene()
