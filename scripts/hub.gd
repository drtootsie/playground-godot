extends Control

const BackdropHelper := preload("res://scripts/ui/camera_backdrop.gd")
const GAME_ORDER := ["fruit_slice", "keepy_uppy", "star_catcher", "floor_is_lava", "pup_rescue", "freeze_dance"]
const HOVER_LAUNCH_TIME := 0.95

var _cards: Dictionary = {}
var _cam_pill_label: Label
var _cam_pill_style: StyleBoxFlat
var _player_btn: Button
var _trophy_btn: Button
var _settings_btn: Button
var _settings_modal: PanelContainer
var _trophy_modal: PanelContainer
var _trophy_list_label: Label
var _setup_ip_label: Label
var _mirror_btn: Button
var _hat_btn: Button
var _color_btn: Button
var _filter_btn: Button
var _mute_btn: Button
var _demo_btn: Button

var _bg_time: float = 0.0
var _orbs: Array[Dictionary] = []
var _hover_target: Button = null
var _hover_progress: float = 0.0
var _header_buttons: Array[Button] = []
var _settings_buttons: Array[Button] = []
var _trophy_close_btn: Button = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_init_orbs()
	_build_ui()
	MotionBridge.camera_status_changed.connect(_on_camera_status_changed)
	_on_camera_status_changed(MotionBridge.camera_connected)
	AudioManager.play_sfx("select", 1.1)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_close_modals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close_modals()


func _close_modals() -> void:
	if _settings_modal.visible or _trophy_modal.visible:
		_settings_modal.visible = false
		_trophy_modal.visible = false
		_cards[GAME_ORDER[0]].grab_focus()


func _init_orbs() -> void:
	var colors := [
		Color(0.22, 0.72, 1.0, 0.12),
		Color(1.0, 0.42, 0.55, 0.10),
		Color(1.0, 0.82, 0.25, 0.10),
		Color(0.45, 0.92, 0.65, 0.10),
	]
	for i in range(6):
		_orbs.append({
			"x": randf(),
			"y": randf(),
			"r": randf_range(44.0, 110.0),
			"speed": randf_range(0.012, 0.032),
			"phase": randf_range(0.0, TAU),
			"color": colors[i % colors.size()],
		})


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 22)
	margin.add_child(root_vbox)

	# Sleek Console Header
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root_vbox.add_child(top_bar)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_box)

	var title := Label.new()
	title.text = "PLAYGROUND"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color.WHITE)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "★ %d Stars   •   %d Games Played   •   Hat: %s" % [
		GameState.total_stars,
		GameState.games_played,
		GameState.get_player_hat(0).capitalize(),
	]
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color(0.78, 0.86, 1.0))
	title_box.add_child(subtitle)

	var cam_panel := PanelContainer.new()
	_cam_pill_style = StyleBoxFlat.new()
	_cam_pill_style.bg_color = Color(0.22, 0.24, 0.38)
	_cam_pill_style.set_corner_radius_all(22)
	_cam_pill_style.set_content_margin_all(10)
	_cam_pill_style.content_margin_left = 18
	_cam_pill_style.content_margin_right = 18
	cam_panel.add_theme_stylebox_override("panel", _cam_pill_style)
	top_bar.add_child(cam_panel)

	_cam_pill_label = Label.new()
	_cam_pill_label.text = "MOUSE / PAD"
	_cam_pill_label.add_theme_font_size_override("font_size", 15)
	_cam_pill_label.add_theme_color_override("font_color", Color.WHITE)
	cam_panel.add_child(_cam_pill_label)

	_player_btn = _make_pill_button("%dP Mode" % GameState.player_count, Color(0.28, 0.32, 0.58), 110)
	_player_btn.pressed.connect(_toggle_players)
	top_bar.add_child(_player_btn)

	_trophy_btn = _make_pill_button("★ %d/%d" % [GameState.get_trophy_count(), GameState.TROPHY_META.size()], Color(0.62, 0.44, 0.14), 108)
	_trophy_btn.pressed.connect(_toggle_trophy_modal)
	top_bar.add_child(_trophy_btn)

	_settings_btn = _make_pill_button("Settings & TV", Color(0.20, 0.52, 0.86), 148)
	_settings_btn.pressed.connect(_toggle_settings_modal)
	top_bar.add_child(_settings_btn)

	_header_buttons = [_player_btn, _trophy_btn, _settings_btn]

	# Spacious 5-Game Grid (3 columns x 2 rows)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 24)
	root_vbox.add_child(grid)

	for i in range(GAME_ORDER.size()):
		var gid: String = GAME_ORDER[i]
		var card := _create_game_card(gid)
		grid.add_child(card)
		_cards[gid] = card
		if i == 0:
			card.call_deferred("grab_focus")

	var footer := Label.new()
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.text = "Hold your hand over any game (1s) to play  •  TV Remote D-Pad + Select also works"
	footer.add_theme_font_size_override("font_size", 15)
	footer.add_theme_color_override("font_color", Color(0.72, 0.80, 0.96))
	root_vbox.add_child(footer)

	_build_settings_modal()
	_build_trophy_modal()

	var cursor_layer := Control.new()
	cursor_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	cursor_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor_layer.z_index = 20
	cursor_layer.draw.connect(func() -> void: _draw_cursors(cursor_layer))
	add_child(cursor_layer)
	set_meta("cursor_layer", cursor_layer)


func _make_pill_button(text_val: String, bg: Color, min_w: int = 120) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.custom_minimum_size = Vector2(min_w, 44)
	btn.add_theme_font_size_override("font_size", 15)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	btn.add_theme_stylebox_override("normal", sb)
	var sb_focus := sb.duplicate()
	sb_focus.border_color = Color.WHITE
	sb_focus.set_border_width_all(3)
	btn.add_theme_stylebox_override("focus", sb_focus)
	btn.add_theme_stylebox_override("hover", sb_focus)
	return btn


func _create_game_card(game_id: String) -> Button:
	var meta: Dictionary = GameState.GAME_META[game_id]
	var accent: Color = meta["accent"]

	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(310, 225)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.14, 0.27, 0.84)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.65)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(26)
	sb.set_content_margin_all(22)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 6)
	btn.add_theme_stylebox_override("normal", sb)

	var sb_hover := sb.duplicate()
	sb_hover.bg_color = Color(0.16, 0.20, 0.38, 0.94)
	sb_hover.border_color = Color.WHITE
	sb_hover.set_border_width_all(5)
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("focus", sb_hover)

	var m_box := MarginContainer.new()
	m_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	m_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_box.add_theme_constant_override("margin_left", 22)
	m_box.add_theme_constant_override("margin_right", 22)
	m_box.add_theme_constant_override("margin_top", 18)
	m_box.add_theme_constant_override("margin_bottom", 18)
	btn.add_child(m_box)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	m_box.add_child(vbox)

	var badge_row := HBoxContainer.new()
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(badge_row)

	var badge := Label.new()
	badge.text = meta["badge"]
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", accent)
	badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge_row.add_child(badge)

	var best := Label.new()
	best.text = "BEST %d" % GameState.get_high_score(game_id)
	best.add_theme_font_size_override("font_size", 14)
	best.add_theme_color_override("font_color", Color(1.0, 0.86, 0.32))
	badge_row.add_child(best)

	var art_box := Control.new()
	art_box.custom_minimum_size = Vector2(0, 74)
	art_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_box.draw.connect(func() -> void: _draw_single_card_art(art_box, game_id))
	vbox.add_child(art_box)

	var title := Label.new()
	title.text = meta["title"]
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(title)

	var desc := Label.new()
	desc.text = meta["subtitle"]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 15)
	desc.add_theme_color_override("font_color", Color(0.80, 0.86, 0.98))
	vbox.add_child(desc)

	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("select")
		GameState.launch_game(game_id)
	)
	return btn


func _build_settings_modal() -> void:
	_settings_modal = _make_modal(760, 440, Color(0.32, 0.82, 1.0))
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_settings_modal.add_child(vbox)

	var h := Label.new()
	h.text = "Playground Settings & TV Setup"
	h.add_theme_font_size_override("font_size", 28)
	h.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(h)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	vbox.add_child(grid)

	_mirror_btn = _make_pill_button("TV Mirror: %s" % ("ON" if GameState.show_camera_feed else "OFF"), Color(0.22, 0.44, 0.68), 210)
	_mirror_btn.pressed.connect(_toggle_mirror)
	grid.add_child(_mirror_btn)

	_color_btn = _make_pill_button("P1 Color: %s" % GameState.KID_COLORS[GameState.player_color_idx[0]]["name"], Color(0.24, 0.34, 0.58), 210)
	_color_btn.pressed.connect(_cycle_p1_color)
	grid.add_child(_color_btn)

	_hat_btn = _make_pill_button("AR Hat: %s" % GameState.get_player_hat(0).capitalize(), Color(0.42, 0.28, 0.62), 210)
	_hat_btn.pressed.connect(_cycle_p1_hat)
	grid.add_child(_hat_btn)

	_filter_btn = _make_pill_button("Filter: %s" % GameState.camera_filter.capitalize(), Color(0.20, 0.46, 0.52), 210)
	_filter_btn.pressed.connect(_cycle_filter)
	grid.add_child(_filter_btn)

	_mute_btn = _make_pill_button("Sound: %s" % ("OFF" if AudioManager.muted else "ON"), Color(0.26, 0.34, 0.48), 210)
	_mute_btn.pressed.connect(_toggle_mute)
	grid.add_child(_mute_btn)

	_demo_btn = _make_pill_button("Demo Bot: %s" % ("ON" if MotionBridge.demo_mode else "OFF"), Color(0.36, 0.34, 0.48), 210)
	_demo_btn.pressed.connect(_toggle_demo)
	grid.add_child(_demo_btn)

	_setup_ip_label = Label.new()
	_setup_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_setup_ip_label.add_theme_font_size_override("font_size", 15)
	_setup_ip_label.add_theme_color_override("font_color", Color(0.78, 0.86, 0.98))
	_setup_ip_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_setup_ip_label)

	var close_btn := _make_pill_button("Close", Color(0.24, 0.62, 0.95), 160)
	close_btn.pressed.connect(_close_modals)
	vbox.add_child(close_btn)
	_settings_buttons = [_mirror_btn, _color_btn, _hat_btn, _filter_btn, _mute_btn, _demo_btn, close_btn]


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

	_trophy_close_btn = _make_pill_button("Close", Color(0.24, 0.62, 0.95), 160)
	_trophy_close_btn.pressed.connect(_close_modals)
	vbox.add_child(_trophy_close_btn)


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


func _toggle_settings_modal() -> void:
	AudioManager.play_sfx("select")
	_trophy_modal.visible = false
	_settings_modal.visible = not _settings_modal.visible
	if _settings_modal.visible:
		var ips := GameState.get_lan_ips()
		var ip_str := ips[0] if not ips.is_empty() else "127.0.0.1"
		_setup_ip_label.text = "Laptop Webcam Stream Command:\npython3 vision/vision_bridge.py --host %s --no-preview\nLocal IPs: %s" % [ip_str, ", ".join(ips)]
		_mirror_btn.grab_focus()


func _toggle_trophy_modal() -> void:
	AudioManager.play_sfx("select")
	_settings_modal.visible = false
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
	_player_btn.text = "%dP Mode" % GameState.player_count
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
		_cam_pill_label.text = "CAM LIVE (%dP • %dHz)" % [MotionBridge.get_player_count_detected(), MotionBridge.pose_hz]
		_cam_pill_style.bg_color = Color(0.12, 0.56, 0.34)
	else:
		_cam_pill_label.text = "MOUSE / PAD"
		_cam_pill_style.bg_color = Color(0.55, 0.38, 0.14)


func _process(delta: float) -> void:
	_bg_time += delta
	if MotionBridge.camera_connected:
		_cam_pill_label.text = "CAM LIVE (%dP • %dHz)" % [MotionBridge.get_player_count_detected(), MotionBridge.pose_hz]
	_update_hand_hover(delta)
	queue_redraw()
	var cl: Variant = get_meta("cursor_layer", null)
	if cl is Control:
		(cl as Control).queue_redraw()


func _update_hand_hover(delta: float) -> void:
	if not MotionBridge.camera_connected:
		_hover_target = null
		_hover_progress = 0.0
		return

	var vp_size := get_viewport_rect().size
	var hands := MotionBridge.get_hand_pointers(vp_size)
	var candidates: Array[Button] = []
	if _settings_modal.visible:
		candidates = _settings_buttons
	elif _trophy_modal.visible and _trophy_close_btn != null:
		candidates = [_trophy_close_btn]
	else:
		for gid in GAME_ORDER:
			candidates.append(_cards[gid])
		for b in _header_buttons:
			candidates.append(b)

	var hit_btn: Button = null
	for btn in candidates:
		var rect: Rect2 = btn.get_global_rect().grow(16.0)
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
		hit_btn.grab_focus()
		AudioManager.play_sfx("hover")
	else:
		_hover_progress += delta / HOVER_LAUNCH_TIME
		if _hover_progress >= 1.0:
			_hover_progress = 0.0
			_hover_target = null
			hit_btn.pressed.emit()


func _draw() -> void:
	var vp := get_viewport_rect().size
	BackdropHelper.draw_backdrop(self, vp, Color(0.05, 0.07, 0.16), 0.56)

	for orb in _orbs:
		var ox: float = fmod(float(orb["x"]) + _bg_time * float(orb["speed"]), 1.15) - 0.075
		var oy: float = float(orb["y"]) + sin(_bg_time * 0.8 + float(orb["phase"])) * 0.04
		draw_circle(Vector2(ox * vp.x, oy * vp.y), orb["r"], orb["color"])

	BackdropHelper.draw_player_halos(self, vp)


func _draw_cursors(ci: Control) -> void:
	var vp := get_viewport_rect().size
	for h in MotionBridge.get_hand_pointers(vp):
		var pos: Vector2 = h["pos"]
		var col: Color = GameState.get_player_color(int(h["player_id"]))
		ci.draw_circle(pos, 15.0, Color(col.r, col.g, col.b, 0.38))
		ci.draw_circle(pos, 8.0, col)
		if _hover_progress > 0.02 and MotionBridge.camera_connected:
			ci.draw_arc(pos, 26.0, -PI / 2.0, -PI / 2.0 + TAU * _hover_progress, 28, Color.WHITE, 5.0)


func _draw_single_card_art(ci: Control, game_id: String) -> void:
	var c := Vector2(36, 40)
	match game_id:
		"fruit_slice":
			ci.draw_circle(c, 26, Color(0.22, 0.78, 0.38))
			ci.draw_circle(c, 20, Color(0.96, 0.25, 0.34))
			ci.draw_line(c + Vector2(-28, 18), c + Vector2(30, -22), Color(0.32, 0.90, 1.0), 4.0, true)
		"keepy_uppy":
			ci.draw_circle(c + Vector2(18, 6), 18, Color(0.96, 0.45, 0.85, 0.90))
			ci.draw_circle(c, 24, Color(0.28, 0.82, 1.0))
			ci.draw_circle(c + Vector2(-7, -7), 6, Color(1, 1, 1, 0.45))
		"star_catcher":
			_draw_star_on(ci, c, 26, 11, Color(1.0, 0.84, 0.22))
			ci.draw_circle(c + Vector2(28, -14), 5, Color(0.42, 0.95, 1.0))
		"floor_is_lava":
			ci.draw_rect(Rect2(c + Vector2(-32, 8), Vector2(64, 16)), Color(1.0, 0.32, 0.12))
			ci.draw_rect(Rect2(c + Vector2(-22, -8), Vector2(44, 14)), Color(0.45, 0.88, 0.56))
		"pup_rescue":
			ci.draw_circle(c, 24, Color(0.22, 0.56, 0.96))
			ci.draw_circle(c + Vector2(0, 4), 9, Color.WHITE)
			ci.draw_circle(c + Vector2(-10, -8), 4.5, Color.WHITE)
			ci.draw_circle(c + Vector2(0, -12), 4.5, Color.WHITE)
			ci.draw_circle(c + Vector2(10, -8), 4.5, Color.WHITE)
		"freeze_dance":
			ci.draw_rect(Rect2(c + Vector2(-14, -26), Vector2(28, 56)), Color(0.14, 0.16, 0.28))
			ci.draw_circle(c + Vector2(0, -14), 7.0, Color(1.0, 0.24, 0.24))
			ci.draw_circle(c + Vector2(0, 2), 7.0, Color(1.0, 0.84, 0.20))
			ci.draw_circle(c + Vector2(0, 18), 7.0, Color(0.28, 0.94, 0.52))


func _draw_star_on(ci: Control, center: Vector2, outer_r: float, inner_r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var angle := -PI / 2.0 + float(i) * PI / 5.0
		var rad := outer_r if i % 2 == 0 else inner_r
		pts.append(center + Vector2(cos(angle), sin(angle)) * rad)
	ci.draw_colored_polygon(pts, col)
