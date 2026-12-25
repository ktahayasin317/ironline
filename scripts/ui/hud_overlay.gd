class_name HudOverlay
extends Control
## Immediate-mode centre-screen graphics: dynamic crosshair, scope, hit marker,
## damage direction arcs, vehicle reticle and low-health vignette.

var hud = null
var main = null
var hitmarker_timer := 0.0
var hitmarker_kill := false
var hitmarker_head := false
var damage_indicators: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if hud == null or main == null:
		return
	if main.app_state != 2 or hud._deploy_visible or hud._pause_visible or hud._end_visible or hud._big_map_visible:
		return
	var player: TacticalPlayer = main.local_player
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	var center := size * 0.5
	var t := Time.get_ticks_msec() * 0.001
	# Low health and suppression vignette (drawn at the edges only).
	var low := clampf((50.0 - player.hp) / 50.0, 0.0, 1.0)
	var pulse := 0.72 + 0.28 * sin(t * 5.2)
	var vig_a := low * 0.26 * pulse + player.suppression * 0.08
	if vig_a > 0.004:
		var band := minf(size.x, size.y) * 0.085
		for i in range(5):
			var a := vig_a * (1.0 - float(i) / 5.0) * 0.55
			draw_rect(Rect2(0, i * band * 0.5, size.x, band * 0.7), Color(0.35, 0.01, 0.015, a), true)
			draw_rect(Rect2(0, size.y - (i + 1) * band * 0.5, size.x, band * 0.7), Color(0.35, 0.01, 0.015, a), true)
			draw_rect(Rect2(i * band * 0.5, 0, band * 0.7, size.y), Color(0.35, 0.01, 0.015, a), true)
			draw_rect(Rect2(size.x - (i + 1) * band * 0.5, 0, band * 0.7, size.y), Color(0.35, 0.01, 0.015, a), true)

	if player.driving_vehicle != null:
		_draw_vehicle_reticle(center, player, t)
	else:
		var spec := player.get_weapon_spec()
		var scoped: bool = bool(spec.get("scope", false)) and player.ads_blend > 0.58
		if scoped:
			_draw_scope(center, player)
		elif not player.is_sprinting and not hud.is_typing_chat():
			_draw_crosshair(center, player, spec, t)
		if player.is_reloading:
			_draw_reload_ring(center, player)
	# Hit marker
	if hitmarker_timer > 0.0:
		var k: float = clampf(hitmarker_timer / 0.26, 0.0, 1.0)
		var col := Color("#fff0d0")
		if hitmarker_kill:
			col = Color("#ff5d49")
		elif hitmarker_head:
			col = Color("#ffd36a")
		col.a = clampf(k * 1.6, 0.0, 1.0)
		var r0: float = 10.0 + (1.0 - k) * 7.0
		var r1: float = r0 + (14.0 if hitmarker_kill else 10.0)
		var w := 3.2 if hitmarker_kill else 2.4
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var a := center + Vector2(5.5 * sx, 5.5 * sy) + Vector2(3.0 * sx, 3.0 * sy)
				var b := Vector2(sx, sy).normalized()
				draw_line(center + Vector2(8.0 * sx, 8.0 * sy), center + b * r1, col, w, true)
	# Damage direction arcs
	for ind in damage_indicators:
		var age: float = float(ind["time"]) - t
		if age <= 0.0:
			continue
		var alpha := clampf(age / 0.9, 0.0, 1.0)
		var ang: float = float(ind["angle"]) - PI * 0.5
		var rad := minf(size.x, size.y) * 0.24
		draw_arc(center, rad, ang - 0.34, ang + 0.34, 16, Color(1.0, 0.25, 0.18, 0.85 * alpha), 5.0, true)
		draw_arc(center, rad - 8.0, ang - 0.23, ang + 0.23, 12, Color(1.0, 0.55, 0.3, 0.5 * alpha), 2.0, true)


func _draw_scope(center: Vector2, player: TacticalPlayer) -> void:
	var radius := minf(size.x, size.y) * 0.385
	# The full-screen circular mask is rendered by GameHUD's scope shader;
	# this pass only adds the optic rim and illuminated reticle.
	draw_arc(center, radius + 3.0, 0.0, TAU, 120, Color(0.004, 0.008, 0.011, 1.0), 15.0, true)
	draw_arc(center, radius - 3.0, 0.0, TAU, 120, Color(0.085, 0.1, 0.105, 0.9), 2.6, true)
	# Illuminated reticle
	var fg := Color(0.06, 0.07, 0.065, 0.94)
	var fine := Color(0.06, 0.07, 0.065, 0.78)
	draw_line(center - Vector2(radius - 8.0, 0), center - Vector2(14.0, 0), fg, 2.2, true)
	draw_line(center + Vector2(14.0, 0), center + Vector2(radius - 8.0, 0), fg, 2.2, true)
	draw_line(center - Vector2(0, 14.0), center + Vector2(0, radius - 8.0), fg, 2.2, true)
	draw_line(center - Vector2(0, radius - 8.0), center - Vector2(0, 62.0), fg, 3.2, true)
	draw_circle(center, 4.0, Color(1.0, 0.32, 0.2, 0.96))
	draw_arc(center, 4.0, 0.0, TAU, 16, fg, 1.4, true)
	for i in range(1, 5):
		var off := float(i) * 19.0
		var len := 7.0 if i % 2 == 1 else 11.0
		draw_line(center + Vector2(-len, off), center + Vector2(len, off), fine, 1.6, true)
		draw_line(center + Vector2(-len * 0.7, -off), center + Vector2(len * 0.7, -off), fine, 1.3, true)
		if i < 4:
			draw_line(center + Vector2(off, -5.0), center + Vector2(off, 5.0), fine, 1.3, true)
			draw_line(center + Vector2(-off, -5.0), center + Vector2(-off, 5.0), fine, 1.3, true)
	# Range ticks and small rangefinder text
	var f := UiKit.font("mono")
	draw_string(f, center + Vector2(radius * 0.32, radius * 0.62), "100", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.2, 0.23, 0.22, 0.7))
	draw_string(f, center + Vector2(-radius * 0.32, radius * 0.52), "VK-12 // 4x", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.2, 0.23, 0.22, 0.64))


func _draw_crosshair(center: Vector2, player: TacticalPlayer, spec: Dictionary, t: float) -> void:
	var speed_factor := clampf(Vector2(player.velocity.x, player.velocity.z).length() / 7.0, 0.0, 1.0)
	var spread_deg: float = float(spec["spread"]) + player.bloom * 0.75
	if player.is_ads:
		spread_deg *= 0.33
	if player.is_crouch:
		spread_deg *= 0.78
	spread_deg *= 1.0 + speed_factor * 0.4
	if player.focus_timer > 0.0:
		spread_deg *= 0.62
	var fov_scale := player.current_fov / maxf(player.base_fov, 1.0)
	var gap: float = clampf(5.0 + spread_deg * 7.8, 5.0, 44.0) * fov_scale
	if spec["class"] == "launcher":
		gap = 16.0
	var alpha := 0.92 if not player.is_ads else 1.0
	var col := Color(0.96, 0.98, 0.95, alpha)
	var shadow := Color(0.0, 0.03, 0.04, 0.72 * alpha)
	var length := 9.0 if spec["class"] != "launcher" else 12.0
	# Shadow then bright strokes
	for pass_i in range(2):
		var c := shadow if pass_i == 0 else col
		var w := 3.6 if pass_i == 0 else 1.9
		draw_line(center + Vector2(-gap - length, 0), center + Vector2(-gap, 0), c, w, true)
		draw_line(center + Vector2(gap, 0), center + Vector2(gap + length, 0), c, w, true)
		draw_line(center + Vector2(0, -gap - length), center + Vector2(0, -gap), c, w, true)
		draw_line(center + Vector2(0, gap), center + Vector2(0, gap + length), c, w, true)
	draw_circle(center, 2.1, col)
	if spec["class"] == "launcher":
		var amber := Color(1.0, 0.72, 0.33, 0.92)
		draw_arc(center, 23.0, 0.0, TAU, 28, amber, 1.6, true)
		for k in range(4):
			var a := k * PI * 0.5 + PI * 0.25
			draw_line(center + Vector2(cos(a), sin(a)) * 26.0, center + Vector2(cos(a), sin(a)) * 34.0, amber, 2.0, true)
	# Focus timer bracket
	if player.focus_timer > 0.0:
		var r := 31.0 + 4.0 * sin(t * 4.0)
		draw_arc(center, r, 0.0, TAU, 32, Color(0.32, 0.84, 0.78, 0.55), 1.6, true)


func _draw_reload_ring(center: Vector2, player: TacticalPlayer) -> void:
	var spec := player.get_weapon_spec()
	var total := maxf(0.1, float(spec["reload"]))
	var progress := clampf(1.0 - player.reload_timer / total, 0.0, 1.0)
	draw_arc(center, 34.0, -PI * 0.5, -PI * 0.5 + TAU, 40, Color(0.02, 0.05, 0.06, 0.65), 5.0, true)
	draw_arc(center, 34.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 40, UiKit.AMBER, 3.2, true)


func _draw_vehicle_reticle(center: Vector2, player: TacticalPlayer, _t: float) -> void:
	var veh = player.driving_vehicle
	if veh == null or not is_instance_valid(veh):
		return
	var col := Color("#ffd27a")
	var gap := 30.0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := center + Vector2(gap * sx, gap * sy)
			draw_line(corner, corner + Vector2(-12.0 * sx, 0), col, 2.0, true)
			draw_line(corner, corner + Vector2(0, -12.0 * sy), col, 2.0, true)
	draw_circle(center, 2.6, col)
	draw_arc(center, 78.0, -PI * 0.5 + 0.35, -PI * 0.5 + 0.95, 16, Color(col.r, col.g, col.b, 0.55), 2.0, true)
	draw_arc(center, 78.0, PI * 0.5 - 0.95, PI * 0.5 - 0.35, 16, Color(col.r, col.g, col.b, 0.55), 2.0, true)
	if veh.reload_timer > 0.0:
		draw_arc(center, 42.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - veh.reload_timer / 2.8), 32, UiKit.TEAL, 3.0, true)
