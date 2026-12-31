const PROFILE_SAVE_PATH := "user://deployed_profile.save"
const PROFILE_SCHEMA_VERSION := 1

var _banked_cash := 0
var _persistent_cache_stacks: Dictionary = {}
var _extracted_this_raid := false


func load_persistent_profile() -> void:
	if not FileAccess.file_exists(PROFILE_SAVE_PATH):
		_banked_cash = 0
		_persistent_cache_stacks = {}
		save_persistent_profile()
		return

	var file := FileAccess.open(PROFILE_SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("BattlefieldMain: Could not open %s" % PROFILE_SAVE_PATH)
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("BattlefieldMain: Invalid profile JSON; starting fresh.")
		return

	var data: Dictionary = parsed
	if int(data.get("version", 0)) != PROFILE_SCHEMA_VERSION:
		return

	_banked_cash = maxi(0, int(data.get("banked_cash", 0)))
	var raw_cache: Variant = data.get("cache_stacks", {})
	_persistent_cache_stacks = raw_cache.duplicate(true) if typeof(raw_cache) == TYPE_DICTIONARY else {}


func save_persistent_profile() -> bool:
	var payload := {
		"version": PROFILE_SCHEMA_VERSION,
		"banked_cash": maxi(0, _banked_cash),
		"cache_stacks": _persistent_cache_stacks.duplicate(true),
		"updated_unix": Time.get_unix_time_from_system()
	}
	var tmp_path := PROFILE_SAVE_PATH + ".tmp"
	var out := FileAccess.open(tmp_path, FileAccess.WRITE)
	if out == null:
		push_error("BattlefieldMain: Failed writing temp profile %s" % tmp_path)
		return false
	out.store_string(JSON.stringify(payload, "\t"))
	out.close()

	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	if dir.file_exists("deployed_profile.save"):
		dir.remove("deployed_profile.save")
	return dir.rename("deployed_profile.save.tmp", "deployed_profile.save") == OK


func handle_player_extraction(peer_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		rpc_id(1, "rpc_server_request_extraction")
		return
	_finalize_extraction_authority(peer_id)


@rpc("any_peer", "call_local", "reliable")
func rpc_server_request_extraction() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_finalize_extraction_authority(sender_id)


func _finalize_extraction_authority(peer_id: int) -> void:
	if peer_id != local_peer_id:
		return
	if _extracted_this_raid:
		return
	_extracted_this_raid = true

	var banked_this_run := maxi(0, _match_cash)
	_banked_cash += banked_this_run

	for item_id in _active_backpack.keys():
		var qty := int(_active_backpack[item_id])
		if qty > 0:
			_persistent_cache_stacks[item_id] = int(_persistent_cache_stacks.get(item_id, 0)) + qty

	_match_cash = 0
	_active_backpack.clear()
	save_persistent_profile()

	if is_instance_valid(loadout_ui):
		loadout_ui.set_inventory_state(_persistent_cache_stacks, {}, _active_loadout)

	emit_signal("match_cash_changed", 0)
	emit_signal("player_extracted", peer_id, banked_this_run)


func handle_player_kia(peer_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		rpc_id(1, "rpc_server_report_kia")
		return
	_finalize_kia_authority(peer_id)


@rpc("any_peer", "call_local", "reliable")
func rpc_server_report_kia() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_finalize_kia_authority(sender_id)


func _finalize_kia_authority(peer_id: int) -> void:
	if peer_id != local_peer_id:
		return

	# Wipe active raid kit and unbanked suitcase/match cash; keep banked_cash & stash.
	_match_cash = 0
	_active_loadout.clear()
	_active_backpack.clear()
	_extracted_this_raid = false

	if is_instance_valid(optics_system):
		optics_system.set_has_nvg_or_ir_gear(false)
		optics_system.set_ir_laser_enabled(false)
		optics_system.set_raised(false)

	if is_instance_valid(comms_system):
		comms_system.on_mic_button_released(peer_id)

	save_persistent_profile()

	if is_instance_valid(loadout_ui):
		var default_kit := LoadoutCatalog.get_default_starting_loadout()
		loadout_ui.set_inventory_state(_persistent_cache_stacks, {}, default_kit)

	emit_signal("match_cash_changed", 0)
	emit_signal("player_kia", peer_id)
