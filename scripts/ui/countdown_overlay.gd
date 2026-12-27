extends Control

signal finished

var _step: int = 3
var _timer: float = 0.55
var _label: Label
var active: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_CENTER)
	_label.offset_left = -200
	_label.offset_right = 200
	_label.offset_top = -80
	_label.offset_bottom = 80
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 96)
	_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.25))
	add_child(_label)
	visible = false


func start(step_duration: float = 0.55) -> void:
	_step = 3
	_timer = step_duration
	active = true
	visible = true
	_label.text = "3"
	AudioManager.play_sfx("hover", 0.9)


func _process(delta: float) -> void:
	if not active:
		return
	_timer -= delta
	if _timer <= 0.0:
		_step -= 1
		if _step > 0:
			_label.text = str(_step)
			_timer = 0.55
			AudioManager.play_sfx("hover", 1.0 + float(3 - _step) * 0.12)
		elif _step == 0:
			_label.text = "GO!"
			_timer = 0.42
			AudioManager.play_sfx("select", 1.25)
		else:
			active = false
			visible = false
			finished.emit()
