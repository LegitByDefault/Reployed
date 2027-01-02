extends Node3D

## Weapon attachments: buy once, then fit or remove from the MODS panel.

const MODS := {
	"suppressor": ["Suppressor", 7000], "red_dot": ["Red dot sight", 3000], "scope4x": ["4x scope", 8000],
	"laser": ["Laser", 4000], "ext_mag": ["Extended magazine", 3500],
}
const BUY_SECONDS := 60.0

var world: DeployedWorldController
var fitted := {}
var panel: PanelContainer
var rows: VBoxContainer
var reticle: Control
var beam: MeshInstance3D
var friend_beam: MeshInstance3D
var friend_time := 0.0
var send_timer := 0.0
var age := 0.0
var hooked := false
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	for id in MODS:
		fitted[id] = _owns(id) and bool(DevAccess.config.get_value("mods", id, true))
	var layer := CanvasLayer.new()
	add_child(layer)
	reticle = Control.new()
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(reticle)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reticle.draw.connect(_draw_reticle)
	var open := Button.new()
	open.text = "MODS"
	open.anchor_left = 0.5
	open.anchor_right = 0.5
	open.anchor_top = 1.0
	open.anchor_bottom = 1.0
	open.offset_left = 184.0
	open.offset_top = -150.0
	open.custom_minimum_size = Vector2(100, 52)
	open.pressed.connect(func() -> void:
		panel.visible = not panel.visible
		_refresh())
	layer.add_child(open)
	panel = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -220.0
	panel.offset_top = 70.0
	panel.visible = false
	layer.add_child(panel)
	rows = VBoxContainer.new()
	rows.custom_minimum_size.x = 440.0
	panel.add_child(rows)
	beam = _make_beam()
	friend_beam = _make_beam()
	ready_to_run = true
	set_process(true)

func _make_beam() -> MeshInstance3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(1, 0.05, 0.05)
	var cube := BoxMesh.new()
	cube.size = Vector3(0.008, 0.008, 1.0)
	cube.material = paint
	var node := MeshInstance3D.new()
	node.mesh = cube
	node.visible = false
	add_child(node)
	return node

func _aim_beam(node: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.2 or absf((to - from).normalized().y) > 0.99:
		node.visible = false
		return
	node.visible = true
	node.look_at_from_position((from + to) / 2.0, to, Vector3.UP)
	node.scale = Vector3(1, 1, length)

func _owns(id: String) -> bool:
	return DevAccess.dev_on or StashManager.stash_items.any(func(item: Variant) -> bool: return item.get("id") == id)

func _refresh() -> void:
	for child in rows.get_children():
		child.queue_free()
	for id in MODS:
		var b := Button.new()
		b.custom_minimum_size.y = 52
		if _owns(id):
			b.text = "%s: %s" % [MODS[id][0], "FITTED" if fitted[id] else "off"]
			b.pressed.connect(_toggle_mod.bind(id))
		else:
			b.text = "Buy %s  $%d" % [MODS[id][0], MODS[id][1]]
			b.disabled = age > BUY_SECONDS or StashManager.cash < MODS[id][1]
			b.pressed.connect(_buy.bind(id))
		rows.add_child(b)

func _buy(id: String) -> void:
	if StashManager.cash < MODS[id][1] or _owns(id):
		return
	StashManager.cash -= MODS[id][1]
	StashManager.stash_items.append({"id": id, "name": MODS[id][0]})
	StashManager.save_stash()
	_toggle_mod(id)

func _toggle_mod(id: String) -> void:
	fitted[id] = not fitted[id]
	# A red dot and a 4x scope share the same rail.
	if fitted[id] and id == "red_dot":
		fitted["scope4x"] = false
	elif fitted[id] and id == "scope4x":
		fitted["red_dot"] = false
	for key in fitted:
		DevAccess._store("mods", key, fitted[key])
	_refresh()

## A suppressed shot is quiet, so it needs its own sound and keeps burst fire working.
func _quiet_shot(_point: Vector3, _zone: String) -> void:
	var feel := world.get_node("WeaponFeel")
	if not fitted["suppressor"]:
		feel._on_shot(_point, _zone)
		return
	feel._emit("bolt")
	if feel._mode() == "BURST" and feel.burst_left == 0 and not feel.chaining:
		feel.burst_left = 2

func _draw_reticle() -> void:
	var middle := reticle.size / 2.0
	var view := world.get_node_or_null("SoldierView")
	var scoped: bool = view != null and view.get("scoped") == true
	if scoped and fitted["scope4x"]:
		reticle.draw_arc(middle, 230.0, 0.0, TAU, 64, Color.BLACK, 26.0)
		reticle.draw_line(middle - Vector2(220, 0), middle + Vector2(220, 0), Color.BLACK, 2.0)
		reticle.draw_line(middle - Vector2(0, 220), middle + Vector2(0, 220), Color.BLACK, 2.0)
		# Marks below the centre for holding over at range.
		for i in range(1, 5):
			reticle.draw_line(middle + Vector2(-8, i * 28), middle + Vector2(8, i * 28), Color.BLACK, 2.0)
	elif scoped and fitted["red_dot"]:
		reticle.draw_circle(middle, 4.0, Color(1, 0.1, 0.1))
		reticle.draw_arc(middle, 40.0, 0.0, TAU, 40, Color(0, 0, 0, 0.8), 5.0)
	else:
		reticle.draw_circle(middle, 2.5, Color(1, 1, 1, 0.8))

func _process(delta: float) -> void:
	age += delta
	var arsenal := world.get_node_or_null("Arsenal")
	var view := world.get_node_or_null("SoldierView")
	var feel := world.get_node_or_null("WeaponFeel")
	if not arsenal or not view or not feel or arsenal.get("ready_to_run") != true or view.get("ready_to_run") != true or feel.get("ready_to_run") != true:
		return
	var weapon := world.player.weapon_controller
	if not hooked:
		hooked = true
		weapon.shot_fired.disconnect(feel._on_shot)
		weapon.shot_fired.connect(_quiet_shot)
	var gun: Dictionary = arsenal.GUNS[arsenal.slots[arsenal.held]]
	weapon.magazine_size = int(gun["mag"] * (1.5 if fitted["ext_mag"] else 1.0))
	weapon.damage = gun["damage"] * (0.95 if fitted["suppressor"] else 1.0)
	var spread: float = gun["spread"]
	if fitted["red_dot"]:
		spread *= 0.8
	if fitted["laser"] and not view.scoped:
		spread *= 0.6
	weapon.base_spread = spread
	view.flash.scale = Vector3.ONE * (0.15 if fitted["suppressor"] else 1.0)
	for bot in world.find_children("*", "CharacterBody3D", true, false):
		if bot is DeployedBotController:
			bot.gunshot_hearing_range = 25.0 if fitted["suppressor"] else 120.0
	if view.scoped and fitted["scope4x"]:
		world.player.camera.fov = 18.0
	reticle.queue_redraw()
	send_timer -= delta
	friend_time -= delta
	if friend_time <= 0.0:
		friend_beam.visible = false
	if not fitted["laser"] or not view.gun.visible:
		beam.visible = false
		return
	var cam: Camera3D = world.player.camera
	var query := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 80.0)
	query.exclude = [world.player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = hit.get("position", cam.global_position - cam.global_basis.z * 80.0)
	var start: Vector3 = view.flash.global_position
	_aim_beam(beam, start, end)
	var net := world.get_node_or_null("Net")
	if send_timer <= 0.0 and net and net.get("other_in") == true:
		send_timer = 0.1
		show_laser.rpc(start, end)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func show_laser(from: Vector3, to: Vector3) -> void:
	if ready_to_run:
		friend_time = 0.3
		_aim_beam(friend_beam, from, to)
