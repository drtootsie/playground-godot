extends Control

signal resume_requested
signal restart_requested
signal hub_requested

var _resume_btn: Button
var _restart_btn: Button
var _hub_btn: Button
var _hover_btn: Button = null
var _hover_progress: float = 0.0


func _ready() -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.10, 0.72)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 310)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.13, 0.26, 0.98)
	sb.border_color = Color(0.35, 0.78, 1.0)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(24)
	sb.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(title)

	_resume_btn = _make_btn("Resume", Color(0.18, 0.65, 0.95))
	_resume_btn.pressed.connect(func() -> void:
		visible = false
		AudioManager.play_sfx("select")
		resume_requested.emit()
	)
	vbox.add_child(_resume_btn)

	_restart_btn = _make_btn("Restart", Color(0.28, 0.45, 0.72))
	_restart_btn.pressed.connect(func() -> void:
		visible = false
		AudioManager.play_sfx("select")
		restart_requested.emit()
	)
	vbox.add_child(_restart_btn)

	_hub_btn = _make_btn("Back to Hub", Color(0.35, 0.34, 0.50))
	_hub_btn.pressed.connect(func() -> void:
		visible = false
		AudioManager.play_sfx("select")
		hub_requested.emit()
	)
	vbox.add_child(_hub_btn)


func _make_btn(t: String, bg: Color) -> Button:
	var btn := Button.new()
	btn.text = t
	btn.custom_minimum_size = Vector2(260, 48)
	btn.add_theme_font_size_override("font_size", 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(12)
	btn.add_theme_stylebox_override("normal", sb)
	var sb_f := sb.duplicate()
	sb_f.border_color = Color.WHITE
	sb_f.set_border_width_all(3)
	btn.add_theme_stylebox_override("focus", sb_f)
	btn.add_theme_stylebox_override("hover", sb_f)
	return btn


func open_pause() -> void:
	visible = true
	_resume_btn.grab_focus()


func _process(delta: float) -> void:
	if not visible or not MotionBridge.camera_connected:
		return
	var hands := MotionBridge.get_hand_pointers(get_viewport_rect().size)
	var hit_btn: Button = null
	for btn in [_resume_btn, _restart_btn, _hub_btn]:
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
	if MotionBridge.camera_connected:
		for h in MotionBridge.get_hand_pointers(get_viewport_rect().size):
			draw_circle(h["pos"], 12.0, Color(0.28, 0.88, 1.0, 0.8))
			if _hover_progress > 0.02:
				draw_arc(h["pos"], 24.0, -PI / 2.0, -PI / 2.0 + TAU * _hover_progress, 24, Color.WHITE, 4.0)
