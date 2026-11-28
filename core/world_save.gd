class_name WorldSave
extends RefCounted
## Serializa el estado del core a un Dictionary compatible con JSON y lo restaura.
## Las órdenes en curso se descartan al cargar (los personajes quedan quietos), salvo ocupar un puesto.

const VERSION := 1

static func _v2(v: Vector2) -> Array:
	return [v.x, v.y]

static func _fv(a: Array) -> Vector2:
	return Vector2(a[0], a[1])

static func _ints(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = int(d[k])
	return out

static func to_dict(w: World) -> Dictionary:
	var g := w.grid
	var pieces := []
	for i in g.piece.size():
		if g.piece[i] != "":
			pieces.append([i, g.piece[i], g.hp[i]])
	var bps := []
	for i in g.blueprints:
		bps.append([i, g.blueprints[i]["id"], g.blueprints[i]["progress"]])
	var ups := []
	for i in g.upgrades:
		ups.append([i, g.upgrades[i]["id"], g.upgrades[i]["progress"]])
	var ops := []
	for i in g.operators:
		ops.append([i, g.operators[i]])
	var chars := []
	for c in w.chars:
		var order := {"type": "idle"}
		if c.order["type"] == "operate":
			order = {"type": "operate", "i": c.order["i"]}
		chars.append({"id": c.id, "name": c.char_name, "pos": _v2(c.pos), "max_hp": c.max_hp, "hp": c.hp, "alive": c.alive,
			"dom": c.dominated, "manejo": c.manejo_defensas, "weapon": c.weapon, "armor": c.armor, "pack": c.pack,
			"ammo": c.ammo, "loot": c.loot, "order": order})
	var conts := []
	for id in w.containers:
		var c: LootContainer = w.containers[id]
		conts.append({"id": c.id, "pos": _v2(c.pos), "lugar": c.lugar, "res": c.resources, "ammo": c.ammo, "items": c.items,
			"restock": c.restock_in, "body": c.is_body, "bname": c.body_name})
	var rec := []
	for r in w.recruits:
		rec.append({"id": r["id"], "pos": _v2(r["pos"]), "taken": r["taken"], "stats": r["stats"]})
	var blds := []
	for b in w.buildings:
		var r: Rect2i = b["rect"]
		blds.append([r.position.x, r.position.y, r.size.x, r.size.y, b["lugar"]])
	var sw := w.swarm
	var zs := []
	for i in sw.count:
		zs.append([sw.uid[i], sw.type_ids[sw.kind[i]], sw.mode[i], sw.state[i], sw.pos[i].x, sw.pos[i].y, sw.hp[i], sw.home[i].x, sw.home[i].y, sw.zone_r[i]])
	var sites := []
	for s in w.sites:
		sites.append(s["founded"])
	return {
		"v": VERSION, "seed": w.seed_value, "time": w.game_time, "wave_n": w.wave_n, "next_wave_t": w.next_wave_t,
		"wave_angle": w.next_wave_angle, "wave_warned": w.wave_warned, "last_wave_size": w.last_wave_size,
		"reserve": w.reserve, "inventory": w.inventory, "explored": Marshalls.raw_to_base64(w.explored),
		"pieces": pieces, "blueprints": bps, "upgrades": ups, "operators": ops,
		"chars": chars, "containers": conts, "next_container": w._next_container_id, "recruits": rec, "buildings": blds,
		"zombies": zs, "next_uid": sw._next_uid, "kills": sw.kills, "trap_kills": sw.trap_kills, "sites": sites,
		"food_acc": w._food_acc, "water_acc": w._water_acc,
	}

## Crea un World a partir de un guardado.
static func from_dict(data: Dictionary, d: Dictionary) -> World:
	var w := World.new(data, int(d["seed"]), false, false)
	var g := w.grid
	w.chars.clear()
	w._deposit_t.clear()
	for p in d["pieces"]:
		var i := int(p[0])
		if i == g.central_idx:
			g.hp[i] = p[2]
			continue
		g._put(i, p[1])
		g.hp[i] = p[2]
	for b in d["blueprints"]:
		g.blueprints[int(b[0])] = {"id": b[1], "progress": float(b[2])}
	for u in d.get("upgrades", []):
		g.upgrades[int(u[0])] = {"id": u[1], "progress": float(u[2])}
	for o in d["operators"]:
		g.operators[int(o[0])] = int(o[1])
	g.version += 1
	g.cell_changed.emit(0)
	for k in w.sites.size():
		w.sites[k]["founded"] = bool(d["sites"][k])
		if w.sites[k]["founded"]:
			g.add_base(w.world_cell(w.sites[k]["pos"]), w.bal["bases"]["puesto"]["radio_construccion"])
	for cd in d["chars"]:
		var c := Character.new()
		c.id = int(cd["id"])
		c.char_name = cd["name"]
		c.pos = _fv(cd["pos"])
		c.max_hp = cd["max_hp"]
		c.hp = cd["hp"]
		c.alive = cd["alive"]
		c.dominated = cd["dom"]
		c.manejo_defensas = int(cd["manejo"])
		c.weapon = cd["weapon"]
		c.armor = cd["armor"]
		c.pack = cd["pack"]
		c.ammo = _ints(cd["ammo"])
		c.loot = _ints(cd["loot"])
		if cd["order"]["type"] == "operate":
			c.order = {"type": "operate", "i": int(cd["order"]["i"])}
		w.chars.append(c)
		w._deposit_t[c.id] = World.DEPOSIT_EVERY
	w.containers.clear()
	for cd in d["containers"]:
		var c := LootContainer.new()
		c.id = int(cd["id"])
		c.pos = _fv(cd["pos"])
		c.lugar = cd["lugar"]
		c.resources = _ints(cd["res"])
		c.ammo = _ints(cd["ammo"])
		c.items = cd["items"]
		c.restock_in = cd["restock"]
		c.is_body = cd["body"]
		c.body_name = cd["bname"]
		w.containers[c.id] = c
	w._next_container_id = int(d["next_container"])
	w.recruits.clear()
	for r in d["recruits"]:
		var st: Dictionary = r["stats"]
		w.recruits.append({"id": int(r["id"]), "pos": _fv(r["pos"]), "taken": r["taken"],
			"stats": {"vida": int(st["vida"]), "armas": st["armas"], "manejo": int(st["manejo"])}})
	w.buildings.clear()
	for b in d["buildings"]:
		w.buildings.append({"rect": Rect2i(int(b[0]), int(b[1]), int(b[2]), int(b[3])), "lugar": b[4]})
	w.swarm.clear()
	for z in d["zombies"]:
		var u := w.swarm.add(z[1], Vector2(z[4], z[5]), int(z[2]), Vector2(z[7], z[8]), float(z[9]))
		var i := w.swarm.index_of(u)
		w.swarm.uid[i] = int(z[0])
		w.swarm.state[i] = int(z[3])
		w.swarm.hp[i] = z[6]
	w.swarm._next_uid = int(d["next_uid"])
	w.swarm.kills = int(d["kills"])
	w.swarm.trap_kills = int(d.get("trap_kills", 0))
	w.reserve = _ints(d["reserve"])
	w.inventory = d["inventory"]
	w.explored = Marshalls.base64_to_raw(d["explored"])
	w.game_time = d["time"]
	w.wave_n = int(d["wave_n"])
	w.next_wave_t = d["next_wave_t"]
	w.next_wave_angle = float(d.get("wave_angle", w.next_wave_angle))
	w.wave_warned = d["wave_warned"]
	w.last_wave_size = int(d["last_wave_size"])
	w._food_acc = d["food_acc"]
	w._water_acc = d["water_acc"]
	w._recompute_field()
	w._update_fog()
	return w
