class_name GameHUD
extends CanvasLayer
## In-match HUD: vitals, tickets, capture state, minimap, kill feed, chat,
## deployment screen, tactical map, scoreboard, pause menu and match result.

var main = null
var root: Control
var overlay: HudOverlay
var deploy: DeployScreen
var scoreboard: ScoreboardPanel
var big_map: TacticalMap
var _minimap: TacticalMap
var _built := false

var _tickets_label_v: Label
var _tickets_label_l: Label
var _timer_label: Label
var _ticket_bar_v: ProgressBar
var _ticket_bar_l: ProgressBar
var _point_chips: Array[Dictionary] = []
var _objective_status: Label
var _squad_rows: Array[Label] = []
var _squad_title: Label
var _vitals_panel: PanelContainer
var _weapon_panel: PanelContainer
var _vehicle_panel: PanelContainer
var _hp_label: Label
var _hp_bar: ProgressBar
var _stamina_bar: ProgressBar
var _vital_class_label: Label
var _weapon_name: Label
var _weapon_mode: Label
var _ammo_label: Label
var _ammo_reserve_label: Label
var _reload_bar: ProgressBar
var _weapon_hint: Label
var _ability_name: Label
var _ability_state: Label
var _vehicle_name: Label
var _vehicle_hull_label: Label
var _vehicle_hull_bar: ProgressBar
var _vehicle_ammo_label: Label
var _vehicle_speed_label: Label
var _interact_label: Label
var _notify_box: VBoxContainer
var _feed_box: VBoxContainer
var _chat_box: VBoxContainer
var _chat_input: LineEdit
var _death_panel: Control
var _death_title: Label
var _death_detail: Label
var _death_timer_label: Label
var _deploy_visible := false
var _end_visible := false
var _big_map_visible := false
var _pause_visible := false
var _settings_open := false
var _pause_panel: Control
var _pause_title: Label
var _pause_sub: Label
var _pause_leave_btn: Button
var _pause_settings_btn: Button
var _pause_resume_btn: Button
var _big_map_panel: Control
var _end_panel: Control
var _end_title: Label
var _end_sub: Label
var _end_score: Label
var _end_stats: Label
var _end_btn: Button
var _damage_flash: ColorRect
var _flash_overlay: ColorRect
var _scope_mask: ColorRect
var _death_timer := 0.0
var _death_respawn_total := 5.0
var _hit_timer := 0.0
var _hit_kill := false
var _hit_head := false
var _damage_indicators: Array[Dictionary] = []
var _last_squad_sig := ""
var _last_chip_sig := ""
var _notification_nodes: Array[Control] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	layer = 5
	root = Control.new()
	root.name = "HUDRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Full-screen colour flashes sit behind the HUD widgets and crosshair.
	_flash_overlay = ColorRect.new()
	_flash_overlay.color = Color(1, 0.93, 0.8, 0.0)
	_flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_flash_overlay)
	_flash_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_damage_flash = ColorRect.new()
	_damage_flash.color = Color(0.7, 0.02, 0.02, 0.0)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_damage_flash)
	_damage_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_scope_mask = ColorRect.new()
	_scope_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var scope_material := ShaderMaterial.new()
	scope_material.shader = load("res://shaders/scope_mask.gdshader")
	scope_material.set_shader_parameter("radius", 0.385)
	_scope_mask.material = scope_material
	_scope_mask.visible = false
	root.add_child(_scope_mask)
	_scope_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	overlay = HudOverlay.new()
	overlay.hud = self
	overlay.main = main
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_top_bar()
	_build_squad_panel()
	_build_minimap()
	_build_vitals()
	_build_weapon_panel()
	_build_vehicle_panel()
	_build_centers()
	_build_feed_and_chat()
	_build_death_overlay()
	_build_deploy_screen()
	_build_big_map()
	_build_pause_menu()
	_build_scoreboard()
	_build_end_overlay()


func _keep_mouse_ignore(ctrl: Control) -> void:
	if ctrl is BaseButton or ctrl is LineEdit or ctrl is TextEdit:
		return
	ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in ctrl.get_children():
		if c is Control:
			_keep_mouse_ignore(c)


func _build_top_bar() -> void:
	var wrap := VBoxContainer.new()
	wrap.anchor_left = 0.5
	wrap.anchor_right = 0.5
	wrap.anchor_top = 0.0
	wrap.anchor_bottom = 0.0
	wrap.offset_left = -430
	wrap.offset_right = 430
	wrap.offset_top = 14
	wrap.offset_bottom = 136
	wrap.add_theme_constant_override("separation", 6)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(wrap)
	var top_panel := UiKit.panel(Color(0.025, 0.058, 0.077, 0.91), UiKit.LINE_SOFT, 3, 18, 10)
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(top_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	_tickets_label_v = UiKit.label("VANGUARD  320", 23, GameData.TEAM_COLORS[0], "bold")
	_tickets_label_v.custom_minimum_size = Vector2(210, 0)
	row.add_child(_tickets_label_v)
	_timer_label = UiKit.label("20:00  //  KESTREL VALLEY", 18, UiKit.TEXT, "mono")
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_timer_label)
	_tickets_label_l = UiKit.label("320  LEGION", 23, GameData.TEAM_COLORS[1], "bold")
	_tickets_label_l.custom_minimum_size = Vector2(210, 0)
	_tickets_label_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_tickets_label_l)
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 12)
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bar_row)
	_ticket_bar_v = _make_ticket_bar(GameData.TEAM_COLORS[0])
	bar_row.add_child(_ticket_bar_v)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.add_child(chips)
	for i in range(GameData.POINTS.size()):
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(52, 28)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lbl := UiKit.label(str(GameData.POINTS[i]["letter"]), 19, UiKit.TEXT, "bold")
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip.add_child(lbl)
		chips.add_child(chip)
		_point_chips.append({"panel": chip, "label": lbl})
	_ticket_bar_l = _make_ticket_bar(GameData.TEAM_COLORS[1])
	bar_row.add_child(_ticket_bar_l)
	_objective_status = UiKit.label("AWAITING DEPLOYMENT", 17, UiKit.AMBER_HOT, "semi")
	_objective_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective_status.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.04, 0.95))
	_objective_status.add_theme_constant_override("outline_size", 7)
	wrap.add_child(_objective_status)


func _make_ticket_bar(color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = float(GameData.MAX_TICKETS)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 9)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", UiKit.flat(Color(0.02, 0.045, 0.06, 0.86), Color(0, 0, 0, 0), 0, 1, 1, 1))
	bar.add_theme_stylebox_override("fill", UiKit.flat(color, Color(0, 0, 0, 0), 0, 1, 1, 1))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


func _build_squad_panel() -> void:
	var p := UiKit.panel(Color(0.025, 0.058, 0.077, 0.86), UiKit.LINE_SOFT, 3, 16, 12)
	p.anchor_left = 0.0
	p.anchor_right = 0.0
	p.anchor_top = 0.0
	p.anchor_bottom = 0.0
	p.offset_left = 26
	p.offset_top = 150
	p.offset_right = 362
	p.offset_bottom = 454
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	_squad_title = UiKit.label("FIRETEAM  //  VANGUARD", 16, UiKit.TEAL, "mono")
	_squad_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_squad_title)
	head.add_child(UiKit.label("8 MAX", 13, UiKit.DIM, "mono"))
	v.add_child(UiKit.hsep())
	for i in range(8):
		var l := UiKit.label("", 17, UiKit.TEXT, "mono")
		l.clip_text = true
		l.custom_minimum_size = Vector2(0, 24)
		v.add_child(l)
		_squad_rows.append(l)
	v.add_child(UiKit.spacer(3))
	v.add_child(UiKit.hsep())
	var legend := UiKit.label("G  ROLE ABILITY     R  RELOAD     F  VEHICLE", 12, UiKit.DIM, "mono")
	v.add_child(legend)


func _build_minimap() -> void:
	var p := UiKit.panel(Color(0.025, 0.058, 0.077, 0.88), UiKit.LINE_SOFT, 3, 10, 8)
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.anchor_top = 0.0
	p.anchor_bottom = 0.0
	p.offset_left = -288
	p.offset_right = -24
	p.offset_top = 150
	p.offset_bottom = 416
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	var t := UiKit.label("KESTREL VALLEY", 15, UiKit.TEAL, "mono")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(UiKit.label("M  FULL MAP", 12, UiKit.DIM, "mono"))
	_minimap = TacticalMap.new()
	_minimap.main = main
	_minimap.mini = true
	_minimap.interactive = false
	_minimap.custom_minimum_size = Vector2(228, 228)
	_minimap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_minimap)
	_keep_mouse_ignore(p)


func _build_vitals() -> void:
	_vitals_panel = UiKit.panel(Color(0.025, 0.058, 0.077, 0.88), UiKit.LINE_SOFT, 3, 16, 10)
	_vitals_panel.anchor_left = 0.0
	_vitals_panel.anchor_right = 0.0
	_vitals_panel.anchor_top = 1.0
	_vitals_panel.anchor_bottom = 1.0
	_vitals_panel.offset_left = 26
	_vitals_panel.offset_right = 392
	_vitals_panel.offset_top = -136
	_vitals_panel.offset_bottom = -24
	_vitals_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_vitals_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals_panel.add_child(v)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	_vital_class_label = UiKit.label("RIFLEMAN  //  VANGUARD", 14, UiKit.TEAL, "mono")
	_vital_class_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_vital_class_label)
	head.add_child(UiKit.label("VITALS", 13, UiKit.DIM, "mono"))
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hp_row)
	_hp_label = UiKit.label("100", 40, UiKit.TEXT, "bold")
	_hp_label.custom_minimum_size = Vector2(72, 0)
	hp_row.add_child(_hp_label)
	var hp_right := VBoxContainer.new()
	hp_right.add_theme_constant_override("separation", 3)
	hp_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_row.add_child(hp_right)
	_hp_bar = ProgressBar.new()
	_hp_bar.max_value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(0, 10)
	_hp_bar.add_theme_stylebox_override("fill", UiKit.flat(UiKit.GOOD, Color(0, 0, 0, 0), 0, 1, 1, 1))
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_right.add_child(_hp_bar)
	_stamina_bar = ProgressBar.new()
	_stamina_bar.max_value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size = Vector2(0, 5)
	_stamina_bar.add_theme_stylebox_override("fill", UiKit.flat(UiKit.TEAL, Color(0, 0, 0, 0), 0, 1, 1, 1))
	_stamina_bar.add_theme_stylebox_override("background", UiKit.flat(Color(0.02, 0.045, 0.06, 0.86), Color(0, 0, 0, 0), 0, 1, 1, 1))
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_right.add_child(_stamina_bar)
	var tiny := HBoxContainer.new()
	tiny.add_theme_constant_override("separation", 10)
	tiny.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tiny)
	tiny.add_child(UiKit.label("HEALTH", 12, UiKit.DIM, "mono"))
	tiny.add_child(UiKit.label("STAMINA", 12, UiKit.TEAL.darkened(0.1), "mono"))
	_keep_mouse_ignore(_vitals_panel)


func _build_weapon_panel() -> void:
	_weapon_panel = UiKit.panel(Color(0.025, 0.058, 0.077, 0.9), UiKit.LINE_SOFT, 3, 18, 10)
	_weapon_panel.anchor_left = 1.0
	_weapon_panel.anchor_right = 1.0
	_weapon_panel.anchor_top = 1.0
	_weapon_panel.anchor_bottom = 1.0
	_weapon_panel.offset_left = -422
	_weapon_panel.offset_right = -24
	_weapon_panel.offset_top = -208
	_weapon_panel.offset_bottom = -24
	_weapon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_weapon_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_panel.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	_weapon_mode = UiKit.label("AUTO", 13, UiKit.AMBER, "mono")
	_weapon_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_weapon_mode)
	top.add_child(UiKit.label("1/2/3 SWAP", 12, UiKit.DIM, "mono"))
	_weapon_name = UiKit.label("VK-4 CARBINE", 23, UiKit.TEXT, "bold")
	_weapon_name.clip_text = true
	v.add_child(_weapon_name)
	var ammo_row := HBoxContainer.new()
	ammo_row.add_theme_constant_override("separation", 8)
	ammo_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ammo_row)
	_ammo_label = UiKit.label("30", 48, UiKit.TEXT, "bold")
	_ammo_label.custom_minimum_size = Vector2(68, 0)
	ammo_row.add_child(_ammo_label)
	var ammo_side := VBoxContainer.new()
	ammo_side.add_theme_constant_override("separation", -3)
	ammo_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ammo_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_row.add_child(ammo_side)
	_ammo_reserve_label = UiKit.label("/ 180 RESERVE", 17, UiKit.MUTED, "mono")
	ammo_side.add_child(_ammo_reserve_label)
	_reload_bar = ProgressBar.new()
	_reload_bar.max_value = 1.0
	_reload_bar.show_percentage = false
	_reload_bar.custom_minimum_size = Vector2(0, 5)
	_reload_bar.add_theme_stylebox_override("fill", UiKit.flat(UiKit.AMBER, Color(0, 0, 0, 0), 0, 1, 1, 1))
	_reload_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_side.add_child(_reload_bar)
	_weapon_hint = UiKit.label("LMB FIRE   RMB ADS   R RELOAD   G ABILITY", 12, UiKit.DIM, "mono")
	v.add_child(_weapon_hint)
	v.add_child(UiKit.hsep())
	var ability_row := HBoxContainer.new()
	ability_row.add_theme_constant_override("separation", 8)
	ability_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ability_row)
	ability_row.add_child(UiKit.chip("G", UiKit.AMBER, 15, 7, 1))
	_ability_name = UiKit.label("AMMO BAG", 16, UiKit.TEXT, "semi")
	_ability_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ability_row.add_child(_ability_name)
	_ability_state = UiKit.label("READY", 15, UiKit.TEAL, "mono")
	ability_row.add_child(_ability_state)
	_keep_mouse_ignore(_weapon_panel)


func _build_vehicle_panel() -> void:
	_vehicle_panel = UiKit.panel(Color(0.025, 0.058, 0.077, 0.92), UiKit.LINE, 3, 18, 10)
	_vehicle_panel.anchor_left = 1.0
	_vehicle_panel.anchor_right = 1.0
	_vehicle_panel.anchor_top = 1.0
	_vehicle_panel.anchor_bottom = 1.0
	_vehicle_panel.offset_left = -422
	_vehicle_panel.offset_right = -24
	_vehicle_panel.offset_top = -200
	_vehicle_panel.offset_bottom = -24
	_vehicle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vehicle_panel.visible = false
	root.add_child(_vehicle_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vehicle_panel.add_child(v)
	v.add_child(UiKit.label("CREW STATION  //  DRIVER / GUNNER", 13, UiKit.AMBER, "mono"))
	_vehicle_name = UiKit.label("TALON-8 LAV", 26, UiKit.TEXT, "bold")
	v.add_child(_vehicle_name)
	var hull_row := HBoxContainer.new()
	hull_row.add_theme_constant_override("separation", 10)
	hull_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hull_row)
	_vehicle_hull_label = UiKit.label("HULL 420 / 420", 16, UiKit.MUTED, "mono")
	_vehicle_hull_label.custom_minimum_size = Vector2(160, 0)
	hull_row.add_child(_vehicle_hull_label)
	_vehicle_hull_bar = ProgressBar.new()
	_vehicle_hull_bar.max_value = 1.0
	_vehicle_hull_bar.show_percentage = false
	_vehicle_hull_bar.custom_minimum_size = Vector2(0, 9)
	_vehicle_hull_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vehicle_hull_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_vehicle_hull_bar.add_theme_stylebox_override("fill", UiKit.flat(UiKit.AMBER, Color(0, 0, 0, 0), 0, 1, 1, 1))
	hull_row.add_child(_vehicle_hull_bar)
	var ammo_row := HBoxContainer.new()
	ammo_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ammo_row)
	_vehicle_ammo_label = UiKit.label("30MM  //  40 RDS", 27, UiKit.TEXT, "bold")
	_vehicle_ammo_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ammo_row.add_child(_vehicle_ammo_label)
	_vehicle_speed_label = UiKit.label("0 KM/H", 19, UiKit.TEAL, "mono")
	ammo_row.add_child(_vehicle_speed_label)
	v.add_child(UiKit.label("W/S DRIVE   A/D STEER   LMB FIRE   F EXIT", 12, UiKit.DIM, "mono"))
	_keep_mouse_ignore(_vehicle_panel)


func _build_centers() -> void:
	_interact_label = UiKit.label("", 21, UiKit.AMBER_HOT, "semi")
	_interact_label.anchor_left = 0.5
	_interact_label.anchor_right = 0.5
	_interact_label.anchor_top = 1.0
	_interact_label.anchor_bottom = 1.0
	_interact_label.offset_left = -300
	_interact_label.offset_right = 300
	_interact_label.offset_top = -178
	_interact_label.offset_bottom = -144
	_interact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_label.add_theme_color_override("font_outline_color", Color(0.01, 0.025, 0.03, 0.95))
	_interact_label.add_theme_constant_override("outline_size", 8)
	_interact_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_interact_label)

	_notify_box = VBoxContainer.new()
	_notify_box.anchor_left = 0.5
	_notify_box.anchor_right = 0.5
	_notify_box.anchor_top = 0.0
	_notify_box.anchor_bottom = 0.0
	_notify_box.offset_left = -420
	_notify_box.offset_right = 420
	_notify_box.offset_top = 148
	_notify_box.offset_bottom = 320
	_notify_box.add_theme_constant_override("separation", 4)
	_notify_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_notify_box)


func _build_feed_and_chat() -> void:
	_feed_box = VBoxContainer.new()
	_feed_box.anchor_left = 1.0
	_feed_box.anchor_right = 1.0
	_feed_box.anchor_top = 0.0
	_feed_box.anchor_bottom = 0.0
	_feed_box.offset_left = -440
	_feed_box.offset_right = -24
	_feed_box.offset_top = 432
	_feed_box.offset_bottom = 650
	_feed_box.add_theme_constant_override("separation", 3)
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_feed_box)

	_chat_box = VBoxContainer.new()
	_chat_box.anchor_left = 0.0
	_chat_box.anchor_right = 0.0
	_chat_box.anchor_top = 1.0
	_chat_box.anchor_bottom = 1.0
	_chat_box.offset_left = 28
	_chat_box.offset_right = 560
	_chat_box.offset_top = -440
	_chat_box.offset_bottom = -196
	_chat_box.alignment = BoxContainer.ALIGNMENT_END
	_chat_box.add_theme_constant_override("separation", 3)
	_chat_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_chat_box)

	_chat_input = LineEdit.new()
	_chat_input.anchor_left = 0.0
	_chat_input.anchor_right = 0.0
	_chat_input.anchor_top = 1.0
	_chat_input.anchor_bottom = 1.0
	_chat_input.offset_left = 26
	_chat_input.offset_right = 566
	_chat_input.offset_top = -190
	_chat_input.offset_bottom = -142
	_chat_input.placeholder_text = "TEAM CHAT  //  /a for ALL  //  Enter to send, Esc to cancel"
	_chat_input.max_length = 160
	_chat_input.visible = false
	_chat_input.add_theme_font_size_override("font_size", 20)
	_chat_input.text_submitted.connect(_on_chat_submitted)
	root.add_child(_chat_input)


func _build_death_overlay() -> void:
	_death_panel = Control.new()
	_death_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_panel.visible = false
	root.add_child(_death_panel)
	_death_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var band := ColorRect.new()
	band.color = Color(0.08, 0.008, 0.012, 0.38)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_panel.add_child(band)
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(v)
	var eyebrow := UiKit.label("SIGNAL LOST  //  CASUALTY REPORT", 18, UiKit.DANGER, "mono")
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(eyebrow)
	_death_title = UiKit.label("KILLED IN ACTION", 64, UiKit.TEXT, "bold")
	_death_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_title.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.01, 0.95))
	_death_title.add_theme_constant_override("outline_size", 12)
	v.add_child(_death_title)
	_death_detail = UiKit.label("", 25, UiKit.MUTED, "semi")
	_death_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_detail.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.01, 0.95))
	_death_detail.add_theme_constant_override("outline_size", 8)
	v.add_child(_death_detail)
	v.add_child(UiKit.spacer(18))
	_death_timer_label = UiKit.label("", 20, UiKit.AMBER_HOT, "mono")
	_death_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_death_timer_label)


func _build_deploy_screen() -> void:
	deploy = DeployScreen.new()
	deploy.main = main
	deploy.hud = self
	root.add_child(deploy)
	deploy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deploy.visible = false
	deploy.mouse_filter = Control.MOUSE_FILTER_STOP


func _build_big_map() -> void:
	_big_map_panel = Control.new()
	_big_map_panel.visible = false
	_big_map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_big_map_panel)
	_big_map_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.024, 0.033, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_map_panel.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_map_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := UiKit.panel(Color(0.028, 0.062, 0.08, 0.985), UiKit.LINE, 4, 22, 16)
	panel.custom_minimum_size = Vector2(840, 826)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var title := UiKit.label("KESTREL VALLEY  //  TACTICAL OVERVIEW", 28, UiKit.TEXT, "bold")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiKit.label("M  CLOSE", 15, UiKit.AMBER, "mono"))
	big_map = TacticalMap.new()
	big_map.main = main
	big_map.mini = false
	big_map.interactive = false
	big_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	big_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	big_map.custom_minimum_size = Vector2(760, 702)
	v.add_child(big_map)
	v.add_child(UiKit.label("BLUE = FRIENDLY   ORANGE = LEGION   DIAMONDS = OBJECTIVES   CIRCLES = SPOTTED MUZZLE FLASHES", 14, UiKit.DIM, "mono"))
	_keep_mouse_ignore(panel)
	_keep_mouse_ignore(center)


func _build_pause_menu() -> void:
	_pause_panel = Control.new()
	_pause_panel.visible = false
	root.add_child(_pause_panel)
	_pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.022, 0.032, 0.8)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_panel.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := UiKit.panel(Color(0.032, 0.07, 0.089, 0.985), UiKit.LINE, 4, 36, 28)
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 11)
	panel.add_child(v)
	v.add_child(UiKit.label("IRONLINE  //  COMMAND OVERLAY", 15, UiKit.AMBER, "mono"))
	_pause_title = UiKit.label("OPERATION PAUSED", 42, UiKit.TEXT, "bold")
	v.add_child(_pause_title)
	_pause_sub = UiKit.label("", 20, UiKit.MUTED, "body")
	_pause_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_pause_sub)
	v.add_child(UiKit.hsep())
	_pause_resume_btn = UiKit.button("RESUME OPERATION", true, 54)
	_pause_resume_btn.pressed.connect(close_pause)
	v.add_child(_pause_resume_btn)
	_pause_settings_btn = UiKit.button("SETTINGS", false, 50)
	_pause_settings_btn.pressed.connect(func():
		if main != null:
			main.open_settings()
	)
	v.add_child(_pause_settings_btn)
	_pause_leave_btn = UiKit.button("LEAVE OPERATION", false, 50)
	_pause_leave_btn.pressed.connect(func():
		if main != null:
			main.leave_match()
	)
	v.add_child(_pause_leave_btn)
	var quit_btn := UiKit.button("QUIT TO DESKTOP", false, 50)
	quit_btn.pressed.connect(func():
		if main != null:
			main._save_settings()
			get_tree().quit()
	)
	v.add_child(quit_btn)
	v.add_child(UiKit.spacer(2))
	v.add_child(UiKit.label("Esc  RESUME     TAB  SCOREBOARD     M  TACTICAL MAP", 14, UiKit.DIM, "mono"))
	_keep_mouse_ignore(panel)
	_keep_mouse_ignore(center)


func _build_scoreboard() -> void:
	scoreboard = ScoreboardPanel.new()
	scoreboard.main = main
	root.add_child(scoreboard)
	scoreboard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scoreboard.visible = false


func _build_end_overlay() -> void:
	_end_panel = Control.new()
	_end_panel.visible = false
	root.add_child(_end_panel)
	_end_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.022, 0.031, 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_end_panel.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := UiKit.panel(Color(0.035, 0.073, 0.093, 0.99), UiKit.LINE, 4, 46, 34)
	panel.custom_minimum_size = Vector2(800, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var eyebrow := UiKit.label("OPERATION COMPLETE  //  KESTREL VALLEY", 17, UiKit.AMBER, "mono")
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(eyebrow)
	_end_title = UiKit.label("VICTORY", 86, UiKit.AMBER_HOT, "bold")
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_end_title)
	_end_sub = UiKit.label("", 24, UiKit.MUTED, "semi")
	_end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_end_sub)
	v.add_child(UiKit.spacer(6))
	_end_score = UiKit.label("VANGUARD 000   //   LEGION 000", 34, UiKit.TEXT, "bold")
	_end_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_end_score)
	v.add_child(UiKit.hsep())
	_end_stats = UiKit.label("", 23, UiKit.MUTED, "mono")
	_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_end_stats)
	v.add_child(UiKit.spacer(12))
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 14)
	v.add_child(actions)
	var quit_btn := UiKit.button("QUIT TO DESKTOP", false, 56)
	quit_btn.custom_minimum_size = Vector2(240, 56)
	quit_btn.pressed.connect(func():
		get_tree().quit()
	)
	actions.add_child(quit_btn)
	_end_btn = UiKit.button("RETURN TO COMMAND", true, 56)
	_end_btn.custom_minimum_size = Vector2(340, 56)
	_end_btn.pressed.connect(func():
		if main != null:
			main.leave_match()
	)
	actions.add_child(_end_btn)
	_keep_mouse_ignore(panel)
	_keep_mouse_ignore(center)


# ---------------------------------------------------------------------------
# Lifecycle callbacks from main
# ---------------------------------------------------------------------------

func on_match_started() -> void:
	if overlay != null:
		overlay.main = main
	for m in [_minimap, big_map]:
		if m != null:
			m.main = main
	if scoreboard != null:
		scoreboard.main = main
	if deploy != null:
		deploy.main = main
		deploy.hud = self
	_deploy_visible = false
	_end_visible = false
	_big_map_visible = false
	_pause_visible = false
	_death_panel.visible = false
	_death_timer = 0.0
	_end_panel.visible = false
	_pause_panel.visible = false
	_big_map_panel.visible = false
	scoreboard.visible = false
	_chat_input.visible = false
	if get_tree().paused:
		get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	open_deploy_screen()


func open_deploy_screen() -> void:
	if main == null or main.match_ended:
		return
	_deploy_visible = true
	_pause_visible = false
	_pause_panel.visible = false
	_big_map_visible = false
	_big_map_panel.visible = false
	_death_panel.visible = false
	scoreboard.visible = false
	if _chat_input.visible:
		_cancel_chat()
	if get_tree().paused:
		get_tree().paused = false
	if deploy != null:
		deploy.open_screen()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func on_local_spawn() -> void:
	_deploy_visible = false
	_death_panel.visible = false
	_end_panel.visible = false
	_pause_panel.visible = false
	_pause_visible = false
	_big_map_panel.visible = false
	_big_map_visible = false
	scoreboard.visible = false
	if deploy != null:
		deploy.close_screen()
	if get_tree().paused:
		get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if main != null:
		var p: TacticalPlayer = main.local_player
		if p != null:
			notify("DEPLOYED  //  %s  //  %s" % [str(main.player_classes.get(p.peer_id, p.class_id)).to_upper(), GameData.TEAM_NAMES[p.team]], GameData.TEAM_COLORS[p.team].lightened(0.15), 3.0)


func on_local_damage(attacker_name: String, _attacker_team: int, amount: float, _headshot: bool, direction: Vector3) -> void:
	var a := clampf(0.12 + amount / 220.0, 0.1, 0.3)
	_damage_flash.color = Color(0.72, 0.03, 0.025, a)
	var tw := create_tween()
	tw.tween_property(_damage_flash, "color:a", 0.0, 0.42)
	var p: TacticalPlayer = main.local_player if main != null else null
	if p != null and direction.length() > 0.01:
		var to_attacker := -direction
		var forward2 := Vector2(-sin(p.look_yaw), -cos(p.look_yaw))
		var right2 := Vector2(cos(p.look_yaw), -sin(p.look_yaw))
		var flat := Vector2(to_attacker.x, to_attacker.z)
		if flat.length() > 0.01:
			var angle := atan2(flat.dot(right2), flat.dot(forward2))
			_damage_indicators.append({"angle": angle, "time": Time.get_ticks_msec() * 0.001 + 1.35, "name": attacker_name})
			while _damage_indicators.size() > 6:
				_damage_indicators.pop_front()


func on_local_death(attacker_name: String, attacker_team: int, weapon_name: String, headshot: bool, delay: float) -> void:
	_death_timer = 2.35
	_death_respawn_total = delay
	_death_panel.visible = true
	_pause_panel.visible = false
	_pause_visible = false
	_big_map_panel.visible = false
	_big_map_visible = false
	scoreboard.visible = false
	if _chat_input.visible:
		_cancel_chat()
	var killer_col := GameData.control_color(attacker_team).lightened(0.15)
	_death_detail.text = "ELIMINATED BY  [%s]  //  %s%s" % [attacker_name, weapon_name, "  //  HEADSHOT" if headshot else ""]
	_death_detail.add_theme_color_override("font_color", killer_col)
	_death_timer_label.text = "REINSERTION WINDOW IN %.1fs" % delay
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if main != null:
		main.play_local_sfx("ticket_loss", -5.0, 0.8)


func hit_confirm(headshot: bool, killed: bool) -> void:
	_hit_timer = 0.26
	_hit_kill = killed
	_hit_head = headshot


func flash_exposure(alpha: float) -> void:
	_flash_overlay.color = Color(1.0, 0.93, 0.8, clampf(alpha, 0.0, 0.6))
	var tw := create_tween()
	tw.tween_property(_flash_overlay, "color:a", 0.0, 0.32)


func on_vehicle_enter(veh: TacticalVehicle) -> void:
	_vehicle_panel.visible = true
	_vitals_panel.visible = false
	_weapon_panel.visible = false
	if _vehicle_name != null and veh != null:
		_vehicle_name.text = veh.display_name


func on_vehicle_exit() -> void:
	_vehicle_panel.visible = false
	_vitals_panel.visible = true
	_weapon_panel.visible = true


func on_settings_overlay(opened: bool) -> void:
	_settings_open = opened
	if opened:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not _pause_visible and not _deploy_visible and not _end_visible and main != null and main.local_player != null and main.local_player.alive:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func refresh(delta: float) -> void:
	if not _built or main == null:
		return
	# Timers
	if _hit_timer > 0.0:
		_hit_timer = maxf(0.0, _hit_timer - delta)
	if overlay != null:
		overlay.hitmarker_timer = _hit_timer
		overlay.hitmarker_kill = _hit_kill
		overlay.hitmarker_head = _hit_head
		overlay.damage_indicators = _damage_indicators
	var now := Time.get_ticks_msec() * 0.001
	for i in range(_damage_indicators.size() - 1, -1, -1):
		if float(_damage_indicators[i]["time"]) <= now:
			_damage_indicators.remove_at(i)
	if _death_timer > 0.0:
		_death_timer -= delta
		var p: TacticalPlayer = main.local_player
		var remain := 0.0
		if p != null and is_instance_valid(p):
			remain = maxf(0.0, p.respawn_at - main.match_elapsed)
		_death_timer_label.text = "REINSERTION WINDOW IN %.1fs" % remain
		if _death_timer <= 0.0:
			_death_panel.visible = false
			if not main.match_ended and not main.match_running == false:
				open_deploy_screen()
	if main.world == null:
		return
	_refresh_topbar()
	_refresh_squad()
	_refresh_player_panels()
	_interact_label.text = main._hud_interaction_text if main._hud_interaction_text != "" else ""
	if _minimap != null:
		_minimap.queue_redraw()
	if big_map != null and _big_map_visible:
		big_map.queue_redraw()


func _refresh_topbar() -> void:
	_tickets_label_v.text = "VANGUARD  %d" % int(main.tickets[0])
	_tickets_label_l.text = "%d  LEGION" % int(main.tickets[1])
	_ticket_bar_v.value = float(main.tickets[0])
	_ticket_bar_l.value = float(main.tickets[1])
	_tickets_label_v.add_theme_color_override("font_color", GameData.TEAM_COLORS[0])
	_tickets_label_l.add_theme_color_override("font_color", GameData.TEAM_COLORS[1])
	var sec := maxi(0, int(ceil(main.match_time_left)))
	_timer_label.text = "%02d:%02d  //  KESTREL VALLEY" % [sec / 60, sec % 60]
	var sig := ""
	var local_team := int(main.selected_team)
	if main.local_player != null and is_instance_valid(main.local_player):
		local_team = main.local_player.team
	for i in range(mini(_point_chips.size(), main.points.size())):
		var p: Dictionary = main.points[i]
		var owner: int = int(p["owner"])
		var cap: int = int(p["capturing_team"])
		var col: Color = GameData.control_color(owner)
		var border := Color(col.r, col.g, col.b, 0.85)
		var bg := Color(col.r, col.g, col.b, 0.18)
		if owner < 0:
			col = UiKit.MUTED
			border = Color(0.5, 0.58, 0.58, 0.5)
			bg = Color(0.08, 0.12, 0.14, 0.7)
		if bool(p["contested"]):
			border = UiKit.AMBER_HOT
			bg = Color(0.95, 0.71, 0.27, 0.16)
		elif cap >= 0 and owner != cap:
			var cc: Color = GameData.TEAM_COLORS[cap]
			border = cc
			bg = Color(cc.r, cc.g, cc.b, 0.16 + 0.18 * float(p["progress"]))
		var chip: Dictionary = _point_chips[i]
		var panel: PanelContainer = chip["panel"]
		var lbl: Label = chip["label"]
		panel.add_theme_stylebox_override("panel", UiKit.flat(bg, border, 2, 2, 2, 1))
		lbl.add_theme_color_override("font_color", border.lightened(0.3))
		sig += str(owner) + str(cap) + str(p["contested"]) + str(int(float(p["progress"]) * 20.0)) + "|"
	if sig != _last_chip_sig:
		_last_chip_sig = sig
	# Objective status line
	var p: TacticalPlayer = main.local_player
	var status := "HOLD THE LINE  //  CAPTURE A-E TO BLEED ENEMY TICKETS"
	var status_col: Color = UiKit.MUTED
	if p != null and is_instance_valid(p) and p.alive:
		if p.out_of_bounds:
			status = "RETURN TO THE COMBAT AREA"
			status_col = UiKit.DANGER
		else:
			var inside := -1
			for i in range(main.points.size()):
				var cp: Dictionary = main.points[i]
				var w: Vector3 = cp["world_pos"]
				if Vector2(p.global_position.x - w.x, p.global_position.z - w.z).length() <= GameData.CAPTURE_RADIUS + 1.0:
					inside = i
					break
			if inside >= 0:
				var cp: Dictionary = main.points[inside]
				var pcol: Color = GameData.TEAM_COLORS[p.team]
				var owner := int(cp["owner"])
				var cap := int(cp["capturing_team"])
				if bool(cp["contested"]):
					status = "CONTESTED  //  %s %s" % [cp["letter"], cp["name"]]
					status_col = UiKit.AMBER_HOT
				elif cap == p.team and owner != p.team:
					status = "CAPTURING  //  %s %s  //  %d%%" % [cp["letter"], cp["name"], int(float(cp["progress"]) * 100.0)]
					status_col = pcol.lightened(0.15)
				elif owner == p.team:
					status = "SECURED  //  %s %s  //  %s" % [cp["letter"], cp["name"], GameData.TEAM_NAMES[p.team]]
					status_col = pcol.lightened(0.15)
				elif owner >= 0:
					status = "ENEMY HELD  //  %s %s  //  CLEAR THE OBJECTIVE" % [cp["letter"], cp["name"]]
					status_col = UiKit.ORANGE
				else:
					status = "NEUTRAL  //  %s %s  //  HOLD THE CIRCLE TO CAPTURE" % [cp["letter"], cp["name"]]
					status_col = UiKit.TEXT
			else:
				# Out of a capture ring: point the player toward the nearest
				# objective that is not safely theirs, with a relative bearing.
				var target_idx := -1
				var best_score := 1e9
				for i in range(main.points.size()):
					var cp2: Dictionary = main.points[i]
					var needs_action: bool = int(cp2["owner"]) != p.team or bool(cp2["contested"])
					if not needs_action:
						continue
					var w2: Vector3 = cp2["world_pos"]
					var d2 := Vector2(w2.x - p.global_position.x, w2.z - p.global_position.z).length()
					d2 -= 35.0 if bool(cp2["contested"]) else 0.0
					if d2 < best_score:
						best_score = d2
						target_idx = i
				if target_idx >= 0:
					var tp: Dictionary = main.points[target_idx]
					var wp: Vector3 = tp["world_pos"]
					var delta := Vector3(wp.x - p.global_position.x, 0.0, wp.z - p.global_position.z)
					var dist_m := delta.length()
					var desired := atan2(-delta.x, -delta.z)
					var rel := wrapf(desired - p.look_yaw, -PI, PI)
					var bearing := "AHEAD"
					if absf(rel) > 0.38:
						bearing = "LEFT" if rel > 0.0 else "RIGHT"
					if absf(rel) > 2.45:
						bearing = "BEHIND"
					var verb := "DEFEND" if int(tp["owner"]) == p.team else "NEXT OBJECTIVE"
					status = "%s  //  %s %s  //  %dm  //  %s" % [verb, tp["letter"], tp["name"], int(round(dist_m)), bearing]
					status_col = GameData.TEAM_COLORS[p.team].lightened(0.16)
	_objective_status.text = status
	_objective_status.add_theme_color_override("font_color", status_col)


func _refresh_squad() -> void:
	var p: TacticalPlayer = main.local_player
	var team: int = int(main.selected_team)
	if p != null and is_instance_valid(p):
		team = p.team
	_squad_title.text = "FIRETEAM  //  %s" % GameData.TEAM_NAMES[team]
	var rows: Array = []
	if p != null and is_instance_valid(p):
		rows.append({"name": p.display_name, "class": p.class_id, "alive": p.alive, "local": true, "kills": p.kills})
	else:
		rows.append({"name": str(main.player_name), "class": str(main.selected_class), "alive": false, "local": true, "kills": 0})
	for b in main.bots:
		if b != null and is_instance_valid(b) and b.team == team:
			rows.append({"name": b.display_name, "class": b.class_id, "alive": b.alive, "local": false, "kills": b.kills})
	for a in main.actors.values():
		if a != null and is_instance_valid(a) and a.team == team and a != p:
			rows.append({"name": a.display_name, "class": a.class_id, "alive": a.alive, "local": false, "kills": a.kills})
	var sig := ""
	for i in range(_squad_rows.size()):
		var lbl := _squad_rows[i]
		if i < rows.size():
			var r: Dictionary = rows[i]
			var info: Dictionary = GameData.CLASS_INFO.get(str(r["class"]), GameData.CLASS_INFO["rifleman"])
			var alive: bool = bool(r["alive"])
			var tag := "YOU" if bool(r["local"]) else "AI"
			var status := "UP" if alive else "DOWN"
			var nm: String = str(r["name"])
			if nm.length() > 12:
				nm = nm.substr(0, 12)
			var line := "%-3s %-12s %-3s %-4s K%02d" % [status, nm, info["tag"], tag, int(r["kills"])]
			lbl.text = line
			if bool(r["local"]):
				lbl.add_theme_color_override("font_color", UiKit.AMBER_HOT if alive else UiKit.DANGER)
			else:
				lbl.add_theme_color_override("font_color", UiKit.TEXT if alive else UiKit.DIM)
			lbl.visible = true
			sig += str(i) + line
		else:
			lbl.visible = false
	_last_squad_sig = sig


func _refresh_player_panels() -> void:
	var p: TacticalPlayer = main.local_player
	if p == null or not is_instance_valid(p):
		_vitals_panel.visible = false
		_weapon_panel.visible = false
		_vehicle_panel.visible = false
		return
	var driving: bool = p.driving_vehicle != null and is_instance_valid(p.driving_vehicle)
	_vehicle_panel.visible = driving and p.alive and not _deploy_visible and not _end_visible
	_vitals_panel.visible = not driving and p.alive
	_weapon_panel.visible = not driving and p.alive
	var scope_now := false
	if not driving and p.alive and p.is_ads and p.ads_blend > 0.55 and bool(p.get_weapon_spec().get("scope", false)) and not _deploy_visible and not _pause_visible and not _end_visible and not _big_map_visible:
		scope_now = true
	if _scope_mask != null:
		_scope_mask.visible = scope_now
	if driving:
		var v: TacticalVehicle = p.driving_vehicle
		_vehicle_name.text = v.display_name
		_vehicle_hull_label.text = "HULL  %d / %d" % [int(maxf(0.0, v.hp)), int(v.max_hp)]
		_vehicle_hull_bar.value = clampf(v.hp / v.max_hp, 0.0, 1.0)
		_vehicle_ammo_label.text = "30MM  //  %d RDS" % v.ammo
		_vehicle_speed_label.text = "%d KM/H" % int(round(absf(v.speed) * 3.6))
		return
	_vital_class_label.text = "%s  //  %s" % [str(GameData.CLASS_INFO[p.class_id]["name"]), GameData.TEAM_NAMES[p.team]]
	_hp_label.text = str(int(ceil(p.hp)))
	_hp_bar.value = p.hp
	_stamina_bar.value = p.stamina
	var hp_col := UiKit.GOOD
	if p.hp < 30.0:
		hp_col = UiKit.DANGER
	elif p.hp < 60.0:
		hp_col = UiKit.AMBER
	_hp_label.add_theme_color_override("font_color", hp_col)
	_hp_bar.add_theme_stylebox_override("fill", UiKit.flat(hp_col, Color(0, 0, 0, 0), 0, 1, 1, 1))
	var spec := p.get_weapon_spec()
	var wid := p.get_weapon_id()
	_weapon_name.text = str(spec["name"])
	var mode := "AUTO" if bool(spec["auto"]) else "SEMI"
	if bool(spec.get("rocket", false)):
		mode = "ROCKET"
	_weapon_mode.text = "%s  //  %s  //  %d" % [mode, str(spec.get("sights", "IRON")), p.current_slot + 1]
	var mag: int = p.ammo_mag[p.current_slot]
	var res: int = p.ammo_reserve[p.current_slot]
	_ammo_label.text = str(mag)
	_ammo_label.add_theme_color_override("font_color", UiKit.DANGER if mag <= maxi(1, int(spec["mag"]) / 5) else UiKit.TEXT)
	_ammo_reserve_label.text = "/ %d RESERVE" % res
	_weapon_hint.text = "LMB FIRE   RMB ADS   R RELOAD   G ABILITY"
	_reload_bar.value = 1.0 if not p.is_reloading else clampf(1.0 - p.reload_timer / maxf(0.1, float(spec["reload"])), 0.0, 1.0)
	var info: Dictionary = GameData.CLASS_INFO[p.class_id]
	_ability_name.text = str(info["ability_name"])
	if p.ability_cd <= 0.05:
		_ability_state.text = "READY"
		_ability_state.add_theme_color_override("font_color", UiKit.TEAL)
	elif p.ability_cd <= 2.0:
		_ability_state.text = "%.1fs" % p.ability_cd
		_ability_state.add_theme_color_override("font_color", UiKit.AMBER)
	else:
		_ability_state.text = "%ds" % int(ceil(p.ability_cd))
		_ability_state.add_theme_color_override("font_color", UiKit.MUTED)
	if p.class_id == "at":
		_ability_state.text = "SLOT %d" % (p.current_slot + 1)
	elif p.class_id == "marksman" and p.focus_timer > 0.0:
		_ability_state.text = "STEADY %.1fs" % p.focus_timer


# ---------------------------------------------------------------------------
# Feeds, notifications and chat
# ---------------------------------------------------------------------------

func _safe_bb(text: String) -> String:
	return text.replace("[", "[lb]")


func add_kill_feed(killer_name: String, killer_team: int, victim_name: String, victim_team: int, weapon_name: String, headshot: bool, kind: String = "kill", message: String = "") -> void:
	if _feed_box == null:
		return
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.autowrap_mode = TextServer.AUTOWRAP_OFF
	rt.custom_minimum_size = Vector2(410, 0)
	rt.size_flags_horizontal = Control.SIZE_SHRINK_END
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_override("normal_font", UiKit.font("mono"))
	rt.add_theme_font_size_override("normal_font_size", 17)
	rt.add_theme_color_override("default_color", UiKit.TEXT)
	rt.add_theme_constant_override("outline_size", 5)
	rt.add_theme_color_override("font_outline_color", Color(0.01, 0.025, 0.03, 0.95))
	if kind == "capture":
		rt.text = "[color=#f2b544]»  %s[/color]" % _safe_bb(message)
	elif kind == "system":
		rt.text = "[color=#52d6c8]»  %s[/color]" % _safe_bb(message)
	else:
		var kc := "#c4d2d0" if killer_team < 0 else GameData.safe_hex(GameData.control_color(killer_team).lightened(0.18))
		var vc := "#c4d2d0" if victim_team < 0 else GameData.safe_hex(GameData.control_color(victim_team).lightened(0.18))
		var wtxt := _safe_bb(weapon_name.to_upper())
		var hs := "  [color=#ffd36a]◆ HS[/color]" if headshot else ""
		rt.text = "[color=%s][b]%s[/b][/color]   [color=#8aa3a3]%s[/color]   [color=%s]%s[/color]%s" % [kc, _safe_bb(killer_name), wtxt, vc, _safe_bb(victim_name), hs]
	_feed_box.add_child(rt)
	while _feed_box.get_child_count() > 6:
		var old := _feed_box.get_child(0)
		_feed_box.remove_child(old)
		old.queue_free()
	rt.modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.tween_property(rt, "modulate:a", 1.0, 0.14)
	var fade := rt.create_tween()
	fade.tween_interval(7.0)
	fade.tween_property(rt, "modulate:a", 0.0, 0.55)
	fade.tween_callback(rt.queue_free)


func add_chat(author: String, team: int, channel: int, text: String) -> void:
	if _chat_box == null:
		return
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.custom_minimum_size = Vector2(520, 0)
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_override("normal_font", UiKit.font("body"))
	rt.add_theme_font_size_override("normal_font_size", 19)
	rt.add_theme_color_override("default_color", UiKit.TEXT)
	rt.add_theme_constant_override("outline_size", 5)
	rt.add_theme_color_override("font_outline_color", Color(0.01, 0.025, 0.03, 0.95))
	var tag := "ALL" if channel == 1 else "TEAM"
	var tag_col := "#f2b544" if channel == 1 else "#52d6c8"
	var name_col := GameData.safe_hex(GameData.control_color(team).lightened(0.18))
	rt.text = "[color=%s][%s][/color] [color=%s][b]%s[/b][/color]  %s" % [tag_col, tag, name_col, _safe_bb(author), _safe_bb(text)]
	_chat_box.add_child(rt)
	while _chat_box.get_child_count() > 7:
		var old := _chat_box.get_child(0)
		_chat_box.remove_child(old)
		old.queue_free()
	var fade := rt.create_tween()
	fade.tween_interval(13.0)
	fade.tween_property(rt, "modulate:a", 0.0, 0.6)
	fade.tween_callback(rt.queue_free)


func notify(text: String, color: Color = UiKit.TEXT, duration: float = 3.2) -> void:
	if _notify_box == null:
		return
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", UiKit.flat(Color(0.024, 0.056, 0.072, 0.94), Color(color.r, color.g, color.b, 0.7), 1, 3, 18, 8))
	var l := UiKit.label(text, 21, color, "semi")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	_notify_box.add_child(p)
	while _notify_box.get_child_count() > 4:
		var old := _notify_box.get_child(0)
		_notify_box.remove_child(old)
		old.queue_free()
	p.modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.16)
	tw.tween_interval(duration)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)


# ---------------------------------------------------------------------------
# Chat input
# ---------------------------------------------------------------------------

func is_typing_chat() -> bool:
	return _chat_input != null and _chat_input.visible


func begin_chat() -> void:
	if _chat_input == null or is_typing_chat():
		return
	if _deploy_visible or _pause_visible or _end_visible or _big_map_visible:
		return
	_chat_input.text = ""
	_chat_input.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_chat_input.grab_focus()


func _finish_chat() -> void:
	if _chat_input == null:
		return
	_chat_input.visible = false
	_chat_input.release_focus()
	_chat_input.text = ""
	if main != null and main.local_player != null and main.local_player.alive and not _pause_visible and not _deploy_visible and not _end_visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _cancel_chat() -> void:
	if _chat_input == null:
		return
	_chat_input.visible = false
	_chat_input.release_focus()
	_chat_input.text = ""


func _on_chat_submitted(text: String) -> void:
	var clean := text.strip_edges()
	var channel := 0
	var lower := clean.to_lower()
	if lower.begins_with("/a "):
		channel = 1
		clean = clean.substr(3)
	elif lower.begins_with("/team "):
		channel = 0
		clean = clean.substr(6)
	if clean.strip_edges() != "" and main != null:
		main.send_chat(clean, channel)
	_finish_chat()


func _input(event: InputEvent) -> void:
	if _chat_input != null and _chat_input.visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_cancel_chat()
			if main != null:
				main.play_ui_sfx("back")
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Pause, map, scoreboard, end screens, input blocking
# ---------------------------------------------------------------------------

func blocks_gameplay_input() -> bool:
	return _deploy_visible or _pause_visible or _big_map_visible or _end_visible or _settings_open or is_typing_chat()


func get_selected_spawn() -> String:
	return deploy.get_selected_spawn() if deploy != null else "base"


func set_deploy_waiting(value: bool) -> void:
	if deploy != null:
		deploy.set_waiting(value)
		_deploy_visible = value or deploy.visible


func is_big_map_open() -> bool:
	return _big_map_visible


func set_scoreboard_visible(value: bool) -> void:
	if scoreboard == null:
		return
	if value and (_deploy_visible or _pause_visible or _end_visible or _big_map_visible):
		value = false
	scoreboard.visible = value


func toggle_big_map() -> void:
	if _deploy_visible or _pause_visible or _end_visible:
		return
	_big_map_visible = not _big_map_visible
	_big_map_panel.visible = _big_map_visible
	if _big_map_visible:
		scoreboard.visible = false
		if is_typing_chat():
			_cancel_chat()
	if main != null:
		main.play_ui_sfx("click")


func handle_escape() -> void:
	if _settings_open or _end_visible:
		return
	if _pause_visible:
		close_pause()
	elif _big_map_visible:
		_big_map_visible = false
		_big_map_panel.visible = false
	elif is_typing_chat():
		_cancel_chat()
	else:
		open_pause()


func open_pause() -> void:
	if _end_visible:
		return
	if is_typing_chat():
		_cancel_chat()
	_pause_visible = true
	_pause_panel.visible = true
	_big_map_visible = false
	_big_map_panel.visible = false
	scoreboard.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if main != null and main.is_online:
		_pause_title.text = "COMMAND MENU"
		_pause_sub.text = "Multiplayer operation in progress. The battle continues while this overlay is open."
		_pause_leave_btn.text = "LEAVE OPERATION"
	else:
		_pause_title.text = "OPERATION PAUSED"
		_pause_sub.text = "Local simulation paused. Resume when ready; settings are saved to user://settings.cfg."
		_pause_leave_btn.text = "ABANDON OPERATION"
		get_tree().paused = true


func close_pause() -> void:
	_pause_visible = false
	_pause_panel.visible = false
	if not main.is_online and get_tree().paused:
		get_tree().paused = false
	if _deploy_visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif main.local_player != null and is_instance_valid(main.local_player) and main.local_player.alive and not _end_visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func show_match_end(win: int, _tickets: Array) -> void:
	_end_visible = true
	_deploy_visible = false
	_pause_visible = false
	_big_map_visible = false
	_death_panel.visible = false
	_pause_panel.visible = false
	_big_map_panel.visible = false
	scoreboard.visible = false
	if _chat_input.visible:
		_cancel_chat()
	if get_tree().paused:
		get_tree().paused = false
	_end_panel.visible = true
	var local_team: int = int(main.selected_team)
	if main.local_player != null and is_instance_valid(main.local_player):
		local_team = main.local_player.team
	if win < 0:
		_end_title.text = "STALEMATE"
		_end_title.add_theme_color_override("font_color", UiKit.TEXT)
		_end_sub.text = "Neither side could break the deadlock."
	elif win == local_team:
		_end_title.text = "VICTORY"
		_end_title.add_theme_color_override("font_color", UiKit.AMBER_HOT)
		_end_sub.text = "%s HOLDS KESTREL VALLEY" % GameData.TEAM_NAMES[win]
	else:
		_end_title.text = "DEFEAT"
		_end_title.add_theme_color_override("font_color", UiKit.DANGER)
		_end_sub.text = "%s CONTROLS THE VALLEY" % GameData.TEAM_NAMES[win]
	_end_score.text = "VANGUARD  %03d   //   LEGION  %03d" % [int(main.tickets[0]), int(main.tickets[1])]
	var p: TacticalPlayer = main.local_player
	if p != null and is_instance_valid(p):
		var acc := 0.0
		if p.shots_fired > 0:
			acc = clampf(float(p.shots_hit) / float(p.shots_fired) * 100.0, 0.0, 100.0)
		_end_stats.text = "YOUR SERVICE RECORD\nKILLS  %d      DEATHS  %d      OBJECTIVES  %d      SCORE  %d" % [p.kills, p.deaths, p.captures, p.score]
	else:
		_end_stats.text = "YOUR SERVICE RECORD\nKILLS  0      DEATHS  0      OBJECTIVES  0      SCORE  0"
	_end_btn.text = "RETURN TO COMMAND"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func apply_settings(_new_settings: Dictionary) -> void:
	pass
