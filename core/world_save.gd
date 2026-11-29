class_name WorldSave
extends RefCounted
## Serializa el estado del core (y opcionalmente estado UI) a un Dictionary compatible con JSON y lo restaura.

const VERSION := 2

static func _v2(v: Vector2) -> Array:
	return [v.x, v.y]

static func _fv(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))

static func _ints(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = int(d[k])
	return out

static func _serialize_order(o: Dictionary) -> Dictionary:
	var out := o.duplicate()
	if out.has("dest") and out["dest"] is Vector2:
		out["dest"] = _v2(out["dest"])
	return out

static func _deserialize_order(o: Dictionary) -> Dictionary:
	var out := o.duplicate()
	if out.has("dest") and out["dest"] is Array:
		out["dest"] = _fv(out["dest"])
	for k in ["i", "cid", "nid", "rid", "site", "uid", "leader"]:
		if out.has(k):
			out[k] = int(out[k])
	return out

static func _norm_offers(raw_offers: Array) -> Array:
	var out := []
	for ro in raw_offers:
		if ro is Dictionary:
			out.append({
				"dar": _ints(ro.get("dar", {})),
				"recibir": _ints(ro.get("recibir", {})),
			})
	return out

static func to_dict(w: World, ui_state: Dictionary = {}) -> Dictionary:
	var g := w.grid
	var pieces := []
	for i in g.piece.size():
		if g.piece[i] != "":
			pieces.append([i, g.piece[i], g.hp[i], g.piece_rot[i]])
	var bps := []
	for i in g.blueprints:
		var bp: Dictionary = g.blueprints[i]
		bps.append([i, bp["id"], bp["progress"], bp.get("hp", 20.0), bp.get("max_hp", 20.0), int(bp.get("rot", 0))])
	var ups := []
	for i in g.upgrades:
		ups.append([i, g.upgrades[i]["id"], g.upgrades[i]["progress"]])
	var ops := []
	for i in g.operators:
		ops.append([i, g.operators[i]])
	var chars := []
	for c in w.chars:
		var q := []
		for qo in c.order_queue:
			q.append(_serialize_order(qo))
		chars.append({
			"id": c.id, "name": c.char_name, "pos": _v2(c.pos),
			"max_hp": c.max_hp, "hp": c.hp, "max_stamina": c.max_stamina, "stamina": c.stamina, "fatigue": c.fatigue, "alive": c.alive,
			"dom": c.dominated, "manejo": c.manejo_defensas,
			"weapon": c.weapon, "armor": c.armor, "pack": c.pack,
			"ammo": c.ammo, "loot": c.loot,
			"follow_id": c.follow_id, "prefer_melee": c.prefer_melee,
			"work": c.work, "repair_acc": c.repair_acc, "cooldown": c.cooldown, "retreat_t": c.retreat_t,
			"dodge_t": c.dodge_t, "dodge_cd": c.dodge_cd, "dodge_dir": _v2(c.dodge_dir), "last_hit_t": c.last_hit_t,
			"order": _serialize_order(c.order), "queue": q,
		})
	var conts := []
	for id in w.containers:
		var c: LootContainer = w.containers[id]
		conts.append({
			"id": c.id, "pos": _v2(c.pos), "lugar": c.lugar, "ztier": c.zone_tier,
			"res": c.resources, "ammo": c.ammo, "items": c.items,
			"restock": c.restock_in, "reanim": c.reanimate_in,
			"body": c.is_body, "bname": c.body_name, "no_restock": c.no_restock,
		})
	var rec := []
	for r in w.recruits:
		rec.append({"id": r["id"], "pos": _v2(r["pos"]), "taken": r["taken"], "stats": r["stats"]})
	var blds := []
	for b in w.buildings:
		var r: Rect2i = b["rect"]
		blds.append([r.position.x, r.position.y, r.size.x, r.size.y, b["lugar"], int(b.get("facing", 0))])
	var sw := w.swarm
	var zs := []
	for i in sw.count:
		zs.append([
			sw.uid[i], sw.type_ids[sw.kind[i]], sw.mode[i], sw.state[i], sw.pos[i].x, sw.pos[i].y, sw.hp[i], sw.home[i].x, sw.home[i].y, sw.zone_r[i],
			sw.speed_mul[i], sw.cooldown[i], sw.slow_t[i], sw.slow_mul[i], sw.alert_pos[i].x, sw.alert_pos[i].y, sw.alert_t[i],
		])
	var sites := []
	for s in w.sites:
		sites.append(s["founded"])
	var comms := []
	for cm in w.communities:
		comms.append({
			"idx": cm["idx"], "id": cm["id"], "nombre": cm["nombre"], "faction": cm["faction"],
			"pos": _v2(cm["pos"]), "radio": cm["radio"], "hp": cm["hp"], "max_hp": cm["max_hp"],
			"alive": cm["alive"], "rel": cm["rel"], "ofertas": cm["ofertas"], "botin": cm["botin"],
			"recruited": cm["recruited"], "raid_t": cm["raid_t"],
			"max_guards": int(cm.get("max_guards", 2)), "guard_regen_t": float(cm.get("guard_regen_t", 90.0)),
		})
	var npcs_arr := []
	for n in w.npcs:
		npcs_arr.append({
			"id": n["id"], "cid": n["cid"], "pos": _v2(n["pos"]), "home": _v2(n["home"]),
			"hp": n["hp"], "max_hp": n["max_hp"], "alive": n["alive"], "faction": n["faction"],
			"dmg": n["dmg"], "range": n["range"], "cd": n["cd"], "is_raider": n["is_raider"],
			"last_hit_t": float(n.get("last_hit_t", -100.0)),
		})
	var nodes_arr := []
	for nid in w.resource_nodes:
		var nd: Dictionary = w.resource_nodes[nid]
		nodes_arr.append({
			"id": int(nd["id"]), "kind": str(nd["kind"]), "pos": _v2(nd["pos"]),
			"amount": int(nd["amount"]), "max": int(nd["max_amount"]), "respawn": float(nd["respawn_in"]),
		})
	var turrets_d := {}
	for ti in w._turrets:
		turrets_d[str(ti)] = float(w._turrets[ti])
	var producers_d := {}
	for pi in w._producers:
		producers_d[str(pi)] = float(w._producers[pi])
	var out := {
		"v": VERSION, "seed": w.seed_value, "time": w.game_time, "day_time": w.day_time, "was_night": w._was_night,
		"wave_n": w.wave_n, "next_wave_t": w.next_wave_t, "wave_angle": w.next_wave_angle,
		"wave_warned": w.wave_warned, "last_wave_size": w.last_wave_size,
		"reserve": w.reserve, "inventory": w.inventory, "explored": Marshalls.raw_to_base64(w.explored),
		"pieces": pieces, "blueprints": bps, "upgrades": ups, "operators": ops,
		"turrets": turrets_d, "producers": producers_d,
		"chars": chars, "containers": conts, "next_container": w._next_container_id,
		"nodes": nodes_arr, "next_node": w._next_node_id,
		"recruits": rec, "buildings": blds,
		"communities": comms, "npcs": npcs_arr, "next_npc": w._next_npc_id,
		"zombies": zs, "next_uid": sw._next_uid, "kills": sw.kills, "trap_kills": sw.trap_kills,
		"sites": sites, "food_acc": w._food_acc, "water_acc": w._water_acc, "starving": w._starving,
	}
	if not ui_state.is_empty():
		out["ui"] = ui_state
	return out

## Crea un World a partir de un guardado.
static func from_dict(data: Dictionary, d: Dictionary) -> World:
	if int(d.get("v", 0)) != VERSION:
		return null
	var exp_raw: PackedByteArray = Marshalls.base64_to_raw(str(d.get("explored", "")))
	var w := World.new(data, int(d.get("seed", 1)), false, false, true)
	var g := w.grid
	if exp_raw.size() != g.width * g.height:
		return null
	for p in d.get("pieces", []):
		if not (p is Array) or p.size() < 3:
			continue
		var i := int(p[0])
		if i < 0 or i >= g.piece.size():
			continue
		if i == g.central_idx:
			g.hp[i] = float(p[2])
			continue
		var pid := str(p[1])
		if not g.defs.has(pid):
			continue
		var prot := posmod(int(p[3]), 4) if p.size() >= 4 else 0
		g._put(i, pid, prot)
		g.hp[i] = float(p[2])
	for b in d.get("blueprints", []):
		if not (b is Array) or b.size() < 3:
			continue
		var bi := int(b[0])
		var bid := str(b[1])
		if bi >= 0 and bi < g.piece.size() and g.defs.has(bid):
			var def_bp_hp := maxf(float(g.defs[bid]["vida"]) * g.obra_vida_rel, 10.0)
			var cur_bp_hp := float(b[3]) if b.size() >= 4 else def_bp_hp
			var max_bp_hp := float(b[4]) if b.size() >= 5 else def_bp_hp
			var brot := posmod(int(b[5]), 4) if b.size() >= 6 else 0
			g.blueprints[bi] = {"id": bid, "progress": float(b[2]), "hp": cur_bp_hp, "max_hp": max_bp_hp, "rot": brot}
	for u in d.get("upgrades", []):
		if not (u is Array) or u.size() < 3:
			continue
		var ui := int(u[0])
		var uid := str(u[1])
		if ui >= 0 and ui < g.piece.size() and g.defs.has(uid):
			g.upgrades[ui] = {"id": uid, "progress": float(u[2])}
	for o in d.get("operators", []):
		if not (o is Array) or o.size() < 2:
			continue
		var oi := int(o[0])
		if oi >= 0 and oi < g.piece.size():
			g.operators[oi] = int(o[1])
	for tk in d.get("turrets", {}):
		var ti := int(tk)
		if w._turrets.has(ti):
			w._turrets[ti] = float(d["turrets"][tk])
	for pk in d.get("producers", {}):
		var pi := int(pk)
		if w._producers.has(pi):
			w._producers[pi] = float(d["producers"][pk])
	g.version += 1
	g.cell_changed.emit(0)
	var saved_sites: Array = d.get("sites", [])
	for k in mini(w.sites.size(), saved_sites.size()):
		w.sites[k]["founded"] = bool(saved_sites[k])
		if w.sites[k]["founded"]:
			g.add_base(w.world_cell(w.sites[k]["pos"]), w.bal["bases"]["puesto"]["radio_construccion"])
	w.buildings.clear()
	w._rasterize_rivers_and_bridges()
	for b in d.get("buildings", []):
		if not (b is Array) or b.size() < 5:
			continue
		var rect := Rect2i(int(b[0]), int(b[1]), int(b[2]), int(b[3]))
		var facing := posmod(int(b[5]), 4) if b.size() >= 6 else 0
		w.buildings.append({"rect": rect, "lugar": b[4], "facing": facing})
		w._mark_building_walls(rect, facing)
	w._sync_nav_terrain()
	for cd in d.get("chars", []):
		var c := Character.new()
		c.id = int(cd["id"])
		c.char_name = cd["name"]
		c.pos = _fv(cd["pos"])
		c.max_hp = float(cd["max_hp"])
		c.hp = float(cd["hp"])
		c.max_stamina = float(cd.get("max_stamina", 100.0))
		c.stamina = float(cd.get("stamina", c.max_stamina))
		c.fatigue = float(cd.get("fatigue", 0.0))
		c.alive = bool(cd["alive"])
		c.dominated = cd["dom"]
		c.manejo_defensas = int(cd["manejo"])
		c.weapon = cd["weapon"]
		c.armor = cd["armor"]
		c.pack = cd["pack"]
		c.ammo = _ints(cd["ammo"])
		c.loot = _ints(cd["loot"])
		c.follow_id = int(cd.get("follow_id", -1))
		c.prefer_melee = bool(cd.get("prefer_melee", false))
		var ord: Dictionary = _deserialize_order(cd.get("order", {"type": "idle"}))
		c.set_order(ord, true)
		c.work = float(cd.get("work", 0.0))
		c.repair_acc = float(cd.get("repair_acc", 0.0))
		c.cooldown = float(cd.get("cooldown", 0.0))
		c.retreat_t = float(cd.get("retreat_t", 0.0))
		c.dodge_t = float(cd.get("dodge_t", 0.0))
		c.dodge_cd = float(cd.get("dodge_cd", 0.0))
		if cd.has("dodge_dir") and cd["dodge_dir"] is Array and cd["dodge_dir"].size() >= 2:
			c.dodge_dir = _fv(cd["dodge_dir"])
		c.last_hit_t = float(cd.get("last_hit_t", -100.0))
		for qo in cd.get("queue", []):
			c.order_queue.append(_deserialize_order(qo))
		if c.alive and ord.get("type", "") in ["move", "attack_move"] and ord.has("dest"):
			w._plan(c, ord["dest"])
		w.chars.append(c)
		w._deposit_t[c.id] = World.DEPOSIT_EVERY
	for oi in g.operators.keys():
		var op_cid := int(g.operators[oi])
		var op_piece := g.piece[oi] if (oi >= 0 and oi < g.piece.size()) else ""
		if op_piece == "" or not g.defs.get(op_piece, {}).get("requiere_operador", false) or op_cid < 0 or op_cid >= w.chars.size() or not w.chars[op_cid].alive:
			g.operators.erase(oi)
	w.containers.clear()
	for cd in d.get("containers", []):
		var c := LootContainer.new()
		c.id = int(cd["id"])
		c.pos = _fv(cd["pos"])
		c.lugar = cd["lugar"]
		c.zone_tier = int(cd.get("ztier", 1))
		c.resources = _ints(cd["res"])
		c.ammo = _ints(cd["ammo"])
		c.items = cd["items"]
		c.restock_in = float(cd["restock"])
		c.reanimate_in = float(cd.get("reanim", -1.0))
		c.is_body = bool(cd["body"])
		c.body_name = cd["bname"]
		c.no_restock = bool(cd.get("no_restock", false))
		w.containers[c.id] = c
	w._next_container_id = int(d.get("next_container", 1))
	w.resource_nodes.clear()
	for nd in d.get("nodes", []):
		var nid := int(nd["id"])
		w.resource_nodes[nid] = {
			"id": nid, "kind": str(nd["kind"]), "pos": _fv(nd["pos"]),
			"amount": int(nd["amount"]), "max_amount": int(nd.get("max", nd["amount"])),
			"respawn_in": float(nd.get("respawn", -1.0)),
		}
	w._next_node_id = int(d.get("next_node", 1))
	if not d.has("nodes"):
		w.ensure_resource_nodes()
	w.recruits.clear()
	for r in d.get("recruits", []):
		var st: Dictionary = r["stats"]
		w.recruits.append({"id": int(r["id"]), "pos": _fv(r["pos"]), "taken": bool(r["taken"]),
			"stats": {"vida": int(st["vida"]), "armas": st["armas"], "manejo": int(st["manejo"])}})
	w.communities.clear()
	if d.has("communities"):
		for cm in d["communities"]:
			w.communities.append({
				"idx": int(cm["idx"]), "id": str(cm["id"]), "nombre": str(cm["nombre"]), "faction": str(cm["faction"]),
				"pos": _fv(cm["pos"]), "radio": float(cm["radio"]), "hp": float(cm["hp"]), "max_hp": float(cm["max_hp"]),
				"alive": bool(cm["alive"]), "rel": int(cm["rel"]), "ofertas": _norm_offers(cm.get("ofertas", [])),
				"botin": _ints(cm.get("botin", {})), "recruited": bool(cm.get("recruited", false)),
				"raid_t": float(cm.get("raid_t", 200.0)),
				"max_guards": int(cm.get("max_guards", 2)), "guard_regen_t": float(cm.get("guard_regen_t", 90.0)),
			})
		w.npcs.clear()
		for n in d.get("npcs", []):
			w.npcs.append({
				"id": int(n["id"]), "cid": int(n["cid"]), "pos": _fv(n["pos"]), "home": _fv(n["home"]),
				"hp": float(n["hp"]), "max_hp": float(n["max_hp"]), "alive": bool(n["alive"]), "faction": str(n["faction"]),
				"dmg": float(n["dmg"]), "range": float(n["range"]), "cd": float(n["cd"]), "is_raider": bool(n.get("is_raider", false)),
				"last_hit_t": float(n.get("last_hit_t", -100.0)),
			})
		w._next_npc_id = int(d.get("next_npc", 1))
	else:
		w._build_communities()
	w.swarm.clear()
	var max_uid := 0
	for z in d.get("zombies", []):
		if not (z is Array) or z.size() < 10:
			continue
		var ztype := str(z[1])
		if not w.swarm.type_ids.has(ztype):
			continue
		w.swarm.add(ztype, Vector2(float(z[4]), float(z[5])), int(z[2]), Vector2(float(z[7]), float(z[8])), float(z[9]))
		var i := w.swarm.count - 1
		var zuid := int(z[0])
		w.swarm.uid[i] = zuid
		w.swarm.state[i] = int(z[3])
		w.swarm.hp[i] = float(z[6])
		if z.size() >= 17:
			w.swarm.speed_mul[i] = float(z[10])
			w.swarm.cooldown[i] = float(z[11])
			w.swarm.slow_t[i] = float(z[12])
			w.swarm.slow_mul[i] = float(z[13])
			w.swarm.alert_pos[i] = Vector2(float(z[14]), float(z[15]))
			w.swarm.alert_t[i] = float(z[16])
		if zuid > max_uid:
			max_uid = zuid
	w.swarm._next_uid = maxi(int(d.get("next_uid", 1)), max_uid + 1)
	w.swarm.rebuild_index()
	w.swarm.kills = int(d.get("kills", 0))
	w.swarm.trap_kills = int(d.get("trap_kills", 0))
	w.reserve = _ints(d.get("reserve", {}))
	if w.reserve.has("materiales"):
		var legacy_mat: int = int(w.reserve.get("materiales", 0))
		w.reserve.erase("materiales")
		if legacy_mat > 0:
			var w_part := int(ceil(float(legacy_mat) * 0.5))
			var s_part := int(floor(float(legacy_mat) * 0.35))
			var m_part := maxi(legacy_mat - w_part - s_part, 0)
			w.reserve["madera"] = int(w.reserve.get("madera", 0)) + w_part
			w.reserve["piedra"] = int(w.reserve.get("piedra", 0)) + s_part
			w.reserve["metal"] = int(w.reserve.get("metal", 0)) + m_part
	w.inventory = d.get("inventory", [])
	w.explored = exp_raw
	w.recount_explored()
	w.game_time = float(d.get("time", 0.0))
	w.day_time = float(d.get("day_time", w.day_time))
	w._was_night = bool(d.get("was_night", w.is_night()))
	w.wave_n = int(d.get("wave_n", 0))
	w.next_wave_t = float(d.get("next_wave_t", 90.0))
	w.next_wave_angle = float(d.get("wave_angle", w.next_wave_angle))
	w.wave_warned = bool(d.get("wave_warned", false))
	w.last_wave_size = int(d.get("last_wave_size", 0))
	w._food_acc = float(d.get("food_acc", 0.0))
	w._water_acc = float(d.get("water_acc", 0.0))
	w._starving = bool(d.get("starving", false))
	w._recompute_field()
	w._update_fog(true)
	return w
