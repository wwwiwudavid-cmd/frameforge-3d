extends Node3D

# FrameForge 3D - touch-first frame-by-frame animation studio.
# Pose tab: drag a limb to pose it. Paint tab: drag on the model to paint in 3D.
# Pinch to zoom, drag empty space to orbit, big arrows rotate the model.

const CharacterScript := preload("res://scripts/character.gd")
const PART_LIST := ["head", "torso", "armL", "armR", "legL", "legR"]
const FPS_CHOICES := [12, 24, 30, 60]
const SWATCHES := [
	Color(0.33, 0.62, 0.92),
	Color(0.95, 0.36, 0.42),
	Color(0.99, 0.80, 0.28),
	Color(0.45, 0.85, 0.55),
	Color(0.72, 0.52, 0.95),
	Color(0.36, 0.38, 0.46),
	Color(0.97, 0.97, 0.99),
	Color(0.14, 0.15, 0.20),
]

var character
var ghosts: Array = []
var camera: Camera3D
var spark: CPUParticles3D

var yaw := 0.55
var pitch := 0.30
var dist := 12.5
var cam_target := Vector3(0.0, 2.6, 0.0)

var frames: Array = []
var cur := 0
var fps := 24
var playing := false
var play_accum := 0.0
var onion_prev := 2
var onion_next := 1
var smoothness := 3
var hair := "spiky"
var hair_color := Color(0.98, 0.78, 0.25)
var prop := "none"

var tool := "pose"
var brush := "dip"
var brush_size := 0.22
var brush_color := Color(0.95, 0.36, 0.42)
var stabilizer := 0.45
var selected := "torso"

var stroke_active := false
var stroke_part := ""
var stroke_local := Vector3.ZERO
var stroke_radius := 0.2
var stroke_time := 0.0
var stroke_color := Color(1, 1, 1, 1)
var smooth_screen := Vector2.ZERO

var touch_pts := {}
var mode := ""
var pose_joint := ""
var last_pos := Vector2.ZERO
var press_pos := Vector2.ZERO
var moved := 0.0
var pinch_base := 0.0

var toast: Label
var toast_time := 0.0
var frame_label: Label
var play_btn: Button
var fps_btn: Button
var brush_label: Label
var tab_buttons := {}
var panel_pose: Control
var panel_paint: Control
var panel_anim: Control
var panel_lib: Control


func _ready() -> void:
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
	_build_world()
	_build_character()
	_build_camera()
	_build_ui()
	_seed_frames()
	_load_current()
	_say("Drag empty space to orbit - pinch to zoom - use the arrows to turn the model")


# --- scene -----------------------------------------------------------------

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.54, 0.92)
	sky_mat.sky_horizon_color = Color(0.78, 0.88, 0.97)
	sky_mat.ground_bottom_color = Color(0.30, 0.42, 0.32)
	sky_mat.ground_horizon_color = Color(0.78, 0.88, 0.97)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

	var plate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(26.0, 1.0, 26.0)
	plate.mesh = bm
	plate.position = Vector3(0.0, -0.5, 0.0)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.42, 0.63, 0.38)
	pm.roughness = 0.95
	plate.material_override = pm
	add_child(plate)

	var grid := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(1.0, 1.0, 1.0, 0.18)
	im.surface_begin(Mesh.PRIMITIVE_LINES, gm)
	for i in range(-6, 7):
		var p := float(i) * 2.0
		im.surface_add_vertex(Vector3(p, 0.03, -12.0))
		im.surface_add_vertex(Vector3(p, 0.03, 12.0))
		im.surface_add_vertex(Vector3(-12.0, 0.03, p))
		im.surface_add_vertex(Vector3(12.0, 0.03, p))
	im.surface_end()
	grid.mesh = im
	add_child(grid)

	spark = CPUParticles3D.new()
	spark.amount = 10
	spark.lifetime = 0.45
	spark.one_shot = true
	spark.emitting = false
	spark.explosiveness = 0.85
	spark.direction = Vector3(0.0, 1.0, 0.0)
	spark.spread = 75.0
	spark.initial_velocity_min = 1.2
	spark.initial_velocity_max = 3.2
	spark.gravity = Vector3(0.0, -5.0, 0.0)
	spark.scale_amount_min = 0.4
	spark.scale_amount_max = 1.1
	var qm := QuadMesh.new()
	qm.size = Vector2(0.09, 0.09)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1.0, 0.94, 0.55, 0.95)
	qm.material = sm
	spark.mesh = qm
	spark.color = Color(1.0, 0.92, 0.55)
	add_child(spark)


func _build_character() -> void:
	character = CharacterScript.new()
	character.name = "Character"
	add_child(character)

	for i in 8:
		var g = CharacterScript.new()
		g.is_ghost = true
		g.name = "Ghost%d" % i
		add_child(g)
		g.visible = false
		ghosts.append(g)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 42.0
	camera.near = 0.1
	camera.far = 200.0
	add_child(camera)
	_update_camera()


func _update_camera() -> void:
	var cp := cos(pitch)
	var offset := Vector3(sin(yaw) * cp, sin(pitch), cos(yaw) * cp) * dist
	camera.position = cam_target + offset
	camera.look_at(cam_target, Vector3.UP)


func _rotate_camera(dyaw: float, dpitch: float) -> void:
	yaw += dyaw
	pitch = clampf(pitch + dpitch, -0.35, 1.15)
	_update_camera()


# --- frames ----------------------------------------------------------------

func _default_pose() -> Dictionary:
	var pose := {}
	for part in PART_LIST:
		pose[part] = {"x": 0.0, "y": 0.0, "z": 0.0}
	return pose


func _seed_frames() -> void:
	frames.clear()
	var base_cols: Dictionary = character.read_colors()
	for i in 12:
		var t := float(i) / 11.0
		var arc := sin(t * PI)
		var pose := _default_pose()
		pose["armR"] = {"x": 0.0, "y": 0.0, "z": 30.0 + arc * 105.0 + sin(float(i) * 1.2) * 10.0}
		pose["armL"] = {"x": 0.0, "y": 0.0, "z": -12.0}
		pose["head"] = {"x": sin(float(i) * 0.7) * 5.0, "y": 0.0, "z": 6.0}
		pose["torso"] = {"x": 0.0, "y": sin(float(i) * 0.5) * 6.0, "z": 0.0}
		frames.append({"pose": pose, "colors": base_cols.duplicate()})
	cur = 0


func _store_current() -> void:
	if frames.is_empty():
		return
	var f: Dictionary = frames[cur]
	f["pose"] = character.read_pose()
	f["colors"] = character.read_colors()
	frames[cur] = f


func _load_current() -> void:
	if frames.is_empty():
		return
	cur = clampi(cur, 0, frames.size() - 1)
	var f: Dictionary = frames[cur]
	character.apply_frame(f)
	_update_onion()
	_update_labels()


func _go_to(i: int) -> void:
	_store_current()
	var n := frames.size()
	if n == 0:
		return
	cur = ((i % n) + n) % n
	_load_current()


func _add_frame() -> void:
	_store_current()
	var f: Dictionary = frames[cur]
	frames.push_back({
		"pose": (f["pose"] as Dictionary).duplicate(true),
		"colors": (f["colors"] as Dictionary).duplicate(true),
	})
	cur = frames.size() - 1
	_load_current()
	_say("Added frame %d" % (cur + 1))


func _duplicate_frame() -> void:
	_store_current()
	var f: Dictionary = frames[cur]
	frames.insert(cur + 1, {
		"pose": (f["pose"] as Dictionary).duplicate(true),
		"colors": (f["colors"] as Dictionary).duplicate(true),
	})
	cur += 1
	_load_current()
	_say("Duplicated frame")


func _delete_frame() -> void:
	if frames.size() <= 1:
		_say("A project needs at least one frame")
		return
	frames.remove_at(cur)
	cur = clampi(cur, 0, frames.size() - 1)
	_load_current()
	_say("Deleted frame")


func _toggle_play() -> void:
	playing = not playing
	play_accum = 0.0
	_update_labels()


func _cycle_fps() -> void:
	var idx := FPS_CHOICES.find(fps)
	idx = (idx + 1) % FPS_CHOICES.size()
	fps = FPS_CHOICES[idx]
	_update_labels()
	_say("%d frames per second" % fps)


func _update_onion() -> void:
	for g in ghosts:
		g.visible = false
	var slot := 0
	for i in range(1, onion_prev + 1):
		var idx: int = cur - i
		if idx < 0 or slot >= 4:
			break
		var g = ghosts[slot]
		g.set_ghost_color(Color(1.0, 0.28, 0.32, maxf(0.10, 0.34 - 0.07 * float(i - 1))))
		g.apply_frame(frames[idx])
		g.visible = true
		slot += 1
	for i in range(1, onion_next + 1):
		var idx: int = cur + i
		if idx >= frames.size() or slot >= 8:
			break
		var g = ghosts[slot]
		g.set_ghost_color(Color(0.28, 0.52, 1.0, maxf(0.10, 0.34 - 0.07 * float(i - 1))))
		g.apply_frame(frames[idx])
		g.visible = true
		slot += 1


func _update_labels() -> void:
	if frame_label != null:
		frame_label.text = "%d / %d" % [cur + 1, frames.size()]
	if play_btn != null:
		play_btn.text = "\u25A0 Stop" if playing else "\u25B6 Play"
	if fps_btn != null:
		fps_btn.text = "%d fps" % fps


func _process(delta: float) -> void:
	if toast_time > 0.0:
		toast_time -= delta
		if toast_time <= 0.0 and toast != null:
			toast.text = ""

	if playing and frames.size() > 1:
		play_accum += delta
		var step := 1.0 / float(fps)
		if play_accum >= step:
			play_accum = 0.0
			_store_current()
			cur = (cur + 1) % frames.size()
			_load_current()

	if stroke_active:
		stroke_time += delta


# --- picking ---------------------------------------------------------------

func _raycast_at(screen: Vector2) -> Dictionary:
	if camera == null:
		return {}
	var from := camera.project_ray_origin(screen)
	var to := from + camera.project_ray_normal(screen) * 200.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	var col = hit.get("collider")
	if col == null or not col.has_meta("part"):
		return {}
	return {"part": str(col.get_meta("part")), "world": hit["position"], "normal": hit["normal"]}


func _pick(screen: Vector2) -> Dictionary:
	var hit := _raycast_at(screen)
	if not hit.is_empty():
		return hit
	# Forgiving pick: a child's finger often slips off the edge, so try a small
	# ring of nearby rays before giving up.
	var offsets := [
		Vector2(0, 16), Vector2(0, -16), Vector2(16, 0), Vector2(-16, 0),
		Vector2(12, 12), Vector2(-12, -12), Vector2(12, -12), Vector2(-12, 12),
	]
	for o in offsets:
		var h := _raycast_at(screen + o)
		if not h.is_empty():
			return h
	return {}


# --- touch input -----------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_on_press(event.position, event.index)
		else:
			_on_release(event.position, event.index)
	elif event is InputEventScreenDrag:
		_on_drag(event.position, event.index, event.pressure)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			dist = clampf(dist * 0.9, 5.0, 34.0)
			_update_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			dist = clampf(dist * 1.1, 5.0, 34.0)
			_update_camera()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_on_press(event.position, 0)
			else:
				_on_release(event.position, 0)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_on_drag(event.position, 0, 1.0)


func _on_press(pos: Vector2, idx: int) -> void:
	touch_pts[idx] = pos
	if touch_pts.size() == 1:
		press_pos = pos
		last_pos = pos
		moved = 0.0
		smooth_screen = pos
		if tool == "paint":
			stroke_active = _begin_stroke(pos)
			mode = "paint" if stroke_active else "orbit"
		else:
			var hit := _pick(pos)
			if hit.is_empty():
				mode = "orbit"
			else:
				mode = "pose"
				pose_joint = str(hit["part"])
				selected = pose_joint
	elif touch_pts.size() == 2:
		mode = "pinch"
		pinch_base = _pinch_distance()
		if stroke_active:
			_end_stroke()


func _on_drag(pos: Vector2, idx: int, pressure: float) -> void:
	if touch_pts.has(idx):
		touch_pts[idx] = pos

	if mode == "pinch":
		var d := _pinch_distance()
		if pinch_base > 0.001 and d > 0.001:
			dist = clampf(dist * (pinch_base / d), 5.0, 34.0)
			_update_camera()
		pinch_base = d
		return

	var delta := pos - last_pos
	last_pos = pos
	moved += delta.length()

	if mode == "paint" and stroke_active:
		var weight := clampf(1.0 - stabilizer * 0.9, 0.08, 1.0)
		smooth_screen = smooth_screen.lerp(pos, weight)
		var speed := delta.length() / maxf(get_process_delta_time(), 0.001)
		_paint_to(smooth_screen, pressure, speed)
	elif mode == "pose" and pose_joint != "":
		var j: Node3D = character.joints[pose_joint]
		j.rotation.y += delta.x * 0.012
		j.rotation.x += delta.y * 0.012
	elif mode == "orbit":
		_rotate_camera(-delta.x * 0.008, delta.y * 0.006)


func _on_release(pos: Vector2, idx: int) -> void:
	touch_pts.erase(idx)
	if mode == "pinch" and touch_pts.size() < 2:
		mode = "orbit"
	if touch_pts.is_empty():
		if mode == "paint" and stroke_active:
			_end_stroke()
		elif moved < 12.0 and press_pos.distance_to(pos) < 12.0:
			_tap(pos)
		mode = ""
		pose_joint = ""


func _tap(pos: Vector2) -> void:
	var hit := _pick(pos)
	if hit.is_empty():
		return
	selected = str(hit["part"])
	_say("Selected %s" % _nice(selected))


func _pinch_distance() -> float:
	var pts: Array = touch_pts.values()
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


# --- painting --------------------------------------------------------------

func _brush_def(name: String) -> Dictionary:
	if name == "air":
		return {"hard": 0.16, "size": 1.45, "alpha": 0.45}
	if name == "marker":
		return {"hard": 0.55, "size": 1.15, "alpha": 1.0}
	return {"hard": 0.93, "size": 1.0, "alpha": 1.0}


func _brush_radius(pressure: float, speed: float) -> float:
	var def := _brush_def(brush)
	var base: float = brush_size * float(def["size"])
	if pressure > 0.05 and pressure < 0.995:
		base *= lerpf(0.45, 1.15, clampf(pressure, 0.0, 1.0))
	else:
		var fast := clampf((speed - 250.0) / 2400.0, 0.0, 1.0)
		base *= lerpf(1.0, 0.55, fast)
	# thin start so the stroke tapers in like a dip pen
	base *= lerpf(0.45, 1.0, clampf(stroke_time / 0.12, 0.0, 1.0))
	return maxf(0.02, base)


func _begin_stroke(screen: Vector2) -> bool:
	var hit := _pick(screen)
	if hit.is_empty():
		return false
	stroke_part = str(hit["part"])
	selected = stroke_part
	stroke_local = character.world_to_part_local(stroke_part, hit["world"])
	stroke_time = 0.0
	stroke_radius = _brush_radius(1.0, 0.0) * 0.55
	var def := _brush_def(brush)
	stroke_color = brush_color
	stroke_color.a = float(def["alpha"])
	character.set_paint_hardness(float(def["hard"]))
	character.paint_segment(stroke_part, stroke_local, stroke_local + Vector3(0.003, 0.0, 0.0),
		stroke_radius * 0.5, stroke_radius, stroke_color)
	_sparkle(hit["world"])
	return true


func _paint_to(screen: Vector2, pressure: float, speed: float) -> void:
	if stroke_part == "":
		return
	var hit := _raycast_at(screen)
	if hit.is_empty():
		return
	if str(hit["part"]) != stroke_part:
		return  # locked to the part the stroke started on
	var target: Vector3 = character.world_to_part_local(stroke_part, hit["world"])
	var r := _brush_radius(pressure, speed)
	var d := stroke_local.distance_to(target)
	if d < 0.0005:
		return
	var steps := clampi(int(ceil(d / 0.05)), 1, 24)
	var prev := stroke_local
	var prev_r := stroke_radius
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var p := stroke_local.lerp(target, t)
		var rr := lerpf(prev_r, r, t)
		if not character.paint_segment(stroke_part, prev, p, prev_r, rr, stroke_color):
			_say("That part is full - tap Undo or Clear")
			_end_stroke()
			return
		prev = p
		prev_r = rr
	stroke_local = target
	stroke_radius = r
	_sparkle(hit["world"])


func _end_stroke() -> void:
	if stroke_active and stroke_part != "":
		var tail := stroke_local + Vector3(0.004, 0.004, 0.0)
		character.paint_segment(stroke_part, stroke_local, tail, stroke_radius, stroke_radius * 0.2, stroke_color)
	stroke_active = false
	stroke_part = ""


func _sparkle(pos: Vector3) -> void:
	if spark == null:
		return
	spark.position = pos
	spark.restart()
	spark.emitting = true


func _set_brush(name: String) -> void:
	brush = name
	var def := _brush_def(name)
	character.set_paint_hardness(float(def["hard"]))
	_say("%s brush" % name.capitalize())
	if brush_label != null:
		brush_label.text = "Brush: %s" % name.capitalize()


func _paint_selected(c: Color) -> void:
	brush_color = c
	selected = selected if selected != "" else "torso"
	_say("Colour set - paint to use it")


func _bucket() -> void:
	character.bucket_fill(selected, brush_color)
	_say("Filled %s" % _nice(selected))


func _undo() -> void:
	if stroke_part != "" and character.paint_undo(stroke_part):
		_say("Undid last stroke")
		return
	for part in PART_LIST:
		if character.paint_undo(part):
			_say("Undid last stroke on %s" % _nice(part))
			return
	_say("Nothing to undo")


func _clear_paint() -> void:
	character.paint_clear()
	_say("Paint cleared")


# --- exports / checks ------------------------------------------------------

func _check() -> void:
	var tris: int = character.triangle_count()
	var verdict := "Roblox-ready" if tris < 40000 else "Too heavy - lower smoothness"
	_say("%d triangles - %d parts - %s" % [tris, PART_LIST.size(), verdict])


func _export_png() -> void:
	DirAccess.make_dir_recursive_absolute("user://captures")
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_say("Could not read the screen")
		return
	var path := "user://captures/frameforge_%02d.png" % (cur + 1)
	var err := img.save_png(path)
	if err == OK:
		_say("Saved frame to %s" % path)
	else:
		_say("Save failed (%d)" % err)


func _save_project() -> void:
	_store_current()
	var list := []
	for f in frames:
		var cols := {}
		for k in (f["colors"] as Dictionary):
			cols[k] = (f["colors"][k] as Color).to_html()
		list.append({"pose": f["pose"], "colors": cols})
	var data := {
		"fps": fps,
		"smoothness": smoothness,
		"hair": hair,
		"prop": prop,
		"frames": list,
	}
	var file := FileAccess.open("user://frameforge_project.json", FileAccess.WRITE)
	if file == null:
		_say("Could not open the project file")
		return
	file.store_string(JSON.stringify(data))
	file.close()
	_say("Project saved on this device")


func _load_project() -> void:
	if not FileAccess.file_exists("user://frameforge_project.json"):
		_say("No saved project yet")
		return
	var file := FileAccess.open("user://frameforge_project.json", FileAccess.READ)
	if file == null:
		_say("Could not read the project file")
		return
	var text := file.get_as_text()
	file.close()
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		_say("Saved project is damaged")
		return
	var list: Array = data.get("frames", [])
	if list.is_empty():
		_say("Saved project has no frames")
		return
	frames.clear()
	for item in list:
		var cols := {}
		for k in item.get("colors", {}):
			cols[k] = Color(str(item["colors"][k]))
		frames.append({"pose": item.get("pose", {}), "colors": cols})
	fps = int(data.get("fps", 24))
	smoothness = int(data.get("smoothness", 3))
	hair = str(data.get("hair", "spiky"))
	prop = str(data.get("prop", "none"))
	character.set_smoothness(smoothness)
	character.set_hair(hair)
	character.set_prop(prop)
	cur = 0
	_load_current()
	_say("Loaded %d frames" % frames.size())


func _nice(part: String) -> String:
	if part == "armL":
		return "left arm"
	if part == "armR":
		return "right arm"
	if part == "legL":
		return "left leg"
	if part == "legR":
		return "right leg"
	return part


func _say(text: String) -> void:
	if toast == null:
		return
	toast.text = text
	toast_time = 3.0


# --- ui --------------------------------------------------------------------

func _label(text: String, size: int = 15) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l


func _button(text: String, h: int = 46) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_size_override("font_size", 17)
	return b


func _row(parent: Node, spacing: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", spacing)
	parent.add_child(h)
	return h


func _swatch(parent: Node, c: Color) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(42, 42)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(9)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, sb)
	b.pressed.connect(_paint_selected.bind(c))
	parent.add_child(b)


func _slider_row(parent: Node, title: String, minv: float, maxv: float, step: float, value: float, cb: Callable) -> HSlider:
	var row := _row(parent)
	var l := _label(title, 15)
	l.custom_minimum_size = Vector2(104, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 42)
	s.value_changed.connect(cb)
	row.add_child(s)
	return s


func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	root.add_child(margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	var top := _row(col)
	var title := _label("FrameForge 3D", 21)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var check_btn := _button("Check", 42)
	check_btn.custom_minimum_size = Vector2(96, 42)
	check_btn.pressed.connect(_check)
	top.add_child(check_btn)
	var shot_btn := _button("Shot", 42)
	shot_btn.custom_minimum_size = Vector2(88, 42)
	shot_btn.pressed.connect(_export_png)
	top.add_child(shot_btn)

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	toast = _label("", 14)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(toast)

	var panel := PanelContainer.new()
	col.add_child(panel)
	var inner := MarginContainer.new()
	inner.add_theme_constant_override("margin_left", 12)
	inner.add_theme_constant_override("margin_right", 12)
	inner.add_theme_constant_override("margin_top", 10)
	inner.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(inner)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	inner.add_child(stack)

	panel_pose = _build_pose_panel(stack)
	panel_paint = _build_paint_panel(stack)
	panel_anim = _build_anim_panel(stack)
	panel_lib = _build_library_panel(stack)

	var tabs := _row(col)
	tabs.add_theme_constant_override("separation", 6)
	_add_tab(tabs, "Pose", 0)
	_add_tab(tabs, "Paint", 1)
	_add_tab(tabs, "Animate", 2)
	_add_tab(tabs, "Library", 3)
	_set_tab(0)


func _add_tab(parent: Node, title: String, idx: int) -> void:
	var b := _button(title, 50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	if playing and idx != 2:
		playing = false
	for k in tab_buttons:
		var b: Button = tab_buttons[k]
		b.modulate = Color(1, 1, 1, 1) if k == idx else Color(1, 1, 1, 0.55)
	_update_labels()


func _panel(parent: Node) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	parent.add_child(box)
	return box


func _build_pose_panel(parent: Node) -> Control:
	var box := _panel(parent)
	var hint := _label("Drag a body part to pose it.", 14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	_slider_row(box, "Smoothness", 0, 5, 1, 3, _on_smooth_changed)
	var colour_row := _row(box)
	for c in SWATCHES:
		_swatch(colour_row, c)
	var reset := _button("Reset pose", 44)
	reset.pressed.connect(_reset_pose)
	box.add_child(reset)
	return box


func _build_paint_panel(parent: Node) -> Control:
	var box := _panel(parent)
	brush_label = _label("Brush: Dip", 14)
	box.add_child(brush_label)
	var brush_row := _row(box)
	var dip := _button("Dip pen", 44)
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

	_slider_row(box, "Brush size", 0.06, 0.55, 0.01, 0.22, _on_size_changed)
	_slider_row(box, "Hardness", 0.0, 1.0, 0.05, 0.9, _on_hard_changed)
	_slider_row(box, "Stabiliser", 0.0, 1.0, 0.05, 0.45, _on_stab_changed)

	var colour_row := _row(box)
	for c in SWATCHES:
		_swatch(colour_row, c)

	var action_row := _row(box)
	var bucket := _button("Bucket", 46)
	bucket.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bucket.pressed.connect(_bucket)
	action_row.add_child(bucket)
	var undo := _button("Undo", 46)
	undo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	undo.pressed.connect(_undo)
	action_row.add_child(undo)
	var clear := _button("Clear", 46)
	clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear.pressed.connect(_clear_paint)
	action_row.add_child(clear)

	var arrows := GridContainer.new()
	arrows.columns = 3
	arrows.add_theme_constant_override("h_separation", 6)
	arrows.add_theme_constant_override("v_separation", 6)
	box.add_child(arrows)
	_arrow(arrows, " ", 0.0, 0.0)
	_arrow(arrows, "\u25B2", 0.0, 0.14)
	_arrow(arrows, " ", 0.0, 0.0)
	_arrow(arrows, "\u25C0", 0.26, 0.0)
	_arrow(arrows, " ", 0.0, 0.0)
	_arrow(arrows, "\u25B6", -0.26, 0.0)
	_arrow(arrows, " ", 0.0, 0.0)
	_arrow(arrows, "\u25BC", 0.0, -0.14)
	_arrow(arrows, " ", 0.0, 0.0)
	return box


func _arrow(parent: Node, text: String, dyaw: float, dpitch: float) -> void:
	if text == " ":
		var blank := Control.new()
		blank.custom_minimum_size = Vector2(46, 46)
		blank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.add_child(blank)
		return
	var b := _button(text, 46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(_rotate_camera.bind(dyaw, dpitch))
	parent.add_child(b)


func _build_anim_panel(parent: Node) -> Control:
	var box := _panel(parent)
	var row := _row(box)
	var prev := _button("\u25C0", 46)
	prev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev.pressed.connect(_on_prev)
	row.add_child(prev)
	frame_label = _label("1 / 12", 18)
	frame_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frame_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(frame_label)
	var next := _button("\u25B6", 46)
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.pressed.connect(_on_next)
	row.add_child(next)

	var row2 := _row(box)
	var add := _button("+ New", 44)
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.pressed.connect(_add_frame)
	row2.add_child(add)
	var dup := _button("Duplicate", 44)
	dup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dup.pressed.connect(_duplicate_frame)
	row2.add_child(dup)
	var del := _button("Delete", 44)
	del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del.pressed.connect(_delete_frame)
	row2.add_child(del)

	var row3 := _row(box)
	play_btn = _button("\u25B6 Play", 46)
	play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_btn.pressed.connect(_toggle_play)
	row3.add_child(play_btn)
	fps_btn = _button("24 fps", 46)
	fps_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_btn.pressed.connect(_cycle_fps)
	row3.add_child(fps_btn)

	_slider_row(box, "Onion past", 0, 4, 1, 2, _on_prev_onion)
	_slider_row(box, "Onion future", 0, 4, 1, 1, _on_next_onion)
	return box


func _build_library_panel(parent: Node) -> Control:
	var box := _panel(parent)
	box.add_child(_label("Hair", 14))
	var hair_row := _row(box)
	for style in ["spiky", "bob", "bun", "none"]:
		var b := _button(style.capitalize(), 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_hair.bind(style))
		hair_row.add_child(b)

	var hair_row2 := _row(box)
	var hair_colours := [Color(0.36, 0.20, 0.10), Color(0.98, 0.78, 0.25), Color(0.92, 0.35, 0.35), Color(0.55, 0.42, 0.95)]
	for c in hair_colours:
		var b := Button.new()
		b.custom_minimum_size = Vector2(42, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(9)
		b.add_theme_stylebox_override("normal", sb)
		b.pressed.connect(_set_hair_color.bind(c))
		hair_row2.add_child(b)

	box.add_child(_label("Props", 14))
	var prop_row := _row(box)
	for p in ["none", "sword", "ball", "hat"]:
		var b := _button(p.capitalize(), 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_prop.bind(p))
		prop_row.add_child(b)

	var project_row := _row(box)
	var save := _button("Save", 44)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_project)
	project_row.add_child(save)
	var load := _button("Load", 44)
	load.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load.pressed.connect(_load_project)
	project_row.add_child(load)
	return box


# --- callbacks -------------------------------------------------------------

func _on_smooth_changed(v: float) -> void:
	smoothness = int(v)
	character.set_smoothness(smoothness)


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
