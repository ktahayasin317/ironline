extends Node
## IRONLINE application controller: menu, match setup, combat resolution,
## server-authoritative objectives and ENet networking (LAN / Radmin VPN).

const GAME_VERSION := "1.0.0"
const DEFAULT_PORT := 27015
const SERVER_TICK_RATE := 30.0
const BOT_SNAPSHOT_RATE := 12.0
const MATCH_STATE_RATE := 6.0
const MAX_TEAM_SIZE := 8

enum AppState { MENU, CONNECTING, MATCH }

var app_state: int = AppState.MENU
var is_online := false
var is_host := true
var my_peer_id := 1

var settings: Dictionary = {
	"sensitivity": 1.0, "fov": 86.0, "invert_y": false,
	"master_volume": 0.8, "music_volume": 0.55, "sfx_volume": 0.9,
}
var player_name := "NOMAD"
var selected_class := "rifleman"
var selected_team := 0

var world: WorldBuilder = null
var menu_world: WorldBuilder = null
var world_holder: Node3D = null
var menu_camera: Camera3D = null
var menu_angle := 0.62
var menu_ui: MainMenu = null
var hud: GameHUD = null
var settings_panel: SettingsPanel = null
var _ui_layer: CanvasLayer = null

var match_running := false
var match_ended := false
var match_elapsed := 0.0
var match_time_left := GameData.MATCH_DURATION
var winner := -1
var tickets: Array[int] = [GameData.MAX_TICKETS, GameData.MAX_TICKETS]
var points: Array[Dictionary] = []
var _bleed_timer := 0.0
var _capture_accum := 0.0

var actors: Dictionary = {}
var players_by_peer: Dictionary = {}
var local_player: TacticalPlayer = null
var bots: Array[TacticalBot] = []
var bot_by_id: Dictionary = {}
var vehicles: Dictionary = {}
var rallies: Dictionary = {}
var rally_nodes: Dictionary = {}
var next_rally_id := 1

var player_teams: Dictionary = {}
var player_classes: Dictionary = {}
var player_names: Dictionary = {}
var respawn_available_at: Dictionary = {}
var _dead_processed: Dictionary = {}
var _spawn_counters: Dictionary = {}
var _rally_check_timer := 0.0

var _state_sync_timer := 0.0
var _bot_sync_timer := 0.0
var _player_sync_timer := 0.0
var _match_state_timer := 0.0
var _scoreboard_timer := 0.0
var _fx_sync_timer := 0.0
var _explosion_fx: Array[Dictionary] = []
var _tracers: Array[Dictionary] = []

var _audio_cache: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor := 0
var _music_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _music_tween: Tween = null
var _last_ui_hover_ms := 0

var _pending_network_setup := false
var _pending_welcome: Dictionary = {}
var _connecting_address := ""
var _server_name := "IRONLINE // KESTREL VALLEY"
var _host_port := DEFAULT_PORT
var _host_max_players := 12

var _hud_nearest_vehicle: TacticalVehicle = null
var _hud_interaction_text := ""
var _last_support_notice := 0.0
var _test_mode := ""
var _test_log: Array[String] = []
var scoreboard_remote: Array = []
var _tour_dir := "user://captures"
var debug_shots := 0
var debug_hits := 0
var debug_bot_kills := 0
var debug_human_kills := 0


func _ready() -> void:
	randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	UiKit.sfx_callback = Callable(self, "play_ui_sfx")
	_load_settings()
	_setup_audio()
	_setup_ui_layer()
	_connect_multiplayer_signals()
	_parse_cli()
	_show_menu()
	if _test_mode != "":
		call_deferred("_run_test_mode")


func _setup_ui_layer() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 10
	_ui_layer.name = "UILayer"
	add_child(_ui_layer)
	# Root control keeps settings panel above the menu or HUD.
	settings_panel = SettingsPanel.new()
	_settings_root_add(settings_panel)


func _settings_root_add(panel: SettingsPanel) -> void:
	var root_control := Control.new()
	root_control.name = "SettingsLayer"
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.process_mode = Node.PROCESS_MODE_ALWAYS
	_ui_layer.add_child(root_control)
	panel.main = self
	root_control.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.visible = false


func _connect_multiplayer_signals() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _parse_cli() -> void:
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--name="):
			player_name = _clean_name(arg.trim_prefix("--name="))
		elif arg.begins_with("--test="):
			_test_mode = arg.trim_prefix("--test=")
		elif arg.begins_with("--port="):
			_host_port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--callclass="):
			selected_class = arg.trim_prefix("--callclass=")
		elif arg.begins_with("--tour-dir="):
			_tour_dir = arg.trim_prefix("--tour-dir=")


func _clean_name(raw: String) -> String:
	var n := raw.strip_edges().replace("\n", " ").replace("\r", " ").replace("\t", " ")
	if n.length() > 16:
		n = n.substr(0, 16)
	if n == "":
		n = "RECRUIT"
	return n


# ---------------------------------------------------------------------------
# Settings and audio
# ---------------------------------------------------------------------------

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load("user://settings.cfg")
	if err == OK:
		for k in settings.keys():
			var v = cfg.get_value("settings", k, settings[k])
			if typeof(v) == typeof(settings[k]) or (typeof(v) in [TYPE_INT, TYPE_FLOAT] and typeof(settings[k]) == TYPE_FLOAT):
				settings[k] = float(v) if typeof(settings[k]) == TYPE_FLOAT else v
	var name_cfg: String = player_name
	if err == OK:
		name_cfg = str(cfg.get_value("profile", "callsign", player_name))
	player_name = _clean_name(name_cfg)
	_apply_audio_volumes()


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in settings.keys():
		cfg.set_value("settings", k, settings[k])
	cfg.set_value("profile", "callsign", player_name)
	cfg.save("user://settings.cfg")


func apply_settings_from_panel(new_settings: Dictionary, new_name: String) -> void:
	for k in new_settings.keys():
		settings[k] = new_settings[k]
	player_name = _clean_name(new_name)
	_save_settings()
	_apply_audio_volumes()
	if local_player != null and is_instance_valid(local_player):
		local_player.apply_settings(settings)
	if hud != null and is_instance_valid(hud):
		hud.apply_settings(settings)
	if menu_ui != null and is_instance_valid(menu_ui):
		menu_ui.set_player_name(player_name)


func _apply_audio_volumes() -> void:
	var master := linear_to_db(clampf(float(settings["master_volume"]), 0.001, 1.0))
	AudioServer.set_bus_volume_db(0, master)
	if _music_player != null:
		_music_player.volume_db = linear_to_db(clampf(float(settings["music_volume"]), 0.001, 1.0)) + _music_base_db
	if _ambient_player != null:
		_ambient_player.volume_db = linear_to_db(clampf(float(settings["sfx_volume"]), 0.001, 1.0)) - 15.0


var _music_base_db := -8.0


func _load_sfx_stream(sname: String) -> AudioStream:
	if _audio_cache.has(sname):
		return _audio_cache[sname]
	var path := "res://assets/audio/%s.wav" % sname
	if not ResourceLoader.exists(path):
		return null
	var stream: AudioStream = load(path)
	if stream is AudioStreamWAV and sname in ["music_menu", "music_deploy", "ambient_wind", "vehicle_engine"]:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_audio_cache[sname] = stream
	return stream


func get_sfx_stream(sname: String) -> AudioStream:
	return _load_sfx_stream(sname)


func _setup_audio() -> void:
	for i in range(20):
		var p := AudioStreamPlayer.new()
		p.name = "Sfx%d" % i
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_sfx_pool.append(p)
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "Music"
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music_player)
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "Ambient"
	_ambient_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ambient_player)
	var wind := _load_sfx_stream("ambient_wind")
	if wind != null:
		_ambient_player.stream = wind
		_ambient_player.volume_db = -17.0
		_ambient_player.play()


func _set_music(track: String) -> void:
	if _music_player == null:
		return
	var st := _load_sfx_stream(track)
	if st == null:
		return
	if _music_player.stream == st and _music_player.playing:
		return
	_music_player.stream = st
	_music_base_db = -8.0 if track == "music_menu" else -11.0
	_music_player.volume_db = linear_to_db(clampf(float(settings["music_volume"]), 0.001, 1.0)) + _music_base_db
	_music_player.play()


func play_local_sfx(sname: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var st := _load_sfx_stream(sname)
	if st == null:
		return
	var sfx_vol := linear_to_db(clampf(float(settings["sfx_volume"]), 0.001, 1.2))
	var chosen: AudioStreamPlayer = null
	for i in range(_sfx_pool.size()):
		var idx := (_sfx_cursor + i) % _sfx_pool.size()
		if not _sfx_pool[idx].playing:
			chosen = _sfx_pool[idx]
			_sfx_cursor = (idx + 1) % _sfx_pool.size()
			break
	if chosen == null:
		chosen = _sfx_pool[_sfx_cursor]
		_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	chosen.stream = st
	chosen.volume_db = volume_db + sfx_vol
	chosen.pitch_scale = pitch
	chosen.play()


func play_ui_sfx(kind: String) -> void:
	if kind == "hover":
		var now := Time.get_ticks_msec()
		if now - _last_ui_hover_ms < 35:
			return
		_last_ui_hover_ms = now
		play_local_sfx("ui_hover", -8.0)
	elif kind == "click":
		play_local_sfx("ui_click", -3.0)
	elif kind == "back":
		play_local_sfx("ui_click", -4.0, 0.8)


func _make_audio_3d(stream: AudioStream, pos: Vector3, volume_db: float, pitch: float = 1.0, max_dist: float = 110.0) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = volume_db + linear_to_db(clampf(float(settings["sfx_volume"]), 0.001, 1.2))
	p.pitch_scale = pitch
	p.max_distance = max_dist
	p.unit_size = 9.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.max_polyphony = 4
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func _ensure_hud() -> void:
	if hud != null and is_instance_valid(hud):
		return
	hud = GameHUD.new()
	hud.name = "GameHUD"
	hud.main = self
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	_ui_layer.add_child(hud)
	# Keep settings above HUD overlays.
	_ui_layer.move_child(hud, _ui_layer.get_child_count() - 2)


func _ensure_menu() -> void:
	if menu_ui != null and is_instance_valid(menu_ui):
		return
	menu_ui = MainMenu.new()
	menu_ui.name = "MainMenu"
	menu_ui.main = self
	menu_ui.process_mode = Node.PROCESS_MODE_ALWAYS
	_ui_layer.add_child(menu_ui)
	_ui_layer.move_child(menu_ui, _ui_layer.get_child_count() - 2)
	menu_ui.deploy_offline_requested.connect(func(team, cid):
		selected_class = cid
		start_offline(team)
	)
	menu_ui.host_requested.connect(func(port, max_players, server_name, callsign):
		player_name = _clean_name(callsign)
		start_hosting(port, max_players, server_name)
	)
	menu_ui.join_requested.connect(func(addr, port, callsign):
		player_name = _clean_name(callsign)
		start_joining(addr, port)
	)
	menu_ui.settings_requested.connect(open_settings)
	menu_ui.quit_requested.connect(_quit_game)
	menu_ui.team_changed.connect(func(t): selected_team = t)
	menu_ui.class_changed.connect(func(c): selected_class = c)
	menu_ui.set_player_name(player_name)
	menu_ui.set_selected_team(selected_team)
	menu_ui.set_selected_class(selected_class)


func open_settings() -> void:
	if settings_panel != null:
		settings_panel.open_panel(settings, player_name)


func _quit_game() -> void:
	_save_settings()
	get_tree().quit()


# ---------------------------------------------------------------------------
# Menu scene and camera
# ---------------------------------------------------------------------------

func _show_menu() -> void:
	app_state = AppState.MENU
	_clear_match_nodes()
	is_online = false
	is_host = true
	match_running = false
	player_team_cleanup()
	_ensure_menu()
	menu_ui.visible = true
	menu_ui.reset_to_home()
	if hud != null and is_instance_valid(hud):
		hud.queue_free()
		hud = null
	_cleanup_menu_world()
	menu_world = WorldBuilder.new()
	menu_world.name = "MenuWorld"
	add_child(menu_world)
	menu_world.build(true)
	menu_camera = Camera3D.new()
	menu_camera.name = "MenuCamera"
	menu_camera.fov = 50.0
	menu_camera.near = 0.1
	menu_camera.far = 700.0
	menu_camera.current = true
	add_child(menu_camera)
	_update_menu_camera(0.0)
	_set_music("music_menu")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_tree().paused:
		get_tree().paused = false


func player_team_cleanup() -> void:
	player_teams.clear()
	player_classes.clear()
	player_names.clear()
	respawn_available_at.clear()
	scoreboard_remote.clear()


func _cleanup_menu_world() -> void:
	if menu_world != null and is_instance_valid(menu_world):
		menu_world.queue_free()
	menu_world = null
	if menu_camera != null and is_instance_valid(menu_camera):
		menu_camera.queue_free()
	menu_camera = null


func _update_menu_camera(delta: float) -> void:
	if menu_camera == null or not is_instance_valid(menu_camera):
		return
	menu_angle += delta * 0.028
	var focus := Vector3(5.5, WorldBuilder.height_at(5.5, 24.0) + 2.15, 24.0)
	var radius := 22.5
	var cam_pos := focus + Vector3(sin(menu_angle) * radius, 5.1 + sin(menu_angle * 0.7) * 0.8, cos(menu_angle) * radius)
	menu_camera.global_position = cam_pos
	menu_camera.look_at(focus + Vector3(-1.3, 0.55, -3.8), Vector3.UP)


func _clear_match_nodes() -> void:
	if world_holder != null and is_instance_valid(world_holder):
		world_holder.queue_free()
	world_holder = null
	world = null
	actors.clear()
	players_by_peer.clear()
	local_player = null
	bots.clear()
	bot_by_id.clear()
	vehicles.clear()
	rallies.clear()
	for n in rally_nodes.values():
		if n != null and is_instance_valid(n):
			n.queue_free()
	rally_nodes.clear()
	points.clear()
	_tracers.clear()
	_explosion_fx.clear()
	next_rally_id = 1
	_spawn_counters.clear()
	_dead_processed.clear()
	_hud_nearest_vehicle = null
	_hud_interaction_text = ""
	match_ended = false
	winner = -1
	tickets = [GameData.MAX_TICKETS, GameData.MAX_TICKETS]
	match_elapsed = 0.0
	match_time_left = GameData.MATCH_DURATION
	match_running = false
	_bleed_timer = 0.0
	_capture_accum = 0.0
	_state_sync_timer = 0.0
	_bot_sync_timer = 0.0
	_match_state_timer = 0.0
	_scoreboard_timer = 0.0
	_rally_check_timer = 0.0


# ---------------------------------------------------------------------------
# Main loop and input
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if settings_panel != null and settings_panel.visible:
		return
	if app_state == AppState.MENU:
		_update_menu_camera(delta)
	elif app_state == AppState.MATCH:
		_process_match(delta)
	_update_fx(delta)


func _process_match(delta: float) -> void:
	var paused := get_tree().paused and not is_online
	if not paused and match_running and not match_ended:
		match_elapsed += delta
		match_time_left = maxf(0.0, GameData.MATCH_DURATION - match_elapsed)
	if is_simulation_authority() and world != null and match_running and not match_ended:
		_capture_accum += delta
		if _capture_accum >= 1.0 / SERVER_TICK_RATE:
			_update_capture(_capture_accum)
			_capture_accum = 0.0
		_bleed_timer += delta
		if _bleed_timer >= 4.0:
			_bleed_timer = 0.0
			_apply_ticket_bleed()
		_rally_check_timer += delta
		if _rally_check_timer >= 0.8:
			_rally_check_timer = 0.0
			_check_rallies()
		_check_match_end()
	if is_simulation_authority() and _is_net_active():
		_bot_sync_timer -= delta
		if _bot_sync_timer <= 0.0:
			_bot_sync_timer = 1.0 / BOT_SNAPSHOT_RATE
			_send_bot_snapshots()
		_match_state_timer -= delta
		if _match_state_timer <= 0.0:
			_match_state_timer = 1.0 / MATCH_STATE_RATE
			_send_match_state()
		_scoreboard_timer -= delta
		if _scoreboard_timer <= 0.0:
			_scoreboard_timer = 0.5
			_send_scoreboard()
	if hud != null and is_instance_valid(hud):
		_update_interaction_prompt()
		hud.refresh(delta)
	# Keep local audio listeners on whatever camera is active.
	_update_audio_listener()


func _update_audio_listener() -> void:
	var listener := get_viewport().get_camera_3d()
	if listener != null and listener.has_method("make_current"):
		pass


func _update_interaction_prompt() -> void:
	_hud_nearest_vehicle = null
	_hud_interaction_text = ""
	if local_player == null or not is_instance_valid(local_player) or not local_player.alive:
		return
	if local_player.driving_vehicle != null:
		_hud_interaction_text = "F  DISMOUNT"
		return
	if not can_control_player():
		return
	var best := 5.2
	for v in vehicles.values():
		if v == null or not is_instance_valid(v) or not v.alive:
			continue
		var d := local_player.global_position.distance_to(v.global_position)
		if d < best and v.driver_peer == 0:
			best = d
			_hud_nearest_vehicle = v
	if _hud_nearest_vehicle != null:
		_hud_interaction_text = "F  BOARD %s" % _hud_nearest_vehicle.display_name


func _unhandled_input(event: InputEvent) -> void:
	if settings_panel != null and settings_panel.visible:
		return
	if app_state != AppState.MATCH:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if hud != null:
				hud.handle_escape()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_TAB:
			if hud != null and not hud.is_typing_chat():
				hud.set_scoreboard_visible(true)
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			if hud != null and not hud.is_typing_chat() and can_control_player():
				hud.begin_chat()
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_M:
			if hud != null and not hud.is_typing_chat() and not hud._deploy_visible:
				hud.toggle_big_map()
				get_viewport().set_input_as_handled()
	if app_state == AppState.MATCH and hud != null and hud.is_big_map_open():
		pass


func _input(event: InputEvent) -> void:
	if app_state == AppState.MATCH and event is InputEventKey and not event.pressed and event.keycode == KEY_TAB:
		if hud != null:
			hud.set_scoreboard_visible(false)


func can_control_player() -> bool:
	if app_state != AppState.MATCH or local_player == null or not is_instance_valid(local_player) or not local_player.alive:
		return false
	if not match_running or match_ended or get_tree().paused:
		return false
	if hud != null and hud.blocks_gameplay_input():
		return false
	return true


func can_look() -> bool:
	return can_control_player()


func vehicle_control_locked(_player) -> bool:
	return match_ended or not match_running


func is_simulation_authority() -> bool:
	return not is_online or is_host


func _is_net_active() -> bool:
	return is_online and is_inside_tree() and multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


# ---------------------------------------------------------------------------
# Starting modes
# ---------------------------------------------------------------------------

func start_offline(team: int = -1) -> void:
	if team >= 0:
		selected_team = team
	_close_network_peer()
	is_online = false
	is_host = true
	my_peer_id = 1
	player_name = _clean_name(player_name)
	player_teams = {1: selected_team}
	player_classes = {1: selected_class}
	player_names = {1: player_name}
	respawn_available_at = {1: 0.0}
	_begin_match_setup()


func start_hosting(port: int = DEFAULT_PORT, max_players: int = 12, server_name: String = "") -> void:
	_close_network_peer()
	_host_port = clampi(port, 1024, 65535)
	_host_max_players = clampi(max_players, 2, 16)
	if server_name.strip_edges() != "":
		_server_name = _clean_name(server_name)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(_host_port, _host_max_players - 1)
	if err != OK:
		if menu_ui != null:
			menu_ui.show_status("CANNOT OPEN UDP %d  //  PORT IN USE OR BLOCKED" % _host_port, true)
		return
	multiplayer.multiplayer_peer = peer
	is_online = true
	is_host = true
	my_peer_id = 1
	player_name = _clean_name(player_name)
	player_teams = {1: selected_team}
	player_classes = {1: selected_class}
	player_names = {1: player_name}
	respawn_available_at = {1: 0.0}
	_begin_match_setup()
	notify("HOSTING ON UDP %d  //  RADMIN VPN IP: %s" % [_host_port, _get_local_vpn_ip()], UiKit.TEAL, 6.0)


func start_joining(address: String, port: int = DEFAULT_PORT) -> void:
	var host := address.strip_edges()
	if host == "":
		if menu_ui != null:
			menu_ui.show_status("ENTER THE HOST'S RADMIN VPN IP", true)
		return
	_close_network_peer()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, clampi(port, 1024, 65535))
	if err != OK:
		if menu_ui != null:
			menu_ui.show_status("INVALID ADDRESS OR PORT", true)
		return
	multiplayer.multiplayer_peer = peer
	app_state = AppState.CONNECTING
	_connecting_address = host
	is_online = true
	is_host = false
	if menu_ui != null:
		menu_ui.show_connecting("LINKING TO %s:%d..." % [host, port])


func _close_network_peer() -> void:
	is_online = false
	is_host = true
	_pending_network_setup = false
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	app_state = AppState.MENU if app_state == AppState.CONNECTING else app_state


func _begin_match_setup() -> void:
	app_state = AppState.MATCH
	if menu_ui != null and is_instance_valid(menu_ui):
		menu_ui.visible = false
	_cleanup_menu_world()
	_clear_match_nodes()
	_ensure_hud()
	world_holder = Node3D.new()
	world_holder.name = "MatchWorld"
	add_child(world_holder)
	world = WorldBuilder.new()
	world.name = "KestrelValley"
	world_holder.add_child(world)
	world.build(false)
	points.clear()
	for i in range(GameData.POINTS.size()):
		var p: Dictionary = GameData.POINTS[i]
		points.append({
			"index": i, "letter": p["letter"], "name": p["name"],
			"world_pos": world.point_position(i), "owner": -1,
			"capturing_team": -1, "progress": 0.0, "contested": false, "counts": [0, 0],
		})
	_setup_vehicles()
	tickets = [GameData.MAX_TICKETS, GameData.MAX_TICKETS]
	match_elapsed = 0.0
	match_time_left = GameData.MATCH_DURATION
	match_running = true
	match_ended = false
	winner = -1
	_bleed_timer = 0.0
	_capture_accum = 0.0
	_bot_sync_timer = 0.0
	_match_state_timer = 0.0
	_scoreboard_timer = 0.0
	_state_sync_timer = 0.0
	_set_music("music_deploy")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_tree().paused:
		get_tree().paused = false
	if is_simulation_authority():
		_spawn_initial_bots()
	if hud != null:
		hud.on_match_started()
	if is_simulation_authority():
		if is_online:
			notify("SERVER LIVE  //  %s  //  UDP %d" % [_server_name, _host_port], UiKit.TEAL, 5.0)
		else:
			notify("KESTREL VALLEY  //  CAPTURE AND HOLD A-E", UiKit.AMBER, 5.0)


func _setup_vehicles() -> void:
	var positions := [Vector3(6.0, 0, 95.0), Vector3(-6.0, 0, -95.0)]
	var yaws := [0.0, PI]
	for team in [0, 1]:
		var vid := "veh_%d" % team
		var pos: Vector3 = positions[team]
		pos.y = WorldBuilder.height_at(pos.x, pos.z) + 0.15
		var veh := TacticalVehicle.new()
		veh.name = "Vehicle_%d" % team
		veh.main = self
		world_holder.add_child(veh)
		veh.setup(vid, team, pos, yaws[team], is_simulation_authority())
		vehicles[vid] = veh


func _get_local_vpn_ip() -> String:
	for addr in IP.get_local_addresses():
		if addr.find(":") >= 0:
			continue
		if addr.begins_with("26.") or addr.begins_with("10.") or addr.begins_with("192.168.") or addr.begins_with("172."):
			return addr
	return "YOUR RADMIN IP"


# ---------------------------------------------------------------------------
# Human actor spawning and respawning
# ---------------------------------------------------------------------------

func deploy_player(class_id: String) -> void:
	selected_class = class_id
	if is_simulation_authority():
		_server_request_spawn(my_peer_id, class_id, hud.get_selected_spawn() if hud != null else "base")
	else:
		rpc_id(1, "server_request_spawn", class_id, hud.get_selected_spawn() if hud != null else "base")
		if hud != null:
			hud.set_deploy_waiting(true)


@rpc("any_peer", "call_remote", "reliable")
func server_request_spawn(class_id: String, spawn_id: String) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	_server_request_spawn(sender, class_id, spawn_id)


func _server_request_spawn(peer: int, class_id: String, spawn_id: String) -> void:
	if not is_simulation_authority() or not match_running or match_ended:
		return
	if not GameData.CLASS_INFO.has(class_id):
		class_id = "rifleman"
	if not player_teams.has(peer):
		player_teams[peer] = _choose_team_for_new_peer()
		player_classes[peer] = class_id
		player_names[peer] = _clean_name("RECRUIT")
	var wait_until: float = float(respawn_available_at.get(peer, 0.0))
	if match_elapsed + 0.05 < wait_until:
		return
	var team: int = int(player_teams[peer])
	var spawn := _compute_spawn_point(team, spawn_id)
	if spawn.is_empty():
		spawn = _compute_spawn_point(team, "base")
	if spawn.is_empty():
		return
	player_classes[peer] = class_id
	respawn_available_at[peer] = 0.0
	_dead_processed.erase("p_%d" % peer)
	# Keep each team at eight combatants by replacing a bot when a human joins.
	_trim_bots_to_team_limit(team)
	_spawn_human_actor(peer, team, class_id, spawn["pos"], spawn["yaw"], player_names[peer])


func _choose_team_for_new_peer() -> int:
	var c0 := 0
	var c1 := 0
	for p in player_teams.keys():
		if int(player_teams[p]) == 0:
			c0 += 1
		else:
			c1 += 1
	if c0 <= c1:
		return 0
	return 1


func _compute_spawn_point(team: int, spawn_id: String) -> Dictionary:
	var key := "%d_%s" % [team, spawn_id]
	var slot := int(_spawn_counters.get(key, 0))
	_spawn_counters[key] = slot + 1
	if spawn_id == "base":
		var arr: Array = world.spawn_points.get(team, [])
		if arr.is_empty():
			return {}
		var base_slots := 5
		var idx := slot % base_slots
		var cycle := slot / base_slots
		var toward := -1.0 if team == GameData.TEAM_VANGUARD else 1.0
		var p: Vector3 = arr[idx] + Vector3(0, 0.12, -toward * 3.0 * cycle)
		return {"pos": p + Vector3(0, WorldBuilder.height_at(p.x, p.z) + 0.04, 0) - Vector3(0, p.y, 0), "yaw": GameData.TEAM_BASE_YAW[team]}
	elif spawn_id.begins_with("point_"):
		var pi := int(spawn_id.trim_prefix("point_"))
		if pi < 0 or pi >= points.size():
			return {}
		if int(points[pi]["owner"]) != team:
			return {}
		var center: Vector3 = points[pi]["world_pos"]
		var ang := float(slot) * 1.0472 + 0.25
		var p := center + Vector3(cos(ang) * 8.0, 0.0, sin(ang) * 8.0)
		p.y = WorldBuilder.height_at(p.x, p.z) + 0.08
		var dir := center - p
		dir.y = 0.0
		return {"pos": p, "yaw": atan2(-dir.x, -dir.z) if dir.length() > 0.1 else GameData.TEAM_BASE_YAW[team]}
	elif spawn_id.begins_with("rally_"):
		var rid := spawn_id
		if not rallies.has(rid):
			return {}
		var r: Dictionary = rallies[rid]
		if int(r["team"]) != team:
			return {}
		var base_pos: Vector3 = r["pos"]
		var ang := float(slot) * 1.15 + 0.4
		var p := base_pos + Vector3(cos(ang) * 1.8, 0.0, sin(ang) * 1.8)
		p.y = WorldBuilder.height_at(p.x, p.z) + 0.08
		return {"pos": p, "yaw": GameData.TEAM_BASE_YAW[team]}
	return {}


func _spawn_human_actor(peer: int, team: int, class_id: String, spawn_pos: Vector3, yaw: float, pname: String) -> void:
	var aid := "p_%d" % peer
	if actors.has(aid) and is_instance_valid(actors[aid]):
		actors[aid].queue_free()
		actors.erase(aid)
	var hp_val := 100.0
	if is_simulation_authority():
		if peer == my_peer_id:
			_create_local_player(aid, pname, team, class_id, peer, spawn_pos, yaw)
		else:
			_create_proxy_player(aid, pname, team, class_id, peer, spawn_pos, yaw)
		if _is_net_active():
			rpc("rpc_actor_spawned", peer, aid, pname, team, class_id, spawn_pos, yaw, hp_val)
	else:
		if peer == my_peer_id:
			_create_local_player(aid, pname, team, class_id, peer, spawn_pos, yaw)
		else:
			_create_proxy_player(aid, pname, team, class_id, peer, spawn_pos, yaw)
	player_classes[peer] = class_id
	player_teams[peer] = team
	player_names[peer] = pname
	respawn_available_at[peer] = 0.0
	_dead_processed.erase(aid)


func _create_local_player(aid: String, pname: String, team: int, class_id: String, peer: int, spawn_pos: Vector3, yaw: float) -> void:
	var p := TacticalPlayer.new()
	p.name = "LocalPlayer"
	p.main = self
	p.setup(aid, pname, team, class_id, peer, true)
	p.apply_settings(settings)
	world_holder.add_child(p)
	actors[aid] = p
	players_by_peer[peer] = p
	local_player = p
	p.revive_at_spawn(spawn_pos, yaw)
	_hud_nearest_vehicle = null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if hud != null:
		hud.on_local_spawn()
	selected_class = class_id
	selected_team = team


func _create_proxy_player(aid: String, pname: String, team: int, class_id: String, peer: int, spawn_pos: Vector3, yaw: float) -> void:
	var p := TacticalPlayer.new()
	p.name = "Remote_%d" % peer
	p.main = self
	p.setup(aid, pname, team, class_id, peer, false)
	world_holder.add_child(p)
	p.global_position = spawn_pos
	p.alive = true
	p.hp = 100.0
	p.look_yaw = yaw
	p.rotation.y = yaw
	if p.visual != null:
		p.visual.visible = true
	actors[aid] = p
	players_by_peer[peer] = p
	p.apply_proxy_state(spawn_pos, yaw, 0.0, 0, 100.0)


@rpc("authority", "call_remote", "reliable")
func rpc_actor_spawned(peer: int, aid: String, pname: String, team: int, class_id: String, spawn_pos: Vector3, yaw: float, hp_val: float) -> void:
	if not is_instance_valid(self):
		return
	if actors.has(aid) and is_instance_valid(actors[aid]):
		actors[aid].queue_free()
		actors.erase(aid)
	if peer == my_peer_id:
		_create_local_player(aid, pname, team, class_id, peer, spawn_pos, yaw)
		if local_player != null:
			local_player.hp = hp_val
	else:
		_create_proxy_player(aid, pname, team, class_id, peer, spawn_pos, yaw)
	player_teams[peer] = team
	player_classes[peer] = class_id
	player_names[peer] = pname
	respawn_available_at[peer] = 0.0
	_dead_processed.erase(aid)


# ---------------------------------------------------------------------------
# Bot population, snapshots and lifecycle
# ---------------------------------------------------------------------------

func _spawn_initial_bots() -> void:
	var counts: Array = [7, 8] if not is_online else [8, 8]
	for team in [0, 1]:
		for i in range(counts[team]):
			var spawn := _compute_spawn_point(team, "base")
			if spawn.is_empty():
				continue
			_create_bot_local(team, i, spawn["pos"], spawn["yaw"], false)


func _bot_name(team: int, index: int) -> String:
	var arr: Array = GameData.BOT_NAMES_VANGUARD if team == 0 else GameData.BOT_NAMES_LEGION
	return "%s-%02d" % [arr[index % arr.size()], index + 1]


func _bot_class(index: int) -> String:
	return GameData.BOT_CLASSES[index % GameData.BOT_CLASSES.size()]


func _create_bot_local(team: int, index: int, spawn_pos: Vector3, yaw: float, proxy: bool) -> TacticalBot:
	var aid := "b_%d_%d" % [team, index]
	if bot_by_id.has(aid) and is_instance_valid(bot_by_id[aid]):
		return bot_by_id[aid]
	var b := TacticalBot.new()
	b.name = "Bot_%s" % aid
	b.main = self
	b.setup(aid, _bot_name(team, index), team, _bot_class(index), index, proxy, spawn_pos, yaw)
	world_holder.add_child(b)
	b.global_position = spawn_pos
	b.rotation.y = yaw
	if not proxy:
		bot_by_id[aid] = b
	else:
		bot_by_id[aid] = b
	bots.append(b)
	b.think_timer = 0.15 + fmod(float(index) * 0.37, 1.2)
	return b


func _trim_bots_to_team_limit(team: int) -> void:
	var humans := 0
	for p in player_teams.keys():
		if int(player_teams[p]) == team:
			humans += 1
	while true:
		var team_bots: Array[TacticalBot] = []
		for b in bots:
			if is_instance_valid(b) and b.team == team:
				team_bots.append(b)
		if humans + team_bots.size() <= MAX_TEAM_SIZE:
			break
		var chosen: TacticalBot = null
		for b in team_bots:
			if not b.alive:
				chosen = b
				break
		if chosen == null:
			chosen = team_bots[team_bots.size() - 1]
		_remove_bot(chosen.actor_id)


func _remove_bot(aid: String) -> void:
	if not bot_by_id.has(aid):
		return
	var b = bot_by_id[aid]
	bot_by_id.erase(aid)
	bots.erase(b)
	if b != null and is_instance_valid(b):
		b.queue_free()
	if _is_net_active() and is_simulation_authority():
		rpc("rpc_bot_removed", aid)


@rpc("authority", "call_remote", "reliable")
func rpc_bot_removed(aid: String) -> void:
	if bot_by_id.has(aid):
		var b = bot_by_id[aid]
		bot_by_id.erase(aid)
		bots.erase(b)
		if b != null and is_instance_valid(b):
			b.queue_free()


@rpc("authority", "call_remote", "reliable")
func rpc_bot_spawn(aid: String, bname: String, team: int, class_id: String, index: int, pos: Vector3, yaw: float, hp_val: float) -> void:
	if world_holder == null:
		return
	var b := TacticalBot.new()
	b.name = "Bot_%s" % aid
	b.main = self
	b.setup(aid, bname, team, class_id, index, true, pos, yaw)
	b.display_name = bname
	world_holder.add_child(b)
	b.global_position = pos
	b.rotation.y = yaw
	b.aim_yaw = yaw
	b.hp = hp_val
	bot_by_id[aid] = b
	bots.append(b)


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_bot_snapshot(snaps: Array) -> void:
	for snap in snaps:
		if snap is Array and snap.size() >= 6:
			var aid: String = snap[0]
			if bot_by_id.has(aid) and is_instance_valid(bot_by_id[aid]):
				bot_by_id[aid].apply_proxy_snapshot(snap)


func _send_bot_snapshots() -> void:
	if not _is_net_active():
		return
	var snaps: Array = []
	for b in bots:
		if is_instance_valid(b):
			snaps.append(b.get_proxy_snapshot())
	if not snaps.is_empty():
		rpc("rpc_bot_snapshot", snaps)


@rpc("authority", "call_remote", "reliable")
func rpc_bot_died(aid: String) -> void:
	if not bot_by_id.has(aid):
		return
	var b: TacticalBot = bot_by_id[aid]
	if b == null or not is_instance_valid(b):
		return
	b.alive = false
	b.hp = 0.0
	b.collision_layer = 0
	if b.visual != null:
		b.visual.visible = false


func request_bot_respawn(bot: TacticalBot) -> void:
	if not is_simulation_authority() or not match_running or match_ended:
		return
	var team := bot.team
	var spawn := _compute_spawn_point(team, "base")
	if not spawn.is_empty():
		bot.respawn_at_point(spawn["pos"], spawn["yaw"])
	if _is_net_active() and is_host:
		# The next bot snapshot restores proxy visibility after reliable spawn sync.
		rpc("rpc_bot_respawned", bot.actor_id, spawn.get("pos", bot.global_position), spawn.get("yaw", 0.0))


@rpc("authority", "call_remote", "reliable")
func rpc_bot_respawned(aid: String, pos: Vector3, yaw: float) -> void:
	if not bot_by_id.has(aid):
		return
	var b: TacticalBot = bot_by_id[aid]
	if b == null or not is_instance_valid(b):
		return
	b._proxy_target_pos = pos
	b._proxy_target_yaw = yaw
	b.global_position = pos
	b.alive = true
	b.hp = b.max_hp
	b.aim_yaw = yaw
	b.rotation.y = yaw
	b.collision_layer = 2
	if b.visual != null:
		b.visual.visible = true


func on_bot_killed(bot: TacticalBot) -> void:
	if not is_simulation_authority() or bot == null:
		return
	debug_bot_kills += 1
	var killer_id := bot._last_attacker_id
	var killer_name := bot._last_attacker_name
	var killer_team := bot._last_attacker_team
	var weapon_name := bot._last_weapon
	var headshot := bot._last_headshot
	if killer_name == "":
		killer_name = "UNKNOWN"
		killer_team = -1
	tickets[bot.team] = maxi(0, tickets[bot.team] - 1)
	_push_kill_feed(killer_name, killer_team, bot.display_name, bot.team, weapon_name, headshot)
	if killer_team >= 0 and killer_team != bot.team:
		if killer_id.begins_with("b_"):
			if bot_by_id.has(killer_id) and is_instance_valid(bot_by_id[killer_id]):
				var kb: TacticalBot = bot_by_id[killer_id]
				kb.kills += 1
				kb.score += 100 + (25 if headshot else 0)
		elif actors.has(killer_id) and is_instance_valid(actors[killer_id]):
			var ka: TacticalPlayer = actors[killer_id]
			debug_human_kills += 1
			ka.kills += 1
			ka.score += 100 + (25 if headshot else 0)
			if ka == local_player:
				if hud != null:
					hud.hit_confirm(headshot, true)
				play_local_sfx("kill_confirm", -3.0)
			elif is_online and ka.peer_id != my_peer_id:
				rpc_id(ka.peer_id, "rpc_kill_confirm", headshot)
	if _is_net_active():
		rpc("rpc_bot_died", bot.actor_id)


# ---------------------------------------------------------------------------
# Match state synchronisation
# ---------------------------------------------------------------------------

func _match_state_dict() -> Dictionary:
	var pts: Array = []
	for p in points:
		pts.append({"o": int(p["owner"]), "c": int(p["capturing_team"]), "p": float(p["progress"]), "ct": bool(p["contested"])})
	var rall: Array = []
	for rid in rallies.keys():
		var r: Dictionary = rallies[rid].duplicate(true)
		rall.append(r)
	return {
		"t": match_elapsed, "tl": match_time_left, "tickets": [tickets[0], tickets[1]],
		"points": pts, "rallies": rall, "running": match_running, "ended": match_ended, "winner": winner,
	}


func _build_scoreboard_compact() -> Array:
	var board: Array = []
	for a in actors.values():
		if a != null and is_instance_valid(a) and a is TacticalPlayer:
			board.append([a.team, a.display_name, str(GameData.CLASS_INFO.get(a.class_id, GameData.CLASS_INFO["rifleman"])["tag"]), a.kills, a.deaths, a.captures, a.score, false, a.peer_id])
	for b in bots:
		if b != null and is_instance_valid(b):
			board.append([b.team, b.display_name, str(GameData.CLASS_INFO.get(b.class_id, GameData.CLASS_INFO["rifleman"])["tag"]), b.kills, b.deaths, b.captures, b.score, true, 0])
	return board


func _send_scoreboard() -> void:
	if not _is_net_active() or not is_simulation_authority():
		return
	rpc("rpc_scoreboard", _build_scoreboard_compact())


@rpc("authority", "call_remote", "reliable")
func rpc_scoreboard(board: Array) -> void:
	scoreboard_remote = board


func _send_match_state() -> void:
	if not _is_net_active() or not is_simulation_authority():
		return
	rpc("rpc_match_state", _match_state_dict())


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_match_state(state: Dictionary) -> void:
	_apply_match_state(state)


func _apply_match_state(state: Dictionary) -> void:
	if state.is_empty() or not is_instance_valid(self):
		return
	match_elapsed = float(state.get("t", match_elapsed))
	match_time_left = float(state.get("tl", match_time_left))
	var tks: Array = state.get("tickets", [tickets[0], tickets[1]])
	if tks.size() >= 2:
		tickets[0] = int(tks[0])
		tickets[1] = int(tks[1])
	var pts: Array = state.get("points", [])
	for i in range(mini(pts.size(), points.size())):
		var ps: Dictionary = pts[i]
		points[i]["owner"] = int(ps.get("o", -1))
		points[i]["capturing_team"] = int(ps.get("c", -1))
		points[i]["progress"] = float(ps.get("p", 0.0))
		points[i]["contested"] = bool(ps.get("ct", false))
		if world != null:
			world.set_point_state(i, int(points[i]["owner"]), int(points[i]["capturing_team"]), float(points[i]["progress"]), bool(points[i]["contested"]))
	_reconcile_rallies(state.get("rallies", []))
	if bool(state.get("ended", false)) and not match_ended:
		match_running = false
		match_ended = true
		winner = int(state.get("winner", -1))
		_show_match_end_ui()


func sync_local_player(player: TacticalPlayer) -> void:
	if player == null or not is_online:
		return
	var now := Time.get_ticks_msec() * 0.001
	if now - _player_sync_timer < 0.05:
		return
	_player_sync_timer = now
	var snap := player.network_snapshot()
	if is_host:
		if _is_net_active():
			rpc("rpc_peer_state", my_peer_id, snap[0], snap[1], snap[2], snap[3], snap[4])
	else:
		rpc_id(1, "server_player_state", snap[0], snap[1], snap[2], snap[3], snap[4])


@rpc("any_peer", "call_remote", "unreliable_ordered")
func server_player_state(pos: Vector3, yaw: float, pitch: float, flags: int, hp_val: float) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if players_by_peer.has(sender) and is_instance_valid(players_by_peer[sender]):
		var actor: TacticalPlayer = players_by_peer[sender]
		if actor.is_proxy:
			actor.apply_proxy_state(pos, yaw, pitch, flags, hp_val)
			if _is_net_active():
				rpc("rpc_peer_state", sender, pos, yaw, pitch, flags, hp_val)


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_peer_state(peer: int, pos: Vector3, yaw: float, pitch: float, flags: int, hp_val: float) -> void:
	if peer == my_peer_id:
		return
	if players_by_peer.has(peer) and is_instance_valid(players_by_peer[peer]):
		var actor: TacticalPlayer = players_by_peer[peer]
		if actor.is_proxy:
			actor.apply_proxy_state(pos, yaw, pitch, flags, hp_val)


# ---------------------------------------------------------------------------
# Lobby / ENet connection handling
# ---------------------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if is_host and is_online:
		# The client introduces itself via client_hello; do not add unauthenticated slots.
		pass


func _on_connected_to_server() -> void:
	if app_state != AppState.CONNECTING:
		return
	my_peer_id = multiplayer.get_unique_id()
	if menu_ui != null:
		menu_ui.show_connecting("SYNCING WITH HOST...")
	rpc_id(1, "client_hello", player_name, selected_class)


func _on_connection_failed() -> void:
	_close_network_peer()
	app_state = AppState.MENU
	if menu_ui != null:
		if menu_ui._connecting_overlay != null:
			menu_ui._connecting_overlay.visible = false
		menu_ui.show_status("CONNECTION FAILED  //  CHECK RADMIN VPN AND UDP %d" % _host_port, true)


func _on_server_disconnected() -> void:
	if app_state == AppState.MATCH or app_state == AppState.CONNECTING:
		_close_network_peer()
		_show_menu()
		if menu_ui != null:
			menu_ui.show_status("DISCONNECTED FROM HOST", true)


func _on_peer_disconnected(id: int) -> void:
	if not is_host or not is_online:
		return
	var aid := "p_%d" % id
	var pname := str(player_names.get(id, "PLAYER"))
	# Release any occupied vehicle.
	var drv_veh := _vehicle_for_peer(id)
	if drv_veh != null:
		drv_veh.driver_peer = 0
		drv_veh.driver_actor_id = ""
		drv_veh.clear_inputs()
		drv_veh.local_exit()
		broadcast_vehicle_state(drv_veh)
	if actors.has(aid):
		if actors[aid] != null and is_instance_valid(actors[aid]):
			actors[aid].queue_free()
		actors.erase(aid)
	players_by_peer.erase(id)
	player_teams.erase(id)
	player_classes.erase(id)
	player_names.erase(id)
	respawn_available_at.erase(id)
	if _is_net_active():
		rpc("rpc_actor_removed", aid)
		rpc("rpc_notify", "%s DISCONNECTED" % pname, UiKit.MUTED, 3.0)


@rpc("authority", "call_remote", "reliable")
func rpc_actor_removed(aid: String) -> void:
	if actors.has(aid):
		if actors[aid] != null and is_instance_valid(actors[aid]):
			actors[aid].queue_free()
		actors.erase(aid)


@rpc("any_peer", "call_remote", "reliable")
func client_hello(pname: String, class_id: String) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	var clean := _clean_name(pname)
	if not GameData.CLASS_INFO.has(class_id):
		class_id = "rifleman"
	player_names[sender] = clean
	player_teams[sender] = _choose_team_for_new_peer()
	player_classes[sender] = class_id
	respawn_available_at[sender] = 0.0
	var welcome := _match_state_dict()
	welcome["my_team"] = int(player_teams[sender])
	var assignments: Dictionary = {}
	for p in player_teams.keys():
		assignments[str(p)] = {"name": str(player_names.get(p, "RECRUIT")), "team": int(player_teams[p]), "class": str(player_classes.get(p, "rifleman"))}
	welcome["assignments"] = assignments
	welcome["my_name"] = clean
	rpc_id(sender, "client_welcome", welcome)
	rpc_id(sender, "rpc_scoreboard", _build_scoreboard_compact())
	# Full state follows over the same reliable channel.
	for b in bots:
		if is_instance_valid(b):
			rpc_id(sender, "rpc_bot_spawn", b.actor_id, b.display_name, b.team, b.class_id, b.bot_index, b.global_position, b.aim_yaw, b.hp)
	for aid in actors.keys():
		var a = actors[aid]
		if a != null and is_instance_valid(a):
			rpc_id(sender, "rpc_actor_spawned", a.peer_id, a.actor_id, a.display_name, a.team, a.class_id, a.global_position, a.look_yaw, a.hp)
	for v in vehicles.values():
		if v != null and is_instance_valid(v):
			rpc_id(sender, "rpc_vehicle_snapshot", v.vehicle_id, v.global_position, v.rotation.y, v.turret_yaw, v.turret_pitch, v.hp, v.alive, v.driver_peer)
	for rid in rallies.keys():
		rpc_id(sender, "rpc_rally_added", rallies[rid].duplicate(true))
	notify("%s JOINED THE FIGHT" % clean, UiKit.TEAL, 3.0)


@rpc("authority", "call_remote", "reliable")
func client_welcome(welcome: Dictionary) -> void:
	if is_host:
		return
	_pending_welcome = welcome
	my_peer_id = multiplayer.get_unique_id()
	player_name = _clean_name(str(welcome.get("my_name", player_name)))
	selected_team = int(welcome.get("my_team", 0))
	player_teams.clear()
	player_classes.clear()
	player_names.clear()
	var assignments: Dictionary = welcome.get("assignments", {})
	for k in assignments.keys():
		var info: Dictionary = assignments[k]
		var pid := int(k)
		player_teams[pid] = int(info.get("team", 0))
		player_classes[pid] = str(info.get("class", "rifleman"))
		player_names[pid] = str(info.get("name", "RECRUIT"))
		respawn_available_at[pid] = 0.0
	_begin_match_setup()
	# _begin_match_setup only spawns bots when simulation authority; clients wait for sync.
	app_state = AppState.MATCH
	# Restore the synced snapshot on top of the freshly built match.
	_apply_match_state(welcome)
	if hud != null:
		hud.on_match_started()
	notify("CONNECTED  //  %s  //  TEAM %s" % [_server_name, GameData.TEAM_NAMES[selected_team]], UiKit.TEAL, 5.0)


# ---------------------------------------------------------------------------
# Objectives, tickets and match end
# ---------------------------------------------------------------------------

func _update_capture(delta: float) -> void:
	if world == null or points.is_empty():
		return
	for i in range(points.size()):
		var p: Dictionary = points[i]
		var center: Vector3 = p["world_pos"]
		var counts := [0, 0]
		for a in actors.values():
			if a == null or not is_instance_valid(a) or not a.alive:
				continue
			var d := Vector2(a.global_position.x - center.x, a.global_position.z - center.z).length()
			if d <= GameData.CAPTURE_RADIUS and absf(a.global_position.y - center.y) < 8.0:
				counts[a.team] += 1
		for b in bots:
			if b == null or not is_instance_valid(b) or not b.alive:
				continue
			var d := Vector2(b.global_position.x - center.x, b.global_position.z - center.z).length()
			if d <= GameData.CAPTURE_RADIUS and absf(b.global_position.y - center.y) < 8.0:
				counts[b.team] += 1
		p["counts"] = counts
		var owner: int = int(p["owner"])
		var cap_team: int = int(p["capturing_team"])
		var progress: float = float(p["progress"])
		var contested: bool = counts[0] > 0 and counts[1] > 0
		p["contested"] = contested
		if contested:
			# Progress freezes while both sides contest the objective.
			pass
		elif counts[0] > 0 or counts[1] > 0:
			var team := 0 if counts[0] > 0 else 1
			var n: int = counts[team]
			if owner == team:
				if progress > 0.0:
					progress = maxf(0.0, progress - delta * 0.20)
					if progress <= 0.0:
						cap_team = -1
				else:
					cap_team = -1
			else:
				if cap_team != team:
					if progress > 0.0:
						progress = maxf(0.0, progress - delta * 0.55)
						if progress <= 0.0:
							cap_team = team
					else:
						cap_team = team
				else:
					var rate := (1.0 + 0.35 * float(n - 1)) / GameData.CAPTURE_TIME
					progress += delta * rate
					if progress >= 1.0:
						_capture_point(i, team)
						owner = team
						progress = 0.0
						cap_team = -1
						for c in actors.values():
							if c != null and is_instance_valid(c) and c.alive and c.team == team:
								c.captures += 1
								c.score += 50
		else:
			if progress > 0.0:
				progress = maxf(0.0, progress - delta * 0.045)
				if progress <= 0.0:
					cap_team = -1
			else:
				cap_team = -1
		p["owner"] = owner
		p["capturing_team"] = cap_team
		p["progress"] = clampf(progress, 0.0, 1.0)
		world.set_point_state(i, owner, cap_team, float(p["progress"]), contested)


func _capture_point(index: int, team: int) -> void:
	var p: Dictionary = points[index]
	p["owner"] = team
	var enemy := 1 - team
	tickets[enemy] = maxi(0, tickets[enemy] - 8)
	var msg := "%s CAPTURED %s // %s" % [GameData.TEAM_NAMES[team], p["letter"], p["name"]]
	_broadcast_notify(msg, GameData.TEAM_COLORS[team].lightened(0.15), 4.0)
	_push_kill_feed("", -1, "", -1, "", false, "capture", msg)
	play_local_sfx("capture_complete", -4.0)
	if _is_net_active():
		rpc("rpc_fx_capture", index, team)


@rpc("authority", "call_remote", "reliable")
func rpc_fx_capture(index: int, team: int) -> void:
	if world != null and index >= 0 and index < points.size():
		world.set_point_state(index, team, -1, 0.0, false)
	play_local_sfx("capture_complete", -6.0)


func _apply_ticket_bleed() -> void:
	var c0 := 0
	var c1 := 0
	for p in points:
		if int(p["owner"]) == 0:
			c0 += 1
		elif int(p["owner"]) == 1:
			c1 += 1
	if c0 > c1:
		tickets[1] = maxi(0, tickets[1] - (c0 - c1))
	elif c1 > c0:
		tickets[0] = maxi(0, tickets[0] - (c1 - c0))


func _check_match_end() -> void:
	if match_ended or not match_running:
		return
	var end := false
	var win := -1
	if tickets[0] <= 0 or tickets[1] <= 0:
		end = true
		if tickets[0] <= 0 and tickets[1] > 0:
			win = 1
		elif tickets[1] <= 0 and tickets[0] > 0:
			win = 0
		elif tickets[0] <= 0 and tickets[1] <= 0:
			# Simultaneous depletion: control of the battlefield breaks the tie.
			if tickets[0] > tickets[1]:
				win = 0
			elif tickets[1] > tickets[0]:
				win = 1
			else:
				win = _leader_by_points()
	elif match_time_left <= 0.0:
		end = true
		if tickets[0] > tickets[1]:
			win = 0
		elif tickets[1] > tickets[0]:
			win = 1
		else:
			win = _leader_by_points()
	if end:
		_finish_match(win)


func _leader_by_points() -> int:
	var c0 := 0
	var c1 := 0
	for p in points:
		if int(p["owner"]) == 0:
			c0 += 1
		elif int(p["owner"]) == 1:
			c1 += 1
	if c0 > c1:
		return 0
	if c1 > c0:
		return 1
	return -1


func _finish_match(win: int) -> void:
	if match_ended:
		return
	match_ended = true
	match_running = false
	winner = win
	if _is_net_active() and is_host:
		rpc("rpc_match_ended", win, tickets[0], tickets[1])
	_show_match_end_ui()


@rpc("authority", "call_remote", "reliable")
func rpc_match_ended(win: int, _t0: int, _t1: int) -> void:
	match_ended = true
	match_running = false
	winner = win
	_show_match_end_ui()


func _show_match_end_ui() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if local_player != null and is_instance_valid(local_player):
		if local_player.driving_vehicle != null:
			_exit_vehicle_local_cleanup(local_player.driving_vehicle)
	if hud != null:
		hud.show_match_end(winner, tickets)
	play_local_sfx("radio_beep_double", -3.0)


# ---------------------------------------------------------------------------
# Combat: hitscan, rockets, suppression, damage routing
# ---------------------------------------------------------------------------

func player_fired(shooter: TacticalPlayer, origin: Vector3, dir: Vector3, weapon_id: String, slot: int) -> void:
	if shooter == null:
		return
	if is_simulation_authority():
		_resolve_shot(shooter, origin, dir, weapon_id)
	elif _is_net_active():
		rpc_id(1, "server_player_shot", origin, dir, slot)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func server_player_shot(origin: Vector3, dir: Vector3, slot: int) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players_by_peer.has(sender):
		return
	var shooter: TacticalPlayer = players_by_peer[sender]
	if shooter == null or not is_instance_valid(shooter) or not shooter.alive:
		return
	if slot < 0 or slot >= shooter.weapons.size():
		return
	# Keep a sanity envelope around the asserted muzzle origin.
	if shooter.global_position.distance_to(origin) > 3.5:
		return
	_resolve_shot(shooter, origin, dir.normalized(), shooter.weapons[slot])


func bot_fired(bot: TacticalBot, origin: Vector3, dir: Vector3, weapon_id: String) -> void:
	if not is_simulation_authority():
		return
	_resolve_shot(bot, origin, dir, weapon_id)


func broadcast_bot_shoot_audio(_bot: TacticalBot, _weapon_id: String) -> void:
	# Shot effects and spatial audio are emitted by the shot resolver.
	pass


func _resolve_shot(shooter, origin: Vector3, dir: Vector3, weapon_id: String) -> void:
	if not is_simulation_authority() or world_holder == null:
		return
	var spec: Dictionary = GameData.WEAPONS.get(weapon_id, GameData.WEAPONS["v_carbine"])
	debug_shots += 1
	var attacker_team: int = int(shooter.team)
	var attacker_id: String = str(shooter.actor_id)
	var attacker_name: String = str(shooter.display_name)
	var attacker_peer: int = int(shooter.peer_id) if shooter is TacticalPlayer else 0
	var is_local_shooter: bool = shooter == local_player
	var range_m: float = float(spec["range"])
	var space := world_holder.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * range_m, 1 | 2 | 4)
	q.collide_with_areas = false
	if shooter is CollisionObject3D:
		q.exclude = [shooter.get_rid()]
	var hit := space.intersect_ray(q)

	if bool(spec.get("rocket", false)):
		var end_pos: Vector3 = hit.get("position", origin + dir * range_m)
		var direct_vehicle = hit.get("collider") if not hit.is_empty() else null
		_apply_explosion(attacker_team, attacker_id, attacker_name, attacker_peer, spec["name"], end_pos, float(spec["damage"]), float(spec.get("blast", 7.0)), attacker_id)
		if direct_vehicle is TacticalVehicle and direct_vehicle.team != attacker_team:
			direct_vehicle.take_hit(float(spec["damage"]) * 1.5, attacker_peer, attacker_id, attacker_name, true)
		_broadcast_fx_explosion(end_pos, float(spec.get("blast", 7.0)))
		_send_shot_feedback(shooter, true, false, false, float(spec["damage"]))
		# Rocket launch feedback for observers (the local shooter already played it).
		if _is_net_active():
			rpc("rpc_fx_shot", origin, end_pos, true, "rocket", weapon_id)
		if not is_local_shooter:
			_make_audio_3d(_load_sfx_stream("rocket_fire"), origin, -1.0, randf_range(0.94, 1.05), 140.0)
		return

	var end_pos := origin + dir * range_m
	var hit_any := false
	var headshot := false
	var killed := false
	var dealt := 0.0
	var hit_kind := "none"
	var hit_pos := Vector3.ZERO
	var hit_normal := Vector3.UP
	if not hit.is_empty():
		end_pos = hit["position"]
		hit_pos = hit["position"]
		hit_normal = hit.get("normal", Vector3.UP)
		var collider = hit["collider"]
		if collider is TacticalVehicle:
			hit_kind = "vehicle"
			if collider.team != attacker_team and collider.alive:
				collider.take_hit(float(spec["damage"]), attacker_peer, attacker_id, attacker_name, false)
				hit_any = true
				dealt = float(spec["damage"]) * 0.16
		elif collider.has_method("take_hit"):
			var target = collider
			if target.team != attacker_team and target.alive:
				var target_dist: float = origin.distance_to(hit["position"])
				var falloff: float = clampf(1.0 - maxf(0.0, target_dist - 45.0) / 220.0, 0.52, 1.0)
				var crouch_flag = target.get("is_crouch")
				var threshold := 1.02 if (crouch_flag != null and bool(crouch_flag)) else 1.42
				headshot = hit["position"].y - target.global_position.y > threshold
				var dmg: float = float(spec["damage"]) * falloff
				if headshot:
					dmg *= float(spec["head_mult"])
				dmg = minf(dmg, 260.0)
				dealt = dmg
				hit_any = true
				hit_kind = "flesh"
				killed = target.take_hit(dmg, attacker_id, attacker_name, attacker_team, spec["name"], headshot, hit["position"], dir)
				debug_hits += 1
			else:
				hit_kind = "world"
		else:
			hit_kind = "world"
		if hit_kind == "world" or hit_kind == "vehicle" and not hit_any:
			hit_normal = hit.get("normal", Vector3.UP)

	# Near-miss suppression: rounds passing close shake the target's aim.
	var supp_amount: float = float(spec.get("suppression", 0.82))
	_apply_suppression_to_targets(attacker_team, origin, dir, range_m, supp_amount, attacker_id)
	_send_shot_feedback(shooter, hit_any, headshot, killed, dealt)
	_play_shot_fx_local(origin, end_pos, spec, hit_pos, hit_normal, hit_kind, is_local_shooter)
	if _is_net_active():
		rpc("rpc_fx_shot", origin, end_pos, false, hit_kind, weapon_id)


func _apply_suppression_to_targets(attacker_team: int, origin: Vector3, dir: Vector3, max_dist: float, amount: float, attacker_id: String) -> void:
	var candidates: Array = []
	for a in actors.values():
		if a != null and is_instance_valid(a):
			candidates.append(a)
	for b in bots:
		if b != null and is_instance_valid(b):
			candidates.append(b)
	for c in candidates:
		if not c.alive or c.team == attacker_team:
			continue
		if c is TacticalPlayer and c.actor_id == attacker_id:
			continue
		var center: Vector3 = c.get_center_position()
		var rel := center - origin
		var t := rel.dot(dir)
		if t < 2.5 or t > max_dist:
			continue
		var closest := origin + dir * t
		if closest.distance_to(center) > 2.35:
			continue
		if c is TacticalPlayer:
			if c == local_player:
				c.apply_suppression(amount)
			elif c.is_proxy and _is_net_active():
				rpc_id(c.peer_id, "rpc_apply_suppression", amount)
		else:
			c.apply_suppression(amount * 0.85)


func _send_shot_feedback(shooter, hit_any: bool, headshot: bool, killed: bool, damage: float) -> void:
	if not hit_any:
		return
	if shooter == local_player:
		if not killed and hud != null:
			hud.hit_confirm(headshot, false)
			play_local_sfx("headshot" if headshot else "hitmarker", -4.5)
	elif shooter is TacticalPlayer and is_online and shooter.peer_id != my_peer_id:
		rpc_id(shooter.peer_id, "rpc_shot_feedback", true, headshot, false, damage)


@rpc("authority", "call_remote", "reliable")
func rpc_shot_feedback(hit_any: bool, headshot: bool, killed: bool, _damage: float) -> void:
	if hit_any and hud != null:
		hud.hit_confirm(headshot, killed)
		play_local_sfx("headshot" if headshot else "hitmarker", -4.5)


@rpc("authority", "call_remote", "reliable")
func rpc_kill_confirm(headshot: bool) -> void:
	if hud != null:
		hud.hit_confirm(headshot, true)
	play_local_sfx("kill_confirm", -3.0)


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_apply_suppression(amount: float) -> void:
	if local_player != null and is_instance_valid(local_player) and local_player.alive:
		local_player.apply_suppression(amount)


func _apply_explosion(attacker_team: int, attacker_id: String, attacker_name: String, attacker_peer: int, weapon_name: String, center: Vector3, base_damage: float, radius: float, exclude_id: String) -> void:
	var targets: Array = []
	for a in actors.values():
		if a != null and is_instance_valid(a):
			targets.append(a)
	for b in bots:
		if b != null and is_instance_valid(b):
			targets.append(b)
	for c in targets:
		if not c.alive or c.team == attacker_team or c.actor_id == exclude_id:
			continue
		var d: float = c.get_center_position().distance_to(center)
		if d > radius:
			continue
		var dmg: float = maxf(28.0, base_damage * (1.0 - 0.68 * (d / maxf(radius, 0.1))))
		var dir: Vector3 = (c.get_center_position() - center).normalized()
		if dir.length() < 0.1:
			dir = Vector3.UP
		c.take_hit(dmg, attacker_id, attacker_name, attacker_team, weapon_name, false, center, dir)
	for v in vehicles.values():
		if v == null or not is_instance_valid(v) or not v.alive:
			continue
		if v.team == attacker_team:
			continue
		var vd: float = v.global_position.distance_to(center)
		if vd <= radius * 1.4 + 2.5:
			v.take_hit(base_damage, attacker_peer, attacker_id, attacker_name, true)


func server_damage_peer(peer: int, dmg: float, attacker_id: String, attacker_name: String, attacker_team: int, weapon_name: String, headshot: bool) -> void:
	if not is_simulation_authority() or not is_online:
		return
	if not players_by_peer.has(peer):
		return
	var actor: TacticalPlayer = players_by_peer[peer]
	if actor == null or not is_instance_valid(actor) or not actor.alive:
		return
	var dir := Vector3.ZERO
	if players_by_peer.has(peer) and actors.has(attacker_id):
		dir = (actor.get_center_position() - actors[attacker_id].global_position).normalized()
	rpc_id(peer, "rpc_apply_damage", dmg, attacker_id, attacker_name, attacker_team, weapon_name, headshot, dir)


@rpc("authority", "call_remote", "reliable")
func rpc_apply_damage(dmg: float, attacker_id: String, attacker_name: String, attacker_team: int, weapon_name: String, headshot: bool, direction: Vector3) -> void:
	if local_player != null and is_instance_valid(local_player) and local_player.alive:
		local_player.apply_damage_local(dmg, attacker_id, attacker_name, attacker_team, weapon_name, headshot, false, Vector3.ZERO, direction)


func on_local_player_damaged(player: TacticalPlayer, amount: float, _attacker_id: String, attacker_name: String, attacker_team: int, headshot: bool, direction: Vector3) -> void:
	if player != local_player:
		return
	if hud != null:
		hud.on_local_damage(attacker_name, attacker_team, amount, headshot, direction)
	if amount > 3.0:
		play_local_sfx("hit_flesh", -5.0, 0.85 if not headshot else 0.65)


func on_player_died(player: TacticalPlayer, attacker_id: String, attacker_name: String, attacker_team: int, weapon_name: String, headshot: bool) -> void:
	if player == null or player != local_player:
		return
	if player.driving_vehicle != null:
		_exit_vehicle_local_cleanup(player.driving_vehicle)
	player.respawn_at = match_elapsed + GameData.RESPAWN_TIME
	if is_simulation_authority():
		_handle_actor_died(player.actor_id, attacker_id, attacker_name, attacker_team, weapon_name, headshot)
	elif _is_net_active():
		rpc_id(1, "server_actor_died", player.actor_id, attacker_id, attacker_name, attacker_team, weapon_name, headshot)
	if hud != null:
		hud.on_local_death(attacker_name, attacker_team, weapon_name, headshot, GameData.RESPAWN_TIME)
	play_local_sfx("ticket_loss", -7.0, 0.85)


@rpc("any_peer", "call_remote", "reliable")
func server_actor_died(actor_id: String, killer_id: String, killer_name: String, killer_team: int, weapon_name: String, headshot: bool) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if actor_id != "p_%d" % sender:
		return
	_handle_actor_died(actor_id, killer_id, killer_name, killer_team, weapon_name, headshot)


func _handle_actor_died(actor_id: String, killer_id: String, killer_name: String, killer_team: int, weapon_name: String, headshot: bool) -> void:
	if not is_simulation_authority():
		return
	if not actors.has(actor_id) or not is_instance_valid(actors[actor_id]):
		return
	if _dead_processed.has(actor_id):
		return
	_dead_processed[actor_id] = true
	var victim: TacticalPlayer = actors[actor_id]
	var was_alive := victim.alive
	victim.alive = false
	if victim.visual != null:
		victim.visual.visible = false
	victim.collision_layer = 0
	var vteam: int = victim.team
	tickets[vteam] = maxi(0, tickets[vteam] - 1)
	var peer := victim.peer_id
	respawn_available_at[peer] = match_elapsed + GameData.RESPAWN_TIME
	if victim == local_player:
		victim.respawn_at = respawn_available_at[peer]
	var credited := false
	if killer_team >= 0 and killer_team != vteam:
		if actors.has(killer_id) and is_instance_valid(actors[killer_id]):
			var ka: TacticalPlayer = actors[killer_id]
			if ka.team == killer_team:
				ka.kills += 1
				ka.score += 100 + (25 if headshot else 0)
				credited = true
				if ka == local_player:
					if hud != null:
						hud.hit_confirm(headshot, true)
					play_local_sfx("kill_confirm", -3.0)
				elif is_online and ka.peer_id != my_peer_id:
					rpc_id(ka.peer_id, "rpc_kill_confirm", headshot)
		elif bot_by_id.has(killer_id) and is_instance_valid(bot_by_id[killer_id]):
			var kb: TacticalBot = bot_by_id[killer_id]
			if kb.team == killer_team:
				kb.kills += 1
				kb.score += 100 + (25 if headshot else 0)
				credited = true
	if not credited and killer_name == "":
		killer_name = "UNKNOWN"
	_push_kill_feed(killer_name, killer_team, victim.display_name, vteam, weapon_name, headshot)
	if _is_net_active():
		rpc("rpc_actor_died", actor_id)
	_check_match_end()


@rpc("authority", "call_remote", "reliable")
func rpc_actor_died(actor_id: String) -> void:
	if not actors.has(actor_id) or not is_instance_valid(actors[actor_id]):
		return
	var a = actors[actor_id]
	if a is TacticalPlayer:
		a.alive = false
		a.hp = 0.0
		a.collision_layer = 0
		if a.visual != null:
			a.visual.visible = false
		if a == local_player and a.viewmodel_holder != null:
			a.viewmodel_holder.visible = false


func _push_kill_feed(killer_name: String, killer_team: int, victim_name: String, victim_team: int, weapon_name: String, headshot: bool, kind: String = "kill", message: String = "") -> void:
	if hud != null:
		hud.add_kill_feed(killer_name, killer_team, victim_name, victim_team, weapon_name, headshot, kind, message)
	if _is_net_active() and is_simulation_authority():
		rpc("rpc_kill_feed", killer_name, killer_team, victim_name, victim_team, weapon_name, headshot, kind, message)


@rpc("authority", "call_remote", "reliable")
func rpc_kill_feed(killer_name: String, killer_team: int, victim_name: String, victim_team: int, weapon_name: String, headshot: bool, kind: String, message: String) -> void:
	if hud != null:
		hud.add_kill_feed(killer_name, killer_team, victim_name, victim_team, weapon_name, headshot, kind, message)


# ---------------------------------------------------------------------------
# Visual effects: tracers, impacts, explosions
# ---------------------------------------------------------------------------

func _play_shot_fx_local(origin: Vector3, end_pos: Vector3, spec: Dictionary, hit_pos: Vector3, hit_normal: Vector3, hit_kind: String, is_local_shooter: bool) -> void:
	_spawn_tracer(origin, end_pos, spec["tracer"], 0.028 if spec["class"] != "lmg" else 0.036, 0.065)
	if hit_kind == "world" or hit_kind == "flesh" or hit_kind == "vehicle":
		_spawn_impact(hit_pos, hit_normal, hit_kind)
	if not is_local_shooter:
		_make_audio_3d(_load_sfx_stream(str(spec["sound"])), origin, -1.0, randf_range(0.94, 1.06), 160.0)


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_fx_shot(origin: Vector3, end_pos: Vector3, rocket: bool, hit_kind: String, weapon_id: String) -> void:
	var spec: Dictionary = GameData.WEAPONS.get(weapon_id, GameData.WEAPONS["v_carbine"])
	if rocket:
		_spawn_tracer(origin, end_pos, Color("#ffb45e"), 0.075, 0.25)
		_make_audio_3d(_load_sfx_stream("rocket_fire"), origin, -2.0, randf_range(0.93, 1.05), 150.0)
		return
	_spawn_tracer(origin, end_pos, spec["tracer"], 0.028, 0.065)
	_make_audio_3d(_load_sfx_stream(str(spec["sound"])), origin, -1.0, randf_range(0.94, 1.06), 160.0)
	if hit_kind == "world":
		_spawn_impact(end_pos, Vector3.UP, "world")
	elif hit_kind == "flesh":
		_spawn_impact(end_pos, Vector3.UP, "flesh")
	elif hit_kind == "vehicle":
		_spawn_impact(end_pos, Vector3.UP, "vehicle")


func _spawn_tracer(from: Vector3, to: Vector3, color: Color, width: float, ttl: float) -> void:
	var d := from.distance_to(to)
	if d < 1.4 or world_holder == null or not is_instance_valid(world_holder):
		return
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, width, d)
	mi.mesh = mesh
	mi.material_override = ModelFactory.material(color.lightened(0.2), 0.8, 0.0, color, 3.2, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_holder.add_child(mi)
	var mid := (from + to) * 0.5
	mi.global_position = mid
	var dir := (to - from).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.97 else Vector3.RIGHT
	mi.look_at(to, up)
	_tracers.append({"node": mi, "ttl": ttl, "max": ttl})


func _spawn_impact(pos: Vector3, normal: Vector3, kind: String) -> void:
	if world_holder == null or not is_instance_valid(world_holder):
		return
	var parts := CPUParticles3D.new()
	parts.one_shot = true
	parts.explosiveness = 0.96
	parts.amount = 8 if kind == "world" else 6
	parts.lifetime = 0.34
	parts.randomness = 0.45
	parts.direction = normal if normal.length() > 0.1 else Vector3.UP
	parts.spread = 38.0
	parts.gravity = Vector3(0, -7.0, 0)
	parts.initial_velocity_min = 1.4
	parts.initial_velocity_max = 3.8
	parts.scale_amount_min = 0.035
	parts.scale_amount_max = 0.085
	var color := Color("#b9aa86")
	var emissive := false
	if kind == "flesh":
		color = Color("#7a1d18")
	elif kind == "vehicle":
		color = Color("#ffc46b")
		emissive = true
		parts.initial_velocity_max = 6.0
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 4
	mesh.rings = 2
	var mat := ModelFactory.material(color, 0.85, 0.0, color if emissive else Color(0, 0, 0), 3.0 if emissive else 0.0, emissive)
	mesh.material = mat
	parts.mesh = mesh
	parts.color = color
	parts.local_coords = false
	world_holder.add_child(parts)
	parts.global_position = pos + normal * 0.04
	parts.emitting = true
	var timer := get_tree().create_timer(1.2, false)
	timer.timeout.connect(parts.queue_free)
	if kind == "vehicle" or kind == "flesh":
		var l := OmniLight3D.new()
		l.light_color = Color("#ffb35e") if kind == "vehicle" else Color("#ff6c55")
		l.light_energy = 1.6 if kind == "vehicle" else 0.5
		l.omni_range = 3.1
		world_holder.add_child(l)
		l.global_position = pos + normal * 0.25
		_explosion_fx.append({"light": l, "ttl": 0.10, "energy": l.light_energy, "node": null})


func _broadcast_fx_explosion(pos: Vector3, radius: float) -> void:
	_spawn_explosion(pos, radius)
	if _is_net_active() and is_simulation_authority():
		rpc("rpc_fx_explosion", pos, radius)


@rpc("authority", "call_remote", "reliable")
func rpc_fx_explosion(pos: Vector3, radius: float) -> void:
	_spawn_explosion(pos, radius)


func _spawn_explosion(pos: Vector3, radius: float) -> void:
	if world_holder == null or not is_instance_valid(world_holder):
		return
	var root := Node3D.new()
	world_holder.add_child(root)
	root.global_position = pos
	# Fireball
	var fire := CPUParticles3D.new()
	fire.one_shot = true
	fire.explosiveness = 0.94
	fire.amount = 28
	fire.lifetime = 0.72
	fire.randomness = 0.55
	fire.direction = Vector3.UP
	fire.spread = 180.0
	fire.gravity = Vector3(0, -3.2, 0)
	fire.initial_velocity_min = 2.8
	fire.initial_velocity_max = radius * 1.5
	fire.scale_amount_min = 0.5
	fire.scale_amount_max = 1.25
	fire.damping_min = 5.0
	fire.damping_max = 8.0
	var fm := SphereMesh.new()
	fm.radius = 0.55
	fm.height = 1.1
	fm.radial_segments = 6
	fm.rings = 3
	fm.material = ModelFactory.material(Color("#ffb347"), 0.7, 0.0, Color("#ff8a2e"), 5.0, true)
	fire.mesh = fm
	fire.color_ramp = _make_ramp([Color(1.0, 0.91, 0.56, 1.0), Color(1.0, 0.45, 0.12, 0.95), Color(0.15, 0.07, 0.04, 0.0)])
	root.add_child(fire)
	fire.emitting = true
	# Smoke column
	var smoke := CPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.72
	smoke.amount = 22
	smoke.lifetime = 3.4
	smoke.randomness = 0.6
	smoke.direction = Vector3.UP
	smoke.spread = 55.0
	smoke.gravity = Vector3(0.8, 1.6, 0.2)
	smoke.initial_velocity_min = 2.4
	smoke.initial_velocity_max = 6.5
	smoke.scale_amount_min = 1.3
	smoke.scale_amount_max = 3.6
	smoke.damping_min = 0.8
	smoke.damping_max = 1.6
	var sm := SphereMesh.new()
	sm.radius = 0.8
	sm.height = 1.6
	sm.radial_segments = 6
	sm.rings = 3
	var smoke_mesh_mat := ModelFactory.material(Color.WHITE, 1.0, 0.0, Color(0, 0, 0), 0.0, true, true, true)
	smoke_mesh_mat.vertex_color_use_as_albedo = true
	sm.material = smoke_mesh_mat
	smoke.mesh = sm
	smoke.color_ramp = _make_ramp([Color(0.24, 0.22, 0.2, 0.0), Color(0.2, 0.19, 0.18, 0.6), Color(0.3, 0.29, 0.27, 0.0)])
	root.add_child(smoke)
	smoke.emitting = true
	# Debris sparks
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.amount = 18
	sparks.lifetime = 0.9
	sparks.randomness = 0.5
	sparks.direction = Vector3.UP
	sparks.spread = 80.0
	sparks.gravity = Vector3(0, -12.0, 0)
	sparks.initial_velocity_min = 5.0
	sparks.initial_velocity_max = 12.0
	sparks.scale_amount_min = 0.04
	sparks.scale_amount_max = 0.11
	var sp := BoxMesh.new()
	sp.size = Vector3(0.08, 0.08, 0.26)
	sp.material = ModelFactory.material(Color("#ffd28a"), 0.5, 0.0, Color("#ffb347"), 4.0, true)
	sparks.mesh = sp
	sparks.color = Color("#ffc777")
	root.add_child(sparks)
	sparks.emitting = true
	# Scorch disc
	var scorch := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius * 0.48
	disc.bottom_radius = radius * 0.5
	disc.height = 0.035
	disc.radial_segments = 20
	scorch.mesh = disc
	scorch.material_override = ModelFactory.material(Color(0.025, 0.022, 0.02, 0.62), 1.0, 0.0, Color(0, 0, 0), 0.0, false, true)
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(scorch)
	scorch.position = Vector3(0, -0.15, 0)
	var light := OmniLight3D.new()
	light.light_color = Color("#ffac58")
	light.light_energy = 9.0
	light.omni_range = radius * 4.0
	light.omni_attenuation = 1.4
	root.add_child(light)
	light.position = Vector3(0, 1.4, 0)
	_explosion_fx.append({"light": light, "ttl": 0.55, "energy": 9.0, "node": null})
	_make_audio_3d(_load_sfx_stream("explosion"), pos, 3.0, randf_range(0.9, 1.05), 260.0)
	if local_player != null and is_instance_valid(local_player) and local_player.alive:
		var d := local_player.global_position.distance_to(pos)
		if d < radius * 5.0 and hud != null:
			hud.flash_exposure(clampf(1.0 - d / (radius * 5.0), 0.0, 1.0) * 0.42)
	var timer := get_tree().create_timer(5.2, false)
	timer.timeout.connect(root.queue_free)


func _make_ramp(colors: Array) -> Gradient:
	var g := Gradient.new()
	var offsets := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in range(colors.size()):
		offsets.append(float(i) / maxf(1.0, float(colors.size() - 1)))
		cols.append(colors[i])
	g.offsets = offsets
	g.colors = cols
	return g


func _update_fx(delta: float) -> void:
	for i in range(_tracers.size() - 1, -1, -1):
		var tr: Dictionary = _tracers[i]
		tr["ttl"] = float(tr["ttl"]) - delta
		if float(tr["ttl"]) <= 0.0:
			if tr["node"] != null and is_instance_valid(tr["node"]):
				tr["node"].queue_free()
			_tracers.remove_at(i)
		else:
			var node = tr["node"]
			if node != null and is_instance_valid(node):
				var k: float = maxf(0.05, float(tr["ttl"]) / maxf(0.001, float(tr["max"])))
				node.scale = Vector3(k, k, 1.0)
	for i in range(_explosion_fx.size() - 1, -1, -1):
		var fx: Dictionary = _explosion_fx[i]
		fx["ttl"] = float(fx["ttl"]) - delta
		var light = fx["light"]
		if fx["ttl"] <= 0.0:
			if light != null and is_instance_valid(light):
				light.queue_free()
			_explosion_fx.remove_at(i)
		elif light != null and is_instance_valid(light):
			var k: float = clampf(float(fx["ttl"]) / 0.55, 0.0, 1.0)
			light.light_energy = float(fx["energy"]) * k * k


# ---------------------------------------------------------------------------
# Squad rally beacons (forward spawns)
# ---------------------------------------------------------------------------

func request_rally(actor: TacticalPlayer, pos: Vector3) -> bool:
	if actor == null or not actor.alive:
		return false
	if not is_simulation_authority():
		if _is_net_active():
			rpc_id(1, "server_request_rally", pos)
		return true
	var p := _clamp_rally_position(actor.global_position, pos)
	_create_rally(actor.team, p, actor.actor_id, actor.display_name)
	return true


func _clamp_rally_position(origin: Vector3, pos: Vector3) -> Vector3:
	var delta := Vector3(pos.x - origin.x, 0.0, pos.z - origin.z)
	if delta.length() > 4.0:
		delta = delta.normalized() * 4.0
	var p := Vector3(origin.x + delta.x, 0.0, origin.z + delta.z)
	p.x = clampf(p.x, -150.0, 150.0)
	p.z = clampf(p.z, -150.0, 150.0)
	p.y = WorldBuilder.height_at(p.x, p.z)
	return p


@rpc("any_peer", "call_remote", "reliable")
func server_request_rally(pos: Vector3) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players_by_peer.has(sender):
		return
	var actor: TacticalPlayer = players_by_peer[sender]
	if actor == null or not is_instance_valid(actor) or not actor.alive or actor.class_id != "leader":
		return
	var last := float(_spawn_counters.get("rally_cd_%d" % sender, -100.0))
	if match_elapsed - last < 8.0:
		return
	_spawn_counters["rally_cd_%d" % sender] = match_elapsed
	var p := _clamp_rally_position(actor.global_position, pos)
	_create_rally(actor.team, p, actor.actor_id, actor.display_name)


func _create_rally(team: int, pos: Vector3, owner_id: String, owner_name: String) -> void:
	# Limit each team to three active beacons; oldest is removed first.
	var team_rallies: Array = []
	for rid in rallies.keys():
		if int(rallies[rid]["team"]) == team:
			team_rallies.append(rallies[rid])
	team_rallies.sort_custom(func(a, b): return float(a["created"]) < float(b["created"]))
	while team_rallies.size() >= 3:
		var oldest: Dictionary = team_rallies.pop_front()
		_remove_rally(str(oldest["id"]))
	var rid := "rally_%d" % next_rally_id
	next_rally_id += 1
	var r := {"id": rid, "team": team, "pos": pos, "owner_id": owner_id, "owner_name": owner_name, "created": match_elapsed, "expires": match_elapsed + 300.0}
	_register_rally(r)
	if _is_net_active() and is_simulation_authority():
		rpc("rpc_rally_added", r)
	_broadcast_notify("RALLY BEACON ONLINE // %s // %s" % [owner_name, GameData.TEAM_TAGS[team]], GameData.TEAM_COLORS[team].lightened(0.1), 3.5)


func _register_rally(r: Dictionary) -> void:
	var rid := str(r["id"])
	rallies[rid] = r.duplicate(true)
	if not rally_nodes.has(rid) or not is_instance_valid(rally_nodes[rid]):
		_spawn_rally_visual(rallies[rid])


func _spawn_rally_visual(r: Dictionary) -> void:
	if world_holder == null or not is_instance_valid(world_holder):
		return
	var team: int = int(r["team"])
	var col: Color = GameData.TEAM_COLORS[team]
	var node := Node3D.new()
	node.name = "Rally_%s" % str(r["id"])
	world_holder.add_child(node)
	node.global_position = r["pos"] + Vector3(0, 0.05, 0)
	ModelFactory.add_cyl(node, Vector3(0, 2.4, 0), 0.055, 4.8, Color("#c0c6c0"), Vector3.ZERO, 0.5, 0.6, 0.04, 9)
	ModelFactory.add_cyl(node, Vector3(0, 0.12, 0), 0.32, 0.24, Color("#56615f"), Vector3.ZERO, 0.85, 0.08, 0.22, 12)
	ModelFactory.add_sphere(node, Vector3(0, 4.93, 0), 0.11, col, Vector3.ONE, 0.4, 0.2, 9, ModelFactory.material(col, 0.4, 0.1, col, 2.4))
	var cloth := ModelFactory.add_quad(node, Vector3(0.99, 4.18, 0.0), Vector2(1.98, 1.12), col, Vector3.ZERO, false, false)
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/flag.gdshader")
	fm.set_shader_parameter("flag_color", Color(col.r, col.g, col.b, 1.0))
	fm.set_shader_parameter("wave_strength", 0.85)
	fm.set_shader_parameter("glow", 0.45)
	cloth.material_override = fm
	var ring_mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.25
	torus.outer_radius = 1.5
	torus.rings = 40
	torus.ring_segments = 6
	ring_mi.mesh = torus
	ring_mi.position = Vector3(0, 0.12, 0)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(col.r, col.g, col.b, 0.75)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mi.material_override = rm
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ring_mi)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.9
	cyl.height = 26.0
	cyl.radial_segments = 14
	beam.mesh = cyl
	beam.position = Vector3(0, 13.0, 0)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.disable_receive_shadows = true
	bm.albedo_color = Color(col.r, col.g, col.b, 0.055)
	beam.material_override = bm
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(beam)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 3.2, 0)
	light.light_color = col
	light.light_energy = 1.3
	light.omni_range = 9.0
	node.add_child(light)
	rally_nodes[str(r["id"])] = node


@rpc("authority", "call_remote", "reliable")
func rpc_rally_added(r: Dictionary) -> void:
	_register_rally(r)
	play_local_sfx("rally", -7.0, 0.92)
	if hud != null:
		hud.notify("RALLY BEACON ONLINE // %s" % str(r["owner_name"]), GameData.TEAM_COLORS[int(r["team"])].lightened(0.1), 3.0)


func _remove_rally(rid: String) -> void:
	if not rallies.has(rid):
		return
	rallies.erase(rid)
	if rally_nodes.has(rid):
		if rally_nodes[rid] != null and is_instance_valid(rally_nodes[rid]):
			rally_nodes[rid].queue_free()
		rally_nodes.erase(rid)
	if _is_net_active() and is_simulation_authority():
		rpc("rpc_rally_removed", rid)


@rpc("authority", "call_remote", "reliable")
func rpc_rally_removed(rid: String) -> void:
	rallies.erase(rid)
	if rally_nodes.has(rid):
		if rally_nodes[rid] != null and is_instance_valid(rally_nodes[rid]):
			rally_nodes[rid].queue_free()
		rally_nodes.erase(rid)


func _reconcile_rallies(list: Array) -> void:
	var seen: Dictionary = {}
	for r in list:
		if not (r is Dictionary):
			continue
		var rid := str(r.get("id", ""))
		if rid == "":
			continue
		seen[rid] = true
		if not rallies.has(rid):
			var rr: Dictionary = r.duplicate(true)
			rr["pos"] = _vec3_from_net(rr.get("pos", Vector3.ZERO))
			_register_rally(rr)
		else:
			rallies[rid]["expires"] = float(r.get("expires", rallies[rid].get("expires", 0.0)))
	for rid in rallies.keys().duplicate():
		if not seen.has(rid):
			rallies.erase(rid)
			if rally_nodes.has(rid):
				if rally_nodes[rid] != null and is_instance_valid(rally_nodes[rid]):
					rally_nodes[rid].queue_free()
				rally_nodes.erase(rid)


func _vec3_from_net(v) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and v.size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO


func _check_rallies() -> void:
	var remove_list: Array[String] = []
	for rid in rallies.keys():
		var r: Dictionary = rallies[rid]
		if match_elapsed >= float(r["expires"]):
			remove_list.append(rid)
			continue
		var pos: Vector3 = r["pos"]
		var rteam: int = int(r["team"])
		var overrun := false
		for a in actors.values():
			if a != null and is_instance_valid(a) and a.alive and a.team != rteam:
				if a.global_position.distance_to(pos) < 7.5:
					overrun = true
					break
		if not overrun:
			for b in bots:
				if b != null and is_instance_valid(b) and b.alive and b.team != rteam:
					if b.global_position.distance_to(pos) < 7.5:
						overrun = true
						break
		if overrun:
			remove_list.append(rid)
			_broadcast_notify("ENEMY OVERRAN A RALLY BEACON", UiKit.ORANGE, 3.0)
	for rid in remove_list:
		_remove_rally(rid)


# ---------------------------------------------------------------------------
# Vehicle networking and interaction
# ---------------------------------------------------------------------------

func _vehicle_for_peer(peer: int) -> TacticalVehicle:
	for v in vehicles.values():
		if v != null and is_instance_valid(v) and v.driver_peer == peer:
			return v
	return null


func send_vehicle_input(vid: String, throttle: float, steer: float, aim_x: float, aim_y: float, fire: bool) -> void:
	if _is_net_active() and not is_host:
		rpc_id(1, "server_vehicle_input", vid, throttle, steer, aim_x, aim_y, fire)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func server_vehicle_input(vid: String, throttle: float, steer: float, aim_x: float, aim_y: float, fire: bool) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if vehicles.has(vid) and is_instance_valid(vehicles[vid]):
		vehicles[vid].apply_driver_input(sender, throttle, steer, aim_x, aim_y, fire)


func broadcast_vehicle_state(veh: TacticalVehicle) -> void:
	if veh == null or not is_instance_valid(veh):
		return
	if _is_net_active() and is_host:
		rpc("rpc_vehicle_snapshot", veh.vehicle_id, veh.global_position, veh.rotation.y, veh.turret_yaw, veh.turret_pitch, veh.hp, veh.alive, veh.driver_peer)


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_vehicle_snapshot(vid: String, pos: Vector3, yaw: float, ty: float, tp: float, hp_val: float, is_alive: bool, driver: int) -> void:
	if not vehicles.has(vid) or not is_instance_valid(vehicles[vid]):
		return
	var veh: TacticalVehicle = vehicles[vid]
	var was_alive := veh.alive
	veh.set_proxy_pose(pos, yaw, ty, tp, hp_val, is_alive, driver)
	if local_player != null and is_instance_valid(local_player):
		if local_player.driving_vehicle == veh:
			if not is_alive or driver != my_peer_id:
				_exit_vehicle_local_cleanup(veh)
		elif is_alive and driver == my_peer_id and local_player.alive:
			# Covers a missed reliable enter RPC; idempotent when already seated.
			if local_player.driving_vehicle == null:
				_local_enter_vehicle(veh)
	if was_alive and not is_alive and hud != null:
		hud.notify("%s DESTROYED" % veh.display_name, UiKit.ORANGE, 3.0)


func request_interact(player: TacticalPlayer) -> void:
	if player == null or not player.alive or player.driving_vehicle != null:
		return
	var vid := _hud_nearest_vehicle.vehicle_id if _hud_nearest_vehicle != null and is_instance_valid(_hud_nearest_vehicle) else ""
	if vid == "":
		return
	if is_simulation_authority():
		_server_vehicle_enter(player.peer_id, vid)
	elif _is_net_active():
		rpc_id(1, "server_request_vehicle_enter", vid)


@rpc("any_peer", "call_remote", "reliable")
func server_request_vehicle_enter(vid: String) -> void:
	if not is_host:
		return
	_server_vehicle_enter(multiplayer.get_remote_sender_id(), vid)


func _server_vehicle_enter(peer: int, vid: String) -> void:
	if not vehicles.has(vid) or not is_instance_valid(vehicles[vid]):
		return
	var veh: TacticalVehicle = vehicles[vid]
	if not veh.alive or veh.driver_peer != 0:
		return
	if not players_by_peer.has(peer) or not is_instance_valid(players_by_peer[peer]):
		return
	var actor: TacticalPlayer = players_by_peer[peer]
	if not actor.alive:
		return
	var current := _vehicle_for_peer(peer)
	if current != null:
		_server_vehicle_exit(peer, false)
	veh.driver_peer = peer
	veh.driver_actor_id = actor.actor_id
	veh.clear_inputs()
	if peer == my_peer_id:
		_local_enter_vehicle(veh)
	if _is_net_active():
		rpc("rpc_vehicle_entered", vid, peer)
		broadcast_vehicle_state(veh)


@rpc("authority", "call_remote", "reliable")
func rpc_vehicle_entered(vid: String, peer: int) -> void:
	if peer != my_peer_id or not vehicles.has(vid):
		return
	if local_player != null and local_player.alive:
		_local_enter_vehicle(vehicles[vid])


func _local_enter_vehicle(veh: TacticalVehicle) -> void:
	if local_player == null or not is_instance_valid(local_player) or not local_player.alive:
		return
	if local_player.driving_vehicle == veh:
		return
	local_player.board_vehicle(veh)
	if hud != null:
		hud.on_vehicle_enter(veh)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func request_exit_vehicle(player: TacticalPlayer) -> void:
	if player == null:
		return
	if is_simulation_authority():
		_server_vehicle_exit(player.peer_id)
	elif _is_net_active():
		rpc_id(1, "server_request_vehicle_exit")


@rpc("any_peer", "call_remote", "reliable")
func server_request_vehicle_exit() -> void:
	if not is_host:
		return
	_server_vehicle_exit(multiplayer.get_remote_sender_id())


func _server_vehicle_exit(peer: int, broadcast: bool = true) -> void:
	var veh := _vehicle_for_peer(peer)
	if veh == null:
		return
	var exit_pos := veh.global_position + veh.global_transform.basis.x * -2.25
	exit_pos.y = WorldBuilder.height_at(exit_pos.x, exit_pos.z) + 0.25
	veh.driver_peer = 0
	veh.driver_actor_id = ""
	veh.clear_inputs()
	if peer == my_peer_id:
		_local_exit_vehicle(veh, exit_pos)
	if broadcast and _is_net_active():
		rpc("rpc_vehicle_exited", veh.vehicle_id, peer, exit_pos)
	if _is_net_active():
		broadcast_vehicle_state(veh)


@rpc("authority", "call_remote", "reliable")
func rpc_vehicle_exited(vid: String, peer: int, pos: Vector3) -> void:
	if peer != my_peer_id or not vehicles.has(vid):
		return
	_local_exit_vehicle(vehicles[vid], pos)


func _local_exit_vehicle(veh: TacticalVehicle, pos: Vector3) -> void:
	if local_player == null or not is_instance_valid(local_player):
		return
	if veh != null and is_instance_valid(veh):
		veh.local_exit()
	if local_player.driving_vehicle != null:
		local_player.leave_vehicle(pos)
	if not local_player.alive and local_player.viewmodel_holder != null:
		local_player.viewmodel_holder.visible = false
	if local_player.alive:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if hud != null:
		hud.on_vehicle_exit()


func _exit_vehicle_local_cleanup(veh: TacticalVehicle) -> void:
	if local_player == null or not is_instance_valid(local_player):
		return
	if local_player.driving_vehicle == null:
		if veh != null and is_instance_valid(veh):
			veh.local_exit()
		if hud != null:
			hud.on_vehicle_exit()
		return
	var pos := local_player.global_position
	if veh != null and is_instance_valid(veh):
		pos = veh.global_position + veh.global_transform.basis.x * -2.25
		pos.y = WorldBuilder.height_at(pos.x, pos.z) + 0.3
	_local_exit_vehicle(veh, pos)


func vehicle_fired(veh: TacticalVehicle, origin: Vector3, dir: Vector3, driver_id: String, driver_peer: int) -> void:
	if not is_simulation_authority() or world_holder == null:
		return
	var space := world_holder.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 260.0, 1 | 2 | 4)
	q.exclude = [veh.get_rid()]
	var hit := space.intersect_ray(q)
	var end_pos := origin + dir * 260.0
	if not hit.is_empty():
		end_pos = hit["position"]
	var attacker_name: String = str(player_names.get(driver_peer, "TALON-8 CREW"))
	var attacker_id := driver_id if driver_id != "" else "p_%d" % driver_peer
	_apply_explosion(veh.team, attacker_id, attacker_name, driver_peer, "30MM CANNON", end_pos, 155.0, 8.8, "")
	if not hit.is_empty() and hit["collider"] is TacticalVehicle and hit["collider"] != veh and hit["collider"].team != veh.team:
		hit["collider"].take_hit(260.0, driver_peer, attacker_id, attacker_name, true)
	_spawn_tracer(origin, end_pos, Color("#ffc777"), 0.08, 0.18)
	_broadcast_fx_explosion(end_pos, 8.8)


func on_vehicle_destroyed(veh: TacticalVehicle, peer: int, actor_id: String, attacker_peer: int, attacker_id: String, attacker_name: String) -> void:
	if not is_simulation_authority():
		return
	_broadcast_fx_explosion(veh.global_position + Vector3(0, 1.2, 0), 11.0)
	broadcast_vehicle_state(veh)
	if peer != 0:
		if peer == my_peer_id:
			_exit_vehicle_local_cleanup(veh)
			if local_player != null and is_instance_valid(local_player) and local_player.alive:
				local_player.apply_damage_local(999.0, attacker_id, attacker_name, veh.team, "30MM CANNON", false, true)
		else:
			server_damage_peer(peer, 999.0, attacker_id, attacker_name, 1 - veh.team, "30MM CANNON", false)
	_push_kill_feed(attacker_name if attacker_name != "" else "UNKNOWN", -1 if attacker_id == "" else (veh.team ^ 1), "%s CREW" % veh.display_name, veh.team, "30MM CANNON", false)
	_check_match_end()


# ---------------------------------------------------------------------------
# Squad support abilities, chat and notifications
# ---------------------------------------------------------------------------

func resupply_nearby(user: TacticalPlayer, radius: float) -> void:
	if user == null:
		return
	if is_simulation_authority():
		_apply_support("ammo", user.global_position, user.team, user.peer_id if is_online else -1, radius)
	elif _is_net_active():
		rpc_id(1, "server_support_ability", "ammo", user.global_position)


func heal_nearby(user: TacticalPlayer, radius: float, amount: float) -> void:
	if user == null:
		return
	if is_simulation_authority():
		_apply_support("heal", user.global_position, user.team, user.peer_id if is_online else -1, radius, amount)
	elif _is_net_active():
		rpc_id(1, "server_support_ability", "heal", user.global_position)


@rpc("any_peer", "call_remote", "reliable")
func server_support_ability(kind: String, pos: Vector3) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players_by_peer.has(sender):
		return
	var actor: TacticalPlayer = players_by_peer[sender]
	if actor == null or not is_instance_valid(actor) or not actor.alive:
		return
	if pos.distance_to(actor.global_position) > 6.0:
		return
	_apply_support(kind, actor.global_position, actor.team, sender, 9.5, 55.0)


func _apply_support(kind: String, center: Vector3, team: int, skip_peer: int, radius: float, amount: float = 55.0) -> void:
	var candidates: Array = []
	for a in actors.values():
		if a != null and is_instance_valid(a):
			candidates.append(a)
	for b in bots:
		if b != null and is_instance_valid(b):
			candidates.append(b)
	for c in candidates:
		if not c.alive or c.team != team:
			continue
		if c.global_position.distance_to(center) > radius:
			continue
		if c is TacticalPlayer:
			if is_online and c.peer_id == skip_peer:
				continue
			if c == local_player:
				if kind == "heal":
					c.heal(amount)
				else:
					c.resupply_from_ally()
			elif c.is_proxy and _is_net_active():
				if kind == "heal":
					rpc_id(c.peer_id, "rpc_apply_heal", amount)
				else:
					rpc_id(c.peer_id, "rpc_apply_resupply")
		elif c is TacticalBot:
			if kind == "heal":
				c.hp = minf(c.max_hp, c.hp + amount)
			else:
				c.ammo = int(c.weapon_spec["mag"])


@rpc("authority", "call_remote", "reliable")
func rpc_apply_heal(amount: float) -> void:
	if local_player != null and is_instance_valid(local_player) and local_player.alive:
		local_player.heal(amount)
		if hud != null:
			hud.notify("+%d HEALTH // COMBAT MEDIC" % int(amount), UiKit.GOOD, 2.4)
		play_local_sfx("heal", -7.0, 1.05)


@rpc("authority", "call_remote", "reliable")
func rpc_apply_resupply() -> void:
	if local_player != null and is_instance_valid(local_player) and local_player.alive:
		local_player.resupply_from_ally()
		if hud != null:
			hud.notify("AMMO RESUPPLIED", UiKit.TEAL, 2.4)


func notify(text: String, color: Color = UiKit.TEXT, duration: float = 3.2) -> void:
	if hud != null and is_instance_valid(hud):
		hud.notify(text, color, duration)


func _broadcast_notify(text: String, color: Color = UiKit.TEXT, duration: float = 3.2) -> void:
	notify(text, color, duration)
	if _is_net_active() and is_simulation_authority():
		rpc("rpc_notify", text, color, duration)


@rpc("authority", "call_remote", "reliable")
func rpc_notify(text: String, color: Color, duration: float) -> void:
	notify(text, color, duration)


func send_chat(text: String, channel: int = 0) -> void:
	var clean := text.strip_edges().replace("\n", " ").replace("\r", " ").replace("\t", " ")
	if clean == "":
		return
	if clean.length() > 160:
		clean = clean.substr(0, 160)
	channel = 1 if channel == 1 else 0
	if not is_online:
		if hud != null:
			hud.add_chat(player_name, selected_team, channel, clean)
	elif is_host:
		_server_chat(my_peer_id, clean, channel)
	elif _is_net_active():
		rpc_id(1, "chat_message", clean, channel)


@rpc("any_peer", "call_remote", "reliable")
func chat_message(text: String, channel: int) -> void:
	if not is_host:
		return
	_server_chat(multiplayer.get_remote_sender_id(), text, channel)


func _server_chat(sender: int, text: String, channel: int) -> void:
	var clean := text.strip_edges().replace("\n", " ").replace("\r", " ").replace("\t", " ")
	if clean == "":
		return
	if clean.length() > 160:
		clean = clean.substr(0, 160)
	channel = 1 if channel == 1 else 0
	var author: String = str(player_names.get(sender, "PLAYER"))
	var team: int = int(player_teams.get(sender, 0))
	if _is_net_active():
		rpc("rpc_chat", author, team, channel, clean)
	if channel == 1 or team == selected_team:
		if hud != null:
			hud.add_chat(author, team, channel, clean)


@rpc("authority", "call_remote", "reliable")
func rpc_chat(author: String, team: int, channel: int, text: String) -> void:
	if channel == 0 and team != selected_team:
		return
	if hud != null:
		hud.add_chat(author, team, channel, text)


func leave_match() -> void:
	_save_settings()
	_close_network_peer()
	_show_menu()


func _on_leave_requested() -> void:
	leave_match()


func get_scoreboard_rows() -> Array:
	var rows: Array = []
	if is_simulation_authority():
		for a in actors.values():
			if a == null or not is_instance_valid(a) or not (a is TacticalPlayer):
				continue
			rows.append({
				"team": a.team, "name": a.display_name,
				"class_tag": str(GameData.CLASS_INFO.get(a.class_id, GameData.CLASS_INFO["rifleman"])["tag"]),
				"kills": a.kills, "deaths": a.deaths, "captures": a.captures, "score": a.score,
				"is_bot": false, "is_local": a == local_player,
			})
		for b in bots:
			if b == null or not is_instance_valid(b):
				continue
			rows.append({
				"team": b.team, "name": b.display_name,
				"class_tag": str(GameData.CLASS_INFO.get(b.class_id, GameData.CLASS_INFO["rifleman"])["tag"]),
				"kills": b.kills, "deaths": b.deaths, "captures": b.captures, "score": b.score,
				"is_bot": true, "is_local": false,
			})
	else:
		for r in scoreboard_remote:
			if r is Array and r.size() >= 9:
				rows.append({
					"team": int(r[0]), "name": str(r[1]), "class_tag": str(r[2]),
					"kills": int(r[3]), "deaths": int(r[4]), "captures": int(r[5]), "score": int(r[6]),
					"is_bot": bool(r[7]), "is_local": (not bool(r[7])) and int(r[8]) == my_peer_id,
				})
			elif r is Dictionary:
				var rr: Dictionary = r.duplicate()
				rr["is_local"] = (not bool(rr.get("is_bot", false))) and int(rr.get("peer", 0)) == my_peer_id
				rows.append(rr)
	return rows


func get_enemy_combatants(team: int) -> Array:
	var arr: Array = []
	for a in actors.values():
		if a != null and is_instance_valid(a) and a.alive and a.team != team:
			arr.append(a)
	for b in bots:
		if b != null and is_instance_valid(b) and b.alive and b.team != team:
			arr.append(b)
	return arr


func _run_test_mode() -> void:
	if _test_mode == "smoke":
		await _test_smoke()
	elif _test_mode == "tour":
		await _test_capture_tour()
	elif _test_mode == "battle":
		await _test_battle()
	elif _test_mode == "combat":
		await _test_combat()
	elif _test_mode == "host":
		await _test_host()
	elif _test_mode == "client":
		await _test_client()


func _test_smoke() -> void:
	await get_tree().process_frame
	start_offline(0)
	await get_tree().process_frame
	deploy_player("leader")
	await get_tree().create_timer(1.0).timeout
	print("[SMOKE] player=%s bots=%d points=%d tickets=%s" % [str(local_player != null), bots.size(), points.size(), str(tickets)])
	# Simulate sustained fire from the local player toward the northern battlefield.
	if local_player != null:
		local_player.look_yaw = 0.0
		local_player.look_pitch = 0.0
		for i in range(12):
			local_player._fire_weapon()
			await get_tree().create_timer(0.09).timeout
	await get_tree().create_timer(3.0).timeout
	print("[SMOKE] elapsed=%.1f tickets=%s player_alive=%s" % [match_elapsed, str(tickets), str(local_player.alive if local_player != null else false)])
	print("[SMOKE] PASS")
	get_tree().quit(0)


func debug_goto_point(index: int, distance: float = 15.0, angle: float = 0.0) -> void:
	if local_player == null or not is_instance_valid(local_player) or not local_player.alive:
		deploy_player(selected_class)
		return
	if index < 0 or index >= points.size():
		return
	var center: Vector3 = points[index]["world_pos"]
	var pos := center + Vector3(sin(angle) * distance, 0.0, cos(angle) * distance)
	pos.y = WorldBuilder.height_at(pos.x, pos.z) + 0.12
	local_player.global_position = pos
	local_player.velocity = Vector3.ZERO
	var dir := center - pos
	dir.y = 0.0
	local_player.look_yaw = atan2(-dir.x, -dir.z)
	local_player.look_pitch = 0.0
	local_player.spawn_protect = 8.0
	local_player.rotation.y = local_player.look_yaw


func debug_fire_burst(count: int = 5) -> void:
	if local_player == null or not local_player.alive:
		return
	for i in range(count):
		if local_player.ammo_mag[local_player.current_slot] <= 0:
			break
		local_player.fire_timer = 0.0
		local_player._apply_look_pose()
		local_player._update_camera(0.016)
		local_player._fire_weapon()


func debug_status() -> String:
	var out := "t=%.1f tickets=%s pts=" % [match_elapsed, str(tickets)]
	for p in points:
		out += "%s:%d/%d/%d%s " % [p["letter"], int(p["owner"]), int(p["capturing_team"]), int(float(p["progress"]) * 100.0), "!" if p["contested"] else ""]
	var alive_bots := 0
	for b in bots:
		if b != null and is_instance_valid(b) and b.alive:
			alive_bots += 1
	out += " bots=%d/%d" % [alive_bots, bots.size()]
	out += " shots=%d hits=%d bk=%d hk=%d" % [debug_shots, debug_hits, debug_bot_kills, debug_human_kills]
	if local_player != null and is_instance_valid(local_player):
		out += " local_alive=%s hp=%d kills=%d deaths=%d pos=%s" % [str(local_player.alive), int(local_player.hp), local_player.kills, local_player.deaths, str(local_player.global_position.round())]
	return out


func debug_ai_summary() -> String:
	var out := "candidates0=%d candidates1=%d\n" % [get_enemy_combatants(0).size(), get_enemy_combatants(1).size()]
	for b in bots:
		if b == null or not is_instance_valid(b) or not b.alive:
			continue
		var tn := "-"
		if b.target_actor != null and is_instance_valid(b.target_actor):
			tn = "%s@%.0fm" % [b.target_actor.display_name, b.global_position.distance_to(b.target_actor.global_position)]
		out += "%s T%d pos=(%.0f,%.0f) target=%s vis=%s cooldown=%.2f burst=%d obj=%d\n" % [b.display_name, b.team, b.global_position.x, b.global_position.z, tn, str(b.target_visible), b.burst_cooldown, b.burst_left, b.objective_index]
	return out


func _test_battle() -> void:
	Engine.time_scale = 3.0
	start_offline(0)
	await get_tree().create_timer(0.2).timeout
	deploy_player("leader")
	await get_tree().create_timer(0.5).timeout
	print("[BATTLE] start %s" % debug_status())
	var captured_any := false
	var damage_any := false
	var start_tickets: Array = [tickets[0], tickets[1]]
	for i in range(12):
		await get_tree().create_timer(5.0).timeout
		print("[BATTLE] %02d %s" % [i, debug_status()])
		for p in points:
			if int(p["owner"]) >= 0:
				captured_any = true
		if tickets[0] < start_tickets[0] or tickets[1] < start_tickets[1]:
			damage_any = true
		# The local player occasionally fires in the air so weapon simulation is exercised.
		if local_player != null and local_player.alive and i == 3:
			local_player.look_pitch = 0.12
			debug_fire_burst(6)
		if i == 8:
			print("[BATTLE] AI\n%s" % debug_ai_summary())
	var pass_ok: bool = captured_any and damage_any and bots.size() >= 15
	print("[BATTLE] captured_any=%s casualties=%s result=%s" % [str(captured_any), str(damage_any), "PASS" if pass_ok else "FAIL"])
	Engine.time_scale = 1.0
	get_tree().quit(0 if pass_ok else 1)


func _test_combat() -> void:
	start_offline(0)
	await get_tree().create_timer(0.3).timeout
	deploy_player("leader")
	await get_tree().create_timer(0.4).timeout
	debug_goto_point(2, 17.0, 0.0)
	await get_tree().create_timer(0.5).timeout
	# Rally beacon placement and spawn availability
	local_player.ability_cd = 0.0
	var rally_ok: bool = local_player.try_ability()
	await get_tree().create_timer(0.25).timeout
	var rally_count := rallies.size()
	var forward: Vector3 = -local_player.global_transform.basis.z
	var right: Vector3 = local_player.global_transform.basis.x
	var moved := 0
	var aim_target: TacticalBot = null
	for b in bots:
		if b != null and is_instance_valid(b) and b.alive and b.team == 1 and moved < 2:
			b.global_position = local_player.global_position + forward * (9.0 + moved * 5.0) + right * (-0.7 + moved * 1.4)
			b.velocity = Vector3.ZERO
			b.spawn_protect = 0.0
			if aim_target == null:
				aim_target = b
			moved += 1
	await get_tree().create_timer(0.15).timeout
	if aim_target != null and is_instance_valid(aim_target):
		var eye := local_player.global_position + Vector3(0, 1.62, 0)
		var wanted := aim_target.get_center_position() - eye
		local_player.look_yaw = atan2(-wanted.x, -wanted.z)
		local_player.look_pitch = atan2(wanted.y, Vector2(wanted.x, wanted.z).length())
		local_player._apply_look_pose()
		local_player._update_camera(0.016)
	debug_fire_burst(10)
	await get_tree().create_timer(0.18).timeout
	if aim_target != null and is_instance_valid(aim_target) and aim_target.alive:
		var eye2 := local_player.global_position + Vector3(0, 1.62, 0)
		var wanted2 := aim_target.get_center_position() - eye2
		local_player.look_yaw = atan2(-wanted2.x, -wanted2.z)
		local_player.look_pitch = atan2(wanted2.y, Vector2(wanted2.x, wanted2.z).length())
		local_player._apply_look_pose()
		local_player._update_camera(0.016)
	debug_fire_burst(10)
	await get_tree().create_timer(0.35).timeout
	print("[COMBAT] rally_ok=%s rallies=%d shots=%d hits=%d kills=%d hp=%d" % [str(rally_ok), rally_count, debug_shots, debug_hits, debug_bot_kills, int(local_player.hp)])
	var combat_ok := rally_ok and rally_count == 1 and debug_hits >= 2
	# Vehicle boarding, driving, and dismounting
	var veh: TacticalVehicle = vehicles.get("veh_0")
	var vehicle_ok := false
	if veh != null and is_instance_valid(veh):
		local_player.spawn_protect = 20.0
		local_player.global_position = veh.global_position + Vector3(-3.2, 0.3, 0.0)
		local_player.velocity = Vector3.ZERO
		await get_tree().create_timer(0.25).timeout
		request_interact(local_player)
		await get_tree().create_timer(0.4).timeout
		var boarded: bool = local_player.driving_vehicle == veh
		var start_pos: Vector3 = veh.global_position
		if boarded:
			var ev := InputEventKey.new()
			ev.physical_keycode = KEY_W
			ev.keycode = KEY_W
			ev.pressed = true
			Input.parse_input_event(ev)
			await get_tree().create_timer(1.1).timeout
			var ev2 := InputEventKey.new()
			ev2.physical_keycode = KEY_W
			ev2.keycode = KEY_W
			ev2.pressed = false
			Input.parse_input_event(ev2)
			await get_tree().create_timer(0.25).timeout
			var travelled: float = start_pos.distance_to(veh.global_position)
			vehicle_ok = travelled > 1.0 and veh.speed != 0.0 or travelled > 1.0
			print("[COMBAT] vehicle boarded=%s travelled=%.2f speed=%.2f ammo=%d" % [str(boarded), travelled, veh.speed, veh.ammo])
			request_exit_vehicle(local_player)
			await get_tree().create_timer(0.35).timeout
			vehicle_ok = vehicle_ok and local_player.driving_vehicle == null
	print("[COMBAT] combat_ok=%s vehicle_ok=%s result=%s" % [str(combat_ok), str(vehicle_ok), "PASS" if (combat_ok and vehicle_ok) else "FAIL"])
	_close_network_peer()
	get_tree().quit(0 if (combat_ok and vehicle_ok) else 1)


func _save_tour_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var abs_dir := ProjectSettings.globalize_path(_tour_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var path := abs_dir.path_join(filename)
	var err := img.save_png(path)
	print("[TOUR] saved %s (%s)" % [path, "ok" if err == OK else "err %d" % err])


func _test_capture_tour() -> void:
	await get_tree().create_timer(1.2).timeout
	await _save_tour_shot("01_menu.png")
	menu_ui._go("armory")
	await get_tree().create_timer(0.45).timeout
	await _save_tour_shot("02_armory.png")
	menu_ui._go("host")
	await get_tree().create_timer(0.25).timeout
	await _save_tour_shot("03_host.png")
	menu_ui._go("deploy")
	menu_ui._select_team(1, false)
	menu_ui._select_class("at", false)
	await get_tree().create_timer(0.25).timeout
	await _save_tour_shot("04_deploy_config.png")
	menu_ui._go("manual")
	await get_tree().create_timer(0.25).timeout
	await _save_tour_shot("05_manual.png")
	selected_class = "leader"
	selected_team = 0
	start_offline(0)
	await get_tree().create_timer(0.7).timeout
	await _save_tour_shot("06_insertion.png")
	deploy_player("leader")
	await get_tree().create_timer(1.2).timeout
	await _save_tour_shot("07_gameplay_base.png")
	debug_goto_point(2, 16.0, 0.35)
	Engine.time_scale = 3.0
	await get_tree().create_timer(23.0).timeout
	Engine.time_scale = 1.0
	debug_goto_point(2, 16.0, 0.35)
	await get_tree().create_timer(0.8).timeout
	debug_fire_burst(7)
	await get_tree().create_timer(0.12).timeout
	await _save_tour_shot("08_gameplay_combat.png")
	hud.set_scoreboard_visible(true)
	await get_tree().create_timer(0.3).timeout
	await _save_tour_shot("09_scoreboard.png")
	hud.set_scoreboard_visible(false)
	hud.toggle_big_map()
	await get_tree().create_timer(0.3).timeout
	await _save_tour_shot("10_tactical_map.png")
	hud.toggle_big_map()
	hud.open_pause()
	await get_tree().create_timer(0.3).timeout
	await _save_tour_shot("11_command_pause.png")
	hud.close_pause()
	await get_tree().create_timer(0.2).timeout
	# Second sortie: marksman optic and armored vehicle crew station.
	selected_class = "marksman"
	selected_team = 0
	start_offline(0)
	await get_tree().create_timer(0.4).timeout
	deploy_player("marksman")
	await get_tree().create_timer(0.7).timeout
	debug_goto_point(2, 22.0, 0.28)
	await get_tree().create_timer(0.45).timeout
	var rmb_down := InputEventMouseButton.new()
	rmb_down.button_index = MOUSE_BUTTON_RIGHT
	rmb_down.pressed = true
	Input.parse_input_event(rmb_down)
	await get_tree().create_timer(0.65).timeout
	await _save_tour_shot("12_marksman_scope.png")
	var rmb_up := InputEventMouseButton.new()
	rmb_up.button_index = MOUSE_BUTTON_RIGHT
	rmb_up.pressed = false
	Input.parse_input_event(rmb_up)
	await get_tree().create_timer(0.25).timeout
	_server_vehicle_enter(my_peer_id, "veh_0")
	await get_tree().create_timer(0.9).timeout
	await _save_tour_shot("13_vehicle_crew.png")
	_server_vehicle_exit(my_peer_id)
	await get_tree().create_timer(0.25).timeout
	Engine.time_scale = 1.0
	print("[TOUR] PASS")
	_close_network_peer()
	get_tree().quit(0)


func _test_host() -> void:
	Engine.time_scale = 1.0
	start_hosting(_host_port, 4, "IRONLINE NET TEST")
	await get_tree().create_timer(0.9).timeout
	if local_player == null:
		deploy_player("leader")
	var saw_client := false
	var saw_client_actor := false
	var target_bot: TacticalBot = null
	var hits_before := 0
	var saw_vehicle_drive := false
	var deadline := Time.get_ticks_msec() + 16000
	while Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.5).timeout
		if not saw_client and players_by_peer.size() >= 2:
			saw_client = true
			saw_client_actor = actors.size() >= 2
			print("[NETTEST] host saw client: %s" % str(players_by_peer.keys()))
			var cpeer := 0
			for pk in players_by_peer.keys():
				if int(pk) != my_peer_id:
					cpeer = int(pk)
			var enemy_team := 1 - int(player_teams.get(cpeer, 1))
			for b in bots:
				if b != null and is_instance_valid(b) and b.alive and b.team == enemy_team:
					target_bot = b
					break
			if target_bot != null:
				target_bot.global_position = Vector3(0.0, WorldBuilder.height_at(0.0, 3.5) + 0.12, 3.5)
				target_bot.velocity = Vector3.ZERO
				target_bot.spawn_protect = 0.0
				target_bot._left_base = true
				target_bot.set_physics_process(false)
				hits_before = debug_hits
				print("[NETTEST] host staged stationary target %s at %s" % [target_bot.display_name, str(target_bot.global_position)])
		if local_player != null and not local_player.alive and match_elapsed >= local_player.respawn_at and not match_ended:
			deploy_player("leader")
		for v in vehicles.values():
			if v != null and is_instance_valid(v) and v.driver_peer != 0:
				saw_vehicle_drive = true
	var client_actors := 0
	for p in players_by_peer.keys():
		if int(p) != my_peer_id:
			client_actors += 1
	var hit_ok := debug_hits > hits_before or (target_bot != null and is_instance_valid(target_bot) and not target_bot.alive)
	var pass_ok := saw_client and saw_client_actor and hit_ok and saw_vehicle_drive and _is_net_active() and match_running
	print("[NETTEST] HOST saw_client=%s saw_actor=%s hit_ok=%s hits=%d kills=%d vehicle=%s remaining_clients=%d actors=%d bots=%d points=%d tickets=%s result=%s" % [str(saw_client), str(saw_client_actor), str(hit_ok), debug_hits - hits_before, debug_bot_kills, str(saw_vehicle_drive), client_actors, actors.size(), bots.size(), points.size(), str(tickets), "PASS" if pass_ok else "FAIL"])
	_close_network_peer()
	get_tree().quit(0 if pass_ok else 1)


func _test_client() -> void:
	Engine.time_scale = 1.0
	start_joining("127.0.0.1", _host_port)
	var deadline := Time.get_ticks_msec() + 10000
	while app_state != AppState.MATCH and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.25).timeout
	if app_state != AppState.MATCH:
		print("[NETTEST] CLIENT never received welcome (state=%d)" % app_state)
		_close_network_peer()
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.8).timeout
	print("[NETTEST] CLIENT welcomed peer=%d team=%s class=%s" % [my_peer_id, GameData.TEAM_NAMES[selected_team], selected_class])
	deploy_player("medic")
	await get_tree().create_timer(1.8).timeout
	var pass_ok := local_player != null and local_player.alive and bots.size() >= 12 and points.size() == 5
	if local_player != null and local_player.alive:
		send_chat("net test ping", 1)
		local_player.global_position += Vector3(3.0, 0.0, 0.0)
		local_player.ability_cd = 0.0
		local_player.hp = 62.0
		var healed_ok := local_player.try_ability()
		await get_tree().create_timer(0.4).timeout
		print("[NETTEST] CLIENT ability=%s hp=%d bots=%d players=%d tickets=%s" % [str(healed_ok), int(local_player.hp), bots.size(), actors.size(), str(tickets)])
		pass_ok = pass_ok and local_player.hp >= 99.0
		# Server-validated shooting at a staged target near objective C.
		debug_goto_point(2, 16.0, 0.0)
		await get_tree().create_timer(0.35).timeout
		debug_fire_burst(10)
		await get_tree().create_timer(0.14).timeout
		debug_fire_burst(10)
		await get_tree().create_timer(0.5).timeout
		print("[NETTEST] CLIENT fired bursts at C: shots=%d hits_feedback_timer=%.2f feed=%d" % [local_player.shots_fired, hud._hit_timer, hud._feed_box.get_child_count()])
		# Vehicle enter, drive input RPC, snapshot, and exit.
		rpc_id(1, "server_request_vehicle_enter", "veh_0")
		await get_tree().create_timer(0.6).timeout
		var veh: TacticalVehicle = vehicles.get("veh_0")
		var seated: bool = veh != null and local_player.driving_vehicle == veh
		var vehicle_ok := false
		if seated:
			var start_pos: Vector3 = veh.global_position
			var w_down := InputEventKey.new()
			w_down.physical_keycode = KEY_W
			w_down.keycode = KEY_W
			w_down.pressed = true
			Input.parse_input_event(w_down)
			await get_tree().create_timer(1.0).timeout
			var w_up := InputEventKey.new()
			w_up.physical_keycode = KEY_W
			w_up.keycode = KEY_W
			w_up.pressed = false
			Input.parse_input_event(w_up)
			await get_tree().create_timer(0.3).timeout
			var travelled: float = start_pos.distance_to(veh.global_position)
			rpc_id(1, "server_request_vehicle_exit")
			await get_tree().create_timer(0.5).timeout
			vehicle_ok = travelled > 0.8 and local_player.driving_vehicle == null
			print("[NETTEST] CLIENT vehicle seated=%s travelled=%.2f exited=%s" % [str(seated), travelled, str(local_player.driving_vehicle == null)])
		else:
			print("[NETTEST] CLIENT vehicle seating failed")
		pass_ok = pass_ok and vehicle_ok
	print("[NETTEST] CLIENT result=%s" % ("PASS" if pass_ok else "FAIL"))
	await get_tree().create_timer(0.6).timeout
	_close_network_peer()
	get_tree().quit(0 if pass_ok else 1)
