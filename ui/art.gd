class_name Art
extends RefCounted
## Generador de geometría y materiales 3D procedurales (estilo post-apocalíptico estilizado).
## Todo se construye con mallas y materiales compartidos para alto rendimiento.

static var _mats := {}
static var _vcolor_mat: StandardMaterial3D
static var _vcolor_unshaded: StandardMaterial3D
static var _ring_meshes := {}
static var _decor_meshes := {}
static var _zombie_meshes := {}
static var _disc_mesh: ArrayMesh
static var _assets_cfg := {}
static var _asset_cache := {}

static func configure(assets_cfg: Dictionary) -> void:
	_assets_cfg = assets_cfg
	_asset_cache.clear()
	_decor_meshes.clear()
	_zombie_meshes.clear()

static func _asset_entry(category: String, id: String) -> Dictionary:
	var cat: Variant = _assets_cfg.get(category, {})
	if cat is Dictionary:
		var e: Variant = cat.get(id, {})
		if e is Dictionary:
			return e
	return {}

static func _load_asset_resource(path: String) -> Resource:
	if path == "":
		return null
	if _asset_cache.has(path):
		return _asset_cache[path]
	if not ResourceLoader.exists(path):
		_asset_cache[path] = null
		return null
	var res := ResourceLoader.load(path)
	_asset_cache[path] = res
	return res

static func _find_named_node(node: Node, names: Array) -> Node:
	var low := node.name.to_lower()
	for n in names:
		if low == String(n).to_lower():
			return node
	for ch in node.get_children():
		var found := _find_named_node(ch, names)
		if found != null:
			return found
	return null

static func _collect_mesh_aabb(node: Node, xform: Transform3D, out: Array) -> void:
	var xf := xform
	if node is Node3D:
		xf = xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var a := mi.mesh.get_aabb()
			for corner_i in 8:
				var pt: Vector3 = xf * a.get_endpoint(corner_i)
				if out.is_empty():
					out.append(AABB(pt, Vector3.ZERO))
				else:
					out[0] = out[0].expand(pt)
	for ch in node.get_children():
		_collect_mesh_aabb(ch, xf, out)

static func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for ch in node.get_children():
		var m := _find_first_mesh_instance(ch)
		if m != null:
			return m
	return null

static func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var ap := _find_anim_player(ch)
		if ap != null:
			return ap
	return null

static func _try_load_model(category: String, id: String, fit_footprint: Vector2 = Vector2.ZERO) -> Node3D:
	var cfg := _asset_entry(category, id)
	var path := str(cfg.get("path", ""))
	var res := _load_asset_resource(path)
	if res == null:
		return null
	var inst: Node3D = null
	if res is PackedScene:
		var spawned: Node = (res as PackedScene).instantiate()
		if spawned is Node3D:
			inst = spawned as Node3D
		else:
			spawned.queue_free()
			return null
	elif res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res as Mesh
		inst = mi
	else:
		return null
	var holder := Node3D.new()
	holder.add_child(inst)
	var rot_y := deg_to_rad(float(cfg.get("rot_y", 0.0)))
	inst.rotation.y = rot_y
	var sc_arr: Array = cfg.get("scale", [1.0, 1.0, 1.0])
	var sc := Vector3(float(sc_arr[0]), float(sc_arr[1]), float(sc_arr[2]))
	var target_w := fit_footprint.x
	var target_d := fit_footprint.y
	if target_w <= 0.0 and cfg.has("fit_tile"):
		var ft := float(cfg["fit_tile"]) * 2.0
		target_w = ft
		target_d = ft
	if target_w > 0.0 and target_d > 0.0:
		var box_arr := []
		_collect_mesh_aabb(inst, Transform3D.IDENTITY, box_arr)
		if not box_arr.is_empty():
			var ab: AABB = box_arr[0]
			var sx := target_w / maxf(ab.size.x, 0.01)
			var sz := target_d / maxf(ab.size.z, 0.01)
			var uni := minf(sx, sz)
			sc *= Vector3(sx if fit_footprint != Vector2.ZERO else uni, uni, sz if fit_footprint != Vector2.ZERO else uni)
	inst.scale = sc
	var off_arr: Array = cfg.get("offset", [0.0, 0.0, 0.0])
	inst.position = Vector3(float(off_arr[0]), float(off_arr[1]), float(off_arr[2]))
	return holder

static func _try_load_mesh(category: String, id: String) -> Mesh:
	var cfg := _asset_entry(category, id)
	var res := _load_asset_resource(str(cfg.get("path", "")))
	if res == null:
		return null
	if res is Mesh:
		return res as Mesh
	if res is PackedScene:
		var tmp: Node = (res as PackedScene).instantiate()
		var mi := _find_first_mesh_instance(tmp)
		var out: Mesh = mi.mesh if mi != null else null
		tmp.queue_free()
		return out
	return null

static func vcolor_material() -> StandardMaterial3D:
	if _vcolor_mat == null:
		_vcolor_mat = StandardMaterial3D.new()
		_vcolor_mat.vertex_color_use_as_albedo = true
		_vcolor_mat.roughness = 0.88
	return _vcolor_mat

static func vcolor_unshaded_material() -> StandardMaterial3D:
	if _vcolor_unshaded == null:
		_vcolor_unshaded = StandardMaterial3D.new()
		_vcolor_unshaded.vertex_color_use_as_albedo = true
		_vcolor_unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _vcolor_unshaded

static func mat(col: Color, rough: float = 0.85, metal: float = 0.0, unshaded: bool = false, emit: Color = Color.BLACK, emit_energy: float = 1.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s|%s|%.2f" % [col.to_html(true), rough, metal, str(unshaded), emit.to_html(false), emit_energy]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if col.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emit != Color.BLACK:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_energy
	_mats[key] = m
	return m

static func _shade(c: Color, k: float) -> Color:
	return Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), c.a)

# ----------------------------------------------------------------- helpers SurfaceTool

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)

static func _add_box(st: SurfaceTool, center: Vector3, sz: Vector3, col: Color, rot_y: float = 0.0) -> void:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var basis := Basis(Vector3.UP, rot_y)
	var pts := [
		Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz),
		Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)
	]
	for i in 8:
		pts[i] = center + basis * pts[i]
	_quad(st, pts[4], pts[5], pts[6], pts[7], _shade(col, 1.12)) # top
	_quad(st, pts[3], pts[2], pts[1], pts[0], _shade(col, 0.6))  # bottom
	_quad(st, pts[3], pts[7], pts[6], pts[2], col)               # +Z front
	_quad(st, pts[1], pts[5], pts[4], pts[0], _shade(col, 0.85)) # -Z back
	_quad(st, pts[2], pts[6], pts[5], pts[1], _shade(col, 0.92)) # +X right
	_quad(st, pts[0], pts[4], pts[7], pts[3], _shade(col, 0.82)) # -X left

static func _add_cyl(st: SurfaceTool, bot: Vector3, top: Vector3, rb: float, rt: float, segs: int, col: Color) -> void:
	var up := (top - bot).normalized()
	var ref := Vector3.RIGHT if absf(up.y) > 0.9 else Vector3.UP
	var tx := up.cross(ref).normalized()
	var tz := tx.cross(up).normalized()
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var d0 := tx * cos(a0) + tz * sin(a0)
		var d1 := tx * cos(a1) + tz * sin(a1)
		var b0 := bot + d0 * rb
		var b1 := bot + d1 * rb
		var t0 := top + d0 * rt
		var t1 := top + d1 * rt
		_quad(st, b0, t0, t1, b1, col)
		if rt > 0.001:
			_tri(st, top, t1, t0, _shade(col, 1.1))
		if rb > 0.001:
			_tri(st, bot, b0, b1, _shade(col, 0.7))

static func _add_sphere(st: SurfaceTool, center: Vector3, r: Vector3, segs: int, rings: int, col: Color) -> void:
	for ir in rings:
		var v0 := PI * float(ir) / rings - PI * 0.5
		var v1 := PI * float(ir + 1) / rings - PI * 0.5
		for iseg in segs:
			var u0 := TAU * float(iseg) / segs
			var u1 := TAU * float(iseg + 1) / segs
			var p00 := center + Vector3(cos(v0) * cos(u0) * r.x, sin(v0) * r.y, cos(v0) * sin(u0) * r.z)
			var p10 := center + Vector3(cos(v0) * cos(u1) * r.x, sin(v0) * r.y, cos(v0) * sin(u1) * r.z)
			var p11 := center + Vector3(cos(v1) * cos(u1) * r.x, sin(v1) * r.y, cos(v1) * sin(u1) * r.z)
			var p01 := center + Vector3(cos(v1) * cos(u0) * r.x, sin(v1) * r.y, cos(v1) * sin(u0) * r.z)
			var shade_k := 0.8 + 0.35 * (sin(v0) + 1.0) * 0.5
			_quad(st, p00, p01, p11, p10, _shade(col, shade_k))

# ----------------------------------------------------------------- mallas compartidas

static func ring_mesh(r_in: float, r_out: float, segs: int = 48) -> ArrayMesh:
	var key := "%.2f|%.2f|%d" % [r_in, r_out, segs]
	if _ring_meshes.has(key):
		return _ring_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var p1 := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var p2 := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		var p3 := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		_quad(st, p0, p1, p2, p3, Color.WHITE)
	st.generate_normals()
	var m := st.commit()
	_ring_meshes[key] = m
	return m

static func disc_mesh() -> ArrayMesh:
	if _disc_mesh != null:
		return _disc_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		_tri(st, Vector3.ZERO, Vector3(cos(a1), 0.0, sin(a1)), Vector3(cos(a0), 0.0, sin(a0)), Color.WHITE)
	st.generate_normals()
	_disc_mesh = st.commit()
	return _disc_mesh

static func decor_mesh(kind: String) -> Mesh:
	if _decor_meshes.has(kind):
		return _decor_meshes[kind]
	var custom := _try_load_mesh("props", kind)
	if custom != null:
		_decor_meshes[kind] = custom
		return custom
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"tree":
			_add_cyl(st, Vector3.ZERO, Vector3(0, 1.4, 0), 0.22, 0.14, 7, Color(0.28, 0.19, 0.11))
			_add_cyl(st, Vector3(0, 1.15, 0), Vector3(0, 2.35, 0), 1.05, 0.45, 7, Color(0.11, 0.24, 0.09))
			_add_cyl(st, Vector3(0, 1.95, 0), Vector3(0, 3.05, 0), 0.85, 0.25, 7, Color(0.14, 0.29, 0.11))
			_add_cyl(st, Vector3(0, 2.65, 0), Vector3(0, 3.55, 0), 0.55, 0.02, 7, Color(0.18, 0.34, 0.13))
		"dead_tree":
			var c := Color(0.22, 0.17, 0.13)
			_add_cyl(st, Vector3.ZERO, Vector3(0, 2.4, 0), 0.16, 0.07, 6, c)
			_add_cyl(st, Vector3(0, 1.4, 0), Vector3(-0.7, 2.3, 0.2), 0.07, 0.02, 5, c)
			_add_cyl(st, Vector3(0, 1.7, 0), Vector3(0.65, 2.5, -0.25), 0.07, 0.02, 5, c)
			_add_cyl(st, Vector3(-0.35, 1.85, 0.1), Vector3(-0.6, 1.9, 0.5), 0.04, 0.015, 4, c)
		"bush":
			_add_sphere(st, Vector3(-0.25, 0.28, 0.1), Vector3(0.42, 0.32, 0.42), 7, 4, Color(0.15, 0.28, 0.1))
			_add_sphere(st, Vector3(0.28, 0.26, -0.1), Vector3(0.38, 0.30, 0.38), 7, 4, Color(0.18, 0.31, 0.12))
			_add_sphere(st, Vector3(0.0, 0.42, 0.0), Vector3(0.36, 0.32, 0.36), 7, 4, Color(0.21, 0.35, 0.13))
		"rock":
			_add_sphere(st, Vector3(0.0, 0.22, 0.0), Vector3(0.55, 0.36, 0.46), 6, 3, Color(0.42, 0.42, 0.4))
			_add_sphere(st, Vector3(0.32, 0.15, 0.2), Vector3(0.32, 0.22, 0.3), 5, 3, Color(0.36, 0.36, 0.35))
	st.generate_normals()
	var m := st.commit()
	_decor_meshes[kind] = m
	return m

static func zombie_mesh(kind: int, type_id: String = "") -> Mesh:
	var key := "%d|%s" % [kind, type_id]
	if _zombie_meshes.has(key):
		return _zombie_meshes[key]
	var default_ids: Array[String] = ["caminante", "corredor", "bruto", "acechador", "titan"]
	var tid: String = type_id if type_id != "" else (default_ids[kind] if kind >= 0 and kind < default_ids.size() else "caminante")
	var custom := _try_load_mesh("entidades", tid)
	if custom != null:
		_zombie_meshes[key] = custom
		return custom
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skins := [
		Color(0.5, 0.62, 0.42),
		Color(0.7, 0.68, 0.38),
		Color(0.55, 0.38, 0.4),
		Color(0.32, 0.35, 0.44),
		Color(0.38, 0.16, 0.16),
	]
	var cloths := [
		Color(0.3, 0.3, 0.36),
		Color(0.45, 0.25, 0.2),
		Color(0.25, 0.2, 0.22),
		Color(0.14, 0.16, 0.22),
		Color(0.22, 0.18, 0.18),
	]
	var ci := clampi(kind, 0, skins.size() - 1)
	var skin: Color = skins[ci]
	var cloth: Color = cloths[ci]
	var pants := _shade(cloth, 0.55)
	var is_heavy := (tid == "bruto" or tid == "titan" or kind == 2 or kind == 4)
	var is_boss := (tid == "titan" or kind == 4)
	var is_stalker := (tid == "acechador" or kind == 3)
	var w := 0.76 if is_boss else (0.64 if is_heavy else (0.40 if is_stalker else 0.45))
	# Botas y piernas
	_add_box(st, Vector3(-0.12, 0.08, 0.03), Vector3(0.16 if is_heavy else 0.14, 0.16, 0.22), _shade(pants, 0.6))
	_add_box(st, Vector3(0.12, 0.08, 0.03), Vector3(0.16 if is_heavy else 0.14, 0.16, 0.22), _shade(pants, 0.6))
	_add_box(st, Vector3(-0.12, 0.34, 0.0), Vector3(0.15 if is_heavy else 0.13, 0.44, 0.16), pants)
	_add_box(st, Vector3(0.12, 0.34, 0.0), Vector3(0.15 if is_heavy else 0.13, 0.44, 0.16), pants)
	# Torso encorvado y detalles
	_add_box(st, Vector3(0.0, 0.82, 0.02 if is_stalker else 0.0), Vector3(w, 0.62 if is_boss else 0.58, 0.34 if is_boss else 0.27), cloth)
	_add_box(st, Vector3(0.0, 1.06, 0.03), Vector3(w * 0.92, 0.18, 0.28 if is_boss else 0.24), _shade(cloth, 0.82))
	if is_boss:
		_add_box(st, Vector3(0.0, 0.84, 0.18), Vector3(0.28, 0.28, 0.05), Color(1.0, 0.42, 0.1))
		_add_box(st, Vector3(-w * 0.46, 1.14, 0.0), Vector3(0.26, 0.26, 0.34), Color(0.28, 0.28, 0.32))
		_add_box(st, Vector3(w * 0.46, 1.14, 0.0), Vector3(0.26, 0.26, 0.34), Color(0.28, 0.28, 0.32))
		_add_cyl(st, Vector3(-0.18, 1.44, 0.0), Vector3(-0.30, 1.78, 0.08), 0.06, 0.01, 5, Color(0.75, 0.7, 0.62))
		_add_cyl(st, Vector3(0.18, 1.44, 0.0), Vector3(0.30, 1.78, 0.08), 0.06, 0.01, 5, Color(0.75, 0.7, 0.62))
		_add_cyl(st, Vector3(0.0, 1.12, -0.18), Vector3(0.0, 1.38, -0.36), 0.06, 0.01, 5, Color(0.85, 0.36, 0.12))
	elif is_heavy:
		_add_box(st, Vector3(-w * 0.44, 1.08, 0.0), Vector3(0.22, 0.2, 0.28), Color(0.32, 0.34, 0.36))
		_add_box(st, Vector3(0.05, 0.82, 0.145), Vector3(w * 0.45, 0.26, 0.02), Color(0.54, 0.06, 0.06))
	else:
		_add_box(st, Vector3(0.04, 0.82, 0.14), Vector3(w * 0.45, 0.24, 0.02), Color(0.5, 0.05, 0.05))
	# Brazos estirados hacia +Z (+ garras en acechador)
	var arm_len := 0.62 if is_stalker else 0.52
	var arm_z := 0.26 if is_stalker else 0.22
	_add_box(st, Vector3(-w * 0.5 - 0.07, 0.96, arm_z), Vector3(0.14 if is_heavy else 0.12, 0.14, arm_len), skin)
	_add_box(st, Vector3(w * 0.5 + 0.07, 0.96, arm_z), Vector3(0.14 if is_heavy else 0.12, 0.14, arm_len), skin)
	if is_stalker:
		_add_cyl(st, Vector3(-w * 0.5 - 0.07, 0.95, arm_z + 0.30), Vector3(-w * 0.5 - 0.07, 0.90, arm_z + 0.48), 0.03, 0.005, 4, Color(0.75, 0.85, 0.85))
		_add_cyl(st, Vector3(w * 0.5 + 0.07, 0.95, arm_z + 0.30), Vector3(w * 0.5 + 0.07, 0.90, arm_z + 0.48), 0.03, 0.005, 4, Color(0.75, 0.85, 0.85))
	# Cabeza, mandíbula y ojos brillantes
	var eye_col := Color(1.0, 0.65, 0.1) if is_boss else (Color(0.3, 0.95, 0.9) if is_stalker else Color(0.95, 0.12, 0.1))
	var hz := 0.09 if is_stalker else 0.02
	_add_box(st, Vector3(0.0, 1.30, hz), Vector3(0.34 if is_boss else 0.3, 0.30 if is_boss else 0.28, 0.3), skin)
	_add_box(st, Vector3(0.0, 1.15, hz + 0.03), Vector3(0.24 if is_boss else 0.21, 0.08, 0.22), _shade(skin, 0.8))
	_add_box(st, Vector3(-0.07, 1.32, hz + 0.155), Vector3(0.065, 0.05, 0.02), eye_col)
	_add_box(st, Vector3(0.07, 1.32, hz + 0.155), Vector3(0.065, 0.05, 0.02), eye_col)
	st.generate_normals()
	var m := st.commit()
	_zombie_meshes[key] = m
	return m

# ----------------------------------------------------------------- nodos 3D helpers

static func _box_node(sz: Vector3, col: Color, pos: Vector3 = Vector3.ZERO, rough: float = 0.85, metal: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat(col, rough, metal)
	mi.position = pos
	return mi

static func _cyl_node(r_bot: float, r_top: float, h: float, col: Color, pos: Vector3 = Vector3.ZERO, segs: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bot
	cm.top_radius = r_top
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat(col)
	mi.position = pos
	return mi

static func _make_hp_bar(width: float, y: float) -> Dictionary:
	var root := Node3D.new()
	root.position = Vector3(0, y, 0)
	var bg := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(width, 0.14)
	bg.mesh = qm
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.05, 0.05, 0.05, 0.82)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg.material_override = bg_mat
	root.add_child(bg)

	var fill := MeshInstance3D.new()
	var fm := QuadMesh.new()
	fm.size = Vector2(width - 0.06, 0.09)
	fill.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.35, 0.95, 0.3)
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.no_depth_test = true
	fill.material_override = fmat
	fill.position = Vector3(0, 0, 0.02)
	root.add_child(fill)
	return {"root": root, "fill": fill, "mat": fmat, "w": width - 0.06}

# ----------------------------------------------------------------- edificios POI

const LUGAR_PALETTE := {
	"casa": [Color(0.55, 0.45, 0.36), Color(0.5, 0.2, 0.17)],
	"supermercado": [Color(0.5, 0.52, 0.45), Color(0.25, 0.4, 0.3)],
	"hospital": [Color(0.78, 0.78, 0.76), Color(0.7, 0.25, 0.25)],
	"farmacia": [Color(0.74, 0.78, 0.76), Color(0.2, 0.62, 0.42)],
	"comisaria": [Color(0.4, 0.45, 0.55), Color(0.2, 0.25, 0.4)],
	"taller_gasolinera": [Color(0.5, 0.45, 0.32), Color(0.55, 0.38, 0.15)],
	"ferreteria": [Color(0.58, 0.42, 0.28), Color(0.65, 0.32, 0.12)],
	"almacen": [Color(0.46, 0.48, 0.5), Color(0.35, 0.3, 0.26)],
	"deposito_militar": [Color(0.38, 0.42, 0.32), Color(0.28, 0.33, 0.24)],
}

static func create_building(rect_tiles: Rect2i, lugar: String, tile_size: float) -> Dictionary:
	var pal: Array = LUGAR_PALETTE.get(lugar, [Color(0.5, 0.5, 0.5), Color(0.4, 0.3, 0.3)])
	var wall_col: Color = pal[0]
	var roof_col: Color = pal[1]
	var w := float(rect_tiles.size.x) * tile_size
	var d := float(rect_tiles.size.y) * tile_size
	var h := 2.4

	var root := Node3D.new()
	var center_t := Vector2(rect_tiles.position) + Vector2(rect_tiles.size) * 0.5
	root.position = Vector3(center_t.x * tile_size, 0.0, center_t.y * tile_size)

	var custom := _try_load_model("edificios", lugar, Vector2(w, d))
	if custom != null:
		root.add_child(custom)
		var roof_mat_c := StandardMaterial3D.new()
		roof_mat_c.albedo_color = roof_col
		roof_mat_c.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var roof_node_c := _find_named_node(custom, ["Techo", "Roof"])
		if roof_node_c is MeshInstance3D:
			(roof_node_c as MeshInstance3D).material_override = roof_mat_c
		return {"root": root, "roof_mat": roof_mat_c, "roof_col": roof_col, "rect": rect_tiles}

	# Suelo interior oscuro
	var floor_m := _box_node(Vector3(w - 0.1, 0.08, d - 0.1), Color(0.18, 0.16, 0.14), Vector3(0, 0.04, 0))
	root.add_child(floor_m)

	# Zócalo y cuerpo principal del edificio
	root.add_child(_box_node(Vector3(w + 0.22, 0.26, d + 0.22), _shade(wall_col, 0.55), Vector3(0, 0.13, 0), 0.94))
	var wall_shaded := _shade(wall_col, 0.85)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = wall_shaded
	wall_mat.roughness = 0.85
	var body := _box_node(Vector3(w, h, d), wall_shaded, Vector3(0, h * 0.5, 0))
	body.material_override = wall_mat
	root.add_child(body)

	# Ventanas con marco en fachadas (+Z, -Z) y laterales (+X, -X)
	var win_mat := mat(Color(0.08, 0.12, 0.16), 0.25, 0.3)
	var frame_col := _shade(wall_col, 0.45)
	var nwin := maxi(int(rect_tiles.size.x), 3)
	for k in nwin:
		var wx := -w * 0.5 + w * (k + 0.5) / nwin
		if k == nwin / 2:
			root.add_child(_box_node(Vector3(1.06, 1.75, 0.12), frame_col, Vector3(wx, 0.88, d * 0.5 + 0.02)))
			root.add_child(_box_node(Vector3(0.88, 1.62, 0.14), Color(0.14, 0.09, 0.06), Vector3(wx, 0.82, d * 0.5 + 0.03)))
		else:
			var wf := _box_node(Vector3(0.82, 0.76, 0.1), frame_col, Vector3(wx, 1.38, d * 0.5 + 0.02))
			var wg := _box_node(Vector3(0.68, 0.62, 0.12), Color(0.1, 0.14, 0.19), Vector3(wx, 1.38, d * 0.5 + 0.03))
			wg.material_override = win_mat
			root.add_child(wf)
			root.add_child(wg)
		var wb := _box_node(Vector3(0.68, 0.62, 0.1), Color(0.09, 0.12, 0.16), Vector3(wx, 1.38, -d * 0.5 - 0.02))
		wb.material_override = win_mat
		root.add_child(wb)
	var nside := maxi(int(rect_tiles.size.y) - 1, 1)
	for ks in nside:
		var wz := -d * 0.5 + d * (ks + 0.5) / nside
		for sx in [-1.0, 1.0]:
			var ws := _box_node(Vector3(0.1, 0.62, 0.72), Color(0.09, 0.12, 0.16), Vector3(sx * (w * 0.5 + 0.02), 1.38, wz))
			ws.material_override = win_mat
			root.add_child(ws)

	# Techo separado con cornisa y equipos de azotea
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = roof_col
	roof_mat.roughness = 0.82
	roof_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var roof_node := Node3D.new()
	roof_node.position = Vector3(0, h + 0.25, 0)
	var roof_mesh := MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = Vector3(w + 0.5, 0.45, d + 0.5)
	roof_mesh.mesh = rbm
	roof_mesh.material_override = roof_mat
	roof_node.add_child(roof_mesh)
	# Cornisa perimetral + unidad de aire acondicionado
	var trim_col := _shade(roof_col, 0.68)
	roof_node.add_child(_box_node(Vector3(w + 0.56, 0.14, 0.16), trim_col, Vector3(0, 0.26, d * 0.5 + 0.2)))
	roof_node.add_child(_box_node(Vector3(w + 0.56, 0.14, 0.16), trim_col, Vector3(0, 0.26, -d * 0.5 - 0.2)))
	roof_node.add_child(_box_node(Vector3(0.75, 0.36, 0.65), Color(0.45, 0.48, 0.52), Vector3(-w * 0.28, 0.38, -d * 0.22), 0.5, 0.4))
	roof_node.add_child(_cyl_node(0.24, 0.24, 0.32, Color(0.36, 0.38, 0.4), Vector3(w * 0.28, 0.34, d * 0.24), 8))

	if lugar == "hospital":
		var cw := mat(Color.WHITE, 0.5, 0.0, false, Color(0.8, 0.2, 0.2), 0.45)
		var c1 := _box_node(Vector3(0.5, 0.08, 1.8), Color.WHITE, Vector3(0, 0.26, 0))
		c1.material_override = cw
		var c2 := _box_node(Vector3(1.8, 0.08, 0.5), Color.WHITE, Vector3(0, 0.26, 0))
		c2.material_override = cw
		roof_node.add_child(c1)
		roof_node.add_child(c2)
	else:
		var lbl := Label3D.new()
		lbl.text = lugar.replace("_", " ").capitalize()
		lbl.position = Vector3(0, 0.3, 0)
		lbl.rotation_degrees = Vector3(-90, 0, 0)
		lbl.font_size = 44
		lbl.pixel_size = 0.018
		lbl.outline_size = 8
		lbl.modulate = Color(1, 1, 1, 0.85)
		roof_node.add_child(lbl)

	# Detalles 3D por tipo de lugar
	match lugar:
		"taller_gasolinera":
			root.add_child(_box_node(Vector3(w * 0.72, 0.16, 1.6), Color(0.55, 0.32, 0.12), Vector3(0, 1.75, d * 0.5 + 1.05)))
			var neon := _box_node(Vector3(w * 0.7, 0.12, 0.1), Color(1.0, 0.65, 0.2), Vector3(0, 1.85, d * 0.5 + 1.82))
			neon.material_override = mat(Color(1.0, 0.65, 0.2), 0.4, 0.0, false, Color(1.0, 0.55, 0.15), 1.3)
			root.add_child(neon)
			for px in [-0.7, 0.7]:
				root.add_child(_box_node(Vector3(0.32, 0.95, 0.32), Color(0.75, 0.2, 0.16), Vector3(px, 0.48, d * 0.5 + 1.05)))
		"deposito_militar":
			var dish := _cyl_node(0.45, 0.1, 0.22, Color(0.32, 0.36, 0.28), Vector3(w * 0.25, 0.36, -d * 0.2), 8)
			dish.rotation_degrees = Vector3(30, 25, 0)
			roof_node.add_child(dish)
			root.add_child(_box_node(Vector3(w + 0.4, 0.45, 0.35), Color(0.46, 0.42, 0.3), Vector3(0, 0.225, d * 0.5 + 0.45)))
		"comisaria":
			var beacon := _box_node(Vector3(0.4, 0.22, 0.4), Color(0.25, 0.55, 0.95), Vector3(0, 0.32, d * 0.35))
			beacon.material_override = mat(Color(0.25, 0.55, 0.95), 0.4, 0.0, false, Color(0.2, 0.5, 1.0), 1.8)
			roof_node.add_child(beacon)
		"supermercado":
			root.add_child(_box_node(Vector3(w * 0.65, 0.12, 0.9), Color(0.25, 0.52, 0.32), Vector3(0, 1.65, d * 0.5 + 0.5)))
		"farmacia":
			var cg := mat(Color(0.18, 0.85, 0.42), 0.4, 0.0, false, Color(0.1, 0.6, 0.25), 1.1)
			var p1 := _box_node(Vector3(0.4, 0.08, 1.4), Color.GREEN, Vector3(0, 0.26, 0))
			p1.material_override = cg
			var p2 := _box_node(Vector3(1.4, 0.08, 0.4), Color.GREEN, Vector3(0, 0.26, 0))
			p2.material_override = cg
			roof_node.add_child(p1)
			roof_node.add_child(p2)
		"ferreteria":
			root.add_child(_box_node(Vector3(w * 0.58, 0.16, 0.6), Color(0.75, 0.36, 0.14), Vector3(0, 1.8, d * 0.5 + 0.35)))
			root.add_child(_box_node(Vector3(1.3, 0.35, 0.65), Color(0.54, 0.36, 0.18), Vector3(-w * 0.3, 0.18, d * 0.5 + 0.4)))
		"almacen":
			root.add_child(_box_node(Vector3(w * 0.52, 1.5, 0.14), Color(0.26, 0.28, 0.3), Vector3(0, 0.85, d * 0.5 + 0.04), 0.5, 0.5))
			root.add_child(_box_node(Vector3(w * 0.6, 0.24, 0.9), Color(0.32, 0.32, 0.34), Vector3(0, 0.12, d * 0.5 + 0.45)))

	# Mobiliario interior visible al entrar (cuando techo/muros se vuelven translúcidos)
	var iw := maxf(w - 1.2, 1.2)
	var id := maxf(d - 1.2, 1.2)
	match lugar:
		"casa":
			root.add_child(_box_node(Vector3(1.15, 0.46, 0.72), Color(0.42, 0.28, 0.18), Vector3(-iw * 0.36, 0.23, -id * 0.32)))
			root.add_child(_box_node(Vector3(0.95, 0.36, 1.45), Color(0.32, 0.44, 0.52), Vector3(iw * 0.36, 0.18, -id * 0.28)))
		"supermercado":
			root.add_child(_box_node(Vector3(0.55, 1.05, id * 0.62), Color(0.36, 0.42, 0.38), Vector3(-iw * 0.32, 0.52, 0)))
			root.add_child(_box_node(Vector3(0.55, 1.05, id * 0.62), Color(0.36, 0.42, 0.38), Vector3(iw * 0.32, 0.52, 0)))
		"hospital", "farmacia":
			root.add_child(_box_node(Vector3(0.82, 0.48, 1.55), Color(0.84, 0.86, 0.88), Vector3(-iw * 0.34, 0.24, -id * 0.18)))
			root.add_child(_box_node(Vector3(1.25, 0.78, 0.55), Color(0.76, 0.78, 0.80), Vector3(iw * 0.28, 0.39, -id * 0.35)))
		"comisaria":
			root.add_child(_box_node(Vector3(1.5, 0.78, 0.52), Color(0.24, 0.30, 0.42), Vector3(0, 0.39, -id * 0.36)))
			root.add_child(_box_node(Vector3(0.55, 1.35, 0.55), Color(0.20, 0.24, 0.30), Vector3(-iw * 0.38, 0.68, -id * 0.28), 0.4, 0.6))
		"deposito_militar":
			root.add_child(_box_node(Vector3(0.62, 1.38, 1.4), Color(0.24, 0.30, 0.21), Vector3(-iw * 0.36, 0.69, -id * 0.15), 0.45, 0.5))
			root.add_child(_box_node(Vector3(0.62, 1.38, 1.4), Color(0.24, 0.30, 0.21), Vector3(iw * 0.36, 0.69, -id * 0.15), 0.45, 0.5))
		_:
			root.add_child(_box_node(Vector3(1.35, 0.68, 0.62), Color(0.38, 0.32, 0.24), Vector3(-iw * 0.32, 0.34, -id * 0.34)))
			root.add_child(_box_node(Vector3(0.75, 0.75, 0.75), Color(0.45, 0.36, 0.22), Vector3(iw * 0.35, 0.38, -id * 0.30)))

	root.add_child(roof_node)
	return {"root": root, "roof_mat": roof_mat, "roof_col": roof_col, "wall_mat": wall_mat, "wall_col": wall_shaded, "rect": rect_tiles}

# ----------------------------------------------------------------- base central, puestos y piezas

static func create_central(tile_size: float) -> Dictionary:
	var root := Node3D.new()
	var custom := _try_load_model("piezas", "central")
	if custom != null:
		root.add_child(custom)
		var hp_c := _make_hp_bar(3.4, 3.85)
		root.add_child(hp_c["root"])
		var out_c := {"root": root, "hp": hp_c}
		var flg := _find_named_node(custom, ["Flag", "Bandera"])
		if flg != null:
			out_c["flag"] = flg
		return out_c
	# Plataforma de madera
	root.add_child(_box_node(Vector3(tile_size * 2.1, 0.16, tile_size * 1.9), Color(0.3, 0.24, 0.17), Vector3(0, 0.08, 0)))
	# Tienda en prisma (A-frame con 2 pendientes)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := tile_size * 0.9
	var d := tile_size * 0.78
	var h := 2.2
	var col := Color(0.55, 0.5, 0.36)
	var p_fl := Vector3(-w, 0.16, d)
	var p_fr := Vector3(w, 0.16, d)
	var p_bl := Vector3(-w, 0.16, -d)
	var p_br := Vector3(w, 0.16, -d)
	var p_tf := Vector3(0, h, d * 0.92)
	var p_tb := Vector3(0, h, -d * 0.92)
	_quad(st, p_fl, p_bl, p_tb, p_tf, col)
	_quad(st, p_fr, p_tf, p_tb, p_br, _shade(col, 0.8))
	_tri(st, p_fl, p_tf, p_fr, _shade(col, 0.65))
	_tri(st, p_br, p_tb, p_bl, _shade(col, 0.65))
	st.generate_normals()
	var tent := MeshInstance3D.new()
	tent.mesh = st.commit()
	var tent_mat := StandardMaterial3D.new()
	tent_mat.vertex_color_use_as_albedo = true
	tent_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tent_mat.roughness = 0.9
	tent.material_override = tent_mat
	root.add_child(tent)
	# Entrada oscura
	root.add_child(_box_node(Vector3(0.8, 1.15, 0.1), Color(0.08, 0.06, 0.05), Vector3(0, 0.72, d * 0.94)))
	# Mástil y bandera roja
	root.add_child(_cyl_node(0.06, 0.05, 1.6, Color(0.3, 0.22, 0.14), Vector3(0, h + 0.65, 0), 6))
	var flag := _box_node(Vector3(0.95, 0.45, 0.06), Color(0.82, 0.2, 0.15), Vector3(0.48, h + 1.18, 0))
	root.add_child(flag)
	# Fogata + luz cálida
	var fire_pos := Vector3(-tile_size * 1.25, 0.0, tile_size * 0.55)
	var log1 := _box_node(Vector3(0.85, 0.14, 0.14), Color(0.28, 0.18, 0.1), fire_pos + Vector3(0, 0.08, 0))
	log1.rotation.y = 0.6
	var log2 := _box_node(Vector3(0.85, 0.14, 0.14), Color(0.24, 0.15, 0.08), fire_pos + Vector3(0, 0.08, 0))
	log2.rotation.y = -0.6
	root.add_child(log1)
	root.add_child(log2)
	var flame1 := _cyl_node(0.28, 0.01, 0.7, Color(1.0, 0.5, 0.1), fire_pos + Vector3(0, 0.4, 0), 6)
	flame1.material_override = mat(Color(1.0, 0.5, 0.1), 0.5, 0.0, false, Color(1.0, 0.45, 0.08), 2.2)
	var flame2 := _cyl_node(0.16, 0.01, 0.48, Color(1.0, 0.88, 0.35), fire_pos + Vector3(0, 0.32, 0), 6)
	flame2.material_override = mat(Color(1.0, 0.88, 0.35), 0.5, 0.0, false, Color(1.0, 0.82, 0.25), 2.8)
	root.add_child(flame1)
	root.add_child(flame2)
	var light := OmniLight3D.new()
	light.position = fire_pos + Vector3(0, 1.2, 0)
	light.light_color = Color(1.0, 0.58, 0.22)
	light.light_energy = 2.8
	light.omni_range = 14.0
	root.add_child(light)
	var embers := CPUParticles3D.new()
	embers.position = fire_pos + Vector3(0, 0.45, 0)
	embers.amount = 18
	embers.lifetime = 1.6
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = 0.28
	embers.direction = Vector3(0, 1, 0)
	embers.spread = 22.0
	embers.gravity = Vector3(0, 0.4, 0)
	embers.initial_velocity_min = 0.7
	embers.initial_velocity_max = 1.6
	embers.scale_amount_min = 0.04
	embers.scale_amount_max = 0.08
	var em := BoxMesh.new()
	em.size = Vector3(0.06, 0.06, 0.06)
	embers.mesh = em
	embers.material_override = mat(Color(1.0, 0.68, 0.22), 0.4, 0.0, false, Color(1.0, 0.52, 0.12), 2.5)
	root.add_child(embers)

	var hp := _make_hp_bar(3.4, 3.85)
	root.add_child(hp["root"])
	return {"root": root, "flag": flag, "flame1": flame1, "flame2": flame2, "light": light, "hp": hp, "fire_pos": fire_pos}

static func create_piece(id: String, tile_size: float) -> Dictionary:
	var root := Node3D.new()
	var info := {"root": root, "id": id}
	var custom := _try_load_model("piezas", id)
	if custom != null:
		root.add_child(custom)
		if id in ["torreta", "torreta_pesada"]:
			var hnode := _find_named_node(custom, ["Head", "Torreta", "Cabezal"])
			if hnode != null:
				info["head"] = hnode
		elif id == "puesto":
			var fnode := _find_named_node(custom, ["Flag", "Bandera"])
			if fnode != null:
				info["flag"] = fnode
		elif id == "foco":
			var fl := OmniLight3D.new()
			fl.position = Vector3(0, 3.1, 0)
			fl.light_color = Color(1.0, 0.92, 0.72)
			fl.light_energy = 3.2
			fl.omni_range = 18.0
			root.add_child(fl)
			info["floodlight"] = fl
		elif id in ["torre_vigia", "torre_vigia_piedra"]:
			var op_q := Label3D.new()
			op_q.text = "?"
			op_q.position = Vector3(0, 3.35 if id == "torre_vigia_piedra" else 3.05, 0)
			op_q.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			op_q.font_size = 56
			op_q.pixel_size = 0.015
			op_q.modulate = Color(1, 1, 0.45)
			op_q.outline_size = 8
			root.add_child(op_q)
			info["op_q"] = op_q
		var bar_yc := 4.55 if id == "torre_vigia_piedra" else (4.3 if id == "torre_vigia" else (3.3 if id in ["puesto", "foco"] else 2.35))
		var hp_c := _make_hp_bar(tile_size * 0.85, bar_yc)
		hp_c["root"].visible = false
		root.add_child(hp_c["root"])
		info["hp"] = hp_c
		var up_c := _make_hp_bar(tile_size * 0.85, bar_yc + 0.22)
		up_c["mat"].albedo_color = Color(0.45, 0.9, 1.0)
		up_c["root"].visible = false
		root.add_child(up_c["root"])
		info["up"] = up_c
		return info
	var s := tile_size
	match id:
		"marco_madera":
			var fc := Color(0.72, 0.54, 0.28)
			var fc_d := Color(0.54, 0.39, 0.18)
			var off := s * 0.42
			for sx in [-off, off]:
				for sz in [-off, off]:
					root.add_child(_box_node(Vector3(0.14, 1.85, 0.14), fc, Vector3(sx, 0.925, sz)))
			for hy in [0.08, 1.80]:
				root.add_child(_box_node(Vector3(s * 0.92, 0.12, 0.12), fc, Vector3(0, hy, off)))
				root.add_child(_box_node(Vector3(s * 0.92, 0.12, 0.12), fc, Vector3(0, hy, -off)))
				root.add_child(_box_node(Vector3(0.12, 0.12, s * 0.92), fc, Vector3(off, hy, 0)))
				root.add_child(_box_node(Vector3(0.12, 0.12, s * 0.92), fc, Vector3(-off, hy, 0)))
			for sz in [-off, off]:
				var d1 := _box_node(Vector3(s * 1.12, 0.10, 0.08), fc_d, Vector3(0, 0.94, sz))
				d1.rotation.z = 0.78
				root.add_child(d1)
				var d2 := _box_node(Vector3(s * 1.12, 0.10, 0.08), fc_d, Vector3(0, 0.94, sz))
				d2.rotation.z = -0.78
				root.add_child(d2)
		"muro_madera":
			var n := 4
			var w := s * 0.92 / n
			for k in n:
				var x := -s * 0.46 + (k + 0.5) * w
				var h := 1.85 + (0.2 if k % 2 == 0 else 0.0)
				root.add_child(_cyl_node(w * 0.46, w * 0.38, h, Color(0.48, 0.31, 0.16), Vector3(x, h * 0.5, 0), 6))
			root.add_child(_box_node(Vector3(s * 0.94, 0.18, 0.36), Color(0.28, 0.18, 0.09), Vector3(0, 0.9, 0)))
		"muro_piedra":
			root.add_child(_box_node(Vector3(s * 0.96, 1.95, s * 0.42), Color(0.5, 0.5, 0.47), Vector3(0, 0.975, 0), 0.92, 0.0))
			for row in [0.42, 1.05, 1.62]:
				root.add_child(_box_node(Vector3(s * 0.98, 0.09, s * 0.44), Color(0.36, 0.36, 0.34), Vector3(0, row, 0), 0.95, 0.0))
			root.add_child(_box_node(Vector3(s * 0.32, 0.2, s * 0.48), Color(0.58, 0.58, 0.55), Vector3(-0.34, 2.02, 0)))
			root.add_child(_box_node(Vector3(s * 0.32, 0.2, s * 0.48), Color(0.58, 0.58, 0.55), Vector3(0.34, 2.02, 0)))
		"muro_metal":
			root.add_child(_box_node(Vector3(s * 0.95, 2.05, s * 0.38), Color(0.54, 0.59, 0.65), Vector3(0, 1.025, 0), 0.45, 0.65))
			root.add_child(_box_node(Vector3(s * 0.98, 0.16, s * 0.45), Color(0.4, 0.44, 0.5), Vector3(0, 2.02, 0), 0.4, 0.7))
		"barricada":
			for ang in [-0.65, 0.65]:
				var beam := _box_node(Vector3(s * 0.95, 0.22, 0.22), Color(0.52, 0.36, 0.18), Vector3(0, 0.45, 0))
				beam.rotation.z = ang
				root.add_child(beam)
			root.add_child(_box_node(Vector3(s * 0.96, 0.22, 0.26), Color(0.44, 0.3, 0.15), Vector3(0, 0.45, 0)))
		"barricada_piedra":
			root.add_child(_box_node(Vector3(s * 0.92, 0.42, s * 0.52), Color(0.54, 0.52, 0.48), Vector3(0, 0.21, 0), 0.94, 0.0))
			root.add_child(_box_node(Vector3(s * 0.88, 0.34, s * 0.34), Color(0.46, 0.44, 0.4), Vector3(0, 0.59, 0), 0.94, 0.0))
			for bx in [-0.52, 0.0, 0.52]:
				root.add_child(_box_node(Vector3(0.42, 0.22, 0.38), Color(0.6, 0.55, 0.42), Vector3(bx, 0.85, 0)))
		"barricada_metal":
			root.add_child(_box_node(Vector3(s * 0.94, 0.24, s * 0.46), Color(0.32, 0.36, 0.42), Vector3(0, 0.12, 0), 0.45, 0.7))
			for bx in [-0.45, 0.45]:
				for ang in [-0.65, 0.65]:
					var bar := _box_node(Vector3(0.16, 1.05, 0.16), Color(0.56, 0.62, 0.68), Vector3(bx, 0.54, 0), 0.38, 0.75)
					bar.rotation.x = ang
					root.add_child(bar)
			root.add_child(_box_node(Vector3(s * 0.94, 0.18, 0.2), Color(0.45, 0.5, 0.56), Vector3(0, 0.58, 0), 0.4, 0.75))
		"puerta_madera":
			root.add_child(_box_node(Vector3(0.24, 2.0, 0.32), Color(0.24, 0.15, 0.08), Vector3(-s * 0.4, 1.0, 0)))
			root.add_child(_box_node(Vector3(0.24, 2.0, 0.32), Color(0.24, 0.15, 0.08), Vector3(s * 0.4, 1.0, 0)))
			root.add_child(_box_node(Vector3(s * 0.92, 0.24, 0.34), Color(0.24, 0.15, 0.08), Vector3(0, 1.95, 0)))
			root.add_child(_box_node(Vector3(s * 0.68, 1.75, 0.14), Color(0.45, 0.62, 0.36), Vector3(0, 0.9, 0)))
			root.add_child(_box_node(Vector3(0.1, 0.1, 0.22), Color(0.85, 0.75, 0.3), Vector3(0.22, 0.9, 0), 0.3, 0.8))
		"puerta_piedra":
			root.add_child(_box_node(Vector3(0.26, 2.04, 0.36), Color(0.46, 0.46, 0.44), Vector3(-s * 0.4, 1.02, 0), 0.92, 0.0))
			root.add_child(_box_node(Vector3(0.26, 2.04, 0.36), Color(0.46, 0.46, 0.44), Vector3(s * 0.4, 1.02, 0), 0.92, 0.0))
			root.add_child(_box_node(Vector3(s * 0.94, 0.26, 0.38), Color(0.46, 0.46, 0.44), Vector3(0, 1.96, 0), 0.92, 0.0))
			root.add_child(_box_node(Vector3(s * 0.68, 1.78, 0.18), Color(0.38, 0.27, 0.16), Vector3(0, 0.91, 0)))
			for by in [0.5, 1.35]:
				root.add_child(_box_node(Vector3(s * 0.64, 0.12, 0.22), Color(0.26, 0.29, 0.33), Vector3(0, by, 0), 0.4, 0.7))
		"puerta_metal":
			root.add_child(_box_node(Vector3(0.26, 2.08, 0.38), Color(0.28, 0.32, 0.38), Vector3(-s * 0.4, 1.04, 0), 0.4, 0.75))
			root.add_child(_box_node(Vector3(0.26, 2.08, 0.38), Color(0.28, 0.32, 0.38), Vector3(s * 0.4, 1.04, 0), 0.4, 0.75))
			root.add_child(_box_node(Vector3(s * 0.94, 0.26, 0.4), Color(0.28, 0.32, 0.38), Vector3(0, 1.98, 0), 0.4, 0.75))
			root.add_child(_box_node(Vector3(s * 0.68, 1.8, 0.2), Color(0.45, 0.54, 0.64), Vector3(0, 0.92, 0), 0.35, 0.8))
			root.add_child(_box_node(Vector3(s * 0.58, 0.14, 0.26), Color(0.85, 0.65, 0.2), Vector3(0, 0.95, 0), 0.3, 0.85))
		"trampa_pinchos":
			root.add_child(_box_node(Vector3(s * 0.85, 0.08, s * 0.85), Color(0.28, 0.2, 0.13), Vector3(0, 0.04, 0)))
			for sx in [-0.5, 0.0, 0.5]:
				for sz in [-0.5, 0.5]:
					root.add_child(_cyl_node(0.11, 0.01, 0.55, Color(0.72, 0.74, 0.78), Vector3(sx, 0.32, sz), 5))
		"trampa_metal":
			root.add_child(_box_node(Vector3(s * 0.88, 0.1, s * 0.88), Color(0.24, 0.27, 0.32), Vector3(0, 0.05, 0), 0.4, 0.8))
			for sx in [-0.55, 0.0, 0.55]:
				for sz in [-0.55, 0.0, 0.55]:
					var sp := _cyl_node(0.1, 0.01, 0.72, Color(0.74, 0.78, 0.84), Vector3(sx, 0.4, sz), 5)
					sp.material_override = mat(Color(0.74, 0.78, 0.84), 0.3, 0.85)
					root.add_child(sp)
		"trampa_cuchillas":
			root.add_child(_box_node(Vector3(s * 0.88, 0.12, s * 0.88), Color(0.22, 0.24, 0.28), Vector3(0, 0.06, 0), 0.4, 0.8))
			root.add_child(_cyl_node(0.32, 0.26, 0.32, Color(0.72, 0.22, 0.18), Vector3(0, 0.24, 0), 10))
			var rotor := Node3D.new()
			rotor.position = Vector3(0, 0.36, 0)
			for rot_a in [0.0, PI * 0.5]:
				var blade := _box_node(Vector3(s * 0.9, 0.06, 0.16), Color(0.82, 0.86, 0.9), Vector3.ZERO, 0.25, 0.92)
				blade.rotation.y = rot_a
				rotor.add_child(blade)
			root.add_child(rotor)
			info["rotor"] = rotor
		"alambre_puas":
			for sx in [-0.62, 0.62]:
				for sz in [-0.62, 0.62]:
					root.add_child(_cyl_node(0.06, 0.05, 0.65, Color(0.36, 0.24, 0.14), Vector3(sx, 0.32, sz), 6))
			for cz in [-0.35, 0.0, 0.35]:
				var wbar := _cyl_node(0.18, 0.18, s * 0.82, Color(0.56, 0.6, 0.64), Vector3(0, 0.28, cz), 8)
				wbar.rotation_degrees = Vector3(0, 0, 90)
				wbar.material_override = mat(Color(0.56, 0.6, 0.64), 0.45, 0.7)
				root.add_child(wbar)
		"alambre_reforzado":
			for sx in [-0.64, 0.64]:
				for sz in [-0.64, 0.64]:
					root.add_child(_cyl_node(0.07, 0.05, 0.82, Color(0.24, 0.28, 0.34), Vector3(sx, 0.41, sz), 6))
			for cz in [-0.42, 0.0, 0.42]:
				var w2 := _cyl_node(0.24, 0.24, s * 0.88, Color(0.66, 0.72, 0.78), Vector3(0, 0.34, cz), 10)
				w2.rotation_degrees = Vector3(0, 0, 90)
				w2.material_override = mat(Color(0.66, 0.72, 0.78), 0.32, 0.85)
				root.add_child(w2)
			var top_w := _cyl_node(0.22, 0.22, s * 0.84, Color(0.72, 0.77, 0.82), Vector3(0, 0.62, 0), 10)
			top_w.rotation_degrees = Vector3(0, 0, 90)
			top_w.material_override = mat(Color(0.72, 0.77, 0.82), 0.32, 0.85)
			root.add_child(top_w)
		"torre_vigia":
			var wood := Color(0.42, 0.28, 0.14)
			for sx in [-0.6, 0.6]:
				for sz in [-0.6, 0.6]:
					root.add_child(_cyl_node(0.1, 0.08, 2.5, wood, Vector3(sx, 1.25, sz), 6))
			root.add_child(_box_node(Vector3(s * 0.92, 0.16, s * 0.92), _shade(wood, 1.15), Vector3(0, 2.5, 0)))
			root.add_child(_box_node(Vector3(s * 0.9, 0.55, 0.1), _shade(wood, 0.9), Vector3(0, 2.85, s * 0.42)))
			root.add_child(_box_node(Vector3(s * 0.9, 0.55, 0.1), _shade(wood, 0.9), Vector3(0, 2.85, -s * 0.42)))
			root.add_child(_box_node(Vector3(0.1, 0.55, s * 0.9), _shade(wood, 0.9), Vector3(s * 0.42, 2.85, 0)))
			root.add_child(_box_node(Vector3(0.1, 0.55, s * 0.9), _shade(wood, 0.9), Vector3(-s * 0.42, 2.85, 0)))
			root.add_child(_cyl_node(1.25, 0.05, 0.95, Color(0.45, 0.22, 0.18), Vector3(0, 3.65, 0), 4))
			var op_head := _box_node(Vector3(0.32, 0.42, 0.32), Color(0.8, 0.62, 0.5), Vector3(0, 2.95, 0))
			op_head.visible = false
			root.add_child(op_head)
			var op_q := Label3D.new()
			op_q.text = "?"
			op_q.position = Vector3(0, 3.05, 0)
			op_q.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			op_q.font_size = 56
			op_q.pixel_size = 0.015
			op_q.modulate = Color(1, 1, 0.45)
			op_q.outline_size = 8
			root.add_child(op_q)
			info["op_head"] = op_head
			info["op_q"] = op_q
		"torre_vigia_piedra":
			var stone := Color(0.52, 0.52, 0.49)
			var dark_s := Color(0.36, 0.37, 0.35)
			root.add_child(_box_node(Vector3(s * 0.92, 0.25, s * 0.92), dark_s, Vector3(0, 0.125, 0), 0.94, 0.0))
			for sx in [-0.62, 0.62]:
				for sz in [-0.62, 0.62]:
					root.add_child(_box_node(Vector3(0.28, 2.6, 0.28), stone, Vector3(sx, 1.4, sz), 0.92, 0.0))
			root.add_child(_box_node(Vector3(s * 0.95, 0.2, s * 0.95), dark_s, Vector3(0, 2.7, 0), 0.9, 0.0))
			for side in [Vector3(0, 3.05, s * 0.43), Vector3(0, 3.05, -s * 0.43)]:
				root.add_child(_box_node(Vector3(s * 0.92, 0.62, 0.14), stone, side, 0.9, 0.0))
			for side2 in [Vector3(s * 0.43, 3.05, 0), Vector3(-s * 0.43, 3.05, 0)]:
				root.add_child(_box_node(Vector3(0.14, 0.62, s * 0.92), stone, side2, 0.9, 0.0))
			root.add_child(_box_node(Vector3(s * 0.98, 0.18, s * 0.98), Color(0.34, 0.4, 0.46), Vector3(0, 3.92, 0), 0.5, 0.5))
			var op_head_s := _box_node(Vector3(0.32, 0.42, 0.32), Color(0.8, 0.62, 0.5), Vector3(0, 3.15, 0))
			op_head_s.visible = false
			root.add_child(op_head_s)
			var op_q_s := Label3D.new()
			op_q_s.text = "?"
			op_q_s.position = Vector3(0, 3.35, 0)
			op_q_s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			op_q_s.font_size = 56
			op_q_s.pixel_size = 0.015
			op_q_s.modulate = Color(1, 1, 0.45)
			op_q_s.outline_size = 8
			root.add_child(op_q_s)
			info["op_head"] = op_head_s
			info["op_q"] = op_q_s
		"torreta":
			var m := Color(0.35, 0.55, 0.58)
			root.add_child(_cyl_node(0.65, 0.55, 0.65, _shade(m, 0.7), Vector3(0, 0.325, 0), 8))
			var head := Node3D.new()
			head.position = Vector3(0, 0.85, 0)
			head.add_child(_box_node(Vector3(0.65, 0.42, 0.72), m, Vector3.ZERO, 0.4, 0.5))
			head.add_child(_cyl_node(0.08, 0.07, 1.05, Color(0.16, 0.18, 0.22), Vector3(0, 0.04, 0.62), 6))
			head.get_child(1).rotation_degrees = Vector3(90, 0, 0)
			root.add_child(head)
			info["head"] = head
		"torreta_pesada":
			var m2 := Color(0.26, 0.42, 0.52)
			root.add_child(_cyl_node(0.8, 0.68, 0.72, Color(0.24, 0.27, 0.32), Vector3(0, 0.36, 0), 8))
			root.add_child(_box_node(Vector3(s * 0.82, 0.16, s * 0.82), Color(0.32, 0.36, 0.42), Vector3(0, 0.08, 0), 0.45, 0.7))
			var head2 := Node3D.new()
			head2.position = Vector3(0, 0.96, 0)
			head2.add_child(_box_node(Vector3(0.86, 0.48, 0.9), m2, Vector3.ZERO, 0.38, 0.7))
			head2.add_child(_box_node(Vector3(0.95, 0.18, 0.35), Color(0.75, 0.62, 0.22), Vector3(0, 0.12, -0.25), 0.4, 0.6))
			for bx in [-0.2, 0.2]:
				var bar2 := _cyl_node(0.085, 0.075, 1.25, Color(0.14, 0.16, 0.2), Vector3(bx, 0.04, 0.72), 6)
				bar2.rotation_degrees = Vector3(90, 0, 0)
				head2.add_child(bar2)
			root.add_child(head2)
			info["head"] = head2
		"huerto":
			root.add_child(_box_node(Vector3(s * 0.9, 0.18, s * 0.9), Color(0.3, 0.2, 0.12), Vector3(0, 0.09, 0)))
			var crops: Array = []
			for rz in [-0.5, 0.0, 0.5]:
				for cx in [-0.55, -0.18, 0.18, 0.55]:
					var cr := _cyl_node(0.12, 0.03, 0.38, Color(0.35, 0.75, 0.25), Vector3(cx, 0.35, rz), 5)
					root.add_child(cr)
					crops.append(cr)
			info["crops"] = crops
		"pozo":
			root.add_child(_cyl_node(0.72, 0.72, 0.65, Color(0.5, 0.5, 0.48), Vector3(0, 0.325, 0), 12))
			root.add_child(_cyl_node(0.5, 0.5, 0.68, Color(0.1, 0.2, 0.36), Vector3(0, 0.33, 0), 10))
			root.add_child(_cyl_node(0.07, 0.07, 1.35, Color(0.35, 0.24, 0.13), Vector3(-0.62, 0.95, 0), 6))
			root.add_child(_cyl_node(0.07, 0.07, 1.35, Color(0.35, 0.24, 0.13), Vector3(0.62, 0.95, 0), 6))
			root.add_child(_cyl_node(1.05, 0.05, 0.65, Color(0.45, 0.25, 0.18), Vector3(0, 1.85, 0), 4))
		"puesto":
			root.add_child(_box_node(Vector3(s * 1.1, 1.4, s * 1.1), Color(0.42, 0.28, 0.15), Vector3(0, 0.7, 0)))
			root.add_child(_cyl_node(1.25, 0.05, 0.8, Color(0.24, 0.38, 0.54), Vector3(0, 1.8, 0), 4))
			root.add_child(_box_node(Vector3(0.6, 1.05, 0.1), Color(0.14, 0.1, 0.07), Vector3(0, 0.52, s * 0.56)))
			root.add_child(_cyl_node(0.05, 0.04, 1.35, Color(0.3, 0.22, 0.14), Vector3(0, 2.45, 0), 6))
			var flag := _box_node(Vector3(0.8, 0.38, 0.05), Color(0.25, 0.55, 0.9), Vector3(0.4, 2.88, 0))
			root.add_child(flag)
			info["flag"] = flag
		"foco":
			root.add_child(_box_node(Vector3(s * 0.55, 0.22, s * 0.55), Color(0.28, 0.3, 0.34), Vector3(0, 0.11, 0), 0.5, 0.6))
			root.add_child(_cyl_node(0.08, 0.06, 2.8, Color(0.36, 0.4, 0.44), Vector3(0, 1.5, 0), 8))
			root.add_child(_box_node(Vector3(0.55, 0.28, 0.36), Color(0.2, 0.22, 0.26), Vector3(0, 2.95, 0), 0.4, 0.7))
			var bulb := _box_node(Vector3(0.42, 0.14, 0.28), Color(1.0, 0.95, 0.75), Vector3(0, 2.84, 0))
			bulb.material_override = mat(Color(1.0, 0.95, 0.75), 0.3, 0.0, false, Color(1.0, 0.9, 0.65), 2.8)
			root.add_child(bulb)
			var pool := MeshInstance3D.new()
			pool.mesh = ring_mesh(0.2, s * 3.8, 32)
			pool.position = Vector3(0, 0.03, 0)
			pool.material_override = mat(Color(1.0, 0.92, 0.65, 0.08), 1.0, 0.0, true)
			root.add_child(pool)
			var flood := OmniLight3D.new()
			flood.position = Vector3(0, 2.75, 0)
			flood.light_color = Color(1.0, 0.92, 0.72)
			flood.light_energy = 3.6
			flood.omni_range = 20.0
			root.add_child(flood)
			info["floodlight"] = flood
			info["pool"] = pool
		"forja":
			root.add_child(_box_node(Vector3(s * 0.86, 0.22, s * 0.86), Color(0.36, 0.35, 0.33), Vector3(0, 0.11, 0), 0.94, 0.0))
			root.add_child(_box_node(Vector3(s * 0.66, 0.96, s * 0.62), Color(0.46, 0.42, 0.38), Vector3(-0.08, 0.68, -0.08), 0.92, 0.0))
			root.add_child(_cyl_node(0.32, 0.22, 1.05, Color(0.38, 0.34, 0.32), Vector3(-0.14, 1.62, -0.14), 8))
			var ember := _box_node(Vector3(0.42, 0.34, 0.26), Color(1.0, 0.46, 0.12), Vector3(0.06, 0.44, 0.22))
			ember.material_override = mat(Color(1.0, 0.46, 0.12), 0.5, 0.0, false, Color(1.0, 0.38, 0.08), 2.4)
			root.add_child(ember)
			root.add_child(_box_node(Vector3(0.38, 0.34, 0.24), Color(0.22, 0.25, 0.28), Vector3(0.42, 0.39, 0.34), 0.4, 0.8))
			var flight := OmniLight3D.new()
			flight.position = Vector3(0.15, 0.85, 0.35)
			flight.light_color = Color(1.0, 0.55, 0.2)
			flight.light_energy = 1.6
			flight.omni_range = 7.5
			root.add_child(flight)
		"mesa_municion":
			root.add_child(_box_node(Vector3(s * 0.88, 0.16, s * 0.62), Color(0.32, 0.35, 0.38), Vector3(0, 0.76, 0), 0.5, 0.6))
			for lx in [-s * 0.36, s * 0.36]:
				for lz in [-s * 0.22, s * 0.22]:
					root.add_child(_box_node(Vector3(0.12, 0.72, 0.12), Color(0.24, 0.26, 0.28), Vector3(lx, 0.36, lz), 0.5, 0.6))
			root.add_child(_box_node(Vector3(0.42, 0.26, 0.32), Color(0.25, 0.38, 0.22), Vector3(-0.35, 0.97, 0.05)))
			root.add_child(_box_node(Vector3(0.28, 0.32, 0.22), Color(0.75, 0.28, 0.2), Vector3(0.32, 1.0, -0.05), 0.4, 0.7))
			root.add_child(_box_node(Vector3(0.26, 0.08, 0.22), Color(0.85, 0.72, 0.25), Vector3(0.04, 0.88, 0.14), 0.3, 0.85))
		_:
			root.add_child(_box_node(Vector3(s * 0.85, 1.0, s * 0.85), Color.WHITE, Vector3(0, 0.5, 0)))

	var dmg_marks := Node3D.new()
	dmg_marks.visible = false
	var crack_mat := mat(Color(0.08, 0.06, 0.05, 0.92), 0.95)
	for sz_z in [-s * 0.25, s * 0.25]:
		var cr := _box_node(Vector3(s * 0.76, 0.09, 0.06), Color(0.08, 0.06, 0.05), Vector3(0, 0.95, sz_z))
		cr.rotation.z = 0.55 if sz_z > 0 else -0.55
		cr.material_override = crack_mat
		dmg_marks.add_child(cr)
	root.add_child(dmg_marks)
	info["dmg_marks"] = dmg_marks

	var bar_y := 4.55 if id == "torre_vigia_piedra" else (4.3 if id == "torre_vigia" else (3.3 if id in ["puesto", "foco"] else 2.35))
	var hp := _make_hp_bar(s * 0.85, bar_y)
	hp["root"].visible = false
	root.add_child(hp["root"])
	info["hp"] = hp
	var up_bar := _make_hp_bar(s * 0.85, bar_y + 0.22)
	up_bar["mat"].albedo_color = Color(0.45, 0.9, 1.0)
	up_bar["root"].visible = false
	root.add_child(up_bar["root"])
	info["up"] = up_bar
	return info

static func _apply_ghost_mat(node: Node, gmat: StandardMaterial3D) -> void:
	for ch in node.get_children():
		if ch is MeshInstance3D:
			ch.material_override = gmat
		elif ch is Label3D or ch is Light3D or ch is CPUParticles3D:
			ch.visible = false
		_apply_ghost_mat(ch, gmat)

static func create_preview_ghost(id: String, tile_size: float) -> Dictionary:
	var info := create_piece(id, tile_size)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.3, 1.0, 0.45, 0.42)
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.emission_enabled = true
	gmat.emission = Color(0.2, 0.9, 0.4)
	gmat.emission_energy_multiplier = 0.6
	_apply_ghost_mat(info["root"], gmat)
	info["hp"]["root"].visible = false
	info["up"]["root"].visible = false
	return {"root": info["root"], "mat": gmat}

static func create_blueprint(tile_size: float) -> Dictionary:
	var root := Node3D.new()
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(tile_size * 0.88, 0.9, tile_size * 0.88)
	box.mesh = bm
	box.position = Vector3(0, 0.45, 0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.88, 0.35, 0.28)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(1.0, 0.85, 0.25)
	m.emission_energy_multiplier = 0.7
	box.material_override = m
	root.add_child(box)

	var bar := _make_hp_bar(tile_size * 0.8, 1.35)
	bar["mat"].albedo_color = Color(1.0, 0.85, 0.2)
	root.add_child(bar["root"])
	return {"root": root, "hp": bar}

# ----------------------------------------------------------------- contenedores, sitios y personas

static func create_crate(lugar: String = "") -> Dictionary:
	var root := Node3D.new()
	var box_col := Color(0.56, 0.38, 0.18)
	var lid_col := Color(0.42, 0.28, 0.12)
	var ring_col := Color(1.0, 0.85, 0.3, 0.6)
	match lugar:
		"hospital", "farmacia":
			box_col = Color(0.84, 0.88, 0.89)
			lid_col = Color(0.78, 0.20, 0.22)
			ring_col = Color(0.35, 0.95, 0.72, 0.65)
		"deposito_militar":
			box_col = Color(0.28, 0.36, 0.24)
			lid_col = Color(0.20, 0.26, 0.17)
			ring_col = Color(1.0, 0.78, 0.22, 0.72)
		"comisaria":
			box_col = Color(0.24, 0.32, 0.46)
			lid_col = Color(0.16, 0.22, 0.34)
			ring_col = Color(0.42, 0.78, 1.0, 0.68)
		"supermercado":
			box_col = Color(0.42, 0.52, 0.56)
			lid_col = Color(0.30, 0.38, 0.42)
		"ferreteria", "taller_gasolinera", "almacen":
			box_col = Color(0.58, 0.39, 0.21)
			lid_col = Color(0.38, 0.26, 0.15)
	var full_mat := mat(box_col)
	var box: Node3D = _try_load_model("props", "caja")
	if box == null:
		box = _box_node(Vector3(0.85, 0.72, 0.85), box_col, Vector3(0, 0.36, 0))
		if box is MeshInstance3D:
			(box as MeshInstance3D).material_override = full_mat
		root.add_child(_box_node(Vector3(0.9, 0.14, 0.9), lid_col, Vector3(0, 0.68, 0)))
		if lugar in ["hospital", "farmacia"]:
			root.add_child(_box_node(Vector3(0.42, 0.04, 0.12), Color(0.88, 0.22, 0.24), Vector3(0, 0.76, 0)))
			root.add_child(_box_node(Vector3(0.12, 0.04, 0.42), Color(0.88, 0.22, 0.24), Vector3(0, 0.76, 0)))
	root.add_child(box)
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh(0.68, 0.84, 24)
	ring.position = Vector3(0, 0.04, 0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = ring_col
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = rmat
	root.add_child(ring)
	var out := {"root": root, "ring": ring, "rmat": rmat, "full_mat": full_mat}
	if box is MeshInstance3D:
		out["box"] = box
	return out

static func create_body() -> Node3D:
	var custom := _try_load_model("props", "cuerpo")
	if custom != null:
		return custom
	var root := Node3D.new()
	var torso := _box_node(Vector3(0.45, 0.22, 0.75), Color(0.28, 0.24, 0.3), Vector3(0, 0.11, 0))
	torso.rotation.y = 0.4
	root.add_child(torso)
	root.add_child(_box_node(Vector3(0.28, 0.24, 0.28), Color(0.7, 0.55, 0.45), Vector3(0.18, 0.12, 0.45)))
	return root

static func create_site_marker(label_text: String) -> Dictionary:
	var root := Node3D.new()
	var custom := _try_load_model("props", "bandera_sitio")
	var flag: Node3D = null
	if custom != null:
		root.add_child(custom)
		flag = _find_named_node(custom, ["Flag", "Bandera"])
	else:
		root.add_child(_cyl_node(0.05, 0.04, 2.2, Color(0.7, 0.7, 0.72), Vector3(0, 1.1, 0), 6))
		var fm := _box_node(Vector3(0.85, 0.42, 0.05), Color(0.3, 0.65, 1.0), Vector3(0.42, 1.95, 0))
		fm.material_override = mat(Color(0.3, 0.65, 1.0), 0.5, 0.0, false, Color(0.2, 0.5, 0.9), 1.1)
		root.add_child(fm)
		flag = fm
	var lbl := Label3D.new()
	lbl.text = label_text
	lbl.position = Vector3(0, 2.6, 0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 34
	lbl.pixel_size = 0.014
	lbl.modulate = Color(0.75, 0.92, 1.0)
	lbl.outline_size = 7
	root.add_child(lbl)
	var out := {"root": root, "lbl": lbl}
	if flag != null:
		out["flag"] = flag
	return out

static func create_person(cloth: Color, hair: Color, char_label: String, is_recruit: bool = false) -> Dictionary:
	var root := Node3D.new()
	var rig := Node3D.new()
	root.add_child(rig)
	var custom := _try_load_model("entidades", "recluta" if is_recruit else "superviviente")
	if custom != null:
		rig.add_child(custom)
		var ring_c := MeshInstance3D.new()
		ring_c.mesh = ring_mesh(0.58, 0.72, 24)
		ring_c.position = Vector3(0, 0.04, 0)
		ring_c.material_override = mat(Color(0.35, 1.0, 0.5, 0.88), 1.0, 0.0, true)
		ring_c.visible = false
		root.add_child(ring_c)
		var hp_c := _make_hp_bar(1.1, 1.92)
		if is_recruit:
			hp_c["root"].visible = false
		root.add_child(hp_c["root"])
		var lbl_c := Label3D.new()
		lbl_c.text = char_label
		lbl_c.position = Vector3(0, 2.15, 0)
		lbl_c.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl_c.font_size = 34
		lbl_c.pixel_size = 0.013
		lbl_c.modulate = Color(1, 1, 0.7) if is_recruit else Color(1, 1, 1, 0.92)
		lbl_c.outline_size = 7
		root.add_child(lbl_c)
		var work_c := _make_hp_bar(0.95, 2.38)
		work_c["mat"].albedo_color = Color(1.0, 0.88, 0.25)
		work_c["root"].visible = false
		root.add_child(work_c["root"])
		var out_cp := {"root": root, "rig": rig, "weapon_id": "", "ring": ring_c, "hp": hp_c, "lbl": lbl_c, "work": work_c}
		var ap := _find_anim_player(custom)
		if ap != null:
			out_cp["anim"] = ap
		return out_cp
	var skin := Color(0.86, 0.7, 0.58)
	var pants := _shade(cloth, 0.45)

	# Sombra de contacto en suelo
	var shad := MeshInstance3D.new()
	shad.mesh = disc_mesh()
	shad.scale = Vector3(0.46, 1.0, 0.46)
	shad.position = Vector3(0, 0.025, 0)
	shad.material_override = mat(Color(0.02, 0.02, 0.03, 0.45), 1.0, 0.0, true)
	root.add_child(shad)

	# Piernas con pivote en cadera y botas
	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.12, 0.58, 0)
	leg_l.add_child(_box_node(Vector3(0.16, 0.44, 0.18), pants, Vector3(0, -0.22, 0)))
	leg_l.add_child(_box_node(Vector3(0.17, 0.16, 0.24), Color(0.16, 0.12, 0.09), Vector3(0, -0.50, 0.03)))
	rig.add_child(leg_l)

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.12, 0.58, 0)
	leg_r.add_child(_box_node(Vector3(0.16, 0.44, 0.18), pants, Vector3(0, -0.22, 0)))
	leg_r.add_child(_box_node(Vector3(0.17, 0.16, 0.24), Color(0.16, 0.12, 0.09), Vector3(0, -0.50, 0.03)))
	rig.add_child(leg_r)

	# Torso, chaleco táctico, cinturón y mochila
	rig.add_child(_box_node(Vector3(0.48, 0.62, 0.28), cloth, Vector3(0, 0.89, 0)))
	var vest_mesh := _box_node(Vector3(0.45, 0.38, 0.31), _shade(cloth, 0.68), Vector3(0, 0.96, 0.01), 0.78)
	rig.add_child(vest_mesh)
	rig.add_child(_box_node(Vector3(0.5, 0.1, 0.31), Color(0.15, 0.1, 0.07), Vector3(0, 0.62, 0)))
	var pack_mesh := _box_node(Vector3(0.36, 0.42, 0.18), Color(0.28, 0.26, 0.2), Vector3(0, 0.92, -0.21))
	rig.add_child(pack_mesh)

	# Brazos
	var arm_l := Node3D.new()
	arm_l.position = Vector3(-0.31, 1.12, 0)
	arm_l.add_child(_box_node(Vector3(0.13, 0.48, 0.14), _shade(cloth, 0.85), Vector3(0, -0.2, 0)))
	rig.add_child(arm_l)

	var arm_r := Node3D.new()
	arm_r.position = Vector3(0.31, 1.12, 0)
	arm_r.add_child(_box_node(Vector3(0.13, 0.46, 0.14), skin, Vector3(0, -0.16, 0.12)))
	arm_r.get_child(0).rotation_degrees = Vector3(-65, 0, 0)
	var weapon_mesh := _box_node(Vector3(0.08, 0.09, 0.65), Color(0.18, 0.18, 0.2), Vector3(0, -0.1, 0.42), 0.4, 0.6)
	weapon_mesh.visible = false
	arm_r.add_child(weapon_mesh)
	rig.add_child(arm_r)

	# Cabeza, ojos y pelo
	rig.add_child(_box_node(Vector3(0.32, 0.32, 0.32), skin, Vector3(0, 1.38, 0)))
	rig.add_child(_box_node(Vector3(0.06, 0.04, 0.02), Color(0.12, 0.14, 0.18), Vector3(-0.07, 1.40, 0.165)))
	rig.add_child(_box_node(Vector3(0.06, 0.04, 0.02), Color(0.12, 0.14, 0.18), Vector3(0.07, 1.40, 0.165)))
	rig.add_child(_box_node(Vector3(0.35, 0.16, 0.35), hair, Vector3(0, 1.5, -0.02)))

	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh(0.58, 0.72, 24)
	ring.position = Vector3(0, 0.04, 0)
	ring.material_override = mat(Color(0.35, 1.0, 0.5, 0.88), 1.0, 0.0, true)
	ring.visible = false
	root.add_child(ring)

	var hp := _make_hp_bar(1.1, 1.92)
	if is_recruit:
		hp["root"].visible = false
	root.add_child(hp["root"])

	var lbl := Label3D.new()
	lbl.text = char_label
	lbl.position = Vector3(0, 2.15, 0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 34
	lbl.pixel_size = 0.013
	lbl.modulate = Color(1, 1, 0.7) if is_recruit else Color(1, 1, 1, 0.92)
	lbl.outline_size = 7
	root.add_child(lbl)

	var work := _make_hp_bar(0.95, 2.38)
	work["mat"].albedo_color = Color(1.0, 0.88, 0.25)
	work["root"].visible = false
	root.add_child(work["root"])

	return {
		"root": root, "rig": rig, "leg_l": leg_l, "leg_r": leg_r, "arm_l": arm_l, "arm_r": arm_r,
		"weapon_mesh": weapon_mesh, "weapon_id": "", "vest_mesh": vest_mesh, "armor_id": "__init__",
		"pack_mesh": pack_mesh, "pack_id": "__init__", "cloth": cloth,
		"ring": ring, "hp": hp, "lbl": lbl, "work": work
	}

static func faction_color(faction: String) -> Color:
	match faction:
		"aliada":
			return Color(0.28, 0.78, 0.92)
		"hostil":
			return Color(0.92, 0.26, 0.24)
	return Color(0.94, 0.78, 0.34)

static func create_community_camp(comm: Dictionary, tile_size: float) -> Dictionary:
	var root := Node3D.new()
	var fcol := faction_color(str(comm.get("faction", "neutral")))
	# Base del campamento
	root.add_child(_box_node(Vector3(tile_size * 2.8, 0.14, tile_size * 2.8), Color(0.32, 0.26, 0.19), Vector3(0, 0.07, 0)))
	# Carpa principal y toldo de facción
	root.add_child(_box_node(Vector3(2.4, 1.35, 2.2), Color(0.38, 0.34, 0.28), Vector3(-0.7, 0.75, -0.4)))
	root.add_child(_cyl_node(1.65, 0.08, 0.85, _shade(fcol, 0.72), Vector3(-0.7, 1.82, -0.4), 4))
	# Cajas de suministros y barricadas perimetrales
	root.add_child(_box_node(Vector3(0.8, 0.7, 0.8), Color(0.55, 0.38, 0.2), Vector3(1.1, 0.42, 0.6)))
	root.add_child(_box_node(Vector3(0.7, 0.55, 0.7), Color(0.45, 0.32, 0.18), Vector3(1.4, 0.34, -0.6)))
	for ang_i in 4:
		var a := PI * 0.25 + PI * 0.5 * ang_i
		var bp := Vector3(cos(a) * 2.4, 0.35, sin(a) * 2.4)
		var bar := _box_node(Vector3(1.4, 0.6, 0.32), Color(0.36, 0.24, 0.14), bp, 0.9)
		bar.rotation.y = -a + PI * 0.5
		root.add_child(bar)
	# Mástil y bandera
	root.add_child(_cyl_node(0.05, 0.04, 2.4, Color(0.28, 0.2, 0.12), Vector3(0.6, 1.2, -1.0), 6))
	var flag_mat := mat(fcol, 0.6, 0.0, false, fcol * 0.4, 0.8)
	var flag := _box_node(Vector3(0.95, 0.46, 0.05), fcol, Vector3(1.06, 2.15, -1.0))
	flag.material_override = flag_mat
	root.add_child(flag)
	# Fogata central del campamento
	var light := OmniLight3D.new()
	light.position = Vector3(0.3, 1.0, 0.8)
	light.light_color = Color(1.0, 0.62, 0.28)
	light.light_energy = 1.6
	light.omni_range = 10.0
	root.add_child(light)
	var lbl := Label3D.new()
	lbl.text = str(comm.get("nombre", "Comunidad"))
	lbl.position = Vector3(0, 3.3, 0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 40
	lbl.pixel_size = 0.016
	lbl.modulate = fcol
	lbl.outline_size = 8
	root.add_child(lbl)
	return {"root": root, "flag": flag, "flag_mat": flag_mat, "lbl": lbl, "light": light}

static func create_npc(faction: String, is_raider: bool = false) -> Dictionary:
	var fcol := faction_color(faction)
	var cloth := _shade(fcol, 0.62)
	var hair := Color(0.15, 0.12, 0.1) if is_raider else Color(0.38, 0.26, 0.15)
	var title := "Saqueador" if is_raider else ("Aliado" if faction == "aliada" else ("Hostil" if faction == "hostil" else "Guardia"))
	var root := Node3D.new()
	var rig := Node3D.new()
	root.add_child(rig)
	var custom := _try_load_model("entidades", "npc")
	if custom != null:
		rig.add_child(custom)
	else:
		var skin := Color(0.84, 0.68, 0.56)
		var pants := _shade(cloth, 0.42)
		rig.add_child(_box_node(Vector3(0.15, 0.56, 0.16), pants, Vector3(-0.11, 0.28, 0)))
		rig.add_child(_box_node(Vector3(0.15, 0.56, 0.16), pants, Vector3(0.11, 0.28, 0)))
		rig.add_child(_box_node(Vector3(0.46, 0.6, 0.26), cloth, Vector3(0, 0.87, 0)))
		rig.add_child(_box_node(Vector3(0.12, 0.46, 0.13), _shade(cloth, 0.85), Vector3(-0.3, 0.9, 0)))
		rig.add_child(_box_node(Vector3(0.12, 0.44, 0.13), skin, Vector3(0.3, 0.94, 0.16)))
		rig.add_child(_box_node(Vector3(0.08, 0.08, 0.68), Color(0.18, 0.18, 0.2), Vector3(0.3, 0.98, 0.46), 0.4, 0.6))
		rig.add_child(_box_node(Vector3(0.31, 0.31, 0.31), skin, Vector3(0, 1.35, 0)))
		rig.add_child(_box_node(Vector3(0.34, 0.15, 0.34), hair, Vector3(0, 1.47, -0.02)))
	var hp := _make_hp_bar(1.0, 1.86)
	root.add_child(hp["root"])
	var lbl := Label3D.new()
	lbl.text = title
	lbl.position = Vector3(0, 2.08, 0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 30
	lbl.pixel_size = 0.012
	lbl.modulate = fcol
	lbl.outline_size = 6
	root.add_child(lbl)
	return {"root": root, "rig": rig, "hp": hp, "lbl": lbl}

static func create_road_prop(kind: String, tint: Color = Color(0.45, 0.22, 0.18)) -> Node3D:
	var root := Node3D.new()
	match kind:
		"car":
			root.add_child(_box_node(Vector3(1.55, 0.54, 3.1), tint, Vector3(0, 0.42, 0), 0.65, 0.35))
			root.add_child(_box_node(Vector3(1.38, 0.46, 1.55), _shade(tint, 0.9), Vector3(0, 0.90, -0.15), 0.6, 0.35))
			root.add_child(_box_node(Vector3(1.30, 0.34, 1.62), Color(0.12, 0.15, 0.19), Vector3(0, 0.88, -0.15), 0.25, 0.4))
			root.add_child(_box_node(Vector3(1.60, 0.16, 0.18), Color(0.16, 0.17, 0.18), Vector3(0, 0.24, 1.55), 0.5, 0.5))
			root.add_child(_box_node(Vector3(1.60, 0.16, 0.18), Color(0.16, 0.17, 0.18), Vector3(0, 0.24, -1.55), 0.5, 0.5))
			for hx in [-0.52, 0.52]:
				root.add_child(_box_node(Vector3(0.24, 0.14, 0.06), Color(0.86, 0.84, 0.72), Vector3(hx, 0.46, 1.55), 0.25, 0.2))
				root.add_child(_box_node(Vector3(0.24, 0.14, 0.06), Color(0.68, 0.14, 0.12), Vector3(hx, 0.46, -1.55), 0.3, 0.1))
			for wx in [-0.78, 0.78]:
				for wz in [-0.95, 0.95]:
					var wh := _cyl_node(0.26, 0.26, 0.18, Color(0.1, 0.1, 0.11), Vector3(wx, 0.26, wz), 8)
					wh.rotation_degrees = Vector3(0, 0, 90)
					root.add_child(wh)
		"wreck":
			var body := _box_node(Vector3(1.65, 0.56, 3.35), Color(0.32, 0.22, 0.16), Vector3(0, 0.34, 0), 0.95, 0.25)
			body.rotation.z = 0.08
			root.add_child(body)
			var cab := _box_node(Vector3(1.42, 0.48, 1.45), Color(0.24, 0.17, 0.13), Vector3(0, 0.80, -0.25), 0.95, 0.2)
			cab.rotation.z = 0.08
			root.add_child(cab)
			root.add_child(_box_node(Vector3(1.36, 0.34, 0.28), Color(0.14, 0.14, 0.15), Vector3(0, 0.52, 1.15), 0.9))
			for wx in [-0.80, 0.80]:
				var wh := _cyl_node(0.24, 0.24, 0.16, Color(0.08, 0.08, 0.09), Vector3(wx, 0.22, -1.0), 8)
				wh.rotation_degrees = Vector3(0, 0, 90)
				root.add_child(wh)
		"sign":
			root.add_child(_cyl_node(0.05, 0.04, 2.35, Color(0.36, 0.38, 0.4), Vector3(0, 1.17, 0), 6))
			var plate := _box_node(Vector3(0.68, 0.48, 0.06), Color(0.75, 0.56, 0.14), Vector3(0, 2.15, 0.04), 0.5, 0.3)
			plate.rotation.z = 0.12
			root.add_child(plate)
		"barrier":
			root.add_child(_box_node(Vector3(1.9, 0.56, 0.46), Color(0.55, 0.54, 0.51), Vector3(0, 0.28, 0), 0.92))
			root.add_child(_box_node(Vector3(1.88, 0.24, 0.24), Color(0.48, 0.47, 0.45), Vector3(0, 0.66, 0), 0.92))
			root.add_child(_box_node(Vector3(0.42, 0.12, 0.48), Color(0.85, 0.55, 0.15), Vector3(-0.5, 0.46, 0)))
			root.add_child(_box_node(Vector3(0.42, 0.12, 0.48), Color(0.85, 0.55, 0.15), Vector3(0.5, 0.46, 0)))
		"drum":
			root.add_child(_cyl_node(0.32, 0.32, 0.88, tint, Vector3(0, 0.44, 0), 10))
			root.add_child(_cyl_node(0.34, 0.34, 0.08, _shade(tint, 0.7), Vector3(0, 0.26, 0), 10))
			root.add_child(_cyl_node(0.34, 0.34, 0.08, _shade(tint, 0.7), Vector3(0, 0.64, 0), 10))
		"lamp":
			root.add_child(_cyl_node(0.09, 0.06, 3.6, Color(0.28, 0.31, 0.34), Vector3(0, 1.8, 0), 6))
			root.add_child(_box_node(Vector3(0.12, 0.1, 0.95), Color(0.28, 0.31, 0.34), Vector3(0, 3.55, 0.42), 0.5, 0.6))
			var lb := _box_node(Vector3(0.24, 0.08, 0.32), Color(1.0, 0.86, 0.55), Vector3(0, 3.48, 0.78))
			lb.material_override = mat(Color(1.0, 0.86, 0.55), 0.4, 0.0, false, Color(1.0, 0.78, 0.4), 1.6)
			root.add_child(lb)
	return root

static func create_resource_node(kind: String) -> Dictionary:
	var root := Node3D.new()
	var custom := _try_load_model("props", "nodo_" + kind)
	var ring_col := Color(0.85, 0.62, 0.28, 0.55)
	if kind == "piedra":
		ring_col = Color(0.75, 0.78, 0.76, 0.55)
	elif kind == "metal":
		ring_col = Color(0.45, 0.76, 0.95, 0.62)
	var body := Node3D.new()
	root.add_child(body)
	if custom != null:
		body.add_child(custom)
	else:
		match kind:
			"madera":
				for lz in [-0.28, 0.24]:
					var log_m := _cyl_node(0.2, 0.18, 1.25, Color(0.45, 0.29, 0.15), Vector3(0, 0.2, lz), 8)
					log_m.rotation_degrees = Vector3(0, 12 if lz > 0 else -8, 90)
					body.add_child(log_m)
				var top_log := _cyl_node(0.18, 0.17, 1.15, Color(0.54, 0.36, 0.19), Vector3(-0.04, 0.48, -0.02), 8)
				top_log.rotation_degrees = Vector3(0, 6, 90)
				body.add_child(top_log)
				body.add_child(_cyl_node(0.26, 0.22, 0.45, Color(0.4, 0.25, 0.12), Vector3(0.48, 0.225, 0.35), 7))
			"piedra":
				body.add_child(_box_node(Vector3(0.92, 0.68, 0.84), Color(0.52, 0.53, 0.51), Vector3(-0.1, 0.34, 0), 0.94, 0.0))
				var r2 := _box_node(Vector3(0.58, 0.52, 0.54), Color(0.62, 0.63, 0.6), Vector3(0.32, 0.26, 0.22), 0.94, 0.0)
				r2.rotation.y = 0.5
				body.add_child(r2)
				var r3 := _box_node(Vector3(0.44, 0.38, 0.46), Color(0.42, 0.43, 0.42), Vector3(-0.22, 0.72, -0.08), 0.94, 0.0)
				r3.rotation.y = -0.35
				body.add_child(r3)
			_:
				var beam := _box_node(Vector3(1.18, 0.26, 0.32), Color(0.44, 0.34, 0.28), Vector3(0, 0.22, -0.14), 0.55, 0.7)
				beam.rotation_degrees = Vector3(6, 18, -8)
				body.add_child(beam)
				var plate := _box_node(Vector3(0.84, 0.14, 0.66), Color(0.48, 0.56, 0.64), Vector3(0.08, 0.34, 0.12), 0.42, 0.8)
				plate.rotation_degrees = Vector3(-12, -16, 10)
				body.add_child(plate)
				var drum := _cyl_node(0.24, 0.24, 0.68, Color(0.34, 0.42, 0.48), Vector3(-0.34, 0.32, 0.22), 8)
				drum.rotation_degrees = Vector3(14, 0, 72)
				body.add_child(drum)
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh(0.62, 0.76, 20)
	ring.position = Vector3(0, 0.035, 0)
	ring.material_override = mat(ring_col, 1.0, 0.0, true)
	root.add_child(ring)
	return {"root": root, "body": body, "ring": ring}


