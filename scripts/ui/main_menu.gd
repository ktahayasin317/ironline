class_name MainMenu
extends Control
## Cinematic main menu over the live 3D diorama: offline deployment, host/join
## over Radmin VPN, armory with a rotating 3D weapon preview, and field manual.

signal deploy_offline_requested(team: int, class_id: String)
signal host_requested(port: int, max_players: int, server_name: String, callsign: String)
signal join_requested(address: String, port: int, callsign: String)
signal settings_requested
signal quit_requested
signal team_changed(team: int)
signal class_changed(class_id: String)

var main = null
var _built := false
var _page := "home"
var _pages: Dictionary = {}
var _status: Label
var _status_text := ""
var _status_error := false
var _connecting_overlay: Control
var _connecting_label: Label
var _callsign_home: Label
var _callsign_host: LineEdit
var _callsign_join: LineEdit
var _server_name_edit: LineEdit
var _host_port_edit: LineEdit
var _max_players_opt: OptionButton
var _join_addr_edit: LineEdit
var _join_port_edit: LineEdit
var _pending_team := 0
var _pending_class := "rifleman"
var _team_buttons: Dictionary = {}
var _class_buttons: Dictionary = {}
var _deploy_summary: Label
var _deploy_btn: Button
var _armory_class := "leader"
var _armory_buttons: Dictionary = {}
var _armory_pivot: Node3D
var _armory_gun: Node3D
var _armory_title: Label
var _armory_role: Label
var _armory_desc: Label
var _armory_stats: Dictionary = {}
var _armory_stat_vals: Dictionary = {}
var _armory_loadout: Label
var _armory_ability: Label
var _host_local_ip: Label
var _page_title: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	# Readability gradients (the 3D diorama remains visible on the right).
	var shade := TextureRect.new()
	shade.texture = _side_gradient()
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.anchor_left = 0.0
	shade.anchor_right = 0.0
	shade.anchor_top = 0.0
	shade.anchor_bottom = 1.0
	shade.offset_left = 0
	shade.offset_right = 980
	shade.offset_top = 0
	shade.offset_bottom = 0
	var bottom := TextureRect.new()
	bottom.texture = _bottom_gradient()
	bottom.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bottom.stretch_mode = TextureRect.STRETCH_SCALE
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	bottom.anchor_left = 0.0
	bottom.anchor_right = 1.0
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = 0
	bottom.offset_right = 0
	bottom.offset_top = -170
	bottom.offset_bottom = 0

	# Top-right telemetry
	var tele := VBoxContainer.new()
	tele.anchor_left = 1.0
	tele.anchor_right = 1.0
	tele.anchor_top = 0.0
	tele.anchor_bottom = 0.0
	tele.offset_left = -390
	tele.offset_right = -38
	tele.offset_top = 34
	tele.offset_bottom = 116
	tele.add_theme_constant_override("separation", -2)
	tele.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tele)
	var t1 := UiKit.label("KESTREL VALLEY  //  SECTOR 7", 17, UiKit.TEAL, "mono")
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	t1.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.04, 0.92))
	t1.add_theme_constant_override("outline_size", 7)
	tele.add_child(t1)
	var t2 := UiKit.label("BUILD %s  //  ENet UDP 27015" % (main.GAME_VERSION if main != null else "1.0.0"), 14, UiKit.MUTED, "mono")
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	t2.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.04, 0.92))
	t2.add_theme_constant_override("outline_size", 6)
	tele.add_child(t2)

	# Left column
	var column := VBoxContainer.new()
	column.anchor_left = 0.0
	column.anchor_right = 0.0
	column.anchor_top = 0.0
	column.anchor_bottom = 1.0
	column.offset_left = 62
	column.offset_right = 744
	column.offset_top = 38
	column.offset_bottom = -26
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var page_root := Control.new()
	page_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(page_root)
	_pages["home"] = _build_home()
	_pages["deploy"] = _build_deploy_page()
	_pages["host"] = _build_host_page()
	_pages["join"] = _build_join_page()
	_pages["armory"] = _build_armory_page()
	_pages["manual"] = _build_manual_page()
	for key in _pages.keys():
		var page: Control = _pages[key]
		page_root.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.visible = key == "home"
	var footer := HBoxContainer.new()
	footer.custom_minimum_size = Vector2(0, 28)
	column.add_child(footer)
	_status = UiKit.label("", 18, UiKit.MUTED, "semi")
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	footer.add_child(_status)
	footer.add_child(UiKit.label("ORIGINAL BUILD  //  v%s" % (main.GAME_VERSION if main != null else "1.0.0"), 13, UiKit.DIM, "mono"))

	# Connecting overlay
	_connecting_overlay = Control.new()
	_connecting_overlay.visible = false
	_connecting_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_connecting_overlay)
	_connecting_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cdim := ColorRect.new()
	cdim.color = Color(0.008, 0.022, 0.031, 0.86)
	cdim.mouse_filter = Control.MOUSE_FILTER_STOP
	_connecting_overlay.add_child(cdim)
	cdim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ccenter := CenterContainer.new()
	ccenter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_connecting_overlay.add_child(ccenter)
	ccenter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cpanel := UiKit.panel(Color(0.035, 0.073, 0.094, 0.985), UiKit.LINE, 4, 38, 30)
	cpanel.custom_minimum_size = Vector2(620, 0)
	ccenter.add_child(cpanel)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 14)
	cpanel.add_child(cv)
	cv.add_child(UiKit.label("SECURE UPLINK  //  ENet", 16, UiKit.AMBER, "mono"))
	_connecting_label = UiKit.label("LINKING...", 34, UiKit.TEXT, "bold")
	_connecting_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(_connecting_label)
	cv.add_child(UiKit.label("Radmin VPN must be connected on both machines. Keep this window open while the host responds.", 20, UiKit.MUTED, "body"))
	var ccancel := UiKit.button("CANCEL", false, 48)
	ccancel.pressed.connect(_cancel_connect)
	cv.add_child(ccancel)


func _side_gradient() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.47, 0.78, 1.0])
	g.colors = PackedColorArray([Color(0.012, 0.032, 0.046, 0.975), Color(0.014, 0.035, 0.05, 0.9), Color(0.015, 0.036, 0.05, 0.42), Color(0.015, 0.036, 0.05, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 1024
	tex.height = 16
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(1, 0)
	return tex


func _bottom_gradient() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(0.012, 0.03, 0.042, 0.0), Color(0.012, 0.03, 0.042, 0.92)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 16
	tex.height = 256
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	return tex


func _new_page() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	return v


func _back_row(parent: Container) -> void:
	var b := UiKit.button("←  BACK TO COMMAND", false, 44)
	b.add_theme_font_size_override("font_size", 19)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.custom_minimum_size = Vector2(230, 44)
	b.pressed.connect(_go_home)
	parent.add_child(b)


func _build_home() -> VBoxContainer:
	var v := _new_page()
	v.add_theme_constant_override("separation", 5)
	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 18)
	v.add_child(brand)
	var emblem := TextureRect.new()
	emblem.texture = load("res://assets/ui/emblem.png")
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.custom_minimum_size = Vector2(122, 122)
	brand.add_child(emblem)
	var brand_text := VBoxContainer.new()
	brand_text.add_theme_constant_override("separation", -7)
	brand_text.alignment = BoxContainer.ALIGNMENT_CENTER
	brand.add_child(brand_text)
	var title := UiKit.label("IRONLINE", 104, Color("#edf4f0"), "bold")
	title.add_theme_constant_override("outline_size", 0)
	brand_text.add_child(title)
	brand_text.add_child(UiKit.label("T A C T I C A L   C O M B I N E D   A R M S", 22, UiKit.AMBER, "semi"))
	var tag := UiKit.label("FIVE OBJECTIVES. EIGHT OPERATORS. ONE VALLEY.", 19, UiKit.TEAL, "mono")
	v.add_child(UiKit.spacer(2))
	v.add_child(tag)
	var desc := UiKit.label("Build a fireteam, hold the capture rings and bleed the enemy's tickets dry. Squad roles, rally beacons, armored vehicles and twelve-player LAN warfare — built for Radmin VPN.", 21, UiKit.MUTED, "body")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(650, 0)
	v.add_child(desc)
	var callsign_row := HBoxContainer.new()
	callsign_row.add_theme_constant_override("separation", 8)
	v.add_child(callsign_row)
	callsign_row.add_child(UiKit.label("OPERATOR", 14, UiKit.DIM, "mono"))
	_callsign_home = UiKit.label("NOMAD", 20, UiKit.TEXT, "bold")
	callsign_row.add_child(_callsign_home)
	callsign_row.add_child(UiKit.label("// ready for tasking", 15, UiKit.DIM, "mono"))
	v.add_child(UiKit.spacer(5))
	var deploy_btn := UiKit.button("DEPLOY  //  OFFLINE OPERATION", true, 60)
	deploy_btn.add_theme_font_size_override("font_size", 26)
	deploy_btn.pressed.connect(_go.bind("deploy"))
	v.add_child(deploy_btn)
	for spec in [
		{"key": "host", "label": "HOST OPERATION  //  RADMIN VPN + UP TO 12 PLAYERS", "primary": false},
		{"key": "join", "label": "JOIN OPERATION  //  DIRECT IP CONNECT", "primary": false},
		{"key": "armory", "label": "ARMORY  //  LOADOUTS & WEAPON TELEMETRY", "primary": false},
		{"key": "manual", "label": "FIELD MANUAL  //  CONTROLS & MULTIPLAYER GUIDE", "primary": false},
	]:
		var b := UiKit.button(spec["label"], spec["primary"], 48)
		b.add_theme_font_size_override("font_size", 21)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_go.bind(spec["key"]))
		v.add_child(b)
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 10)
	v.add_child(low)
	var settings_btn := UiKit.button("SETTINGS", false, 46)
	settings_btn.add_theme_font_size_override("font_size", 19)
	settings_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_btn.pressed.connect(func(): settings_requested.emit())
	low.add_child(settings_btn)
	var quit_btn := UiKit.button("QUIT", false, 46)
	quit_btn.add_theme_font_size_override("font_size", 19)
	quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit_btn.pressed.connect(func(): quit_requested.emit())
	low.add_child(quit_btn)
	return v


func _build_deploy_page() -> VBoxContainer:
	var v := _new_page()
	v.add_child(UiKit.label("OPERATION CONFIGURATION  //  OFFLINE", 15, UiKit.AMBER, "mono"))
	v.add_child(UiKit.label("OFFLINE DEPLOYMENT", 43, UiKit.TEXT, "bold"))
	var intro := UiKit.label("Kestrel Valley — Control. You plus AI riflemen against a Legion battlegroup. Seven allied bots and eight hostiles fill the two eight-operator teams. Everything you learn here carries into multiplayer.", 19, UiKit.MUTED, "body")
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(intro)
	v.add_child(UiKit.label("SELECT FACTION", 15, UiKit.TEAL, "mono"))
	var teams := HBoxContainer.new()
	teams.add_theme_constant_override("separation", 10)
	v.add_child(teams)
	for t in [0, 1]:
		var b := UiKit.button("%s\n%s" % [GameData.TEAM_NAMES[t], "Rapid carbines · blue force" if t == 0 else "Hard-hitting rifles · orange force"], false, 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(_select_team.bind(t))
		teams.add_child(b)
		_team_buttons[t] = b
	v.add_child(UiKit.label("SELECT COMBAT ROLE", 15, UiKit.TEAL, "mono"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for cid in GameData.CLASS_ORDER:
		var info: Dictionary = GameData.CLASS_INFO[cid]
		var b := UiKit.button("%s  //  %s\n%s" % [info["tag"], info["name"], info["ability_name"]], false, 68)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 19)
		b.pressed.connect(_select_class.bind(cid))
		grid.add_child(b)
		_class_buttons[cid] = b
	_deploy_summary = UiKit.label("", 19, UiKit.MUTED, "body")
	_deploy_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_deploy_summary)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(grow)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	_back_row(row)
	_deploy_btn = UiKit.button("LAUNCH OPERATION  //  DEPLOY", true, 54)
	_deploy_btn.add_theme_font_size_override("font_size", 25)
	_deploy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_btn.pressed.connect(_launch_offline)
	row.add_child(_deploy_btn)
	return v


func _build_host_page() -> VBoxContainer:
	var v := _new_page()
	v.add_child(UiKit.label("OPERATION CONFIGURATION  //  SERVER", 15, UiKit.AMBER, "mono"))
	v.add_child(UiKit.label("HOST AN OPERATION", 43, UiKit.TEXT, "bold"))
	var intro := UiKit.label("Your machine becomes the authoritative host. Up to 12 operators — friends and AI riflemen combined — fight across Kestrel Valley. Hosting uses UDP and works directly over Radmin VPN.", 19, UiKit.MUTED, "body")
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(intro)
	_callsign_host = UiKit.make_input("Your callsign")
	_add_field(v, "CALLSIGN", _callsign_host)
	_server_name_edit = UiKit.make_input("Server name", "IRONLINE // KESTREL VALLEY")
	_add_field(v, "SERVER NAME", _server_name_edit)
	var port_row := HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 12)
	v.add_child(port_row)
	var ph := VBoxContainer.new()
	ph.add_theme_constant_override("separation", 4)
	ph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_row.add_child(ph)
	ph.add_child(UiKit.label("UDP PORT", 15, UiKit.DIM, "mono"))
	_host_port_edit = UiKit.make_input("27015", "27015")
	ph.add_child(_host_port_edit)
	var mh := VBoxContainer.new()
	mh.add_theme_constant_override("separation", 4)
	mh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_row.add_child(mh)
	mh.add_child(UiKit.label("MAX OPERATORS", 15, UiKit.DIM, "mono"))
	_max_players_opt = OptionButton.new()
	_max_players_opt.custom_minimum_size = Vector2(0, 50)
	for n in [4, 6, 8, 10, 12, 16]:
		_max_players_opt.add_item("%d  (human + AI fill)" % n, n)
	_max_players_opt.select(4) # 12
	mh.add_child(_max_players_opt)
	var guide := UiKit.panel(Color(0.035, 0.075, 0.094, 0.82), UiKit.LINE_SOFT, 3, 18, 12)
	v.add_child(guide)
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 4)
	guide.add_child(gv)
	gv.add_child(UiKit.label("RADMIN VPN QUICK START", 15, UiKit.TEAL, "mono"))
	var steps := UiKit.label("1. Everyone installs Radmin VPN and joins the same private network.\n2. Host clicks OPEN SERVER below. If Windows Firewall asks, allow UDP 27015 on Private networks.\n3. Friends choose JOIN OPERATION and enter the host's Radmin IPv4 address.", 19, UiKit.MUTED, "body")
	steps.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gv.add_child(steps)
	_host_local_ip = UiKit.label("THIS MACHINE  //  RADMIN IP: %s" % (main._get_local_vpn_ip() if main != null else "CHECK RADMIN VPN"), 16, UiKit.AMBER_HOT, "mono")
	gv.add_child(_host_local_ip)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(grow)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	_back_row(row)
	var b := UiKit.button("OPEN SERVER  //  START OPERATION", true, 54)
	b.add_theme_font_size_override("font_size", 24)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(_host_pressed)
	row.add_child(b)
	return v


func _build_join_page() -> VBoxContainer:
	var v := _new_page()
	v.add_child(UiKit.label("OPERATION CONFIGURATION  //  CLIENT", 15, UiKit.AMBER, "mono"))
	v.add_child(UiKit.label("JOIN AN OPERATION", 43, UiKit.TEXT, "bold"))
	var intro := UiKit.label("Connect directly to your friend's host over Radmin VPN. Enter the IPv4 address Radmin assigns to the host — no port forwarding, no relay server, no account.", 19, UiKit.MUTED, "body")
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(intro)
	_callsign_join = UiKit.make_input("Your callsign")
	_add_field(v, "CALLSIGN", _callsign_join)
	_join_addr_edit = UiKit.make_input("e.g. 26.123.45.67")
	_add_field(v, "HOST RADMIN VPN IPv4", _join_addr_edit)
	_join_port_edit = UiKit.make_input("27015", "27015")
	_add_field(v, "UDP PORT", _join_port_edit)
	var guide := UiKit.panel(Color(0.035, 0.075, 0.094, 0.82), UiKit.LINE_SOFT, 3, 18, 12)
	v.add_child(guide)
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 4)
	guide.add_child(gv)
	gv.add_child(UiKit.label("BEFORE YOU CONNECT", 15, UiKit.TEAL, "mono"))
	var tips := UiKit.label("• Radmin VPN is running and you can see the host's computer in the network list.\n• The host has opened the server and allowed UDP when prompted by Windows Firewall.\n• Both players run the same IRONLINE build. The server fills both teams with bots and adds you to the smaller side.", 19, UiKit.MUTED, "body")
	tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gv.add_child(tips)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(grow)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	_back_row(row)
	var b := UiKit.button("CONNECT  //  JOIN SERVER", true, 54)
	b.add_theme_font_size_override("font_size", 25)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(_join_pressed)
	row.add_child(b)
	return v


func _build_armory_page() -> VBoxContainer:
	var v := _new_page()
	v.add_theme_constant_override("separation", 7)
	v.add_child(UiKit.label("REFERENCE  //  LOADOUTS", 15, UiKit.AMBER, "mono"))
	var title_row := HBoxContainer.new()
	v.add_child(title_row)
	var title := UiKit.label("ARMORY", 43, UiKit.TEXT, "bold")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	var back_top := UiKit.button("←  BACK", false, 38)
	back_top.add_theme_font_size_override("font_size", 17)
	back_top.custom_minimum_size = Vector2(110, 38)
	back_top.pressed.connect(_go_home)
	title_row.add_child(back_top)
	# Weapon showcase
	var stage := UiKit.panel(Color(0.02, 0.048, 0.064, 0.95), UiKit.LINE_SOFT, 3, 8, 6)
	stage.custom_minimum_size = Vector2(0, 214)
	v.add_child(stage)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = Vector2(0, 198)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(container)
	var vp := SubViewport.new()
	vp.size = Vector2i(900, 300)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.018, 0.04, 0.054, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.75, 0.8)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.2
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32, 38, 0)
	key.light_color = Color("#ffe0b5")
	key.light_energy = 2.2
	key.shadow_enabled = true
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-10, -132, 0)
	rim.light_color = Color("#61c8e6")
	rim.light_energy = 1.25
	vp.add_child(rim)
	_armory_pivot = Node3D.new()
	_armory_pivot.position = Vector3(0.0, 0.02, -0.15)
	vp.add_child(_armory_pivot)
	var cam := Camera3D.new()
	cam.position = Vector3(1.28, 0.34, 1.45)
	cam.fov = 30.0
	cam.near = 0.05
	cam.far = 30.0
	cam.current = true
	vp.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0.0, -0.1, -0.26), Vector3.UP)
	# subtle grid floor
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(5.0, 5.0)
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(0, -0.44, 0)
	floor_mesh.material_override = ModelFactory.material(Color("#06131a"), 0.75, 0.1)
	vp.add_child(floor_mesh)

	v.add_child(UiKit.label("SELECT PLATFORM", 14, UiKit.TEAL, "mono"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	v.add_child(flow)
	for cid in GameData.CLASS_ORDER:
		var info: Dictionary = GameData.CLASS_INFO[cid]
		var b := UiKit.button("%s  %s" % [info["tag"], info["name"]], false, 38)
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_constant_override("h_separation", 2)
		b.pressed.connect(_armory_select.bind(cid))
		flow.add_child(b)
		_armory_buttons[cid] = b
	var detail := UiKit.panel(Color(0.035, 0.075, 0.094, 0.82), UiKit.LINE_SOFT, 3, 18, 10)
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(detail)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 3)
	detail.add_child(dv)
	var dh := HBoxContainer.new()
	dv.add_child(dh)
	_armory_title = UiKit.label("VK-4 CARBINE", 30, UiKit.TEXT, "bold")
	_armory_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(_armory_title)
	_armory_role = UiKit.label("SQUAD LEADER", 16, UiKit.AMBER, "mono")
	dh.add_child(_armory_role)
	_armory_desc = UiKit.label("", 18, UiKit.MUTED, "body")
	_armory_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_armory_desc)
	_armory_loadout = UiKit.label("", 18, UiKit.TEXT, "semi")
	_armory_loadout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_armory_loadout)
	var sgrid := GridContainer.new()
	sgrid.columns = 2
	sgrid.add_theme_constant_override("h_separation", 20)
	sgrid.add_theme_constant_override("v_separation", 4)
	dv.add_child(sgrid)
	for stat_key in ["DAMAGE", "FIRE RATE", "MAGAZINE", "RELOAD", "RANGE"]:
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 8)
		srow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sgrid.add_child(srow)
		var sl := UiKit.label(stat_key, 13, UiKit.DIM, "mono")
		sl.custom_minimum_size = Vector2(78, 0)
		srow.add_child(sl)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(100, 9)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("fill", UiKit.flat(UiKit.AMBER, Color(0, 0, 0, 0), 0, 1, 1, 1))
		srow.add_child(bar)
		var val := UiKit.label("", 16, UiKit.TEXT, "mono")
		val.custom_minimum_size = Vector2(76, 0)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		srow.add_child(val)
		_armory_stats[stat_key] = bar
		_armory_stat_vals[stat_key] = val
	_armory_ability = UiKit.label("", 17, UiKit.AMBER_HOT, "semi")
	_armory_ability.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_armory_ability)
	return v


func _build_manual_page() -> VBoxContainer:
	var v := _new_page()
	v.add_theme_constant_override("separation", 8)
	v.add_child(UiKit.label("FIELD REFERENCE  //  IRONLINE v%s" % (main.GAME_VERSION if main != null else "1.0.0"), 15, UiKit.AMBER, "mono"))
	var title_row := HBoxContainer.new()
	v.add_child(title_row)
	var title := UiKit.label("FIELD MANUAL", 43, UiKit.TEXT, "bold")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	var back_top := UiKit.button("←  BACK", false, 38)
	back_top.add_theme_font_size_override("font_size", 17)
	back_top.custom_minimum_size = Vector2(110, 38)
	back_top.pressed.connect(_go_home)
	title_row.add_child(back_top)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var sv := VBoxContainer.new()
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_theme_constant_override("separation", 10)
	scroll.add_child(sv)
	_manual_section(sv, "THE OPERATION", "CONTROL // KESTREL VALLEY. VANGUARD (blue) and LEGION (orange) start with 320 tickets. Five objectives — A HARBOR, B FOUNDRY, C CROSSROADS, D RELAY, E DEPOT — are captured by standing inside their 25 m ring. More boots capture faster. Two teams inside the ring contest it. Every death costs one ticket; losing an objective costs eight. The side holding more objectives bleeds the enemy's tickets every four seconds. Reach zero tickets or trail on tickets when the 20-minute clock expires and the operation ends.")
	_manual_section(sv, "INFANTRY CONTROLS", "WASD move  ·  Mouse aim  ·  LMB fire  ·  RMB aim down sights  ·  R reload  ·  1/2/3 weapons  ·  G role ability  ·  F board / dismount vehicle  ·  Shift sprint  ·  Ctrl crouch  ·  Space jump. Tab: scoreboard. M: full tactical map. Enter: chat. Esc: command menu. In chat, prefix a message with /a to address both teams.")
	_manual_section(sv, "SIX SPECIALISTS", "SL — Squad Leader: place a RALLY BEACON with G. Allies can spawn on it; it disappears when an enemy comes within eight metres or after five minutes. RF — Rifleman: AMMO BAG restocks nearby reserves. MD — Combat Medic: TRAUMA PULSE heals you and allies within 9 m for 55. MG — Machine Gunner: 80-round belt, heavy suppression, AMMO CACHE. MR — Marksman: 4x scope and STEADY AIM. AT — Anti-Armor: press 2 or G for the R-7 launcher; rockets wreck TALON-8 vehicles.")
	_manual_section(sv, "TALON-8 LIGHT ARMORED VEHICLE", "Each base stages a TALON-8 just outside the gate. Press F beside it to man the driver/gunner station. W/S throttle, A/D steer, mouse aims the 30 mm autocannon, LMB fires. F dismounts. The hull absorbs most rifle rounds; rockets and cannon shells are lethal. A destroyed vehicle respawns at its base after 24 seconds.")
	_manual_section(sv, "RADMIN VPN MULTIPLAYER", "1. Install Radmin VPN on every PC and join the same private network. 2. Host selects HOST OPERATION, confirms UDP 27015, and clicks OPEN SERVER. Allow UDP 27015 through Windows Firewall for Private networks when prompted. 3. The host reads their Radmin IPv4 address on the HOST screen or in Radmin VPN. 4. Friends select JOIN OPERATION, enter that IPv4 address and port 27015, then CONNECT. 5. The host sees JOIN messages as players arrive. Each human replaces one AI slot on their assigned team, keeping both sides at eight. Up to 12 human operators are supported.")
	_manual_section(sv, "FIELD TIPS", "Squad Leaders should place rallies behind cover on the friendly side of the next objective. Use the minimap and M-map to watch ownership flip and spot enemy muzzle flashes. One medic and one support gunner per push keeps a fireteam alive. Anti-Armor should open on TALON-8s before they reach the capture ring. Use the Q key to cycle weapon slots, and pick up enemies at range with the Marksman only when a teammate is spotting for you.")
	_manual_section(sv, "ABOUT THIS BUILD", "IRONLINE is an original tactical combined-arms FPS created from scratch for this project. It is inspired by the squad-teamwork genre but is not affiliated with, endorsed by, or derived from Offworld Industries or the Squad franchise. Environment textures and sky are CC0 assets from Poly Haven; all other models, audio, UI art and code are generated for this build.")
	return v


func _manual_section(parent: VBoxContainer, heading: String, body: String) -> void:
	var p := UiKit.panel(Color(0.035, 0.075, 0.094, 0.8), UiKit.LINE_SOFT, 3, 16, 10)
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	v.add_child(UiKit.label(heading, 15, UiKit.TEAL, "mono"))
	var l := UiKit.label(body, 18, UiKit.MUTED, "body")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)


func _add_field(parent: VBoxContainer, label_text: String, field: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	parent.add_child(v)
	v.add_child(UiKit.label(label_text, 15, UiKit.DIM, "mono"))
	v.add_child(field)


func _process(delta: float) -> void:
	if not visible:
		return
	if _armory_pivot != null and _page == "armory":
		var t := Time.get_ticks_msec() * 0.001
		_armory_pivot.rotation.y = -0.55 + sin(t * 0.42) * 0.32
		_armory_pivot.rotation.x = 0.02 + sin(t * 0.31) * 0.025
		_armory_pivot.position.y = 0.02 + sin(t * 0.7) * 0.008
		_armory_pivot.rotate_x(delta * 0.03)
		# Keep rotation bounded so the preview never tumbles.
		_armory_pivot.rotation.x = clampf(_armory_pivot.rotation.x, -0.08, 0.12)


func _go(page: String) -> void:
	if not _pages.has(page):
		return
	_page = page
	for key in _pages.keys():
		_pages[key].visible = key == page
	_status.visible = false
	_status_text = ""
	if page == "deploy":
		_select_team(_pending_team, false)
		if not GameData.CLASS_INFO.has(_pending_class):
			_pending_class = "rifleman"
		_select_class(_pending_class, false)
		_refresh_deploy_page()
	elif page == "host":
		if _callsign_host != null:
			_callsign_host.text = _callsign()
		if _host_local_ip != null and main != null:
			_host_local_ip.text = "THIS MACHINE  //  RADMIN IP: %s" % main._get_local_vpn_ip()
	elif page == "join":
		if _callsign_join != null:
			_callsign_join.text = _callsign()
	elif page == "armory":
		_armory_select(_armory_class, false)
	if main != null:
		main.play_ui_sfx("click")


func _go_home() -> void:
	_go("home")
	if main != null:
		main.play_ui_sfx("back")


func _callsign() -> String:
	if main != null and main.player_name != "":
		return str(main.player_name)
	return "RECRUIT"


func _select_team(team: int, sound: bool = true) -> void:
	_pending_team = clampi(team, 0, 1)
	team_changed.emit(_pending_team)
	_refresh_deploy_page()
	if sound and main != null:
		main.play_ui_sfx("click")


func _select_class(cid: String, sound: bool = true) -> void:
	if not GameData.CLASS_INFO.has(cid):
		return
	_pending_class = cid
	class_changed.emit(cid)
	_refresh_deploy_page()
	if sound and main != null:
		main.play_ui_sfx("click")


func _refresh_deploy_page() -> void:
	for t in _team_buttons.keys():
		var b: Button = _team_buttons[t]
		var col: Color = GameData.TEAM_COLORS[t]
		if t == _pending_team:
			b.add_theme_stylebox_override("normal", UiKit.flat(Color(col.r * 0.19, col.g * 0.19, col.b * 0.19, 0.98), col, 2, 3, 20, 12))
			b.add_theme_stylebox_override("hover", UiKit.flat(Color(col.r * 0.23, col.g * 0.23, col.b * 0.23, 1.0), col.lightened(0.2), 2, 3, 20, 12))
			b.add_theme_color_override("font_color", col.lightened(0.25))
			b.add_theme_color_override("font_hover_color", Color("#fff7e5"))
		else:
			b.add_theme_stylebox_override("normal", UiKit.flat(Color(0.04, 0.085, 0.104, 0.92), UiKit.LINE_SOFT, 1, 3, 20, 12))
			b.add_theme_stylebox_override("hover", UiKit.flat(Color(0.075, 0.125, 0.145, 0.98), col, 2, 3, 20, 12))
			b.add_theme_color_override("font_color", UiKit.MUTED)
			b.add_theme_color_override("font_hover_color", Color("#fff7e5"))
	for cid in _class_buttons.keys():
		var b: Button = _class_buttons[cid]
		if cid == _pending_class:
			b.add_theme_stylebox_override("normal", UiKit.flat(Color(0.17, 0.14, 0.075, 0.98), UiKit.AMBER, 2, 3, 20, 12))
			b.add_theme_stylebox_override("hover", UiKit.flat(Color(0.21, 0.17, 0.08, 1.0), UiKit.AMBER_HOT, 2, 3, 20, 12))
			b.add_theme_color_override("font_color", Color("#fff2d1"))
			b.add_theme_color_override("font_hover_color", Color("#fff8e8"))
		else:
			b.add_theme_stylebox_override("normal", UiKit.flat(Color(0.04, 0.085, 0.104, 0.92), UiKit.LINE_SOFT, 1, 3, 20, 12))
			b.add_theme_stylebox_override("hover", UiKit.flat(Color(0.075, 0.125, 0.145, 0.98), UiKit.TEAL, 2, 3, 20, 12))
			b.add_theme_color_override("font_color", UiKit.TEXT)
			b.add_theme_color_override("font_hover_color", Color("#fff8e8"))
	if _deploy_summary != null:
		var info: Dictionary = GameData.CLASS_INFO[_pending_class]
		_deploy_summary.text = "%s  //  %s\n%s\n%s\nRange 20:00  ·  8 vs 8 (you + AI)  ·  Map: Kestrel Valley" % [GameData.TEAM_NAMES[_pending_team], info["name"], info["desc"], GameData.class_loadout_label(_pending_class, _pending_team)]
	if _deploy_btn != null:
		_deploy_btn.text = "LAUNCH OPERATION  //  %s %s" % [GameData.TEAM_TAGS[_pending_team], str(GameData.CLASS_INFO[_pending_class]["tag"])]


func _launch_offline() -> void:
	if main != null:
		main.play_ui_sfx("deploy")
	deploy_offline_requested.emit(_pending_team, _pending_class)


func _host_pressed() -> void:
	if main == null:
		return
	var port := int(_host_port_edit.text.strip_edges()) if _host_port_edit.text.strip_edges().is_valid_int() else 27015
	var max_players := 12
	if _max_players_opt.selected >= 0:
		max_players = _max_players_opt.get_item_id(_max_players_opt.selected)
	var callsign := _callsign_host.text.strip_edges()
	if callsign == "":
		callsign = _callsign()
	main.player_name = callsign
	host_requested.emit(clampi(port, 1024, 65535), max_players, _server_name_edit.text.strip_edges(), callsign)


func _join_pressed() -> void:
	if main == null:
		return
	var addr := _join_addr_edit.text.strip_edges()
	if addr == "":
		show_status("ENTER THE HOST'S RADMIN VPN IPv4 ADDRESS", true)
		return
	var port := int(_join_port_edit.text.strip_edges()) if _join_port_edit.text.strip_edges().is_valid_int() else 27015
	var callsign := _callsign_join.text.strip_edges()
	if callsign == "":
		callsign = _callsign()
	main.player_name = callsign
	join_requested.emit(addr, clampi(port, 1024, 65535), callsign)


func _cancel_connect() -> void:
	if main != null:
		main._close_network_peer()
		main.app_state = 0
		_connecting_overlay.visible = false
		_go("join")
		show_status("CONNECTION CANCELLED", false)


func _armory_select(cid: String, sound: bool = true) -> void:
	if not GameData.CLASS_INFO.has(cid):
		return
	_armory_class = cid
	var info: Dictionary = GameData.CLASS_INFO[cid]
	var loadout := GameData.loadout_for(cid, 0)
	var wid: String = "launcher" if cid == "at" else str(loadout["weapons"][0])
	var spec: Dictionary = GameData.WEAPONS[wid]
	if _armory_gun != null and is_instance_valid(_armory_gun):
		_armory_gun.queue_free()
	_armory_gun = ModelFactory.build_weapon_model(wid, 0, false)
	_armory_gun.position = Vector3(0.0, 0.02, -0.02)
	_armory_gun.scale = Vector3.ONE * 1.65
	_armory_pivot.add_child(_armory_gun)
	_armory_title.text = str(spec["name"])
	_armory_role.text = "%s  //  %s" % [info["name"], info["role"]]
	_armory_desc.text = str(info["desc"])
	_armory_loadout.text = "LOADOUT  //  " + GameData.class_loadout_label(cid, 0)
	_armory_ability.text = "%s  [G]  —  %s" % [info["ability_name"], info["ability_desc"]]
	var vals := {
		"DAMAGE": [float(spec["damage"]), 170.0, str(int(spec["damage"]))],
		"FIRE RATE": [float(spec["rpm"]), 820.0, "%d RPM" % int(spec["rpm"])],
		"MAGAZINE": [float(spec["mag"]), 80.0, "%d RDS" % int(spec["mag"])],
		"RELOAD": [float(spec["reload"]), 4.5, "%.2fs" % float(spec["reload"])],
		"RANGE": [float(spec["range"]), 360.0, "%dm" % int(spec["range"])],
	}
	for key in vals.keys():
		var info_v: Array = vals[key]
		var bar: ProgressBar = _armory_stats[key]
		bar.max_value = float(info_v[1])
		bar.value = float(info_v[0])
		var val: Label = _armory_stat_vals[key]
		val.text = str(info_v[2])
	for bcid in _armory_buttons.keys():
		var b: Button = _armory_buttons[bcid]
		if bcid == cid:
			b.add_theme_stylebox_override("normal", UiKit.flat(Color(0.17, 0.14, 0.075, 0.98), UiKit.AMBER, 2, 3, 16, 7))
			b.add_theme_stylebox_override("hover", UiKit.flat(Color(0.2, 0.16, 0.08, 1.0), UiKit.AMBER_HOT, 2, 3, 16, 7))
			b.add_theme_color_override("font_color", UiKit.AMBER_HOT)
			b.add_theme_color_override("font_hover_color", UiKit.AMBER_HOT)
		else:
			b.add_theme_stylebox_override("normal", UiKit.flat(Color(0.04, 0.085, 0.104, 0.94), UiKit.LINE_SOFT, 1, 3, 16, 7))
			b.add_theme_stylebox_override("hover", UiKit.flat(Color(0.075, 0.125, 0.145, 0.98), UiKit.TEAL, 2, 3, 16, 7))
			b.add_theme_color_override("font_color", UiKit.MUTED)
			b.add_theme_color_override("font_hover_color", Color("#fff7df"))
	if sound and main != null:
		main.play_ui_sfx("click")


func set_player_name(pname: String) -> void:
	if _callsign_home != null:
		_callsign_home.text = _clean_display(pname)
	if _callsign_host != null and _callsign_host.text.strip_edges() == "":
		_callsign_host.text = pname
	if _callsign_join != null and _callsign_join.text.strip_edges() == "":
		_callsign_join.text = pname


func _clean_display(s: String) -> String:
	return s.strip_edges().to_upper() if s.strip_edges() != "" else "RECRUIT"


func set_selected_team(team: int) -> void:
	_pending_team = clampi(team, 0, 1)
	if _built:
		_refresh_deploy_page()


func set_selected_class(cid: String) -> void:
	if GameData.CLASS_INFO.has(cid):
		_pending_class = cid
		if _built:
			_refresh_deploy_page()


func show_status(text: String, error: bool = false) -> void:
	_status_text = text
	_status_error = error
	if _status != null:
		_status.text = text
		_status.visible = text != ""
		_status.add_theme_color_override("font_color", UiKit.DANGER.lightened(0.15) if error else UiKit.TEAL)


func show_connecting(text: String) -> void:
	if _connecting_overlay == null:
		return
	_connecting_label.text = text
	_connecting_overlay.visible = true
	_connecting_overlay.move_to_front()


func reset_to_home() -> void:
	if not _built:
		return
	if _connecting_overlay != null:
		_connecting_overlay.visible = false
	_status.text = ""
	_status.visible = false
	_status_text = ""
	_page = "home"
	for key in _pages.keys():
		_pages[key].visible = key == "home"
	set_player_name(_callsign())
