extends Node3D

# ForgeCharacter - a blocky R6-proportioned character built entirely in code.
# Each limb is a joint (Node3D) with the mesh offset below the pivot, so
# rotating the joint swings the limb from its shoulder or hip.
# Every body part uses the paint shader, which lets the app paint directly in
# 3D space (no UVs, no seams, no pinching at the poles).

const PART_LIST := ["head", "torso", "armL", "armR", "legL", "legR"]
const PAINT_SHADER := preload("res://shaders/paint.gdshader")
const MAX_SEGMENTS := 96

var is_ghost := false
var ghost_color := Color(1.0, 0.32, 0.32, 0.32)

var smoothness := 3
var hair := "spiky"
var hair_color := Color(0.98, 0.78, 0.25)
var prop := "none"
var paint_hardness := 0.9

var body_color := Color(0.33, 0.62, 0.92)
var skin_color := Color(0.98, 0.84, 0.46)

var joints := {}
var mesh_nodes := {}
var materials := {}
var specs := {}
var paint_segments := {}

var face_root: Node3D
var hair_root: Node3D
var prop_root: Node3D


func _ready() -> void:
	build()


func build() -> void:
	for c in get_children():
		c.queue_free()
	joints.clear()
	mesh_nodes.clear()
	materials.clear()
	specs.clear()
	paint_segments.clear()

	_add_limb("legL", Vector3(-0.5, 2.0, 0.0), Vector3(1.0, 2.0, 1.0), body_color)
	_add_limb("legR", Vector3(0.5, 2.0, 0.0), Vector3(1.0, 2.0, 1.0), body_color)
	_add_box("torso", Vector3(0.0, 2.0, 0.0), Vector3(2.0, 2.0, 1.0), Vector3(0.0, 1.0, 0.0), body_color)
	_add_head()
	_add_limb("armL", Vector3(-1.5, 4.0, 0.0), Vector3(1.0, 2.0, 1.0), body_color)
	_add_limb("armR", Vector3(1.5, 4.0, 0.0), Vector3(1.0, 2.0, 1.0), body_color)

	_rebuild_face()
	_rebuild_hair()
	_rebuild_prop()


# --- materials -------------------------------------------------------------

func _zero_vec3() -> PackedVector3Array:
	var a := PackedVector3Array()
	a.resize(MAX_SEGMENTS)
	return a


func _zero_vec2() -> PackedVector2Array:
	var a := PackedVector2Array()
	a.resize(MAX_SEGMENTS)
	return a


func _zero_col() -> PackedColorArray:
	var a := PackedColorArray()
	a.resize(MAX_SEGMENTS)
	return a


func _make_color_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if is_ghost:
		m.albedo_color = ghost_color
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	else:
		m.albedo_color = c
		m.roughness = 0.55
		m.metallic = 0.0
	return m


func _make_part_material(c: Color) -> Material:
	if is_ghost:
		return _make_color_material(c)
	var sm := ShaderMaterial.new()
	sm.shader = PAINT_SHADER
	sm.set_shader_parameter("base_color", c)
	sm.set_shader_parameter("hardness", paint_hardness)
	sm.set_shader_parameter("seg_count", 0)
	sm.set_shader_parameter("seg_a", _zero_vec3())
	sm.set_shader_parameter("seg_b", _zero_vec3())
	sm.set_shader_parameter("seg_r", _zero_vec2())
	sm.set_shader_parameter("seg_col", _zero_col())
	return sm


# --- construction ----------------------------------------------------------

func _new_joint(part: String, pos: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = part
	pivot.position = pos
	add_child(pivot)
	joints[part] = pivot
	return pivot


func _new_mesh(parent: Node3D, part: String, offset: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part + "_mesh"
	mi.position = offset
	parent.add_child(mi)
	mesh_nodes[part] = mi
	materials[part] = _make_part_material(color)
	mi.material_override = materials[part]
	return mi


func _add_collider(parent: Node3D, part: String, offset: Vector3, size: Vector3) -> void:
	if is_ghost:
		return
	var body := StaticBody3D.new()
	body.name = part + "_body"
	body.set_meta("part", part)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size * 0.94
	cs.shape = shape
	cs.position = offset
	body.add_child(cs)
	parent.add_child(body)


func _add_box(part: String, pivot_pos: Vector3, size: Vector3, offset: Vector3, color: Color) -> void:
	var pivot := _new_joint(part, pivot_pos)
	_new_mesh(pivot, part, offset, color)
	specs[part] = {"size": size, "kind": "box"}
	_apply_mesh(part)
	_add_collider(pivot, part, offset, size)


func _add_limb(part: String, pivot_pos: Vector3, size: Vector3, color: Color) -> void:
	var pivot := _new_joint(part, pivot_pos)
	var offset := Vector3(0.0, -size.y * 0.5, 0.0)
	_new_mesh(pivot, part, offset, color)
	specs[part] = {"size": size, "kind": "limb"}
	_apply_mesh(part)
	_add_collider(pivot, part, offset, size)


func _add_head() -> void:
	var pivot := _new_joint("head", Vector3(0.0, 4.0, 0.0))
	var size := Vector3(1.25, 1.25, 1.25)
	_new_mesh(pivot, "head", Vector3(0.0, 0.65, 0.0), skin_color)
	specs["head"] = {"size": size, "kind": "head"}
	_apply_mesh("head")
	_add_collider(pivot, "head", Vector3(0.0, 0.65, 0.0), size)


func _apply_mesh(part: String) -> void:
	if not specs.has(part) or not mesh_nodes.has(part):
		return
	var spec: Dictionary = specs[part]
	var size: Vector3 = spec["size"]
	var kind: String = spec["kind"]
	var mi: MeshInstance3D = mesh_nodes[part]

	if kind == "head":
		var sphere := SphereMesh.new()
		sphere.radius = size.x * 0.5
		sphere.height = size.y
		sphere.radial_segments = 12 + smoothness * 6
		sphere.rings = 6 + smoothness * 3
		mi.mesh = sphere
	elif kind == "limb" and smoothness > 0:
		var caps := CapsuleMesh.new()
		caps.radius = min(size.x, size.z) * 0.5
		caps.height = max(size.y, caps.radius * 2.0)
		caps.radial_segments = 6 + smoothness * 4
		caps.rings = 2 + smoothness * 2
		mi.mesh = caps
	else:
		var box := BoxMesh.new()
		box.size = size
		mi.mesh = box


func _rebuild_face() -> void:
	if face_root != null and is_instance_valid(face_root):
		face_root.queue_free()
	if not joints.has("head"):
		return
	face_root = Node3D.new()
	face_root.name = "face"
	joints["head"].add_child(face_root)

	var eye_mat := _make_color_material(Color(0.08, 0.09, 0.12))
	for sx in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.15, 0.22, 0.10)
		eye.mesh = em
		eye.material_override = eye_mat
		eye.position = Vector3(0.22 * sx, 0.82, 0.56)
		face_root.add_child(eye)

	var mouth := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(0.36, 0.08, 0.10)
	mouth.mesh = mm
	mouth.material_override = eye_mat
	mouth.position = Vector3(0.0, 0.48, 0.56)
	face_root.add_child(mouth)


func _rebuild_hair() -> void:
	if hair_root != null and is_instance_valid(hair_root):
		hair_root.queue_free()
	if not joints.has("head"):
		return
	hair_root = Node3D.new()
	hair_root.name = "hair"
	hair_root.position = Vector3(0.0, 0.65, 0.0)
	joints["head"].add_child(hair_root)

	if hair == "none":
		return

	var mat := _make_color_material(hair_color)

	if hair == "spiky":
		for i in 6:
			var spike := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.2
			cm.height = 0.55
			cm.radial_segments = 8
			cm.rings = 1
			spike.mesh = cm
			spike.material_override = mat
			var a := TAU * float(i) / 6.0
			spike.position = Vector3(cos(a) * 0.28, 0.55, sin(a) * 0.28)
			spike.rotation = Vector3(cos(a) * 0.35, 0.0, -sin(a) * 0.35)
			hair_root.add_child(spike)
		var top := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.0
		tm.bottom_radius = 0.26
		tm.height = 0.5
		tm.radial_segments = 8
		tm.rings = 1
		top.mesh = tm
		top.material_override = mat
		top.position = Vector3(0.0, 0.72, 0.0)
		hair_root.add_child(top)
	elif hair == "bob":
		var cap := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.62
		cm.bottom_radius = 0.72
		cm.height = 0.55
		cm.radial_segments = 18
		cm.rings = 1
		cap.mesh = cm
		cap.material_override = mat
		cap.position = Vector3(0.0, 0.35, 0.0)
		hair_root.add_child(cap)
	elif hair == "bun":
		var bun := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.3
		sm.height = 0.6
		sm.radial_segments = 16
		sm.rings = 8
		bun.mesh = sm
		bun.material_override = mat
		bun.position = Vector3(0.0, 0.72, -0.12)
		hair_root.add_child(bun)


func _rebuild_prop() -> void:
	if prop_root != null and is_instance_valid(prop_root):
		prop_root.queue_free()
	prop_root = Node3D.new()
	prop_root.name = "prop"

	if prop == "hat" and joints.has("head"):
		prop_root.position = Vector3(0.0, 0.65, 0.0)
		joints["head"].add_child(prop_root)
		var hat := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.62
		cone.height = 1.0
		cone.radial_segments = 14
		cone.rings = 1
		hat.mesh = cone
		hat.material_override = _make_color_material(Color(0.35, 0.25, 0.65))
		hat.position = Vector3(0.0, 1.0, 0.0)
		prop_root.add_child(hat)
		return

	if not joints.has("armR"):
		return
	prop_root.position = Vector3(0.0, -2.0, 0.0)
	joints["armR"].add_child(prop_root)

	if prop == "sword":
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 1.5, 0.14)
		blade.mesh = bm
		blade.material_override = _make_color_material(Color(0.82, 0.86, 0.95))
		blade.position = Vector3(0.0, 0.95, 0.0)
		prop_root.add_child(blade)
		var guard := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.6, 0.12, 0.18)
		guard.mesh = gm
		guard.material_override = _make_color_material(Color(0.55, 0.36, 0.18))
		guard.position = Vector3(0.0, 0.3, 0.0)
		prop_root.add_child(guard)
	elif prop == "ball":
		var ball := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.34
		sm.height = 0.68
		sm.radial_segments = 18
		sm.rings = 10
		ball.mesh = sm
		ball.material_override = _make_color_material(Color(0.95, 0.55, 0.2))
		ball.position = Vector3(0.0, -0.4, 0.0)
		prop_root.add_child(ball)


# --- painting --------------------------------------------------------------

func paint_segment(part: String, a: Vector3, b: Vector3, ra: float, rb: float, col: Color) -> bool:
	if is_ghost or not materials.has(part):
		return false
	var mat = materials[part]
	if not (mat is ShaderMaterial):
		return false
	var arr: Array = paint_segments.get(part, [])
	var merged := false
	if arr.size() > 0:
		var last: Dictionary = arr[arr.size() - 1]
		var dir_old: Vector3 = (last["b"] - last["a"]).normalized()
		var dir_new: Vector3 = (b - a).normalized()
		if dir_old.dot(dir_new) > 0.92 and bool(last["color"] == col):
			last["b"] = b
			last["rb"] = rb
			arr[arr.size() - 1] = last
			merged = true
	if not merged:
		if arr.size() >= MAX_SEGMENTS:
			return false
		arr.append({"a": a, "b": b, "ra": ra, "rb": rb, "color": col})
	paint_segments[part] = arr
	_upload_paint(part)
	return true


func _upload_paint(part: String) -> void:
	var mat = materials.get(part)
	if not (mat is ShaderMaterial):
		return
	var arr: Array = paint_segments.get(part, [])
	var sa := _zero_vec3()
	var sb := _zero_vec3()
	var sr := _zero_vec2()
	var sc := _zero_col()
	for i in arr.size():
		var s: Dictionary = arr[i]
		sa[i] = s["a"]
		sb[i] = s["b"]
		sr[i] = Vector2(float(s["ra"]), float(s["rb"]))
		sc[i] = s["color"]
	var sm: ShaderMaterial = mat
	sm.set_shader_parameter("seg_a", sa)
	sm.set_shader_parameter("seg_b", sb)
	sm.set_shader_parameter("seg_r", sr)
	sm.set_shader_parameter("seg_col", sc)
	sm.set_shader_parameter("seg_count", arr.size())


func paint_undo(part: String) -> bool:
	var arr: Array = paint_segments.get(part, [])
	if arr.is_empty():
		return false
	arr.remove_at(arr.size() - 1)
	paint_segments[part] = arr
	_upload_paint(part)
	return true


func paint_clear() -> void:
	for part in PART_LIST:
		if not materials.has(part):
			continue
		paint_segments[part] = []
		_upload_paint(part)


func paint_count() -> int:
	var n := 0
	for part in paint_segments:
		n += (paint_segments[part] as Array).size()
	return n


func set_paint_hardness(v: float) -> void:
	paint_hardness = clampf(v, 0.0, 1.0)
	for part in materials:
		var m = materials[part]
		if m is ShaderMaterial:
			m.set_shader_parameter("hardness", paint_hardness)


# --- runtime api -----------------------------------------------------------

func set_smoothness(v: int) -> void:
	smoothness = max(0, v)
	for part in specs:
		_apply_mesh(part)


func set_hair(style: String) -> void:
	hair = style
	_rebuild_hair()


func set_hair_color(c: Color) -> void:
	hair_color = c
	_rebuild_hair()


func set_prop(name: String) -> void:
	prop = name
	_rebuild_prop()


func set_ghost_color(c: Color) -> void:
	ghost_color = c
	for part in materials:
		var m = materials[part]
		if m is StandardMaterial3D:
			m.albedo_color = c


func set_part_color(part: String, c: Color) -> void:
	if is_ghost or not materials.has(part):
		return
	var m = materials[part]
	if m is ShaderMaterial:
		m.set_shader_parameter("base_color", c)
	elif m is StandardMaterial3D:
		m.albedo_color = c


func bucket_fill(part: String, c: Color) -> void:
	if is_ghost or not materials.has(part):
		return
	if paint_segments.has(part):
		paint_segments[part] = []
		_upload_paint(part)
	set_part_color(part, c)


func part_color(part: String) -> Color:
	if not materials.has(part):
		return Color.WHITE
	var m = materials[part]
	if m is ShaderMaterial:
		return m.get_shader_parameter("base_color")
	return m.albedo_color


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
			float(r.get("z", 0.0))
		)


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
		if materials.has(part):
			cols[part] = part_color(part)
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
	for part in mesh_nodes:
		var mi: MeshInstance3D = mesh_nodes[part]
		var m: Mesh = mi.mesh
		if m == null:
			continue
		for s in m.get_surface_count():
			var arrays := m.surface_get_arrays(s)
			var indices = arrays[Mesh.ARRAY_INDEX]
			var verts = arrays[Mesh.ARRAY_VERTEX]
			if indices != null and indices.size() > 0:
				total += int(indices.size() / 3)
			elif verts != null:
				total += int(verts.size() / 3)
	return total
