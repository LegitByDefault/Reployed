class_name DeployedTradeMarket
extends Node

signal listings_updated()

var listings: Array[Dictionary] = []

func post_listing(seller_peer_id: int, seller_name: String, item: Dictionary, asking_price: int) -> void:
	listings.append({
		"seller_id": seller_peer_id,
		"seller_name": seller_name,
		"item": item.duplicate(true),
		"price": maxi(asking_price, 0)
	})
	emit_signal("listings_updated")

func buy_listing(index: int, buyer_cash: int) -> Dictionary:
	if index < 0 or index >= listings.size():
		return {"ok": false, "reason": "invalid_index"}
	var entry: Dictionary = listings[index]
	var price: int = int(entry.get("price", 0))
	if buyer_cash < price:
		return {"ok": false, "reason": "insufficient_cash"}
	listings.remove_at(index)
	emit_signal("listings_updated")
	return {
		"ok": true,
		"item": entry.get("item", {}),
		"cost": price,
		"seller_id": int(entry.get("seller_id", 0))
	}
