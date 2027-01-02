extends Node3D

## Weapons, two slots, the in-match armory and supply crates.

const GUNS := {
	"carbine": {"name": "M4 Carbine", "price": 0, "damage": 28.0, "cooldown": 0.09, "mag": 30, "reload": 2.2, "spread": 0.012, "range": 250.0, "modes": ["SINGLE", "BURST", "FA"]},
	"pistol": {"name": "1911 pistol", "price": 3500, "damage": 30.0, "cooldown": 0.18, "mag": 7, "reload": 1.6, "spread": 0.018, "range": 70.0, "modes": ["SINGLE"]},
	"crossbow": {"name": "Crossbow", "price": 5000, "damage": 80.0, "cooldown": 0.5, "mag": 1, "reload": 3.0, "spread": 0.004, "range": 90.0, "modes": ["SINGLE"]},
	"bow": {"name": "Bow", "price": 3000, "damage": 55.0, "cooldown": 0.5, "mag": 1, "reload": 1.1, "spread": 0.015, "range": 70.0, "modes": ["SINGLE"]},
	"musket": {"name": "Musket", "price": 2500, "damage": 90.0, "cooldown": 1.0, "mag": 1, "reload": 8.0, "spread": 0.04, "range": 90.0, "modes": ["SINGLE"]},
	"shotgun": {"name": "12 gauge shotgun", "price": 7000, "damage": 16.0, "cooldown": 0.8, "mag": 6, "reload": 3.2, "spread": 0.05, "range": 45.0, "modes": ["SINGLE"]},
	"hunting": {"name": "Hunting rifle", "price": 9000, "damage": 70.0, "cooldown": 1.2, "mag": 4, "reload": 3.0, "spread": 0.003, "range": 500.0, "modes": ["SINGLE"]},
	"mp5": {"name": "MP5", "price": 10000, "damage": 21.0, "cooldown": 0.075, "mag": 30, "reload": 2.1, "spread": 0.018, "range": 110.0, "modes": ["SINGLE", "BURST", "FA"]},
	"smg": {"name": "Thompson .45", "price": 11000, "damage": 24.0, "cooldown": 0.08, "mag": 30, "reload": 2.4, "spread": 0.03, "range": 90.0, "modes": ["SINGLE", "FA"]},
	"ak47": {"name": "AK-47", "price": 12000, "damage": 36.0, "cooldown": 0.1, "mag": 30, "reload": 2.5, "spread": 0.02, "range": 250.0, "modes": ["SINGLE", "FA"]},
	"ar15": {"name": "AR-15", "price": 13000, "damage": 29.0, "cooldown": 0.12, "mag": 30, "reload": 2.2, "spread": 0.009, "range": 300.0, "modes": ["SINGLE"]},
	"m16": {"name": "M16", "price": 15000, "damage": 30.0, "cooldown": 0.085, "mag": 30, "reload": 2.4, "spread": 0.009, "range": 350.0, "modes": ["SINGLE", "BURST"]},
	"fal": {"name": "FAL", "price": 18000, "damage": 45.0, "cooldown": 0.13, "mag": 20, "reload": 2.8, "spread": 0.014, "range": 450.0, "modes": ["SINGLE", "FA"]},
	"m249": {"name": "M249 SAW", "price": 28000, "damage": 29.0, "cooldown": 0.07, "mag": 100, "reload": 6.0, "spread": 0.028, "range": 300.0, "modes": ["FA"]},
	"sniper": {"name": "Sniper rifle", "price": 30000, "damage": 95.0, "cooldown": 1.4, "mag": 5, "reload": 3.5, "spread": 0.001, "range": 800.0, "modes": ["SINGLE"]},
	"m60": {"name": "M60", "price": 34000, "damage": 44.0, "cooldown": 0.11, "mag": 100, "reload": 7.0, "spread": 0.03, "range": 450.0, "modes": ["FA"]},
	"rpg": {"name": "RPG-7", "price": 40000, "damage": 60.0, "cooldown": 1.0, "mag": 1, "reload": 4.5, "spread": 0.01, "range": 300.0, "modes": ["SINGLE"]},
}
const BUY_SECONDS := 60.0

var world: DeployedWorldController
var slots: Array[String] = ["carbine", "pistol"]
var ammo := {}
var held := 0
var crates: Array[Node3D] = []
var note: Label
var armory: PanelContainer
var rows: VBoxContainer
var age := 0.0
var banked := false
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	slots[0] = str(GameConfig.match_settings.get("primary", "carbine"))
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud_button(layer, "SWAP", -60.0, 120.0).pressed.connect(func() -> void: _equip(1 - held))
	_hud_button(layer, "ARMORY", 294.0, 110.0).pressed.connect(func() -> void:
		armory.visible = not armory.visible
		_refresh())
	note = Label.new()
	note.anchor_left = 0.5
	note.anchor_right = 0.5
	note.anchor_top = 1.0
	note.anchor_bottom = 1.0
	note.offset_left = -120.0
	note.offset_top = -180.0
	layer.add_child(note)
	armory = PanelContainer.new()
	armory.anchor_left = 0.5
	armory.anchor_right = 0.5
	armory.offset_left = -240.0
	armory.offset_top = 60.0
	armory.visible = false
	layer.add_child(armory)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(480, 440)
	armory.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	_build_crates()
	_load(slots[0])
	ready_to_run = true
	set_process(true)

func _hud_button(layer: CanvasLayer, title: String, x: float, width: float) -> Button:
	var b := Button.new()
	b.text = title
	b.anchor_left = 0.5
	b.anchor_right = 0.5
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.offset_left = x
	b.offset_top = -150.0
	b.custom_minimum_size = Vector2(width, 52)
	layer.add_child(b)
	return b

func _owns(id: String) -> bool:
	return id == "carbine" or DevAccess.dev_on or StashManager.stash_items.any(func(item: Variant) -> bool: return item.get("id") == id)

## Owned weapons can be taken any time; buying closes after the first minute.
func _refresh() -> void:
	for child in rows.get_children():
		child.queue_free()
	for id in GUNS:
		var b := Button.new()
		b.custom_minimum_size.y = 48
		if _owns(id):
			b.text = "TAKE %s" % GUNS[id]["name"]
		else:
			b.text = "Buy %s  $%d" % [GUNS[id]["name"], GUNS[id]["price"]]
			b.disabled = age > BUY_SECONDS or StashManager.cash < GUNS[id]["price"]
		b.pressed.connect(_choose.bind(id))
		rows.add_child(b)

func _choose(id: String) -> void:
	if not _owns(id):
		if StashManager.cash < GUNS[id]["price"] or age > BUY_SECONDS:
			return
		StashManager.cash -= GUNS[id]["price"]
		StashManager.stash_items.append({"id": id, "name": GUNS[id]["name"]})
		StashManager.save_stash()
	slots[held] = id
	_load(id)
	armory.visible = false

## The same seed on both phones puts the crates in the same places.
func _build_crates() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1911
	var kinds := ["ammo", "medkit", "ak47", "ammo", "smg", "medkit", "sniper", "ammo", "medkit", "ammo", "shotgun", "m249", "crossbow", "rpg"]
	for kind in kinds:
		var cube := BoxMesh.new()
		cube.size = Vector3(1.1, 0.7, 0.8)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(0.7, 0.15, 0.12) if kind == "medkit" else Color(0.3, 0.36, 0.2)
		var crate := MeshInstance3D.new()
		crate.mesh = cube
		crate.material_override = paint
		var angle := dice.randf() * TAU
		var distance := dice.randf_range(15.0, 110.0)
		crate.position = Vector3(cos(angle) * distance, 0.35, sin(angle) * distance)
		crate.set_meta("kind", kind)
		add_child(crate)
		crates.append(crate)

func _load(id: String) -> void:
	var gun: Dictionary = GUNS[id]
	var weapon := world.player.weapon_controller
	weapon.is_reloading = false
	weapon.damage = gun["damage"]
	weapon.fire_cooldown = gun["cooldown"]
	weapon.magazine_size = gun["mag"]
	weapon.reload_time = gun["reload"]
	weapon.base_spread = gun["spread"]
	weapon.max_range = gun["range"]
	var spare: int = gun["mag"] * (2 if gun["mag"] >= 100 else (3 if gun["mag"] > 1 else 8))
	var saved: Vector2i = ammo.get(id, Vector2i(gun["mag"], spare))
	weapon.ammo_in_mag = saved.x
	weapon.reserve_ammo = saved.y
	note.text = gun["name"]
	var feel := world.get_node_or_null("WeaponFeel")
	if feel and feel.get("ready_to_run") == true:
		feel.weapon_id = "rifle_carbine_mk1" if gun["modes"] != ["SINGLE"] else "pistol_9mm"
		feel.mode_index = 0
		feel._show_mode()

func _equip(index: int) -> void:
	var weapon := world.player.weapon_controller
	ammo[slots[held]] = Vector2i(weapon.ammo_in_mag, weapon.reserve_ammo)
	held = index
	_load(slots[held])

func _loot(kind: String) -> void:
	var weapon := world.player.weapon_controller
	if kind == "ammo":
		weapon.reserve_ammo += weapon.magazine_size * 2
		note.text = "Ammo picked up"
	elif kind == "medkit":
		world.player.limb_damage.health = minf(100.0, world.player.limb_damage.health + 50.0)
		note.text = "Patched up"
	else:
		slots[1 - held] = kind
		note.text = "%s found. Tap SWAP." % GUNS[kind]["name"]

func _process(delta: float) -> void:
	age += delta
	var player := world.player
	# Only offer the fire modes the weapon really has.
	var feel := world.get_node_or_null("WeaponFeel")
	if feel and feel.get("ready_to_run") == true and feel._mode() not in GUNS[slots[held]]["modes"]:
		feel._next_mode()
	var view := world.get_node_or_null("SoldierView")
	if view and view.get("ready_to_run") == true:
		var length := 1.0
		if slots[held] == "pistol":
			length = 0.4
		elif slots[held] in ["sniper", "hunting", "musket", "m60", "rpg"]:
			length = 1.35
		elif slots[held] in ["smg", "mp5"]:
			length = 0.75
		view.gun.scale.z = length
	for i in range(crates.size() - 1, -1, -1):
		if player.global_position.distance_to(crates[i].position) < 2.0:
			_loot(crates[i].get_meta("kind"))
			crates[i].queue_free()
			crates.remove_at(i)
	# Anything carried out of a raid stays yours.
	if world._raid_over and not banked and player.limb_damage.health > 0.0:
		banked = true
		for id in slots:
			if id != "carbine" and not StashManager.stash_items.any(func(item: Variant) -> bool: return item.get("id") == id):
				StashManager.stash_items.append({"id": id, "name": GUNS[id]["name"]})
		StashManager.save_stash()
