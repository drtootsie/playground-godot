extends RefCounted


static func draw_backdrop(ci: CanvasItem, vp: Vector2, fallback_bg: Color, scrim_alpha: float = 0.46) -> void:
	ci.draw_rect(Rect2(-Vector2(30, 30), vp + Vector2(60, 60)), fallback_bg)
	if GameState.show_camera_feed and MotionBridge.has_video_feed and MotionBridge.camera_texture != null:
		var tint := Color(1, 1, 1, 0.88)
		if GameState.camera_filter == "neon":
			tint = Color(0.75, 1.15, 1.30, 0.90)
		elif GameState.camera_filter == "comic":
			tint = Color(1.18, 1.05, 0.88, 0.92)
		ci.draw_texture_rect(MotionBridge.camera_texture, Rect2(Vector2.ZERO, vp), false, tint)
		ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(fallback_bg.r, fallback_bg.g, fallback_bg.b, scrim_alpha))


static func draw_player_halos(ci: CanvasItem, vp: Vector2) -> void:
	if not MotionBridge.camera_connected:
		return
	for i in range(mini(MotionBridge.players.size(), GameState.player_count)):
		var p: Dictionary = MotionBridge.players[i]
		var col: Color = GameState.get_player_color(i)
		var head_v: Variant = p.get("head", null)
		var lh_v: Variant = p.get("left_hand", null)
		var rh_v: Variant = p.get("right_hand", null)
		var lf_v: Variant = p.get("left_foot", null)
		var rf_v: Variant = p.get("right_foot", null)

		var head := Vector2(head_v.x * vp.x, head_v.y * vp.y) if head_v is Vector2 else Vector2.ZERO
		var has_head := head_v is Vector2

		if GameState.show_skeleton and has_head:
			var torso := head + Vector2(0, vp.y * 0.14)
			var line_col := Color(col.r, col.g, col.b, 0.45)
			ci.draw_line(head, torso, line_col, 4.0, true)
			if lh_v is Vector2:
				ci.draw_line(torso, Vector2(lh_v.x * vp.x, lh_v.y * vp.y), line_col, 4.0, true)
			if rh_v is Vector2:
				ci.draw_line(torso, Vector2(rh_v.x * vp.x, rh_v.y * vp.y), line_col, 4.0, true)
			if lf_v is Vector2:
				ci.draw_line(torso, Vector2(lf_v.x * vp.x, lf_v.y * vp.y), line_col, 4.0, true)
			if rf_v is Vector2:
				ci.draw_line(torso, Vector2(rf_v.x * vp.x, rf_v.y * vp.y), line_col, 4.0, true)

		if has_head:
			ci.draw_arc(head, 34.0, 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.70), 3.0)
			_draw_hat(ci, head, GameState.get_player_hat(i), col)

		for joint_v in [lh_v, rh_v]:
			if joint_v is Vector2:
				var jp := Vector2(joint_v.x * vp.x, joint_v.y * vp.y)
				ci.draw_circle(jp, 14.0, Color(col.r, col.g, col.b, 0.35))
				ci.draw_circle(jp, 7.0, col)

	if MotionBridge.needs_step_back():
		var banner := Rect2(Vector2(vp.x * 0.5 - 230, vp.y - 68), Vector2(460, 42))
		ci.draw_rect(banner, Color(0.95, 0.45, 0.12, 0.90))
		ci.draw_string(ThemeDB.fallback_font, Vector2(vp.x * 0.5 - 205, vp.y - 40), "STEP BACK SO WE CAN SEE YOUR FEET!", HORIZONTAL_ALIGNMENT_CENTER, 410, 18, Color.WHITE)


static func _draw_hat(ci: CanvasItem, head: Vector2, hat: String, col: Color) -> void:
	match hat:
		"crown":
			var pts := PackedVector2Array([
				head + Vector2(-24, -26),
				head + Vector2(-28, -50),
				head + Vector2(-10, -36),
				head + Vector2(0, -56),
				head + Vector2(10, -36),
				head + Vector2(28, -50),
				head + Vector2(24, -26),
			])
			ci.draw_colored_polygon(pts, Color(1.0, 0.84, 0.18))
		"pup_ears":
			ci.draw_colored_polygon(PackedVector2Array([
				head + Vector2(-26, -18),
				head + Vector2(-42, -48),
				head + Vector2(-10, -30),
			]), col)
			ci.draw_colored_polygon(PackedVector2Array([
				head + Vector2(26, -18),
				head + Vector2(42, -48),
				head + Vector2(10, -30),
			]), col)
		"ninja":
			ci.draw_rect(Rect2(head + Vector2(-30, -18), Vector2(60, 11)), Color(0.95, 0.22, 0.28))
			ci.draw_line(head + Vector2(30, -14), head + Vector2(48, -24), Color(0.95, 0.22, 0.28), 5.0)
			ci.draw_line(head + Vector2(30, -10), head + Vector2(46, -4), Color(0.95, 0.22, 0.28), 5.0)
		"helmet":
			ci.draw_arc(head, 44.0, 0.0, TAU, 28, Color(0.75, 0.94, 1.0, 0.85), 4.0)
			ci.draw_circle(head + Vector2(-18, -22), 7.0, Color(1, 1, 1, 0.45))
