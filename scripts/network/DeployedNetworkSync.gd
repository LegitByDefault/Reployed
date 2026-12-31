class_name DeployedNetworkSync
extends Node

signal remote_crate_dropped(pos: Vector3, wind: Vector3)
signal remote_trade_posted(listing: Dictionary)
signal remote_trade_claimed(index: int, buyer_id: int)

@rpc("authority", "reliable")
func rpc_sync_zone(center: Vector3, radius: float) -> void:
	var world := get_tree().current_scene
	if world and world.has_node("DropAndZone"):
		var dz = world.get_node("DropAndZone")
		dz.zone_center = center
		dz.zone_radius = radius
		dz.emit_signal("zone_updated", center, radius)

@rpc("authority", "reliable")
func rpc_spawn_crate(pos: Vector3, wind: Vector3) -> void:
	emit_signal("remote_crate_dropped", pos, wind)

@rpc("any_peer", "call_local", "reliable")
func rpc_post_trade(listing: Dictionary) -> void:
	emit_signal("remote_trade_posted", listing)

@rpc("any_peer", "call_local", "reliable")
func rpc_claim_trade(index: int, buyer_id: int) -> void:
	emit_signal("remote_trade_claimed", index, buyer_id)

func broadcast_zone(center: Vector3, radius: float) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("rpc_sync_zone", center, radius)

func broadcast_crate(pos: Vector3, wind: Vector3) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("rpc_spawn_crate", pos, wind)
