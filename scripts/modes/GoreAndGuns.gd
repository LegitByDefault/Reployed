extends Node3D

## Bleeding that matches the wound, and weapons that look and sound like their model.

# barrel, body, stock, magazine length, magazine curve, wooden furniture, caliber
const MODELS := {
	"carbine": [0.34, 0.42, 0.22, 0.22, 0.25, false, "556"], "ar15": [0.42, 0.42, 0.24, 0.2, 0.2, false, "556"],
	"m16": [0.52, 0.44, 0.26, 0.22, 0.25, false, "556"], "ak47": [0.38, 0.4, 0.25, 0.25, 0.6, true, "762"],
	"fal": [0.54, 0.46, 0.27, 0.18, 0.1, false, "762"], "pistol": [0.04, 0.17, 0.0, 0.1, 0.0, false, "45"],
	"mp5": [0.18, 0.32, 0.18, 0.23, 0.45, false, "9mm"], "smg": [0.24, 0.36, 0.24, 0.22, 0.0, true, "45"],
	"sniper": [0.68, 0.5, 0.3, 0.1, 0.0, false, "30"], "hunting": [0.6, 0.46, 0.3, 0.06, 0.0, true, "30"],
	"musket": [0.9, 0.5, 0.32, 0.0, 0.0, true, "powder"], "shotgun": [0.55, 0.36, 0.26, 0.0, 0.0, true, "12g"],
	"m249": [0.46, 0.5, 0.24, 0.16, 0.0, false, "556"], "m60": [0.6, 0.56, 0.28, 0.18, 0.0, false, "762"],
	"rpg": [0.5, 0.6, 0.2, 0.0, 0.0, true, "rocket"], "bow": [0.0, 0.1, 0.0, 0.0, 0.0, true, ""],
	"crossbow": [0.25, 0.4, 0.22, 0.0, 0.0, true, ""],
}
# length of report, coarseness (higher is deeper), muzzle flash size
const CALIBERS := {
	"9mm": [0.13, 1, 0.8], "45": [0.18, 3, 0.9], "556": [0.22, 2, 1.0], "762": [0.3, 4, 1.4],
	"30": [0.45, 5, 1.6], "12g": [0.38, 8, 2.0], "powder": [0.55, 14, 2.4], "rocket": [0.9, 10, 2.6],
}

var world: DeployedWorldController
var built := ""
var reports := {}
var wounds := {}
var drops: Array[MeshInstance3D] = []
var blood := StandardMaterial3D.new()
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	blood.albedo_color = Color(0.28, 0.0, 0.0)
	blood.roughness = 0.25
	ready_to_run = true
	set_process(true)

func _drop(at: Vector3, radius: float) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.004
	disc.material = blood
	var node := MeshInstance3D.new()
	node.mesh = disc
	node.position = at
	add_child(node)
	drops.append(node)
	if drops.size() > 400:
		drops.pop_front().queue_free()

@rpc("any_peer", "call_remote", "unreliable")
func friend_drop(at: Vector3, radius: float) -> void:
	if ready_to_run:
		_drop(at, radius)

## Worse wounds bleed faster, bigger and for longer.
func _bleed(key: int, body: Node3D, health: float, delta: float, mine: bool) -> void:
	if not wounds.has(key):
		wounds[key] = {"health": health, "left": 0.0, "severity": 0.0, "next": 0.0, "at": body.global_position}
	var wound: Dictionary = wounds[key]
	var lost: float = wound["health"] - health
	if lost > 0.5:
		wound["severity"] = minf(wound["severity"] + lost, 100.0)
		wound["left"] = minf(wound["left"] + lost * 0.6, 60.0)
	elif lost < -10.0:
		# Treated: the bleeding stops.
		wound["left"] = 0.0
		wound["severity"] = 0.0
	wound["health"] = health
	wound["at"] = body.global_position
	wound["left"] -= delta
	wound["next"] -= delta
	if wound["left"] <= 0.0 or wound["next"] > 0.0:
		return
	var severity: float = wound["severity"]
	wound["next"] = clampf(1.6 - severity / 50.0, 0.2, 1.6)
	var ground := body.global_position
	var query := PhysicsRayQueryParameters3D.create(ground + Vector3.UP, ground + Vector3.DOWN * 8.0)
	if body is CollisionObject3D:
		query.exclude = [body.get_rid()]
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(query)
	if floor_hit.is_empty():
		return
	var at: Vector3 = floor_hit["position"] + Vector3(randf_range(-0.2, 0.2), 0.006, randf_range(-0.2, 0.2))
	var radius := 0.03 + severity * 0.0012
	_drop(at, radius)
	var net := world.get_node_or_null("Net")
	if mine and net and net.get("other_in") == true:
		friend_drop.rpc(at, radius)

func _build_weapon(view: Node, id: String) -> void:
	built = id
	for child in view.gun.get_children():
		if child != view.flash:
			child.queue_free()
	var spec: Array = MODELS.get(id, MODELS["carbine"])
	var barrel: float = spec[0]
	var body: float = spec[1]
	var stock: float = spec[2]
	var gun: Node3D = view.gun
	var metal := Color(0.08, 0.08, 0.09)
	var furniture := Color(0.36, 0.2, 0.09) if spec[5] else Color(0.13, 0.13, 0.12)
	var front := -body / 2.0 - 0.1
	if id == "bow":
		for side in [-1.0, 1.0]:
			view._limb(gun, 0.018, 0.55, Vector3(0, side * 0.25, -0.2 + 0.05), furniture).rotation.x = side * 0.35
		view._box(gun, Vector3(0.006, 0.98, 0.006), Vector3(0, 0, -0.04), Color(0.85, 0.85, 0.8))
		return
	if id == "rpg":
		view._limb(gun, 0.06, 1.0, Vector3(0, 0.02, -0.15), Color(0.22, 0.28, 0.14)).rotation.x = PI / 2.0
		view._limb(gun, 0.085, 0.34, Vector3(0, 0.02, -0.74), Color(0.25, 0.3, 0.16)).rotation.x = PI / 2.0
		view._box(gun, Vector3(0.05, 0.14, 0.06), Vector3(0, -0.1, -0.05), furniture)
	else:
		view._box(gun, Vector3(0.065, 0.1, body), Vector3(0, 0, -0.1), metal)
		view._limb(gun, 0.016 if id != "shotgun" else 0.026, barrel + 0.06, Vector3(0, 0.02, front - barrel / 2.0), metal).rotation.x = PI / 2.0
		view._box(gun, Vector3(0.072, 0.075, barrel * 0.55), Vector3(0, -0.01, front - barrel * 0.28), furniture)
		if stock > 0.0:
			view._box(gun, Vector3(0.05, 0.1, stock), Vector3(0, -0.025, body / 2.0 - 0.1 + stock / 2.0), furniture)
		var grip: MeshInstance3D = view._box(gun, Vector3(0.042, 0.12, 0.06), Vector3(0, -0.1, 0.02), furniture)
		grip.rotation.x = -0.3
	if spec[3] > 0.0 and id != "pistol":
		var wide := 0.13 if id in ["m249", "m60"] else 0.042
		var magazine: MeshInstance3D = view._box(gun, Vector3(wide, spec[3], 0.085), Vector3(0, -0.06 - spec[3] / 2.0, -0.17), metal)
		magazine.rotation.x = spec[4]
	if id in ["sniper", "hunting"]:
		view._limb(gun, 0.032, 0.3, Vector3(0, 0.11, -0.1), metal).rotation.x = PI / 2.0
	if id in ["m249", "m60"]:
		for side in [-0.06, 0.06]:
			view._box(gun, Vector3(0.012, 0.2, 0.012), Vector3(side, -0.09, front - barrel * 0.75), metal)
	if id == "crossbow":
		view._box(gun, Vector3(0.62, 0.025, 0.04), Vector3(0, 0.03, -0.46), furniture)
		view._box(gun, Vector3(0.6, 0.005, 0.005), Vector3(0, 0.03, -0.28), Color(0.85, 0.85, 0.8))

func _process(delta: float) -> void:
	_bleed(0, world.player, world.player.limb_damage.health, delta, true)
	var alive := {0: true}
	for bot in world.find_children("*", "CharacterBody3D", true, false):
		if bot is DeployedBotController:
			var key: int = bot.get_instance_id()
			alive[key] = true
			_bleed(key, bot, bot.limb_damage.health, delta, false)
	for key in wounds.keys():
		if not alive.has(key):
			# A pool where a wounded enemy fell.
			_drop(wounds[key]["at"] + Vector3(0, 0.007, 0), 0.5)
			wounds.erase(key)
	var arsenal := world.get_node_or_null("Arsenal")
	var view := world.get_node_or_null("SoldierView")
	var feel := world.get_node_or_null("WeaponFeel")
	if not arsenal or not view or not feel or arsenal.get("ready_to_run") != true or view.get("ready_to_run") != true or feel.get("ready_to_run") != true:
		return
	var id: String = arsenal.slots[arsenal.held]
	if id != built:
		_build_weapon(view, id)
	view.gun.scale = Vector3.ONE
	var spec: Array = MODELS.get(id, MODELS["carbine"])
	var caliber: String = spec[6]
	if caliber == "":
		return
	if not reports.has(caliber):
		reports[caliber] = feel._noise(CALIBERS[caliber][0], CALIBERS[caliber][1])
	feel.sounds["shot"] = reports[caliber]
	view.flash.position.z = -spec[1] / 2.0 - 0.1 - spec[0] - 0.08
	var mods := world.get_node_or_null("Attachments")
	var quiet: bool = mods != null and mods.get("ready_to_run") == true and mods.fitted["suppressor"]
	view.flash.scale = Vector3.ONE * (0.15 if quiet else float(CALIBERS[caliber][2]))
