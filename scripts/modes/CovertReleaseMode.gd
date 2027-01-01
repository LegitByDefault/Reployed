extends "res://scripts/modes/HostageRescueMode.gd"

## Rescue or silence the hostage before they talk. Solo prototype.

var intel_left := 180.0
var spotted := false
var start_ammo := -1

func _ready() -> void:
	super()
	var layer := CanvasLayer.new()
	add_child(layer)
	var b := Button.new()
	b.text = "SILENCE HOSTAGE"
	b.position = Vector2(270, 130)
	b.custom_minimum_size = Vector2(220, 64)
	b.pressed.connect(func() -> void:
		if not done and _near():
			_win("Hostage silenced."))
	layer.add_child(b)

func _win(text: String) -> void:
	var reward := 2000 if spotted else 4000
	_finish("%s +$%d" % [text, reward], reward)

func _finish(text: String, reward: int) -> void:
	if text.begins_with("Hostage rescued"):
		reward = 2000 if spotted else 4000
		text = "Hostage rescued! +$%d" % reward
	super(text, reward)

func _physics_process(delta: float) -> void:
	super(delta)
	if done:
		return
	if start_ammo < 0:
		start_ammo = world.player.weapon_controller.ammo_in_mag
	if alarm_left < 30.0 or world.player.weapon_controller.ammo_in_mag < start_ammo:
		spotted = true
	intel_left -= delta
	if intel_left <= 0.0:
		_finish("The hostage gave up your intel. Mission failed.", 0)
		return
	label.text += "\nHostage talks in %ds | %s" % [ceili(intel_left), "DETECTED" if spotted else "UNSEEN"]
