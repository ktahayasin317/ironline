class_name ScoreboardPanel
extends Control
## Hold-Tab field report: both teams, tickets, class, K/D/A-style stats and score.

var main = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if main == null:
		return
	var vp := size
	var font_bold := UiKit.font("bold")
	var font_semi := UiKit.font("semi")
	var font_body := UiKit.font("body")
	var font_mono := UiKit.font("mono")
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.01, 0.028, 0.038, 0.82), true)
	var panel_w := minf(vp.x - 120.0, 1460.0)
	var panel_h := minf(vp.y - 100.0, 790.0)
	var origin := Vector2((vp.x - panel_w) * 0.5, (vp.y - panel_h) * 0.5)
	draw_rect(Rect2(origin, Vector2(panel_w, panel_h)), Color(0.03, 0.064, 0.082, 0.985), true)
	draw_rect(Rect2(origin, Vector2(panel_w, panel_h)), UiKit.LINE, false, 1.5)
	# Header
	draw_rect(Rect2(origin, Vector2(panel_w, 86.0)), Color(0.045, 0.09, 0.112, 1.0), true)
	draw_rect(Rect2(origin + Vector2(0, 86.0), Vector2(panel_w, 2.0)), Color(0.95, 0.71, 0.27, 0.8), true)
	draw_string(font_mono, origin + Vector2(30, 30), "AFTER-ACTION TELEMETRY  //  LIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiKit.AMBER)
	draw_string(font_bold, origin + Vector2(30, 66), "FIELD REPORT", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, UiKit.TEXT)
	var clock := _format_time(main.match_time_left)
	var tw := font_mono.get_string_size(clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	draw_string(font_mono, origin + Vector2(panel_w - tw - 32, 56), clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UiKit.TEXT)
	draw_string(font_mono, origin + Vector2(panel_w - 155, 30), "TIME REMAINING", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.MUTED)

	var rows: Array = main.get_scoreboard_rows()
	var gap := 26.0
	var col_w := (panel_w - 60.0 - gap) * 0.5
	for team in [0, 1]:
		var x0: float = origin.x + 30.0 + float(team) * (col_w + gap)
		var y0 := origin.y + 108.0
		var col: Color = GameData.TEAM_COLORS[team]
		draw_rect(Rect2(Vector2(x0, y0), Vector2(col_w, 62.0)), Color(col.r, col.g, col.b, 0.11), true)
		draw_rect(Rect2(Vector2(x0, y0), Vector2(5.0, 62.0)), col, true)
		draw_string(font_bold, Vector2(x0 + 22, y0 + 40), GameData.TEAM_NAMES[team], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, col.lightened(0.15))
		var tks: int = int(main.tickets[team])
		var ticket_txt := "%d TICKETS" % tks
		var tw2 := font_mono.get_string_size(ticket_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(font_mono, Vector2(x0 + col_w - tw2 - 16, y0 + 30), ticket_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, col.lightened(0.1))
		var flags := 0
		for p in main.points:
			if int(p["owner"]) == team:
				flags += 1
		draw_string(font_mono, Vector2(x0 + col_w - 128, y0 + 52), "%d / 5 OBJECTIVES" % flags, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.MUTED)
		# Column headers
		var hy := y0 + 86.0
		draw_string(font_mono, Vector2(x0 + 14, hy), "OPERATOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.DIM)
		draw_string(font_mono, Vector2(x0 + col_w * 0.50, hy), "ROLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.DIM)
		draw_string(font_mono, Vector2(x0 + col_w * 0.69, hy), "K", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.DIM)
		draw_string(font_mono, Vector2(x0 + col_w * 0.77, hy), "D", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.DIM)
		draw_string(font_mono, Vector2(x0 + col_w * 0.85, hy), "CAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.DIM)
		draw_string(font_mono, Vector2(x0 + col_w * 0.925, hy), "SCORE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.DIM)
		draw_line(Vector2(x0, hy + 10), Vector2(x0 + col_w, hy + 10), UiKit.LINE_SOFT, 1.0)
		var team_rows: Array = []
		for r in rows:
			if int(r["team"]) == team:
				team_rows.append(r)
		team_rows.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
		var ry := hy + 42.0
		var max_rows := int((origin.y + panel_h - 50.0 - ry) / 38.0)
		for i in range(mini(team_rows.size(), max_rows)):
			var r: Dictionary = team_rows[i]
			var is_local: bool = bool(r.get("is_local", false))
			if is_local:
				draw_rect(Rect2(Vector2(x0, ry - 25.0), Vector2(col_w, 36.0)), Color(0.95, 0.71, 0.27, 0.12), true)
				draw_rect(Rect2(Vector2(x0, ry - 25.0), Vector2(3.0, 36.0)), UiKit.AMBER, true)
			elif i % 2 == 0:
				draw_rect(Rect2(Vector2(x0, ry - 25.0), Vector2(col_w, 36.0)), Color(1, 1, 1, 0.025), true)
			var is_bot: bool = bool(r.get("is_bot", false))
			var name_col := UiKit.TEXT if not is_bot else UiKit.MUTED
			draw_string(font_semi, Vector2(x0 + 14, ry), str(r["name"]), HORIZONTAL_ALIGNMENT_LEFT, col_w * 0.48, 21, name_col)
			if is_bot:
				draw_string(font_mono, Vector2(x0 + col_w * 0.50, ry), "BOT/%s" % str(r["class_tag"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.DIM)
			else:
				draw_string(font_mono, Vector2(x0 + col_w * 0.50, ry), str(r["class_tag"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col.lightened(0.1))
			draw_string(font_mono, Vector2(x0 + col_w * 0.69, ry), str(int(r["kills"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UiKit.TEXT)
			draw_string(font_mono, Vector2(x0 + col_w * 0.77, ry), str(int(r["deaths"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UiKit.MUTED)
			draw_string(font_mono, Vector2(x0 + col_w * 0.85, ry), str(int(r["captures"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UiKit.TEXT)
			draw_string(font_mono, Vector2(x0 + col_w * 0.925, ry), str(int(r["score"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UiKit.AMBER)
			ry += 38.0
		if team_rows.is_empty():
			draw_string(font_body, Vector2(x0 + 16, ry + 14), "No combatants on this frequency.", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiKit.DIM)
	# Footer
	draw_line(origin + Vector2(24, panel_h - 40), origin + Vector2(panel_w - 24, panel_h - 40), UiKit.LINE_SOFT, 1.0)
	draw_string(font_mono, origin + Vector2(30, panel_h - 15), "RELEASE TAB TO CLOSE  //  IRONLINE v%s" % main.GAME_VERSION, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.DIM)


func _format_time(seconds: float) -> String:
	var s := maxi(0, int(ceil(seconds)))
	return "%02d:%02d" % [s / 60, s % 60]
