extends Control

const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const GameOverOverlayScript := preload("res://scripts/ui/game_over_overlay.gd")
const CountdownOverlayScript := preload("res://scripts/ui/countdown_overlay.gd")
const PauseOverlayScript := preload("res://scripts/ui/pause_overlay.gd")
const PLAYER_COLORS := [Color(0.28, 0.88, 1.0), Color(0.96, 0.45, 0.85)]

var _score: int = 0
var _wave: int = 1
var _hearts: int = 3
var _game_over: bool = false
var _paused: bool = false
var _frozen_waves: int = 0
var _jump_coyote: float = 0.0
var _baseline_y: Dictionary = {}
var _body_h: Dictionary = {}
var _shake: float = 0.0
var _time_acc: float = 0.0

# 3 lanes: 0 (Left), 1 (Center), 2 (Right)
# state: "safe", "warning", "lava"
var _lanes: Array[Dictionary] = [
	{"state": "safe", "timer": 0.0},
	{"state": "safe", "timer": 0.0},
	{"state": "safe", "timer": 0.0},
]
var _wave_timer: float = 2.0
var _surge_phase: String = "calm" # calm, warning, erupting
var _phase_timer: float = 2.2
var _gems: Array[Dictionary] = []
var _popups: Array[Dictionary] = []

var _score_label: Label
var _hearts_label: Label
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
	_score_label.add_theme_font_size_override("font_size", 32)
	_score_label.add_theme_color_override("font_color", Color.WHITE)
	top.add_child(_score_label)

	_hearts_label = Label.new()
	_hearts_label.custom_minimum_size = Vector2(160, 0)
	_hearts_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hearts_label.add_theme_font_size_override("font_size", 28)
	_hearts_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.52))
	top.add_child(_hearts_label)

	_status_label = Label.new()
	_status_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_status_label.offset_top = 92
	_status_label.offset_bottom = 140
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 28)
	_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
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
	_wave = 1
	_hearts = 3
	_game_over = false
	_paused = false
	_frozen_waves = 0
	_shake = 0.0
	_surge_phase = "calm"
	_phase_timer = 2.0
	_gems.clear()
	_popups.clear()
	for l in _lanes:
		l["state"] = "safe"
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
	_time_acc += delta
	_shake = maxf(0.0, _shake - delta * 24.0)
	_jump_coyote = maxf(0.0, _jump_coyote - delta)
	_phase_timer -= delta

	for p in _get_player_feet_or_cursors(vp):
		var pid: int = int(p["player_id"])
		var py: float = (p["pos"] as Vector2).y
		if _surge_phase == "calm":
			var prev_b: float = float(_baseline_y.get(pid, py))
			_baseline_y[pid] = maxf(prev_b, py) * 0.92 + py * 0.08
		var jump_thresh := _get_jump_threshold(pid, vp)
		if py < jump_thresh:
			_jump_coyote = 0.22

	if _phase_timer <= 0.0:
		_advance_lava_phase(vp)

	# Spawn Ice Gems & Fireballs
	if randf() < delta * 0.55 and _gems.size() < 3:
		var is_fireball := randf() < 0.42
		_gems.append({
			"kind": "fireball" if is_fireball else "ice",
			"pos": Vector2(randf_range(vp.x * 0.12, vp.x * 0.88), -30.0),
			"speed": randf_range(170.0, 250.0),
			"r": 28.0,
		})

	var colliders := MotionBridge.get_body_colliders(vp)
	for i in range(_gems.size() - 1, -1, -1):
		var g: Dictionary = _gems[i]
		g["pos"].y += g["speed"] * delta
		var grabbed := false
		for c in colliders:
			if (c["pos"] as Vector2).distance_to(g["pos"]) <= float(g["r"]) + float(c["radius"]):
				grabbed = true
				break
		if grabbed:
			_gems.remove_at(i)
			if g["kind"] == "fireball":
				_score += 15
				AudioManager.play_sfx("slice", 1.1)
				_popups.append({"pos": g["pos"], "text": "+15 DEFLECT!", "color": Color(1.0, 0.72, 0.22), "life": 0.9})
			else:
				_score += 25
				_frozen_waves = 1
				AudioManager.play_sfx("star", 1.2)
				_popups.append({"pos": g["pos"], "text": "+25 LAVA FREEZE!", "color": Color(0.45, 0.95, 1.0), "life": 1.0})
		elif g["pos"].y > vp.y + 40.0:
			_gems.remove_at(i)

	for i in range(_popups.size() - 1, -1, -1):
		var pop: Dictionary = _popups[i]
		pop["life"] -= delta
		pop["pos"].y -= 42.0 * delta
		if pop["life"] <= 0.0:
			_popups.remove_at(i)

	_update_hud()
	queue_redraw()


func _advance_lava_phase(vp: Vector2) -> void:
	if _surge_phase == "calm":
		_surge_phase = "warning"
		_phase_timer = maxf(1.35, 2.3 - float(_wave) * 0.08)
		var danger_count := 1 if _wave < 3 else 2
		var indices := [0, 1, 2]
		indices.shuffle()
		for i in range(3):
			_lanes[i]["state"] = "warning" if i in indices.slice(0, danger_count) else "safe"
		AudioManager.play_sfx("siren", 0.95)
	elif _surge_phase == "warning":
		_surge_phase = "erupting"
		_phase_timer = 1.15
		if _frozen_waves > 0:
			_frozen_waves -= 1
			for l in _lanes:
				l["state"] = "safe"
			_popups.append({"pos": Vector2(vp.x * 0.5, vp.y * 0.42), "text": "LAVA FROZEN!", "color": Color(0.45, 0.95, 1.0), "life": 1.1})
			return
		for l in _lanes:
			if l["state"] == "warning":
				l["state"] = "lava"
		AudioManager.play_sfx("lava")
		_check_player_lava_hits(vp)
	else:
		_surge_phase = "calm"
		_phase_timer = maxf(1.1, 1.9 - float(_wave) * 0.06)
		for l in _lanes:
			l["state"] = "safe"
		_score += 20 * _wave
		_wave += 1
		AudioManager.play_sfx("jump", 1.1)


func _check_player_lava_hits(vp: Vector2) -> void:
	var lane_w := vp.x / 3.0
	var safe_height := vp.y * 0.64
	var any_hit := false

	var positions := _get_player_feet_or_cursors(vp)
	for p in positions:
		var pid: int = int(p["player_id"])
		var pos: Vector2 = p["pos"]
		if pos.y < _get_jump_threshold(pid, vp) or _jump_coyote > 0.0:
			continue # Jumped high (scaled to player height, or within 0.22s coyote window)!
		var lane_idx := clampi(int(pos.x / lane_w), 0, 2)
		if _lanes[lane_idx]["state"] == "lava":
			any_hit = true
			_popups.append({"pos": pos - Vector2(0, 40), "text": "HOT LAVA!", "color": Color(1.0, 0.3, 0.2), "life": 1.0})

	if any_hit:
		_hearts -= 1
		_shake = 16.0
		AudioManager.play_sfx("bomb")
		if _hearts <= 0:
			_finish_game()
	else:
		_popups.append({"pos": Vector2(vp.x * 0.5, vp.y * 0.42), "text": "SAFE! +%d" % (20 * _wave), "color": Color(0.45, 0.96, 0.55), "life": 0.95})


func _get_jump_threshold(pid: int, vp: Vector2) -> float:
	if MotionBridge.camera_connected and pid < MotionBridge.players.size():
		var mp: Dictionary = MotionBridge.players[pid]
		var head_v: Variant = mp.get("head", null)
		var base_y: float = float(_baseline_y.get(pid, vp.y * 0.84))
		if head_v is Vector2:
			var h_px: float = maxf(vp.y * 0.22, base_y - (head_v as Vector2).y * vp.y)
			return base_y - clampf(h_px * 0.18, vp.y * 0.06, vp.y * 0.16)
		return base_y - vp.y * 0.09
	return vp.y * 0.64


func _get_player_feet_or_cursors(vp: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if MotionBridge.camera_connected and not MotionBridge.players.is_empty():
		for i in range(mini(MotionBridge.players.size(), GameState.player_count)):
			var p: Dictionary = MotionBridge.players[i]
			var pt: Variant = p.get("left_foot", null)
			if pt == null:
				pt = p.get("right_foot", null)
			if pt == null:
				pt = p.get("head", null)
			if pt is Vector2:
				out.append({"player_id": i, "pos": Vector2(pt.x * vp.x, pt.y * vp.y)})
		if not out.is_empty():
			return out

	for h in MotionBridge.get_hand_pointers(vp):
		out.append({"player_id": h["player_id"], "pos": h["pos"]})
	return out


func _update_hud() -> void:
	_score_label.text = "WAVE %d  •  SCORE: %d" % [_wave, _score]
	var h_str := ""
	for i in range(3):
		h_str += "♥ " if i < _hearts else "♡ "
	_hearts_label.text = h_str.strip_edges()
	if _surge_phase == "warning":
		_status_label.text = "HOP TO A SAFE ROCK OR JUMP!"
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	elif _surge_phase == "erupting":
		_status_label.text = "THE FLOOR IS LAVA!"
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.32, 0.22))
	else:
		_status_label.text = "GET READY..."
		_status_label.add_theme_color_override("font_color", Color(0.55, 0.94, 0.72))


func _finish_game() -> void:
	_game_over = true
	AudioManager.play_sfx("fanfare")
	var is_best := GameState.record_score("floor_is_lava", _score, _wave)
	_overlay.show_results("Floor Is Lava", _score, GameState.get_high_score("floor_is_lava"), is_best, "Reached Wave %d" % _wave)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var shake_off := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
	draw_set_transform(shake_off, 0.0, Vector2.ONE)
	BackdropHelper.draw_backdrop(self, vp, Color(0.11, 0.06, 0.08), 0.48)

	var lane_w := vp.x / 3.0
	var floor_y := vp.y * 0.68
	for i in range(3):
		var rx := float(i) * lane_w
		var st: String = _lanes[i]["state"]
		if st == "lava":
			var pulse := 0.82 + 0.18 * sin(_time_acc * 14.0 + float(i))
			draw_rect(Rect2(Vector2(rx + 6, floor_y), Vector2(lane_w - 12, vp.y - floor_y)), Color(1.0, 0.28 * pulse, 0.08, 0.88))
		elif st == "warning":
			var blink := 0.35 + 0.35 * sin(_time_acc * 16.0)
			draw_rect(Rect2(Vector2(rx + 6, floor_y), Vector2(lane_w - 12, vp.y - floor_y)), Color(1.0, 0.65, 0.12, blink))
		else:
			draw_rect(Rect2(Vector2(rx + 18, vp.y - 110), Vector2(lane_w - 36, 68)), Color(0.26, 0.34, 0.44, 0.88))
			draw_rect(Rect2(Vector2(rx + 18, vp.y - 110), Vector2(lane_w - 36, 10)), Color(0.45, 0.88, 0.56, 0.9))

	for g in _gems:
		if g.get("kind", "ice") == "fireball":
			draw_circle(g["pos"], g["r"], Color(1.0, 0.35, 0.12))
			draw_arc(g["pos"], g["r"] + 3.0, 0.0, TAU, 18, Color(1.0, 0.84, 0.25), 3.0)
		else:
			draw_circle(g["pos"], g["r"], Color(0.35, 0.92, 1.0))
			draw_arc(g["pos"], g["r"] + 4.0, 0.0, TAU, 18, Color.WHITE, 2.5)

	BackdropHelper.draw_player_halos(self, vp)
	for p in _get_player_feet_or_cursors(vp):
		var col: Color = PLAYER_COLORS[int(p["player_id"]) % PLAYER_COLORS.size()]
		draw_circle(p["pos"], 22.0, Color(col.r, col.g, col.b, 0.4))
		draw_arc(p["pos"], 22.0, 0.0, TAU, 24, col, 4.0)

	var font := ThemeDB.fallback_font
	for pop in _popups:
		var a := clampf(pop["life"], 0.0, 1.0)
		var c: Color = pop["color"]
		draw_string(font, pop["pos"], pop["text"], HORIZONTAL_ALIGNMENT_CENTER, -1, 26, Color(c.r, c.g, c.b, a))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
