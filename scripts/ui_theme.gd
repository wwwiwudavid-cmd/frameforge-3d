extends "res://scripts/core.gd"

# The touch UI: theme, panels, tab bar and the small callbacks they fire.

# --- theme ----------------------------------------------------------------

func _sb(bg: Color, radius: int, border_w: int = 0, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_w)
	sb.border_color = border
	sb.anti_aliasing = true
	return sb


func _knob_texture() -> ImageTexture:
	var s := 30
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(float(s) * 0.5, float(s) * 0.5)
	for y in s:
		for x in s:
			var d := Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(c)
			var a: float = clampf((float(s) * 0.5 - d) / 1.6, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _build_theme() -> void:
	bold_font = FontVariation.new()
	bold_font.base_font = ThemeDB.fallback_font
	bold_font.variation_embolden = 0.75

	theme_res = Theme.new()
	theme_res.set_stylebox("panel", "PanelContainer", _sb(C_PANEL, 24, 1, C_LINE))
	theme_res.set_color("font_color", "Label", C_TXT)
	theme_res.set_font_size("font_size", "Label", 15)

	var normal := _sb(Color(1, 1, 1, 0.07), 15, 1, C_LINE)
	normal.set_content_margin_all(8)
	var hover := _sb(Color(1, 1, 1, 0.13), 15, 1, C_LINE.lightened(0.12))
	hover.set_content_margin_all(8)
	var pressed := _sb(Color(1, 1, 1, 0.2), 15, 1, C_LINE.lightened(0.2))
	pressed.set_content_margin_all(8)
	theme_res.set_stylebox("normal", "Button", normal)
	theme_res.set_stylebox("hover", "Button", hover)
	theme_res.set_stylebox("pressed", "Button", pressed)
	theme_res.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme_res.set_color("font_color", "Button", C_TXT)
	theme_res.set_color("font_hover_color", "Button", Color.WHITE)
	theme_res.set_color("font_pressed_color", "Button", Color.WHITE)
	theme_res.set_font_size("font_size", "Button", 17)

	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.6, 0.67, 0.8, 0.28)
	track.set_corner_radius_all(4)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var filled := StyleBoxFlat.new()
	filled.bg_color = C_GREEN
	filled.set_corner_radius_all(4)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	filled.content_margin_left = 3
	filled.content_margin_right = 3
	var knob := _knob_texture()
	theme_res.set_stylebox("slider", "HSlider", track)
	theme_res.set_stylebox("grabber_area", "HSlider", filled)
	theme_res.set_stylebox("grabber_area_highlight", "HSlider", filled)
	theme_res.set_icon("grabber", "HSlider", knob)
	theme_res.set_icon("grabber_highlight", "HSlider", knob)


func _style_button(b: Button, kind: String) -> void:
	var bg := Color(1, 1, 1, 0.07)
	var fg := C_TXT
	var border := C_LINE
	match kind:
		"primary":
			bg = C_GREEN
			fg = Color("#06210f")
			border = Color(0, 0, 0, 0)
		"blue":
			bg = Color(0.38, 0.65, 0.98, 0.2)
			fg = Color("#bfdbfe")
			border = Color(0.38, 0.65, 0.98, 0.45)
		"hot":
			bg = Color(0.96, 0.45, 0.71, 0.18)
			fg = Color("#fbcfe8")
			border = Color(0.96, 0.45, 0.71, 0.4)
		"danger":
			bg = Color(0.97, 0.44, 0.44, 0.16)
			fg = Color("#fecaca")
			border = Color(0.97, 0.44, 0.44, 0.35)
	var n := _sb(bg, 15, 1, border)
	n.set_content_margin_all(8)
	var h := _sb(bg.lightened(0.12) if kind != "primary" else C_GREEN.lightened(0.12), 15, 1, border)
	h.set_content_margin_all(8)
	var p := _sb(bg.darkened(0.08) if kind == "primary" else bg.lightened(0.2), 15, 1, border)
	p.set_content_margin_all(8)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	if kind == "primary":
		b.add_theme_font_override("font", bold_font)


# --- ui widgets -----------------------------------------------------------

func _label(text: String, size: int = 15, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if bold:
		l.add_theme_font_override("font", bold_font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, h: int = 50, kind: String = "default") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_size_override("font_size", 17)
	_style_button(b, kind)
	return b


func _row(parent: Node, spacing: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", spacing)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	return h


func _swatch(parent: Node, c: Color, index: int) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(16)
	if index == -1:
		sb.set_border_width_all(4)
		sb.border_color = Color.WHITE
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(_set_colour.bind(c, index))
	parent.add_child(b)
	swatch_buttons.append(b)


func _slider_row(parent: Node, title: String, minv: float, maxv: float, step: float, value: float, cb: Callable) -> HSlider:
	var row := _row(parent)
	var l := _label(title, 15)
	l.custom_minimum_size = Vector2(112, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 34)
	s.value_changed.connect(cb)
	row.add_child(s)
	return s


func _panel(parent: Node) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box
