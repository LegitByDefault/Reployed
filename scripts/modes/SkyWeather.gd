extends Node3D

## In-game clock, sun and moon arcs, and weather.

const WEATHERS := ["Clear", "Rain", "Fog", "Storm"]
const SIGHT := {"Clear": 1.0, "Rain": 0.75, "Fog": 0.45, "Storm": 0.6}

var world: DeployedWorldController
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky: ProceduralSkyMaterial
var rain: CPUParticles3D
var rain_sound: AudioStreamPlayer
var clock: Label
var hour := 10.0
var day_minutes := 24.0
var weather := "Clear"
var tick := 0.0
var flash := 0.0
var next_strike := 8.0
var ready_to_run := false

func _ready() -> void:
	set_process(false)
	_setup.call_deferred()

func _setup() -> void:
	world = get_parent()
	hour = float(GameConfig.match_settings.get("start_hour", 10.0))
	day_minutes = float(GameConfig.match_settings.get("day_minutes", 24.0))
	var chosen := str(GameConfig.match_settings.get("weather", "Clear"))
	sun = world.get_node_or_null("Sun")
	if not sun:
		sun = DirectionalLight3D.new()
		add_child(sun)
	sun.shadow_enabled = true
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	add_child(moon)
	sky = ProceduralSkyMaterial.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var holder := WorldEnvironment.new()
	holder.environment = env
	add_child(holder)
	_build_rain()
	var layer := CanvasLayer.new()
	add_child(layer)
	clock = Label.new()
	clock.anchor_left = 0.5
	clock.anchor_right = 0.5
	clock.offset_left = 90.0
	clock.offset_top = 16.0
	layer.add_child(clock)
	_set_weather(chosen if chosen in WEATHERS else WEATHERS.pick_random())
	ready_to_run = true
	set_process(true)

func _build_rain() -> void:
	var drop := BoxMesh.new()
	drop.size = Vector3(0.012, 0.5, 0.012)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.7, 0.75, 0.85)
	drop.material = paint
	rain = CPUParticles3D.new()
	rain.mesh = drop
	rain.amount = 700
	rain.lifetime = 0.8
	rain.local_coords = false
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(18, 0.5, 18)
	rain.direction = Vector3.DOWN
	rain.spread = 3.0
	rain.initial_velocity_min = 16.0
	rain.initial_velocity_max = 20.0
	add_child(rain)
	var data := PackedByteArray()
	data.resize(22050)
	for i in data.size():
		data[i] = int(randf_range(-40.0, 40.0)) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = data.size()
	rain_sound = AudioStreamPlayer.new()
	rain_sound.stream = wav
	rain_sound.volume_db = -14.0
	add_child(rain_sound)

func _set_weather(value: String) -> void:
	weather = value
	var wet := value == "Rain" or value == "Storm"
	GameConfig.match_settings["rain"] = wet
	rain.emitting = wet
	if wet and not rain_sound.playing:
		rain_sound.play()
	elif not wet:
		rain_sound.stop()
	env.fog_enabled = value != "Clear"
	env.fog_density = 0.035 if value == "Fog" else 0.008

func _apply_light() -> void:
	# 06:00 rises, 12:00 overhead, 18:00 sets. The moon runs opposite.
	sun.rotation_degrees = Vector3(-(hour - 6.0) * 15.0, -30.0, 0.0)
	moon.rotation_degrees = Vector3(-(hour - 18.0) * 15.0, -30.0, 0.0)
	var day := clampf(sin((hour - 6.0) / 12.0 * PI) * 3.0, 0.0, 1.0)
	var dim := 1.0 if weather == "Clear" else 0.45
	sun.light_energy = day * 1.2 * dim + flash
	sun.visible = sun.light_energy > 0.01
	moon.light_energy = (1.0 - day) * 0.18 * dim
	var dusk := clampf(1.0 - absf(sin((hour - 6.0) / 12.0 * PI)) * 3.0, 0.0, 1.0)
	var top := Color(0.01, 0.02, 0.05).lerp(Color(0.25, 0.45, 0.75), day)
	var horizon := Color(0.03, 0.04, 0.08).lerp(Color(0.65, 0.72, 0.8), day).lerp(Color(0.95, 0.45, 0.15), dusk * 0.7)
	if weather != "Clear":
		var grey := Color(0.42, 0.44, 0.47) * (0.15 + 0.85 * day)
		top = top.lerp(grey, 0.75)
		horizon = horizon.lerp(grey, 0.75)
	sky.sky_top_color = top
	sky.sky_horizon_color = horizon
	sky.ground_horizon_color = horizon
	sky.ground_bottom_color = top * 0.4
	env.ambient_light_color = Color(0.1, 0.12, 0.2).lerp(Color(0.6, 0.62, 0.65), day) + Color.WHITE * flash * 0.5
	env.fog_light_color = horizon

func _process(delta: float) -> void:
	hour = fmod(hour + delta * 24.0 / (day_minutes * 60.0), 24.0)
	flash = maxf(0.0, flash - delta * 6.0)
	if weather == "Storm":
		next_strike -= delta
		if next_strike <= 0.0:
			next_strike = randf_range(7.0, 20.0)
			_lightning()
	rain.global_position = world.player.global_position + Vector3.UP * 12.0
	_apply_light()
	clock.text = "%02d:%02d  %s" % [int(hour), int(fmod(hour, 1.0) * 60.0), weather]
	tick -= delta
	if tick <= 0.0:
		tick = 1.0
		_update_sight()
		var net := world.get_node_or_null("Net")
		if multiplayer.is_server() and net and net.get("other_in") == true:
			sync_sky.rpc(hour, weather)

## Thunder arrives late: sound travels about 343 metres a second.
func _lightning() -> void:
	flash = 2.5
	var distance := randf_range(300.0, 1500.0)
	await get_tree().create_timer(distance / 343.0).timeout
	var thunder := AudioStreamPlayer.new()
	var data := PackedByteArray()
	data.resize(44100)
	var value := 0.0
	for i in data.size():
		if i % 40 == 0:
			value = randf_range(-127.0, 127.0)
		data[i] = int(value * (1.0 - float(i) / data.size())) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.data = data
	thunder.stream = wav
	thunder.volume_db = linear_to_db(clampf(400.0 / distance, 0.2, 1.0))
	add_child(thunder)
	thunder.finished.connect(thunder.queue_free)
	thunder.play()

func _update_sight() -> void:
	if DevAccess.camo:
		return
	var day := clampf(sin((hour - 6.0) / 12.0 * PI) * 3.0, 0.0, 1.0)
	var sight: float = 42.0 * lerpf(0.35, 1.0, day) * float(SIGHT[weather])
	for bot in world.find_children("*", "CharacterBody3D", true, false):
		if bot is DeployedBotController:
			bot.aggro_range = sight

@rpc("authority", "call_remote", "unreliable_ordered")
func sync_sky(host_hour: float, host_weather: String) -> void:
	if not ready_to_run:
		return
	hour = host_hour
	if host_weather != weather and host_weather in WEATHERS:
		_set_weather(host_weather)
