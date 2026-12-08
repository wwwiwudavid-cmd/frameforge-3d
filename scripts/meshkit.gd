extends RefCounted

# MeshKit - builds the chunky toy-character geometry.
#
# A paintable part is a "rounded box" (a superellipsoid), sampled on a regular
# cube grid. That gives the soft toy/Roblox look, an even vertex distribution on
# every face AND on all the round parts, and no UVs at all. Paint lives in the
# vertex colours, which every phone GPU can draw, so nothing depends on big
# shader uniform arrays.
#
# Returns a Dictionary:
#   arrays   : Array ready for ArrayMesh.add_surface_from_arrays()
#   vertices : PackedVector3Array (local space)
#   normals  : PackedVector3Array
#   colors   : PackedColorArray
#   indices  : PackedInt32Array


static func rounded_box(size: Vector3, roundness: float, segments: int, color: Color) -> Dictionary:
	var half := Vector3(maxf(size.x, 0.02), maxf(size.y, 0.02), maxf(size.z, 0.02)) * 0.5
	var t: float = clampf(roundness, 0.0, 1.0)
	# superellipsoid exponent: large = sharp box, small = soft toy shape
	var n: float = pow(40.0, 1.0 - t) * pow(2.2, t)
	var steps: int = clampi(segments, 2, 40)

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	for ax in 3:
		var u_ax: int = (ax + 1) % 3
		var v_ax: int = (ax + 2) % 3
		for side in [-1.0, 1.0]:
			var start := verts.size()
			for i in range(steps + 1):
				var u := -1.0 + 2.0 * float(i) / float(steps)
				for j in range(steps + 1):
					var v := -1.0 + 2.0 * float(j) / float(steps)
					var q := Vector3.ZERO
					q[ax] = side
					q[u_ax] = u
					q[v_ax] = v
					var d := q.normalized()
					# superellipsoid: |x|^n + |y|^n + |z|^n = 1, scaled by half size
					var denom: float = pow(
						pow(absf(d.x) / half.x, n) + pow(absf(d.y) / half.y, n) + pow(absf(d.z) / half.z, n),
						1.0 / n)
					var p := d / maxf(denom, 0.00001)
					var g := Vector3(
						(n / half.x) * signf(p.x) * pow(absf(p.x) / half.x, n - 1.0),
						(n / half.y) * signf(p.y) * pow(absf(p.y) / half.y, n - 1.0),
						(n / half.z) * signf(p.z) * pow(absf(p.z) / half.z, n - 1.0))
					verts.push_back(p)
					norms.push_back(g.normalized() if g.length() > 0.00001 else d)
					cols.push_back(color)
			for i in steps:
				for j in steps:
					var i0 := start + i * (steps + 1) + j
					var i1 := start + (i + 1) * (steps + 1) + j
					var i2 := start + (i + 1) * (steps + 1) + (j + 1)
					var i3 := start + i * (steps + 1) + (j + 1)
					# wind the triangles so their face normal agrees with the
					# smooth normal - no inside-out parts, ever.
					var f1: Vector3 = (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0])
					if f1.dot(norms[i0]) >= 0.0:
						idx.push_back(i0)
						idx.push_back(i1)
						idx.push_back(i2)
					else:
						idx.push_back(i0)
						idx.push_back(i2)
						idx.push_back(i1)
					var f2: Vector3 = (verts[i2] - verts[i0]).cross(verts[i3] - verts[i0])
					if f2.dot(norms[i0]) >= 0.0:
						idx.push_back(i0)
						idx.push_back(i2)
						idx.push_back(i3)
					else:
						idx.push_back(i0)
						idx.push_back(i3)
						idx.push_back(i2)

	return _pack(verts, norms, cols, idx)


# A plain ball, for hands, eyes, hair blobs and props.
static func ball(radius: float, segments: int, rings: int, color: Color) -> Dictionary:
	var rr := maxf(radius, 0.005)
	var s := clampi(segments, 6, 48)
	var g := clampi(rings, 3, 32)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	for ring in range(g + 1):
		var theta := PI * float(ring) / float(g)
		var y := cos(theta)
		var ring_r := sin(theta)
		for seg in range(s + 1):
			var phi := TAU * float(seg) / float(s)
			var d := Vector3(ring_r * cos(phi), y, ring_r * sin(phi))
			verts.push_back(d * rr)
			norms.push_back(d)
			cols.push_back(color)

	for ring in g:
		for seg in s:
			var i0 := ring * (s + 1) + seg
			var i1 := i0 + 1
			var i2 := i0 + (s + 1)
			var i3 := i2 + 1
			idx.push_back(i0)
			idx.push_back(i2)
			idx.push_back(i1)
			idx.push_back(i1)
			idx.push_back(i2)
			idx.push_back(i3)

	return _pack(verts, norms, cols, idx)


static func cone(radius: float, height: float, color: Color) -> Dictionary:
	var rr := maxf(radius, 0.005)
	var h := maxf(height, 0.01)
	var s := 14
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	var tip := Vector3(0.0, h * 0.5, 0.0)
	var slope := atan2(rr, h)
	for seg in range(s + 1):
		var phi := TAU * float(seg) / float(s)
		var dir := Vector3(cos(phi), 0.0, sin(phi))
		var base := dir * rr + Vector3(0.0, -h * 0.5, 0.0)
		var nrm := (dir * cos(slope) + Vector3(0.0, sin(slope), 0.0)).normalized()
		verts.push_back(base)
		norms.push_back(nrm)
		cols.push_back(color)
	verts.push_back(tip)
	norms.push_back(Vector3.UP)
	cols.push_back(color)
	var tip_i := verts.size() - 1
	for seg in s:
		idx.push_back(seg)
		idx.push_back(tip_i)
		idx.push_back(seg + 1)
	# base cap
	var cap_centre := verts.size()
	verts.push_back(Vector3(0.0, -h * 0.5, 0.0))
	norms.push_back(Vector3.DOWN)
	cols.push_back(color)
	for seg in range(s + 1):
		var phi := TAU * float(seg) / float(s)
		verts.push_back(Vector3(cos(phi) * rr, -h * 0.5, sin(phi) * rr))
		norms.push_back(Vector3.DOWN)
		cols.push_back(color)
	for seg in s:
		idx.push_back(cap_centre)
		idx.push_back(cap_centre + 1 + seg + 1)
		idx.push_back(cap_centre + 1 + seg)

	return _pack(verts, norms, cols, idx)


static func build_mesh(arrays: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _pack(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array) -> Dictionary:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	return {
		"arrays": arrays,
		"vertices": verts,
		"normals": norms,
		"colors": cols,
		"indices": idx,
	}
