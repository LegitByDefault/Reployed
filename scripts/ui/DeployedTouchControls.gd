class_name DeployedTouchControls
extends CanvasLayer

signal move_vector_changed(vec: Vector2)
signal look_delta(delta_vec: Vector2)
signal interact_pressed
signal toggle_camera_pressed
signal fire_pressed

@onready var move_pad: VirtualJoystick = $MovePad

var _look_touch_index: int = -1
var _last_look_pos: Vector2 = Vector2.ZERO

func _ready() -> void:
	if move_pad and move_pad.has_signal("analog_changed"):
		move_pad.analog_changed.connect(func(v: Vector2) -> void:
			emit_signal("move_vector_changed", v)
		)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and event.position.x > get_viewport().get_visible_rect().size.x * 0.5 and _look_touch_index == -1:
			_look_touch_index = event.index
			_last_look_pos = event.position
		elif not event.pressed and event.index == _look_touch_index:
			_look_touch_index = -1
	elif event is InputEventScreenDrag and event.index == _look_touch_index:
		var delta := event.position - _last_look_pos
		_last_look_pos = event.position
		emit_signal("look_delta", delta)

func _on_fire_button_pressed() -> void:
	emit_signal("fire_pressed")

func _on_interact_button_pressed() -> void:
	emit_signal("interact_pressed")

func _on_cam_button_pressed() -> void:
	emit_signal("toggle_camera_pressed")
