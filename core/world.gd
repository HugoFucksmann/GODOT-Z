class_name World
extends RefCounted
## Estado completo de la partida. Avanza por ticks de paso fijo; la UI manda comandos (cmd_*)
## y lee el estado. No usa Nodes ni input.

signal shot(from: Vector2, to: Vector2, ranged: bool)
signal shot_kind(from: Vector2, to: Vector2, kind: String)
signal zombie_hit(pos: Vector2, amount: float)
signal trap_triggered(pos: Vector2)
signal piece_built(cell: Vector2i, id: String)
signal piece_broken(cell: Vector2i, id: String)
signal alert(text: String, level: int)        # level: 0 info, 1 aviso, 2 peligro
signal wave_started(n: int, count: int)
signal char_died(id: int)
signal defeated(reason: String)
signal sfx(kind: String)
signal day_changed(is_night: bool, day_n: int)
signal community_updated(comm_idx: int)
signal char_dodged(cid: int, dir: Vector2)
signal noise_emitted(origin: Vector2, radius: float)

const BASE_VISION := 14.0
const SITE_CLEAR_RADIUS := 9.0
const FOG_EVERY := 6
const DEPOSIT_EVERY := 2.0
const FIELD_MIN_INTERVAL := 0.2
const FOLLOW_DIST := 1.5
const STAMINA_SPRINT_DRAIN := 20.0
const STAMINA_REGEN := 22.0
const DODGE_COST := 22.0
const DODGE_DUR := 0.24
const DODGE_CD := 0.85
const DODGE_SPEED_MUL := 2.65
const SPRINT_SPEED_MUL := 1.48
const MAX_FATIGUE := 65.0
const FATIGUE_SPRINT_GAIN := 1.6
const FATIGUE_DODGE_GAIN := 1.4
const FATIGUE_BASE_REC := 4.5
const FATIGUE_IDLE_REC := 0.65
const ENCUMBRANCE_THRESHOLD := 0.80

var data: Dictionary
var bal: Dictionary
var grid: Grid
var field := CostField.new()
var swarm: ZombieSwarm
var nav := AStarGrid2D.new()
var chars: Array[Character] = []
var containers: Dictionary = {}               # id -> LootContainer
var resource_nodes: Dictionary = {}           # id -> {"id","kind","pos","amount","max_amount","respawn_in"}
var buildings: Array = []                     # {"rect": Rect2i, "lugar": String}
var recruits: Array = []                      # {"id","pos","stats","taken"}
var sites: Array = []                         # {"id","nombre","pos","founded"}
var communities: Array = []                   # asentamientos IA (aliada/neutral/hostil)
var npcs: Array = []                          # guardias e incursiones de comunidades IA
var seed_value := 1
var reserve: Dictionary = {}                  # recursos y stock de munición
var inventory: Array = []                     # equipo sin usar (ids)
var items: Dictionary = {}                    # id -> {"kind","def"}
var ammo_weight: Dictionary = {}
var explored := PackedByteArray()
var visible := PackedByteArray()
var fog_version := 0

var game_time := 0.0
var day_time := 0.0
var _was_night := false
var tick_dt := 1.0 / 30.0
var wave_n := 0
var next_wave_t := 0.0
var next_wave_angle := 0.0
var wave_warned := false
var last_wave_size := 0
var is_over := false
var over_reason := ""
var rng := RandomNumberGenerator.new()
var manual_control_id := -1
var manual_move_dir := Vector2.ZERO
var manual_sprint := false

const NODE_RESPAWN_TIME := 420.0
const NODE_GATHER_TIME := 1.8

var _tick_n := 0
var _next_container_id := 1
var _next_node_id := 1
var _next_npc_id := 1
var _break_ref: float
var _factor_romper: float
var _ring_radius: float
var _since_field := 0.0
var _turrets: Dictionary = {}                 # idx -> cooldown
var _producers: Dictionary = {}               # idx -> tiempo acumulado
var _lights: Array[int] = []                  # idx de focos iluminando de noche
var _food_acc := 0.0
var _water_acc := 0.0
var _starving := false
var _progress_version := -1
var _progress_cache := 0.0
var _explored_count := 0
var _explored_count_ver := -1
var _deposit_t: Dictionary = {}               # id personaje -> segundos desde el último depósito

func _init(game_data: Dictionary, seed_arg: int = 1, with_map: bool = true, with_start_base: bool = true, for_load: bool = false) -> void:
	data = game_data
	bal = data["balance"]
	seed_value = seed_arg
	rng.seed = seed_value
	var mundo: Dictionary = bal["mundo"]
	var central_cfg: Dictionary = bal["bases"]["central"]
	var mapa: Dictionary = data["mapa"]
	var map_w := int(mapa.get("ancho", mundo["ancho"]))
	var map_h := int(mapa.get("alto", mundo["alto"]))
	grid = Grid.new(map_w, map_h, data["piezas"], {"vida": central_cfg["vida"]},
		central_cfg["radio_construccion"], Vector2i(mapa["central"][0], mapa["central"][1]))
	grid.central_destroyed.connect(func(): _end("La base central cayó"))
	grid.cell_changed.connect(_on_cell_changed)
	grid.piece_destroyed.connect(_on_piece_destroyed)
	grid.defs["puesto"] = {"id": "puesto", "nombre": "Puesto avanzado", "vida": bal["bases"]["puesto"]["vida"], "bloquea": true, "valor_progreso": 0}
	var si := 0
	for s in mapa.get("sitios_puesto", []):
		sites.append({"id": si, "nombre": s["nombre"], "pos": Vector2(s["pos"][0], s["pos"][1]) + Vector2(0.5, 0.5), "founded": false})
		si += 1
	swarm = ZombieSwarm.new(data["zombies"], seed_value)
	swarm.engage_radius_wave = bal["oleadas"]["radio_ataque_personajes_cercanos"]
	tick_dt = 1.0 / float(mundo["ticks_por_segundo"])
	grid.obra_vida_rel = float(bal["construccion"].get("obra_vida_relativa", 0.25))
	_break_ref = bal["zombies"]["danio_referencia_romper"]
	_factor_romper = bal["zombies"]["factor_romper"]
	_ring_radius = bal["oleadas"]["radio_anillo"]
	var cd_cfg: Dictionary = bal.get("ciclo_dia", {})
	day_time = float(cd_cfg.get("inicio_fraccion", 0.2)) * float(cd_cfg.get("duracion_segundos", 240.0))
	var cf_margin := maxi(int(mundo["margen_campo_costos"]), int(ceil(_ring_radius)) + 8 - int(ceil(grid.build_radius)))
	field.setup(grid, cf_margin)
	explored.resize(grid.width * grid.height)
	visible.resize(grid.width * grid.height)
	_setup_items()
	_setup_nav()
	reserve = bal["reserva_inicial"].duplicate()
	next_wave_t = bal["oleadas"]["primera"]
	next_wave_angle = rng.randf() * TAU
	if not for_load:
		_spawn_initial_chars()
		if with_start_base:
			_build_start_base()
		if with_map:
			_build_map()
		_sync_nav_terrain()
		_recompute_field()
		_update_fog()

# ---------------------------------------------------------------- preparación

func _setup_items() -> void:
	var eq: Dictionary = data["equipo"]
	for a in eq["armas"]:
		items[a["id"]] = {"kind": "arma", "def": a}
	for a in eq["armaduras"]:
		items[a["id"]] = {"kind": "armadura", "def": a}
	for a in eq["capacidad"]:
		items[a["id"]] = {"kind": "mochila", "def": a}
	for m in eq["municion"]:
		ammo_weight[m["id"]] = m["peso"]

func _setup_nav() -> void:
	nav.region = Rect2i(0, 0, grid.width, grid.height)
	nav.cell_size = Vector2.ONE
	nav.offset = Vector2(0.5, 0.5)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.update()
	nav.set_point_solid(grid.central, true)

func _sync_nav_terrain() -> void:
	for i in grid.terrain.size():
		if grid.is_terrain_blocked(i) or not grid.walkable_for_characters(i):
			nav.set_point_solid(grid.cell_of(i), true)

func _on_cell_changed(i: int) -> void:
	nav.set_point_solid(grid.cell_of(i), not grid.walkable_for_characters(i))
	var id := grid.piece[i]
	_turrets.erase(i)
	_producers.erase(i)
	_lights.erase(i)
	if id != "":
		var d: Dictionary = grid.defs[id]
		if d.has("danio") and d.has("alcance"):
			_turrets[i] = 0.0
		if d.has("produce"):
			_producers[i] = 0.0
		if d.has("radio_luz"):
			_lights.append(i)

func _on_piece_destroyed(cell: Vector2i, id: String) -> void:
	var idx := grid.idx(cell.x, cell.y)
	for c in chars:
		if c.alive and c.order["type"] == "operate" and int(c.order.get("i", -1)) == idx:
			_finish_order(c)
	if id == "puesto":
		grid.remove_base(cell)
		for s in sites:
			if world_cell(s["pos"]) == cell:
				s["founded"] = false
		alert.emit("¡Cayó el puesto avanzado!", 2)
		sfx.emit("death")
	else:
		sfx.emit("break")
	piece_broken.emit(cell, id)

func world_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x), 0, grid.width - 1), clampi(int(p.y), 0, grid.height - 1))

func founded_count() -> int:
	var n := 0
	for s in sites:
		if s["founded"]:
			n += 1
	return n

## Costo de fundar el próximo puesto (decisión 54: creciente).
func next_outpost_cost() -> Dictionary:
	var costs: Array = bal["bases"]["puesto"]["costo_fundar"]
	return costs[mini(founded_count(), costs.size() - 1)]

func site_cleared(site: Dictionary) -> bool:
	var sw := swarm
	for i in sw.count:
		if sw.pos[i].distance_to(site["pos"]) < SITE_CLEAR_RADIUS:
			return false
	return true

func _spawn_initial_chars() -> void:
	var c0 := Vector2(grid.central) + Vector2(0.5, 0.5)
	var init_list: Array = data["personajes"]["iniciales"]
	var max_init := clampi(int(bal.get("comunidad", {}).get("personajes_iniciales", init_list.size())), 1, init_list.size())
	var k := 0
	for d in init_list:
		if k >= max_init:
			break
		var c := Character.new()
		c.id = chars.size()
		c.char_name = d["nombre"]
		c.max_hp = d["vida"]
		c.hp = c.max_hp
		c.dominated = d["armas_dominadas"].duplicate()
		c.manejo_defensas = d["manejo_defensas"]
		c.pos = c0 + Vector2(-1.0 + 2.0 * k, 2.5)
		# Arma inicial: la primera a distancia que domina.
		for a in data["equipo"]["armas"]:
			if a.has("municion") and c.dominated.has(a["tipo"]):
				c.weapon = a["id"]
				break
		chars.append(c)
		_deposit_t[c.id] = DEPOSIT_EVERY
		k += 1
	for c in chars:
		_deposit(c)

## La base empieza rota (docs/04_CONSTRUCCION.md): anillo de muros dañados con huecos.
func _build_start_base() -> void:
	var c := grid.central
	var r := 5
	var n := 0
	for a in range(-r, r + 1):
		for pt in [Vector2i(c.x + a, c.y - r), Vector2i(c.x + a, c.y + r), Vector2i(c.x - r, c.y + a), Vector2i(c.x + r, c.y + a)]:
			n += 1
			if n % 4 == 0 or n % 7 == 0:
				continue
			if grid.place(pt, "muro_madera") == "":
				var i := grid.idx(pt.x, pt.y)
				grid.hp[i] *= 0.4 + 0.4 * rng.randf()

func _rasterize_rivers_and_bridges() -> void:
	var mapa: Dictionary = data["mapa"]
	for rv in mapa.get("rios", []):
		var rpts: Array = rv["puntos"]
		var hw := float(rv.get("ancho", 4.0)) * 0.5
		var pad := int(ceil(hw)) + 1
		for k in rpts.size() - 1:
			var a := Vector2(rpts[k][0], rpts[k][1])
			var b := Vector2(rpts[k + 1][0], rpts[k + 1][1])
			var min_x := maxi(0, int(floor(minf(a.x, b.x))) - pad)
			var max_x := mini(grid.width - 1, int(ceil(maxf(a.x, b.x))) + pad)
			var min_y := maxi(0, int(floor(minf(a.y, b.y))) - pad)
			var max_y := mini(grid.height - 1, int(ceil(maxf(a.y, b.y))) + pad)
			for y in range(min_y, max_y + 1):
				for x in range(min_x, max_x + 1):
					var p := Vector2(x + 0.5, y + 0.5)
					var cl := Geometry2D.get_closest_point_to_segment(p, a, b)
					if p.distance_to(cl) <= hw:
						grid.set_terrain(Vector2i(x, y), Grid.TERRAIN_WATER)
	for br in mapa.get("puentes", []):
		var bp := Vector2(br["pos"][0], br["pos"][1])
		var hl := float(br.get("largo", 6.0)) * 0.5 + 0.8
		var hw := float(br.get("ancho", 3.2)) * 0.5 + 0.4
		var ang := deg_to_rad(float(br.get("angulo", 0.0)))
		var min_x := maxi(0, int(floor(bp.x - hl - 2)))
		var max_x := mini(grid.width - 1, int(ceil(bp.x + hl + 2)))
		var min_y := maxi(0, int(floor(bp.y - hl - 2)))
		var max_y := mini(grid.height - 1, int(ceil(bp.y + hl + 2)))
		for y in range(min_y, max_y + 1):
			for x in range(min_x, max_x + 1):
				var rel := (Vector2(x + 0.5, y + 0.5) - bp).rotated(-ang)
				if absf(rel.x) <= hl and absf(rel.y) <= hw:
					grid.set_terrain(Vector2i(x, y), Grid.TERRAIN_BRIDGE)

func _mark_building_walls(rect: Rect2i) -> void:
	var door_x := rect.position.x + rect.size.x / 2
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var on_edge := x == rect.position.x or x == rect.end.x - 1 or y == rect.position.y or y == rect.end.y - 1
			if not on_edge:
				continue
			if y == rect.end.y - 1 and (x == door_x or (rect.size.x >= 5 and x == door_x - 1)):
				continue
			grid.set_terrain(Vector2i(x, y), Grid.TERRAIN_WALL)

func _build_map() -> void:
	_rasterize_rivers_and_bridges()
	var lug: Dictionary = data["lugares"]
	var lugar_defs := {}
	for l in lug["lugares"]:
		lugar_defs[l["id"]] = l
	var poi_defs := {}
	for p in lug["puntos_de_interes"]:
		poi_defs[p["id"]] = p
	var occupied: Array[Rect2i] = []
	var keepout := Vector2(grid.central)
	var mapa: Dictionary = data["mapa"]
	var corridors := _build_map_corridors()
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
			var n := rng.randi_range(range_[0], range_[1])
			var ldef: Dictionary = lugar_defs[lugar_id]
			var big_bld: bool = lugar_id in ["hospital", "supermercado", "almacen", "deposito_militar"]
			for _b in n:
				for _try in 55:
					var bw := rng.randi_range(5, 7) if big_bld else rng.randi_range(4, 5)
					var bh := rng.randi_range(4, 5) if big_bld else rng.randi_range(3, 4)
					var a := rng.randf() * TAU
					var rr := sqrt(rng.randf()) * radius * 0.88
					var bc := center + Vector2(cos(a), sin(a)) * rr
					var rect := Rect2i(int(bc.x) - bw / 2, int(bc.y) - bh / 2, bw, bh)
					if rect.position.x < 2 or rect.position.y < 2 or rect.end.x > grid.width - 2 or rect.end.y > grid.height - 2:
						continue
					var rcenter := Vector2(rect.get_center())
					if keepout.distance_to(rcenter) < 22.0:
						continue
					var site_clash := false
					for st in sites:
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
							if grid.is_terrain_blocked(grid.idx(wx, wy)):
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
					buildings.append({"rect": rect, "lugar": lugar_id})
					_mark_building_walls(rect)
					var nc := rng.randi_range(ldef["contenedores"][0], ldef["contenedores"][1])
					var used := {}
					for _c in nc:
						var cell := Vector2i(
							rng.randi_range(rect.position.x + 1, rect.end.x - 2),
							rng.randi_range(rect.position.y + 1, rect.end.y - 2))
						if used.has(cell):
							continue
						used[cell] = true
						var cont := LootContainer.new()
						cont.id = _next_container_id
						_next_container_id += 1
						cont.pos = Vector2(cell) + Vector2(0.5, 0.5)
						cont.lugar = lugar_id
						Loot.roll(cont, ldef, lug, data["equipo"], rng, z_tier)
						containers[cont.id] = cont
					break
		# Zombies del mapa: densidad por cada 100 tiles de la zona (decisión 49).
		var total := int(round(PI * radius * radius / 100.0 * float(poi["densidad_zombies"])))
		for _z in total:
			var a2 := rng.randf() * TAU
			var rr2 := sqrt(rng.randf()) * radius
			var zp := center + Vector2(cos(a2), sin(a2)) * rr2
			zp.x = clampf(zp.x, 1.0, grid.width - 1.0)
			zp.y = clampf(zp.y, 1.0, grid.height - 1.0)
			if zp.distance_to(keepout) < 18.0:
				continue
			var zc := world_cell(zp)
			if grid.is_terrain_blocked(grid.idx(zc.x, zc.y)):
				continue
			var inside_bld := false
			for b_entry in buildings:
				if (b_entry["rect"] as Rect2i).has_point(zc):
					inside_bld = true
					break
			if inside_bld:
				continue
			var roll := rng.randf()
			var t := "caminante"
			if pt["tipo"] in ["base_militar", "puesto_control"]:
				t = "bruto" if roll < 0.16 else ("acechador" if roll < 0.28 else ("corredor" if roll < 0.48 else "caminante"))
			elif pt["tipo"] == "ciudad_grande":
				t = "bruto" if roll < 0.05 else ("acechador" if roll < 0.14 else ("corredor" if roll < 0.30 else "caminante"))
			elif roll < 0.2:
				t = "corredor"
			swarm.add(t, zp, ZombieSwarm.Mode.MAP, zp, 4.0)
	var rid := 0
	for r in data["mapa"]["reclutas"]:
		var spec: Dictionary = data["personajes"]["reclutas"]
		var pool: Array = spec["tipos_arma_posibles"].duplicate()
		var doms: Array = []
		for _k in rng.randi_range(spec["cantidad_tipos_arma"][0], spec["cantidad_tipos_arma"][1]):
			if pool.is_empty():
				break
			doms.append(pool.pop_at(rng.randi() % pool.size()))
		if not doms.has("cuerpo_a_cuerpo"):
			doms.append("cuerpo_a_cuerpo")
		recruits.append({"id": rid, "pos": Vector2(r["pos"][0], r["pos"][1]) + Vector2(0.5, 0.5), "taken": false,
			"stats": {"vida": rng.randi_range(spec["vida"][0], spec["vida"][1]), "armas": doms,
				"manejo": rng.randi_range(spec["manejo_defensas"][0], spec["manejo_defensas"][1])}})
		rid += 1
	_spawn_resource_nodes(corridors, occupied)
	_build_communities()

func _build_map_corridors() -> Array:
	var mapa: Dictionary = data["mapa"]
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

func ensure_resource_nodes() -> void:
	if not resource_nodes.is_empty():
		return
	var occupied: Array[Rect2i] = []
	for b in buildings:
		occupied.append(b["rect"])
	_spawn_resource_nodes(_build_map_corridors(), occupied)

func _spawn_resource_nodes(corridors: Array, occupied: Array[Rect2i]) -> void:
	var target_total := 66
	var center := Vector2(grid.central) + Vector2(0.5, 0.5)
	var min_base_r := grid.build_radius + 4.0
	var placed := 0
	for _try in 900:
		if placed >= target_total:
			break
		var cx := rng.randi_range(4, grid.width - 5)
		var cy := rng.randi_range(4, grid.height - 5)
		var cell := Vector2i(cx, cy)
		var i := grid.idx(cx, cy)
		if grid.is_terrain_blocked(i) or grid.terrain[i] == Grid.TERRAIN_BRIDGE or grid.piece[i] != "":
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
		for st in sites:
			if p.distance_to(st["pos"]) < 5.5:
				bad = true
				break
		if bad:
			continue
		for nid in resource_nodes:
			if p.distance_to(resource_nodes[nid]["pos"]) < 5.0:
				bad = true
				break
		if bad:
			continue
		var r := rng.randf()
		var kind := "madera" if r < 0.42 else ("piedra" if r < 0.76 else "metal")
		var amt := rng.randi_range(14, 24) if kind == "madera" else (rng.randi_range(12, 20) if kind == "piedra" else rng.randi_range(8, 16))
		var node_id := _next_node_id
		_next_node_id += 1
		resource_nodes[node_id] = {
			"id": node_id,
			"kind": kind,
			"pos": p,
			"amount": amt,
			"max_amount": amt,
			"respawn_in": -1.0,
		}
		placed += 1

func _build_communities() -> void:
	var ci := 0
	var ccfg: Dictionary = bal.get("comunidades_ia", {})
	var raid_interval := float(ccfg.get("intervalo_incursion", 260.0))
	for cd in data["mapa"].get("comunidades", []):
		var cp := Vector2(cd["pos"][0], cd["pos"][1]) + Vector2(0.5, 0.5)
		var fac := str(cd.get("faccion", "neutral"))
		var max_hp := float(cd.get("vida", 800.0))
		var comm := {
			"idx": ci,
			"id": str(cd["id"]),
			"nombre": str(cd["nombre"]),
			"faction": fac,
			"pos": cp,
			"radio": float(cd.get("radio", 6.5)),
			"hp": max_hp,
			"max_hp": max_hp,
			"alive": true,
			"rel": 75 if fac == "aliada" else (-100 if fac == "hostil" else 10),
			"ofertas": cd.get("ofertas", []).duplicate(true),
			"botin": cd.get("botin_campamento", {}).duplicate(),
			"recruited": false,
			"raid_t": raid_interval * (0.85 + 0.3 * rng.randf()),
		}
		communities.append(comm)
		var ng := int(cd.get("guardias", 2))
		for gk in ng:
			var ang := TAU * float(gk) / maxf(float(ng), 1.0)
			var gp := cp + Vector2(cos(ang), sin(ang)) * 2.4
			_spawn_npc(ci, gp, cp, fac, false)
		ci += 1

func _spawn_npc(comm_idx: int, p: Vector2, home_p: Vector2, faction: String, is_raider: bool) -> int:
	var id := _next_npc_id
	_next_npc_id += 1
	var max_hp := 85.0 if is_raider else 110.0
	npcs.append({
		"id": id,
		"cid": comm_idx,
		"pos": p,
		"home": home_p,
		"hp": max_hp,
		"max_hp": max_hp,
		"alive": true,
		"faction": faction,
		"dmg": 11.0 if faction == "hostil" else 13.0,
		"range": 6.5,
		"cd": rng.randf() * 0.5,
		"is_raider": is_raider,
	})
	return id

# ---------------------------------------------------------------- consultas

func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x), 0, grid.width - 1), clampi(int(p.y), 0, grid.height - 1))

## true si la posición (en tiles) cae sobre agua. Fuera del mapa cuenta como agua.
func is_water_pos(p: Vector2) -> bool:
	var x := int(floor(p.x))
	var y := int(floor(p.y))
	if not grid.in_bounds(x, y):
		return true
	return grid.terrain[grid.idx(x, y)] == Grid.TERRAIN_WATER

func central_pos() -> Vector2:
	return Vector2(grid.central) + Vector2(0.5, 0.5)

func alive_chars() -> Array[Character]:
	var out: Array[Character] = []
	for c in chars:
		if c.alive:
			out.append(c)
	return out

func cell_visible(cell: Vector2i) -> bool:
	if not grid.in_bounds(cell.x, cell.y):
		return false
	return visible[cell.y * grid.width + cell.x] == 1

func cell_explored(cell: Vector2i) -> bool:
	if not grid.in_bounds(cell.x, cell.y):
		return false
	return explored[cell.y * grid.width + cell.x] == 1

func explored_percent() -> float:
	if explored.is_empty():
		return 0.0
	if _explored_count_ver != fog_version:
		var n := 0
		for v in explored:
			n += v
		_explored_count = n
		_explored_count_ver = fog_version
	return 100.0 * _explored_count / float(explored.size())

func day_fraction() -> float:
	var cd: Dictionary = bal.get("ciclo_dia", {})
	var dur := maxf(float(cd.get("duracion_segundos", 240.0)), 1.0)
	return fposmod(day_time / dur, 1.0)

func day_number() -> int:
	var cd: Dictionary = bal.get("ciclo_dia", {})
	var dur := maxf(float(cd.get("duracion_segundos", 240.0)), 1.0)
	return 1 + int(floor(day_time / dur))

func is_night() -> bool:
	var cd: Dictionary = bal.get("ciclo_dia", {})
	if not cd.get("habilitado", false):
		return false
	var f := day_fraction()
	return f >= float(cd.get("noche_desde", 0.65)) and f < float(cd.get("noche_hasta", 0.98))

func clock_string() -> String:
	var h_float := day_fraction() * 24.0
	var hh := int(h_float) % 24
	var mm := int((h_float - floor(h_float)) * 60.0) % 60
	return "%02d:%02d" % [hh, mm]

func has_ammo_bench() -> bool:
	return grid.has_piece("mesa_municion")

func capacity(c: Character) -> float:
	var cap: float = bal["comunidad"]["capacidad_base"]
	if c.pack != "":
		cap += items[c.pack]["def"]["bonus_capacidad"]
	return cap

func carried_weight(c: Character) -> float:
	var w := 0.0
	var pr: Dictionary = data["equipo"]["peso_recursos"]
	for k in c.loot:
		w += c.loot[k] * pr.get(k, 0.2)
	for k in c.ammo:
		w += c.ammo[k] * ammo_weight.get(k, 0.1)
	if c.weapon != "":
		w += items[c.weapon]["def"]["peso"]
	if c.armor != "":
		w += items[c.armor]["def"]["peso"]
	return w

func load_ratio(c: Character) -> float:
	return carried_weight(c) / maxf(capacity(c), 1.0)

func is_encumbered(c: Character) -> bool:
	return load_ratio(c) >= ENCUMBRANCE_THRESHOLD

func encumbrance_speed_mul(c: Character) -> float:
	var ratio := load_ratio(c)
	if ratio < ENCUMBRANCE_THRESHOLD:
		return 1.0
	var t := clampf((ratio - ENCUMBRANCE_THRESHOLD) / 0.20, 0.0, 1.0)
	return lerpf(0.72, 0.58, t)

func move_speed_for(c: Character) -> float:
	return float(bal["jugador"]["velocidad"]) * encumbrance_speed_mul(c)

func effective_max_stamina(c: Character) -> float:
	return maxf(c.max_stamina - c.fatigue, 20.0)

func armor_reduction(c: Character) -> float:
	if c.armor == "":
		return 0.0
	return minf(items[c.armor]["def"]["reduccion_danio"], data["equipo"]["tope_reduccion_danio"])

func weapon_stats(c: Character) -> Dictionary:
	if c.weapon != "" and items.has(c.weapon):
		var d: Dictionary = items[c.weapon]["def"]
		var is_ranged := d.has("municion")
		var wtype := str(d.get("tipo", ""))
		var default_noise := 2.5 if not is_ranged else (0.0 if wtype == "arco" else (26.0 if wtype == "escopeta" else (22.0 if wtype == "rifle" else 14.0)))
		var noise := float(d.get("ruido", default_noise))
		if not is_ranged:
			return {
				"id": c.weapon, "nombre": str(d.get("nombre", c.weapon)), "tipo": wtype,
				"danio": d["danio"], "alcance": d["alcance"], "cadencia": d["cadencia"],
				"municion": "", "perdigones": int(d.get("perdigones", 1)),
				"dispersion": float(d.get("dispersion", 0.0)), "empuje": float(d.get("empuje", 0.0)),
				"ruido": noise, "silenciada": bool(d.get("silenciada", false)),
			}
		if not c.prefer_melee and c.ammo.get(d["municion"], 0) > 0:
			return {
				"id": c.weapon, "nombre": str(d.get("nombre", c.weapon)), "tipo": wtype,
				"danio": d["danio"], "alcance": d["alcance"], "cadencia": d["cadencia"],
				"municion": d.get("municion", ""), "perdigones": int(d.get("perdigones", 1)),
				"dispersion": float(d.get("dispersion", 0.0)), "empuje": float(d.get("empuje", 0.0)),
				"ruido": noise, "silenciada": bool(d.get("silenciada", false)),
			}
	var b: Dictionary = data["equipo"]["ataque_basico"]
	return {
		"id": str(b.get("id", "punos")), "nombre": str(b.get("nombre", "Puños")), "tipo": "cuerpo_a_cuerpo",
		"danio": b["danio"], "alcance": b["alcance"], "cadencia": b["cadencia"],
		"municion": "", "perdigones": 1, "dispersion": 0.0, "empuje": 0.0,
		"ruido": float(b.get("ruido", 2.0)), "silenciada": false,
	}

func cost_of(piece_id: String) -> Dictionary:
	return grid.defs[piece_id].get("costo", {})

func upgrade_target(piece_id: String) -> String:
	if not grid.defs.has(piece_id):
		return ""
	return grid.defs[piece_id].get("mejora_a", "")

func upgrade_cost(piece_id: String) -> Dictionary:
	if not grid.defs.has(piece_id):
		return {}
	return grid.defs[piece_id].get("costo_mejora", {})

func can_afford(cost: Dictionary) -> bool:
	for k in cost:
		if reserve.get(k, 0) < cost[k]:
			return false
	return true

func wave_countdown() -> float:
	return maxf(next_wave_t - game_time, 0.0)

func wave_origin_pos() -> Vector2:
	var p := central_pos() + Vector2(cos(next_wave_angle), sin(next_wave_angle)) * _ring_radius
	return Vector2(clampf(p.x, 1.0, grid.width - 1.0), clampf(p.y, 1.0, grid.height - 1.0))

func wave_direction_name(ang: float = next_wave_angle) -> String:
	var dirs := ["Este", "Sureste", "Sur", "Suroeste", "Oeste", "Noroeste", "Norte", "Noreste"]
	var idx := int(posmod(roundi(rad_to_deg(ang) / 45.0), 8))
	return dirs[idx]

func warning_time() -> float:
	var a: Dictionary = bal["oleadas"]["aviso"]
	return lerpf(a["inicial"], a["minimo"], clampf(progress() / 100.0, 0.0, 1.0))

## Puntaje de progreso (decisión 59). Se cachea por versión de la grilla.
func progress() -> float:
	var pw: Dictionary = bal["progreso_pesos"]
	if _progress_version != grid.version:
		_progress_version = grid.version
		var s := 0.0
		for i in grid.piece.size():
			var id := grid.piece[i]
			if id != "" and id != Grid.CENTRAL_ID:
				s += grid.defs[id].get("valor_progreso", 1)
		_progress_cache = s * pw["base"]
	var eq := 0.0
	for c in alive_chars():
		for it in [c.weapon, c.armor, c.pack]:
			if it != "":
				eq += items[it]["def"].get("valor_progreso", 0)
	for it in inventory:
		eq += items[it]["def"].get("valor_progreso", 0)
	return _progress_cache + pw["personaje"] * alive_chars().size() + pw["equipamiento"] * eq \
		+ pw["exploracion_por_porcentaje"] * explored_percent() + pw["puesto"] * founded_count()

func fury_level() -> int:
	var lvl := 0
	var minutes := game_time / 60.0
	for e in bal["furia"]["escalones"]:
		if minutes >= e["desde_minuto"]:
			lvl += 1
	return lvl

func active_pause_allowed() -> bool:
	return bool(bal.get("jugador", {}).get("pausa_activa_habilitada", true))

# ---------------------------------------------------------------- comandos

func _evict_operator(c: Character) -> void:
	if c.order["type"] == "operate":
		var prev_i := int(c.order.get("i", -1))
		if grid.operators.get(prev_i, -1) == c.id or nav.is_point_solid(cell_of(c.pos)):
			var free_c := _free_cell_near(cell_of(c.pos))
			c.pos = Vector2(free_c) + Vector2(0.5, 0.5)
	for k in grid.operators.keys():
		if grid.operators[k] == c.id:
			grid.operators.erase(k)

func _assign(c: Character, order: Dictionary, queue: bool = false) -> void:
	if not queue:
		if c.order["type"] == "operate" and (order["type"] != "operate" or int(order.get("i", -1)) != int(c.order.get("i", -1))):
			_evict_operator(c)
		else:
			for k in grid.operators.keys():
				if grid.operators[k] == c.id and (order["type"] != "operate" or k != int(order.get("i", -1))):
					grid.operators.erase(k)
		c.set_order(order, true)
	else:
		c.enqueue_order(order)

func _finish_order(c: Character) -> void:
	if c.order["type"] == "operate":
		_evict_operator(c)
	if c.order_queue.is_empty():
		if c.follow_id >= 0 and c.follow_id != c.id and c.follow_id < chars.size() and chars[c.follow_id].alive:
			c.set_order({"type": "follow", "leader": c.follow_id}, true)
		else:
			c.follow_id = -1
			c.set_order({"type": "idle"}, true)
		return
	var next_o: Dictionary = c.order_queue.pop_front()
	c.set_order(next_o, false)
	if next_o["type"] == "move":
		_plan(c, next_o["dest"])
	elif next_o["type"] == "attack_move":
		_plan(c, next_o["dest"])

func cmd_move(cids: Array, dest: Vector2, queue: bool = false) -> void:
	var n := cids.size()
	for k in n:
		var id := int(cids[k])
		if id < 0 or id >= chars.size():
			continue
		var c := chars[id]
		if not c.alive:
			continue
		var off := Vector2.ZERO
		if n > 1:
			var a := TAU * k / n
			off = Vector2(cos(a), sin(a)) * 0.9
		var goal := dest + off
		_assign(c, {"type": "move", "dest": goal}, queue)
		if not queue or c.order_queue.is_empty() and c.order["type"] == "move" and c.path.is_empty():
			_plan(c, goal)

func cmd_attack_move(cids: Array, dest: Vector2, queue: bool = false) -> void:
	var n := cids.size()
	for k in n:
		var id := int(cids[k])
		if id < 0 or id >= chars.size():
			continue
		var c := chars[id]
		if not c.alive:
			continue
		var off := Vector2.ZERO
		if n > 1:
			var a := TAU * k / n
			off = Vector2(cos(a), sin(a)) * 0.9
		var goal := dest + off
		_assign(c, {"type": "attack_move", "dest": goal}, queue)
		if not queue or c.order_queue.is_empty() and c.order["type"] == "attack_move" and c.path.is_empty():
			_plan(c, goal)

func cmd_attack(cids: Array, zombie_uid: int, queue: bool = false) -> void:
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			_assign(chars[id], {"type": "attack", "uid": zombie_uid}, queue)

func cmd_attack_npc(cids: Array, npc_id: int, queue: bool = false) -> void:
	for npc in npcs:
		if int(npc["id"]) == npc_id and npc["faction"] == "aliada":
			return
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			_assign(chars[id], {"type": "attack_npc", "nid": npc_id}, queue)

func cmd_hold(cids: Array) -> void:
	for id_v in cids:
		var id := int(id_v)
		if id < 0 or id >= chars.size():
			continue
		var c := chars[id]
		if not c.alive:
			continue
		c.follow_id = -1
		_assign(c, {"type": "hold"})

func cmd_follow(cid: int, leader_id: int) -> void:
	if cid < 0 or cid >= chars.size() or not chars[cid].alive:
		return
	var c := chars[cid]
	if leader_id < 0 or leader_id >= chars.size() or leader_id == cid or not chars[leader_id].alive:
		c.follow_id = -1
		if c.order["type"] == "follow" or c.order["type"] == "operate":
			_assign(c, {"type": "idle"})
		return
	c.follow_id = leader_id
	_assign(c, {"type": "follow", "leader": leader_id})

func cmd_set_prefer_melee(cid: int, prefer_melee: bool) -> void:
	if cid >= 0 and cid < chars.size():
		chars[cid].prefer_melee = prefer_melee

func cmd_loot(cids: Array, container_id: int, queue: bool = false) -> void:
	if not containers.has(container_id):
		return
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			_assign(chars[id], {"type": "loot", "cid": container_id}, queue)

func cmd_recruit(cids: Array, recruit_id: int) -> String:
	if cids.is_empty():
		return "sin_personaje"
	if recruit_id < 0 or recruit_id >= recruits.size():
		return "invalido"
	var r: Dictionary = recruits[recruit_id]
	if r["taken"]:
		return "ya_reclutado"
	var cid: int = int(cids[0])
	if cid < 0 or cid >= chars.size() or not chars[cid].alive:
		return "sin_personaje"
	_assign(chars[cid], {"type": "recruit", "rid": recruit_id})
	return ""

func cmd_gather(cids: Array, node_id: int, queue: bool = false) -> void:
	if not resource_nodes.has(node_id):
		return
	var node: Dictionary = resource_nodes[node_id]
	if int(node.get("amount", 0)) <= 0:
		return
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			_assign(chars[id], {"type": "gather", "nid": node_id}, queue)

## Devuelve "" si salió bien o el motivo.
func cmd_build(cids: Array, cell: Vector2i, piece_id: String, queue: bool = false) -> String:
	if not grid.defs.has(piece_id):
		return "pieza_desconocida"
	var d: Dictionary = grid.defs[piece_id]
	var err := grid.can_build(cell, piece_id)
	if err != "":
		return err
	if not can_afford(d["costo"]):
		return "sin_materiales"
	var t: float = d.get("tiempo_construccion", 0)
	if t <= 0.0:
		_pay(d["costo"])
		grid.place(cell, piece_id)
		_evict_blocked_units(cell)
		piece_built.emit(cell, piece_id)
		sfx.emit("build")
		return ""
	var builders: Array[Character] = []
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			builders.append(chars[id])
	if builders.is_empty():
		return "sin_personaje"
	_pay(d["costo"])
	grid.start_blueprint(cell, piece_id)
	for c in builders:
		_assign(c, {"type": "build", "i": grid.idx(cell.x, cell.y)}, queue)
	return ""

func cmd_help_build(cids: Array, cell: Vector2i, queue: bool = false) -> void:
	if not grid.in_bounds(cell.x, cell.y):
		return
	var i := grid.idx(cell.x, cell.y)
	if not grid.blueprints.has(i):
		return
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			_assign(chars[id], {"type": "build", "i": i}, queue)

func cmd_upgrade(cids: Array, cell: Vector2i, queue: bool = false) -> String:
	var err := grid.can_upgrade(cell)
	if err != "":
		return err
	var i := grid.idx(cell.x, cell.y)
	var pid := grid.piece[i]
	var cost := upgrade_cost(pid)
	if not can_afford(cost):
		return "sin_materiales"
	var builders: Array[Character] = []
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			builders.append(chars[id])
	if builders.is_empty():
		return "sin_personaje"
	_pay(cost)
	grid.start_upgrade(cell)
	for c in builders:
		_assign(c, {"type": "upgrade", "i": i}, queue)
	return ""

func cmd_help_upgrade(cids: Array, cell: Vector2i, queue: bool = false) -> void:
	if not grid.in_bounds(cell.x, cell.y):
		return
	var i := grid.idx(cell.x, cell.y)
	if not grid.upgrades.has(i):
		return
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			_assign(chars[id], {"type": "upgrade", "i": i}, queue)

func cmd_repair(cids: Array, cell: Vector2i, chain: bool = false, queue: bool = false) -> void:
	if not grid.in_bounds(cell.x, cell.y):
		return
	var i := grid.idx(cell.x, cell.y)
	if grid.piece[i] == "":
		return
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			_assign(chars[id], {"type": "repair", "i": i, "chain": chain}, queue)

func cmd_repair_damaged(cids: Array) -> String:
	var any_alive := false
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			any_alive = true
			break
	if not any_alive:
		return "sin_personaje"
	var target := _next_damaged_idx()
	if target < 0:
		return "sin_danios"
	cmd_repair(cids, grid.cell_of(target), true)
	return ""

func _next_damaged_idx() -> int:
	var best := -1
	var best_ratio := 0.999
	for i in grid.piece.size():
		var pid := grid.piece[i]
		if pid == "":
			continue
		var r := grid.hp[i] / grid.max_hp(pid)
		if r < best_ratio:
			best_ratio = r
			best = i
	return best

func cmd_operate(cid: int, cell: Vector2i) -> String:
	if not grid.in_bounds(cell.x, cell.y):
		return "fuera_de_rango"
	if cid < 0 or cid >= chars.size() or not chars[cid].alive:
		return "sin_personaje"
	var i := grid.idx(cell.x, cell.y)
	var id := grid.piece[i]
	if id == "" or not grid.defs.has(id) or not grid.defs[id].get("requiere_operador", false):
		return "no_es_de_puesto"
	if grid.operators.has(i) and grid.operators[i] != cid and grid.operators[i] >= 0 and grid.operators[i] < chars.size() and chars[grid.operators[i]].alive:
		return "ocupado"
	chars[cid].follow_id = -1
	_assign(chars[cid], {"type": "operate", "i": i})
	return ""

## Fundar un puesto avanzado: el sitio debe estar limpio de zombies y se pagan materiales al llegar.
func cmd_found(cids: Array, site_id: int, queue: bool = false) -> String:
	if cids.is_empty():
		return "sin_personaje"
	if site_id < 0 or site_id >= sites.size():
		return "invalido"
	var s: Dictionary = sites[site_id]
	if s["founded"]:
		return "ya_fundado"
	if founded_count() >= bal["bases"]["puesto"]["max_puestos"]:
		return "limite_puestos"
	if not can_afford(next_outpost_cost()):
		return "sin_materiales"
	var cid: int = int(cids[0])
	if cid < 0 or cid >= chars.size() or not chars[cid].alive:
		return "muerto"
	_assign(chars[cid], {"type": "found", "site": site_id}, queue)
	return ""

func cmd_demolish(cell: Vector2i) -> bool:
	if not grid.in_bounds(cell.x, cell.y):
		return false
	var i := grid.idx(cell.x, cell.y)
	var refund := {}
	if grid.blueprints.has(i):
		var cost: Dictionary = grid.defs[grid.blueprints[i]["id"]].get("costo", {})
		for k in cost:
			refund[k] = int(cost[k])
	elif grid.piece[i] != "" and i != grid.central_idx and grid.piece[i] != "puesto":
		var pid := grid.piece[i]
		var pdef: Dictionary = grid.defs[pid]
		var ratio := clampf(grid.hp[i] / grid.max_hp(pid), 0.0, 1.0)
		var cost: Dictionary = pdef.get("costo", {})
		var full_refund := bool(pdef.get("reembolso_completo", false)) and ratio >= 0.99
		var primary_mat := str(pdef.get("material", ""))
		for k in cost:
			var amt := int(cost[k]) if full_refund else int(round(float(cost[k]) * 0.5 * ratio))
			if not full_refund and amt == 0 and int(cost[k]) >= 2 and ratio >= 0.5 and k == primary_mat:
				amt = 1
			if amt > 0:
				refund[k] = amt
		if grid.upgrades.has(i):
			var ucost := upgrade_cost(pid)
			for k in ucost:
				refund[k] = refund.get(k, 0) + int(ucost[k])
	if not grid.remove(cell):
		return false
	for c in chars:
		if c.alive and c.order["type"] == "operate" and int(c.order.get("i", -1)) == i:
			_finish_order(c)
	for k in refund:
		reserve[k] = reserve.get(k, 0) + refund[k]
	sfx.emit("build")
	return true

func cmd_heal(cid: int) -> String:
	if cid < 0 or cid >= chars.size():
		return "sin_personaje"
	var c := chars[cid]
	if not c.alive:
		return "muerto"
	if reserve.get("medicina", 0) < 1:
		return "sin_medicina"
	if c.hp >= c.max_hp:
		return "vida_completa"
	reserve["medicina"] -= 1
	c.hp = minf(c.hp + bal["medicina"]["curacion"], c.max_hp)
	c.fatigue = maxf(c.fatigue - 25.0, 0.0)
	sfx.emit("heal")
	return ""

func cmd_equip(cid: int, item_id: String) -> String:
	if cid < 0 or cid >= chars.size():
		return "no_disponible"
	var c := chars[cid]
	if not c.alive or not inventory.has(item_id) or not items.has(item_id):
		return "no_disponible"
	var it: Dictionary = items[item_id]
	var old := ""
	match it["kind"]:
		"arma":
			if not c.dominated.has(it["def"]["tipo"]):
				return "no_domina"
			old = c.weapon
			c.weapon = item_id
		"armadura":
			old = c.armor
			c.armor = item_id
		"mochila":
			old = c.pack
			c.pack = item_id
	inventory.erase(item_id)
	if old != "":
		inventory.append(old)
	return ""

func cmd_unequip(cid: int, slot: String) -> String:
	if cid < 0 or cid >= chars.size():
		return "muerto"
	var c := chars[cid]
	if not c.alive:
		return "muerto"
	var old := ""
	match slot:
		"arma":
			old = c.weapon
			c.weapon = ""
		"armadura":
			old = c.armor
			c.armor = ""
		"mochila":
			old = c.pack
			c.pack = ""
	if old == "":
		return "vacio"
	inventory.append(old)
	return ""

func cmd_drop_loot(cid: int, res_key: String, amount: int = 1) -> bool:
	if cid < 0 or cid >= chars.size():
		return false
	var c := chars[cid]
	if not c.alive or amount <= 0:
		return false
	if c.loot.has(res_key):
		var drop := mini(int(c.loot[res_key]), amount)
		c.loot[res_key] -= drop
		if c.loot[res_key] <= 0:
			c.loot.erase(res_key)
		return true
	if c.ammo.has(res_key):
		var drop := mini(int(c.ammo[res_key]), amount)
		c.ammo[res_key] -= drop
		if c.ammo[res_key] <= 0:
			c.ammo.erase(res_key)
		return true
	return false

func cmd_craft_ammo(ammo_id: String) -> String:
	if not has_ammo_bench():
		return "requiere_banco"
	for rec in data["equipo"].get("recetas_municion", []):
		if rec["id"] == ammo_id:
			var cost: Dictionary = rec["costo"]
			if not can_afford(cost):
				return "sin_materiales"
			_pay(cost)
			reserve[ammo_id] = reserve.get(ammo_id, 0) + int(rec["cantidad"])
			sfx.emit("craft")
			return ""
	return "receta_desconocida"

func _char_near_community(comm: Dictionary) -> bool:
	var reach := float(bal.get("comunidades_ia", {}).get("alcance_interaccion", 6.0)) + float(comm["radio"])
	for c in alive_chars():
		if c.pos.distance_to(comm["pos"]) <= reach:
			return true
	return false

func cmd_trade(comm_idx: int, offer_idx: int) -> String:
	if comm_idx < 0 or comm_idx >= communities.size():
		return "invalida"
	var comm: Dictionary = communities[comm_idx]
	if not comm["alive"]:
		return "destruida"
	if comm["faction"] == "hostil":
		return "hostil"
	if not _char_near_community(comm):
		return "muy_lejos"
	var offers: Array = comm["ofertas"]
	if offer_idx < 0 or offer_idx >= offers.size():
		return "invalida"
	var of: Dictionary = offers[offer_idx]
	if not can_afford(of["dar"]):
		return "sin_recursos"
	_pay(of["dar"])
	for k in of["recibir"]:
		reserve[k] = reserve.get(k, 0) + int(of["recibir"][k])
	comm["rel"] = mini(100, int(comm["rel"]) + 5)
	if comm["faction"] == "neutral" and int(comm["rel"]) >= 40:
		comm["faction"] = "aliada"
		for npc in npcs:
			if npc["cid"] == comm_idx:
				npc["faction"] = "aliada"
		alert.emit("%s ahora es aliada" % comm["nombre"], 0)
	sfx.emit("trade")
	community_updated.emit(comm_idx)
	return ""

func cmd_gift_community(comm_idx: int) -> String:
	if comm_idx < 0 or comm_idx >= communities.size():
		return "invalida"
	var comm: Dictionary = communities[comm_idx]
	if not comm["alive"] or comm["faction"] == "hostil":
		return "hostil"
	if not _char_near_community(comm):
		return "muy_lejos"
	var cost: Dictionary = bal.get("comunidades_ia", {}).get("costo_regalo", {"madera": 8, "metal": 4})
	if not can_afford(cost):
		return "sin_materiales"
	_pay(cost)
	comm["rel"] = mini(100, int(comm["rel"]) + 25)
	if comm["faction"] == "neutral" and int(comm["rel"]) >= 40:
		comm["faction"] = "aliada"
		for npc in npcs:
			if npc["cid"] == comm_idx:
				npc["faction"] = "aliada"
		alert.emit("%s ahora es tu aliada" % comm["nombre"], 0)
	sfx.emit("trade")
	community_updated.emit(comm_idx)
	return ""

func cmd_recruit_community(comm_idx: int) -> String:
	if comm_idx < 0 or comm_idx >= communities.size():
		return "invalida"
	var comm: Dictionary = communities[comm_idx]
	if not comm["alive"]:
		return "destruida"
	if comm["faction"] != "aliada":
		return "requiere_aliada"
	if comm["recruited"]:
		return "ya_reclutado"
	if not _char_near_community(comm):
		return "muy_lejos"
	if alive_chars().size() >= bal["comunidad"]["max_personajes"]:
		return "comunidad_llena"
	var cost: Dictionary = bal.get("comunidades_ia", {}).get("costo_reclutar_aliado", {"madera": 10, "metal": 6, "comida": 6})
	if not can_afford(cost):
		return "sin_recursos"
	_pay(cost)
	comm["recruited"] = true
	var spec: Dictionary = data["personajes"]["reclutas"]
	var pool: Array = spec["tipos_arma_posibles"].duplicate()
	var doms: Array = []
	for _k in rng.randi_range(2, 3):
		if pool.is_empty():
			break
		doms.append(pool.pop_at(rng.randi() % pool.size()))
	if not doms.has("cuerpo_a_cuerpo"):
		doms.append("cuerpo_a_cuerpo")
	var nc := Character.new()
	nc.id = chars.size()
	nc.char_name = "Aliado %d" % (nc.id + 1)
	nc.max_hp = rng.randi_range(95, 130)
	nc.hp = nc.max_hp
	nc.dominated = doms
	nc.manejo_defensas = rng.randi_range(1, 3)
	nc.pos = comm["pos"] + Vector2(0.0, 2.0)
	for a in data["equipo"]["armas"]:
		if a.has("municion") and nc.dominated.has(a["tipo"]):
			nc.weapon = a["id"]
			break
	chars.append(nc)
	_deposit_t[nc.id] = DEPOSIT_EVERY
	alert.emit("%s (%s) se unió a tu comunidad" % [nc.char_name, comm["nombre"]], 0)
	sfx.emit("recruit")
	community_updated.emit(comm_idx)
	return ""

func _pay(cost: Dictionary) -> void:
	for k in cost:
		reserve[k] -= cost[k]

# ---------------------------------------------------------------- simulación

func tick() -> void:
	if is_over:
		return
	_tick_n += 1
	game_time += tick_dt
	day_time += tick_dt
	var night_now := is_night()
	if night_now != _was_night:
		_was_night = night_now
		day_changed.emit(night_now, day_number())
		if night_now:
			alert.emit("Cae la noche (Día %d): baja la visibilidad y los zombies se aceleran" % day_number(), 1)
		else:
			alert.emit("Amanece el Día %d" % day_number(), 0)
	_update_fury()
	_update_waves()
	for c in chars:
		if c.alive:
			_update_char(c, tick_dt)
	_update_defenses(tick_dt)
	_update_communities(tick_dt)
	var cpos := PackedVector2Array()
	var calive := PackedByteArray()
	for c in chars:
		cpos.append(c.pos)
		var in_tower: bool = c.alive and c.order["type"] == "operate" and grid.operators.get(int(c.order.get("i", -1)), -1) == c.id
		calive.append(1 if (c.alive and not in_tower) else 0)
	var npos := PackedVector2Array()
	var nalive := PackedByteArray()
	for npc in npcs:
		npos.append(npc["pos"])
		var npc_vis := bool(npc["alive"]) and cell_visible(cell_of(npc["pos"]))
		nalive.append(1 if npc_vis else 0)
	swarm.step(tick_dt, grid, field, central_pos(), cpos, calive, npos, nalive)
	if not swarm.trap_log.is_empty():
		for tp in swarm.trap_log:
			trap_triggered.emit(tp)
		swarm.trap_log.clear()
	if not swarm.boss_death_log.is_empty():
		for bp in swarm.boss_death_log:
			_spawn_boss_drop(bp)
		swarm.boss_death_log.clear()
	for k in chars.size():
		if swarm.char_dmg[k] > 0.0 and chars[k].alive and chars[k].dodge_t <= 0.0:
			_hurt(chars[k], swarm.char_dmg[k] * (1.0 - armor_reduction(chars[k])))
	for k in mini(npcs.size(), swarm.npc_dmg.size()):
		if swarm.npc_dmg[k] > 0.0 and npcs[k]["alive"]:
			_damage_npc_by_zombie(npcs[k], swarm.npc_dmg[k])
	_prune_dead_raiders()
	_update_survival(tick_dt)
	_update_containers(tick_dt)
	_update_resource_nodes(tick_dt)
	_since_field += tick_dt
	if (field.version != grid.version and _since_field >= FIELD_MIN_INTERVAL) or (grid.field_dirty and _since_field >= 1.5):
		_recompute_field()
	if _tick_n % FOG_EVERY == 0:
		_update_fog()
	if not is_over and alive_chars().is_empty():
		_end("Murieron todos los personajes")

func _prune_dead_raiders() -> void:
	for i in range(npcs.size() - 1, -1, -1):
		var n: Dictionary = npcs[i]
		if not n["alive"] and bool(n.get("is_raider", false)):
			npcs.remove_at(i)

func _spawn_boss_drop(p: Vector2) -> void:
	var cont := LootContainer.new()
	cont.id = _next_container_id
	_next_container_id += 1
	cont.pos = p
	cont.lugar = "deposito_militar"
	cont.is_body = true
	cont.body_name = "Botín de Titán"
	cont.resources = {"piedra": rng.randi_range(6, 12), "metal": rng.randi_range(8, 16), "medicina": rng.randi_range(1, 3)}
	cont.ammo = {"balas_rifle": rng.randi_range(10, 20), "cartuchos": rng.randi_range(8, 14)}
	var gear_pool: Array = []
	for grp in [data["equipo"]["armas"], data["equipo"]["armaduras"], data["equipo"]["capacidad"]]:
		for item_d in grp:
			if int(item_d.get("tier", 1)) >= 2:
				gear_pool.append(item_d["id"])
	if gear_pool.is_empty():
		for a in data["equipo"]["armas"]:
			gear_pool.append(a["id"])
	if not gear_pool.is_empty():
		cont.items.append(gear_pool[rng.randi() % gear_pool.size()])
	containers[cont.id] = cont
	alert.emit("¡Titán abatido! Soltó un botín valioso", 0)

func _recompute_field() -> void:
	field.recompute(grid, _break_ref, _factor_romper)
	grid.field_dirty = false
	_since_field = 0.0

func _end(reason: String) -> void:
	if is_over:
		return
	is_over = true
	over_reason = reason
	defeated.emit(reason)

func _update_fury() -> void:
	var f: Dictionary = bal["furia"]
	var minutes := game_time / 60.0
	var sw := {"o": [1.0, 1.0], "m": [1.0, 1.0]}
	var last_min := 0.0
	var last: Dictionary = {}
	for e in f["escalones"]:
		if minutes >= e["desde_minuto"]:
			sw["o"] = [e["oleadas"]["velocidad"], e["oleadas"]["danio"]]
			sw["m"] = [e["mapa"]["velocidad"], e["mapa"]["danio"]]
			last_min = e["desde_minuto"]
			last = e
	if not last.is_empty() and last["desde_minuto"] == f["escalones"][-1]["desde_minuto"]:
		var extra := int((minutes - last_min) / f["despues_del_ultimo"]["cada_minutos"])
		for key in ["o", "m"]:
			sw[key][0] += extra * f["despues_del_ultimo"]["suma_velocidad"]
			sw[key][1] += extra * f["despues_del_ultimo"]["suma_danio"]
	if is_night():
		var cd: Dictionary = bal["ciclo_dia"]
		var ns := float(cd.get("velocidad_zombie_noche", 1.15))
		var nd := float(cd.get("danio_zombie_noche", 1.1))
		for key in ["o", "m"]:
			sw[key][0] *= ns
			sw[key][1] *= nd
	swarm.mult_speed = [sw["o"][0], sw["m"][0]]
	swarm.mult_dmg = [sw["o"][1], sw["m"][1]]

func _update_waves() -> void:
	var cd := next_wave_t - game_time
	if not wave_warned and cd <= warning_time():
		wave_warned = true
		if bool(bal["oleadas"].get("ocultar_direccion", false)):
			alert.emit("¡Oleada %d en camino! Volvé a la base" % [wave_n + 1], 1)
		else:
			alert.emit("¡Oleada %d en camino desde el %s! Volvé a la base" % [wave_n + 1, wave_direction_name()], 1)
	if cd <= 0.0:
		_spawn_wave()

func _spawn_wave() -> void:
	var ol: Dictionary = bal["oleadas"]
	var minutes := game_time / 60.0
	var pr: Dictionary = ol["presupuesto"]
	var budget: float = pr["base_inicial"] + pr["crecimiento_por_minuto"] * minutes + pr["factor_progreso"] * progress()
	var weights: Dictionary = ol["mezcla_por_minuto"][0]["pesos"]
	for m in ol["mezcla_por_minuto"]:
		if minutes >= m["desde"]:
			weights = m["pesos"]
	var costs := {}
	for t in data["zombies"]:
		costs[t["id"]] = t["costo_amenaza"]
	var n := 0
	var dir_name := wave_direction_name()
	var next_num := wave_n + 1
	var boss_start := int(ol.get("jefe_desde_oleada", 4))
	var boss_every := int(ol.get("jefe_cada_oleadas", 2))
	var spawn_boss := next_num >= boss_start and ((next_num - boss_start) % maxi(boss_every, 1) == 0)
	if spawn_boss and costs.has("titan"):
		spawn_sector("titan", 1, next_wave_angle, 0.35)
		budget = maxf(budget - float(costs["titan"]) * 0.5, 1.0)
		n += 1
	while n < 400:
		var allowed := {}
		for k in weights:
			if weights[k] > 0 and costs.has(k) and costs[k] <= budget:
				allowed[k] = weights[k]
		if allowed.is_empty():
			break
		var t := Loot.pick_weighted(allowed, rng)
		budget -= costs[t]
		spawn_sector(t, 1, next_wave_angle, 0.72)
		n += 1
	wave_n = next_num
	last_wave_size = n
	next_wave_t += ol["intervalo_base"]
	next_wave_angle = rng.randf() * TAU
	wave_warned = false
	sfx.emit("wave")
	wave_started.emit(wave_n, n)
	if spawn_boss:
		alert.emit("¡Un Titán lidera la oleada %d (%d zombies)!" % [wave_n, n], 2)
	elif bool(ol.get("ocultar_direccion", false)):
		alert.emit("¡Llegó la oleada %d! (%d zombies)" % [wave_n, n], 2)
	else:
		alert.emit("¡Llegó la oleada %d desde el %s! (%d zombies)" % [wave_n, dir_name, n], 2)

func _walkable_spawn_pos(p: Vector2) -> Vector2:
	var c := world_cell(p)
	if not grid.is_terrain_blocked(grid.idx(c.x, c.y)):
		return p
	var free := _free_cell_near(c)
	return Vector2(free) + Vector2(0.5, 0.5)

## Aparecen `n` zombies de oleada en un sector angular alrededor de la central.
func spawn_sector(type_id: String, n: int, center_angle: float, half_arc: float = 0.72) -> void:
	var c := central_pos()
	for _i in n:
		var a := center_angle + rng.randf_range(-half_arc, half_arc)
		var r := _ring_radius + rng.randf_range(-2.0, 2.0)
		var p := c + Vector2(cos(a), sin(a)) * r
		p.x = clampf(p.x, 0.5, grid.width - 0.5)
		p.y = clampf(p.y, 0.5, grid.height - 0.5)
		swarm.add(type_id, _walkable_spawn_pos(p), ZombieSwarm.Mode.WAVE)

## Aparecen `n` zombies de oleada en el anillo alrededor de la central (decisión 51).
func spawn_ring(type_id: String, n: int) -> void:
	spawn_sector(type_id, n, 0.0, PI)

func _hurt(c: Character, amount: float) -> void:
	if not c.alive:
		return
	c.hp -= amount
	if game_time - c.last_hit_t > 6.0:
		alert.emit("%s está siendo atacado" % c.char_name, 1)
	c.last_hit_t = game_time
	if c.hp <= 0.0:
		_kill(c)

func _kill(c: Character) -> void:
	c.alive = false
	c.hp = 0.0
	_assign(c, {"type": "idle"})
	var cont := LootContainer.new()
	cont.id = _next_container_id
	_next_container_id += 1
	cont.pos = c.pos
	cont.lugar = "cuerpo"
	cont.is_body = true
	cont.body_name = c.char_name
	cont.reanimate_in = float(bal["zombies"].get("reanimacion_cuerpo_seg", -1.0))
	cont.resources = c.loot.duplicate()
	cont.ammo = c.ammo.duplicate()
	for it in [c.weapon, c.armor, c.pack]:
		if it != "":
			cont.items.append(it)
	c.loot.clear()
	c.ammo.clear()
	c.weapon = ""
	c.armor = ""
	c.pack = ""
	containers[cont.id] = cont
	sfx.emit("death")
	alert.emit("%s murió" % c.char_name, 2)
	char_died.emit(c.id)

# ------------------------------------------------------------ comunidades IA y NPCs

func _update_communities(dt: float) -> void:
	if communities.is_empty():
		return
	var ccfg: Dictionary = bal.get("comunidades_ia", {})
	var aggro_r := float(ccfg.get("radio_agresion_hostil", 13.0))
	var raid_interval := float(ccfg.get("intervalo_incursion", 260.0))
	for comm in communities:
		if not comm["alive"]:
			continue
		if comm["faction"] == "hostil":
			comm["raid_t"] -= dt
			if comm["raid_t"] <= 0.0:
				comm["raid_t"] = raid_interval
				for _rk in 2:
					var off := Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0))
					_spawn_npc(comm["idx"], _walkable_spawn_pos(comm["pos"] + off), comm["pos"], "hostil", true)
				alert.emit("¡Incursión de %s rumbo a tu base!" % comm["nombre"], 2)
	for npc in npcs:
		if not npc["alive"]:
			continue
		npc["cd"] = maxf(float(npc["cd"]) - dt, 0.0)
		var np: Vector2 = npc["pos"]
		var fac: String = npc["faction"]
		var tgt_char: Character = null
		var best_cd := aggro_r * aggro_r
		if fac == "hostil":
			for ch in alive_chars():
				var d2 := np.distance_squared_to(ch.pos)
				if d2 < best_cd:
					best_cd = d2
					tgt_char = ch
		var npc_vis := cell_visible(cell_of(np))
		var z_uid := -1
		if npc_vis:
			z_uid = _nearest_visible_zombie(np, float(npc["range"]) + 2.5)
			if z_uid < 0:
				z_uid = swarm.nearest_uid(np, float(npc["range"]) + 2.5)
		if tgt_char != null:
			var d := np.distance_to(tgt_char.pos)
			if d <= float(npc["range"]) and _has_los(np, tgt_char.pos, fac == "hostil"):
				if npc["cd"] <= 0.0:
					npc["cd"] = 0.85
					shot.emit(np, tgt_char.pos, true)
					shot_kind.emit(np, tgt_char.pos, "rifle")
					if tgt_char.dodge_t <= 0.0:
						_hurt(tgt_char, float(npc["dmg"]) * (1.0 - armor_reduction(tgt_char)))
			elif fac == "hostil" and npc["is_raider"] and d <= float(npc["range"]):
				var bi := _first_blocking_piece(np, tgt_char.pos)
				if bi >= 0:
					if npc["cd"] <= 0.0:
						var bp := Vector2(grid.cell_of(bi)) + Vector2(0.5, 0.5)
						npc["cd"] = 0.85
						shot.emit(np, bp, true)
						shot_kind.emit(np, bp, "rifle")
						grid.damage(bi, float(npc["dmg"]))
				else:
					_move_npc_toward(npc, tgt_char.pos, 2.5, dt)
			else:
				_move_npc_toward(npc, tgt_char.pos, 2.5, dt)
		elif z_uid >= 0:
			var zi := swarm.index_of(z_uid)
			if zi >= 0:
				var zp := swarm.pos[zi]
				if np.distance_to(zp) <= float(npc["range"]) and _has_los(np, zp, false):
					if npc["cd"] <= 0.0:
						npc["cd"] = 0.85
						shot.emit(np, zp, true)
						shot_kind.emit(np, zp, "pistol")
						zombie_hit.emit(zp, float(npc["dmg"]))
						swarm.damage_uid(z_uid, float(npc["dmg"]))
				else:
					_move_npc_toward(npc, zp, 2.2, dt)
		elif npc["is_raider"]:
			var cpos := central_pos()
			if np.distance_to(cpos) <= float(npc["range"]):
				if _has_los(np, cpos, true, true):
					if npc["cd"] <= 0.0:
						npc["cd"] = 0.9
						shot.emit(np, cpos, true)
						shot_kind.emit(np, cpos, "rifle")
						grid.damage(grid.central_idx, float(npc["dmg"]))
				else:
					var bi := _first_blocking_piece(np, cpos)
					if bi >= 0:
						if npc["cd"] <= 0.0:
							var bp := Vector2(grid.cell_of(bi)) + Vector2(0.5, 0.5)
							npc["cd"] = 0.9
							shot.emit(np, bp, true)
							shot_kind.emit(np, bp, "rifle")
							grid.damage(bi, float(npc["dmg"]))
					else:
						_move_npc_toward(npc, cpos, 2.3, dt)
			else:
				_move_npc_toward(npc, cpos, 2.3, dt)
		else:
			var home: Vector2 = npc["home"]
			if np.distance_to(home) > 3.5:
				_move_npc_toward(npc, home, 1.8, dt)

func _move_npc_toward(npc: Dictionary, goal: Vector2, speed: float, dt: float) -> void:
	var np: Vector2 = npc["pos"]
	var step := speed * dt
	if np.distance_to(goal) < 0.15 or step <= 0.0:
		return
	var repath_t := float(npc.get("repath_t", 0.0)) - dt
	var path: PackedVector2Array = npc.get("path", PackedVector2Array())
	var path_i: int = int(npc.get("path_i", 0))
	var prev_goal: Vector2 = npc.get("path_goal", Vector2(-999.0, -999.0))
	if repath_t <= 0.0 or path_i >= path.size() or prev_goal.distance_squared_to(goal) > 2.25:
		var from := cell_of(np)
		if nav.is_point_solid(from):
			from = _free_cell_near(from)
		var to := _free_cell_near(cell_of(goal))
		path = nav.get_point_path(from, to)
		path_i = 1 if path.size() > 1 else path.size()
		npc["path"] = path
		npc["path_i"] = path_i
		npc["path_goal"] = goal
		npc["repath_t"] = 0.65
	else:
		npc["repath_t"] = repath_t
	if path_i < path.size():
		var rem := step
		while path_i < path.size() and rem > 0.0:
			var target := path[path_i]
			var to_v := target - np
			var d := to_v.length()
			if d <= rem:
				np = target
				path_i += 1
				rem -= d
			else:
				np += to_v * (rem / d)
				rem = 0.0
		npc["pos"] = np
		npc["path_i"] = path_i
		return
	if bool(npc.get("is_raider", false)):
		var cc := cell_of(np)
		var b := field.best_neighbor(grid, cc.x, cc.y)
		var step_goal := (Vector2(grid.cell_of(b)) + Vector2(0.5, 0.5)) if b >= 0 else goal
		var to_b := step_goal - np
		var db := to_b.length()
		if db > 0.001:
			var cand := step_goal if step >= db else np + to_b * (step / db)
			var ci := grid.idx(cell_of(cand).x, cell_of(cand).y)
			if grid.blocks[ci] == 1:
				if float(npc["cd"]) <= 0.0:
					npc["cd"] = 0.9
					var bp := Vector2(grid.cell_of(ci)) + Vector2(0.5, 0.5)
					shot.emit(np, bp, true)
					shot_kind.emit(np, bp, "rifle")
					grid.damage(ci, float(npc["dmg"]))
				return
			if not grid.is_terrain_blocked(ci):
				npc["pos"] = cand
				return
	var dir := (goal - np).normalized()
	for cand in [np + dir * step, np + Vector2(dir.x * step, 0.0), np + Vector2(0.0, dir.y * step)]:
		var cc2 := cell_of(cand)
		var gi2 := grid.idx(cc2.x, cc2.y)
		if not grid.is_terrain_blocked(gi2) and grid.blocks[gi2] == 0:
			npc["pos"] = cand
			return

func _sync_comm_hp(comm: Dictionary) -> void:
	if not comm["alive"]:
		comm["hp"] = 0.0
		return
	var total_hp := 0.0
	var total_max := 0.0
	for npc in npcs:
		if npc["cid"] == comm["idx"] and not npc["is_raider"]:
			total_max += float(npc["max_hp"])
			if npc["alive"]:
				total_hp += maxf(float(npc["hp"]), 0.0)
	if total_max > 0.0:
		comm["hp"] = float(comm["max_hp"]) * clampf(total_hp / total_max, 0.0, 1.0)

func _damage_npc_by_zombie(npc: Dictionary, amount: float) -> void:
	if not npc["alive"]:
		return
	var comm: Dictionary = communities[npc["cid"]]
	npc["hp"] -= amount
	if npc["hp"] <= 0.0:
		npc["hp"] = 0.0
		npc["alive"] = false
		var cont := LootContainer.new()
		cont.id = _next_container_id
		_next_container_id += 1
		cont.pos = npc["pos"]
		cont.lugar = "comisaria"
		cont.is_body = true
		cont.body_name = "Saqueador" if npc["is_raider"] else "Guardia"
		cont.ammo = {"balas_pistola": rng.randi_range(6, 12)}
		cont.resources = {"metal": rng.randi_range(2, 5), "madera": rng.randi_range(2, 4), "comida": rng.randi_range(1, 3)}
		containers[cont.id] = cont
		if cell_visible(cell_of(npc["pos"])):
			sfx.emit("death")
		_check_community_defeated(comm)
	_sync_comm_hp(comm)
	community_updated.emit(comm["idx"])

func _damage_npc(npc_id: int, amount: float, attacker_cid: int = -1) -> void:
	for npc in npcs:
		if npc["id"] == npc_id and npc["alive"]:
			var comm: Dictionary = communities[npc["cid"]]
			if comm["faction"] == "aliada":
				return
			if comm["faction"] == "neutral":
				comm["faction"] = "hostil"
				comm["rel"] = -100
				for n2 in npcs:
					if n2["cid"] == comm["idx"]:
						n2["faction"] = "hostil"
				alert.emit("¡%s ahora es hostil por tu ataque!" % comm["nombre"], 2)
				community_updated.emit(comm["idx"])
			npc["hp"] -= amount
			if npc["hp"] <= 0.0:
				npc["hp"] = 0.0
				npc["alive"] = false
				var cont := LootContainer.new()
				cont.id = _next_container_id
				_next_container_id += 1
				cont.pos = npc["pos"]
				cont.lugar = "comisaria"
				cont.is_body = true
				cont.body_name = "Saqueador" if npc["is_raider"] else "Guardia"
				cont.ammo = {"balas_pistola": rng.randi_range(6, 12)}
				cont.resources = {"metal": rng.randi_range(2, 5), "madera": rng.randi_range(2, 4), "comida": rng.randi_range(1, 3)}
				containers[cont.id] = cont
				if cell_visible(cell_of(npc["pos"])) or attacker_cid >= 0:
					sfx.emit("death")
				_check_community_defeated(comm)
			_sync_comm_hp(comm)
			community_updated.emit(comm["idx"])
			return

func _check_community_defeated(comm: Dictionary) -> void:
	if not comm["alive"] or comm["faction"] != "hostil":
		return
	for npc in npcs:
		if npc["cid"] == comm["idx"] and npc["alive"] and not npc["is_raider"]:
			return
	comm["alive"] = false
	comm["hp"] = 0.0
	var botin: Dictionary = comm.get("botin", {})
	if not botin.is_empty():
		var cont := LootContainer.new()
		cont.id = _next_container_id
		_next_container_id += 1
		cont.pos = comm["pos"]
		cont.lugar = "deposito_militar"
		for k in botin:
			if ammo_weight.has(k):
				cont.ammo[k] = int(botin[k])
			else:
				cont.resources[k] = int(botin[k])
		cont.items = ["rifle"]
		cont.no_restock = true
		containers[cont.id] = cont
	alert.emit("¡Desmantelaste el campamento %s!" % comm["nombre"], 0)
	community_updated.emit(comm["idx"])

# ------------------------------------------------------------ personajes

func set_manual_control(cid: int, move_dir: Vector2, sprint: bool = false) -> void:
	manual_control_id = cid
	manual_move_dir = move_dir
	manual_sprint = sprint

func cmd_dodge(cid: int, dir: Vector2) -> String:
	if cid < 0 or cid >= chars.size() or not chars[cid].alive:
		return "sin_personaje"
	var c := chars[cid]
	if c.dodge_t > 0.0 or c.dodge_cd > 0.0:
		return "cooldown"
	if c.stamina < DODGE_COST:
		return "sin_estamina"
	if c.order["type"] != "idle":
		_assign(c, {"type": "idle"})
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector2.DOWN
	c.stamina = maxf(c.stamina - DODGE_COST, 0.0)
	c.fatigue = minf(c.fatigue + FATIGUE_DODGE_GAIN, MAX_FATIGUE)
	c.dodge_t = DODGE_DUR
	c.dodge_cd = DODGE_CD
	c.dodge_dir = d
	c.sprinting = false
	char_dodged.emit(cid, d)
	sfx.emit("dodge")
	return ""

func _update_char(c: Character, dt: float) -> void:
	c.cooldown = maxf(c.cooldown - dt, 0.0)
	c.dodge_t = maxf(c.dodge_t - dt, 0.0)
	c.dodge_cd = maxf(c.dodge_cd - dt, 0.0)
	c.repath_t -= dt
	c.sprinting = false
	if c.dodge_t > 0.0:
		var dodge_enc := 0.82 if is_encumbered(c) else 1.0
		_step_manual(c, c.dodge_dir * float(bal["jugador"]["velocidad"]) * DODGE_SPEED_MUL * dodge_enc * dt)
	elif c.id == manual_control_id and manual_move_dir.length_squared() > 0.001:
		c.follow_id = -1
		if c.order["type"] != "idle":
			_assign(c, {"type": "idle"})
		var spd := move_speed_for(c)
		if manual_sprint and c.stamina > 1.0:
			c.sprinting = true
			spd *= SPRINT_SPEED_MUL
			var enc_drain := 1.35 if is_encumbered(c) else 1.0
			c.stamina = maxf(c.stamina - STAMINA_SPRINT_DRAIN * enc_drain * dt, 0.0)
			c.fatigue = minf(c.fatigue + FATIGUE_SPRINT_GAIN * dt, MAX_FATIGUE)
			if _tick_n % 8 == 0:
				swarm.emit_noise(c.pos, 4.5)
		_step_manual(c, manual_move_dir.normalized() * spd * dt)
	else:
		var o := c.order
		match o["type"]:
			"idle":
				if c.follow_id >= 0 and c.follow_id != c.id and c.follow_id < chars.size() and chars[c.follow_id].alive:
					c.set_order({"type": "follow", "leader": c.follow_id}, true)
					_do_follow(c, dt)
				else:
					_reactive_fire(c, true)
			"hold":
				_reactive_fire(c, false)
			"follow":
				_do_follow(c, dt)
			"move":
				if _walk(c, dt):
					_finish_order(c)
			"attack_move":
				_do_attack_move(c, dt)
			"attack":
				_do_attack(c, dt)
			"attack_npc":
				_do_attack_npc(c, dt)
			"loot":
				_do_loot(c, dt)
			"gather":
				_do_gather(c, dt)
			"build":
				_do_build(c, dt)
			"upgrade":
				_do_upgrade(c, dt)
			"repair":
				_do_repair(c, dt)
			"operate":
				_do_operate(c, dt)
			"recruit":
				_do_recruit(c, dt)
			"found":
				_do_found(c, dt)
	if c.dodge_t <= 0.0 and not c.sprinting:
		var regen_mul := 1.0 if c.order["type"] in ["idle", "hold"] else 0.72
		c.stamina = minf(c.stamina + STAMINA_REGEN * regen_mul * dt, effective_max_stamina(c))
		var resting := c.order["type"] in ["idle", "hold"] and (c.id != manual_control_id or manual_move_dir.length_squared() <= 0.001)
		if in_deposit_zone(c.pos):
			var base_rec := FATIGUE_BASE_REC if resting else FATIGUE_BASE_REC * 0.55
			c.fatigue = maxf(c.fatigue - base_rec * dt, 0.0)
		elif resting:
			c.fatigue = maxf(c.fatigue - FATIGUE_IDLE_REC * dt, 0.0)
	# Depósito y reabastecimiento al estar en la zona de la central o de un puesto (decisiones 39, 53 y 55).
	if in_deposit_zone(c.pos):
		_deposit_t[c.id] = _deposit_t.get(c.id, DEPOSIT_EVERY) + dt
		if _deposit_t[c.id] >= DEPOSIT_EVERY:
			_deposit_t[c.id] = 0.0
			_deposit(c)
	else:
		_deposit_t[c.id] = DEPOSIT_EVERY

func _step_manual(c: Character, delta: Vector2) -> void:
	var cand := Vector2(
		clampf(c.pos.x + delta.x, 0.3, grid.width - 0.3),
		clampf(c.pos.y + delta.y, 0.3, grid.height - 0.3))
	if not nav.is_point_solid(cell_of(cand)):
		c.pos = cand
		return
	var cx := Vector2(clampf(c.pos.x + delta.x, 0.3, grid.width - 0.3), c.pos.y)
	if absf(delta.x) > 0.0001 and not nav.is_point_solid(cell_of(cx)):
		c.pos = cx
	var cy := Vector2(c.pos.x, clampf(c.pos.y + delta.y, 0.3, grid.height - 0.3))
	if absf(delta.y) > 0.0001 and not nav.is_point_solid(cell_of(cy)):
		c.pos = cy

func in_deposit_zone(p: Vector2) -> bool:
	if p.distance_to(central_pos()) <= bal["bases"]["central"]["radio_deposito"]:
		return true
	for s in sites:
		if s["founded"] and p.distance_to(s["pos"]) <= bal["bases"]["puesto"]["radio_deposito"]:
			return true
	return false

func _deposit(c: Character) -> void:
	for k in c.loot:
		reserve[k] = reserve.get(k, 0) + c.loot[k]
	c.loot.clear()
	for k in c.ammo:
		reserve[k] = reserve.get(k, 0) + c.ammo[k]
	c.ammo.clear()
	if c.weapon != "":
		var d: Dictionary = items[c.weapon]["def"]
		if d.has("municion"):
			var t: String = d["municion"]
			var free_w := capacity(c) - carried_weight(c)
			var can := mini(mini(int(bal["jugador"]["municion_max_por_tipo"]), int(free_w / ammo_weight[t])), int(reserve.get(t, 0)))
			if can > 0:
				reserve[t] -= can
				c.ammo[t] = can

func _plan(c: Character, dest: Vector2) -> void:
	var from := cell_of(c.pos)
	var to := _free_cell_near(cell_of(dest))
	if nav.is_point_solid(from):
		from = _free_cell_near(from)
	var pts := nav.get_point_path(from, to)
	if pts.size() >= 2 and not nav.is_point_solid(cell_of(dest)) and cell_of(dest) == to:
		pts[pts.size() - 1] = dest
	c.path = pts
	c.path_i = 1 if pts.size() > 1 else pts.size()

func _free_cell_near(cell: Vector2i) -> Vector2i:
	if grid.in_bounds(cell.x, cell.y) and not nav.is_point_solid(cell):
		return cell
	for r in range(1, 8):
		var best := cell
		var bd := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := cell + Vector2i(dx, dy)
				if grid.in_bounds(n.x, n.y) and not nav.is_point_solid(n):
					var d := float(dx * dx + dy * dy)
					if d < bd:
						bd = d
						best = n
		if bd < INF:
			return best
	return cell

## Avanza por el camino. Devuelve true al terminarlo.
func _walk(c: Character, dt: float) -> bool:
	var step: float = move_speed_for(c) * dt
	while c.path_i < c.path.size() and step > 0.0:
		var target := c.path[c.path_i]
		var to := target - c.pos
		var d := to.length()
		if d <= step:
			c.pos = target
			c.path_i += 1
			step -= d
		else:
			c.pos += to * (step / d)
			step = 0.0
	return c.path_i >= c.path.size()

## Se acerca a `target` hasta quedar a `reach`. Devuelve true si ya está al alcance.
func _approach(c: Character, dt: float, target: Vector2, reach: float) -> bool:
	if c.pos.distance_to(target) <= reach:
		c.path = PackedVector2Array()
		c.path_i = 0
		return true
	if c.repath_t <= 0.0 or c.path_i >= c.path.size():
		_plan(c, target)
		c.repath_t = 0.5
	_walk(c, dt)
	return c.pos.distance_to(target) <= reach

func _has_clear_walk_line(a: Vector2, b: Vector2) -> bool:
	var dist := a.distance_to(b)
	if dist < 0.1:
		return true
	var steps := maxi(int(ceil(dist * 2.5)), 2)
	for s in range(1, steps + 1):
		var p := a.lerp(b, float(s) / float(steps))
		var cc := cell_of(p)
		if not grid.in_bounds(cc.x, cc.y) or nav.is_point_solid(cc):
			return false
	return true

func _follow_slot_pos(c: Character, leader: Character) -> Vector2:
	var followers: Array[int] = []
	for ch in chars:
		if ch.alive and ch.follow_id == leader.id and ch.id != leader.id:
			followers.append(ch.id)
	var idx := followers.find(c.id)
	if idx < 0:
		idx = 0
	var count := maxi(followers.size(), 1)
	var base_ang := PI * 0.75
	if leader.path_i < leader.path.size():
		var d := leader.path[leader.path_i] - leader.pos
		if d.length_squared() > 0.001:
			base_ang = atan2(-d.y, -d.x)
	elif leader.id == manual_control_id and manual_move_dir.length_squared() > 0.001:
		base_ang = atan2(-manual_move_dir.y, -manual_move_dir.x)
	var spread := 0.0 if count == 1 else (float(idx) - float(count - 1) * 0.5) * 0.85
	var ang := base_ang + spread
	var cand := leader.pos + Vector2(cos(ang), sin(ang)) * FOLLOW_DIST
	cand.x = clampf(cand.x, 0.5, grid.width - 0.5)
	cand.y = clampf(cand.y, 0.5, grid.height - 0.5)
	var cc := cell_of(cand)
	if grid.in_bounds(cc.x, cc.y) and not nav.is_point_solid(cc):
		return cand
	return leader.pos

func _do_follow(c: Character, dt: float) -> void:
	var lid: int = c.follow_id if c.follow_id >= 0 else int(c.order.get("leader", -1))
	if lid < 0 or lid >= chars.size() or lid == c.id or not chars[lid].alive:
		c.follow_id = -1
		c.set_order({"type": "idle"}, true)
		return
	var leader := chars[lid]
	c.follow_id = lid
	_reactive_fire(c, false)
	var st := weapon_stats(c)
	var move_goal := _follow_slot_pos(c, leader)
	var reach := 0.25 if move_goal != leader.pos else FOLLOW_DIST
	if float(st["alcance"]) <= 1.6 and c.pos.distance_to(leader.pos) <= 3.2:
		var near_z := _nearest_visible_zombie(leader.pos, 2.4)
		if near_z >= 0:
			var zi := swarm.index_of(near_z)
			if zi >= 0:
				move_goal = swarm.pos[zi]
				reach = float(st["alcance"]) + 0.1
		else:
			var hnpc := _nearest_visible_hostile_npc(leader.pos, 2.4)
			if not hnpc.is_empty():
				move_goal = hnpc["pos"]
				reach = float(st["alcance"]) + 0.1
	var dist := c.pos.distance_to(move_goal)
	if dist <= reach:
		c.path = PackedVector2Array()
		c.path_i = 0
		return
	var spd := move_speed_for(c)
	if leader.sprinting and c.stamina > 6.0:
		c.sprinting = true
		spd *= SPRINT_SPEED_MUL
		var enc_drain := 1.35 if is_encumbered(c) else 1.0
		c.stamina = maxf(c.stamina - STAMINA_SPRINT_DRAIN * 0.75 * enc_drain * dt, 0.0)
		c.fatigue = minf(c.fatigue + FATIGUE_SPRINT_GAIN * 0.75 * dt, MAX_FATIGUE)
	var step: float = spd * dt
	if dist <= 6.0 and _has_clear_walk_line(c.pos, move_goal):
		c.path = PackedVector2Array()
		c.path_i = 0
		var move_d := minf(step, dist - reach * 0.5) if reach > 0.3 else minf(step, dist)
		if move_d > 0.0:
			c.pos += (move_goal - c.pos) * (move_d / dist)
	else:
		_approach(c, dt, move_goal, reach)

func _tile_blocks_bullets(gi: int) -> bool:
	if grid.terrain[gi] == Grid.TERRAIN_WALL:
		return true
	var id := grid.piece[gi]
	if id == "":
		return false
	if id == Grid.CENTRAL_ID or id == "puesto":
		return true
	return id.begins_with("muro_") or id.begins_with("puerta_")

func _has_los(a: Vector2, b: Vector2, block_pieces: bool = false, allow_end_cell: bool = false) -> bool:
	var dist := a.distance_to(b)
	if dist < 0.15:
		return true
	var ca := cell_of(a)
	var cb := cell_of(b)
	var steps := maxi(int(ceil(dist / 0.14)), 2)
	for s in range(1, steps):
		var p := a.lerp(b, float(s) / float(steps))
		var cc := cell_of(p)
		if cc == ca:
			continue
		if allow_end_cell and cc == cb:
			continue
		var gi := grid.idx(cc.x, cc.y)
		if _tile_blocks_bullets(gi):
			return false
		if block_pieces and cc != cb and gi != grid.central_idx and grid.blocks[gi] == 1:
			return false
	return true

func _first_blocking_piece(a: Vector2, b: Vector2) -> int:
	var dist := a.distance_to(b)
	if dist < 0.15:
		return -1
	var ca := cell_of(a)
	var cb := cell_of(b)
	var steps := maxi(int(ceil(dist / 0.14)), 2)
	for s in range(1, steps):
		var p := a.lerp(b, float(s) / float(steps))
		var cc := cell_of(p)
		if cc == ca or cc == cb:
			continue
		var gi := grid.idx(cc.x, cc.y)
		if grid.terrain[gi] == Grid.TERRAIN_WALL:
			return -1
		if gi != grid.central_idx and grid.blocks[gi] == 1:
			return gi
	return -1

func _nearest_visible_zombie(origin: Vector2, radius: float) -> int:
	var best_uid := -1
	var best_d2 := radius * radius
	for i in swarm.count:
		var zp := swarm.pos[i]
		var d2 := origin.distance_squared_to(zp)
		if d2 < best_d2 and _has_los(origin, zp, false):
			best_d2 = d2
			best_uid = swarm.uid[i]
	return best_uid

func _nearest_visible_hostile_npc(p: Vector2, radius: float) -> Dictionary:
	var best := {}
	var bd := radius * radius
	for npc in npcs:
		if npc["alive"] and npc["faction"] == "hostil":
			var np: Vector2 = npc["pos"]
			var d2 := p.distance_squared_to(np)
			if d2 < bd and _has_los(p, np, false):
				bd = d2
				best = npc
	return best

func _nearest_hostile_npc(p: Vector2, radius: float) -> Dictionary:
	var best := {}
	var bd := radius * radius
	for npc in npcs:
		if npc["alive"] and npc["faction"] == "hostil":
			var d2 := p.distance_squared_to(npc["pos"])
			if d2 < bd:
				bd = d2
				best = npc
	return best

func _reactive_fire(c: Character, allow_retreat: bool = true) -> void:
	if c.id == manual_control_id:
		return
	c.retreat_t -= tick_dt
	var st := weapon_stats(c)
	# Retroceso reactivo (docs/11): herido y con un zombie encima, se aleja para dar tiempo al jugador.
	var jp: Dictionary = bal["jugador"]
	if allow_retreat and jp.get("retroceso_reactivo", false) and c.retreat_t <= 0.0 and c.hp < c.max_hp * jp["retroceso_vida_bajo"]:
		var near := swarm.nearest_uid(c.pos, 1.6)
		if near >= 0:
			var zi := swarm.index_of(near)
			if zi >= 0:
				var away := (c.pos - swarm.pos[zi]).normalized()
				if away == Vector2.ZERO:
					away = Vector2.RIGHT
				c.retreat_t = 2.0
				var retreat_dest := c.pos + away * float(jp["retroceso_distancia"])
				retreat_dest.x = clampf(retreat_dest.x, 0.5, grid.width - 0.5)
				retreat_dest.y = clampf(retreat_dest.y, 0.5, grid.height - 0.5)
				_assign(c, {"type": "move", "dest": retreat_dest})
				_plan(c, retreat_dest)
				return
	if c.cooldown > 0.0:
		return
	var u := _nearest_visible_zombie(c.pos, st["alcance"] + 0.3)
	if u >= 0:
		_fire(c, u, st)
		return
	var hnpc := _nearest_visible_hostile_npc(c.pos, st["alcance"] + 0.3)
	if not hnpc.is_empty():
		_fire_npc(c, hnpc, st)

func _ray_wall_dist(origin: Vector2, dir_norm: Vector2, max_dist: float) -> float:
	var ca := cell_of(origin)
	var step := 0.14
	var d := 0.15
	while d < max_dist:
		var pt := origin + dir_norm * d
		if pt.x < 0.0 or pt.y < 0.0 or pt.x >= grid.width or pt.y >= grid.height:
			return d
		var cc := Vector2i(int(pt.x), int(pt.y))
		if cc != ca and _tile_blocks_bullets(grid.idx(cc.x, cc.y)):
			return d
		d += step
	return max_dist

## Disparo o ataque cuerpo a cuerpo manual apuntando hacia `aim_pos` (sin auto-disparo).
func cmd_manual_fire(cid: int, aim_pos: Vector2) -> String:
	if cid < 0 or cid >= chars.size() or not chars[cid].alive:
		return "sin_personaje"
	var c := chars[cid]
	if c.cooldown > 0.0:
		return "cooldown"
	var st := weapon_stats(c)
	c.cooldown = 1.0 / float(st["cadencia"])
	var dir := aim_pos - c.pos
	if dir.length_squared() < 0.0001:
		dir = Vector2.DOWN
	var d_norm := dir.normalized()
	if st["municion"] != "":
		c.ammo[st["municion"]] -= 1
		if c.ammo[st["municion"]] <= 0:
			c.ammo.erase(st["municion"])
			alert.emit("%s se quedó sin munición" % c.char_name, 1)
	var skind := _shot_fx_kind(st)
	_emit_weapon_noise(c.pos, skind, float(st.get("ruido", -1.0)))
	var kb: float = float(st.get("empuje", 0.0))
	var max_range := float(st["alcance"])
	var dmg := float(st["danio"])
	var pellets: int = int(st.get("perdigones", 1))
	var occ_range := _ray_wall_dist(c.pos, d_norm, max_range + (0.5 if pellets > 1 else 0.0))

	if max_range <= 1.6:
		var reach := minf(max_range + 0.35, occ_range)
		var swing_pt := c.pos + d_norm * minf(max_range, occ_range)
		shot.emit(c.pos, swing_pt, false)
		shot_kind.emit(c.pos, swing_pt, "melee")
		var hits := swarm.uids_in_cone(c.pos, d_norm, reach, 1.22, 4)
		var applied := 0
		for hid in hits:
			if applied >= 2:
				break
			var hzi := swarm.index_of(hid)
			if hzi >= 0:
				var hp2 := swarm.pos[hzi]
				if not _has_los(c.pos, hp2, false):
					continue
				applied += 1
				zombie_hit.emit(hp2, dmg)
				swarm.damage_uid(hid, dmg)
				if kb > 0.0:
					swarm.knockback_uid(hid, hp2 - c.pos, kb, grid)
		for npc in npcs.duplicate():
			if not npc["alive"] or npc["faction"] == "aliada":
				continue
			var np: Vector2 = npc["pos"]
			var v := np - c.pos
			var dist := v.length()
			if dist > reach or not _has_los(c.pos, np, false):
				continue
			var ok_fac: bool = npc["faction"] == "hostil" or (npc["faction"] == "neutral" and aim_pos.distance_to(np) < 0.85)
			if ok_fac and (dist < 0.05 or v.normalized().dot(d_norm) >= cos(1.22)):
				zombie_hit.emit(np, dmg)
				_damage_npc(npc["id"], dmg, c.id)
		return ""

	if pellets > 1:
		var spread: float = float(st.get("dispersion", 0.55))
		var raw_hits := swarm.uids_in_cone(c.pos, d_norm, max_range + 0.5, spread, pellets * 2)
		var hits: Array[int] = []
		for hid in raw_hits:
			if hits.size() >= pellets:
				break
			var hzi := swarm.index_of(hid)
			if hzi >= 0 and _has_los(c.pos, swarm.pos[hzi], false):
				hits.append(hid)
		var npc_hits: Array = []
		var min_dot := cos(spread)
		for npc in npcs:
			if not npc["alive"] or npc["faction"] == "aliada":
				continue
			var np: Vector2 = npc["pos"]
			var v := np - c.pos
			var dist := v.length()
			if dist > 0.05 and dist <= max_range + 0.5 and v.normalized().dot(d_norm) >= min_dot and _has_los(c.pos, np, false):
				if npc["faction"] == "hostil" or (npc["faction"] == "neutral" and aim_pos.distance_to(np) < 0.85):
					npc_hits.append(npc)
		if hits.is_empty() and npc_hits.is_empty():
			for ang in [-spread * 0.65, 0.0, spread * 0.65]:
				var ray_dir := d_norm.rotated(ang)
				var rlen := _ray_wall_dist(c.pos, ray_dir, max_range + 0.5)
				var miss_pt := c.pos + ray_dir * rlen
				shot.emit(c.pos, miss_pt, true)
				shot_kind.emit(c.pos, miss_pt, "shotgun")
			return ""
		for hid in hits:
			var hzi := swarm.index_of(hid)
			if hzi >= 0:
				var hp2 := swarm.pos[hzi]
				shot.emit(c.pos, hp2, true)
				shot_kind.emit(c.pos, hp2, "shotgun")
				zombie_hit.emit(hp2, dmg)
				swarm.damage_uid(hid, dmg)
				if kb > 0.0:
					swarm.knockback_uid(hid, hp2 - c.pos, kb, grid)
		for nh in npc_hits:
			var np: Vector2 = nh["pos"]
			shot.emit(c.pos, np, true)
			shot_kind.emit(c.pos, np, "shotgun")
			zombie_hit.emit(np, dmg)
			_damage_npc(nh["id"], dmg, c.id)
		return ""

	# Disparo único (pistola, subfusil, rifle, arco) a lo largo de la línea de mira
	var best_proj := INF
	var hit_z_uid := -1
	var hit_z_pos := Vector2.ZERO
	var hit_npc_id := -1
	var hit_npc_pos := Vector2.ZERO
	for i in swarm.count:
		var zp := swarm.pos[i]
		var v := zp - c.pos
		var proj := v.dot(d_norm)
		if proj <= 0.05 or proj > occ_range:
			continue
		var perp := absf(v.x * d_norm.y - v.y * d_norm.x)
		var hit_r := 0.56 * swarm.scale_of(i)
		var cursor_lock := zp.distance_to(aim_pos) <= hit_r and proj <= occ_range
		if ((perp <= hit_r and proj <= occ_range) or cursor_lock) and _has_los(c.pos, zp, false):
			if proj < best_proj:
				best_proj = proj
				hit_z_uid = swarm.uid[i]
				hit_z_pos = zp
	for npc in npcs:
		if not npc["alive"] or npc["faction"] == "aliada":
			continue
		var np: Vector2 = npc["pos"]
		var v := np - c.pos
		var proj := v.dot(d_norm)
		if proj <= 0.05 or proj > occ_range:
			continue
		var perp := absf(v.x * d_norm.y - v.y * d_norm.x)
		var cursor_lock := np.distance_to(aim_pos) <= 0.65 and proj <= occ_range
		var ok_fac: bool = npc["faction"] == "hostil" or (npc["faction"] == "neutral" and cursor_lock)
		if ok_fac and ((perp <= 0.55 and proj <= occ_range) or cursor_lock) and _has_los(c.pos, np, false):
			if proj < best_proj:
				best_proj = proj
				hit_z_uid = -1
				hit_npc_id = int(npc["id"])
				hit_npc_pos = np
	if hit_z_uid >= 0:
		shot.emit(c.pos, hit_z_pos, true)
		shot_kind.emit(c.pos, hit_z_pos, skind)
		zombie_hit.emit(hit_z_pos, dmg)
		swarm.damage_uid(hit_z_uid, dmg)
		if kb > 0.0:
			swarm.knockback_uid(hit_z_uid, d_norm, kb, grid)
	elif hit_npc_id >= 0:
		shot.emit(c.pos, hit_npc_pos, true)
		shot_kind.emit(c.pos, hit_npc_pos, skind)
		zombie_hit.emit(hit_npc_pos, dmg)
		_damage_npc(hit_npc_id, dmg, c.id)
	else:
		var end_pt := c.pos + d_norm * occ_range
		shot.emit(c.pos, end_pt, true)
		shot_kind.emit(c.pos, end_pt, skind)
	return ""

func _shot_fx_kind(st: Dictionary) -> String:
	if float(st["alcance"]) <= 1.6:
		return "melee"
	var pellets: int = st.get("perdigones", 1)
	var mtype: String = st["municion"]
	if pellets > 1:
		return "shotgun"
	if mtype == "flechas":
		return "bow"
	if bool(st.get("silenciada", false)):
		return "silenced"
	if mtype == "balas_rifle":
		return "rifle"
	return "pistol"

func _emit_weapon_noise(origin: Vector2, skind: String, custom_noise: float = -1.0) -> void:
	var r := custom_noise
	if r < 0.0:
		match skind:
			"shotgun":
				r = 26.0
			"rifle":
				r = 22.0
			"turret":
				r = 20.0
			"pistol":
				r = 14.0
			"silenced":
				r = 3.5
			"melee":
				r = 2.5
			"bow":
				r = 0.0
	if r > 0.0:
		swarm.emit_noise(origin, r)
		if r >= 10.0:
			noise_emitted.emit(origin, r)

func _fire(c: Character, zombie_uid: int, st: Dictionary) -> void:
	var zi := swarm.index_of(zombie_uid)
	if zi < 0:
		return
	var zp := swarm.pos[zi]
	if not _has_los(c.pos, zp, false):
		return
	c.cooldown = 1.0 / st["cadencia"]
	if st["municion"] != "":
		c.ammo[st["municion"]] -= 1
		if c.ammo[st["municion"]] <= 0:
			c.ammo.erase(st["municion"])
			alert.emit("%s se quedó sin munición" % c.char_name, 1)
	var dir := zp - c.pos
	var pellets: int = st.get("perdigones", 1)
	var kb: float = st.get("empuje", 0.0)
	var skind := _shot_fx_kind(st)
	_emit_weapon_noise(c.pos, skind, float(st.get("ruido", -1.0)))
	if pellets > 1:
		var raw_hits := swarm.uids_in_cone(c.pos, dir, st["alcance"] + 0.5, st.get("dispersion", 0.55), pellets * 2)
		var hits: Array[int] = []
		for hid in raw_hits:
			if hits.size() >= pellets:
				break
			var hzi := swarm.index_of(hid)
			if hzi >= 0 and _has_los(c.pos, swarm.pos[hzi], false):
				hits.append(hid)
		if hits.is_empty():
			hits = [zombie_uid]
		for hid in hits:
			var hzi := swarm.index_of(hid)
			if hzi >= 0:
				var hp3 := swarm.pos[hzi]
				shot.emit(c.pos, hp3, true)
				shot_kind.emit(c.pos, hp3, skind)
				zombie_hit.emit(hp3, st["danio"])
				swarm.damage_uid(hid, st["danio"])
				if kb > 0.0:
					swarm.knockback_uid(hid, hp3 - c.pos, kb, grid)
	else:
		shot.emit(c.pos, zp, st["alcance"] > 1.6)
		shot_kind.emit(c.pos, zp, skind)
		zombie_hit.emit(zp, st["danio"])
		swarm.damage_uid(zombie_uid, st["danio"])
		if kb > 0.0:
			swarm.knockback_uid(zombie_uid, dir, kb, grid)

func _fire_npc(c: Character, npc: Dictionary, st: Dictionary) -> void:
	if npc["faction"] == "aliada":
		return
	var np: Vector2 = npc["pos"]
	if not _has_los(c.pos, np, false):
		return
	c.cooldown = 1.0 / st["cadencia"]
	if st["municion"] != "":
		c.ammo[st["municion"]] -= 1
		if c.ammo[st["municion"]] <= 0:
			c.ammo.erase(st["municion"])
			alert.emit("%s se quedó sin munición" % c.char_name, 1)
	var skind := _shot_fx_kind(st)
	_emit_weapon_noise(c.pos, skind, float(st.get("ruido", -1.0)))
	shot.emit(c.pos, np, st["alcance"] > 1.6)
	shot_kind.emit(c.pos, np, skind)
	zombie_hit.emit(np, st["danio"])
	_damage_npc(npc["id"], st["danio"], c.id)

func _do_attack_move(c: Character, dt: float) -> void:
	var st := weapon_stats(c)
	var u := _nearest_visible_zombie(c.pos, st["alcance"] + 0.3)
	if u >= 0:
		if c.cooldown <= 0.0:
			_fire(c, u, st)
		return
	var hnpc := _nearest_visible_hostile_npc(c.pos, st["alcance"] + 0.3)
	if not hnpc.is_empty():
		if c.cooldown <= 0.0:
			_fire_npc(c, hnpc, st)
		return
	var dest: Vector2 = c.order["dest"]
	if c.repath_t <= 0.0 or c.path_i >= c.path.size():
		if c.pos.distance_to(dest) <= 0.45:
			_finish_order(c)
			return
		_plan(c, dest)
		c.repath_t = 0.6
	if _walk(c, dt) and c.pos.distance_to(dest) <= 0.5:
		_finish_order(c)

func _do_attack(c: Character, dt: float) -> void:
	var zi := swarm.index_of(c.order["uid"])
	if zi < 0:
		_finish_order(c)
		return
	var zp := swarm.pos[zi]
	var st := weapon_stats(c)
	var has_los := _has_los(c.pos, zp, false)
	if c.pos.distance_to(zp) <= st["alcance"] + 0.3 and has_los:
		c.path = PackedVector2Array()
		c.path_i = 0
		if c.cooldown <= 0.0:
			_fire(c, c.order["uid"], st)
	else:
		var reach := float(st["alcance"]) if has_los else 0.8
		_approach(c, dt, zp, reach)

func _do_attack_npc(c: Character, dt: float) -> void:
	var nid: int = c.order["nid"]
	var tgt := {}
	for n in npcs:
		if n["id"] == nid and n["alive"] and n["faction"] != "aliada":
			tgt = n
			break
	if tgt.is_empty():
		_finish_order(c)
		return
	var st := weapon_stats(c)
	var has_los := _has_los(c.pos, tgt["pos"], false)
	if c.pos.distance_to(tgt["pos"]) <= st["alcance"] + 0.3 and has_los:
		c.path = PackedVector2Array()
		c.path_i = 0
		if c.cooldown <= 0.0:
			_fire_npc(c, tgt, st)
	else:
		var reach := float(st["alcance"]) if has_los else 0.8
		_approach(c, dt, tgt["pos"], reach)

func _do_loot(c: Character, dt: float) -> void:
	var cid: int = c.order["cid"]
	if not containers.has(cid):
		_finish_order(c)
		return
	var cont: LootContainer = containers[cid]
	if not _approach(c, dt, cont.pos, bal["jugador"]["alcance_saqueo"]):
		return
	c.work += dt
	if c.work < bal["jugador"]["tiempo_saqueo"]:
		return
	_take_from(c, cont)
	_finish_order(c)

func _take_from(c: Character, cont: LootContainer) -> void:
	var pr: Dictionary = data["equipo"]["peso_recursos"]
	var left_over := false
	for k in cont.resources.keys():
		var free_w := capacity(c) - carried_weight(c)
		var n := mini(int(cont.resources[k]), int(free_w / pr.get(k, 0.2)))
		if n > 0:
			c.loot[k] = c.loot.get(k, 0) + n
			cont.resources[k] -= n
		if cont.resources[k] <= 0:
			cont.resources.erase(k)
		else:
			left_over = true
	for k in cont.ammo.keys():
		var free_w := capacity(c) - carried_weight(c)
		var n := mini(int(cont.ammo[k]), int(free_w / ammo_weight.get(k, 0.1)))
		if n > 0:
			c.ammo[k] = c.ammo.get(k, 0) + n
			cont.ammo[k] -= n
		if cont.ammo[k] <= 0:
			cont.ammo.erase(k)
		else:
			left_over = true
	for it in cont.items:
		inventory.append(it)
	if not cont.items.is_empty():
		alert.emit("Equipo nuevo: %s" % ", ".join(cont.items), 0)
	cont.items = []
	sfx.emit("loot")
	if left_over:
		alert.emit("%s tiene la mochila llena" % c.char_name, 1)
	if cont.is_empty():
		if cont.is_body or cont.no_restock:
			containers.erase(cont.id)
		else:
			for l in data["lugares"]["lugares"]:
				if l["id"] == cont.lugar:
					cont.restock_in = l["reposicion"]

func _free_cell_for_zombie(cell: Vector2i) -> Vector2i:
	var gi := grid.idx(cell.x, cell.y)
	if grid.in_bounds(cell.x, cell.y) and grid.blocks[gi] == 0 and not grid.is_terrain_blocked(gi):
		return cell
	for r in range(1, 5):
		var best := cell
		var bd := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := cell + Vector2i(dx, dy)
				if not grid.in_bounds(n.x, n.y):
					continue
				var ni := grid.idx(n.x, n.y)
				if grid.blocks[ni] == 0 and not grid.is_terrain_blocked(ni):
					var d := float(dx * dx + dy * dy)
					if d < bd:
						bd = d
						best = n
		if bd < INF:
			return best
	return cell

func _evict_blocked_units(cell: Vector2i) -> void:
	if not grid.in_bounds(cell.x, cell.y):
		return
	var i := grid.idx(cell.x, cell.y)
	if not grid.walkable_for_characters(i):
		var free_c := _free_cell_near(cell)
		if free_c != cell:
			for c in chars:
				if not c.alive or cell_of(c.pos) != cell:
					continue
				if c.order["type"] == "operate" and grid.operators.get(i, -1) == c.id:
					continue
				c.pos = Vector2(free_c) + Vector2(0.5, 0.5)
				c.path = PackedVector2Array()
				c.path_i = 0
				c.repath_t = 0.0
	if grid.blocks[i] == 1:
		var z_free := _free_cell_for_zombie(cell)
		if z_free != cell:
			var z_dest := Vector2(z_free) + Vector2(0.5, 0.5)
			for zi in swarm.count:
				if cell_of(swarm.pos[zi]) == cell:
					swarm.pos[zi] = z_dest

func _do_gather(c: Character, dt: float) -> void:
	var nid: int = int(c.order.get("nid", -1))
	if not resource_nodes.has(nid):
		_finish_order(c)
		return
	var node: Dictionary = resource_nodes[nid]
	if int(node.get("amount", 0)) <= 0:
		_finish_order(c)
		return
	if not _approach(c, dt, node["pos"], bal["jugador"]["alcance_saqueo"]):
		return
	c.work += dt
	if c.work < NODE_GATHER_TIME:
		return
	c.work = 0.0
	var kind := str(node["kind"])
	var pr: Dictionary = data["equipo"]["peso_recursos"]
	var unit_w := float(pr.get(kind, 0.25))
	var free_w := maxf(capacity(c) - carried_weight(c), 0.0)
	var can_take := mini(mini(int(node["amount"]), 4), int(floor(free_w / maxf(unit_w, 0.01))))
	if can_take <= 0:
		alert.emit("%s tiene la mochila llena" % c.char_name, 1)
		_finish_order(c)
		return
	c.loot[kind] = c.loot.get(kind, 0) + can_take
	node["amount"] = int(node["amount"]) - can_take
	sfx.emit("loot")
	swarm.emit_noise(c.pos, 3.0)
	if int(node["amount"]) <= 0:
		node["amount"] = 0
		node["respawn_in"] = NODE_RESPAWN_TIME
		_finish_order(c)
	elif capacity(c) - carried_weight(c) < unit_w:
		alert.emit("%s tiene la mochila llena" % c.char_name, 1)
		_finish_order(c)

func _do_build(c: Character, dt: float) -> void:
	var i: int = c.order["i"]
	if not grid.blueprints.has(i):
		_finish_order(c)
		return
	var cell := grid.cell_of(i)
	if not _approach(c, dt, Vector2(cell) + Vector2(0.5, 0.5), bal["construccion"]["alcance_personaje"] - 0.2):
		return
	var bp: Dictionary = grid.blueprints[i]
	bp["progress"] += dt
	var need: float = grid.defs[bp["id"]].get("tiempo_construccion", 1.0)
	if bp["progress"] >= need:
		sfx.emit("build")
		var bcell := grid.cell_of(i)
		var bpid: String = bp["id"]
		grid.finish_blueprint(i)
		_evict_blocked_units(bcell)
		piece_built.emit(bcell, bpid)
		_finish_order(c)

func _do_upgrade(c: Character, dt: float) -> void:
	var i: int = c.order["i"]
	if not grid.upgrades.has(i) or grid.piece[i] == "":
		_finish_order(c)
		return
	var cell := grid.cell_of(i)
	if not _approach(c, dt, Vector2(cell) + Vector2(0.5, 0.5), bal["construccion"]["alcance_personaje"] - 0.2):
		return
	var cur_id := grid.piece[i]
	var up: Dictionary = grid.upgrades[i]
	up["progress"] += dt
	var need: float = float(grid.defs[cur_id].get("tiempo_mejora", 1.5))
	if up["progress"] >= need:
		sfx.emit("upgrade")
		var next_id := grid.finish_upgrade(i)
		_evict_blocked_units(cell)
		piece_built.emit(cell, next_id)
		_finish_order(c)

func _repair_mat_and_units(pid: String) -> Array:
	var d: Dictionary = grid.defs.get(pid, {})
	var cost: Dictionary = d.get("costo", {})
	var mat := str(d.get("material", ""))
	if not (mat in ["madera", "piedra", "metal"]):
		var best_k := "madera"
		var best_v := -1
		for k in ["madera", "piedra", "metal"]:
			var v := int(cost.get(k, 0))
			if v > best_v:
				best_v = v
				best_k = k
		mat = best_k
	var units := int(cost.get(mat, 0))
	if units <= 0:
		if pid == Grid.CENTRAL_ID:
			units = 10
		elif pid == "puesto":
			units = 8
		else:
			var sum_u := 0
			for k in ["madera", "piedra", "metal"]:
				sum_u += int(cost.get(k, 0))
			units = maxi(sum_u, 1)
	return [mat, maxi(units, 1)]

func _do_repair(c: Character, dt: float) -> void:
	var i: int = c.order["i"]
	if i < 0 or i >= grid.piece.size():
		_finish_order(c)
		return
	var id := grid.piece[i]
	if id == "" or grid.hp[i] >= grid.max_hp(id):
		if c.order.get("chain", false):
			var next := _next_damaged_idx()
			if next >= 0:
				c.set_order({"type": "repair", "i": next, "chain": true}, false)
				return
		_finish_order(c)
		return
	var cell := grid.cell_of(i)
	if not _approach(c, dt, Vector2(cell) + Vector2(0.5, 0.5), bal["construccion"]["alcance_personaje"] - 0.2):
		return
	var rinfo := _repair_mat_and_units(id)
	var mat_key := str(rinfo[0])
	if reserve.get(mat_key, 0) < 1:
		alert.emit("Falta %s para reparar" % mat_key, 1)
		_finish_order(c)
		return
	var amount := minf(bal["jugador"]["reparar_hp_por_segundo"] * dt, grid.max_hp(id) - grid.hp[i])
	var mats := float(rinfo[1])
	c.repair_acc += amount / grid.max_hp(id) * mats
	while c.repair_acc >= 1.0:
		if reserve.get(mat_key, 0) < 1:
			alert.emit("Falta %s para reparar" % mat_key, 1)
			_finish_order(c)
			return
		reserve[mat_key] -= 1
		c.repair_acc -= 1.0
	grid.repair(i, amount)

func _do_operate(c: Character, dt: float) -> void:
	var i: int = int(c.order.get("i", -1))
	if i < 0 or i >= grid.piece.size() or grid.piece[i] == "" or not grid.defs.get(grid.piece[i], {}).get("requiere_operador", false):
		_finish_order(c)
		return
	var cur_op := int(grid.operators.get(i, -1))
	if cur_op >= 0 and cur_op != c.id and cur_op < chars.size() and chars[cur_op].alive:
		_finish_order(c)
		return
	var cell := grid.cell_of(i)
	var tower_center := Vector2(cell) + Vector2(0.5, 0.5)
	if cur_op == c.id:
		if not c.order_queue.is_empty():
			_finish_order(c)
			return
		c.pos = tower_center
		return
	if _approach(c, dt, tower_center, 1.5):
		grid.operators[i] = c.id
		c.pos = tower_center

func _do_found(c: Character, dt: float) -> void:
	var s: Dictionary = sites[c.order["site"]]
	if s["founded"]:
		_finish_order(c)
		return
	if not _approach(c, dt, s["pos"], 2.2):
		return
	var cost := next_outpost_cost()
	if founded_count() >= bal["bases"]["puesto"]["max_puestos"] or not can_afford(cost):
		alert.emit("Faltan materiales para fundar el puesto", 1)
	elif not site_cleared(s):
		alert.emit("Limpiá el sitio de zombies antes de fundar", 1)
	else:
		var cell := world_cell(s["pos"])
		_pay(cost)
		grid._put(grid.idx(cell.x, cell.y), "puesto")
		_evict_blocked_units(cell)
		grid.add_base(cell, bal["bases"]["puesto"]["radio_construccion"])
		s["founded"] = true
		alert.emit("Fundaste el puesto avanzado: %s" % s["nombre"], 0)
		sfx.emit("recruit")
	_finish_order(c)

func _do_recruit(c: Character, dt: float) -> void:
	var r: Dictionary = recruits[c.order["rid"]]
	if r["taken"]:
		_finish_order(c)
		return
	if not _approach(c, dt, r["pos"], bal["reclutamiento"]["alcance"]):
		return
	var cost: Dictionary = data["personajes"]["reclutas"]["costo"]
	if alive_chars().size() >= bal["comunidad"]["max_personajes"]:
		alert.emit("La comunidad está completa", 1)
	elif not can_afford(cost):
		alert.emit("Faltan materiales para reclutar", 1)
	else:
		_pay(cost)
		r["taken"] = true
		var nc := Character.new()
		nc.id = chars.size()
		nc.char_name = "Recluta %d" % (r["id"] + 1)
		nc.max_hp = r["stats"]["vida"]
		nc.hp = nc.max_hp
		nc.dominated = r["stats"]["armas"]
		nc.manejo_defensas = r["stats"]["manejo"]
		nc.pos = r["pos"]
		chars.append(nc)
		_deposit_t[nc.id] = DEPOSIT_EVERY
		alert.emit("%s se unió a la comunidad" % nc.char_name, 0)
		sfx.emit("recruit")
	_finish_order(c)

# -------------------------------------------------------- defensas y mundo

func _update_defenses(dt: float) -> void:
	for i in _turrets.keys():
		var d: Dictionary = grid.defs[grid.piece[i]]
		var cd: float = maxf(_turrets[i] - dt, 0.0)
		_turrets[i] = cd
		if cd > 0.0:
			continue
		var op_id := -1
		if d.get("requiere_operador", false):
			op_id = int(grid.operators.get(i, -1))
			if op_id < 0 or op_id >= chars.size() or not chars[op_id].alive:
				continue
		var ammo_cost := int(d.get("consumo_municion", 0))
		var ammo_key := str(d.get("tipo_municion", "balas_pistola"))
		if ammo_cost > 0 and reserve.get(ammo_key, 0) < ammo_cost:
			continue
		var cell := grid.cell_of(i)
		var p := Vector2(cell) + Vector2(0.5, 0.5)
		var reach := float(d["alcance"])
		var u := _nearest_visible_zombie(p, reach)
		var best_d2 := INF
		if u >= 0:
			var zi0 := swarm.index_of(u)
			if zi0 >= 0:
				best_d2 = p.distance_squared_to(swarm.pos[zi0])
		var hnpc := _nearest_visible_hostile_npc(p, reach)
		var shoot_npc := false
		if not hnpc.is_empty():
			var nd2 := p.distance_squared_to(hnpc["pos"])
			if nd2 < best_d2:
				shoot_npc = true
				best_d2 = nd2
		if u >= 0 or shoot_npc:
			if ammo_cost > 0:
				reserve[ammo_key] -= ammo_cost
			var dmg := float(d["danio"])
			if d.get("requiere_operador", false):
				dmg *= operator_multiplier(chars[op_id])
			var tkind := "turret" if not d.get("requiere_operador", false) else "rifle"
			if shoot_npc:
				var np: Vector2 = hnpc["pos"]
				shot.emit(p, np, true)
				shot_kind.emit(p, np, tkind)
				zombie_hit.emit(np, dmg)
				_damage_npc(int(hnpc["id"]), dmg, -1)
			else:
				var zi := swarm.index_of(u)
				if zi >= 0:
					var zp := swarm.pos[zi]
					shot.emit(p, zp, true)
					shot_kind.emit(p, zp, tkind)
					zombie_hit.emit(zp, dmg)
				swarm.damage_uid(u, dmg)
			_turrets[i] = 1.0 / float(d["cadencia"])
	for i in _producers.keys():
		var d: Dictionary = grid.defs[grid.piece[i]]
		_producers[i] += dt
		if _producers[i] >= d["intervalo_produccion"]:
			_producers[i] = 0.0
			for k in d["produce"]:
				reserve[k] = reserve.get(k, 0) + d["produce"][k]

func _update_survival(dt: float) -> void:
	var n := alive_chars().size()
	var hs: Dictionary = bal["hambre_sed"]
	_food_acc += n * dt / hs["consumo_comida_por_personaje_cada"]
	_water_acc += n * dt / hs["consumo_agua_por_personaje_cada"]
	while _food_acc >= 1.0:
		_food_acc -= 1.0
		reserve["comida"] = maxi(reserve.get("comida", 0) - 1, 0)
	while _water_acc >= 1.0:
		_water_acc -= 1.0
		reserve["agua"] = maxi(reserve.get("agua", 0) - 1, 0)
	var starving: bool = reserve.get("comida", 0) <= hs["umbral"] or reserve.get("agua", 0) <= hs["umbral"]
	if starving and not _starving:
		alert.emit("¡Sin comida o agua! Los personajes pierden vida", 2)
	_starving = starving
	if starving:
		for c in alive_chars():
			_hurt(c, hs["perdida_vida_por_segundo"] * dt)

## Ventaja del operador de un puesto según su manejo de defensas (tabla en data/).
func operator_multiplier(c: Character) -> float:
	var t: Dictionary = data.get("tabla_manejo", {})
	return float(t.get(str(c.manejo_defensas), 1.0))

func is_starving() -> bool:
	return _starving

func _update_containers(dt: float) -> void:
	var pause_near := bool(bal.get("exploracion", {}).get("reposicion_botin_pausa_si_hay_personajes_cerca", true))
	for cid in containers.keys():
		var c: LootContainer = containers[cid]
		if c.is_body and c.reanimate_in > 0.0:
			c.reanimate_in -= dt
			if c.reanimate_in <= 0.0:
				c.reanimate_in = -1.0
				swarm.add("corredor", _walkable_spawn_pos(c.pos), ZombieSwarm.Mode.MAP, c.pos, 6.0)
				alert.emit("¡El cuerpo de %s se reanimó!" % c.body_name, 2)
			continue
		if c.restock_in < 0.0:
			continue
		if pause_near:
			var near := false
			for ch in chars:
				if ch.alive and ch.pos.distance_to(c.pos) < 15.0:
					near = true
					break
			if near:
				continue
		c.restock_in -= dt
		if c.restock_in <= 0.0:
			c.restock_in = -1.0
			var lug: Dictionary = data["lugares"]
			for l in lug["lugares"]:
				if l["id"] == c.lugar:
					Loot.roll(c, l, lug, data["equipo"], rng, c.zone_tier)

func _update_resource_nodes(dt: float) -> void:
	var pause_near := bool(bal.get("exploracion", {}).get("reposicion_botin_pausa_si_hay_personajes_cerca", true))
	for nid in resource_nodes:
		var node: Dictionary = resource_nodes[nid]
		if float(node.get("respawn_in", -1.0)) <= 0.0:
			continue
		if pause_near:
			var near := false
			for ch in chars:
				if ch.alive and ch.pos.distance_to(node["pos"]) < 15.0:
					near = true
					break
			if near:
				continue
		node["respawn_in"] = float(node["respawn_in"]) - dt
		if float(node["respawn_in"]) <= 0.0:
			node["respawn_in"] = -1.0
			node["amount"] = int(node["max_amount"])

func _mark_circle(cx: int, cy: int, r: float) -> void:
	var ri := int(ceil(r))
	var w := grid.width
	for y in range(maxi(cy - ri, 0), mini(cy + ri + 1, grid.height)):
		for x in range(maxi(cx - ri, 0), mini(cx + ri + 1, w)):
			var dx := x - cx
			var dy := y - cy
			if dx * dx + dy * dy <= r * r:
				visible[y * w + x] = 1

func _update_fog() -> void:
	visible.fill(0)
	var vr := float(bal["exploracion"]["vision_personaje"])
	if is_night():
		vr *= float(bal.get("ciclo_dia", {}).get("vision_noche_factor", 0.62))
	for c in chars:
		if c.alive:
			var cc := cell_of(c.pos)
			_mark_circle(cc.x, cc.y, vr)
	_mark_circle(grid.central.x, grid.central.y, BASE_VISION)
	for s in sites:
		if s["founded"]:
			var sc := world_cell(s["pos"])
			_mark_circle(sc.x, sc.y, 10.0)
	for li in _lights:
		var lc := grid.cell_of(li)
		var r := float(grid.defs[grid.piece[li]].get("radio_luz", 10.0))
		_mark_circle(lc.x, lc.y, r)
	var exp_n := 0
	for i in visible.size():
		if visible[i] == 1:
			explored[i] = 1
		exp_n += explored[i]
	_explored_count = exp_n
	fog_version += 1
	_explored_count_ver = fog_version
