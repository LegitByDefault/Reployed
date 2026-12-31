class_name DeployedTouchHud
extends Control

signal action_triggered(action_name: String) # "fire", "ads", "peek_left", "peek_right", "ptt_down", "ptt_up", "context_action", "map_toggle", "help_toggle"

@export var grenade_gravity: float = 9.81

var context_prompt: String = ""
var help_entries: Array[Dictionary] = [
	{ "title": "Radio & Encryption", "body": "Basic FRS cannot encrypt. HT/Manpack/Base support 8 channels + paid match encryption. Face a teammate within 3 ft for 3s to pair keys." },
	{ "title": "Base/Mobile Power", "body": "Place Base/Mobile radios near a vehicle or battery and wire them together. Add a feedline to run an external antenna." },
	{ "title": "Offline Offers", "body": "Post buy/sell/trade offers while disconnected. Joining a LAN host syncs them to all players automatically." },
	{ "title": "Mines & Digging", "body": "Foxholes, trenches, and buried landmines leave disturbed soil decals as a visible tell." },
	{ "title": "Proximity Voice", "body": "Speaking louder into your mic increases your in-game voice radius so teammates and enemies can hear you yell." },
]

func set_context_action(prompt: String) -> void:
	context_prompt = prompt

func compute_grenade_arc_points(origin: Vector3, initial_velocity: Vector3, steps: int = 24, dt: float = 0.08) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var pos := origin
	var vel := initial_velocity
	for _i in range(steps):
		pts.append(pos)
		vel.y -= grenade_gravity * dt
		pos += vel * dt
	return pts

func register_help_entry(title: String, body: String) -> void:
	for i in range(help_entries.size()):
		if help_entries[i]["title"] == title:
			help_entries[i]["body"] = body
			return
	help_entries.append({ "title": title, "body": body })
