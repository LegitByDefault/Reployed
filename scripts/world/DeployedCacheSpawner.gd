class_name DeployedCacheSpawner
extends Node

signal caches_generated(spawned_caches: Array)

# Template cache archetypes matching the world design
const CACHE_TEMPLATES := [
	{
		"archetype": "creek_clamshell",
		"zone": "creek_bed",
		"container": "clamshell_case",
		"items": ["ir_scope", "battery_pack"],
		"rarity": "rare",
	},
	{
		"archetype": "hillside_sniper_hide",
		"zone": "ridge_edge",
		"container": "tarp_hide",
		"items": ["sniper_rifle", "high_power_scope", "tripod", "backpack_lg", "ghillie_suit"],
		"rarity": "epic",
	},
	{
		"archetype": "desk_drawer_pistol",
		"zone": "interior_hut",
		"container": "desk_drawer",
		"items": ["pistol_9mm", "mag_9mm"],
		"rarity": "common",
	},
	{
		"archetype": "locker_breach_kit",
		"zone": "bunker_locker",
		"container": "metal_locker",
		"items": ["backpack_md", "frag_grenade", "frag_grenade", "smoke_grenade", "radio_jammer"],
		"rarity": "rare",
	},
	{
		"archetype": "buried_field_cache",
		"zone": "field_edge",
		"container": "disturbed_soil_crate",
		"items": ["ak47", "ammo_762", "landmine", "camo_blanket"],
		"rarity": "rare",
	},
]

func generate_caches_for_seed(match_seed: int, count: int = 8) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed
	var spawned: Array = []

	for i in range(count):
		var tpl: Dictionary = CACHE_TEMPLATES[i % CACHE_TEMPLATES.size()].duplicate(true)
		tpl["id"] = "cache_%d_%d" % [match_seed, i]
		tpl["offset_xz"] = Vector2(rng.randf_range(-120.0, 120.0), rng.randf_range(-120.0, 120.0))
		tpl["looted"] = false
		spawned.append(tpl)

	caches_generated.emit(spawned)
	return spawned
