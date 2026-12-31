extends Node

enum Role { PLAYER = 0, HOST = 1, DEV = 2 }

const DEV_NAME := "Ragnarok"
const ABOUT_TEXT := "Deployed — Grounded tactical Wi-Fi battleground.\nDeveloper: Ragnarok\nNo gimmicks. Earn it, loot it, keep it."
const HELP_TEXT := """
• PREGAME: Open-mic enabled so everyone can coordinate gear before dropping.
• STASH & STORE: Gear is persistent on your device. Lose it in battle, it's gone. Win or extract, you keep what you carry.
• VEHICLES: Non-drivable wrecks—salvage batteries, wiring, and parts for cash or upgrades.
• IN-MATCH COMMS: Radio-only (requires an equipped radio tuned to the same channel).
• LIMB DAMAGE: Repeated knee hits weaken then cripple movement; heavy trauma can sever limbs.
"""

var local_role: Role = Role.PLAYER
var dev_pin_hash: String = "RAGNAROK_LOCAL" # Replace with SHA256 check in release

# HOST-CONFIGURABLE MATCH SETTINGS
var match_settings := {
    "max_players": 12,          # Host + up to 11 joiners
    "bot_count": 4,             # Fill empty slots or play solo vs bots
    "match_duration_sec": 1200, # 20 minutes
    "respawn_delay_sec": 30,    # Respawn from new plane after death
    "zone_enabled": true,       # Can be completely disabled
    "zone_shrink_speed": 1.0,
    "zone_damage_per_sec": 4.0,
    "friendly_fire": false,
    "salvage_spawn_rate": 1.0,
    "open_mic_pregame": true,
    "radio_only_in_match": true
}

# DEV-ONLY TUNABLES (Ragnarok tier)
var dev_settings := {
    "debug_hitboxes": false,
    "debug_network_stats": false,
    "limb_dismemberment_enabled": true,
    "dismember_damage_threshold": 65.0,
    "knee_cripple_hits": 2,
    "global_damage_mult": 1.0
}

func unlock_dev_mode(input_code: String) -> bool:
    if input_code == dev_pin_hash:
        local_role = Role.DEV
        return true
    return false

func can_edit_host_settings() -> bool:
    return local_role >= Role.HOST

func can_edit_dev_settings() -> bool:
    return local_role == Role.DEV
