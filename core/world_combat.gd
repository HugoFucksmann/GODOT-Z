class_name WorldCombat
extends RefCounted
## Lógica de combate, línea de visión (LOS), armas, disparos manuales/automáticos y defensas para World.


static func weapon_stats(w, c: Character) -> Dictionary:
	if c.weapon != "" and w.items.has(c.weapon):
		var d: Dictionary = w.items[c.weapon]["def"]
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
	var b: Dictionary = w.data["equipo"]["ataque_basico"]
	return {
		"id": str(b.get("id", "punos")), "nombre": str(b.get("nombre", "Puños")), "tipo": "cuerpo_a_cuerpo",
		"danio": b["danio"], "alcance": b["alcance"], "cadencia": b["cadencia"],
		"municion": "", "perdigones": 1, "dispersion": 0.0, "empuje": 0.0,
		"ruido": float(b.get("ruido", 2.0)), "silenciada": false,
	}


static func tile_blocks_bullets(w, gi: int) -> bool:
	var g: Grid = w.grid
	if g.terrain[gi] == Grid.TERRAIN_WALL:
		return true
	var id := g.piece[gi]
	if id == "":
		return false
	return PieceRules.blocks_bullets(g.defs[id])


static func has_los(w, a: Vector2, b: Vector2, block_pieces: bool = false, allow_end_cell: bool = false) -> bool:
	var dist := a.distance_to(b)
	if dist < 0.15:
		return true
	var g: Grid = w.grid
	var ca: Vector2i = w.cell_of(a)
	var cb: Vector2i = w.cell_of(b)
	var steps := maxi(int(ceil(dist / 0.14)), 2)
	for s in range(1, steps):
		var p := a.lerp(b, float(s) / float(steps))
		var cc: Vector2i = w.cell_of(p)
		if cc == ca:
			continue
		if allow_end_cell and cc == cb:
			continue
		var gi := g.idx(cc.x, cc.y)
		if tile_blocks_bullets(w, gi):
			return false
		if block_pieces and cc != cb and gi != g.central_idx and g.blocks[gi] == 1:
			return false
	return true


static func first_blocking_piece(w, a: Vector2, b: Vector2) -> int:
	var dist := a.distance_to(b)
	if dist < 0.15:
		return -1
	var g: Grid = w.grid
	var ca: Vector2i = w.cell_of(a)
	var cb: Vector2i = w.cell_of(b)
	var steps := maxi(int(ceil(dist / 0.14)), 2)
	for s in range(1, steps):
		var p := a.lerp(b, float(s) / float(steps))
		var cc: Vector2i = w.cell_of(p)
		if cc == ca or cc == cb:
			continue
		var gi := g.idx(cc.x, cc.y)
		if g.terrain[gi] == Grid.TERRAIN_WALL:
			return -1
		if gi != g.central_idx and g.blocks[gi] == 1:
			return gi
	return -1


static func nearest_visible_zombie(w, origin: Vector2, radius: float) -> int:
	var sw: ZombieSwarm = w.swarm
	var best_uid := -1
	var best_d2 := radius * radius
	if sw._sp_w > 0 and sw._sp_h > 0:
		var x0 := clampi(int(floor(origin.x - radius)), 0, sw._sp_w - 1)
		var x1 := clampi(int(floor(origin.x + radius)), 0, sw._sp_w - 1)
		var y0 := clampi(int(floor(origin.y - radius)), 0, sw._sp_h - 1)
		var y1 := clampi(int(floor(origin.y + radius)), 0, sw._sp_h - 1)
		for cy in range(y0, y1 + 1):
			var row := cy * sw._sp_w
			for cx in range(x0, x1 + 1):
				var i := sw._cell_head[row + cx]
				while i >= 0:
					var zp := sw.pos[i]
					var d2 := origin.distance_squared_to(zp)
					if d2 < best_d2 and has_los(w, origin, zp, false):
						best_d2 = d2
						best_uid = sw.uid[i]
					i = sw._znext[i]
		return best_uid
	for i in sw.count:
		var zp := sw.pos[i]
		var d2 := origin.distance_squared_to(zp)
		if d2 < best_d2 and has_los(w, origin, zp, false):
			best_d2 = d2
			best_uid = sw.uid[i]
	return best_uid


static func nearest_visible_hostile_npc(w, p: Vector2, radius: float) -> Dictionary:
	var best := {}
	var bd := radius * radius
	for npc in w.npcs:
		if npc["alive"] and npc["faction"] == "hostil":
			var np: Vector2 = npc["pos"]
			var d2 := p.distance_squared_to(np)
			if d2 < bd and has_los(w, p, np, false):
				bd = d2
				best = npc
	return best


static func nearest_hostile_npc(w, p: Vector2, radius: float) -> Dictionary:
	var best := {}
	var bd := radius * radius
	for npc in w.npcs:
		if npc["alive"] and npc["faction"] == "hostil":
			var d2 := p.distance_squared_to(npc["pos"])
			if d2 < bd:
				bd = d2
				best = npc
	return best


static func reactive_fire(w, c: Character, allow_retreat: bool = true) -> void:
	if c.id == w.manual_control_id:
		return
	c.retreat_t -= w.tick_dt
	var st := weapon_stats(w, c)
	# Retroceso reactivo: herido y con un zombie encima, elige una ruta despejada (evitando agua/muros y acercándose a cobertura aliada).
	var jp: Dictionary = w.bal["jugador"]
	var sw: ZombieSwarm = w.swarm
	if allow_retreat and jp.get("retroceso_reactivo", false) and c.retreat_t <= 0.0 and c.hp < c.max_hp * jp["retroceso_vida_bajo"]:
		var near := sw.nearest_uid(c.pos, 1.6)
		if near >= 0:
			var repel := Vector2.ZERO
			var threat_r := 3.2
			var tr2 := threat_r * threat_r
			if sw._sp_w > 0 and sw._sp_h > 0:
				var x0 := clampi(int(floor(c.pos.x - threat_r)), 0, sw._sp_w - 1)
				var x1 := clampi(int(floor(c.pos.x + threat_r)), 0, sw._sp_w - 1)
				var y0 := clampi(int(floor(c.pos.y - threat_r)), 0, sw._sp_h - 1)
				var y1 := clampi(int(floor(c.pos.y + threat_r)), 0, sw._sp_h - 1)
				for cy in range(y0, y1 + 1):
					var row := cy * sw._sp_w
					for cx in range(x0, x1 + 1):
						var zi := sw._cell_head[row + cx]
						while zi >= 0:
							var dv := c.pos - sw.pos[zi]
							var d2 := dv.length_squared()
							if d2 > 0.0001 and d2 <= tr2:
								repel += dv / maxf(d2, 0.25)
							zi = sw._znext[zi]
			else:
				for zi in sw.count:
					var dv := c.pos - sw.pos[zi]
					var d2 := dv.length_squared()
					if d2 > 0.0001 and d2 <= tr2:
						repel += dv / maxf(d2, 0.25)
			if repel == Vector2.ZERO:
				var zi0 := sw.index_of(near)
				if zi0 >= 0:
					repel = c.pos - sw.pos[zi0]
			var away := repel.normalized() if repel.length_squared() > 0.0001 else Vector2.RIGHT
			var anchor_dir := Vector2.ZERO
			var best_anchor_d2 := 14.0 * 14.0
			for ch in w.chars:
				if ch.alive and ch.id != c.id:
					var d2 := c.pos.distance_squared_to(ch.pos)
					if d2 > 4.0 and d2 < best_anchor_d2:
						best_anchor_d2 = d2
						anchor_dir = (ch.pos - c.pos).normalized()
			for ti in w._turrets:
				var tp := Vector2(w.grid.cell_of(ti)) + Vector2(0.5, 0.5)
				var d2 := c.pos.distance_squared_to(tp)
				if d2 > 2.25 and d2 < best_anchor_d2:
					best_anchor_d2 = d2
					anchor_dir = (tp - c.pos).normalized()
			var has_anchor := anchor_dir != Vector2.ZERO
			var retreat_dist := float(jp["retroceso_distancia"])
			var best_dest := Vector2(
				clampf(c.pos.x + away.x * retreat_dist, 0.5, w.grid.width - 0.5),
				clampf(c.pos.y + away.y * retreat_dist, 0.5, w.grid.height - 0.5))
			var best_score := -INF
			for ang in [0.0, 0.52, -0.52, 1.05, -1.05, 1.57, -1.57, PI]:
				var cdir := away.rotated(ang)
				var cand := Vector2(
					clampf(c.pos.x + cdir.x * retreat_dist, 0.5, w.grid.width - 0.5),
					clampf(c.pos.y + cdir.y * retreat_dist, 0.5, w.grid.height - 0.5))
				var cc: Vector2i = w.cell_of(cand)
				var sc := cdir.dot(away) * 2.5
				if not w.nav.is_point_solid(cc) and w._has_clear_walk_line(c.pos, cand):
					sc += 4.0
				elif not w.nav.is_point_solid(cc):
					sc += 1.5
				else:
					sc -= 8.0
				if has_anchor and cdir.dot(away) >= 0.2:
					sc += cdir.dot(anchor_dir) * 0.65
				if sc > best_score:
					best_score = sc
					best_dest = cand
			c.retreat_t = 2.0
			w._assign(c, {"type": "move", "dest": best_dest, "reactive": true})
			w._plan(c, best_dest)
	if c.cooldown > 0.0:
		return
	var u := nearest_visible_zombie(w, c.pos, st["alcance"] + 0.3)
	if u >= 0:
		fire(w, c, u, st)
		return
	var hnpc := nearest_visible_hostile_npc(w, c.pos, st["alcance"] + 0.3)
	if not hnpc.is_empty():
		fire_npc(w, c, hnpc, st)


static func ray_wall_dist(w, origin: Vector2, dir_norm: Vector2, max_dist: float) -> float:
	var g: Grid = w.grid
	var ca: Vector2i = w.cell_of(origin)
	var step := 0.14
	var d := 0.15
	while d < max_dist:
		var pt := origin + dir_norm * d
		if pt.x < 0.0 or pt.y < 0.0 or pt.x >= g.width or pt.y >= g.height:
			return d
		var cc := Vector2i(int(pt.x), int(pt.y))
		if cc != ca and tile_blocks_bullets(w, g.idx(cc.x, cc.y)):
			return d
		d += step
	return max_dist


## Disparo o ataque cuerpo a cuerpo manual apuntando hacia `aim_pos` (sin auto-disparo).
static func cmd_manual_fire(w, cid: int, aim_pos: Vector2) -> String:
	if cid < 0 or cid >= w.chars.size() or not w.chars[cid].alive:
		return "sin_personaje"
	var c: Character = w.chars[cid]
	if w.is_operating(c):
		return "en_torre"
	if c.cooldown > 0.0:
		return "cooldown"
	var st := weapon_stats(w, c)
	c.cooldown = 1.0 / float(st["cadencia"])
	var dir := aim_pos - c.pos
	if dir.length_squared() < 0.0001:
		dir = Vector2.DOWN
	var d_norm := dir.normalized()
	if st["municion"] != "":
		c.ammo[st["municion"]] -= 1
		if c.ammo[st["municion"]] <= 0:
			c.ammo.erase(st["municion"])
			w.alert.emit("%s se quedó sin munición" % c.char_name, 1)
	var skind := shot_fx_kind(st)
	emit_weapon_noise(w, c.pos, skind, float(st.get("ruido", -1.0)))
	var kb: float = float(st.get("empuje", 0.0))
	var max_range := float(st["alcance"])
	var dmg := float(st["danio"])
	var pellets: int = int(st.get("perdigones", 1))
	var occ_range := ray_wall_dist(w, c.pos, d_norm, max_range + (0.5 if pellets > 1 else 0.0))
	var sw: ZombieSwarm = w.swarm
	var g: Grid = w.grid

	if max_range <= 1.6:
		var reach := minf(max_range + 0.35, occ_range)
		var swing_pt := c.pos + d_norm * minf(max_range, occ_range)
		w.shot.emit(c.pos, swing_pt, false)
		w.shot_kind.emit(c.pos, swing_pt, "melee")
		var hits := sw.uids_in_cone(c.pos, d_norm, reach, 1.22, 4)
		var applied := 0
		for hid in hits:
			if applied >= 2:
				break
			var hzi := sw.index_of(hid)
			if hzi >= 0:
				var hp2 := sw.pos[hzi]
				if not has_los(w, c.pos, hp2, false):
					continue
				applied += 1
				w.zombie_hit.emit(hp2, dmg)
				sw.damage_uid(hid, dmg)
				if kb > 0.0:
					sw.knockback_uid(hid, hp2 - c.pos, kb, g)
		for npc in w.npcs.duplicate():
			if not npc["alive"] or npc["faction"] == "aliada":
				continue
			var np: Vector2 = npc["pos"]
			var v := np - c.pos
			var dist := v.length()
			if dist > reach or not has_los(w, c.pos, np, false):
				continue
			var ok_fac: bool = npc["faction"] == "hostil" or (npc["faction"] == "neutral" and aim_pos.distance_to(np) < 0.85)
			if ok_fac and (dist < 0.05 or v.normalized().dot(d_norm) >= cos(1.22)):
				w.zombie_hit.emit(np, dmg)
				w._damage_npc(npc["id"], dmg, c.id)
		return ""

	if pellets > 1:
		var spread: float = float(st.get("dispersion", 0.55))
		var raw_hits := sw.uids_in_cone(c.pos, d_norm, max_range + 0.5, spread, pellets * 2)
		var sg_targets: Array = []
		for hid in raw_hits:
			var hzi := sw.index_of(hid)
			if hzi >= 0 and has_los(w, c.pos, sw.pos[hzi], false):
				var zp := sw.pos[hzi]
				sg_targets.append({"kind": "z", "id": hid, "pos": zp, "dist": c.pos.distance_to(zp), "dmg": dmg, "pellets": 1, "extra": 0})
		var min_dot := cos(spread)
		for npc in w.npcs:
			if not npc["alive"] or npc["faction"] == "aliada":
				continue
			var np: Vector2 = npc["pos"]
			var v := np - c.pos
			var dist := v.length()
			if dist > 0.05 and dist <= max_range + 0.5 and v.normalized().dot(d_norm) >= min_dot and has_los(w, c.pos, np, false):
				if npc["faction"] == "hostil" or (npc["faction"] == "neutral" and aim_pos.distance_to(np) < 0.85):
					sg_targets.append({"kind": "npc", "id": int(npc["id"]), "pos": np, "dist": dist, "dmg": dmg, "pellets": 1, "extra": 0})
		if sg_targets.is_empty():
			for ang in [-spread * 0.65, 0.0, spread * 0.65]:
				var ray_dir := d_norm.rotated(ang)
				var rlen := ray_wall_dist(w, c.pos, ray_dir, max_range + 0.5)
				var miss_pt := c.pos + ray_dir * rlen
				w.shot.emit(c.pos, miss_pt, true)
				w.shot_kind.emit(c.pos, miss_pt, "shotgun")
			return ""
		sg_targets.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
		if sg_targets.size() > pellets:
			sg_targets = sg_targets.slice(0, pellets)
		_resolve_shotgun_pellets(sg_targets, pellets, dmg, max_range)
		for tg in sg_targets:
			var tp: Vector2 = tg["pos"]
			var tdmg := float(tg["dmg"])
			var tpel := int(tg["pellets"])
			if tg["kind"] == "z":
				var hid := int(tg["id"])
				if sw.index_of(hid) >= 0:
					w.shot.emit(c.pos, tp, true)
					w.shot_kind.emit(c.pos, tp, "shotgun")
					w.zombie_hit.emit(tp, tdmg)
					sw.damage_uid(hid, tdmg)
					if kb > 0.0:
						sw.knockback_uid(hid, tp - c.pos, kb * (1.0 + 0.12 * float(tpel - 1)), g)
			else:
				w.shot.emit(c.pos, tp, true)
				w.shot_kind.emit(c.pos, tp, "shotgun")
				w.zombie_hit.emit(tp, tdmg)
				w._damage_npc(int(tg["id"]), tdmg, c.id)
		return ""

	# Disparo único (pistola, subfusil, rifle, arco) a lo largo de la línea de mira
	var best_proj := INF
	var hit_z_uid := -1
	var hit_z_pos := Vector2.ZERO
	var hit_npc_id := -1
	var hit_npc_pos := Vector2.ZERO
	var end_shot := c.pos + d_norm * occ_range
	if sw._sp_w > 0 and sw._sp_h > 0:
		var min_x := minf(c.pos.x, minf(end_shot.x, aim_pos.x)) - 1.5
		var max_x := maxf(c.pos.x, maxf(end_shot.x, aim_pos.x)) + 1.5
		var min_y := minf(c.pos.y, minf(end_shot.y, aim_pos.y)) - 1.5
		var max_y := maxf(c.pos.y, maxf(end_shot.y, aim_pos.y)) + 1.5
		var x0 := clampi(int(floor(min_x)), 0, sw._sp_w - 1)
		var x1 := clampi(int(floor(max_x)), 0, sw._sp_w - 1)
		var y0 := clampi(int(floor(min_y)), 0, sw._sp_h - 1)
		var y1 := clampi(int(floor(max_y)), 0, sw._sp_h - 1)
		for cy in range(y0, y1 + 1):
			var row := cy * sw._sp_w
			for cx in range(x0, x1 + 1):
				var i := sw._cell_head[row + cx]
				while i >= 0:
					var zp := sw.pos[i]
					var v := zp - c.pos
					var proj := v.dot(d_norm)
					if proj > 0.05 and proj <= occ_range:
						var perp := absf(v.x * d_norm.y - v.y * d_norm.x)
						var hit_r := 0.56 * sw.scale_of(i)
						var cursor_lock := zp.distance_to(aim_pos) <= hit_r
						if ((perp <= hit_r) or cursor_lock) and has_los(w, c.pos, zp, false):
							if proj < best_proj:
								best_proj = proj
								hit_z_uid = sw.uid[i]
								hit_z_pos = zp
					i = sw._znext[i]
	else:
		for i in sw.count:
			var zp := sw.pos[i]
			var v := zp - c.pos
			var proj := v.dot(d_norm)
			if proj <= 0.05 or proj > occ_range:
				continue
			var perp := absf(v.x * d_norm.y - v.y * d_norm.x)
			var hit_r := 0.56 * sw.scale_of(i)
			var cursor_lock := zp.distance_to(aim_pos) <= hit_r and proj <= occ_range
			if ((perp <= hit_r and proj <= occ_range) or cursor_lock) and has_los(w, c.pos, zp, false):
				if proj < best_proj:
					best_proj = proj
					hit_z_uid = sw.uid[i]
					hit_z_pos = zp
	for npc in w.npcs:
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
		if ok_fac and ((perp <= 0.55 and proj <= occ_range) or cursor_lock) and has_los(w, c.pos, np, false):
			if proj < best_proj:
				best_proj = proj
				hit_z_uid = -1
				hit_npc_id = int(npc["id"])
				hit_npc_pos = np
	if hit_z_uid >= 0:
		w.shot.emit(c.pos, hit_z_pos, true)
		w.shot_kind.emit(c.pos, hit_z_pos, skind)
		w.zombie_hit.emit(hit_z_pos, dmg)
		sw.damage_uid(hit_z_uid, dmg)
		if kb > 0.0:
			sw.knockback_uid(hit_z_uid, d_norm, kb, g)
	elif hit_npc_id >= 0:
		w.shot.emit(c.pos, hit_npc_pos, true)
		w.shot_kind.emit(c.pos, hit_npc_pos, skind)
		w.zombie_hit.emit(hit_npc_pos, dmg)
		w._damage_npc(hit_npc_id, dmg, c.id)
	else:
		var end_pt := c.pos + d_norm * occ_range
		w.shot.emit(c.pos, end_pt, true)
		w.shot_kind.emit(c.pos, end_pt, skind)
	return ""


static func shot_fx_kind(st: Dictionary) -> String:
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


static func emit_weapon_noise(w, origin: Vector2, skind: String, custom_noise: float = -1.0) -> void:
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
		w.swarm.emit_noise(origin, r)
		if r >= 10.0:
			w.noise_emitted.emit(origin, r)


static func _resolve_shotgun_pellets(targets: Array, pellets: int, dmg: float, max_range: float) -> void:
	if targets.is_empty() or targets.size() >= pellets:
		return
	var rem := pellets - targets.size()
	var n := targets.size()
	var rng_f := maxf(max_range, 0.5)
	for k in rem:
		var ti := k % n
		targets[ti]["extra"] = int(targets[ti]["extra"]) + 1
		var extra_n := int(targets[ti]["extra"])
		var d_frac := float(targets[ti]["dist"]) / rng_f
		var hit_ok := (extra_n == 1 and d_frac <= 0.78) or (extra_n == 2 and d_frac <= 0.45) or (extra_n >= 3 and d_frac <= 0.35)
		if hit_ok:
			targets[ti]["dmg"] = float(targets[ti]["dmg"]) + dmg * 0.60
			targets[ti]["pellets"] = int(targets[ti]["pellets"]) + 1


static func fire(w, c: Character, zombie_uid: int, st: Dictionary) -> void:
	var sw: ZombieSwarm = w.swarm
	var zi := sw.index_of(zombie_uid)
	if zi < 0:
		return
	var zp := sw.pos[zi]
	if not has_los(w, c.pos, zp, false):
		return
	c.cooldown = 1.0 / st["cadencia"]
	if st["municion"] != "":
		c.ammo[st["municion"]] -= 1
		if c.ammo[st["municion"]] <= 0:
			c.ammo.erase(st["municion"])
			w.alert.emit("%s se quedó sin munición" % c.char_name, 1)
	var dir := zp - c.pos
	var pellets: int = st.get("perdigones", 1)
	var kb: float = st.get("empuje", 0.0)
	var skind := shot_fx_kind(st)
	emit_weapon_noise(w, c.pos, skind, float(st.get("ruido", -1.0)))
	if pellets > 1:
		var dmg := float(st["danio"])
		var max_range := float(st["alcance"])
		var raw_hits := sw.uids_in_cone(c.pos, dir, max_range + 0.5, st.get("dispersion", 0.55), pellets * 2)
		var sg_targets: Array = []
		for hid in raw_hits:
			if sg_targets.size() >= pellets:
				break
			var hzi := sw.index_of(hid)
			if hzi >= 0 and has_los(w, c.pos, sw.pos[hzi], false):
				var hp2 := sw.pos[hzi]
				sg_targets.append({"kind": "z", "id": hid, "pos": hp2, "dist": c.pos.distance_to(hp2), "dmg": dmg, "pellets": 1, "extra": 0})
		if sg_targets.is_empty():
			sg_targets.append({"kind": "z", "id": zombie_uid, "pos": zp, "dist": c.pos.distance_to(zp), "dmg": dmg, "pellets": 1, "extra": 0})
		_resolve_shotgun_pellets(sg_targets, pellets, dmg, max_range)
		for tg in sg_targets:
			var hid := int(tg["id"])
			var hzi := sw.index_of(hid)
			if hzi >= 0:
				var hp3 := sw.pos[hzi]
				var tdmg := float(tg["dmg"])
				var tpel := int(tg["pellets"])
				w.shot.emit(c.pos, hp3, true)
				w.shot_kind.emit(c.pos, hp3, skind)
				w.zombie_hit.emit(hp3, tdmg)
				sw.damage_uid(hid, tdmg)
				if kb > 0.0:
					sw.knockback_uid(hid, hp3 - c.pos, kb * (1.0 + 0.12 * float(tpel - 1)), w.grid)
	else:
		w.shot.emit(c.pos, zp, st["alcance"] > 1.6)
		w.shot_kind.emit(c.pos, zp, skind)
		w.zombie_hit.emit(zp, st["danio"])
		sw.damage_uid(zombie_uid, st["danio"])
		if kb > 0.0:
			sw.knockback_uid(zombie_uid, dir, kb, w.grid)


static func fire_npc(w, c: Character, npc: Dictionary, st: Dictionary) -> void:
	if npc["faction"] == "aliada":
		return
	var np: Vector2 = npc["pos"]
	if not has_los(w, c.pos, np, false):
		return
	c.cooldown = 1.0 / st["cadencia"]
	if st["municion"] != "":
		c.ammo[st["municion"]] -= 1
		if c.ammo[st["municion"]] <= 0:
			c.ammo.erase(st["municion"])
			w.alert.emit("%s se quedó sin munición" % c.char_name, 1)
	var skind := shot_fx_kind(st)
	emit_weapon_noise(w, c.pos, skind, float(st.get("ruido", -1.0)))
	w.shot.emit(c.pos, np, st["alcance"] > 1.6)
	w.shot_kind.emit(c.pos, np, skind)
	w.zombie_hit.emit(np, st["danio"])
	w._damage_npc(npc["id"], st["danio"], c.id)


static func update_defenses(w, dt: float) -> void:
	var g: Grid = w.grid
	var sw: ZombieSwarm = w.swarm
	for i in w._turrets.keys():
		var d: Dictionary = g.defs[g.piece[i]]
		var cd: float = maxf(w._turrets[i] - dt, 0.0)
		w._turrets[i] = cd
		if cd > 0.0:
			continue
		var op_id := -1
		if d.get("requiere_operador", false):
			op_id = int(g.operators.get(i, -1))
			if op_id < 0 or op_id >= w.chars.size() or not w.chars[op_id].alive:
				continue
		var ammo_cost := int(d.get("consumo_municion", 0))
		var ammo_key := str(d.get("tipo_municion", "balas_pistola"))
		var cell := g.cell_of(i)
		var p := Vector2(cell) + Vector2(0.5, 0.5)
		var reach := float(d["alcance"])
		if ammo_cost > 0 and w.reserve.get(ammo_key, 0) < ammo_cost:
			if not bool(w._turret_no_ammo.get(i, false)):
				var has_tgt := nearest_visible_zombie(w, p, reach) >= 0 or not nearest_visible_hostile_npc(w, p, reach).is_empty()
				if has_tgt:
					w._turret_no_ammo[i] = true
					w.alert.emit("¡%s sin munición (%s)!" % [d["nombre"], ammo_key.replace("_", " ")], 1)
			continue
		w._turret_no_ammo.erase(i)
		var u := nearest_visible_zombie(w, p, reach)
		var best_d2 := INF
		if u >= 0:
			var zi0 := sw.index_of(u)
			if zi0 >= 0:
				best_d2 = p.distance_squared_to(sw.pos[zi0])
		var hnpc := nearest_visible_hostile_npc(w, p, reach)
		var shoot_npc := false
		if not hnpc.is_empty():
			var nd2 := p.distance_squared_to(hnpc["pos"])
			if nd2 < best_d2:
				shoot_npc = true
				best_d2 = nd2
		if u >= 0 or shoot_npc:
			if ammo_cost > 0:
				w.reserve[ammo_key] -= ammo_cost
				if w.reserve[ammo_key] < ammo_cost and not bool(w._turret_no_ammo.get(i, false)):
					w._turret_no_ammo[i] = true
					w.alert.emit("¡%s sin munición (%s)!" % [d["nombre"], ammo_key.replace("_", " ")], 1)
			var dmg := float(d["danio"])
			if d.get("requiere_operador", false):
				dmg *= w.operator_multiplier(w.chars[op_id])
			var tkind := "turret" if not d.get("requiere_operador", false) else "rifle"
			emit_weapon_noise(w, p, tkind)
			if shoot_npc:
				var np: Vector2 = hnpc["pos"]
				w.shot.emit(p, np, true)
				w.shot_kind.emit(p, np, tkind)
				w.zombie_hit.emit(np, dmg)
				w._damage_npc(int(hnpc["id"]), dmg, -1)
			else:
				var zi := sw.index_of(u)
				if zi >= 0:
					var zp := sw.pos[zi]
					w.shot.emit(p, zp, true)
					w.shot_kind.emit(p, zp, tkind)
					w.zombie_hit.emit(zp, dmg)
				sw.damage_uid(u, dmg)
			w._turrets[i] = 1.0 / float(d["cadencia"])
	for i in w._producers.keys():
		var d: Dictionary = g.defs[g.piece[i]]
		w._producers[i] += dt
		if w._producers[i] >= d["intervalo_produccion"]:
			w._producers[i] = 0.0
			for k in d["produce"]:
				w.reserve[k] = w.reserve.get(k, 0) + d["produce"][k]
