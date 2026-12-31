class_name DeployedOpticsAndLaserSystem
extends Node

signal optic_changed(optic_id: String, category_name: String, zoom_level: float)
signal ads_state_changed(raised: bool, pip_active: bool, zoom_level: float)
signal ir_laser_toggled(enabled: bool, visible_to_viewer: bool)
signal vision_mode_changed(mode_name: String)

enum OpticCategory {
	IRON,
	RED_DOT,
	PISTOL_OPTIC,
	REFLEX,
	PIP_SCOPE_BDC,
	PIP_SCOPE_NVG,
	PIP_SCOPE_IR
}

enum VisionMode {
	NAKED_EYE,
	NVG,
	IR_THERMAL
}

@export var pip_viewport: SubViewport
@export var pip_camera: Camera3D
@export var weapon_pivot: Node3D
@export var scope_lens_mesh: MeshInstance3D
@export var ir_beam_mesh: MeshInstance3D
@export var ir_dot_marker: Node3D

@export var ads_raise_speed := 12.0
@export var raised_offset := Vector3(0.0, 0.06, -0.14)
@export var hip_offset := Vector3.ZERO
@export var base_fov := 75.0
@export var low_power_pip_fallback := false
@export var gravity_accel := 9.81

var _optics_catalog: Dictionary = {
	"optic_iron": {
		"category": OpticCategory.IRON,
		"zoom_min": 1.0,
		"zoom_max": 1.15,
		"pip": false,
		"bdc_mils": [],
		"night_capable": false
	},
	"optic_red_dot": {
		"category": OpticCategory.RED_DOT,
		"zoom_min": 1.0,
		"zoom_max": 1.25,
		"pip": false,
		"bdc_mils": [],
		"night_capable": false
	},
	"optic_pistol_dot": {
		"category": OpticCategory.PISTOL_OPTIC,
		"zoom_min": 1.0,
		"zoom_max": 1.1,
		"pip": false,
		"bdc_mils": [],
		"night_capable": false
	},
	"optic_reflex": {
		"category": OpticCategory.REFLEX,
		"zoom_min": 1.0,
		"zoom_max": 1.35,
		"pip": false,
		"bdc_mils": [],
		"night_capable": false
	},
	"optic_lpvo_1_6_bdc": {
		"category": OpticCategory.PIP_SCOPE_BDC,
		"zoom_min": 1.5,
		"zoom_max": 6.0,
		"pip": true,
		"bdc_mils": [1.0, 2.2, 3.8, 5.7, 8.0],
		"night_capable": false
	},
	"optic_scope_4_12_nvg": {
		"category": OpticCategory.PIP_SCOPE_NVG,
		"zoom_min": 4.0,
		"zoom_max": 12.0,
		"pip": true,
		"bdc_mils": [1.5, 3.0, 4.9, 7.2, 10.0],
		"night_capable": true
	},
	"optic_scope_ir": {
		"category": OpticCategory.PIP_SCOPE_IR,
		"zoom_min": 2.0,
		"zoom_max": 8.0,
		"pip": true,
		"bdc_mils": [1.2, 2.6, 4.4],
		"night_capable": true
	}
}

var _current_optic_id := "optic_iron"
var _current_zoom := 1.0
var _is_raised := false
var _ads_blend := 0.0
var _vision_mode: VisionMode = VisionMode.NAKED_EYE
var _ir_laser_enabled := false
var _has_nvg_or_ir_gear := false


func _ready() -> void:
	set_process(true)
	equip_optic(_current_optic_id)
	set_vision_mode(VisionMode.NAKED_EYE, false)
	set_ir_laser_enabled(false)


func set_has_nvg_or_ir_gear(has_gear: bool) -> void:
	_has_nvg_or_ir_gear = has_gear
	if not has_gear and _vision_mode != VisionMode.NAKED_EYE:
		set_vision_mode(VisionMode.NAKED_EYE, false)


func equip_optic(optic_id: String) -> void:
	if not _optics_catalog.has(optic_id):
		return
	_current_optic_id = optic_id
	var spec: Dictionary = _optics_catalog[optic_id]
	_current_zoom = clampf(_current_zoom, float(spec["zoom_min"]), float(spec["zoom_max"]))
	_sync_pip_viewport_state()
	emit_signal("optic_changed", optic_id, _category_name(int(spec["category"])), _current_zoom)


func set_raised(raised: bool) -> void:
	if _is_raised == raised:
		return
	_is_raised = raised
	_sync_pip_viewport_state()
	emit_signal("ads_state_changed", _is_raised, _is_pip_active(), _current_zoom)


func adjust_zoom(delta_zoom: float) -> float:
	var spec: Dictionary = _optics_catalog.get(_current_optic_id, _optics_catalog["optic_iron"])
	_current_zoom = clampf(_current_zoom + delta_zoom, float(spec["zoom_min"]), float(spec["zoom_max"]))
	_sync_pip_viewport_state()
	emit_signal("optic_changed", _current_optic_id, _category_name(int(spec["category"])), _current_zoom)
	return _current_zoom


func set_vision_mode(mode: VisionMode, has_gear_override: bool = true) -> void:
	if mode != VisionMode.NAKED_EYE and not (_has_nvg_or_ir_gear and has_gear_override):
		mode = VisionMode.NAKED_EYE
	_vision_mode = mode
	_sync_ir_laser_visibility()
	_sync_pip_viewport_state()
	emit_signal("vision_mode_changed", _vision_name(_vision_mode))


func set_ir_laser_enabled(enabled: bool) -> void:
	_ir_laser_enabled = enabled
	_sync_ir_laser_visibility()


func update_ir_laser_raycast(origin: Vector3, direction: Vector3, max_range: float = 250.0) -> void:
	if not _ir_laser_enabled:
		_hide_ir_visuals()
		return
	var world := get_world_3d()
	if world == null or world.direct_space_state == null:
		return
	var dir := direction.normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range)
	var hit := world.direct_space_state.intersect_ray(query)
	var end_pos := origin + dir * max_range if hit.is_empty() else (hit["position"] as Vector3)

	if is_instance_valid(ir_dot_marker):
		ir_dot_marker.global_position = end_pos
	if is_instance_valid(ir_beam_mesh):
		var mid := (origin + end_pos) * 0.5
		ir_beam_mesh.global_position = mid
		if origin.distance_to(end_pos) > 0.05:
			ir_beam_mesh.look_at(end_pos, Vector3.UP)
	_sync_ir_laser_visibility()


func compute_bdc_holdover_mils(target_distance_m: float, muzzle_velocity_mps: float, zero_distance_m: float = 100.0) -> Dictionary:
	var v := maxf(120.0, muzzle_velocity_mps)
	var t_target := target_distance_m / v
	var t_zero := zero_distance_m / v
	var drop_target_m := 0.5 * gravity_accel * t_target * t_target
	var drop_zero_m := 0.5 * gravity_accel * t_zero * t_zero
	var delta_drop_m := drop_target_m - drop_zero_m
	var hold_mils := (delta_drop_m / maxf(1.0, target_distance_m)) * 1000.0

	var spec: Dictionary = _optics_catalog.get(_current_optic_id, {})
	var dots: Array = spec.get("bdc_mils", [])
	var closest_dot := 0.0
	var best_diff := INF
	for d in dots:
		var diff := absf(float(d) - hold_mils)
		if diff < best_diff:
			best_diff = diff
			closest_dot = float(d)

	return {
		"hold_mils": hold_mils,
		"recommended_bdc_dot_mils": closest_dot,
		"delta_drop_m": delta_drop_m
	}


func get_hud_reticle_state() -> Dictionary:
	var spec: Dictionary = _optics_catalog.get(_current_optic_id, _optics_catalog["optic_iron"])
	return {
		"optic_id": _current_optic_id,
		"category": _category_name(int(spec["category"])),
		"raised": _is_raised,
		"pip_active": _is_pip_active(),
		"zoom": _current_zoom,
		"bdc_mils": spec.get("bdc_mils", []),
		"vision_mode": _vision_name(_vision_mode)
	}


func _process(delta: float) -> void:
	var target_blend := 1.0 if _is_raised else 0.0
	_ads_blend = move_toward(_ads_blend, target_blend, ads_raise_speed * delta)

	if is_instance_valid(weapon_pivot):
		weapon_pivot.position = hip_offset.lerp(raised_offset, _ads_blend)

	if is_instance_valid(pip_camera) and _is_pip_active():
		pip_camera.fov = clampf(base_fov / _current_zoom, 4.0, base_fov)


func _is_pip_active() -> bool:
	if not _is_raised or low_power_pip_fallback:
		return false
	var spec: Dictionary = _optics_catalog.get(_current_optic_id, {})
	return bool(spec.get("pip", false))


func _sync_pip_viewport_state() -> void:
	var active := _is_pip_active()
	if is_instance_valid(pip_viewport):
		pip_viewport.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
		)
	if is_instance_valid(scope_lens_mesh):
		var spec: Dictionary = _optics_catalog.get(_current_optic_id, {})
		scope_lens_mesh.visible = bool(spec.get("pip", false)) and _ads_blend > 0.15


func _sync_ir_laser_visibility() -> void:
	var visible_to_viewer := _ir_laser_enabled and _vision_mode != VisionMode.NAKED_EYE
	if visible_to_viewer:
		if is_instance_valid(ir_beam_mesh):
			ir_beam_mesh.visible = true
		if is_instance_valid(ir_dot_marker):
			ir_dot_marker.visible = true
	else:
		_hide_ir_visuals()
	emit_signal("ir_laser_toggled", _ir_laser_enabled, visible_to_viewer)


func _hide_ir_visuals() -> void:
	if is_instance_valid(ir_beam_mesh):
		ir_beam_mesh.visible = false
	if is_instance_valid(ir_dot_marker):
		ir_dot_marker.visible = false


func _category_name(cat: int) -> String:
	match cat:
		OpticCategory.RED_DOT:
			return "RED_DOT"
		OpticCategory.PISTOL_OPTIC:
			return "PISTOL_OPTIC"
		OpticCategory.REFLEX:
			return "REFLEX"
		OpticCategory.PIP_SCOPE_BDC:
			return "PIP_SCOPE_BDC"
		OpticCategory.PIP_SCOPE_NVG:
			return "PIP_SCOPE_NVG"
		OpticCategory.PIP_SCOPE_IR:
			return "PIP_SCOPE_IR"
		_:
			return "IRON"


func _vision_name(mode: VisionMode) -> String:
	match mode:
		VisionMode.NVG:
			return "NVG"
		VisionMode.IR_THERMAL:
			return "IR_THERMAL"
		_:
			return "NAKED_EYE"
