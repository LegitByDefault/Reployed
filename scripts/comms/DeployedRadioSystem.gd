class_name DeployedRadioSystem
extends Node

enum RadioTier {
	BASIC_FRS,    # ~1/3 range, no encryption
	HT_GMRS,      # 3x range, encryption-capable, occupies left hand on PTT
	MANPACK,      # Long range, uses backpack slots, frees both hands (shoulder mic)
	BASE_MOBILE,  # Longest range, stationary, requires vehicle/battery power wire
}

const CHANNEL_COUNT := 8
const PAIR_DISTANCE_M := 0.9144 # 3 feet
const PAIR_DURATION_SEC := 3.0
const PAIR_DOT_THRESHOLD := 0.5 # Players roughly facing each other

signal ptt_state_changed(is_transmitting: bool, anim_mode: String)
signal radio_audio_cue(cue_name: String) # "ptt_start_chht", "ptt_tail", "pair_tick", "pair_done", "key_rotated"
signal channel_changed(channel_index: int)
signal encryption_state_changed(channel_index: int, is_encrypted: bool)
signal pair_progress(progress_0_to_1: float)
signal transmission_received(sender_id: int, channel_index: int, is_garbled: bool, tier: int)

@export var current_tier: RadioTier = RadioTier.BASIC_FRS
@export var active_channel: int = 0
@export var is_power_wired: bool = false
@export var has_external_feedline: bool = false
@export var team_id: int = 0

var encryption_paid_for_match: bool = false
var active_encryption_key: String = "" # Empty = unencrypted / no key
var channel_encryption_enabled: Array[bool] = [false, false, false, false, false, false, false, false]

var _is_transmitting: bool = false
var _pairing_timer: float = 0.0
var _pairing_target: Node3D = null

func can_encrypt() -> bool:
	return current_tier != RadioTier.BASIC_FRS

func get_effective_range_meters() -> float:
	match current_tier:
		RadioTier.BASIC_FRS:
			return 180.0
		RadioTier.HT_GMRS:
			return 540.0
		RadioTier.MANPACK:
			return 1200.0
		RadioTier.BASE_MOBILE:
			if not is_power_wired:
				return 0.0
			return 2800.0 if has_external_feedline else 1800.0
	return 180.0

func get_ptt_animation_mode() -> String:
	match current_tier:
		RadioTier.BASIC_FRS, RadioTier.HT_GMRS:
			return "left_hand_ht"
		RadioTier.MANPACK:
			return "shoulder_speaker_mic"
		RadioTier.BASE_MOBILE:
			return "handheld_mic" if has_external_feedline else "desk_fixed_mic"
	return "left_hand_ht"

func set_channel(index: int) -> void:
	active_channel = clampi(index, 0, CHANNEL_COUNT - 1)
	channel_changed.emit(active_channel)

func enable_channel_encryption(index: int, enable: bool) -> bool:
	if not can_encrypt() or not encryption_paid_for_match or active_encryption_key.is_empty():
		return false
	var ch := clampi(index, 0, CHANNEL_COUNT - 1)
	channel_encryption_enabled[ch] = enable
	encryption_state_changed.emit(ch, enable)
	return true

func press_ptt() -> void:
	if current_tier == RadioTier.BASE_MOBILE and not is_power_wired:
		radio_audio_cue.emit("no_power_click")
		return
	if _is_transmitting:
		return
	_is_transmitting = true
	radio_audio_cue.emit("ptt_start_chht")
	ptt_state_changed.emit(true, get_ptt_animation_mode())

func release_ptt() -> void:
	if not _is_transmitting:
		return
	_is_transmitting = false
	radio_audio_cue.emit("ptt_tail")
	ptt_state_changed.emit(false, get_ptt_animation_mode())

func evaluate_incoming(sender_id: int, sender_channel: int, sender_tier: int, sender_key: String, sender_encrypted: bool, distance_m: float) -> void:
	if sender_channel != active_channel:
		return
	if distance_m > maxf(get_effective_range_meters(), 180.0):
		return
	var is_garbled := false
	if sender_encrypted:
		if not can_encrypt() or not encryption_paid_for_match or active_encryption_key != sender_key:
			is_garbled = true
	transmission_received.emit(sender_id, sender_channel, is_garbled, sender_tier)

func rotate_team_key_via_keypad(new_key_code: String) -> void:
	if new_key_code.length() < 4:
		return
	active_encryption_key = new_key_code
	encryption_paid_for_match = true
	radio_audio_cue.emit("key_rotated")

func update_radio_pairing(delta: float, self_actor: Node3D, candidate_actor: Node3D, candidate_radio: DeployedRadioSystem, wants_pair: bool) -> void:
	if not wants_pair or self_actor == null or candidate_actor == null or candidate_radio == null:
		_reset_pairing()
		return
	var dist := self_actor.global_position.distance_to(candidate_actor.global_position)
	if dist > PAIR_DISTANCE_M:
		_reset_pairing()
		return
	var to_candidate := (candidate_actor.global_position - self_actor.global_position).normalized()
	var self_forward := -self_actor.global_transform.basis.z.normalized()
	var cand_forward := -candidate_actor.global_transform.basis.z.normalized()
	if self_forward.dot(to_candidate) < PAIR_DOT_THRESHOLD or cand_forward.dot(-to_candidate) < PAIR_DOT_THRESHOLD:
		_reset_pairing()
		return

	_pairing_target = candidate_actor
	_pairing_timer += delta
	pair_progress.emit(clampf(_pairing_timer / PAIR_DURATION_SEC, 0.0, 1.0))

	if _pairing_timer >= PAIR_DURATION_SEC:
		if not active_encryption_key.is_empty() and candidate_radio.can_encrypt():
			candidate_radio.active_encryption_key = active_encryption_key
			candidate_radio.encryption_paid_for_match = true
			radio_audio_cue.emit("pair_done")
		_reset_pairing()

func _reset_pairing() -> void:
	if _pairing_timer > 0.0:
		_pairing_timer = 0.0
		_pairing_target = null
		pair_progress.emit(0.0)
