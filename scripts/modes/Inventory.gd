extends Node3D

## Backpack screen: use, drop, pick up, and bring gear from your stash.

const KINDS := {
	"medkit": ["First aid kit", 1.0], "ammo": ["Ammo pack", 0.8], "mag_556": ["5.56 magazine", 0.5],
	"frag": ["Frag grenade", 0.4], "claymore": ["Claymore", 1.6], "pistol": ["1911 pistol", 1.1],
	"sniper": ["Sniper rifle", 6.0], "ak47": ["AK-47", 4.3], "smg": ["Thompson .45", 4.9],
	"rifle_m4": ["M4A1", 3.4], "vest_lv1": ["Ballistic vest", 4.0], "helmet": ["Helmet", 1.4],
	"radio_ht": ["Handheld radio", 0.8], "radio_manpack": ["Manpack radio", 5.0], "nvg": ["Night vision", 0.6],
}
const BRING_SECONDS := 60.0

var world: DeployedWorldController
var ground := {}
var panel: PanelContainer
var rows: VBoxContainer
var drop_count := 0
var was_down := false
var carried: Array[Dictionary] = []
var age := 0.0
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var bag := Button.new()
	bag.text = "BAG"
	bag.anchor_left = 0.5
	bag.anchor_right = 0.5
	bag.anchor_top = 1.0
	bag.anchor_bottom = 1.0
	bag.offset_left = 74.0
	bag.offset_top = -150.0
	bag.custom_minimum_size = Vector2(100, 52)
	bag.pressed.connect(func() -> void:
		panel.visible = not panel.visible
		_refresh())
	layer.add_child(bag)
	panel = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -300.0
	panel.offset_top = 70.0
	panel.visible = false
	layer.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(600, 460)
	panel.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	# A few things lying around, in the same places on every phone.
	var spots := [["medkit", Vector3(5, 0, -6)], ["frag", Vector3(-8, 0, -12)], ["ammo", Vector3(12, 0, -20)], ["claymore", Vector3(-15, 0, -30)], ["medkit", Vector3(25, 0, -50)], ["ammo", Vector3(-30, 0, -65)]]
	for i in spots.size():
		_add_ground("s%d" % i, _item(spots[i][0]), spots[i][1])
	ready_to_run = true
	set_process(true)

func _item(kind: String) -> Dictionary:
	return {"id": kind, "name": KINDS[kind][0], "weight": KINDS[kind][1]}

func _weight(item: Dictionary) -> float:
	var known: Array = KINDS.get(item.get("id", ""), ["", 1.0])
	return float(item.get("weight", known[1]))

func _add_ground(key: String, item: Dictionary, at: Vector3) -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3(0.4, 0.18, 0.3)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.8, 0.65, 0.2)
	paint.emission_enabled = true
	paint.emission = Color(0.3, 0.24, 0.05)
	var mesh := MeshInstance3D.new()
	mesh.mesh = cube
	mesh.material_override = paint
	mesh.position = Vector3(at.x, 0.12, at.z)
	add_child(mesh)
	ground[key] = {"item": item, "mesh": mesh}

func _linked() -> bool:
	var net := world.get_node_or_null("Net")
	return net != null and net.get("other_in") == true

func _drop(item: Dictionary, at: Vector3) -> void:
	drop_count += 1
	var key := "%d-%d" % [multiplayer.get_unique_id(), drop_count]
	_add_ground(key, item, at)
	if _linked():
		remote_drop.rpc(key, item, at)

@rpc("any_peer", "call_remote", "reliable")
func remote_drop(key: String, item: Dictionary, at: Vector3) -> void:
	if ready_to_run:
		_add_ground(key, item, at)

@rpc("any_peer", "call_remote", "reliable")
func remote_take(key: String) -> void:
	if ready_to_run and ground.has(key):
		ground[key]["mesh"].queue_free()
		ground.erase(key)

func _pick_up(key: String) -> void:
	if not ground.has(key):
		return
	var item: Dictionary = ground[key]["item"]
	if not world.player.carry_system.can_add_to_backpack(item):
		return
	world.player.carry_system.backpack_items.append(item)
	ground[key]["mesh"].queue_free()
	ground.erase(key)
	if _linked():
		remote_take.rpc(key)
	_refresh()

## Returns true if the item was used up.
func _apply(item: Dictionary) -> bool:
	var kind: String = item.get("id", "")
	var weapon := world.player.weapon_controller
	var field := world.get_node_or_null("Battlefield")
	var arsenal := world.get_node_or_null("Arsenal")
	if kind == "medkit":
		world.player.limb_damage.health = minf(100.0, world.player.limb_damage.health + 60.0)
	elif kind in ["ammo", "mag_556"]:
		weapon.reserve_ammo += weapon.magazine_size * (2 if kind == "ammo" else 1)
	elif kind == "frag" and field:
		field.frags += 1
		field._labels()
	elif kind == "claymore" and field:
		field.mines_left += 1
		field._labels()
	elif arsenal and (arsenal.GUNS.has(kind) or kind == "rifle_m4"):
		var gun := "carbine" if kind == "rifle_m4" else kind
		arsenal.slots[1 - arsenal.held] = gun
	else:
		return false
	return true

func _use(index: int) -> void:
	var pack := world.player.carry_system.backpack_items
	if index < pack.size() and _apply(pack[index]):
		pack.remove_at(index)
	_refresh()

func _discard(index: int) -> void:
	var pack := world.player.carry_system.backpack_items
	if index < pack.size():
		var item: Dictionary = pack[index]
		pack.remove_at(index)
		_drop(item, world.player.global_position - world.player.global_basis.z)
	_refresh()

func _bring(index: int) -> void:
	if index >= StashManager.stash_items.size():
		return
	var item: Dictionary = StashManager.stash_items[index].duplicate(true)
	item["weight"] = _weight(item)
	if world.player.carry_system.can_add_to_backpack(item):
		world.player.carry_system.backpack_items.append(item)
		StashManager.stash_items.remove_at(index)
		StashManager.save_stash()
	_refresh()

func _heading(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.96, 0.7, 0.12))
	rows.add_child(label)

func _row(text: String, actions: Array) -> void:
	var line := HBoxContainer.new()
	rows.add_child(line)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	for action in actions:
		var b := Button.new()
		b.text = action[0]
		b.custom_minimum_size = Vector2(110, 48)
		b.pressed.connect(action[1])
		line.add_child(b)

func _refresh() -> void:
	if not panel.visible:
		return
	for child in rows.get_children():
		child.queue_free()
	var carry := world.player.carry_system
	var room: float = carry.BACKPACK_CAPACITIES.get(carry.backpack_size, 4.0)
	_heading("BACKPACK  %.1f / %.0f kg" % [carry.current_backpack_weight(), room])
	for i in carry.backpack_items.size():
		var item: Dictionary = carry.backpack_items[i]
		_row("%s  (%.1f kg)" % [item.get("name", "Item"), _weight(item)], [["USE", _use.bind(i)], ["DROP", _discard.bind(i)]])
	_heading("ON THE GROUND")
	for key in ground:
		if ground[key]["mesh"].position.distance_to(world.player.global_position) < 3.0:
			_row(ground[key]["item"].get("name", "Item"), [["PICK UP", _pick_up.bind(key)]])
	if age < BRING_SECONDS:
		_heading("FROM YOUR STASH  (first minute only; lost if you die)")
		for i in StashManager.stash_items.size():
			_row(str(StashManager.stash_items[i].get("name", "Item")), [["BRING", _bring.bind(i)]])

func _process(delta: float) -> void:
	age += delta
	# What you were carrying falls where you do.
	if world._is_down and not was_down:
		for item in carried:
			_drop(item, world.player.global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)))
		carried.clear()
	elif not world._is_down:
		carried = world.player.carry_system.backpack_items.duplicate()
	was_down = world._is_down
