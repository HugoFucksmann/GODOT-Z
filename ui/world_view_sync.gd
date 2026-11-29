class_name WorldViewSync
extends RefCounted
## Sincronización 3D de edificios, estructuras, contenedores, personajes, zombis y overlays tácticos para WorldView.


static func set_hp_bar(v, hp: Dictionary, ratio: float, col: Color) -> void:
	var root: Node3D = hp["root"]
	root.global_basis = v._cam.global_basis
	var fill: MeshInstance3D = hp["fill"]
	var fmat: StandardMaterial3D = hp["mat"]
	var r := clampf(ratio, 0.0, 1.0)
	var w: float = hp["w"]
	fill.scale.x = maxf(r, 0.001)
	fill.position.x = -(1.0 - r) * w * 0.5
	fmat.albedo_color = col


## Segmento a-b contra rect (Liang-Barsky); Godot no trae un helper equivalente.
static func _segment_hits_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var p := [-d.x, d.x, -d.y, d.y]
	var q := [a.x - r.position.x, r.end.x - a.x, a.y - r.position.y, r.end.y - a.y]
	for i in 4:
		if is_zero_approx(p[i]):
			if q[i] < 0.0:
				return false
		else:
			var t: float = q[i] / p[i]
			if p[i] < 0.0:
				t0 = maxf(t0, t)
			else:
				t1 = minf(t1, t)
			if t0 > t1:
				return false
	return true


static func sync_buildings(v) -> void:
	var tile: float = v.TILE
	var cam_pos2: Vector2 = Vector2(v._cam.global_position.x / tile, v._cam.global_position.z / tile) if v._cam != null else v.camera_center()
	var pch: Character = v.active_controlled()
	var ch_pos2: Vector2 = pch.pos if pch != null else v.camera_center()
	var exp_arr: PackedByteArray = v.world.explored
	var vis_arr: PackedByteArray = v.world.visible
	var gw: int = v.world.grid.width
	var gh: int = v.world.grid.height
	for binfo in v._building_nodes:
		var br: Rect2i = binfo["rect"]
		var cx := clampi(br.position.x + br.size.x / 2, 0, gw - 1)
		var cy := clampi(br.position.y + br.size.y / 2, 0, gh - 1)
		var ci := cy * gw + cx
		var root: Node3D = binfo["root"]
		var exp_ok: bool = exp_arr[ci] == 1
		if root.visible != exp_ok:
			root.visible = exp_ok
		if not exp_ok:
			continue
		var inside := false
		var b_rect := Rect2(Vector2(br.position), Vector2(br.size))
		var r2 := b_rect.grow(1.0)
		for ch in v.world.chars:
			if ch.alive and r2.has_point(ch.pos):
				inside = true
				break
		var occluding: bool = pch != null and not inside and _segment_hits_rect(cam_pos2, ch_pos2, b_rect.grow(0.3))
		var vis: bool = vis_arr[ci] == 1
		var target_a := 0.08 if inside else (0.18 if occluding else 1.0)
		var shade := 1.0 if vis else 0.48
		if binfo.get("_last_shade", -1.0) != shade or binfo.get("_last_a", -1.0) != target_a:
			binfo["_last_shade"] = shade
			binfo["_last_a"] = target_a
			var roof_mats: Array = binfo.get("roof_mats", [])
			if not roof_mats.is_empty():
				for rm_entry in roof_mats:
					var rmat: BaseMaterial3D = rm_entry["mat"]
					var col: Color = rm_entry["col"]
					rmat.albedo_color = Color(col.r * shade, col.g * shade, col.b * shade, col.a * target_a)
			elif binfo.has("roof_mat"):
				var rmat: BaseMaterial3D = binfo["roof_mat"]
				var col: Color = binfo["roof_col"]
				rmat.albedo_color = Color(col.r * shade, col.g * shade, col.b * shade, target_a)
			var target_wall_a := 0.20 if inside else (0.28 if occluding else 1.0)
			var want_mode := BaseMaterial3D.TRANSPARENCY_ALPHA if target_wall_a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
			var wall_mats: Array = binfo.get("wall_mats", [])
			if not wall_mats.is_empty():
				for wm_entry in wall_mats:
					var wmat: BaseMaterial3D = wm_entry["mat"]
					var wcol: Color = wm_entry["col"]
					if wmat.transparency != want_mode:
						wmat.transparency = want_mode
					wmat.albedo_color = Color(wcol.r * shade, wcol.g * shade, wcol.b * shade, wcol.a * target_wall_a)
			elif binfo.has("wall_mat"):
				var wmat: BaseMaterial3D = binfo["wall_mat"]
				var wcol: Color = binfo["wall_col"]
				if wmat.transparency != want_mode:
					wmat.transparency = want_mode
				wmat.albedo_color = Color(wcol.r * shade, wcol.g * shade, wcol.b * shade, target_wall_a)


static func sync_pieces(v, delta: float = 0.016) -> void:
	var g: Grid = v.world.grid
	var tile: float = v.TILE
	if v._grid_version != g.version:
		v._grid_version = g.version
		# Eliminar piezas que ya no existen o cambiaron de tipo
		for i in v._piece_nodes.keys():
			var pn: Dictionary = v._piece_nodes[i]
			if g.piece[i] != pn.get("type_id", ""):
				pn["root"].queue_free()
				v._piece_nodes.erase(i)
				v._turret_aim.erase(i)
				v._turret_aim_t.erase(i)
				v._turret_recoil.erase(i)
				v._trap_pulse.erase(i)
		for i in v._blueprint_nodes.keys():
			if not g.blueprints.has(i):
				v._blueprint_nodes[i]["root"].queue_free()
				v._blueprint_nodes.erase(i)
		# Crear piezas nuevas
		for i in g.piece.size():
			var pid := g.piece[i]
			if pid != "":
				if not v._piece_nodes.has(i):
					var cell := g.cell_of(i)
					var pn := Art.create_central(tile) if pid == Grid.CENTRAL_ID else Art.create_piece(pid, tile)
					var prot := int(g.piece_rot[i])
					pn["type_id"] = pid
					pn["rot"] = prot
					pn["root"].position = Vector3((cell.x + 0.5) * tile, 0.0, (cell.y + 0.5) * tile)
					pn["root"].rotation.y = Grid.rot_to_yaw(prot)
					v.add_child(pn["root"])
					v._piece_nodes[i] = pn
			elif g.blueprints.has(i) and not v._blueprint_nodes.has(i):
				var cell := g.cell_of(i)
				var bp := Art.create_blueprint(tile)
				bp["root"].position = Vector3((cell.x + 0.5) * tile, 0.0, (cell.y + 0.5) * tile)
				bp["root"].rotation.y = Grid.rot_to_yaw(int(g.blueprints[i].get("rot", 0)))
				v.add_child(bp["root"])
				v._blueprint_nodes[i] = bp

	# Actualizar animaciones, barras de vida y progreso
	var cam_c: Vector2 = v.camera_center()
	var exp_arr: PackedByteArray = v.world.explored
	var gw := g.width
	for i in v._piece_nodes:
		var pn: Dictionary = v._piece_nodes[i]
		var pid: String = pn["type_id"]
		var cell := Vector2i(i % gw, int(i / gw))
		var root: Node3D = pn["root"]
		var cur_rot := int(g.piece_rot[i])
		if int(pn.get("rot", 0)) != cur_rot:
			pn["rot"] = cur_rot
			root.rotation.y = Grid.rot_to_yaw(cur_rot)
		var piece_vis := pid == Grid.CENTRAL_ID or pid == "puesto" or exp_arr[i] == 1
		if root.visible != piece_vis:
			root.visible = piece_vis
		if not piece_vis:
			continue
		var near_cam := pid == Grid.CENTRAL_ID or Vector2(cell).distance_squared_to(cam_c) < 5600.0
		var ratio := g.hp[i] / g.max_hp(pid)
		var hp: Dictionary = pn["hp"]
		if pid == Grid.CENTRAL_ID:
			set_hp_bar(v, hp, ratio, Color(0.95, 0.8, 0.25))
			if pn.has("flag"):
				(pn["flag"] as Node3D).rotation.y = sin(v._t * 4.0) * 0.22
			if pn.has("flame1"):
				var fl := 1.0 + sin(v._t * 11.0) * 0.16
				pn["flame1"].scale = Vector3(1.0, fl, 1.0)
				pn["flame2"].scale = Vector3(1.0, 1.0 + cos(v._t * 14.0) * 0.2, 1.0)
				var base_e := 4.1 if v.world.is_night() else 2.2
				pn["light"].light_energy = base_e + sin(v._t * 13.0) * 0.4
		else:
			hp["root"].visible = near_cam and ratio < 0.999
			if hp["root"].visible:
				var col := Color(0.35, 0.95, 0.3) if ratio > 0.4 else Color(1.0, 0.3, 0.2)
				set_hp_bar(v, hp, ratio, col)
			if pid == "puesto" and pn.has("flag"):
				(pn["flag"] as Node3D).rotation.y = sin(v._t * 4.0 + i) * 0.22
			elif PieceRules.is_light(g.defs[pid]) and pn.has("floodlight"):
				var flg: OmniLight3D = pn["floodlight"]
				flg.light_energy = 4.2 if v.world.is_night() else 0.35
				if pn.has("pool"):
					pn["pool"].visible = v.world.is_night()
			elif PieceRules.is_tower(g.defs[pid]):
				var manned := g.operators.has(i)
				if pn.has("op_head"):
					var oph: Node3D = pn["op_head"]
					oph.visible = manned
					if manned:
						oph.material_override = v._op_head_mats[int(g.operators[i]) % 6]
						var op_t := float(v._turret_aim_t.get(i, 0.0))
						if op_t > 0.0:
							v._turret_aim_t[i] = maxf(op_t - delta, 0.0)
						var op_yaw: float = v._turret_aim.get(i, INF)
						if op_yaw != INF:
							var base_yaw := Grid.rot_to_yaw(int(pn.get("rot", 0)))
							oph.rotation.y = lerp_angle(oph.rotation.y, op_yaw - base_yaw, 0.35)
				if pn.has("op_q"):
					pn["op_q"].visible = not manned
					if not manned:
						pn["op_q"].modulate.a = 0.55 + 0.45 * sin(v._t * 5.0)
			elif PieceRules.is_turret(g.defs[pid]) and pn.has("head"):
				var hnode: Node3D = pn["head"]
				if not pn.has("_head_pos"):
					pn["_head_pos"] = hnode.position
				var aim_hold := float(v._turret_aim_t.get(i, 0.0))
				if aim_hold > 0.0:
					v._turret_aim_t[i] = maxf(aim_hold - delta, 0.0)
				var target_yaw: float = v._turret_aim.get(i, INF)
				if aim_hold <= 0.0 and near_cam and (v._frame_n + i) % 6 == 0:
					var pos2 := Vector2(cell) + Vector2(0.5, 0.5)
					var reach_t := float(g.defs[pid]["alcance"])
					var best_tpos := Vector2.ZERO
					var best_td2 := INF
					var u: int = v.world._nearest_visible_zombie(pos2, reach_t)
					if u >= 0:
						var zi: int = v.world.swarm.index_of(u)
						if zi >= 0:
							best_tpos = v.world.swarm.pos[zi]
							best_td2 = pos2.distance_squared_to(best_tpos)
					var hnpc: Dictionary = v.world._nearest_visible_hostile_npc(pos2, reach_t)
					if not hnpc.is_empty():
						var hp2: Vector2 = hnpc["pos"]
						var nd2 := pos2.distance_squared_to(hp2)
						if nd2 < best_td2:
							best_tpos = hp2
							best_td2 = nd2
					if best_td2 < INF:
						var dir := best_tpos - pos2
						target_yaw = atan2(dir.x, dir.y)
						v._turret_aim[i] = target_yaw
				if target_yaw != INF:
					var base_yaw := Grid.rot_to_yaw(int(pn.get("rot", 0)))
					hnode.rotation.y = lerp_angle(hnode.rotation.y, target_yaw - base_yaw, 0.3)
				var rec := float(v._turret_recoil.get(i, 0.0))
				if rec > 0.0:
					rec = maxf(rec - delta * 6.5, 0.0)
					if rec <= 0.0:
						v._turret_recoil.erase(i)
					else:
						v._turret_recoil[i] = rec
				var hbase: Vector3 = pn["_head_pos"]
				hnode.position = hbase - hnode.basis.z * (0.20 * rec)
			elif pn.has("crops"):
				var crops: Array = pn["crops"]
				for k in crops.size():
					crops[k].rotation.z = sin(v._t * 2.2 + k) * 0.08
			elif PieceRules.is_trap(g.defs[pid]):
				var tp := float(v._trap_pulse.get(i, 0.0))
				if tp > 0.0:
					tp = maxf(tp - delta, 0.0)
					if tp <= 0.0:
						v._trap_pulse.erase(i)
					else:
						v._trap_pulse[i] = tp
					var pk := tp / 0.28
					root.scale = Vector3(1.0 + pk * 0.14, 1.0 + pk * 0.26, 1.0 + pk * 0.14)
				elif not root.scale.is_equal_approx(Vector3.ONE):
					root.scale = Vector3.ONE
				if PieceRules.has_rotor(g.defs[pid]) and pn.has("rotor"):
					var rot_spd := 6.0 + (tp / 0.28) * 16.0
					(pn["rotor"] as Node3D).rotation.y = fposmod((pn["rotor"] as Node3D).rotation.y + delta * rot_spd, TAU)
			if pn.has("ammo_warn"):
				var out_ammo: bool = v.world.defense_out_of_ammo(i)
				pn["ammo_warn"].visible = out_ammo
				if out_ammo:
					pn["ammo_warn"].modulate.a = 0.60 + 0.40 * sin(v._t * 6.0)
			if pn.has("dmg_marks"):
				pn["dmg_marks"].visible = ratio < 0.68
			if pn.has("up"):
				var up_bar: Dictionary = pn["up"]
				if near_cam and g.upgrades.has(i):
					var up: Dictionary = g.upgrades[i]
					var need: float = float(g.defs[pid].get("tiempo_mejora", 1.5))
					up_bar["root"].visible = true
					set_hp_bar(v, up_bar, clampf(up["progress"] / need, 0.0, 1.0), Color(0.45, 0.9, 1.0))
				else:
					up_bar["root"].visible = false

	for i in v._blueprint_nodes:
		var bn: Dictionary = v._blueprint_nodes[i]
		var bp: Dictionary = g.blueprints[i]
		var need: float = g.defs[bp["id"]].get("tiempo_construccion", 1.0)
		var prog := clampf(bp["progress"] / need, 0.0, 1.0)
		set_hp_bar(v, bn["hp"], prog, Color(1.0, 0.85, 0.2))


static func sync_containers(v) -> void:
	var tile: float = v.TILE
	for cid in v._container_nodes.keys():
		if not v.world.containers.has(cid):
			v._container_nodes[cid]["root"].queue_free()
			v._container_nodes.erase(cid)
	for cid in v.world.containers:
		var c: LootContainer = v.world.containers[cid]
		if not v._container_nodes.has(cid):
			if c.is_body:
				var body := Art.create_body()
				body.position = Vector3(c.pos.x * tile, 0.0, c.pos.y * tile)
				v.add_child(body)
				v._container_nodes[cid] = {"root": body, "is_body": true, "warn": body.get_node_or_null("ReanimWarn")}
			else:
				var cr := Art.create_crate(c.lugar)
				cr["root"].position = Vector3(c.pos.x * tile, 0.0, c.pos.y * tile)
				v.add_child(cr["root"])
				v._container_nodes[cid] = cr
		var cn: Dictionary = v._container_nodes[cid]
		var gw: int = v.world.grid.width
		var gh: int = v.world.grid.height
		var ci := clampi(int(c.pos.y), 0, gh - 1) * gw + clampi(int(c.pos.x), 0, gw - 1)
		var vis: bool = v.world.visible[ci] == 1 or (c.is_body and v.world.explored[ci] == 1)
		if cn["root"].visible != vis:
			cn["root"].visible = vis
		if vis and c.is_body:
			var warn_n: Variant = cn.get("warn", null)
			if warn_n is MeshInstance3D:
				var warn_mi := warn_n as MeshInstance3D
				var show_reanim: bool = c.reanimate_in > 0.0
				warn_mi.visible = show_reanim
				if show_reanim:
					var urgent := c.reanimate_in < 12.0
					var pulse_spd := 9.0 if urgent else 3.5
					var p01 := 0.5 + 0.5 * sin(v._t * pulse_spd)
					warn_mi.scale = Vector3.ONE * (0.92 + 0.22 * p01)
					var wmat := warn_mi.material_override as StandardMaterial3D
					if wmat != null:
						wmat.albedo_color = Color(1.0, 0.24 if urgent else 0.42, 0.14, 0.35 + 0.55 * p01)
		elif vis and not c.is_body:
			var full := not c.is_empty()
			cn["ring"].visible = full
			if full:
				cn["rmat"].albedo_color.a = 0.35 + 0.25 * sin(v._t * 3.0)
			if cn.has("box"):
				var full_i := 1 if full else 0
				if int(cn.get("_last_full", -1)) != full_i:
					cn["_last_full"] = full_i
					cn["box"].material_override = cn.get("full_mat", v._crate_full_mat) if full else cn.get("empty_mat", v._crate_empty_mat)


static func sync_resource_nodes(v) -> void:
	for nid in v._node_meshes.keys():
		if not v.world.resource_nodes.has(nid):
			v._node_meshes[nid]["root"].queue_free()
			v._node_meshes.erase(nid)
	for nid in v.world.resource_nodes:
		var nd: Dictionary = v.world.resource_nodes[nid]
		if not v._node_meshes.has(nid):
			var nm := Art.create_resource_node(str(nd["kind"]))
			nm["root"].position = Vector3(nd["pos"].x * v.TILE, 0.0, nd["pos"].y * v.TILE)
			v.add_child(nm["root"])
			v._node_meshes[nid] = nm
		var nmesh: Dictionary = v._node_meshes[nid]
		var amt := int(nd.get("amount", 0))
		var cell: Vector2i = v.world.cell_of(nd["pos"])
		var show_node: bool = amt > 0 and v.world.cell_explored(cell)
		nmesh["root"].visible = show_node
		if show_node and nmesh.has("body"):
			var max_amt := maxi(int(nd.get("max_amount", amt)), 1)
			var ratio := clampf(float(amt) / float(max_amt), 0.0, 1.0)
			var sc := lerpf(0.60, 1.0, ratio)
			(nmesh["body"] as Node3D).scale = Vector3(sc, sc, sc)


static func sync_sites_and_recruits(v) -> void:
	for pl in v._poi_labels:
		pl["node"].visible = v.world.cell_explored(pl["cell"])
	for rp in v._road_props:
		rp["node"].visible = v.world.cell_explored(rp["cell"])
	var cost_txt: String = v._fmt_cost(v.world.next_outpost_cost())
	for st in v.world.sites:
		var sn: Dictionary = v._site_nodes[st["id"]]
		var show: bool = not st["founded"] and v.world.cell_explored(v.world.world_cell(st["pos"]))
		sn["root"].visible = show
		if show:
			if sn.has("flag"):
				(sn["flag"] as Node3D).rotation.y = sin(v._t * 3.5 + st["id"]) * 0.2
			sn["lbl"].text = "Sitio: %s (%s)" % [st["nombre"], cost_txt]
	for r in v.world.recruits:
		var rn: Dictionary = v._recruit_nodes[r["id"]]
		rn["root"].visible = not r["taken"] and v.world.cell_visible(v.world.cell_of(r["pos"]))


static func sync_communities_and_npcs(v) -> void:
	for k in v.world.communities.size():
		if k >= v._community_nodes.size():
			break
		var comm: Dictionary = v.world.communities[k]
		var cn: Dictionary = v._community_nodes[k]
		var vis: bool = v.world.cell_explored(v.world.cell_of(comm["pos"]))
		cn["root"].visible = vis
		if vis:
			var fcol := Art.faction_color(comm["faction"])
			if not comm["alive"]:
				fcol = Color(0.5, 0.5, 0.5)
			cn["lbl"].modulate = fcol
			var tag := "(Desmantelado)" if not comm["alive"] else ("[%s]" % str(comm["faction"]).capitalize())
			cn["lbl"].text = "%s %s" % [comm["nombre"], tag]
			cn["flag"].visible = comm["alive"]
			if comm["alive"]:
				cn["flag"].rotation.y = sin(v._t * 3.5 + k) * 0.2
				cn["flag_mat"].albedo_color = fcol
				cn["flag_mat"].emission = fcol * 0.4
			cn["light"].light_energy = (2.8 if v.world.is_night() else 1.2) if comm["alive"] else 0.0
	var active_ids := {}
	for npc in v.world.npcs:
		if not npc["alive"]:
			continue
		var nid: int = npc["id"]
		active_ids[nid] = true
		if not v._npc_nodes.has(nid):
			var nn := Art.create_npc(npc["faction"], npc["is_raider"])
			v.add_child(nn["root"])
			v._npc_nodes[nid] = nn
		var node_d: Dictionary = v._npc_nodes[nid]
		var vis: bool = v.world.cell_visible(v.world.cell_of(npc["pos"]))
		node_d["root"].visible = vis
		if vis:
			node_d["root"].position = Vector3(npc["pos"].x * v.TILE, 0.0, npc["pos"].y * v.TILE)
			var fcol := Art.faction_color(npc["faction"])
			node_d["lbl"].modulate = fcol
			var r_hp := float(npc["hp"]) / maxf(float(npc["max_hp"]), 1.0)
			node_d["hp"]["root"].visible = r_hp < 0.999
			if node_d["hp"]["root"].visible:
				set_hp_bar(v, node_d["hp"], r_hp, fcol)
	for nid in v._npc_nodes.keys():
		if not active_ids.has(nid):
			v._npc_nodes[nid]["root"].queue_free()
			v._npc_nodes.erase(nid)


static func sync_chars(v) -> void:
	while v._char_nodes.size() < v.world.chars.size():
		var c: Character = v.world.chars[v._char_nodes.size()]
		var cn := Art.create_person(v.CHAR_COLORS[c.id % 6], v.HAIR_COLORS[c.id % 6], c.char_name, false)
		var fl := SpotLight3D.new()
		fl.position = Vector3(0.0, 1.25, 0.28)
		fl.rotation_degrees = Vector3(-11.0, 180.0, 0.0)
		fl.light_color = Color(1.0, 0.95, 0.84)
		fl.light_energy = 4.5
		fl.spot_range = 26.0
		fl.spot_angle = 30.0
		fl.spot_attenuation = 1.1
		fl.shadow_enabled = false
		fl.visible = false
		(cn["rig"] as Node3D).add_child(fl)
		cn["flashlight"] = fl
		v.add_child(cn["root"])
		v._char_nodes.append(cn)

	var dt: float = v.get_process_delta_time()
	var tile: float = v.TILE
	for c in v.world.chars:
		var cn: Dictionary = v._char_nodes[c.id]
		var root: Node3D = cn["root"]
		var in_tower: bool = v.world.is_operating(c)
		root.visible = c.alive and not in_tower
		if not root.visible:
			if cn.has("flashlight"):
				(cn["flashlight"] as SpotLight3D).visible = false
			continue
		var last: Vector2 = v._last_pos.get(c.id, c.pos)
		var d: Vector2 = c.pos - last
		v._last_pos[c.id] = c.pos
		var moving := d.length() > 0.004
		v._moving[c.id] = moving
		var f: Vector2 = v._face.get(c.id, Vector2.DOWN)
		if c.id == v.controlled_id and not v.input_blocked:
			var aim_d: Vector2 = v._mouse_tile() - c.pos
			if aim_d.length_squared() > 0.004:
				f = f.lerp(aim_d.normalized(), 0.55).normalized()
		elif moving:
			f = f.lerp(d.normalized(), 0.35).normalized()
		else:
			var u: int = v.world.swarm.nearest_uid(c.pos, 8.0)
			if u >= 0:
				var zi: int = v.world.swarm.index_of(u)
				if zi >= 0:
					f = f.lerp((v.world.swarm.pos[zi] - c.pos).normalized(), 0.4).normalized()
		v._face[c.id] = f

		root.position = Vector3(c.pos.x * tile, 0.0, c.pos.y * tile)
		var rig: Node3D = cn["rig"]
		rig.rotation.y = atan2(f.x, f.y)

		var enc: bool = v.world.is_encumbered(c)
		var dodge_fx: float = float(v._char_dodge_t.get(c.id, 0.0))
		if dodge_fx > 0.0:
			dodge_fx = maxf(dodge_fx - dt, 0.0)
			v._char_dodge_t[c.id] = dodge_fx
			rig.rotation.x = 0.42 * (dodge_fx / 0.24)
		else:
			rig.rotation.x = 0.11 if c.sprinting else (0.06 if (enc or c.fatigue >= 45.0) else 0.0)

		if cn.has("flashlight"):
			var fl: SpotLight3D = cn["flashlight"]
			fl.visible = (c.id == v.controlled_id) and v._flashlight_on
			if fl.visible:
				fl.light_energy = 4.8 if v.world.is_night() else 2.0

		var cadence := 16.0 if c.sprinting else (7.8 if enc else 11.0)
		var phase: float = v._t * cadence + float(c.id)
		var swing := sin(phase) * (0.75 if c.sprinting else (0.42 if enc else 0.55)) if moving else 0.0
		var rec: float = float(v._char_recoil.get(c.id, 0.0))
		if rec > 0.0:
			rec = maxf(rec - dt * 4.5, 0.0)
			v._char_recoil[c.id] = rec
		if cn.has("leg_l"):
			cn["leg_l"].rotation.x = swing
			cn["leg_r"].rotation.x = -swing
			cn["arm_l"].rotation.x = -swing * 0.7
		if cn.has("arm_r"):
			cn["arm_r"].rotation.x = -rec * 0.72
		if cn.has("anim"):
			_play_custom_char_anim(cn["anim"] as AnimationPlayer, moving, c.sprinting, enc)
		rig.position.y = absf(sin(phase)) * (0.10 if c.sprinting else 0.07) if (moving and not cn.has("anim")) else 0.0

		var prev_hp: float = float(v._char_prev_hp.get(c.id, c.hp))
		if c.hp > prev_hp + 2.0:
			v._spawn_float_text(c.pos, "+%d HP" % int(round(c.hp - prev_hp)), Color(0.4, 1.0, 0.55))
		elif c.hp < prev_hp - 3.0 and v.world.cell_visible(v.world.cell_of(c.pos)):
			v._spawn_float_text(c.pos, "-%d" % int(round(prev_hp - c.hp)), Color(1.0, 0.35, 0.3))
		v._char_prev_hp[c.id] = c.hp

		if cn.get("armor_id", "") != c.armor and cn.has("vest_mesh"):
			cn["armor_id"] = c.armor
			var vm: MeshInstance3D = cn["vest_mesh"]
			var cloth_c: Color = cn.get("cloth", Color(0.35, 0.38, 0.42))
			match c.armor:
				"chaleco_improvisado":
					(vm.mesh as BoxMesh).size = Vector3(0.49, 0.40, 0.33)
					vm.material_override = Art.mat(Color(0.44, 0.34, 0.24), 0.85)
				"chaleco_policial":
					(vm.mesh as BoxMesh).size = Vector3(0.51, 0.43, 0.35)
					vm.material_override = Art.mat(Color(0.14, 0.20, 0.34), 0.55, 0.25)
				"armadura_militar":
					(vm.mesh as BoxMesh).size = Vector3(0.55, 0.46, 0.38)
					vm.material_override = Art.mat(Color(0.22, 0.28, 0.20), 0.45, 0.55)
				_:
					(vm.mesh as BoxMesh).size = Vector3(0.45, 0.38, 0.31)
					vm.material_override = Art.mat(Art._shade(cloth_c, 0.68), 0.78)
		if cn.get("pack_id", "") != c.pack and cn.has("pack_mesh"):
			cn["pack_id"] = c.pack
			var pm: MeshInstance3D = cn["pack_mesh"]
			match c.pack:
				"mochila_chica":
					(pm.mesh as BoxMesh).size = Vector3(0.40, 0.48, 0.22)
					pm.position = Vector3(0, 0.92, -0.23)
					pm.material_override = Art.mat(Color(0.44, 0.36, 0.24), 0.8)
				"cartuchera":
					(pm.mesh as BoxMesh).size = Vector3(0.42, 0.22, 0.16)
					pm.position = Vector3(0, 0.72, -0.18)
					pm.material_override = Art.mat(Color(0.32, 0.30, 0.22), 0.7)
				"chaleco_tactico":
					(pm.mesh as BoxMesh).size = Vector3(0.44, 0.46, 0.24)
					pm.position = Vector3(0, 0.94, -0.22)
					pm.material_override = Art.mat(Color(0.36, 0.34, 0.26), 0.65, 0.2)
				"mochila_militar":
					(pm.mesh as BoxMesh).size = Vector3(0.48, 0.58, 0.30)
					pm.position = Vector3(0, 0.96, -0.26)
					pm.material_override = Art.mat(Color(0.22, 0.28, 0.20), 0.75, 0.15)
				_:
					(pm.mesh as BoxMesh).size = Vector3(0.36, 0.42, 0.18)
					pm.position = Vector3(0, 0.92, -0.21)
					pm.material_override = Art.mat(Color(0.28, 0.26, 0.20), 0.85)

		var visual_wid: String = c.weapon
		if c.prefer_melee and visual_wid != "" and v.world.items.has(visual_wid) and v.world.items[visual_wid]["def"].has("municion"):
			visual_wid = ""
		if cn["weapon_id"] != visual_wid and cn.has("weapon_mesh"):
			cn["weapon_id"] = visual_wid
			var wm: MeshInstance3D = cn["weapon_mesh"]
			if visual_wid == "" or not v.world.items.has(visual_wid):
				wm.visible = false
			else:
				wm.visible = true
				apply_weapon_visual(wm, visual_wid, v.world.items[visual_wid]["def"])

		var is_sel: bool = v.selected.has(c.id)
		var is_pilot: bool = c.id == v.controlled_id
		var is_hold: bool = c.order["type"] == "hold"
		cn["ring"].visible = is_sel or is_hold or is_pilot
		if cn["ring"].visible:
			cn["ring"].material_override = v._ring_pilot_mat if is_pilot else (v._ring_hold_mat if is_hold else v._ring_sel_mat)
		var ratio: float = c.hp / c.max_hp
		set_hp_bar(v, cn["hp"], ratio, Color(0.35, 0.95, 0.3) if ratio > 0.4 else Color(1.0, 0.35, 0.25))
		var lbl: Label3D = cn["lbl"]
		lbl.visible = not is_pilot   # el personaje que controlás no lleva nombre flotante (queda limpio con la cámara cercana)
		var out_ammo_c := false
		if c.weapon != "" and not c.prefer_melee and v.world.items.has(c.weapon):
			var wdef: Dictionary = v.world.items[c.weapon]["def"]
			if wdef.has("municion") and int(c.ammo.get(wdef["municion"], 0)) <= 0:
				out_ammo_c = true
		if ratio < 0.30:
			lbl.modulate = Color(1.0, 0.42, 0.36, 0.96)
		elif out_ammo_c or enc:
			lbl.modulate = Color(1.0, 0.80, 0.34, 0.95)
		else:
			lbl.modulate = Color(1.0, 1.0, 1.0, 0.92)

		var work: Dictionary = cn["work"]
		var work_ratio := -1.0
		var work_col := Color(1.0, 0.88, 0.25)
		match c.order["type"]:
			"loot":
				if c.work > 0.0:
					work_ratio = c.work / v.world.bal["jugador"]["tiempo_saqueo"]
			"gather":
				if c.work > 0.0:
					work_ratio = c.work / World.NODE_GATHER_TIME
					work_col = Color(0.95, 0.72, 0.35)
			"build":
				var bi := int(c.order.get("i", -1))
				if v.world.grid.blueprints.has(bi):
					var bp: Dictionary = v.world.grid.blueprints[bi]
					work_ratio = bp["progress"] / maxf(float(v.world.grid.defs[bp["id"]].get("tiempo_construccion", 1.0)), 0.1)
			"upgrade":
				var ui := int(c.order.get("i", -1))
				if v.world.grid.upgrades.has(ui) and v.world.grid.piece[ui] != "":
					work_ratio = v.world.grid.upgrades[ui]["progress"] / maxf(float(v.world.grid.defs[v.world.grid.piece[ui]].get("tiempo_mejora", 1.5)), 0.1)
					work_col = Color(0.4, 0.9, 1.0)
			"repair":
				var ri := int(c.order.get("i", -1))
				if ri >= 0 and ri < v.world.grid.piece.size() and v.world.grid.piece[ri] != "":
					work_ratio = v.world.grid.hp[ri] / v.world.grid.max_hp(v.world.grid.piece[ri])
					work_col = Color(0.4, 0.95, 0.45)
		if work_ratio >= 0.0:
			work["root"].visible = true
			set_hp_bar(v, work, work_ratio, work_col)
		else:
			work["root"].visible = false


static func _play_custom_char_anim(ap: AnimationPlayer, moving: bool, sprinting: bool, enc: bool) -> void:
	if ap == null:
		return
	var list := ap.get_animation_list()
	if list.is_empty():
		return
	var wants: Array[String] = ["run", "correr", "walk", "caminar"] if (moving and sprinting) else (["walk", "caminar", "run", "correr"] if moving else ["idle", "quieto", "stand"])
	var chosen := ""
	for wname in wants:
		for anim_name in list:
			if String(anim_name).to_lower().find(wname) >= 0:
				chosen = String(anim_name)
				break
		if chosen != "":
			break
	if chosen == "":
		if not moving:
			if ap.is_playing():
				ap.stop()
			return
		chosen = String(list[0])
	var spd := (1.45 if sprinting else (0.72 if enc else 1.0)) if moving else 1.0
	ap.speed_scale = spd
	if ap.current_animation != chosen or not ap.is_playing():
		ap.play(chosen)


static func apply_weapon_visual(wm: MeshInstance3D, wid: String, wd: Dictionary) -> void:
	var wtype := str(wd.get("tipo", ""))
	var sz := Vector3(0.08, 0.09, 0.55)
	var col := Color(0.2, 0.2, 0.24)
	var rough := 0.4
	var metal := 0.6
	match wid:
		"cuchillo":
			sz = Vector3(0.04, 0.06, 0.36)
			col = Color(0.72, 0.76, 0.80)
			rough = 0.28; metal = 0.82
		"machete":
			sz = Vector3(0.04, 0.08, 0.62)
			col = Color(0.68, 0.72, 0.76)
			rough = 0.3; metal = 0.82
		"katana":
			sz = Vector3(0.035, 0.06, 0.86)
			col = Color(0.84, 0.88, 0.94)
			rough = 0.22; metal = 0.9
		"palanca":
			sz = Vector3(0.06, 0.06, 0.64)
			col = Color(0.72, 0.22, 0.18)
			rough = 0.5; metal = 0.55
		"bate":
			sz = Vector3(0.09, 0.09, 0.72)
			col = Color(0.56, 0.38, 0.20)
			rough = 0.75; metal = 0.05
		"hacha":
			sz = Vector3(0.08, 0.14, 0.72)
			col = Color(0.62, 0.20, 0.16)
			rough = 0.55; metal = 0.45
		"maza":
			sz = Vector3(0.14, 0.14, 0.82)
			col = Color(0.32, 0.34, 0.38)
			rough = 0.48; metal = 0.75
		"pistola":
			sz = Vector3(0.06, 0.09, 0.32)
			col = Color(0.18, 0.19, 0.23)
		"revolver":
			sz = Vector3(0.065, 0.10, 0.36)
			col = Color(0.58, 0.60, 0.65)
			rough = 0.32; metal = 0.82
		"pistola_silenciada":
			sz = Vector3(0.055, 0.085, 0.48)
			col = Color(0.12, 0.14, 0.16)
			rough = 0.35; metal = 0.7
		"subfusil":
			sz = Vector3(0.08, 0.11, 0.52)
			col = Color(0.16, 0.18, 0.22)
		"recortada":
			sz = Vector3(0.09, 0.10, 0.50)
			col = Color(0.38, 0.25, 0.15)
			rough = 0.6; metal = 0.35
		"escopeta":
			sz = Vector3(0.085, 0.10, 0.74)
			col = Color(0.34, 0.24, 0.16)
			rough = 0.55; metal = 0.45
		"escopeta_tactica":
			sz = Vector3(0.09, 0.11, 0.78)
			col = Color(0.15, 0.17, 0.19)
			rough = 0.38; metal = 0.68
		"carabina":
			sz = Vector3(0.075, 0.10, 0.76)
			col = Color(0.24, 0.26, 0.22)
		"rifle":
			sz = Vector3(0.075, 0.10, 0.94)
			col = Color(0.28, 0.22, 0.16)
			rough = 0.5; metal = 0.5
		"rifle_asalto":
			sz = Vector3(0.08, 0.11, 0.86)
			col = Color(0.18, 0.22, 0.18)
			rough = 0.4; metal = 0.65
		"arco":
			sz = Vector3(0.38, 0.06, 0.24)
			col = Color(0.46, 0.30, 0.16)
			rough = 0.72; metal = 0.1
		"ballesta":
			sz = Vector3(0.44, 0.08, 0.58)
			col = Color(0.22, 0.24, 0.20)
			rough = 0.52; metal = 0.4
		_:
			var is_melee := wtype == "cuerpo_a_cuerpo"
			var wlen := 0.55 if is_melee else (0.35 if float(wd.get("alcance", 5.0)) < 6.0 else 0.78)
			sz = Vector3(0.08, 0.09, wlen)
			col = Color(0.42, 0.28, 0.15) if is_melee else Color(0.18, 0.18, 0.22)
	(wm.mesh as BoxMesh).size = sz
	wm.position = Vector3(0, -0.1, 0.22 + sz.z * 0.42)
	wm.material_override = Art.mat(col, rough, metal)


static func sync_zombies(v) -> void:
	var sw: ZombieSwarm = v.world.swarm
	var n_kinds: int = v._zombie_mm.size()
	var mms: Array[MultiMesh] = []
	mms.resize(n_kinds)
	var min_cap := 0x7fffffff
	for k in n_kinds:
		var mm: MultiMesh = v._zombie_mm[k].multimesh
		mms[k] = mm
		min_cap = mini(min_cap, mm.instance_count)
	var vis_arr: PackedByteArray = v.world.visible
	var gw: int = v.world.grid.width
	var gh: int = v.world.grid.height
	if sw.count > min_cap:
		var need_counts := PackedInt32Array()
		need_counts.resize(n_kinds)
		need_counts.fill(0)
		for i in sw.count:
			var p0 := sw.pos[i]
			var cx0 := clampi(int(p0.x), 0, gw - 1)
			var cy0 := clampi(int(p0.y), 0, gh - 1)
			if vis_arr[cy0 * gw + cx0] == 1:
				var kk := sw.kind[i]
				if kk >= 0 and kk < n_kinds:
					need_counts[kk] += 1
		var hard_cap: int = v.MAX_ZOMBIES_HARD_CAP
		for k in n_kinds:
			if need_counts[k] > mms[k].instance_count and mms[k].instance_count < hard_cap:
				mms[k].instance_count = mini(maxi(need_counts[k], mms[k].instance_count * 2), hard_cap)
	var counts := PackedInt32Array()
	counts.resize(n_kinds)
	counts.fill(0)
	var c0: Vector2 = v.world.central_pos()
	var bar_i := 0
	var cam_c: Vector2 = v.camera_center()
	var tile: float = v.TILE
	v._next_zpos.clear()
	for i in sw.count:
		var p := sw.pos[i]
		var cx := clampi(int(p.x), 0, gw - 1)
		var cy := clampi(int(p.y), 0, gh - 1)
		if vis_arr[cy * gw + cx] == 0:
			continue
		var k := sw.kind[i]
		if k < 0 or k >= n_kinds:
			continue
		var mm := mms[k]
		var slot: int = counts[k]
		if slot >= mm.instance_count:
			continue
		counts[k] = slot + 1
		var uid := sw.uid[i]
		var prev: Vector2 = v._last_zpos.get(uid, p)
		var vel := p - prev
		v._next_zpos[uid] = p
		var dir := vel if vel.length_squared() > 0.0001 else (c0 - p)
		var yaw := atan2(dir.x, dir.y)
		var phase: float = v._t * (4.0 + sw.speed_mul[i] * 3.0) + float(uid) * 0.7
		var hit_t: float = float(v._zombie_hit_t.get(uid, 0.0))
		var lurch := sin(phase) * 0.09 + (0.28 * (hit_t / 0.14) if hit_t > 0.0 else 0.0)
		var bob := absf(sin(phase)) * 0.06
		var s: float = sw.scale_of(i)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, lurch).scaled(Vector3(s, s, s))
		mm.set_instance_transform(slot, Transform3D(basis, Vector3(p.x * tile, bob, p.y * tile)))
		var zcol := Color(2.4, 0.65, 0.5) if hit_t > 0.0 else Color.WHITE
		mm.set_instance_color(slot, zcol)
		var max_z_hp := sw.max_hp_of(i)
		var boss := sw.is_boss(i)
		if bar_i < v._zombie_bars.size() and (boss or (sw.hp[i] < max_z_hp and p.distance_squared_to(cam_c) < 400.0)):
			var zb: Dictionary = v._zombie_bars[bar_i]
			zb["root"].visible = true
			zb["root"].position = Vector3(p.x * tile, 1.68 * s, p.y * tile)
			set_hp_bar(v, zb, sw.hp[i] / max_z_hp, Color(1.0, 0.72, 0.15) if boss else Color(0.95, 0.25, 0.2))
			bar_i += 1
	var tmp: Dictionary = v._last_zpos
	v._last_zpos = v._next_zpos
	v._next_zpos = tmp
	for k in n_kinds:
		mms[k].visible_instance_count = counts[k]
	for b in range(bar_i, v._zombie_bars.size()):
		v._zombie_bars[b]["root"].visible = false


static func sync_ghost(v, pid: String) -> void:
	if pid == "":
		if v._ghost_node != null:
			v._ghost_node.visible = false
		return
	if v._ghost_id != pid:
		if v._ghost_node != null:
			v._ghost_node.queue_free()
		var ginfo := Art.create_preview_ghost(pid, v.TILE)
		v._ghost_node = ginfo["root"]
		v._ghost_mat = ginfo["mat"]
		v._ghost_id = pid
		v.add_child(v._ghost_node)
	v._ghost_node.visible = true


static func update_overlays(v) -> void:
	var g: Grid = v.world.grid
	var tile: float = v.TILE
	var over_ui: bool = v.get_viewport() != null and v.get_viewport().gui_get_hovered_control() != null
	var show_radius: bool = not v.input_blocked and (v.build_piece != "" or v.demolish or v.upgrade_mode)
	var show_cursor_overlays: bool = show_radius and not over_ui
	if v._radius_version != g.version:
		v._radius_version = g.version
		for ch in v._radius_root.get_children():
			ch.queue_free()
		var c0: Vector2 = v.world.central_pos() * tile
		add_ground_ring(v._radius_root, c0, v.world.bal["bases"]["central"]["radio_deposito"] * tile, Color(1.0, 0.9, 0.4, 0.22))
		add_ground_ring(v._radius_root, c0, g.build_radius * tile, Color(0.45, 0.85, 1.0, 0.45))
		for bs in g.bases:
			if bs["cell"] != g.central:
				var p := (Vector2(bs["cell"]) + Vector2(0.5, 0.5)) * tile
				add_ground_ring(v._radius_root, p, v.world.bal["bases"]["puesto"]["radio_deposito"] * tile, Color(1.0, 0.9, 0.4, 0.22))
				add_ground_ring(v._radius_root, p, bs["radius"] * tile, Color(0.45, 0.85, 1.0, 0.45))
		rebuild_build_grid(v)

	v._build_grid_mesh.visible = show_radius
	var show_range := false
	var range_pos := Vector2.ZERO
	var range_r := 0.0
	var range_col := Color(0.35, 0.9, 1.0, 0.55)
	if show_cursor_overlays:
		v._hover_box.visible = true
		v._hover_box.position = Vector3((v._hover.x + 0.5) * tile, 0.09, (v._hover.y + 0.5) * tile)
		if v.demolish:
			sync_ghost(v, "")
			v._hover_mat.albedo_color = Color(1.0, 0.2, 0.2, 0.5)
			var d_i := g.idx(v._hover.x, v._hover.y) if g.in_bounds(v._hover.x, v._hover.y) else -1
			var full_d := false
			if d_i >= 0:
				if g.blueprints.has(d_i):
					full_d = true
				elif g.piece[d_i] != "":
					var dpid := g.piece[d_i]
					full_d = bool(g.defs[dpid].get("reembolso_completo", false)) and g.hp[d_i] / g.max_hp(dpid) >= 0.99
			v._hover_lbl.text = "Recoger / cancelar (100%)" if full_d else "Demoler (devuelve 50% según vida)"
		elif v.upgrade_mode:
			sync_ghost(v, "")
			var err := g.can_upgrade(v._hover)
			if err == "":
				var cur_pid := g.piece[g.idx(v._hover.x, v._hover.y)]
				var next_id: String = v.world.upgrade_target(cur_pid)
				var ucost: Dictionary = v.world.upgrade_cost(cur_pid)
				var ok: bool = v.world.can_afford(ucost)
				v._hover_mat.albedo_color = Color(0.35, 0.85, 1.0, 0.52) if ok else Color(1.0, 0.3, 0.3, 0.5)
				var nd: Dictionary = g.defs[next_id]
				var reason := "" if ok else ("\n" + WorldView.error_text("sin_materiales"))
				v._hover_lbl.text = "Mejorar -> %s (%s · %.1fs)%s" % [nd["nombre"], v._fmt_cost(ucost), float(g.defs[cur_pid].get("tiempo_mejora", 1.5)), reason]
			else:
				v._hover_mat.albedo_color = Color(1.0, 0.3, 0.3, 0.4)
				if err == "requiere_reparar":
					v._hover_lbl.text = "Reparar antes de mejorar (clic der. / %s)" % GameSettings.key_name("repair")
				elif err == "sin_pieza":
					v._hover_lbl.text = "Sin pieza"
				elif err == "ya_mejorando":
					v._hover_lbl.text = "Ya mejorando"
				else:
					v._hover_lbl.text = "Nivel máximo"
		else:
			var err := g.can_build(v._hover, v.build_piece)
			var can_pay: bool = v.world.can_afford(v.world.cost_of(v.build_piece))
			var ok: bool = err == "" and can_pay
			v._hover_mat.albedo_color = Color(0.3, 1.0, 0.4, 0.48) if ok else Color(1.0, 0.3, 0.3, 0.48)
			sync_ghost(v, v.build_piece)
			v._ghost_node.position = Vector3((v._hover.x + 0.5) * tile, 0.0, (v._hover.y + 0.5) * tile)
			var orientable: bool = g.is_orientable(v.build_piece)
			v._ghost_node.rotation.y = Grid.rot_to_yaw(v.build_rot) if orientable else 0.0
			v._ghost_mat.albedo_color = Color(0.3, 1.0, 0.45, 0.42) if ok else Color(1.0, 0.25, 0.25, 0.42)
			v._ghost_mat.emission = Color(0.2, 0.9, 0.4) if ok else Color(0.9, 0.2, 0.2)
			var d: Dictionary = g.defs[v.build_piece]
			var fail_code := err if err != "" else ("" if can_pay else "sin_materiales")
			var fail_msg := ("\n" + WorldView.error_text(fail_code)) if fail_code != "" else ""
			var rot_txt := (" · [R] " + Grid.rot_label(v.build_rot)) if orientable else ""
			v._hover_lbl.text = "%s · %s · %ds%s%s" % [d["nombre"], v._fmt_cost(d["costo"]), int(d.get("tiempo_construccion", 0)), rot_txt, fail_msg]
			if d.has("alcance"):
				show_range = true
				range_pos = (Vector2(v._hover) + Vector2(0.5, 0.5)) * tile
				range_r = float(d["alcance"]) * tile
			elif d.has("radio_luz"):
				show_range = true
				range_pos = (Vector2(v._hover) + Vector2(0.5, 0.5)) * tile
				range_r = float(d["radio_luz"]) * tile
				range_col = Color(1.0, 0.88, 0.42, 0.55)
	else:
		sync_ghost(v, "")
		v._hover_box.visible = false
		if not v.input_blocked and not over_ui and g.in_bounds(v._hover.x, v._hover.y):
			var hi := g.idx(v._hover.x, v._hover.y)
			var hpid := g.piece[hi]
			if hpid != "":
				var hdef: Dictionary = g.defs[hpid]
				if hdef.has("alcance"):
					show_range = true
					range_pos = (Vector2(v._hover) + Vector2(0.5, 0.5)) * tile
					range_r = float(hdef["alcance"]) * tile
					var unmanned: bool = bool(hdef.get("requiere_operador", false)) and not g.operators.has(hi)
					if v.world.defense_out_of_ammo(hi) or unmanned:
						range_col = Color(1.0, 0.45, 0.25, 0.62)
				elif hdef.has("radio_luz"):
					show_range = true
					range_pos = (Vector2(v._hover) + Vector2(0.5, 0.5)) * tile
					range_r = float(hdef["radio_luz"]) * tile
					range_col = Color(1.0, 0.88, 0.42, 0.55)
	v._range_ring.visible = show_range
	if show_range:
		v._range_ring.position = Vector3(range_pos.x, 0.06, range_pos.y)
		v._range_ring.scale = Vector3(range_r, 1.0, range_r)
		if v._range_ring_mat != null:
			v._range_ring_mat.albedo_color = range_col
	update_aim_overlay(v, show_radius or over_ui)

	# Anillos de órdenes de destino/ataque, cola de órdenes y trazado de camino 3D para seleccionados
	var ring_idx := 0
	v._path_imm.clear_surfaces()
	var has_paths := false
	for id in v.selected:
		if id < 0 or id >= v.world.chars.size():
			continue
		var c: Character = v.world.chars[id]
		if not c.alive:
			continue
		var anchor2 := c.pos
		var has_active := false
		var otype := str(c.order.get("type", "idle"))
		if otype == "attack":
			var zi: int = v.world.swarm.index_of(int(c.order.get("uid", -1)))
			if zi >= 0:
				var zp: Vector2 = v.world.swarm.pos[zi]
				set_target_ring(v, ring_idx, zp * tile, 0.72, Color(1.0, 0.3, 0.3, 0.9))
				ring_idx += 1
				anchor2 = zp
				has_active = true
		elif otype != "idle" and otype != "follow" and otype != "hold":
			var tpos_v: Variant = order_target_pos(v.world, c.order)
			var has_path_pts := c.path_i < c.path.size()
			var col := Color(1.0, 0.45, 0.3, 0.85) if otype in ["attack_move", "attack_npc"] else (Color(1.0, 0.82, 0.3, 0.85) if otype in ["build", "upgrade", "repair", "loot", "gather", "found", "operate"] else Color(0.4, 1.0, 0.5, 0.85))
			if has_path_pts:
				var dest: Vector2 = c.path[c.path.size() - 1]
				set_target_ring(v, ring_idx, dest * tile, 0.48, col)
				ring_idx += 1
				var prev3 := Vector3(c.pos.x * tile, 0.08, c.pos.y * tile)
				for pk in range(c.path_i, c.path.size()):
					var pt2: Vector2 = c.path[pk] * tile
					var next3 := Vector3(pt2.x, 0.08, pt2.y)
					if not has_paths:
						v._path_imm.surface_begin(Mesh.PRIMITIVE_LINES)
						has_paths = true
					v._path_imm.surface_add_vertex(prev3)
					v._path_imm.surface_add_vertex(next3)
					prev3 = next3
				anchor2 = dest
				has_active = true
			elif tpos_v != null:
				var tpos: Vector2 = tpos_v
				set_target_ring(v, ring_idx, tpos * tile, 0.54, col)
				ring_idx += 1
				anchor2 = tpos
				has_active = true
		if not c.order_queue.is_empty():
			var prev_q := anchor2
			if not has_active:
				prev_q = c.pos
			for qord in c.order_queue:
				var qpos_v: Variant = order_target_pos(v.world, qord)
				if qpos_v == null:
					continue
				var qpos: Vector2 = qpos_v
				var qt := str(qord.get("type", "move"))
				var qcol := Color(1.0, 0.55, 0.32, 0.82) if qt in ["attack_move", "attack", "attack_npc"] else Color(0.35, 0.88, 1.0, 0.82)
				set_target_ring(v, ring_idx, qpos * tile, 0.42, qcol)
				ring_idx += 1
				if not has_paths:
					v._path_imm.surface_begin(Mesh.PRIMITIVE_LINES)
					has_paths = true
				v._path_imm.surface_add_vertex(Vector3(prev_q.x * tile, 0.09, prev_q.y * tile))
				v._path_imm.surface_add_vertex(Vector3(qpos.x * tile, 0.09, qpos.y * tile))
				prev_q = qpos
	if has_paths:
		v._path_imm.surface_end()
	v._path_mesh.visible = has_paths
	for k in range(ring_idx, v._target_rings.size()):
		v._target_rings[k].visible = false

	var hide_dir := bool(v.world.bal["oleadas"].get("ocultar_direccion", false))
	var show_warn: bool = not hide_dir and v.world.wave_countdown() <= v.world.warning_time()
	v._wave_marker.visible = show_warn
	if show_warn:
		var c0: Vector2 = v.world.central_pos()
		var dir2 := Vector2(cos(v.world.next_wave_angle), sin(v.world.next_wave_angle))
		var pulse := 1.0 + 0.16 * sin(v._t * 6.0)
		var pos2: Vector2 = (c0 + dir2 * (v.world.grid.build_radius + 3.2)) * tile
		v._wave_marker.position = Vector3(pos2.x, 0.18 + 0.15 * sin(v._t * 5.0), pos2.y)
		v._wave_marker.rotation.y = atan2(-dir2.x, -dir2.y)
		v._wave_marker.scale = Vector3(pulse, 1.0, pulse)
		v._wave_lbl.text = "OLEADA %d (%s)" % [v.world.wave_n + 1, v.world.wave_direction_name().to_upper()]


static func order_target_pos(w: World, ord: Dictionary) -> Variant:
	var ot := str(ord.get("type", "idle"))
	match ot:
		"move", "attack_move":
			return ord.get("dest", null)
		"attack":
			var zi := w.swarm.index_of(int(ord.get("uid", -1)))
			return w.swarm.pos[zi] if zi >= 0 else null
		"attack_npc":
			var nid := int(ord.get("nid", -1))
			for npc in w.npcs:
				if int(npc["id"]) == nid and npc["alive"]:
					return npc["pos"]
			return null
		"loot":
			var cid := int(ord.get("cid", -1))
			return w.containers[cid].pos if w.containers.has(cid) else null
		"gather":
			var rnid := int(ord.get("nid", -1))
			return w.resource_nodes[rnid]["pos"] if w.resource_nodes.has(rnid) else null
		"build", "upgrade", "repair", "operate":
			var i := int(ord.get("i", -1))
			if i >= 0 and i < w.grid.width * w.grid.height:
				return Vector2(w.grid.cell_of(i)) + Vector2(0.5, 0.5)
			return null
		"found":
			var si := int(ord.get("site", -1))
			return w.sites[si]["pos"] if (si >= 0 and si < w.sites.size()) else null
		"recruit":
			var ri := int(ord.get("rid", -1))
			return w.recruits[ri]["pos"] if (ri >= 0 and ri < w.recruits.size()) else null
	return null


static func set_target_ring(v, idx: int, pos2: Vector2, radius: float, col: Color) -> void:
	while v._target_rings.size() <= idx:
		var mi := MeshInstance3D.new()
		mi.mesh = Art.ring_mesh(0.8, 1.0, 32)
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = col
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = rmat
		v.add_child(mi)
		v._target_rings.append(mi)
	var r: MeshInstance3D = v._target_rings[idx]
	r.visible = true
	r.position = Vector3(pos2.x, 0.05, pos2.y)
	r.scale = Vector3(radius, 1.0, radius)
	(r.material_override as StandardMaterial3D).albedo_color = col


static func add_ground_ring(parent: Node3D, pos2: Vector2, radius: float, col: Color, thickness: float = 0.18) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Art.ring_mesh(maxf(radius - thickness, 0.05), radius, 48)
	mi.position = Vector3(pos2.x, 0.045, pos2.y)
	mi.material_override = Art.mat(col, 1.0, 0.0, true)
	parent.add_child(mi)


static func aim_has_target(v, origin: Vector2, aim: Vector2, d_norm: Vector2, occ_range: float, st: Dictionary) -> bool:
	var pellets := int(st.get("perdigones", 1))
	var max_r := float(st["alcance"])
	var sw: ZombieSwarm = v.world.swarm
	var vis_arr: PackedByteArray = v.world.visible
	var gw: int = v.world.grid.width
	var gh: int = v.world.grid.height
	if max_r <= 1.6 or pellets > 1:
		var ang_cos := cos(1.22 if max_r <= 1.6 else float(st.get("dispersion", 0.55)))
		var reach := minf(max_r + 0.35, occ_range) if max_r <= 1.6 else (max_r + 0.5)
		if sw._sp_w > 0 and sw._sp_h > 0:
			var x0 := clampi(int(floor(origin.x - reach)), 0, sw._sp_w - 1)
			var x1 := clampi(int(floor(origin.x + reach)), 0, sw._sp_w - 1)
			var y0 := clampi(int(floor(origin.y - reach)), 0, sw._sp_h - 1)
			var y1 := clampi(int(floor(origin.y + reach)), 0, sw._sp_h - 1)
			for cy in range(y0, y1 + 1):
				var row := cy * sw._sp_w
				for cx in range(x0, x1 + 1):
					var i := sw._cell_head[row + cx]
					while i >= 0:
						var zp := sw.pos[i]
						var vec := zp - origin
						var l := vec.length()
						if l <= reach and (l < 0.05 or (vec / l).dot(d_norm) >= ang_cos) and vis_arr[cy * gw + cx] == 1 and v.world._has_los(origin, zp, false):
							return true
						i = sw._znext[i]
		else:
			for i in sw.count:
				var zp := sw.pos[i]
				var vec := zp - origin
				var l := vec.length()
				if l <= reach and (l < 0.05 or (vec / l).dot(d_norm) >= ang_cos) and v.world.cell_visible(v.world.cell_of(zp)) and v.world._has_los(origin, zp, false):
					return true
		for npc in v.world.npcs:
			if npc["alive"] and npc["faction"] == "hostil":
				var np: Vector2 = npc["pos"]
				var vec := np - origin
				var l := vec.length()
				if l <= reach and (l < 0.05 or vec.normalized().dot(d_norm) >= ang_cos) and v.world.cell_visible(v.world.cell_of(np)) and v.world._has_los(origin, np, false):
					return true
		return false
	if sw._sp_w > 0 and sw._sp_h > 0:
		var end_shot := origin + d_norm * occ_range
		var min_x := minf(origin.x, minf(end_shot.x, aim.x)) - 1.5
		var max_x := maxf(origin.x, maxf(end_shot.x, aim.x)) + 1.5
		var min_y := minf(origin.y, minf(end_shot.y, aim.y)) - 1.5
		var max_y := maxf(origin.y, maxf(end_shot.y, aim.y)) + 1.5
		var x0 := clampi(int(floor(min_x)), 0, sw._sp_w - 1)
		var x1 := clampi(int(floor(max_x)), 0, sw._sp_w - 1)
		var y0 := clampi(int(floor(min_y)), 0, sw._sp_h - 1)
		var y1 := clampi(int(floor(max_y)), 0, sw._sp_h - 1)
		for cy in range(y0, y1 + 1):
			var row := cy * sw._sp_w
			for cx in range(x0, x1 + 1):
				if vis_arr[cy * gw + cx] == 0:
					continue
				var i := sw._cell_head[row + cx]
				while i >= 0:
					var zp := sw.pos[i]
					var vec := zp - origin
					var proj := vec.dot(d_norm)
					if proj > 0.05 and proj <= occ_range:
						var perp := absf(vec.x * d_norm.y - vec.y * d_norm.x)
						var hit_r := 0.56 * sw.scale_of(i)
						if (perp <= hit_r or zp.distance_to(aim) <= hit_r) and v.world._has_los(origin, zp, false):
							return true
					i = sw._znext[i]
	else:
		for i in sw.count:
			var zp := sw.pos[i]
			var cx := clampi(int(zp.x), 0, gw - 1)
			var cy := clampi(int(zp.y), 0, gh - 1)
			if vis_arr[cy * gw + cx] == 0:
				continue
			var vec := zp - origin
			var proj := vec.dot(d_norm)
			if proj <= 0.05 or proj > occ_range:
				continue
			var perp := absf(vec.x * d_norm.y - vec.y * d_norm.x)
			var hit_r := 0.56 * sw.scale_of(i)
			if (perp <= hit_r or zp.distance_to(aim) <= hit_r) and v.world._has_los(origin, zp, false):
				return true
	for npc in v.world.npcs:
		if not npc["alive"] or npc["faction"] != "hostil":
			continue
		var np: Vector2 = npc["pos"]
		if not v.world.cell_visible(v.world.cell_of(np)):
			continue
		var vec := np - origin
		var proj := vec.dot(d_norm)
		if proj <= 0.05 or proj > occ_range:
			continue
		var perp := absf(vec.x * d_norm.y - vec.y * d_norm.x)
		if (perp <= 0.55 or np.distance_to(aim) <= 0.65) and v.world._has_los(origin, np, false):
			return true
	return false


static func update_aim_overlay(v, show_radius: bool) -> void:
	var ch: Character = v.active_controlled()
	if show_radius or v.input_blocked or ch == null or v._cam == null or v.world.is_operating(ch):
		v._aim_reticle.visible = false
		v._aim_line.visible = false
		return
	var tile: float = v.TILE
	var aim: Vector2 = v._mouse_tile()
	var dir := aim - ch.pos
	var dist := dir.length()
	var d_norm: Vector2 = (dir / dist) if dist > 0.001 else (v._face.get(ch.id, Vector2.DOWN) as Vector2)
	var st: Dictionary = v.world.weapon_stats(ch)
	var max_r := float(st["alcance"])
	var occ_r: float = v.world._ray_wall_dist(ch.pos, d_norm, max_r)
	var has_target := aim_has_target(v, ch.pos, aim, d_norm, occ_r, st)
	var in_range := dist <= occ_r + (0.35 if max_r <= 1.6 else 0.0)
	var col := Color(1.0, 0.32, 0.24, 0.94) if has_target else (Color(0.45, 0.96, 0.72, 0.88) if in_range else Color(1.0, 0.72, 0.28, 0.78))
	v._aim_reticle_mat.albedo_color = col
	v._aim_reticle.visible = true
	v._aim_reticle.position = Vector3(aim.x * tile, 0.08, aim.y * tile)
	v._aim_reticle.rotation.y = v._t * 0.9 if has_target else 0.0

	var end_d := minf(dist, occ_r)
	if end_d < 0.25:
		v._aim_line.visible = false
		return
	var end_p := ch.pos + d_norm * end_d
	var p0 := Vector3(ch.pos.x * tile, 1.05, ch.pos.y * tile)
	var p1 := Vector3(end_p.x * tile, 0.85, end_p.y * tile)
	var line_len := p0.distance_to(p1)
	if line_len < 0.1:
		v._aim_line.visible = false
		return
	v._aim_line.visible = true
	v._aim_line_mat.albedo_color = Color(col.r, col.g, col.b, 0.52 if has_target else 0.28)
	v._aim_line.global_position = (p0 + p1) * 0.5
	v._aim_line.scale = Vector3(1.0, 1.0, line_len)
	if Vector2(p1.x - p0.x, p1.z - p0.z).length() > 0.01:
		v._aim_line.look_at(p1, Vector3.UP)


static func rebuild_build_grid(v) -> void:
	if v.world.grid.bases.is_empty():
		v._build_grid_mesh.mesh = null
		return
	var tile: float = v.TILE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	for bs in v.world.grid.bases:
		var r := int(ceil(bs["radius"]))
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if Vector2(dx, dy).length() <= bs["radius"]:
					var cell: Vector2i = bs["cell"] + Vector2i(dx, dy)
					var x0 := float(cell.x) * tile
					var z0 := float(cell.y) * tile
					var x1 := x0 + tile
					var z1 := z0 + tile
					var y := 0.04
					for seg in [
						[Vector3(x0, y, z0), Vector3(x1, y, z0)],
						[Vector3(x1, y, z0), Vector3(x1, y, z1)],
						[Vector3(x1, y, z1), Vector3(x0, y, z1)],
						[Vector3(x0, y, z1), Vector3(x0, y, z0)]
					]:
						st.add_vertex(seg[0])
						st.add_vertex(seg[1])
	v._build_grid_mesh.mesh = st.commit()
	v._build_grid_mesh.material_override = Art.mat(Color(1.0, 1.0, 1.0, 0.14), 1.0, 0.0, true)
