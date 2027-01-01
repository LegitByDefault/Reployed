extends Node3D

## Fire modes, weapon handling sounds, scope and sneaking.

# Which modes each weapon offers.
const WEAPON_MODES := {
	"rifle_carbine_mk1": ["SINGLE", "BURST", "FA"],
	"pistol_9mm": ["SINGLE"],
}
const ICONS := {"SINGLE": "|", "BURST": "| | |", "FA": "|||||"}
# How far each sound carries, in metres.
const REACH := {"shot": 150.0, "bolt": 12.0, "mag": 10.0, "click": 5.0, "step": 20.0, "sneak": 3.0}

var weapon_id := "rifle_carbine_mk1"
var world: DeployedWorldController
var weapon: DeployedWeaponController
var mode_index := 0
var burst_left := 0
var chaining := false
var holding := false
var sneaking := false
var scoped := false
var was_reloading := false
var step_left := 0.0
var mode_button: Button
var hold_button: Button
var sounds := {}
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	weapon = world.player.weapon_controller
	sounds = {
		"shot": _noise(0.2, 1), "bolt": _noise(0.09, 2), "mag": _noise(0.07, 4),
		"click": _noise(0.02, 1), "step": _noise(0.08, 8), "sneak": _noise(0.04, 12),
	}
	var layer := CanvasLayer.new()
	add_child(layer)
	mode_button = _button(layer, "", Vector2(24, 360))
	mode_button.pressed.connect(_next_mode)
	hold_button = _button(layer, "HOLD FIRE", Vector2(24, 430))
	hold_button.button_down.connect(func() -> void: holding = true)
	hold_button.button_up.connect(func() -> void: holding = false)
	_button(layer, "SCOPE", Vector2(24, 500)).pressed.connect(func() -> void:
		scoped = not scoped
		world.player.camera.fov = 30.0 if scoped else 75.0
		_emit("click"))
	_button(layer, "SNEAK", Vector2(24, 570)).pressed.connect(func() -> void:
		sneaking = not sneaking
		world.player.base_speed = 2.0 if sneaking else 5.5
		world.player.sprint_speed = 2.0 if sneaking else 8.5)
	weapon.shot_fired.connect(_on_shot)
	_show_mode()
	ready_to_run = true
	set_process(true)

func _button(layer: CanvasLayer, title: String, pos: Vector2) -> Button:
	var b := Button.new()
	b.text = title
	b.position = pos
	b.custom_minimum_size = Vector2(160, 60)
	layer.add_child(b)
	return b

func _mode() -> String:
	return WEAPON_MODES[weapon_id][mode_index]

func _show_mode() -> void:
	mode_button.text = "%s  %s" % [ICONS[_mode()], _mode()]
	hold_button.visible = _mode() == "FA"

func _next_mode() -> void:
	mode_index = (mode_index + 1) % WEAPON_MODES[weapon_id].size()
	holding = false
	burst_left = 0
	_show_mode()
	_emit("click")

func _on_shot(_point: Vector3, _zone: String) -> void:
	_emit("shot")
	if _mode() == "BURST" and burst_left == 0 and not chaining:
		burst_left = 2

func _process(delta: float) -> void:
	var player := world.player
	if player.process_mode == Node.PROCESS_MODE_DISABLED:
		holding = false
		burst_left = 0
		return
	if burst_left > 0:
		chaining = true
		if weapon.try_fire(player):
			burst_left -= 1
		chaining = false
		if weapon.ammo_in_mag <= 0:
			burst_left = 0
	if holding and _mode() == "FA":
		weapon.try_fire(player)
	if weapon.is_reloading and not was_reloading:
		_reload_sounds()
	was_reloading = weapon.is_reloading
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	if player.is_on_floor() and speed > 0.5:
		step_left -= delta
		if step_left <= 0.0:
			step_left = 0.35 if speed > 3.0 else 0.65
			_emit("step" if speed > 3.0 else "sneak")

func _reload_sounds() -> void:
	_emit("mag")
	await get_tree().create_timer(weapon.reload_time * 0.5).timeout
	_emit("mag")
	await get_tree().create_timer(weapon.reload_time * 0.4).timeout
	_emit("bolt")

func _noise(seconds: float, grain: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(int(22050 * seconds))
	var value := 0.0
	for i in data.size():
		if i % grain == 0:
			value = randf_range(-127.0, 127.0)
		var fade := 1.0 - float(i) / float(data.size())
		data[i] = int(value * fade * fade) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.data = data
	return wav

func _play(kind: String, pos: Vector3) -> void:
	var speaker := AudioStreamPlayer3D.new()
	speaker.stream = sounds[kind]
	speaker.max_distance = REACH[kind]
	speaker.unit_size = REACH[kind] / 8.0
	add_child(speaker)
	speaker.global_position = pos
	speaker.finished.connect(speaker.queue_free)
	speaker.play()

func _emit(kind: String) -> void:
	var pos := world.player.global_position + Vector3.UP
	_play(kind, pos)
	var net := get_node_or_null("../Net")
	if net and net.get("other_in") == true:
		hear_action.rpc(kind, pos)

@rpc("any_peer", "call_remote", "unreliable")
func hear_action(kind: String, pos: Vector3) -> void:
	if ready_to_run and REACH.has(kind):
		_play(kind, pos)
