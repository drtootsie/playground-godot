extends Control
class_name GameOverOverlay

signal play_again_requested
signal hub_requested

var _panel: PanelContainer
var _title_label: Label
var _score_label: Label
var _best_label: Label
var _badge_label: Label
var _again_btn: Button
var _hub_btn: Button
var _confetti: Array[Dictionary] = []
var _hover_btn: Button = null
var _hover_progress: float = 0.0


func _ready() -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.10, 0.78)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(540, 360)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.13, 0.26, 0.98)
	style.border_color = Color(0.35, 0.78, 1.0, 0.9)
	style.set_border_width_all(3)
	style.set_corner_radius_all(24)
	style.set_content_margin_all(32)
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	_panel.add_child(vbox)

	_badge_label = Label.new()
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_label.add_theme_font_size_override("font_size", 20)
	_badge_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25))
	vbox.add_child(_badge_label)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 42)
	_title_label.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(_title_label)

	_score_label = Label.new()
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.add_theme_font_size_override("font_size", 56)
	_score_label.add_theme_color_override("font_color", Color(0.35, 0.92, 0.70))
	vbox.add_child(_score_label)

	_best_label = Label.new()
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_best_label.add_theme_font_size_override("font_size", 22)
	_best_label.add_theme_color_override("font_color", Color(0.75, 0.82, 0.96))
	vbox.add_child(_best_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)

	_again_btn = _make_button("Play Again", Color(0.18, 0.65, 0.95))
	_again_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("select")
		play_again_requested.emit()
	)
	btn_row.add_child(_again_btn)

	_hub_btn = _make_button("Back to Hub", Color(0.32, 0.34, 0.52))
	_hub_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("select")
		hub_requested.emit()
	)
	btn_row.add_child(_hub_btn)


func _make_button(label_text: String, bg: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(200, 56)
	btn.add_theme_font_size_override("font_size", 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(14)
	btn.add_theme_stylebox_override("normal", sb)
	var sb_focus := sb.duplicate()
	sb_focus.border_color = Color.WHITE
	sb_focus.set_border_width_all(3)
	btn.add_theme_stylebox_override("focus", sb_focus)
	btn.add_theme_stylebox_override("hover", sb_focus)
	return btn


func show_results(title_text: String, score: int, best: int, is_new_best: bool, extra_line: String = "") -> void:
	_title_label.text = title_text
	_score_label.text = str(score)
	_best_label.text = "Best: %d%s" % [best, ("  •  " + extra_line) if extra_line != "" else ""]
	_badge_label.text = "★ NEW HIGH SCORE! ★" if is_new_best else "TIME'S UP! GREAT JOB!"
	visible = true
	_again_btn.grab_focus()
	_confetti.clear()
	if is_new_best:
		var vp := get_viewport_rect().size
		var colors := [Color(1, 0.85, 0.2), Color(0.28, 0.88, 1), Color(0.96, 0.45, 0.85), Color(0.42, 0.95, 0.48)]
		for i in range(48):
			var ang := randf_range(-PI * 0.85, -PI * 0.15)
			_confetti.append({
				"pos": Vector2(vp.x * 0.5, vp.y * 0.65),
				"vel": Vector2(cos(ang), sin(ang)) * randf_range(240.0, 620.0),
				"color": colors[i % colors.size()],
				"r": randf_range(5.0, 9.0),
				"life": 2.4,
			})


func _process(delta: float) -> void:
	if not visible:
		return
	for i in range(_confetti.size() - 1, -1, -1):
		var c: Dictionary = _confetti[i]
		c["life"] -= delta
		if c["life"] <= 0.0:
			_confetti.remove_at(i)
		else:
			c["vel"].y += 420.0 * delta
			c["pos"] += c["vel"] * delta

	if MotionBridge.camera_connected:
		var hands := MotionBridge.get_hand_pointers(get_viewport_rect().size)
		var hit_btn: Button = null
		for btn in [_again_btn, _hub_btn]:
			var rect: Rect2 = (btn as Button).get_global_rect()
			for h in hands:
				if rect.has_point(h["pos"]):
					hit_btn = btn
					break
			if hit_btn != null:
				break
		if hit_btn == null:
			_hover_btn = null
			_hover_progress = maxf(0.0, _hover_progress - delta * 2.5)
		elif hit_btn != _hover_btn:
			_hover_btn = hit_btn
			_hover_progress = 0.0
			AudioManager.play_sfx("hover")
		else:
			_hover_progress += delta / 1.1
			if _hover_progress >= 1.0:
				_hover_progress = 0.0
				_hover_btn = null
				hit_btn.pressed.emit()
	queue_redraw()


func _draw() -> void:
	for c in _confetti:
		var col: Color = c["color"]
		draw_circle(c["pos"], c["r"], Color(col.r, col.g, col.b, clampf(c["life"], 0.0, 1.0)))
	if MotionBridge.camera_connected:
		for h in MotionBridge.get_hand_pointers(get_viewport_rect().size):
			draw_circle(h["pos"], 12.0, Color(0.28, 0.88, 1.0, 0.8))
			if _hover_progress > 0.02:
				draw_arc(h["pos"], 24.0, -PI / 2.0, -PI / 2.0 + TAU * _hover_progress, 24, Color.WHITE, 4.0)
