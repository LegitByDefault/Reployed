extends Node3D

## Two-player LAN match: movement, damage, chat, voice, surrender, drag, home raid.

class Avatar extends StaticBody3D:
	var net: Node
	func apply_shot(damage: float, _explosive: bool = false) -> void:
		net.take_hit.rpc(damage)

var world: DeployedWorldController
var avatar: Avatar
var arms: Node3D
var log_label: Label
var raid_button: Button
var capture: AudioEffectCapture
var near_voice: AudioStreamPlayer3D
var radio_voice: AudioStreamPlayer
var talking := false
var vox := false
var radio := false
var surrendered := false
var cuffed := false
var other_surrendered := false
var other_cuffed := false
var dragging := false
var died_sent := false
var extract_time := 0.0
var ready_to_run := false

func _ready() -> void:
	set_physics_process(false)
	_setup.call_deferred()

func _setup() -> void:
	if multiplayer.get_peers().is_empty():
		return
	world = get_parent()
	_build_avatar()
	_build_hud()
	_build_voice()
	if not multiplayer.is_server():
		world.player.global_position += Vector3(6, 0, 0)
		world.extraction_pad.extraction_completed.disconnect(world._on_extract_completed)
	ready_to_run = true
	set_physics_process(true)

func _build_avatar() -> void:
	avatar = Avatar.new()
	avatar.net = self
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1.0
	avatar.add_child(shape)
	var body := MeshInstance3D.new()
	body.mesh = CapsuleMesh.new()
	body.position.y = 1.0
	avatar.add_child(body)
	arms = Node3D.new()
	for side in [-0.6, 0.6]:
		var cube := BoxMesh.new()
		cube.size = Vector3(0.18, 0.9, 0.18)
		var arm := MeshInstance3D.new()
		arm.mesh = cube
		arm.position = Vector3(side, 2.0, 0)
		arms.add_child(arm)
	arms.visible = false
	avatar.add_child(arms)
	avatar.position = Vector3(0, -50, 0)
	add_child(avatar)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var box := VBoxContainer.new()
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.offset_left = -300.0
	box.offset_right = -20.0
	box.offset_top = 20.0
	layer.add_child(box)
	log_label = Label.new()
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(log_label)
	var chat := LineEdit.new()
	chat.placeholder_text = "Team chat"
	chat.text_submitted.connect(func(text: String) -> void:
		if text.strip_edges().to_lower() == "i surrender":
			_surrender()
		_say("You: " + text)
		receive_chat.rpc(text)
		chat.clear())
	box.add_child(chat)
	var talk := _button(box, "HOLD TO TALK", Callable())
	talk.button_down.connect(func() -> void: talking = true)
	talk.button_up.connect(func() -> void: talking = false)
	_button(box, "VOX on/off", func() -> void:
		vox = not vox
		_say("VOX %s" % ("on" if vox else "off")))
	_button(box, "RADIO / PROXIMITY", func() -> void:
		radio = not radio
		_say("Talking on %s" % ("radio" if radio else "proximity")))
	_button(box, "I SURRENDER", _surrender)
	_button(box, "ZIP TIE", func() -> void:
		if other_surrendered and _close():
			other_cuffed = true
			be_cuffed.rpc())
	_button(box, "DRAG / LET GO", func() -> void:
		dragging = not dragging and other_cuffed and _close())
	raid_button = _button(box, "RAID THEIR HOME", func() -> void:
		raid_button.hide()
		raid_home.rpc())
	raid_button.hide()

func _button(parent: Node, title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 52
	if action.is_valid():
		b.pressed.connect(action)
	parent.add_child(b)
	return b

func _build_voice() -> void:
	OS.request_permission("RECORD_AUDIO")
	var bus := AudioServer.get_bus_index("Mic")
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Mic")
		AudioServer.add_bus_effect(bus, AudioEffectCapture.new())
		AudioServer.set_bus_mute(bus, true)
	capture = AudioServer.get_bus_effect(bus, 0)
	var mic := AudioStreamPlayer.new()
	mic.stream = AudioStreamMicrophone.new()
	mic.bus = &"Mic"
	add_child(mic)
	mic.play()
	near_voice = AudioStreamPlayer3D.new()
	near_voice.max_distance = 30.0
	near_voice.position.y = 1.7
	avatar.add_child(near_voice)
	radio_voice = AudioStreamPlayer.new()
	add_child(radio_voice)

func _say(text: String) -> void:
	var lines := log_label.text.split("\n", false)
	lines.append(text)
	log_label.text = "\n".join(lines.slice(maxi(lines.size() - 5, 0)))

func _close() -> bool:
	return world.player.global_position.distance_to(avatar.global_position) < 3.0

func _surrender() -> void:
	if cuffed:
		return
	surrendered = not surrendered
	set_surrender.rpc(surrendered)
	_say("You raise your hands." if surrendered else "You lower your hands.")

func _physics_process(delta: float) -> void:
	if multiplayer.get_peers().is_empty():
		_say("Other player disconnected.")
		set_physics_process(false)
		avatar.queue_free()
		return
	var player := world.player
	move.rpc(player.global_position, player.rotation.y)
	if dragging:
		be_dragged.rpc(player.global_position + player.global_basis.z * 1.5)
	if player.limb_damage.health <= 0.0 and not died_sent:
		died_sent = true
		i_died.rpc()
	elif player.limb_damage.health > 0.0:
		died_sent = false
	_send_voice()
	if not multiplayer.is_server():
		var on_pad := player.global_position.distance_to(world.extraction_pad.global_position) < 5.0
		extract_time = extract_time + delta if on_pad else 0.0
		if extract_time >= world.extraction_pad.extract_duration_sec:
			world.finish_raid("EXTRACTED. +$850", 850)

func _send_voice() -> void:
	var frames := capture.get_buffer(capture.get_frames_available())
	if frames.is_empty() or not (talking or vox):
		return
	var data := PackedByteArray()
	var peak := 0.0
	for i in range(0, frames.size(), 4):
		var sample := clampf(frames[i].x, -1.0, 1.0)
		peak = maxf(peak, absf(sample))
		data.append(int(sample * 127.0) & 0xFF)
	if talking or peak > 0.05:
		hear.rpc(data, AudioServer.get_mix_rate() / 4.0, radio)

@rpc("any_peer", "call_remote", "unreliable")
func hear(data: PackedByteArray, rate: float, on_radio: bool) -> void:
	if not ready_to_run or not is_instance_valid(avatar):
		return
	var speaker: Node = radio_voice if on_radio else near_voice
	if not speaker.playing:
		var stream := AudioStreamGenerator.new()
		stream.mix_rate = rate
		stream.buffer_length = 0.5
		speaker.stream = stream
		speaker.play()
	var playback: AudioStreamGeneratorPlayback = speaker.get_stream_playback()
	for byte in data:
		var value := float(byte if byte < 128 else byte - 256) / 127.0
		playback.push_frame(Vector2(value, value))

@rpc("any_peer", "call_remote", "unreliable_ordered")
func move(pos: Vector3, yaw: float) -> void:
	if ready_to_run and is_instance_valid(avatar):
		avatar.global_position = pos
		avatar.rotation.y = yaw

@rpc("any_peer", "call_remote", "reliable")
func take_hit(damage: float) -> void:
	if ready_to_run:
		world.player.limb_damage.apply_hit("torso", damage, false)

@rpc("any_peer", "call_remote", "reliable")
func receive_chat(text: String) -> void:
	if ready_to_run:
		_say("Them: " + text.left(120))

@rpc("any_peer", "call_remote", "reliable")
func set_surrender(value: bool) -> void:
	if ready_to_run and is_instance_valid(avatar):
		other_surrendered = value
		arms.visible = value

@rpc("any_peer", "call_remote", "reliable")
func be_cuffed() -> void:
	if ready_to_run and surrendered:
		cuffed = true
		world.player.process_mode = Node.PROCESS_MODE_DISABLED
		_say("You are zip tied.")

@rpc("any_peer", "call_remote", "unreliable_ordered")
func be_dragged(pos: Vector3) -> void:
	if ready_to_run and cuffed:
		world.player.global_position = pos

@rpc("any_peer", "call_remote", "reliable")
func i_died() -> void:
	if ready_to_run:
		other_cuffed = false
		other_surrendered = false
		dragging = false
		arms.visible = false
		raid_button.show()
		_say("You took them down.")

@rpc("any_peer", "call_remote", "reliable")
func raid_home() -> void:
	if not ready_to_run:
		return
	cuffed = false
	surrendered = false
	var safehouse: Control = load("res://scripts/economy/SafehouseScreen.gd").new()
	var taken: int = safehouse.attempt_raid()
	safehouse.free()
	raid_result.rpc(taken)
	_say("Your wall cash was found!" if taken > 0 else "Your home was searched.")

@rpc("any_peer", "call_remote", "reliable")
func raid_result(amount: int) -> void:
	if ready_to_run:
		StashManager.cash += maxi(amount, 0)
		StashManager.save_stash()
		_say("Raid: found $%d" % amount if amount > 0 else "Raid: nothing found.")
