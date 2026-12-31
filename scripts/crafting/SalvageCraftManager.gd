class_name SalvageCraftManager
extends Node

const RECIPES := {
    "molotov": {
        "name": "Molotov Cocktail",
        "ingredients": {"glass_bottle": 1, "fuel_can": 1, "cloth_rag": 1},
        "stash_only": false
    },
    "wired_charge": {
        "name": "Wired Explosive",
        "ingredients": {"copper_wire": 2, "car_battery": 1, "explosive_pack": 1},
        "stash_only": false
    },
    "radio_boost_kit": {
        "name": "Antenna Feedline Kit",
        "ingredients": {"copper_wire": 4},
        "stash_only": true
    }
}

# Active player-to-player trade listings: { seller_peer_id, item_dict, asking_price }
var active_trade_listings: Array[Dictionary] = []

func can_craft(recipe_id: String, inventory: Dictionary, in_stash: bool) -> bool:
    if not RECIPES.has(recipe_id):
        return false
    var recipe: Dictionary = RECIPES[recipe_id]
    if recipe["stash_only"] and not in_stash:
        return false
    for req_id in recipe["ingredients"].keys():
        if inventory.get(req_id, 0) < recipe["ingredients"][req_id]:
            return false
    return true

func post_trade_listing(seller_peer_id: int, item: Dictionary, asking_price: int) -> void:
    active_trade_listings.append({
        "seller_id": seller_peer_id,
        "item": item,
        "price": maxi(asking_price, 0)
    })

func buy_trade_listing(index: int, buyer_cash: int) -> Dictionary:
    if index < 0 or index >= active_trade_listings.size():
        return {"ok": false}
    var listing: Dictionary = active_trade_listings[index]
    if buyer_cash < listing["price"]:
        return {"ok": false}
    active_trade_listings.remove_at(index)
    return {"ok": true, "item": listing["item"], "cost": listing["price"], "seller_id": listing["seller_id"]}
