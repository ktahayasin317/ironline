class_name TacticalPlayer
extends CharacterBody3D
## First-person controller used by the local player and, as a network proxy,
## for every human peer. Weapon simulation is instantiated from GameData.

signal state_changed

var main = null
var actor_id := ""
var display_name := "RECRUIT"
var team := 0
var class_id := "rifleman"
var peer_id := 1
var is_local_owner := false
var is_proxy := false
var alive := false
var hp := 100.0
var max_hp := 100.0
var kills := 0
var deaths := 0
var captures := 0
var score := 0

var weapons: Array[String] = []
var ammo_mag: Array[int] = []
var ammo_reserve: Array[int] = []
var current_slot := 0
var class_info: Dictionary = {}

var look_yaw := 0.0
var look_pitch := 0.0
var is_ads := false
var is_crouch := false
var is_sprinting := false
var is_reloading := false
var reload_timer := 0.0
var reload_stage := 0
var fire_timer := 0.0
var switch_timer := 0.0
var bloom := 0.0
var recoil_pitch := 0.0
var recoil_yaw := 0.0
var ability_cd := 0.0
var focus_timer := 0.0
var stamina := 100.0
var stamina_delay := 0.0
var suppression := 0.0
var last_damage_time := -100.0
var last_attack_time := -100.0
var spawn_protect := 0.0
var respawn_at := 0.0
var out_of_bounds := false
var driving_vehicle = null

var base_fov := 86.0
var current_fov := 86.0
var sensitivity := 1.0
var invert_y := false
var ads_blend := 0.0
var bob_time := 0.0
var bob_amount := 0.0
var step_timer := 0.0
var step_index := 0
var view_kick := 0.0
var flash_timer := 0.0
var trigger_was_down := false
var jump_latched := false
var ability_latched := false
var interact_latched := false
var reload_latched := false
var shots_fired := 0
var shots_hit := 0
var damage_dealt := 0.0

var _proxy_target_pos := Vector3.ZERO
var _proxy_speed := 0.0
var _proxy_last_pos := Vector3.ZERO

var visual: Node3D
var head: Node3D
var camera: Camera3D
var viewmodel_holder: Node3D
var viewmodel: Node3D
var muzzle_flash: MeshInstance3D
var muzzle_light: OmniLight3D
var _built := false
var _step_sound_names := ["footstep_1", "footstep_2", "footstep_3", "footstep_4"]


func setup(p_actor_id: String, p_name: String, p_team: int, p_class: String, p_peer: int, p_local_owner: bool) -> void:
	actor_id = p_actor_id
	display_name = p_name
	team = p_team
	class_id = p_class
	peer_id = p_peer
	is_local_owner = p_local_owner
	is_proxy = not p_local_owner
	class_info = GameData.CLASS_INFO[class_id]
	var loadout := GameData.loadout_for(class_id, team)
	weapons.clear()
	for wid in loadout["weapons"]:
		weapons.append(wid)
	ammo_mag.clear()
	ammo_reserve.clear()
	for wid in weapons:
		var spec: Dictionary = GameData.WEAPONS[wid]
		ammo_mag.append(int(spec["mag"]))
		ammo_reserve.append(int(spec["reserve"]))
	_build_visual()


func _build_visual() -> void:
	if _built:
		# Re-skin proxy when a player changes class on respawn.
		if visual != null:
			visual.queue_free()
		visual = ModelFactory.build_actor_model(team, class_id)
		visual.visible = not is_local_owner
		add_child(visual)
		if is_local_owner:
			_equip_visual(current_slot)
		return
	_built = true
	collision_layer = 2
	collision_mask = (1 | 4) if is_local_owner else 0
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.55
	wall_min_slide_angle = deg_to_rad(12.0)
	max_slides = 5
	add_to_group("actors")
	add_to_group("team_%d" % team)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	var cs := CollisionShape3D.new()
	cs.shape = capsule
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	visual = ModelFactory.build_actor_model(team, class_id)
	visual.visible = not is_local_owner
	add_child(visual)
	if is_local_owner:
		head = Node3D.new()
		head.name = "Head"
		head.position = Vector3(0, 1.62, 0)
		add_child(head)
		camera = Camera3D.new()
		camera.name = "PlayerCamera"
		camera.fov = base_fov
		camera.near = 0.045
		camera.far = 520.0
		camera.current = true
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		head.add_child(camera)
		viewmodel_holder = Node3D.new()
		viewmodel_holder.name = "ViewModelHolder"
		viewmodel_holder.position = Vector3(0.235, -0.22, -0.38)
		viewmodel_holder.scale = Vector3.ONE * 0.82
		camera.add_child(viewmodel_holder)
		_equip_visual(current_slot)


func _equip_visual(slot: int) -> void:
	if not is_local_owner or camera == null:
		return
	if viewmodel != null:
		viewmodel.queue_free()
		viewmodel = null
	if slot < 0 or slot >= weapons.size():
		return
	var wid: String = weapons[slot]
	viewmodel = ModelFactory.build_weapon_model(wid, team, true)
	viewmodel_holder.add_child(viewmodel)
	var muzzle: Node3D = viewmodel.get_node_or_null("Muzzle")
	if muzzle != null:
		var fm := SphereMesh.new()
		fm.radius = 0.085
		fm.height = 0.17
		fm.radial_segments = 8
		fm.rings = 3
		muzzle_flash = MeshInstance3D.new()
		muzzle_flash.mesh = fm
		muzzle_flash.scale = Vector3(1.0, 1.0, 2.6)
		muzzle_flash.material_override = ModelFactory.material(Color("#ffd27a"), 0.4, 0.0, Color("#ffc15c"), 5.0, true)
		muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		muzzle_flash.visible = false
		muzzle.add_child(muzzle_flash)
		muzzle_light = OmniLight3D.new()
		muzzle_light.light_color = Color("#ffc777")
		muzzle_light.light_energy = 3.0
		muzzle_light.omni_range = 7.0
		muzzle_light.visible = false
		muzzle.add_child(muzzle_light)


func get_weapon_spec() -> Dictionary:
	if current_slot < 0 or current_slot >= weapons.size():
		return GameData.WEAPONS["pistol"]
	return GameData.WEAPONS[weapons[current_slot]]


func get_weapon_id() -> String:
	if current_slot < 0 or current_slot >= weapons.size():
		return "pistol"
	return weapons[current_slot]


func apply_settings(settings: Dictionary) -> void:
	sensitivity = float(settings.get("sensitivity", 1.0))
	invert_y = bool(settings.get("invert_y", false))
	base_fov = float(settings.get("fov", 86.0))
	if camera != null:
		camera.fov = base_fov


func revive_at_spawn(spawn_pos: Vector3, spawn_yaw: float) -> void:
	alive = true
	hp = max_hp
	global_position = spawn_pos
	look_yaw = spawn_yaw
	look_pitch = 0.0
	rotation.y = look_yaw
	velocity = Vector3.ZERO
	is_ads = false
	is_crouch = false
	is_sprinting = false
	is_reloading = false
	reload_timer = 0.0
	fire_timer = 0.0
	switch_timer = 0.0
	bloom = 0.0
	recoil_pitch = 0.0
	recoil_yaw = 0.0
	ability_cd = 0.0
	focus_timer = 0.0
	stamina = 100.0
	suppression = 0.0
	spawn_protect = 2.5
	last_damage_time = -100.0
	driving_vehicle = null
	reload_stage = 0
	trigger_was_down = false
	reset_physics_interpolation()
	for i in range(weapons.size()):
		var spec: Dictionary = GameData.WEAPONS[weapons[i]]
		ammo_mag[i] = int(spec["mag"])
		ammo_reserve[i] = int(spec["reserve"])
	_equip_visual(current_slot)
	if viewmodel_holder != null:
		viewmodel_holder.visible = current_slot >= 0
	if visual != null:
		visual.visible = not is_local_owner
	if head != null:
		head.position.y = 1.62
	if camera != null:
		camera.current = is_local_owner
	current_fov = base_fov
	state_changed.emit()


func apply_proxy_state(pos: Vector3, yaw: float, pitch: float, flags: int, new_hp: float) -> void:
	_proxy_target_pos = pos
	look_yaw = yaw
	look_pitch = pitch
	hp = new_hp
	alive = hp > 0.0
	is_crouch = (flags & 1) != 0
	is_ads = (flags & 2) != 0
	is_sprinting = (flags & 4) != 0
	is_reloading = (flags & 8) != 0
	if visual != null:
		visual.visible = alive
		var hd: Node3D = visual.get_node_or_null("Head")
		if hd != null:
			hd.rotation.x = clampf(pitch * 0.65, -0.6, 0.6)


func network_snapshot() -> Array:
	var flags := 0
	if is_crouch:
		flags |= 1
	if is_ads:
		flags |= 2
	if is_sprinting:
		flags |= 4
	if is_reloading:
		flags |= 8
	return [global_position, look_yaw, look_pitch, flags, hp]


func get_team() -> int:
	return team


func is_enemy_of(other_team: int) -> bool:
	return team != other_team


func get_center_position() -> Vector3:
	return global_position + Vector3(0, 0.5 if is_crouch else 1.15, 0)


func get_head_position() -> Vector3:
	return global_position + Vector3(0, 0.95 if is_crouch else 1.62, 0)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_owner or not alive:
		return
	if main == null or not main.can_look():
		return
	if driving_vehicle != null:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			driving_vehicle.add_local_aim(event.relative)
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var zoom_scale: float = clampf(camera.fov / maxf(base_fov, 1.0), 0.22, 1.0) if camera != null else 1.0
		var sens: float = 0.00215 * sensitivity * zoom_scale
		if is_ads:
			sens *= 0.86
		look_yaw -= event.relative.x * sens
		var mouse_event := event as InputEventMouseMotion
		var dy: float = mouse_event.relative.y * sens if invert_y else -mouse_event.relative.y * sens
		look_pitch = clampf(look_pitch + dy, -1.45, 1.45)


func _physics_process(delta: float) -> void:
	if not _built:
		return
	if is_proxy:
		_process_proxy(delta)
		return
	if not alive:
		if camera != null:
			camera.current = true
		return
	fire_timer = maxf(0.0, fire_timer - delta)
	switch_timer = maxf(0.0, switch_timer - delta)
	ability_cd = maxf(0.0, ability_cd - delta)
	focus_timer = maxf(0.0, focus_timer - delta)
	spawn_protect = maxf(0.0, spawn_protect - delta)
	suppression = maxf(0.0, suppression - delta * 0.75)
	bloom = maxf(0.0, bloom - delta * (5.5 + bloom * 3.0))
	view_kick = lerpf(view_kick, 0.0, 1.0 - exp(-13.0 * delta))
	recoil_pitch = lerpf(recoil_pitch, 0.0, 1.0 - exp(-8.0 * delta))
	recoil_yaw = lerpf(recoil_yaw, 0.0, 1.0 - exp(-9.0 * delta))
	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0 and muzzle_flash != null:
			muzzle_flash.visible = false
			if muzzle_light != null:
				muzzle_light.visible = false

	if driving_vehicle != null:
		_process_vehicle_riding(delta)
		return

	if is_reloading:
		_update_reload(delta)

	# Passive recovery keeps a cautious player in the fight without erasing chip damage.
	if Time.get_ticks_msec() * 0.001 - last_damage_time > 8.0 and hp < max_hp:
		hp = minf(max_hp, hp + 8.0 * delta)

	_apply_look_pose()
	if main != null and main.can_control_player():
		_handle_movement(delta)
		_handle_combat(delta)
		_handle_key_actions()
		_sync_network(delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
		if not is_on_floor():
			velocity.y -= 18.0 * delta
		move_and_slide()
		is_sprinting = false
		is_ads = false
		_set_crouch(false)
	_update_camera(delta)
	_update_viewmodel(delta)


func _process_proxy(delta: float) -> void:
	var prev := global_position
	global_position = global_position.lerp(_proxy_target_pos, clampf(14.0 * delta, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, look_yaw, clampf(15.0 * delta, 0.0, 1.0))
	_proxy_speed = prev.distance_to(global_position) / maxf(delta, 0.001)
	if visual != null and alive:
		bob_time += delta * clampf(_proxy_speed, 0.0, 7.0) * 1.8
		var legs: Node3D = visual.get_node_or_null("Legs")
		if legs != null:
			var amount := clampf(_proxy_speed / 4.5, 0.0, 1.0)
			legs.rotation.x = sin(bob_time * 2.7) * 0.07 * amount
			var torso: Node3D = visual.get_node_or_null("Torso")
			if torso != null:
				torso.position.y = absf(sin(bob_time * 2.7)) * 0.025 * amount - (0.12 if is_crouch else 0.0)
			visual.position.y = lerpf(visual.position.y, -0.25 if is_crouch else 0.0, clampf(10.0 * delta, 0.0, 1.0))


func _set_crouch(want: bool) -> void:
	is_crouch = want


func _apply_look_pose() -> void:
	rotation.y = look_yaw + recoil_yaw
	if head != null:
		head.rotation.x = clampf(look_pitch + recoil_pitch, -1.46, 1.46)


func _handle_movement(delta: float) -> void:
	if main != null and main.vehicle_control_locked(self):
		return
	var forward := 0.0
	var strafe := 0.0
	if Input.is_physical_key_pressed(KEY_W):
		forward += 1.0
	if Input.is_physical_key_pressed(KEY_S):
		forward -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		strafe += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		strafe -= 1.0
	var wants_crouch := Input.is_physical_key_pressed(KEY_CTRL)
	var wants_ads := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not is_reloading and switch_timer <= 0.0 and stamina > 0.0
	if wants_crouch and not is_ads:
		_set_crouch(true)
	elif not wants_crouch:
		_set_crouch(false)
	elif wants_ads:
		_set_crouch(false)
	is_ads = wants_ads
	var wants_sprint := Input.is_physical_key_pressed(KEY_SHIFT) and forward > 0.0 and not is_ads and not is_crouch and not is_reloading and stamina > 3.0
	is_sprinting = wants_sprint
	if is_sprinting:
		stamina = maxf(0.0, stamina - 16.0 * delta)
		stamina_delay = 0.9
	else:
		stamina_delay = maxf(0.0, stamina_delay - delta)
		if stamina_delay <= 0.0:
			stamina = minf(100.0, stamina + 17.0 * delta)
	var speed := 4.85
	if is_sprinting:
		speed = 6.8
	elif is_crouch:
		speed = 2.85
	elif is_ads:
		speed = 3.25
	if focus_timer > 0.0:
		speed *= 0.95
	var wish_dir := transform.basis.x * strafe - transform.basis.z * forward
	if wish_dir.length_squared() > 1.0:
		wish_dir = wish_dir.normalized()
	var accel := 13.0 if is_on_floor() else 3.2
	if is_sprinting and is_on_floor():
		accel = 7.5
	velocity.x = move_toward(velocity.x, wish_dir.x * speed, accel * speed * delta)
	velocity.z = move_toward(velocity.z, wish_dir.z * speed, accel * speed * delta)
	# Jump
	var jump_down := Input.is_physical_key_pressed(KEY_SPACE)
	if jump_down and not jump_latched and is_on_floor() and not is_crouch and stamina > 5.0:
		velocity.y = 5.9
		stamina = maxf(0.0, stamina - 7.0)
		stamina_delay = 0.7
	jump_latched = jump_down
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	elif velocity.y < 0.0:
		velocity.y = -0.5
	move_and_slide()
	# Keep play inside the Kestrel Valley training area.
	if absf(global_position.x) > 158.0 or absf(global_position.z) > 158.0:
		out_of_bounds = true
		global_position.x = clampf(global_position.x, -157.0, 157.0)
		global_position.z = clampf(global_position.z, -157.0, 157.0)
		if hp > 0.0:
			apply_damage_local(12.0 * delta, "", "BOUNDARY", 9, "Combat area", false, true)
	else:
		out_of_bounds = false
	# Footsteps
	var horiz := Vector2(velocity.x, velocity.z).length()
	var grounded := is_on_floor()
	bob_amount = lerpf(bob_amount, clampf(horiz / 6.0, 0.0, 1.0) if grounded else 0.0, 1.0 - exp(-10.0 * delta))
	if grounded and horiz > 1.3 and not is_ads:
		bob_time += delta * horiz * 1.55
		step_timer -= delta * horiz
		if step_timer <= 0.0:
			step_timer = 2.65 if not is_sprinting else 2.95
			step_index = (step_index + 1) % _step_sound_names.size()
			if main != null:
				main.play_local_sfx(_step_sound_names[step_index], -11.0 if not is_sprinting else -6.0, 0.94 + randf() * 0.12)
	else:
		step_timer = minf(step_timer, 0.8)


func _handle_combat(delta: float) -> void:
	if main != null and main.vehicle_control_locked(self):
		return
	var trigger_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var spec := get_weapon_spec()
	var is_auto: bool = bool(spec["auto"])
	var wants_fire := trigger_down if is_auto else (trigger_down and not trigger_was_down)
	trigger_was_down = trigger_down
	if wants_fire and fire_timer <= 0.0 and switch_timer <= 0.0 and not is_reloading:
		if is_sprinting:
			is_sprinting = false
		if ammo_mag[current_slot] <= 0:
			if main != null:
				main.play_local_sfx("dry_fire", -5.0)
			if ammo_reserve[current_slot] > 0:
				start_reload()
		else:
			_fire_weapon()
	if trigger_down and ammo_mag[current_slot] <= 0 and not is_reloading and switch_timer <= 0.0 and ammo_reserve[current_slot] > 0:
		start_reload()


func _fire_weapon() -> void:
	var spec := get_weapon_spec()
	var wid := get_weapon_id()
	ammo_mag[current_slot] -= 1
	shots_fired += 1
	fire_timer = 60.0 / float(spec["rpm"])
	last_attack_time = Time.get_ticks_msec() * 0.001
	var is_rocket: bool = bool(spec.get("rocket", false))
	var spread_deg: float = float(spec["spread"])
	if is_ads:
		spread_deg *= 0.32
	else:
		spread_deg *= 1.0
	spread_deg += bloom
	if is_crouch:
		spread_deg *= 0.78
	if is_sprinting:
		spread_deg *= 1.8
	var planar_speed := Vector2(velocity.x, velocity.z).length()
	spread_deg *= 1.0 + clampf(planar_speed / 8.0, 0.0, 1.0) * 0.35
	if focus_timer > 0.0:
		spread_deg *= 0.62
	if not is_on_floor() and not is_rocket:
		spread_deg *= 1.8
	spread_deg = deg_to_rad(maxf(0.02, spread_deg))
	var cam_basis := camera.global_transform.basis if camera != null else global_transform.basis
	var dir := -cam_basis.z
	var rx := randf_range(-1.0, 1.0)
	var ry := randf_range(-1.0, 1.0)
	dir = (dir + cam_basis.x * (rx * tan(spread_deg)) + cam_basis.y * (ry * tan(spread_deg))).normalized()
	var origin := camera.global_position if camera != null else get_center_position()
	# Recoil and visual feedback
	var recoil_scale := 0.52 if is_ads else 0.82
	if is_crouch:
		recoil_scale *= 0.8
	if focus_timer > 0.0:
		recoil_scale *= 0.5
	var kick := deg_to_rad(float(spec["recoil"]) * recoil_scale)
	recoil_pitch = minf(recoil_pitch + kick, deg_to_rad(12.0))
	recoil_yaw += deg_to_rad(randf_range(-0.3, 0.3) * float(spec["recoil"]) * recoil_scale)
	bloom = minf(bloom + float(spec["bloom"]), 4.8)
	view_kick = 1.0
	_show_muzzle_flash(is_rocket)
	if main != null:
		main.play_local_sfx(str(spec["sound"]), -1.5 if not is_rocket else 0.0, randf_range(0.97, 1.03))
		main.player_fired(self, origin, dir, wid, current_slot)
	if ammo_mag[current_slot] <= 0 and ammo_reserve[current_slot] > 0:
		# Leave the reload to the player's next trigger pull for a tactile rhythm.
		pass
	state_changed.emit()


func _show_muzzle_flash(is_rocket: bool) -> void:
	flash_timer = 0.055 if not is_rocket else 0.09
	if muzzle_flash != null:
		muzzle_flash.visible = true
		muzzle_flash.scale = Vector3(randf_range(0.7, 1.3), randf_range(0.7, 1.3), randf_range(1.8, 3.4) if not is_rocket else 5.2)
		muzzle_flash.rotation.z = randf_range(0.0, TAU)
	if muzzle_light != null:
		muzzle_light.visible = true
		muzzle_light.light_energy = 3.5 if not is_rocket else 5.5


func _handle_key_actions() -> void:
	var reload_down := Input.is_physical_key_pressed(KEY_R)
	if reload_down and not reload_latched:
		start_reload()
	reload_latched = reload_down
	if Input.is_physical_key_pressed(KEY_1):
		switch_weapon(0)
	if Input.is_physical_key_pressed(KEY_2):
		switch_weapon(1 if weapons.size() > 1 else 0)
	if Input.is_physical_key_pressed(KEY_3) and weapons.size() > 2:
		switch_weapon(2)
	var g_down := Input.is_physical_key_pressed(KEY_G)
	if g_down and not ability_latched:
		try_ability()
	ability_latched = g_down
	var f_down := Input.is_physical_key_pressed(KEY_F)
	if f_down and not interact_latched and main != null:
		main.request_interact(self)
	interact_latched = f_down
	# Mouse wheel cycles weapon slots.
	if Input.is_physical_key_pressed(KEY_Q) and weapons.size() > 1:
		switch_weapon((current_slot + 1) % weapons.size())


func start_reload() -> void:
	if is_reloading or is_reloading == true:
		return
	if current_slot < 0 or current_slot >= weapons.size():
		return
	var spec := get_weapon_spec()
	if ammo_mag[current_slot] >= int(spec["mag"]) or ammo_reserve[current_slot] <= 0:
		return
	is_reloading = true
	is_ads = false
	reload_timer = float(spec["reload"])
	reload_stage = 0
	if main != null:
		main.play_local_sfx("reload_out", -4.0, 1.0 if not spec.get("rocket", false) else 0.7)


func _update_reload(delta: float) -> void:
	var spec := get_weapon_spec()
	var total := float(spec["reload"])
	reload_timer -= delta
	if reload_stage == 0 and reload_timer <= total * 0.42:
		reload_stage = 1
		if main != null:
			main.play_local_sfx("reload_in", -3.0, 1.0 if not spec.get("rocket", false) else 0.66)
	if reload_timer <= 0.0:
		is_reloading = false
		reload_timer = 0.0
		var need := int(spec["mag"]) - ammo_mag[current_slot]
		var take := mini(need, ammo_reserve[current_slot])
		ammo_mag[current_slot] += take
		ammo_reserve[current_slot] -= take
		bloom = 0.0
		state_changed.emit()


func switch_weapon(slot: int) -> void:
	if slot < 0 or slot >= weapons.size() or slot == current_slot or switch_timer > 0.0 or driving_vehicle != null:
		return
	current_slot = slot
	is_reloading = false
	reload_timer = 0.0
	is_ads = false
	bloom = 0.0
	switch_timer = 0.42
	if main != null:
		main.play_local_sfx("weapon_switch", -6.0, 1.0)
	_equip_visual(slot)
	state_changed.emit()


func try_ability() -> bool:
	if ability_cd > 0.0 or not alive or driving_vehicle != null:
		return false
	var key: String = class_info["ability_key"]
	if key == "rally":
		if main == null:
			return false
		var forward_dir := -global_transform.basis.z
		var p := global_position + forward_dir * 2.6
		p.y = WorldBuilder.height_at(p.x, p.z)
		if not main.request_rally(self, p):
			return false
		ability_cd = float(class_info["ability_cooldown"])
		if main != null:
			main.play_local_sfx("rally", -3.0, 1.0)
		return true
	elif key == "ammo":
		resupply_self()
		if main != null:
			main.resupply_nearby(self, 8.0)
			main.play_local_sfx("reload_in", -3.5, 0.8)
			main.notify("AMMO BAG DEPLOYED // RESERVES RESTOCKED", UiKit.TEAL)
		ability_cd = float(class_info["ability_cooldown"])
		return true
	elif key == "heal":
		hp = minf(max_hp, hp + 55.0)
		if main != null:
			main.heal_nearby(self, 9.0, 55.0)
			main.play_local_sfx("heal", -2.5, 1.0)
			main.notify("TRAUMA PULSE // +55 HEALTH", UiKit.GOOD)
		ability_cd = float(class_info["ability_cooldown"])
		return true
	elif key == "focus":
		focus_timer = 7.0
		if main != null:
			main.play_local_sfx("radio_beep", -4.0, 0.9)
			main.notify("STEADY AIM // SWAY AND RECOIL REDUCED", UiKit.TEAL)
		ability_cd = float(class_info["ability_cooldown"])
		return true
	elif key == "launcher":
		var idx := -1
		for i in range(weapons.size()):
			if weapons[i] == "launcher":
				idx = i
				break
		if idx >= 0:
			if current_slot != idx:
				switch_timer = 0.0
				switch_weapon(idx)
			else:
				switch_timer = 0.0
				switch_weapon(0)
			return true
	return false


func resupply_self() -> void:
	for i in range(weapons.size()):
		var spec: Dictionary = GameData.WEAPONS[weapons[i]]
		var max_res := int(spec["reserve"])
		var add := int(max_res * 0.75)
		if spec.get("rocket", false):
			add = 2
		ammo_reserve[i] = mini(max_res, ammo_reserve[i] + add)
	if head != null and camera != null:
		pass
	state_changed.emit()


func _update_camera(delta: float) -> void:
	if camera == null or head == null:
		return
	var target_head_y := 1.04 if is_crouch else 1.62
	head.position.y = lerpf(head.position.y, target_head_y, 1.0 - exp(-13.0 * delta))
	ads_blend = lerpf(ads_blend, 1.0 if is_ads else 0.0, 1.0 - exp(-16.0 * delta))
	var spec := get_weapon_spec()
	var target_fov := base_fov
	if is_ads:
		target_fov = float(spec["ads_fov"])
	elif is_sprinting:
		target_fov = base_fov + 3.0
	current_fov = lerpf(current_fov, target_fov, 1.0 - exp(-15.0 * delta))
	camera.fov = current_fov
	# Camera bob and suppression tremor
	var t := Time.get_ticks_msec() * 0.001
	var bob_y := sin(bob_time * 2.0) * 0.027 * bob_amount
	var bob_x := cos(bob_time) * 0.018 * bob_amount
	var supp := suppression * 0.011
	var sway_x := sin(t * 1.4) * 0.004 + sin(t * 9.3) * supp
	var sway_y := cos(t * 1.1) * 0.003 + cos(t * 11.0) * supp
	camera.position = Vector3(bob_x + sway_x, bob_y + sway_y, 0.0)
	camera.rotation.z = lerpf(camera.rotation.z, sin(t * 10.0) * supp * 0.7 - (0.025 if is_sprinting else 0.0), 0.15)


func _update_viewmodel(delta: float) -> void:
	if viewmodel_holder == null or viewmodel == null:
		return
	var spec := get_weapon_spec()
	var scoped: bool = bool(spec.get("scope", false))
	if scoped and ads_blend > 0.62:
		viewmodel_holder.visible = false
	else:
		viewmodel_holder.visible = true
	var hip := Vector3(0.235, -0.22, -0.38)
	var ads_pos := Vector3(0.0, -0.138, -0.28)
	if spec["class"] == "pistol":
		ads_pos = Vector3(0.0, -0.12, -0.30)
	elif spec["class"] == "launcher":
		ads_pos = Vector3(0.0, -0.14, -0.30)
	var target := hip.lerp(ads_pos, smoothstep(0.0, 1.0, ads_blend))
	var sprint_offset := Vector3(0.05, -0.07, -0.03) if is_sprinting and not is_ads else Vector3.ZERO
	var t := Time.get_ticks_msec() * 0.001
	var bob_x := cos(bob_time) * 0.012 * bob_amount * (1.0 - 0.7 * ads_blend)
	var bob_y := absf(sin(bob_time * 2.0)) * 0.014 * bob_amount * (1.0 - 0.72 * ads_blend)
	var breathe := 0.0035 * sin(t * 1.25) * (0.5 + 0.5 * (1.0 - ads_blend))
	var swayx := 0.006 * sin(t * 0.9) * (1.0 - 0.6 * ads_blend)
	viewmodel_holder.position = target + sprint_offset + Vector3(bob_x + swayx, bob_y + breathe, view_kick * 0.045)
	viewmodel_holder.rotation.x = view_kick * 0.055 + deg_to_rad(-3.0 if ads_blend < 0.2 else 0.0) * (0.6 if not is_sprinting else 1.0)
	viewmodel_holder.rotation.y = deg_to_rad(-2.2) * (1.0 - ads_blend) + 0.012 * sin(t * 0.8) * (1.0 - ads_blend)
	viewmodel_holder.rotation.z = deg_to_rad(0.0)
	if is_reloading:
		var spec_reload := float(spec["reload"])
		var phase := clampf(1.0 - reload_timer / maxf(spec_reload, 0.1), 0.0, 1.0)
		var dip := sin(phase * PI)
		viewmodel_holder.position += Vector3(0.0, -0.18 * dip, 0.02 * dip)
		viewmodel_holder.rotation.x += deg_to_rad(32.0) * dip
		viewmodel_holder.rotation.z += deg_to_rad(-16.0) * dip
	elif switch_timer > 0.0:
		var sp := clampf(switch_timer / 0.42, 0.0, 1.0)
		viewmodel_holder.position += Vector3(0.04, -0.26 * sp, 0.04 * sp)


func _sync_network(_delta: float) -> void:
	if main == null:
		return
	main.sync_local_player(self)


func apply_suppression(amount: float) -> void:
	suppression = clampf(suppression + amount, 0.0, 1.0)


func take_hit(raw_damage: float, attacker_id: String, attacker_name: String, attacker_team: int, weapon_name: String, headshot: bool, hit_pos: Vector3 = Vector3.ZERO, direction: Vector3 = Vector3.ZERO) -> bool:
	if not alive:
		return false
	if is_proxy:
		if main != null:
			main.server_damage_peer(peer_id, raw_damage, attacker_id, attacker_name, attacker_team, weapon_name, headshot)
		return false
	return apply_damage_local(raw_damage, attacker_id, attacker_name, attacker_team, weapon_name, headshot, false, hit_pos, direction)


func apply_damage_local(amount: float, attacker_id: String, attacker_name: String, attacker_team: int, weapon_name: String, headshot: bool, bypass_protection: bool = false, hit_pos: Vector3 = Vector3.ZERO, direction: Vector3 = Vector3.ZERO) -> bool:
	if not alive:
		return false
	if spawn_protect > 0.0 and not bypass_protection:
		return false
	amount = minf(amount, hp)
	hp -= amount
	last_damage_time = Time.get_ticks_msec() * 0.001
	apply_suppression(0.55)
	if main != null:
		main.on_local_player_damaged(self, amount, attacker_id, attacker_name, attacker_team, headshot, direction)
	hp = maxf(0.0, hp)
	if hp <= 0.0:
		_die(attacker_id, attacker_name, attacker_team, weapon_name, headshot)
		return true
	state_changed.emit()
	return false


func _die(attacker_id: String, attacker_name: String, attacker_team: int, weapon_name: String, headshot: bool) -> void:
	if not alive:
		return
	alive = false
	deaths += 1
	velocity = Vector3.ZERO
	is_ads = false
	is_reloading = false
	is_sprinting = false
	trigger_was_down = false
	if viewmodel_holder != null:
		viewmodel_holder.visible = false
	if main != null:
		main.on_player_died(self, attacker_id, attacker_name, attacker_team, weapon_name, headshot)


func heal(amount: float) -> void:
	if alive:
		hp = minf(max_hp, hp + amount)
		state_changed.emit()


func resupply_from_ally() -> void:
	resupply_self()


func get_look_direction() -> Vector3:
	return Vector3(-sin(look_yaw) * cos(look_pitch), sin(look_pitch), -cos(look_yaw) * cos(look_pitch)).normalized()


func _process_vehicle_riding(delta: float) -> void:
	var veh = driving_vehicle
	if veh == null or not is_instance_valid(veh):
		driving_vehicle = null
		return
	camera.current = false
	# Hide the on-foot view model; the vehicle camera is authoritative while seated.
	global_position = veh.global_position + veh.global_transform.basis.y * 1.9
	velocity = Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_F) and not interact_latched:
		interact_latched = true
		if main != null:
			main.request_exit_vehicle(self)
	elif not Input.is_physical_key_pressed(KEY_F):
		interact_latched = false
	if veh.has_method("set_local_driver_inputs"):
		veh.set_local_driver_inputs(self, delta)


func board_vehicle(veh) -> void:
	driving_vehicle = veh
	is_ads = false
	is_reloading = false
	is_sprinting = false
	if viewmodel_holder != null:
		viewmodel_holder.visible = false
	if visual != null:
		visual.visible = false
	interact_latched = true
	if camera != null:
		camera.current = false
	if veh != null and veh.has_method("local_enter"):
		veh.local_enter(self)


func leave_vehicle(exit_pos: Vector3) -> void:
	driving_vehicle = null
	global_position = exit_pos
	velocity = Vector3.ZERO
	if visual != null:
		visual.visible = not is_local_owner
	if viewmodel_holder != null:
		viewmodel_holder.visible = true
	if camera != null:
		camera.current = true
	interact_latched = true
