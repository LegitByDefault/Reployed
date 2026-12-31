class_name DeployedMatchDebriefHook
extends Node

signal debrief_ready(summary: Dictionary)

func bind_flow(flow: DeployedMatchFlow) -> void:
	if flow == null:
		return
	if not flow.match_extracted.is_connected(_on_extracted):
		flow.match_extracted.connect(_on_extracted)
	if not flow.match_kia.is_connected(_on_kia):
		flow.match_kia.connect(_on_kia)

func _on_extracted(cash_gained: int, item_count: int) -> void:
	emit_signal("debrief_ready", {
		"outcome": "EXTRACTED",
		"cash_gained": cash_gained,
		"item_count": item_count
	})

func _on_kia() -> void:
	emit_signal("debrief_ready", {
		"outcome": "KIA",
		"cash_gained": 0,
		"item_count": 0
	})
