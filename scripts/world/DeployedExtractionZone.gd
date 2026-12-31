class_name DeployedExtractionZone
extends Area3D

@export var extract_seconds: float = 12.0
@export var reward_cash: int = 850

signal extraction_progress(ratio: float)
signal player_extracted(peer_id: int, reward: int)

var _timer: float = 0.0
var _active_body: Node = null

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _process(delta: float) -> void:
	if _active_body == null:
		return
	_timer += delta
	var ratio := clampf(_timer / extract_seconds, 0.0, 1.0)
	emit_signal("extraction_progress", ratio)
	if _timer >= extract_seconds:
		var body := _active_body
		_active_body = null
		_timer = 0.0
		emit_signal("player_extracted", 1, reward_cash)
		if body.has_method("on_extracted"):
			body.on_extracted(reward_cash)

func _on_body_entered(body: Node) -> void:
	if body is DeployedPlayer:
		_active_body = body
		_timer = 0.0

func _on_body_exited(body: Node) -> void:
	if body == _active_body:
		_active_body = null
		_timer = 0.0
