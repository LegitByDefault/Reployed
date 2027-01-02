extends "res://scripts/economy/Market.gd"

## Deals are anonymous. Names are shown after a deal only if BOTH players chose Reveal.

func _my_name() -> String:
	if not bool(DevAccess.config.get_value("user", "reveal", false)):
		return ""
	var chosen := str(DevAccess.config.get_value("user", "trader_name", "")).strip_edges()
	return chosen if chosen != "" else "Unnamed trader"

func _refresh() -> void:
	super()
	for line in rows.get_children():
		if line.is_queued_for_deletion():
			continue
		var label: Label = line.get_child(0)
		label.text = label.text.replace("Friend: ", "Anonymous: ")

func _accept(peer: int, offer: Dictionary) -> void:
	if offer["kind"] == "sell" and StashManager.cash < int(offer["price"]):
		note.text = "Not enough cash."
		return
	var needed: String = offer["item"] if offer["kind"] == "buy" else offer["want"]
	if offer["kind"] != "sell" and _find(needed) < 0:
		note.text = "You don't have what they want."
		return
	take_named.rpc_id(peer, offer["key"], _my_name())

@rpc("any_peer", "call_remote", "reliable")
func take_named(key: String, their_name: String) -> void:
	var before := mine.size()
	take(key)
	if mine.size() == before:
		return
	var my_name := _my_name()
	var both := my_name != "" and their_name != ""
	note.text = "Deal done with %s." % (their_name.left(24) if both else "an anonymous trader")
	reveal.rpc_id(multiplayer.get_remote_sender_id(), my_name if both else "")

@rpc("any_peer", "call_remote", "reliable")
func reveal(their_name: String) -> void:
	note.text = "Deal done with %s." % (their_name.left(24) if their_name != "" else "an anonymous trader")
