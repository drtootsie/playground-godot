extends Control

const GAME_ORDER := ["fruit_slice", "keepy_uppy", "star_catcher"]
const HOVER_LAUNCH_TIME := 1.15
const PLAYER_COLORS := [Color(0.28, 0.86, 1.0), Color(0.96, 0.45, 0.85)]

var _cards: Dictionary = {}
var _cam_pill_label: Label
var _cam_pill_style: StyleBoxFlat
var _player_btn: Button
var _setup_modal: PanelContainer
var _setup_ip_label: Label
var _bg_time: float = 0.0
var _orbs: Array[Dictionary] = []

var _hover_game_id: String = ""
var _hover_progress: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_init_orbs()
	_build_ui()
	MotionBridge.camera_status_changed.connect(_on_camera_status_changed)
	_on_camera_status_changed(MotionBridge.camera_connected)
	AudioManager.play_sfx("select", 1.1)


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
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 32)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 28)
	margin.add_child(root_vbox)

	# Top bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	root_vbox.add_child(top_bar)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_box)

	var title := Label.new()
	title.text = "LIVING ROOM PLAYGROUND"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color.WHITE)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Wave your hand over a game—or use your remote / mouse—to jump right in!"
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", Color(0.75, 0.82, 0.96))
	title_box.add_child(subtitle)

	# Camera status pill
	var cam_panel := PanelContainer.new()
	_cam_pill_style = StyleBoxFlat.new()
	_cam_pill_style.bg_color = Color(0.22, 0.24, 0.38)
	_cam_pill_style.set_corner_radius_all(20)
	_cam_pill_style.set_content_margin_all(10)
	_cam_pill_style.content_margin_left = 18
	_cam_pill_style.content_margin_right = 18
	cam_panel.add_theme_stylebox_override("panel", _cam_pill_style)
	top_bar.add_child(cam_panel)

	_cam_pill_label = Label.new()
	_cam_pill_label.text = "MOUSE / PAD MODE"
	_cam_pill_label.add_theme_font_size_override("font_size", 16)
	_cam_pill_label.add_theme_color_override("font_color", Color.WHITE)
	cam_panel.add_child(_cam_pill_label)

	# 1P / 2P Toggle
	_player_btn = _make_pill_button("%d PLAYER%s" % [GameState.player_count, "S" if GameState.player_count > 1 else ""], Color(0.26, 0.30, 0.54))
	_player_btn.pressed.connect(_toggle_players)
	top_bar.add_child(_player_btn)

	# Camera Setup / Google TV IP button
	var setup_btn := _make_pill_button("Camera & TV Setup", Color(0.20, 0.52, 0.82))
	setup_btn.pressed.connect(_toggle_setup_modal)
	top_bar.add_child(setup_btn)

	# Game Cards Grid
	var cards_row := HBoxContainer.new()
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_row.add_theme_constant_override("separation", 28)
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(cards_row)

	for i in range(GAME_ORDER.size()):
		var gid: String = GAME_ORDER[i]
		var card := _create_game_card(gid)
		cards_row.add_child(card)
		_cards[gid] = card
		if i == 0:
			card.grab_focus()

	# Footer hint
	var footer := Label.new()
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.text = "D-Pad / Arrows + Enter  •  Mouse Click  •  Hold Hand Over Card (1.2s)"
	footer.add_theme_font_size_override("font_size", 16)
	footer.add_theme_color_override("font_color", Color(0.62, 0.70, 0.88))
	root_vbox.add_child(footer)

	_build_setup_modal()


func _make_pill_button(text_val: String, bg: Color) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.custom_minimum_size = Vector2(150, 46)
	btn.add_theme_font_size_override("font_size", 16)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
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
	btn.custom_minimum_size = Vector2(320, 380)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.14, 0.28, 0.94)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(28)
	sb.set_content_margin_all(28)
	btn.add_theme_stylebox_override("normal", sb)

	var sb_hover := sb.duplicate()
	sb_hover.bg_color = Color(0.16, 0.19, 0.36, 0.98)
	sb_hover.border_color = accent
	sb_hover.set_border_width_all(5)
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("focus", sb_hover)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 14)
	btn.add_child(vbox)

	var badge := Label.new()
	badge.text = meta["badge"]
	badge.add_theme_font_size_override("font_size", 15)
	badge.add_theme_color_override("font_color", accent)
	vbox.add_child(badge)

	var spacer_top := Control.new()
	spacer_top.custom_minimum_size = Vector2(0, 72)
	spacer_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spacer_top)

	var title := Label.new()
	title.text = meta["title"]
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(title)

	var desc := Label.new()
	desc.text = meta["subtitle"]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 18)
	desc.add_theme_color_override("font_color", Color(0.76, 0.82, 0.96))
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(desc)

	var best := Label.new()
	best.text = "Best Score: %d" % GameState.get_high_score(game_id)
	best.add_theme_font_size_override("font_size", 20)
	best.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	vbox.add_child(best)

	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("select")
		GameState.launch_game(game_id)
	)
	return btn


func _build_setup_modal() -> void:
	_setup_modal = PanelContainer.new()
	_setup_modal.visible = false
	_setup_modal.set_anchors_preset(Control.PRESET_CENTER)
	_setup_modal.custom_minimum_size = Vector2(760, 400)
	_setup_modal.offset_left = -380
	_setup_modal.offset_right = 380
	_setup_modal.offset_top = -200
	_setup_modal.offset_bottom = 200

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.22, 0.98)
	sb.border_color = Color(0.32, 0.82, 1.0)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(24)
	sb.set_content_margin_all(28)
	_setup_modal.add_theme_stylebox_override("panel", sb)
	add_child(_setup_modal)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_setup_modal.add_child(vbox)

	var h := Label.new()
	h.text = "Camera & Google TV Setup"
	h.add_theme_font_size_override("font_size", 30)
	h.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(h)

	_setup_ip_label = Label.new()
	_setup_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_setup_ip_label.add_theme_font_size_override("font_size", 18)
	_setup_ip_label.add_theme_color_override("font_color", Color(0.80, 0.88, 1.0))
	vbox.add_child(_setup_ip_label)

	var close_btn := _make_pill_button("Close", Color(0.24, 0.62, 0.95))
	close_btn.pressed.connect(func() -> void:
		_setup_modal.visible = false
		_cards[GAME_ORDER[0]].grab_focus()
	)
	vbox.add_child(close_btn)


func _toggle_setup_modal() -> void:
	AudioManager.play_sfx("select")
	_setup_modal.visible = not _setup_modal.visible
	if _setup_modal.visible:
		var ips := GameState.get_lan_ips()
		var ip_str := ips[0] if not ips.is_empty() else "127.0.0.1"
		_setup_ip_label.text = (
			"1. Plug a standard USB webcam into your Linux laptop/mini-PC.\n\n"
			+ "2. For HDMI-to-TV (same machine), run:\n"
			+ "   python3 vision/vision_bridge.py\n\n"
			+ "3. For Google TV over Wi-Fi/LAN, run on your laptop:\n"
			+ "   python3 vision/vision_bridge.py --host %s --port %d --no-preview\n\n" % [ip_str, GameState.udp_port]
			+ "Detected Local IPs: %s\n" % (", ".join(ips) if not ips.is_empty() else "localhost only")
			+ "Wave in front of the camera—your glowing skeleton will appear on screen!"
		)


func _toggle_players() -> void:
	GameState.player_count = 2 if GameState.player_count == 1 else 1
	GameState.save_data()
	_player_btn.text = "%d PLAYER%s" % [GameState.player_count, "S" if GameState.player_count > 1 else ""]
	AudioManager.play_sfx("select")


func _on_camera_status_changed(connected: bool) -> void:
	if connected:
		_cam_pill_label.text = "CAMERA LIVE (%dP)" % MotionBridge.get_player_count_detected()
		_cam_pill_style.bg_color = Color(0.12, 0.56, 0.34)
	else:
		_cam_pill_label.text = "MOUSE / PAD MODE"
		_cam_pill_style.bg_color = Color(0.55, 0.38, 0.14)


func _process(delta: float) -> void:
	_bg_time += delta
	_update_hand_hover(delta)
	queue_redraw()


func _update_hand_hover(delta: float) -> void:
	if _setup_modal.visible or not MotionBridge.camera_connected:
		_hover_game_id = ""
		_hover_progress = 0.0
		return

	var vp_size := get_viewport_rect().size
	var hands := MotionBridge.get_hand_pointers(vp_size)
	var hit_id := ""
	for gid in GAME_ORDER:
		var card: Button = _cards[gid]
		var rect := card.get_global_rect()
		for h in hands:
			if rect.has_point(h["pos"]):
				hit_id = gid
				break
		if hit_id != "":
			break

	if hit_id == "":
		_hover_game_id = ""
		_hover_progress = maxf(0.0, _hover_progress - delta * 2.0)
		return

	if hit_id != _hover_game_id:
		_hover_game_id = hit_id
		_hover_progress = 0.0
		AudioManager.play_sfx("hover")
	else:
		_hover_progress += delta / HOVER_LAUNCH_TIME
		if _hover_progress >= 1.0:
			_hover_progress = 0.0
			AudioManager.play_sfx("select")
			GameState.launch_game(_hover_game_id)


func _draw() -> void:
	var vp := get_viewport_rect().size
	# Deep gradient backdrop
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.06, 0.08, 0.17))

	for orb in _orbs:
		var ox: float = fmod(float(orb["x"]) + _bg_time * float(orb["speed"]), 1.15) - 0.075
		var oy: float = float(orb["y"]) + sin(_bg_time * 0.8 + float(orb["phase"])) * 0.04
		draw_circle(Vector2(ox * vp.x, oy * vp.y), orb["r"], orb["color"])

	# Draw cute geometric icons on each card's top area
	if _cards.has("fruit_slice"):
		var r: Rect2 = _cards["fruit_slice"].get_global_rect()
		var c := Vector2(r.position.x + 64, r.position.y + 82)
		draw_circle(c, 26, Color(1.0, 0.35, 0.32))
		draw_arc(c, 26, 0.2, PI - 0.2, 16, Color(0.30, 0.88, 0.45), 6.0)

	if _cards.has("keepy_uppy"):
		var r: Rect2 = _cards["keepy_uppy"].get_global_rect()
		var c := Vector2(r.position.x + 64, r.position.y + 82 + sin(_bg_time * 3.0) * 5.0)
		draw_circle(c, 26, Color(0.28, 0.82, 1.0))
		draw_circle(c + Vector2(-8, -8), 7, Color(1, 1, 1, 0.45))

	if _cards.has("star_catcher"):
		var r: Rect2 = _cards["star_catcher"].get_global_rect()
		var c := Vector2(r.position.x + 64, r.position.y + 82)
		_draw_star(c, 28, 12, Color(1.0, 0.84, 0.22))

	# Draw live player hand pointers + hover-to-launch ring
	var hands := MotionBridge.get_hand_pointers(vp)
	for h in hands:
		var pos: Vector2 = h["pos"]
		var col: Color = PLAYER_COLORS[int(h["player_id"]) % PLAYER_COLORS.size()]
		draw_circle(pos, 14, Color(col.r, col.g, col.b, 0.35))
		draw_circle(pos, 8, col)
		if _hover_progress > 0.02 and MotionBridge.camera_connected:
			draw_arc(pos, 26, -PI / 2.0, -PI / 2.0 + TAU * _hover_progress, 28, Color.WHITE, 5.0)


func _draw_star(center: Vector2, outer_r: float, inner_r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var angle := -PI / 2.0 + float(i) * PI / 5.0
		var rad := outer_r if i % 2 == 0 else inner_r
		pts.append(center + Vector2(cos(angle), sin(angle)) * rad)
	draw_colored_polygon(pts, col)
