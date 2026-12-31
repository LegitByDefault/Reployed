class_name DeployedHudRuntimeBridge
extends Node

static func apply_graphics_preset(preset: String) -> void:
	var vp := Engine.get_main_loop().root.get_viewport() if Engine.get_main_loop() else null
	if vp == null:
		return
	match preset.to_lower():
		"low":
			vp.scaling_3d_scale = 0.65
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
		"high":
			vp.scaling_3d_scale = 1.0
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
		_:
			vp.scaling_3d_scale = 0.85
			RenderingServer.directional_shadow_atlas_set_size(2048, true)

static func compute_bearing_deg(from_pos: Vector3, forward_xz: Vector2, target_pos: Vector3) -> float:
	var to_target := Vector2(target_pos.x - from_pos.x, target_pos.z - from_pos.z)
	if to_target.length_squared() < 0.0001:
		return 0.0
	var fwd := forward_xz.normalized()
	var dir := to_target.normalized()
	return rad_to_deg(fwd.angle_to(dir))

static func toggle_log_overlay(tree: SceneTree) -> void:
	if tree == null:
		return
	var overlay := tree.root.find_child("DeployedLogOverlay", true, false)
	if overlay and overlay.has_method("toggle"):
		overlay.call("toggle")
