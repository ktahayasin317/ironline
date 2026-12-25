class_name TacticalMap
extends Control
## Live, clickable tactical map. Used as the HUD minimap, the M-key overlay and
## the deployment map; all three read the same simulation state.

signal spawn_selected(spawn_id: String)

var main = null
var interactive := false
var mini := false
var selected_spawn := "base"
var hover_spawn := ""
var _map_texture: Texture2D
var _map_rect := Rect2()


func _ready() -> void:
	_map_texture = load("res://assets/ui/tactical_map.png")
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func set_interactive(value: bool) -> void:
	interactive = value
	mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE


func set_selected_spawn(id: String) -> void:
	selected_spawn = id
	queue_redraw()


func _rect_for_draw() -> Rect2:
	var side := minf(size.x, size.y)
	return Rect2(Vector2((size.x - side) * 0.5, (size.y - side) * 0.5), Vector2(side, side))


func _world_to_map(p: Vector3, rect: Rect2) -> Vector2:
	var u := (p.x + 160.0) / 320.0
	var v := (p.z + 160.0) / 320.0
	return rect.position + Vector2(u, v) * rect.size


func _spawn_candidates() -> Array:
	var arr: Array = []
	if main == null or main.world == null:
		return arr
	var team: int = int(main.selected_team if main.local_player == null else main.local_player.team)
	if main.app_state == 2 and main.local_player != null and is_instance_valid(main.local_player) and main.local_player.alive:
		team = main.local_player.team
	var base_arr: Array = main.world.spawn_points.get(team, [])
	if not base_arr.is_empty():
		arr.append({"id": "base", "label": "FOB %s" % GameData.TEAM_NAMES[team], "sub": "MAIN SPAWN", "pos": base_arr[2], "kind": "base", "enabled": true})
	for p in main.points:
		if int(p["owner"]) == team:
			arr.append({"id": "point_%d" % int(p["index"]), "label": "%s // %s" % [p["letter"], p["name"]], "sub": "CAPTURED OBJECTIVE", "pos": p["world_pos"], "kind": "point", "enabled": true})
	for rid in main.rallies.keys():
		var r: Dictionary = main.rallies[rid]
		if int(r["team"]) == team and main.match_elapsed < float(r["expires"]):
			arr.append({"id": rid, "label": "RALLY // %s" % str(r["owner_name"]), "sub": "FORWARD BEACON", "pos": r["pos"], "kind": "rally", "enabled": true})
	return arr


func _spawn_at_position(pos: Vector2) -> String:
	var rect := _rect_for_draw()
	var best := ""
	var best_d := 999.0
	var threshold := 30.0 if not mini else 19.0
	for c in _spawn_candidates():
		var mp := _world_to_map(c["pos"], rect)
		var d := mp.distance_to(pos)
		if c["kind"] == "base":
			d = minf(d, mp.distance_to(pos + Vector2(0, 0)))
		if d < best_d and d <= threshold:
			best_d = d
			best = c["id"]
	return best


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseMotion:
		var h := _spawn_at_position(event.position)
		if h != hover_spawn:
			hover_spawn = h
			queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var chosen := _spawn_at_position(event.position)
		if chosen != "":
			selected_spawn = chosen
			spawn_selected.emit(chosen)
			if main != null:
				main.play_ui_sfx("click")
			accept_event()


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if main == null or main.world == null or not is_instance_valid(main.world):
		return
	var rect := _rect_for_draw()
	_map_rect = rect
	var sc := rect.size.x / 720.0
	var font_bold := UiKit.font("bold")
	var font_semi := UiKit.font("semi")
	var font_mono := UiKit.font("mono")
	# Backplate
	draw_rect(rect.grow(3.0), Color(0.02, 0.045, 0.06, 0.96), true)
	draw_rect(rect.grow(3.0), Color(0.32, 0.48, 0.52, 0.55), false, maxf(1.0, 2.0 * sc))
	if _map_texture != null:
		draw_texture_rect(_map_texture, rect, false, Color(0.9, 0.97, 0.94, 0.95))
	# Soft green-blue wash to tie the raster into the UI palette.
	draw_rect(rect, Color(0.025, 0.075, 0.09, 0.18), true)
	# Map grid and coordinates
	var grid_cols := 8
	for i in range(grid_cols + 1):
		var gx := rect.position.x + rect.size.x * float(i) / float(grid_cols)
		var gy := rect.position.y + rect.size.y * float(i) / float(grid_cols)
		draw_line(Vector2(gx, rect.position.y), Vector2(gx, rect.end.y), Color(0.48, 0.76, 0.74, 0.12), 1.0)
		draw_line(Vector2(rect.position.x, gy), Vector2(rect.end.x, gy), Color(0.48, 0.76, 0.74, 0.12), 1.0)
	for i in range(grid_cols):
		var gx := rect.position.x + rect.size.x * (float(i) + 0.5) / float(grid_cols)
		draw_string(font_mono, Vector2(gx - 4.0 * sc, rect.position.y + 16.0 * sc), char(65 + i), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(12.0 * sc)), Color(0.72, 0.85, 0.82, 0.48))
		var gy := rect.position.y + rect.size.y * (float(i) + 0.5) / float(grid_cols)
		draw_string(font_mono, Vector2(rect.position.x + 6.0 * sc, gy + 4.0 * sc), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(12.0 * sc)), Color(0.72, 0.85, 0.82, 0.48))

	# Base markers (both sides are shown for orientation)
	for team in [0, 1]:
		var barr: Array = main.world.spawn_points.get(team, [])
		if barr.is_empty():
			continue
		var bp := _world_to_map(barr[2], rect)
		var col: Color = GameData.TEAM_COLORS[team]
		var bs := 11.0 * sc if not mini else 6.5
		draw_arc(bp, bs * 1.9, 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.55), maxf(1.0, 1.5 * sc), true)
		draw_polyline(PackedVector2Array([bp + Vector2(0, -bs), bp + Vector2(bs, 0), bp + Vector2(0, bs), bp + Vector2(-bs, 0), bp + Vector2(0, -bs)]), col, maxf(1.5, 2.0 * sc), true)
		draw_circle(bp, bs * 0.38, col)
		if not mini:
			draw_string(font_semi, bp + Vector2(-48.0 * sc, bs * 2.5), "FOB %s" % GameData.TEAM_NAMES[team], HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, int(14.0 * sc)), col.lightened(0.1))

	var team: int = int(main.selected_team)
	if main.local_player != null and is_instance_valid(main.local_player):
		team = main.local_player.team

	# Rally beacons
	for rid in main.rallies.keys():
		var r: Dictionary = main.rallies[rid]
		var rcol: Color = GameData.TEAM_COLORS[int(r["team"])]
		var rp := _world_to_map(r["pos"], rect)
		var rs := 8.0 * sc if not mini else 4.8
		var pts := PackedVector2Array([rp + Vector2(0, -rs), rp + Vector2(rs, rs * 0.85), rp + Vector2(-rs, rs * 0.85)])
		draw_colored_polygon(pts, Color(rcol.r, rcol.g, rcol.b, 0.9))
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(0.95, 0.98, 0.96, 0.8), maxf(1.0, sc), true)

	# Objectives
	for p in main.points:
		var idx: int = int(p["index"])
		var wp := _world_to_map(p["world_pos"], rect)
		var owner: int = int(p["owner"])
		var cap_team: int = int(p["capturing_team"])
		var col: Color = GameData.control_color(owner)
		if owner < 0:
			col = Color("#b9c3c1")
		var sz := (20.0 * sc if not mini else 9.0)
		var contested: bool = bool(p["contested"])
		var show_col := col
		if contested:
			show_col = Color("#ffd36a")
		elif cap_team >= 0 and owner != cap_team:
			show_col = GameData.TEAM_COLORS[cap_team]
		var dpts := PackedVector2Array([wp + Vector2(0, -sz), wp + Vector2(sz, 0), wp + Vector2(0, sz), wp + Vector2(-sz, 0)])
		draw_colored_polygon(dpts, Color(0.025, 0.065, 0.08, 0.92))
		draw_polyline(PackedVector2Array([dpts[0], dpts[1], dpts[2], dpts[3], dpts[0]]), show_col, maxf(1.6, 2.2 * sc), true)
		# Capture progress arc
		var progress: float = float(p["progress"])
		if progress > 0.005:
			draw_arc(wp, sz * 1.65, -PI * 0.5, -PI * 0.5 + TAU * progress, 36, show_col, maxf(2.0, 3.0 * sc), true)
		var letter: String = p["letter"]
		var fs := maxi(10, int(17.0 * sc)) if not mini else 11
		var tw := font_bold.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font_bold, wp + Vector2(-tw * 0.5, fs * 0.35), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, show_col.lightened(0.35))
		if not mini:
			var label := "%s // %s" % [p["letter"], p["name"]]
			draw_string(font_semi, wp + Vector2(-sz * 2.0, sz * 2.7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, int(14.5 * sc)), show_col.lightened(0.2))
			if contested:
				draw_string(font_mono, wp + Vector2(-sz * 1.2, -sz * 1.8), "CONTESTED", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(9, int(11.5 * sc)), Color("#ffd36a"))

	# Vehicles (friendly only on minimap; both on large map for orientation)
	for v in main.vehicles.values():
		if v == null or not is_instance_valid(v) or not v.alive:
			continue
		if mini and v.team != team:
			continue
		var vp := _world_to_map(v.global_position, rect)
		var fx := Vector2(-sin(v.rotation.y), -cos(v.rotation.y))
		var rx := Vector2(cos(v.rotation.y), -sin(v.rotation.y))
		var vcol: Color = GameData.TEAM_COLORS[v.team].darkened(0.1)
		var hl := 10.0 * sc if not mini else 5.2
		var hw := 5.2 * sc if not mini else 2.8
		var poly := PackedVector2Array([vp + fx * hl + rx * hw, vp + fx * hl - rx * hw, vp - fx * hl - rx * hw, vp - fx * hl + rx * hw])
		draw_colored_polygon(poly, vcol)
		if v.driver_peer == 0 and not mini:
			draw_arc(vp, hl * 1.7, 0.0, TAU, 20, Color(vcol.r, vcol.g, vcol.b, 0.45), 1.5, true)

	# Combatants
	if main.world != null:
		for a in main.actors.values():
			if a == null or not is_instance_valid(a) or not a.alive:
				continue
			if not mini and a.team != team:
				# On the large map only muzzle flashes reveal enemies.
				if Time.get_ticks_msec() * 0.001 - a.last_attack_time > 2.0:
					continue
			elif mini and a.team != team:
				continue
			_draw_unit(a.global_position, a.look_yaw if not a.is_crouch else a.look_yaw, a.team, a == main.local_player, rect, sc, font_semi, a.display_name if not mini else "")
		for b in main.bots:
			if b == null or not is_instance_valid(b) or not b.alive:
				continue
			var spotted := Time.get_ticks_msec() * 0.001 - float(b.get("last_attack_time")) < 1.8
			if b.team != team and not (spotted or not mini and false):
				continue
			if mini and b.team != team:
				continue
			_draw_unit(b.global_position, b.aim_yaw, b.team, false, rect, sc, font_semi, "")

	# Deploy selection markers
	if interactive:
		for c in _spawn_candidates():
			var cp := _world_to_map(c["pos"], rect)
			var is_sel: bool = c["id"] == selected_spawn
			var is_hov: bool = c["id"] == hover_spawn
			if is_sel or is_hov:
				var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.005)
				var cc := UiKit.AMBER if is_sel else UiKit.TEAL
				var rr := 25.0 * sc + (4.0 * sc * pulse if is_sel else 0.0)
				for k in range(4):
					var a0 := k * PI * 0.5 + PI * 0.25
					draw_arc(cp, rr, a0 - 0.35, a0 + 0.35, 8, cc, maxf(2.2, 3.0 * sc), true)
				if is_sel:
					draw_string(font_mono, cp + Vector2(-50.0 * sc, -rr - 8.0 * sc), "DEPLOY HERE", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, int(12.0 * sc)), cc)

	# North arrow and scale bar
	var north_pos := rect.position + Vector2(rect.size.x - 34.0 * sc, 28.0 * sc)
	draw_colored_polygon(PackedVector2Array([north_pos + Vector2(0, -18.0 * sc), north_pos + Vector2(9.0 * sc, 10.0 * sc), north_pos + Vector2(0, 4.0 * sc), north_pos + Vector2(-9.0 * sc, 10.0 * sc)]), Color(0.9, 0.95, 0.93, 0.88))
	draw_string(font_bold, north_pos + Vector2(-5.0 * sc, 27.0 * sc), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, int(14.0 * sc)), Color(0.9, 0.95, 0.93, 0.88))
	if not mini:
		var s0 := rect.position + Vector2(18.0 * sc, rect.size.y - 22.0 * sc)
		draw_line(s0, s0 + Vector2(72.0 * sc, 0), Color(0.9, 0.95, 0.93, 0.8), maxf(2.0, 2.5 * sc))
		for k in range(3):
			draw_line(s0 + Vector2(k * 36.0 * sc, 0), s0 + Vector2(k * 36.0 * sc, -6.0 * sc), Color(0.9, 0.95, 0.93, 0.8), maxf(1.5, 2.0 * sc))
		draw_string(font_mono, s0 + Vector2(84.0 * sc, 5.0 * sc), "64 m", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, int(12.0 * sc)), Color(0.9, 0.95, 0.93, 0.8))
	# Subtle sweep line for a live-terminal feel on the large map.
	if not mini:
		var sweep_y := rect.position.y + fmod(Time.get_ticks_msec() * 0.045, rect.size.y)
		draw_line(Vector2(rect.position.x, sweep_y), Vector2(rect.end.x, sweep_y), Color(0.4, 0.95, 0.86, 0.12), 1.5)


func _draw_unit(world_pos: Vector3, yaw: float, team: int, is_local: bool, rect: Rect2, sc: float, font: Font, label: String) -> void:
	var mp := _world_to_map(world_pos, rect)
	var col: Color = GameData.TEAM_COLORS[team]
	if team != int(main.selected_team) and main.local_player != null and team != main.local_player.team:
		col = UiKit.DANGER
	var dir := Vector2(-sin(yaw), -cos(yaw))
	var perp := Vector2(-dir.y, dir.x)
	if is_local and not mini:
		var tip := mp + dir * 12.0 * sc
		var pts := PackedVector2Array([tip, mp - dir * 5.0 * sc + perp * 7.0 * sc, mp - dir * 2.0 * sc, mp - dir * 5.0 * sc - perp * 7.0 * sc])
		draw_colored_polygon(pts, Color("#fff4d6"))
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color("#1b2c33"), maxf(1.0, 1.5 * sc), true)
		var ring_r := 18.0 * sc
		draw_arc(mp, ring_r, 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.45), maxf(1.0, 1.5 * sc), true)
	elif is_local and mini:
		var tip := mp + dir * 9.0
		var pts := PackedVector2Array([tip, mp - dir * 5.0 + perp * 5.0, mp - dir * 2.0, mp - dir * 5.0 - perp * 5.0])
		draw_colored_polygon(pts, Color("#fff4d6"))
	else:
		var r := 5.5 * sc if not mini else 3.4
		draw_circle(mp, r + 1.6 * sc, Color(0.025, 0.055, 0.065, 0.9))
		draw_circle(mp, r, col.lightened(0.08))
		if not mini and label != "":
			var fs := maxi(9, int(11.0 * sc))
			draw_string(font, mp + Vector2(8.0 * sc, -8.0 * sc), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col.r, col.g, col.b, 0.8))
