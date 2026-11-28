class_name WorldView
extends Node2D
## Vista del mundo: dibuja el estado del core (vista 3/4 procedural, ver art.gd), maneja la
## cámara, la selección y las órdenes. Todo el dibujo vive en esta clase y en Art.

signal equipment_toggled
signal help_toggled
signal order_failed(text: String)

const TILE := 40.0
const CHAR_SCALE := 1.35
const KIND_SCALE := [1.3, 1.2, 1.75]
const CHAR_COLORS := [Color(0.25, 0.55, 0.9), Color(0.9, 0.55, 0.15), Color(0.65, 0.4, 0.85), Color(0.3, 0.75, 0.5), Color(0.9, 0.35, 0.45), Color(0.85, 0.8, 0.3)]
const HAIR_COLORS := [Color(0.2, 0.12, 0.07), Color(0.55, 0.35, 0.12), Color(0.1, 0.1, 0.12), Color(0.7, 0.6, 0.3), Color(0.35, 0.15, 0.1), Color(0.5, 0.5, 0.5)]
const BUILD_ORDER := ["barricada", "muro_madera", "muro_metal", "puerta_madera", "trampa_pinchos", "torre_vigia", "torreta", "huerto", "pozo"]

const GROUND_SHADER := """
shader_type canvas_item;
uniform vec2 map_px;
uniform vec2 base_center;
uniform float base_r;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}
void fragment() {
	vec2 wp = UV * map_px;
	float n = fbm(wp / 140.0);
	float n2 = fbm(wp / 22.0 + 7.0);
	float n3 = fbm(wp / 6.0 + 19.0);
	vec3 grass_a = vec3(0.2, 0.3, 0.13);
	vec3 grass_b = vec3(0.32, 0.42, 0.17);
	vec3 dry = vec3(0.4, 0.37, 0.2);
	vec3 col = mix(grass_a, grass_b, n);
	col = mix(col, dry, smoothstep(0.55, 0.78, fbm(wp / 260.0 + 30.0)));
	col *= 0.86 + 0.22 * n2 + 0.08 * n3;
	float d = distance(wp, base_center);
	float dirt = 1.0 - smoothstep(base_r * 0.75, base_r * 1.1, d + (n2 - 0.5) * 90.0);
	vec3 soil = vec3(0.45, 0.37, 0.25) * (0.88 + 0.2 * n2 + 0.1 * n3);
	col = mix(col, soil, dirt * 0.92);
	COLOR = vec4(col, 1.0);
}
"""

var world: World
var selected: Array[int] = []
var build_piece := ""
var demolish := false
var show_help := true

var _cam: Camera2D
var _fog_tex: ImageTexture
var _fog_img: Image
var _fog_version := -1
var _fx: Array = []                 # {from,to,t,ranged}
var _box_start := Vector2.ZERO
var _boxing := false
var _panning := false
var _hover := Vector2i.ZERO
var _msg := ""
var _msg_t := 0.0
var _t := 0.0
var _decor: Array = []              # {p (px), kind, s, v}
var _roads: Array = []              # PackedVector2Array
var _decals: Array = []             # {p, age, r}
var _groups := {}
var _last_pos := {}
var _face := {}
var _moving := {}

func setup(w: World) -> void:
	world = w
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_cam = Camera2D.new()
	_cam.position = world.central_pos() * TILE
	_cam.zoom = Vector2(0.9, 0.9)
	add_child(_cam)
	_fog_img = Image.create(world.grid.width, world.grid.height, false, Image.FORMAT_RGBA8)
	_fog_tex = ImageTexture.create_from_image(_fog_img)
	world.shot.connect(func(a, b, r): _fx.append({"from": a, "to": b, "t": 0.0, "ranged": r}))
	selected = [0]
	_make_ground()
	_make_roads()
	_make_decor()

func _make_ground() -> void:
	var rect := ColorRect.new()
	rect.size = Vector2(world.grid.width, world.grid.height) * TILE
	rect.z_index = -100
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = GROUND_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("map_px", rect.size)
	mat.set_shader_parameter("base_center", world.central_pos() * TILE)
	mat.set_shader_parameter("base_r", world.grid.build_radius * TILE * 0.55)
	rect.material = mat
	add_child(rect)

func _make_roads() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var c0 := world.central_pos() * TILE
	for pt in world.data["mapa"]["puntos"]:
		var target := Vector2(pt["pos"][0], pt["pos"][1]) * TILE
		var pts := PackedVector2Array()
		var steps := 24
		var dir := (target - c0)
		var perp := dir.orthogonal().normalized()
		var wob := rng.randf_range(-1.0, 1.0)
		for k in range(steps + 1):
			var f := float(k) / steps
			pts.append(c0 + dir * f + perp * sin(f * PI * 2.0 * 1.3 + wob * 3.0) * 90.0 * sin(f * PI))
		_roads.append(pts)

func _make_decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var g := world.grid
	var rects: Array[Rect2] = []
	for b in world.buildings:
		var r: Rect2i = b["rect"]
		rects.append(Rect2(Vector2(r.position), Vector2(r.size)).grow(1.6))
	var pois: Array = world.data["mapa"]["puntos"]
	for _i in 1500:
		var p := Vector2(rng.randf_range(1.0, g.width - 1.0), rng.randf_range(1.0, g.height - 1.0))
		if p.distance_to(Vector2(g.central)) < g.build_radius + 3.0:
			continue
		var blocked := false
		for r in rects:
			if r.has_point(p):
				blocked = true
				break
		if blocked:
			continue
		# Menos vegetación dentro de las ciudades.
		var in_poi := false
		for pt in pois:
			if p.distance_to(Vector2(pt["pos"][0], pt["pos"][1])) < pt["radio"]:
				in_poi = true
		if in_poi and rng.randf() < 0.65:
			continue
		var roll := rng.randf()
		var kind := "tree" if roll < 0.52 else ("bush" if roll < 0.74 else ("rock" if roll < 0.88 else ("dead" if roll < 0.95 else "tree")))
		_decor.append({"p": p * TILE, "kind": kind, "s": rng.randf_range(0.8, 1.35), "v": rng.randf()})
	_decor.sort_custom(func(a, b): return a["p"].y < b["p"].y)

func camera_center() -> Vector2:
	return _cam.position / TILE

func camera_view_rect() -> Rect2:
	var sz := get_viewport_rect().size / _cam.zoom / TILE
	return Rect2(_cam.position / TILE - sz / 2.0, sz)

func center_on(tile_pos: Vector2) -> void:
	_cam.position = tile_pos * TILE

func flash(text: String) -> void:
	_msg = text
	_msg_t = 2.5

func selected_chars() -> Array[Character]:
	var out: Array[Character] = []
	for id in selected:
		if world.chars[id].alive:
			out.append(world.chars[id])
	return out

func select_only(id: int) -> void:
	selected = [id]

func toggle_select(id: int) -> void:
	if selected.has(id):
		selected.erase(id)
	else:
		selected.append(id)

func set_build_piece(id: String) -> void:
	demolish = false
	build_piece = "" if build_piece == id else id

func set_demolish(on: bool) -> void:
	build_piece = ""
	demolish = on

# ------------------------------------------------------------------ entrada

func _mouse_tile() -> Vector2:
	return get_global_mouse_position() / TILE

func _unhandled_input(e: InputEvent) -> void:
	if world == null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		_on_key(e)
	elif e is InputEventMouseButton:
		_on_mouse_button(e)
	elif e is InputEventMouseMotion:
		if _panning:
			_cam.position -= e.relative / _cam.zoom

func _on_key(e: InputEventKey) -> void:
	var k := e.keycode
	if k >= KEY_1 and k <= KEY_9:
		var i := k - KEY_1
		if e.ctrl_pressed:
			_groups[i] = selected.duplicate()
			flash("Grupo %d guardado (Alt+%d para llamarlo)" % [i + 1, i + 1])
		elif e.alt_pressed:
			if _groups.has(i):
				selected.clear()
				for id in _groups[i]:
					if world.chars[id].alive:
						selected.append(id)
		elif i < BUILD_ORDER.size():
			set_build_piece(BUILD_ORDER[i])
	elif k >= KEY_F1 and k <= KEY_F6:
		var i := k - KEY_F1
		if i < world.chars.size() and world.chars[i].alive:
			if e.shift_pressed:
				toggle_select(i)
			else:
				select_only(i)
	elif k == KEY_X:
		set_demolish(not demolish)
	elif k == KEY_ESCAPE:
		if build_piece != "" or demolish:
			build_piece = ""
			demolish = false
			get_viewport().set_input_as_handled()
	elif k == KEY_C:
		for c in selected_chars():
			_report(world.cmd_heal(c.id))
			break
	elif k == KEY_E:
		equipment_toggled.emit()
	elif k == KEY_H:
		help_toggled.emit()
	elif k == KEY_A and e.ctrl_pressed:
		selected.clear()
		for c in world.alive_chars():
			selected.append(c.id)
	elif k == KEY_HOME or k == KEY_B:
		center_on(world.central_pos())

func _on_mouse_button(e: InputEventMouseButton) -> void:
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed:
				_cam.zoom = (_cam.zoom * 1.12).clampf(0.35, 2.5)
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed:
				_cam.zoom = (_cam.zoom / 1.12).clampf(0.35, 2.5)
		MOUSE_BUTTON_MIDDLE:
			_panning = e.pressed
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				if build_piece != "" or demolish:
					_use_build_tool()
				else:
					_boxing = true
					_box_start = _mouse_tile()
			elif _boxing:
				_boxing = false
				_finish_selection(e.shift_pressed)
		MOUSE_BUTTON_RIGHT:
			if e.pressed:
				if build_piece != "" or demolish:
					build_piece = ""
					demolish = false
				else:
					_context_order(_mouse_tile())

func _report(err: String) -> void:
	if err == "":
		return
	var texts := {
		"sin_materiales": "Faltan materiales", "fuera_de_radio": "Fuera del radio de construcción", "ocupado": "Tile ocupado",
		"fuera_del_mapa": "Fuera del mapa", "sin_personaje": "Seleccioná un personaje para construir esto",
		"sin_medicina": "No hay medicina", "vida_completa": "Ya tiene la vida completa", "no_es_de_puesto": "No es una defensa de puesto",
		"ya_reclutado": "Ya está reclutado", "no_domina": "No domina ese tipo de arma",
		"ya_fundado": "Ya hay un puesto ahí", "limite_puestos": "Alcanzaste el máximo de puestos",
	}
	flash(texts.get(err, err))

func _use_build_tool() -> void:
	var t := _mouse_tile()
	var cell := Vector2i(floori(t.x), floori(t.y))
	if demolish:
		world.cmd_demolish(cell)
		return
	var ids: Array = []
	for c in selected_chars():
		ids.append(c.id)
	_report(world.cmd_build(ids, cell, build_piece))

func _finish_selection(additive: bool) -> void:
	var end := _mouse_tile()
	var rect := Rect2(_box_start, end - _box_start).abs()
	var picked: Array[int] = []
	if rect.size.length() < 0.3:
		var best := -1
		var bd := 1.0
		for c in world.alive_chars():
			var d := (c.pos + Vector2(0, -0.35)).distance_to(end)
			if d < bd:
				bd = d
				best = c.id
		if best >= 0:
			picked.append(best)
	else:
		for c in world.alive_chars():
			if rect.has_point(c.pos + Vector2(0, -0.3)):
				picked.append(c.id)
	if additive:
		for id in picked:
			if not selected.has(id):
				selected.append(id)
	elif not picked.is_empty() or rect.size.length() >= 0.3:
		selected = picked
	else:
		selected = []

## Clic derecho: la orden depende de lo que hay bajo el cursor.
func _context_order(t: Vector2) -> void:
	var ids: Array = []
	for c in selected_chars():
		ids.append(c.id)
	if ids.is_empty():
		flash("Seleccioná un personaje (clic izquierdo)")
		return
	var cell := world.cell_of(t)
	var sw := world.swarm
	var best_z := -1
	var bd := 0.9 * 0.9
	for i in sw.count:
		var d2 := (sw.pos[i] + Vector2(0, -0.35) - t).length_squared()
		if d2 < bd and world.cell_visible(world.cell_of(sw.pos[i])):
			bd = d2
			best_z = sw.uid[i]
	if best_z >= 0:
		world.cmd_attack(ids, best_z)
		return
	for cid in world.containers:
		var c: LootContainer = world.containers[cid]
		if (c.pos + Vector2(0, -0.2)).distance_to(t) < 0.9 and (c.is_body or world.cell_visible(world.cell_of(c.pos))):
			world.cmd_loot(ids, cid)
			return
	for r in world.recruits:
		if not r["taken"] and (r["pos"] + Vector2(0, -0.35)).distance_to(t) < 1.0:
			_report(world.cmd_recruit(ids, r["id"]))
			return
	for st in world.sites:
		if not st["founded"] and st["pos"].distance_to(t) < 1.6:
			_report(world.cmd_found(ids, st["id"]))
			return
	var g := world.grid
	var i := g.idx(cell.x, cell.y)
	if g.blueprints.has(i):
		world.cmd_help_build(ids, cell)
		return
	var pid := g.piece[i]
	if pid != "" and i != g.central_idx:
		if g.defs[pid].get("requiere_operador", false):
			_report(world.cmd_operate(ids[0], cell))
			return
		if g.hp[i] < g.max_hp(pid):
			world.cmd_repair(ids, cell)
			return
	if pid == Grid.CENTRAL_ID and g.hp[i] < g.max_hp(pid):
		world.cmd_repair(ids, cell)
		return
	world.cmd_move(ids, t)

# ------------------------------------------------------------------ cámara y animación

func _process(delta: float) -> void:
	if world == null:
		return
	_t += delta
	var pan := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	if Input.is_key_pressed(KEY_CTRL):
		pan = Vector2.ZERO
	_cam.position += pan.normalized() * 800.0 * delta / _cam.zoom.x
	var lim := Vector2(world.grid.width, world.grid.height) * TILE
	_cam.position = _cam.position.clamp(Vector2.ZERO, lim)
	var t := _mouse_tile()
	_hover = Vector2i(floori(t.x), floori(t.y))
	if build_piece != "" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and world.grid.defs[build_piece].get("tiempo_construccion", 0) <= 0:
		world.cmd_build([], _hover, build_piece)
	if _msg_t > 0.0:
		_msg_t -= delta
	for f in _fx:
		f["t"] += delta
	_fx = _fx.filter(func(f): return f["t"] < 0.15)
	_update_facing()
	_update_decals(delta)
	if world.fog_version != _fog_version:
		_update_fog_texture()
	queue_redraw()

func _update_decals(delta: float) -> void:
	var sw := world.swarm
	for p in sw.death_log:
		if world.cell_visible(world.cell_of(p)):
			_decals.append({"p": p * TILE, "age": 0.0, "r": randf_range(9.0, 15.0)})
	sw.death_log.clear()
	for d in _decals:
		d["age"] += delta
	_decals = _decals.filter(func(d): return d["age"] < 30.0)
	if _decals.size() > 160:
		_decals = _decals.slice(_decals.size() - 160)

func _update_facing() -> void:
	for c in world.chars:
		if not c.alive:
			continue
		var last: Vector2 = _last_pos.get(c.id, c.pos)
		var d := c.pos - last
		_last_pos[c.id] = c.pos
		_moving[c.id] = d.length() > 0.004
		var f: Vector2 = _face.get(c.id, Vector2.DOWN)
		if d.length() > 0.004:
			f = f.lerp(d.normalized(), 0.35).normalized()
		else:
			var u := world.swarm.nearest_uid(c.pos, 8.0)
			if u >= 0:
				var zi := world.swarm.index_of(u)
				if zi >= 0:
					f = f.lerp((world.swarm.pos[zi] - c.pos).normalized(), 0.4).normalized()
		_face[c.id] = f

func _update_fog_texture() -> void:
	_fog_version = world.fog_version
	var n := world.grid.width * world.grid.height
	var data := PackedByteArray()
	data.resize(n * 4)
	for i in n:
		var a := 0
		if world.visible[i] == 0:
			a = 150 if world.explored[i] == 1 else 240
		data[i * 4 + 3] = a
	_fog_img.set_data(world.grid.width, world.grid.height, false, Image.FORMAT_RGBA8, data)
	_fog_tex.update(_fog_img)

# ------------------------------------------------------------------ dibujo

func _draw() -> void:
	if world == null:
		return
	var g := world.grid
	var gs := Vector2(g.width, g.height) * TILE
	var view := camera_view_rect().grow(3.0)
	var vpx := Rect2(view.position * TILE, view.size * TILE)
	# Caminos
	for pts in _roads:
		draw_polyline(pts, Color(0.2, 0.15, 0.1, 0.5), 38.0, true)
		draw_polyline(pts, Color(0.43, 0.35, 0.24, 0.9), 28.0, true)
		draw_polyline(pts, Color(0.5, 0.42, 0.3, 0.55), 16.0, true)
	var c0 := world.central_pos() * TILE
	var show_radius := build_piece != "" or demolish
	draw_arc(c0, world.bal["bases"]["central"]["radio_deposito"] * TILE, 0.0, TAU, 64, Color(1.0, 0.9, 0.4, 0.2), 2.0)
	draw_arc(c0, g.build_radius * TILE, 0.0, TAU, 96, Color(0.5, 0.85, 1.0, 0.6 if show_radius else 0.22), 2.0)
	for bs in g.bases:
		if bs["cell"] != g.central:
			draw_arc((Vector2(bs["cell"]) + Vector2(0.5, 0.5)) * TILE, bs["radius"] * TILE, 0.0, TAU, 64, Color(0.5, 0.85, 1.0, 0.6 if show_radius else 0.22), 2.0)
	if show_radius:
		for bs in g.bases:
			var r := int(ceil(bs["radius"]))
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if Vector2(dx, dy).length() <= bs["radius"]:
						var cell: Vector2i = bs["cell"] + Vector2i(dx, dy)
						draw_rect(Rect2(Vector2(cell) * TILE, Vector2(TILE, TILE)), Color(1, 1, 1, 0.06), false, 1.0)
	# Edificios
	for b in world.buildings:
		var br: Rect2i = b["rect"]
		var rr := Rect2(Vector2(br.position) * TILE, Vector2(br.size) * TILE)
		if vpx.grow(80).intersects(rr):
			var inside := false
			for ch in world.chars:
				if ch.alive and Rect2(Vector2(br.position), Vector2(br.size)).grow(1.0).has_point(ch.pos):
					inside = true
					break
			Art.building(self, rr, b["lugar"], ThemeDB.fallback_font, 0.28 if inside else 1.0)
	# Vegetación
	for d in _decor:
		var dp: Vector2 = d["p"]
		if dp.y < vpx.position.y - 60 or dp.y > vpx.end.y + 60:
			continue
		if dp.x < vpx.position.x - 60 or dp.x > vpx.end.x + 60:
			continue
		match d["kind"]:
			"tree": Art.tree(self, dp, d["s"], d["v"])
			"bush": Art.bush(self, dp, d["s"], d["v"])
			"rock": Art.rock(self, dp, d["s"])
			"dead": Art.dead_tree(self, dp, d["s"])
	for st in world.sites:
		if not st["founded"] and world.cell_explored(world.world_cell(st["pos"])):
			Art.site_marker(self, st["pos"] * TILE, "Sitio: %s (%d mat)" % [st["nombre"], world.next_outpost_cost().get("materiales", 0)], _t)
	for d in _decals:
		var a: float = clampf(1.0 - d["age"] / 30.0, 0.0, 1.0) * 0.6
		draw_set_transform(d["p"], 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, d["r"], Color(0.35, 0.04, 0.04, a))
		draw_circle(Vector2(d["r"] * 0.4, 0.0), d["r"] * 0.5, Color(0.25, 0.03, 0.03, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_containers()
	_draw_pieces(view)
	_draw_entities(view)
	for f in _fx:
		var a: float = 1.0 - f["t"] / 0.15
		var from: Vector2 = f["from"] * TILE + Vector2(0, -14)
		var to: Vector2 = f["to"] * TILE + Vector2(0, -12)
		if f["ranged"]:
			draw_line(from, to, Color(1, 0.95, 0.55, a), 2.0)
			draw_circle(from, 5.0 * a, Color(1, 0.9, 0.4, a))
		else:
			draw_circle(to, 9.0 * a, Color(1, 0.35, 0.25, a * 0.8))
	# Niebla de guerra
	draw_texture_rect(_fog_tex, Rect2(Vector2.ZERO, gs), false)
	_draw_build_preview()
	if _boxing:
		var rect := Rect2(_box_start * TILE, get_global_mouse_position() - _box_start * TILE).abs()
		draw_rect(rect, Color(0.4, 0.8, 1.0, 0.15))
		draw_rect(rect, Color(0.4, 0.8, 1.0, 0.9), false, 1.5)

func _draw_pieces(view: Rect2) -> void:
	var g := world.grid
	var x0 := maxi(floori(view.position.x), 0)
	var y0 := maxi(floori(view.position.y), 0)
	var x1 := mini(ceili(view.end.x), g.width)
	var y1 := mini(ceili(view.end.y) + 3, g.height)
	for y in range(y0, y1):
		for x in range(x0, x1):
			var i := y * g.width + x
			var id := g.piece[i]
			var rc := Rect2(Vector2(x, y) * TILE, Vector2(TILE, TILE))
			if id == "":
				if g.blueprints.has(i):
					_draw_blueprint(i, rc)
				continue
			var ratio := g.hp[i] / g.max_hp(id)
			match id:
				"central": Art.central(self, rc.get_center(), _t, ratio)
				"puesto": Art.outpost(self, rc, ratio, _t)
				"muro_madera": Art.wall_wood(self, rc, ratio)
				"muro_metal": Art.wall_metal(self, rc, ratio)
				"barricada": Art.barricade(self, rc, ratio)
				"puerta_madera": Art.door(self, rc, ratio)
				"trampa_pinchos": Art.spikes(self, rc, ratio)
				"torre_vigia": Art.tower(self, rc, ratio, g.operators.has(i), _t)
				"torreta": Art.turret(self, rc, ratio, Vector2.UP)
				"huerto": Art.garden(self, rc, ratio, _t)
				"pozo": Art.well(self, rc, ratio)
				_: draw_rect(rc.grow(-2), Color.WHITE)
			if ratio < 0.999 and id != "central" and id != "puesto":
				var top := rc.position + Vector2(4, -14 if id in ["muro_madera", "muro_metal", "puerta_madera"] else -4)
				draw_rect(Rect2(top, Vector2(TILE - 8, 4)), Color(0, 0, 0, 0.7))
				draw_rect(Rect2(top + Vector2(1, 1), Vector2((TILE - 10) * ratio, 2)), Color(0.35, 0.95, 0.3) if ratio > 0.4 else Color(1, 0.3, 0.2))
			if id == "central":
				var cr := Rect2(rc.position + Vector2(-44, -64), Vector2(TILE + 88, 6))
				draw_rect(cr, Color(0, 0, 0, 0.7))
				draw_rect(Rect2(cr.position + Vector2(1, 1), Vector2((cr.size.x - 2) * ratio, 4)), Color(0.95, 0.8, 0.25))

func _draw_blueprint(i: int, rc: Rect2) -> void:
	var bp: Dictionary = world.grid.blueprints[i]
	var need: float = world.grid.defs[bp["id"]].get("tiempo_construccion", 1.0)
	var prog := clampf(bp["progress"] / need, 0.0, 1.0)
	draw_rect(rc.grow(-3), Color(0.9, 0.8, 0.5, 0.18))
	draw_rect(rc.grow(-3), Color(1, 0.9, 0.5, 0.8), false, 1.5)
	for k in 3:
		draw_line(rc.position + Vector2(4, 10 + k * 11), rc.position + Vector2(TILE - 4, 4 + k * 11), Color(1, 0.9, 0.5, 0.35), 1.0)
	draw_rect(Rect2(rc.position + Vector2(4, TILE - 8), Vector2(TILE - 8, 5)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(rc.position + Vector2(5, TILE - 7), Vector2((TILE - 10) * prog, 3)), Color(1, 0.85, 0.2))

func _draw_containers() -> void:
	for cid in world.containers:
		var c: LootContainer = world.containers[cid]
		var vis := world.cell_visible(world.cell_of(c.pos))
		if not vis and not (c.is_body and world.cell_explored(world.cell_of(c.pos))):
			continue
		var p := c.pos * TILE + Vector2(0, 8)
		if c.is_body:
			Art.body_on_ground(self, p)
		else:
			Art.crate(self, p, not c.is_empty(), _t)

func _draw_entities(view: Rect2) -> void:
	# Ordenados por Y para que se tapen bien entre sí.
	var ents: Array = []
	var sw := world.swarm
	for i in sw.count:
		var p := sw.pos[i]
		if view.has_point(p) and world.cell_visible(world.cell_of(p)):
			ents.append(Vector3(p.y, 1, i))
	for c in world.chars:
		if c.alive:
			ents.append(Vector3(c.pos.y, 0, c.id))
	for r in world.recruits:
		if not r["taken"] and world.cell_visible(world.cell_of(r["pos"])):
			ents.append(Vector3(r["pos"].y, 2, r["id"]))
	ents.sort_custom(func(a, b): return a.x < b.x)
	for e in ents:
		match int(e.y):
			0: _draw_char(world.chars[int(e.z)])
			1: _draw_zombie(int(e.z))
			2: _draw_recruit(world.recruits[int(e.z)])

func _draw_zombie(i: int) -> void:
	var sw := world.swarm
	var k := sw.kind[i]
	var p := sw.pos[i] * TILE
	var phase := _t * (4.0 + sw.speed_mul[i] * 3.0) + float(sw.uid[i]) * 0.7
	Art.zombie(self, p, KIND_SCALE[k] * (TILE / 40.0), k, phase, sw.state[i] == 1 or sw.mode[i] == ZombieSwarm.Mode.WAVE, 0.0)

func _draw_recruit(r: Dictionary) -> void:
	var p: Vector2 = r["pos"] * TILE
	Art.person(self, p, CHAR_SCALE, Color(0.55, 0.55, 0.5), Color(0.3, 0.25, 0.2), Vector2.DOWN, 0.0, false, 0.0, Color.GRAY)
	draw_string(ThemeDB.fallback_font, p + Vector2(-48, -52), "Superviviente", HORIZONTAL_ALIGNMENT_CENTER, 96, 12, Color(1, 1, 0.7))

func _draw_char(c: Character) -> void:
	var p := c.pos * TILE
	var face: Vector2 = _face.get(c.id, Vector2.DOWN)
	var wl := 0.0
	var wc := Color(0.6, 0.6, 0.65)
	if c.weapon != "":
		var d: Dictionary = world.items[c.weapon]["def"]
		wl = 7.0 + d["alcance"] * 0.9 if d["alcance"] < 3.0 else 13.0
		wc = Color(0.4, 0.28, 0.15) if d["tipo"] == "cuerpo_a_cuerpo" else Color(0.18, 0.18, 0.2)
	if selected.has(c.id):
		Art.ring(self, p + Vector2(0, 2), 20.0, Color(0.35, 1.0, 0.5), 2.5)
	Art.person(self, p, CHAR_SCALE, CHAR_COLORS[c.id % 6], HAIR_COLORS[c.id % 6], face, _t * 11.0 + c.id, _moving.get(c.id, false), wl, wc)
	var bp := p + Vector2(-13, -56)
	draw_rect(Rect2(bp, Vector2(26, 4)), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(bp + Vector2(1, 1), Vector2(24 * c.hp / c.max_hp, 2)), Color(0.35, 0.95, 0.3) if c.hp / c.max_hp > 0.4 else Color(1, 0.35, 0.25))
	draw_string(ThemeDB.fallback_font, bp + Vector2(-32, -3), c.char_name, HORIZONTAL_ALIGNMENT_CENTER, 90, 11, Color(1, 1, 1, 0.9))
	if c.order["type"] == "attack" and selected.has(c.id):
		var zi := world.swarm.index_of(c.order["uid"])
		if zi >= 0:
			Art.ring(self, world.swarm.pos[zi] * TILE, 14.0, Color(1, 0.3, 0.3), 2.0)
	if c.order["type"] == "move" and selected.has(c.id) and c.path_i < c.path.size():
		var dest: Vector2 = c.path[c.path.size() - 1] * TILE
		Art.ring(self, dest, 9.0, Color(0.4, 1, 0.5, 0.8), 2.0)
	if c.order["type"] in ["loot", "build", "repair"] and c.work > 0.0:
		draw_arc(p + Vector2(0, -66), 8.0, -PI / 2, -PI / 2 + TAU * clampf(c.work / world.bal["jugador"]["tiempo_saqueo"], 0.0, 1.0), 20, Color(1, 0.9, 0.3), 3.0)

func _draw_build_preview() -> void:
	if not (build_piece != "" or demolish):
		return
	var rc := Rect2(Vector2(_hover) * TILE, Vector2(TILE, TILE))
	if demolish:
		draw_rect(rc, Color(1, 0.2, 0.2, 0.4))
		draw_rect(rc, Color(1, 0.2, 0.2), false, 2.0)
		return
	var err := world.grid.can_build(_hover, build_piece)
	var ok := err == "" and world.can_afford(world.cost_of(build_piece))
	var col := Color(0.3, 1, 0.4, 0.4) if ok else Color(1, 0.3, 0.3, 0.4)
	draw_rect(rc, col)
	draw_rect(rc, Color(col, 1.0), false, 2.0)
	var d: Dictionary = world.grid.defs[build_piece]
	var txt := "%s  %d mat  %ds" % [d["nombre"], d["costo"].get("materiales", 0), d.get("tiempo_construccion", 0)]
	draw_string(ThemeDB.fallback_font, rc.position + Vector2(-30, -22), txt, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Color.WHITE)

func current_flash() -> String:
	return _msg if _msg_t > 0.0 else ""
