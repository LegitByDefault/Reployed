extends Node

## Sell to the store, and post buy / sell / trade offers that friends see when connected.

const PATH := "user://offers.json"
const ITEMS := {
	"mag_556": ["5.56 magazine", 250], "frag": ["Frag grenade", 1200], "claymore": ["Claymore", 2500],
	"pistol": ["1911 pistol", 3500], "helmet": ["Helmet", 4500], "vest_lv1": ["Ballistic vest Lv1", 6000],
	"radio_ht": ["HT Radio", 2000], "radio_manpack": ["Manpack radio", 9000], "rifle_m4": ["M4A1", 14000],
	"nvg": ["Night vision", 22000], "sniper": ["Sniper rifle", 30000], "ak47": ["AK-47", 12000],
	"smg": ["Thompson .45", 11000], "pack_medium": ["Medium backpack", 6000], "pack_large": ["Large backpack", 14000],
}
const SELL_RATE := 0.4

var mine: Array = []
var theirs := {}
var panel: PanelContainer
var rows: VBoxContainer
var note: Label
var give: OptionButton
var want: OptionButton
var price: SpinBox
var in_match := false
var timer := 0.0
var ready_to_run := false

func _ready() -> void:
	var data: Variant = null
	if FileAccess.file_exists(PATH):
		data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Array:
		mine = data
	in_match = get_parent() is DeployedWorldController
	_build()
	ready_to_run = true
	if in_match:
		_fit_backpack.call_deferred()
	else:
		panel.visible = true
		_refresh()

func _fit_backpack() -> void:
	var carry: CarrySystem = get_parent().player.carry_system
	if _find("pack_large") >= 0:
		carry.backpack_size = CarrySystem.BackpackSize.LARGE
	elif _find("pack_medium") >= 0:
		carry.backpack_size = CarrySystem.BackpackSize.MEDIUM

func _build() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	if in_match:
		var open := Button.new()
		open.text = "OFFERS"
		open.anchor_left = 0.5
		open.anchor_right = 0.5
		open.anchor_top = 1.0
		open.anchor_bottom = 1.0
		open.offset_left = -180.0
		open.offset_top = -150.0
		open.custom_minimum_size = Vector2(110, 52)
		open.pressed.connect(func() -> void:
			panel.visible = not panel.visible
			_refresh())
		layer.add_child(open)
	panel = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -360.0
	panel.offset_top = 60.0
	panel.visible = false
	layer.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var close := Button.new()
	close.text = "CLOSE"
	close.pressed.connect(func() -> void:
		if in_match:
			panel.visible = false
		else:
			queue_free())
	column.add_child(close)
	note = Label.new()
	column.add_child(note)
	var form := HBoxContainer.new()
	column.add_child(form)
	give = OptionButton.new()
	want = OptionButton.new()
	want.add_item("cash")
	for id in ITEMS:
		give.add_item(ITEMS[id][0])
		want.add_item(ITEMS[id][0])
	price = SpinBox.new()
	price.min_value = 100
	price.max_value = 100000
	price.step = 100
	price.value = 1000
	form.add_child(give)
	form.add_child(want)
	form.add_child(price)
	for entry in [["OFFER TO SELL", "sell"], ["ASK TO BUY", "buy"], ["OFFER TRADE", "trade"]]:
		var b := Button.new()
		b.text = entry[0]
		b.pressed.connect(_post.bind(entry[1]))
		form.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 420)
	column.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)

func _find(id: String) -> int:
	for i in StashManager.stash_items.size():
		if StashManager.stash_items[i].get("id", "") == id:
			return i
	return -1

func _add(id: String) -> void:
	StashManager.stash_items.append({"id": id, "name": ITEMS[id][0]})

func _save() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(mine))
	StashManager.save_stash()

## "give" is the item on sale, wanted, or offered in trade. "want" is what a trade asks for.
func _post(kind: String) -> void:
	var id: String = ITEMS.keys()[give.selected]
	var wanted := ""
	if kind == "trade":
		if want.selected == 0:
			note.text = "Pick an item to get in return."
			return
		wanted = ITEMS.keys()[want.selected - 1]
	if kind != "buy" and _find(id) < 0:
		note.text = "You don't own that."
		return
	mine.append({"key": "%d-%d" % [Time.get_ticks_usec(), randi() % 1000], "kind": kind, "item": id, "want": wanted, "price": int(price.value)})
	_save()
	_refresh()

func _describe(offer: Dictionary) -> String:
	var name: String = ITEMS[offer["item"]][0]
	if offer["kind"] == "trade":
		return "Trading %s for %s" % [name, ITEMS[offer["want"]][0]]
	return "%s %s for $%d" % ["Selling" if offer["kind"] == "sell" else "Buying", name, int(offer["price"])]

func _row(text: String, button: String, action: Callable) -> void:
	var line := HBoxContainer.new()
	rows.add_child(line)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	var b := Button.new()
	b.text = button
	b.custom_minimum_size = Vector2(130, 44)
	b.pressed.connect(action)
	line.add_child(b)

func _refresh() -> void:
	for child in rows.get_children():
		child.queue_free()
	for peer in theirs:
		for offer in theirs[peer]:
			_row("Friend: " + _describe(offer), "ACCEPT", _accept.bind(peer, offer))
	for offer in mine:
		_row("You: " + _describe(offer), "REMOVE", func() -> void:
			mine.erase(offer)
			_save()
			_refresh())
	for i in StashManager.stash_items.size():
		var id: String = StashManager.stash_items[i].get("id", "")
		if ITEMS.has(id):
			var value := int(ITEMS[id][1] * SELL_RATE)
			_row("In stash: %s" % ITEMS[id][0], "SELL $%d" % value, func() -> void:
				var at := _find(id)
				if at >= 0:
					StashManager.stash_items.remove_at(at)
					StashManager.cash += value
					_save()
					_refresh())

func _accept(peer: int, offer: Dictionary) -> void:
	if offer["kind"] == "sell" and StashManager.cash < int(offer["price"]):
		note.text = "Not enough cash."
		return
	var needed: String = offer["item"] if offer["kind"] == "buy" else offer["want"]
	if offer["kind"] != "sell" and _find(needed) < 0:
		note.text = "You don't have what they want."
		return
	take.rpc_id(peer, offer["key"])

## Runs on the phone that posted the offer, which checks it can still honour it.
@rpc("any_peer", "call_remote", "reliable")
func take(key: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	for offer in mine:
		if offer["key"] != key:
			continue
		if offer["kind"] == "buy":
			if StashManager.cash < int(offer["price"]):
				return
			StashManager.cash -= int(offer["price"])
			_add(offer["item"])
		else:
			var at := _find(offer["item"])
			if at < 0:
				return
			StashManager.stash_items.remove_at(at)
			if offer["kind"] == "sell":
				StashManager.cash += int(offer["price"])
			else:
				_add(offer["want"])
		mine.erase(offer)
		_save()
		note.text = "A friend accepted your offer."
		settle.rpc_id(sender, offer)
		_refresh()
		return

## The other half of the deal, on the phone that accepted.
@rpc("any_peer", "call_remote", "reliable")
func settle(offer: Dictionary) -> void:
	if offer["kind"] == "sell":
		StashManager.cash -= int(offer["price"])
		_add(offer["item"])
	else:
		var at := _find(offer["item"] if offer["kind"] == "buy" else offer["want"])
		if at >= 0:
			StashManager.stash_items.remove_at(at)
		if offer["kind"] == "buy":
			StashManager.cash += int(offer["price"])
		else:
			_add(offer["item"])
	_save()
	note.text = "Deal done."
	_refresh()

@rpc("any_peer", "call_remote", "reliable")
func listing(offers: Array) -> void:
	if not ready_to_run:
		return
	var sender := multiplayer.get_remote_sender_id()
	if theirs.get(sender, []) != offers:
		theirs[sender] = offers
		if panel.visible:
			_refresh()

func _process(delta: float) -> void:
	if not in_match:
		return
	timer -= delta
	var net := get_parent().get_node_or_null("Net")
	if timer <= 0.0 and net and net.get("other_in") == true:
		timer = 2.0
		listing.rpc(mine)
