class_name TacticalBot
extends CharacterBody3D
## Server-authoritative infantry AI. On clients the same node acts as an
## interpolated proxy driven by host snapshots.

var main = null
var actor_id := ""
var display_name := "BOT"
var team := 0
var class_id := "rifleman"
var bot_index := 0
var is_proxy := false
var alive := true
var hp := 100.0
var max_hp := 100.0
var kills := 0
var deaths := 0
var captures := 0
var score := 0
var weapon_id := "v_carbine"
var weapon_spec: Dictionary = {}
var ammo := 30
var reload_timer := 0.0
var fire_timer := 0.0
var burst_left := 0
var burst_cooldown := 0.0
var target_actor = null
var target_visible := false
var target_check_timer := 0.0
var objective_index := 2
var objective_pos := Vector3.ZERO
var think_timer := 0.0
var strafe_dir := 1.0
var strafe_timer := 0.0
var aim_yaw := 0.0
var aim_pitch := 0.0
var desired_yaw := 0.0
var desired_pitch := 0.0
var walk_phase := 0.0
var move_speed := 0.0
var spawn_protect := 2.0
var respawn_at := 0.0
var suppression := 0.0
var last_damage_time := -100.0
var _moving := false
var _stuck_timer := 0.0
var _last_pos := Vector3.ZERO
var _avoid_timer := 0.0
var _avoid_yaw_offset := 0.0
var _accuracy := 1.0
var _burst_base := 4
var _preferred_range := 26.0
var _proxy_target_pos := Vector3.ZERO
var _proxy_target_yaw := 0.0
var _proxy_speed := 0.0
var _rng := RandomNumberGenerator.new()
var visual: Node3D
var weapon_mount: Node3D
var head_node: Node3D
var legs_node: Node3D
var torso_node: Node3D
var _built := false
var _laser_timer := 0.0
var _last_attacker_id := ""
var _last_attacker_name := ""
var _last_attacker_team := -1
var _last_weapon := ""
var _last_headshot := false
var last_attack_time := -100.0
var _left_base := false


func setup(p_actor_id: String, p_name: String, p_team: int, p_class: String, p_index: int, p_is_proxy: bool = false, spawn_pos: Vector3 = Vector3.ZERO, spawn_yaw: float = 0.0) -> void:
	actor_id = p_actor_id
	display_name = p_name
	team = p_team
	class_id = p_class
	bot_index = p_index
	is_proxy = p_is_proxy
	_rng.seed = 9001 + p_index * 313 + p_team * 137
	_accuracy = 0.85 + _rng.randf() * 0.55
	var loadout := GameData.loadout_for(class_id, team)
	weapon_id = loadout["weapons"][0]
	weapon_spec = GameData.WEAPONS[weapon_id]
	ammo = int(weapon_spec["mag"])
	match class_id:
		"support":
			_burst_base = 9
			_preferred_range = 30.0
		"marksman":
			_burst_base = 1
			_preferred_range = 55.0
		"medic":
			_burst_base = 4
			_preferred_range = 22.0
		"leader":
			_burst_base = 3
			_preferred_range = 24.0
		_:
			_burst_base = 4
			_preferred_range = 27.0
	_build_visual()
	position = spawn_pos
	aim_yaw = spawn_yaw
	desired_yaw = spawn_yaw
	rotation.y = spawn_yaw
	alive = true
	hp = max_hp
	spawn_protect = 2.0
	respawn_at = 0.0
	burst_left = 0
	burst_cooldown = _rng.randf_range(0.2, 0.9)
	strafe_dir = 1.0 if _rng.randf() > 0.5 else -1.0
	strafe_timer = _rng.randf_range(0.8, 1.8)
	_last_pos = spawn_pos
	_proxy_target_pos = spawn_pos
	_proxy_target_yaw = spawn_yaw
	_proxy_speed = 0.0
	_left_base = false


func _build_visual() -> void:
	if _built:
		return
	_built = true
	collision_layer = 2
	collision_mask = (1 | 4) if not is_proxy else 0
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.5
	max_slides = 4
	add_to_group("actors")
	add_to_group("bots")
	add_to_group("team_%d" % team)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	var cs := CollisionShape3D.new()
	cs.shape = capsule
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	visual = ModelFactory.build_actor_model(team, class_id, "stand")
	add_child(visual)
	weapon_mount = visual.get_node_or_null("WeaponMount")
	head_node = visual.get_node_or_null("Head")
	legs_node = visual.get_node_or_null("Legs")
	torso_node = visual.get_node_or_null("Torso")


func get_center_position() -> Vector3:
	return global_position + Vector3(0, 1.15, 0)


func get_head_position() -> Vector3:
	return global_position + Vector3(0, 1.58, 0)


func get_eye_position() -> Vector3:
	return global_position + Vector3(0, 1.52, 0)


func get_muzzle_position() -> Vector3:
	var dir := Vector3(-sin(aim_yaw), 0.0, -cos(aim_yaw))
	return global_position + Vector3(0, 1.28, 0) + dir * 0.72 + Vector3(0, sin(aim_pitch) * 0.8, 0)


func get_team() -> int:
	return team


func _physics_process(delta: float) -> void:
	if not _built:
		return
	if is_proxy:
		_process_proxy(delta)
		return
	if not alive:
		if main != null and main.is_simulation_authority() and main.match_elapsed >= respawn_at and main.match_running:
			main.request_bot_respawn(self)
		return
	spawn_protect = maxf(0.0, spawn_protect - delta)
	suppression = maxf(0.0, suppression - delta * 0.5)
	reload_timer = maxf(0.0, reload_timer - delta)
	fire_timer = maxf(0.0, fire_timer - delta)
	burst_cooldown = maxf(0.0, burst_cooldown - delta)
	think_timer -= delta
	target_check_timer -= delta
	strafe_timer -= delta
	_avoid_timer -= delta
	_last_pos = global_position
	if target_check_timer <= 0.0:
		target_check_timer = _rng.randf_range(0.28, 0.46)
		_acquire_target()
	if think_timer <= 0.0:
		think_timer = _rng.randf_range(1.8, 3.0)
		_choose_objective()
	var moving := false
	var wish_dir := Vector3.ZERO
	var speed := 0.0
	var dist_target := 9999.0
	if target_actor != null and is_instance_valid(target_actor) and target_visible:
		dist_target = global_position.distance_to(target_actor.global_position)
		var to_target: Vector3 = target_actor.get_center_position() - get_eye_position()
		# Slight random aim offset keeps bursts from being laser-accurate.
		var aim_error := Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf_range(-0.18, 0.18), _rng.randf_range(-0.25, 0.25))
		var flat_dir := Vector3(to_target.x, 0, to_target.z)
		if flat_dir.length() > 0.1:
			desired_yaw = atan2(-flat_dir.x, -flat_dir.z)
		desired_pitch = atan2(to_target.y + aim_error.y, maxf(flat_dir.length(), 1.0))
		# Footwork: hold near preferred range, strafe, and keep spacing.
		var fwd := Vector3(-sin(aim_yaw), 0, -cos(aim_yaw))
		var right := Vector3(cos(aim_yaw), 0, -sin(aim_yaw))
		if strafe_timer <= 0.0:
			strafe_timer = _rng.randf_range(0.9, 2.3)
			if _rng.randf() < 0.45:
				strafe_dir *= -1.0
		var radial := 0.0
		if dist_target > _preferred_range + 7.0:
			radial = 1.0
		elif dist_target < _preferred_range - 8.0:
			radial = -0.8
		else:
			radial = sin(Time.get_ticks_msec() * 0.0012 + bot_index) * 0.35
		wish_dir = (fwd * radial + right * strafe_dir * 0.85).normalized()
		speed = 2.5 if class_id == "support" else 3.0
		moving = true
		_update_shooting(delta, dist_target)
	else:
		burst_left = 0
		var dest := objective_pos
		# Funnel bots through the base gate before they navigate to an objective.
		# Direct steering into the perimeter wall used to trap whole sections.
		if not _left_base:
			var gate_in := Vector3(0.0, 0.0, 111.5 if team == 0 else -111.5)
			var gate_out := Vector3(0.0, 0.0, 100.0 if team == 0 else -100.0)
			var at_gate_in := Vector2(global_position.x, global_position.z).distance_to(Vector2(gate_in.x, gate_in.z)) < 2.6
			var past_threshold := (global_position.z < 110.5) if team == 0 else (global_position.z > -110.5)
			if at_gate_in or past_threshold:
				dest = gate_out
				var outside := (global_position.z < 103.5) if team == 0 else (global_position.z > -103.5)
				if outside:
					_left_base = true
					dest = objective_pos
			else:
				dest = gate_in
		var to_dest := dest - global_position
		to_dest.y = 0.0
		var dlen := to_dest.length()
		if dlen > 2.6:
			wish_dir = to_dest / dlen
			# If an obstacle is directly ahead, slide around it with alternating offsets.
			if _avoid_timer > 0.0:
				wish_dir = wish_dir.rotated(Vector3.UP, _avoid_yaw_offset)
			elif _path_blocked(wish_dir):
				_avoid_timer = _rng.randf_range(0.9, 1.6)
				_avoid_yaw_offset = (1.0 if _rng.randf() > 0.5 else -1.0) * _rng.randf_range(1.05, 1.75)
				strafe_dir *= -1.0
			var near_goal := dlen < 16.0
			speed = 3.9 if not near_goal else 3.05
			if class_id == "support":
				speed *= 0.9
			if class_id == "marksman":
				speed *= 0.95
			moving = true
			desired_yaw = atan2(-wish_dir.x, -wish_dir.z)
			desired_pitch = lerpf(desired_pitch, -0.03, clampf(2.0 * delta, 0.0, 1.0))
	var turn_speed := 5.5 if target_visible else 7.0
	aim_yaw = lerp_angle(aim_yaw, desired_yaw, clampf(turn_speed * delta, 0.0, 1.0))
	aim_pitch = lerpf(aim_pitch, desired_pitch, clampf(5.0 * delta, 0.0, 1.0))
	rotation.y = aim_yaw
	# Locomotion
	if moving:
		velocity.x = move_toward(velocity.x, wish_dir.x * speed, 14.0 * delta)
		velocity.z = move_toward(velocity.z, wish_dir.z * speed, 14.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	elif velocity.y < 0.0:
		velocity.y = -0.4
	move_and_slide()
	global_position.x = clampf(global_position.x, -154.0, 154.0)
	global_position.z = clampf(global_position.z, -154.0, 154.0)
	# Stuck recovery
	var actual_speed := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length() / maxf(delta, 0.001)
	move_speed = actual_speed
	if moving and target_actor == null and wish_dir.length() > 0.1 and actual_speed < 0.35:
		_stuck_timer += delta
		if _stuck_timer > 0.8:
			_stuck_timer = 0.0
			_avoid_timer = 1.3
			_avoid_yaw_offset = (1.0 if _rng.randf() > 0.5 else -1.0) * _rng.randf_range(1.2, 2.0)
			if is_on_floor():
				velocity.y = 4.6
	else:
		_stuck_timer = maxf(0.0, _stuck_timer - delta)
	_animate(delta, moving)


func _path_blocked(dir: Vector3) -> bool:
	var from := global_position + Vector3(0, 0.95, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * 2.4, 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	return true


func _choose_objective() -> void:
	if main == null:
		return
	var best_index := objective_index
	var best_score := 1e9
	var any_enemy_point := false
	for i in range(main.points.size()):
		var p: Dictionary = main.points[i]
		var owner: int = p["owner"]
		if owner != team:
			any_enemy_point = true
	var all_owned := not any_enemy_point
	for i in range(main.points.size()):
		var p: Dictionary = main.points[i]
		var pos: Vector3 = p["world_pos"]
		var owner: int = p["owner"]
		var contested: bool = p["contested"]
		var sc := global_position.distance_to(pos)
		if owner == team:
			sc += 75.0
			if contested:
				sc -= 55.0
			if all_owned:
				sc -= 80.0
		else:
			# Different bots fan out over the available attack objectives.
			sc += absf(float(i - (bot_index % 5))) * 9.0
			if owner == -1:
				sc -= 6.0
		sc += _rng.randf_range(0.0, 14.0)
		if sc < best_score:
			best_score = sc
			best_index = i
	objective_index = best_index
	var point_pos: Vector3 = main.points[best_index]["world_pos"]
	var ang := float(bot_index) * 2.399963 + float(best_index) * 0.7
	var radius := 6.0 + float(bot_index % 4) * 2.5
	if best_index == 0:
		radius = 8.0 + float(bot_index % 3) * 3.0
	var dest := point_pos + Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
	dest.y = WorldBuilder.height_at(dest.x, dest.z)
	objective_pos = dest


func _acquire_target() -> void:
	target_actor = null
	target_visible = false
	if main == null:
		return
	var candidates: Array = main.get_enemy_combatants(team)
	var max_range := 62.0
	if class_id == "marksman":
		max_range = 95.0
	elif class_id == "support":
		max_range = 70.0
	var best_score := 1e9
	var space := get_world_3d().direct_space_state
	for c in candidates:
		if c == null or not is_instance_valid(c):
			continue
		if not c.alive:
			continue
		var dist := global_position.distance_to(c.global_position)
		if dist > max_range or dist < 1.0:
			continue
		var eye := get_eye_position()
		var aim_at: Vector3 = c.get_center_position()
		var q := PhysicsRayQueryParameters3D.create(eye, aim_at, 1 | 2)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty() or hit["collider"] != c:
			continue
		var sc := dist
		# Prefer whoever is shooting at us or is closest to the objective.
		if float(c.get("last_attack_time")) > Time.get_ticks_msec() * 0.001 - 2.5:
			sc -= 8.0
		if dist < 20.0:
			sc -= 4.0
		if sc < best_score:
			best_score = sc
			target_actor = c
			target_visible = true
	if target_actor != null:
		# Prefer lower-health targets as tie-breaker.
		pass


func _update_shooting(delta: float, dist: float) -> void:
	if target_actor == null or not is_instance_valid(target_actor) or not target_actor.alive:
		return
	if reload_timer > 0.0:
		return
	var spec := weapon_spec
	var is_rocket: bool = bool(spec.get("rocket", false))
	var max_engage := 56.0 if not is_rocket else 75.0
	if class_id == "marksman":
		max_engage = 92.0
	elif class_id == "support":
		max_engage = 66.0
	if dist > max_engage:
		return
	if is_rocket and dist < 16.0:
		return
	var wanted_dir: Vector3 = target_actor.get_center_position() - get_eye_position()
	wanted_dir = wanted_dir.normalized()
	var current_dir := Vector3(-sin(aim_yaw) * cos(aim_pitch), sin(aim_pitch), -cos(aim_yaw) * cos(aim_pitch))
	var angle_diff := current_dir.angle_to(wanted_dir)
	if angle_diff > deg_to_rad(4.5):
		return
	if burst_left <= 0:
		if burst_cooldown <= 0.0:
			burst_left = _burst_base + _rng.randi_range(0, 2)
		else:
			return
	if fire_timer > 0.0:
		return
	# Fire one round from the current burst.
	if ammo <= 0:
		_start_reload()
		return
	ammo -= 1
	last_attack_time = Time.get_ticks_msec() * 0.001
	var rpm: float = float(spec["rpm"])
	fire_timer = (60.0 / rpm) * (1.25 if class_id != "marksman" else 1.4)
	burst_left -= 1
	if burst_left <= 0:
		burst_cooldown = _rng.randf_range(0.65, 1.45)
		if class_id == "support":
			burst_cooldown += 0.35
	# Aim cone grows with movement, suppression, and a skill-based factor.
	var spread_deg: float = float(spec["spread"]) * 0.48 + 0.72 + _accuracy * 0.25
	spread_deg += clampf(move_speed / 5.0, 0.0, 1.2) * 0.75
	spread_deg += suppression * 1.6
	spread_deg *= 0.55 if class_id == "marksman" else 1.0
	if dist > 38.0:
		spread_deg *= 1.15
	var spread := deg_to_rad(spread_deg)
	var dir := current_dir
	var right := Vector3(cos(aim_yaw), 0, -sin(aim_yaw))
	var up := Vector3(0, 1, 0)
	dir = (dir + right * (_rng.randf_range(-1.0, 1.0) * tan(spread)) + up * (_rng.randf_range(-1.0, 1.0) * tan(spread))).normalized()
	var origin := get_muzzle_position()
	aim_pitch += deg_to_rad(_rng.randf_range(0.2, 0.55) * float(spec["recoil"]))
	aim_yaw += deg_to_rad(_rng.randf_range(-0.2, 0.2))
	if main != null:
		main.bot_fired(self, origin, dir, weapon_id)
		main.broadcast_bot_shoot_audio(self, weapon_id)
	if ammo <= 0:
		_start_reload()
		burst_left = 0
	state_changed()


func _start_reload() -> void:
	reload_timer = float(weapon_spec["reload"]) * _rng.randf_range(1.0, 1.2)
	burst_left = 0


func state_changed() -> void:
	pass


func take_hit(raw_damage: float, attacker_id: String, attacker_name: String, attacker_team: int, weapon_name: String, headshot: bool, _hit_pos: Vector3 = Vector3.ZERO, _direction: Vector3 = Vector3.ZERO) -> bool:
	if not alive or is_proxy:
		return false
	if spawn_protect > 0.0:
		return false
	_last_attacker_id = attacker_id
	_last_attacker_name = attacker_name
	_last_attacker_team = attacker_team
	_last_weapon = weapon_name
	_last_headshot = headshot
	hp = maxf(0.0, hp - raw_damage)
	last_damage_time = Time.get_ticks_msec() * 0.001
	suppression = clampf(suppression + 0.5, 0.0, 1.0)
	if hp <= 0.0:
		_die()
		return true
	return false


func apply_suppression(amount: float) -> void:
	suppression = clampf(suppression + amount, 0.0, 1.0)


func _die() -> void:
	alive = false
	deaths += 1
	deaths += 0
	velocity = Vector3.ZERO
	burst_left = 0
	collision_layer = 0
	collision_mask = 0
	if visual != null:
		visual.visible = false
	# Deaths are credited by the damage resolver, which owns kill feed and tickets.
	respawn_at = main.match_elapsed + _rng.randf_range(7.0, 10.5) if main != null else 0.0
	if main != null:
		main.on_bot_killed(self)


func respawn_at_point(pos: Vector3, yaw: float) -> void:
	alive = true
	hp = max_hp
	global_position = pos
	velocity = Vector3.ZERO
	aim_yaw = yaw
	desired_yaw = yaw
	aim_pitch = 0.0
	rotation.y = yaw
	ammo = int(weapon_spec["mag"])
	reload_timer = 0.0
	burst_left = 0
	burst_cooldown = _rng.randf_range(0.3, 1.0)
	spawn_protect = 1.6
	think_timer = _rng.randf_range(0.1, 0.6)
	target_check_timer = _rng.randf_range(0.1, 0.5)
	_stuck_timer = 0.0
	_avoid_timer = 0.0
	_left_base = false
	collision_layer = 2
	collision_mask = 1 | 4
	if visual != null:
		visual.visible = true
	respawn_at = 0.0
	_proxy_target_pos = pos
	_proxy_target_yaw = yaw


func _animate(delta: float, moving: bool) -> void:
	if visual == null:
		return
	walk_phase += delta * (2.4 if moving else 0.7) * clampf(move_speed / 2.8, 0.0, 1.5)
	var stride := clampf(move_speed / 4.0, 0.0, 1.0) if moving else 0.0
	if legs_node != null:
		legs_node.rotation.x = sin(walk_phase * 2.9) * 0.045 * stride
	if torso_node != null:
		torso_node.position.y = absf(sin(walk_phase * 2.9)) * 0.018 * stride
	if head_node != null:
		head_node.rotation.x = clampf(aim_pitch, -0.7, 0.7)
	if weapon_mount != null:
		weapon_mount.rotation.x = clampf(aim_pitch, -0.7, 0.7) - deg_to_rad(2.0)


func get_proxy_snapshot() -> Array:
	var flags := 0
	if reload_timer > 0.0:
		flags |= 1
	if target_actor != null and target_visible:
		flags |= 2
	return [actor_id, global_position, aim_yaw, hp, alive, flags, kills, deaths, captures]


func apply_proxy_snapshot(snap: Array) -> void:
	if snap.size() < 6:
		return
	var new_pos: Vector3 = snap[1]
	var new_yaw: float = snap[2]
	var new_hp: float = snap[3]
	var new_alive: bool = snap[4]
	if snap.size() >= 9:
		kills = int(snap[6])
		deaths = int(snap[7])
		captures = int(snap[8])
	_proxy_target_pos = new_pos
	_proxy_target_yaw = new_yaw
	if new_alive and not alive:
		global_position = new_pos
		collision_layer = 2
		collision_mask = 0
		alive = true
		visual.visible = true
	elif not new_alive:
		alive = false
		hp = 0.0
		visual.visible = false
		collision_layer = 0
	hp = new_hp
	if new_alive:
		alive = true


func _process_proxy(delta: float) -> void:
	var prev := global_position
	global_position = global_position.lerp(_proxy_target_pos, clampf(11.0 * delta, 0.0, 1.0))
	aim_yaw = lerp_angle(aim_yaw, _proxy_target_yaw, clampf(11.0 * delta, 0.0, 1.0))
	rotation.y = aim_yaw
	_proxy_speed = prev.distance_to(global_position) / maxf(delta, 0.001)
	if alive and visual != null:
		walk_phase += delta * clampf(_proxy_speed, 0.0, 6.0) * 1.5
		var stride := clampf(_proxy_speed / 3.8, 0.0, 1.0)
		if legs_node != null:
			legs_node.rotation.x = sin(walk_phase * 2.9) * 0.045 * stride
		if torso_node != null:
			torso_node.position.y = absf(sin(walk_phase * 2.9)) * 0.018 * stride
