class_name ArtEntities
extends RefCounted
## Generadores 3D de entidades (zombies, personajes, NPCs, campamentos) y utilería del mundo (vegetación, cajas, cuerpos, sitios, ruta, recursos).

static var _decor_meshes := {}
static var _zombie_meshes := {}


static func clear_caches() -> void:
	_decor_meshes.clear()
	_zombie_meshes.clear()


static func decor_mesh(kind: String) -> Mesh:
	if _decor_meshes.has(kind):
		return _decor_meshes[kind]
	var custom := ArtCore.try_load_mesh("props", kind)
	if custom != null:
		_decor_meshes[kind] = custom
		return custom
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"tree":
			ArtCore.add_cyl(st, Vector3.ZERO, Vector3(0, 1.4, 0), 0.22, 0.14, 7, Color(0.28, 0.19, 0.11))
			ArtCore.add_cyl(st, Vector3(0, 1.15, 0), Vector3(0, 2.35, 0), 1.05, 0.45, 7, Color(0.11, 0.24, 0.09))
			ArtCore.add_cyl(st, Vector3(0, 1.95, 0), Vector3(0, 3.05, 0), 0.85, 0.25, 7, Color(0.14, 0.29, 0.11))
			ArtCore.add_cyl(st, Vector3(0, 2.65, 0), Vector3(0, 3.55, 0), 0.55, 0.02, 7, Color(0.18, 0.34, 0.13))
		"dead_tree":
			var c := Color(0.22, 0.17, 0.13)
			ArtCore.add_cyl(st, Vector3.ZERO, Vector3(0, 2.4, 0), 0.16, 0.07, 6, c)
			ArtCore.add_cyl(st, Vector3(0, 1.4, 0), Vector3(-0.7, 2.3, 0.2), 0.07, 0.02, 5, c)
			ArtCore.add_cyl(st, Vector3(0, 1.7, 0), Vector3(0.65, 2.5, -0.25), 0.07, 0.02, 5, c)
			ArtCore.add_cyl(st, Vector3(-0.35, 1.85, 0.1), Vector3(-0.6, 1.9, 0.5), 0.04, 0.015, 4, c)
		"bush":
			ArtCore.add_sphere(st, Vector3(-0.25, 0.28, 0.1), Vector3(0.42, 0.32, 0.42), 7, 4, Color(0.15, 0.28, 0.1))
			ArtCore.add_sphere(st, Vector3(0.28, 0.26, -0.1), Vector3(0.38, 0.30, 0.38), 7, 4, Color(0.18, 0.31, 0.12))
			ArtCore.add_sphere(st, Vector3(0.0, 0.42, 0.0), Vector3(0.36, 0.32, 0.36), 7, 4, Color(0.21, 0.35, 0.13))
		"rock":
			ArtCore.add_sphere(st, Vector3(0.0, 0.22, 0.0), Vector3(0.55, 0.36, 0.46), 6, 3, Color(0.42, 0.42, 0.4))
			ArtCore.add_sphere(st, Vector3(0.32, 0.15, 0.2), Vector3(0.32, 0.22, 0.3), 5, 3, Color(0.36, 0.36, 0.35))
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
	var custom := ArtCore.try_load_mesh("entidades", tid)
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
	var pants := ArtCore.shade(cloth, 0.55)
	var is_heavy := (tid == "bruto" or tid == "titan" or kind == 2 or kind == 4)
	var is_boss := (tid == "titan" or kind == 4)
	var is_stalker := (bool(DataLoader.zombie_def(tid).get("sigiloso", false)) or kind == 3)
	var w := 0.76 if is_boss else (0.64 if is_heavy else (0.40 if is_stalker else 0.45))
	# Botas y piernas
	ArtCore.add_box(st, Vector3(-0.12, 0.08, 0.03), Vector3(0.16 if is_heavy else 0.14, 0.16, 0.22), ArtCore.shade(pants, 0.6))
	ArtCore.add_box(st, Vector3(0.12, 0.08, 0.03), Vector3(0.16 if is_heavy else 0.14, 0.16, 0.22), ArtCore.shade(pants, 0.6))
	ArtCore.add_box(st, Vector3(-0.12, 0.34, 0.0), Vector3(0.15 if is_heavy else 0.13, 0.44, 0.16), pants)
	ArtCore.add_box(st, Vector3(0.12, 0.34, 0.0), Vector3(0.15 if is_heavy else 0.13, 0.44, 0.16), pants)
	# Torso encorvado y detalles
	ArtCore.add_box(st, Vector3(0.0, 0.82, 0.02 if is_stalker else 0.0), Vector3(w, 0.62 if is_boss else 0.58, 0.34 if is_boss else 0.27), cloth)
	ArtCore.add_box(st, Vector3(0.0, 1.06, 0.03), Vector3(w * 0.92, 0.18, 0.28 if is_boss else 0.24), ArtCore.shade(cloth, 0.82))
	if is_boss:
		ArtCore.add_box(st, Vector3(0.0, 0.84, 0.18), Vector3(0.28, 0.28, 0.05), Color(1.0, 0.42, 0.1))
		ArtCore.add_box(st, Vector3(-w * 0.46, 1.14, 0.0), Vector3(0.26, 0.26, 0.34), Color(0.28, 0.28, 0.32))
		ArtCore.add_box(st, Vector3(w * 0.46, 1.14, 0.0), Vector3(0.26, 0.26, 0.34), Color(0.28, 0.28, 0.32))
		ArtCore.add_cyl(st, Vector3(-0.18, 1.44, 0.0), Vector3(-0.30, 1.78, 0.08), 0.06, 0.01, 5, Color(0.75, 0.7, 0.62))
		ArtCore.add_cyl(st, Vector3(0.18, 1.44, 0.0), Vector3(0.30, 1.78, 0.08), 0.06, 0.01, 5, Color(0.75, 0.7, 0.62))
		ArtCore.add_cyl(st, Vector3(0.0, 1.12, -0.18), Vector3(0.0, 1.38, -0.36), 0.06, 0.01, 5, Color(0.85, 0.36, 0.12))
	elif is_heavy:
		ArtCore.add_box(st, Vector3(-w * 0.44, 1.08, 0.0), Vector3(0.22, 0.2, 0.28), Color(0.32, 0.34, 0.36))
		ArtCore.add_box(st, Vector3(0.05, 0.82, 0.145), Vector3(w * 0.45, 0.26, 0.02), Color(0.54, 0.06, 0.06))
	else:
		ArtCore.add_box(st, Vector3(0.04, 0.82, 0.14), Vector3(w * 0.45, 0.24, 0.02), Color(0.5, 0.05, 0.05))
	# Brazos estirados hacia +Z (+ garras en acechador)
	var arm_len := 0.62 if is_stalker else 0.52
	var arm_z := 0.26 if is_stalker else 0.22
	ArtCore.add_box(st, Vector3(-w * 0.5 - 0.07, 0.96, arm_z), Vector3(0.14 if is_heavy else 0.12, 0.14, arm_len), skin)
	ArtCore.add_box(st, Vector3(w * 0.5 + 0.07, 0.96, arm_z), Vector3(0.14 if is_heavy else 0.12, 0.14, arm_len), skin)
	if is_stalker:
		ArtCore.add_cyl(st, Vector3(-w * 0.5 - 0.07, 0.95, arm_z + 0.30), Vector3(-w * 0.5 - 0.07, 0.90, arm_z + 0.48), 0.03, 0.005, 4, Color(0.75, 0.85, 0.85))
		ArtCore.add_cyl(st, Vector3(w * 0.5 + 0.07, 0.95, arm_z + 0.30), Vector3(w * 0.5 + 0.07, 0.90, arm_z + 0.48), 0.03, 0.005, 4, Color(0.75, 0.85, 0.85))
	# Cabeza, mandíbula y ojos brillantes
	var eye_col := Color(1.0, 0.65, 0.1) if is_boss else (Color(0.3, 0.95, 0.9) if is_stalker else Color(0.95, 0.12, 0.1))
	var hz := 0.09 if is_stalker else 0.02
	ArtCore.add_box(st, Vector3(0.0, 1.30, hz), Vector3(0.34 if is_boss else 0.3, 0.30 if is_boss else 0.28, 0.3), skin)
	ArtCore.add_box(st, Vector3(0.0, 1.15, hz + 0.03), Vector3(0.24 if is_boss else 0.21, 0.08, 0.22), ArtCore.shade(skin, 0.8))
	ArtCore.add_box(st, Vector3(-0.07, 1.32, hz + 0.155), Vector3(0.065, 0.05, 0.02), eye_col)
	ArtCore.add_box(st, Vector3(0.07, 1.32, hz + 0.155), Vector3(0.065, 0.05, 0.02), eye_col)
	st.generate_normals()
	var m := st.commit()
	_zombie_meshes[key] = m
	return m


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
	var full_mat: Material = ArtCore.mat(box_col)
	var empty_mat: Material = null
	var box: Node3D = ArtCore.try_load_model("props", "caja")
	var is_custom_box := box != null
	if box == null:
		var pbox := ArtCore.box_node(Vector3(0.85, 0.72, 0.85), box_col, Vector3(0, 0.36, 0))
		pbox.material_override = full_mat
		box = pbox
		root.add_child(ArtCore.box_node(Vector3(0.9, 0.14, 0.9), lid_col, Vector3(0, 0.68, 0)))
		if lugar in ["hospital", "farmacia"]:
			root.add_child(ArtCore.box_node(Vector3(0.42, 0.04, 0.12), Color(0.88, 0.22, 0.24), Vector3(0, 0.76, 0)))
			root.add_child(ArtCore.box_node(Vector3(0.12, 0.04, 0.42), Color(0.88, 0.22, 0.24), Vector3(0, 0.76, 0)))
	root.add_child(box)
	var box_mi := ArtCore.find_first_mesh_instance(box)
	if is_custom_box and box_mi != null:
		var src_mat := box_mi.get_active_material(0)
		if src_mat is BaseMaterial3D:
			var fm := (src_mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			var em := (src_mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			em.albedo_color = ArtCore.shade(em.albedo_color, 0.42)
			full_mat = fm
			empty_mat = em
			box_mi.material_override = full_mat
	var ring := MeshInstance3D.new()
	ring.mesh = ArtCore.ring_mesh(0.68, 0.84, 24)
	ring.position = Vector3(0, 0.04, 0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = ring_col
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = rmat
	root.add_child(ring)
	var out := {"root": root, "ring": ring, "rmat": rmat, "full_mat": full_mat}
	if empty_mat != null:
		out["empty_mat"] = empty_mat
	if box_mi != null:
		out["box"] = box_mi
	return out


static func create_body() -> Node3D:
	var root := Node3D.new()
	var custom := ArtCore.try_load_model("props", "cuerpo")
	if custom != null:
		root.add_child(custom)
	else:
		var torso := ArtCore.box_node(Vector3(0.45, 0.22, 0.75), Color(0.28, 0.24, 0.3), Vector3(0, 0.11, 0))
		torso.rotation.y = 0.4
		root.add_child(torso)
		root.add_child(ArtCore.box_node(Vector3(0.28, 0.24, 0.28), Color(0.7, 0.55, 0.45), Vector3(0.18, 0.12, 0.45)))
	var warn := MeshInstance3D.new()
	warn.name = "ReanimWarn"
	warn.mesh = ArtCore.ring_mesh(0.42, 0.58, 20)
	warn.position = Vector3(0, 0.04, 0)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(1.0, 0.32, 0.18, 0.75)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	warn.material_override = wmat
	warn.visible = false
	root.add_child(warn)
	return root


static func create_site_marker(label_text: String) -> Dictionary:
	var root := Node3D.new()
	var custom := ArtCore.try_load_model("props", "bandera_sitio")
	var flag: Node3D = null
	if custom != null:
		root.add_child(custom)
		flag = ArtCore.find_named_node(custom, ["Flag", "Bandera"])
	else:
		root.add_child(ArtCore.cyl_node(0.05, 0.04, 2.2, Color(0.7, 0.7, 0.72), Vector3(0, 1.1, 0), 6))
		var fm := ArtCore.box_node(Vector3(0.85, 0.42, 0.05), Color(0.3, 0.65, 1.0), Vector3(0.42, 1.95, 0))
		fm.material_override = ArtCore.mat(Color(0.3, 0.65, 1.0), 0.5, 0.0, false, Color(0.2, 0.5, 0.9), 1.1)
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
	var custom := ArtCore.try_load_model("entidades", "recluta" if is_recruit else "superviviente")
	if custom != null:
		rig.add_child(custom)
		var shad_c := MeshInstance3D.new()
		shad_c.mesh = ArtCore.disc_mesh()
		shad_c.scale = Vector3(0.46, 1.0, 0.46)
		shad_c.position = Vector3(0, 0.025, 0)
		shad_c.material_override = ArtCore.mat(Color(0.02, 0.02, 0.03, 0.45), 1.0, 0.0, true)
		root.add_child(shad_c)
		var ring_c := MeshInstance3D.new()
		ring_c.mesh = ArtCore.ring_mesh(0.58, 0.72, 24)
		ring_c.position = Vector3(0, 0.04, 0)
		ring_c.material_override = ArtCore.mat(Color(0.35, 1.0, 0.5, 0.88), 1.0, 0.0, true)
		ring_c.visible = false
		root.add_child(ring_c)
		var hp_c := ArtCore.make_hp_bar(1.1, 1.92)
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
		var work_c := ArtCore.make_hp_bar(0.95, 2.38)
		work_c["mat"].albedo_color = Color(1.0, 0.88, 0.25)
		work_c["root"].visible = false
		root.add_child(work_c["root"])
		var out_cp := {"root": root, "rig": rig, "weapon_id": "", "ring": ring_c, "hp": hp_c, "lbl": lbl_c, "work": work_c}
		var ap := ArtCore.find_anim_player(custom)
		if ap != null:
			out_cp["anim"] = ap
		var w_sock := ArtCore.find_named_node(custom, ["Weapon", "Arma", "HandR", "ManoD"])
		if w_sock is Node3D:
			var wm_c := ArtCore.box_node(Vector3(0.08, 0.09, 0.65), Color(0.18, 0.18, 0.2), Vector3(0, 0, 0.3), 0.4, 0.6)
			wm_c.visible = false
			(w_sock as Node3D).add_child(wm_c)
			out_cp["weapon_mesh"] = wm_c
		return out_cp
	var skin := Color(0.86, 0.7, 0.58)
	var pants := ArtCore.shade(cloth, 0.45)

	# Sombra de contacto en suelo
	var shad := MeshInstance3D.new()
	shad.mesh = ArtCore.disc_mesh()
	shad.scale = Vector3(0.46, 1.0, 0.46)
	shad.position = Vector3(0, 0.025, 0)
	shad.material_override = ArtCore.mat(Color(0.02, 0.02, 0.03, 0.45), 1.0, 0.0, true)
	root.add_child(shad)

	# Piernas con pivote en cadera y botas
	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.12, 0.58, 0)
	leg_l.add_child(ArtCore.box_node(Vector3(0.16, 0.44, 0.18), pants, Vector3(0, -0.22, 0)))
	leg_l.add_child(ArtCore.box_node(Vector3(0.17, 0.16, 0.24), Color(0.16, 0.12, 0.09), Vector3(0, -0.50, 0.03)))
	rig.add_child(leg_l)

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.12, 0.58, 0)
	leg_r.add_child(ArtCore.box_node(Vector3(0.16, 0.44, 0.18), pants, Vector3(0, -0.22, 0)))
	leg_r.add_child(ArtCore.box_node(Vector3(0.17, 0.16, 0.24), Color(0.16, 0.12, 0.09), Vector3(0, -0.50, 0.03)))
	rig.add_child(leg_r)

	# Torso, chaleco táctico, cinturón y mochila
	rig.add_child(ArtCore.box_node(Vector3(0.48, 0.62, 0.28), cloth, Vector3(0, 0.89, 0)))
	var vest_mesh := ArtCore.box_node(Vector3(0.45, 0.38, 0.31), ArtCore.shade(cloth, 0.68), Vector3(0, 0.96, 0.01), 0.78)
	rig.add_child(vest_mesh)
	rig.add_child(ArtCore.box_node(Vector3(0.5, 0.1, 0.31), Color(0.15, 0.1, 0.07), Vector3(0, 0.62, 0)))
	var pack_mesh := ArtCore.box_node(Vector3(0.36, 0.42, 0.18), Color(0.28, 0.26, 0.2), Vector3(0, 0.92, -0.21))
	rig.add_child(pack_mesh)

	# Brazos
	var arm_l := Node3D.new()
	arm_l.position = Vector3(-0.31, 1.12, 0)
	arm_l.add_child(ArtCore.box_node(Vector3(0.13, 0.48, 0.14), ArtCore.shade(cloth, 0.85), Vector3(0, -0.2, 0)))
	rig.add_child(arm_l)

	var arm_r := Node3D.new()
	arm_r.position = Vector3(0.31, 1.12, 0)
	arm_r.add_child(ArtCore.box_node(Vector3(0.13, 0.46, 0.14), skin, Vector3(0, -0.16, 0.12)))
	arm_r.get_child(0).rotation_degrees = Vector3(-65, 0, 0)
	var weapon_mesh := ArtCore.box_node(Vector3(0.08, 0.09, 0.65), Color(0.18, 0.18, 0.2), Vector3(0, -0.1, 0.42), 0.4, 0.6)
	weapon_mesh.visible = false
	arm_r.add_child(weapon_mesh)
	rig.add_child(arm_r)

	# Cabeza, ojos y pelo
	rig.add_child(ArtCore.box_node(Vector3(0.32, 0.32, 0.32), skin, Vector3(0, 1.38, 0)))
	rig.add_child(ArtCore.box_node(Vector3(0.06, 0.04, 0.02), Color(0.12, 0.14, 0.18), Vector3(-0.07, 1.40, 0.165)))
	rig.add_child(ArtCore.box_node(Vector3(0.06, 0.04, 0.02), Color(0.12, 0.14, 0.18), Vector3(0.07, 1.40, 0.165)))
	rig.add_child(ArtCore.box_node(Vector3(0.35, 0.16, 0.35), hair, Vector3(0, 1.5, -0.02)))

	var ring := MeshInstance3D.new()
	ring.mesh = ArtCore.ring_mesh(0.58, 0.72, 24)
	ring.position = Vector3(0, 0.04, 0)
	ring.material_override = ArtCore.mat(Color(0.35, 1.0, 0.5, 0.88), 1.0, 0.0, true)
	ring.visible = false
	root.add_child(ring)

	var hp := ArtCore.make_hp_bar(1.1, 1.92)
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

	var work := ArtCore.make_hp_bar(0.95, 2.38)
	work["mat"].albedo_color = Color(1.0, 0.88, 0.25)
	work["root"].visible = false
	root.add_child(work["root"])

	return {
		"root": root, "rig": rig, "leg_l": leg_l, "leg_r": leg_r, "arm_l": arm_l, "arm_r": arm_r,
		"weapon_mesh": weapon_mesh, "weapon_id": "", "vest_mesh": vest_mesh, "armor_id": "__init__",
		"pack_mesh": pack_mesh, "pack_id": "__init__", "cloth": cloth,
		"ring": ring, "hp": hp, "lbl": lbl, "work": work
	}


static func create_community_camp(comm: Dictionary, tile_size: float) -> Dictionary:
	var root := Node3D.new()
	var fcol := ArtCore.faction_color(str(comm.get("faction", "neutral")))
	# Base del campamento
	root.add_child(ArtCore.box_node(Vector3(tile_size * 2.8, 0.14, tile_size * 2.8), Color(0.32, 0.26, 0.19), Vector3(0, 0.07, 0)))
	# Carpa principal y toldo de facción
	root.add_child(ArtCore.box_node(Vector3(2.4, 1.35, 2.2), Color(0.38, 0.34, 0.28), Vector3(-0.7, 0.75, -0.4)))
	root.add_child(ArtCore.cyl_node(1.65, 0.08, 0.85, ArtCore.shade(fcol, 0.72), Vector3(-0.7, 1.82, -0.4), 4))
	# Cajas de suministros y barricadas perimetrales
	root.add_child(ArtCore.box_node(Vector3(0.8, 0.7, 0.8), Color(0.55, 0.38, 0.2), Vector3(1.1, 0.42, 0.6)))
	root.add_child(ArtCore.box_node(Vector3(0.7, 0.55, 0.7), Color(0.45, 0.32, 0.18), Vector3(1.4, 0.34, -0.6)))
	for ang_i in 4:
		var a := PI * 0.25 + PI * 0.5 * ang_i
		var bp := Vector3(cos(a) * 2.4, 0.35, sin(a) * 2.4)
		var bar := ArtCore.box_node(Vector3(1.4, 0.6, 0.32), Color(0.36, 0.24, 0.14), bp, 0.9)
		bar.rotation.y = -a + PI * 0.5
		root.add_child(bar)
	# Mástil y bandera
	root.add_child(ArtCore.cyl_node(0.05, 0.04, 2.4, Color(0.28, 0.2, 0.12), Vector3(0.6, 1.2, -1.0), 6))
	var flag_mat := ArtCore.mat(fcol, 0.6, 0.0, false, fcol * 0.4, 0.8)
	var flag := ArtCore.box_node(Vector3(0.95, 0.46, 0.05), fcol, Vector3(1.06, 2.15, -1.0))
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
	var fcol := ArtCore.faction_color(faction)
	var cloth := ArtCore.shade(fcol, 0.62)
	var hair := Color(0.15, 0.12, 0.1) if is_raider else Color(0.38, 0.26, 0.15)
	var title := "Saqueador" if is_raider else ("Aliado" if faction == "aliada" else ("Hostil" if faction == "hostil" else "Guardia"))
	var root := Node3D.new()
	var rig := Node3D.new()
	root.add_child(rig)
	var custom := ArtCore.try_load_model("entidades", "npc")
	if custom != null:
		rig.add_child(custom)
	else:
		var skin := Color(0.84, 0.68, 0.56)
		var pants := ArtCore.shade(cloth, 0.42)
		rig.add_child(ArtCore.box_node(Vector3(0.15, 0.56, 0.16), pants, Vector3(-0.11, 0.28, 0)))
		rig.add_child(ArtCore.box_node(Vector3(0.15, 0.56, 0.16), pants, Vector3(0.11, 0.28, 0)))
		rig.add_child(ArtCore.box_node(Vector3(0.46, 0.6, 0.26), cloth, Vector3(0, 0.87, 0)))
		rig.add_child(ArtCore.box_node(Vector3(0.12, 0.46, 0.13), ArtCore.shade(cloth, 0.85), Vector3(-0.3, 0.9, 0)))
		rig.add_child(ArtCore.box_node(Vector3(0.12, 0.44, 0.13), skin, Vector3(0.3, 0.94, 0.16)))
		rig.add_child(ArtCore.box_node(Vector3(0.08, 0.08, 0.68), Color(0.18, 0.18, 0.2), Vector3(0.3, 0.98, 0.46), 0.4, 0.6))
		rig.add_child(ArtCore.box_node(Vector3(0.31, 0.31, 0.31), skin, Vector3(0, 1.35, 0)))
		rig.add_child(ArtCore.box_node(Vector3(0.34, 0.15, 0.34), hair, Vector3(0, 1.47, -0.02)))
	var hp := ArtCore.make_hp_bar(1.0, 1.86)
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
			root.add_child(ArtCore.box_node(Vector3(1.55, 0.54, 3.1), tint, Vector3(0, 0.42, 0), 0.65, 0.35))
			root.add_child(ArtCore.box_node(Vector3(1.38, 0.46, 1.55), ArtCore.shade(tint, 0.9), Vector3(0, 0.90, -0.15), 0.6, 0.35))
			root.add_child(ArtCore.box_node(Vector3(1.30, 0.34, 1.62), Color(0.12, 0.15, 0.19), Vector3(0, 0.88, -0.15), 0.25, 0.4))
			root.add_child(ArtCore.box_node(Vector3(1.60, 0.16, 0.18), Color(0.16, 0.17, 0.18), Vector3(0, 0.24, 1.55), 0.5, 0.5))
			root.add_child(ArtCore.box_node(Vector3(1.60, 0.16, 0.18), Color(0.16, 0.17, 0.18), Vector3(0, 0.24, -1.55), 0.5, 0.5))
			for hx in [-0.52, 0.52]:
				root.add_child(ArtCore.box_node(Vector3(0.24, 0.14, 0.06), Color(0.86, 0.84, 0.72), Vector3(hx, 0.46, 1.55), 0.25, 0.2))
				root.add_child(ArtCore.box_node(Vector3(0.24, 0.14, 0.06), Color(0.68, 0.14, 0.12), Vector3(hx, 0.46, -1.55), 0.3, 0.1))
			for wx in [-0.78, 0.78]:
				for wz in [-0.95, 0.95]:
					var wh := ArtCore.cyl_node(0.26, 0.26, 0.18, Color(0.1, 0.1, 0.11), Vector3(wx, 0.26, wz), 8)
					wh.rotation_degrees = Vector3(0, 0, 90)
					root.add_child(wh)
		"wreck":
			var body := ArtCore.box_node(Vector3(1.65, 0.56, 3.35), Color(0.32, 0.22, 0.16), Vector3(0, 0.34, 0), 0.95, 0.25)
			body.rotation.z = 0.08
			root.add_child(body)
			var cab := ArtCore.box_node(Vector3(1.42, 0.48, 1.45), Color(0.24, 0.17, 0.13), Vector3(0, 0.80, -0.25), 0.95, 0.2)
			cab.rotation.z = 0.08
			root.add_child(cab)
			root.add_child(ArtCore.box_node(Vector3(1.36, 0.34, 0.28), Color(0.14, 0.14, 0.15), Vector3(0, 0.52, 1.15), 0.9))
			for wx in [-0.80, 0.80]:
				var wh := ArtCore.cyl_node(0.24, 0.24, 0.16, Color(0.08, 0.08, 0.09), Vector3(wx, 0.22, -1.0), 8)
				wh.rotation_degrees = Vector3(0, 0, 90)
				root.add_child(wh)
		"sign":
			root.add_child(ArtCore.cyl_node(0.05, 0.04, 2.35, Color(0.36, 0.38, 0.4), Vector3(0, 1.17, 0), 6))
			var plate := ArtCore.box_node(Vector3(0.68, 0.48, 0.06), Color(0.75, 0.56, 0.14), Vector3(0, 2.15, 0.04), 0.5, 0.3)
			plate.rotation.z = 0.12
			root.add_child(plate)
		"barrier":
			root.add_child(ArtCore.box_node(Vector3(1.9, 0.56, 0.46), Color(0.55, 0.54, 0.51), Vector3(0, 0.28, 0), 0.92))
			root.add_child(ArtCore.box_node(Vector3(1.88, 0.24, 0.24), Color(0.48, 0.47, 0.45), Vector3(0, 0.66, 0), 0.92))
			root.add_child(ArtCore.box_node(Vector3(0.42, 0.12, 0.48), Color(0.85, 0.55, 0.15), Vector3(-0.5, 0.46, 0)))
			root.add_child(ArtCore.box_node(Vector3(0.42, 0.12, 0.48), Color(0.85, 0.55, 0.15), Vector3(0.5, 0.46, 0)))
		"drum":
			root.add_child(ArtCore.cyl_node(0.32, 0.32, 0.88, tint, Vector3(0, 0.44, 0), 10))
			root.add_child(ArtCore.cyl_node(0.34, 0.34, 0.08, ArtCore.shade(tint, 0.7), Vector3(0, 0.26, 0), 10))
			root.add_child(ArtCore.cyl_node(0.34, 0.34, 0.08, ArtCore.shade(tint, 0.7), Vector3(0, 0.64, 0), 10))
		"lamp":
			root.add_child(ArtCore.cyl_node(0.09, 0.06, 3.6, Color(0.28, 0.31, 0.34), Vector3(0, 1.8, 0), 6))
			root.add_child(ArtCore.box_node(Vector3(0.12, 0.1, 0.95), Color(0.28, 0.31, 0.34), Vector3(0, 3.55, 0.42), 0.5, 0.6))
			var lb := ArtCore.box_node(Vector3(0.24, 0.08, 0.32), Color(1.0, 0.86, 0.55), Vector3(0, 3.48, 0.78))
			lb.material_override = ArtCore.street_lamp_mat()
			root.add_child(lb)
	return root


static func create_resource_node(kind: String) -> Dictionary:
	var root := Node3D.new()
	var custom := ArtCore.try_load_model("props", "nodo_" + kind)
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
					var log_m := ArtCore.cyl_node(0.2, 0.18, 1.25, Color(0.45, 0.29, 0.15), Vector3(0, 0.2, lz), 8)
					log_m.rotation_degrees = Vector3(0, 12 if lz > 0 else -8, 90)
					body.add_child(log_m)
				var top_log := ArtCore.cyl_node(0.18, 0.17, 1.15, Color(0.54, 0.36, 0.19), Vector3(-0.04, 0.48, -0.02), 8)
				top_log.rotation_degrees = Vector3(0, 6, 90)
				body.add_child(top_log)
				body.add_child(ArtCore.cyl_node(0.26, 0.22, 0.45, Color(0.4, 0.25, 0.12), Vector3(0.48, 0.225, 0.35), 7))
			"piedra":
				body.add_child(ArtCore.box_node(Vector3(0.92, 0.68, 0.84), Color(0.52, 0.53, 0.51), Vector3(-0.1, 0.34, 0), 0.94, 0.0))
				var r2 := ArtCore.box_node(Vector3(0.58, 0.52, 0.54), Color(0.62, 0.63, 0.6), Vector3(0.32, 0.26, 0.22), 0.94, 0.0)
				r2.rotation.y = 0.5
				body.add_child(r2)
				var r3 := ArtCore.box_node(Vector3(0.44, 0.38, 0.46), Color(0.42, 0.43, 0.42), Vector3(-0.22, 0.72, -0.08), 0.94, 0.0)
				r3.rotation.y = -0.35
				body.add_child(r3)
			_:
				var beam := ArtCore.box_node(Vector3(1.18, 0.26, 0.32), Color(0.44, 0.34, 0.28), Vector3(0, 0.22, -0.14), 0.55, 0.7)
				beam.rotation_degrees = Vector3(6, 18, -8)
				body.add_child(beam)
				var plate := ArtCore.box_node(Vector3(0.84, 0.14, 0.66), Color(0.48, 0.56, 0.64), Vector3(0.08, 0.34, 0.12), 0.42, 0.8)
				plate.rotation_degrees = Vector3(-12, -16, 10)
				body.add_child(plate)
				var drum := ArtCore.cyl_node(0.24, 0.24, 0.68, Color(0.34, 0.42, 0.48), Vector3(-0.34, 0.32, 0.22), 8)
				drum.rotation_degrees = Vector3(14, 0, 72)
				body.add_child(drum)
	var ring := MeshInstance3D.new()
	ring.mesh = ArtCore.ring_mesh(0.62, 0.76, 20)
	ring.position = Vector3(0, 0.035, 0)
	ring.material_override = ArtCore.mat(ring_col, 1.0, 0.0, true)
	root.add_child(ring)
	return {"root": root, "body": body, "ring": ring}
