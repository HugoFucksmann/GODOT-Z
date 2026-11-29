class_name ZombieSwarm
extends RefCounted
## Todos los zombies en arrays paralelos (barato con miles). Posiciones en unidades de tile.
## Dos orígenes (modos): oleada (persiguen a los personajes por el campo de costos, rompiendo
## lo que bloquea; NO atacan la base) y mapa (vagan en su
## zona, detectan personajes, los persiguen y pierden el interés). Colisión entre zombies con
## un hash espacial.

enum Mode { WAVE, MAP }

const RADIUS := 0.3
const MIN_DIST := RADIUS * 2.0
const ATTACK_REACH := 0.95      # distancia al centro de una pieza desde la que se puede golpear
const ATTACK_CHAR := 0.9        # distancia a un personaje desde la que se lo puede golpear
const PUSH := 0.5               # fracción del solapamiento que se corrige por tick
const WANDER_SPEED := 0.35

var count := 0
var pos := PackedVector2Array()
var hp := PackedFloat32Array()
var kind := PackedInt32Array()
var mode := PackedInt32Array()
var state := PackedInt32Array()          # 0 = reposo/vagar, 1 = persiguiendo
var uid := PackedInt32Array()
var cooldown := PackedFloat32Array()
var speed_mul := PackedFloat32Array()    # ±15 % para que no avancen en bloque
var home := PackedVector2Array()
var zone_r := PackedFloat32Array()
var wander_t := PackedFloat32Array()
var wander_goal := PackedVector2Array()
var slow_t := PackedFloat32Array()
var slow_mul := PackedFloat32Array()
var alert_pos := PackedVector2Array()
var alert_t := PackedFloat32Array()

var engage_radius_wave := 2.0            # un zombie de oleada ataca personajes a esta distancia
var mult_speed := [1.0, 1.0]             # por modo (furia + noche)
var mult_dmg := [1.0, 1.0]
var char_dmg := PackedFloat32Array()     # daño acumulado este tick por personaje
var npc_dmg := PackedFloat32Array()      # daño acumulado este tick por NPC de comunidad
var kills := 0
var death_log: Array[Vector2] = []       # posiciones de muertes recientes (la vista las consume)
var boss_death_log: Array[Vector2] = []  # posiciones de jefes caídos (para soltar botín especial)
var trap_log: Array[Vector2] = []        # posiciones de trampas activadas este tick
var trap_kills := 0
var _next_uid := 1

# Cache por tipo, en el orden de zombies.json.
var type_ids: Array[String] = []
var _speed := PackedFloat32Array()
var _dmg_struct := PackedFloat32Array()
var _dmg_char := PackedFloat32Array()
var _interval := PackedFloat32Array()
var _max_hp := PackedFloat32Array()
var _detect := PackedFloat32Array()
var _scale := PackedFloat32Array()
var _is_boss := PackedByteArray()

# Índice O(1) uid -> índice en arrays paralelos y hash espacial disperso por tile.
var _uid_to_idx: Dictionary = {}
var _sp_w := 0
var _sp_h := 0
var _cell_head := PackedInt32Array()
var _used_cells: Array[int] = []
var _zcap := 0
var _zcell := PackedInt32Array()
var _zprev := PackedInt32Array()
var _znext := PackedInt32Array()
var _disp := PackedVector2Array()
var _rng := RandomNumberGenerator.new()

func _init(types: Array, seed_value: int = 12345) -> void:
	_rng.seed = seed_value
	for t in types:
		type_ids.append(t["id"])
		_speed.append(t["velocidad"])
		_dmg_struct.append(t["danio_estructuras"])
		_dmg_char.append(t["danio"])
		_interval.append(t["intervalo_ataque"])
		_max_hp.append(t["vida"])
		_detect.append(t["radio_deteccion"])
		_scale.append(float(t.get("escala", 1.0)))
		_is_boss.append(1 if t.get("es_jefe", false) else 0)

func init_spatial(w: int, h: int) -> void:
	if w <= 0 or h <= 0:
		return
	if _sp_w != w or _sp_h != h or _cell_head.size() != w * h:
		_sp_w = w
		_sp_h = h
		_cell_head.resize(w * h)
		_cell_head.fill(-1)
		_used_cells.clear()
		_rebuild_spatial(w, h)

func _ensure_zcap(need: int) -> void:
	if need <= _zcap:
		return
	var new_cap := maxi(need, maxi(_zcap * 2, 64))
	_zcap = new_cap
	_zcell.resize(new_cap)
	_zprev.resize(new_cap)
	_znext.resize(new_cap)
	_disp.resize(new_cap)

func _spatial_link(i: int, c: int) -> void:
	var first := _cell_head[c]
	if first < 0:
		_used_cells.append(c)
	else:
		_zprev[first] = i
	_zprev[i] = -1
	_znext[i] = first
	_cell_head[c] = i
	_zcell[i] = c

func _spatial_unlink(i: int) -> void:
	var c := _zcell[i]
	if c < 0:
		return
	var pv := _zprev[i]
	var nx := _znext[i]
	if pv >= 0:
		_znext[pv] = nx
	else:
		_cell_head[c] = nx
	if nx >= 0:
		_zprev[nx] = pv
	_zcell[i] = -1

func _rebuild_spatial(w: int, h: int) -> void:
	if _sp_w != w or _sp_h != h or _cell_head.size() != w * h:
		_sp_w = w
		_sp_h = h
		_cell_head.resize(w * h)
		_cell_head.fill(-1)
		_used_cells.clear()
	else:
		for c in _used_cells:
			_cell_head[c] = -1
		_used_cells.clear()
	_ensure_zcap(count)
	for i in count:
		var p := pos[i]
		var cx := clampi(int(p.x), 0, w - 1)
		var cy := clampi(int(p.y), 0, h - 1)
		_spatial_link(i, cy * w + cx)

func rebuild_index() -> void:
	_uid_to_idx.clear()
	for i in count:
		_uid_to_idx[uid[i]] = i
	if _sp_w > 0 and _sp_h > 0:
		_rebuild_spatial(_sp_w, _sp_h)

func add(type_id: String, p: Vector2, m: int = Mode.WAVE, home_pos: Vector2 = Vector2.ZERO, zone: float = 0.0) -> int:
	var k := type_ids.find(type_id)
	assert(k >= 0, "tipo de zombie desconocido: %s" % type_id)
	var new_uid := _next_uid
	var idx := count
	pos.append(p)
	hp.append(_max_hp[k])
	kind.append(k)
	mode.append(m)
	state.append(0)
	uid.append(new_uid)
	cooldown.append(0.0)
	speed_mul.append(_rng.randf_range(0.85, 1.15))
	home.append(home_pos if m == Mode.MAP else p)
	zone_r.append(zone)
	wander_t.append(_rng.randf() * 4.0)
	wander_goal.append(p)
	slow_t.append(0.0)
	slow_mul.append(1.0)
	alert_pos.append(p)
	alert_t.append(0.0)
	_uid_to_idx[new_uid] = idx
	count += 1
	_next_uid += 1
	if _sp_w > 0 and _sp_h > 0:
		_ensure_zcap(count)
		var cx := clampi(int(p.x), 0, _sp_w - 1)
		var cy := clampi(int(p.y), 0, _sp_h - 1)
		_spatial_link(idx, cy * _sp_w + cx)
	return new_uid

func clear() -> void:
	for a in [pos, home, wander_goal, alert_pos]:
		a.clear()
	for a in [hp, cooldown, speed_mul, zone_r, wander_t, slow_t, slow_mul, alert_t]:
		a.clear()
	for a in [kind, mode, state, uid]:
		a.clear()
	death_log.clear()
	boss_death_log.clear()
	trap_log.clear()
	_uid_to_idx.clear()
	for c in _used_cells:
		_cell_head[c] = -1
	_used_cells.clear()
	count = 0

func index_of(zombie_uid: int) -> int:
	return int(_uid_to_idx.get(zombie_uid, -1))

func type_id_of(i: int) -> String:
	return type_ids[kind[i]]

func max_hp_of(i: int) -> float:
	return _max_hp[kind[i]]

func scale_of(i: int) -> float:
	return _scale[kind[i]]

func is_boss(i: int) -> bool:
	return _is_boss[kind[i]] == 1

func _remove(i: int) -> void:
	var last := count - 1
	_uid_to_idx.erase(uid[i])
	if _sp_w > 0:
		_spatial_unlink(i)
	if i != last:
		var moved_uid := uid[last]
		_uid_to_idx[moved_uid] = i
		pos[i] = pos[last]
		home[i] = home[last]
		wander_goal[i] = wander_goal[last]
		hp[i] = hp[last]
		cooldown[i] = cooldown[last]
		speed_mul[i] = speed_mul[last]
		zone_r[i] = zone_r[last]
		wander_t[i] = wander_t[last]
		slow_t[i] = slow_t[last]
		slow_mul[i] = slow_mul[last]
		alert_pos[i] = alert_pos[last]
		alert_t[i] = alert_t[last]
		kind[i] = kind[last]
		mode[i] = mode[last]
		state[i] = state[last]
		uid[i] = moved_uid
		if _sp_w > 0:
			var lc := _zcell[last]
			var lpv := _zprev[last]
			var lnx := _znext[last]
			_zcell[i] = lc
			_zprev[i] = lpv
			_znext[i] = lnx
			if lpv >= 0:
				_znext[lpv] = i
			elif lc >= 0:
				_cell_head[lc] = i
			if lnx >= 0:
				_zprev[lnx] = i
			_zcell[last] = -1
	pos.resize(last)
	home.resize(last)
	wander_goal.resize(last)
	hp.resize(last)
	cooldown.resize(last)
	speed_mul.resize(last)
	zone_r.resize(last)
	wander_t.resize(last)
	slow_t.resize(last)
	slow_mul.resize(last)
	alert_pos.resize(last)
	alert_t.resize(last)
	kind.resize(last)
	mode.resize(last)
	state.resize(last)
	uid.resize(last)
	count = last

## Daño a un zombie por uid. Devuelve true si murió (y lo elimina).
func damage_uid(zombie_uid: int, amount: float) -> bool:
	var i: int = int(_uid_to_idx.get(zombie_uid, -1))
	if i < 0:
		return true
	hp[i] -= amount
	if hp[i] <= 0.0:
		_log_death(pos[i], _is_boss[kind[i]] == 1)
		_remove(i)
		kills += 1
		return true
	return false

func _log_death(p: Vector2, boss: bool = false) -> void:
	death_log.append(p)
	if death_log.size() > 512:
		death_log = death_log.slice(death_log.size() - 256)
	if boss:
		boss_death_log.append(p)

## true si hay algún zombie vivo dentro de `radius` alrededor de `p`.
func any_in_radius(p: Vector2, radius: float) -> bool:
	var r2 := radius * radius
	if _sp_w > 0 and _sp_h > 0:
		var x0 := clampi(int(floor(p.x - radius)), 0, _sp_w - 1)
		var x1 := clampi(int(floor(p.x + radius)), 0, _sp_w - 1)
		var y0 := clampi(int(floor(p.y - radius)), 0, _sp_h - 1)
		var y1 := clampi(int(floor(p.y + radius)), 0, _sp_h - 1)
		for cy in range(y0, y1 + 1):
			var row := cy * _sp_w
			for cx in range(x0, x1 + 1):
				var zi := _cell_head[row + cx]
				while zi >= 0:
					if (pos[zi] - p).length_squared() < r2:
						return true
					zi = _znext[zi]
		return false
	for i in count:
		if (pos[i] - p).length_squared() < r2:
			return true
	return false

## Reubica todos los zombies en `cell` hacia `dest` manteniendo consistencia espacial.
func evict_cell(cell: Vector2i, dest: Vector2) -> void:
	if _sp_w <= 0 or _sp_h <= 0:
		for zi in count:
			if clampi(int(pos[zi].x), 0, 100000) == cell.x and clampi(int(pos[zi].y), 0, 100000) == cell.y:
				pos[zi] = dest
		return
	var cx := clampi(cell.x, 0, _sp_w - 1)
	var cy := clampi(cell.y, 0, _sp_h - 1)
	var c := cy * _sp_w + cx
	var dcx := clampi(int(dest.x), 0, _sp_w - 1)
	var dcy := clampi(int(dest.y), 0, _sp_h - 1)
	var dc := dcy * _sp_w + dcx
	var zi := _cell_head[c]
	while zi >= 0:
		var nxt := _znext[zi]
		pos[zi] = dest
		if dc != c:
			_spatial_unlink(zi)
			_spatial_link(zi, dc)
		zi = nxt

## Zombie vivo más cercano a `p` dentro de `radius`: devuelve su uid o -1.
func nearest_uid(p: Vector2, radius: float) -> int:
	var best := -1
	var bd := radius * radius
	if _sp_w > 0 and _sp_h > 0:
		var x0 := clampi(int(floor(p.x - radius)), 0, _sp_w - 1)
		var x1 := clampi(int(floor(p.x + radius)), 0, _sp_w - 1)
		var y0 := clampi(int(floor(p.y - radius)), 0, _sp_h - 1)
		var y1 := clampi(int(floor(p.y + radius)), 0, _sp_h - 1)
		for cy in range(y0, y1 + 1):
			var row := cy * _sp_w
			for cx in range(x0, x1 + 1):
				var i := _cell_head[row + cx]
				while i >= 0:
					var d2 := (pos[i] - p).length_squared()
					if d2 < bd:
						bd = d2
						best = uid[i]
					i = _znext[i]
		return best
	for i in count:
		var d2 := (pos[i] - p).length_squared()
		if d2 < bd:
			bd = d2
			best = uid[i]
	return best

## Alerta a los zombies del mapa dentro de `radius` hacia el origen del ruido (disparos, carreras).
func emit_noise(origin: Vector2, radius: float) -> void:
	if radius <= 0.0:
		return
	var r2 := radius * radius
	if _sp_w > 0 and _sp_h > 0:
		var x0 := clampi(int(floor(origin.x - radius)), 0, _sp_w - 1)
		var x1 := clampi(int(floor(origin.x + radius)), 0, _sp_w - 1)
		var y0 := clampi(int(floor(origin.y - radius)), 0, _sp_h - 1)
		var y1 := clampi(int(floor(origin.y + radius)), 0, _sp_h - 1)
		for cy in range(y0, y1 + 1):
			var row := cy * _sp_w
			for cx in range(x0, x1 + 1):
				var i := _cell_head[row + cx]
				while i >= 0:
					if mode[i] == Mode.MAP and (pos[i] - origin).length_squared() <= r2:
						state[i] = 1
						alert_pos[i] = origin
						alert_t[i] = 6.5
					i = _znext[i]
		return
	for i in count:
		if mode[i] != Mode.MAP:
			continue
		if (pos[i] - origin).length_squared() <= r2:
			state[i] = 1
			alert_pos[i] = origin
			alert_t[i] = 6.5

## Empuja un zombie hacia atrás si existe y sigue vivo.
func knockback_uid(zombie_uid: int, dir: Vector2, dist: float, grid: Grid) -> void:
	var i: int = int(_uid_to_idx.get(zombie_uid, -1))
	if i < 0 or dist <= 0.0:
		return
	var d := dir.normalized()
	if d == Vector2.ZERO:
		return
	var np := pos[i] + d * dist
	np.x = clampf(np.x, 0.2, grid.width - 0.2)
	np.y = clampf(np.y, 0.2, grid.height - 0.2)
	var nx := clampi(int(np.x), 0, grid.width - 1)
	var ny := clampi(int(np.y), 0, grid.height - 1)
	var ni := ny * grid.width + nx
	if grid.blocks[ni] == 0 and not grid.is_terrain_blocked(ni):
		pos[i] = np
		if _sp_w > 0:
			var nc := clampi(ny, 0, _sp_h - 1) * _sp_w + clampi(nx, 0, _sp_w - 1)
			if nc != _zcell[i]:
				_spatial_unlink(i)
				_spatial_link(i, nc)

## Devuelve hasta `limit` uids dentro de un cono desde `origin` apuntando en `dir`.
func uids_in_cone(origin: Vector2, dir: Vector2, radius: float, half_angle_rad: float, limit: int) -> Array[int]:
	var out: Array[int] = []
	var d_norm := dir.normalized()
	if d_norm == Vector2.ZERO:
		return out
	var r2 := radius * radius
	var min_dot := cos(half_angle_rad)
	var cands: Array = []
	if _sp_w > 0 and _sp_h > 0:
		var x0 := clampi(int(floor(origin.x - radius)), 0, _sp_w - 1)
		var x1 := clampi(int(floor(origin.x + radius)), 0, _sp_w - 1)
		var y0 := clampi(int(floor(origin.y - radius)), 0, _sp_h - 1)
		var y1 := clampi(int(floor(origin.y + radius)), 0, _sp_h - 1)
		for cy in range(y0, y1 + 1):
			var row := cy * _sp_w
			for cx in range(x0, x1 + 1):
				var i := _cell_head[row + cx]
				while i >= 0:
					var v := pos[i] - origin
					var l2 := v.length_squared()
					if l2 <= r2 and l2 >= 0.0001 and (v / sqrt(l2)).dot(d_norm) >= min_dot:
						cands.append([l2, uid[i]])
					i = _znext[i]
	else:
		for i in count:
			var v := pos[i] - origin
			var l2 := v.length_squared()
			if l2 > r2 or l2 < 0.0001:
				continue
			if (v / sqrt(l2)).dot(d_norm) >= min_dot:
				cands.append([l2, uid[i]])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for k in mini(limit, cands.size()):
		out.append(cands[k][1])
	return out

func step(dt: float, grid: Grid, field: CostField, _central_pos: Vector2, cpos: PackedVector2Array, calive: PackedByteArray, npos: PackedVector2Array = PackedVector2Array(), nalive: PackedByteArray = PackedByteArray(), extra_fields: Array[CostField] = []) -> void:
	_move(dt, grid, field, _central_pos, cpos, calive, npos, nalive, extra_fields)
	_separate(grid)

func _move(dt: float, grid: Grid, field: CostField, _central_pos: Vector2, cpos: PackedVector2Array, calive: PackedByteArray, npos: PackedVector2Array = PackedVector2Array(), nalive: PackedByteArray = PackedByteArray(), extra_fields: Array[CostField] = []) -> void:
	var w := grid.width
	var h := grid.height
	var blocks := grid.blocks
	var nch := cpos.size()
	var nnp := npos.size()
	char_dmg.resize(nch)
	char_dmg.fill(0.0)
	npc_dmg.resize(nnp)
	npc_dmg.fill(0.0)
	# Compactar actores activos una sola vez por tick para evitar ramas muertas/ocultas por zombie.
	var ac_pos := PackedVector2Array()
	var ac_idx := PackedInt32Array()
	for c in nch:
		if calive[c] == 1:
			ac_pos.append(cpos[c])
			ac_idx.append(c)
	var an_pos := PackedVector2Array()
	var an_idx := PackedInt32Array()
	for n in nnp:
		if nalive[n] == 1:
			an_pos.append(npos[n])
			an_idx.append(n)
	var n_ac := ac_pos.size()
	var n_an := an_pos.size()
	var atk_char_r2 := ATTACK_CHAR * ATTACK_CHAR
	var i := 0
	while i < count:
		var p := pos[i]
		var k := kind[i]
		var m := mode[i]
		cooldown[i] = maxf(cooldown[i] - dt, 0.0)
		slow_t[i] = maxf(slow_t[i] - dt, 0.0)
		var sm := slow_mul[i] if slow_t[i] > 0.0 else 1.0
		var sp: float = _speed[k] * speed_mul[i] * dt * mult_speed[m] * sm
		var engage: float = engage_radius_wave if m == Mode.WAVE else _detect[k] * (1.6 if state[i] == 1 else 1.0)
		var tgt := -1
		var tgt_npc := -1
		var td := engage * engage
		for c in n_ac:
			var cp := ac_pos[c]
			var d2 := (cp.x - p.x) * (cp.x - p.x) + (cp.y - p.y) * (cp.y - p.y)
			if d2 < td:
				td = d2
				tgt = c
		for n in n_an:
			var np2 := an_pos[n]
			var d2 := (np2.x - p.x) * (np2.x - p.x) + (np2.y - p.y) * (np2.y - p.y)
			if d2 < td:
				td = d2
				tgt = -1
				tgt_npc = n
		if tgt >= 0:
			state[i] = 1
			alert_t[i] = 0.0
			if td <= atk_char_r2:
				if cooldown[i] <= 0.0:
					char_dmg[ac_idx[tgt]] += _dmg_char[k] * mult_dmg[m]
					cooldown[i] = _interval[k]
			elif _step_toward(i, p, ac_pos[tgt], sp, grid) < 0:
				continue
		elif tgt_npc >= 0:
			state[i] = 1
			alert_t[i] = 0.0
			if td <= atk_char_r2:
				if cooldown[i] <= 0.0:
					npc_dmg[an_idx[tgt_npc]] += _dmg_char[k] * mult_dmg[m]
					cooldown[i] = _interval[k]
			elif _step_toward(i, p, an_pos[tgt_npc], sp, grid) < 0:
				continue
		elif m == Mode.MAP:
			if alert_t[i] > 0.0:
				alert_t[i] -= dt
				state[i] = 1
				if (alert_pos[i] - p).length_squared() <= 1.44:
					alert_t[i] = 0.0
				elif _step_toward(i, p, alert_pos[i], sp * 0.9, grid) < 0:
					continue
			else:
				state[i] = 0
				wander_t[i] -= dt
				if wander_t[i] <= 0.0:
					wander_t[i] = _rng.randf_range(3.0, 8.0)
					if _rng.randf() < 0.4:
						wander_goal[i] = p
					else:
						var a := _rng.randf() * TAU
						wander_goal[i] = home[i] + Vector2(cos(a), sin(a)) * _rng.randf() * zone_r[i]
				if (wander_goal[i] - p).length_squared() > 0.09:
					if _step_toward(i, p, wander_goal[i], sp * WANDER_SPEED, grid) < 0:
						continue
		else:
			var cx := clampi(int(p.x), 0, w - 1)
			var cy := clampi(int(p.y), 0, h - 1)
			var b := field.best_neighbor(grid, cx, cy)
			if b < 0 and not extra_fields.is_empty():
				var best_od := INF
				for ef in extra_fields:
					if ef.in_window(cx, cy):
						var eb := ef.best_neighbor(grid, cx, cy)
						if eb >= 0:
							var ed := ef.distance_at(cx, cy)
							if ed < best_od:
								best_od = ed
								b = eb
			if b < 0:
				# Sin camino en el campo (personajes fuera de la ventana o sin vía): persecución
				# directa al personaje vivo más cercano. Sin personajes vivos, se quedan quietos.
				var near_c := -1
				var near_d2 := INF
				for c in n_ac:
					var cq := ac_pos[c]
					var dq := (cq.x - p.x) * (cq.x - p.x) + (cq.y - p.y) * (cq.y - p.y)
					if dq < near_d2:
						near_d2 = dq
						near_c = c
				if near_c >= 0 and near_d2 > atk_char_r2:
					if _step_toward(i, p, ac_pos[near_c], sp, grid) < 0:
						continue
				i += 1
				continue
			var target := Vector2(float(b % w) + 0.5, float(int(b / w)) + 0.5)
			var to := target - p
			var d := to.length()
			if blocks[b] == 1:
				# La pieza que tiene delante en el camino (decisión 40): se acerca y la golpea.
				if d <= ATTACK_REACH:
					if cooldown[i] <= 0.0:
						grid.damage(b, _dmg_struct[k] * mult_dmg[m])
						cooldown[i] = _interval[k]
					i += 1
					continue
				sp = minf(sp, d - ATTACK_REACH + 0.01)
			var np := target if sp >= d else p + to * (sp / d)
			np.x = clampf(np.x, 0.05, w - 0.05)
			np.y = clampf(np.y, 0.05, h - 0.05)
			pos[i] = np
			var ncell_i := clampi(int(np.y), 0, h - 1) * w + clampi(int(np.x), 0, w - 1)
			if grid.blueprints.has(ncell_i) and cooldown[i] <= 0.0:
				grid.damage_blueprint(ncell_i, _dmg_struct[k] * mult_dmg[m])
				cooldown[i] = _interval[k]
			if _trap_hit(i, k, cy * w + cx, np, w, grid):
				continue
		i += 1

func _try_slide_dir(p: Vector2, ax: float, ay: float, step_len: float, w: int, h: int, grid: Grid, out_ci: Array[int]) -> Vector2:
	var l2 := ax * ax + ay * ay
	if l2 < 0.0001:
		out_ci[0] = -1
		return p
	var inv := step_len / sqrt(l2)
	var cand := Vector2(clampf(p.x + ax * inv, 0.05, w - 0.05), clampf(p.y + ay * inv, 0.05, h - 0.05))
	var ci := clampi(int(cand.y), 0, h - 1) * w + clampi(int(cand.x), 0, w - 1)
	if grid.is_terrain_blocked(ci):
		out_ci[0] = -1
		return cand
	out_ci[0] = ci
	return cand

## Avanza hacia `goal` intentando rodear terreno bloqueado (agua/pared de edificio).
## Si el próximo tile es una pieza destructible que bloquea, la golpea.
## Devuelve 1 si avanzó, 0 si no avanzó/bloqueado, -1 si murió en una trampa.
func _step_toward(i: int, p: Vector2, goal: Vector2, sp: float, grid: Grid) -> int:
	var to := goal - p
	var d := to.length()
	if d < 0.001:
		return 0
	var dir := to / d
	var step_len := minf(sp, d)
	var np := p + dir * step_len
	var w := grid.width
	var h := grid.height
	np.x = clampf(np.x, 0.05, w - 0.05)
	np.y = clampf(np.y, 0.05, h - 0.05)
	var nx := clampi(int(np.x), 0, w - 1)
	var ny := clampi(int(np.y), 0, h - 1)
	var ni := ny * w + nx
	var old_idx := clampi(int(p.y), 0, h - 1) * w + clampi(int(p.x), 0, w - 1)
	if ni != old_idx and grid.is_terrain_blocked(ni):
		# Deslizar por eje libre o perpendicular sin asignar Arrays por zombie/tick.
		var moved := false
		var px_sign := 1.0 if (uid[i] & 1) == 0 else -1.0
		var ax0 := dir.x if absf(dir.x) >= absf(dir.y) else 0.0
		var ay0 := 0.0 if absf(dir.x) >= absf(dir.y) else dir.y
		var ax1 := 0.0 if absf(dir.x) >= absf(dir.y) else dir.x
		var ay1 := dir.y if absf(dir.x) >= absf(dir.y) else 0.0
		var ax2 := -dir.y * px_sign
		var ay2 := dir.x * px_sign
		var ax3 := -ax2
		var ay3 := -ay2
		var out_ci: Array[int] = [-1]
		var block_ci := -1
		for pass_k in 4:
			var cx_d := ax0 if pass_k == 0 else (ax1 if pass_k == 1 else (ax2 if pass_k == 2 else ax3))
			var cy_d := ay0 if pass_k == 0 else (ay1 if pass_k == 1 else (ay2 if pass_k == 2 else ay3))
			var cand := _try_slide_dir(p, cx_d, cy_d, step_len, w, h, grid, out_ci)
			var ci := out_ci[0]
			if ci >= 0:
				if grid.blocks[ci] == 0:
					np = cand
					ni = ci
					moved = true
					break
				elif block_ci < 0:
					block_ci = ci
		if not moved:
			if block_ci >= 0 and cooldown[i] <= 0.0:
				var kk := kind[i]
				grid.damage(block_ci, _dmg_struct[kk] * mult_dmg[mode[i]])
				cooldown[i] = _interval[kk]
			return 0
	if ni != old_idx and grid.blocks[ni] == 1:
		if cooldown[i] <= 0.0:
			var k := kind[i]
			grid.damage(ni, _dmg_struct[k] * mult_dmg[mode[i]])
			cooldown[i] = _interval[k]
		return 0
	pos[i] = np
	if grid.blueprints.has(ni) and cooldown[i] <= 0.0:
		var k_bp := kind[i]
		grid.damage_blueprint(ni, _dmg_struct[k_bp] * mult_dmg[mode[i]])
		cooldown[i] = _interval[k_bp]
	if _trap_hit(i, kind[i], old_idx, np, w, grid):
		return -1
	return 1

## Aplica daño y ralentización de trampa si cruzó a un tile con trampa. Devuelve true si el zombie murió.
func _trap_hit(i: int, _k: int, old_idx: int, np: Vector2, w: int, grid: Grid) -> bool:
	var ni := clampi(int(np.y), 0, grid.height - 1) * w + clampi(int(np.x), 0, w - 1)
	if ni == old_idx:
		return false
	var trap := grid.trap_damage(ni)
	var slow := grid.trap_slow(ni)
	if trap <= 0.0 and slow <= 0.0:
		return false
	if slow > 0.0:
		slow_t[i] = 2.0
		slow_mul[i] = clampf(1.0 - slow, 0.2, 1.0)
	hp[i] -= trap
	grid.damage(ni, 2.0)
	if trap_log.size() < 64:
		trap_log.append(np)
	if hp[i] <= 0.0:
		_log_death(pos[i], _is_boss[kind[i]] == 1)
		_remove(i)
		kills += 1
		trap_kills += 1
		return true
	return false

func _separate(grid: Grid) -> void:
	var w := grid.width
	var h := grid.height
	_rebuild_spatial(w, h)
	if count < 2:
		return
	var min_d2 := MIN_DIST * MIN_DIST
	for i in count:
		var p := pos[i]
		var cx := clampi(int(p.x), 0, w - 1)
		var cy := clampi(int(p.y), 0, h - 1)
		var push := Vector2.ZERO
		var ny0 := maxi(cy - 1, 0)
		var ny1 := mini(cy + 1, h - 1)
		var nx0 := maxi(cx - 1, 0)
		var nx1 := mini(cx + 1, w - 1)
		for ny in range(ny0, ny1 + 1):
			var row := ny * w
			for nx in range(nx0, nx1 + 1):
				var j := _cell_head[row + nx]
				while j >= 0:
					if j != i:
						var jp := pos[j]
						var dvx := p.x - jp.x
						var dvy := p.y - jp.y
						var d2 := dvx * dvx + dvy * dvy
						if d2 < min_d2:
							if d2 < 0.0001:
								var a := float(i) * 2.399963
								push.x += cos(a) * MIN_DIST * 0.5
								push.y += sin(a) * MIN_DIST * 0.5
							else:
								var d := sqrt(d2)
								var k := (MIN_DIST - d) / d * 0.5
								push.x += dvx * k
								push.y += dvy * k
					j = _znext[j]
		_disp[i] = push * PUSH
	var blocks := grid.blocks
	var terrain := grid.terrain
	for i in count:
		var d := _disp[i]
		if d.x == 0.0 and d.y == 0.0:
			continue
		var np := pos[i] + d
		np.x = clampf(np.x, 0.05, w - 0.05)
		np.y = clampf(np.y, 0.05, h - 0.05)
		var nx := clampi(int(np.x), 0, w - 1)
		var ny := clampi(int(np.y), 0, h - 1)
		var ni := ny * w + nx
		var oi := _zcell[i]
		# No empujar a nadie adentro de una pieza que bloquea ni de terreno bloqueado.
		var nt := terrain[ni]
		if (blocks[ni] == 0 and nt != Grid.TERRAIN_WATER and nt != Grid.TERRAIN_WALL) or blocks[oi] == 1:
			pos[i] = np
			if ni != oi:
				_spatial_unlink(i)
				_spatial_link(i, ni)
