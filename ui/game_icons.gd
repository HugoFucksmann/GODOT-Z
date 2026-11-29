class_name GameIcons
extends RefCounted
## Generador y caché de iconos vectoriales procedurales (supersampling 48x48 -> 24x24) para HUD, inventario y menús.

const SRC_SIZE := 48
const OUT_SIZE := 24

static var _cache := {}


static func get_icon(key: String, tint: Color = Color.WHITE, size: int = OUT_SIZE) -> ImageTexture:
	var ck := "%s|%08x|%d" % [key, tint.to_rgba32(), size]
	if _cache.has(ck):
		return _cache[ck]
	var tex := _render_icon(key, tint, size)
	_cache[ck] = tex
	return tex


static func res_icon(res_id: String, size: int = 18) -> ImageTexture:
	match res_id:
		"madera":
			return get_icon("madera", Color(0.90, 0.65, 0.34), size)
		"piedra":
			return get_icon("piedra", Color(0.76, 0.80, 0.84), size)
		"metal":
			return get_icon("metal", Color(0.56, 0.80, 0.98), size)
		"comida":
			return get_icon("comida", Color(0.50, 0.88, 0.46), size)
		"agua":
			return get_icon("agua", Color(0.36, 0.78, 0.98), size)
		"medicina":
			return get_icon("medicina", Color(0.96, 0.45, 0.52), size)
		"balas_pistola":
			return get_icon("ammo_pistola", Color(0.95, 0.82, 0.42), size)
		"cartuchos":
			return get_icon("ammo_escopeta", Color(0.92, 0.36, 0.32), size)
		"balas_rifle":
			return get_icon("ammo_rifle", Color(0.96, 0.72, 0.32), size)
		"flechas":
			return get_icon("ammo_flecha", Color(0.58, 0.86, 0.62), size)
	return get_icon("metal", Color(0.82, 0.86, 0.90), size)


static func item_icon(kind: String, def: Dictionary, size: int = 24) -> ImageTexture:
	var tier := int(def.get("tier", 1))
	var tcol := Color(0.78, 0.84, 0.88) if tier <= 1 else (Color(0.45, 0.84, 0.98) if tier == 2 else Color(0.98, 0.82, 0.38))
	if kind == "arma":
		var tp := str(def.get("tipo", "pistola"))
		match tp:
			"cuerpo_a_cuerpo":
				return get_icon("arma_melee", tcol, size)
			"pistola":
				return get_icon("arma_pistola", tcol, size)
			"escopeta":
				return get_icon("arma_escopeta", tcol, size)
			"rifle":
				return get_icon("arma_rifle", tcol, size)
			"arco":
				return get_icon("arma_arco", tcol, size)
		return get_icon("arma_pistola", tcol, size)
	if kind == "armadura":
		return get_icon("armadura", tcol, size)
	return get_icon("mochila", tcol, size)


static func piece_icon(pid: String, def: Dictionary, size: int = 24) -> ImageTexture:
	var mat := str(def.get("material", ""))
	var tint := Color(0.84, 0.88, 0.92)
	if mat == "madera":
		tint = Color(0.88, 0.66, 0.36)
	elif mat == "piedra":
		tint = Color(0.76, 0.80, 0.84)
	elif mat == "metal":
		tint = Color(0.58, 0.82, 0.98)
	var key := "piece_muro"
	if pid == "marco_madera":
		key = "piece_marco"
	elif pid.begins_with("barricada"):
		key = "piece_barricada"
	elif pid.begins_with("puerta"):
		key = "piece_puerta"
	elif pid.begins_with("trampa"):
		key = "piece_trampa"
	elif pid.begins_with("alambre"):
		key = "piece_alambre"
	elif pid.begins_with("torre_vigia"):
		key = "piece_torre"
	elif pid.begins_with("torreta"):
		key = "piece_torreta"
		tint = Color(0.95, 0.62, 0.32) if pid == "torreta_pesada" else Color(0.62, 0.88, 0.98)
	elif pid == "foco":
		key = "piece_foco"
		tint = Color(1.0, 0.88, 0.42)
	elif pid == "huerto":
		key = "piece_huerto"
		tint = Color(0.50, 0.88, 0.45)
	elif pid == "pozo":
		key = "piece_pozo"
		tint = Color(0.38, 0.78, 0.98)
	elif pid == "forja":
		key = "piece_forja"
		tint = Color(0.95, 0.56, 0.28)
	elif pid == "mesa_municion":
		key = "piece_mesa"
		tint = Color(0.92, 0.80, 0.40)
	elif pid == "puesto":
		key = "base"
		tint = Color(0.45, 0.86, 1.0)
	return get_icon(key, tint, size)


# ------------------------------------------------------------ rasterizador AA 48x48

static func _blend(buf: PackedByteArray, s: int, x: int, y: int, col: Color, cov: float) -> void:
	if x < 0 or y < 0 or x >= s or y >= s or cov <= 0.002:
		return
	var a := clampf(col.a * cov, 0.0, 1.0)
	if a <= 0.002:
		return
	var o := (y * s + x) * 4
	var dr := float(buf[o]) / 255.0
	var dg := float(buf[o + 1]) / 255.0
	var db := float(buf[o + 2]) / 255.0
	var da := float(buf[o + 3]) / 255.0
	var out_a := a + da * (1.0 - a)
	if out_a <= 0.0001:
		return
	var out_r := (col.r * a + dr * da * (1.0 - a)) / out_a
	var out_g := (col.g * a + dg * da * (1.0 - a)) / out_a
	var out_b := (col.b * a + db * da * (1.0 - a)) / out_a
	buf[o] = int(clampf(out_r * 255.0, 0.0, 255.0))
	buf[o + 1] = int(clampf(out_g * 255.0, 0.0, 255.0))
	buf[o + 2] = int(clampf(out_b * 255.0, 0.0, 255.0))
	buf[o + 3] = int(clampf(out_a * 255.0, 0.0, 255.0))


static func _rect(buf: PackedByteArray, s: int, x0: float, y0: float, x1: float, y1: float, col: Color, rad: float = 0.0) -> void:
	var cx := (x0 + x1) * 0.5
	var cy := (y0 + y1) * 0.5
	var hx := maxf((x1 - x0) * 0.5 - rad, 0.0)
	var hy := maxf((y1 - y0) * 0.5 - rad, 0.0)
	var ix0 := maxi(int(floor(x0 - 1.5)), 0)
	var ix1 := mini(int(ceil(x1 + 1.5)), s - 1)
	var iy0 := maxi(int(floor(y0 - 1.5)), 0)
	var iy1 := mini(int(ceil(y1 + 1.5)), s - 1)
	for py in range(iy0, iy1 + 1):
		var fy := float(py) + 0.5
		for px in range(ix0, ix1 + 1):
			var fx := float(px) + 0.5
			var qx := absf(fx - cx) - hx
			var qy := absf(fy - cy) - hy
			var dist := Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0) - rad
			var cov := clampf(0.5 - dist, 0.0, 1.0)
			if cov > 0.0:
				_blend(buf, s, px, py, col, cov)


static func _circle(buf: PackedByteArray, s: int, cx: float, cy: float, r: float, col: Color) -> void:
	var ix0 := maxi(int(floor(cx - r - 1.5)), 0)
	var ix1 := mini(int(ceil(cx + r + 1.5)), s - 1)
	var iy0 := maxi(int(floor(cy - r - 1.5)), 0)
	var iy1 := mini(int(ceil(cy + r + 1.5)), s - 1)
	for py in range(iy0, iy1 + 1):
		var dy := float(py) + 0.5 - cy
		for px in range(ix0, ix1 + 1):
			var dx := float(px) + 0.5 - cx
			var dist := sqrt(dx * dx + dy * dy) - r
			var cov := clampf(0.5 - dist, 0.0, 1.0)
			if cov > 0.0:
				_blend(buf, s, px, py, col, cov)


static func _ring(buf: PackedByteArray, s: int, cx: float, cy: float, r_in: float, r_out: float, col: Color) -> void:
	var ix0 := maxi(int(floor(cx - r_out - 1.5)), 0)
	var ix1 := mini(int(ceil(cx + r_out + 1.5)), s - 1)
	var iy0 := maxi(int(floor(cy - r_out - 1.5)), 0)
	var iy1 := mini(int(ceil(cy + r_out + 1.5)), s - 1)
	for py in range(iy0, iy1 + 1):
		var dy := float(py) + 0.5 - cy
		for px in range(ix0, ix1 + 1):
			var dx := float(px) + 0.5 - cx
			var d := sqrt(dx * dx + dy * dy)
			var cov := clampf(minf(d - r_in + 0.5, r_out - d + 0.5), 0.0, 1.0)
			if cov > 0.0:
				_blend(buf, s, px, py, col, cov)


static func _seg(buf: PackedByteArray, s: int, ax: float, ay: float, bx: float, by: float, thick: float, col: Color) -> void:
	var r := thick * 0.5
	var ix0 := maxi(int(floor(minf(ax, bx) - r - 1.5)), 0)
	var ix1 := mini(int(ceil(maxf(ax, bx) + r + 1.5)), s - 1)
	var iy0 := maxi(int(floor(minf(ay, by) - r - 1.5)), 0)
	var iy1 := mini(int(ceil(maxf(ay, by) + r + 1.5)), s - 1)
	var ab := Vector2(bx - ax, by - ay)
	var ab2 := maxf(ab.length_squared(), 0.0001)
	for py in range(iy0, iy1 + 1):
		var fy := float(py) + 0.5
		for px in range(ix0, ix1 + 1):
			var fx := float(px) + 0.5
			var t := clampf((Vector2(fx - ax, fy - ay)).dot(ab) / ab2, 0.0, 1.0)
			var p := Vector2(ax, ay) + ab * t
			var d := Vector2(fx - p.x, fy - p.y).length() - r
			var cov := clampf(0.5 - d, 0.0, 1.0)
			if cov > 0.0:
				_blend(buf, s, px, py, col, cov)


static func _tri(buf: PackedByteArray, s: int, p0: Vector2, p1: Vector2, p2: Vector2, col: Color) -> void:
	var minx := maxi(int(floor(minf(p0.x, minf(p1.x, p2.x)) - 1.5)), 0)
	var maxx := mini(int(ceil(maxf(p0.x, maxf(p1.x, p2.x)) + 1.5)), s - 1)
	var miny := maxi(int(floor(minf(p0.y, minf(p1.y, p2.y)) - 1.5)), 0)
	var maxy := mini(int(ceil(maxf(p0.y, maxf(p1.y, p2.y)) + 1.5)), s - 1)
	var e0 := p1 - p0
	var e1 := p2 - p1
	var e2 := p0 - p2
	var sign_w := 1.0 if (e0.x * (p2.y - p0.y) - e0.y * (p2.x - p0.x)) >= 0.0 else -1.0
	var l0 := maxf(e0.length(), 0.001)
	var l1 := maxf(e1.length(), 0.001)
	var l2 := maxf(e2.length(), 0.001)
	for py in range(miny, maxy + 1):
		var fy := float(py) + 0.5
		for px in range(minx, maxx + 1):
			var fx := float(px) + 0.5
			var s0 := ((e0.x * (fy - p0.y) - e0.y * (fx - p0.x)) * sign_w) / l0
			var s1 := ((e1.x * (fy - p1.y) - e1.y * (fx - p1.x)) * sign_w) / l1
			var s2 := ((e2.x * (fy - p2.y) - e2.y * (fx - p2.x)) * sign_w) / l2
			var sd := minf(s0, minf(s1, s2))
			var cov := clampf(sd + 0.5, 0.0, 1.0)
			if cov > 0.0:
				_blend(buf, s, px, py, col, cov)


static func _render_icon(key: String, tint: Color, out_size: int) -> ImageTexture:
	var s := SRC_SIZE
	var buf := PackedByteArray()
	buf.resize(s * s * 4)
	var hi := tint.lightened(0.28)
	var lo := tint.darkened(0.32)

	match key:
		"madera":
			_rect(buf, s, 8, 12, 40, 21, tint, 3.0)
			_rect(buf, s, 8, 25, 40, 34, lo, 3.0)
			_circle(buf, s, 12, 16.5, 3.6, hi)
			_circle(buf, s, 36, 29.5, 3.6, tint)
			_seg(buf, s, 18, 16.5, 34, 16.5, 2.0, lo)
			_seg(buf, s, 14, 29.5, 30, 29.5, 2.0, hi)
		"piedra":
			_tri(buf, s, Vector2(10, 36), Vector2(16, 12), Vector2(31, 14), tint)
			_tri(buf, s, Vector2(10, 36), Vector2(31, 14), Vector2(39, 34), lo)
			_tri(buf, s, Vector2(16, 12), Vector2(28, 9), Vector2(39, 34), hi)
			_tri(buf, s, Vector2(16, 12), Vector2(39, 34), Vector2(31, 14), tint)
		"metal":
			_tri(buf, s, Vector2(8, 30), Vector2(15, 17), Vector2(35, 17), hi)
			_tri(buf, s, Vector2(8, 30), Vector2(35, 17), Vector2(40, 30), tint)
			_rect(buf, s, 8, 29, 40, 35, lo, 2.0)
			_seg(buf, s, 17, 21, 32, 21, 2.2, Color(1, 1, 1, 0.55))
		"comida":
			_rect(buf, s, 12, 16, 36, 38, tint, 5.0)
			_rect(buf, s, 14, 13, 34, 19, hi, 2.5)
			_rect(buf, s, 16, 23, 32, 32, lo, 2.0)
			_circle(buf, s, 24, 27.5, 3.2, hi)
		"agua":
			_tri(buf, s, Vector2(24, 7), Vector2(12, 27), Vector2(36, 27), tint)
			_circle(buf, s, 24, 29, 12, tint)
			_circle(buf, s, 20, 29, 3.5, hi)
		"medicina":
			_rect(buf, s, 8, 8, 40, 40, lo, 8.0)
			_rect(buf, s, 20, 12, 28, 36, hi, 2.0)
			_rect(buf, s, 12, 20, 36, 28, hi, 2.0)
		"backpack":
			_rect(buf, s, 12, 14, 36, 40, tint, 5.0)
			_ring(buf, s, 24, 14, 4.0, 7.2, hi)
			_rect(buf, s, 12, 15, 36, 26, hi, 4.0)
			_rect(buf, s, 21, 23, 27, 29, lo, 1.5)
			_rect(buf, s, 16, 30, 32, 37, lo, 2.0)
		"swap":
			_seg(buf, s, 10, 17, 36, 17, 4.2, tint)
			_tri(buf, s, Vector2(39, 17), Vector2(29, 10), Vector2(29, 24), hi)
			_seg(buf, s, 12, 31, 38, 31, 4.2, tint)
			_tri(buf, s, Vector2(9, 31), Vector2(19, 24), Vector2(19, 38), hi)
		"build":
			_seg(buf, s, 11, 37, 30, 18, 4.5, lo)
			_rect(buf, s, 22, 9, 38, 17, hi, 2.0)
			_seg(buf, s, 30, 13, 39, 22, 5.5, tint)
		"upgrade":
			_seg(buf, s, 24, 14, 11, 26, 4.8, hi)
			_seg(buf, s, 24, 14, 37, 26, 4.8, hi)
			_seg(buf, s, 24, 25, 11, 37, 4.8, tint)
			_seg(buf, s, 24, 25, 37, 37, 4.8, tint)
		"demolish":
			_seg(buf, s, 12, 12, 36, 36, 5.2, tint)
			_seg(buf, s, 36, 12, 12, 36, 5.2, hi)
		"repair":
			_seg(buf, s, 12, 36, 31, 17, 5.0, tint)
			_circle(buf, s, 33, 15, 8.0, hi)
			_tri(buf, s, Vector2(33, 15), Vector2(41, 7), Vector2(43, 14), Color(0, 0, 0, 0))
			_seg(buf, s, 34, 14, 41, 7, 5.5, lo)
		"guard":
			_tri(buf, s, Vector2(11, 10), Vector2(37, 10), Vector2(24, 41), lo)
			_tri(buf, s, Vector2(13, 12), Vector2(35, 12), Vector2(24, 37), tint)
			_rect(buf, s, 13, 12, 35, 24, tint, 2.0)
			_seg(buf, s, 24, 14, 24, 34, 3.0, hi)
		"base":
			_rect(buf, s, 10, 20, 38, 38, tint, 2.0)
			_tri(buf, s, Vector2(7, 22), Vector2(24, 8), Vector2(41, 22), hi)
			_rect(buf, s, 20, 27, 28, 38, lo, 1.5)
		"map":
			_tri(buf, s, Vector2(8, 12), Vector2(19, 9), Vector2(19, 36), tint)
			_tri(buf, s, Vector2(8, 12), Vector2(19, 36), Vector2(8, 39), tint)
			_tri(buf, s, Vector2(19, 9), Vector2(29, 13), Vector2(29, 39), lo)
			_tri(buf, s, Vector2(19, 9), Vector2(29, 39), Vector2(19, 36), lo)
			_tri(buf, s, Vector2(29, 13), Vector2(40, 10), Vector2(40, 36), hi)
			_tri(buf, s, Vector2(29, 13), Vector2(40, 36), Vector2(29, 39), hi)
		"help":
			_ring(buf, s, 24, 24, 15.0, 19.0, tint)
			_ring(buf, s, 24, 19, 4.0, 7.5, hi)
			_rect(buf, s, 14, 19, 25, 28, Color(0, 0, 0, 0), 0.0)
			_seg(buf, s, 24, 24, 24, 28, 3.8, hi)
			_circle(buf, s, 24, 34, 2.5, hi)
		"menu":
			_rect(buf, s, 10, 12, 38, 16, hi, 2.0)
			_rect(buf, s, 10, 22, 38, 26, tint, 2.0)
			_rect(buf, s, 10, 32, 38, 36, tint, 2.0)
		"close":
			_seg(buf, s, 14, 14, 34, 34, 4.5, tint)
			_seg(buf, s, 34, 14, 14, 34, 4.5, tint)
		"play":
			_tri(buf, s, Vector2(15, 10), Vector2(37, 24), Vector2(15, 38), hi)
		"pause":
			_rect(buf, s, 13, 11, 20, 37, hi, 2.0)
			_rect(buf, s, 28, 11, 35, 37, hi, 2.0)
		"sound_on":
			_rect(buf, s, 8, 19, 16, 29, hi, 1.5)
			_tri(buf, s, Vector2(15, 19), Vector2(27, 9), Vector2(27, 39), hi)
			_tri(buf, s, Vector2(15, 19), Vector2(27, 39), Vector2(15, 29), hi)
			_ring(buf, s, 28, 24, 7.0, 10.0, tint)
			_ring(buf, s, 28, 24, 13.0, 16.0, tint)
		"sound_off":
			_rect(buf, s, 8, 19, 16, 29, hi, 1.5)
			_tri(buf, s, Vector2(15, 19), Vector2(27, 9), Vector2(27, 39), hi)
			_tri(buf, s, Vector2(15, 19), Vector2(27, 39), Vector2(15, 29), hi)
			_seg(buf, s, 31, 17, 43, 31, 3.5, tint)
			_seg(buf, s, 43, 17, 31, 31, 3.5, tint)
		"sun":
			_circle(buf, s, 24, 24, 9.0, hi)
			for k in 8:
				var a := TAU * float(k) / 8.0
				_seg(buf, s, 24.0 + cos(a) * 12.5, 24.0 + sin(a) * 12.5, 24.0 + cos(a) * 17.5, 24.0 + sin(a) * 17.5, 3.2, tint)
		"moon":
			_circle(buf, s, 22, 24, 13.0, hi)
			_circle(buf, s, 29, 20, 10.5, Color(0.06, 0.08, 0.11, 1.0))
		"wave":
			_tri(buf, s, Vector2(24, 8), Vector2(8, 38), Vector2(40, 38), lo)
			_tri(buf, s, Vector2(24, 12), Vector2(12, 35), Vector2(36, 35), tint)
			_rect(buf, s, 22, 18, 26, 28, hi, 1.0)
			_circle(buf, s, 24, 32, 2.2, hi)
		"skull":
			_circle(buf, s, 24, 21, 11.5, hi)
			_rect(buf, s, 17, 27, 31, 36, tint, 2.0)
			_circle(buf, s, 19.5, 21, 2.8, lo)
			_circle(buf, s, 28.5, 21, 2.8, lo)
			_seg(buf, s, 21, 33, 21, 36, 2.0, lo)
			_seg(buf, s, 27, 33, 27, 36, 2.0, lo)
		"explore":
			_ring(buf, s, 24, 24, 13.0, 17.0, tint)
			_tri(buf, s, Vector2(24, 11), Vector2(28, 24), Vector2(20, 24), hi)
			_tri(buf, s, Vector2(24, 37), Vector2(20, 24), Vector2(28, 24), lo)
		"follow":
			_circle(buf, s, 17, 16, 5.0, hi)
			_rect(buf, s, 11, 23, 23, 36, hi, 4.0)
			_circle(buf, s, 32, 19, 4.2, tint)
			_rect(buf, s, 27, 25, 37, 36, tint, 3.0)
		"melee":
			_seg(buf, s, 12, 36, 35, 11, 4.5, hi)
			_seg(buf, s, 11, 27, 21, 37, 4.2, lo)
		"ranged":
			_ring(buf, s, 24, 24, 10.0, 13.5, tint)
			_circle(buf, s, 24, 24, 3.0, hi)
			_seg(buf, s, 24, 6, 24, 15, 3.0, hi)
			_seg(buf, s, 24, 33, 24, 42, 3.0, hi)
			_seg(buf, s, 6, 24, 15, 24, 3.0, hi)
			_seg(buf, s, 33, 24, 42, 24, 3.0, hi)
		"heal":
			_rect(buf, s, 20, 10, 28, 38, hi, 2.0)
			_rect(buf, s, 10, 20, 38, 28, hi, 2.0)
		"dodge":
			_seg(buf, s, 12, 13, 24, 24, 4.5, tint)
			_seg(buf, s, 12, 35, 24, 24, 4.5, tint)
			_seg(buf, s, 23, 13, 35, 24, 4.5, hi)
			_seg(buf, s, 23, 35, 35, 24, 4.5, hi)
		"flashlight":
			_rect(buf, s, 9, 20, 23, 28, lo, 2.0)
			_tri(buf, s, Vector2(23, 19), Vector2(40, 11), Vector2(40, 37), hi)
			_tri(buf, s, Vector2(23, 29), Vector2(23, 19), Vector2(40, 37), tint)
		"save":
			_rect(buf, s, 9, 9, 39, 39, tint, 4.0)
			_rect(buf, s, 15, 9, 31, 20, hi, 1.5)
			_rect(buf, s, 14, 25, 34, 36, lo, 2.0)
		"load":
			_rect(buf, s, 8, 15, 40, 37, tint, 4.0)
			_rect(buf, s, 8, 11, 22, 18, hi, 3.0)
		"trash":
			_rect(buf, s, 14, 16, 34, 38, tint, 3.0)
			_rect(buf, s, 11, 11, 37, 15, hi, 2.0)
			_rect(buf, s, 19, 8, 29, 12, hi, 1.5)
		"settings":
			_ring(buf, s, 24, 24, 7.5, 13.0, tint)
			for k in 6:
				var a := TAU * float(k) / 6.0
				_seg(buf, s, 24.0 + cos(a) * 11.0, 24.0 + sin(a) * 11.0, 24.0 + cos(a) * 17.5, 24.0 + sin(a) * 17.5, 4.5, hi)
		"trophy":
			_rect(buf, s, 15, 11, 33, 25, hi, 4.0)
			_rect(buf, s, 21, 24, 27, 33, tint, 1.5)
			_rect(buf, s, 15, 33, 33, 37, lo, 2.0)
		"trade":
			_seg(buf, s, 10, 17, 36, 17, 4.0, hi)
			_tri(buf, s, Vector2(39, 17), Vector2(30, 11), Vector2(30, 23), hi)
			_seg(buf, s, 12, 31, 38, 31, 4.0, tint)
			_tri(buf, s, Vector2(9, 31), Vector2(18, 25), Vector2(18, 37), tint)
		"craft":
			_rect(buf, s, 10, 22, 38, 30, tint, 2.5)
			_tri(buf, s, Vector2(8, 22), Vector2(16, 16), Vector2(36, 16), hi)
			_tri(buf, s, Vector2(8, 22), Vector2(36, 16), Vector2(40, 22), hi)
			_rect(buf, s, 15, 30, 33, 37, lo, 2.0)
		"arma_melee":
			_seg(buf, s, 11, 37, 37, 11, 5.2, hi)
			_seg(buf, s, 14, 25, 23, 34, 4.2, lo)
		"arma_pistola":
			_rect(buf, s, 10, 15, 37, 22, hi, 2.0)
			_rect(buf, s, 12, 21, 19, 35, lo, 2.0)
			_rect(buf, s, 19, 21, 25, 26, tint, 1.0)
		"arma_escopeta":
			_seg(buf, s, 8, 31, 40, 15, 5.0, hi)
			_seg(buf, s, 14, 30, 24, 25, 6.2, lo)
		"arma_rifle":
			_seg(buf, s, 7, 32, 41, 14, 4.2, hi)
			_rect(buf, s, 19, 14, 30, 18, tint, 1.5)
			_seg(buf, s, 15, 28, 20, 34, 3.8, lo)
		"arma_arco":
			_ring(buf, s, 16, 24, 12.0, 15.5, hi)
			_rect(buf, s, 6, 8, 19, 40, Color(0, 0, 0, 0), 0.0)
			_seg(buf, s, 19, 10, 19, 38, 2.0, tint)
			_seg(buf, s, 12, 24, 39, 24, 3.2, hi)
			_tri(buf, s, Vector2(42, 24), Vector2(34, 19), Vector2(34, 29), hi)
		"armadura":
			_tri(buf, s, Vector2(12, 11), Vector2(36, 11), Vector2(34, 37), tint)
			_tri(buf, s, Vector2(12, 11), Vector2(34, 37), Vector2(14, 37), tint)
			_rect(buf, s, 18, 11, 30, 17, Color(0, 0, 0, 0), 0.0)
			_rect(buf, s, 17, 21, 31, 32, lo, 2.0)
		"mochila":
			_rect(buf, s, 13, 14, 35, 39, tint, 5.0)
			_ring(buf, s, 24, 14, 4.0, 6.8, hi)
			_rect(buf, s, 16, 26, 32, 35, lo, 2.0)
		"ammo_pistola":
			for ox in [14.0, 24.0, 34.0]:
				_rect(buf, s, ox - 3.0, 18, ox + 3.0, 36, tint, 1.2)
				_tri(buf, s, Vector2(ox, 11), Vector2(ox - 3.0, 18), Vector2(ox + 3.0, 18), hi)
		"ammo_escopeta":
			for ox in [17.0, 31.0]:
				_rect(buf, s, ox - 4.0, 12, ox + 4.0, 30, tint, 1.5)
				_rect(buf, s, ox - 4.0, 30, ox + 4.0, 37, Color(0.95, 0.82, 0.35), 1.0)
		"ammo_rifle":
			for ox in [17.0, 31.0]:
				_rect(buf, s, ox - 3.2, 20, ox + 3.2, 38, tint, 1.0)
				_tri(buf, s, Vector2(ox, 8), Vector2(ox - 2.8, 20), Vector2(ox + 2.8, 20), hi)
		"ammo_flecha":
			_seg(buf, s, 11, 37, 36, 12, 3.2, tint)
			_tri(buf, s, Vector2(39, 9), Vector2(30, 12), Vector2(36, 18), hi)
			_seg(buf, s, 11, 37, 16, 38, 2.5, hi)
		"piece_marco":
			_rect(buf, s, 9, 9, 39, 39, tint, 2.0)
			_rect(buf, s, 15, 15, 33, 33, Color(0, 0, 0, 0), 0.0)
			_seg(buf, s, 13, 13, 35, 35, 3.2, hi)
		"piece_muro":
			_rect(buf, s, 8, 12, 40, 36, tint, 2.0)
			_seg(buf, s, 8, 24, 40, 24, 2.2, lo)
			_seg(buf, s, 24, 12, 24, 24, 2.2, lo)
			_seg(buf, s, 16, 24, 16, 36, 2.2, lo)
			_seg(buf, s, 32, 24, 32, 36, 2.2, lo)
		"piece_barricada":
			_rect(buf, s, 8, 22, 40, 36, tint, 2.5)
			_seg(buf, s, 12, 22, 16, 13, 3.8, hi)
			_seg(buf, s, 24, 22, 24, 12, 3.8, hi)
			_seg(buf, s, 36, 22, 32, 13, 3.8, hi)
		"piece_puerta":
			_rect(buf, s, 12, 9, 36, 39, tint, 2.5)
			_rect(buf, s, 16, 13, 32, 36, lo, 1.5)
			_circle(buf, s, 29, 25, 2.5, hi)
		"piece_trampa":
			_rect(buf, s, 8, 31, 40, 37, lo, 2.0)
			_tri(buf, s, Vector2(14, 13), Vector2(10, 31), Vector2(18, 31), hi)
			_tri(buf, s, Vector2(24, 11), Vector2(20, 31), Vector2(28, 31), hi)
			_tri(buf, s, Vector2(34, 13), Vector2(30, 31), Vector2(38, 31), hi)
		"piece_alambre":
			_seg(buf, s, 8, 24, 40, 24, 2.6, tint)
			_ring(buf, s, 16, 24, 4.5, 7.0, hi)
			_ring(buf, s, 24, 24, 4.5, 7.0, tint)
			_ring(buf, s, 32, 24, 4.5, 7.0, hi)
		"piece_torre":
			_tri(buf, s, Vector2(16, 16), Vector2(32, 16), Vector2(36, 39), lo)
			_tri(buf, s, Vector2(16, 16), Vector2(36, 39), Vector2(12, 39), lo)
			_rect(buf, s, 11, 9, 37, 17, hi, 2.0)
			_rect(buf, s, 18, 12, 30, 15, lo, 1.0)
		"piece_torreta":
			_rect(buf, s, 13, 29, 35, 38, lo, 2.5)
			_circle(buf, s, 21, 22, 8.0, tint)
			_rect(buf, s, 23, 18, 42, 24, hi, 2.0)
		"piece_foco":
			_rect(buf, s, 19, 25, 29, 38, lo, 2.0)
			_circle(buf, s, 24, 18, 8.5, hi)
			_seg(buf, s, 24, 5, 24, 8, 3.0, tint)
			_seg(buf, s, 11, 14, 14, 16, 3.0, tint)
			_seg(buf, s, 37, 14, 34, 16, 3.0, tint)
		"piece_huerto":
			_rect(buf, s, 9, 28, 39, 37, Color(0.55, 0.36, 0.20), 2.5)
			_circle(buf, s, 17, 21, 5.5, tint)
			_circle(buf, s, 31, 21, 5.5, hi)
			_circle(buf, s, 24, 16, 6.0, tint)
		"piece_pozo":
			_rect(buf, s, 11, 24, 37, 38, Color(0.68, 0.72, 0.76), 2.5)
			_tri(buf, s, Vector2(9, 17), Vector2(24, 8), Vector2(39, 17), Color(0.75, 0.52, 0.30))
			_rect(buf, s, 15, 26, 33, 33, hi, 2.0)
		"piece_forja":
			_rect(buf, s, 10, 14, 38, 38, Color(0.56, 0.60, 0.64), 4.0)
			_circle(buf, s, 24, 28, 7.0, tint)
			_circle(buf, s, 24, 26, 4.0, hi)
		"piece_mesa":
			_rect(buf, s, 9, 18, 39, 25, hi, 2.0)
			_rect(buf, s, 12, 25, 17, 37, lo, 1.5)
			_rect(buf, s, 31, 25, 36, 37, lo, 1.5)
			_rect(buf, s, 18, 12, 23, 18, tint, 1.0)
			_rect(buf, s, 26, 11, 31, 18, tint, 1.0)
		_:
			_rect(buf, s, 12, 12, 36, 36, tint, 4.0)

	var img := Image.create_from_data(s, s, false, Image.FORMAT_RGBA8, buf)
	if out_size != s:
		img.resize(out_size, out_size, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)
