extends Control

const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const GameOverOverlayScript := preload("res://scripts/ui/game_over_overlay.gd")
const CountdownOverlayScript := preload("res://scripts/ui/countdown_overlay.gd")
const PauseOverlayScript := preload("res://scripts/ui/pause_overlay.gd")
const ROUND_TIME := 60.0
const PLAYER_COLORS := [Color(0.28, 0.88, 1.0), Color(0.96, 0.45, 0.85)]

var _score: int = 0
var _pops: int = 0
var _time_left: float = ROUND_TIME
var _spawn_timer: float = 0.45
var _shake: float = 0.0
var _game_over: bool = false
var _paused: bool = false

# 6 holes: {kind: "critter"|"gold"|"spike", life: float, max_life: float}
var _holes: Array[Dictionary] = [{}, {}, {}, {}, {}, {}]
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
	_pops = 0
	_time_left = ROUND_TIME
	_spawn_timer = 0.4
	_shake = 0.0
	_game_over = false
	_paused = false
	for i in range(6):
		_holes[i] = {"active": false}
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


func _hole_center(idx: int, vp: Vector2) -> Vector2:
	var col := idx % 3
	var row := idx / 3
	return Vector2(vp.x * (0.24 + float(col) * 0.26), vp.y * (0.42 + float(row) * 0.30))


func _process(delta: float) -> void:
	if _game_over or _paused or _countdown.active:
		queue_redraw()
		return

	var vp := get_viewport_rect().size
	_time_left = maxf(0.0, _time_left - delta)
	_shake = maxf(0.0, _shake - delta * 24.0)

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_critter()
		_spawn_timer = randf_range(0.45, 0.85)

	var hands := MotionBridge.get_hand_pointers(vp, 0.02)
	for i in range(6):
		var h: Dictionary = _holes[i]
		if not bool(h.get("active", false)):
			continue
		h["life"] -= delta
		if h["life"] <= 0.0:
			h["active"] = false
			continue
		var hc := _hole_center(i, vp)
		for ptr in hands:
			if (ptr["pos"] as Vector2).distance_to(hc) <= 68.0:
				_on_hole_hit(i, hc)
				break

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


func _spawn_critter() -> void:
	var free_idx: Array[int] = []
	for i in range(6):
		if not bool(_holes[i].get("active", false)):
			free_idx.append(i)
	if free_idx.is_empty():
		return
	var idx: int = free_idx[randi() % free_idx.size()]
	var roll := randf()
	var kind := "critter"
	if roll < 0.16:
		kind = "spike"
	elif roll > 0.84:
		kind = "gold"
	_holes[idx] = {"active": true, "kind": kind, "life": randf_range(1.6, 2.5)}


func _on_hole_hit(idx: int, pos: Vector2) -> void:
	var kind: String = _holes[idx]["kind"]
	_holes[idx]["active"] = false
	if kind == "spike":
		_score = maxi(0, _score - 10)
		_shake = 14.0
		AudioManager.play_sfx("bomb")
		_popups.append({"pos": pos, "text": "OUCH! -10", "color": Color(1.0, 0.28, 0.28), "life": 0.9})
	else:
		_pops += 1
		var pts := 25 if kind == "gold" else 10
		_score += pts
		AudioManager.play_sfx("boop", 1.25 if kind == "gold" else 1.0)
		var col := Color(1.0, 0.86, 0.22) if kind == "gold" else Color(0.45, 0.94, 0.58)
		_popups.append({"pos": pos, "text": "BONK! +%d" % pts, "color": col, "life": 0.75})
		for _i in range(10):
			var ang := randf_range(0.0, TAU)
			_particles.append({
				"pos": pos,
				"vel": Vector2(cos(ang), sin(ang)) * randf_range(80.0, 240.0),
				"color": col,
				"r": randf_range(4.0, 8.0),
				"life": 0.45,
				"max_life": 0.45,
			})


func _update_hud() -> void:
	_score_label.text = "BONKS: %d  •  SCORE: %d" % [_pops, _score]
	_timer_label.text = "%ds" % ceili(_time_left)


func _finish_game() -> void:
	_game_over = true
	AudioManager.play_sfx("fanfare")
	var is_best := GameState.record_score("critter_pop", _score, _pops)
	_overlay.show_results("Critter Pop", _score, GameState.get_high_score("critter_pop"), is_best, "Bonks: %d" % _pops)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var shake_off := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
	draw_set_transform(shake_off, 0.0, Vector2.ONE)
	BackdropHelper.draw_backdrop(self, vp, Color(0.07, 0.11, 0.18), 0.46)

	for i in range(6):
		var c := _hole_center(i, vp)
		draw_circle(c + Vector2(0, 18), 54, Color(0.08, 0.09, 0.16, 0.85))
		var h: Dictionary = _holes[i]
		if bool(h.get("active", false)):
			var kind: String = h["kind"]
			if kind == "spike":
				draw_circle(c, 42, Color(0.88, 0.22, 0.28))
				draw_arc(c, 46, 0.0, TAU, 14, Color(1.0, 0.65, 0.25), 4.0)
			else:
				var col := Color(1.0, 0.84, 0.22) if kind == "gold" else Color(0.76, 0.52, 0.34)
				draw_circle(c, 42, col)
				draw_circle(c + Vector2(-22, -34), 13, col)
				draw_circle(c + Vector2(22, -34), 13, col)
				draw_circle(c + Vector2(-13, -8), 5, Color(0.1, 0.1, 0.15))
				draw_circle(c + Vector2(13, -8), 5, Color(0.1, 0.1, 0.15))
				draw_circle(c + Vector2(0, 6), 8, Color(1.0, 0.45, 0.62))

	for p in _particles:
		var a := clampf(p["life"] / p["max_life"], 0.0, 1.0)
		var c: Color = p["color"]
		draw_circle(p["pos"], p["r"] * a, Color(c.r, c.g, c.b, a))

	BackdropHelper.draw_player_halos(self, vp)
	for ptr in MotionBridge.get_hand_pointers(vp):
		var pcol: Color = PLAYER_COLORS[int(ptr["player_id"]) % PLAYER_COLORS.size()]
		draw_circle(ptr["pos"], 16.0, Color(pcol.r, pcol.g, pcol.b, 0.4))
		draw_circle(ptr["pos"], 9.0, pcol)

	var font := ThemeDB.fallback_font
	for pop in _popups:
		var a := clampf(pop["life"], 0.0, 1.0)
		var c: Color = pop["color"]
		draw_string(font, pop["pos"], pop["text"], HORIZONTAL_ALIGNMENT_CENTER, -1, 26, Color(c.r, c.g, c.b, a))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
