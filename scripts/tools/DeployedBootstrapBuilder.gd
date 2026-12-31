@tool
class_name DeployedBootstrapBuilder
extends RefCounted

const FILES := {
	"scripts/core/DeployedGraphicsConfig.gd": """class_name DeployedGraphicsConfig
extends Node

enum QualityPreset { BALANCED_ANDROID, HIGH_TACTICAL, ULTRA_PREVIEW }

var preset: QualityPreset = QualityPreset.HIGH_TACTICAL
var shadow_atlas_size: int = 4096
var volumetric_fog: bool = true
var ssao_enabled: bool = true
var sdfgi_enabled: bool = false
var resolution_scale: float = 1.0

func apply_to_viewport(viewport: Viewport, world_env: WorldEnvironment = null, sun: DirectionalLight3D = null) -> void:
	if viewport:
		viewport.scaling_3d_scale = resolution_scale
		viewport.positional_shadow_atlas_size = shadow_atlas_size
	if sun:
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 180.0
	if world_env and world_env.environment:
		var env := world_env.environment
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.ssao_enabled = ssao_enabled
		env.sdfgi_enabled = sdfgi_enabled
		env.volumetric_fog_enabled = volumetric_fog
		env.volumetric_fog_density = 0.012
		env.glow_enabled = true
		env.glow_intensity = 0.35

func set_preset(new_preset: QualityPreset) -> void:
	preset = new_preset
	match preset:
		QualityPreset.BALANCED_ANDROID:
			shadow_atlas_size = 2048
			volumetric_fog = false
			ssao_enabled = false
			sdfgi_enabled = false
			resolution_scale = 0.85
		QualityPreset.HIGH_TACTICAL:
			shadow_atlas_size = 4096
			volumetric_fog = true
			ssao_enabled = true
			sdfgi_enabled = false
			resolution_scale = 1.0
		QualityPreset.ULTRA_PREVIEW:
			shadow_atlas_size = 8192
			volumetric_fog = true
			ssao_enabled = true
			sdfgi_enabled = true
			resolution_scale = 1.15
""",

	"scripts/comms/DeployedMicPipeline.gd": """class_name DeployedMicPipeline
extends Node

signal mic_level_changed(rms_db: float, transmitting: bool)

@export var bus_name: String = "MicCapture"
@export var tx_threshold_db: float = -38.0

var mic_player: AudioStreamPlayer
var capture_effect: AudioEffectCapture
var is_recording: bool = false
var push_to_talk_held: bool = false

func _ready() -> void:
	_ensure_bus()
	mic_player = AudioStreamPlayer.new()
	mic_player.stream = AudioStreamMicrophone.new()
	mic_player.bus = bus_name
	add_child(mic_player)

func _ensure_bus() -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_mute(idx, true)
	var has_capture := false
	for i in range(AudioServer.get_bus_effect_count(idx)):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectCapture:
			capture_effect = AudioServer.get_bus_effect(idx, i)
			has_capture = true
			break
	if not has_capture:
		capture_effect = AudioEffectCapture.new()
		AudioServer.add_bus_effect(idx, capture_effect)

func set_transmitting(active: bool, can_transmit_comms: bool) -> void:
	push_to_talk_held = active and can_transmit_comms
	var idx := AudioServer.get_bus_index(bus_name)
	if idx != -1:
		AudioServer.set_bus_mute(idx, not push_to_talk_held)
	if push_to_talk_held and not is_recording:
		mic_player.play()
		is_recording = true
	elif not push_to_talk_held and is_recording:
		mic_player.stop()
		is_recording = false
	emit_signal("mic_level_changed", 0.0 if push_to_talk_held else -80.0, push_to_talk_held)

func pop_pcm_chunk(max_frames: int = 1024) -> PackedVector2Array:
	if not capture_effect or not push_to_talk_held:
		return PackedVector2Array()
	var avail := capture_effect.get_frames_available()
	if avail <= 0:
		return PackedVector2Array()
	return capture_effect.get_buffer(mini(avail, max_frames))
""",

	"scripts/world/DeployedFortificationSystem.gd": """class_name DeployedFortificationSystem
extends Node3D

enum DigType { FOXHOLE, TRENCH_SEGMENT, BUNKER_BERM }

@export var shovel_stamina_cost: float = 22.0
@export var max_works_per_match: int = 48

var stamina: float = 100.0
var stamina_regen_per_sec: float = 14.0
var placed_works: Array[Node3D] = []

signal work_excavated(dig_type: DigType, pos: Vector3)

func _process(delta: float) -> void:
	stamina = minf(100.0, stamina + stamina_regen_per_sec * delta)

func excavate(world_pos: Vector3, yaw: float, dig_type: DigType = DigType.FOXHOLE) -> Node3D:
	if placed_works.size() >= max_works_per_match or stamina < shovel_stamina_cost:
		return null
	stamina -= shovel_stamina_cost

	var root := Node3D.new()
	root.global_position = Vector3(world_pos.x, 0.0, world_pos.z)
	root.rotation.y = yaw

	var parapet := StaticBody3D.new()
	var mesh_inst := MeshInstance3D.new()
	var shape_inst := CollisionShape3D.new()

	var box := BoxMesh.new()
	var shape := BoxShape3D.new()
	match dig_type:
		DigType.FOXHOLE:
			box.size = Vector3(2.8, 0.95, 0.75)
		DigType.TRENCH_SEGMENT:
			box.size = Vector3(5.5, 1.1, 0.85)
		DigType.BUNKER_BERM:
			box.size = Vector3(4.2, 1.45, 1.3)
	shape.size = box.size

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.27, 0.22, 0.16)
	mat.roughness = 0.95
	box.material = mat

	mesh_inst.mesh = box
	mesh_inst.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	shape_inst.shape = shape
	shape_inst.position = mesh_inst.position

	parapet.add_child(mesh_inst)
	parapet.add_child(shape_inst)
	root.add_child(parapet)
	add_child(root)
	placed_works.append(root)
	emit_signal("work_excavated", dig_type, root.global_position)
	return root
""",

	"scripts/world/DeployedStructureBuilder.gd": """class_name DeployedStructureBuilder
extends Node3D

func build_compound_layout() -> void:
	_build_hut("Hut_North", Vector3(-18, 0, -24), Color(0.36, 0.27, 0.19))
	_build_hut("Hut_East", Vector3(32, 0, -14), Color(0.32, 0.25, 0.18))
	_build_bunker("Bunker_Command", Vector3(0, 0, -68))
	_build_radio_tower("Relay_Tower", Vector3(14, 0, -64))

func _build_hut(node_name: String, origin: Vector3, wood_color: Color) -> void:
	var hut := Node3D.new()
	hut.name = node_name
	hut.position = origin

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = wood_color
	wall_mat.roughness = 0.9

	var floor_box := _make_box(Vector3(7.0, 0.3, 6.0), Vector3(0, 0.15, 0), wall_mat)
	var back_wall := _make_box(Vector3(7.0, 2.8, 0.35), Vector3(0, 1.55, -2.85), wall_mat)
	var left_wall := _make_box(Vector3(0.35, 2.8, 6.0), Vector3(-3.35, 1.55, 0), wall_mat)
	var right_wall := _make_box(Vector3(0.35, 2.8, 4.0), Vector3(3.35, 1.55, -1.0), wall_mat)
	var roof := _make_box(Vector3(7.8, 0.35, 6.8), Vector3(0, 3.1, 0), wall_mat)

	# Interior details: bunk, crate, lantern light
	var prop_mat := StandardMaterial3D.new()
	prop_mat.albedo_color = Color(0.22, 0.25, 0.2)
	var bunk := _make_box(Vector3(2.1, 0.7, 1.0), Vector3(-2.0, 0.65, -1.9), prop_mat)
	var crate := _make_box(Vector3(1.1, 0.9, 1.1), Vector3(1.9, 0.75, -1.7), prop_mat)
	var lantern := OmniLight3D.new()
	lantern.position = Vector3(0, 2.4, 0)
	lantern.light_color = Color(1.0, 0.72, 0.42)
	lantern.light_energy = 2.4
	lantern.omni_range = 9.0

	for n in [floor_box, back_wall, left_wall, right_wall, roof, bunk, crate, lantern]:
		hut.add_child(n)
	add_child(hut)

func _build_bunker(node_name: String, origin: Vector3) -> void:
	var bunker := Node3D.new()
	bunker.name = node_name
	bunker.position = origin

	var conc := StandardMaterial3D.new()
	conc.albedo_color = Color(0.28, 0.30, 0.31)
	conc.roughness = 0.88

	var slab := _make_box(Vector3(12.0, 0.6, 10.0), Vector3(0, 0.3, 0), conc)
	var roof := _make_box(Vector3(12.8, 1.2, 10.8), Vector3(0, 3.8, 0), conc)
	var rear := _make_box(Vector3(12.0, 3.2, 0.9), Vector3(0, 1.9, -4.5), conc)
	var rack := _make_box(Vector3(3.2, 1.8, 0.7), Vector3(-3.8, 1.5, -3.6), conc)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2.8, 0)
	light.light_color = Color(0.75, 0.9, 0.85)
	light.light_energy = 1.8

	for n in [slab, roof, rear, rack, light]:
		bunker.add_child(n)
	add_child(bunker)

func _build_radio_tower(node_name: String, origin: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.48, 0.5)
	mat.metallic = 0.7
	mat.roughness = 0.4
	var mast := _make_box(Vector3(1.1, 18.0, 1.1), origin + Vector3(0, 9.0, 0), mat)
	add_child(mast)

func _make_box(size: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(mi)
	body.add_child(cs)
	return body
""",

	"scripts/ui/DeployedConfigScreen.gd": """class_name DeployedConfigScreen
extends Control

@onready var role_label: Label = $Panel/VBox/RoleLabel
@onready var quality_option: OptionButton = $Panel/VBox/QualityRow/QualityOption
@onready var fov_slider: HSlider = $Panel/VBox/FovRow/FovSlider
@onready var ptt_toggle: CheckButton = $Panel/VBox/PttToggle
@onready var host_box: VBoxContainer = $Panel/VBox/HostBox
@onready var dev_box: VBoxContainer = $Panel/VBox/DevBox
@onready var status_label: Label = $Panel/VBox/StatusLabel

func _ready() -> void:
	quality_option.clear()
	quality_option.add_item("Balanced Android", 0)
	quality_option.add_item("High Tactical", 1)
	quality_option.add_item("Ultra Preview", 2)
	quality_option.select(1)
	_refresh_permissions()

func _refresh_permissions() -> void:
	var role_name: String = GameConfig.Role.keys()[GameConfig.local_role]
	role_label.text = "Active Role: %s" % role_name
	host_box.visible = GameConfig.can_edit_host_settings()
	dev_box.visible = GameConfig.can_edit_dev_settings()

func _on_quality_selected(idx: int) -> void:
	var gfx := get_node_or_null("/root/GraphicsConfig")
	if gfx and gfx.has_method("set_preset"):
		gfx.set_preset(idx)
	status_label.text = "Graphics preset updated."

func _on_zone_toggled(pressed: bool) -> void:
	if GameConfig.can_edit_host_settings():
		GameConfig.match_settings["zone_enabled"] = pressed

func _on_gore_toggled(pressed: bool) -> void:
	if GameConfig.can_edit_dev_settings():
		GameConfig.dev_settings["limb_dismemberment_enabled"] = pressed

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
"""
}

static func generate_all() -> void:
	for rel_path in FILES.keys():
		var full_path := "res://%s" % rel_path
		var dir_path := full_path.get_base_dir()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
		var file := FileAccess.open(full_path, FileAccess.WRITE)
		if file:
			file.store_string(FILES[rel_path])
			file.close()
