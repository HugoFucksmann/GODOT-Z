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

const BASE_VISION := 14.0
const SITE_CLEAR_RADIUS := 9.0
const FOG_EVERY := 6
const DEPOSIT_EVERY := 2.0
const FIELD_MIN_INTERVAL := 0.2

var data: Dictionary
var bal: Dictionary
var grid: Grid
var field := CostField.new()
var swarm: ZombieSwarm
var nav := AStarGrid2D.new()
var chars: Array[Character] = []
var containers: Dictionary = {}               # id -> LootContainer
var buildings: Array = []                     # {"rect": Rect2i, "lugar": String}
var recruits: Array = []                      # {"id","pos","stats","taken"}
var sites: Array = []                         # {"id","nombre","pos","founded"}: sitios fundables (decisión 54)
var seed_value := 1
var reserve: Dictionary = {}                  # recursos y stock de munición
var inventory: Array = []                     # equipo sin usar (ids)
var items: Dictionary = {}                    # id -> {"kind","def"}
var ammo_weight: Dictionary = {}
var explored := PackedByteArray()
var visible := PackedByteArray()
var fog_version := 0

var game_time := 0.0
var tick_dt := 1.0 / 30.0
var wave_n := 0
var next_wave_t := 0.0
var next_wave_angle := 0.0
var wave_warned := false
var last_wave_size := 0
var is_over := false
var over_reason := ""
var rng := RandomNumberGenerator.new()

var _tick_n := 0
var _next_container_id := 1
var _break_ref: float
var _factor_romper: float
var _ring_radius: float
var _since_field := 0.0
var _turrets: Dictionary = {}                 # idx -> cooldown
var _producers: Dictionary = {}               # idx -> tiempo acumulado
var _food_acc := 0.0
var _water_acc := 0.0
var _starving := false
var _progress_version := -1
var _progress_cache := 0.0
var _deposit_t: Dictionary = {}               # id personaje -> segundos desde el último depósito

func _init(game_data: Dictionary, seed_arg: int = 1, with_map: bool = true, with_start_base: bool = true) -> void:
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
	_break_ref = bal["zombies"]["danio_referencia_romper"]
	_factor_romper = bal["zombies"]["factor_romper"]
	_ring_radius = bal["oleadas"]["radio_anillo"]
	field.setup(grid, mundo["margen_campo_costos"])
	explored.resize(grid.width * grid.height)
	visible.resize(grid.width * grid.height)
	_setup_items()
	_setup_nav()
	reserve = bal["reserva_inicial"].duplicate()
	next_wave_t = bal["oleadas"]["primera"]
	next_wave_angle = rng.randf() * TAU
	_spawn_initial_chars()
	if with_start_base:
		_build_start_base()
	if with_map:
		_build_map()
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

func _on_cell_changed(i: int) -> void:
	nav.set_point_solid(grid.cell_of(i), not grid.walkable_for_characters(i))
	var id := grid.piece[i]
	_turrets.erase(i)
	_producers.erase(i)
	if id != "":
		var d: Dictionary = grid.defs[id]
		if d.has("danio") and d.has("alcance"):
			_turrets[i] = 0.0
		if d.has("produce"):
			_producers[i] = 0.0

func _on_piece_destroyed(cell: Vector2i, id: String) -> void:
	var idx := grid.idx(cell.x, cell.y)
	for c in chars:
		if c.alive and c.order["type"] == "operate" and c.order.get("i", -1) == idx:
			c.set_order({"type": "idle"})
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
	return Vector2i(int(p.x), int(p.y))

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
	var k := 0
	for d in data["personajes"]["iniciales"]:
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

func _build_map() -> void:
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
	for pt in mapa["puntos"]:
		var poi: Dictionary = poi_defs[pt["tipo"]]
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
					var nc := rng.randi_range(ldef["contenedores"][0], ldef["contenedores"][1])
					var used := {}
					for _c in nc:
						var cell := Vector2i(rng.randi_range(rect.position.x, rect.end.x - 1), rng.randi_range(rect.position.y, rect.end.y - 1))
						if used.has(cell):
							continue
						used[cell] = true
						var cont := LootContainer.new()
						cont.id = _next_container_id
						_next_container_id += 1
						cont.pos = Vector2(cell) + Vector2(0.5, 0.5)
						cont.lugar = lugar_id
						Loot.roll(cont, ldef, lug, data["equipo"], rng)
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
			var roll := rng.randf()
			var t := "caminante"
			if pt["tipo"] in ["base_militar", "puesto_control"]:
				t = "bruto" if roll < 0.16 else ("corredor" if roll < 0.42 else "caminante")
			elif pt["tipo"] == "ciudad_grande":
				t = "bruto" if roll < 0.05 else ("corredor" if roll < 0.25 else "caminante")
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

# ---------------------------------------------------------------- consultas

func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x), 0, grid.width - 1), clampi(int(p.y), 0, grid.height - 1))

func central_pos() -> Vector2:
	return Vector2(grid.central) + Vector2(0.5, 0.5)

func alive_chars() -> Array[Character]:
	var out: Array[Character] = []
	for c in chars:
		if c.alive:
			out.append(c)
	return out

func cell_visible(cell: Vector2i) -> bool:
	return visible[cell.y * grid.width + cell.x] == 1

func cell_explored(cell: Vector2i) -> bool:
	return explored[cell.y * grid.width + cell.x] == 1

func explored_percent() -> float:
	var n := 0
	for v in explored:
		n += v
	return 100.0 * n / float(explored.size())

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

func armor_reduction(c: Character) -> float:
	if c.armor == "":
		return 0.0
	return minf(items[c.armor]["def"]["reduccion_danio"], data["equipo"]["tope_reduccion_danio"])

func weapon_stats(c: Character) -> Dictionary:
	if c.weapon != "":
		var d: Dictionary = items[c.weapon]["def"]
		if not d.has("municion") or c.ammo.get(d["municion"], 0) > 0:
			return {
				"danio": d["danio"], "alcance": d["alcance"], "cadencia": d["cadencia"],
				"municion": d.get("municion", ""), "perdigones": int(d.get("perdigones", 1)),
				"dispersion": float(d.get("dispersion", 0.0)), "empuje": float(d.get("empuje", 0.0)),
			}
	var b: Dictionary = data["equipo"]["ataque_basico"]
	return {"danio": b["danio"], "alcance": b["alcance"], "cadencia": b["cadencia"], "municion": "", "perdigones": 1, "dispersion": 0.0, "empuje": 0.0}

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

# ---------------------------------------------------------------- comandos

func _assign(c: Character, order: Dictionary) -> void:
	for k in grid.operators.keys():
		if grid.operators[k] == c.id:
			grid.operators.erase(k)
	c.set_order(order)

func cmd_move(cids: Array, dest: Vector2) -> void:
	var n := cids.size()
	for k in n:
		var c := chars[cids[k]]
		if not c.alive:
			continue
		var off := Vector2.ZERO
		if n > 1:
			var a := TAU * k / n
			off = Vector2(cos(a), sin(a)) * 0.9
		_assign(c, {"type": "move"})
		_plan(c, dest + off)

func cmd_attack_move(cids: Array, dest: Vector2) -> void:
	var n := cids.size()
	for k in n:
		var c := chars[cids[k]]
		if not c.alive:
			continue
		var off := Vector2.ZERO
		if n > 1:
			var a := TAU * k / n
			off = Vector2(cos(a), sin(a)) * 0.9
		_assign(c, {"type": "attack_move", "dest": dest + off})
		_plan(c, dest + off)

func cmd_attack(cids: Array, zombie_uid: int) -> void:
	for id in cids:
		if chars[id].alive:
			_assign(chars[id], {"type": "attack", "uid": zombie_uid})

func cmd_hold(cids: Array) -> void:
	for id in cids:
		var c := chars[id]
		if not c.alive:
			continue
		if c.order["type"] == "operate":
			var free_c := _free_cell_near(cell_of(c.pos))
			c.pos = Vector2(free_c) + Vector2(0.5, 0.5)
		_assign(c, {"type": "hold"})

func cmd_loot(cids: Array, container_id: int) -> void:
	if not containers.has(container_id):
		return
	for id in cids:
		if chars[id].alive:
			_assign(chars[id], {"type": "loot", "cid": container_id})

func cmd_recruit(cids: Array, recruit_id: int) -> String:
	if cids.is_empty():
		return "sin_personaje"
	var r: Dictionary = recruits[recruit_id]
	if r["taken"]:
		return "ya_reclutado"
	_assign(chars[cids[0]], {"type": "recruit", "rid": recruit_id})
	return ""

## Devuelve "" si salió bien o el motivo.
func cmd_build(cids: Array, cell: Vector2i, piece_id: String) -> String:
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
		piece_built.emit(cell, piece_id)
		sfx.emit("build")
		return ""
	var builders: Array[Character] = []
	for id in cids:
		if chars[id].alive:
			builders.append(chars[id])
	if builders.is_empty():
		return "sin_personaje"
	_pay(d["costo"])
	grid.start_blueprint(cell, piece_id)
	for c in builders:
		_assign(c, {"type": "build", "i": grid.idx(cell.x, cell.y)})
	return ""

func cmd_help_build(cids: Array, cell: Vector2i) -> void:
	var i := grid.idx(cell.x, cell.y)
	if not grid.blueprints.has(i):
		return
	for id in cids:
		if chars[id].alive:
			_assign(chars[id], {"type": "build", "i": i})

func cmd_upgrade(cids: Array, cell: Vector2i) -> String:
	var err := grid.can_upgrade(cell)
	if err != "":
		return err
	var i := grid.idx(cell.x, cell.y)
	var pid := grid.piece[i]
	var cost := upgrade_cost(pid)
	if not can_afford(cost):
		return "sin_materiales"
	var builders: Array[Character] = []
	for id in cids:
		if chars[id].alive:
			builders.append(chars[id])
	if builders.is_empty():
		return "sin_personaje"
	_pay(cost)
	grid.start_upgrade(cell)
	for c in builders:
		_assign(c, {"type": "upgrade", "i": i})
	return ""

func cmd_help_upgrade(cids: Array, cell: Vector2i) -> void:
	var i := grid.idx(cell.x, cell.y)
	if not grid.upgrades.has(i):
		return
	for id in cids:
		if chars[id].alive:
			_assign(chars[id], {"type": "upgrade", "i": i})

func cmd_repair(cids: Array, cell: Vector2i, chain: bool = false) -> void:
	var i := grid.idx(cell.x, cell.y)
	if grid.piece[i] == "":
		return
	for id in cids:
		if chars[id].alive:
			_assign(chars[id], {"type": "repair", "i": i, "chain": chain})

func cmd_repair_damaged(cids: Array) -> String:
	var any_alive := false
	for id in cids:
		if chars[id].alive:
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
	var i := grid.idx(cell.x, cell.y)
	var id := grid.piece[i]
	if id == "" or not grid.defs[id].get("requiere_operador", false):
		return "no_es_de_puesto"
	if grid.operators.has(i) and grid.operators[i] != cid and chars[grid.operators[i]].alive:
		return "ocupado"
	if chars[cid].alive:
		_assign(chars[cid], {"type": "operate", "i": i})
	return ""

## Fundar un puesto avanzado: el sitio debe estar limpio de zombies y se pagan materiales al llegar.
func cmd_found(cids: Array, site_id: int) -> String:
	if cids.is_empty():
		return "sin_personaje"
	var s: Dictionary = sites[site_id]
	if s["founded"]:
		return "ya_fundado"
	if founded_count() >= bal["bases"]["puesto"]["max_puestos"]:
		return "limite_puestos"
	if not can_afford(next_outpost_cost()):
		return "sin_materiales"
	if not chars[cids[0]].alive:
		return "muerto"
	_assign(chars[cids[0]], {"type": "found", "site": site_id})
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
		var ratio := clampf(grid.hp[i] / grid.max_hp(pid), 0.0, 1.0)
		var cost: Dictionary = grid.defs[pid].get("costo", {})
		for k in cost:
			var amt := int(floor(float(cost[k]) * 0.5 * ratio))
			if amt > 0:
				refund[k] = amt
		if grid.upgrades.has(i):
			var ucost := upgrade_cost(pid)
			for k in ucost:
				refund[k] = refund.get(k, 0) + int(ucost[k])
	if not grid.remove(cell):
		return false
	for k in refund:
		reserve[k] = reserve.get(k, 0) + refund[k]
	sfx.emit("build")
	return true

func cmd_heal(cid: int) -> String:
	var c := chars[cid]
	if not c.alive:
		return "muerto"
	if reserve.get("medicina", 0) < 1:
		return "sin_medicina"
	if c.hp >= c.max_hp:
		return "vida_completa"
	reserve["medicina"] -= 1
	c.hp = minf(c.hp + bal["medicina"]["curacion"], c.max_hp)
	sfx.emit("heal")
	return ""

func cmd_equip(cid: int, item_id: String) -> String:
	var c := chars[cid]
	if not c.alive or not inventory.has(item_id):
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

func _pay(cost: Dictionary) -> void:
	for k in cost:
		reserve[k] -= cost[k]

# ---------------------------------------------------------------- simulación

func tick() -> void:
	if is_over:
		return
	_tick_n += 1
	game_time += tick_dt
	_update_fury()
	_update_waves()
	for c in chars:
		if c.alive:
			_update_char(c, tick_dt)
	_update_defenses(tick_dt)
	var cpos := PackedVector2Array()
	var calive := PackedByteArray()
	for c in chars:
		cpos.append(c.pos)
		var in_tower: bool = c.alive and c.order["type"] == "operate" and grid.operators.get(c.order.get("i", -1), -1) == c.id
		calive.append(1 if (c.alive and not in_tower) else 0)
	swarm.step(tick_dt, grid, field, central_pos(), cpos, calive)
	if not swarm.trap_log.is_empty():
		for tp in swarm.trap_log:
			trap_triggered.emit(tp)
		swarm.trap_log.clear()
	for k in chars.size():
		if swarm.char_dmg[k] > 0.0 and chars[k].alive:
			_hurt(chars[k], swarm.char_dmg[k] * (1.0 - armor_reduction(chars[k])))
	_update_survival(tick_dt)
	_update_containers(tick_dt)
	_since_field += tick_dt
	if field.version != grid.version and _since_field >= FIELD_MIN_INTERVAL:
		_recompute_field()
	if _tick_n % FOG_EVERY == 0:
		_update_fog()
	if not is_over and alive_chars().is_empty():
		_end("Murieron todos los personajes")

func _recompute_field() -> void:
	field.recompute(grid, _break_ref, _factor_romper)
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
	swarm.mult_speed = [sw["o"][0], sw["m"][0]]
	swarm.mult_dmg = [sw["o"][1], sw["m"][1]]

func _update_waves() -> void:
	var cd := next_wave_t - game_time
	if not wave_warned and cd <= warning_time():
		wave_warned = true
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
	while n < 400:
		var allowed := {}
		for k in weights:
			if weights[k] > 0 and costs[k] <= budget:
				allowed[k] = weights[k]
		if allowed.is_empty():
			break
		var t := Loot.pick_weighted(allowed, rng)
		budget -= costs[t]
		spawn_sector(t, 1, next_wave_angle, 0.72)
		n += 1
	wave_n += 1
	last_wave_size = n
	next_wave_t += ol["intervalo_base"]
	next_wave_angle = rng.randf() * TAU
	wave_warned = false
	sfx.emit("wave")
	wave_started.emit(wave_n, n)
	alert.emit("¡Llegó la oleada %d desde el %s! (%d zombies)" % [wave_n, dir_name, n], 2)

## Aparecen `n` zombies de oleada en un sector angular alrededor de la central.
func spawn_sector(type_id: String, n: int, center_angle: float, half_arc: float = 0.72) -> void:
	var c := central_pos()
	for _i in n:
		var a := center_angle + rng.randf_range(-half_arc, half_arc)
		var r := _ring_radius + rng.randf_range(-2.0, 2.0)
		var p := c + Vector2(cos(a), sin(a)) * r
		p.x = clampf(p.x, 0.5, grid.width - 0.5)
		p.y = clampf(p.y, 0.5, grid.height - 0.5)
		swarm.add(type_id, p, ZombieSwarm.Mode.WAVE)

## Aparecen `n` zombies de oleada en el anillo alrededor de la central (decisión 51).
func spawn_ring(type_id: String, n: int) -> void:
	spawn_sector(type_id, n, 0.0, PI)

func _hurt(c: Character, amount: float) -> void:
	c.hp -= amount
	if game_time - c.last_hit_t > 6.0 and c.alive:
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

# ------------------------------------------------------------ personajes

func _update_char(c: Character, dt: float) -> void:
	c.cooldown = maxf(c.cooldown - dt, 0.0)
	c.repath_t -= dt
	var o := c.order
	match o["type"]:
		"idle":
			_reactive_fire(c, true)
		"hold":
			_reactive_fire(c, false)
		"move":
			if _walk(c, dt):
				c.set_order({"type": "idle"})
		"attack_move":
			_do_attack_move(c, dt)
		"attack":
			_do_attack(c, dt)
		"loot":
			_do_loot(c, dt)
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
	# Depósito y reabastecimiento al estar en la zona de la central o de un puesto (decisiones 39, 53 y 55).
	if in_deposit_zone(c.pos):
		_deposit_t[c.id] = _deposit_t.get(c.id, DEPOSIT_EVERY) + dt
		if _deposit_t[c.id] >= DEPOSIT_EVERY:
			_deposit_t[c.id] = 0.0
			_deposit(c)
	else:
		_deposit_t[c.id] = DEPOSIT_EVERY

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
	for r in range(1, 6):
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
	var step: float = bal["jugador"]["velocidad"] * dt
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

func _reactive_fire(c: Character, allow_retreat: bool = true) -> void:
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
				_assign(c, {"type": "move"})
				_plan(c, c.pos + away * jp["retroceso_distancia"])
				return
	if c.cooldown > 0.0:
		return
	var u := swarm.nearest_uid(c.pos, st["alcance"] + 0.3)
	if u >= 0:
		_fire(c, u, st)

func _fire(c: Character, zombie_uid: int, st: Dictionary) -> void:
	var zi := swarm.index_of(zombie_uid)
	if zi < 0:
		return
	var zp := swarm.pos[zi]
	c.cooldown = 1.0 / st["cadencia"]
	if st["municion"] != "":
		c.ammo[st["municion"]] -= 1
		if c.ammo[st["municion"]] <= 0:
			c.ammo.erase(st["municion"])
			alert.emit("%s se quedó sin munición" % c.char_name, 1)
	var dir := zp - c.pos
	var pellets: int = st.get("perdigones", 1)
	var kb: float = st.get("empuje", 0.0)
	var skind := "melee"
	if st["alcance"] > 1.6:
		var mtype: String = st["municion"]
		skind = "shotgun" if pellets > 1 else ("rifle" if mtype == "balas_rifle" else ("bow" if mtype == "flechas" else "pistol"))
	if pellets > 1:
		var hits := swarm.uids_in_cone(c.pos, dir, st["alcance"] + 0.5, st.get("dispersion", 0.55), pellets)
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

func _do_attack_move(c: Character, dt: float) -> void:
	var st := weapon_stats(c)
	var u := swarm.nearest_uid(c.pos, st["alcance"] + 0.3)
	if u >= 0:
		if c.cooldown <= 0.0:
			_fire(c, u, st)
		return
	var dest: Vector2 = c.order["dest"]
	if c.repath_t <= 0.0 or c.path_i >= c.path.size():
		if c.pos.distance_to(dest) <= 0.45:
			c.set_order({"type": "idle"})
			return
		_plan(c, dest)
		c.repath_t = 0.6
	if _walk(c, dt) and c.pos.distance_to(dest) <= 0.5:
		c.set_order({"type": "idle"})

func _do_attack(c: Character, dt: float) -> void:
	var zi := swarm.index_of(c.order["uid"])
	if zi < 0:
		c.set_order({"type": "idle"})
		return
	var zp := swarm.pos[zi]
	var st := weapon_stats(c)
	if c.pos.distance_to(zp) <= st["alcance"] + 0.3:
		c.path = PackedVector2Array()
		c.path_i = 0
		if c.cooldown <= 0.0:
			_fire(c, c.order["uid"], st)
	else:
		_approach(c, dt, zp, st["alcance"])

func _do_loot(c: Character, dt: float) -> void:
	var cid: int = c.order["cid"]
	if not containers.has(cid):
		c.set_order({"type": "idle"})
		return
	var cont: LootContainer = containers[cid]
	if not _approach(c, dt, cont.pos, bal["jugador"]["alcance_saqueo"]):
		return
	c.work += dt
	if c.work < bal["jugador"]["tiempo_saqueo"]:
		return
	_take_from(c, cont)
	c.set_order({"type": "idle"})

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
		if cont.is_body:
			containers.erase(cont.id)
		else:
			for l in data["lugares"]["lugares"]:
				if l["id"] == cont.lugar:
					cont.restock_in = l["reposicion"]

func _do_build(c: Character, dt: float) -> void:
	var i: int = c.order["i"]
	if not grid.blueprints.has(i):
		c.set_order({"type": "idle"})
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
		piece_built.emit(bcell, bpid)
		c.set_order({"type": "idle"})

func _do_upgrade(c: Character, dt: float) -> void:
	var i: int = c.order["i"]
	if not grid.upgrades.has(i) or grid.piece[i] == "":
		c.set_order({"type": "idle"})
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
		piece_built.emit(cell, next_id)
		c.set_order({"type": "idle"})

func _do_repair(c: Character, dt: float) -> void:
	var i: int = c.order["i"]
	var id := grid.piece[i]
	if id == "" or grid.hp[i] >= grid.max_hp(id):
		if c.order.get("chain", false):
			var next := _next_damaged_idx()
			if next >= 0:
				c.set_order({"type": "repair", "i": next, "chain": true})
				return
		c.set_order({"type": "idle"})
		return
	var cell := grid.cell_of(i)
	if not _approach(c, dt, Vector2(cell) + Vector2(0.5, 0.5), bal["construccion"]["alcance_personaje"] - 0.2):
		return
	var amount := minf(bal["jugador"]["reparar_hp_por_segundo"] * dt, grid.max_hp(id) - grid.hp[i])
	var mats: float = grid.defs[id].get("costo", {}).get("materiales", 1)
	c.repair_acc += amount / grid.max_hp(id) * mats
	while c.repair_acc >= 1.0:
		if reserve.get("materiales", 0) < 1:
			alert.emit("Sin materiales para reparar", 1)
			c.set_order({"type": "idle"})
			return
		reserve["materiales"] -= 1
		c.repair_acc -= 1.0
	grid.repair(i, amount)

func _do_operate(c: Character, dt: float) -> void:
	var i: int = c.order["i"]
	if grid.piece[i] == "":
		c.set_order({"type": "idle"})
		return
	var cell := grid.cell_of(i)
	var tower_center := Vector2(cell) + Vector2(0.5, 0.5)
	if grid.operators.get(i, -1) == c.id:
		c.pos = tower_center
		return
	if _approach(c, dt, tower_center, 1.5):
		grid.operators[i] = c.id
		c.pos = tower_center

func _do_found(c: Character, dt: float) -> void:
	var s: Dictionary = sites[c.order["site"]]
	if s["founded"]:
		c.set_order({"type": "idle"})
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
		grid.add_base(cell, bal["bases"]["puesto"]["radio_construccion"])
		s["founded"] = true
		alert.emit("Fundaste el puesto avanzado: %s" % s["nombre"], 0)
		sfx.emit("recruit")
	c.set_order({"type": "idle"})

func _do_recruit(c: Character, dt: float) -> void:
	var r: Dictionary = recruits[c.order["rid"]]
	if r["taken"]:
		c.set_order({"type": "idle"})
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
	c.set_order({"type": "idle"})

# -------------------------------------------------------- defensas y mundo

func _update_defenses(dt: float) -> void:
	for i in _turrets.keys():
		var d: Dictionary = grid.defs[grid.piece[i]]
		var cd: float = maxf(_turrets[i] - dt, 0.0)
		_turrets[i] = cd
		if cd > 0.0:
			continue
		if d.get("requiere_operador", false):
			if not grid.operators.has(i) or not chars[grid.operators[i]].alive:
				continue
		var cell := grid.cell_of(i)
		var p := Vector2(cell) + Vector2(0.5, 0.5)
		var u := swarm.nearest_uid(p, d["alcance"])
		if u >= 0:
			var zi := swarm.index_of(u)
			var dmg: float = d["danio"]
			if d.get("requiere_operador", false):
				dmg *= operator_multiplier(chars[grid.operators[i]])
			if zi >= 0:
				var zp := swarm.pos[zi]
				var tkind := "turret" if not d.get("requiere_operador", false) else "rifle"
				shot.emit(p, zp, true)
				shot_kind.emit(p, zp, tkind)
				zombie_hit.emit(zp, dmg)
			swarm.damage_uid(u, dmg)
			_turrets[i] = 1.0 / d["cadencia"]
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
	for cid in containers:
		var c: LootContainer = containers[cid]
		if c.restock_in < 0.0:
			continue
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
					Loot.roll(c, l, lug, data["equipo"], rng)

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
	var vr: float = bal["exploracion"]["vision_personaje"]
	for c in chars:
		if c.alive:
			var cc := cell_of(c.pos)
			_mark_circle(cc.x, cc.y, vr)
	_mark_circle(grid.central.x, grid.central.y, BASE_VISION)
	for s in sites:
		if s["founded"]:
			var sc := world_cell(s["pos"])
			_mark_circle(sc.x, sc.y, 10.0)
	for i in visible.size():
		if visible[i] == 1:
			explored[i] = 1
	fog_version += 1
