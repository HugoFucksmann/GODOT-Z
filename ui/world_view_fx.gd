class_name WorldViewFx
extends RefCounted
## Efectos visuales 3D con pooling, decals de sangre, textos flotantes y partículas ambientales para WorldView.


static func update_decals(v, delta: float) -> void:
	var sw: ZombieSwarm = v.world.swarm
	for p in sw.death_log:
		if v.world.cell_visible(v.world.cell_of(p)):
			v._decals.append({"p": p, "age": 0.0, "r": randf_range(0.45, 0.75)})
	sw.death_log.clear()
	for d in v._decals:
		d["age"] += delta
	v._decals = v._decals.filter(func(d): return d["age"] < 30.0)
	var max_d: int = v.MAX_DECALS
	if v._decals.size() > max_d:
		v._decals = v._decals.slice(v._decals.size() - max_d)
	var mm: MultiMesh = v._decal_mm.multimesh
	var tile: float = v.TILE
	for i in v._decals.size():
		var d: Dictionary = v._decals[i]
		var r: float = d["r"]
		var a := clampf(1.0 - d["age"] / 30.0, 0.0, 1.0) * 0.65
		var pos3 := Vector3(d["p"].x * tile, 0.02, d["p"].y * tile)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(r, 1.0, r * 0.85)), pos3))
		mm.set_instance_color(i, Color(0.34, 0.03, 0.03, a))
	mm.visible_instance_count = v._decals.size()


static func fx_box_mesh(v, sz: Vector3) -> BoxMesh:
	var key := "%d_%d_%d" % [roundi(sz.x * 100.0), roundi(sz.y * 100.0), roundi(sz.z * 100.0)]
	if v._fx_box_meshes.has(key):
		return v._fx_box_meshes[key]
	var bm := BoxMesh.new()
	bm.size = sz
	v._fx_box_meshes[key] = bm
	return bm


static func fx_sphere_mesh(v, r: float) -> SphereMesh:
	var key := roundi(r * 100.0)
	if v._fx_sphere_meshes.has(key):
		return v._fx_sphere_meshes[key]
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	v._fx_sphere_meshes[key] = sm
	return sm


static func fx_ring(v) -> Mesh:
	if v._fx_ring_mesh == null:
		v._fx_ring_mesh = Art.ring_mesh(0.92, 1.0, 36)
	return v._fx_ring_mesh


static func acquire_fx_mat(v, col: Color, unshaded: bool = false, emit_col: Color = Color.BLACK, emit_e: float = 0.0, double_sided: bool = false) -> StandardMaterial3D:
	var m: StandardMaterial3D = v._fx_mat_pool.pop_back() if not v._fx_mat_pool.is_empty() else StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.cull_mode = BaseMaterial3D.CULL_DISABLED if double_sided else BaseMaterial3D.CULL_BACK
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = emit_e
	else:
		m.emission_enabled = false
	return m


static func acquire_fx_mesh(v, mesh: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi: MeshInstance3D
	if not v._fx_mesh_pool.is_empty():
		mi = v._fx_mesh_pool.pop_back()
		mi.rotation = Vector3.ZERO
		mi.scale = Vector3.ONE
		mi.visible = true
	else:
		mi = MeshInstance3D.new()
		v.add_child(mi)
	mi.mesh = mesh
	mi.material_override = mat
	return mi


static func on_shot_kind(v, from: Vector2, to: Vector2, kind: String) -> void:
	var shot_y := 1.15
	if kind == "turret":
		var fcell: Vector2i = v.world.cell_of(from)
		if v.world.grid.in_bounds(fcell.x, fcell.y):
			var fi: int = v.world.grid.idx(fcell.x, fcell.y)
			var d2 := to - from
			if d2.length_squared() > 0.001:
				v._turret_aim[fi] = atan2(d2.x, d2.y)
				v._turret_aim_t[fi] = 1.4
			v._turret_recoil[fi] = 1.0
		if from.distance_to(v.camera_center()) < 16.0:
			v._shake_amp = maxf(v._shake_amp, 0.055)
	else:
		var tower_shot := false
		var fcell: Vector2i = v.world.cell_of(from)
		if kind == "rifle" and v.world.grid.in_bounds(fcell.x, fcell.y):
			var fi: int = v.world.grid.idx(fcell.x, fcell.y)
			var fpid: String = v.world.grid.piece[fi]
			if fpid in ["torre_vigia", "torre_vigia_piedra"] and v.world.grid.operators.has(fi):
				tower_shot = true
				shot_y = 3.05 if fpid == "torre_vigia_piedra" else 2.85
				var d2 := to - from
				if d2.length_squared() > 0.001:
					v._turret_aim[fi] = atan2(d2.x, d2.y)
					v._turret_aim_t[fi] = 1.2
		if not tower_shot:
			for ch in v.world.alive_chars():
				if ch.pos.distance_squared_to(from) < 0.2:
					v._char_recoil[ch.id] = 1.0
					break
		if kind == "shotgun" and from.distance_to(v.camera_center()) < 16.0:
			v._shake_amp = maxf(v._shake_amp, 0.08)

	var tile: float = v.TILE
	var p0 := Vector3(from.x * tile, shot_y, from.y * tile)
	var p1 := Vector3(to.x * tile, 0.95, to.y * tile)
	if kind != "melee":
		var d := p0.distance_to(p1)
		if d < 0.05:
			return
		var w := 0.095 if kind == "turret" else (0.08 if kind == "rifle" else (0.04 if kind in ["bow", "silenced"] else 0.065))
		var bcol := Color(0.55, 0.95, 1.0, 0.95) if kind == "turret" else (Color(0.82, 0.9, 0.7, 0.88) if kind == "bow" else (Color(0.75, 0.88, 0.96, 0.72) if kind == "silenced" else Color(1.0, 0.95, 0.55, 0.95)))
		var m := acquire_fx_mat(v, bcol, true, bcol, 2.0 if kind == "silenced" else 3.0)
		var beam := acquire_fx_mesh(v, fx_box_mesh(v, Vector3(w, w, 1.0)), m)
		beam.global_position = (p0 + p1) * 0.5
		if Vector2(p1.x - p0.x, p1.z - p0.z).length() > 0.01:
			beam.look_at(p1, Vector3.UP)
		beam.scale = Vector3(1.0, 1.0, d)
		v._fx_nodes.append({"node": beam, "mat": m, "pooled": true, "t": 0.0, "dur": 0.16 if kind == "bow" else (0.10 if kind == "silenced" else 0.13)})
		if not kind in ["bow", "silenced"]:
			var mm := acquire_fx_mat(v, Color(1.0, 0.88, 0.45, 0.95), true, Color(1.0, 0.75, 0.25), 3.2)
			var muz := acquire_fx_mesh(v, fx_sphere_mesh(v, 0.22 if kind == "shotgun" else 0.15), mm)
			muz.position = p0
			v._fx_nodes.append({"node": muz, "mat": mm, "pooled": true, "t": 0.0, "dur": 0.07})
			if p0.distance_to(v._cam_pivot.position) < 42.0:
				var flash_l := OmniLight3D.new()
				flash_l.light_color = Color(0.65, 0.9, 1.0) if kind == "turret" else Color(1.0, 0.82, 0.45)
				flash_l.light_energy = 3.0
				flash_l.omni_range = 6.5
				flash_l.position = p0
				v.add_child(flash_l)
				v._fx_nodes.append({"node": flash_l, "light": flash_l, "t": 0.0, "dur": 0.07})
	else:
		var m := acquire_fx_mat(v, Color(1.0, 0.72, 0.35, 0.92), true, Color(1.0, 0.48, 0.22), 2.2)
		var slash := acquire_fx_mesh(v, fx_box_mesh(v, Vector3(1.25, 0.07, 0.24)), m)
		slash.global_position = (p0 + p1) * 0.5
		if Vector2(p1.x - p0.x, p1.z - p0.z).length() > 0.01:
			slash.look_at(p1, Vector3.UP)
		slash.rotate_y(-0.6)
		v._fx_nodes.append({"node": slash, "mat": m, "pooled": true, "spin_y": 9.5, "t": 0.0, "dur": 0.14})


static func on_noise_emitted(v, origin: Vector2, radius: float) -> void:
	if v._fx_nodes.size() > 160 or not v.world.cell_visible(v.world.cell_of(origin)):
		return
	var tile: float = v.TILE
	var m := acquire_fx_mat(v, Color(1.0, 0.86, 0.45, 0.42), true, Color.BLACK, 0.0, true)
	var ring := acquire_fx_mesh(v, fx_ring(v), m)
	ring.position = Vector3(origin.x * tile, 0.06, origin.y * tile)
	ring.scale = Vector3(0.6, 1.0, 0.6)
	var max_s := clampf(radius * 0.28 * tile, 3.0, 13.0)
	v._fx_nodes.append({"node": ring, "mat": m, "pooled": true, "base_alpha": 0.42, "grow_to": max_s, "t": 0.0, "dur": 0.42})


static func on_char_dodged(v, cid: int, dir: Vector2) -> void:
	v._char_dodge_t[cid] = 0.24
	if cid < 0 or cid >= v.world.chars.size() or v._fx_nodes.size() > 160:
		return
	var p: Vector2 = v.world.chars[cid].pos
	var tile: float = v.TILE
	var p3 := Vector3(p.x * tile, 0.18, p.y * tile)
	var bm := fx_box_mesh(v, Vector3(0.16, 0.16, 0.16))
	for _k in 4:
		var m := acquire_fx_mat(v, Color(0.68, 0.64, 0.56, 0.75))
		var sp := acquire_fx_mesh(v, bm, m)
		sp.position = p3 + Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))
		var vel := Vector3(-dir.x * 1.4 + randf_range(-0.8, 0.8), randf_range(0.7, 1.5), -dir.y * 1.4 + randf_range(-0.8, 0.8))
		v._fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": vel, "no_grav": true, "t": 0.0, "dur": 0.26})


static func on_trap_triggered(v, pos2: Vector2) -> void:
	var tcell: Vector2i = v.world.cell_of(pos2)
	if not v.world.cell_visible(tcell):
		return
	if v.world.grid.in_bounds(tcell.x, tcell.y):
		v._trap_pulse[v.world.grid.idx(tcell.x, tcell.y)] = 0.28
	if v._fx_nodes.size() > 160:
		return
	var p3 := Vector3(pos2.x * v.TILE, 0.28, pos2.y * v.TILE)
	var bm := fx_box_mesh(v, Vector3(0.12, 0.12, 0.12))
	for _k in 4:
		var m := acquire_fx_mat(v, Color(0.95, 0.78, 0.35, 0.95), false, Color(1.0, 0.65, 0.2), 1.3)
		var sp := acquire_fx_mesh(v, bm, m)
		sp.position = p3
		var vel := Vector3(randf_range(-2.2, 2.2), randf_range(1.8, 3.3), randf_range(-2.2, 2.2))
		v._fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": vel, "t": 0.0, "dur": 0.26})


static func on_zombie_hit(v, pos2: Vector2, amount: float) -> void:
	if not v.world.cell_visible(v.world.cell_of(pos2)):
		return
	var uid: int = v.world.swarm.nearest_uid(pos2, 0.95)
	if uid >= 0:
		v._zombie_hit_t[uid] = 0.14
	if amount >= 14.0 or v._hit_pop_cd <= 0.0:
		var dmg_col := Color(1.0, 0.85, 0.25) if amount >= 28.0 else Color(1.0, 0.38, 0.32)
		spawn_float_text(v, pos2, "-%d" % int(round(amount)), dmg_col)
		v._hit_pop_cd = 0.06
	var p3 := Vector3(pos2.x * v.TILE, 0.9, pos2.y * v.TILE)
	var bm := fx_box_mesh(v, Vector3(0.14, 0.14, 0.14))
	for _k in 3:
		var m := acquire_fx_mat(v, Color(0.75, 0.06, 0.06, 0.95))
		var sp := acquire_fx_mesh(v, bm, m)
		sp.position = p3
		var vel := Vector3(randf_range(-2.4, 2.4), randf_range(1.4, 3.4), randf_range(-2.4, 2.4))
		v._fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": vel, "t": 0.0, "dur": 0.28})


static func on_piece_fx(v, cell: Vector2i, id: String, built: bool) -> void:
	if not v.world.cell_explored(cell):
		return
	if not built and Vector2(cell).distance_to(v.camera_center()) < 22.0:
		v._shake_amp = maxf(v._shake_amp, 0.22)
	var tile: float = v.TILE
	var p3 := Vector3((cell.x + 0.5) * tile, 0.6, (cell.y + 0.5) * tile)
	var mat_id := str(v.world.grid.defs.get(id, {}).get("material", ""))
	var col := Color(0.75, 0.65, 0.45, 0.9) if built else Color(0.45, 0.3, 0.18, 0.95)
	if mat_id == "metal":
		col = Color(0.6, 0.65, 0.7, 0.95)
	elif mat_id == "piedra":
		col = Color(0.64, 0.64, 0.60, 0.95) if built else Color(0.46, 0.46, 0.44, 0.95)
	var bm := fx_box_mesh(v, Vector3(0.2, 0.2, 0.2))
	for _k in 6:
		var m := acquire_fx_mat(v, col)
		var sp := acquire_fx_mesh(v, bm, m)
		sp.position = p3
		var vel := Vector3(randf_range(-2.6, 2.6), randf_range(1.8, 4.2), randf_range(-2.6, 2.6))
		v._fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": vel, "t": 0.0, "dur": 0.42})


static func recycle_float_label(v, lbl: Label3D) -> void:
	if v._float_label_pool.size() < 32:
		lbl.visible = false
		v._float_label_pool.append(lbl)
	else:
		lbl.queue_free()


static func spawn_float_text(v, pos2: Vector2, txt: String, col: Color) -> void:
	if v._float_texts.size() > 24:
		var old: Dictionary = v._float_texts.pop_front()
		recycle_float_label(v, old["lbl"] as Label3D)
	var lbl: Label3D
	if not v._float_label_pool.is_empty():
		lbl = v._float_label_pool.pop_back()
		lbl.visible = true
	else:
		lbl = Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 38
		lbl.pixel_size = 0.015
		lbl.outline_size = 8
		v.add_child(lbl)
	lbl.text = txt
	lbl.position = Vector3(pos2.x * v.TILE + randf_range(-0.35, 0.35), 2.15, pos2.y * v.TILE)
	lbl.modulate = col
	v._float_texts.append({"lbl": lbl, "t": 0.0, "dur": 0.72, "vy": 1.65})


static func update_float_texts(v, delta: float) -> void:
	var keep: Array = []
	for ft in v._float_texts:
		ft["t"] += delta
		var lbl: Label3D = ft["lbl"]
		if ft["t"] < ft["dur"]:
			lbl.position.y += float(ft["vy"]) * delta
			lbl.modulate.a = clampf(1.0 - ft["t"] / ft["dur"], 0.0, 1.0)
			keep.append(ft)
		else:
			recycle_float_label(v, lbl)
	v._float_texts = keep


static func update_ambient_fx(v, delta: float) -> void:
	for k in v._zombie_hit_t.keys():
		var nt: float = float(v._zombie_hit_t[k]) - delta
		if nt <= 0.0:
			v._zombie_hit_t.erase(k)
		else:
			v._zombie_hit_t[k] = nt
	v._ember_t -= delta
	if v._ember_t <= 0.0 and v._fx_nodes.size() < 120:
		v._ember_t = 0.16
		var c0: Vector2 = v.world.central_pos()
		var cam_c: Vector2 = v.camera_center()
		var tile: float = v.TILE
		if c0.distance_to(cam_c) < 28.0:
			var m := acquire_fx_mat(v, Color(1.0, 0.62, 0.18, 0.9), true, Color(1.0, 0.45, 0.1), 2.4)
			var sp := acquire_fx_mesh(v, fx_box_mesh(v, Vector3(0.08, 0.08, 0.08)), m)
			sp.position = Vector3(c0.x * tile - 2.5 + randf_range(-0.25, 0.25), 0.55, c0.y * tile + 1.1 + randf_range(-0.25, 0.25))
			v._fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": Vector3(randf_range(-0.3, 0.3), 1.4, randf_range(-0.3, 0.3)), "no_grav": true, "t": 0.0, "dur": 0.75})
		var ci: int = v.world.grid.central_idx
		if v.world.grid.hp[ci] / v.world.grid.max_hp(Grid.CENTRAL_ID) < 0.6:
			var smm := acquire_fx_mat(v, Color(0.22, 0.22, 0.24, 0.55))
			var sm := acquire_fx_mesh(v, fx_box_mesh(v, Vector3(0.38, 0.38, 0.38)), smm)
			sm.position = Vector3(c0.x * tile + randf_range(-0.8, 0.8), 2.1, c0.y * tile + randf_range(-0.8, 0.8))
			v._fx_nodes.append({"node": sm, "mat": smm, "pooled": true, "vel": Vector3(0.25, 1.5, -0.2), "no_grav": true, "t": 0.0, "dur": 1.1})


static func update_fx(v, delta: float) -> void:
	var keep: Array = []
	for f in v._fx_nodes:
		f["t"] += delta
		if f["t"] < f["dur"]:
			var prog: float = f["t"] / f["dur"]
			var ratio: float = 1.0 - prog
			if f.has("mat"):
				f["mat"].albedo_color.a = ratio * float(f.get("base_alpha", 1.0))
			if f.has("grow_to"):
				var gs := lerpf(0.6, float(f["grow_to"]), prog)
				(f["node"] as Node3D).scale = Vector3(gs, 1.0, gs)
			if f.has("light"):
				f["light"].light_energy = 3.0 * ratio
			if f.has("spin_y"):
				(f["node"] as Node3D).rotate_y(float(f["spin_y"]) * delta)
			if f.has("vel"):
				if not f.get("no_grav", false):
					f["vel"].y -= 9.8 * delta
				f["node"].position += f["vel"] * delta
			keep.append(f)
		else:
			if f.get("pooled", false):
				var mi: MeshInstance3D = f["node"]
				mi.visible = false
				mi.material_override = null
				if v._fx_mesh_pool.size() < 180:
					v._fx_mesh_pool.append(mi)
				else:
					mi.queue_free()
				if f.has("mat") and v._fx_mat_pool.size() < 180:
					v._fx_mat_pool.append(f["mat"] as StandardMaterial3D)
			else:
				f["node"].queue_free()
	v._fx_nodes = keep
