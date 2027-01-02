extends "res://scripts/core/DeployedDevAccess.gd"

## View, button-layout, trading identity and help options.

const LAYOUT_PATH := "user://layout.json"
const HELP := "MOVE: left stick, push fully up to sprint.\nCROUCH button: tap to crouch or stand, hold to lie prone.\nFIRE works while moving. AIM scopes. | changes fire mode. SWAP changes weapon.\nNADE: hold to see the arc, release to throw.\nMINE: plants at your feet, arms in 3 s.\nDIG: stand still 4 s to raise dirt cover.\nLIMP: play dead while running, crouch-moving or prone.\nDRIVE appears beside a jeep or bicycle.\nBAG: use, drop and pick up items. OFFERS: trade with friends.\nDual-player: same Wi-Fi; one hosts, others join with the IP shown."

var note: Label

func _build() -> void:
	super()
	_toggle("First-person view", "first_person", false, func(_on: bool) -> void: pass)
	_toggle("Reveal my name after a trade", "reveal", false, func(_on: bool) -> void: pass)
	var trader := LineEdit.new()
	trader.placeholder_text = "Trader name"
	trader.max_length = 24
	trader.text = str(config.get_value("user", "trader_name", ""))
	trader.text_changed.connect(func(text: String) -> void: _store("user", "trader_name", text))
	rows.add_child(trader)
	_button(rows, "Move / resize buttons", func() -> void:
		var controls := _controls()
		if controls:
			settings.visible = false
			note.text = ""
			controls.start_edit()
		else:
			note.text = "Open this during a match.")
	# A layout code kept in your notes or messages survives reinstalling the game.
	_button(rows, "Copy layout code", func() -> void:
		if FileAccess.file_exists(LAYOUT_PATH):
			DisplayServer.clipboard_set(FileAccess.get_file_as_string(LAYOUT_PATH))
			note.text = "Copied. Paste it somewhere safe."
		else:
			note.text = "Move a button first.")
	_button(rows, "Paste layout code", func() -> void:
		var text := DisplayServer.clipboard_get()
		if not JSON.parse_string(text) is Dictionary:
			note.text = "That is not a layout code."
			return
		var file := FileAccess.open(LAYOUT_PATH, FileAccess.WRITE)
		if file:
			file.store_string(text)
			file.close()
		var controls := _controls()
		if controls:
			controls.load_layout()
		note.text = "Layout loaded.")
	_button(rows, "Help", func() -> void:
		note.text = "" if note.text == HELP else HELP)
	# Beside the panel, so long text is not pushed off the screen.
	note = Label.new()
	note.position = Vector2(660, 300)
	note.size = Vector2(440, 360)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
	settings.visibility_changed.connect(func() -> void:
		note.visible = settings.visible)
	note.visible = false

func _controls() -> Node:
	var world := _world()
	return world.get_node_or_null("TouchControls") if world else null
