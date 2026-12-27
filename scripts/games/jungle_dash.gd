extends Control

const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const GameOverOverlayScript := preload("res://scripts/ui/game_over_overlay.gd")
const CountdownOverlayScript := preload("res://scripts/ui/countdown_overlay.gd")
const PauseOverlayScript := preload("res://scripts/ui/pause_overlay.gd")
const ROUND_TIME := 60.0

var _score: int = 0
var _clears: int = 0
var _time_left: float = ROUND_TIME
var _speed: float = 340.0
var _scroll_x: float = 0.0
var _spawn_timer: float = 1.1
var _shake: float = 0.0
var _game_over: bool = false
var _paused: bool = false
var _base_head_y: float = -1.0
var _jump_coyote: float = 0.0
var _duck_coyote: float = 0.0
var _run_energy: float = 0.0

# obstacles: {kind: "log"|"vine"|"banana", x: float, hit: bool}
var _obstacles: Array[Dictionary] = []
var _popups: Array[Dictionary] = []

var _score_label: Label
var _timer_label: Label
var _action_label: Label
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
	_score_label.add_theme_font_size_override("font_size", 34)
	_score_label.add_theme_color_override("font_color", Color.WHITE)
	top.add_child(_score_label)

	_timer_label = Label.new()
	_timer_label.custom_minimum_size = Vector2(140, 0)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
	top.add_child(_timer_label)

	_action_label = Label.new()
	_action_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_action_label.offset_top = 92
	_action_label.offset_bottom = 148
	_action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_action_label.add_theme_font_size_override("font_size", 30)
	_action_label.add_theme_color_override("font_color", Color(0.45, 0.96, 0.55))
	add_child(_action_label)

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
	_clears = 0
	_time_left = ROUND_TIME
	_speed = 340.0
	_scroll_x = 0.0
	_spawn_timer = 1.0
	_shake = 0.0
	_base_head_y = -1.0
	_jump_coyote = 0.0
	_duck_coyote = 0.0
	_run_energy = 0.0
	_game_over = false
	_paused = false
	_obstacles.clear()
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
	_jump_coyote = maxf(0.0, _jump_coyote - delta)
	_duck_coyote = maxf(0.0, _duck_coyote - delta)

	_update_runner_pose(delta, vp)
	var cur_speed := _speed + _run_energy * 160.0
	_scroll_x += cur_speed * delta

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_obstacle(vp)
		_spawn_timer = randf_range(1.6, 2.5)

	var player_x := vp.x * 0.25
	for i in range(_obstacles.size() - 1, -1, -1):
		var ob: Dictionary = _obstacles[i]
		ob["x"] -= cur_speed * delta
		if not ob["hit"] and absf(float(ob["x"]) - player_x) < 42.0:
			ob["hit"] = true
			if ob["kind"] == "banana":
				_score += 20
				AudioManager.play_sfx("star", 1.15)
				_popups.append({"pos": Vector2(player_x, vp.y * 0.42), "text": "+20 BANANA!", "color": Color(1.0, 0.88, 0.25), "life": 0.9})
			elif ob["kind"] == "log":
				if _jump_coyote > 0.0:
					_clears += 1
					_score += 25
					AudioManager.play_sfx("jump", 1.15)
					_popups.append({"pos": Vector2(player_x, vp.y * 0.48), "text": "GREAT JUMP! +25", "color": Color(0.45, 0.96, 0.55), "life": 0.95})
				else:
					_shake = 14.0
					AudioManager.play_sfx("miss")
					_popups.append({"pos": Vector2(player_x, vp.y * 0.52), "text": "TRIPPED!", "color": Color(1.0, 0.35, 0.35), "life": 0.9})
			elif ob["kind"] == "vine":
				if _duck_coyote > 0.0:
					_clears += 1
					_score += 25
					AudioManager.play_sfx("boop", 1.2)
					_popups.append({"pos": Vector2(player_x, vp.y * 0.48), "text": "NICE DUCK! +25", "color": Color(0.45, 0.92, 1.0), "life": 0.95})
				else:
					_shake = 14.0
					AudioManager.play_sfx("miss")
					_popups.append({"pos": Vector2(player_x, vp.y * 0.52), "text": "BONK!", "color": Color(1.0, 0.35, 0.35), "life": 0.9})
		if float(ob["x"]) < -80.0:
			_obstacles.remove_at(i)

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


func _update_runner_pose(delta: float, vp: Vector2) -> void:
	var head_y := vp.y * 0.40
	var motion := 0.0
	if MotionBridge.camera_connected and not MotionBridge.players.is_empty():
		var p: Dictionary = MotionBridge.players[0]
		var hv: Variant = p.get("head", null)
		if hv is Vector2:
			head_y = (hv as Vector2).y * vp.y
		for j in ["left_hand_vel", "right_hand_vel", "left_foot_vel", "right_foot_vel"]:
			var v: Vector2 = p.get(j, Vector2.ZERO)
			motion += v.length()
	else:
		var hands := MotionBridge.get_hand_pointers(vp)
		if not hands.is_empty():
			head_y = (hands[0]["pos"] as Vector2).y
			motion = (hands[0]["vel"] as Vector2).length() / maxf(vp.y, 1.0)

	if _base_head_y < 0.0:
		_base_head_y = head_y
	else:
		_base_head_y = lerpf(_base_head_y, head_y, delta * 0.45)

	if head_y < _base_head_y - vp.y * 0.06:
		_jump_coyote = 0.25
	elif head_y > _base_head_y + vp.y * 0.07:
		_duck_coyote = 0.25

	_run_energy = clampf(lerpf(_run_energy, clampf(motion * 0.35, 0.0, 1.0), delta * 4.0), 0.0, 1.0)
	if _run_energy > 0.35:
		_score += int(round(delta * 10.0))


func _spawn_obstacle(vp: Vector2) -> void:
	var roll := randf()
	var kind := "log"
	if roll < 0.38:
		kind = "vine"
	elif roll > 0.78:
		kind = "banana"
	_obstacles.append({"kind": kind, "x": vp.x + 60.0, "hit": false})


func _update_hud() -> void:
	_score_label.text = "CLEARS: %d  •  SCORE: %d" % [_clears, _score]
	_timer_label.text = "%ds" % ceili(_time_left)
	var next_ob := ""
	for ob in _obstacles:
		if not ob["hit"]:
			next_ob = ob["kind"]
			break
	if next_ob == "log":
		_action_label.text = "RUN IN PLACE — JUMP THE LOG!"
		_action_label.add_theme_color_override("font_color", Color(0.45, 0.96, 0.55))
	elif next_ob == "vine":
		_action_label.text = "DUCK UNDER THE VINE!"
		_action_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	else:
		_action_label.text = "RUN IN PLACE TO DASH FASTER!"
		_action_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))


func _finish_game() -> void:
	_game_over = true
	AudioManager.play_sfx("fanfare")
	var is_best := GameState.record_score("jungle_dash", _score, _clears)
	_overlay.show_results("Jungle Dash", _score, GameState.get_high_score("jungle_dash"), is_best, "Obstacles Cleared: %d" % _clears)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var shake_off := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
	draw_set_transform(shake_off, 0.0, Vector2.ONE)
	BackdropHelper.draw_backdrop(self, vp, Color(0.06, 0.14, 0.10), 0.46)

	var ground_y := vp.y * 0.82
	draw_rect(Rect2(Vector2(0, ground_y), Vector2(vp.x, vp.y - ground_y)), Color(0.18, 0.44, 0.22, 0.88))
	for i in range(10):
		var gx := fmod(float(i) * 160.0 - _scroll_x, vp.x + 160.0)
		if gx < -80.0:
			gx += vp.x + 160.0
		draw_rect(Rect2(Vector2(gx, ground_y + 12), Vector2(48, 8)), Color(0.28, 0.62, 0.30, 0.65))

	# Player Runner Marker
	var px := vp.x * 0.25
	var py := ground_y - 44.0
	if _jump_coyote > 0.0:
		py -= 85.0
	elif _duck_coyote > 0.0:
		py += 20.0
	draw_circle(Vector2(px, py), 28.0, Color(0.28, 0.88, 1.0))

	for ob in _obstacles:
		var ox: float = ob["x"]
		if ob["kind"] == "log":
			draw_rect(Rect2(Vector2(ox - 26, ground_y - 52), Vector2(52, 52)), Color(0.55, 0.34, 0.18))
			draw_circle(Vector2(ox, ground_y - 26), 14, Color(0.76, 0.54, 0.32))
		elif ob["kind"] == "vine":
			draw_rect(Rect2(Vector2(ox - 28, 150), Vector2(56, ground_y - 245)), Color(0.22, 0.72, 0.28))
			draw_circle(Vector2(ox, ground_y - 95), 24, Color(0.95, 0.35, 0.25))
		else:
			draw_circle(Vector2(ox, ground_y - 120), 22, Color(1.0, 0.86, 0.20))

	BackdropHelper.draw_player_halos(self, vp)
	var font := ThemeDB.fallback_font
	for pop in _popups:
		var a := clampf(pop["life"], 0.0, 1.0)
		var c: Color = pop["color"]
		draw_string(font, pop["pos"], pop["text"], HORIZONTAL_ALIGNMENT_CENTER, -1, 26, Color(c.r, c.g, c.b, a))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
