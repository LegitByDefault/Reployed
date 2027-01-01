class_name DeployedTouchControls
extends CanvasLayer

## PUBG-style multi-touch layout: move, aim and fire all at the same time.

signal move_vector_changed(vec: Vector2)
signal look_delta(delta_vec: Vector2)
signal interact_pressed
signal toggle_camera_pressed
signal fire_pressed
signal reload_pressed
signal jump_pressed
signal drop_duffle_pressed

@export var stick_radius: float = 90.0

# Offsets from the bottom-right corner (negative x) or bottom-left (positive x), then radius.
const BUTTONS := {
	"fire": [-160, -210, 72, "FIRE"],
	"fire2": [90, -390, 50, "FIRE"],
	"aim": [-70, -350, 46, "AIM"],
	"jump": [-55, -110, 44, "JUMP"],
	"crouch": [-210, -70, 42, "CROUCH"],
	"reload": [-320, -70, 42, "RELOAD"],
	"use": [-310, -210, 40, "USE"],
	"mode": [-425, -60, 38, "|"],
	"view": [-60, -460, 36, "VIEW"],
	"drop": [-520, -50, 32, "DROP"],
	"mic": [350, -60, 36, "MIC"],
	"comms": [440, -60, 36, "CHAT"],
}

var pad: Control
var touches := {}
var knob := Vector2.ZERO
var comms_open := false

func _ready() -> void:
	pad = Control.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.draw.connect(_draw_pad)

func _sibling(title: String) -> Node:
	var node := get_parent().get_node_or_null(title)
	return node if node and node.get("ready_to_run") == true else null

func _center(id: String) -> Vector2:
	var size := pad.size
	var x: float = BUTTONS[id][0]
	var y: float = BUTTONS[id][1]
	return Vector2(size.x + x if x < 0.0 else x, size.y + y)

func _stick_center() -> Vector2:
	return Vector2(200.0, pad.size.y - 180.0)

func _shown(id: String) -> bool:
	if id in ["mic", "comms"]:
		return _sibling("Net") != null
	return true

func _draw_pad() -> void:
	var font := ThemeDB.fallback_font
	var feel := _sibling("WeaponFeel")
	pad.draw_circle(_stick_center(), stick_radius, Color(0, 0, 0, 0.25))
	pad.draw_circle(_stick_center() + knob, 38.0, Color(1, 1, 1, 0.45))
	for id in BUTTONS:
		if not _shown(id):
			continue
		var at := _center(id)
		var radius: float = BUTTONS[id][2]
		var title: String = BUTTONS[id][3]
		if id == "mode" and feel:
			title = feel.mode_button.text.get_slice("  ", 0)
		var down: bool = id in touches.values()
		pad.draw_circle(at, radius, Color(1, 0.75, 0.2, 0.55) if down else Color(0, 0, 0, 0.35))
		pad.draw_arc(at, radius, 0.0, TAU, 32, Color(1, 1, 1, 0.55), 2.0)
		pad.draw_string(font, at + Vector2(-radius, 6), title, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 16)

func _process(_delta: float) -> void:
	var feel := _sibling("WeaponFeel")
	if feel:
		feel.mode_button.get_parent().visible = false
	var net := _sibling("Net")
	if net:
		net.log_label.get_parent().visible = comms_open
	pad.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		var role: String = touches.get(event.index, "")
		if role == "move":
			_update_stick(event.position)
		elif role in ["look", "fire", "fire2"]:
			look_delta.emit(event.relative)

func _press(index: int, at: Vector2) -> void:
	for id in BUTTONS:
		if _shown(id) and at.distance_to(_center(id)) <= float(BUTTONS[id][2]):
			touches[index] = id
			_action(id, true)
			return
	if at.x < pad.size.x * 0.4 and at.y > pad.size.y * 0.4 and not "move" in touches.values():
		touches[index] = "move"
		_update_stick(at)
	else:
		touches[index] = "look"

func _release(index: int) -> void:
	var role: String = touches.get(index, "")
	touches.erase(index)
	if role == "move":
		knob = Vector2.ZERO
		move_vector_changed.emit(Vector2.ZERO)
		_sprint(false)
	elif role != "":
		_action(role, false)

func _action(id: String, down: bool) -> void:
	var feel := _sibling("WeaponFeel")
	var view := _sibling("SoldierView")
	var net := _sibling("Net")
	if id in ["fire", "fire2"]:
		if feel:
			feel.holding = down
		if down:
			fire_pressed.emit()
		return
	if id == "mic":
		if net:
			net.talking = down
		return
	if not down:
		return
	match id:
		"jump": jump_pressed.emit()
		"reload": reload_pressed.emit()
		"use": interact_pressed.emit()
		"drop": drop_duffle_pressed.emit()
		"view": toggle_camera_pressed.emit()
		"comms": comms_open = not comms_open
		"mode":
			if feel:
				feel._next_mode()
		"aim":
			if view:
				view.scoped = not view.scoped
			if feel:
				feel._emit("click")
		"crouch":
			if view:
				view.set_crouch(not view.crouched)

func _sprint(on: bool) -> void:
	var view := _sibling("SoldierView")
	if view and not view.crouched:
		view.world.player.base_speed = 8.5 if on else 5.5

func _update_stick(at: Vector2) -> void:
	knob = (at - _stick_center()).limit_length(stick_radius)
	var vec := knob / stick_radius
	move_vector_changed.emit(vec)
	_sprint(vec.y < -0.95)
