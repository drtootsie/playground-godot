extends Control

const GameOverOverlayScript := preload("res://scripts/ui/game_over_overlay.gd")
const CountdownOverlayScript := preload("res://scripts/ui/countdown_overlay.gd")
const PauseOverlayScript := preload("res://scripts/ui/pause_overlay.gd")
const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const BALLOON_GRAVITY := 240.0
const BALLOON_COLORS := [
	Color(0.28, 0.82, 1.0),
	Color(0.74, 0.44, 1.0),
	Color(1.0, 0.82, 0.24),
	Color(1.0, 0.42, 0.68),
]
const PLAYER_COLORS := [Color(0.28, 0.88, 1.0), Color(0.96, 0.45, 0.85)]

var _bounces: int = 0
var _hearts: int = 3
var _game_over: bool = false
var _paused: bool = false
var _wind_x: float = 0.0
var _wind_timer: float = 0.0
var _balloons: Array[Dictionary] = []
var _confetti: Array[Dictionary] = []
var _popups: Array[Dictionary] = []

var _score_label: Label
var _hearts_label: Label
var _overlay: Control
var _countdown: Control
var _pause_overlay: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_hud()
	_reset_game()


func _build_hud() -> void:
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 48
	top.offset_right = -48
	top.offset_top = 24
	top.offset_bottom = 84
	add_child(top)

	var back_btn := Button.new()
	BackdropHelper.style_back_button(back_btn)
	BackdropHelper.attach_hover_click(back_btn)
	back_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("select")
		GameState.go_to_hub()
	)
	top.add_child(back_btn)

	_score_label = Label.new()
	_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.add_theme_font_size_override("font_size", 36)
	_score_label.add_theme_color_override("font_color", Color.WHITE)
	top.add_child(_score_label)

	_hearts_label = Label.new()
	_hearts_label.custom_minimum_size = Vector2(180, 0)
	_hearts_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hearts_label.add_theme_font_size_override("font_size", 30)
	_hearts_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.52))
	top.add_child(_hearts_label)

	_overlay = GameOverOverlayScript.new()
	_overlay.play_again_requested.connect(_reset_game)
	_overlay.hub_requested.connect(GameState.go_to_hub)
	add_child(_overlay)

	_countdown = CountdownOverlayScript.new()
	add_child(_countdown)

	_pause_overlay = PauseOverlayScript.new()
	_pause_overlay.resume_requested.connect(func() -> void: _paused = false)
	_pause_overlay.restart_requested.connect(_reset_game)
	_pause_overlay.hub_requested.connect(GameState.go_to_hub)
	add_child(_pause_overlay)


func _reset_game() -> void:
	_bounces = 0
	_hearts = 3
	_game_over = false
	_paused = false
	_wind_x = 0.0
	_wind_timer = 0.0
	_balloons.clear()
	_confetti.clear()
	_popups.clear()
	_overlay.visible = false
	_pause_overlay.visible = false
	var vp := get_viewport_rect().size
	_spawn_balloon(vp, 0, "normal")
	_countdown.start()
	_update_hud()


func _spawn_balloon(vp: Vector2, color_idx: int, kind: String = "normal") -> void:
	var w := maxf(vp.x, 1280.0)
	var r := 60.0 if kind == "giant" else (38.0 if kind == "gold" else 48.0)
	var col: Color = Color(1.0, 0.86, 0.22) if kind == "gold" else (Color(1.0, 0.42, 0.56) if kind == "heart" else BALLOON_COLORS[color_idx % BALLOON_COLORS.size()])
	_balloons.append({
		"kind": kind,
		"pos": Vector2(randf_range(w * 0.25, w * 0.75), 140.0),
		"vel": Vector2(randf_range(-110.0, 110.0), 40.0),
		"radius": r,
		"color": col,
		"cooldown": 0.0,
	})


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _game_over and not _countdown.active:
		_handle_back_press()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _game_over and not _countdown.active:
		_handle_back_press()


func _handle_back_press() -> void:
	if _paused:
		_pause_overlay.visible = false
		_paused = false
		GameState.go_to_hub()
	else:
		_paused = true
		_pause_overlay.open_pause()


func _process(delta: float) -> void:
	if _game_over or _paused or _countdown.active:
		queue_redraw()
		return

	if _wind_timer > 0.0:
		_wind_timer -= delta
		if _wind_timer <= 0.0:
			_wind_x = 0.0

	var vp := get_viewport_rect().size
	var colliders := MotionBridge.get_body_colliders(vp)

	for i in range(_balloons.size() - 1, -1, -1):
		var b: Dictionary = _balloons[i]
		b["cooldown"] = maxf(0.0, b["cooldown"] - delta)
		b["vel"].y = minf(b["vel"].y + BALLOON_GRAVITY * delta, 360.0)
		b["vel"].x += _wind_x * delta
		b["vel"].x *= (1.0 - 0.35 * delta)
		b["pos"] += b["vel"] * delta

		# Bounce off walls & ceiling
		if b["pos"].x < b["radius"]:
			b["pos"].x = b["radius"]
			b["vel"].x = absf(b["vel"].x) * 0.85
		elif b["pos"].x > vp.x - b["radius"]:
			b["pos"].x = vp.x - b["radius"]
			b["vel"].x = -absf(b["vel"].x) * 0.85

		if b["pos"].y < b["radius"] + 70.0:
			b["pos"].y = b["radius"] + 70.0
			b["vel"].y = absf(b["vel"].y) * 0.65

		# Check player body colliders (hands, head, feet)
		if b["cooldown"] <= 0.0:
			for c in colliders:
				var c_pos: Vector2 = c["pos"]
				var hit_dist := float(b["radius"]) + float(c["radius"])
				if c_pos.distance_to(b["pos"]) <= hit_dist:
					var push_dir: Vector2 = ((b["pos"] as Vector2) - c_pos).normalized()
					if push_dir.length() < 0.1:
						push_dir = Vector2.UP
					var extra_vel: Vector2 = c["vel"] * 0.28
					b["vel"] = Vector2(push_dir.x * 260.0 + extra_vel.x, -randf_range(380.0, 460.0))
					b["vel"].x = clampf(b["vel"].x, -420.0, 420.0)
					b["cooldown"] = 0.20
					_on_balloon_bounced(b, b["pos"], b["color"])
					break

		# Floor touch = lose a heart
		if b["pos"].y >= vp.y - b["radius"] - 12.0:
			_on_balloon_dropped(b, vp)

	for i in range(_confetti.size() - 1, -1, -1):
		var cf: Dictionary = _confetti[i]
		cf["life"] -= delta
		if cf["life"] <= 0.0:
			_confetti.remove_at(i)
		else:
			cf["vel"].y += 320.0 * delta
			cf["pos"] += cf["vel"] * delta

	for i in range(_popups.size() - 1, -1, -1):
		var pop: Dictionary = _popups[i]
		pop["life"] -= delta
		pop["pos"].y -= 44.0 * delta
		if pop["life"] <= 0.0:
			_popups.remove_at(i)

	_update_hud()
	queue_redraw()


func _on_balloon_bounced(b: Dictionary, pos: Vector2, col: Color) -> void:
	var pts := 3 if b.get("kind", "normal") == "gold" else 1
	_bounces += pts
	if b.get("kind", "normal") == "heart" and _hearts < 3:
		_hearts += 1
		_popups.append({"pos": pos - Vector2(0, 30), "text": "+1 HEART!", "color": Color(1.0, 0.45, 0.60), "life": 1.0})
	AudioManager.play_sfx("boop", clampf(0.95 + float(_bounces % 10) * 0.04, 0.9, 1.45))
	_popups.append({"pos": pos, "text": "+%d BOOP!" % pts, "color": Color.WHITE, "life": 0.65})
	for _i in range(8):
		var ang := randf_range(0.0, TAU)
		_confetti.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * randf_range(70.0, 220.0),
			"color": col,
			"r": randf_range(4.0, 7.0),
			"life": 0.45,
			"max_life": 0.45,
		})

	var vp := get_viewport_rect().size
	if _bounces >= 10 and _balloons.size() < 2:
		_spawn_balloon(vp, 1, "gold")
		_popups.append({"pos": Vector2(vp.x * 0.5, 180.0), "text": "+GOLD BALLOON (3x)!", "color": Color(1.0, 0.85, 0.25), "life": 1.2})
	elif _bounces >= 25 and _balloons.size() < 3:
		_spawn_balloon(vp, 2, "heart")
		_popups.append({"pos": Vector2(vp.x * 0.5, 180.0), "text": "+HEART BALLOON!", "color": Color(1.0, 0.45, 0.65), "life": 1.2})
	if _bounces > 0 and _bounces % 15 == 0 and _wind_timer <= 0.0:
		_wind_x = 140.0 if randf() < 0.5 else -140.0
		_wind_timer = 4.0
		_popups.append({"pos": Vector2(vp.x * 0.5, 220.0), "text": "WIND GUST!", "color": Color(0.55, 0.90, 1.0), "life": 1.1})


func _on_balloon_dropped(b: Dictionary, vp: Vector2) -> void:
	_hearts -= 1
	AudioManager.play_sfx("miss")
	b["pos"] = Vector2(randf_range(vp.x * 0.25, vp.x * 0.75), 140.0)
	b["vel"] = Vector2(randf_range(-100.0, 100.0), 30.0)
	_popups.append({"pos": Vector2(b["pos"].x, vp.y - 80.0), "text": "OUCH!", "color": Color(1.0, 0.35, 0.4), "life": 0.9})
	if _hearts <= 0:
		_finish_game()


func _update_hud() -> void:
	_score_label.text = "BOUNCES: %d" % _bounces
	var hearts_str := ""
	for i in range(3):
		hearts_str += "♥ " if i < _hearts else "♡ "
	_hearts_label.text = hearts_str.strip_edges()


func _finish_game() -> void:
	_game_over = true
	AudioManager.play_sfx("fanfare")
	var is_best := GameState.record_score("keepy_uppy", _bounces, _bounces)
	_overlay.show_results("Keepy Uppy", _bounces, GameState.get_high_score("keepy_uppy"), is_best)


func _draw() -> void:
	var vp := get_viewport_rect().size
	BackdropHelper.draw_backdrop(self, vp, Color(0.07, 0.11, 0.22), 0.46)
	# Floor danger line
	draw_rect(Rect2(Vector2(0, vp.y - 16), Vector2(vp.x, 16)), Color(0.95, 0.28, 0.38, 0.55))

	for cf in _confetti:
		var a := clampf(cf["life"] / cf["max_life"], 0.0, 1.0)
		var c: Color = cf["color"]
		draw_circle(cf["pos"], cf["r"] * a, Color(c.r, c.g, c.b, a))

	# Player body colliders (hands, head, feet)
	for col_pt in MotionBridge.get_body_colliders(vp):
		var pcol: Color = PLAYER_COLORS[int(col_pt["player_id"]) % PLAYER_COLORS.size()]
		var r: float = col_pt["radius"]
		draw_circle(col_pt["pos"], r, Color(pcol.r, pcol.g, pcol.b, 0.30))
		draw_arc(col_pt["pos"], r, 0.0, TAU, 24, pcol, 3.0)

	# Balloons
	if _wind_timer > 0.0:
		var dir_sign := 1.0 if _wind_x > 0.0 else -1.0
		for w_idx in range(5):
			var wy := 150.0 + float(w_idx) * 110.0
			var wx := fmod(Time.get_ticks_msec() * 0.35 * dir_sign + float(w_idx) * 240.0, vp.x)
			if wx < 0.0:
				wx += vp.x
			draw_line(Vector2(wx, wy), Vector2(wx + dir_sign * 75.0, wy), Color(0.55, 0.90, 1.0, 0.45), 3.0, true)

	for b in _balloons:
		var pos: Vector2 = b["pos"]
		var r: float = b["radius"]
		var c: Color = b["color"]
		draw_line(pos + Vector2(0, r + 4.0), pos + Vector2(0, r + 36.0), Color(0.85, 0.9, 1.0, 0.6), 2.5)
		draw_circle(pos + Vector2(0, r + 3.0), 5.0, c)
		draw_circle(pos, r, c)
		draw_circle(pos + Vector2(-r * 0.3, -r * 0.3), r * 0.22, Color(1, 1, 1, 0.45))

	var font := ThemeDB.fallback_font
	for pop in _popups:
		var a := clampf(pop["life"], 0.0, 1.0)
		var c: Color = pop["color"]
		draw_string(font, pop["pos"], pop["text"], HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color(c.r, c.g, c.b, a))
