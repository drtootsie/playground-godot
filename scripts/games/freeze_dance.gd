extends Control

const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const GameOverOverlayScript := preload("res://scripts/ui/game_over_overlay.gd")
const CountdownOverlayScript := preload("res://scripts/ui/countdown_overlay.gd")
const PauseOverlayScript := preload("res://scripts/ui/pause_overlay.gd")
const ROUND_TIME := 60.0
const FREEZE_SPEED_THRESHOLD := 155.0
const DANCE_SPEED_THRESHOLD := 95.0

var _score: int = 0
var _statues: int = 0
var _time_left: float = ROUND_TIME
var _light: String = "green" # green, yellow, red
var _light_timer: float = 4.5
var _caught_this_red: bool = false
var _shake: float = 0.0
var _game_over: bool = false
var _paused: bool = false
var _dance_acc: float = 0.0

var _particles: Array[Dictionary] = []
var _popups: Array[Dictionary] = []

var _score_label: Label
var _timer_label: Label
var _status_label: Label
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
	_score_label.add_theme_font_size_override("font_size", 34)
	_score_label.add_theme_color_override("font_color", Color.WHITE)
	top.add_child(_score_label)

	_timer_label = Label.new()
	_timer_label.custom_minimum_size = Vector2(140, 0)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
	top.add_child(_timer_label)

	_status_label = Label.new()
	_status_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_status_label.offset_top = 92
	_status_label.offset_bottom = 148
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 32)
	add_child(_status_label)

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
	_statues = 0
	_time_left = ROUND_TIME
	_light = "green"
	_light_timer = 4.2
	_caught_this_red = false
	_shake = 0.0
	_dance_acc = 0.0
	_game_over = false
	_paused = false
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
	_shake = maxf(0.0, _shake - delta * 24.0)
	_light_timer -= delta

	if _light_timer <= 0.0:
		_advance_light(vp)

	var max_speed := _measure_motion_speed(vp)
	if _light == "green":
		if max_speed >= DANCE_SPEED_THRESHOLD:
			_dance_acc += delta
			if _dance_acc >= 0.25:
				_dance_acc = 0.0
				_score += 5
				AudioManager.play_sfx("star", randf_range(0.95, 1.25))
				_spawn_burst(Vector2(randf_range(vp.x * 0.25, vp.x * 0.75), vp.y * 0.55), Color(0.35, 0.96, 0.55), 6)
	elif _light == "red" and not _caught_this_red:
		if max_speed > FREEZE_SPEED_THRESHOLD:
			_caught_this_red = true
			_score = maxi(0, _score - 10)
			_shake = 14.0
			AudioManager.play_sfx("bomb")
			_popups.append({"pos": Vector2(vp.x * 0.5, vp.y * 0.45), "text": "WIGGLED! -10", "color": Color(1.0, 0.28, 0.28), "life": 1.1})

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
		pop["pos"].y -= 44.0 * delta
		if pop["life"] <= 0.0:
			_popups.remove_at(i)

	_update_hud()
	if _time_left <= 0.0:
		_finish_game()
	queue_redraw()


func _advance_light(vp: Vector2) -> void:
	if _light == "green":
		_light = "yellow"
		_light_timer = 1.15
		AudioManager.play_sfx("hover", 1.1)
	elif _light == "yellow":
		_light = "red"
		_light_timer = randf_range(2.4, 3.4)
		_caught_this_red = false
		AudioManager.play_sfx("siren", 0.9)
	else:
		if not _caught_this_red:
			_statues += 1
			_score += 30
			AudioManager.play_sfx("fanfare", 1.2)
			_popups.append({"pos": Vector2(vp.x * 0.5, vp.y * 0.42), "text": "GREAT FREEZE! +30", "color": Color(0.45, 0.96, 1.0), "life": 1.1})
		_light = "green"
		_light_timer = randf_range(3.5, 4.8)
		AudioManager.play_sfx("select", 1.15)


func _measure_motion_speed(vp: Vector2) -> float:
	var best := 0.0
	for c in MotionBridge.get_body_colliders(vp):
		best = maxf(best, (c["vel"] as Vector2).length())
	return best


func _spawn_burst(pos: Vector2, col: Color, count: int) -> void:
	for _i in range(count):
		var ang := randf_range(0.0, TAU)
		_particles.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * randf_range(80.0, 220.0),
			"color": col,
			"r": randf_range(4.0, 8.0),
			"life": 0.45,
			"max_life": 0.45,
		})


func _update_hud() -> void:
	_score_label.text = "STATUES: %d  •  SCORE: %d" % [_statues, _score]
	_timer_label.text = "%ds" % ceili(_time_left)
	if _light == "green":
		_status_label.text = "GREEN LIGHT — DANCE & MOVE!"
		_status_label.add_theme_color_override("font_color", Color(0.35, 0.96, 0.55))
	elif _light == "yellow":
		_status_label.text = "YELLOW LIGHT — GET READY..."
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.22))
	else:
		_status_label.text = "RED LIGHT — FREEZE!!"
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.28, 0.28))


func _finish_game() -> void:
	_game_over = true
	AudioManager.play_sfx("fanfare")
	var is_best := GameState.record_score("freeze_dance", _score, _statues)
	_overlay.show_results("Red Light, Green Light", _score, GameState.get_high_score("freeze_dance"), is_best, "Great Freezes: %d" % _statues)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var shake_off := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
	draw_set_transform(shake_off, 0.0, Vector2.ONE)
	BackdropHelper.draw_backdrop(self, vp, Color(0.06, 0.08, 0.17), 0.48)

	# Giant Stoplight Indicator
	var box := Rect2(Vector2(vp.x * 0.5 - 42, 156), Vector2(84, 210))
	draw_rect(box, Color(0.10, 0.12, 0.22, 0.92))
	draw_circle(Vector2(vp.x * 0.5, 198), 26, Color(1.0, 0.22, 0.22) if _light == "red" else Color(0.28, 0.10, 0.12))
	draw_circle(Vector2(vp.x * 0.5, 260), 26, Color(1.0, 0.84, 0.20) if _light == "yellow" else Color(0.28, 0.24, 0.10))
	draw_circle(Vector2(vp.x * 0.5, 322), 26, Color(0.28, 0.94, 0.52) if _light == "green" else Color(0.10, 0.26, 0.16))

	for p in _particles:
		var a := clampf(p["life"] / p["max_life"], 0.0, 1.0)
		var c: Color = p["color"]
		draw_circle(p["pos"], p["r"] * a, Color(c.r, c.g, c.b, a))

	BackdropHelper.draw_player_halos(self, vp)

	var font := ThemeDB.fallback_font
	for pop in _popups:
		var a := clampf(pop["life"], 0.0, 1.0)
		var c: Color = pop["color"]
		draw_string(font, pop["pos"], pop["text"], HORIZONTAL_ALIGNMENT_CENTER, -1, 28, Color(c.r, c.g, c.b, a))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
