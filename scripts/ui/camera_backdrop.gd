extends RefCounted

const PLAYER_COLORS := [Color(0.28, 0.88, 1.0), Color(0.96, 0.45, 0.85)]


static func draw_backdrop(ci: CanvasItem, vp: Vector2, fallback_bg: Color, scrim_alpha: float = 0.46) -> void:
	ci.draw_rect(Rect2(-Vector2(30, 30), vp + Vector2(60, 60)), fallback_bg)
	if GameState.show_camera_feed and MotionBridge.has_video_feed and MotionBridge.camera_texture != null:
		ci.draw_texture_rect(MotionBridge.camera_texture, Rect2(Vector2.ZERO, vp), false, Color(1, 1, 1, 0.88))
		ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(fallback_bg.r, fallback_bg.g, fallback_bg.b, scrim_alpha))


static func draw_player_halos(ci: CanvasItem, vp: Vector2) -> void:
	if not MotionBridge.camera_connected:
		return
	for i in range(mini(MotionBridge.players.size(), GameState.player_count)):
		var p: Dictionary = MotionBridge.players[i]
		var col: Color = PLAYER_COLORS[i % PLAYER_COLORS.size()]
		var head: Variant = p.get("head", null)
		if head is Vector2:
			var hp := Vector2(head.x * vp.x, head.y * vp.y)
			ci.draw_arc(hp, 34.0, 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.65), 3.0)
		for joint in ["left_hand", "right_hand"]:
			var pt: Variant = p.get(joint, null)
			if pt is Vector2:
				var jp := Vector2(pt.x * vp.x, pt.y * vp.y)
				ci.draw_circle(jp, 14.0, Color(col.r, col.g, col.b, 0.35))
				ci.draw_circle(jp, 7.0, col)
