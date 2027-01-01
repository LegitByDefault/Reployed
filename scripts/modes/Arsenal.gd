extends Node3D

## Weapon choice, two weapon slots and supply crates.

const GUNS := {
	"carbine": {"name": "M4 Carbine", "damage": 28.0, "cooldown": 0.09, "mag": 30, "reload": 2.2, "spread": 0.012, "range": 250.0, "modes": ["SINGLE", "BURST", "FA"]},
	"ak47": {"name": "AK-47", "damage": 36.0, "cooldown": 0.1, "mag": 30, "reload": 2.5, "spread": 0.02, "range": 250.0, "modes": ["SINGLE", "FA"]},
	"smg": {"name": "Thompson .45", "damage": 24.0, "cooldown": 0.08, "mag": 30, "reload": 2.4, "spread": 0.03, "range": 90.0, "modes": ["SINGLE", "FA"]},
	"sniper": {"name": "Sniper rifle", "damage": 95.0, "cooldown": 1.4, "mag": 5, "reload": 3.5, "spread": 0.001, "range": 800.0, "modes": ["SINGLE"]},
	"pistol": {"name": "1911 pistol", "damage": 30.0, "cooldown": 0.18, "mag": 7, "reload": 1.6, "spread": 0.018, "range": 70.0, "modes": ["SINGLE"]},
}
# Store item that unlocks each choice before a match. The carbine is free.
const UNLOCK := {"carbine": "", "pistol": "pistol", "sniper": "sniper", "ak47": "ak47", "smg": "smg"}

var world: DeployedWorldController
var slots: Array[String] = ["carbine", "pistol"]
var ammo := {}
var held := 0
var crates: Array[Node3D] = []
var note: Label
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
	var swap := Button.new()
	swap.text = "SWAP"
	swap.anchor_left = 0.5
	swap.anchor_right = 0.5
	swap.anchor_top = 1.0
	swap.anchor_bottom = 1.0
	swap.offset_left = -60.0
	swap.offset_top = -150.0
	swap.custom_minimum_size = Vector2(120, 52)
	swap.pressed.connect(func() -> void: _equip(1 - held))
	layer.add_child(swap)
	note = Label.new()
	note.anchor_left = 0.5
	note.anchor_right = 0.5
	note.anchor_top = 1.0
	note.anchor_bottom = 1.0
	note.offset_left = -120.0
	note.offset_top = -180.0
	layer.add_child(note)
	_build_crates()
	_load(slots[0])
	ready_to_run = true
	set_process(true)

## The same seed on both phones puts the crates in the same places.
func _build_crates() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1911
	var kinds := ["ammo", "medkit", "ak47", "ammo", "smg", "medkit", "sniper", "ammo", "medkit", "ammo"]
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
	var saved: Vector2i = ammo.get(id, Vector2i(gun["mag"], gun["mag"] * 3))
	weapon.ammo_in_mag = saved.x
	weapon.reserve_ammo = saved.y
	note.text = gun["name"]
	var feel := world.get_node_or_null("WeaponFeel")
	if feel and feel.get("ready_to_run") == true:
		feel.weapon_id = "rifle_carbine_mk1" if gun["modes"].size() > 1 else "pistol_9mm"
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

func _process(_delta: float) -> void:
	var player := world.player
	# Burst is only offered on weapons that really have it.
	var feel := world.get_node_or_null("WeaponFeel")
	if feel and feel.get("ready_to_run") == true and feel._mode() not in GUNS[slots[held]]["modes"]:
		feel._next_mode()
	var view := world.get_node_or_null("SoldierView")
	if view and view.get("ready_to_run") == true:
		view.gun.scale.z = 0.4 if slots[held] == "pistol" else (1.3 if slots[held] == "sniper" else 1.0)
	for i in range(crates.size() - 1, -1, -1):
		if player.global_position.distance_to(crates[i].position) < 2.0:
			_loot(crates[i].get_meta("kind"))
			crates[i].queue_free()
			crates.remove_at(i)
	# Anything carried out of a raid stays yours.
	if world._raid_over and not banked and player.limb_damage.health > 0.0:
		banked = true
		for id in slots:
			if UNLOCK[id] != "" and not StashManager.stash_items.any(func(item: Variant) -> bool: return item.get("id") == UNLOCK[id]):
				StashManager.stash_items.append({"id": UNLOCK[id], "name": GUNS[id]["name"]})
		StashManager.save_stash()
