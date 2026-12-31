class_name DeployedBotBrain
extends Node

enum State { PATROL, ALERT, ENGAGE, TAKE_COVER, DEAD }

signal state_changed(new_state: State)
signal bot_fired(target_pos: Vector3, weapon_id: String)
signal bot_dropped_loot(pos: Vector3, loot: Array)

@export var sight_range: float = 85.0
@export var hearing_range: float = 120.0
@export var weapon_id: String = "carbine_556"

var state: State = State.PATROL
var last_known_pos: Vector3 = Vector3.ZERO
var _alert_timer: float = 0.0
var _loot_table: Array = []

func set_loot_table(items: Array) -> void:
	_loot_table = items.duplicate(true)

func hear_gunshot(source_pos: Vector3, distance: float) -> void:
	if state == State.DEAD or distance > hearing_range:
		return
	last_known_pos = source_pos
	_alert_timer = 8.0
	_transition(State.ALERT)

func tick(delta: float, self_pos: Vector3, target_pos: Vector3, has_los: bool, hp_ratio: float) -> void:
	if state == State.DEAD:
		return
	if hp_ratio <= 0.0:
		_transition(State.DEAD)
		emit_signal("bot_dropped_loot", self_pos, _loot_table)
		return
	if hp_ratio < 0.35 and has_los:
		_transition(State.TAKE_COVER)
		return
	var dist := self_pos.distance_to(target_pos)
	if has_los and dist <= sight_range:
		last_known_pos = target_pos
		_alert_timer = 6.0
		_transition(State.ENGAGE)
		emit_signal("bot_fired", target_pos, weapon_id)
		return
	if _alert_timer > 0.0:
		_alert_timer = maxf(0.0, _alert_timer - delta)
		_transition(State.ALERT)
	else:
		_transition(State.PATROL)

func _transition(next_state: State) -> void:
	if state == next_state:
		return
	state = next_state
	emit_signal("state_changed", state)
