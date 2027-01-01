extends "res://scripts/ui/DeployedTouchControls.gd"

## PUBG behaviour: floating move stick, look on the right, sprint lock, tap or hold buttons.

var floating := false
var anchor := Vector2.ZERO
var sprint_locked := false
var last_drag := Vector2.ZERO
var aim_started := 0
var aim_before := false

func _process(delta: float) -> void:
	super(delta)
	# The player script treats a screen touch as a mouse click and fires. Only FIRE should.
	if DisplayServer.is_touchscreen_available():
		var player: Node = get_parent().get("player")
		if player:
			player.set_process_unhandled_input(false)

func _center(id: String) -> Vector2:
	if id == "stick" and floating and not editing:
		return anchor
	return super(id)

func _press(index: int, at: Vector2) -> void:
	if not editing and at.x < pad.size.x * 0.45 and at.y > 90.0 and not _on_button(at) and not "stick" in touches.values():
		sprint_locked = false
		floating = true
		anchor = at
		last_drag = at
		touches[index] = "stick"
		_update_stick(at)
		return
	super(index, at)

func _on_button(at: Vector2) -> bool:
	for id in layout:
		if id != "stick" and _shown(id) and at.distance_to(super._center(id)) <= _radius(id):
			return true
	return false

func _update_stick(at: Vector2) -> void:
	last_drag = at
	super(at)

func _release(index: int) -> void:
	var was_stick: bool = touches.get(index, "") == "stick"
	# Flick the stick well past the top and let go to keep sprinting.
	if was_stick and not editing and last_drag.y < _center("stick").y - _radius("stick") * 1.8:
		touches.erase(index)
		floating = false
		sprint_locked = true
		knob = Vector2.ZERO
		move_vector_changed.emit(Vector2(0, -1))
		_sprint(true)
		return
	super(index)
	if was_stick:
		floating = false

func _action(id: String, down: bool) -> void:
	var view := _sibling("SoldierView")
	# AIM: tap to toggle, or hold to aim only while held.
	if id == "aim" and view and not view.limp:
		if down:
			aim_started = Time.get_ticks_msec()
			aim_before = view.scoped
			view.scoped = not aim_before
			var feel := _sibling("WeaponFeel")
			if feel:
				feel._emit("click")
		elif Time.get_ticks_msec() - aim_started > 300:
			view.scoped = aim_before
		return
	# JUMP stands you up first if you are crouched or prone.
	if id == "jump" and down and view and view.stance != 0 and not view.limp:
		view.set_stance(0)
		return
	if down and id in ["fire", "fire2", "crouch", "limp"]:
		sprint_locked = false
		move_vector_changed.emit(Vector2.ZERO)
	super(id, down)
