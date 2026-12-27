extends Control

const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const GameOverOverlayScript := preload("res://scripts/ui/game_over_overlay.gd")
const CountdownOverlayScript := preload("res://scripts/ui/countdown_overlay.gd")
const PauseOverlayScript := preload("res://scripts/ui/pause_overlay.gd")
const ROUND_TIME := 75.0
const PLAYER_COLORS := [Color(0.28, 0.88, 1.0), Color(0.96, 0.45, 0.85)]

const MISSIONS := [
	{"id": "fire", "pup": "BLAZE THE FIRE PUP", "prompt": "Wave hands over FLAMES to spray water!", "color": Color(1.0, 0.42, 0.18)},
	{"id": "sky", "pup": "DASH THE SKY PUP", "prompt": "Catch parachuting KITTENS before they land!", "color": Color(0.95, 0.45, 0.82)},
	{"id": "rock", "pup": "RUBBLE THE DIG PUP", "prompt": "Punch BOULDERS to clear the road!", "color": Color(1.0, 0.82, 0.22)},
	{"id": "treats", "pup": "SPLASH THE WATER PUP", "prompt": "Grab falling GOLDEN PUP BONES for 2x!", "color": Color(0.35, 0.92, 1.0)},
]

var _score: int = 0
var _rescues: int = 0
var _mission_idx: int = 0
var _mission_timer: float = 25.0
var _time_left: float = ROUND_TIME
var _spawn_timer: float = 0.4
var _game_over: bool = false
var _paused: bool = false

var _targets: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _popups: Array[Dictionary] = []

var _score_label: Label
var _timer_label: Label
var _mission_label: Label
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
	_score_label.add_theme_font_size_override("font_size", 32)
	_score_label.add_theme_color_override("font_color", Color.WHITE)
	top.add_child(_score_label)

	_timer_label = Label.new()
	_timer_label.custom_minimum_size = Vector2(140, 0)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.add_theme_font_size_override("font_size", 32)
	_timer_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
	top.add_child(_timer_label)

	_mission_label = Label.new()
	_mission_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_mission_label.offset_top = 88
	_mission_label.offset_bottom = 136
	_mission_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mission_label.add_theme_font_size_override("font_size", 24)
	add_child(_mission_label)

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
	_rescues = 0
	_mission_idx = 0
	_mission_timer = 25.0
	_time_left = ROUND_TIME
	_spawn_timer = 0.4
	_game_over = false
	_paused = false
	_targets.clear()
	_particles.clear()
	_popups.clear()
	_overlay.visible = false
	_pause_overlay.visible = false
	_countdown.start()
	AudioManager.play_sfx("siren", 1.1)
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
	_mission_timer -= delta
	if _mission_timer <= 0.0 and _time_left > 2.0:
		_mission_idx = (_mission_idx + 1) % MISSIONS.size()
		_mission_timer = 25.0
		_targets.clear()
		AudioManager.play_sfx("siren", 1.15)
		_popups.append({"pos": Vector2(vp.x * 0.5, vp.y * 0.4), "text": "NEW MISSION!", "color": Color(1.0, 0.88, 0.25), "life": 1.2})

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_target(vp)
		_spawn_timer = randf_range(0.55, 0.95)

	var hands := MotionBridge.get_hand_pointers(vp)
	var body := MotionBridge.get_body_colliders(vp)
	var mission_id: String = MISSIONS[_mission_idx]["id"]

	for i in range(_targets.size() - 1, -1, -1):
		var t: Dictionary = _targets[i]
		if mission_id == "sky" or mission_id == "treats":
			t["pos"].y += t["speed"] * delta
			t["pos"].x += sin(t["pos"].y * 0.02 + t["phase"]) * 45.0 * delta
		elif mission_id == "rock":
			t["pos"].x += t["vx"] * delta
			t["pos"].y += t["vy"] * delta

		var hit := false
		var check_list := body if mission_id == "sky" else hands
		for h in check_list:
			var h_pos: Vector2 = h["pos"]
			var h_vel: Vector2 = h["vel"]
			var min_speed := 80.0 if mission_id == "fire" else (120.0 if mission_id == "rock" else 0.0)
			if h_pos.distance_to(t["pos"]) <= float(t["radius"]) + 34.0 and h_vel.length() >= min_speed:
				hit = true
				break

		if hit:
			t["hp"] -= 1
			if t["hp"] <= 0:
				_targets.remove_at(i)
				_on_target_rescued(t, mission_id)
			else:
				AudioManager.play_sfx("splash", 1.1)
				_spawn_burst(t["pos"], Color(0.35, 0.85, 1.0), 6)
		elif t["pos"].y > vp.y + 60.0 or t["pos"].x < -80.0 or t["pos"].x > vp.x + 80.0:
			_targets.remove_at(i)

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


func _spawn_target(vp: Vector2) -> void:
	var mission_id: String = MISSIONS[_mission_idx]["id"]
	if mission_id == "fire":
		_targets.append({
			"kind": "fire",
			"pos": Vector2(randf_range(vp.x * 0.14, vp.x * 0.86), randf_range(vp.y * 0.30, vp.y * 0.78)),
			"radius": 44.0,
			"hp": 1,
		})
	elif mission_id == "sky" or mission_id == "treats":
		_targets.append({
			"kind": mission_id,
			"pos": Vector2(randf_range(vp.x * 0.14, vp.x * 0.86), -35.0),
			"speed": randf_range(135.0, 210.0),
			"phase": randf_range(0.0, TAU),
			"radius": 34.0,
			"hp": 1,
		})
	else:
		var from_left := randf() < 0.5
		_targets.append({
			"kind": "rock",
			"pos": Vector2(-40.0 if from_left else vp.x + 40.0, randf_range(vp.y * 0.35, vp.y * 0.78)),
			"vx": randf_range(180.0, 280.0) if from_left else -randf_range(180.0, 280.0),
			"vy": randf_range(-25.0, 25.0),
			"radius": 42.0,
			"hp": 1,
		})


func _on_target_rescued(t: Dictionary, mission_id: String) -> void:
	_rescues += 1
	var pts := 30 if mission_id == "treats" else (15 if mission_id == "fire" else 20)
	_score += pts
	if mission_id == "fire":
		AudioManager.play_sfx("splash")
		_spawn_burst(t["pos"], Color(0.32, 0.85, 1.0), 14)
	elif mission_id == "sky":
		AudioManager.play_sfx("star", 1.15)
		_spawn_burst(t["pos"], Color(1.0, 0.65, 0.90), 14)
	else:
		AudioManager.play_sfx("slice", 0.85)
		_spawn_burst(t["pos"], Color(0.85, 0.72, 0.45), 14)
	_popups.append({"pos": t["pos"], "text": "PUP SAVE! +%d" % pts, "color": Color(1.0, 0.92, 0.35), "life": 0.85})


func _spawn_burst(pos: Vector2, col: Color, count: int) -> void:
	for _i in range(count):
		var ang := randf_range(0.0, TAU)
		_particles.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * randf_range(90.0, 260.0),
			"color": col,
			"r": randf_range(4.0, 8.0),
			"life": 0.5,
			"max_life": 0.5,
		})


func _update_hud() -> void:
	var m: Dictionary = MISSIONS[_mission_idx]
	_score_label.text = "RESCUES: %d  •  SCORE: %d" % [_rescues, _score]
	_timer_label.text = "%ds" % ceili(_time_left)
	_mission_label.text = "%s: %s" % [m["pup"], m["prompt"]]
	_mission_label.add_theme_color_override("font_color", m["color"])


func _finish_game() -> void:
	_game_over = true
	AudioManager.play_sfx("fanfare")
	var is_best := GameState.record_score("pup_rescue", _score, _rescues)
	_overlay.show_results("Pup Rescue Patrol", _score, GameState.get_high_score("pup_rescue"), is_best, "Rescues: %d" % _rescues)


func _draw() -> void:
	var vp := get_viewport_rect().size
	BackdropHelper.draw_backdrop(self, vp, Color(0.07, 0.11, 0.22), 0.45)

	for p in _particles:
		var a := clampf(p["life"] / p["max_life"], 0.0, 1.0)
		var c: Color = p["color"]
		draw_circle(p["pos"], p["r"] * a, Color(c.r, c.g, c.b, a))

	for t in _targets:
		var pos: Vector2 = t["pos"]
		var r: float = t["radius"]
		if t["kind"] == "fire":
			draw_circle(pos, r, Color(1.0, 0.36, 0.12))
			draw_circle(pos + Vector2(0, -10), r * 0.65, Color(1.0, 0.82, 0.20))
		elif t["kind"] == "sky":
			draw_arc(pos + Vector2(0, -24), 28.0, PI, TAU, 16, Color(0.95, 0.45, 0.82), 5.0)
			draw_line(pos + Vector2(-24, -24), pos, Color.WHITE, 2.0)
			draw_line(pos + Vector2(24, -24), pos, Color.WHITE, 2.0)
			draw_circle(pos, r * 0.72, Color(1.0, 0.84, 0.45))
			draw_circle(pos + Vector2(-10, -14), 7.0, Color(1.0, 0.72, 0.35))
			draw_circle(pos + Vector2(10, -14), 7.0, Color(1.0, 0.72, 0.35))
		elif t["kind"] == "treats":
			draw_rect(Rect2(pos + Vector2(-24, -10), Vector2(48, 20)), Color(1.0, 0.88, 0.35))
			draw_circle(pos + Vector2(-24, -10), 10.0, Color(1.0, 0.88, 0.35))
			draw_circle(pos + Vector2(-24, 10), 10.0, Color(1.0, 0.88, 0.35))
			draw_circle(pos + Vector2(24, -10), 10.0, Color(1.0, 0.88, 0.35))
			draw_circle(pos + Vector2(24, 10), 10.0, Color(1.0, 0.88, 0.35))
		else:
			draw_circle(pos, r, Color(0.54, 0.46, 0.38))
			draw_arc(pos, r, 0.0, TAU, 12, Color(0.85, 0.76, 0.62), 3.0)

	BackdropHelper.draw_player_halos(self, vp)
	var hands := MotionBridge.get_hand_pointers(vp)
	if MISSIONS[_mission_idx]["id"] == "fire" and not hands.is_empty():
		for t in _targets:
			for h in hands:
				if (h["pos"] as Vector2).distance_to(t["pos"]) < 260.0:
					draw_line(h["pos"], t["pos"], Color(0.35, 0.88, 1.0, 0.75), 6.0, true)
	for h in hands:
		var col: Color = PLAYER_COLORS[int(h["player_id"]) % PLAYER_COLORS.size()]
		draw_circle(h["pos"], 16.0, Color(col.r, col.g, col.b, 0.4))
		draw_circle(h["pos"], 9.0, col)

	var font := ThemeDB.fallback_font
	for pop in _popups:
		var a := clampf(pop["life"], 0.0, 1.0)
		var c: Color = pop["color"]
		draw_string(font, pop["pos"], pop["text"], HORIZONTAL_ALIGNMENT_CENTER, -1, 25, Color(c.r, c.g, c.b, a))
