class_name Art
extends RefCounted
## Dibujo procedural en vista 3/4 (estilo "pintado"): árboles, edificios, piezas, personajes y zombies.
## Todos los métodos se llaman desde el _draw() de un CanvasItem. Cuando haya sprites reales,
## se reemplazan acá sin tocar el core ni el HUD.

const OUTLINE := Color(0.05, 0.04, 0.03, 0.85)

static func _reset(ci: CanvasItem) -> void:
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func shadow(ci: CanvasItem, p: Vector2, rx: float, a: float = 0.38) -> void:
	ci.draw_set_transform(p, 0.0, Vector2(1.0, 0.38))
	ci.draw_circle(Vector2.ZERO, rx, Color(0, 0, 0, a))
	_reset(ci)

static func ring(ci: CanvasItem, p: Vector2, r: float, col: Color, w: float = 2.0) -> void:
	ci.draw_set_transform(p, 0.0, Vector2(1.0, 0.42))
	ci.draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, col, w)
	_reset(ci)

static func _shade(c: Color, k: float) -> Color:
	return Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), c.a)

# ----------------------------------------------------------------- naturaleza

static func tree(ci: CanvasItem, p: Vector2, s: float, v: float) -> void:
	shadow(ci, p + Vector2(5 * s, 2), 17 * s, 0.35)
	ci.draw_rect(Rect2(p + Vector2(-3 * s, -16 * s), Vector2(6 * s, 16 * s)), Color(0.28, 0.19, 0.11))
	var dark := Color(0.09 + 0.05 * v, 0.2 + 0.08 * v, 0.08)
	ci.draw_circle(p + Vector2(0, -27 * s), 15 * s, dark)
	ci.draw_circle(p + Vector2(-9 * s, -20 * s), 11 * s, _shade(dark, 0.9))
	ci.draw_circle(p + Vector2(9 * s, -21 * s), 11 * s, _shade(dark, 1.05))
	ci.draw_circle(p + Vector2(-4 * s, -32 * s), 9 * s, _shade(dark, 1.35))
	ci.draw_circle(p + Vector2(5 * s, -29 * s), 5 * s, _shade(dark, 1.55))

static func dead_tree(ci: CanvasItem, p: Vector2, s: float) -> void:
	shadow(ci, p, 9 * s, 0.3)
	var c := Color(0.22, 0.17, 0.13)
	ci.draw_line(p, p + Vector2(0, -30 * s), c, 4 * s)
	ci.draw_line(p + Vector2(0, -20 * s), p + Vector2(-10 * s, -32 * s), c, 2.5 * s)
	ci.draw_line(p + Vector2(0, -24 * s), p + Vector2(9 * s, -34 * s), c, 2.5 * s)
	ci.draw_line(p + Vector2(-5 * s, -26 * s), p + Vector2(-9 * s, -24 * s), c, 1.5 * s)

static func bush(ci: CanvasItem, p: Vector2, s: float, v: float) -> void:
	shadow(ci, p + Vector2(2, 1), 11 * s, 0.3)
	var c := Color(0.15 + 0.06 * v, 0.28 + 0.06 * v, 0.1)
	ci.draw_circle(p + Vector2(-5 * s, -5 * s), 7 * s, _shade(c, 0.85))
	ci.draw_circle(p + Vector2(5 * s, -5 * s), 7 * s, c)
	ci.draw_circle(p + Vector2(0, -9 * s), 7 * s, _shade(c, 1.25))

static func rock(ci: CanvasItem, p: Vector2, s: float) -> void:
	shadow(ci, p + Vector2(2, 1), 11 * s, 0.35)
	var pts := PackedVector2Array([p + Vector2(-9 * s, 0), p + Vector2(-6 * s, -8 * s), p + Vector2(2 * s, -11 * s), p + Vector2(9 * s, -5 * s), p + Vector2(10 * s, 0)])
	ci.draw_colored_polygon(pts, Color(0.42, 0.42, 0.4))
	ci.draw_polyline(pts + PackedVector2Array([pts[0]]), OUTLINE, 1.0)
	ci.draw_line(p + Vector2(-5 * s, -7 * s), p + Vector2(2 * s, -10 * s), Color(0.6, 0.6, 0.57), 2.0)

# ----------------------------------------------------------------- edificios

const LUGAR_PALETTE := {
	"casa": [Color(0.55, 0.45, 0.36), Color(0.5, 0.2, 0.17)],
	"supermercado": [Color(0.5, 0.52, 0.45), Color(0.25, 0.4, 0.3)],
	"hospital": [Color(0.78, 0.78, 0.76), Color(0.7, 0.25, 0.25)],
	"comisaria": [Color(0.4, 0.45, 0.55), Color(0.2, 0.25, 0.4)],
	"taller_gasolinera": [Color(0.5, 0.45, 0.32), Color(0.55, 0.38, 0.15)],
	"deposito_militar": [Color(0.38, 0.42, 0.32), Color(0.28, 0.33, 0.24)],
}

## `r` es la huella del edificio en píxeles. Fachada abajo y techo arriba (vista 3/4).
static func building(ci: CanvasItem, r: Rect2, lugar: String, label_font: Font, roof_alpha: float = 1.0) -> void:
	var pal: Array = LUGAR_PALETTE.get(lugar, [Color(0.5, 0.5, 0.5), Color(0.4, 0.3, 0.3)])
	var wall: Color = pal[0]
	var roof: Color = pal[1]
	shadow(ci, r.position + Vector2(r.size.x * 0.5, r.size.y + 3), r.size.x * 0.5, 0.22)
	var face_h := minf(r.size.y * 0.45, 30.0)
	var face := Rect2(r.position + Vector2(0, r.size.y - face_h), Vector2(r.size.x, face_h))
	ci.draw_rect(face, _shade(wall, 0.8))
	# Ventanas y puerta en la fachada
	var nwin := maxi(int(r.size.x / 40.0), 2)
	for k in nwin:
		var wx := face.position.x + r.size.x * (k + 0.5) / nwin
		if k == nwin / 2:
			ci.draw_rect(Rect2(wx - 6, face.end.y - 18, 12, 18), Color(0.16, 0.11, 0.08))
		else:
			ci.draw_rect(Rect2(wx - 5, face.position.y + 6, 10, 9), Color(0.1, 0.13, 0.17))
			ci.draw_rect(Rect2(wx - 5, face.position.y + 6, 10, 9), Color(0.55, 0.5, 0.4), false, 1.0)
	# Techo (más ancho que la pared, desplazado arriba)
	var roof_r := Rect2(r.position + Vector2(-5, -12), Vector2(r.size.x + 10, r.size.y - face_h + 12 + 4))
	var ra := roof_alpha
	ci.draw_rect(roof_r, Color(roof, ra))
	for k in range(1, int(roof_r.size.y / 8.0)):
		ci.draw_line(roof_r.position + Vector2(0, k * 8), roof_r.position + Vector2(roof_r.size.x, k * 8), Color(_shade(roof, 0.82), ra), 1.0)
	ci.draw_rect(Rect2(roof_r.position.x, roof_r.end.y - 4, roof_r.size.x, 4), Color(_shade(roof, 0.6), ra))
	ci.draw_rect(roof_r, Color(OUTLINE, ra), false, 2.0)
	ci.draw_rect(face, OUTLINE, false, 1.5)
	if lugar == "hospital":
		var c := roof_r.get_center()
		ci.draw_rect(Rect2(c.x - 3, c.y - 9, 6, 18), Color.WHITE)
		ci.draw_rect(Rect2(c.x - 9, c.y - 3, 18, 6), Color.WHITE)
	elif label_font != null and ra > 0.9:
		ci.draw_string(label_font, roof_r.position + Vector2(4, roof_r.size.y * 0.5 + 4), lugar.replace("_", " "), HORIZONTAL_ALIGNMENT_CENTER, roof_r.size.x - 8, 12, Color(1, 1, 1, 0.8))

static func crate(ci: CanvasItem, p: Vector2, full: bool, t: float) -> void:
	shadow(ci, p + Vector2(0, 5), 11, 0.4)
	var c := Color(0.56, 0.38, 0.18) if full else Color(0.33, 0.28, 0.22)
	var r := Rect2(p + Vector2(-9, -12), Vector2(18, 15))
	ci.draw_rect(r, c)
	ci.draw_rect(Rect2(r.position, Vector2(18, 5)), _shade(c, 1.25))
	ci.draw_line(r.position + Vector2(0, 8), r.position + Vector2(18, 8), _shade(c, 0.7), 1.0)
	ci.draw_rect(r, OUTLINE, false, 1.5)
	if full:
		var a := 0.35 + 0.25 * sin(t * 3.0)
		ci.draw_arc(p + Vector2(0, -5), 15.0, 0.0, TAU, 24, Color(1, 0.85, 0.3, a), 2.0)

static func body_on_ground(ci: CanvasItem, p: Vector2) -> void:
	shadow(ci, p, 12, 0.35)
	ci.draw_rect(Rect2(p + Vector2(-9, -5), Vector2(14, 7)), Color(0.28, 0.24, 0.3))
	ci.draw_circle(p + Vector2(8, -2), 4.5, Color(0.7, 0.55, 0.45))
	ci.draw_line(p + Vector2(-9, -2), p + Vector2(-15, 1), Color(0.18, 0.16, 0.2), 3.0)

# ----------------------------------------------------------------- base y piezas

static func central(ci: CanvasItem, p: Vector2, t: float, hp_ratio: float) -> void:
	# Refugio: tienda de lona con fogata y bandera. `p` es el centro del tile.
	shadow(ci, p + Vector2(4, 22), 46, 0.4)
	ci.draw_rect(Rect2(p + Vector2(-44, -6), Vector2(88, 34)), Color(0.3, 0.24, 0.17))
	var tent := PackedVector2Array([p + Vector2(-40, 24), p + Vector2(0, -34), p + Vector2(40, 24)])
	var canvas := Color(0.55, 0.5, 0.36).lerp(Color(0.35, 0.25, 0.2), 1.0 - hp_ratio)
	ci.draw_colored_polygon(tent, canvas)
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -34), p + Vector2(40, 24), p + Vector2(8, 24)]), _shade(canvas, 0.75))
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-9, 24), p + Vector2(0, -2), p + Vector2(9, 24)]), Color(0.1, 0.08, 0.06))
	ci.draw_polyline(PackedVector2Array([tent[0], tent[1], tent[2], tent[0]]), OUTLINE, 2.0)
	ci.draw_line(p + Vector2(0, -34), p + Vector2(0, -58), Color(0.3, 0.22, 0.14), 3.0)
	var wave := sin(t * 3.0) * 3.0
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -58), p + Vector2(20 + wave, -54), p + Vector2(0, -48)]), Color(0.8, 0.2, 0.15))
	# Fogata
	var f := p + Vector2(-58, 24)
	shadow(ci, f + Vector2(0, 3), 12, 0.35)
	ci.draw_line(f + Vector2(-9, 2), f + Vector2(9, -2), Color(0.3, 0.2, 0.12), 4.0)
	ci.draw_line(f + Vector2(-9, -2), f + Vector2(9, 2), Color(0.25, 0.17, 0.1), 4.0)
	var fl := 7.0 + sin(t * 11.0) * 2.0
	ci.draw_colored_polygon(PackedVector2Array([f + Vector2(-6, 0), f + Vector2(0, -fl - 6), f + Vector2(6, 0)]), Color(1, 0.55, 0.12))
	ci.draw_colored_polygon(PackedVector2Array([f + Vector2(-3, 0), f + Vector2(0, -fl), f + Vector2(3, 0)]), Color(1, 0.9, 0.4))

static func wall_wood(ci: CanvasItem, rc: Rect2, ratio: float) -> void:
	shadow(ci, rc.position + Vector2(rc.size.x * 0.55, rc.size.y), rc.size.x * 0.6, 0.35)
	var n := 4
	var w := rc.size.x / n
	for k in n:
		var x := rc.position.x + k * w
		var h := rc.size.y + 8.0 + (3.0 if k % 2 == 0 else 0.0)
		var col := Color(0.5, 0.33, 0.17)
		col = _shade(col, 0.55 + 0.45 * ratio + (0.08 if k % 2 == 0 else 0.0))
		var top := rc.end.y - h
		ci.draw_rect(Rect2(x + 0.5, top + 3, w - 1, h - 3), col)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x + 0.5, top + 3), Vector2(x + w / 2, top - 2), Vector2(x + w - 0.5, top + 3)]), _shade(col, 1.15))
		ci.draw_rect(Rect2(x + 0.5, top + 3, w - 1, h - 3), OUTLINE, false, 1.0)
	ci.draw_line(rc.position + Vector2(0, rc.size.y * 0.55), rc.position + Vector2(rc.size.x, rc.size.y * 0.55), Color(0.2, 0.13, 0.07), 2.0)
	_cracks(ci, rc, ratio)

static func wall_metal(ci: CanvasItem, rc: Rect2, ratio: float) -> void:
	shadow(ci, rc.position + Vector2(rc.size.x * 0.55, rc.size.y), rc.size.x * 0.6, 0.35)
	var top := rc.position.y - 10.0
	var r := Rect2(rc.position.x, top, rc.size.x, rc.size.y + 8.0)
	var c := _shade(Color(0.58, 0.63, 0.68), 0.55 + 0.45 * ratio)
	ci.draw_rect(r, c)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 7)), _shade(c, 1.25))
	for k in 3:
		ci.draw_line(r.position + Vector2(0, 14 + k * 11), r.position + Vector2(r.size.x, 14 + k * 11), _shade(c, 0.72), 1.5)
	for k in range(0, int(r.size.x / 10.0)):
		ci.draw_circle(r.position + Vector2(5 + k * 10, 4), 1.4, Color(0.25, 0.27, 0.3))
	ci.draw_rect(r, OUTLINE, false, 1.5)
	_cracks(ci, rc, ratio)

static func barricade(ci: CanvasItem, rc: Rect2, ratio: float) -> void:
	shadow(ci, rc.get_center() + Vector2(0, rc.size.y * 0.4), rc.size.x * 0.5, 0.3)
	var c := _shade(Color(0.55, 0.4, 0.22), 0.6 + 0.4 * ratio)
	var a := rc.position + Vector2(3, rc.size.y - 3)
	var b := rc.position + Vector2(rc.size.x - 3, 2)
	ci.draw_line(a, b, c, 5.0)
	ci.draw_line(rc.position + Vector2(3, 2), rc.position + Vector2(rc.size.x - 3, rc.size.y - 3), _shade(c, 0.85), 5.0)
	ci.draw_line(rc.position + Vector2(2, rc.size.y * 0.5), rc.position + Vector2(rc.size.x - 2, rc.size.y * 0.5), _shade(c, 1.1), 4.0)
	ci.draw_line(rc.position + Vector2(6, rc.size.y - 3), rc.position + Vector2(6, rc.size.y - 12), Color(0.7, 0.7, 0.72), 1.5)
	ci.draw_line(rc.position + Vector2(rc.size.x - 6, 3), rc.position + Vector2(rc.size.x - 6, 12), Color(0.7, 0.7, 0.72), 1.5)

static func door(ci: CanvasItem, rc: Rect2, ratio: float) -> void:
	shadow(ci, rc.position + Vector2(rc.size.x * 0.55, rc.size.y), rc.size.x * 0.6, 0.3)
	var top := rc.position.y - 8.0
	var frame := Rect2(rc.position.x + 2, top, rc.size.x - 4, rc.size.y + 6.0)
	ci.draw_rect(frame, Color(0.25, 0.16, 0.09))
	var leaf := frame.grow(-4)
	var c := _shade(Color(0.45, 0.62, 0.36), 0.6 + 0.4 * ratio)
	ci.draw_rect(leaf, c)
	ci.draw_line(leaf.position + Vector2(leaf.size.x / 2, 0), leaf.position + Vector2(leaf.size.x / 2, leaf.size.y), _shade(c, 0.6), 2.0)
	ci.draw_circle(leaf.position + Vector2(leaf.size.x * 0.72, leaf.size.y * 0.55), 2.2, Color(0.85, 0.75, 0.3))
	ci.draw_rect(frame, OUTLINE, false, 1.5)

static func spikes(ci: CanvasItem, rc: Rect2, ratio: float) -> void:
	var c := rc.get_center()
	ci.draw_rect(Rect2(c + Vector2(-15, 2), Vector2(30, 10)), Color(0.28, 0.2, 0.13))
	for k in 5:
		var x := -12.0 + k * 6.0
		var ty := -8.0 + (k % 2) * 3.0
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(x - 3, 4), c + Vector2(x, ty), c + Vector2(x + 3, 4)]), Color(0.72, 0.74, 0.78))
	ci.draw_rect(Rect2(c + Vector2(-15, 2), Vector2(30, 10)), OUTLINE, false, 1.0)

static func tower(ci: CanvasItem, rc: Rect2, ratio: float, manned: bool, t: float) -> void:
	var b := rc.position + Vector2(rc.size.x / 2, rc.size.y)
	shadow(ci, b + Vector2(8, 2), 22, 0.4)
	var wood := _shade(Color(0.42, 0.28, 0.14), 0.6 + 0.4 * ratio)
	for dx in [-14.0, 14.0]:
		ci.draw_line(b + Vector2(dx, 0), b + Vector2(dx * 0.8, -52), wood, 4.0)
	ci.draw_line(b + Vector2(-14, -10), b + Vector2(11, -38), _shade(wood, 0.8), 2.0)
	ci.draw_line(b + Vector2(14, -10), b + Vector2(-11, -38), _shade(wood, 0.8), 2.0)
	ci.draw_rect(Rect2(b + Vector2(-20, -58), Vector2(40, 8)), _shade(wood, 1.15))
	ci.draw_rect(Rect2(b + Vector2(-20, -74), Vector2(40, 16)), _shade(wood, 0.9))
	ci.draw_colored_polygon(PackedVector2Array([b + Vector2(-26, -74), b + Vector2(0, -94), b + Vector2(26, -74)]), Color(0.45, 0.22, 0.18))
	ci.draw_rect(Rect2(b + Vector2(-20, -58), Vector2(40, 8)), OUTLINE, false, 1.0)
	if manned:
		ci.draw_circle(b + Vector2(0, -66), 4, Color(0.8, 0.6, 0.5))
	else:
		ci.draw_string(ThemeDB.fallback_font, b + Vector2(-9, -62), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 0.5, 0.6 + 0.4 * sin(t * 5.0)))

static func turret(ci: CanvasItem, rc: Rect2, ratio: float, aim: Vector2) -> void:
	var c := rc.get_center()
	shadow(ci, c + Vector2(0, 12), 18, 0.4)
	var m := _shade(Color(0.35, 0.55, 0.58), 0.6 + 0.4 * ratio)
	ci.draw_rect(Rect2(c + Vector2(-14, -2), Vector2(28, 14)), _shade(m, 0.7))
	ci.draw_circle(c + Vector2(0, -6), 12, m)
	ci.draw_line(c + Vector2(0, -8), c + Vector2(0, -8) + aim * 20.0, Color(0.15, 0.17, 0.2), 5.0)
	ci.draw_arc(c + Vector2(0, -6), 12, 0.0, TAU, 20, OUTLINE, 1.5)

static func garden(ci: CanvasItem, rc: Rect2, ratio: float, t: float) -> void:
	ci.draw_rect(rc.grow(-2), Color(0.3, 0.2, 0.12))
	for row in 3:
		var y := rc.position.y + 8 + row * 11.0
		ci.draw_line(Vector2(rc.position.x + 4, y), Vector2(rc.end.x - 4, y), Color(0.2, 0.13, 0.07), 2.0)
		for k in 4:
			var x := rc.position.x + 8 + k * 8.0
			var sway := sin(t * 2.0 + k + row) * 1.2
			ci.draw_line(Vector2(x, y), Vector2(x + sway, y - 7), Color(0.35, 0.75, 0.25), 2.0)
			ci.draw_circle(Vector2(x + sway, y - 8), 2.2, Color(0.5, 0.85, 0.3))
	ci.draw_rect(rc.grow(-2), OUTLINE, false, 1.5)

static func well(ci: CanvasItem, rc: Rect2, ratio: float) -> void:
	var c := rc.get_center() + Vector2(0, 4)
	shadow(ci, c + Vector2(0, 10), 18, 0.4)
	ci.draw_circle(c, 15, Color(0.5, 0.5, 0.48))
	ci.draw_circle(c, 11, Color(0.12, 0.22, 0.38))
	ci.draw_circle(c + Vector2(-3, -2), 3, Color(0.4, 0.55, 0.75, 0.6))
	ci.draw_arc(c, 15, 0.0, TAU, 20, OUTLINE, 1.5)
	ci.draw_line(c + Vector2(-14, 0), c + Vector2(-14, -26), Color(0.35, 0.24, 0.13), 3.0)
	ci.draw_line(c + Vector2(14, 0), c + Vector2(14, -26), Color(0.35, 0.24, 0.13), 3.0)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-20, -24), c + Vector2(0, -38), c + Vector2(20, -24)]), Color(0.45, 0.25, 0.18))

static func _cracks(ci: CanvasItem, rc: Rect2, ratio: float) -> void:
	if ratio > 0.7:
		return
	var n := 1 if ratio > 0.4 else 3
	for k in n:
		var x := rc.position.x + rc.size.x * (0.25 + 0.25 * k)
		ci.draw_polyline(PackedVector2Array([Vector2(x, rc.position.y - 4), Vector2(x + 4, rc.position.y + 6), Vector2(x - 2, rc.position.y + 14), Vector2(x + 3, rc.end.y)]), Color(0.05, 0.03, 0.02, 0.9), 1.5)

# ----------------------------------------------------------------- personas

## `p` son los pies. `face` es la dirección a la que apunta. `phase` anima la caminata.
static func person(ci: CanvasItem, p: Vector2, s: float, cloth: Color, hair: Color, face: Vector2, phase: float, moving: bool, weapon_len: float, weapon_col: Color) -> void:
	shadow(ci, p + Vector2(0, 1), 10 * s, 0.4)
	var swing := sin(phase) * 3.5 * s if moving else 0.0
	var bob := absf(sin(phase)) * 1.4 * s if moving else 0.0
	var pants := _shade(cloth, 0.45)
	ci.draw_line(p + Vector2(-2.6 * s, -9 * s - bob), p + Vector2(-2.6 * s + swing, 0), pants, 3.4 * s)
	ci.draw_line(p + Vector2(2.6 * s, -9 * s - bob), p + Vector2(2.6 * s - swing, 0), pants, 3.4 * s)
	var tp := p + Vector2(0, -bob)
	var skin := Color(0.86, 0.7, 0.58)
	# brazo trasero
	ci.draw_line(tp + Vector2(-5 * s, -19 * s), tp + Vector2(-6 * s - swing * 0.4, -10 * s), _shade(cloth, 0.8), 3.0 * s)
	ci.draw_rect(Rect2(tp + Vector2(-5.5 * s, -20 * s), Vector2(11 * s, 13 * s)), cloth)
	ci.draw_rect(Rect2(tp + Vector2(-5.5 * s, -9.5 * s), Vector2(11 * s, 2.2 * s)), Color(0.15, 0.1, 0.07))
	ci.draw_rect(Rect2(tp + Vector2(-5.5 * s, -20 * s), Vector2(11 * s, 13 * s)), OUTLINE, false, 1.0)
	# brazo con arma
	var hand := tp + Vector2(0, -14 * s) + face * 7.0 * s
	ci.draw_line(tp + Vector2(5 * s, -18.5 * s), hand, skin, 3.0 * s)
	if weapon_len > 0.0:
		ci.draw_line(hand - face * 2.0 * s, hand + face * weapon_len * s, weapon_col, 2.6 * s)
	ci.draw_circle(hand, 1.8 * s, skin)
	# cabeza
	ci.draw_circle(tp + Vector2(0, -27.4 * s), 5.2 * s, hair)
	ci.draw_circle(tp + Vector2(face.x * 0.8 * s, -25.4 * s), 4.5 * s, skin)
	ci.draw_arc(tp + Vector2(0, -26.5 * s), 5.2 * s, 0.0, TAU, 14, OUTLINE, 1.0)

static func zombie(ci: CanvasItem, p: Vector2, s: float, kind: int, phase: float, chasing: bool, hurt: float) -> void:
	shadow(ci, p + Vector2(0, 1), 10 * s, 0.4)
	var skin: Color = [Color(0.5, 0.62, 0.42), Color(0.7, 0.68, 0.38), Color(0.55, 0.38, 0.4)][kind]
	var cloth: Color = [Color(0.3, 0.3, 0.36), Color(0.45, 0.25, 0.2), Color(0.25, 0.2, 0.22)][kind]
	var lurch := sin(phase) * 2.0 * s
	var bob := absf(sin(phase)) * 1.2 * s
	var tp := p + Vector2(0, -bob)
	var w := 11.0 * s if kind != 2 else 15.0 * s
	var pants := _shade(cloth, 0.55)
	ci.draw_line(p + Vector2(-2.6 * s, -9 * s), p + Vector2(-2.6 * s + lurch, 0), pants, 3.6 * s)
	ci.draw_line(p + Vector2(2.6 * s, -9 * s), p + Vector2(2.6 * s - lurch, 0), pants, 3.6 * s)
	var body := Rect2(tp + Vector2(-w / 2, -20 * s), Vector2(w, 13 * s))
	ci.draw_rect(body, cloth)
	ci.draw_line(body.position + Vector2(2, 3), body.position + Vector2(w * 0.6, 9 * s), Color(0.5, 0.05, 0.05, 0.8), 1.6)
	ci.draw_rect(body, OUTLINE, false, 1.0)
	# brazos estirados hacia adelante
	var reach := (9.0 if chasing else 6.0) * s
	for sx in [-1.0, 1.0]:
		ci.draw_line(tp + Vector2(sx * w * 0.5, -18 * s), tp + Vector2(sx * (w * 0.5 + 1.5 * s), -18 * s + reach + sin(phase + sx) * 1.5 * s), skin, 3.0 * s)
	var head := tp + Vector2(sin(phase * 0.5) * 1.2 * s, -25.5 * s)
	ci.draw_circle(head, 5.0 * s, skin)
	ci.draw_arc(head, 5.0 * s, 0.0, TAU, 14, OUTLINE, 1.0)
	ci.draw_circle(head + Vector2(-1.8 * s, -0.5 * s), 1.0 * s, Color(0.95, 0.15, 0.1))
	ci.draw_circle(head + Vector2(1.8 * s, -0.5 * s), 1.0 * s, Color(0.95, 0.15, 0.1))
	if hurt > 0.0:
		ci.draw_circle(tp + Vector2(0, -14 * s), 12 * s, Color(1, 0.2, 0.2, 0.3 * hurt))

static func outpost(ci: CanvasItem, rc: Rect2, ratio: float, t: float) -> void:
	var c := rc.get_center()
	shadow(ci, c + Vector2(4, 16), 34, 0.4)
	var wood := _shade(Color(0.45, 0.31, 0.17), 0.6 + 0.4 * ratio)
	ci.draw_rect(Rect2(c + Vector2(-26, -10), Vector2(52, 28)), _shade(wood, 0.8))
	for k in 6:
		ci.draw_line(c + Vector2(-26 + k * 10.4, -10), c + Vector2(-26 + k * 10.4, 18), _shade(wood, 0.6), 1.0)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-32, -8), c + Vector2(0, -34), c + Vector2(32, -8)]), Color(0.28, 0.4, 0.55))
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -34), c + Vector2(32, -8), c + Vector2(6, -8)]), Color(0.2, 0.3, 0.42))
	ci.draw_rect(Rect2(c + Vector2(-6, 2), Vector2(12, 16)), Color(0.14, 0.1, 0.07))
	ci.draw_rect(Rect2(c + Vector2(-26, -10), Vector2(52, 28)), OUTLINE, false, 1.5)
	ci.draw_line(c + Vector2(0, -34), c + Vector2(0, -56), Color(0.3, 0.22, 0.14), 3.0)
	var wave := sin(t * 3.0) * 3.0
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -56), c + Vector2(18 + wave, -52), c + Vector2(0, -46)]), Color(0.25, 0.55, 0.9))

static func site_marker(ci: CanvasItem, p: Vector2, label: String, t: float) -> void:
	shadow(ci, p + Vector2(0, 4), 12, 0.3)
	ci.draw_line(p + Vector2(0, 2), p + Vector2(0, -34), Color(0.7, 0.7, 0.72), 2.5)
	var wave := sin(t * 3.0) * 2.5
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -34), p + Vector2(16 + wave, -30), p + Vector2(0, -24)]), Color(0.3, 0.65, 1.0, 0.9))
	ci.draw_string(ThemeDB.fallback_font, p + Vector2(-60, -42), label, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color(0.7, 0.9, 1.0))
