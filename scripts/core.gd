extends Node3D

# ForgeCore - world, character, camera, frames, input and painting.
# The subclass (main.gd) adds the theme and the whole touch UI.

# FrameForge 3D - touch-first frame-by-frame animation studio.
#
# Pose tab: drag a body part to pose it. Paint tab: drag on the model to paint.
# Empty space spins the camera, pinch zooms, the arrow pad turns the model.

const CharacterScript := preload("res://scripts/character.gd")
const MeshKitRef := preload("res://scripts/meshkit.gd")
const PART_LIST := ["head", "torso", "armL", "armR", "legL", "legR"]
const FPS_CHOICES := [12, 24, 30, 60]

# --- palette (same family as the browser version) --------------------------
const C_BG := Color("#0b1020")
const C_PANEL := Color("#141b30")
const C_LINE := Color("#2a3550")
const C_TXT := Color("#e8eefc")
const C_DIM := Color("#93a1b8")
const C_GREEN := Color("#4ade80")
const C_BLUE := Color("#60a5fa")
const C_PINK := Color("#f472b6")
const C_AMBER := Color("#fbbf24")
const C_RED := Color("#f87171")

const SWATCHES := [
	Color("#f5cd30"), Color("#4ade80"), Color("#60a5fa"), Color("#f472b6"),
	Color("#fb923c"), Color("#a78bfa"), Color("#ffffff"), Color("#111318"),
]

# --- state ----------------------------------------------------------------
var character
var ghosts: Array = []
var camera: Camera3D
var spark: CPUParticles3D

var yaw := 0.62
var pitch := 0.06
var dist := 17.0
var cam_target := Vector3(0.0, 1.30, 0.0)

var frames: Array = []
var cur := 0
var fps := 24
var playing := false
var play_accum := 0.0
var onion_prev := 2
var onion_next := 1
var smoothness := 3
var hair := "spiky"
var hair_color := Color("#8b5a2b")
var prop := "none"

var tool := "pose"
var brush := "dip"
var brush_size := 0.24
var brush_color := Color("#f472b6")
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

var theme_res: Theme
var bold_font: FontVariation
var toast_panel: PanelContainer
var toast: Label
var toast_time := 0.0
var frame_label: Label
var play_btn: Button
var fps_btn: Button
var brush_label: Label
var tab_buttons := {}
var tab_kinds := {}
var panel_pose: Control
var panel_paint: Control
var panel_anim: Control
var panel_lib: Control
var swatch_buttons: Array = []


func _ready() -> void:
	_build_world()
	_build_character()
	if character != null and not character.is_ghost:
		character.highlight(selected)
	_build_camera()
	_setup_ui()
	_seed_frames()
	_load_current()
	_say("Drag empty space to spin  -  pinch to zoom")


# Filled in by the subclass: builds the theme and every panel.
func _setup_ui() -> void:
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()


# --- world ----------------------------------------------------------------

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#4f8fe8")
	sky_mat.sky_horizon_color = Color("#cfe6ff")
	sky_mat.sky_curve = 0.15
	sky_mat.ground_bottom_color = Color("#3f9c58")
	sky_mat.ground_horizon_color = Color("#cfe6ff")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.15
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -34.0, 0.0)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	add_child(sun)

	# a soft second light so the shaded side never goes black
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(38.0, 148.0, 0.0)
	fill.light_energy = 0.45
	fill.light_color = Color("#cfe0ff")
	fill.shadow_enabled = false
	add_child(fill)

	var plate := MeshInstance3D.new()
	plate.mesh = _mesh_box(Vector3(34.0, 0.7, 34.0), 0.25, Color("#4ade80"))
	var plate_mat := StandardMaterial3D.new()
	plate_mat.vertex_color_use_as_albedo = true
	plate_mat.vertex_color_is_srgb = true
	plate_mat.roughness = 0.7
	plate.material_override = plate_mat
	plate.position = Vector3(0.0, -0.35, 0.0)
	add_child(plate)

	var tile_cols := [C_AMBER, C_PINK, C_BLUE, Color("#c084fc")]
	for i in 10:
		var a := TAU * float(i) / 10.0
		var tile := MeshInstance3D.new()
		tile.mesh = _mesh_box(Vector3(1.7, 0.16, 1.7), 0.55, tile_cols[i % 4])
		var tile_mat := StandardMaterial3D.new()
		tile_mat.vertex_color_use_as_albedo = true
		tile_mat.vertex_color_is_srgb = true
		tile_mat.roughness = 0.6
		tile.material_override = tile_mat
		tile.position = Vector3(cos(a) * 4.6, 0.08, sin(a) * 4.6)
		tile.rotation.y = -a
		add_child(tile)

	# puffy clouds, far away, just to make the sky friendly
	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.albedo_color = Color(1, 1, 1, 0.96)
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	for c in [Vector3(-16, 15, -26), Vector3(13, 18, -30), Vector3(2, 21, -38)]:
		var puff := Node3D.new()
		puff.position = c
		for i in 4:
			var b := MeshInstance3D.new()
			b.mesh = _mesh_ball(1.5 + float(i % 3) * 0.6, Color.WHITE)
			b.material_override = cloud_mat
			b.position = Vector3((float(i) - 1.5) * 1.7, float(i % 2) * 0.4, 0.0)
			b.scale = Vector3(1.0, 0.62, 1.0)
			puff.add_child(b)
		add_child(puff)

	var sun_ball := MeshInstance3D.new()
	sun_ball.mesh = _mesh_ball(2.6, Color("#fff3b0"))
	var sun_mat := StandardMaterial3D.new()
	sun_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sun_mat.albedo_color = Color("#fff3b0")
	sun_ball.material_override = sun_mat
	sun_ball.position = Vector3(-22.0, 24.0, -40.0)
	add_child(sun_ball)

	spark = CPUParticles3D.new()
	spark.amount = 12
	spark.lifetime = 0.5
	spark.one_shot = true
	spark.emitting = false
	spark.explosiveness = 0.9
	spark.direction = Vector3(0.0, 1.0, 0.0)
	spark.spread = 80.0
	spark.initial_velocity_min = 1.4
	spark.initial_velocity_max = 3.4
	spark.gravity = Vector3(0.0, -5.0, 0.0)
	spark.scale_amount_min = 0.4
	spark.scale_amount_max = 1.1
	var qm := QuadMesh.new()
	qm.size = Vector2(0.11, 0.11)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.albedo_color = Color(1.0, 0.95, 0.6, 0.95)
	qm.material = sm
	spark.mesh = qm
	add_child(spark)


func _mesh_box(size: Vector3, roundness: float, color: Color) -> ArrayMesh:
	var data: Dictionary = MeshKitRef.rounded_box(size, roundness, 10, color)
	var mesh := MeshKitRef.build_mesh(data["arrays"])
	return mesh


func _mesh_ball(radius: float, color: Color) -> ArrayMesh:
	var data: Dictionary = MeshKitRef.ball(radius, 16, 10, color)
	return MeshKitRef.build_mesh(data["arrays"])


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
	camera.far = 300.0

	add_child(camera)
	_update_camera()


func _update_camera() -> void:
	var cp := cos(pitch)
	var offset := Vector3(sin(yaw) * cp, sin(pitch), cos(yaw) * cp) * dist
	camera.position = cam_target + offset
	camera.look_at(cam_target, Vector3.UP)


func _rotate_camera(dyaw: float, dpitch: float) -> void:
	yaw += dyaw
	pitch = clampf(pitch + dpitch, -0.25, 1.05)
	_update_camera()


func _reset_view() -> void:
	yaw = 0.62
	pitch = 0.06
	dist = 17.0
	_update_camera()
	_say("View reset")


# --- frames ---------------------------------------------------------------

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
		pose["armR"] = {"x": 0.0, "y": 0.0, "z": -30.0 - arc * 105.0}
		pose["armL"] = {"x": 0.0, "y": 0.0, "z": 12.0}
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
	if playing:
		for g in ghosts:
			g.visible = false
	else:
		_update_onion()
	_update_labels()


func _cycle_fps() -> void:
	var idx := FPS_CHOICES.find(fps)
	idx = (idx + 1) % FPS_CHOICES.size()
	fps = FPS_CHOICES[idx]
	_update_labels()
	_say("%d frames per second" % fps)


func _update_onion() -> void:
	if playing:
		for g in ghosts:
			g.visible = false
		return
	for g in ghosts:
		g.visible = false
	var slot := 0
	for i in range(1, onion_prev + 1):
		var idx: int = cur - i
		if idx < 0 or slot >= 4:
			break
		var g = ghosts[slot]
		g.set_ghost_color(Color(1.0, 0.28, 0.32, maxf(0.08, 0.30 - 0.06 * float(i - 1))))
		g.apply_frame(frames[idx])
		g.visible = true
		slot += 1
	for i in range(1, onion_next + 1):
		var idx: int = cur + i
		if idx >= frames.size() or slot >= 8:
			break
		var g = ghosts[slot]
		g.set_ghost_color(Color(0.28, 0.52, 1.0, maxf(0.08, 0.30 - 0.06 * float(i - 1))))
		g.apply_frame(frames[idx])
		g.visible = true
		slot += 1


func _update_labels() -> void:
	if frame_label != null:
		frame_label.text = "Frame %d / %d" % [cur + 1, frames.size()]
	if play_btn != null:
		play_btn.text = "Stop" if playing else "Play"
	if fps_btn != null:
		fps_btn.text = "%d fps" % fps


func _process(delta: float) -> void:
	if toast_time > 0.0:
		toast_time -= delta
		if toast_time <= 0.0 and toast_panel != null:
			toast_panel.visible = false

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


# --- picking --------------------------------------------------------------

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
		Vector2(0, 18), Vector2(0, -18), Vector2(18, 0), Vector2(-18, 0),
		Vector2(13, 13), Vector2(-13, -13), Vector2(13, -13), Vector2(-13, 13),
	]
	for o in offsets:
		var h := _raycast_at(screen + o)
		if not h.is_empty():
			return h
	return {}


# --- input ----------------------------------------------------------------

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
			dist = clampf(dist * 0.9, 4.5, 30.0)
			_update_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			dist = clampf(dist * 1.1, 4.5, 30.0)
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
		elif tool == "pose":
			var hit := _pick(pos)
			if hit.is_empty():
				mode = "orbit"
			else:
				mode = "pose"
				pose_joint = str(hit["part"])
				selected = pose_joint
				if character != null:
					character.highlight(selected)
		else:
			mode = "orbit"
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
			dist = clampf(dist * (pinch_base / d), 4.5, 30.0)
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
		_rotate_camera(-delta.x * 0.007, delta.y * 0.005)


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
	if character != null:
		character.highlight(selected)
	_say("Selected %s" % _nice(selected))


func _pinch_distance() -> float:
	var pts: Array = touch_pts.values()
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


# --- painting -------------------------------------------------------------

func _brush_def(name: String) -> Dictionary:
	if name == "air":
		return {"hard": 0.18, "size": 1.5, "alpha": 0.4}
	if name == "marker":
		return {"hard": 0.55, "size": 1.15, "alpha": 1.0}
	return {"hard": 0.92, "size": 1.0, "alpha": 1.0}


func _brush_radius(pressure: float, speed: float) -> float:
	var def := _brush_def(brush)
	var base: float = brush_size * float(def["size"])
	if pressure > 0.05 and pressure < 0.995:
		base *= lerpf(0.5, 1.15, clampf(pressure, 0.0, 1.0))
	else:
		var fast := clampf((speed - 250.0) / 2400.0, 0.0, 1.0)
		base *= lerpf(1.0, 0.6, fast)
	# thin start so the stroke tapers in like a dip pen
	base *= lerpf(0.5, 1.0, clampf(stroke_time / 0.12, 0.0, 1.0))
	return maxf(0.045, base)


func _begin_stroke(screen: Vector2) -> bool:
	var hit := _pick(screen)
	if hit.is_empty():
		return false
	stroke_part = str(hit["part"])
	selected = stroke_part
	if character != null:
		character.highlight(selected)
	stroke_local = character.world_to_part_local(stroke_part, hit["world"])
	stroke_time = 0.0
	var def := _brush_def(brush)
	stroke_radius = _brush_radius(1.0, 0.0) * 0.6
	stroke_color = brush_color
	stroke_color.a = float(def["alpha"])
	# Keep the hardness the user chose with the slider instead of resetting it
	# to the brush preset on every stroke, so the Hardness control actually works.
	character.begin_stroke(stroke_part)
	character.paint_segment(stroke_part, stroke_local, stroke_local + Vector3(0.004, 0.0, 0.0),
		stroke_radius * 0.5, stroke_radius, stroke_color)
	_sparkle(hit["world"])
	return true


func _paint_to(screen: Vector2, pressure: float, speed: float) -> void:
	if stroke_part == "":
		return
	var hit := _pick(screen)
	if hit.is_empty():
		return
	if str(hit["part"]) != stroke_part:
		return  # locked to the part the stroke started on
	var target: Vector3 = character.world_to_part_local(stroke_part, hit["world"])
	var r := _brush_radius(pressure, speed)
	var d := stroke_local.distance_to(target)
	if d < 0.0008:
		return
	var steps := clampi(int(ceil(d / 0.09)), 1, 10)
	var prev := stroke_local
	var prev_r := stroke_radius
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var p: Vector3 = stroke_local.lerp(target, t)
		var rr: float = lerpf(prev_r, r, t)
		character.paint_segment(stroke_part, prev, p, prev_r, rr, stroke_color)
		prev = p
		prev_r = rr
	stroke_local = target
	stroke_radius = r
	_sparkle(hit["world"])


func _end_stroke() -> void:
	if stroke_active and stroke_part != "":
		var tail := stroke_local + Vector3(0.005, 0.005, 0.0)
		character.paint_segment(stroke_part, stroke_local, tail, stroke_radius, stroke_radius * 0.25, stroke_color)
	stroke_active = false
	stroke_part = ""


func _sparkle(pos: Vector3) -> void:
	if spark == null:
		return
	spark.position = pos
	spark.color = brush_color.lightened(0.25)
	spark.restart()
	spark.emitting = true


func _set_brush(name: String) -> void:
	brush = name
	var def := _brush_def(name)
	if brush_label != null:
		brush_label.text = "Brush: %s" % name.capitalize()
	_say("%s brush" % name.capitalize())


func _set_colour(c: Color, index: int) -> void:
	brush_color = c
	_mark_swatch(index)


func _mark_swatch(index: int) -> void:
	for i in swatch_buttons.size():
		var b: Button = swatch_buttons[i]
		var c: Color = SWATCHES[i] if i < SWATCHES.size() else Color.WHITE
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(16)
		if i == index:
			sb.set_border_width_all(4)
			sb.border_color = Color.WHITE
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _bucket() -> void:
	character.bucket_fill(selected, brush_color)
	_say("Filled %s" % _nice(selected))


func _undo() -> void:
	if character.paint_undo():
		_say("Undid the last stroke")
		return
	_say("Nothing to undo")


func _clear_paint() -> void:
	character.paint_clear()
	_say("Paint cleared")


# --- checks / exports -----------------------------------------------------

func _check() -> void:
	var tris: int = character.triangle_count()
	var verdict := "light enough for phones" if tris < 60000 else "a bit heavy - lower smoothness"
	_say("%d parts - %d triangles - %s" % [PART_LIST.size(), tris, verdict])


func _export_png() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_say("Could not read the screen")
		return
	var name := "FrameForge_%02d.png" % (cur + 1)
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if dir != "":
		if img.save_png(dir.path_join(name)) == OK:
			_say("Saved to Pictures / %s" % name)
			return
	DirAccess.make_dir_recursive_absolute("user://captures")
	if img.save_png("user://captures/" + name) == OK:
		_say("Saved inside the app: %s" % name)
	else:
		_say("Could not save the picture")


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
	toast_time = 3.5
	if toast_panel != null:
		toast_panel.visible = true
