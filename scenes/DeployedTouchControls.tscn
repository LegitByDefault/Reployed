class_name DeployedTouchControls
extends CanvasLayer

signal move_vector_changed(vec: Vector2)
signal look_delta(delta_vec: Vector2)
signal interact_pressed
signal toggle_camera_pressed
signal fire_pressed
signal reload_pressed
signal jump_pressed
signal drop_duffle_pressed

@export var stick_radius: float = 80.0

@onready var stick_base: Panel = $MoveStickBase
@onready var stick_knob: Panel = $MoveStickBase/Knob

var _move_touch_index: int = -1
var _look_touch_index: int = -1
var _last_look_pos: Vector2 = Vector2.ZERO

func _unhandled_input(event: InputEvent) -> void:
	var half_w := get_viewport().get_visible_rect().size.x * 0.5
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x <= half_w and _move_touch_index == -1:
				_move_touch_index = event.index
				_update_stick(event.position)
			elif event.position.x > half_w and _look_touch_index == -1:
				_look_touch_index = event.index
				_last_look_pos = event.position
		else:
			if event.index == _move_touch_index:
				_move_touch_index = -1
				stick_knob.position = stick_base.size * 0.5 - stick_knob.size * 0.5
				emit_signal("move_vector_changed", Vector2.ZERO)
			elif event.index == _look_touch_index:
				_look_touch_index = -1
	elif event is InputEventScreenDrag:
		if event.index == _move_touch_index:
			_update_stick(event.position)
		elif event.index == _look_touch_index:
			var delta := event.position - _last_look_pos
			_last_look_pos = event.position
			emit_signal("look_delta", delta)

func _update_stick(touch_pos: Vector2) -> void:
	var center := stick_base.global_position + stick_base.size * 0.5
	var offset := touch_pos - center
	if offset.length() > stick_radius:
		offset = offset.normalized() * stick_radius
	stick_knob.position = stick_base.size * 0.5 - stick_knob.size * 0.5 + offset
	emit_signal("move_vector_changed", offset / stick_radius)

func _on_fire_button_pressed() -> void: emit_signal("fire_pressed")
func _on_interact_button_pressed() -> void: emit_signal("interact_pressed")
func _on_cam_button_pressed() -> void: emit_signal("toggle_camera_pressed")
func _on_reload_button_pressed() -> void: emit_signal("reload_pressed")
func _on_jump_button_pressed() -> void: emit_signal("jump_pressed")
func _on_drop_duffle_button_pressed() -> void: emit_signal("drop_duffle_pressed")
