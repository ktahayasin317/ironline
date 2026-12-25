class_name DeployScreen
extends Control
## Tactical deployment screen: live map, spawn choice, six-class loadout picker.

var main = null
var hud = null
var _built := false
var _map: TacticalMap
var _selected_class := "rifleman"
var _selected_spawn := "base"
var _class_buttons: Dictionary = {}
var _spawn_buttons: Dictionary = {}
var _spawn_flow: HFlowContainer
var _detail_name: Label
var _detail_role: Label
var _detail_desc: Label
var _detail_loadout: Label
var _detail_ability_name: Label
var _detail_ability_desc: Label
var _stat_bars: Dictionary = {}
var _stat_vals: Dictionary = {}
var _deploy_btn: Button
var _spawn_name: Label
var _spawn_desc: Label
var _tickets_label: Label
var _time_label: Label
var _class_tag_chip: PanelContainer
var _class_tag_label: Label
var _waiting := false
var _wait_timer := 0.0
var _opened_at_ms := 0
var _spawn_sig := ""
var _refresh_accum := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	visible = false


func _build() -> void:
	if _built:
		return
	_built = true
	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.03, 0.041, 1.0)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grain := TextureRect.new()
	grain.texture = load("res://assets/ui/noise.png")
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.modulate = Color(1, 1, 1, 0.045)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grain)
	grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	margin.add_child(root_v)

	# Top bar
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 20)
	top.custom_minimum_size = Vector2(0, 66)
	root_v.add_child(top)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", -4)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title_box)
	title_box.add_child(UiKit.label("OPERATION IRONLINE  //  KESTREL VALLEY  //  CONTROL", 15, UiKit.AMBER, "mono"))
	title_box.add_child(UiKit.label("CHOOSE YOUR INSERTION", 41, UiKit.TEXT, "bold"))
	var stat_box := VBoxContainer.new()
	stat_box.add_theme_constant_override("separation", -2)
	top.add_child(stat_box)
	_tickets_label = UiKit.label("VANGUARD 320  //  LEGION 320", 22, UiKit.TEXT, "semi")
	_tickets_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stat_box.add_child(_tickets_label)
	_time_label = UiKit.label("TIME 20:00", 17, UiKit.MUTED, "mono")
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stat_box.add_child(_time_label)
	root_v.add_child(UiKit.hsep())

	# Main content: map on the left, loadout on the right
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(content)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(left)
	var map_head := HBoxContainer.new()
	left.add_child(map_head)
	var mh_lbl := UiKit.label("TACTICAL OVERVIEW", 17, UiKit.TEAL, "mono")
	mh_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_head.add_child(mh_lbl)
	map_head.add_child(UiKit.label("SELECT A BLUE INSERTION MARKER", 15, UiKit.MUTED, "mono"))
	var map_panel := UiKit.panel(Color(0.025, 0.055, 0.071, 0.95), UiKit.LINE_SOFT, 3, 8, 8)
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(map_panel)
	_map = TacticalMap.new()
	_map.main = main
	_map.interactive = true
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.custom_minimum_size = Vector2(560, 560)
	_map.spawn_selected.connect(_on_map_spawn_selected)
	map_panel.add_child(_map)

	var spawn_box := VBoxContainer.new()
	spawn_box.add_theme_constant_override("separation", 6)
	left.add_child(spawn_box)
	var spawn_top := HBoxContainer.new()
	spawn_box.add_child(spawn_top)
	var sp_lbl := UiKit.label("INSERTION POINT", 15, UiKit.DIM, "mono")
	sp_lbl.custom_minimum_size = Vector2(160, 0)
	spawn_top.add_child(sp_lbl)
	_spawn_name = UiKit.label("FOB VANGUARD", 22, UiKit.AMBER_HOT, "bold")
	_spawn_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spawn_top.add_child(_spawn_name)
	_spawn_desc = UiKit.label("", 17, UiKit.MUTED, "body")
	spawn_top.add_child(_spawn_desc)
	_spawn_flow = HFlowContainer.new()
	_spawn_flow.add_theme_constant_override("h_separation", 8)
	_spawn_flow.add_theme_constant_override("v_separation", 6)
	spawn_box.add_child(_spawn_flow)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(620, 0)
	right.add_theme_constant_override("separation", 9)
	content.add_child(right)
	var right_head := HBoxContainer.new()
	right.add_child(right_head)
	var rh_lbl := UiKit.label("COMBAT ROLE", 17, UiKit.TEAL, "mono")
	rh_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_head.add_child(rh_lbl)
	right_head.add_child(UiKit.label("ONE OF SIX SPECIALISTS", 15, UiKit.MUTED, "mono"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 9)
	right.add_child(grid)
	for cid in GameData.CLASS_ORDER:
		var info: Dictionary = GameData.CLASS_INFO[cid]
		var btn := UiKit.button("%s  //  %s\n%s" % [info["tag"], info["name"], info["role"]], false, 78)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 20)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(select_class.bind(cid))
		grid.add_child(btn)
		_class_buttons[cid] = btn

	var detail := UiKit.panel(Color(0.035, 0.075, 0.094, 0.86), UiKit.LINE_SOFT, 3, 20, 14)
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(detail)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 5)
	detail.add_child(dv)
	var name_row := HBoxContainer.new()
	dv.add_child(name_row)
	_detail_name = UiKit.label("RIFLEMAN", 33, UiKit.TEXT, "bold")
	_detail_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_detail_name)
	_class_tag_chip = UiKit.chip("ASSAULT", UiKit.TEAL, 15)
	name_row.add_child(_class_tag_chip)
	_class_tag_label = _class_tag_chip.get_child(0)
	_detail_role = UiKit.label("", 15, UiKit.AMBER, "mono")
	dv.add_child(_detail_role)
	_detail_desc = UiKit.label("", 19, UiKit.MUTED, "body")
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.custom_minimum_size = Vector2(0, 52)
	dv.add_child(_detail_desc)
	dv.add_child(UiKit.spacer(2))
	_detail_loadout = UiKit.label("", 18, UiKit.TEXT, "semi")
	_detail_loadout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_detail_loadout)
	dv.add_child(UiKit.spacer(2))
	var ability_row := HBoxContainer.new()
	ability_row.add_theme_constant_override("separation", 10)
	dv.add_child(ability_row)
	ability_row.add_child(UiKit.chip("G", UiKit.AMBER, 16, 8, 2))
	_detail_ability_name = UiKit.label("", 20, UiKit.AMBER_HOT, "bold")
	ability_row.add_child(_detail_ability_name)
	_detail_ability_desc = UiKit.label("", 17, UiKit.MUTED, "body")
	_detail_ability_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_detail_ability_desc)
	var stats_grid := GridContainer.new()
	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 20)
	stats_grid.add_theme_constant_override("v_separation", 5)
	dv.add_child(stats_grid)
	for stat_name in ["MOBILITY", "FIREPOWER", "SUPPORT", "ARMOR"]:
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 8)
		srow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stats_grid.add_child(srow)
		var sl := UiKit.label(stat_name, 14, UiKit.DIM, "mono")
		sl.custom_minimum_size = Vector2(86, 0)
		srow.add_child(sl)
		var bar := ProgressBar.new()
		bar.max_value = 10.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(120, 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("fill", UiKit.flat(UiKit.AMBER, Color(0, 0, 0, 0), 0, 1, 1, 1))
		srow.add_child(bar)
		var val := UiKit.label("5", 16, UiKit.TEXT, "mono")
		val.custom_minimum_size = Vector2(24, 0)
		srow.add_child(val)
		_stat_bars[stat_name] = bar
		_stat_vals[stat_name] = val
	# Bottom deploy row
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	right.add_child(bottom)
	var hint := UiKit.label("FIRE TEAM LINK: TEXT CHAT WITH ENTER\nRALLY BEACONS APPEAR HERE ONCE PLACED", 14, UiKit.DIM, "mono")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(hint)
	_deploy_btn = UiKit.button("DEPLOY  //  SPACE", true, 62)
	_deploy_btn.custom_minimum_size = Vector2(280, 62)
	_deploy_btn.add_theme_font_size_override("font_size", 27)
	_deploy_btn.pressed.connect(_on_deploy_pressed)
	bottom.add_child(_deploy_btn)

	# Footer
	root_v.add_child(UiKit.label("LMB  SELECT SPAWN / CLASS     SPACE  DEPLOY     ENTER  CHAT     TAB  SCOREBOARD     M  FULL MAP", 14, UiKit.DIM, "mono"))


func open_screen() -> void:
	if not _built:
		_build()
	visible = true
	_opened_at_ms = Time.get_ticks_msec()
	_waiting = false
	_wait_timer = 0.0
	_selected_class = str(main.selected_class)
	if not GameData.CLASS_INFO.has(_selected_class):
		_selected_class = "rifleman"
	_selected_spawn = "base"
	_spawn_sig = ""
	_refresh_class_styles()
	_refresh_detail()
	_refresh_spawns(true)
	_map.set_selected_spawn(_selected_spawn)
	_refresh_top()
	queue_redraw()


func close_screen() -> void:
	visible = false
	_waiting = false


func set_waiting(value: bool) -> void:
	_waiting = value
	_wait_timer = 0.0
	_refresh_deploy_button()


func get_selected_spawn() -> String:
	return _selected_spawn


func _process(delta: float) -> void:
	if not visible or main == null:
		return
	if _waiting:
		_wait_timer += delta
		if _wait_timer > 2.4:
			# Never trap a client on a lost/deferred spawn acknowledgement.
			_waiting = false
			_refresh_deploy_button()
	_refresh_accum += delta
	if _refresh_accum >= 0.2:
		_refresh_accum = 0.0
		_refresh_top()
		_refresh_spawns(false)
		_refresh_deploy_button()
		if _map != null:
			_map.set_selected_spawn(_selected_spawn)
			_map.queue_redraw()


func _refresh_top() -> void:
	_tickets_label.text = "VANGUARD %d   //   LEGION %d" % [main.tickets[0], main.tickets[1]]
	var s := maxi(0, int(ceil(main.match_time_left)))
	_time_label.text = "TIME %02d:%02d   //   %s" % [s / 60, s % 60, GameData.MODE_LABEL]


func _refresh_class_styles() -> void:
	for cid in _class_buttons.keys():
		var btn: Button = _class_buttons[cid]
		if cid == _selected_class:
			btn.add_theme_stylebox_override("normal", UiKit.flat(Color(0.16, 0.14, 0.085, 0.98), UiKit.AMBER, 2, 3, 20, 12))
			btn.add_theme_stylebox_override("hover", UiKit.flat(Color(0.2, 0.17, 0.09, 1.0), UiKit.AMBER_HOT, 2, 3, 20, 12))
			btn.add_theme_color_override("font_color", Color("#fff1cf"))
			btn.add_theme_color_override("font_hover_color", Color("#fff8e6"))
		else:
			btn.add_theme_stylebox_override("normal", UiKit.flat(Color(0.04, 0.085, 0.104, 0.94), Color(0.32, 0.48, 0.52, 0.4), 1, 3, 20, 12))
			btn.add_theme_stylebox_override("hover", UiKit.flat(Color(0.075, 0.125, 0.145, 0.98), UiKit.TEAL, 2, 3, 20, 12))
			btn.add_theme_color_override("font_color", UiKit.TEXT)
			btn.add_theme_color_override("font_hover_color", Color("#fff7df"))


func select_class(cid: String) -> void:
	if not GameData.CLASS_INFO.has(cid):
		return
	_selected_class = cid
	main.selected_class = cid
	_refresh_class_styles()
	_refresh_detail()
	play_local("ui_click", -7.0, 1.05)


func _refresh_detail() -> void:
	var info: Dictionary = GameData.CLASS_INFO[_selected_class]
	_detail_name.text = str(info["name"])
	_detail_role.text = "ROLE // %s" % str(info["role"])
	_detail_desc.text = str(info["desc"])
	_detail_loadout.text = "LOADOUT   //   " + GameData.class_loadout_label(_selected_class, int(main.selected_team))
	_detail_ability_name.text = "%s  [G]" % str(info["ability_name"])
	_detail_ability_desc.text = str(info["ability_desc"])
	_class_tag_label.text = str(info["role"])
	var chip_style := UiKit.flat(Color(0.32, 0.84, 0.78, 0.11), Color(0.32, 0.84, 0.78, 0.55), 1, 2, 10, 4)
	_class_tag_chip.add_theme_stylebox_override("panel", chip_style)
	_class_tag_label.add_theme_color_override("font_color", UiKit.TEAL)
	for stat_name in _stat_bars.keys():
		var v := int(info["stats"].get(stat_name, 5))
		_stat_bars[stat_name].value = v
		_stat_vals[stat_name].text = str(v)


func _spawn_candidates() -> Array:
	return _map._spawn_candidates() if _map != null else []


func _refresh_spawns(force: bool) -> void:
	var cands := _spawn_candidates()
	var sig := ""
	for c in cands:
		sig += str(c["id"]) + "|"
	if not force and sig == _spawn_sig:
		return
	_spawn_sig = sig
	# Remove old buttons
	for b in _spawn_flow.get_children():
		b.queue_free()
	_spawn_buttons.clear()
	var valid := false
	for c in cands:
		if c["id"] == _selected_spawn:
			valid = true
		var short := str(c["label"])
		if str(c["kind"]) == "base":
			short = "FOB // MAIN"
		elif str(c["kind"]) == "rally":
			short = "RALLY // %s" % str(c["label"]).trim_prefix("RALLY // ")
		var b := UiKit.button(short, false, 40)
		b.add_theme_font_size_override("font_size", 17)
		b.add_theme_constant_override("h_separation", 4)
		b.pressed.connect(_on_spawn_button.bind(str(c["id"])))
		_spawn_flow.add_child(b)
		_spawn_buttons[c["id"]] = b
	if not valid:
		_selected_spawn = "base"
	_refresh_spawn_styles()
	_refresh_spawn_description()


func _refresh_spawn_styles() -> void:
	for sid in _spawn_buttons.keys():
		var b: Button = _spawn_buttons[sid]
		if sid == _selected_spawn:
			b.add_theme_stylebox_override("normal", UiKit.flat(Color(0.17, 0.14, 0.075, 0.98), UiKit.AMBER, 2, 3, 16, 7))
			b.add_theme_color_override("font_color", UiKit.AMBER_HOT)
		else:
			b.add_theme_stylebox_override("normal", UiKit.flat(Color(0.04, 0.085, 0.104, 0.92), UiKit.LINE_SOFT, 1, 3, 16, 7))
			b.add_theme_color_override("font_color", UiKit.MUTED)


func _refresh_spawn_description() -> void:
	for c in _spawn_candidates():
		if c["id"] == _selected_spawn:
			_spawn_name.text = str(c["label"])
			match str(c["kind"]):
				"base":
					_spawn_desc.text = "Safe main operating base. Vehicles stage outside the gate."
				"point":
					_spawn_desc.text = "Captured sector. Insert directly on the objective."
				"rally":
					_spawn_desc.text = "Forward beacon. Undetected until an enemy closes within 8 m."
			return
	_spawn_name.text = "NO INSERTION AVAILABLE"
	_spawn_desc.text = "Select a captured objective or your base."


func _on_map_spawn_selected(spawn_id: String) -> void:
	_selected_spawn = spawn_id
	_refresh_spawn_styles()
	_refresh_spawn_description()
	_map.set_selected_spawn(_selected_spawn)


func _on_spawn_button(spawn_id: String) -> void:
	_selected_spawn = spawn_id
	_refresh_spawn_styles()
	_refresh_spawn_description()
	_map.set_selected_spawn(_selected_spawn)
	play_local("ui_click", -7.0, 1.05)


func _refresh_deploy_button() -> void:
	if _deploy_btn == null:
		return
	var disabled := _waiting
	var label := "DEPLOY  //  SPACE"
	if _waiting:
		label = "SYNCING INSERTION..."
	else:
		var p: TacticalPlayer = main.local_player
		if p != null and is_instance_valid(p) and not p.alive:
			var remain: float = p.respawn_at - main.match_elapsed
			if remain > 0.05:
				disabled = true
				label = "REDEPLOY IN %.1fs" % remain
	_deploy_btn.disabled = disabled
	_deploy_btn.text = label
	if disabled:
		_deploy_btn.add_theme_stylebox_override("normal", UiKit.flat(Color(0.08, 0.095, 0.1, 0.85), Color(0.3, 0.35, 0.36, 0.45), 1, 3, 22, 12))
		_deploy_btn.add_theme_color_override("font_color", Color(0.52, 0.57, 0.57, 0.9))
	else:
		_deploy_btn.add_theme_stylebox_override("normal", UiKit.flat(UiKit.AMBER, UiKit.AMBER_HOT, 1, 3, 22, 12))
		_deploy_btn.add_theme_color_override("font_color", Color("#0a1216"))


func _on_deploy_pressed() -> void:
	# The click that launched the match may still be releasing when this screen
	# is created. Ignore that same gesture so the player always gets a chance
	# to choose a role and insertion point.
	if Time.get_ticks_msec() - _opened_at_ms < 300:
		return
	var p: TacticalPlayer = main.local_player
	if _waiting:
		return
	if p != null and is_instance_valid(p) and not p.alive and main.match_elapsed < p.respawn_at:
		return
	if main.match_ended:
		return
	_waiting = true
	_refresh_deploy_button()
	play_local("deploy", -3.0)
	main.deploy_player(_selected_class)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if hud != null and (hud._pause_visible or hud._end_visible or hud._settings_open):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_on_deploy_pressed()
			get_viewport().set_input_as_handled()
		elif event.keycode >= KEY_1 and event.keycode <= KEY_6:
			var idx := int(event.keycode - KEY_1)
			if idx < GameData.CLASS_ORDER.size():
				select_class(GameData.CLASS_ORDER[idx])
				get_viewport().set_input_as_handled()


func play_local(sname: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if main != null:
		main.play_local_sfx(sname, db, pitch)
