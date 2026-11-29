class_name WorldMapGen
extends RefCounted
## Generación del mapa, base inicial, ríos/puentes y nodos de recursos para World.


## La base empieza rota (docs/04_CONSTRUCCION.md): anillo de muros dañados con huecos.
static func build_start_base(w) -> void:
	var g: Grid = w.grid
	var c := g.central
	var r := 5
	var n := 0
	for a in range(-r, r + 1):
		for entry in [
			[Vector2i(c.x + a, c.y - r), 2],
			[Vector2i(c.x + a, c.y + r), 0],
			[Vector2i(c.x - r, c.y + a), 3],
			[Vector2i(c.x + r, c.y + a), 1],
		]:
			var pt: Vector2i = entry[0]
			var rot: int = entry[1]
			n += 1
			if n % 4 == 0 or n % 7 == 0:
				continue
			if g.place(pt, "muro_madera", rot) == "":
				var i := g.idx(pt.x, pt.y)
				g.hp[i] *= 0.4 + 0.4 * w.rng.randf()


static func rasterize_rivers_and_bridges(w) -> void:
	var g: Grid = w.grid
	var mapa: Dictionary = w.data["mapa"]
	for rv in mapa.get("rios", []):
		var rpts: Array = rv["puntos"]
		var hw := float(rv.get("ancho", 4.0)) * 0.5
		var pad := int(ceil(hw)) + 1
		for k in rpts.size() - 1:
			var a := Vector2(rpts[k][0], rpts[k][1])
			var b := Vector2(rpts[k + 1][0], rpts[k + 1][1])
			var min_x := maxi(0, int(floor(minf(a.x, b.x))) - pad)
			var max_x := mini(g.width - 1, int(ceil(maxf(a.x, b.x))) + pad)
			var min_y := maxi(0, int(floor(minf(a.y, b.y))) - pad)
			var max_y := mini(g.height - 1, int(ceil(maxf(a.y, b.y))) + pad)
			for y in range(min_y, max_y + 1):
				for x in range(min_x, max_x + 1):
					var p := Vector2(x + 0.5, y + 0.5)
					var cl := Geometry2D.get_closest_point_to_segment(p, a, b)
					if p.distance_to(cl) <= hw:
						g.set_terrain(Vector2i(x, y), Grid.TERRAIN_WATER)
	for br in mapa.get("puentes", []):
		var bp := Vector2(br["pos"][0], br["pos"][1])
		var hl := float(br.get("largo", 6.0)) * 0.5 + 0.8
		var hw := float(br.get("ancho", 3.2)) * 0.5 + 0.4
		var ang := deg_to_rad(float(br.get("angulo", 0.0)))
		var min_x := maxi(0, int(floor(bp.x - hl - 2)))
		var max_x := mini(g.width - 1, int(ceil(bp.x + hl + 2)))
		var min_y := maxi(0, int(floor(bp.y - hl - 2)))
		var max_y := mini(g.height - 1, int(ceil(bp.y + hl + 2)))
		for y in range(min_y, max_y + 1):
			for x in range(min_x, max_x + 1):
				var rel := (Vector2(x + 0.5, y + 0.5) - bp).rotated(-ang)
				if absf(rel.x) <= hl and absf(rel.y) <= hw:
					g.set_terrain(Vector2i(x, y), Grid.TERRAIN_BRIDGE)


static func _doorway_exit_cell(rect: Rect2i, facing: int) -> Vector2i:
	var f := posmod(facing, 4)
	match f:
		1:
			return Vector2i(rect.end.x, rect.position.y + rect.size.y / 2)
		2:
			return Vector2i(rect.position.x + rect.size.x / 2, rect.position.y - 1)
		3:
			return Vector2i(rect.position.x - 1, rect.position.y + rect.size.y / 2)
	return Vector2i(rect.position.x + rect.size.x / 2, rect.end.y)


static func _dir_to_facing(dir: Vector2) -> int:
	if absf(dir.x) > absf(dir.y):
		return 1 if dir.x > 0.0 else 3
	return 0 if dir.y >= 0.0 else 2


static func _pick_building_facing(w, rect: Rect2i, road_segs: Array, poi_center: Vector2) -> int:
	var g: Grid = w.grid
	var rcenter := Vector2(rect.position) + Vector2(rect.size) * 0.5
	var best_dir := poi_center - rcenter
	var best_d2 := INF
	for seg in road_segs:
		var cl := Geometry2D.get_closest_point_to_segment(rcenter, seg[0], seg[1])
		var d2 := rcenter.distance_squared_to(cl)
		if d2 < best_d2:
			best_d2 = d2
			best_dir = cl - rcenter
	var primary := _dir_to_facing(best_dir) if best_dir.length_squared() > 0.01 else 0
	var candidates := [primary, (primary + 1) % 4, (primary + 3) % 4, (primary + 2) % 4]
	for f in candidates:
		var ext := _doorway_exit_cell(rect, f)
		if g.in_bounds(ext.x, ext.y) and not g.is_terrain_blocked(g.idx(ext.x, ext.y)):
			return f
	return primary


static func mark_building_walls(w, rect: Rect2i, facing: int = 0) -> void:
	var g: Grid = w.grid
	var f := posmod(facing, 4)
	var door_x := rect.position.x + rect.size.x / 2
	var door_y := rect.position.y + rect.size.y / 2
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var on_edge := x == rect.position.x or x == rect.end.x - 1 or y == rect.position.y or y == rect.end.y - 1
			if not on_edge:
				continue
			var is_door := false
			match f:
				0:
					is_door = (y == rect.end.y - 1) and (x == door_x or (rect.size.x >= 5 and x == door_x - 1))
				1:
					is_door = (x == rect.end.x - 1) and (y == door_y or (rect.size.y >= 5 and y == door_y - 1))
				2:
					is_door = (y == rect.position.y) and (x == door_x or (rect.size.x >= 5 and x == door_x - 1))
				3:
					is_door = (x == rect.position.x) and (y == door_y or (rect.size.y >= 5 and y == door_y - 1))
			if is_door:
				continue
			g.set_terrain(Vector2i(x, y), Grid.TERRAIN_WALL)


## Rango [min, max] de tiles de un lugar según `key` (ancho_tiles / alto_tiles) en lugares.json.
static func tiles_range(ldef: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
	var r: Variant = ldef.get(key, null)
	if r is Array and r.size() >= 2:
		return Vector2i(int(r[0]), int(r[1]))
	return fallback


## Elige una clave de `weights` (pesos relativos) con `roll` en [0, 1). Vacío -> `fallback`.
static func pick_weighted(weights: Dictionary, roll: float, fallback: String) -> String:
	var total := 0.0
	for k in weights:
		total += maxf(float(weights[k]), 0.0)
	if total <= 0.0:
		return fallback
	var acc := 0.0
	var target := roll * total
	for k in weights:
		acc += maxf(float(weights[k]), 0.0)
		if target < acc:
			return str(k)
	return fallback


static func build_map(w) -> void:
	rasterize_rivers_and_bridges(w)
	var g: Grid = w.grid
	var lug: Dictionary = w.data["lugares"]
	var lugar_defs := {}
	for l in lug["lugares"]:
		lugar_defs[l["id"]] = l
	var poi_defs := {}
	for p in lug["puntos_de_interes"]:
		poi_defs[p["id"]] = p
	var occupied: Array[Rect2i] = []
	var keepout := Vector2(g.central)
	var mapa: Dictionary = w.data["mapa"]
	var corridors := build_map_corridors(w)
	var road_segs: Array = []
	for rd in mapa.get("carreteras", []):
		var rpts: Array = rd["puntos"]
		for k in rpts.size() - 1:
			road_segs.append([Vector2(rpts[k][0], rpts[k][1]), Vector2(rpts[k + 1][0], rpts[k + 1][1])])
	var poi_keepouts: Array = []
	for r_pt in mapa.get("reclutas", []):
		var rp := Vector2(r_pt["pos"][0], r_pt["pos"][1]) + Vector2(0.5, 0.5)
		poi_keepouts.append({"p": rp, "r": 3.5, "cell": Vector2i(int(r_pt["pos"][0]), int(r_pt["pos"][1]))})
	for cd_pt in mapa.get("comunidades", []):
		var cp := Vector2(cd_pt["pos"][0], cd_pt["pos"][1]) + Vector2(0.5, 0.5)
		var kr := maxf(4.5, float(cd_pt.get("radio", 6.5)) * 0.75)
		poi_keepouts.append({"p": cp, "r": kr, "cell": Vector2i(int(cd_pt["pos"][0]), int(cd_pt["pos"][1]))})
	for pt in mapa["puntos"]:
		var poi: Dictionary = poi_defs[pt["tipo"]]
		var z_tier := int(poi.get("tier_zona", 1))
		var center := Vector2(pt["pos"][0], pt["pos"][1])
		var radius: float = pt["radio"]
		for lugar_id in poi["lugares"]:
			var range_: Array = poi["lugares"][lugar_id]
			var n: int = w.rng.randi_range(range_[0], range_[1])
			var ldef: Dictionary = lugar_defs[lugar_id]
			var w_rng := tiles_range(ldef, "ancho_tiles", Vector2i(4, 5))
			var h_rng := tiles_range(ldef, "alto_tiles", Vector2i(3, 4))
			for _b in n:
				for _try in 55:
					var bw: int = w.rng.randi_range(w_rng.x, w_rng.y)
					var bh: int = w.rng.randi_range(h_rng.x, h_rng.y)
					var a: float = w.rng.randf() * TAU
					var rr := sqrt(w.rng.randf()) * radius * 0.88
					var bc := center + Vector2(cos(a), sin(a)) * rr
					var rect := Rect2i(int(bc.x) - bw / 2, int(bc.y) - bh / 2, bw, bh)
					if rect.position.x < 2 or rect.position.y < 2 or rect.end.x > g.width - 2 or rect.end.y > g.height - 2:
						continue
					var rcenter := Vector2(rect.get_center())
					if keepout.distance_to(rcenter) < 22.0:
						continue
					var site_clash := false
					for st in w.sites:
						if st["pos"].distance_to(rcenter) < 4.5:
							site_clash = true
							break
					if site_clash:
						continue
					var special_clash := false
					var grow_r := rect.grow(1)
					for ko in poi_keepouts:
						if grow_r.has_point(ko["cell"]) or (ko["p"] as Vector2).distance_to(rcenter) < float(ko["r"]):
							special_clash = true
							break
					if special_clash:
						continue
					var water_clash := false
					for wy in range(rect.position.y, rect.end.y):
						for wx in range(rect.position.x, rect.end.x):
							if g.is_terrain_blocked(g.idx(wx, wy)):
								water_clash = true
								break
						if water_clash:
							break
					if water_clash:
						continue
					var road_clash := false
					var diag_pad := Vector2(bw, bh).length() * 0.5
					for seg in corridors:
						var closest := Geometry2D.get_closest_point_to_segment(rcenter, seg[0], seg[1])
						if rcenter.distance_to(closest) < seg[2] + diag_pad * 0.55:
							road_clash = true
							break
					if road_clash:
						continue
					var clash := false
					for o in occupied:
						if rect.grow(1).intersects(o):
							clash = true
							break
					if clash:
						continue
					occupied.append(rect)
					var facing := _pick_building_facing(w, rect, road_segs, center)
					w.buildings.append({"rect": rect, "lugar": lugar_id, "facing": facing})
					mark_building_walls(w, rect, facing)
					var nc: int = w.rng.randi_range(ldef["contenedores"][0], ldef["contenedores"][1])
					var used := {}
					for _c in nc:
						var cell := Vector2i(
							w.rng.randi_range(rect.position.x + 1, rect.end.x - 2),
							w.rng.randi_range(rect.position.y + 1, rect.end.y - 2))
						if used.has(cell):
							continue
						used[cell] = true
						var cont := LootContainer.new()
						cont.id = w._next_container_id
						w._next_container_id += 1
						cont.pos = Vector2(cell) + Vector2(0.5, 0.5)
						cont.lugar = lugar_id
						Loot.roll(cont, ldef, lug, w.data["equipo"], w.rng, z_tier)
						w.containers[cont.id] = cont
					break
		# Zombies del mapa: densidad por cada 100 tiles de la zona (decisión 49).
		var total := int(round(PI * radius * radius / 100.0 * float(poi["densidad_zombies"])))
		for _z in total:
			var a2: float = w.rng.randf() * TAU
			var rr2 := sqrt(w.rng.randf()) * radius
			var zp := center + Vector2(cos(a2), sin(a2)) * rr2
			zp.x = clampf(zp.x, 1.0, g.width - 1.0)
			zp.y = clampf(zp.y, 1.0, g.height - 1.0)
			if zp.distance_to(keepout) < 18.0:
				continue
			var zc: Vector2i = w.world_cell(zp)
			if g.is_terrain_blocked(g.idx(zc.x, zc.y)):
				continue
			var inside_bld := false
			for b_entry in w.buildings:
				if (b_entry["rect"] as Rect2i).has_point(zc):
					inside_bld = true
					break
			if inside_bld:
				continue
			var t := pick_weighted(poi.get("zombies_mapa", {}), w.rng.randf(), "caminante")
			w.swarm.add(t, zp, ZombieSwarm.Mode.MAP, zp, 4.0)
	var rid := 0
	for r in w.data["mapa"]["reclutas"]:
		var spec: Dictionary = w.data["personajes"]["reclutas"]
		var pool: Array = spec["tipos_arma_posibles"].duplicate()
		var doms: Array = []
		for _k in w.rng.randi_range(spec["cantidad_tipos_arma"][0], spec["cantidad_tipos_arma"][1]):
			if pool.is_empty():
				break
			doms.append(pool.pop_at(w.rng.randi() % pool.size()))
		if not doms.has("cuerpo_a_cuerpo"):
			doms.append("cuerpo_a_cuerpo")
		w.recruits.append({"id": rid, "pos": Vector2(r["pos"][0], r["pos"][1]) + Vector2(0.5, 0.5), "taken": false,
			"stats": {"vida": w.rng.randi_range(spec["vida"][0], spec["vida"][1]), "armas": doms,
				"manejo": w.rng.randi_range(spec["manejo_defensas"][0], spec["manejo_defensas"][1])}})
		rid += 1
	spawn_resource_nodes(w, corridors, occupied)
	w._build_communities()


static func build_map_corridors(w) -> Array:
	var mapa: Dictionary = w.data["mapa"]
	var corridors: Array = [] # [Vector2 a, Vector2 b, float pad]
	for rd in mapa.get("carreteras", []):
		var pts: Array = rd["puntos"]
		var pad: float = 3.0 if rd.get("tipo", "tierra") == "asfalto" else 2.2
		for k in pts.size() - 1:
			corridors.append([Vector2(pts[k][0], pts[k][1]), Vector2(pts[k + 1][0], pts[k + 1][1]), pad])
	for rv in mapa.get("rios", []):
		var rpts: Array = rv["puntos"]
		var rpad: float = float(rv.get("ancho", 4.0)) * 0.5 + 2.0
		for k in rpts.size() - 1:
			corridors.append([Vector2(rpts[k][0], rpts[k][1]), Vector2(rpts[k + 1][0], rpts[k + 1][1]), rpad])
	return corridors


static func ensure_resource_nodes(w) -> void:
	if not w.resource_nodes.is_empty():
		return
	var occupied: Array[Rect2i] = []
	for b in w.buildings:
		occupied.append(b["rect"])
	spawn_resource_nodes(w, build_map_corridors(w), occupied)


static func spawn_resource_nodes(w, corridors: Array, occupied: Array[Rect2i]) -> void:
	var g: Grid = w.grid
	var target_total := 66
	var center := Vector2(g.central) + Vector2(0.5, 0.5)
	var min_base_r := g.build_radius + 4.0
	var placed := 0
	for _try in 900:
		if placed >= target_total:
			break
		var cx: int = w.rng.randi_range(4, g.width - 5)
		var cy: int = w.rng.randi_range(4, g.height - 5)
		var cell := Vector2i(cx, cy)
		var i := g.idx(cx, cy)
		if g.is_terrain_blocked(i) or g.terrain[i] == Grid.TERRAIN_BRIDGE or g.piece[i] != "":
			continue
		var p := Vector2(cx + 0.5, cy + 0.5)
		if p.distance_to(center) < min_base_r:
			continue
		var bad := false
		for o in occupied:
			if o.grow(1).has_point(cell):
				bad = true
				break
		if bad:
			continue
		for seg in corridors:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) < float(seg[2]) + 1.2:
				bad = true
				break
		if bad:
			continue
		for st in w.sites:
			if p.distance_to(st["pos"]) < 5.5:
				bad = true
				break
		if bad:
			continue
		for nid in w.resource_nodes:
			if p.distance_to(w.resource_nodes[nid]["pos"]) < 5.0:
				bad = true
				break
		if bad:
			continue
		var r: float = w.rng.randf()
		var kind: String = "madera" if r < 0.42 else ("piedra" if r < 0.76 else "metal")
		var amt: int = w.rng.randi_range(14, 24) if kind == "madera" else (w.rng.randi_range(12, 20) if kind == "piedra" else w.rng.randi_range(8, 16))
		var node_id: int = w._next_node_id
		w._next_node_id += 1
		w.resource_nodes[node_id] = {
			"id": node_id,
			"kind": kind,
			"pos": p,
			"amount": amt,
			"max_amount": amt,
			"respawn_in": -1.0,
		}
		placed += 1


static func walkable_spawn_pos(w, p: Vector2) -> Vector2:
	var c: Vector2i = w.world_cell(p)
	if not w.grid.is_terrain_blocked(w.grid.idx(c.x, c.y)):
		return p
	var free: Vector2i = w._free_cell_near(c)
	return Vector2(free) + Vector2(0.5, 0.5)
