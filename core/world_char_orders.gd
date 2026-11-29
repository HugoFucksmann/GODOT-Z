class_name WorldCharOrders
extends RefCounted
## Movimiento, órdenes de personajes, estamina/fatiga, daño y acciones de trabajo para World.

const DEPOSIT_EVERY := 2.0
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
const NODE_RESPAWN_TIME := 420.0
const NODE_GATHER_TIME := 1.8


static func evict_operator(w, c: Character) -> void:
	var g: Grid = w.grid
	if c.order["type"] == "operate":
		var prev_i := int(c.order.get("i", -1))
		if g.operators.get(prev_i, -1) == c.id or w.nav.is_point_solid(w.cell_of(c.pos)):
			var free_c := free_cell_near(w, w.cell_of(c.pos))
			c.pos = Vector2(free_c) + Vector2(0.5, 0.5)
	for k in g.operators.keys():
		if g.operators[k] == c.id:
			g.operators.erase(k)


static func assign(w, c: Character, order: Dictionary, queue: bool = false) -> void:
	if not queue:
		if c.order["type"] == "operate" and (order["type"] != "operate" or int(order.get("i", -1)) != int(c.order.get("i", -1))):
			evict_operator(w, c)
		else:
			var g: Grid = w.grid
			for k in g.operators.keys():
				if g.operators[k] == c.id and (order["type"] != "operate" or k != int(order.get("i", -1))):
					g.operators.erase(k)
		c.set_order(order, true)
	else:
		c.enqueue_order(order)


static func finish_order(w, c: Character) -> void:
	if c.order["type"] == "operate":
		evict_operator(w, c)
	if c.order_queue.is_empty():
		if c.follow_id >= 0 and c.follow_id != c.id and c.follow_id < w.chars.size() and w.chars[c.follow_id].alive:
			c.set_order({"type": "follow", "leader": c.follow_id}, true)
		else:
			c.follow_id = -1
			c.set_order({"type": "idle"}, true)
		return
	var next_o: Dictionary = c.order_queue.pop_front()
	c.set_order(next_o, false)
	if next_o["type"] == "move":
		plan(w, c, next_o["dest"])
	elif next_o["type"] == "attack_move":
		plan(w, c, next_o["dest"])


static func next_damaged_idx(w, only_affordable: bool = false) -> int:
	var g: Grid = w.grid
	var best := -1
	var best_ratio := 0.999
	for i in g.piece.size():
		var pid := g.piece[i]
		if pid == "":
			continue
		if only_affordable:
			var rinfo := repair_mat_and_units(w, pid)
			if w.reserve.get(str(rinfo[0]), 0) < 1:
				continue
		var r := g.hp[i] / g.max_hp(pid)
		if r < best_ratio:
			best_ratio = r
			best = i
	return best


static func hurt(w, c: Character, amount: float) -> void:
	if not c.alive:
		return
	c.hp -= amount
	if w.game_time - c.last_hit_t > 6.0:
		w.alert.emit("%s está siendo atacado" % c.char_name, 1)
	c.last_hit_t = w.game_time
	if c.hp <= 0.0:
		kill(w, c)


static func kill(w, c: Character) -> void:
	c.alive = false
	c.hp = 0.0
	assign(w, c, {"type": "idle"})
	var cont := LootContainer.new()
	cont.id = w._next_container_id
	w._next_container_id += 1
	cont.pos = c.pos
	cont.lugar = "cuerpo"
	cont.is_body = true
	cont.body_name = c.char_name
	cont.reanimate_in = float(w.bal["zombies"].get("reanimacion_cuerpo_seg", -1.0))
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
	w.containers[cont.id] = cont
	w.sfx.emit("death")
	w.alert.emit("%s murió" % c.char_name, 2)
	w.char_died.emit(c.id)


static func cmd_dodge(w, cid: int, dir: Vector2) -> String:
	if cid < 0 or cid >= w.chars.size() or not w.chars[cid].alive:
		return "sin_personaje"
	var c: Character = w.chars[cid]
	if c.dodge_t > 0.0 or c.dodge_cd > 0.0:
		return "cooldown"
	if c.stamina < DODGE_COST:
		return "sin_estamina"
	if c.order["type"] != "idle":
		assign(w, c, {"type": "idle"})
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector2.DOWN
	c.stamina = maxf(c.stamina - DODGE_COST, 0.0)
	c.fatigue = minf(c.fatigue + FATIGUE_DODGE_GAIN, MAX_FATIGUE)
	c.dodge_t = DODGE_DUR
	c.dodge_cd = DODGE_CD
	c.dodge_dir = d
	c.sprinting = false
	w.char_dodged.emit(cid, d)
	w.sfx.emit("dodge")
	return ""


static func update_char(w, c: Character, dt: float) -> void:
	c.cooldown = maxf(c.cooldown - dt, 0.0)
	c.dodge_t = maxf(c.dodge_t - dt, 0.0)
	c.dodge_cd = maxf(c.dodge_cd - dt, 0.0)
	c.repath_t -= dt
	c.sprinting = false
	if c.dodge_t > 0.0:
		var dodge_enc := 0.82 if w.is_encumbered(c) else 1.0
		step_manual(w, c, c.dodge_dir * float(w.bal["jugador"]["velocidad"]) * DODGE_SPEED_MUL * dodge_enc * dt)
	elif c.id == w.manual_control_id and w.manual_move_dir.length_squared() > 0.001:
		c.follow_id = -1
		if c.order["type"] != "idle":
			assign(w, c, {"type": "idle"})
		var spd: float = w.move_speed_for(c)
		if w.manual_sprint and c.stamina > 1.0:
			c.sprinting = true
			spd *= SPRINT_SPEED_MUL
			var enc_drain := 1.35 if w.is_encumbered(c) else 1.0
			c.stamina = maxf(c.stamina - STAMINA_SPRINT_DRAIN * enc_drain * dt, 0.0)
			c.fatigue = minf(c.fatigue + FATIGUE_SPRINT_GAIN * dt, MAX_FATIGUE)
			if w._tick_n % 8 == 0:
				w.swarm.emit_noise(c.pos, 4.5)
		step_manual(w, c, w.manual_move_dir.normalized() * spd * dt)
	else:
		var o := c.order
		match o["type"]:
			"idle":
				if c.follow_id >= 0 and c.follow_id != c.id and c.follow_id < w.chars.size() and w.chars[c.follow_id].alive:
					c.set_order({"type": "follow", "leader": c.follow_id}, true)
					do_follow(w, c, dt)
				else:
					w._reactive_fire(c, true)
			"hold":
				w._reactive_fire(c, false)
			"follow":
				do_follow(w, c, dt)
			"move":
				if bool(o.get("reactive", false)):
					w._reactive_fire(c, false)
				if walk(w, c, dt):
					finish_order(w, c)
			"attack_move":
				do_attack_move(w, c, dt)
			"attack":
				do_attack(w, c, dt)
			"attack_npc":
				do_attack_npc(w, c, dt)
			"loot":
				do_loot(w, c, dt)
			"gather":
				do_gather(w, c, dt)
			"build":
				do_build(w, c, dt)
			"upgrade":
				do_upgrade(w, c, dt)
			"repair":
				do_repair(w, c, dt)
			"operate":
				do_operate(w, c, dt)
			"recruit":
				do_recruit(w, c, dt)
			"found":
				do_found(w, c, dt)
	if c.dodge_t <= 0.0 and not c.sprinting:
		var regen_mul := 1.0 if c.order["type"] in ["idle", "hold"] else 0.72
		c.stamina = minf(c.stamina + STAMINA_REGEN * regen_mul * dt, w.effective_max_stamina(c))
		var resting: bool = c.order["type"] in ["idle", "hold"] and (c.id != w.manual_control_id or w.manual_move_dir.length_squared() <= 0.001)
		if w.in_deposit_zone(c.pos):
			var base_rec := FATIGUE_BASE_REC if resting else FATIGUE_BASE_REC * 0.55
			c.fatigue = maxf(c.fatigue - base_rec * dt, 0.0)
		elif resting:
			c.fatigue = maxf(c.fatigue - FATIGUE_IDLE_REC * dt, 0.0)
	# Depósito y reabastecimiento al estar en la zona de la central o de un puesto (decisiones 39, 53 y 55).
	if w.in_deposit_zone(c.pos):
		w._deposit_t[c.id] = w._deposit_t.get(c.id, DEPOSIT_EVERY) + dt
		if w._deposit_t[c.id] >= DEPOSIT_EVERY:
			w._deposit_t[c.id] = 0.0
			deposit(w, c)
	else:
		w._deposit_t[c.id] = DEPOSIT_EVERY


static func step_manual(w, c: Character, delta: Vector2) -> void:
	var g: Grid = w.grid
	var nav_grid: AStarGrid2D = w.nav
	var cand := Vector2(
		clampf(c.pos.x + delta.x, 0.3, g.width - 0.3),
		clampf(c.pos.y + delta.y, 0.3, g.height - 0.3))
	if not nav_grid.is_point_solid(w.cell_of(cand)):
		c.pos = cand
		return
	var cx := Vector2(clampf(c.pos.x + delta.x, 0.3, g.width - 0.3), c.pos.y)
	if absf(delta.x) > 0.0001 and not nav_grid.is_point_solid(w.cell_of(cx)):
		c.pos = cx
	var cy := Vector2(c.pos.x, clampf(c.pos.y + delta.y, 0.3, g.height - 0.3))
	if absf(delta.y) > 0.0001 and not nav_grid.is_point_solid(w.cell_of(cy)):
		c.pos = cy


static func deposit(w, c: Character) -> void:
	for k in c.loot:
		w.reserve[k] = w.reserve.get(k, 0) + c.loot[k]
	c.loot.clear()
	for k in c.ammo:
		w.reserve[k] = w.reserve.get(k, 0) + c.ammo[k]
	c.ammo.clear()
	if c.weapon != "":
		var d: Dictionary = w.items[c.weapon]["def"]
		if d.has("municion"):
			var t: String = d["municion"]
			var free_w: float = w.capacity(c) - w.carried_weight(c)
			var can := mini(mini(int(w.bal["jugador"]["municion_max_por_tipo"]), int(free_w / w.ammo_weight[t])), int(w.reserve.get(t, 0)))
			if can > 0:
				w.reserve[t] -= can
				c.ammo[t] = can


static func plan(w, c: Character, dest: Vector2) -> void:
	var nav_grid: AStarGrid2D = w.nav
	var from: Vector2i = w.cell_of(c.pos)
	var to := free_cell_near(w, w.cell_of(dest))
	if nav_grid.is_point_solid(from):
		from = free_cell_near(w, from)
	var pts := nav_grid.get_point_path(from, to)
	if pts.size() >= 2 and not nav_grid.is_point_solid(w.cell_of(dest)) and w.cell_of(dest) == to:
		pts[pts.size() - 1] = dest
	c.path = pts
	c.path_i = 1 if pts.size() > 1 else pts.size()


static func free_cell_near(w, cell: Vector2i) -> Vector2i:
	var g: Grid = w.grid
	var nav_grid: AStarGrid2D = w.nav
	if g.in_bounds(cell.x, cell.y) and not nav_grid.is_point_solid(cell):
		return cell
	for r in range(1, 8):
		var best := cell
		var bd := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := cell + Vector2i(dx, dy)
				if g.in_bounds(n.x, n.y) and not nav_grid.is_point_solid(n):
					var d := float(dx * dx + dy * dy)
					if d < bd:
						bd = d
						best = n
		if bd < INF:
			return best
	return cell


## Avanza por el camino. Devuelve true al terminarlo.
static func walk(w, c: Character, dt: float) -> bool:
	var step: float = w.move_speed_for(c) * dt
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
static func approach(w, c: Character, dt: float, target: Vector2, reach: float) -> bool:
	if c.pos.distance_to(target) <= reach:
		c.path = PackedVector2Array()
		c.path_i = 0
		return true
	if c.repath_t <= 0.0 or c.path_i >= c.path.size():
		plan(w, c, target)
		c.repath_t = 0.5
	walk(w, c, dt)
	return c.pos.distance_to(target) <= reach


static func has_clear_walk_line(w, a: Vector2, b: Vector2) -> bool:
	var dist := a.distance_to(b)
	if dist < 0.1:
		return true
	var g: Grid = w.grid
	var nav_grid: AStarGrid2D = w.nav
	var steps := maxi(int(ceil(dist * 2.5)), 2)
	for s in range(1, steps + 1):
		var p := a.lerp(b, float(s) / float(steps))
		var cc: Vector2i = w.cell_of(p)
		if not g.in_bounds(cc.x, cc.y) or nav_grid.is_point_solid(cc):
			return false
	return true


static func follow_slot_pos(w, c: Character, leader: Character) -> Vector2:
	var g: Grid = w.grid
	var followers: Array[int] = []
	for ch in w.chars:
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
	elif leader.id == w.manual_control_id and w.manual_move_dir.length_squared() > 0.001:
		base_ang = atan2(-w.manual_move_dir.y, -w.manual_move_dir.x)
	var spread := 0.0 if count == 1 else (float(idx) - float(count - 1) * 0.5) * 0.85
	var ang := base_ang + spread
	var cand := leader.pos + Vector2(cos(ang), sin(ang)) * FOLLOW_DIST
	cand.x = clampf(cand.x, 0.5, g.width - 0.5)
	cand.y = clampf(cand.y, 0.5, g.height - 0.5)
	var cc: Vector2i = w.cell_of(cand)
	if g.in_bounds(cc.x, cc.y) and not w.nav.is_point_solid(cc):
		return cand
	return leader.pos


static func do_follow(w, c: Character, dt: float) -> void:
	var lid: int = c.follow_id if c.follow_id >= 0 else int(c.order.get("leader", -1))
	if lid < 0 or lid >= w.chars.size() or lid == c.id or not w.chars[lid].alive:
		c.follow_id = -1
		c.set_order({"type": "idle"}, true)
		return
	var leader: Character = w.chars[lid]
	c.follow_id = lid
	w._reactive_fire(c, false)
	var st: Dictionary = w.weapon_stats(c)
	var move_goal := follow_slot_pos(w, c, leader)
	var reach := 0.25 if move_goal != leader.pos else FOLLOW_DIST
	var sw: ZombieSwarm = w.swarm
	if float(st["alcance"]) <= 1.6 and c.pos.distance_to(leader.pos) <= 3.2:
		var near_z: int = w._nearest_visible_zombie(leader.pos, 2.4)
		if near_z >= 0:
			var zi := sw.index_of(near_z)
			if zi >= 0:
				move_goal = sw.pos[zi]
				reach = float(st["alcance"]) + 0.1
		else:
			var hnpc: Dictionary = w._nearest_visible_hostile_npc(leader.pos, 2.4)
			if not hnpc.is_empty():
				move_goal = hnpc["pos"]
				reach = float(st["alcance"]) + 0.1
	var dist := c.pos.distance_to(move_goal)
	if dist <= reach:
		c.path = PackedVector2Array()
		c.path_i = 0
		return
	var spd: float = w.move_speed_for(c)
	if leader.sprinting and c.stamina > 6.0:
		c.sprinting = true
		spd *= SPRINT_SPEED_MUL
		var enc_drain := 1.35 if w.is_encumbered(c) else 1.0
		c.stamina = maxf(c.stamina - STAMINA_SPRINT_DRAIN * 0.75 * enc_drain * dt, 0.0)
		c.fatigue = minf(c.fatigue + FATIGUE_SPRINT_GAIN * 0.75 * dt, MAX_FATIGUE)
	var step: float = spd * dt
	if dist <= 6.0 and has_clear_walk_line(w, c.pos, move_goal):
		c.path = PackedVector2Array()
		c.path_i = 0
		var move_d := minf(step, dist - reach * 0.5) if reach > 0.3 else minf(step, dist)
		if move_d > 0.0:
			c.pos += (move_goal - c.pos) * (move_d / dist)
	else:
		approach(w, c, dt, move_goal, reach)


static func do_attack_move(w, c: Character, dt: float) -> void:
	var st: Dictionary = w.weapon_stats(c)
	var u: int = w._nearest_visible_zombie(c.pos, st["alcance"] + 0.3)
	if u >= 0:
		if c.cooldown <= 0.0:
			w._fire(c, u, st)
		return
	var hnpc: Dictionary = w._nearest_visible_hostile_npc(c.pos, st["alcance"] + 0.3)
	if not hnpc.is_empty():
		if c.cooldown <= 0.0:
			w._fire_npc(c, hnpc, st)
		return
	var dest: Vector2 = c.order["dest"]
	if c.repath_t <= 0.0 or c.path_i >= c.path.size():
		if c.pos.distance_to(dest) <= 0.45:
			finish_order(w, c)
			return
		plan(w, c, dest)
		c.repath_t = 0.6
	if walk(w, c, dt) and c.pos.distance_to(dest) <= 0.5:
		finish_order(w, c)


static func do_attack(w, c: Character, dt: float) -> void:
	var sw: ZombieSwarm = w.swarm
	var zi := sw.index_of(c.order["uid"])
	if zi < 0:
		finish_order(w, c)
		return
	var zp := sw.pos[zi]
	var st: Dictionary = w.weapon_stats(c)
	var los: bool = w._has_los(c.pos, zp, false)
	if c.pos.distance_to(zp) <= st["alcance"] + 0.3 and los:
		c.path = PackedVector2Array()
		c.path_i = 0
		if c.cooldown <= 0.0:
			w._fire(c, c.order["uid"], st)
	else:
		var reach := float(st["alcance"]) if los else 0.8
		approach(w, c, dt, zp, reach)


static func do_attack_npc(w, c: Character, dt: float) -> void:
	var nid: int = c.order["nid"]
	var tgt := {}
	for n in w.npcs:
		if n["id"] == nid and n["alive"] and n["faction"] != "aliada":
			tgt = n
			break
	if tgt.is_empty():
		finish_order(w, c)
		return
	var st: Dictionary = w.weapon_stats(c)
	var los: bool = w._has_los(c.pos, tgt["pos"], false)
	if c.pos.distance_to(tgt["pos"]) <= st["alcance"] + 0.3 and los:
		c.path = PackedVector2Array()
		c.path_i = 0
		if c.cooldown <= 0.0:
			w._fire_npc(c, tgt, st)
	else:
		var reach := float(st["alcance"]) if los else 0.8
		approach(w, c, dt, tgt["pos"], reach)


static func do_loot(w, c: Character, dt: float) -> void:
	var cid: int = c.order["cid"]
	if not w.containers.has(cid):
		finish_order(w, c)
		return
	var cont: LootContainer = w.containers[cid]
	if cont.is_empty():
		finish_order(w, c)
		return
	if not approach(w, c, dt, cont.pos, w.bal["jugador"]["alcance_saqueo"]):
		return
	c.work += dt
	if c.work < w.bal["jugador"]["tiempo_saqueo"]:
		return
	take_from(w, c, cont)
	finish_order(w, c)


static func take_from(w, c: Character, cont: LootContainer) -> void:
	if cont.is_empty():
		return
	var pr: Dictionary = w.data["equipo"]["peso_recursos"]
	var left_over := false
	for k in cont.resources.keys():
		var free_w: float = w.capacity(c) - w.carried_weight(c)
		var n := mini(int(cont.resources[k]), int(free_w / pr.get(k, 0.2)))
		if n > 0:
			c.loot[k] = c.loot.get(k, 0) + n
			cont.resources[k] -= n
		if cont.resources[k] <= 0:
			cont.resources.erase(k)
		else:
			left_over = true
	for k in cont.ammo.keys():
		var free_w: float = w.capacity(c) - w.carried_weight(c)
		var n := mini(int(cont.ammo[k]), int(free_w / w.ammo_weight.get(k, 0.1)))
		if n > 0:
			c.ammo[k] = c.ammo.get(k, 0) + n
			cont.ammo[k] -= n
		if cont.ammo[k] <= 0:
			cont.ammo.erase(k)
		else:
			left_over = true
	for it in cont.items:
		w.inventory.append(it)
	if not cont.items.is_empty():
		w.alert.emit("Equipo nuevo: %s" % ", ".join(cont.items), 0)
	cont.items = []
	w.sfx.emit("loot")
	if left_over:
		w.alert.emit("%s tiene la mochila llena" % c.char_name, 1)
	if cont.is_empty():
		if cont.is_body or cont.no_restock:
			w.containers.erase(cont.id)
		elif cont.restock_in < 0.0:
			for l in w.data["lugares"]["lugares"]:
				if l["id"] == cont.lugar:
					cont.restock_in = l["reposicion"]
					break


static func free_cell_for_zombie(w, cell: Vector2i) -> Vector2i:
	var g: Grid = w.grid
	var gi := g.idx(cell.x, cell.y)
	if g.in_bounds(cell.x, cell.y) and g.blocks[gi] == 0 and not g.is_terrain_blocked(gi):
		return cell
	for r in range(1, 5):
		var best := cell
		var bd := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := cell + Vector2i(dx, dy)
				if not g.in_bounds(n.x, n.y):
					continue
				var ni := g.idx(n.x, n.y)
				if g.blocks[ni] == 0 and not g.is_terrain_blocked(ni):
					var d := float(dx * dx + dy * dy)
					if d < bd:
						bd = d
						best = n
		if bd < INF:
			return best
	return cell


static func evict_blocked_units(w, cell: Vector2i) -> void:
	var g: Grid = w.grid
	if not g.in_bounds(cell.x, cell.y):
		return
	var i := g.idx(cell.x, cell.y)
	if not g.walkable_for_characters(i):
		var free_c := free_cell_near(w, cell)
		if free_c != cell:
			for c in w.chars:
				if not c.alive or w.cell_of(c.pos) != cell:
					continue
				if c.order["type"] == "operate" and g.operators.get(i, -1) == c.id:
					continue
				c.pos = Vector2(free_c) + Vector2(0.5, 0.5)
				c.path = PackedVector2Array()
				c.path_i = 0
				c.repath_t = 0.0
	if g.blocks[i] == 1:
		var z_free := free_cell_for_zombie(w, cell)
		if z_free != cell:
			var z_dest := Vector2(z_free) + Vector2(0.5, 0.5)
			w.swarm.evict_cell(cell, z_dest)


static func do_gather(w, c: Character, dt: float) -> void:
	var nid: int = int(c.order.get("nid", -1))
	if not w.resource_nodes.has(nid):
		finish_order(w, c)
		return
	var node: Dictionary = w.resource_nodes[nid]
	if int(node.get("amount", 0)) <= 0:
		finish_order(w, c)
		return
	if not approach(w, c, dt, node["pos"], w.bal["jugador"]["alcance_saqueo"]):
		return
	c.work += dt
	if c.work < NODE_GATHER_TIME:
		return
	c.work = 0.0
	var kind := str(node["kind"])
	var pr: Dictionary = w.data["equipo"]["peso_recursos"]
	var unit_w := float(pr.get(kind, 0.25))
	var free_w := maxf(w.capacity(c) - w.carried_weight(c), 0.0)
	var can_take := mini(mini(int(node["amount"]), 4), int(floor(free_w / maxf(unit_w, 0.01))))
	if can_take <= 0:
		w.alert.emit("%s tiene la mochila llena" % c.char_name, 1)
		finish_order(w, c)
		return
	c.loot[kind] = c.loot.get(kind, 0) + can_take
	node["amount"] = int(node["amount"]) - can_take
	w.sfx.emit("loot")
	w.swarm.emit_noise(c.pos, 3.0)
	if int(node["amount"]) <= 0:
		node["amount"] = 0
		node["respawn_in"] = NODE_RESPAWN_TIME
		finish_order(w, c)
	elif w.capacity(c) - w.carried_weight(c) < unit_w:
		w.alert.emit("%s tiene la mochila llena" % c.char_name, 1)
		finish_order(w, c)


static func do_build(w, c: Character, dt: float) -> void:
	var g: Grid = w.grid
	var i: int = c.order["i"]
	if not g.blueprints.has(i):
		finish_order(w, c)
		return
	var cell := g.cell_of(i)
	if not approach(w, c, dt, Vector2(cell) + Vector2(0.5, 0.5), w.bal["construccion"]["alcance_personaje"] - 0.2):
		return
	var bp: Dictionary = g.blueprints[i]
	bp["progress"] += dt
	var need: float = g.defs[bp["id"]].get("tiempo_construccion", 1.0)
	if bp["progress"] >= need:
		w.sfx.emit("build")
		var bcell := g.cell_of(i)
		var bpid: String = bp["id"]
		g.finish_blueprint(i)
		evict_blocked_units(w, bcell)
		w.piece_built.emit(bcell, bpid)
		finish_order(w, c)


static func do_upgrade(w, c: Character, dt: float) -> void:
	var g: Grid = w.grid
	var i: int = c.order["i"]
	if not g.upgrades.has(i) or g.piece[i] == "":
		finish_order(w, c)
		return
	var cell := g.cell_of(i)
	if not approach(w, c, dt, Vector2(cell) + Vector2(0.5, 0.5), w.bal["construccion"]["alcance_personaje"] - 0.2):
		return
	var cur_id := g.piece[i]
	var up: Dictionary = g.upgrades[i]
	up["progress"] += dt
	var need: float = float(g.defs[cur_id].get("tiempo_mejora", 1.5))
	if up["progress"] >= need:
		w.sfx.emit("upgrade")
		var next_id := g.finish_upgrade(i)
		evict_blocked_units(w, cell)
		w.piece_built.emit(cell, next_id)
		finish_order(w, c)


static func repair_mat_and_units(w, pid: String) -> Array:
	var g: Grid = w.grid
	var d: Dictionary = g.defs.get(pid, {})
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


static func do_repair(w, c: Character, dt: float) -> void:
	var g: Grid = w.grid
	var i: int = c.order["i"]
	if i < 0 or i >= g.piece.size():
		finish_order(w, c)
		return
	var id := g.piece[i]
	if id == "" or g.hp[i] >= g.max_hp(id):
		if c.order.get("chain", false):
			var next := next_damaged_idx(w, true)
			if next >= 0:
				c.set_order({"type": "repair", "i": next, "chain": true}, false)
				return
		finish_order(w, c)
		return
	var cell := g.cell_of(i)
	if not approach(w, c, dt, Vector2(cell) + Vector2(0.5, 0.5), w.bal["construccion"]["alcance_personaje"] - 0.2):
		return
	var rinfo := repair_mat_and_units(w, id)
	var mat_key := str(rinfo[0])
	var avail_mats := int(w.reserve.get(mat_key, 0))
	if avail_mats < 1:
		w.alert.emit("Falta %s para reparar" % mat_key, 1)
		if c.order.get("chain", false):
			var next := next_damaged_idx(w, true)
			if next >= 0 and next != i:
				c.set_order({"type": "repair", "i": next, "chain": true}, false)
				return
		finish_order(w, c)
		return
	var max_hp := g.max_hp(id)
	var amount := minf(w.bal["jugador"]["reparar_hp_por_segundo"] * dt, max_hp - g.hp[i])
	var mats := float(rinfo[1])
	var add_acc := amount / max_hp * mats
	var total_acc := c.repair_acc + add_acc
	if int(floor(total_acc)) > avail_mats:
		var allowed_add := maxf(float(avail_mats) - c.repair_acc, 0.0)
		var paid_amount := (allowed_add / maxf(add_acc, 0.00001)) * amount if add_acc > 0.0 else 0.0
		w.reserve[mat_key] = 0
		c.repair_acc = 0.0
		if paid_amount > 0.0:
			g.repair(i, paid_amount)
		w.alert.emit("Falta %s para reparar" % mat_key, 1)
		if c.order.get("chain", false):
			var next := next_damaged_idx(w, true)
			if next >= 0 and next != i:
				c.set_order({"type": "repair", "i": next, "chain": true}, false)
				return
		finish_order(w, c)
		return
	c.repair_acc = total_acc
	while c.repair_acc >= 1.0:
		w.reserve[mat_key] -= 1
		c.repair_acc -= 1.0
	g.repair(i, amount)
	# Al completar la pieza se cobra la fracción pendiente: sin esto, reparar daños pequeños saldría gratis.
	if g.hp[i] >= max_hp and c.repair_acc > 0.0:
		if int(w.reserve.get(mat_key, 0)) >= 1:
			w.reserve[mat_key] -= 1
		c.repair_acc = 0.0


static func do_operate(w, c: Character, dt: float) -> void:
	var g: Grid = w.grid
	var i: int = int(c.order.get("i", -1))
	if i < 0 or i >= g.piece.size() or g.piece[i] == "" or not g.defs.get(g.piece[i], {}).get("requiere_operador", false):
		finish_order(w, c)
		return
	var cur_op := int(g.operators.get(i, -1))
	if cur_op >= 0 and cur_op != c.id and cur_op < w.chars.size() and w.chars[cur_op].alive:
		finish_order(w, c)
		return
	var cell := g.cell_of(i)
	var tower_center := Vector2(cell) + Vector2(0.5, 0.5)
	if cur_op == c.id:
		if not c.order_queue.is_empty():
			finish_order(w, c)
			return
		c.pos = tower_center
		return
	if approach(w, c, dt, tower_center, 1.5):
		g.operators[i] = c.id
		c.pos = tower_center


static func do_found(w, c: Character, dt: float) -> void:
	var g: Grid = w.grid
	var s: Dictionary = w.sites[c.order["site"]]
	if s["founded"]:
		finish_order(w, c)
		return
	if not approach(w, c, dt, s["pos"], 2.2):
		return
	var cost: Dictionary = w.next_outpost_cost()
	if w.founded_count() >= w.bal["bases"]["puesto"]["max_puestos"] or not w.can_afford(cost):
		w.alert.emit("Faltan materiales para fundar el puesto", 1)
	elif not w.site_cleared(s):
		w.alert.emit("Limpiá el sitio de zombies antes de fundar", 1)
	else:
		var cell: Vector2i = w.world_cell(s["pos"])
		w._pay(cost)
		g._put(g.idx(cell.x, cell.y), "puesto")
		evict_blocked_units(w, cell)
		g.add_base(cell, w.bal["bases"]["puesto"]["radio_construccion"])
		s["founded"] = true
		w.alert.emit("Fundaste el puesto avanzado: %s" % s["nombre"], 0)
		w.sfx.emit("recruit")
	finish_order(w, c)


static func do_recruit(w, c: Character, dt: float) -> void:
	var r: Dictionary = w.recruits[c.order["rid"]]
	if r["taken"]:
		finish_order(w, c)
		return
	if not approach(w, c, dt, r["pos"], w.bal["reclutamiento"]["alcance"]):
		return
	var cost: Dictionary = w.data["personajes"]["reclutas"]["costo"]
	if w.alive_chars().size() >= w.bal["comunidad"]["max_personajes"]:
		w.alert.emit("La comunidad está completa", 1)
	elif not w.can_afford(cost):
		w.alert.emit("Faltan materiales para reclutar", 1)
	else:
		w._pay(cost)
		r["taken"] = true
		var nc := Character.new()
		nc.id = w.chars.size()
		nc.char_name = "Recluta %d" % (r["id"] + 1)
		nc.max_hp = r["stats"]["vida"]
		nc.hp = nc.max_hp
		nc.dominated = r["stats"]["armas"]
		nc.manejo_defensas = r["stats"]["manejo"]
		nc.pos = r["pos"]
		w.chars.append(nc)
		w._deposit_t[nc.id] = DEPOSIT_EVERY
		w.alert.emit("%s se unió a la comunidad" % nc.char_name, 0)
		w.sfx.emit("recruit")
	finish_order(w, c)
