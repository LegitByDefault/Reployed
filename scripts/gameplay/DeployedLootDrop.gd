class_name DeployedLootDrop
extends Area3D

signal loot_collected(collector_peer_id: int, payload: Dictionary)

var payload: Dictionary = {}
var _claimed: bool = false

func setup(snapshot: Dictionary) -> void:
	payload = snapshot.duplicate(true)
	_claimed = false

func try_collect(peer_id: int) -> Dictionary:
	if _claimed:
		return {}
	_claimed = true
	emit_signal("loot_collected", peer_id, payload)
	queue_free()
	return payload
