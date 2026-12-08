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
var ghost_color := Color(1.0, 0.30, 0.34, 0.22)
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
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if is_ghost:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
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
	# Render both sides: a winding slip on a rounded part would otherwise
	# cull that face and leave a black hole when the model is rotated.
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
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
	mesh_nodes.has(part)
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
	# "edge" is the share of the brush radius that fades out. A dip pen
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
		var pa:™XЭЬЊИH™\ќЦЪWHHB‚B]\€€›Ш]HЫ[\ЉK™Э
JHИ‹ЊKЊ
B‚B]\€њЋ€›Ш]H\њЉK‹
B‚BZY€њ€HЊN‚‚BBXЫЫќ[ќYB‚B]\€\Э€›Ш]H
HHH
€
K›[™Э

B‚BZY€\ЭЏHњЋ‚‚BBXЫЫќ[ќYB‚B]\€€›Ш]HKЊH\ЭИњ‚‚B]\€N€›Ш]HKЊY€ЏHYЩH[ЩHЫ[ЫЭЭ\
ЊYЩK
B‚B[HHЫ[\ЉH
€[KЊKЊ
B‚BZY€HHЊ‚‚BBXЫЫќ[ќYB‚B]\€О€ЫЫЬ€HЫЫЦЪWB‚BXЫЫЦЪWHHЫЫЬЉ‚BB[\њЉЛњ‹ЫЫњ‹JK‚BB[\њЉЛ™ЛЫЫ™ЛJK‚BB[\њЉЛ‹ЫЫ‹JK‚BBLKЊ
B‚B[X\ЪЦЪWHHX^ЉX\ЪЦЪWKJB‚BXЪ[™ЩYHќYB‚ZY€›ЭЪ[™ЩY‚‚BHИHњќ\ЪЫX[\€[€HШ\И™]ЩY[€™\ќXЩ\ИЪЭ[Э[X]™HB‚BHИЭ€ЫЫЭ\€HЪ[™ЫH™X\™\Э™\ќ^ЫЫYK‚‚B]\€™\ЭЏHLB‚B]\€™\ЭЩЏHЊ‚B]\€™XXЪЋ€›Ш]HX^Љ™XXЪ
€‹ЌЊJB‚BY›Ь€H[€™\ќЛњЪ^™J
N‚‚BB]\€Ћ€›Ш]H
™\ќЦЪWHHZY
K›[™ЭЬЬ]X\™Y

B‚BBZY€€H™XXЪ€
€™XXЪ€[™
™\ЭЬ€€™\ЭЩ
N‚‚BBBX™\ЭHB‚BBBX™\ЭЩH‚‚BZY€™\ЭЏH‚‚BBXЫЫЦШ™\ЭHHЫЫЬЉЫЫњ‹ЫЫ™ЛЫЫ‹KЊ
B‚BB[X\ЪЦШ™\ЭHHKЊ‚BBXЪ[™ЩYHќYB‚ZY€Ъ[™ЩY‚‚BYИЫЫЬњИ—HHЫЫВ‚BYИ›X\ЪИ—HHX\ЪВ‚BY\ќVЬ\ќHHќYB‚\™]\›€Ъ[™ЩY‚‚™ќ[ИZ[ќЭ[™К
HO€›ЫЫ‚‚ZY€[™ЧЬЭXЪЛљ\ЧЩ[\J
N‚‚B\™]\›€[ЩB‚]\€N€XЭ[Ы\ћHH[™ЧЬЭXЪЛњЬШXЪК
B‚]\€\ќ€Эљ[™ИHVИњ\ќ—B‚ZY€›ЭZ[ќљ\К\ќ
N‚‚B\™]\›€[ЩB‚]\€€XЭ[Ы\ћHHZ[ќЬ\ќB‚YИЫЫЬњИ—HHVИЫЫЬњИ—B‚YИ›X\ЪИ—HHVИ›X\ЪИ—B‚Y\ќVЬ\ќHHќYB‚\™]\›€ќYB‚‚™ќ[И[™ЧШЫЭ[ќ

HO€[ќ‚‚\™]\›€[™ЧЬЭXЪЛњЪ^™J
B‚‚™ќ[ИZ[ќШЫX\Љ
HO€›ЪY‚‚Y›Ь€\ќ[€T•УTХ‚‚BZY€›ЭZ[ќљ\К\ќ
N‚‚BBXЫЫќ[ќYB‚BX™YЪ[—ЬЭ›ЪЩJ\ќ
B‚B]\€€XЭ[Ы\ћHHZ[ќЬ\ќB‚B]\€ЫЫИЏHXЪЩYЫЫЬђ\њ^J
B‚BXЫЫЛњ™\Ъ^™J
Иќ™\ќXЩ\И—H\ИXЪЩY™XЭЬЊР\њ^JKњЪ^™J
JB‚BXЫЫЛ™љ[
\ЩWШЫЫЬњЛ™Щ]
\ќЫЫЬ‹•ТUJJB‚B]\€X\ЪИЏHXЪЩY›Ш]Мђ\њ^J
B‚B[X\ЪЛњ™\Ъ^™JЫЫЛњЪ^™J
JB‚BYИЫЫЬњИ—HHЫЫВ‚BYИ›X\ЪИ—HHX\ЪВ‚BY\ќVЬ\ќHHќYB‚‚™ќ[ИZ[ќШЫЭ[ќ

HO€[ќ‚‚\™]\›€[™ЧЬЭXЪЛњЪ^™J
B‚‚™ќ[ИЩ]ЬZ[ќЪ\™™\ЬКЋ€›Ш]
HO€›ЪY‚‚\Z[ќЪ\™™\ЬИHЫ[\Љ‹ЊKЊ
B‚‚€ИKKHќ[ќ[YH\HKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKB‚™ќ[ИЩ]ЬЫ[ЫЭ™\ЬКЋ€[ќ
HO€›ЪY‚‚\Ы[ЫЭ™\ЬИHX^
ЉB‚Y›Ь€\ќ[€ЬXЬО‚‚BWШ\WЫY\Ъ
\ќ
B‚WЬ™XќZ[Щ]Z[К
B‚‚™ќ[ИЩ]ЪZ\ЉЭ[N€Эљ[™КHO€›ЪY‚‚ZZ\€HЭ[B‚WЬ™XќZ[ЪZ\Љ
B‚‚™ќ[ИЩ]ЪZ\—ШЫЫЬЉО€ЫЫЬЉHO€›ЪY‚‚ZZ\—ШЫЫЬ€HВ‚WЬ™XќZ[ЪZ\Љ
B‚‚™ќ[ИЩ]Ь›Ь
›ЬЫ[YN€Эљ[™КHO€›ЪY‚‚\›ЬH›ЬЫ[YB‚WЬ™XќZ[Ь›Ь

B‚‚™ќ[ИЩ]ЩЪЬЭШЫЫЬЉО€ЫЫЬЉHO€›ЪY‚‚YЪЬЭШЫЫЬ€HВ‚Y›Ь€\ќ[€X]\љX[О‚‚B]\€HHX]\љX[ЦЬ\ќB‚BZY€H\ИЭ[™\™X]\љX[С‚‚BB[K[™YЧШЫЫЬ€HВ‚Y›Ь€H[€]Z[ЫX]\љX[О‚‚BZY€\ЧЪ[њЭ[ЩWЭ[Y
JN‚‚BB[K[™YЧШЫЫЬ€HВ‚‚™ќ[ИЩ]Ь\ќШЫЫЬЉ\ќ€Эљ[™ЛО€ЫЫЬЉHO€›ЪY‚‚ZY€\ЧЩЪЬЭЬ€›ЭZ[ќљ\К\ќ
N‚‚B\™]\›‚‚X\ЩWШЫЫЬњЦЬ\ќHHВ‚]\€€XЭ[Ы\ћHHZ[ќЬ\ќB‚]\€ЫЫО€XЪЩYЫЫЬђ\њ^HHИЫЫЬњИ—B‚]\€X\ЪО€XЪЩY›Ш]Мђ\њ^HHИ›X\ЪИ—B‚Y›Ь€H[€ЫЫЛњЪ^™J
N‚‚BZY€X\ЪЦЪWHЊЋ‚‚BBXЫЫЦЪWHHВ‚YИЫЫЬњИ—HHЫЫВ‚Y\ќVЬ\ќHHќYB‚‚™ќ[ИќXЪЩ]Щљ[
\ќ€Эљ[™ЛО€ЫЫЬЉHO€›ЪY‚‚ZY€\ЧЩЪЬЭЬ€›ЭZ[ќљ\К\ќ
N‚‚B\™]\›‚‚X™YЪ[—ЬЭ›ЪЩJ\ќ
B‚]\€€XЭ[Ы\ћHHZ[ќЬ\ќB‚]\€ЫЫИЏHXЪЩYЫЫЬђ\њ^J
B‚XЫЫЛњ™\Ъ^™J
Иќ™\ќXЩ\И—H\ИXЪЩY™XЭЬЊР\њ^JKњЪ^™J
JB‚XЫЫЛ™љ[
КB‚]\€X\ЪИЏHXЪЩY›Ш]Мђ\њ^J
B‚[X\ЪЛњ™\Ъ^™JЫЫЛњЪ^™J
JB‚YИЫЫЬњИ—HHЫЫВ‚YИ›X\ЪИ—HHX\ЪВ‚X\ЩWШЫЫЬњЦЬ\ќHHВ‚Y\ќVЬ\ќHHќYB‚‚™ќ[И\ќШЫЫЬЉ\ќ€Эљ[™КHO€ЫЫЬЋ‚‚\™]\›€\ЩWШЫЫЬњЛ™Щ]
\ќЫЫЬ‹•ТUJB‚‚™ќ[ИЫЬ›ЭЧЬ\ќЫШШ[
\ќ€Эљ[™ЛЫЬ›€™XЭЬЊКHO€™XЭЬЊО‚‚ZY€›ЭY\ЪЫ›Щ\Лљ\К\ќ
N‚‚B\™]\›€ЫЬ›‚]\€ZN€Y\Ъ[њЭ[ЩLСHY\ЪЫ›Щ\ЦЬ\ќB‚\™]\›€ZK™ЫШ[Э[њЩ›Ь›KY™љ[™WЪ[ќ™\њЩJ
H
€ЫЬ›‚‚™ќ[И\WЬЬЩJЬЩN€XЭ[Ы\ћJHO€›ЪY‚‚Y›Ь€\ќ[€›Ъ[ќО‚‚B]\€Ћ€›ЩLСH›Ъ[ќЦЬ\ќB‚B]\€Ћ€XЭ[Ы\ћHHЬЩK™Щ]
\ќЯJB‚BZ‹њ›Э][Ы—ЩYЬ™Y\ИH™XЭЬЊК‚BBY›Ш]
‹™Щ]
ћ‹Њ
JK‚BBY›Ш]
‹™Щ]
ћH‹Њ
JK‚BBY›Ш]
‹™Щ]
ћ€‹Њ
JJB‚‚™ќ[И™XYЬЬЩJ
HO€XЭ[Ы\ћN‚‚]\€ЬЩHЏHЯB‚Y›Ь€\ќ[€T•УTХ‚‚BZY€›Э›Ъ[ќЛљ\К\ќ
N‚‚BBXЫЫќ[ќYB‚B]\€Ћ€™XЭЬЊИH
›Ъ[ќЦЬ\ќH\И›ЩLС
Kњ›Э][Ы—ЩYЬ™Y\В‚B\ЬЩVЬ\ќHHИћЋ€‹ћћHЋ€‹ћKћ€Ћ€‹ћџB‚\™]\›€ЬЩB‚‚™ќ[И™XYШЫЫЬњК
HO€XЭ[Ы\ћN‚‚]\€ЫЫИЏHЯB‚Y›Ь€\ќ[€T•УTХ‚‚BZY€\ЩWШЫЫЬњЛљ\К\ќ
N‚‚BBXЫЫЦЬ\ќHH\ЩWШЫЫЬњЦЬ\ќB‚\™]\›€ЫЫВ‚‚™ќ[И\WЩњ[YJњ[YN€XЭ[Ы\ћJHO€›ЪY‚‚X\WЬЬЩJњ[YK™Щ]
њЬЩH‹ЯJJB‚ZY€\ЧЩЪЬЭ‚‚B\™]\›‚‚]\€ЫЫО€XЭ[Ы\ћHHњ[YK™Щ]
ЫЫЬњИ‹ЯJB‚Y›Ь€\ќ[€ЫЫО‚‚B\Щ]Ь\ќШЫЫЬЉ\ќЫЫЬЉЫЫЦЬ\ќJJB‚‚™ќ[ИљX[™ЫWШЫЭ[ќ

HO€[ќ‚‚]\€Э[ЏH‚Y›Ь€\ќ[€Z[ќ‚‚B]Э[
ПH
Z[ќЬ\ќVИљ[™XЩ\И—H\ИXЪЩY[ќМђ\њ^JKњЪ^™J
HИВ‚\™]\›€Э[