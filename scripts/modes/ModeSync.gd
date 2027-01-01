extends Node3D

## Co-op missions for two. The host referees; the friend's actions and progress are sent across.

var world: DeployedWorldController
var mode := ""
var hostage_mode: Node
var director: Node
var friend_leads := false
var finished_sent := false
var send_timer := 0.0
var watch_time := 0.0
var ready_to_run := false

func _ready() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		# Same seed on both phones, so random trees land in the same places.
		seed(4242)
	set_physics_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	mode = str(GameConfig.match_settings.get("mode", "Solo Raid"))
	if not multiplayer.multiplayer_peer is ENetMultiplayerPeer or mode == "Solo Raid":
		return
	# One frame later every mission piece has been built.
	await get_tree().process_frame
	for child in world.get_children():
		if child.get("hostage") != null:
			hostage_mode = child
	director = world.get_node_or_null("ModeDirector")
	if not multiplayer.is_server():
		_become_follower()
	ready_to_run = true
	set_physics_process(true)

## The friend's phone shows the mission but leaves the decisions to the host.
func _become_follower() -> void:
	world.extraction_pad.extract_duration_sec = 1000000.0
	for node in [hostage_mode, director]:
		if not node:
			continue
		node.set_physics_process(false)
		for button in node.find_children("*", "Button", true, false):
			for link in button.pressed.get_connections():
				button.pressed.disconnect(link["callable"])
			button.pressed.connect(_ask.bind(button.text))

func _ask(action: String) -> void:
	var aim := Vector3.INF
	if action == "VC":
		var cam: Camera3D = world.player.camera
		var from := cam.global_position
		var query := PhysicsRayQueryParameters3D.create(from, from - cam.global_transform.basis.z * 80.0)
		query.exclude = [world.player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		aim = hit.get("position", Vector3.INF)
	act.rpc_id(1, action, aim)

func _friend() -> Node3D:
	var net := world.get_node_or_null("Net")
	return net.avatar if net and net.get("other_in") == true else null

@rpc("any_peer", "call_remote", "reliable")
func act(action: String, aim: Vector3) -> void:
	if not ready_to_run or not multiplayer.is_server():
		return
	var friend := _friend()
	if not friend:
		return
	if action == "POP SMOKE":
		if director and director.smoke_left < 0.0 and friend.global_position.distance_to(world.extraction_pad.global_position) < 10.0:
			director.smoke_left = 20.0
		return
	if not hostage_mode or hostage_mode.done:
		return
	var body: Node3D = hostage_mode.hostage
	var near := friend.global_position.distance_to(body.global_position) < 2.8
	match action:
		"UNTIE / PUSH":
			if near:
				hostage_mode.tied = false
				if hostage_mode.blindfold.visible:
					var push: Vector3 = body.global_position - friend.global_position
					push.y = 0.0
					hostage_mode.target = body.global_position + push.normalized() * 2.0
					hostage_mode.ordered = true
		"REMOVE BLINDFOLD":
			if near:
				hostage_mode.blindfold.visible = false
		"VC":
			if not hostage_mode.tied and not hostage_mode.blindfold.visible:
				friend_leads = aim == Vector3.INF or aim.distance_to(body.global_position) < 1.5
				hostage_mode.ordered = true
				hostage_mode.following = false
				hostage_mode.target = body.global_position if friend_leads else aim
		"SILENCE HOSTAGE":
			if near:
				hostage_mode._win("Hostage silenced.")

## Lets the friend's position count toward the objectives.
func _referee(friend: Node3D, delta: float) -> void:
	var pad: Vector3 = world.extraction_pad.global_position
	var at := friend.global_position
	if hostage_mode and not hostage_mode.done:
		var body: Node3D = hostage_mode.hostage
		if friend_leads:
			if not hostage_mode.ordered:
				friend_leads = false
			elif at.distance_to(body.global_position) > 1.6:
				hostage_mode.target = at
			else:
				hostage_mode.target = body.global_position
		if at.distance_to(hostage_mode.HOUSE) < 20.0 and world.player.global_position.distance_to(hostage_mode.HOUSE) >= 20.0:
			hostage_mode.alarm_left -= delta
		if body.global_position.distance_to(pad) < 5.0 and at.distance_to(pad) < 8.0:
			hostage_mode._finish("Hostage rescued! +$1500", 1500)
	elif director and mode == "Intel Recovery":
		for i in range(director.points.size() - 1, -1, -1):
			if at.distance_to(director.points[i]) < 3.0:
				director.points.remove_at(i)
		if director.points.is_empty() and at.distance_to(pad) < 6.0:
			var reward := 2000 if director.alarm else 50000
			world.finish_raid("Intel recovered. +$%d" % reward, reward)
	elif director and mode == "Base Recon":
		if director.points.is_empty() and at.distance_to(pad) < 6.0:
			var reward := 800 if director.alarm else 2500
			world.finish_raid("Recon complete. +$%d" % reward, reward)

## The friend can observe recon targets too.
func _spot(delta: float) -> void:
	var cam: Camera3D = world.player.camera
	var forward := -cam.global_transform.basis.z
	var watching := -1
	for i in director.points.size():
		var to: Vector3 = director.points[i] - cam.global_position
		if to.length() < 120.0 and forward.angle_to(to) < 0.1:
			watching = i
	watch_time = watch_time + delta if watching >= 0 else 0.0
	if watch_time >= 3.0:
		watch_time = 0.0
		observed.rpc_id(1, director.points[watching])
		director.points.remove_at(watching)

@rpc("any_peer", "call_remote", "reliable")
func observed(point: Vector3) -> void:
	if ready_to_run and director:
		director.points.erase(point)

func _physics_process(delta: float) -> void:
	var friend := _friend()
	if not multiplayer.is_server():
		if friend and mode == "Base Recon" and director:
			_spot(delta)
		return
	if not friend:
		return
	if world._raid_over:
		if not finished_sent:
			finished_sent = true
			finish.rpc(world.hud_label.text)
		return
	_referee(friend, delta)
	send_timer -= delta
	if send_timer <= 0.0:
		send_timer = 0.1
		var source: Node = hostage_mode if hostage_mode else director
		var text: String = source.label.text if source and source.label else ""
		if hostage_mode:
			state.rpc(text, hostage_mode.hostage.global_position, hostage_mode.blindfold.visible)
		else:
			state.rpc(text, Vector3.INF, false)

@rpc("authority", "call_remote", "unreliable_ordered")
func state(text: String, hostage_at: Vector3, masked: bool) -> void:
	if not ready_to_run:
		return
	var source: Node = hostage_mode if hostage_mode else director
	if source and source.label:
		source.label.text = text
	if hostage_mode and hostage_at != Vector3.INF:
		hostage_mode.hostage.global_position = hostage_at
		hostage_mode.blindfold.visible = masked

## Both phones end together and both are paid.
@rpc("authority", "call_remote", "reliable")
func finish(text: String) -> void:
	if ready_to_run:
		var reward := int(text.get_slice("+$", 1)) if "+$" in text else 0
		world.finish_raid(text, reward)
