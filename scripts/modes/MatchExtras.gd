extends Node3D

## Parachute insertion, hidden cash, sniper support and the developer menu.

const CACHES := [
	{"name": "Safe", "cash": 8000, "pos": Vector3(-120, 0.5, 60)},
	{"name": "Suitcase", "cash": 3000, "pos": Vector3(90, 0.5, 110)},
	{"name": "Pallet", "cash": 15000, "pos": Vector3(150, 0.5, -160)},
]
const DEV_ITEMS := ["Frag grenade", "Claymore", "5.56 magazine", "Manpack radio", "Night vision"]

var world: DeployedWorldController
var canopy: MeshInstance3D
var layer: CanvasLayer
var info: Label
var dropping := true
var was_down := false
var caches: Array[Node3D] = []
var show_hidden := false
var god := false
var camo := false
var shots := 0
var hits := 0
var sniping := false
var ready_to_run := false

func _ready() -> void:
	process_physics_priority = -1
	set_physics_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	layer = CanvasLayer.new()
	add_child(layer)
	info = Label.new()
	info.position = Vector2(300, 60)
	layer.add_child(info)
	var cloth := SphereMesh.new()
	cloth.radius = 2.5
	cloth.height = 1.5
	canopy = MeshInstance3D.new()
	canopy.mesh = cloth
	add_child(canopy)
	for data in CACHES:
		_add_cache(data)
	world.player.global_position.y = 120.0
	world.player.weapon_controller.shot_fired.connect(func(_point: Vector3, zone: String) -> void:
		shots += 1
		if zone != "none":
			hits += 1)
	var bots_on := bool(GameConfig.match_settings.get("bots_enabled", true))
	if bots_on and multiplayer.get_peers().is_empty():
		_button("SNIPER SUPPORT", Vector2(300, 100), _call_sniper)
	if GameConfig.local_role == GameConfig.Role.DEV:
		_build_dev_menu()
	ready_to_run = true
	set_physics_process(true)

func _button(title: String, pos: Vector2, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.position = pos
	b.custom_minimum_size = Vector2(220, 56)
	b.pressed.connect(action)
	layer.add_child(b)
	return b

func _add_cache(data: Dictionary) -> void:
	var root := Node3D.new()
	root.position = data["pos"]
	root.set_meta("cash", data["cash"])
	root.set_meta("label", data["name"])
	var cube := BoxMesh.new()
	var body := MeshInstance3D.new()
	body.mesh = cube
	root.add_child(body)
	var pole := BoxMesh.new()
	pole.size = Vector3(0.5, 80, 0.5)
	var beacon := MeshInstance3D.new()
	beacon.name = "Beacon"
	beacon.mesh = pole
	beacon.position.y = 40.0
	beacon.visible = false
	root.add_child(beacon)
	add_child(root)
	caches.append(root)

## The sniper takes 5 s and shoots a bit worse than you do.
func _call_sniper() -> void:
	if sniping:
		return
	var cam: Camera3D = world.player.camera
	var from := cam.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - cam.global_transform.basis.z * 200.0)
	query.exclude = [world.player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var target: Variant = hit.get("collider")
	if not target is DeployedBotController:
		info.text = "Put your crosshair on an enemy first."
		return
	sniping = true
	info.text = "Spotter: target marked. Sniper lining up..."
	await get_tree().create_timer(5.0).timeout
	sniping = false
	if not is_instance_valid(target):
		return
	var skill := float(hits) / shots if shots >= 5 else 0.6
	if randf() < clampf(skill - 0.1, 0.35, 0.8):
		target.apply_shot(100.0)
		info.text = "Sniper: hit."
	else:
		info.text = "Sniper: missed."

func _build_dev_menu() -> void:
	var panel := VBoxContainer.new()
	panel.position = Vector2(300, 170)
	panel.visible = false
	layer.add_child(panel)
	_button("DEV", Vector2(540, 100), func() -> void: panel.visible = not panel.visible)
	var picker := OptionButton.new()
	for item in DEV_ITEMS:
		picker.add_item(item)
	panel.add_child(picker)
	var actions := [
		["Add item to pack", func() -> void:
			var item := {"id": DEV_ITEMS[picker.selected], "name": DEV_ITEMS[picker.selected], "weight": 1.0}
			if world.player.carry_system.can_add_to_backpack(item):
				world.player.carry_system.backpack_items.append(item)
				info.text = "Added."
			else:
				info.text = "No room in pack."],
		["Show hidden cash on/off", func() -> void:
			show_hidden = not show_hidden
			for cache in caches:
				if is_instance_valid(cache):
					cache.get_node("Beacon").visible = show_hidden],
		["God mode on/off", func() -> void:
			god = not god
			info.text = "God mode %s" % ("on" if god else "off")],
		["Predator camo on/off", _toggle_camo],
		["Add $10,000", func() -> void:
			StashManager.cash += 10000
			StashManager.save_stash()],
	]
	for entry in actions:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(260, 48)
		b.pressed.connect(entry[1])
		panel.add_child(b)

func _toggle_camo() -> void:
	camo = not camo
	_fade(world.player, 0.7 if camo else 0.0)
	for child in world.find_children("*", "CharacterBody3D", true, false):
		if child is DeployedBotController:
			child.aggro_range = 1.7 if camo else 42.0
	if not multiplayer.get_peers().is_empty():
		other_camo.rpc(camo)
	info.text = "Predator camo %s" % ("on" if camo else "off")

func _fade(node: Node, amount: float) -> void:
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		mesh.transparency = amount

@rpc("any_peer", "call_remote", "reliable")
func other_camo(value: bool) -> void:
	var net := get_node_or_null("../Net")
	if ready_to_run and net and is_instance_valid(net.avatar):
		_fade(net.avatar, 0.95 if value else 0.0)

func _physics_process(_delta: float) -> void:
	var player := world.player
	if was_down and not world._is_down:
		dropping = true
		player.global_position.y = 120.0
	was_down = world._is_down
	if dropping:
		player.velocity.y = maxf(player.velocity.y, -8.0)
		if player.is_on_floor():
			dropping = false
	canopy.visible = dropping
	canopy.global_position = player.global_position + Vector3.UP * 5.0
	if god:
		player.limb_damage.health = 100.0
	for i in range(caches.size() - 1, -1, -1):
		var cache := caches[i]
		if player.global_position.distance_to(cache.position) < 2.5:
			var cash: int = cache.get_meta("cash")
			StashManager.cash += cash
			StashManager.save_stash()
			info.text = "%s: +$%d" % [cache.get_meta("label"), cash]
			caches.remove_at(i)
			cache.queue_free()
