extends SceneTree

# Draws the FrameForge 3D launcher icon (256x256) and writes icon.png in the
# project folder. Run headless:  godot --headless --script tools/make_icon.gd

const S := 256
const C_GREEN := Color(0.29, 0.87, 0.50)
const C_BLUE := Color(0.38, 0.65, 0.98)
const C_SKIN := Color(0.96, 0.80, 0.19)
const C_DARK := Color(0.07, 0.08, 0.12)
const C_WHITE := Color(1.0, 1.0, 1.0)
const C_PINK := Color(0.96, 0.45, 0.71)
const C_HAIR := Color(0.35, 0.20, 0.10)


func _sdf_round_rect(x: float, y: float, cx: float, cy: float, hw: float, hh: float, r: float) -> float:
	var qx: float = absf(x - cx) - (hw - r)
	var qy: float = absf(y - cy) - (hh - r)
	var ox: float = maxf(qx, 0.0)
	var oy: float = maxf(qy, 0.0)
	return sqrt(ox * ox + oy * oy) + minf(maxf(qx, qy), 0.0) - r


func _over(dst: Color, src: Color, a: float) -> Color:
	var na: float = a + dst.a * (1.0 - a)
	if na <= 0.0:
		return Color(0, 0, 0, 0)
	var r: float = (src.r * a + dst.r * dst.a * (1.0 - a)) / na
	var g: float = (src.g * a + dst.g * dst.a * (1.0 - a)) / na
	var b: float = (src.b * a + dst.b * dst.a * (1.0 - a)) / na
	return Color(r, g, b, na)


func _cov(d: float) -> float:
	return minf(1.0, maxf(0.0, 0.5 - d))


func _initialize() -> void:
	var img := Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var head_c := Vector2(S * 0.5, S * 0.5 + 6.0)

	for y in S:
		for x in S:
			var fx: float = float(x) + 0.5
			var fy: float = float(y) + 0.5
			var d: float = _sdf_round_rect(fx, fy, S * 0.5, S * 0.5, S * 0.5 - 4.0, S * 0.5 - 4.0, 58.0)
			if d > 1.5:
				continue
			var t: float = clampf(fx / float(S) * 0.55 + (1.0 - fy / float(S)) * 0.45, 0.0, 1.0)
			var base := C_GREEN.lerp(C_BLUE, t)
			var col := Color(base.r, base.g, base.b, _cov(d))
			# soft white highlight in the upper left
			var hd: float = sqrt(pow(fx - 60.0, 2.0) + pow(fy - 54.0, 2.0)) - 78.0
			col = _over(col, C_WHITE, 0.16 * _cov(hd))
			# the toy head
			var hd2: float = sqrt(pow(fx - head_c.x, 2.0) + pow(fy - head_c.y, 2.0)) - 74.0
			col = _over(col, C_SKIN, _cov(hd2))
			# hair cap
			var hd3: float = sqrt(pow(fx - head_c.x, 2.0) + pow(fy - (head_c.y - 16.0), 2.0)) - 76.0
			if hd3 < 0.0 and fy < head_c.y - 26.0:
				col = _over(col, C_HAIR, 1.0)
			# eyes
			for ex in [-24.0, 24.0]:
				var ed: float = sqrt(pow(fx - (head_c.x + ex), 2.0) + pow(fy - (head_c.y - 6.0), 2.0)) - 9.0
				col = _over(col, C_DARK, _cov(ed))
			# smile
			var sd: float = absf(sqrt(pow(fx - head_c.x, 2.0) + pow(fy - (head_c.y + 4.0), 2.0)) - 30.0) - 4.5
			if fy > head_c.y + 12.0:
				col = _over(col, C_DARK, _cov(sd))
			# blush
			for ex in [-44.0, 44.0]:
				var bd: float = sqrt(pow(fx - (head_c.x + ex), 2.0) + pow((fy - (head_c.y + 20.0)) * 1.4, 2.0)) - 10.0
				col = _over(col, C_PINK, 0.85 * _cov(bd))
			# sparkles
			var sparks := [
				[196.0, 70.0, 16.0, C_PINK],
				[210.0, 104.0, 10.0, C_WHITE],
				[62.0, 196.0, 12.0, C_PINK],
			]
			for sp in sparks:
				var pd: float = sqrt(pow(fx - float(sp[0]), 2.0) + pow(fy - float(sp[1]), 2.0)) - float(sp[2])
				col = _over(col, sp[3], _cov(pd))
			img.set_pixel(x, y, col)

	var target := ProjectSettings.globalize_path("res://icon.png")
	var err := img.save_png(target)
	print("icon: ", target, " -> ", error_string(err))
	quit(0 if err == OK else 1)
