class_name DeployedOffersBoard
extends Node

const OFFERS_PATH := "user://deployed_offers.json"

signal offers_updated(all_offers: Array)
signal offer_claimed(offer_id: String, buyer_id: int)
signal balance_changed(new_balance: int, is_infinite: bool)

@export var is_dev_profile: bool = false
@export var player_cash: int = 500
@export var encryption_match_fee: int = 150
@export var team_key_rotation_fee: int = 400

# Each offer: { id, owner_id, owner_name, type: "buy"|"sell"|"trade", item_id, qty, price, note, active }
var local_offers: Array = []
var synced_offers: Array = []

func _ready() -> void:
	load_local_offers()
	if is_dev_profile:
		balance_changed.emit(999999999, true)

func get_effective_balance() -> int:
	return 999999999 if is_dev_profile else player_cash

func try_spend(amount: int) -> bool:
	if is_dev_profile:
		balance_changed.emit(999999999, true)
		return true
	if player_cash < amount:
		return false
	player_cash -= amount
	balance_changed.emit(player_cash, false)
	return true

func add_cash(amount: int) -> void:
	if is_dev_profile:
		balance_changed.emit(999999999, true)
		return
	player_cash += max(0, amount)
	balance_changed.emit(player_cash, false)

func post_local_offer(owner_id: int, owner_name: String, offer_type: String, item_id: String, qty: int, price: int, note: String = "") -> Dictionary:
	var offer := {
		"id": "%d_%d" % [owner_id, Time.get_unix_time_from_system()],
		"owner_id": owner_id,
		"owner_name": owner_name,
		"type": offer_type,
		"item_id": item_id,
		"qty": maxi(1, qty),
		"price": maxi(0, price),
		"note": note,
		"active": true,
	}
	local_offers.append(offer)
	save_local_offers()
	return offer

func host_merge_player_offers(incoming_offers: Array) -> void:
	var by_id := {}
	for existing in synced_offers:
		by_id[existing["id"]] = existing
	for inc in incoming_offers:
		if not by_id.has(inc["id"]):
			by_id[inc["id"]] = inc
	synced_offers = by_id.values()
	offers_updated.emit(synced_offers)

func host_try_claim_offer(offer_id: String, buyer_id: int) -> bool:
	for i in range(synced_offers.size()):
		var o: Dictionary = synced_offers[i]
		if o["id"] == offer_id and o.get("active", false):
			o["active"] = false
			o["claimed_by"] = buyer_id
			synced_offers[i] = o
			offer_claimed.emit(offer_id, buyer_id)
			offers_updated.emit(synced_offers)
			return true
	return false

func save_local_offers() -> void:
	var f := FileAccess.open(OFFERS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(local_offers, "\t"))
	f.close()

func load_local_offers() -> void:
	if not FileAccess.file_exists(OFFERS_PATH):
		local_offers = []
		return
	var f := FileAccess.open(OFFERS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Array:
		local_offers = parsed
