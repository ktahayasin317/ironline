class_name TacticalVehicle
extends CharacterBody3D
## TALON-8 light armored vehicle. Server-authoritative movement and turret;
## clients send driver inputs and receive compact state snapshots.

var main = null
var vehicle_id := ""
var team := 0
var display_name := "TALON-8 LAV"
var max_hp := 420.0
var hp := 420.0
var alive := true
var is_server_sim := false
var driver_peer := 0
var driver_actor_id := ""
var home_position := Vector3.ZERO
var home_yaw := 0.0
var respawn_at := 0.0

var input_throttle := 0.0
var input_steer := 0.0
var input_fire := false
var turret_yaw := 0.0
var turret_pitch := 0.0
var turret_yaw_target := 0.0
var turret_pitch_target := 0.0
var speed := 0.0
var fire_timer := 0.0
var ammo := 40
var reload_timer := 0.0
var local_driver = null
var local_aim_delta := Vector2.ZERO
var _snapshot_timer := 0.0
var _proxy_pos := Vector3.ZERO
var _proxy_yaw := 0.0
var _built := false

var visual: Node3D
var turret_node: Node3D
var barrel_node: Node3D
var muzzle_node: Node3D
var muzzle_flash: MeshInstance3D
var muzzle_light: OmniLight3D
var camera: Camera3D
var _barrel_base_z := -1.5
var _turret_base_pos := Vector3(0.0, 2.0, -0.2)
var _engine_player: AudioStreamPlayer3D


func setup(p_vehicle_id: String, p_team: int, p_home: Vector3, p_yaw: float, p_server_sim: bool) -> void:
	vehicle_id = p_vehicle_id
	team = p_team
	home_position = p_home
	home_yaw = p_yaw
	driver_actor_id = ""
	is_server_sim = p_server_sim
	display_name = "TALON-8 LAV // %s" % GameData.TEAM_TAGS[clampi(team, 0, 1)]
	_build()
	_place_at_home()
	alive = true
	hp = max_hp
	ammo = 40


func _build() -> void:
	if _built:
		return
	_built = true
	collision_layer = 4
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(38.0)
	floor_snap_length = 0.6
	max_slides = 4
	add_to_group("vehicles")
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.3, 1.8, 4.6)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0, 1.25, 0.0)
	add_child(cs)
	visual = ModelFactory.build_vehicle_model(team, "lav", false)
	add_child(visual)
	# Turret geometry is authored pointing along local +Z then flipped so the
	# pivot's forward axis (-Z) drives both aiming and muzzle placement.
	turret_node = Node3D.new()
	turret_node.name = "TurretPivot"
	turret_node.position = _turret_base_pos
	visual.add_child(turret_node)
	var turret_geo := Node3D.new()
	turret_geo.name = "TurretGeometry"
	turret_geo.rotation.y = PI
	turret_node.add_child(turret_geo)
	ModelFactory.add_cyl(turret_geo, Vector3(0, -0.18, 0.65), 0.38, 0.22, Color("#3b443c"), Vector3.ZERO, 0.7, 0.35, 0.28, 12)
	var body_col := Color("#39433c") if team == GameData.TEAM_VANGUARD else Color("#554836")
	var dark := Color("#1d2421")
	ModelFactory.add_box(turret_geo, Vector3(0, 0.05, 0.62), Vector3(0.86, 0.42, 1.22), body_col.darkened(0.04), Vector3.ZERO, 0.72, 0.32)
	ModelFactory.add_box(turret_geo, Vector3(0, 0.28, 0.2), Vector3(0.56, 0.12, 0.7), body_col.lightened(0.05), Vector3.ZERO, 0.72, 0.32)
	ModelFactory.add_box(turret_geo, Vector3(0, 0.3, 1.25), Vector3(0.32, 0.1, 1.15), GameData.TEAM_COLORS[team].darkened(0.15), Vector3.ZERO, 0.68, 0.25)
	ModelFactory.add_box(turret_geo, Vector3(0, 0.06, 1.36), Vector3(0.25, 0.26, 0.56), body_col.darkened(0.08), Vector3.ZERO, 0.7, 0.32)
	barrel_node = Node3D.new()
	barrel_node.position = Vector3(0, 0.08, 1.6)
	turret_geo.add_child(barrel_node)
	ModelFactory.add_cyl(barrel_node, Vector3(0, 0, 0.65), 0.052, 1.5, dark, Vector3(deg_to_rad(90), 0, 0), 0.42, 0.68, 0.048, 12)
	ModelFactory.add_cyl(barrel_node, Vector3(0, 0, 1.42), 0.075, 0.26, dark.lightened(0.08), Vector3(deg_to_rad(90), 0, 0), 0.42, 0.68, 0.07, 12)
	muzzle_node = Node3D.new()
	muzzle_node.position = Vector3(0, 0, 1.58)
	barrel_node.add_child(muzzle_node)
	muzzle_flash = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.2
	fm.height = 0.4
	fm.radial_segments = 8
	fm.rings = 4
	muzzle_flash.mesh = fm
	muzzle_flash.scale = Vector3(1, 1, 3.0)
	muzzle_flash.material_override = ModelFactory.material(Color("#ffd27a"), 0.4, 0.0, Color("#ffbf5a"), 6.0, true)
	muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle_flash.visible = false
	muzzle_node.add_child(muzzle_flash)
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color("#ffc777")
	muzzle_light.light_energy = 5.0
	muzzle_light.omni_range = 11.0
	muzzle_light.visible = false
	muzzle_node.add_child(muzzle_light)
	camera = Camera3D.new()
	camera.position = Vector3(0.0, 5.2, 8.6)
	camera.rotation_degrees = Vector3(-13.0, 0.0, 0.0)
	camera.fov = 74.0
	camera.near = 0.1
	camera.far = 520.0
	camera.current = false
	add_child(camera)
	# Engine audio
	_engine_player = AudioStreamPlayer3D.new()
	_engine_player.stream = main.get_sfx_stream("vehicle_engine") if main != null and main.has_method("get_sfx_stream") else null
	_engine_player.volume_db = -10.0
	_engine_player.max_distance = 45.0
	_engine_player.unit_size = 8.0
	_engine_player.position = Vector3(0, 1.2, 0.8)
	add_child(_engine_player)
	if _engine_player.stream != null:
		_engine_player.play()


func _place_at_home() -> void:
	global_position = home_position
	rotation.y = home_yaw
	_proxy_pos = home_position
	_proxy_yaw = home_yaw
	speed = 0.0
	turret_yaw = 0.0
	turret_pitch = 0.0
	turret_yaw_target = 0.0
	turret_pitch_target = 0.0
	_update_visuals()


func set_proxy_pose(pos: Vector3, yaw: float, ty: float, tp: float, new_hp: float, new_alive: bool, new_driver_peer: int) -> void:
	_proxy_pos = pos
	_proxy_yaw = yaw
	turret_yaw = ty
	turret_pitch = tp
	hp = new_hp
	alive = new_alive
	driver_peer = new_driver_peer
	visual.visible = alive
	_update_visuals()


func apply_driver_input(peer: int, throttle: float, steer: float, aim_dx: float, aim_dy: float, fire: bool) -> void:
	if not is_server_sim or not alive or peer != driver_peer:
		return
	input_throttle = clampf(throttle, -1.0, 1.0)
	input_steer = clampf(steer, -1.0, 1.0)
	input_fire = fire
	turret_yaw_target = clampf(turret_yaw_target - aim_dx * 0.0032, -PI * 0.86, PI * 0.86)
	turret_pitch_target = clampf(turret_pitch_target - aim_dy * 0.0028, -0.14, 0.43)


func clear_inputs() -> void:
	input_throttle = 0.0
	input_steer = 0.0
	input_fire = false


func add_local_aim(relative: Vector2) -> void:
	local_aim_delta += relative


func local_enter(player) -> void:
	local_driver = player
	if camera != null:
		camera.current = true
	local_aim_delta = Vector2.ZERO
	if is_server_sim:
		driver_peer = player.peer_id
		driver_actor_id = player.actor_id


func local_exit() -> void:
	local_driver = null
	if camera != null:
		camera.current = false


func set_local_driver_inputs(player, delta: float) -> void:
	if player != local_driver or not alive:
		return
	var throttle := 0.0
	var steer := 0.0
	if Input.is_physical_key_pressed(KEY_W):
		throttle += 1.0
	if Input.is_physical_key_pressed(KEY_S):
		throttle -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		steer += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		steer -= 1.0
	var aim := local_aim_delta
	local_aim_delta = Vector2.ZERO
	var fire := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if main == null:
		return
	if main.is_simulation_authority() and is_server_sim:
		apply_driver_input(player.peer_id, throttle, steer, aim.x, aim.y, fire)
	else:
		main.send_vehicle_input(vehicle_id, throttle, steer, aim.x, aim.y, fire)
	if aim.length() > 0.01 and main.has_method("tick_ui_sfx"):
		pass


func _physics_process(delta: float) -> void:
	if not _built:
		return
	if not alive:
		visual.visible = false
		if is_server_sim and main != null and main.match_elapsed >= respawn_at and main.match_running:
			_respawn()
		return
	if is_server_sim:
		_simulate(delta)
		_snapshot_timer -= delta
		if _snapshot_timer <= 0.0:
			_snapshot_timer = 0.08
			if main != null:
				main.broadcast_vehicle_state(self)
	else:
		var prev := global_position
		global_position = global_position.lerp(_proxy_pos, clampf(16.0 * delta, 0.0, 1.0))
		rotation.y = lerp_angle(rotation.y, _proxy_yaw, clampf(14.0 * delta, 0.0, 1.0))
		speed = prev.distance_to(global_position) / maxf(delta, 0.001)
		_update_visuals()
	_update_engine_audio()


func _simulate(delta: float) -> void:
	fire_timer = maxf(0.0, fire_timer - delta)
	reload_timer = maxf(0.0, reload_timer - delta)
	var accel := 5.8 if input_throttle > 0.0 else 7.5
	var max_speed := 8.8
	speed = move_toward(speed, input_throttle * max_speed, accel * delta)
	if input_throttle == 0.0:
		speed = move_toward(speed, 0.0, 4.8 * delta)
	var steer_strength := clampf(absf(speed) / 4.0, 0.0, 1.0)
	if absf(speed) > 0.15:
		rotate_y(-input_steer * 1.12 * steer_strength * signf(speed) * delta)
	var fwd := -transform.basis.z
	velocity.x = fwd.x * speed
	velocity.z = fwd.z * speed
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = -0.6
	move_and_slide()
	global_position.x = clampf(global_position.x, -152.0, 152.0)
	global_position.z = clampf(global_position.z, -152.0, 152.0)
	# Turret follows the driver's aim target while hull spins freely.
	turret_yaw = lerp_angle(turret_yaw, turret_yaw_target, clampf(8.5 * delta, 0.0, 1.0))
	turret_pitch = lerpf(turret_pitch, turret_pitch_target, clampf(9.0 * delta, 0.0, 1.0))
	if input_fire and fire_timer <= 0.0 and reload_timer <= 0.0:
		if ammo <= 0:
			reload_timer = 2.8
			ammo = 40
		else:
			_fire_cannon()
	_update_visuals()
	# Turret slow re-centering when the seat is empty.
	if driver_peer == 0:
		turret_yaw_target = lerp_angle(turret_yaw_target, 0.0, clampf(1.5 * delta, 0.0, 1.0))


func _fire_cannon() -> void:
	ammo -= 1
	fire_timer = 0.26
	muzzle_flash.visible = true
	muzzle_light.visible = true
	var t := get_tree().create_timer(0.07)
	t.timeout.connect(muzzle_flash.hide)
	t.timeout.connect(muzzle_light.hide)
	var origin := muzzle_node.global_position
	var turret_basis := turret_node.global_transform.basis
	var dir := (-turret_basis.z * cos(turret_pitch) + turret_basis.y * sin(turret_pitch)).normalized()
	if main != null:
		main.vehicle_fired(self, origin, dir, driver_actor_id, driver_peer)


func _update_visuals() -> void:
	if turret_node != null:
		turret_node.rotation.y = turret_yaw
	if barrel_node != null:
		barrel_node.rotation.x = turret_pitch
	if visual != null:
		visual.rotation.z = lerp_angle(visual.rotation.z, -input_steer * 0.035 * clampf(absf(speed) / 6.0, 0.0, 1.0), 0.12)
		visual.rotation.x = lerp_angle(visual.rotation.x, clampf(speed / 8.8, -1.0, 1.0) * 0.012, 0.12)


func _update_engine_audio() -> void:
	if _engine_player == null:
		return
	if local_driver != null:
		_engine_player.volume_db = -11.0 + clampf(absf(speed) / 8.0, 0.0, 1.0) * 8.0
		_engine_player.pitch_scale = 0.85 + clampf(absf(speed) / 9.0, 0.0, 1.0) * 0.7
	else:
		_engine_player.volume_db = -24.0
		_engine_player.pitch_scale = 0.85


func take_hit(raw_damage: float, attacker_peer: int = 0, attacker_id: String = "", attacker_name: String = "", rocket: bool = false) -> void:
	if not alive or not is_server_sim:
		return
	var dmg := raw_damage * (1.0 if rocket else 0.16)
	if not rocket:
		dmg = maxf(1.0, dmg)
	hp -= dmg
	if hp <= 0.0:
		_destroy(attacker_peer, attacker_id, attacker_name)


func _destroy(attacker_peer: int, attacker_id: String, attacker_name: String) -> void:
	if not alive:
		return
	alive = false
	hp = 0.0
	speed = 0.0
	visual.visible = false
	respawn_at = main.match_elapsed + 24.0 if main != null else 0.0
	var peer := driver_peer
	var actor := driver_actor_id
	driver_peer = 0
	driver_actor_id = ""
	input_throttle = 0.0
	input_steer = 0.0
	input_fire = false
	if main != null:
		main.on_vehicle_destroyed(self, peer, actor, attacker_peer, attacker_id, attacker_name)


func _respawn() -> void:
	alive = true
	hp = max_hp
	ammo = 40
	_place_at_home()
	visual.visible = true
	driver_peer = 0
	driver_actor_id = ""
	if main != null:
		main.broadcast_vehicle_state(self)
