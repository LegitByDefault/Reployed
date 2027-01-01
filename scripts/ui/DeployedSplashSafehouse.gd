extends "res://scripts/ui/DeployedSplash.gd"

func _show_menu() -> void:
	super()
	_button("SAFEHOUSE / STORE", func() -> void:
		add_child(load("res://scripts/economy/SafehouseScreen.gd").new()))
	var net_status := Label.new()
	net_status.text = "TWO PLAYERS (same Wi-Fi)"
	_menu.add_child(net_status)
	LanSession.status.connect(func(text: String) -> void:
		if is_instance_valid(net_status):
			net_status.text = text)
	_button("HOST: ENTER TOGETHER", func() -> void: LanSession.host(true))
	_button("HOST: I GO FIRST", func() -> void: LanSession.host(false))
	var ip := LineEdit.new()
	ip.placeholder_text = "Host's IP address"
	_add("Or join a host", ip)
	_button("JOIN", func() -> void: LanSession.join(ip.text.strip_edges()))
	var code := LineEdit.new()
	code.secret = true
	code.placeholder_text = "Developer code"
	_add("Developer", code)
	code.text_submitted.connect(func(text: String) -> void:
		code.clear()
		code.placeholder_text = "Dev menu unlocked" if GameConfig.unlock_dev_mode(text) else "Wrong code")
