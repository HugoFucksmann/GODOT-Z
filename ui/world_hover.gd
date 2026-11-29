class_name WorldHover
extends RefCounted
## Proveedor desacoplado de tooltips para entidades 3D bajo el cursor.
## Resuelve prioridad de selección (personajes -> zombis -> NPCs -> reclutas -> botín -> nodos -> sitios -> comunidades -> piezas -> edificios)
## devolviendo un Dictionary estándar consumido por WorldTooltip.

const ORDER_NAMES := {
	"idle": "Disponible", "hold": "Posición de guardia", "follow": "Escoltando",
	"move": "En camino", "attack_move": "Avanzando al ataque", "attack": "Atacando",
	"attack_npc": "Combatiendo", "loot": "Saqueando", "gather": "Recolectando",
	"build": "Construyendo", "upgrade": "Mejorando", "repair": "Reparando",
	"operate": "Operando torre", "recruit": "Reclutando", "found": "Fundando puesto",
}

const NODE_NAMES := {
	"madera": "Árbol (Madera)",
	"piedra": "Roca (Hormigón)",
	"metal": "Chatarra (Metal)",
}


static func resolve(v, screen_mp: Vector2, tile_p: Vector2) -> Dictionary:
	if v == null or v.world == null or v._cam == null:
		return {}
	var res := _hover_char(v, screen_mp)
	if not res.is_empty():
		return res
	res = _hover_zombie(v, screen_mp, tile_p)
	if not res.is_empty():
		return res
	res = _hover_npc(v, screen_mp, tile_p)
	if not res.is_empty():
		return res
	res = _hover_recruit(v, screen_mp, tile_p)
	if not res.is_empty():
		return res
	res = _hover_container(v, screen_mp, tile_p)
	if not res.is_empty():
		return res
	res = _hover_node(v, screen_mp, tile_p)
	if not res.is_empty():
		return res
	res = _hover_site(v, screen_mp, tile_p)
	if not res.is_empty():
		return res
	res = _hover_community(v, screen_mp, tile_p)
	if not res.is_empty():
		return res
	res = _hover_grid(v, tile_p)
	if not res.is_empty():
		return res
	return _hover_building(v, tile_p)


static func _hover_char(v, screen_mp: Vector2) -> Dictionary:
	var cid: int = WorldViewInput.pick_char_at_screen(v, screen_mp, 26.0)
	if cid < 0 or cid >= v.world.chars.size():
		return {}
	var c: Character = v.world.chars[cid]
	var w: World = v.world
	var is_pilot: bool = cid == v.controlled_id
	var in_tower := w.is_operating(c)
	var role := "Principal" if is_pilot else ("Escolta" if c.follow_id == v.controlled_id and c.follow_id >= 0 else "Superviviente")
	var ord_txt: String = ORDER_NAMES.get(str(c.order.get("type", "idle")), "Activo")

	var lines: Array[String] = []
	lines.append("Vida: %d / %d · Estamina: %d%%" % [int(ceil(c.hp)), int(round(c.max_hp)), int(round(100.0 * c.stamina / maxf(c.max_stamina, 1.0)))])
	if in_tower:
		var ti := int(c.order.get("i", -1))
		var tname := "Torre"
		if ti >= 0 and ti < w.grid.piece.size() and w.grid.defs.has(w.grid.piece[ti]):
			tname = str(w.grid.defs[w.grid.piece[ti]]["nombre"])
		lines.append("En puesto: %s (x%.2f daño)" % [tname, w.operator_multiplier(c)])
	elif c.prefer_melee:
		var wname := "Puños"
		if c.weapon != "" and w.items.has(c.weapon) and not w.items[c.weapon]["def"].has("municion"):
			wname = str(w.items[c.weapon]["def"]["nombre"])
		lines.append("Arma: %s (modo cuerpo a cuerpo)" % wname)
	elif c.weapon != "" and w.items.has(c.weapon):
		var wd: Dictionary = w.items[c.weapon]["def"]
		if wd.has("municion"):
			var ammo_cnt := int(c.ammo.get(wd["municion"], 0))
			if ammo_cnt <= 0:
				lines.append("Arma: Puños (%s sin balas)" % wd["nombre"])
			else:
				lines.append("Arma: %s (%d %s)" % [wd["nombre"], ammo_cnt, str(wd["municion"]).replace("balas_", "balas ")])
		else:
			lines.append("Arma: %s" % wd["nombre"])
	else:
		lines.append("Arma: Desarmado (puños)")
	var arm_red := int(round(w.armor_reduction(c) * 100.0))
	var load_txt := "Mochila: %.1f / %.0f" % [w.carried_weight(c), w.capacity(c)]
	if w.is_encumbered(c):
		load_txt += " [CARGADO]"
	if arm_red > 0:
		load_txt += " · Armadura -%d%%" % arm_red
	lines.append(load_txt)
	var fat_pct := int(round(100.0 * c.fatigue / maxf(c.max_stamina, 1.0)))
	if fat_pct >= 5:
		lines.append("Fatiga: %d%%" % fat_pct)

	var is_escort: bool = not is_pilot and c.follow_id == v.controlled_id and c.follow_id >= 0
	var hint_txt := "Movete o pulsá Guardia para bajar de la torre" if in_tower else ("PJ principal · Flechas o WASD para mover" if is_pilot else ("Clic der. / doble clic: tomar control · Shift+clic: dejar de escoltar" if is_escort else "Clic izq./der.: tomar control · Shift+clic: escoltar"))
	return {
		"key": "char:%d" % cid,
		"title": "%s%s" % [c.char_name, " ★" if is_pilot else ""],
		"subtitle": "%s · %s" % [role, ord_txt],
		"accent": WorldView.CHAR_COLORS[cid % 6],
		"lines": lines,
		"hint": hint_txt,
	}


static func _hover_zombie(v, screen_mp: Vector2, tile_p: Vector2) -> Dictionary:
	var w: World = v.world
	var sw: ZombieSwarm = w.swarm
	var vis_arr: PackedByteArray = w.visible
	var gw: int = w.grid.width
	var gh: int = w.grid.height
	var best_i := -1
	var bd_px := 28.0
	var bd2 := 0.85 * 0.85
	var best_tile_i := -1
	if sw._sp_w > 0 and sw._sp_h > 0:
		var rad := 4.5
		var x0 := clampi(int(floor(tile_p.x - rad)), 0, sw._sp_w - 1)
		var x1 := clampi(int(floor(tile_p.x + rad)), 0, sw._sp_w - 1)
		var y0 := clampi(int(floor(tile_p.y - rad)), 0, sw._sp_h - 1)
		var y1 := clampi(int(floor(tile_p.y + rad)), 0, sw._sp_h - 1)
		for cy in range(y0, y1 + 1):
			var row := cy * sw._sp_w
			for cx in range(x0, x1 + 1):
				if vis_arr[cy * gw + cx] == 0:
					continue
				var i := sw._cell_head[row + cx]
				while i >= 0:
					var zp := sw.pos[i]
					var d_px := WorldViewInput.screen_pos(v, zp, 0.85).distance_to(screen_mp)
					if d_px < bd_px:
						bd_px = d_px
						best_i = i
					var d2 := (zp - tile_p).length_squared()
					if d2 < bd2:
						bd2 = d2
						best_tile_i = i
					i = sw._znext[i]
		if best_i < 0:
			best_i = best_tile_i
	else:
		for i in sw.count:
			var zp := sw.pos[i]
			var cx := clampi(int(zp.x), 0, gw - 1)
			var cy := clampi(int(zp.y), 0, gh - 1)
			if vis_arr[cy * gw + cx] == 0:
				continue
			var d_px := WorldViewInput.screen_pos(v, zp, 0.85).distance_to(screen_mp)
			if d_px < bd_px:
				bd_px = d_px
				best_i = i
			var d2 := (zp - tile_p).length_squared()
			if d2 < bd2:
				bd2 = d2
				best_tile_i = i
		if best_i < 0:
			best_i = best_tile_i
	if best_i < 0:
		return {}

	var k := sw.kind[best_i]
	var ztypes: Array = w.data["zombies"]
	var zd: Dictionary = ztypes[k] if (k >= 0 and k < ztypes.size()) else {}
	var zname := str(zd.get("nombre", "Zombie"))
	var boss := sw.is_boss(best_i)
	var mode_tag := "Oleada" if sw.mode[best_i] == ZombieSwarm.Mode.WAVE else "Mapa"
	var st_tag := "Persiguiendo" if sw.state[best_i] == 1 else "Vagando"
	var lines: Array[String] = [
		"Vida: %d / %d" % [int(ceil(sw.hp[best_i])), int(round(sw.max_hp_of(best_i)))],
		"Daño: %d · Velocidad: %.1f t/s" % [int(zd.get("danio", 0)), float(zd.get("velocidad", 1.0)) * sw.speed_mul[best_i]],
	]
	if sw.slow_t[best_i] > 0.0:
		lines.append("Ralentizado (%d%%)" % int(round((1.0 - sw.slow_mul[best_i]) * 100.0)))

	return {
		"key": "zombie:%d" % sw.uid[best_i],
		"title": "%s%s" % [zname, " [JEFE]" if boss else ""],
		"subtitle": "Infectado (%s) · %s" % [mode_tag, st_tag],
		"accent": Color(1.0, 0.72, 0.18) if boss else Color(0.95, 0.34, 0.28),
		"lines": lines,
		"hint": "Clic der.: atacar · Clic izq.: disparar (control directo)",
	}


static func _hover_npc(v, screen_mp: Vector2, tile_p: Vector2) -> Dictionary:
	var w: World = v.world
	var best_npc: Dictionary = {}
	var bd_px := 30.0
	for npc in w.npcs:
		if not npc["alive"]:
			continue
		var np: Vector2 = npc["pos"]
		if not w.cell_visible(w.cell_of(np)):
			continue
		var d_px := WorldViewInput.screen_pos(v, np, 0.85).distance_to(screen_mp)
		if d_px < bd_px:
			bd_px = d_px
			best_npc = npc
	if best_npc.is_empty():
		for npc in w.npcs:
			if npc["alive"] and w.cell_visible(w.cell_of(npc["pos"])) and npc["pos"].distance_to(tile_p) < 1.0:
				best_npc = npc
				break
	if best_npc.is_empty():
		return {}

	var fac := str(best_npc["faction"])
	var cid := int(best_npc.get("cid", -1))
	var cname := str(w.communities[cid]["nombre"]) if (cid >= 0 and cid < w.communities.size()) else "Comunidad"
	var role := "Saqueador hostil" if bool(best_npc.get("is_raider", false)) else ("Guardia (%s)" % fac.capitalize())
	return {
		"key": "npc:%d" % int(best_npc["id"]),
		"title": "%s — %s" % [cname, role],
		"subtitle": "Facción: %s" % fac.capitalize(),
		"accent": Art.faction_color(fac),
		"lines": [
			"Vida: %d / %d" % [int(ceil(float(best_npc["hp"]))), int(round(float(best_npc["max_hp"])))],
			"Daño: %d · Alcance: %.1f" % [int(round(float(best_npc["dmg"]))), float(best_npc["range"])],
		],
		"hint": "Clic der.: atacar objetivo" if fac == "hostil" else "Clic der.: abrir comercio y diplomacia",
	}


static func _hover_recruit(v, screen_mp: Vector2, tile_p: Vector2) -> Dictionary:
	var w: World = v.world
	for r in w.recruits:
		if r["taken"]:
			continue
		var rp: Vector2 = r["pos"]
		if not w.cell_visible(w.cell_of(rp)):
			continue
		if WorldViewInput.screen_pos(v, rp, 0.85).distance_to(screen_mp) < 32.0 or rp.distance_to(tile_p) < 1.0:
			var st: Dictionary = r["stats"]
			var cost: Dictionary = w.data["personajes"]["reclutas"]["costo"]
			var ok := w.can_afford(cost)
			return {
				"key": "recruit:%d" % int(r["id"]),
				"title": "Superviviente reclutable",
				"subtitle": "Vida %d · Manejo defensas %d" % [int(st["vida"]), int(st["manejo"])],
				"accent": Color(0.42, 0.94, 0.64),
				"lines": [
					"Domina: %s" % ", ".join(st["armas"]),
					"Costo: %s (%s)" % [v._fmt_cost(cost), "Disponible" if ok else "Faltan materiales"],
				],
				"hint": "Clic der.: enviar personaje a reclutar",
			}
	return {}


static func _container_summary(c: LootContainer) -> String:
	var parts: Array[String] = []
	for k in c.resources:
		parts.append("%d %s" % [int(c.resources[k]), str(k)])
	for k in c.ammo:
		parts.append("%d %s" % [int(c.ammo[k]), str(k).replace("balas_", "balas ")])
	if not c.items.is_empty():
		parts.append("%d equipo(s)" % c.items.size())
	return ", ".join(parts) if not parts.is_empty() else "Vacío"


static func _hover_container(v, screen_mp: Vector2, tile_p: Vector2) -> Dictionary:
	var w: World = v.world
	for cid in w.containers:
		var c: LootContainer = w.containers[cid]
		var cell := w.cell_of(c.pos)
		var can_see := (c.is_body and w.cell_explored(cell)) or w.cell_visible(cell)
		if not can_see:
			continue
		if WorldViewInput.screen_pos(v, c.pos, 0.4).distance_to(screen_mp) < 30.0 or c.pos.distance_to(tile_p) < 0.95:
			var empty := c.is_empty()
			var lines: Array[String] = []
			if c.is_body:
				lines.append("Botín: %s" % _container_summary(c))
				if c.reanimate_in > 0.0:
					lines.append("¡Alerta! Se reanima en %.0fs si no lo saqueás" % c.reanimate_in)
				return {
					"key": "body:%d" % cid,
					"title": c.body_name if c.body_name != "" else "Cuerpo caído",
					"subtitle": "Cuerpo saqueable",
					"accent": Color(0.95, 0.56, 0.28),
					"lines": lines,
					"hint": "Clic der.: saquear cuerpo",
				}
			if empty:
				if c.restock_in > 0.0:
					var restock_txt := "Reposición estimada en %.0fs" % c.restock_in
					if bool(w.bal.get("exploracion", {}).get("reposicion_botin_pausa_si_hay_personajes_cerca", true)):
						for ch in w.chars:
							if ch.alive and ch.pos.distance_to(c.pos) < 15.0:
								restock_txt += " (pausada: personaje cerca)"
								break
					lines.append(restock_txt)
				else:
					lines.append("Sin reposición automática" if c.no_restock else "Contenedor vacío")
			else:
				lines.append("Contiene: %s" % _container_summary(c))
			return {
				"key": "crate:%d" % cid,
				"title": "Caja — %s" % c.lugar.replace("_", " ").capitalize(),
				"subtitle": "Zona Tier %d · %s" % [c.zone_tier, "Vacía" if empty else "Con botín"],
				"accent": Color(0.58, 0.62, 0.66) if empty else Color(0.96, 0.80, 0.34),
				"lines": lines,
				"hint": "" if empty else "Clic der.: enviar a saquear",
			}
	return {}


static func _hover_node(v, screen_mp: Vector2, tile_p: Vector2) -> Dictionary:
	var w: World = v.world
	for nid in w.resource_nodes:
		var nd: Dictionary = w.resource_nodes[nid]
		if int(nd.get("amount", 0)) <= 0 or not w.cell_explored(w.cell_of(nd["pos"])):
			continue
		if WorldViewInput.screen_pos(v, nd["pos"], 0.45).distance_to(screen_mp) < 30.0 or nd["pos"].distance_to(tile_p) < 1.0:
			var kind := str(nd["kind"])
			return {
				"key": "node:%d" % int(nid),
				"title": NODE_NAMES.get(kind, kind.capitalize()),
				"subtitle": "Nodo de recolección",
				"accent": Color(0.56, 0.86, 0.48) if kind == "madera" else (Color(0.75, 0.78, 0.82) if kind == "piedra" else Color(0.55, 0.78, 0.96)),
				"lines": [
					"Disponible: %d / %d" % [int(nd["amount"]), int(nd.get("max_amount", nd["amount"]))],
				],
				"hint": "Clic der.: enviar personaje a recolectar",
			}
	return {}


static func _hover_site(v, screen_mp: Vector2, tile_p: Vector2) -> Dictionary:
	var w: World = v.world
	for st in w.sites:
		if st["founded"] or not w.cell_explored(w.world_cell(st["pos"])):
			continue
		if WorldViewInput.screen_pos(v, st["pos"], 1.0).distance_to(screen_mp) < 36.0 or st["pos"].distance_to(tile_p) < 1.5:
			var cost: Dictionary = w.next_outpost_cost()
			var ok := w.can_afford(cost)
			var clear := w.site_cleared(st)
			return {
				"key": "site:%d" % int(st["id"]),
				"title": "Sitio: %s" % st["nombre"],
				"subtitle": "Puesto avanzado disponible",
				"accent": Color(0.38, 0.78, 0.98),
				"lines": [
					"Costo fundar: %s (%s)" % [v._fmt_cost(cost), "Listo" if ok else "Faltan materiales"],
					"Estado: Zona despejada" if clear else "Estado: ¡Hay zombies en la zona!",
				],
				"hint": "Clic der.: enviar personaje a fundar puesto",
			}
	return {}


static func _hover_community(v, screen_mp: Vector2, tile_p: Vector2) -> Dictionary:
	var w: World = v.world
	for cm in w.communities:
		if not w.cell_explored(w.cell_of(cm["pos"])):
			continue
		if WorldViewInput.screen_pos(v, cm["pos"], 1.0).distance_to(screen_mp) < 36.0 or cm["pos"].distance_to(tile_p) < 2.0:
			var fac := str(cm["faction"])
			var alive := bool(cm["alive"])
			var lines: Array[String] = []
			if alive:
				lines.append("Relación: %d / 100 · Defensas: %d / %d" % [int(cm["rel"]), int(ceil(float(cm["hp"]))), int(round(float(cm["max_hp"])))])
				if fac == "hostil":
					lines.append("Atacan a la vista y lanzan incursiones.")
				else:
					lines.append("Ofertas de trueque activas: %d" % cm.get("ofertas", []).size())
			else:
				lines.append("Campamento desmantelado.")
			return {
				"key": "comm:%d" % int(cm["idx"]),
				"title": str(cm["nombre"]),
				"subtitle": "Comunidad %s" % ("Desmantelada" if not alive else fac.capitalize()),
				"accent": Art.faction_color(fac) if alive else Color(0.55, 0.55, 0.55),
				"lines": lines,
				"hint": "Clic der.: abrir comercio y diplomacia" if (alive and fac != "hostil") else "",
			}
	return {}


static func _hover_grid(v, tile_p: Vector2) -> Dictionary:
	var w: World = v.world
	var g: Grid = w.grid
	var cell := w.cell_of(tile_p)
	if not g.in_bounds(cell.x, cell.y):
		return {}
	var i := g.idx(cell.x, cell.y)
	if g.blueprints.has(i) and w.cell_explored(cell):
		var bp: Dictionary = g.blueprints[i]
		var pid := str(bp["id"])
		var d: Dictionary = g.defs[pid]
		var need := maxf(float(d.get("tiempo_construccion", 1.0)), 0.1)
		var pct := int(round(100.0 * clampf(float(bp["progress"]) / need, 0.0, 1.0)))
		return {
			"key": "bp:%d" % i,
			"title": "Obra: %s" % d["nombre"],
			"subtitle": "Construcción en curso (%d%%)" % pct,
			"accent": Color(1.0, 0.85, 0.25),
			"lines": ["Vida de obra: %d / %d" % [int(ceil(float(bp.get("hp", 20)))), int(round(float(bp.get("max_hp", 20))))]],
			"hint": "Clic der.: enviar personaje a construir",
		}

	var pid := g.piece[i]
	if pid == "":
		return {}
	if pid != Grid.CENTRAL_ID and pid != "puesto" and not w.cell_explored(cell):
		return {}
	var d: Dictionary = g.defs.get(pid, {})
	if d.is_empty():
		return {}
	var max_hp := g.max_hp(pid)
	var cur_hp := g.hp[i]
	var lines: Array[String] = []
	lines.append("Vida: %d / %d" % [int(ceil(cur_hp)), int(round(max_hp))])
	var hint := ""

	if g.upgrades.has(i):
		var up: Dictionary = g.upgrades[i]
		var target_id := str(up["id"])
		var need := maxf(float(d.get("tiempo_mejora", 1.5)), 0.1)
		var pct := int(round(100.0 * clampf(float(up["progress"]) / need, 0.0, 1.0)))
		lines.append("Mejorando -> %s (%d%%)" % [g.defs[target_id]["nombre"], pct])
		hint = "Clic der.: ayudar a mejorar"

	if d.has("danio") and d.has("alcance"):
		lines.append("Daño: %d · Alcance: %.1f · Cadencia: %.1f/s" % [int(d["danio"]), float(d["alcance"]), float(d.get("cadencia", 1.0))])
	if d.get("requiere_operador", false):
		var op_id := int(g.operators.get(i, -1))
		if op_id >= 0 and op_id < w.chars.size() and w.chars[op_id].alive:
			var oc: Character = w.chars[op_id]
			lines.append("Operador: %s (x%.2f)" % [oc.char_name, w.operator_multiplier(oc)])
		else:
			lines.append("Sin operador (requiere personaje)")
			if hint == "":
				hint = "Clic der.: ocupar puesto de vigía"
	if w.defense_out_of_ammo(i):
		var akey := str(d.get("tipo_municion", "balas_pistola")).replace("_", " ")
		lines.append("¡SIN MUNICIÓN (%s) en reserva!" % akey)
	if d.has("danio_por_paso"):
		lines.append("Daño por paso: %d" % int(d["danio_por_paso"]))
	if d.has("ralentiza"):
		lines.append("Ralentiza zombies: %d%%" % int(round(float(d["ralentiza"]) * 100.0)))
	if d.has("radio_luz"):
		lines.append("Luz nocturna (radio %d): %s" % [int(d["radio_luz"]), "Encendido" if w.is_night() else "Apagado de día"])
	if d.has("produce"):
		var pk := str(d["produce"].keys()[0])
		lines.append("Produce %d %s cada %ds" % [int(d["produce"][pk]), pk, int(d.get("intervalo_produccion", 30))])
	if d.get("desbloquea_craft_municion", false):
		lines.append("Habilita fabricación de munición en Equipo")

	if cur_hp < max_hp - 0.5 and hint == "":
		hint = "Clic der.: reparar estructura"

	var accent := Color(0.95, 0.80, 0.30) if pid == Grid.CENTRAL_ID else (Color(0.95, 0.35, 0.28) if w.defense_out_of_ammo(i) else Color(0.45, 0.82, 0.94))
	return {
		"key": "piece:%d:%s" % [i, pid],
		"title": str(d.get("nombre", pid)),
		"subtitle": "Base principal" if pid == Grid.CENTRAL_ID else ("Puesto avanzado" if pid == "puesto" else str(d.get("categoria", "Estructura")).capitalize()),
		"accent": accent,
		"lines": lines,
		"hint": hint,
	}


static func _hover_building(v, tile_p: Vector2) -> Dictionary:
	var w: World = v.world
	var cell := w.cell_of(tile_p)
	if not w.cell_explored(cell):
		return {}
	for b in w.buildings:
		var r: Rect2i = b["rect"]
		if r.has_point(cell):
			var full_crates := 0
			var total_crates := 0
			var r_pad := r.grow(1)
			for c in w.containers.values():
				if not c.is_body and r_pad.has_point(w.cell_of(c.pos)):
					total_crates += 1
					if not c.is_empty():
						full_crates += 1
			var lugar := str(b["lugar"])
			return {
				"key": "bld:%d:%d:%s" % [r.position.x, r.position.y, lugar],
				"title": lugar.replace("_", " ").capitalize(),
				"subtitle": "Edificio explorado",
				"accent": Color(0.76, 0.72, 0.58),
				"lines": ["Cajas con botín: %d / %d" % [full_crates, total_crates]],
				"hint": "Acercá un personaje para ver y saquear el interior",
			}
	return {}
