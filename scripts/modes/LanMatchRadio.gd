extends "res://scripts/modes/LanMatchJoin.gd"

## Eight radio channels, paid encryption and squelch.

const KEY_PRICE := 500

var channel := 1
var keyed := false
var their_channel := 1
var their_keyed := false
var state_timer := 0.0
var last_heard := 0

func _build_hud() -> void:
	super()
	var box := log_label.get_parent()
	var channel_button := _button(box, "CHANNEL 1", Callable())
	channel_button.pressed.connect(func() -> void:
		channel = channel % 8 + 1
		channel_button.text = "CHANNEL %d" % channel)
	var key_button := _button(box, "ENCRYPT $%d" % KEY_PRICE, Callable())
	key_button.pressed.connect(func() -> void:
		if keyed:
			return
		if StashManager.cash < KEY_PRICE:
			_say("Not enough cash to encrypt.")
			return
		StashManager.cash -= KEY_PRICE
		StashManager.save_stash()
		keyed = true
		key_button.text = "ENCRYPTED")

func _physics_process(delta: float) -> void:
	super(delta)
	state_timer -= delta
	if other_in and state_timer <= 0.0:
		state_timer = 0.5
		radio_state.rpc(channel, keyed)

@rpc("any_peer", "call_remote", "reliable")
func radio_state(their: int, encrypted: bool) -> void:
	their_channel = their
	their_keyed = encrypted

@rpc("any_peer", "call_remote", "unreliable")
func hear(data: PackedByteArray, rate: float, on_radio: bool) -> void:
	if not on_radio:
		super(data, rate, on_radio)
		return
	if their_channel != channel:
		return
	# Without your own key, an encrypted signal is only noise.
	if their_keyed and not keyed:
		for i in data.size():
			data[i] = int(randf_range(-50.0, 50.0)) & 0xFF
	if Time.get_ticks_msec() - last_heard > 500:
		_squelch()
	last_heard = Time.get_ticks_msec()
	super(data, rate, on_radio)

func _squelch() -> void:
	var data := PackedByteArray()
	data.resize(1800)
	for i in data.size():
		data[i] = int(randf_range(-70.0, 70.0)) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.data = data
	var click := AudioStreamPlayer.new()
	click.stream = wav
	add_child(click)
	click.finished.connect(click.queue_free)
	click.play()
