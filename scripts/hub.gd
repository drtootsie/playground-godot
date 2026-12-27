extends Control

const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const GAME_ORDER := ["fruit_slice", "keepy_uppy", "star_catcher", "floor_is_lava", "pup_rescue"]
const HOVER_LAUNCH_TIME := 1.15
const PLAYER_COLORS := [Color(0.28, 0.86, 1.0), Color(0.96, 0.45, 0.85)]

var _cards: Dictionary = {}
var _cam_pill_label: Label
var _cam_pill_style: StyleBoxFlat
var _player_btn: Button
var _mirror_btn: Button
var _mute_btn: Button
var _trophy_btn: Button
var _hat_btn: Button
var _color_btn: Button
var _filter_btn: Button
var _demo_btn: Button
var _stats_label: Label
var _setup_modal: PanelContainer
var _setup_ip_label: Label
var _trophy_modal: PanelContainer
var _trophy_list_label: Label
var _bg_time: float = 0.0
var _orbs: Array[Dictionary] = []

var _hover_target: Control = null
var _hover_progress: float = 0.0
var _all_hover_buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_init_orbs()
	_build_ui()
	MotionBridge.camera_status_changed.connect(_on_camera_status_changed)
	_on_camera_status_changed(MotionBridge.camera_connected)
	AudioManager.play_sfx("select", 1.1)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _setup_modal.visible or _trophy_modal.visible:
			_setup_modal.visible = false
			_trophy_modal.visible = false
			_cards[GAME_ORDER[0]].grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _setup_modal.visible or _trophy_modal.visible:
			_setup_modal.visible = false
			_trophy_modal.visible = false
			_cards[GAME_ORDER[0]].grab_focus()


func _init_orbs() -> void:
	var colors := [
		Color(0.22, 0.72, 1.0, 0.14),
		Color(1.0, 0.42, 0.55, 0.12),
		Color(1.0, 0.82, 0.25, 0.12),
		Color(0.45, 0.92, 0.65, 0.12),
	]
	for i in range(14):
		_orbs.append({
			"x": randf(),
			"y": randf(),
			"r": randf_range(36.0, 95.0),
			"speed": randf_range(0.015, 0.045),
			"phase": randf_range(0.0, TAU),
			"color": colors[i % colors.size()],
		})


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 18)
	margin.add_child(root_vbox)

	# Top bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	root_vbox.add_child(top_bar)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_box)

	var title := Label.new()
	title.text = "LIVING ROOM PLAYGROUND"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color.WHITE)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Wave your hand over a game—or use your remote / mouse—to jump right in!"
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color(0.75, 0.82, 0.96))
	title_box.add_child(subtitle)

	var cam_panel := PanelContainer.new()
	_cam_pill_style = StyleBoxFlat.new()
	_cam_pill_style.bg_color = Color(0.22, 0.24, 0.38)
	_cam_pill_style.set_corner_radius_all(18)
	_cam_pill_style.set_content_margin_all(8)
	_cam_pill_style.content_margin_left = 14
	_cam_pill_style.content_margin_right = 14
	cam_panel.add_theme_stylebox_override("panel", _cam_pill_style)
	top_bar.add_child(cam_panel)

	_cam_pill_label = Label.new()
	_cam_pill_label.text = "MOUSE / PAD"
	_cam_pill_label.add_theme_font_size_override("font_size", 14)
	_cam_pill_label.add_theme_color_override("font_color", Color.WHITE)
	cam_panel.add_child(_cam_pill_label)

	_player_btn = _make_pill_button("%dP" % GameState.player_count, Color(0.26, 0.30, 0.54), 76)
	_player_btn.pressed.connect(_toggle_players)
	top_bar.add_child(_player_btn)

	_mirror_btn = _make_pill_button("TV Mirror: %s" % ("ON" if GameState.show_camera_feed else "OFF"), Color(0.22, 0.42, 0.62), 140)
	_mirror_btn.pressed.connect(_toggle_mirror)
	top_bar.add_child(_mirror_btn)

	_trophy_btn = _make_pill_button("Trophies %d/%d" % [GameState.get_trophy_count(), GameState.TROPHY_META.size()], Color(0.55, 0.40, 0.14), 140)
	_trophy_btn.pressed.connect(_toggle_trophy_modal)
	top_bar.add_child(_trophy_btn)

	_mute_btn = _make_pill_button("Sound: ON", Color(0.24, 0.32, 0.46), 110)
	_mute_btn.pressed.connect(_toggle_mute)
	top_bar.add_child(_mute_btn)

	var setup_btn := _make_pill_button("TV Setup", Color(0.20, 0.52, 0.82), 112)
	setup_btn.pressed.connect(_toggle_setup_modal)
	top_bar.add_child(setup_btn)

	# Kid Profile & Customization Strip
	var custom_bar := HBoxContainer.new()
	custom_bar.add_theme_constant_override("separation", 10)
	root_vbox.add_child(custom_bar)

	_stats_label = Label.new()
	_stats_label.text = "★ %d Stars   •   %d Games Played" % [GameState.total_stars, GameState.games_played]
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_label.add_theme_font_size_override("font_size", 16)
	_stats_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	custom_bar.add_child(_stats_label)

	_color_btn = _make_pill_button("P1 Color: %s" % GameState.KID_COLORS[GameState.player_color_idx[0]]["name"], Color(0.24, 0.34, 0.56), 145)
	_color_btn.pressed.connect(_cycle_p1_color)
	custom_bar.add_child(_color_btn)

	_hat_btn = _make_pill_button("AR Hat: %s" % GameState.get_player_hat(0).capitalize(), Color(0.38, 0.26, 0.56), 145)
	_hat_btn.pressed.connect(_cycle_p1_hat)
	custom_bar.add_child(_hat_btn)

	_filter_btn = _make_pill_button("Filter: %s" % GameState.camera_filter.capitalize(), Color(0.22, 0.44, 0.50), 130)
	_filter_btn.pressed.connect(_cycle_filter)
	custom_bar.add_child(_filter_btn)

	_demo_btn = _make_pill_button("Demo Bot: %s" % ("ON" if MotionBridge.demo_mode else "OFF"), Color(0.34, 0.34, 0.44), 135)
	_demo_btn.pressed.connect(_toggle_demo)
	custom_bar.add_child(_demo_btn)

	_all_hover_buttons = [_player_btn, _mirror_btn, _trophy_btn, _mute_btn, setup_btn, _color_btn, _hat_btn, _filter_btn, _demo_btn]

	# 5-Game Grid (3 columns x 2 rows)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	root_vbox.add_child(grid)

	for i in range(GAME_ORDER.size()):
		var gid: String = GAME_ORDER[i]
		var card := _create_game_card(gid)
		grid.add_child(card)
		_cards[gid] = card
		if i == 0:
			card.grab_focus()

	var footer := Label.new()
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.text = "D-Pad / Arrows + Enter  •  Mouse Click  •  Hold Hand Over Card (1.2s)"
	footer.add_theme_font_size_override("font_size", 15)
	footer.add_theme_color_override("font_color", Color(0.68, 0.76, 0.92))
	root_vbox.add_child(footer)

	_build_setup_modal()
	_build_trophy_modal()


func _make_pill_button(text_val: String, bg: Color, min_w: int = 120) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.custom_minimum_size = Vector2(min_w, 42)
	btn.add_theme_font_size_override("font_size", 14)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	btn.add_theme_stylebox_override("normal", sb)
	var sb_focus := sb.duplicate()
	sb_focus.border_color = Color.WHITE
	sb_focus.set_border_width_all(2)
	btn.add_theme_stylebox_override("focus", sb_focus)
	btn.add_theme_stylebox_override("hover", sb_focus)
	return btn


func _create_game_card(game_id: String) -> Button:
	var meta: Dictionary = GameState.GAME_META[game_id]
	var accent: Color = meta["accent"]

	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(300, 210)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.13, 0.26, 0.86)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.60)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(22)
	sb.set_content_margin_all(20)
	btn.add_theme_stylebox_override("normal", sb)

	var sb_hover := sb.duplicate()
	sb_hover.bg_color = Color(0.16, 0.19, 0.36, 0.94)
	sb_hover.border_color = accent
	sb_hover.set_border_width_all(5)
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("focus", sb_hover)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 8)
	btn.add_child(vbox)

	var badge := Label.new()
	badge.text = meta["badge"]
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", accent)
	vbox.add_child(badge)

	var title := Label.new()
	title.text = meta["title"]
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(title)

	var desc := Label.new()
	desc.text = meta["subtitle"]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 15)
	desc.add_theme_color_override("font_color", Color(0.78, 0.84, 0.96))
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(desc)

	var best := Label.new()
	best.text = "Best Score: %d" % GameState.get_high_score(game_id)
	best.add_theme_font_size_override("font_size", 17)
	best.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	vbox.add_child(best)

	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("select")
		GameState.launch_game(game_id)
	)
	return btn


func _build_setup_modal() -> void:
	_setup_modal = _make_modal(760, 410, Color(0.32, 0.82, 1.0))
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_setup_modal.add_child(vbox)

	var h := Label.new()
	h.text = "Camera & Google TV Setup"
	h.add_theme_font_size_override("font_size", 28)
	h.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(h)

	_setup_ip_label = Label.new()
	_setup_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_setup_ip_label.add_theme_font_size_override("font_size", 17)
	_setup_ip_label.add_theme_color_override("font_color", Color(0.80, 0.88, 1.0))
	vbox.add_child(_setup_ip_label)

	var close_btn := _make_pill_button("Close", Color(0.24, 0.62, 0.95), 140)
	close_btn.pressed.connect(func() -> void:
		_setup_modal.visible = false
		_cards[GAME_ORDER[0]].grab_focus()
	)
	vbox.add_child(close_btn)


func _build_trophy_modal() -> void:
	_trophy_modal = _make_modal(660, 420, Color(1.0, 0.82, 0.24))
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_trophy_modal.add_child(vbox)

	var h := Label.new()
	h.text = "Family Trophy Shelf"
	h.add_theme_font_size_override("font_size", 28)
	h.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	vbox.add_child(h)

	_trophy_list_label = Label.new()
	_trophy_list_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trophy_list_label.add_theme_font_size_override("font_size", 18)
	_trophy_list_label.add_theme_color_override("font_color", Color.WHITE)
	_trophy_list_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_trophy_list_label)

	var close_btn := _make_pill_button("Close", Color(0.24, 0.62, 0.95), 140)
	close_btn.pressed.connect(func() -> void:
		_trophy_modal.visible = false
		_cards[GAME_ORDER[0]].grab_focus()
	)
	vbox.add_child(close_btn)


func _make_modal(w: int, h: int, border: Color) -> PanelContainer:
	var modal := PanelContainer.new()
	modal.visible = false
	modal.set_anchors_preset(Control.PRESET_CENTER)
	modal.custom_minimum_size = Vector2(w, h)
	modal.offset_left = -w / 2.0
	modal.offset_right = w / 2.0
	modal.offset_top = -h / 2.0
	modal.offset_bottom = h / 2.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.21, 0.98)
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(24)
	sb.set_content_margin_all(28)
	modal.add_theme_stylebox_override("panel", sb)
	add_child(modal)
	return modal


func _toggle_setup_modal() -> void:
	AudioManager.play_sfx("select")
	_trophy_modal.visible = false
	_setup_modal.visible = not _setup_modal.visible
	if _setup_modal.visible:
		var ips := GameState.get_lan_ips()
		var ip_str := ips[0] if not ips.is_empty() else "127.0.0.1"
		_setup_ip_label.text = (
			"1. Plug a USB webcam into your Linux laptop/mini-PC.\n\n"
			+ "2. For HDMI-to-TV (same machine), run:\n"
			+ "   python3 vision/vision_bridge.py\n\n"
			+ "3. For Google TV over Wi-Fi/LAN (with live kids-on-TV video!):\n"
			+ "   python3 vision/vision_bridge.py --host %s --port %d --video-port %d --no-preview\n\n" % [ip_str, GameState.udp_port, GameState.video_port]
			+ "Detected Local IPs: %s" % (", ".join(ips) if not ips.is_empty() else "localhost only")
		)


func _toggle_trophy_modal() -> void:
	AudioManager.play_sfx("select")
	_setup_modal.visible = false
	_trophy_modal.visible = not _trophy_modal.visible
	if _trophy_modal.visible:
		var lines := PackedStringArray()
		for tid in GameState.TROPHY_META.keys():
			var m: Dictionary = GameState.TROPHY_META[tid]
			var got := bool(GameState.trophies.get(tid, false))
			lines.append("%s  %s — %s" % ["★" if got else "☆", m["title"], m["desc"]])
		_trophy_list_label.text = "\n".join(lines)


func _toggle_players() -> void:
	GameState.player_count = 2 if GameState.player_count == 1 else 1
	GameState.save_data()
	_player_btn.text = "%dP" % GameState.player_count
	AudioManager.play_sfx("select")


func _toggle_mirror() -> void:
	GameState.show_camera_feed = not GameState.show_camera_feed
	GameState.save_data()
	_mirror_btn.text = "TV Mirror: %s" % ("ON" if GameState.show_camera_feed else "OFF")
	AudioManager.play_sfx("select")


func _toggle_mute() -> void:
	AudioManager.muted = not AudioManager.muted
	_mute_btn.text = "Sound: %s" % ("OFF" if AudioManager.muted else "ON")
	if not AudioManager.muted:
		AudioManager.play_sfx("select")


func _cycle_p1_color() -> void:
	GameState.player_color_idx[0] = (GameState.player_color_idx[0] + 1) % GameState.KID_COLORS.size()
	GameState.save_data()
	_color_btn.text = "P1 Color: %s" % GameState.KID_COLORS[GameState.player_color_idx[0]]["name"]
	AudioManager.play_sfx("select")


func _cycle_p1_hat() -> void:
	GameState.player_hat_idx[0] = (GameState.player_hat_idx[0] + 1) % GameState.AR_HATS.size()
	GameState.save_data()
	_hat_btn.text = "AR Hat: %s" % GameState.get_player_hat(0).capitalize()
	AudioManager.play_sfx("select")


func _cycle_filter() -> void:
	var idx := GameState.CAMERA_FILTERS.find(GameState.camera_filter)
	GameState.camera_filter = GameState.CAMERA_FILTERS[(idx + 1) % GameState.CAMERA_FILTERS.size()]
	GameState.save_data()
	_filter_btn.text = "Filter: %s" % GameState.camera_filter.capitalize()
	AudioManager.play_sfx("select")


func _toggle_demo() -> void:
	MotionBridge.demo_mode = not MotionBridge.demo_mode
	_demo_btn.text = "Demo Bot: %s" % ("ON" if MotionBridge.demo_mode else "OFF")
	AudioManager.play_sfx("select")


func _on_camera_status_changed(connected: bool) -> void:
	if connected:
		_cam_pill_label.text = "CAM LIVE (%dP)" % MotionBridge.get_player_count_detected()
		_cam_pill_style.bg_color = Color(0.12, 0.56, 0.34)
	else:
		_cam_pill_label.text = "MOUSE / PAD"
		_cam_pill_style.bg_color = Color(0.55, 0.38, 0.14)


func _process(delta: float) -> void:
	_bg_time += delta
	_update_hand_hover(delta)
	queue_redraw()


func _update_hand_hover(delta: float) -> void:
	if not MotionBridge.camera_connected:
		_hover_target = null
		_hover_progress = 0.0
		return

	var vp_size := get_viewport_rect().size
	var hands := MotionBridge.get_hand_pointers(vp_size)
	var candidates: Array[Button] = []
	if _setup_modal.visible or _trophy_modal.visible:
		var active_modal := _setup_modal if _setup_modal.visible else _trophy_modal
		for child in active_modal.find_children("*", "Button", true, false):
			if child is Button and child.visible:
				candidates.append(child as Button)
	else:
		for gid in GAME_ORDER:
			candidates.append(_cards[gid])
		for b in _all_hover_buttons:
			candidates.append(b)

	var hit_btn: Button = null
	for btn in candidates:
		var rect := btn.get_global_rect()
		for h in hands:
			if rect.has_point(h["pos"]):
				hit_btn = btn
				break
		if hit_btn != null:
			break

	if hit_btn == null:
		_hover_target = null
		_hover_progress = maxf(0.0, _hover_progress - delta * 2.5)
		return

	if hit_btn != _hover_target:
		_hover_target = hit_btn
		_hover_progress = 0.0
		AudioManager.play_sfx("hover")
	else:
		_hover_progress += delta / HOVER_LAUNCH_TIME
		if _hover_progress >= 1.0:
			_hover_progress = 0.0
			_hover_target = null
			hit_btn.pressed.emit()


func _draw() -> void:
	var vp := get_viewport_rect().size
	BackdropHelper.draw_backdrop(self, vp, Color(0.06, 0.08, 0.17), 0.52)

	for orb in _orbs:
		var ox: float = fmod(float(orb["x"]) + _bg_time * float(orb["speed"]), 1.15) - 0.075
		var oy: float = float(orb["y"]) + sin(_bg_time * 0.8 + float(orb["phase"])) * 0.04
		draw_circle(Vector2(ox * vp.x, oy * vp.y), orb["r"], orb["color"])

	BackdropHelper.draw_player_halos(self, vp)

	var hands := MotionBridge.get_hand_pointers(vp)
	for h in hands:
		var pos: Vector2 = h["pos"]
		var col: Color = PLAYER_COLORS[int(h["player_id"]) % PLAYER_COLORS.size()]
		draw_circle(pos, 14, Color(col.r, col.g, col.b, 0.35))
		draw_circle(pos, 8, col)
		if _hover_progress > 0.02 and MotionBridge.camera_connected:
			draw_arc(pos, 26, -PI / 2.0, -PI / 2.0 + TAU * _hover_progress, 28, Color.WHITE, 5.0)
