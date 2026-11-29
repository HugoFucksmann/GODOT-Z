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
const DEPOSIT_EVERY := WorldCharOrders.DEPOSIT_EVERY
const FIELD_MIN_INTERVAL := 0.2
const FIELD_GOAL_INTERVAL := 0.5      # el recálculo cuesta ~40 ms: solo si hay oleada y los personajes cambiaron de celda
const FOLLOW_DIST := WorldCharOrders.FOLLOW_DIST
const STAMINA_SPRINT_DRAIN := WorldCharOrders.STAMINA_SPRINT_DRAIN
const STAMINA_REGEN := WorldCharOrders.STAMINA_REGEN
const DODGE_COST := WorldCharOrders.DODGE_COST
const DODGE_DUR := WorldCharOrders.DODGE_DUR
const DODGE_CD := WorldCharOrders.DODGE_CD
const DODGE_SPEED_MUL := WorldCharOrders.DODGE_SPEED_MUL
const SPRINT_SPEED_MUL := WorldCharOrders.SPRINT_SPEED_MUL
const MAX_FATIGUE := WorldCharOrders.MAX_FATIGUE
const FATIGUE_SPRINT_GAIN := WorldCharOrders.FATIGUE_SPRINT_GAIN
const FATIGUE_DODGE_GAIN := WorldCharOrders.FATIGUE_DODGE_GAIN
const FATIGUE_BASE_REC := WorldCharOrders.FATIGUE_BASE_REC
const FATIGUE_IDLE_REC := WorldCharOrders.FATIGUE_IDLE_REC
const ENCUMBRANCE_THRESHOLD := 0.80
const TRANSFER_DIST := 5.0

var data: Dictionary
var bal: Dictionary
var grid: Grid
var field := CostField.new()
var outpost_fields: Array[CostField] = []
var swarm: ZombieSwarm
var nav := AStarGrid2D.new()
var chars: Array[Character] = []
var containers: Dictionary = {}               # id -> LootContainer
var resource_nodes: Dictionary = {}           # id -> {"id","kind","pos","amount","max_amount","respawn_in"}
var buildings: Array = []                     # {"rect": Rect2i, "lugar": String, "facing": int}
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

const NODE_RESPAWN_TIME := WorldCharOrders.NODE_RESPAWN_TIME
const NODE_GATHER_TIME := WorldCharOrders.NODE_GATHER_TIME

var _tick_n := 0
var _next_container_id := 1
var _next_node_id := 1
var _next_npc_id := 1
var _break_ref: float
var _factor_romper: float
var _ring_radius: float
var _since_field := 0.0
var _field_goals := PackedInt32Array()      # celdas objetivo con las que se calculó el campo
var _outpost_goals := PackedInt32Array()
var _turrets: Dictionary = {}                 # idx -> cooldown
var _turret_no_ammo: Dictionary = {}          # idx -> bool (aviso emitido sin munición)
var _producers: Dictionary = {}               # idx -> tiempo acumulado
var _lights: Array[int] = []                  # idx de focos iluminando de noche
var _food_acc := 0.0
var _water_acc := 0.0
var _starving := false
var _progress_version := -1
var _progress_cache := 0.0
var _explored_count := 0
var _explored_count_ver := -1
var _visible_cells := PackedInt32Array()
var _fog_sig := ""
var _fog_incremental_ver := -1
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
	grid.cell_changed.connect(_on_cell_changed)
	grid.piece_destroyed.connect(_on_piece_destroyed)
	grid.defs["puesto"] = {"id": "puesto", "nombre": "Puesto avanzado", "vida": bal["bases"]["puesto"]["vida"], "bloquea": true, "bloquea_balas": true, "altura_visual": 3.3, "valor_progreso": 0}
	var si := 0
	for s in mapa.get("sitios_puesto", []):
		sites.append({"id": si, "nombre": s["nombre"], "pos": Vector2(s["pos"][0], s["pos"][1]) + Vector2(0.5, 0.5), "founded": false})
		si += 1
	swarm = ZombieSwarm.new(data["zombies"], seed_value)
	swarm.init_spatial(map_w, map_h)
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
	_turret_no_ammo.erase(i)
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
	return not swarm.any_in_radius(site["pos"], SITE_CLEAR_RADIUS)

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
	WorldMapGen.build_start_base(self)

func _rasterize_rivers_and_bridges() -> void:
	WorldMapGen.rasterize_rivers_and_bridges(self)

func _mark_building_walls(rect: Rect2i, facing: int = 0) -> void:
	WorldMapGen.mark_building_walls(self, rect, facing)

func _build_map() -> void:
	WorldMapGen.build_map(self)

func _build_map_corridors() -> Array:
	return WorldMapGen.build_map_corridors(self)

func ensure_resource_nodes() -> void:
	WorldMapGen.ensure_resource_nodes(self)

func _spawn_resource_nodes(corridors: Array, occupied: Array[Rect2i]) -> void:
	WorldMapGen.spawn_resource_nodes(self, corridors, occupied)

func _build_communities() -> void:
	WorldCommunities.build_communities(self)

func _spawn_npc(comm_idx: int, p: Vector2, home_p: Vector2, faction: String, is_raider: bool) -> int:
	return WorldCommunities.spawn_npc(self, comm_idx, p, home_p, faction, is_raider)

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

func is_operating(c: Character) -> bool:
	return c != null and c.alive and c.order.get("type", "") == "operate" and grid.operators.get(int(c.order.get("i", -1)), -1) == c.id

func cell_visible(cell: Vector2i) -> bool:
	if not grid.in_bounds(cell.x, cell.y):
		return false
	return visible[cell.y * grid.width + cell.x] == 1

## Radio de luz (tiles) de una pieza según `radio_luz` en piezas.json; 0 si no ilumina.
func piece_light_radius(piece_id: String) -> float:
	if not grid.defs.has(piece_id):
		return 0.0
	return float(grid.defs[piece_id].get("radio_luz", 0.0))

func cell_explored(cell: Vector2i) -> bool:
	if not grid.in_bounds(cell.x, cell.y):
		return false
	return explored[cell.y * grid.width + cell.x] == 1

func recount_explored() -> void:
	var n := 0
	for v in explored:
		n += v
	_explored_count = n
	_explored_count_ver = fog_version

func explored_percent() -> float:
	if explored.is_empty():
		return 0.0
	if _explored_count_ver != fog_version:
		recount_explored()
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
	return grid.has_piece_with_flag("desbloquea_craft_municion")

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
	return WorldCombat.weapon_stats(self, c)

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

func defense_out_of_ammo(idx: int) -> bool:
	if idx < 0 or idx >= grid.piece.size():
		return false
	var pid := grid.piece[idx]
	if pid == "" or not grid.defs.has(pid):
		return false
	var d: Dictionary = grid.defs[pid]
	var ammo_cost := int(d.get("consumo_municion", 0))
	if ammo_cost <= 0:
		return false
	var ammo_key := str(d.get("tipo_municion", "balas_pistola"))
	return int(reserve.get(ammo_key, 0)) < ammo_cost

# ---------------------------------------------------------------- comandos

func _evict_operator(c: Character) -> void:
	WorldCharOrders.evict_operator(self, c)

func _assign(c: Character, order: Dictionary, queue: bool = false) -> void:
	WorldCharOrders.assign(self, c, order, queue)

func _finish_order(c: Character) -> void:
	WorldCharOrders.finish_order(self, c)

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

func cmd_loot(cids: Array, container_id: int, queue: bool = false) -> String:
	if not containers.has(container_id):
		return "invalido"
	var cont: LootContainer = containers[container_id]
	if cont.is_empty():
		return "contenedor_vacio"
	var assigned := false
	for id_v in cids:
		var id := int(id_v)
		if id >= 0 and id < chars.size() and chars[id].alive:
			_assign(chars[id], {"type": "loot", "cid": container_id}, queue)
			assigned = true
	return "" if assigned else "sin_personaje"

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
func cmd_build(cids: Array, cell: Vector2i, piece_id: String, queue: bool = false, rot: int = 0) -> String:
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
		grid.place(cell, piece_id, rot)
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
	grid.start_blueprint(cell, piece_id, rot)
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
	var target := _next_damaged_idx(true)
	if target < 0:
		if _next_damaged_idx(false) >= 0:
			return "sin_materiales"
		return "sin_danios"
	cmd_repair(cids, grid.cell_of(target), true)
	return ""

func _next_damaged_idx(only_affordable: bool = false) -> int:
	return WorldCharOrders.next_damaged_idx(self, only_affordable)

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
	# El operador sale de la torre antes de quitarla: después el tile ya no es sólido y no se lo desalojaría.
	if grid.operators.has(i):
		for c in chars:
			if c.alive and c.order["type"] == "operate" and int(c.order.get("i", -1)) == i:
				_evict_operator(c)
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
			var old_w := float(items[c.weapon]["def"].get("peso", 0.0)) if (c.weapon != "" and items.has(c.weapon)) else 0.0
			var new_w := float(it["def"].get("peso", 0.0))
			if new_w > old_w and carried_weight(c) - old_w + new_w > capacity(c) + 0.001:
				return "sin_capacidad"
			old = c.weapon
			c.weapon = item_id
		"armadura":
			var old_w := float(items[c.armor]["def"].get("peso", 0.0)) if (c.armor != "" and items.has(c.armor)) else 0.0
			var new_w := float(it["def"].get("peso", 0.0))
			if new_w > old_w and carried_weight(c) - old_w + new_w > capacity(c) + 0.001:
				return "sin_capacidad"
			old = c.armor
			c.armor = item_id
		"mochila":
			var base_cap := float(bal["comunidad"]["capacidad_base"])
			var new_bonus := float(it["def"].get("bonus_capacidad", 0.0))
			if carried_weight(c) > base_cap + new_bonus + 0.001:
				return "sin_capacidad"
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
			if c.pack != "":
				var base_cap := float(bal["comunidad"]["capacidad_base"])
				if carried_weight(c) > base_cap + 0.001:
					return "sin_capacidad"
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

func can_transfer(from_id: int, to_id: int) -> String:
	if from_id == to_id or from_id < 0 or from_id >= chars.size() or to_id < 0 or to_id >= chars.size():
		return "no_disponible"
	var fc := chars[from_id]
	var tc := chars[to_id]
	if not fc.alive or not tc.alive:
		return "no_disponible"
	if fc.pos.distance_to(tc.pos) > TRANSFER_DIST:
		return "muy_lejos_pj"
	return ""

func cmd_transfer_cargo(from_id: int, to_id: int, key: String, amount: int = 1) -> String:
	var err := can_transfer(from_id, to_id)
	if err != "":
		return err
	if amount <= 0:
		return "no_disponible"
	var fc := chars[from_id]
	var tc := chars[to_id]
	var free_w := maxf(capacity(tc) - carried_weight(tc), 0.0)
	if fc.loot.has(key):
		var pr: Dictionary = data["equipo"]["peso_recursos"]
		var unit_w := maxf(float(pr.get(key, 0.2)), 0.001)
		var avail := int(fc.loot[key])
		var fit := int(floor((free_w + 0.0001) / unit_w))
		var n := mini(mini(avail, amount), fit)
		if n <= 0:
			return "sin_capacidad"
		fc.loot[key] = avail - n
		if fc.loot[key] <= 0:
			fc.loot.erase(key)
		tc.loot[key] = tc.loot.get(key, 0) + n
		sfx.emit("loot")
		return ""
	if fc.ammo.has(key):
		var unit_w := maxf(float(ammo_weight.get(key, 0.1)), 0.001)
		var avail := int(fc.ammo[key])
		var fit := int(floor((free_w + 0.0001) / unit_w))
		var n := mini(mini(avail, amount), fit)
		if n <= 0:
			return "sin_capacidad"
		fc.ammo[key] = avail - n
		if fc.ammo[key] <= 0:
			fc.ammo.erase(key)
		tc.ammo[key] = tc.ammo.get(key, 0) + n
		sfx.emit("loot")
		return ""
	return "no_disponible"

func cmd_transfer_gear(from_id: int, to_id: int, slot: String) -> String:
	var err := can_transfer(from_id, to_id)
	if err != "":
		return err
	if not (slot in ["arma", "armadura", "mochila"]):
		return "no_disponible"
	var fc := chars[from_id]
	var tc := chars[to_id]
	var from_item := ""
	var to_item := ""
	match slot:
		"arma":
			from_item = fc.weapon
			to_item = tc.weapon
		"armadura":
			from_item = fc.armor
			to_item = tc.armor
		"mochila":
			from_item = fc.pack
			to_item = tc.pack
	if from_item == "":
		return "vacio"
	if not items.has(from_item) or (to_item != "" and not items.has(to_item)):
		return "no_disponible"
	if slot == "arma":
		if not tc.dominated.has(items[from_item]["def"]["tipo"]):
			return "no_domina"
		if to_item != "" and not fc.dominated.has(items[to_item]["def"]["tipo"]):
			return "no_domina"
		fc.weapon = to_item
		tc.weapon = from_item
	elif slot == "armadura":
		var w_from := float(items[from_item]["def"].get("peso", 0.0))
		var w_to := float(items[to_item]["def"].get("peso", 0.0)) if to_item != "" else 0.0
		if w_from > w_to and carried_weight(tc) + (w_from - w_to) > capacity(tc) + 0.001:
			return "sin_capacidad"
		if w_to > w_from and carried_weight(fc) + (w_to - w_from) > capacity(fc) + 0.001:
			return "sin_capacidad"
		fc.armor = to_item
		tc.armor = from_item
	else:
		var base_cap := float(bal["comunidad"]["capacidad_base"])
		var b_from := float(items[from_item]["def"].get("bonus_capacidad", 0.0))
		var b_to := float(items[to_item]["def"].get("bonus_capacidad", 0.0)) if to_item != "" else 0.0
		if carried_weight(fc) > base_cap + b_to + 0.001 or carried_weight(tc) > base_cap + b_from + 0.001:
			return "sin_capacidad"
		fc.pack = to_item
		tc.pack = from_item
	if slot == "arma":
		# Verificar capacidad tras cambio de peso de arma
		var w_from := float(items[from_item]["def"].get("peso", 0.0))
		var w_to := float(items[to_item]["def"].get("peso", 0.0)) if to_item != "" else 0.0
		if (w_from > w_to and carried_weight(tc) > capacity(tc) + 0.001) or (w_to > w_from and carried_weight(fc) > capacity(fc) + 0.001):
			fc.weapon = from_item
			tc.weapon = to_item
			return "sin_capacidad"
	sfx.emit("click")
	return ""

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

func _reset_deposit_timer(cid: int) -> void:
	_deposit_t[cid] = DEPOSIT_EVERY

func _char_near_community(comm: Dictionary) -> bool:
	return WorldCommunities.char_near_community(self, comm)

func cmd_trade(comm_idx: int, offer_idx: int) -> String:
	return WorldCommunities.cmd_trade(self, comm_idx, offer_idx)

func cmd_gift_community(comm_idx: int) -> String:
	return WorldCommunities.cmd_gift_community(self, comm_idx)

func cmd_recruit_community(comm_idx: int) -> String:
	return WorldCommunities.cmd_recruit_community(self, comm_idx)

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
		_update_fog(true)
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
		calive.append(1 if (c.alive and not is_operating(c)) else 0)
	var npos := PackedVector2Array()
	var nalive := PackedByteArray()
	for npc in npcs:
		npos.append(npc["pos"])
		var npc_vis := bool(npc["alive"]) and cell_visible(cell_of(npc["pos"]))
		nalive.append(1 if npc_vis else 0)
	swarm.step(tick_dt, grid, field, central_pos(), cpos, calive, npos, nalive, outpost_fields)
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
	var outposts_needed := maxi(grid.bases.size() - 1, 0)
	var field_stale := (field.version != grid.version or outpost_fields.size() != outposts_needed) and _since_field >= FIELD_MIN_INTERVAL
	var field_breach := grid.field_dirty and _since_field >= 1.5
	var field_goal_moved := _since_field >= FIELD_GOAL_INTERVAL and _has_wave_zombies() and (_field_goal_cells() != _field_goals or (outposts_needed > 0 and _outpost_goal_cells() != _outpost_goals))
	if field_stale or field_breach or field_goal_moved:
		_recompute_field()
	if _tick_n % FOG_EVERY == 0:
		_update_fog()
	if not is_over and alive_chars().is_empty():
		_end("Murieron todos los personajes")

func _prune_dead_raiders() -> void:
	WorldCommunities.prune_dead_raiders(self)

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

## Celdas (índices globales) de los personajes vivos que están dentro de la ventana del campo.
## Las oleadas persiguen a los personajes, no a la base.
func _field_goal_cells() -> PackedInt32Array:
	var out := PackedInt32Array()
	for c in chars:
		if not c.alive:
			continue
		var cell := cell_of(c.pos)
		if field.in_window(cell.x, cell.y):
			out.append(grid.idx(cell.x, cell.y))
	return out

func _outpost_goal_cells() -> PackedInt32Array:
	var out := PackedInt32Array()
	for c in chars:
		if not c.alive:
			continue
		var cell := cell_of(c.pos)
		for of in outpost_fields:
			if of.in_window(cell.x, cell.y):
				out.append(grid.idx(cell.x, cell.y))
				break
	return out

func _has_wave_zombies() -> bool:
	for i in swarm.count:
		if swarm.mode[i] == ZombieSwarm.Mode.WAVE:
			return true
	return false

func _recompute_field() -> void:
	_field_goals = _field_goal_cells()
	field.recompute(grid, _break_ref, _factor_romper, _field_goals, false)
	var out_n := maxi(grid.bases.size() - 1, 0)
	while outpost_fields.size() > out_n:
		outpost_fields.pop_back()
	while outpost_fields.size() < out_n:
		outpost_fields.append(CostField.new())
	var cf_margin := int(bal["mundo"].get("margen_campo_costos", 6))
	for bi in range(1, grid.bases.size()):
		var b: Dictionary = grid.bases[bi]
		var bcell: Vector2i = b["cell"]
		var bhalf := int(ceil(float(b["radius"]))) + cf_margin + 16
		var of: CostField = outpost_fields[bi - 1]
		var exp_ox := maxi(bcell.x - bhalf, 0)
		var exp_oy := maxi(bcell.y - bhalf, 0)
		var exp_w := mini(bcell.x + bhalf, grid.width - 1) - exp_ox + 1
		var exp_h := mini(bcell.y + bhalf, grid.height - 1) - exp_oy + 1
		if of.ox != exp_ox or of.oy != exp_oy or of.size_w != exp_w or of.size_h != exp_h:
			of.setup_at(grid, bcell, bhalf)
		var ogoals := PackedInt32Array()
		for c in chars:
			if not c.alive:
				continue
			var cell := cell_of(c.pos)
			if of.in_window(cell.x, cell.y):
				ogoals.append(grid.idx(cell.x, cell.y))
		of.recompute(grid, _break_ref, _factor_romper, ogoals, false)
	_outpost_goals = _outpost_goal_cells() if out_n > 0 else PackedInt32Array()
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
	var avail_keys: Array[String] = []
	var avail_costs: Array[float] = []
	var avail_weights: Array[float] = []
	for k in weights:
		var wt := float(weights[k])
		if wt > 0.0 and costs.has(k):
			avail_keys.append(str(k))
			avail_costs.append(float(costs[k]))
			avail_weights.append(wt)
	var avail_n := avail_keys.size()
	while n < 400:
		var tot_w := 0.0
		var last_valid := -1
		for ak in avail_n:
			if avail_costs[ak] <= budget:
				tot_w += avail_weights[ak]
				last_valid = ak
		if tot_w <= 0.0 or last_valid < 0:
			break
		var r := rng.randf() * tot_w
		var chosen := last_valid
		for ak in avail_n:
			if avail_costs[ak] <= budget:
				r -= avail_weights[ak]
				if r <= 0.0:
					chosen = ak
					break
		budget -= avail_costs[chosen]
		spawn_sector(avail_keys[chosen], 1, next_wave_angle, 0.72)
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
	return WorldMapGen.walkable_spawn_pos(self, p)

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
	WorldCharOrders.hurt(self, c, amount)

func _kill(c: Character) -> void:
	WorldCharOrders.kill(self, c)

# ------------------------------------------------------------ comunidades IA y NPCs

func _update_communities(dt: float) -> void:
	WorldCommunities.update_communities(self, dt)

func _move_npc_toward(npc: Dictionary, goal: Vector2, speed: float, dt: float) -> void:
	WorldCommunities.move_npc_toward(self, npc, goal, speed, dt)

func _sync_comm_hp(comm: Dictionary) -> void:
	WorldCommunities.sync_comm_hp(self, comm)

func _damage_npc_by_zombie(npc: Dictionary, amount: float) -> void:
	WorldCommunities.damage_npc_by_zombie(self, npc, amount)

func _damage_npc(npc_id: int, amount: float, attacker_cid: int = -1) -> void:
	WorldCommunities.damage_npc(self, npc_id, amount, attacker_cid)

func _check_community_defeated(comm: Dictionary) -> void:
	WorldCommunities.check_community_defeated(self, comm)

# ------------------------------------------------------------ personajes

func set_manual_control(cid: int, move_dir: Vector2, sprint: bool = false) -> void:
	manual_control_id = cid
	manual_move_dir = move_dir
	manual_sprint = sprint

func cmd_dodge(cid: int, dir: Vector2) -> String:
	return WorldCharOrders.cmd_dodge(self, cid, dir)

func _update_char(c: Character, dt: float) -> void:
	WorldCharOrders.update_char(self, c, dt)

func _step_manual(c: Character, delta: Vector2) -> void:
	WorldCharOrders.step_manual(self, c, delta)

func in_deposit_zone(p: Vector2) -> bool:
	if p.distance_to(central_pos()) <= bal["bases"]["central"]["radio_deposito"]:
		return true
	for s in sites:
		if s["founded"] and p.distance_to(s["pos"]) <= bal["bases"]["puesto"]["radio_deposito"]:
			return true
	return false

func _deposit(c: Character) -> void:
	WorldCharOrders.deposit(self, c)

func _plan(c: Character, dest: Vector2) -> void:
	WorldCharOrders.plan(self, c, dest)

func _free_cell_near(cell: Vector2i) -> Vector2i:
	return WorldCharOrders.free_cell_near(self, cell)

## Avanza por el camino. Devuelve true al terminarlo.
func _walk(c: Character, dt: float) -> bool:
	return WorldCharOrders.walk(self, c, dt)

## Se acerca a `target` hasta quedar a `reach`. Devuelve true si ya está al alcance.
func _approach(c: Character, dt: float, target: Vector2, reach: float) -> bool:
	return WorldCharOrders.approach(self, c, dt, target, reach)

func _has_clear_walk_line(a: Vector2, b: Vector2) -> bool:
	return WorldCharOrders.has_clear_walk_line(self, a, b)

func _follow_slot_pos(c: Character, leader: Character) -> Vector2:
	return WorldCharOrders.follow_slot_pos(self, c, leader)

func _do_follow(c: Character, dt: float) -> void:
	WorldCharOrders.do_follow(self, c, dt)

func _tile_blocks_bullets(gi: int) -> bool:
	return WorldCombat.tile_blocks_bullets(self, gi)

func _has_los(a: Vector2, b: Vector2, block_pieces: bool = false, allow_end_cell: bool = false) -> bool:
	return WorldCombat.has_los(self, a, b, block_pieces, allow_end_cell)

func _first_blocking_piece(a: Vector2, b: Vector2) -> int:
	return WorldCombat.first_blocking_piece(self, a, b)

func _nearest_visible_zombie(origin: Vector2, radius: float) -> int:
	return WorldCombat.nearest_visible_zombie(self, origin, radius)

func _nearest_visible_hostile_npc(p: Vector2, radius: float) -> Dictionary:
	return WorldCombat.nearest_visible_hostile_npc(self, p, radius)

func _nearest_hostile_npc(p: Vector2, radius: float) -> Dictionary:
	return WorldCombat.nearest_hostile_npc(self, p, radius)

func _reactive_fire(c: Character, allow_retreat: bool = true) -> void:
	WorldCombat.reactive_fire(self, c, allow_retreat)

func _ray_wall_dist(origin: Vector2, dir_norm: Vector2, max_dist: float) -> float:
	return WorldCombat.ray_wall_dist(self, origin, dir_norm, max_dist)

## Disparo o ataque cuerpo a cuerpo manual apuntando hacia `aim_pos` (sin auto-disparo).
func cmd_manual_fire(cid: int, aim_pos: Vector2) -> String:
	return WorldCombat.cmd_manual_fire(self, cid, aim_pos)

func _shot_fx_kind(st: Dictionary) -> String:
	return WorldCombat.shot_fx_kind(st)

func _emit_weapon_noise(origin: Vector2, skind: String, custom_noise: float = -1.0) -> void:
	WorldCombat.emit_weapon_noise(self, origin, skind, custom_noise)

func _fire(c: Character, zombie_uid: int, st: Dictionary) -> void:
	WorldCombat.fire(self, c, zombie_uid, st)

func _fire_npc(c: Character, npc: Dictionary, st: Dictionary) -> void:
	WorldCombat.fire_npc(self, c, npc, st)

func _do_attack_move(c: Character, dt: float) -> void:
	WorldCharOrders.do_attack_move(self, c, dt)

func _do_attack(c: Character, dt: float) -> void:
	WorldCharOrders.do_attack(self, c, dt)

func _do_attack_npc(c: Character, dt: float) -> void:
	WorldCharOrders.do_attack_npc(self, c, dt)

func _do_loot(c: Character, dt: float) -> void:
	WorldCharOrders.do_loot(self, c, dt)

func _take_from(c: Character, cont: LootContainer) -> void:
	WorldCharOrders.take_from(self, c, cont)

func _free_cell_for_zombie(cell: Vector2i) -> Vector2i:
	return WorldCharOrders.free_cell_for_zombie(self, cell)

func _evict_blocked_units(cell: Vector2i) -> void:
	WorldCharOrders.evict_blocked_units(self, cell)

func _do_gather(c: Character, dt: float) -> void:
	WorldCharOrders.do_gather(self, c, dt)

func _do_build(c: Character, dt: float) -> void:
	WorldCharOrders.do_build(self, c, dt)

func _do_upgrade(c: Character, dt: float) -> void:
	WorldCharOrders.do_upgrade(self, c, dt)

func _repair_mat_and_units(pid: String) -> Array:
	return WorldCharOrders.repair_mat_and_units(self, pid)

func _do_repair(c: Character, dt: float) -> void:
	WorldCharOrders.do_repair(self, c, dt)

func _do_operate(c: Character, dt: float) -> void:
	WorldCharOrders.do_operate(self, c, dt)

func _do_found(c: Character, dt: float) -> void:
	WorldCharOrders.do_found(self, c, dt)

func _do_recruit(c: Character, dt: float) -> void:
	WorldCharOrders.do_recruit(self, c, dt)

# -------------------------------------------------------- defensas y mundo

func _update_defenses(dt: float) -> void:
	WorldCombat.update_defenses(self, dt)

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
				if c.is_empty():
					containers.erase(cid)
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
	var r2 := r * r
	var w := grid.width
	var h := grid.height
	var y0 := maxi(cy - ri, 0)
	var y1 := mini(cy + ri + 1, h)
	var x0 := maxi(cx - ri, 0)
	var x1 := mini(cx + ri + 1, w)
	for y in range(y0, y1):
		var dy := y - cy
		var row_off := y * w
		var dy2 := dy * dy
		for x in range(x0, x1):
			var dx := x - cx
			if dx * dx + dy2 <= r2:
				var gi := row_off + x
				if visible[gi] == 0:
					visible[gi] = 1
					_visible_cells.append(gi)
					if explored[gi] == 0:
						explored[gi] = 1
						_explored_count += 1

func _update_fog(force: bool = false) -> void:
	var vr := float(bal["exploracion"]["vision_personaje"])
	var night := is_night()
	if night:
		vr *= float(bal.get("ciclo_dia", {}).get("vision_noche_factor", 0.62))
	var sig_parts := PackedStringArray()
	sig_parts.append("1" if night else "0")
	var char_cells: Array[Vector2i] = []
	var char_radii: Array[float] = []
	for c in chars:
		if c.alive:
			var cc := cell_of(c.pos)
			var char_vr := vr
			if is_operating(c):
				var ti := int(c.order.get("i", -1))
				if ti >= 0 and ti < grid.piece.size() and grid.piece[ti] != "":
					char_vr = maxf(vr, float(grid.defs.get(grid.piece[ti], {}).get("alcance", 0.0)) + 2.0)
			char_cells.append(cc)
			char_radii.append(char_vr)
			sig_parts.append("%d:%d:%.1f" % [cc.x, cc.y, char_vr])
	var f_bits := 0
	for s_i in sites.size():
		if sites[s_i]["founded"]:
			f_bits |= (1 << s_i)
	sig_parts.append(str(f_bits))
	if night:
		for li in _lights:
			sig_parts.append(str(li))
	var sig := "|".join(sig_parts)
	if not force and sig == _fog_sig and _fog_incremental_ver == fog_version:
		return
	_fog_sig = sig
	if _fog_incremental_ver == fog_version and not _visible_cells.is_empty():
		for vi in _visible_cells:
			visible[vi] = 0
	else:
		visible.fill(0)
	_visible_cells.clear()
	for k in char_cells.size():
		var cc := char_cells[k]
		_mark_circle(cc.x, cc.y, char_radii[k])
	_mark_circle(grid.central.x, grid.central.y, BASE_VISION)
	for s in sites:
		if s["founded"]:
			var sc := world_cell(s["pos"])
			_mark_circle(sc.x, sc.y, 10.0)
	if night:
		for li in _lights:
			var lc := grid.cell_of(li)
			var r := float(grid.defs[grid.piece[li]].get("radio_luz", 10.0))
			_mark_circle(lc.x, lc.y, r)
	fog_version += 1
	_fog_incremental_ver = fog_version
	_explored_count_ver = fog_version
