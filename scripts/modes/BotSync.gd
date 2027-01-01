extends Node3D

## Bots in Dual-Player. The host runs them; the friend sees copies and reports hits back.

class Puppet extends StaticBody3D:
	var sync: Node
	var id := 0
	var goal := Vector3.ZERO
	func apply_shot(damage: float, _explosive: bool = false) -> void:
		sync.hit_bot.rpc_id(1, id, damage)

var world: DeployedWorldController
var puppets := {}
var seen := {}
var cooldown := {}
var next_id := 1
var send_timer := 0.0
var ready_to_run := false

func _ready() -> void:
	set_physics_process(false)
	_setup.call_deferred()

func _setup() -> void:
	if not multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		return
	world = get_parent()
	ready_to_run = true
	set_physics_process(true)

func _bots() -> Array[Node]:
	var found: Array[Node] = []
	for node in world.find_children("*", "CharacterBody3D", true, false):
		if node is DeployedBotController and not node.is_queued_for_deletion():
			if not node.has_meta("sync_id"):
				node.set_meta("sync_id", next_id)
				next_id += 1
			found.append(node)
	return found

func _physics_process(delta: float) -> void:
	var net := world.get_node_or_null("Net")
	if not net or net.get("other_in") != true:
		return
	if not multiplayer.is_server():
		for puppet in puppets.values():
			puppet.position = puppet.position.lerp(puppet.goal, minf(delta * 12.0, 1.0))
		return
	var bots := _bots()
	for bot in bots:
		_hunt_friend(bot, net, delta)
	send_timer -= delta
	if send_timer <= 0.0:
		send_timer = 0.1
		var state := {}
		for bot in bots:
			state[bot.get_meta("sync_id")] = [bot.global_position, bot.rotation.y]
		bot_state.rpc(state)

## Bots already hunt the host; this lets them see and shoot the friend too.
func _hunt_friend(bot: Node, net: Node, delta: float) -> void:
	var avatar: Node3D = net.avatar
	var id: int = bot.get_meta("sync_id")
	var to: Vector3 = avatar.global_position - bot.global_position
	var visible_now := false
	if to.length() < bot.aggro_range:
		to.y = 0.0
		if bot.alerted or (-bot.global_basis.z).angle_to(to) < deg_to_rad(60.0):
			var query := PhysicsRayQueryParameters3D.create(bot.global_position + Vector3.UP * 1.4, avatar.global_position + Vector3.UP * 1.1)
			query.exclude = [bot.get_rid()]
			visible_now = get_world_3d().direct_space_state.intersect_ray(query).get("collider") == avatar
	seen[id] = float(seen.get(id, 0.0)) + delta if visible_now else 0.0
	if seen[id] < 0.8:
		return
	bot.alerted = true
	bot._lead = avatar.global_position
	bot._has_lead = true
	cooldown[id] = float(cooldown.get(id, 0.0)) - delta
	if cooldown[id] <= 0.0:
		cooldown[id] = bot.fire_interval
		bot._gun.play()
		var feel := world.get_node_or_null("WeaponFeel")
		if feel:
			feel.hear_action.rpc("shot", bot.global_position)
		if randf() < 0.6:
			net.take_hit.rpc(bot.shot_damage)

func _make_puppet(id: int, at: Vector3) -> Puppet:
	var puppet := Puppet.new()
	puppet.sync = self
	puppet.id = id
	puppet.goal = at
	puppet.position = at
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.9
	puppet.add_child(shape)
	var view := world.get_node_or_null("SoldierView")
	if view and view.ready_to_run:
		var model: Node3D = view._soldier(Color(0.5, 0.42, 0.28))
		var weapon: Node3D = view._rifle()
		weapon.position = Vector3(0.12, 1.15, -0.32)
		model.add_child(weapon)
		puppet.add_child(model)
	add_child(puppet)
	return puppet

@rpc("authority", "call_remote", "unreliable_ordered")
func bot_state(state: Dictionary) -> void:
	if not ready_to_run:
		return
	for id in state:
		if not puppets.has(id):
			puppets[id] = _make_puppet(id, state[id][0])
		puppets[id].goal = state[id][0]
		puppets[id].rotation.y = state[id][1]
	for id in puppets.keys():
		if not state.has(id):
			puppets[id].queue_free()
			puppets.erase(id)

@rpc("any_peer", "call_remote", "reliable")
func hit_bot(id: int, damage: float) -> void:
	if not ready_to_run or not multiplayer.is_server():
		return
	for bot in _bots():
		if bot.get_meta("sync_id") == id:
			bot.apply_shot(damage)
			# The bounty belongs to whoever made the kill.
			if bot._dead:
				StashManager.cash -= bot.bounty_cash
				StashManager.save_stash()
				pay.rpc_id(multiplayer.get_remote_sender_id(), bot.bounty_cash)

@rpc("authority", "call_remote", "reliable")
func pay(amount: int) -> void:
	StashManager.cash += amount
	StashManager.save_stash()
