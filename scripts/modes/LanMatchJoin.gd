extends "res://scripts/modes/LanMatch.gd"

## Lets either player be in the map alone until the other arrives.

var other_in := false
var hello_timer := 0.0

func _setup() -> void:
	if not multiplayer.multiplayer_peer is ENetMultiplayerPeer:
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

@rpc("any_peer", "call_remote", "reliable")
func hello(wants_reply: bool) -> void:
	if not ready_to_run:
		return
	if not other_in:
		other_in = true
		_say("The other player is in.")
	if wants_reply:
		hello.rpc(false)

func _physics_process(delta: float) -> void:
	if multiplayer.get_peers().is_empty():
		other_in = false
	if not other_in:
		avatar.position = Vector3(0, -50, 0)
		capture.clear_buffer()
		# Keep knocking: whichever phone loads second may miss the first hello.
		hello_timer -= delta
		if hello_timer <= 0.0 and not multiplayer.get_peers().is_empty():
			hello_timer = 1.0
			hello.rpc(true)
		return
	super(delta)
