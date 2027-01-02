extends Node3D

## Night vision, infrared, and bullet impact sounds including helmet hits.

const SHADER := """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform int mode = 1;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	float edge = 1.0 - smoothstep(0.35, 0.75, distance(SCREEN_UV, vec2(0.5)));
	float grain = fract(sin(dot(SCREEN_UV + fract(TIME), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	if (mode == 1) {
		float g = pow(lum, 0.45) * 1.3 + grain * 0.14;
		COLOR = vec4(vec3(g * 0.15, g, g * 0.18) * edge, 1.0);
	} else {
		bool hot = c.r > 0.45 && c.b > 0.45 && c.g < 0.3;
		float v = hot ? 1.0 : lum * 0.35 + grain * 0.05;
		COLOR = vec4(vec3(v), 1.0);
	}
}"""

var world: DeployedWorldController
var overlay: ColorRect
var paint: ShaderMaterial
var hot := StandardMaterial3D.new()
var nvg_button: Button
var ir_button: Button
var mode := 0
var sounds := {}
var helmets_hit := {}
var friend_helmets := {}
var timer := 0.0
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	var under := CanvasLayer.new()
	under.layer = 0
	add_child(under)
	var shader := Shader.new()
	shader.code = SHADER
	paint = ShaderMaterial.new()
	paint.shader = shader
	overlay = ColorRect.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.material = paint
	overlay.visible = false
	under.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Warm bodies are painted a marker colour that the infrared filter turns white.
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(1, 0, 1)
	hot.disable_fog = true
	var layer := CanvasLayer.new()
	add_child(layer)
	nvg_button = _button(layer, "NVG", -680.0, 1)
	ir_button = _button(layer, "IR", -552.0, 2)
	nvg_button.visible = _owns("nvg")
	ir_button.visible = _owns("thermal")
	sounds = {
		"tink": _tone(0.35, [3100.0, 4700.0], 14.0, 0.0), "chap": _tone(0.09, [320.0], 45.0, 0.8),
		"ping": _tone(0.18, [1900.0], 25.0, 0.3), "thunk": _tone(0.1, [180.0], 35.0, 0.4),
		"dirt": _tone(0.12, [90.0], 30.0, 0.9), "flesh": _tone(0.1, [120.0], 40.0, 0.5),
	}
	world.player.weapon_controller.shot_fired.connect(_on_shot)
	ready_to_run = true
	set_process(true)

func _owns(id: String) -> bool:
	return DevAccess.dev_on or StashManager.stash_items.any(func(item: Variant) -> bool: return item.get("id") == id)

func _button(layer: CanvasLayer, title: String, x: float, wanted: int) -> Button:
	var b := Button.new()
	b.text = title
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = x
	b.offset_top = 64.0
	b.custom_minimum_size = Vector2(120, 56)
	b.pressed.connect(func() -> void: _set_mode(0 if mode == wanted else wanted))
	layer.add_child(b)
	return b

func _set_mode(value: int) -> void:
	mode = value
	overlay.visible = value != 0
	paint.set_shader_parameter("mode", value)
	if value != 2:
		for body in _bodies():
			for mesh in body.find_children("*", "MeshInstance3D", true, false):
				if mesh.material_override == hot:
					mesh.material_override = null

func _bodies() -> Array[Node]:
	var found: Array[Node] = []
	for node in world.find_children("*", "CollisionObject3D", true, false):
		if node is DeployedBotController or node.get("peer") != null or node.get("sync") != null:
			found.append(node)
	return found

func _tone(seconds: float, pitches: Array, decay: float, noise: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(int(22050 * seconds))
	for i in data.size():
		var t := float(i) / 22050.0
		var value := 0.0
		for pitch in pitches:
			value += sin(TAU * float(pitch) * t)
		value = lerpf(value / pitches.size(), randf_range(-1.0, 1.0), noise)
		data[i] = int(value * exp(-decay * t) * 120.0) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.data = data
	return wav

func _play(kind: String, at: Vector3) -> void:
	var speaker := AudioStreamPlayer3D.new()
	speaker.stream = sounds[kind]
	speaker.unit_size = 14.0
	speaker.max_distance = 120.0
	add_child(speaker)
	speaker.global_position = at
	speaker.finished.connect(speaker.queue_free)
	speaker.play()

func _linked() -> bool:
	var net := world.get_node_or_null("Net")
	return net != null and net.get("other_in") == true

func _impact(kind: String, at: Vector3) -> void:
	_play(kind, at)
	if _linked():
		hear_impact.rpc(kind, at)

@rpc("any_peer", "call_remote", "unreliable")
func hear_impact(kind: String, at: Vector3) -> void:
	if ready_to_run and sounds.has(kind):
		_play(kind, at)

@rpc("any_peer", "call_remote", "reliable")
func my_helmet(kind: String) -> void:
	friend_helmets[multiplayer.get_remote_sender_id()] = kind

func _on_shot(point: Vector3, _zone: String) -> void:
	var from: Vector3 = world.player.camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, point + (point - from).normalized() * 0.2)
	query.exclude = [world.player.get_rid()]
	var collider: Object = get_world_3d().direct_space_state.intersect_ray(query).get("collider")
	if not collider:
		return
	var person: bool = collider is DeployedBotController or collider.get("peer") != null or collider.get("sync") != null
	if not person:
		var surface: String = collider.get_meta("material", "soil")
		_impact("ping" if surface in ["rock", "concrete", "steel", "block"] else ("thunk" if surface in ["wood", "tree", "drywall"] else "dirt"), point)
		return
	if point.y - collider.global_position.y < 1.55:
		_impact("flesh", point)
		return
	# Head hit. The helmet takes the first one; after that it hurts double.
	var key: int = collider.get_instance_id()
	var helmet := "tink" if key % 2 == 0 else "chap"
	if collider.get("peer") != null:
		helmet = friend_helmets.get(collider.peer, "")
	if helmet == "" or helmets_hit.has(key):
		_impact("flesh", point)
		if collider.has_method("apply_shot"):
			collider.apply_shot(world.player.weapon_controller.damage, false)
	else:
		helmets_hit[key] = true
		_impact(helmet, point)

func _process(delta: float) -> void:
	timer -= delta
	if timer > 0.0:
		return
	timer = 0.5
	if mode == 2:
		for body in _bodies():
			for mesh in body.find_children("*", "MeshInstance3D", true, false):
				if not mesh.material_override:
					mesh.material_override = hot
	if _linked():
		my_helmet.rpc("chap" if _owns("helmet_kevlar") else ("tink" if _owns("helmet") else ""))
