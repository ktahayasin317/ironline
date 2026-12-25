class_name SettingsPanel
extends Control
## Reusable settings overlay, accessible from both the main menu and pause menu.

var main = null
var _built := false
var _callsign: LineEdit
var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _invert_check: CheckBox
var _content: PanelContainer
var _apply_btn: Button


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
	var dim := UiKit.add_fullscreen_dimmer(self, 0.82, true)
	dim.z_index = 0
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content = UiKit.panel(Color(0.035, 0.073, 0.092, 0.985), UiKit.LINE, 4, 34, 28)
	_content.custom_minimum_size = Vector2(860, 0)
	center.add_child(_content)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_content.add_child(v)
	var eyebrow := UiKit.label("FIELD CONFIGURATION  //  IRONLINE", 15, UiKit.AMBER, "mono")
	v.add_child(eyebrow)
	var title_row := HBoxContainer.new()
	v.add_child(title_row)
	var title := UiKit.label("SYSTEM SETTINGS", 40, UiKit.TEXT, "bold")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	title_row.add_child(UiKit.chip("AUTO-SAVE", UiKit.TEAL, 15))
	v.add_child(UiKit.spacer(4))
	v.add_child(UiKit.hsep())
	v.add_child(UiKit.spacer(2))

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 18)
	v.add_child(name_row)
	var name_lbl := UiKit.label("CALLSIGN", 20, UiKit.MUTED, "semi")
	name_lbl.custom_minimum_size = Vector2(260, 0)
	name_row.add_child(name_lbl)
	_callsign = UiKit.make_input("Your callsign")
	_callsign.max_length = 16
	_callsign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_callsign)

	v.add_child(UiKit.spacer(2))
	_add_slider_row(v, "sensitivity", "MOUSE SENSITIVITY", 0.3, 2.5, 0.05, "%.2f")
	_add_slider_row(v, "fov", "FIELD OF VIEW", 70.0, 105.0, 1.0, "%.0f°")
	v.add_child(UiKit.spacer(4))
	v.add_child(UiKit.label("AUDIO", 16, UiKit.AMBER, "mono"))
	_add_slider_row(v, "master_volume", "MASTER VOLUME", 0.0, 1.0, 0.05, "%d%%", true)
	_add_slider_row(v, "music_volume", "SCORE VOLUME", 0.0, 1.0, 0.05, "%d%%", true)
	_add_slider_row(v, "sfx_volume", "COMBAT & UI VOLUME", 0.0, 1.0, 0.05, "%d%%", true)
	v.add_child(UiKit.spacer(4))
	_invert_check = CheckBox.new()
	_invert_check.text = "INVERT VERTICAL LOOK"
	_invert_check.add_theme_font_override("font", UiKit.font("semi"))
	_invert_check.add_theme_font_size_override("font_size", 20)
	v.add_child(_invert_check)
	v.add_child(UiKit.spacer(4))
	v.add_child(UiKit.hsep())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	v.add_child(actions)
	var hint := UiKit.label("Saved to user://settings.cfg", 16, UiKit.DIM, "mono")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(hint)
	var cancel := UiKit.button("CANCEL", false, 48)
	cancel.custom_minimum_size = Vector2(150, 48)
	cancel.pressed.connect(close_panel)
	actions.add_child(cancel)
	_apply_btn = UiKit.button("APPLY & CLOSE", true, 48)
	_apply_btn.custom_minimum_size = Vector2(220, 48)
	_apply_btn.pressed.connect(_apply_and_close)
	actions.add_child(_apply_btn)


func _add_slider_row(parent: VBoxContainer, key: String, text: String, min_v: float, max_v: float, step: float, fmt: String, percent: bool = false) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)
	var lbl := UiKit.label(text, 20, UiKit.MUTED, "semi")
	lbl.custom_minimum_size = Vector2(260, 0)
	row.add_child(lbl)
	var slider := UiKit.make_slider(min_v, max_v, step, min_v)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var val := UiKit.label("", 20, UiKit.TEXT, "mono")
	val.custom_minimum_size = Vector2(74, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	_sliders[key] = slider
	_value_labels[key] = {"label": val, "fmt": fmt, "percent": percent}
	slider.value_changed.connect(func(v):
		_update_value_label(key, v)
	)


func _update_value_label(key: String, value: float) -> void:
	var info: Dictionary = _value_labels[key]
	var lbl: Label = info["label"]
	if bool(info["percent"]):
		lbl.text = str(info["fmt"]) % int(round(value * 100.0))
	else:
		lbl.text = str(info["fmt"]) % value


func open_panel(current: Dictionary, callsign: String) -> void:
	if not _built:
		_build()
	_callsign.text = callsign
	for key in _sliders.keys():
		var slider: HSlider = _sliders[key]
		var v := float(current.get(key, slider.min_value))
		slider.set_value_no_signal(clampf(v, slider.min_value, slider.max_value))
		_update_value_label(key, slider.value)
	_invert_check.button_pressed = bool(current.get("invert_y", false))
	visible = true
	move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	play_local("ui_click", -5.0)
	if main != null and main.hud != null and main.hud._pause_visible:
		main.hud.on_settings_overlay(true)


func close_panel() -> void:
	if not visible:
		return
	visible = false
	play_local("ui_click", -5.0, 0.85)
	if main != null and main.hud != null:
		main.hud.on_settings_overlay(false)


func _apply_and_close() -> void:
	if main == null:
		visible = false
		return
	var values: Dictionary = {}
	for key in _sliders.keys():
		values[key] = float(_sliders[key].value)
	values["invert_y"] = _invert_check.button_pressed
	main.apply_settings_from_panel(values, _callsign.text)
	play_local("deploy", -7.0, 1.12)
	close_panel()


func play_local(sname: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if main != null:
		main.play_local_sfx(sname, db, pitch)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_panel()
		get_viewport().set_input_as_handled()
