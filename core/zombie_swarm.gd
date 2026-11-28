class_name ZombieSwarm
extends RefCounted
## Todos los zombies en arrays paralelos (barato con miles). Posiciones en unidades de tile.
## Dos orígenes (modos): oleada (van a la central por el campo de costos) y mapa (vagan en su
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

# Hash espacial (un bucket por tile).
var _cstart := PackedInt32Array()
var _cursor := PackedInt32Array()
var _sorted := PackedInt32Array()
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

func add(type_id: String, p: Vector2, m: int = Mode.WAVE, home_pos: Vector2 = Vector2.ZERO, zone: float = 0.0) -> int:
	var k := type_ids.find(type_id)
	assert(k >= 0, "tipo de zombie desconocido: %s" % type_id)
	pos.append(p)
	hp.append(_max_hp[k])
	kind.append(k)
	mode.append(m)
	state.append(0)
	uid.append(_next_uid)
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
	count += 1
	_next_uid += 1
	return _next_uid - 1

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
	count = 0

func index_of(zombie_uid: int) -> int:
	return uid.find(zombie_uid)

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
	uid[i] = uid[last]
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
	var i := uid.find(zombie_uid)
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
	if death_log.size() > 256:
		death_log.pop_front()
	if boss:
		boss_death_log.append(p)

## Zombie vivo más cercano a `p` dentro de `radius`: devuelve su uid o -1.
func nearest_uid(p: Vector2, radius: float) -> int:
	var best := -1
	var bd := radius * radius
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
	for i in count:
		if mode[i] != Mode.MAP:
			continue
		if (pos[i] - origin).length_squared() <= r2:
			state[i] = 1
			alert_pos[i] = origin
			alert_t[i] = 6.5

## Empuja un zombie hacia atrás si existe y sigue vivo.
func knockback_uid(zombie_uid: int, dir: Vector2, dist: float, grid: Grid) -> void:
	var i := uid.find(zombie_uid)
	if i < 0 or dist <= 0.0:
		return
	var d := dir.normalized()
	if d == Vector2.ZERO:
		return
	var np := pos[i] + d * dist
	np.x = clampf(np.x, 0.2, grid.width - 0.2)
	np.y = clampf(np.y, 0.2, grid.height - 0.2)
	var ni := int(np.y) * grid.width + int(np.x)
	if grid.blocks[ni] == 0 and not grid.is_terrain_blocked(ni):
		pos[i] = np

## Devuelve hasta `limit` uids dentro de un cono desde `origin` apuntando en `dir`.
func uids_in_cone(origin: Vector2, dir: Vector2, radius: float, half_angle_rad: float, limit: int) -> Array[int]:
	var out: Array[int] = []
	var d_norm := dir.normalized()
	if d_norm == Vector2.ZERO:
		return out
	var r2 := radius * radius
	var min_dot := cos(half_angle_rad)
	var cands: Array = []
	for i in count:
		var v := pos[i] - origin
		var l2 := v.length_squared()
		if l2 > r2 or l2 < 0.0001:
			continue
		if v.normalized().dot(d_norm) >= min_dot:
			cands.append([l2, uid[i]])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for k in mini(limit, cands.size()):
		out.append(cands[k][1])
	return out

func step(dt: float, grid: Grid, field: CostField, central_pos: Vector2, cpos: PackedVector2Array, calive: PackedByteArray, npos: PackedVector2Array = PackedVector2Array(), nalive: PackedByteArray = PackedByteArray()) -> void:
	_move(dt, grid, field, central_pos, cpos, calive, npos, nalive)
	_separate(grid)

func _move(dt: float, grid: Grid, field: CostField, central_pos: Vector2, cpos: PackedVector2Array, calive: PackedByteArray, npos: PackedVector2Array = PackedVector2Array(), nalive: PackedByteArray = PackedByteArray()) -> void:
	var w := grid.width
	var blocks := grid.blocks
	var nch := cpos.size()
	var nnp := npos.size()
	char_dmg.resize(nch)
	char_dmg.fill(0.0)
	npc_dmg.resize(nnp)
	npc_dmg.fill(0.0)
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
		for c in nch:
			if calive[c] == 1:
				var d2 := (cpos[c] - p).length_squared()
				if d2 < td:
					td = d2
					tgt = c
		for n in nnp:
			if nalive[n] == 1:
				var d2 := (npos[n] - p).length_squared()
				if d2 < td:
					td = d2
					tgt = -1
					tgt_npc = n
		if tgt >= 0:
			state[i] = 1
			alert_t[i] = 0.0
			if td <= ATTACK_CHAR * ATTACK_CHAR:
				if cooldown[i] <= 0.0:
					char_dmg[tgt] += _dmg_char[k] * mult_dmg[m]
					cooldown[i] = _interval[k]
			elif _step_toward(i, p, cpos[tgt], sp, grid) < 0:
				continue
		elif tgt_npc >= 0:
			state[i] = 1
			alert_t[i] = 0.0
			if td <= ATTACK_CHAR * ATTACK_CHAR:
				if cooldown[i] <= 0.0:
					npc_dmg[tgt_npc] += _dmg_char[k] * mult_dmg[m]
					cooldown[i] = _interval[k]
			elif _step_toward(i, p, npos[tgt_npc], sp, grid) < 0:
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
			var cy := clampi(int(p.y), 0, grid.height - 1)
			var b := field.best_neighbor(grid, cx, cy)
			if b < 0:
				if not field.in_window(cx, cy):
					if _step_toward(i, p, central_pos, sp, grid) < 0:
						continue
				i += 1
				continue
			var target := Vector2(b % w + 0.5, b / w + 0.5)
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
			np.y = clampf(np.y, 0.05, grid.height - 0.05)
			pos[i] = np
			var ncell_i := clampi(int(np.y), 0, grid.height - 1) * w + clampi(int(np.x), 0, w - 1)
			if grid.blueprints.has(ncell_i) and cooldown[i] <= 0.0:
				grid.damage_blueprint(ncell_i, _dmg_struct[k] * mult_dmg[m])
				cooldown[i] = _interval[k]
			if _trap_hit(i, k, cy * w + cx, np, w, grid):
				continue
		i += 1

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
		# Deslizar por eje libre o perpendicular para bordear agua o muros de edificio sin trabarse.
		var moved := false
		var cands: Array[Vector2] = []
		if absf(dir.x) >= absf(dir.y):
			cands.append(Vector2(dir.x, 0.0))
			cands.append(Vector2(0.0, dir.y))
		else:
			cands.append(Vector2(0.0, dir.y))
			cands.append(Vector2(dir.x, 0.0))
		var perp := Vector2(-dir.y, dir.x)
		if (uid[i] & 1) == 0:
			cands.append(perp)
			cands.append(-perp)
		else:
			cands.append(-perp)
			cands.append(perp)
		for alt in cands:
			if alt.length_squared() < 0.0001:
				continue
			var cand: Vector2 = p + alt.normalized() * step_len
			cand.x = clampf(cand.x, 0.05, w - 0.05)
			cand.y = clampf(cand.y, 0.05, h - 0.05)
			var cx := clampi(int(cand.x), 0, w - 1)
			var cy := clampi(int(cand.y), 0, h - 1)
			var ci := cy * w + cx
			if not grid.is_terrain_blocked(ci) and grid.blocks[ci] == 0:
				np = cand
				ni = ci
				moved = true
				break
		if not moved:
			for alt in cands:
				if alt.length_squared() < 0.0001:
					continue
				var cand: Vector2 = p + alt.normalized() * step_len
				cand.x = clampf(cand.x, 0.05, w - 0.05)
				cand.y = clampf(cand.y, 0.05, h - 0.05)
				var cx := clampi(int(cand.x), 0, w - 1)
				var cy := clampi(int(cand.y), 0, h - 1)
				var ci := cy * w + cx
				if not grid.is_terrain_blocked(ci) and grid.blocks[ci] == 1:
					if cooldown[i] <= 0.0:
						var kk := kind[i]
						grid.damage(ci, _dmg_struct[kk] * mult_dmg[mode[i]])
						cooldown[i] = _interval[kk]
					return 0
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
	if count < 2:
		return
	var w := grid.width
	var h := grid.height
	var cells := w * h
	if _cstart.size() != cells + 1:
		_cstart.resize(cells + 1)
		_cursor.resize(cells + 1)
	_cstart.fill(0)
	if _sorted.size() < count:
		_sorted.resize(count * 2)
		_disp.resize(count * 2)
	for i in count:
		var p := pos[i]
		var cx := clampi(int(p.x), 0, w - 1)
		var cy := clampi(int(p.y), 0, h - 1)
		_cstart[cy * w + cx + 1] += 1
	for c in cells:
		_cstart[c + 1] += _cstart[c]
	for c in cells + 1:
		_cursor[c] = _cstart[c]
	for i in count:
		var p := pos[i]
		var c := clampi(int(p.y), 0, h - 1) * w + clampi(int(p.x), 0, w - 1)
		_sorted[_cursor[c]] = i
		_cursor[c] += 1
	for i in count:
		var p := pos[i]
		var cx := clampi(int(p.x), 0, w - 1)
		var cy := clampi(int(p.y), 0, h - 1)
		var push := Vector2.ZERO
		for ny in range(maxi(cy - 1, 0), mini(cy + 2, h)):
			for nx in range(maxi(cx - 1, 0), mini(cx + 2, w)):
				var c := ny * w + nx
				for s in range(_cstart[c], _cstart[c + 1]):
					var j := _sorted[s]
					if j == i:
						continue
					var dv := p - pos[j]
					var d2 := dv.length_squared()
					if d2 >= MIN_DIST * MIN_DIST:
						continue
					if d2 < 0.0001:
						var a := float(i) * 2.399963
						push += Vector2(cos(a), sin(a)) * MIN_DIST * 0.5
					else:
						var d := sqrt(d2)
						push += dv * ((MIN_DIST - d) / d * 0.5)
		_disp[i] = push * PUSH
	var blocks := grid.blocks
	for i in count:
		var np := pos[i] + _disp[i]
		np.x = clampf(np.x, 0.05, w - 0.05)
		np.y = clampf(np.y, 0.05, h - 0.05)
		var ni := clampi(int(np.y), 0, h - 1) * w + clampi(int(np.x), 0, w - 1)
		var oi := clampi(int(pos[i].y), 0, h - 1) * w + clampi(int(pos[i].x), 0, w - 1)
		# No empujar a nadie adentro de una pieza que bloquea ni de terreno bloqueado.
		if (blocks[ni] == 0 and not grid.is_terrain_blocked(ni)) or blocks[oi] == 1:
			pos[i] = np
