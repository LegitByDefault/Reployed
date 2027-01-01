class_name DeployedTouchControls
extends CanvasLayer

## Multi-touch HUD with stance button and a movable layout.

signal move_vector_changed(vec: Vector2)
signal look_delta(delta_vec: Vector2)
signal interact_pressed
signal toggle_camera_pressed
signal fire_pressed
signal reload_pressed
signal jump_pressed
signal drop_duffle_pressed

const LAYOUT_PATH := "user://layout.json"
const PRONE_HOLD := 0.45
# x from the left if positive, from the right if negative; y up from the bottom; radius.
const DEFAULTS := {
	"stick": [200, -180, 90, ""],
	"fire": [-160, -210, 72, "FIRE"],
	"fire2": [90, -390, 50, "FIRE"],
	"aim": [-70, -350, 46, "AIM"],
	"jump": [-55, -110, 44, "JUMP"],
	"crouch": [-210, -70, 46, ""],
	"run": [360, -230, 40, "RUN"],
	"limp": [-200, -350, 34, "LIMP"],
	"reload": [-320, -70, 42, "RELOAD"],
	"use": [-310, -210, 40, "USE"],
	"mode": [-425, -60, 38, "|"],
	"drop": [-520, -50, 32, "DROP"],
	"mic": [350, -60, 36, "MIC"],
	"comms": [440, -60, 36, "CHAT"],
}

var pad: Control
var toolbar: HBoxContainer
var layout := {}
var touches := {}
var knob := Vector2.ZERO
var comms_open := false
var editing := false
var selected := ""
var running := false
var crouch_index := -1
var crouch_held := 0.0

func _ready() -> void:
	load_layout()
	pad = Control.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.draw.connect(_draw_pad)
	toolbar = HBoxContainer.new()
	toolbar.position = Vector2(300, 120)
	toolbar.visible = false
	add_child(toolbar)
	for entry in [["Bigger", _resize.bind(6.0)], ["Smaller", _resize.bind(-6.0)], ["Reset", _reset_layout], ["DONE", _finish_edit]]:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(140, 56)
		b.pressed.connect(entry[1])
		toolbar.add_child(b)

func load_layout() -> void:
	layout = DEFAULTS.duplicate(true)
	if not FileAccess.file_exists(LAYOUT_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	if data is Dictionary:
		for id in data:
			if layout.has(id) and data[id] is Array and data[id].size() >= 3:
				for i in 3:
					layout[id][i] = float(data[id][i])

func start_edit() -> void:
	editing = true
	toolbar.visible = true
	touches.clear()
	move_vector_changed.emit(Vector2.ZERO)

func _finish_edit() -> void:
	editing = false
	toolbar.visible = false
	touches.clear()
	var file := FileAccess.open(LAYOUT_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(layout))

func _reset_layout() -> void:
	layout = DEFAULTS.duplicate(true)

func _resize(amount: float) -> void:
	if layout.has(selected):
		layout[selected][2] = clampf(float(layout[selected][2]) + amount, 26.0, 130.0)

func _sibling(title: String) -> Node:
	var node := get_parent().get_node_or_null(title)
	return node if node and node.get("ready_to_run") == true else null

func _center(id: String) -> Vector2:
	var x := float(layout[id][0])
	return Vector2(pad.size.x + x if x < 0.0 else x, pad.size.y + float(layout[id][1]))

func _radius(id: String) -> float:
	return float(layout[id][2])

func _shown(id: String) -> bool:
	if id in ["mic", "comms"]:
		return editing or _sibling("Net") != null
	return true

## Stick figure that matches the current stance.
func _draw_stance(at: Vector2, stance: int) -> void:
	var c := Color.WHITE
	var lines: Array
	var head: Vector2
	if stance == 0:
		head = Vector2(0, -20)
		lines = [[0, -14, 0, 6], [0, 6, -8, 24], [0, 6, 8, 24], [-11, -3, 11, -3]]
	elif stance == 1:
		head = Vector2(4, -13)
		lines = [[2, -7, -5, 9], [-5, 9, 11, 10], [11, 10, 5, 23], [-5, 9, -10, 23], [0, -2, 14, -1]]
	else:
		head = Vector2(21, 2)
		lines = [[15, 8, -8, 12], [-8, 12, -26, 14], [8, 9, 24, 15]]
	pad.draw_circle(at + head, 5.5, c)
	for l in lines:
		pad.draw_line(at + Vector2(l[0], l[1]), at + Vector2(l[2], l[3]), c, 3.0)

func _draw_pad() -> void:
	var font := ThemeDB.fallback_font
	var feel := _sibling("WeaponFeel")
	var view := _sibling("SoldierView")
	for id in layout:
		if not _shown(id):
			continue
		var at := _center(id)
		var radius := _radius(id)
		var down: bool = id in touches.values() or (id == "run" and running)
		var fill := Color(1, 0.75, 0.2, 0.55) if down or (editing and id == selected) else Color(0, 0, 0, 0.3)
		pad.draw_circle(at, radius, fill)
		pad.draw_arc(at, radius, 0.0, TAU, 32, Color(1, 1, 1, 0.55), 2.0)
		if id == "stick":
			pad.draw_circle(at + knob, radius * 0.42, Color(1, 1, 1, 0.45))
		elif id == "crouch":
			_draw_stance(at, view.stance if view else 0)
		else:
			var title: String = DEFAULTS[id][3]
			if id == "mode" and feel:
				title = feel.mode_button.text.get_slice("  ", 0)
			elif id == "limp" and view and view.limp:
				title = "GET UP"
			pad.draw_string(font, at + Vector2(-radius, 6), title, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 16)

func _process(delta: float) -> void:
	var feel := _sibling("WeaponFeel")
	if feel:
		feel.mode_button.get_parent().visible = false
	var net := _sibling("Net")
	if net:
		net.log_label.get_parent().visible = comms_open
	if crouch_index >= 0:
		crouch_held += delta
		if crouch_held >= PRONE_HOLD:
			crouch_index = -1
			var view := _sibling("SoldierView")
			if view:
				view.set_stance(2)
	pad.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		var role: String = touches.get(event.index, "")
		if editing:
			if layout.has(role):
				var at: Vector2 = event.position
				layout[role][0] = at.x - pad.size.x if at.x > pad.size.x * 0.5 else at.x
				layout[role][1] = at.y - pad.size.y
		elif role == "stick":
			_update_stick(event.position)
		elif role in ["look", "fire", "fire2"]:
			look_delta.emit(event.relative)

func _press(index: int, at: Vector2) -> void:
	for id in layout:
		if _shown(id) and at.distance_to(_center(id)) <= _radius(id):
			touches[index] = id
			if editing:
				selected = id
			elif id == "stick":
				_update_stick(at)
			elif id == "crouch":
				crouch_index = index
				crouch_held = 0.0
			else:
				_action(id, true)
			return
	if not editing:
		touches[index] = "look"

func _release(index: int) -> void:
	var role: String = touches.get(index, "")
	touches.erase(index)
	if editing or role == "":
		return
	if role == "stick":
		knob = Vector2.ZERO
		move_vector_changed.emit(Vector2.ZERO)
		_sprint(running)
	elif role == "crouch":
		# A short tap toggles crouch; a long hold has already gone prone.
		if crouch_index == index:
			crouch_index = -1
			var view := _sibling("SoldierView")
			if view:
				view.set_stance(0 if view.stance == 1 else 1)
	else:
		_action(role, false)

func _action(id: String, down: bool) -> void:
	var feel := _sibling("WeaponFeel")
	var view := _sibling("SoldierView")
	var net := _sibling("Net")
	var limp: bool = view != null and view.limp
	if id in ["fire", "fire2"]:
		if feel:
			feel.holding = down and not limp
		if down and not limp:
			fire_pressed.emit()
		return
	if id == "mic":
		if net:
			net.talking = down
		return
	if not down or (limp and id not in ["limp", "comms"]):
		return
	match id:
		"jump": jump_pressed.emit()
		"reload": reload_pressed.emit()
		"use": interact_pressed.emit()
		"drop": drop_duffle_pressed.emit()
		"comms": comms_open = not comms_open
		"run":
			running = not running
			if running and view:
				view.set_stance(0)
			_sprint(running)
		"limp":
			if view:
				view.set_limp(not view.limp)
		"mode":
			if feel:
				feel._next_mode()
		"aim":
			if view:
				view.scoped = not view.scoped
			if feel:
				feel._emit("click")

func _sprint(on: bool) -> void:
	var view := _sibling("SoldierView")
	if view and view.stance == 0 and not view.limp:
		view.world.player.base_speed = 8.5 if on else 5.5

func _update_stick(at: Vector2) -> void:
	var radius := _radius("stick")
	knob = (at - _center("stick")).limit_length(radius)
	var vec := knob / radius
	move_vector_changed.emit(vec)
	_sprint(running or vec.y < -0.95)
