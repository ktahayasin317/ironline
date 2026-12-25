class_name UiKit
extends RefCounted
## Shared visual language: deep navy glass, warm signal amber, cold cyan.

const BG := Color("#050c11")
const BG_MID := Color("#0a1820")
const PANEL := Color(0.035, 0.075, 0.096, 0.93)
const PANEL_SOLID := Color("#0b1921")
const PANEL_LIGHT := Color("#10252f")
const LINE := Color(0.32, 0.48, 0.52, 0.46)
const LINE_SOFT := Color(0.32, 0.48, 0.52, 0.18)
const TEXT := Color("#e8f2f0")
const MUTED := Color("#93a9a9")
const DIM := Color("#5e7478")
const AMBER := Color("#f2b544")
const AMBER_HOT := Color("#ffd36a")
const TEAL := Color("#52d6c8")
const BLUE := Color("#4dd9ff")
const ORANGE := Color("#ff7a3d")
const DANGER := Color("#ff5349")
const GOOD := Color("#9ee27a")

static var font_bold: Font
static var font_semi: Font
static var font_body: Font
static var font_regular: Font
static var font_mono: Font
static var _theme: Theme
static var sfx_callback: Callable = Callable()


static func _ensure_fonts() -> void:
	if font_bold != null:
		return
	font_bold = load("res://assets/fonts/Rajdhani-Bold.ttf")
	font_semi = load("res://assets/fonts/Rajdhani-SemiBold.ttf")
	font_body = load("res://assets/fonts/Rajdhani-Medium.ttf")
	font_regular = load("res://assets/fonts/Rajdhani-Regular.ttf")
	font_mono = load("res://assets/fonts/ShareTechMono-Regular.ttf")


static func font(kind: String = "body") -> Font:
	_ensure_fonts()
	match kind:
		"bold":
			return font_bold
		"semi":
			return font_semi
		"regular":
			return font_regular
		"mono":
			return font_mono
		_:
			return font_body


static func flat(color: Color, border_color: Color = Color(0, 0, 0, 0), border_width: int = 0, radius: int = 3, padding_h: int = 18, padding_v: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border_color
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.content_margin_left = padding_h
	box.content_margin_right = padding_h
	box.content_margin_top = padding_v
	box.content_margin_bottom = padding_v
	return box


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_ensure_fonts()
	var t := Theme.new()
	t.default_font = font_body
	t.default_font_size = 22
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color("#fff7df"))
	t.set_color("font_pressed_color", "Button", Color("#0a1317"))
	t.set_color("font_focus_color", "Button", Color("#fff7df"))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.52, 0.53, 0.65))
	t.set_font("font", "Button", font_semi)
	t.set_font_size("font_size", "Button", 23)

	var btn_normal := flat(Color(0.045, 0.095, 0.118, 0.94), Color(0.32, 0.48, 0.52, 0.52), 1, 3, 20, 12)
	var btn_hover := flat(Color(0.11, 0.16, 0.17, 0.98), AMBER, 2, 3, 20, 12)
	var btn_pressed := flat(AMBER, AMBER_HOT, 1, 3, 20, 12)
	var btn_disabled := flat(Color(0.05, 0.08, 0.09, 0.6), Color(0.25, 0.31, 0.32, 0.35), 1, 3, 20, 12)
	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("focus", "Button", btn_hover)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_constant("h_separation", "Button", 12)
	t.set_constant("outline_size", "Button", 0)

	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, flat(Color(0.025, 0.06, 0.078, 0.96), Color(0.32, 0.48, 0.52, 0.55), 1, 2, 14, 10))
		t.set_stylebox("focus", type, flat(Color(0.035, 0.075, 0.094, 0.98), AMBER, 2, 2, 14, 10))
		t.set_stylebox("read_only", type, flat(Color(0.025, 0.05, 0.06, 0.7), LINE_SOFT, 1, 2, 14, 10))
		t.set_color("font_color", type, TEXT)
		t.set_color("font_placeholder_color", type, DIM)
		t.set_color("caret_color", type, AMBER)
		t.set_color("selection_color", type, Color(0.95, 0.71, 0.27, 0.3))
		t.set_font("font", type, font_body)
		t.set_font_size("font_size", type, 23)

	var pb_bg := flat(Color(0.02, 0.05, 0.065, 0.9), Color(0.32, 0.48, 0.52, 0.35), 1, 2, 3, 3)
	var pb_fill := flat(AMBER, Color(0, 0, 0, 0), 0, 2, 3, 3)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_font_size("font_size", "ProgressBar", 18)

	t.set_stylebox("panel", "PanelContainer", flat(PANEL, LINE_SOFT, 1, 4, 18, 16))
	t.set_stylebox("panel", "Panel", flat(PANEL, LINE_SOFT, 1, 4, 18, 16))

	t.set_stylebox("normal", "OptionButton", btn_normal)
	t.set_stylebox("hover", "OptionButton", btn_hover)
	t.set_stylebox("pressed", "OptionButton", btn_pressed)
	t.set_stylebox("focus", "OptionButton", btn_hover)
	t.set_color("font_color", "OptionButton", TEXT)
	t.set_color("font_hover_color", "OptionButton", Color("#fff7df"))
	t.set_font("font", "OptionButton", font_semi)
	t.set_font_size("font_size", "OptionButton", 21)

	t.set_stylebox("normal", "CheckBox", flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 2, 6, 6))
	t.set_stylebox("hover", "CheckBox", flat(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 2, 6, 6))
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", AMBER_HOT)
	t.set_font("font", "CheckBox", font_body)
	t.set_font_size("font_size", "CheckBox", 21)

	t.set_stylebox("panel", "PopupMenu", flat(Color("#0a1820"), LINE, 1, 3, 10, 8))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color("#0c1518"))
	t.set_stylebox("hover", "PopupMenu", flat(AMBER, Color(0, 0, 0, 0), 0, 2, 10, 6))
	t.set_font("font", "PopupMenu", font_body)
	t.set_font_size("font_size", "PopupMenu", 21)

	t.set_stylebox("background", "TooltipPanel", flat(Color("#08151c"), LINE, 1, 2, 10, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font("font", "TooltipLabel", font_body)
	t.set_font_size("font_size", "TooltipLabel", 18)
	_theme = t
	return t


static func label(text: String, size: int = 22, color: Color = TEXT, kind: String = "body") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, primary: bool = false, min_height: int = 52) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_height)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if primary:
		b.add_theme_stylebox_override("normal", flat(AMBER, AMBER_HOT, 1, 3, 22, 12))
		b.add_theme_stylebox_override("hover", flat(AMBER_HOT, Color("#fff1c0"), 2, 3, 22, 12))
		b.add_theme_stylebox_override("pressed", flat(Color("#c48c25"), AMBER, 1, 3, 22, 12))
		b.add_theme_color_override("font_color", Color("#0a1216"))
		b.add_theme_color_override("font_hover_color", Color("#071014"))
		b.add_theme_color_override("font_pressed_color", Color("#071014"))
	b.mouse_entered.connect(play_sfx.bind("hover"))
	b.focus_entered.connect(play_sfx.bind("hover"))
	b.pressed.connect(play_sfx.bind("click"))
	return b


static func play_sfx(kind: String) -> void:
	if sfx_callback.is_valid():
		sfx_callback.call(kind)


static func spacer(height: float = 12.0) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, height)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


static func hsep(color: Color = LINE_SOFT, height: int = 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, height)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func vsep(color: Color = LINE_SOFT, width: int = 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(width, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func panel(bg: Color = PANEL, border: Color = LINE_SOFT, radius: int = 4, padding_h: int = 20, padding_v: int = 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", flat(bg, border, 1, radius, padding_h, padding_v))
	return p


static func chip(text: String, color: Color = TEAL, size: int = 16, pad_h: int = 10, pad_v: int = 4) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", flat(Color(color.r, color.g, color.b, 0.11), Color(color.r, color.g, color.b, 0.55), 1, 2, pad_h, pad_v))
	var l := label(text, size, color, "mono")
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func full_rect(ctrl: Control) -> void:
	ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func set_margins(ctrl: Control, left: int, top: int, right: int, bottom: int) -> void:
	ctrl.offset_left = left
	ctrl.offset_top = top
	ctrl.offset_right = -right
	ctrl.offset_bottom = -bottom


static func make_input(placeholder: String, value: String = "") -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = value
	e.custom_minimum_size = Vector2(0, 50)
	e.caret_blink = true
	e.select_all_on_focus = true
	return e


static func make_slider(min_value: float, max_value: float, step: float, value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_value
	s.max_value = max_value
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(240, 28)
	var track := flat(Color(0.1, 0.16, 0.18, 0.9), Color(0.35, 0.48, 0.5, 0.35), 1, 3, 2, 4)
	s.add_theme_stylebox_override("slider", track)
	var fill := flat(AMBER, Color(0, 0, 0, 0), 0, 3, 2, 4)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", flat(AMBER_HOT, Color(0, 0, 0, 0), 0, 3, 2, 4))
	return s


static func add_fullscreen_dimmer(parent: Control, alpha: float = 0.68, blur: bool = false) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = Color(0.01, 0.025, 0.035, alpha)
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(rect)
	full_rect(rect)
	if blur:
		# Compatibility renderer has no backdrop blur; use a gradient wash + grain instead.
		var grain := TextureRect.new()
		grain.texture = load("res://assets/ui/noise.png")
		grain.stretch_mode = TextureRect.STRETCH_TILE
		grain.modulate = Color(1, 1, 1, 0.035)
		grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.add_child(grain)
		full_rect(grain)
	return rect
