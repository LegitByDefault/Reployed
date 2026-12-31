class_name DeployedFrontendShell
extends Control

enum AccessRole { DEV_INFINITE, PLAYER, HOST_LAN, CLIENT_LAN }

signal role_selected(role: AccessRole)
signal match_launch_requested(role: AccessRole, seed_value: int, max_players: int, map_id: String)
signal encryption_purchase_requested(channel_index: int, rotate_key: bool)
signal cache_waypoint_selected(cache_id: String, coords_xz: Vector2)
signal offer_claim_requested(offer_id: String)

@export var match_scene_path: String = "res://scenes/BattlefieldMain.tscn"
@export var default_map_id: String = "ridge_creek_01"
@export var max_lan_players: int = 10

var current_role: AccessRole = AccessRole.PLAYER
var is_dev_unlocked: bool = false
var cash_display: int = 500
var selected_weapon: String = "M416 / 5.56"
var selected_radio_tier: String = "HT_GMRS (Enc)"
var active_channel: int = 1
var match_seed: int = 20270101

var _branding := DeployedBrandingBridge.new()
var _status_label: Label
var _cash_label: Label
var _tabs: TabContainer
var _cache_list: ItemList
var _offers_list: ItemList

func _ready() -> void:
	add_child(_branding)
	_build_ui()
	_apply_role(AccessRole.PLAYER)
	_refresh_branding_status()

func _build_ui() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0

	var bg := ColorRect.new()
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.color = Color(0.05, 0.07, 0.08, 0.96)
	add_child(bg)

	var root := VBoxContainer.new()
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.offset_left = 24
	root.offset_top = 20
	root.offset_right = -24
	root.offset_bottom = -20
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	# Top bar: Brand icon + title + cash/role readout
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)

	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(64, 64)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture = _branding.load_brand_texture()
	header.add_child(icon_rect)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var title := Label.new()
	title.text = "DEPLOYED // TACTICAL LAN SIM"
	title.add_theme_font_size_override("font_size", 28)
	title_box.add_child(title)

	_status_label = Label.new()
	_status_label.text = "Role: PLAYER | LAN Cap: 10 | Checking icon wiring..."
	title_box.add_child(_status_label)

	_cash_label = Label.new()
	_cash_label.text = "$500"
	_cash_label.add_theme_font_size_override("font_size", 24)
	header.add_child(_cash_label)

	# Role & Launch strip
	var role_bar := HBoxContainer.new()
	role_bar.add_theme_constant_override("separation", 10)
	root.add_child(role_bar)

	role_bar.add_child(_make_btn("DEV (∞ CASH)", func(): _apply_role(AccessRole.DEV_INFINITE)))
	role_bar.add_child(_make_btn("PLAYER", func(): _apply_role(AccessRole.PLAYER)))
	role_bar.add_child(_make_btn("HOST LAN", func(): _apply_role(AccessRole.HOST_LAN)))
	role_bar.add_child(_make_btn("JOIN LAN", func(): _apply_role(AccessRole.CLIENT_LAN)))

	var launch_btn := _make_btn("LAUNCH MATCH", _on_launch_pressed)
	launch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	launch_btn.custom_minimum_size = Vector2(0, 52)
	role_bar.add_child(launch_btn)

	# Tabs: Loadout, Caches, Offers Store, Comms/Encryption, Help
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)

	_tabs.add_child(_build_loadout_tab())
	_tabs.add_child(_build_caches_tab())
	_tabs.add_child(_build_offers_tab())
	_tabs.add_child(_build_comms_tab())
	_tabs.add_child(_build_help_tab())

func _build_loadout_tab() -> Control:
	var panel := VBoxContainer.new()
	panel.name = "Loadout"
	panel.add_theme_constant_override("separation", 10)

	var weapons := HBoxContainer.new()
	weapons.add_theme_constant_override("separation", 8)
	panel.add_child(weapons)
	for w in ["M416 / 5.56", "AKM / 7.62", "MK14 EBR", "RPG-7", "Flintlock Musket"]:
		weapons.add_child(_make_btn(w, func():
			selected_weapon = w
			_update_status_line()
		))

	var radios := HBoxContainer.new()
	radios.add_theme_constant_override("separation", 8)
	panel.add_child(radios)
	for r in ["BASIC_FRS", "HT_GMRS (Enc)", "MANPACK", "BASE_MOBILE"]:
		radios.add_child(_make_btn(r, func():
			selected_radio_tier = r
			_update_status_line()
		))

	return panel

func _build_caches_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Caches"
	_cache_list = ItemList.new()
	_cache_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cache_list.add_item("Creek Clamshell — IR Scope + Battery (Rare)")
	_cache_list.add_item("Hillside Sniper Hide — Rifle, Scope, Tripod, Ghillie (Epic)")
	_cache_list.add_item("Hut Desk Drawer — 9mm Pistol + Mags (Common)")
	_cache_list.add_item("Bunker Locker — Frag Pack + Radio Jammer (Rare)")
	_cache_list.add_item("Disturbed Soil Crate — AK47 + Landmine + Camo Blanket")
	_cache_list.item_selected.connect(func(idx: int):
		cache_waypoint_selected.emit("cache_%d" % idx, Vector2(idx * 35.0 - 70.0, idx * 22.0 - 40.0))
	)
	box.add_child(_cache_list)
	return box

func _build_offers_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Offers Store"
	_offers_list = ItemList.new()
	_offers_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_offers_list.add_item("[SELL] Thermal Clip — $650 (Offline Sync Ready)")
	_offers_list.add_item("[BUY] 7.62x39 AP x120 — $220 (Host Broadcast)")
	_offers_list.add_item("[TRADE] Manpack Radio <-> 4x Smoke + Jammer")
	_offers_list.item_activated.connect(func(idx: int):
		offer_claim_requested.emit("offer_%d" % idx)
	)
	box.add_child(_offers_list)
	return box

func _build_comms_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Radio & Keys"
	box.add_theme_constant_override("separation", 10)
	box.add_child(_make_btn("Pay Per-Match Encryption ($150)", func():
		encryption_purchase_requested.emit(active_channel, false)
	))
	box.add_child(_make_btn("Rotate Team Encryption Key via Keypad ($400)", func():
		encryption_purchase_requested.emit(active_channel, true)
	))
	return box

func _build_help_tab() -> Control:
	var txt := RichTextLabel.new()
	txt.name = "Help"
	txt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	txt.text = (
		"[b]Roles:[/b] DEV gives infinite cash; HOST LAN runs authoritative Wi-Fi lobby (up to 10 players); solo hosts parachute in.\n"
		"[b]Radios:[/b] 8 channels. Basic FRS has no encryption (~1/3 range). HT/Manpack/Base encrypt when paid per match.\n"
		"[b]Key Stealing & Pairing:[/b] Loot an enemy encrypted radio, stand within 3 ft facing a teammate for 3s to pair.\n"
		"[b]Stealth & Mines:[/b] Foxholes, trenches, and landmines show disturbed soil; yell in mic to boost proximity radius."
	)
	return txt

func _apply_role(role: AccessRole) -> void:
	current_role = role
	is_dev_unlocked = (role == AccessRole.DEV_INFINITE)
	_cash_label.text = "∞" if is_dev_unlocked else "$%d" % cash_display
	_update_status_line()
	role_selected.emit(role)

func _update_status_line() -> void:
	var role_name := AccessRole.keys()[current_role]
	_status_label.text = "Role: %s | Weapon: %s | Radio: %s | CH %d" % [
		role_name, selected_weapon, selected_radio_tier, active_channel
	]

func _refresh_branding_status() -> void:
	var report := _branding.audit_icon_wiring()
	if not bool(report.get("svg_exists", false)):
		_status_label.text += " | WARNING: deployed_icon.svg missing"
	elif not bool(report.get("project_has_icon_key", false)):
		_status_label.text += " | Add config/icon to project.godot"

func _on_launch_pressed() -> void:
	match_launch_requested.emit(current_role, match_seed, max_lan_players, default_map_id)
	if ResourceLoader.exists(match_scene_path):
		get_tree().change_scene_to_file(match_scene_path)

func _make_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 42)
	b.pressed.connect(cb)
	return b
