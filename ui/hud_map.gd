class_name HudMap
extends RefCounted
## Minimapa, mapa táctico completo, textura de niebla e interacción con el cursor para Hud.


static func update_mini_texture(h) -> void:
	h._mini_version = h.world.fog_version
	var n: int = h.world.grid.width * h.world.grid.height
	var data := PackedByteArray()
	data.resize(n * 4)
	for i in n:
		var col := Color(0.02, 0.02, 0.03)
		if h.world.visible[i] == 1:
			col = Color(0.2, 0.3, 0.2)
		elif h.world.explored[i] == 1:
			col = Color(0.1, 0.16, 0.12)
		data[i * 4] = int(col.r * 255)
		data[i * 4 + 1] = int(col.g * 255)
		data[i * 4 + 2] = int(col.b * 255)
		data[i * 4 + 3] = 255
	h._mini_img.set_data(h.world.grid.width, h.world.grid.height, false, Image.FORMAT_RGBA8, data)
	h._mini_tex.update(h._mini_img)


static func draw_map_layers(h, ctrl: Control, px_size: float, detailed: bool) -> void:
	var s := px_size / float(h.world.grid.width)
	ctrl.draw_texture_rect(h._mini_tex, Rect2(Vector2.ZERO, Vector2(px_size, px_size)), false)
	var mapa: Dictionary = h.world.data["mapa"]
	for rv in mapa.get("rios", []):
		var rpts: Array = rv["puntos"]
		for k in rpts.size() - 1:
			var a := Vector2(rpts[k][0], rpts[k][1])
			var b := Vector2(rpts[k + 1][0], rpts[k + 1][1])
			if h.world.cell_explored(h.world.cell_of(a)) or h.world.cell_explored(h.world.cell_of(b)) or h.world.cell_explored(h.world.cell_of((a + b) * 0.5)):
				ctrl.draw_line(a * s, b * s, Color(0.18, 0.44, 0.68, 0.9), maxf(2.0, float(rv.get("ancho", 4.0)) * s))
	for br in mapa.get("puentes", []):
		var bp := Vector2(br["pos"][0], br["pos"][1])
		if h.world.cell_explored(h.world.cell_of(bp)):
			ctrl.draw_rect(Rect2(bp * s - Vector2(3.5 * s, 2.0 * s), Vector2(7.0 * s, 4.0 * s)), Color(0.62, 0.55, 0.44))
	for rd in mapa.get("carreteras", []):
		var pts: Array = rd["puntos"]
		var paved := str(rd.get("tipo", "tierra")) == "asfalto"
		var rcol := Color(0.36, 0.37, 0.4, 0.85) if paved else Color(0.45, 0.38, 0.27, 0.7)
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0], pts[k][1])
			var b := Vector2(pts[k + 1][0], pts[k + 1][1])
			if h.world.cell_explored(h.world.cell_of(a)) or h.world.cell_explored(h.world.cell_of(b)) or h.world.cell_explored(h.world.cell_of((a + b) * 0.5)):
				ctrl.draw_line(a * s, b * s, rcol, (2.2 if paved else 1.4) if detailed else (1.5 if paved else 1.0))

	var b_full := {}
	if detailed:
		for cid in h.world.containers:
			var cont: LootContainer = h.world.containers[cid]
			if not cont.is_body and not cont.is_empty():
				for bi in h.world.buildings.size():
					if (h.world.buildings[bi]["rect"] as Rect2i).has_point(h.world.cell_of(cont.pos)):
						b_full[bi] = true
						break
	for bi in h.world.buildings.size():
		var b: Dictionary = h.world.buildings[bi]
		var r: Rect2i = b["rect"]
		if h.world.cell_explored(Vector2i(r.get_center())):
			var bcol := Color(0.55, 0.48, 0.36)
			if detailed:
				bcol = Color(0.84, 0.7, 0.26) if b_full.has(bi) else Color(0.42, 0.43, 0.46)
			ctrl.draw_rect(Rect2(Vector2(r.position) * s, Vector2(r.size) * s), bcol)

	if detailed:
		var font := ThemeDB.fallback_font
		for pt in mapa.get("puntos", []):
			if pt.has("nombre"):
				var p2 := Vector2(pt["pos"][0], pt["pos"][1])
				if h.world.cell_explored(h.world.cell_of(p2)):
					ctrl.draw_string(font, p2 * s + Vector2(-36, -8), str(pt["nombre"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.95, 0.9, 0.7))

	for st in h.world.sites:
		if h.world.cell_explored(h.world.world_cell(st["pos"])):
			var sp: Vector2 = st["pos"] * s
			if st["founded"]:
				var sz := 8.0 if detailed else 5.0
				ctrl.draw_rect(Rect2(sp - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), Color(0.3, 0.7, 1.0))
			else:
				ctrl.draw_circle(sp, 4.0 if detailed else 2.2, Color(0.45, 0.85, 1.0))

	for comm in h.world.communities:
		if h.world.cell_explored(h.world.cell_of(comm["pos"])):
			var cp: Vector2 = comm["pos"] * s
			var fcol := Art.faction_color(comm["faction"]) if comm["alive"] else Color(0.5, 0.5, 0.5)
			var csz := 9.0 if detailed else 4.8
			ctrl.draw_rect(Rect2(cp - Vector2(csz * 0.5, csz * 0.5), Vector2(csz, csz)), fcol)
			if detailed:
				ctrl.draw_string(ThemeDB.fallback_font, cp + Vector2(-42, -9), comm["nombre"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, fcol)

	for nid in h.world.resource_nodes:
		var nd: Dictionary = h.world.resource_nodes[nid]
		if int(nd.get("amount", 0)) <= 0:
			continue
		var nc: Vector2i = h.world.cell_of(nd["pos"])
		if h.world.cell_explored(nc):
			var nkind := str(nd.get("kind", "madera"))
			var ncol := Color(0.68, 0.48, 0.24) if nkind == "madera" else (Color(0.64, 0.68, 0.72) if nkind == "piedra" else Color(0.45, 0.68, 0.88))
			var nsz := 3.6 if detailed else 2.2
			ctrl.draw_rect(Rect2(nd["pos"] * s - Vector2(nsz * 0.5, nsz * 0.5), Vector2(nsz, nsz)), ncol)

	for cid in h.world.containers:
		var cont: LootContainer = h.world.containers[cid]
		if not cont.is_body or cont.is_empty():
			continue
		var cc: Vector2i = h.world.cell_of(cont.pos)
		if h.world.cell_visible(cc) or h.world.cell_explored(cc):
			var is_titan := cont.body_name.contains("Titán")
			var b_rad := (4.8 if is_titan else 3.4) if detailed else (2.8 if is_titan else 2.0)
			var b_col := Color(1.0, 0.62, 0.12) if is_titan else Color(0.95, 0.52, 0.18)
			ctrl.draw_circle(cont.pos * s, b_rad, b_col)

	for rc in h.world.recruits:
		if not rc["taken"] and h.world.cell_visible(h.world.cell_of(rc["pos"])):
			ctrl.draw_circle(rc["pos"] * s, 4.0 if detailed else 2.2, Color(0.45, 1.0, 0.55))

	for npc in h.world.npcs:
		if npc["alive"] and npc["faction"] == "hostil" and h.world.cell_visible(h.world.cell_of(npc["pos"])):
			var rsz := 4.8 if detailed else 2.8
			ctrl.draw_rect(Rect2(npc["pos"] * s - Vector2(rsz * 0.5, rsz * 0.5), Vector2(rsz, rsz)), Color(1.0, 0.18, 0.58))

	var sw: ZombieSwarm = h.world.swarm
	for i in sw.count:
		if h.world.cell_visible(h.world.cell_of(sw.pos[i])):
			var boss := sw.is_boss(i)
			var zsz := (6.0 if boss else 3.0) if detailed else (3.5 if boss else 2.0)
			var zcol := Color(1.0, 0.75, 0.15) if boss else Color(1, 0.3, 0.3)
			ctrl.draw_rect(Rect2(sw.pos[i] * s - Vector2(zsz * 0.5, zsz * 0.5), Vector2(zsz, zsz)), zcol)

	var bsz := 10.0 if detailed else 6.0
	ctrl.draw_rect(Rect2(h.world.central_pos() * s - Vector2(bsz * 0.5, bsz * 0.5), Vector2(bsz, bsz)), Color(1, 0.85, 0.2))
	var hide_dir := bool(h.world.bal["oleadas"].get("ocultar_direccion", false))
	if not hide_dir and h.world.wave_countdown() <= h.world.warning_time():
		var wp: Vector2 = h.world.wave_origin_pos() * s
		var cp: Vector2 = h.world.central_pos() * s
		ctrl.draw_line(wp, wp.lerp(cp, 0.35), Color(1.0, 0.25, 0.2, 0.9), 3.0 if detailed else 2.0)
		ctrl.draw_circle(wp, 5.5 if detailed else 3.2, Color(1.0, 0.22, 0.2))

	for c in h.world.alive_chars():
		var col: Color = WorldView.CHAR_COLORS[c.id % 6]
		ctrl.draw_circle(c.pos * s, 4.5 if detailed else 2.5, col)
		if detailed:
			ctrl.draw_string(ThemeDB.fallback_font, c.pos * s + Vector2(6, 4), "F%d" % (c.id + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)

	var vr: Rect2 = h.view.camera_view_rect()
	ctrl.draw_rect(Rect2(vr.position * s, vr.size * s), Color(1, 1, 1, 0.85), false, 1.5 if detailed else 1.0)
	ctrl.draw_rect(Rect2(Vector2.ZERO, Vector2(px_size, px_size)), Color(1, 1, 1, 0.5), false, 1.0)


static func draw_minimap(h) -> void:
	var mini_sz: float = h.MINI
	draw_map_layers(h, h._mini, mini_sz, false)
	var font := ThemeDB.fallback_font
	var cc := Color(0.85, 0.9, 0.92, 0.72)
	h._mini.draw_string(font, Vector2(mini_sz * 0.5 - 4, 11), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, cc)
	h._mini.draw_string(font, Vector2(mini_sz * 0.5 - 4, mini_sz - 4), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, cc)
	h._mini.draw_string(font, Vector2(4, mini_sz * 0.5 + 4), "O", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, cc)
	h._mini.draw_string(font, Vector2(mini_sz - 11, mini_sz * 0.5 + 4), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, cc)


static func draw_tactical_map(h) -> void:
	draw_map_layers(h, h._tact_canvas, h.TACT_SIZE, true)


static func mini_hover_label(h, tile_p: Vector2) -> String:
	if tile_p.distance_to(h.world.central_pos()) < 10.0:
		return "Base Central"
	for comm in h.world.communities:
		if h.world.cell_explored(h.world.cell_of(comm["pos"])) and tile_p.distance_to(comm["pos"]) < 10.0:
			return "%s (%s)" % [comm["nombre"], comm["faction"] if comm["alive"] else "desmantelado"]
	for st in h.world.sites:
		if h.world.cell_explored(h.world.world_cell(st["pos"])) and tile_p.distance_to(st["pos"]) < 8.0:
			return ("Puesto: " if st["founded"] else "Sitio: ") + st["nombre"]
	for pt in h.world.data["mapa"]["puntos"]:
		if pt.has("nombre"):
			var p2 := Vector2(pt["pos"][0], pt["pos"][1])
			if h.world.cell_explored(h.world.cell_of(p2)) and tile_p.distance_to(p2) <= float(pt["radio"]) + 4.0:
				return str(pt["nombre"])
	for cid in h.world.containers:
		var cont: LootContainer = h.world.containers[cid]
		if cont.is_body and not cont.is_empty():
			var cc: Vector2i = h.world.cell_of(cont.pos)
			if (h.world.cell_visible(cc) or h.world.cell_explored(cc)) and tile_p.distance_to(cont.pos) < 5.0:
				return "Botín: %s" % cont.body_name
	for nid in h.world.resource_nodes:
		var nd: Dictionary = h.world.resource_nodes[nid]
		if int(nd.get("amount", 0)) > 0 and h.world.cell_explored(h.world.cell_of(nd["pos"])) and tile_p.distance_to(nd["pos"]) < 5.0:
			return "Nodo de %s (%d)" % [str(nd["kind"]), int(nd["amount"])]
	return ""


static func on_mini_input(h, e: InputEvent) -> void:
	var mini_sz: float = h.MINI
	var mp := (e.position as Vector2).clamp(Vector2.ZERO, Vector2(mini_sz, mini_sz))
	var tile_p: Vector2 = mp / mini_sz * h.world.grid.width
	if e is InputEventMouseMotion:
		h._mini_tip.text = mini_hover_label(h, tile_p)
	var down: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
		or (e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0)
	if down:
		h.view.center_on(tile_p)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		if not h.view.cancel_build_mode():
			h.view.order_move_at(tile_p, e.shift_pressed, e.ctrl_pressed)


static func on_tactical_input(h, e: InputEvent) -> void:
	var tact_sz: float = h.TACT_SIZE
	var mp := (e.position as Vector2).clamp(Vector2.ZERO, Vector2(tact_sz, tact_sz))
	var tile_p: Vector2 = mp / tact_sz * h.world.grid.width
	if e is InputEventMouseMotion:
		h._tact_tip.text = mini_hover_label(h, tile_p)
	var down: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
		or (e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0)
	if down:
		h.view.center_on(tile_p)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		if not h.view.cancel_build_mode():
			h.view.order_move_at(tile_p, e.shift_pressed, e.ctrl_pressed)
