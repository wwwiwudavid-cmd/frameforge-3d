extends Node3D

# ForgeCharacter - the chunky toy figure, built entirely in code.
#
# Joint pivots match the classic R6 layout (root, torso, head, two arms, two
# legs) so rotating a joint swings the limb from its shoulder or hip.
#
# Painting is stored in the vertex colours of each part's geometry: the brush is
# measured in 3D space, so strokes are seamless over round parts and away from
# any UV seam or pole. Nothing here needs a big custom shader, which is what
# keeps it working on old 32-bit phones.

const MeshKit := preload("res://scripts/meshkit.gd")

const PART_LIST := ["head", "torso", "armL", "armR", "legL", "legR"]
const SEGMENTS := 22
const MAX_UNDO := 20

const C_SKIN := Color("#f5cd30")
const C_SHIRT := Color("#0d69ac")
const C_PANTS := Color("#3b82f6")
const C_SHOE := Color("#1e293b")
const C_DARK := Color("#111318")
const C_WHITE := Color("#ffffff")

var is_ghost := false
var ghost_solor := Color(1.0, 0.30, 0.34, 0.22)
var smoothness := 3
var hair := "spiky"
var hair_color := Color("#8b5a2b")
var prop := "none"
var paint_hardness := 0.9

var joints := {}
var mesh_nodes := {}
var materials := {}
var specs := {}
var paint := {}
var base_colors := {}
var undo_stack: Array = []

var dirty := {}
var detail_nodes: Array = []
var detail_materials: Array = []


func _ready() -> void:
	build()


func build() -> void:
	for c in get_children():
		c.queue_free()
	joints.clear()
	mesh_nodes.clear()
	materials.clear()
	specs.clear()
	paint.clear()
	base_colors.clear()
	undo_stack.clear()
	dirty.clear()
	detail_nodes.clear()
	detail_materials.clear()

	# --- skeleton -----------------------------------------------------------
	var torso_j := _joint("torso", self, Vector3(0.0, 2.0, 0.0))
	var head_j := _joint("head", torso_j, Vector3(0.0, 2.6, 0.0))
	var arm_l := _joint("armL", torso_j, Vector3(-1.45, 2.0, 0.0))
	var arm_r := _joint("armR", torso_j, Vector3(1.45, 2.0, 0.0))
	var leg_l := _joint("legL", self, Vector3(-0.5, 2.0, 0.0))
	var leg_r := _joint("legR", self, Vector3(0.5, 2.0, 0.0))

	# --- paintable parts ---------------------------------------------------
	_add_part("torso", torso_j, Vector3(2.0, 2.0, 1.0), Vector3(0.0, 1.0, 0.0), C_SHIRT)
	_add_part("head", head_j, Vector3(1.34, 1.3, 1.34), Vector3.ZERO, C_SKIN)
	_add_part("armL", arm_l, Vector3(0.86, 2.0, 0.94), Vector3(0.0, -1.0, 0.0), C_SKIN)
	_add_part("armR", arm_r, Vector3(0.86, 2.0, 0.94), Vector3(0.0, -1.0, 0.0), C_SKIN)
	_add_part("legL", leg_l, Vector3(0.95, 2.0, 1.0), Vector3(0.0, -1.0, 0.0), C_PANTS)
	_add_part("legR", leg_r, Vector3(0.95, 2.0, 1.0), Vector3(0.0, -1.0, 0.0), C_PANTS)

	_rebuild_details()


# --- materials -------------------------------------------------------------

func _make_color_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_BACK
	if is_ghost:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_BACK
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


func _make_part_material() -> StandardMaterial3D:
	if is_ghost:
		return _make_color_material(ghost_color)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.62
	m.metallic = 0.0
	# Front faces only: keeps the model looking solid (no see-through backfaces)
	# while the mesh kit's winding check keeps every face front-facing.
	m.cull_mode = BaseMaterial3D.CULL_BACK
	return m


# --- construction ----------------------------------------------------------

func _joint(part: String, parent: Node3D, pos: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = part
	pivot.position = pos
	parent.add_child(pivot)
	joints[part] = pivot
	return pivot


func _roundness(part: String = "") -> float:
	var r := clampf(float(smoothness) / 5.0, 0.0, 1.0) * 0.85
	if part == "head":
		r += 0.12
	return clampf(r, 0.0, 1.0)


func _add_part(part: String, joint: Node3D, size: Vector3, offset: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.name = part
	mi.position = offset
	joint.add_child(mi)
	mesh_nodes[part] = mi
	specs[part] = {"size": size, "offset": offset}
	base_colors[part] = color
	materials[part] = _make_part_material()
	mi.material_override = materials[part]
	_apply_mesh(part)
	_add_collider(joint, part, offset, size)


func _apply_mesh(part: String) -> void:
	if not specs.has(part) or not mesh_nodes.has(part):
		return
	var spec: Dictionary = specs[part]
	var size: Vector3 = spec["size"]
	var data: Dictionary = MeshKit.rounded_box(size, _roundness(part), SEGMENTS, base_colors[part])
	var verts: PackedVector3Array = data["vertices"]
	var old = paint.get(part, null)
	if old != null and (old["colors"] as PackedColorArray).size() == verts.size():
		# keep the art when only the roundness changed
		data["colors"] = old["colors"]
		data["mask"] = old["mask"]
	else:
		var mask := PackedFloat32Array()
		mask.resize(verts.size())
		data["mask"] = mask
	data["mesh"] = null
	paint[part] = data
	_upload(part)


func _upload(part: String) -> void:
	var d = paint.get(part, null)
	if d == null or not mesh_nodes.has(part):
		return
	d["arrays"][Mesh.ARRAY_COLOR] = d["colors"]
	var mi: MeshInstance3D = mesh_nodes[part]
	# Always build a fresh ArrayMesh. Reusing one ArrayMesh through
	# clear_surfaces()/add_surface_from_arrays() leaves the GL Compatibility
	# rendering server with stale vertex data (normals/colours), which shows up
	# as black or brown surfaces when the model is rotated.
	var mesh = MeshKit.build_mesh(d["arrays"])
	d["mesh"] = mesh
	mi.mesh = mesh


func _add_collider(joint: Node3D, part: String, offset: Vector3, size: Vector3) -> void:
	if is_ghost:
		return
	var body := StaticBody3D.new()
	body.name = part + "_body"
	body.set_meta("part", part)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size * 0.96
	cs.shape = shape
	cs.position = offset
	body.add_child(cs)
	joint.add_child(body)


func _add_detail(parent: Node3D, data: Dictionary, pos: Vector3, color: Color, scale_v: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mat := _make_color_material(color)
	detail_materials.append(mat)
	mi.mesh = MeshKit.build_mesh(data["arrays"])
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale_v
	parent.add_child(mi)
	detail_nodes.append(mi)
	return mi


func _rebuild_details() -> void:
	for n in detail_nodes:
		if is_instance_valid(n):
			n.queue_free()
	detail_nodes.clear()
	detail_materials.clear()
	if not joints.has("head"):
		return

	var torso_j: Node3D = joints["torso"]
	var head_j: Node3D = joints["head"]
	var arm_r: Node3D = joints["armR"]

	if not is_ghost:
		# shirt stripe down the front
		_add_detail(torso_j, MeshKit.rounded_box(Vector3(0.26, 1.7, 0.14), 0.5, 8, C_WHITE),
			Vector3(0.0, 1.0, 0.48), C_WHITE)

	# hands and shoes
	for arm in ["armL", "armR"]:
		if joints.has(arm):
			_add_detail(joints[arm], MeshKit.ball(0.27, 14, 10, C_SKIN), Vector3(0.0, -2.05, 0.0), C_SKIN,
				Vector3(1.0, 0.95, 1.0))
	for leg in ["legL", "legR"]:
		if joints.has(leg):
			_add_detail(joints[leg], MeshKit.rounded_box(Vector3(0.98, 0.38, 1.18), 0.45, 10, C_SHOE),
				Vector3(0.0, -1.83, 0.07), C_SHOE)

	# face - the head front surface is at z = 0.67, so everything sits proud of it
	var eye := MeshKit.ball(0.105, 12, 8, C_DARK)
	var glint := MeshKit.ball(0.032, 8, 6, C_WHITE)
	for sx in [-1.0, 1.0]:
		_add_detail(head_j, eye, Vector3(0.23 * sx, 0.12, 0.63), C_DARK, Vector3(1.0, 1.25, 0.6))
		_add_detail(head_j, glint, Vector3(0.2 * sx, 0.18, 0.69), C_WHITE)
	# smile made of three dots
	var smile := MeshKit.ball(0.058, 10, 8, C_DARK)
	_add_detail(head_j, smile, Vector3(-0.115, -0.13, 0.655), C_DARK)
	_add_detail(head_j, smile, Vector3(0.0, -0.185, 0.66), C_DARK)
	_add_detail(head_j, smile, Vector3(0.115, -0.13, 0.655), C_DARK)
	var blush := MeshKit.ball(0.12, 10, 8, Color("#f87171"))
	for sx in [-1.0, 1.0]:
		_add_detail(head_j, blush, Vector3(0.44 * sx, -0.04, 0.6), Color("#f87171"), Vector3(1.0, 0.72, 0.45))

	_rebuild_hair()
	_rebuild_prop()


func _rebuild_hair() -> void:
	for n in detail_nodes.duplicate():
		if is_instance_valid(n) and n.has_meta("hair"):
			n.queue_free()
			detail_nodes.erase(n)
	if not joints.has("head") or hair == "none":
		return
	var head_j: Node3D = joints["head"]
	var mat := _make_color_material(hair_color)
	detail_materials.append(mat)

	var cap := MeshInstance3D.new()
	cap.set_meta("hair", true)
	cap.mesh = MeshKit.build_mesh(MeshKit.ball(0.74, 18, 12, hair_color)["arrays"])
	cap.material_override = mat
	cap.position = Vector3(0.0, 0.66, -0.02)
	cap.scale = Vector3(1.05, 0.5, 1.05)
	head_j.add_child(cap)
	detail_nodes.append(cap)

	if hair == "spiky":
		var spike := MeshKit.cone(0.2, 0.58, hair_color)
		for i in 7:
			var a := TAU * float(i) / 7.0
			var s := MeshInstance3D.new()
			s.set_meta("hair", true)
			s.mesh = MeshKit.build_mesh(spike["arrays"])
			s.material_override = mat
			s.position = Vector3(cos(a) * 0.3, 0.84, sin(a) * 0.3)
			s.rotation = Vector3(cos(a) * 0.45, 0.0, -sin(a) * 0.45)
			head_j.add_child(s)
			detail_nodes.append(s)
	elif hair == "bob":
		for sx in [-1.0, 1.0]:
			var side := MeshInstance3D.new()
			side.set_meta("hair", true)
			side.mesh = MeshKit.build_mesh(MeshKit.ball(0.32, 14, 10, hair_color)["arrays"])
			side.material_override = mat
			side.position = Vector3(0.55 * sx, -0.12, 0.02)
			side.scale = Vector3(0.75, 1.2, 0.9)
			head_j.add_child(side)
			detail_nodes.append(side)
	elif hair == "bun":
		var bun := MeshInstance3D.new()
		bun.set_meta("hair", true)
		bun.mesh = MeshKit.build_mesh(MeshKit.ball(0.28, 14, 10, hair_color)["arrays"])
		bun.material_override = mat
		bun.position = Vector3(0.0, 0.62, -0.55)
		head_j.add_child(bun)
		detail_nodes.append(bun)


func _rebuild_prop() -> void:
	for n in detail_nodes.duplicate():
		if is_instance_valid(n) and n.has_meta("prop"):
			n.queue_free()
			detail_nodes.erase(n)
	if prop == "none" or not joints.has("head"):
		return
	var head_j: Node3D = joints["head"]
	var arm_r: Node3D = joints["armR"]

	if prop == "hat":
		var hat := MeshInstance3D.new()
		hat.set_meta("prop", true)
		hat.mesh = MeshKit.build_mesh(MeshKit.cone(0.55, 0.95, Color("#7c3aed"))["arrays"])
		hat.material_override = _make_color_material(Color("#7c3aed"))
		detail_materials.append(hat.material_override)
		hat.position = Vector3(0.0, 0.95, 0.0)
		head_j.add_child(hat)
		detail_nodes.append(hat)
		return

	if prop == "sword":
		for info in [
			{"data": MeshKit.rounded_box(Vector3(0.13, 1.5, 0.13), 0.5, 8, Color("#cbd5e1")),
				"pos": Vector3(0.0, -2.6, 0.0), "col": Color("#cbd5e1")},
			{"data": MeshKit.rounded_box(Vector3(0.62, 0.14, 0.2), 0.5, 8, Color("#8b5a2b")),
				"pos": Vector3(0.0, -3.3, 0.0), "col": Color("#8b5a2b")},
		]:
			var mi := MeshInstance3D.new()
			mi.set_meta("prop", true)
			mi.mesh = MeshKit.build_mesh(info["data"]["arrays"])
			mi.material_override = _make_color_material(info["col"])
			detail_materials.append(mi.material_override)
			mi.position = info["pos"]
			arm_r.add_child(mi)
			detail_nodes.append(mi)
	elif prop == "ball":
		var ball := MeshInstance3D.new()
		ball.set_meta("prop", true)
		ball.mesh = MeshKit.build_mesh(MeshKit.ball(0.32, 16, 12, Color("#fb923c"))["arrays"])
		ball.material_override = _make_color_material(Color("#fb923c"))
		detail_materials.append(ball.material_override)
		ball.position = Vector3(0.0, -2.4, 0.0)
		arm_r.add_child(ball)
		detail_nodes.append(ball)


# --- painting --------------------------------------------------------------

func _process(_delta: float) -> void:
	if dirty.is_empty():
		return
	for part in dirty.keys():
		_upload(part)
	dirty.clear()


func begin_stroke(part: String) -> void:
	if is_ghost or not paint.has(part):
		return
	var d: Dictionary = paint[part]
	undo_stack.push_back({
		"part": part,
		"colors": (d["colors"] as PackedColorArray).duplicate(),
		"mask": (d["mask"] as PackedFloat32Array).duplicate(),
	})
	if undo_stack.size() > MAX_UNDO:
		undo_stack.pop_front()


func paint_segment(part: String, a: Vector3, b: Vector3, ra: float, rb: float, col: Color) -> bool:
	if is_ghost or not paint.has(part):
		return false
	var d: Dictionary = paint[part]
	var verts: PackedVector3Array = d["vertices"]
	var cols: PackedColorArray = d["colors"]
	var mask: PackedFloat32Array = d["mask"]
	var ba: Vector3 = b - a
	var l2: float = maxf(ba.length_squared(), 0.000001)
	# "edge" is the share of the brush radius that fades out. A dip pen is
	# almost solid all the way to its rim, an airbrush fades from the middle.
	var edge: float = lerpf(0.8, 0.03, clampf(paint_hardness, 0.0, 1.0))
	var alpha: float = clampf(col.a, 0.0, 1.0)
	# cheap bounding-sphere reject keeps a stroke light on a slow phone
	var mid: Vector3 = (a + b) * 0.5
	var reach: float = maxf(ra, rb) + ba.length() * 0.5
	var lim: float = reach * reach
	var changed := false
	for i in verts.size():
		var dv: Vector3 = verts[i] - mid
		if dv.length_squared() > lim:
			continue
		var pa: Vector3 = verts[i] - a
		var h: float = clampf(pa.dot(ba) / l2, 0.0, 1.0)
		var rr: float = lerpf(ra, rb, h)
		if rr <= 0.0001:
			continue
		var dist: float = (pa - ba * h).length()
		if dist >= rr:
			continue
		var t: float = 1.0 - dist / rr
		var m: float = 1.0 if t >= edge else smoothstep(0.0, edge, t)
		m = clampf(m * alpha, 0.0, 1.0)
		if m <= 0.004:
			continue
		var c: Color = cols[i]
		cols[i] = Color(
			lerpf(c.r, col.r, m),
			lerpf(c.g, col.g, m),
			lerpf(c.b, col.b, m),
			1.0)
		mask[i] = maxf(mask[i], m)
		changed = true
	if not changed:
		# a brush smaller than the gaps between vertices should still leave a
		# dot: colour the single nearest vertex solidly.
		var best := -1
		var best_d := 0.0
		var reach2: float = maxf(reach * 2.4, 0.05)
		for i in verts.size():
			var d2: float = (verts[i] - mid).length_squared()
			if d2 <= reach2 * reach2 and (best < 0 or d2 < best_d):
				best = i
				best_d = d2
		if best >= 0:
			cols[best] = Color(col.r, col.g, col.b, 1.0)
			mask[best] = 1.0
			changed = true
	if changed:
		d["colors"] = cols
		d["mask"] = mask
		dirty[part] = true
	return changed


func paint_undo() -> bool:
	if undo_stack.is_empty():
		return false
	var e: Dictionary = undo_stack.pop_back()
	var part: String = e["part"]
	if not paint.has(part):
		return false
	var d: Dictionary = paint[part]
	d["colors"] = e["colors"]
	d["mask"] = e["mask"]
	dirty[part] = true
	return true


func undo_count() -> int:
	return undo_stack.size()


func paint_clear() -> void:
	for part in PART_LIST:
		if not paint.has(part):
			continue
		begin_stroke(part)
		var d: Dictionary = paint[part]
		var cols := PackedColorArray()
		cols.resize((d["vertices"] as PackedVector3Array).size())
		cols.fill(base_colors.get(part, Color.WHITE))
		var mask := PackedFloat32Array()
		mask.resize(cols.size())
		d["colors"] = cols
		d["mask"] = mask
		dirty[part] = true


func paint_count() -> int:
	return undo_stack.size()


func set_paint_hardness(v: float) -> void:
	paint_hardness = clampf(v, 0.0, 1.0)


# --- runtime api -----------------------------------------------------------

func set_smoothness(v: int) -> void:
	smoothness = max(0, v)
	for part in specs:
		_apply_mesh(part)
	_rebuild_details()


func set_hair(style: String) -> void:
	hair = style
	_rebuild_hair()


func set_hair_color(c: Color) -> void:
	hair_color = c
	_rebuild_hair()


func set_prop(prop_name: String) -> void:
	prop = prop_name
	_rebuild_prop()


func highlight(part: String) -> void:
	if is_ghost:
		return
	for p in materials:
		var m = materials[p]
		if m is StandardMaterial3D:
			if p == part:
				m.emission_enabled = true
				m.emission = Color(1.0, 0.55, 0.15)
				m.emission_energy_multiplier = 1.1
			else:
				m.emission_enabled = false
				m.emission_energy_multiplier = 0.0


func set_ghost_color(c: Color) -> void:
	ghost_color = c
	for part in materials:
		var m = materials[part]
		if m is StandardMaterial3D:
			m.albedo_color = c
	for m in detail_materials:
		if is_instance_valid(m):
			m.albedo_color = c


func set_part_color(part: String, c: Color) -> void:
	if is_ghost or not paint.has(part):
		return
	base_colors[part] = c
	var d: Dictionary = paint[part]
	var cols: PackedColorArray = d["colors"]
	var mask: PackedFloat32Array = d["mask"]
	for i in cols.size():
		if mask[i] < 0.02:
			cols[i] = c
	d["colors"] = cols
	dirty[part] = true


func bucket_fill(part: String, c: Color) -> void:
	if is_ghost or not paint.has(part):
		return
	begin_stroke(part)
	var d: Dictionary = paint[part]
	var cols := PackedColorArray()
	cols.resize((d["vertices"] as PackedVector3Array).size())
	cols.fill(c)
	var mask := PackedFloat32Array()
	mask.resize(cols.size())
	d["colors"] = cols
	d["mask"] = mask
	base_colors[part] = c
	dirty[part] = true


func part_color(part: String) -> Color:
	return base_colors.get(part, Color.WHITE)


func world_to_part_local(part: String, world: Vector3) -> Vector3:
	if not mesh_nodes.has(part):
		return world
	var mi: MeshInstance3D = mesh_nodes[part]
	return mi.global_transform.affine_inverse() * world


func apply_pose(pose: Dictionary) -> void:
	for part in joints:
		var j: Node3D = joints[part]
		var r: Dictionary = pose.get(part, {})
		j.rotation_degrees = Vector3(
			float(r.get("x", 0.0)),
			float(r.get("y", 0.0)),
			float(r.get("z", 0.0)))


func read_pose() -> Dictionary:
	var pose := {}
	for part in PART_LIST:
		if not joints.has(part):
			continue
		var r: Vector3 = (joints[part] as Node3D).rotation_degrees
		pose[part] = {"x": r.x, "y": r.y, "z": r.z}
	return pose


func read_colors() -> Dictionary:
	var cols := {}
	for part in PART_LIST:
		if base_colors.has(part):
			cols[part] = base_colors[part]
	return cols


func apply_frame(frame: Dictionary) -> void:
	apply_pose(frame.get("pose", {}))
	if is_ghost:
		return
	var cols: Dictionary = frame.get("colors", {})
	for part in cols:
		set_part_color(part, Color(cols[part]))


func triangle_count() -> int:
	var total := 0
	for part in paint:
		total += (paint[part]["indices"] as PackedInt32Array).size() / 3
	return total
