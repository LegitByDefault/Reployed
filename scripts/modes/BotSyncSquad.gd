extends "res://scripts/modes/BotSync.gd"

## Bots watch every friend, and damage only the one they shoot.

func _hunt_friend(bot: Node, net: Node, delta: float) -> void:
	for peer in net.avatars:
		var body: Node3D = net.avatars[peer]
		var key := "%d:%d" % [bot.get_meta("sync_id"), peer]
		var to: Vector3 = body.global_position - bot.global_position
		var visible_now := false
		if to.length() < bot.aggro_range:
			to.y = 0.0
			if bot.alerted or (-bot.global_basis.z).angle_to(to) < deg_to_rad(60.0):
				var query := PhysicsRayQueryParameters3D.create(bot.global_position + Vector3.UP * 1.4, body.global_position + Vector3.UP * 1.1)
				query.exclude = [bot.get_rid()]
				visible_now = get_world_3d().direct_space_state.intersect_ray(query).get("collider") == body
		seen[key] = float(seen.get(key, 0.0)) + delta if visible_now else 0.0
		if seen[key] < 0.8:
			continue
		bot.alerted = true
		bot._lead = body.global_position
		bot._has_lead = true
		cooldown[key] = float(cooldown.get(key, 0.0)) - delta
		if cooldown[key] <= 0.0:
			cooldown[key] = bot.fire_interval
			bot._gun.play()
			if randf() < 0.6:
				net.take_hit.rpc_id(peer, bot.shot_damage)
