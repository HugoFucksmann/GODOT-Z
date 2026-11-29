class_name ArtCore
extends RefCounted
## Núcleo compartido de Art: carga de modelos externos, materiales, primitivas SurfaceTool y helpers Node3D.

static var _mats := {}
static var _vcolor_mat: StandardMaterial3D
static var _vcolor_unshaded: StandardMaterial3D
static var _lamp_mat: StandardMaterial3D
static var _ring_meshes := {}
static var _disc_mesh: ArrayMesh
static var _assets_cfg := {}
static var _asset_cache := {}


static func configure(assets_cfg: Dictionary) -> void:
	_assets_cfg = assets_cfg
	_asset_cache.clear()


static func asset_entry(category: String, id: String, variant_seed: int = 0) -> Dictionary:
	var cat: Variant = _assets_cfg.get(category, {})
	if cat is Dictionary:
		var e: Variant = cat.get(id, {})
		if e is Dictionary:
			return pick_variant(e, variant_seed)
	return {}


## Si la entrada tiene "variantes" (lista de rutas o de diccionarios con path/scale/rot_y/offset/fit_tile),
## devuelve la entrada base con la variante `seed % n` encima. Misma semilla -> misma variante.
## Sin "variantes" devuelve la entrada tal cual.
static func pick_variant(entry: Dictionary, variant_seed: int) -> Dictionary:
	var vs: Variant = entry.get("variantes", null)
	if not (vs is Array) or (vs as Array).is_empty():
		return entry
	var arr: Array = vs
	var pick: Variant = arr[posmod(variant_seed, arr.size())]
	var out := entry.duplicate()
	out.erase("variantes")
	if pick is String:
		out["path"] = pick
	elif pick is Dictionary:
		for k in pick:
			out[k] = pick[k]
	return out


static func load_asset_resource(path: String) -> Resource:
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


static func find_named_node(node: Node, names: Array) -> Node:
	var low := node.name.to_lower()
	for n in names:
		if low == String(n).to_lower():
			return node
	for ch in node.get_children():
		var found := find_named_node(ch, names)
		if found != null:
			return found
	return null


static func collect_meshes_under(node: Node, out: Array[MeshInstance3D]) -> void:
	if node == null:
		return
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node as MeshInstance3D)
	for ch in node.get_children():
		collect_meshes_under(ch, out)


static func collect_mesh_aabb(node: Node, xform: Transform3D, out: Array) -> void:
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
		collect_mesh_aabb(ch, xf, out)


static func find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for ch in node.get_children():
		var m := find_first_mesh_instance(ch)
		if m != null:
			return m
	return null


static func find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var ap := find_anim_player(ch)
		if ap != null:
			return ap
	return null


static func _vec3_from_cfg(cfg: Dictionary, key: String, fallback: Vector3) -> Vector3:
	var raw: Variant = cfg.get(key, null)
	if raw is Array and (raw as Array).size() >= 3:
		var arr: Array = raw
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return fallback


static func apply_model_transform(inst: Node3D, cfg: Dictionary, fit_footprint: Vector2 = Vector2.ZERO) -> Node3D:
	# holder > scale_pivot (escala y posición, en ejes del mundo) > rot_pivot (rot_y) > modelo.
	# La escala de ajuste se calcula con el modelo ya rotado, así que debe aplicarse fuera de la rotación.
	var holder := Node3D.new()
	var scale_pivot := Node3D.new()
	var rot_pivot := Node3D.new()
	rot_pivot.rotation.y = deg_to_rad(float(cfg.get("rot_y", 0.0)))
	rot_pivot.add_child(inst)
	scale_pivot.add_child(rot_pivot)
	holder.add_child(scale_pivot)

	var sc := _vec3_from_cfg(cfg, "scale", Vector3.ONE)
	var target_w := fit_footprint.x
	var target_d := fit_footprint.y
	if target_w <= 0.0 and cfg.has("fit_tile"):
		var ft := float(cfg["fit_tile"]) * 2.0
		target_w = ft
		target_d = ft

	var box_arr := []
	collect_mesh_aabb(rot_pivot, Transform3D.IDENTITY, box_arr)
	var min_y := 0.0
	if not box_arr.is_empty():
		var ab: AABB = box_arr[0]
		min_y = ab.position.y
		if target_w > 0.0 and target_d > 0.0:
			var sx := target_w / maxf(ab.size.x, 0.01)
			var sz := target_d / maxf(ab.size.z, 0.01)
			var uni := minf(sx, sz)
			sc *= Vector3(sx if fit_footprint != Vector2.ZERO else uni, uni, sz if fit_footprint != Vector2.ZERO else uni)

	scale_pivot.scale = sc
	var off := _vec3_from_cfg(cfg, "offset", Vector3.ZERO)
	var ground_y := (-min_y * sc.y) if (bool(cfg.get("ground", true)) and not box_arr.is_empty()) else 0.0
	scale_pivot.position = Vector3(off.x, ground_y + off.y, off.z)
	return holder


static func transform_mesh(src: Mesh, cfg: Dictionary, pre_xf: Transform3D = Transform3D.IDENTITY) -> Mesh:
	if src == null:
		return null
	var rot_b := Basis(Vector3.UP, deg_to_rad(float(cfg.get("rot_y", 0.0))))
	var sc := _vec3_from_cfg(cfg, "scale", Vector3.ONE)
	var off := _vec3_from_cfg(cfg, "offset", Vector3.ZERO)
	var ground := bool(cfg.get("ground", true))

	var rot_pre := Transform3D(rot_b, Vector3.ZERO) * pre_xf
	var raw_ab := src.get_aabb()
	var ab := AABB(rot_pre * raw_ab.get_endpoint(0), Vector3.ZERO)
	for corner_i in range(1, 8):
		ab = ab.expand(rot_pre * raw_ab.get_endpoint(corner_i))

	if cfg.has("fit_tile"):
		var ft := float(cfg["fit_tile"]) * 2.0
		var uni := minf(ft / maxf(ab.size.x, 0.01), ft / maxf(ab.size.z, 0.01))
		sc *= Vector3(uni, uni, uni)

	var ground_y := (-ab.position.y * sc.y) if ground else 0.0
	var pos := Vector3(off.x, ground_y + off.y, off.z)
	var xf := Transform3D(Basis.from_scale(sc) * rot_b, pos) * pre_xf
	if xf.is_equal_approx(Transform3D.IDENTITY):
		return src

	var out_mesh := ArrayMesh.new()
	for s_i in src.get_surface_count():
		if src is ArrayMesh and (src as ArrayMesh).surface_get_primitive_type(s_i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(src, s_i, xf)
		var dst_idx := out_mesh.get_surface_count()
		st.commit(out_mesh)
		var sm := src.surface_get_material(s_i)
		if sm != null:
			out_mesh.surface_set_material(dst_idx, sm)
	return out_mesh if out_mesh.get_surface_count() > 0 else src


static func try_load_model(category: String, id: String, fit_footprint: Vector2 = Vector2.ZERO, variant_seed: int = 0) -> Node3D:
	var cfg := asset_entry(category, id, variant_seed)
	var path := str(cfg.get("path", ""))
	var res := load_asset_resource(path)
	if res == null:
		return null
	var inst: Node3D = null
	if res is PackedScene:
		var spawned: Node = (res as PackedScene).instantiate()
		if spawned is Node3D:
			inst = spawned as Node3D
		else:
			spawned.free()
			return null
	elif res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res as Mesh
		inst = mi
	else:
		return null
	return apply_model_transform(inst, cfg, fit_footprint)


static func try_load_mesh(category: String, id: String) -> Mesh:
	var cfg := asset_entry(category, id)
	var res := load_asset_resource(str(cfg.get("path", "")))
	if res == null:
		return null
	if res is Mesh:
		return transform_mesh(res as Mesh, cfg)
	if res is PackedScene:
		var tmp: Node = (res as PackedScene).instantiate()
		var mi := find_first_mesh_instance(tmp)
		var out: Mesh = null
		if mi != null and mi.mesh != null:
			var pre_xf := Transform3D.IDENTITY
			var cur: Node = mi
			while cur != null and cur != tmp:
				if cur is Node3D:
					pre_xf = (cur as Node3D).transform * pre_xf
				cur = cur.get_parent()
			out = transform_mesh(mi.mesh, cfg, pre_xf)
		tmp.free()
		return out
	return null


static func street_lamp_mat() -> StandardMaterial3D:
	if _lamp_mat == null:
		_lamp_mat = StandardMaterial3D.new()
		_lamp_mat.albedo_color = Color(0.58, 0.56, 0.50)
		_lamp_mat.roughness = 0.35
		_lamp_mat.emission_enabled = true
		_lamp_mat.emission = Color(1.0, 0.80, 0.42)
		_lamp_mat.emission_energy_multiplier = 0.1
	return _lamp_mat


static func set_street_lamp_night(night_k: float) -> void:
	var m := street_lamp_mat()
	var k := clampf(night_k, 0.0, 1.0)
	m.albedo_color = Color(0.55, 0.54, 0.48).lerp(Color(1.0, 0.90, 0.62), k)
	m.emission_energy_multiplier = lerpf(0.08, 2.2, k)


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


static func shade(c: Color, k: float) -> Color:
	return Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), c.a)


static func faction_color(faction: String) -> Color:
	match faction:
		"aliada":
			return Color(0.28, 0.78, 0.92)
		"hostil":
			return Color(0.92, 0.26, 0.24)
	return Color(0.94, 0.78, 0.34)


static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	tri(st, a, b, c, col)
	tri(st, a, c, d, col)


static func add_box(st: SurfaceTool, center: Vector3, sz: Vector3, col: Color, rot_y: float = 0.0) -> void:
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
	quad(st, pts[4], pts[5], pts[6], pts[7], shade(col, 1.12)) # top
	quad(st, pts[3], pts[2], pts[1], pts[0], shade(col, 0.6))  # bottom
	quad(st, pts[3], pts[7], pts[6], pts[2], col)              # +Z front
	quad(st, pts[1], pts[5], pts[4], pts[0], shade(col, 0.85)) # -Z back
	quad(st, pts[2], pts[6], pts[5], pts[1], shade(col, 0.92)) # +X right
	quad(st, pts[0], pts[4], pts[7], pts[3], shade(col, 0.82)) # -X left


static func add_cyl(st: SurfaceTool, bot: Vector3, top: Vector3, rb: float, rt: float, segs: int, col: Color) -> void:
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
		quad(st, b0, t0, t1, b1, col)
		if rt > 0.001:
			tri(st, top, t1, t0, shade(col, 1.1))
		if rb > 0.001:
			tri(st, bot, b0, b1, shade(col, 0.7))


static func add_sphere(st: SurfaceTool, center: Vector3, r: Vector3, segs: int, rings: int, col: Color) -> void:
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
			quad(st, p00, p01, p11, p10, shade(col, shade_k))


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
		quad(st, p0, p1, p2, p3, Color.WHITE)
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
		tri(st, Vector3.ZERO, Vector3(cos(a1), 0.0, sin(a1)), Vector3(cos(a0), 0.0, sin(a0)), Color.WHITE)
	st.generate_normals()
	_disc_mesh = st.commit()
	return _disc_mesh


static func box_node(sz: Vector3, col: Color, pos: Vector3 = Vector3.ZERO, rough: float = 0.85, metal: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat(col, rough, metal)
	mi.position = pos
	return mi


static func cyl_node(r_bot: float, r_top: float, h: float, col: Color, pos: Vector3 = Vector3.ZERO, segs: int = 10) -> MeshInstance3D:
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


static func make_hp_bar(width: float, y: float) -> Dictionary:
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
