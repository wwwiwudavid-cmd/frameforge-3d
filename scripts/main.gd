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


func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme_res
	canvas.add_child(root)

	# keep the UI clear of the notch, the status bar and the gesture bar
	var pad_top := 26
	var pad_bottom := 26
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if win.x > 0 and safe.size.x > 0:
		var scale: float = float(win.x) / 720.0
		if scale > 0.01:
			pad_top = int(maxf(14.0, float(safe.position.y) / scale))
			pad_bottom = int(maxf(14.0, float(win.y - safe.position.y - safe.size.y) / scale))

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", pad_top)
	margin.add_theme_constant_override("margin_bottom", pad_bottom)
	root.add_child(margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	# --- header ---
	var top := _row(col, 4)
	top.custom_minimum_size = Vector2(0, 46)
	var brand := _label("FrameForge", 24, true)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(brand)
	var brand3 := _label("3D", 24, true)
	brand3.add_theme_color_override("font_color", C_GREEN)
	brand3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(brand3)
	var check_btn := _button("Check", 42, "blue")
	check_btn.custom_minimum_size = Vector2(96, 42)
	check_btn.pressed.connect(_check)
	top.add_child(check_btn)
	var shot_btn := _button("Shot", 42, "blue")
	shot_btn.custom_minimum_size = Vector2(84, 42)
	shot_btn.pressed.connect(_export_png)
	top.add_child(shot_btn)

	var hint := _label("Drag to spin  -  pinch to zoom", 13)
	hint.add_theme_color_override("font_color", C_DIM)
	col.add_child(hint)

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	# --- toast ---
	toast_panel = PanelContainer.new()
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.add_theme_stylebox_override("panel", _sb(Color(0.04, 0.06, 0.12, 0.9), 16, 1, C_LINE))
	toast_panel.visible = false
	col.add_child(toast_panel)
	var toast_margin := MarginContainer.new()
	toast_margin.add_theme_constant_override("margin_left", 14)
	toast_margin.add_theme_constant_override("margin_right", 14)
	toast_margin.add_theme_constant_override("margin_top", 7)
	toast_margin.add_theme_constant_override("margin_bottom", 7)
	toast_panel.add_child(toast_margin)
	toast = _label("", 14)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_margin.add_child(toast)

	# --- tool panel ---
	var panel := PanelContainer.new()
	col.add_child(panel)
	var inner := MarginContainer.new()
	inner.add_theme_constant_override("margin_left", 14)
	inner.add_theme_constant_override("margin_right", 14)
	inner.add_theme_constant_override("margin_top", 12)
	inner.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(inner)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(stack)

	panel_pose = _build_pose_panel(stack)
	panel_paint = _build_paint_panel(stack)
	panel_anim = _build_anim_panel(stack)
	panel_lib = _build_library_panel(stack)

	# --- tabs ---
	var tab_panel := PanelContainer.new()
	tab_panel.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.07, 0.13, 0.94), 22, 1, C_LINE))
	col.add_child(tab_panel)
	var tab_margin := MarginContainer.new()
	tab_margin.add_theme_constant_override("margin_left", 6)
	tab_margin.add_theme_constant_override("margin_right", 6)
	tab_margin.add_theme_constant_override("margin_top", 6)
	tab_margin.add_theme_constant_override("margin_bottom", 6)
	tab_panel.add_child(tab_margin)
	var tabs := _row(tab_margin, 4)
	_add_tab(tabs, "Pose", 0)
	_add_tab(tabs, "Paint", 1)
	_add_tab(tabs, "Animate", 2)
	_add_tab(tabs, "Library", 3)
	_set_tab(0)


func _add_tab(parent: Node, title: String, idx: int) -> void:
	var b := _button(title, 52)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(_set_tab.bind(idx))
	parent.add_child(b)
	tab_buttons[idx] = b


func _set_tab(idx: int) -> void:
	if panel_pose == null:
		return
	panel_pose.visible = idx == 0
	panel_paint.visible = idx == 1
	panel_anim.visible = idx == 2
	panel_lib.visible = idx == 3
	if idx == 0:
		tool = "pose"
	elif idx == 1:
		tool = "paint"
	else:
		tool = "orbit"
	if playing and idx != 2:
		playing = false
	for k in tab_buttons:
		var b: Button = tab_buttons[k]
		var active: bool = k == idx
		var bg := Color(0.29, 0.87, 0.50, 0.22) if active else Color(1, 1, 1, 0.05)
		var border := Color(0.29, 0.87, 0.50, 0.6) if active else Color(0, 0, 0, 0)
		var sb := _sb(bg, 14, 1, border)
		sb.set_content_margin_all(8)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		if active:
			b.add_theme_color_override("font_color", Color("#bbf7d0"))
			b.add_theme_font_override("font", bold_font)
		else:
			b.add_theme_color_override("font_color", C_DIM)
			b.add_theme_font_override("font", ThemeDB.fallback_font)
	_update_labels()


func _build_pose_panel(parent: Node) -> Control:
	var box := _panel(parent)
	var hint := _label("Drag a body part to pose it.", 14)
	hint.add_theme_color_override("font_color", C_DIM)
	box.add_child(hint)
	_slider_row(box, "Roundness", 0, 5, 1, 3, _on_smooth_changed)
	var colour_row := _row(box, 6)
	for i in SWATCHES.size():
		_swatch(colour_row, SWATCHES[i], i)
	var reset := _button("Reset pose", 46, "blue")
	reset.pressed.connect(_reset_pose)
	box.add_child(reset)
	return box


func _build_paint_panel(parent: Node) -> Control:
	var box := _panel(parent)
	brush_label = _label("Brush: Dip", 14)
	brush_label.add_theme_color_override("font_color", C_DIM)
	box.add_child(brush_label)
	var brush_row := _row(box, 6)
	var dip := _button("Dip pen", 44, "hot")
	dip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dip.pressed.connect(_set_brush.bind("dip"))
	brush_row.add_child(dip)
	var air := _button("Airbrush", 44)
	air.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	air.pressed.connect(_set_brush.bind("air"))
	brush_row.add_child(air)
	var marker := _button("Marker", 44)
	marker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	marker.pressed.connect(_set_brush.bind("marker"))
	brush_row.add_child(marker)

	_slider_row(box, "Brush size", 0.10, 0.60, 0.01, 0.24, _on_size_changed)
	_slider_row(box, "Hardness", 0.0, 1.0, 0.05, 0.92, _on_hard_changed)
	_slider_row(box, "Stabiliser", 0.0, 1.0, 0.05, 0.45, _on_stab_changed)

	var colour_row := _row(box, 6)
	for i in SWATCHES.size():
		_swatch(colour_row, SWATCHES[i], i)
	_mark_swatch(4)

	var action_row := _row(box, 6)
	var undo := _button("Undo", 48, "blue")
	undo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	undo.pressed.connect(_undo)
	action_row.add_child(undo)
	var bucket := _button("Bucket", 48, "primary")
	bucket.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bucket.pressed.connect(_bucket)
	action_row.add_child(bucket)
	var clear := _button("Clear", 48, "danger")
	clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear.pressed.connect(_clear_paint)
	action_row.add_child(clear)

	var turn_row := _row(box, 6)
	var left := _button("\u25C0", 48, "blue")
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_font_size_override("font_size", 20)
	left.pressed.connect(_rotate_camera.bind(0.28, 0.0))
	turn_row.add_child(left)
	var up := _button("\u25B2", 48, "blue")
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	up.add_theme_font_size_override("font_size", 20)
	up.pressed.connect(_rotate_camera.bind(0.0, 0.12))
	turn_row.add_child(up)
	var down := _button("\u25BC", 48, "blue")
	down.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	down.add_theme_font_size_override("font_size", 20)
	down.pressed.connect(_rotate_camera.bind(0.0, -0.12))
	turn_row.add_child(down)
	var right := _button("\u25B6", 48, "blue")
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_font_size_override("font_size", 20)
	right.pressed.connect(_rotate_camera.bind(-0.28, 0.0))
	turn_row.add_child(right)
	return box


func _build_anim_panel(parent: Node) -> Control:
	var box := _panel(parent)
	var row := _row(box, 6)
	var prev := _button("\u25C0", 46)
	prev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev.pressed.connect(_on_prev)
	row.add_child(prev)
	frame_label = _label("Frame 1 / 12", 16, true)
	frame_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frame_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(frame_label)
	var next := _button("\u25B6", 46)
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.pressed.connect(_on_next)
	row.add_child(next)

	var row2 := _row(box, 6)
	var add := _button("+ New", 44, "primary")
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.pressed.connect(_add_frame)
	row2.add_child(add)
	var dup := _button("Duplicate", 44)
	dup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dup.pressed.connect(_duplicate_frame)
	row2.add_child(dup)
	var del := _button("Delete", 44, "danger")
	del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del.pressed.connect(_delete_frame)
	row2.add_child(del)

	var row3 := _row(box, 6)
	play_btn = _button("Play", 48, "hot")
	play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_btn.pressed.connect(_toggle_play)
	row3.add_child(play_btn)
	fps_btn = _button("24 fps", 48)
	fps_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_btn.pressed.connect(_cycle_fps)
	row3.add_child(fps_btn)
	var reset_view := _button("Reset view", 48)
	reset_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_view.pressed.connect(_reset_view)
	row3.add_child(reset_view)

	_slider_row(box, "Onion past", 0, 4, 1, 2, _on_prev_onion)
	_slider_row(box, "Onion future", 0, 4, 1, 1, _on_next_onion)
	return box


func _build_library_panel(parent: Node) -> Control:
	var box := _panel(parent)
	var hair_lbl := _label("Hair", 14)
	hair_lbl.add_theme_color_override("font_color", C_DIM)
	box.add_child(hair_lbl)
	var hair_row := _row(box, 6)
	for style in ["spiky", "bob", "bun", "none"]:
		var b := _button(style.capitalize(), 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_hair.bind(style))
		hair_row.add_child(b)

	var hair_row2 := _row(box, 6)
	var hair_colours := [Color("#8b5a2b"), Color("#f5cd30"), Color("#f87171"), Color("#a78bfa")]
	for c in hair_colours:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(14)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(_set_hair_color.bind(c))
		hair_row2.add_child(b)

	var prop_lbl := _label("Props", 14)
	prop_lbl.add_theme_color_override("font_color", C_DIM)
	box.add_child(prop_lbl)
	var prop_row := _row(box, 6)
	for p in ["none", "sword", "ball", "hat"]:
		var b := _button(p.capitalize(), 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_prop.bind(p))
		prop_row.add_child(b)

	var project_row := _row(box, 6)
	var save := _button("Save", 46, "blue")
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_project)
	project_row.add_child(save)
	var load := _button("Load", 46, "blue")
	load.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load.pressed.connect(_load_project)
	project_row.add_child(load)
	return box


# --- callbacks ------------------------------------------------------------

func _on_smooth_changed(v: float) -> void:
	smoothness = int(v)
	character.set_smoothness(smoothness)
	if not ghosts.is_empty():
		for g in ghosts:
			g.set_smoothness(smoothness)
	_update_onion()


func _on_size_changed(v: float) -> void:
	brush_size = v


func _on_hard_changed(v: float) -> void:
	character.set_paint_hardness(v)


func _on_stab_changed(v: float) -> void:
	stabilizer = v


func _on_prev_onion(v: float) -> void:
	onion_prev = int(v)
	_update_onion()


func _on_next_onion(v: float) -> void:
	onion_next = int(v)
	_update_onion()


func _on_prev() -> void:
	_go_to(cur - 1)


func _on_next() -> void:
	_go_to(cur + 1)


func _reset_pose() -> void:
	character.apply_pose(_default_pose())
	_say("Pose reset")


func _set_hair(style: String) -> void:
	hair = style
	character.set_hair(style)
	_say("Hair: %s" % style.capitalize())


func _set_hair_color(c: Color) -> void:
	hair_color = c
	character.set_hair_color(c)


func _set_prop(p: String) -> void:
	prop = p
	character.set_prop(p)
	_say("Prop: %s" % p.capitalize())


func _setup_ui() -> void:
	_build_theme()
	_build_ui()
