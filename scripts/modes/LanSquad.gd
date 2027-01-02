extends "res://scripts/modes/LanMatchRadio.gd"

## One host and up to ten friends. `avatar` always points at the nearest of them.

class SquadAvatar extends Avatar:
	var peer := 0
	func apply_shot(damage: float, _explosive: bool = false) -> void:
		if peer != 0:
			net.take_hit.rpc_id(peer, damage)

var avatars := {}
var surrender_by := {}
var last_attacker := 0
var killed_id := 0

func _new_avatar() -> SquadAvatar:
	var body := SquadAvatar.new()
	body.net = self
	var capsule := CapsuleShape3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 1.0
	body.add_child(shape)
	var hands := Node3D.new()
	hands.name = "Hands"
	for side in [-0.6, 0.6]:
		var cube := BoxMesh.new()
		cube.size = Vector3(0.14, 0.7, 0.14)
		var arm := MeshInstance3D.new()
		arm.mesh = cube
		arm.position = Vector3(side, 2.0, 0)
		hands.add_child(arm)
	hands.visible = false
	body.add_child(hands)
	body.position = Vector3(0, -50, 0)
	add_child(body)
	return body

func _build_avatar() -> void:
	avatar = _new_avatar()
	arms = avatar.get_node("Hands")

func _avatar_for(id: int) -> SquadAvatar:
	if avatars.has(id):
		return avatars[id]
	var body: SquadAvatar = avatar if avatars.is_empty() else _new_avatar()
	body.peer = id
	avatars[id] = body
	var view := world.get_node_or_null("SoldierView")
	if view and view.ready_to_run and not body.has_meta("model"):
		var model: Node3D = view._soldier(Color(0.2, 0.25, 0.32))
		var weapon: Node3D = view._rifle()
		weapon.position = Vector3(0.12, 1.15, -0.32)
		model.add_child(weapon)
		body.add_child(model)
		body.set_meta("model", model)
	return body

@rpc("any_peer", "call_remote", "unreliable_ordered")
func move(pos: Vector3, yaw: float) -> void:
	if not ready_to_run:
		return
	var body := _avatar_for(multiplayer.get_remote_sender_id())
	body.global_position = pos
	body.rotation.y = yaw

func _physics_process(delta: float) -> void:
	var here := multiplayer.get_peers()
	for id in avatars.keys():
		if not id in here:
			avatars[id].position = Vector3(0, -50, 0)
			avatars[id].peer = 0
			avatars.erase(id)
			_say("A player left.")
	var best := INF
	for id in avatars:
		var distance: float = world.player.global_position.distance_to(avatars[id].global_position)
		if distance < best:
			best = distance
			avatar = avatars[id]
			arms = avatar.get_node("Hands")
			other_surrendered = surrender_by.get(id, false)
	super(delta)

@rpc("any_peer", "call_remote", "reliable")
func set_surrender(value: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	surrender_by[id] = value
	if ready_to_run and avatars.has(id):
		avatars[id].get_node("Hands").visible = value

@rpc("any_peer", "call_remote", "reliable")
func take_hit(damage: float) -> void:
	if not ready_to_run:
		return
	var was_alive: bool = world.player.limb_damage.health > 0.0
	super(damage)
	var id := multiplayer.get_remote_sender_id()
	if was_alive and world.player.limb_damage.health <= 0.0:
		last_attacker = id
		you_got_them.rpc_id(id)

## Only the player who made the kill gets the raid option.
@rpc("any_peer", "call_remote", "reliable")
func you_got_them() -> void:
	if ready_to_run:
		killed_id = multiplayer.get_remote_sender_id()
		raid_button.show()
		_say("You took them down.")

@rpc("any_peer", "call_remote", "reliable")
func i_died() -> void:
	var id := multiplayer.get_remote_sender_id()
	surrender_by.erase(id)
	if ready_to_run and avatars.has(id):
		avatars[id].get_node("Hands").visible = false
		other_cuffed = false
		dragging = false

@rpc("any_peer", "call_remote", "reliable")
func raid_home() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not ready_to_run or id != last_attacker:
		return
	last_attacker = 0
	cuffed = false
	surrendered = false
	var safehouse: Control = load("res://scripts/economy/SafehouseScreen.gd").new()
	var taken: int = safehouse.attempt_raid()
	safehouse.free()
	raid_result.rpc_id(id, taken)
	_say("Your wall cash was found!" if taken > 0 else "Your home was searched.")
