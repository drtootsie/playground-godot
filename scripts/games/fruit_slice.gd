extends Control

const GameOverOverlayScript := preload("res://scripts/ui/game_over_overlay.gd")
const CountdownOverlayScript := preload("res://scripts/ui/countdown_overlay.gd")
const PauseOverlayScript := preload("res://scripts/ui/pause_overlay.gd")
const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const ROUND_TIME := 60.0
const GRAVITY := 780.0
const SLICE_MIN_SPEED := 150.0
const PLAYER_COLORS := [Color(0.28, 0.88, 1.0), Color(0.96, 0.45, 0.85)]

const FRUIT_TYPES := [
	{"name": "Watermelon", "color": Color(0.95, 0.25, 0.32), "rind": Color(0.22, 0.78, 0.38), "radius": 42.0, "points": 10},
	{"name": "Orange", "color": Color(1.0, 0.58, 0.14), "rind": Color(1.0, 0.78, 0.30), "radius": 36.0, "points": 10},
	{"name": "Kiwi", "color": Color(0.48, 0.86, 0.24), "rind": Color(0.55, 0.38, 0.22), "radius": 32.0, "points": 15},
	{"name": "Berry", "color": Color(0.62, 0.34, 0.96), "rind": Color(0.80, 0.62, 1.0), "radius": 30.0, "points": 15},
	{"name": "Golden Pineapple", "color": Color(1.0, 0.86, 0.18), "rind": Color(0.25, 0.82, 0.42), "radius": 40.0, "points": 30},
]

var _score: int = 0
var _best_combo: int = 0
var _combo: int = 0
var _combo_timer: float = 0.0
var _time_left: float = ROUND_TIME
var _spawn_timer: float = 0.6
var _shake: float = 0.0
var _frenzy_timer: float = 0.0
var _game_over: bool = false
var _paused: bool = false

var _fruits: Array[Dictionary] = []
var _halves: Array[Dictionary] = []
var _splats: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _trails: Dictionary = {}

var _score_label: Label
var _timer_label: Label
var _combo_label: Label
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

	_combo_label = Label.new()
	_combo_label.custom_minimum_size = Vector2(180, 0)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combo_label.add_theme_font_size_override("font_size", 24)
	_combo_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	top.add_child(_combo_label)

	_timer_label = Label.new()
	_timer_label.custom_minimum_size = Vector2(140, 0)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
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


func _reset_game() -> void:
	_score = 0
	_best_combo = 0
	_combo = 0
	_combo_timer = 0.0
	_time_left = ROUND_TIME
	_spawn_timer = 0.5
	_shake = 0.0
	_frenzy_timer = 0.0
	_game_over = false
	_paused = false
	_fruits.clear()
	_halves.clear()
	_splats.clear()
	_particles.clear()
	_popups.clear()
	_trails.clear()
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
	_shake = maxf(0.0, _shake - delta * 28.0)
	_frenzy_timer = maxf(0.0, _frenzy_timer - delta)

	if _combo > 0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			_combo = 0

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_wave(vp)
		_spawn_timer = randf_range(0.35, 0.60) if _frenzy_timer > 0.0 else randf_range(0.85, 1.45)

	for i in range(_splats.size() - 1, -1, -1):
		_splats[i]["life"] -= delta
		if _splats[i]["life"] <= 0.0:
			_splats.remove_at(i)

	_update_trails(vp)
	_update_fruits(delta, vp)
	_update_halves(delta, vp)
	_update_particles(delta)
	_update_popups(delta)
	_update_hud()

	if _time_left <= 0.0:
		_finish_game()

	queue_redraw()


func _spawn_wave(vp: Vector2) -> void:
	var count := randi_range(2, 4)
	for i in range(count):
		var is_bomb := randf() < 0.16
		var x := randf_range(vp.x * 0.16, vp.x * 0.84)
		var target_x := randf_range(vp.x * 0.25, vp.x * 0.75)
		var vy := -randf_range(vp.y * 0.96, vp.y * 1.18)
		var vx := (target_x - x) * 0.65
		if is_bomb:
			_fruits.append({
				"bomb": true,
				"pos": Vector2(x, vp.y + 45.0),
				"vel": Vector2(vx, vy),
				"radius": 34.0,
				"rot": 0.0,
				"rot_vel": randf_range(-4.0, 4.0),
			})
		else:
			var ftype: Dictionary = FRUIT_TYPES[randi() % FRUIT_TYPES.size()]
			_fruits.append({
				"bomb": false,
				"pos": Vector2(x, vp.y + 45.0),
				"vel": Vector2(vx, vy),
				"radius": ftype["radius"],
				"color": ftype["color"],
				"rind": ftype["rind"],
				"points": ftype["points"],
				"rot": randf_range(0.0, TAU),
				"rot_vel": randf_range(-3.5, 3.5),
			})


func _update_trails(vp: Vector2) -> void:
	var hands := MotionBridge.get_hand_pointers(vp, 0.025)
	var seen_keys := {}
	for h in hands:
		var key := "%d_%s" % [h["player_id"], h["joint"]]
		seen_keys[key] = true
		var trail: Array = _trails.get(key, [])
		var pos: Vector2 = h["pos"]
		var prev_pos: Vector2 = trail[-1] if not trail.is_empty() else pos
		trail.append(pos)
		if trail.size() > 10:
			trail.pop_front()
		_trails[key] = trail

		var vel: Vector2 = h["vel"]
		var seg_speed := prev_pos.distance_to(pos) * 60.0
		if maxf(vel.length(), seg_speed) >= SLICE_MIN_SPEED:
			_check_slice_segment(prev_pos, pos)

	for k in _trails.keys():
		if not seen_keys.has(k):
			_trails.erase(k)


func _check_slice_segment(a: Vector2, b: Vector2) -> void:
	for i in range(_fruits.size() - 1, -1, -1):
		var f: Dictionary = _fruits[i]
		var closest := Geometry2D.get_closest_point_to_segment(f["pos"], a, b)
		if closest.distance_to(f["pos"]) <= float(f["radius"]) + 16.0:
			_fruits.remove_at(i)
			if f["bomb"]:
				_on_bomb_hit(f["pos"])
			else:
				_on_fruit_sliced(f, (b - a).normalized())


func _on_fruit_sliced(f: Dictionary, dir: Vector2) -> void:
	_combo += 1
	_combo_timer = 0.85
	_best_combo = maxi(_best_combo, _combo)
	var bonus := 5 * maxi(0, _combo - 1)
	var mult := 2 if _frenzy_timer > 0.0 else 1
	var gained := (int(f["points"]) + bonus) * mult
	_score += gained

	if _combo >= 5 and _frenzy_timer <= 0.0:
		_frenzy_timer = 6.0
		AudioManager.play_sfx("fanfare", 1.2)
		_popups.append({"pos": Vector2(get_viewport_rect().size.x * 0.5, 160.0), "text": "FRENZY 2x!", "color": Color(1.0, 0.45, 0.95), "life": 1.4})

	_splats.append({"pos": f["pos"], "color": f["color"], "r": float(f["radius"]) * 1.15, "life": 3.5, "max_life": 3.5})

	AudioManager.play_sfx("slice", randf_range(0.92, 1.12))
	if _combo >= 2:
		AudioManager.play_combo(_combo)

	var perp := Vector2(-dir.y, dir.x)
	if perp.length() < 0.1:
		perp = Vector2.RIGHT
	for side in [-1.0, 1.0]:
		_halves.append({
			"pos": f["pos"],
			"vel": f["vel"] + perp * (side * 150.0) + Vector2(0, -60.0),
			"radius": f["radius"],
			"color": f["color"],
			"rind": f["rind"],
			"rot": f["rot"],
			"rot_vel": side * 5.0,
			"side": side,
		})

	for _p in range(14):
		var ang := randf_range(0.0, TAU)
		var spd := randf_range(90.0, 320.0)
		_particles.append({
			"pos": f["pos"],
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"color": f["color"],
			"r": randf_range(4.0, 9.0),
			"life": 0.55,
			"max_life": 0.55,
		})

	var label := "+%d" % gained if _combo < 2 else "+%d (%dx!)" % [gained, _combo]
	_popups.append({"pos": f["pos"], "text": label, "color": Color(1.0, 0.94, 0.45), "life": 0.85})


func _on_bomb_hit(pos: Vector2) -> void:
	_score = maxi(0, _score - 15)
	_combo = 0
	_shake = 16.0
	AudioManager.play_sfx("bomb")
	for _p in range(18):
		var ang := randf_range(0.0, TAU)
		var spd := randf_range(120.0, 420.0)
		_particles.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"color": Color(1.0, 0.35, 0.15),
			"r": randf_range(5.0, 12.0),
			"life": 0.65,
			"max_life": 0.65,
		})
	_popups.append({"pos": pos, "text": "-15 BOOM!", "color": Color(1.0, 0.25, 0.25), "life": 1.0})


func _update_fruits(delta: float, vp: Vector2) -> void:
	for i in range(_fruits.size() - 1, -1, -1):
		var f: Dictionary = _fruits[i]
		f["vel"].y += GRAVITY * delta
		f["pos"] += f["vel"] * delta
		f["rot"] += f["rot_vel"] * delta
		if f["pos"].y > vp.y + 110.0 and f["vel"].y > 0.0:
			_fruits.remove_at(i)


func _update_halves(delta: float, vp: Vector2) -> void:
	for i in range(_halves.size() - 1, -1, -1):
		var h: Dictionary = _halves[i]
		h["vel"].y += GRAVITY * delta
		h["pos"] += h["vel"] * delta
		h["rot"] += h["rot_vel"] * delta
		if h["pos"].y > vp.y + 120.0:
			_halves.remove_at(i)


func _update_particles(delta: float) -> void:
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		p["life"] -= delta
		if p["life"] <= 0.0:
			_particles.remove_at(i)
		else:
			p["vel"].y += 380.0 * delta
			p["pos"] += p["vel"] * delta


func _update_popups(delta: float) -> void:
	for i in range(_popups.size() - 1, -1, -1):
		var pop: Dictionary = _popups[i]
		pop["life"] -= delta
		pop["pos"].y -= 48.0 * delta
		if pop["life"] <= 0.0:
			_popups.remove_at(i)


func _update_hud() -> void:
	_score_label.text = "SCORE: %d" % _score
	_timer_label.text = "%ds" % ceili(_time_left)
	_combo_label.text = "%dx COMBO!" % _combo if _combo >= 2 else ""


func _finish_game() -> void:
	_game_over = true
	AudioManager.play_sfx("fanfare")
	var is_best := GameState.record_score("fruit_slice", _score, _best_combo)
	_overlay.show_results(
		"Fruit Slice",
		_score,
		GameState.get_high_score("fruit_slice"),
		is_best,
		"Best Combo: %dx" % _best_combo
	)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var shake_off := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
	draw_set_transform(shake_off, 0.0, Vector2.ONE)
	BackdropHelper.draw_backdrop(self, vp, Color(0.08, 0.10, 0.19), 0.46)
	if _frenzy_timer > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.95, 0.25, 0.75, 0.12))

	for sp in _splats:
		var sa := clampf(sp["life"] / sp["max_life"], 0.0, 1.0) * 0.35
		var sc: Color = sp["color"]
		draw_circle(sp["pos"], sp["r"], Color(sc.r, sc.g, sc.b, sa))

	for p in _particles:
		var a := clampf(p["life"] / p["max_life"], 0.0, 1.0)
		var c: Color = p["color"]
		draw_circle(p["pos"], p["r"] * a, Color(c.r, c.g, c.b, a))

	for h in _halves:
		var c: Color = h["color"]
		draw_circle(h["pos"], h["radius"] * 0.72, Color(c.r, c.g, c.b, 0.9))

	for f in _fruits:
		if f["bomb"]:
			draw_circle(f["pos"], f["radius"], Color(0.14, 0.14, 0.18))
			draw_arc(f["pos"], f["radius"], 0.0, TAU, 24, Color(1.0, 0.25, 0.20), 4.0)
			draw_circle(f["pos"] + Vector2(10, -f["radius"] - 6), 7.0, Color(1.0, 0.78, 0.2))
		else:
			draw_circle(f["pos"], f["radius"], f["rind"])
			draw_circle(f["pos"], f["radius"] * 0.80, f["color"])
			draw_circle(f["pos"] + Vector2(-f["radius"] * 0.28, -f["radius"] * 0.28), f["radius"] * 0.18, Color(1, 1, 1, 0.35))
			draw_circle(f["pos"] + Vector2(f["radius"] * 0.22, f["radius"] * 0.15), 3.0, Color(0.12, 0.10, 0.12, 0.7))
			draw_circle(f["pos"] + Vector2(-f["radius"] * 0.18, f["radius"] * 0.24), 3.0, Color(0.12, 0.10, 0.12, 0.7))

	for key in _trails.keys():
		var pts: Array = _trails[key]
		if pts.size() < 2:
			continue
		var pid := int(key.split("_")[0])
		var base_col: Color = PLAYER_COLORS[pid % PLAYER_COLORS.size()]
		var rainbow := (_score >= 80 or _frenzy_timer > 0.0)
		for idx in range(1, pts.size()):
			var w := lerpf(3.0, 14.0, float(idx) / float(pts.size()))
			var col := Color.from_hsv(fmod(Time.get_ticks_msec() * 0.002 + float(idx) * 0.09, 1.0), 0.9, 1.0) if rainbow else base_col
			draw_line(pts[idx - 1], pts[idx], Color(col.r, col.g, col.b, 0.85), w, true)
		draw_circle(pts[-1], 10.0, Color.WHITE)

	var font := ThemeDB.fallback_font
	for pop in _popups:
		var a := clampf(pop["life"], 0.0, 1.0)
		var c: Color = pop["color"]
		draw_string(font, pop["pos"], pop["text"], HORIZONTAL_ALIGNMENT_CENTER, -1, 26, Color(c.r, c.g, c.b, a))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
