class_name WorldCommunities
extends RefCounted
## Comunidades IA, comercio, diplomacia, guardias e incursiones para World.


static func build_communities(w) -> void:
	var ci := 0
	var ccfg: Dictionary = w.bal.get("comunidades_ia", {})
	var raid_interval := float(ccfg.get("intervalo_incursion", 260.0))
	for cd in w.data["mapa"].get("comunidades", []):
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
			"raid_t": raid_interval * (0.85 + 0.3 * w.rng.randf()),
		}
		w.communities.append(comm)
		var ng := int(cd.get("guardias", 2))
		for gk in ng:
			var ang := TAU * float(gk) / maxf(float(ng), 1.0)
			var gp := cp + Vector2(cos(ang), sin(ang)) * 2.4
			spawn_npc(w, ci, gp, cp, fac, false)
		ci += 1


static func spawn_npc(w, comm_idx: int, p: Vector2, home_p: Vector2, faction: String, is_raider: bool) -> int:
	var id: int = w._next_npc_id
	w._next_npc_id += 1
	var max_hp := 85.0 if is_raider else 110.0
	w.npcs.append({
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
		"cd": w.rng.randf() * 0.5,
		"is_raider": is_raider,
	})
	return id


static func char_near_community(w, comm: Dictionary) -> bool:
	var reach := float(w.bal.get("comunidades_ia", {}).get("alcance_interaccion", 6.0)) + float(comm["radio"])
	for c in w.alive_chars():
		if c.pos.distance_to(comm["pos"]) <= reach:
			return true
	return false


static func cmd_trade(w, comm_idx: int, offer_idx: int) -> String:
	if comm_idx < 0 or comm_idx >= w.communities.size():
		return "invalida"
	var comm: Dictionary = w.communities[comm_idx]
	if not comm["alive"]:
		return "destruida"
	if comm["faction"] == "hostil":
		return "hostil"
	if not char_near_community(w, comm):
		return "muy_lejos"
	var offers: Array = comm["ofertas"]
	if offer_idx < 0 or offer_idx >= offers.size():
		return "invalida"
	var of: Dictionary = offers[offer_idx]
	if not w.can_afford(of["dar"]):
		return "sin_recursos"
	w._pay(of["dar"])
	for k in of["recibir"]:
		w.reserve[k] = w.reserve.get(k, 0) + int(of["recibir"][k])
	comm["rel"] = mini(100, int(comm["rel"]) + 5)
	if comm["faction"] == "neutral" and int(comm["rel"]) >= 40:
		comm["faction"] = "aliada"
		for npc in w.npcs:
			if npc["cid"] == comm_idx:
				npc["faction"] = "aliada"
		w.alert.emit("%s ahora es aliada" % comm["nombre"], 0)
	w.sfx.emit("trade")
	w.community_updated.emit(comm_idx)
	return ""


static func cmd_gift_community(w, comm_idx: int) -> String:
	if comm_idx < 0 or comm_idx >= w.communities.size():
		return "invalida"
	var comm: Dictionary = w.communities[comm_idx]
	if not comm["alive"] or comm["faction"] == "hostil":
		return "hostil"
	if not char_near_community(w, comm):
		return "muy_lejos"
	var cost: Dictionary = w.bal.get("comunidades_ia", {}).get("costo_regalo", {"madera": 8, "metal": 4})
	if not w.can_afford(cost):
		return "sin_materiales"
	w._pay(cost)
	comm["rel"] = mini(100, int(comm["rel"]) + 25)
	if comm["faction"] == "neutral" and int(comm["rel"]) >= 40:
		comm["faction"] = "aliada"
		for npc in w.npcs:
			if npc["cid"] == comm_idx:
				npc["faction"] = "aliada"
		w.alert.emit("%s ahora es tu aliada" % comm["nombre"], 0)
	w.sfx.emit("trade")
	w.community_updated.emit(comm_idx)
	return ""


static func cmd_recruit_community(w, comm_idx: int) -> String:
	if comm_idx < 0 or comm_idx >= w.communities.size():
		return "invalida"
	var comm: Dictionary = w.communities[comm_idx]
	if not comm["alive"]:
		return "destruida"
	if comm["faction"] != "aliada":
		return "requiere_aliada"
	if comm["recruited"]:
		return "ya_reclutado"
	if not char_near_community(w, comm):
		return "muy_lejos"
	if w.alive_chars().size() >= w.bal["comunidad"]["max_personajes"]:
		return "comunidad_llena"
	var cost: Dictionary = w.bal.get("comunidades_ia", {}).get("costo_reclutar_aliado", {"madera": 10, "metal": 6, "comida": 6})
	if not w.can_afford(cost):
		return "sin_recursos"
	w._pay(cost)
	comm["recruited"] = true
	var spec: Dictionary = w.data["personajes"]["reclutas"]
	var pool: Array = spec["tipos_arma_posibles"].duplicate()
	var doms: Array = []
	for _k in w.rng.randi_range(2, 3):
		if pool.is_empty():
			break
		doms.append(pool.pop_at(w.rng.randi() % pool.size()))
	if not doms.has("cuerpo_a_cuerpo"):
		doms.append("cuerpo_a_cuerpo")
	var nc := Character.new()
	nc.id = w.chars.size()
	nc.char_name = "Aliado %d" % (nc.id + 1)
	nc.max_hp = w.rng.randi_range(95, 130)
	nc.hp = nc.max_hp
	nc.dominated = doms
	nc.manejo_defensas = w.rng.randi_range(1, 3)
	nc.pos = comm["pos"] + Vector2(0.0, 2.0)
	for a in w.data["equipo"]["armas"]:
		if a.has("municion") and nc.dominated.has(a["tipo"]):
			nc.weapon = a["id"]
			break
	w.chars.append(nc)
	w._reset_deposit_timer(nc.id)
	w.alert.emit("%s (%s) se unió a tu comunidad" % [nc.char_name, comm["nombre"]], 0)
	w.sfx.emit("recruit")
	w.community_updated.emit(comm_idx)
	return ""


static func update_communities(w, dt: float) -> void:
	if w.communities.is_empty():
		return
	var g: Grid = w.grid
	var sw: ZombieSwarm = w.swarm
	var ccfg: Dictionary = w.bal.get("comunidades_ia", {})
	var aggro_r := float(ccfg.get("radio_agresion_hostil", 13.0))
	var raid_interval := float(ccfg.get("intervalo_incursion", 260.0))
	for comm in w.communities:
		if not comm["alive"]:
			continue
		if comm["faction"] == "hostil":
			comm["raid_t"] -= dt
			if comm["raid_t"] <= 0.0:
				comm["raid_t"] = raid_interval
				for _rk in 2:
					var off := Vector2(w.rng.randf_range(-2.0, 2.0), w.rng.randf_range(-2.0, 2.0))
					spawn_npc(w, comm["idx"], w._walkable_spawn_pos(comm["pos"] + off), comm["pos"], "hostil", true)
				w.alert.emit("¡Incursión de %s rumbo a tu base!" % comm["nombre"], 2)
	for npc in w.npcs:
		if not npc["alive"]:
			continue
		npc["cd"] = maxf(float(npc["cd"]) - dt, 0.0)
		var np: Vector2 = npc["pos"]
		var fac: String = npc["faction"]
		var tgt_char: Character = null
		var best_cd := aggro_r * aggro_r
		if fac == "hostil":
			for ch in w.alive_chars():
				var d2 := np.distance_squared_to(ch.pos)
				if d2 < best_cd:
					best_cd = d2
					tgt_char = ch
		var npc_vis: bool = w.cell_visible(w.cell_of(np))
		var z_uid := -1
		if npc_vis:
			z_uid = w._nearest_visible_zombie(np, float(npc["range"]) + 2.5)
			if z_uid < 0:
				z_uid = sw.nearest_uid(np, float(npc["range"]) + 2.5)
		if tgt_char != null:
			var d := np.distance_to(tgt_char.pos)
			if d <= float(npc["range"]) and w._has_los(np, tgt_char.pos, fac == "hostil"):
				if npc["cd"] <= 0.0:
					npc["cd"] = 0.85
					w.shot.emit(np, tgt_char.pos, true)
					w.shot_kind.emit(np, tgt_char.pos, "rifle")
					if tgt_char.dodge_t <= 0.0:
						w._hurt(tgt_char, float(npc["dmg"]) * (1.0 - w.armor_reduction(tgt_char)))
			elif fac == "hostil" and npc["is_raider"] and d <= float(npc["range"]):
				var bi: int = w._first_blocking_piece(np, tgt_char.pos)
				if bi >= 0:
					if npc["cd"] <= 0.0:
						var bp := Vector2(g.cell_of(bi)) + Vector2(0.5, 0.5)
						npc["cd"] = 0.85
						w.shot.emit(np, bp, true)
						w.shot_kind.emit(np, bp, "rifle")
						g.damage(bi, float(npc["dmg"]))
				else:
					move_npc_toward(w, npc, tgt_char.pos, 2.5, dt)
			else:
				move_npc_toward(w, npc, tgt_char.pos, 2.5, dt)
		elif z_uid >= 0:
			var zi := sw.index_of(z_uid)
			if zi >= 0:
				var zp := sw.pos[zi]
				if np.distance_to(zp) <= float(npc["range"]) and w._has_los(np, zp, false):
					if npc["cd"] <= 0.0:
						npc["cd"] = 0.85
						w.shot.emit(np, zp, true)
						w.shot_kind.emit(np, zp, "pistol")
						w.zombie_hit.emit(zp, float(npc["dmg"]))
						sw.damage_uid(z_uid, float(npc["dmg"]))
				else:
					move_npc_toward(w, npc, zp, 2.2, dt)
		elif npc["is_raider"]:
			var cpos: Vector2 = w.central_pos()
			if np.distance_to(cpos) <= float(npc["range"]):
				if w._has_los(np, cpos, true, true):
					if npc["cd"] <= 0.0:
						npc["cd"] = 0.9
						w.shot.emit(np, cpos, true)
						w.shot_kind.emit(np, cpos, "rifle")
						g.damage(g.central_idx, float(npc["dmg"]))
				else:
					var bi: int = w._first_blocking_piece(np, cpos)
					if bi >= 0:
						if npc["cd"] <= 0.0:
							var bp := Vector2(g.cell_of(bi)) + Vector2(0.5, 0.5)
							npc["cd"] = 0.9
							w.shot.emit(np, bp, true)
							w.shot_kind.emit(np, bp, "rifle")
							g.damage(bi, float(npc["dmg"]))
					else:
						move_npc_toward(w, npc, cpos, 2.3, dt)
			else:
				move_npc_toward(w, npc, cpos, 2.3, dt)
		else:
			var home: Vector2 = npc["home"]
			if np.distance_to(home) > 3.5:
				move_npc_toward(w, npc, home, 1.8, dt)


static func move_npc_toward(w, npc: Dictionary, goal: Vector2, speed: float, dt: float) -> void:
	var g: Grid = w.grid
	var nav_grid: AStarGrid2D = w.nav
	var np: Vector2 = npc["pos"]
	var step := speed * dt
	if np.distance_to(goal) < 0.15 or step <= 0.0:
		return
	var repath_t := float(npc.get("repath_t", 0.0)) - dt
	var path: PackedVector2Array = npc.get("path", PackedVector2Array())
	var path_i: int = int(npc.get("path_i", 0))
	var prev_goal: Vector2 = npc.get("path_goal", Vector2(-999.0, -999.0))
	if repath_t <= 0.0 or path_i >= path.size() or prev_goal.distance_squared_to(goal) > 2.25:
		var from: Vector2i = w.cell_of(np)
		if nav_grid.is_point_solid(from):
			from = w._free_cell_near(from)
		var to: Vector2i = w._free_cell_near(w.cell_of(goal))
		path = nav_grid.get_point_path(from, to)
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
		var cc: Vector2i = w.cell_of(np)
		var b: int = w.field.best_neighbor(g, cc.x, cc.y)
		var step_goal := (Vector2(g.cell_of(b)) + Vector2(0.5, 0.5)) if b >= 0 else goal
		var to_b := step_goal - np
		var db := to_b.length()
		if db > 0.001:
			var cand := step_goal if step >= db else np + to_b * (step / db)
			var ci_cell: Vector2i = w.cell_of(cand)
			var ci := g.idx(ci_cell.x, ci_cell.y)
			if g.blocks[ci] == 1:
				if float(npc["cd"]) <= 0.0:
					npc["cd"] = 0.9
					var bp := Vector2(g.cell_of(ci)) + Vector2(0.5, 0.5)
					w.shot.emit(np, bp, true)
					w.shot_kind.emit(np, bp, "rifle")
					g.damage(ci, float(npc["dmg"]))
				return
			if not g.is_terrain_blocked(ci):
				npc["pos"] = cand
				return
	var dir := (goal - np).normalized()
	for cand in [np + dir * step, np + Vector2(dir.x * step, 0.0), np + Vector2(0.0, dir.y * step)]:
		var cc2: Vector2i = w.cell_of(cand)
		var gi2 := g.idx(cc2.x, cc2.y)
		if not g.is_terrain_blocked(gi2) and g.blocks[gi2] == 0:
			npc["pos"] = cand
			return


static func prune_dead_raiders(w) -> void:
	for i in range(w.npcs.size() - 1, -1, -1):
		var n: Dictionary = w.npcs[i]
		if not n["alive"] and bool(n.get("is_raider", false)):
			w.npcs.remove_at(i)


static func sync_comm_hp(w, comm: Dictionary) -> void:
	if not comm["alive"]:
		comm["hp"] = 0.0
		return
	var total_hp := 0.0
	var total_max := 0.0
	for npc in w.npcs:
		if npc["cid"] == comm["idx"] and not npc["is_raider"]:
			total_max += float(npc["max_hp"])
			if npc["alive"]:
				total_hp += maxf(float(npc["hp"]), 0.0)
	if total_max > 0.0:
		comm["hp"] = float(comm["max_hp"]) * clampf(total_hp / total_max, 0.0, 1.0)


static func damage_npc_by_zombie(w, npc: Dictionary, amount: float) -> void:
	if not npc["alive"]:
		return
	var comm: Dictionary = w.communities[npc["cid"]]
	npc["hp"] -= amount
	if npc["hp"] <= 0.0:
		npc["hp"] = 0.0
		npc["alive"] = false
		var cont := LootContainer.new()
		cont.id = w._next_container_id
		w._next_container_id += 1
		cont.pos = npc["pos"]
		cont.lugar = "comisaria"
		cont.is_body = true
		cont.body_name = "Saqueador" if npc["is_raider"] else "Guardia"
		cont.ammo = {"balas_pistola": w.rng.randi_range(6, 12)}
		cont.resources = {"metal": w.rng.randi_range(2, 5), "madera": w.rng.randi_range(2, 4), "comida": w.rng.randi_range(1, 3)}
		w.containers[cont.id] = cont
		if w.cell_visible(w.cell_of(npc["pos"])):
			w.sfx.emit("death")
		check_community_defeated(w, comm)
	sync_comm_hp(w, comm)
	w.community_updated.emit(comm["idx"])


static func damage_npc(w, npc_id: int, amount: float, attacker_cid: int = -1) -> void:
	for npc in w.npcs:
		if npc["id"] == npc_id and npc["alive"]:
			var comm: Dictionary = w.communities[npc["cid"]]
			if comm["faction"] == "aliada":
				return
			if comm["faction"] == "neutral":
				comm["faction"] = "hostil"
				comm["rel"] = -100
				for n2 in w.npcs:
					if n2["cid"] == comm["idx"]:
						n2["faction"] = "hostil"
				w.alert.emit("¡%s ahora es hostil por tu ataque!" % comm["nombre"], 2)
				w.community_updated.emit(comm["idx"])
			npc["hp"] -= amount
			if npc["hp"] <= 0.0:
				npc["hp"] = 0.0
				npc["alive"] = false
				var cont := LootContainer.new()
				cont.id = w._next_container_id
				w._next_container_id += 1
				cont.pos = npc["pos"]
				cont.lugar = "comisaria"
				cont.is_body = true
				cont.body_name = "Saqueador" if npc["is_raider"] else "Guardia"
				cont.ammo = {"balas_pistola": w.rng.randi_range(6, 12)}
				cont.resources = {"metal": w.rng.randi_range(2, 5), "madera": w.rng.randi_range(2, 4), "comida": w.rng.randi_range(1, 3)}
				w.containers[cont.id] = cont
				if w.cell_visible(w.cell_of(npc["pos"])) or attacker_cid >= 0:
					w.sfx.emit("death")
				check_community_defeated(w, comm)
			sync_comm_hp(w, comm)
			w.community_updated.emit(comm["idx"])
			return


static func check_community_defeated(w, comm: Dictionary) -> void:
	if not comm["alive"] or comm["faction"] != "hostil":
		return
	for npc in w.npcs:
		if npc["cid"] == comm["idx"] and npc["alive"] and not npc["is_raider"]:
			return
	comm["alive"] = false
	comm["hp"] = 0.0
	var botin: Dictionary = comm.get("botin", {})
	if not botin.is_empty():
		var cont := LootContainer.new()
		cont.id = w._next_container_id
		w._next_container_id += 1
		cont.pos = comm["pos"]
		cont.lugar = "deposito_militar"
		for k in botin:
			if w.ammo_weight.has(k):
				cont.ammo[k] = int(botin[k])
			else:
				cont.resources[k] = int(botin[k])
		cont.items = ["rifle"]
		cont.no_restock = true
		w.containers[cont.id] = cont
	w.alert.emit("¡Desmantelaste el campamento %s!" % comm["nombre"], 0)
	w.community_updated.emit(comm["idx"])
