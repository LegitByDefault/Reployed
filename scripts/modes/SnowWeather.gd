extends "res://scripts/modes/SkyWeather.gd"

## Adds snowfall and snow cover to the weather.

var snow: CPUParticles3D
var white: StandardMaterial3D

func _setup() -> void:
	super()
	var chosen := str(GameConfig.match_settings.get("weather", "Clear"))
	if chosen == "Snow" or (chosen == "Random" and randf() < 0.2):
		_set_weather("Snow")

func _build_snow() -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var flake := BoxMesh.new()
	flake.size = Vector3.ONE * 0.05
	flake.material = paint
	snow = CPUParticles3D.new()
	snow.mesh = flake
	snow.amount = 900
	snow.lifetime = 6.0
	snow.preprocess = 6.0
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(20, 1, 20)
	snow.direction = Vector3.DOWN
	snow.spread = 20.0
	snow.gravity = Vector3(0.4, -0.5, 0.2)
	snow.initial_velocity_min = 1.0
	snow.initial_velocity_max = 2.0
	add_child(snow)
	white = StandardMaterial3D.new()
	white.albedo_color = Color(0.9, 0.92, 0.96)

## Whiten the ground while it snows.
func _cover_ground(on: bool) -> void:
	for mesh in world.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh is BoxMesh and mesh.mesh.size.x > 500.0:
			mesh.material_override = white if on else null

func _set_weather(value: String) -> void:
	super(value)
	if not snow:
		_build_snow()
	var snowing := value == "Snow"
	snow.emitting = snowing
	snow.visible = snowing
	_cover_ground(snowing)
	if snowing:
		env.fog_density = 0.015

func _process(delta: float) -> void:
	super(delta)
	snow.global_position = world.player.global_position + Vector3.UP * 8.0

func _update_sight() -> void:
	if weather != "Snow":
		super()
		return
	if DevAccess.camo:
		return
	for bot in world.find_children("*", "CharacterBody3D", true, false):
		if bot is DeployedBotController:
			bot.aggro_range = 26.0

@rpc("authority", "call_remote", "unreliable_ordered")
func sync_sky(host_hour: float, host_weather: String) -> void:
	if not ready_to_run:
		return
	hour = host_hour
	if host_weather != weather and (host_weather in WEATHERS or host_weather == "Snow"):
		_set_weather(host_weather)
