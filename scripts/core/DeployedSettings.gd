extends "res://scripts/core/DeployedDevAccess.gd"

## View and button-layout options.

const LAYOUT_PATH := "user://layout.json"

var note: Label

func _build() -> void:
	super()
	_toggle("First-person view", "first_person", false, func(_on: bool) -> void: pass)
	_button(rows, "Move / resize buttons", func() -> void:
		var controls := _controls()
		if controls:
			settings.visible = false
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
	note = Label.new()
	rows.add_child(note)

func _controls() -> Node:
	var world := _world()
	return world.get_node_or_null("TouchControls") if world else null
