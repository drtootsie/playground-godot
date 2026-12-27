extends Control

const GameOverOverlayScript := preload("res://scripts/ui/game_over_overlay.gd")
const CountdownOverlayScript := preload("res://scripts/ui/countdown_overlay.gd")
const PauseOverlayScript := preload("res://scripts/ui/pause_overlay.gd")
const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const ROUND_TIME := 60.0
const PLAYER_COLORS := [Color(0.28, 0.88, 1.0), Color(0.96, 0.45, 0.85)]

var _score: int = 0
var _streak: int = 0
var _best_streak: int = 0
var _time_left: float = ROUND_TIME
var _spawn_timer: float = 0.4
var _shake: float = 0.0
var _magnet_timer: float = 0.0
var _game_over: bool = false
var _paused: bool = false

var _bg_stars: Array[Dictionary] = []
var _items: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _popups: Array[Dictionary] = []

var _score_label: Label
var _timer_label: Label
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
	top.offset_left = 32
	top.offset_right = -32
	top.offset_top = 20
	top.offset_bottom = 84
	add_child(top)

	var back_btn := Button.new()
	back_btn.text = "← Hub"
	back_btn.custom_minimum_size = Vector2(110, 44)
	back_btn.add_theme_font_size_override("font_size", 18)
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

	_timer_label = Label.new()
	_timer_label.custom_minimum_size = Vector2(140, 0)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	top.add_child(_timer_label)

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

	for _i in range(45):
		_bg_stars.append({"x": randf(), "y": randf(), "r": randf_range(1.5, 3.5), "spd": randf_range(0.02, 0.07)})


func _reset_game() -> void:
	_score = 0
	_streak = 0
	_best_streak = 0
	_time_left = ROUND_TIME
	_spawn_timer = 0.35
	_shake = 0.0
	_magnet_timer = 0.0
	_game_over = false
	_paused = false
	_items.clear()
	_particles.clear()
	_popups.clear()
	_overlay.visible = false
	_pause_overlay.visible = false
	_countdown.start()
	_update_hud()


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

	var vp := get_viewport_rect().size
	_time_left = maxf(0.0, _time_left - delta)
	_shake = maxf(0.0, _shake - delta * 25.0)
	_magnet_timer = maxf(0.0, _magnet_timer - delta)
	for bs in _bg_stars:
		bs["y"] = fmod(float(bs["y"]) + float(bs["spd"]) * delta, 1.0)

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_item(vp)
		_spawn_timer = randf_range(0.32, 0.58)

	var colliders := MotionBridge.get_body_colliders(vp)
	for i in range(_items.size() - 1, -1, -1):
		var it: Dictionary = _items[i]
		it["pos"].y += it["speed"] * delta
		it["pos"].x += sin(it["pos"].y * 0.015 + it["phase"]) * it["sway"] * delta
		it["rot"] += it["rot_vel"] * delta

		if _magnet_timer > 0.0 and it["kind"] != "meteor" and not colliders.is_empty():
			var target_pos: Vector2 = colliders[0]["pos"]
			it["pos"] = (it["pos"] as Vector2).move_toward(target_pos, 320.0 * delta)

		var hit := false
		for c in colliders:
			if (c["pos"] as Vector2).distance_to(it["pos"]) <= float(it["radius"]) + float(c["radius"]):
				hit = true
				break

		if hit:
			_items.remove_at(i)
			_on_item_hit(it)
		elif it["pos"].y > vp.y + 60.0:
			_items.remove_at(i)

	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		p["life"] -= delta
		if p["life"] <= 0.0:
			_particles.remove_at(i)
		else:
			p["pos"] += p["vel"] * delta

	for i in range(_popups.size() - 1, -1, -1):
		var pop: Dictionary = _popups[i]
		pop["life"] -= delta
		pop["pos"].y -= 42.0 * delta
		if pop["life"] <= 0.0:
			_popups.remove_at(i)

	_update_hud()
	if _time_left <= 0.0:
		_finish_game()
	queue_redraw()


func _spawn_item(vp: Vector2) -> void:
	var roll := randf()
	var kind := "star"
	if roll < 0.20:
		kind = "meteor"
	elif roll > 0.92:
		kind = "magnet"
	elif roll > 0.82:
		kind = "comet"

	_items.append({
		"kind": kind,
		"pos": Vector2(randf_range(vp.x * 0.08, vp.x * 0.92), -40.0),
		"speed": randf_range(210.0, 360.0),
		"sway": randf_range(20.0, 75.0),
		"phase": randf_range(0.0, TAU),
		"radius": 32.0 if kind == "meteor" else 30.0,
		"rot": 0.0,
		"rot_vel": randf_range(-3.0, 3.0),
	})


func _on_item_hit(it: Dictionary) -> void:
	if it["kind"] == "meteor":
		_score = maxi(0, _score - 15)
		_streak = 0
		_shake = 14.0
		AudioManager.play_sfx("bomb")
		_popups.append({"pos": it["pos"], "text": "-15 METEOR!", "color": Color(1.0, 0.3, 0.3), "life": 0.9})
	else:
		_streak += 1
		_best_streak = maxi(_best_streak, _streak)
		if it["kind"] == "magnet":
			_magnet_timer = 6.0
			AudioManager.play_sfx("fanfare", 1.15)
			_popups.append({"pos": it["pos"], "text": "STAR MAGNET!", "color": Color(0.95, 0.45, 1.0), "life": 1.1})
			return
		var pts := 30 if it["kind"] == "comet" else 10
		_score += pts
		AudioManager.play_combo(mini(_streak, 10))
		var col := Color(0.45, 0.95, 1.0) if it["kind"] == "comet" else Color(1.0, 0.86, 0.22)
		_popups.append({"pos": it["pos"], "text": "+%d" % pts, "color": col, "life": 0.75})
		for _i in range(10):
			var ang := randf_range(0.0, TAU)
			_particles.append({
				"pos": it["pos"],
				"vel": Vector2(cos(ang), sin(ang)) * randf_range(80.0, 240.0),
				"color": col,
				"r": randf_range(4.0, 7.0),
				"life": 0.45,
				"max_life": 0.45,
			})


func _update_hud() -> void:
	_score_label.text = "SCORE: %d  •  STREAK: %d" % [_score, _streak]
	_timer_label.text = "%ds" % ceili(_time_left)


func _finish_game() -> void:
	_game_over = true
	AudioManager.play_sfx("fanfare")
	var is_best := GameState.record_score("star_catcher", _score, _best_streak)
	_overlay.show_results(
		"Star Catcher",
		_score,
		GameState.get_high_score("star_catcher"),
		is_best,
		"Best Streak: %d" % _best_streak
	)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var shake_off := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
	draw_set_transform(shake_off, 0.0, Vector2.ONE)
	BackdropHelper.draw_backdrop(self, vp, Color(0.05, 0.06, 0.15), 0.46)
	for bs in _bg_stars:
		draw_circle(Vector2(bs["x"] * vp.x, bs["y"] * vp.y), bs["r"], Color(1, 1, 1, 0.35))

	for p in _particles:
		var a := clampf(p["life"] / p["max_life"], 0.0, 1.0)
		var c: Color = p["color"]
		draw_circle(p["pos"], p["r"] * a, Color(c.r, c.g, c.b, a))

	for col_pt in MotionBridge.get_body_colliders(vp):
		var pcol: Color = PLAYER_COLORS[int(col_pt["player_id"]) % PLAYER_COLORS.size()]
		var r: float = col_pt["radius"]
		draw_circle(col_pt["pos"], r, Color(pcol.r, pcol.g, pcol.b, 0.30))
		draw_arc(col_pt["pos"], r, 0.0, TAU, 24, pcol, 3.0)

	for it in _items:
		if it["kind"] == "meteor":
			draw_circle(it["pos"], it["radius"], Color(0.88, 0.22, 0.25))
			draw_arc(it["pos"], it["radius"], 0.0, TAU, 16, Color(1.0, 0.55, 0.25), 3.0)
		elif it["kind"] == "magnet":
			draw_circle(it["pos"], it["radius"], Color(0.85, 0.28, 0.95))
			draw_arc(it["pos"], it["radius"] + 5.0, 0.0, TAU, 18, Color.WHITE, 3.0)
		else:
			var col := Color(0.42, 0.94, 1.0) if it["kind"] == "comet" else Color(1.0, 0.85, 0.22)
			_draw_star(it["pos"], it["radius"], it["radius"] * 0.45, it["rot"], col)

	var font := ThemeDB.fallback_font
	for pop in _popups:
		var a := clampf(pop["life"], 0.0, 1.0)
		var c: Color = pop["color"]
		draw_string(font, pop["pos"], pop["text"], HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color(c.r, c.g, c.b, a))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_star(center: Vector2, outer_r: float, inner_r: float, rot: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var angle := rot - PI / 2.0 + float(i) * PI / 5.0
		var rad := outer_r if i % 2 == 0 else inner_r
		pts.append(center + Vector2(cos(angle), sin(angle)) * rad)
	draw_colored_polygon(pts, col)
