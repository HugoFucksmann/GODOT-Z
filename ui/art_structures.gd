class_name ArtStructures
extends RefCounted
## Generadores 3D de edificios POI, Base Central, piezas de construcción, obras y fantasmas de vista previa.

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


static func create_building(rect_tiles: Rect2i, lugar: String, tile_size: float, facing: int = 0) -> Dictionary:
	var f := posmod(facing, 4)
	var swapped := (f == 1 or f == 3)
	var front_tiles: int = rect_tiles.size.y if swapped else rect_tiles.size.x
	var side_tiles: int = rect_tiles.size.x if swapped else rect_tiles.size.y
	var pal: Array = LUGAR_PALETTE.get(lugar, [Color(0.5, 0.5, 0.5), Color(0.4, 0.3, 0.3)])
	var wall_col: Color = pal[0]
	var roof_col: Color = pal[1]
	var w := float(front_tiles) * tile_size
	var d := float(side_tiles) * tile_size
	var h := 2.4

	var root := Node3D.new()
	var center_t := Vector2(rect_tiles.position) + Vector2(rect_tiles.size) * 0.5
	root.position = Vector3(center_t.x * tile_size, 0.0, center_t.y * tile_size)
	root.rotation.y = Grid.rot_to_yaw(f)

	var custom := ArtCore.try_load_model("edificios", lugar, Vector2(w, d))
	if custom != null:
		root.add_child(custom)
		var roof_mats_c := _prepare_fading_mats(custom, ["Techo", "Roof"], roof_col)
		var wall_mats_c := _prepare_fading_mats(custom, ["Muros", "Walls", "Paredes", "Wall"], wall_col)
		var out_b := {
			"root": root,
			"roof_mats": roof_mats_c,
			"wall_mats": wall_mats_c,
			"roof_col": roof_col,
			"wall_col": wall_col,
			"rect": rect_tiles,
			"facing": f,
		}
		if not roof_mats_c.is_empty():
			out_b["roof_mat"] = roof_mats_c[0]["mat"]
			out_b["roof_col"] = roof_mats_c[0]["col"]
		if not wall_mats_c.is_empty():
			out_b["wall_mat"] = wall_mats_c[0]["mat"]
			out_b["wall_col"] = wall_mats_c[0]["col"]
		return out_b

	# Suelo interior oscuro
	var floor_m := ArtCore.box_node(Vector3(w - 0.1, 0.08, d - 0.1), Color(0.18, 0.16, 0.14), Vector3(0, 0.04, 0))
	root.add_child(floor_m)

	# Zócalo y cuerpo principal del edificio
	root.add_child(ArtCore.box_node(Vector3(w + 0.22, 0.26, d + 0.22), ArtCore.shade(wall_col, 0.55), Vector3(0, 0.13, 0), 0.94))
	var wall_shaded := ArtCore.shade(wall_col, 0.85)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = wall_shaded
	wall_mat.roughness = 0.85
	var body := ArtCore.box_node(Vector3(w, h, d), wall_shaded, Vector3(0, h * 0.5, 0))
	body.material_override = wall_mat
	root.add_child(body)

	# Ventanas con marco en fachadas (+Z, -Z) y laterales (+X, -X)
	var win_mat := ArtCore.mat(Color(0.08, 0.12, 0.16), 0.25, 0.3)
	var frame_col := ArtCore.shade(wall_col, 0.45)
	var nwin := maxi(front_tiles, 3)
	for k in nwin:
		var wx := -w * 0.5 + w * (k + 0.5) / nwin
		if k == nwin / 2:
			root.add_child(ArtCore.box_node(Vector3(1.06, 1.75, 0.12), frame_col, Vector3(wx, 0.88, d * 0.5 + 0.02)))
			root.add_child(ArtCore.box_node(Vector3(0.88, 1.62, 0.14), Color(0.14, 0.09, 0.06), Vector3(wx, 0.82, d * 0.5 + 0.03)))
		else:
			var wf := ArtCore.box_node(Vector3(0.82, 0.76, 0.1), frame_col, Vector3(wx, 1.38, d * 0.5 + 0.02))
			var wg := ArtCore.box_node(Vector3(0.68, 0.62, 0.12), Color(0.1, 0.14, 0.19), Vector3(wx, 1.38, d * 0.5 + 0.03))
			wg.material_override = win_mat
			root.add_child(wf)
			root.add_child(wg)
		var wb := ArtCore.box_node(Vector3(0.68, 0.62, 0.1), Color(0.09, 0.12, 0.16), Vector3(wx, 1.38, -d * 0.5 - 0.02))
		wb.material_override = win_mat
		root.add_child(wb)
	var nside := maxi(side_tiles - 1, 1)
	for ks in nside:
		var wz := -d * 0.5 + d * (ks + 0.5) / nside
		for sx in [-1.0, 1.0]:
			var ws := ArtCore.box_node(Vector3(0.1, 0.62, 0.72), Color(0.09, 0.12, 0.16), Vector3(sx * (w * 0.5 + 0.02), 1.38, wz))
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
	var trim_col := ArtCore.shade(roof_col, 0.68)
	roof_node.add_child(ArtCore.box_node(Vector3(w + 0.56, 0.14, 0.16), trim_col, Vector3(0, 0.26, d * 0.5 + 0.2)))
	roof_node.add_child(ArtCore.box_node(Vector3(w + 0.56, 0.14, 0.16), trim_col, Vector3(0, 0.26, -d * 0.5 - 0.2)))
	roof_node.add_child(ArtCore.box_node(Vector3(0.75, 0.36, 0.65), Color(0.45, 0.48, 0.52), Vector3(-w * 0.28, 0.38, -d * 0.22), 0.5, 0.4))
	roof_node.add_child(ArtCore.cyl_node(0.24, 0.24, 0.32, Color(0.36, 0.38, 0.4), Vector3(w * 0.28, 0.34, d * 0.24), 8))

	if lugar == "hospital":
		var cw := ArtCore.mat(Color.WHITE, 0.5, 0.0, false, Color(0.8, 0.2, 0.2), 0.45)
		var c1 := ArtCore.box_node(Vector3(0.5, 0.08, 1.8), Color.WHITE, Vector3(0, 0.26, 0))
		c1.material_override = cw
		var c2 := ArtCore.box_node(Vector3(1.8, 0.08, 0.5), Color.WHITE, Vector3(0, 0.26, 0))
		c2.material_override = cw
		roof_node.add_child(c1)
		roof_node.add_child(c2)
	else:
		var lbl_holder := Node3D.new()
		lbl_holder.position = Vector3(0, 0.3, 0)
		lbl_holder.rotation.y = -Grid.rot_to_yaw(f)
		var lbl := Label3D.new()
		lbl.text = lugar.replace("_", " ").capitalize()
		lbl.rotation_degrees = Vector3(-90, 0, 0)
		lbl.font_size = 44
		lbl.pixel_size = 0.018
		lbl.outline_size = 8
		lbl.modulate = Color(1, 1, 1, 0.85)
		lbl_holder.add_child(lbl)
		roof_node.add_child(lbl_holder)

	# Detalles 3D por tipo de lugar
	match lugar:
		"taller_gasolinera":
			root.add_child(ArtCore.box_node(Vector3(w * 0.72, 0.16, 1.6), Color(0.55, 0.32, 0.12), Vector3(0, 1.75, d * 0.5 + 1.05)))
			var neon := ArtCore.box_node(Vector3(w * 0.7, 0.12, 0.1), Color(1.0, 0.65, 0.2), Vector3(0, 1.85, d * 0.5 + 1.82))
			neon.material_override = ArtCore.mat(Color(1.0, 0.65, 0.2), 0.4, 0.0, false, Color(1.0, 0.55, 0.15), 1.3)
			root.add_child(neon)
			for px in [-0.7, 0.7]:
				root.add_child(ArtCore.box_node(Vector3(0.32, 0.95, 0.32), Color(0.75, 0.2, 0.16), Vector3(px, 0.48, d * 0.5 + 1.05)))
		"deposito_militar":
			var dish := ArtCore.cyl_node(0.45, 0.1, 0.22, Color(0.32, 0.36, 0.28), Vector3(w * 0.25, 0.36, -d * 0.2), 8)
			dish.rotation_degrees = Vector3(30, 25, 0)
			roof_node.add_child(dish)
			root.add_child(ArtCore.box_node(Vector3(w + 0.4, 0.45, 0.35), Color(0.46, 0.42, 0.3), Vector3(0, 0.225, d * 0.5 + 0.45)))
		"comisaria":
			var beacon := ArtCore.box_node(Vector3(0.4, 0.22, 0.4), Color(0.25, 0.55, 0.95), Vector3(0, 0.32, d * 0.35))
			beacon.material_override = ArtCore.mat(Color(0.25, 0.55, 0.95), 0.4, 0.0, false, Color(0.2, 0.5, 1.0), 1.8)
			roof_node.add_child(beacon)
		"supermercado":
			root.add_child(ArtCore.box_node(Vector3(w * 0.65, 0.12, 0.9), Color(0.25, 0.52, 0.32), Vector3(0, 1.65, d * 0.5 + 0.5)))
		"farmacia":
			var cg := ArtCore.mat(Color(0.18, 0.85, 0.42), 0.4, 0.0, false, Color(0.1, 0.6, 0.25), 1.1)
			var p1 := ArtCore.box_node(Vector3(0.4, 0.08, 1.4), Color.GREEN, Vector3(0, 0.26, 0))
			p1.material_override = cg
			var p2 := ArtCore.box_node(Vector3(1.4, 0.08, 0.4), Color.GREEN, Vector3(0, 0.26, 0))
			p2.material_override = cg
			roof_node.add_child(p1)
			roof_node.add_child(p2)
		"ferreteria":
			root.add_child(ArtCore.box_node(Vector3(w * 0.58, 0.16, 0.6), Color(0.75, 0.36, 0.14), Vector3(0, 1.8, d * 0.5 + 0.35)))
			root.add_child(ArtCore.box_node(Vector3(1.3, 0.35, 0.65), Color(0.54, 0.36, 0.18), Vector3(-w * 0.3, 0.18, d * 0.5 + 0.4)))
		"almacen":
			root.add_child(ArtCore.box_node(Vector3(w * 0.52, 1.5, 0.14), Color(0.26, 0.28, 0.3), Vector3(0, 0.85, d * 0.5 + 0.04), 0.5, 0.5))
			root.add_child(ArtCore.box_node(Vector3(w * 0.6, 0.24, 0.9), Color(0.32, 0.32, 0.34), Vector3(0, 0.12, d * 0.5 + 0.45)))

	# Mobiliario interior visible al entrar (cuando techo/muros se vuelven translúcidos)
	var iw := maxf(w - 1.2, 1.2)
	var id := maxf(d - 1.2, 1.2)
	match lugar:
		"casa":
			root.add_child(ArtCore.box_node(Vector3(1.15, 0.46, 0.72), Color(0.42, 0.28, 0.18), Vector3(-iw * 0.36, 0.23, -id * 0.32)))
			root.add_child(ArtCore.box_node(Vector3(0.95, 0.36, 1.45), Color(0.32, 0.44, 0.52), Vector3(iw * 0.36, 0.18, -id * 0.28)))
		"supermercado":
			root.add_child(ArtCore.box_node(Vector3(0.55, 1.05, id * 0.62), Color(0.36, 0.42, 0.38), Vector3(-iw * 0.32, 0.52, 0)))
			root.add_child(ArtCore.box_node(Vector3(0.55, 1.05, id * 0.62), Color(0.36, 0.42, 0.38), Vector3(iw * 0.32, 0.52, 0)))
		"hospital", "farmacia":
			root.add_child(ArtCore.box_node(Vector3(0.82, 0.48, 1.55), Color(0.84, 0.86, 0.88), Vector3(-iw * 0.34, 0.24, -id * 0.18)))
			root.add_child(ArtCore.box_node(Vector3(1.25, 0.78, 0.55), Color(0.76, 0.78, 0.80), Vector3(iw * 0.28, 0.39, -id * 0.35)))
		"comisaria":
			root.add_child(ArtCore.box_node(Vector3(1.5, 0.78, 0.52), Color(0.24, 0.30, 0.42), Vector3(0, 0.39, -id * 0.36)))
			root.add_child(ArtCore.box_node(Vector3(0.55, 1.35, 0.55), Color(0.20, 0.24, 0.30), Vector3(-iw * 0.38, 0.68, -id * 0.28), 0.4, 0.6))
		"deposito_militar":
			root.add_child(ArtCore.box_node(Vector3(0.62, 1.38, 1.4), Color(0.24, 0.30, 0.21), Vector3(-iw * 0.36, 0.69, -id * 0.15), 0.45, 0.5))
			root.add_child(ArtCore.box_node(Vector3(0.62, 1.38, 1.4), Color(0.24, 0.30, 0.21), Vector3(iw * 0.36, 0.69, -id * 0.15), 0.45, 0.5))
		_:
			root.add_child(ArtCore.box_node(Vector3(1.35, 0.68, 0.62), Color(0.38, 0.32, 0.24), Vector3(-iw * 0.32, 0.34, -id * 0.34)))
			root.add_child(ArtCore.box_node(Vector3(0.75, 0.75, 0.75), Color(0.45, 0.36, 0.22), Vector3(iw * 0.35, 0.38, -id * 0.30)))

	root.add_child(roof_node)
	return {
		"root": root,
		"roof_mat": roof_mat,
		"roof_col": roof_col,
		"roof_mats": [{"mat": roof_mat, "col": roof_col}],
		"wall_mat": wall_mat,
		"wall_col": wall_shaded,
		"wall_mats": [{"mat": wall_mat, "col": wall_shaded}],
		"rect": rect_tiles,
		"facing": f,
	}


static func _prepare_fading_mats(custom: Node, names: Array, fallback_col: Color) -> Array:
	var target := ArtCore.find_named_node(custom, names)
	if target == null:
		return []
	var meshes: Array[MeshInstance3D] = []
	ArtCore.collect_meshes_under(target, meshes)
	if meshes.is_empty():
		return []
	var out: Array = []
	var cloned := {}
	for mi in meshes:
		if mi.material_override != null:
			var dup := _clone_fade_mat(mi.material_override, fallback_col, cloned, out)
			mi.material_override = dup
		elif mi.mesh != null and mi.mesh.get_surface_count() > 0:
			for s_i in mi.mesh.get_surface_count():
				var src_mat := mi.get_active_material(s_i)
				var dup := _clone_fade_mat(src_mat, fallback_col, cloned, out)
				mi.set_surface_override_material(s_i, dup)
		else:
			var m := StandardMaterial3D.new()
			m.albedo_color = fallback_col
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mi.material_override = m
			out.append({"mat": m, "col": fallback_col})
	return out


static func _clone_fade_mat(src: Material, fallback_col: Color, cloned: Dictionary, out: Array) -> BaseMaterial3D:
	if src != null and cloned.has(src):
		return cloned[src]
	var m: BaseMaterial3D = null
	if src is BaseMaterial3D:
		m = (src as BaseMaterial3D).duplicate() as BaseMaterial3D
	else:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = fallback_col
		m = sm
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if src != null:
		cloned[src] = m
	out.append({"mat": m, "col": m.albedo_color})
	return m


static func create_central(tile_size: float) -> Dictionary:
	var root := Node3D.new()
	var custom := ArtCore.try_load_model("piezas", "central")
	if custom != null:
		root.add_child(custom)
		var hp_c := ArtCore.make_hp_bar(3.4, 3.85)
		root.add_child(hp_c["root"])
		var out_c := {"root": root, "hp": hp_c}
		var flg := ArtCore.find_named_node(custom, ["Flag", "Bandera"])
		if flg != null:
			out_c["flag"] = flg
		return out_c
	# Plataforma de madera
	root.add_child(ArtCore.box_node(Vector3(tile_size * 2.1, 0.16, tile_size * 1.9), Color(0.3, 0.24, 0.17), Vector3(0, 0.08, 0)))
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
	ArtCore.quad(st, p_fl, p_bl, p_tb, p_tf, col)
	ArtCore.quad(st, p_fr, p_tf, p_tb, p_br, ArtCore.shade(col, 0.8))
	ArtCore.tri(st, p_fl, p_tf, p_fr, ArtCore.shade(col, 0.65))
	ArtCore.tri(st, p_br, p_tb, p_bl, ArtCore.shade(col, 0.65))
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
	root.add_child(ArtCore.box_node(Vector3(0.8, 1.15, 0.1), Color(0.08, 0.06, 0.05), Vector3(0, 0.72, d * 0.94)))
	# Mástil y bandera roja
	root.add_child(ArtCore.cyl_node(0.06, 0.05, 1.6, Color(0.3, 0.22, 0.14), Vector3(0, h + 0.65, 0), 6))
	var flag := ArtCore.box_node(Vector3(0.95, 0.45, 0.06), Color(0.82, 0.2, 0.15), Vector3(0.48, h + 1.18, 0))
	root.add_child(flag)
	# Fogata + luz cálida
	var fire_pos := Vector3(-tile_size * 1.25, 0.0, tile_size * 0.55)
	var log1 := ArtCore.box_node(Vector3(0.85, 0.14, 0.14), Color(0.28, 0.18, 0.1), fire_pos + Vector3(0, 0.08, 0))
	log1.rotation.y = 0.6
	var log2 := ArtCore.box_node(Vector3(0.85, 0.14, 0.14), Color(0.24, 0.15, 0.08), fire_pos + Vector3(0, 0.08, 0))
	log2.rotation.y = -0.6
	root.add_child(log1)
	root.add_child(log2)
	var flame1 := ArtCore.cyl_node(0.28, 0.01, 0.7, Color(1.0, 0.5, 0.1), fire_pos + Vector3(0, 0.4, 0), 6)
	flame1.material_override = ArtCore.mat(Color(1.0, 0.5, 0.1), 0.5, 0.0, false, Color(1.0, 0.45, 0.08), 2.2)
	var flame2 := ArtCore.cyl_node(0.16, 0.01, 0.48, Color(1.0, 0.88, 0.35), fire_pos + Vector3(0, 0.32, 0), 6)
	flame2.material_override = ArtCore.mat(Color(1.0, 0.88, 0.35), 0.5, 0.0, false, Color(1.0, 0.82, 0.25), 2.8)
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
	embers.material_override = ArtCore.mat(Color(1.0, 0.68, 0.22), 0.4, 0.0, false, Color(1.0, 0.52, 0.12), 2.5)
	root.add_child(embers)

	var hp := ArtCore.make_hp_bar(3.4, 3.85)
	root.add_child(hp["root"])
	return {"root": root, "flag": flag, "flame1": flame1, "flame2": flame2, "light": light, "hp": hp, "fire_pos": fire_pos}


static func create_piece(id: String, tile_size: float) -> Dictionary:
	var root := Node3D.new()
	var info := {"root": root, "id": id}
	var custom := ArtCore.try_load_model("piezas", id)
	if custom != null:
		root.add_child(custom)
		if id in ["torreta", "torreta_pesada"]:
			var hnode := ArtCore.find_named_node(custom, ["Head", "Torreta", "Cabezal"])
			if hnode != null:
				info["head"] = hnode
		elif id == "trampa_cuchillas":
			var rnode := ArtCore.find_named_node(custom, ["Rotor", "Blades", "Cuchillas"])
			if rnode != null:
				info["rotor"] = rnode
		elif id == "puesto":
			var fnode := ArtCore.find_named_node(custom, ["Flag", "Bandera"])
			if fnode != null:
				info["flag"] = fnode
		elif id == "foco":
			var pool_c := MeshInstance3D.new()
			pool_c.mesh = ArtCore.ring_mesh(0.2, tile_size * 3.8, 32)
			pool_c.position = Vector3(0, 0.03, 0)
			pool_c.material_override = ArtCore.mat(Color(1.0, 0.92, 0.65, 0.08), 1.0, 0.0, true)
			root.add_child(pool_c)
			var fl := OmniLight3D.new()
			fl.position = Vector3(0, 3.1, 0)
			fl.light_color = Color(1.0, 0.92, 0.72)
			fl.light_energy = 3.2
			fl.omni_range = 18.0
			root.add_child(fl)
			info["floodlight"] = fl
			info["pool"] = pool_c
		elif id in ["torre_vigia", "torre_vigia_piedra"]:
			var op_hc := ArtCore.find_named_node(custom, ["OpHead", "Operator", "Operador"])
			if op_hc != null:
				op_hc.visible = false
				info["op_head"] = op_hc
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
		if id in ["torreta", "torreta_pesada", "torre_vigia", "torre_vigia_piedra"]:
			var aw_y := 4.05 if id == "torre_vigia_piedra" else (3.75 if id == "torre_vigia" else 2.05)
			var aw := _make_ammo_warn_label(aw_y)
			root.add_child(aw)
			info["ammo_warn"] = aw
		var dmg_c := _make_dmg_marks(tile_size)
		root.add_child(dmg_c)
		info["dmg_marks"] = dmg_c
		var bar_yc := 4.55 if id == "torre_vigia_piedra" else (4.3 if id == "torre_vigia" else (3.3 if id in ["puesto", "foco"] else 2.35))
		var hp_c := ArtCore.make_hp_bar(tile_size * 0.85, bar_yc)
		hp_c["root"].visible = false
		root.add_child(hp_c["root"])
		info["hp"] = hp_c
		var up_c := ArtCore.make_hp_bar(tile_size * 0.85, bar_yc + 0.22)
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
					root.add_child(ArtCore.box_node(Vector3(0.14, 1.85, 0.14), fc, Vector3(sx, 0.925, sz)))
			for hy in [0.08, 1.80]:
				root.add_child(ArtCore.box_node(Vector3(s * 0.92, 0.12, 0.12), fc, Vector3(0, hy, off)))
				root.add_child(ArtCore.box_node(Vector3(s * 0.92, 0.12, 0.12), fc, Vector3(0, hy, -off)))
				root.add_child(ArtCore.box_node(Vector3(0.12, 0.12, s * 0.92), fc, Vector3(off, hy, 0)))
				root.add_child(ArtCore.box_node(Vector3(0.12, 0.12, s * 0.92), fc, Vector3(-off, hy, 0)))
			for sz in [-off, off]:
				var d1 := ArtCore.box_node(Vector3(s * 1.12, 0.10, 0.08), fc_d, Vector3(0, 0.94, sz))
				d1.rotation.z = 0.78
				root.add_child(d1)
				var d2 := ArtCore.box_node(Vector3(s * 1.12, 0.10, 0.08), fc_d, Vector3(0, 0.94, sz))
				d2.rotation.z = -0.78
				root.add_child(d2)
		"muro_madera":
			var n := 4
			var w := s * 0.92 / n
			for k in n:
				var x := -s * 0.46 + (k + 0.5) * w
				var h := 1.85 + (0.2 if k % 2 == 0 else 0.0)
				root.add_child(ArtCore.cyl_node(w * 0.46, w * 0.38, h, Color(0.48, 0.31, 0.16), Vector3(x, h * 0.5, 0), 6))
			root.add_child(ArtCore.box_node(Vector3(s * 0.94, 0.18, 0.36), Color(0.28, 0.18, 0.09), Vector3(0, 0.9, 0)))
		"muro_piedra":
			root.add_child(ArtCore.box_node(Vector3(s * 0.96, 1.95, s * 0.42), Color(0.5, 0.5, 0.47), Vector3(0, 0.975, 0), 0.92, 0.0))
			for row in [0.42, 1.05, 1.62]:
				root.add_child(ArtCore.box_node(Vector3(s * 0.98, 0.09, s * 0.44), Color(0.36, 0.36, 0.34), Vector3(0, row, 0), 0.95, 0.0))
			root.add_child(ArtCore.box_node(Vector3(s * 0.32, 0.2, s * 0.48), Color(0.58, 0.58, 0.55), Vector3(-0.34, 2.02, 0)))
			root.add_child(ArtCore.box_node(Vector3(s * 0.32, 0.2, s * 0.48), Color(0.58, 0.58, 0.55), Vector3(0.34, 2.02, 0)))
		"muro_metal":
			root.add_child(ArtCore.box_node(Vector3(s * 0.95, 2.05, s * 0.38), Color(0.54, 0.59, 0.65), Vector3(0, 1.025, 0), 0.45, 0.65))
			root.add_child(ArtCore.box_node(Vector3(s * 0.98, 0.16, s * 0.45), Color(0.4, 0.44, 0.5), Vector3(0, 2.02, 0), 0.4, 0.7))
		"barricada":
			for ang in [-0.65, 0.65]:
				var beam := ArtCore.box_node(Vector3(s * 0.95, 0.22, 0.22), Color(0.52, 0.36, 0.18), Vector3(0, 0.45, 0))
				beam.rotation.z = ang
				root.add_child(beam)
			root.add_child(ArtCore.box_node(Vector3(s * 0.96, 0.22, 0.26), Color(0.44, 0.3, 0.15), Vector3(0, 0.45, 0)))
		"barricada_piedra":
			root.add_child(ArtCore.box_node(Vector3(s * 0.92, 0.42, s * 0.52), Color(0.54, 0.52, 0.48), Vector3(0, 0.21, 0), 0.94, 0.0))
			root.add_child(ArtCore.box_node(Vector3(s * 0.88, 0.34, s * 0.34), Color(0.46, 0.44, 0.4), Vector3(0, 0.59, 0), 0.94, 0.0))
			for bx in [-0.52, 0.0, 0.52]:
				root.add_child(ArtCore.box_node(Vector3(0.42, 0.22, 0.38), Color(0.6, 0.55, 0.42), Vector3(bx, 0.85, 0)))
		"barricada_metal":
			root.add_child(ArtCore.box_node(Vector3(s * 0.94, 0.24, s * 0.46), Color(0.32, 0.36, 0.42), Vector3(0, 0.12, 0), 0.45, 0.7))
			for bx in [-0.45, 0.45]:
				for ang in [-0.65, 0.65]:
					var bar := ArtCore.box_node(Vector3(0.16, 1.05, 0.16), Color(0.56, 0.62, 0.68), Vector3(bx, 0.54, 0), 0.38, 0.75)
					bar.rotation.x = ang
					root.add_child(bar)
			root.add_child(ArtCore.box_node(Vector3(s * 0.94, 0.18, 0.2), Color(0.45, 0.5, 0.56), Vector3(0, 0.58, 0), 0.4, 0.75))
		"puerta_madera":
			root.add_child(ArtCore.box_node(Vector3(0.24, 2.0, 0.32), Color(0.24, 0.15, 0.08), Vector3(-s * 0.4, 1.0, 0)))
			root.add_child(ArtCore.box_node(Vector3(0.24, 2.0, 0.32), Color(0.24, 0.15, 0.08), Vector3(s * 0.4, 1.0, 0)))
			root.add_child(ArtCore.box_node(Vector3(s * 0.92, 0.24, 0.34), Color(0.24, 0.15, 0.08), Vector3(0, 1.95, 0)))
			root.add_child(ArtCore.box_node(Vector3(s * 0.68, 1.75, 0.14), Color(0.45, 0.62, 0.36), Vector3(0, 0.9, 0)))
			root.add_child(ArtCore.box_node(Vector3(0.1, 0.1, 0.22), Color(0.85, 0.75, 0.3), Vector3(0.22, 0.9, 0), 0.3, 0.8))
		"puerta_piedra":
			root.add_child(ArtCore.box_node(Vector3(0.26, 2.04, 0.36), Color(0.46, 0.46, 0.44), Vector3(-s * 0.4, 1.02, 0), 0.92, 0.0))
			root.add_child(ArtCore.box_node(Vector3(0.26, 2.04, 0.36), Color(0.46, 0.46, 0.44), Vector3(s * 0.4, 1.02, 0), 0.92, 0.0))
			root.add_child(ArtCore.box_node(Vector3(s * 0.94, 0.26, 0.38), Color(0.46, 0.46, 0.44), Vector3(0, 1.96, 0), 0.92, 0.0))
			root.add_child(ArtCore.box_node(Vector3(s * 0.68, 1.78, 0.18), Color(0.38, 0.27, 0.16), Vector3(0, 0.91, 0)))
			for by in [0.5, 1.35]:
				root.add_child(ArtCore.box_node(Vector3(s * 0.64, 0.12, 0.22), Color(0.26, 0.29, 0.33), Vector3(0, by, 0), 0.4, 0.7))
		"puerta_metal":
			root.add_child(ArtCore.box_node(Vector3(0.26, 2.08, 0.38), Color(0.28, 0.32, 0.38), Vector3(-s * 0.4, 1.04, 0), 0.4, 0.75))
			root.add_child(ArtCore.box_node(Vector3(0.26, 2.08, 0.38), Color(0.28, 0.32, 0.38), Vector3(s * 0.4, 1.04, 0), 0.4, 0.75))
			root.add_child(ArtCore.box_node(Vector3(s * 0.94, 0.26, 0.4), Color(0.28, 0.32, 0.38), Vector3(0, 1.98, 0), 0.4, 0.75))
			root.add_child(ArtCore.box_node(Vector3(s * 0.68, 1.8, 0.2), Color(0.45, 0.54, 0.64), Vector3(0, 0.92, 0), 0.35, 0.8))
			root.add_child(ArtCore.box_node(Vector3(s * 0.58, 0.14, 0.26), Color(0.85, 0.65, 0.2), Vector3(0, 0.95, 0), 0.3, 0.85))
		"trampa_pinchos":
			root.add_child(ArtCore.box_node(Vector3(s * 0.85, 0.08, s * 0.85), Color(0.28, 0.2, 0.13), Vector3(0, 0.04, 0)))
			for sx in [-0.5, 0.0, 0.5]:
				for sz in [-0.5, 0.5]:
					root.add_child(ArtCore.cyl_node(0.11, 0.01, 0.55, Color(0.72, 0.74, 0.78), Vector3(sx, 0.32, sz), 5))
		"trampa_metal":
			root.add_child(ArtCore.box_node(Vector3(s * 0.88, 0.1, s * 0.88), Color(0.24, 0.27, 0.32), Vector3(0, 0.05, 0), 0.4, 0.8))
			for sx in [-0.55, 0.0, 0.55]:
				for sz in [-0.55, 0.0, 0.55]:
					var sp := ArtCore.cyl_node(0.1, 0.01, 0.72, Color(0.74, 0.78, 0.84), Vector3(sx, 0.4, sz), 5)
					sp.material_override = ArtCore.mat(Color(0.74, 0.78, 0.84), 0.3, 0.85)
					root.add_child(sp)
		"trampa_cuchillas":
			root.add_child(ArtCore.box_node(Vector3(s * 0.88, 0.12, s * 0.88), Color(0.22, 0.24, 0.28), Vector3(0, 0.06, 0), 0.4, 0.8))
			root.add_child(ArtCore.cyl_node(0.32, 0.26, 0.32, Color(0.72, 0.22, 0.18), Vector3(0, 0.24, 0), 10))
			var rotor := Node3D.new()
			rotor.position = Vector3(0, 0.36, 0)
			for rot_a in [0.0, PI * 0.5]:
				var blade := ArtCore.box_node(Vector3(s * 0.9, 0.06, 0.16), Color(0.82, 0.86, 0.9), Vector3.ZERO, 0.25, 0.92)
				blade.rotation.y = rot_a
				rotor.add_child(blade)
			root.add_child(rotor)
			info["rotor"] = rotor
		"alambre_puas":
			for sx in [-0.62, 0.62]:
				for sz in [-0.62, 0.62]:
					root.add_child(ArtCore.cyl_node(0.06, 0.05, 0.65, Color(0.36, 0.24, 0.14), Vector3(sx, 0.32, sz), 6))
			for cz in [-0.35, 0.0, 0.35]:
				var wbar := ArtCore.cyl_node(0.18, 0.18, s * 0.82, Color(0.56, 0.6, 0.64), Vector3(0, 0.28, cz), 8)
				wbar.rotation_degrees = Vector3(0, 0, 90)
				wbar.material_override = ArtCore.mat(Color(0.56, 0.6, 0.64), 0.45, 0.7)
				root.add_child(wbar)
		"alambre_reforzado":
			for sx in [-0.64, 0.64]:
				for sz in [-0.64, 0.64]:
					root.add_child(ArtCore.cyl_node(0.07, 0.05, 0.82, Color(0.24, 0.28, 0.34), Vector3(sx, 0.41, sz), 6))
			for cz in [-0.42, 0.0, 0.42]:
				var w2 := ArtCore.cyl_node(0.24, 0.24, s * 0.88, Color(0.66, 0.72, 0.78), Vector3(0, 0.34, cz), 10)
				w2.rotation_degrees = Vector3(0, 0, 90)
				w2.material_override = ArtCore.mat(Color(0.66, 0.72, 0.78), 0.32, 0.85)
				root.add_child(w2)
			var top_w := ArtCore.cyl_node(0.22, 0.22, s * 0.84, Color(0.72, 0.77, 0.82), Vector3(0, 0.62, 0), 10)
			top_w.rotation_degrees = Vector3(0, 0, 90)
			top_w.material_override = ArtCore.mat(Color(0.72, 0.77, 0.82), 0.32, 0.85)
			root.add_child(top_w)
		"torre_vigia":
			var wood := Color(0.42, 0.28, 0.14)
			for sx in [-0.6, 0.6]:
				for sz in [-0.6, 0.6]:
					root.add_child(ArtCore.cyl_node(0.1, 0.08, 2.5, wood, Vector3(sx, 1.25, sz), 6))
			root.add_child(ArtCore.box_node(Vector3(s * 0.92, 0.16, s * 0.92), ArtCore.shade(wood, 1.15), Vector3(0, 2.5, 0)))
			root.add_child(ArtCore.box_node(Vector3(s * 0.9, 0.55, 0.1), ArtCore.shade(wood, 0.9), Vector3(0, 2.85, s * 0.42)))
			root.add_child(ArtCore.box_node(Vector3(s * 0.9, 0.55, 0.1), ArtCore.shade(wood, 0.9), Vector3(0, 2.85, -s * 0.42)))
			root.add_child(ArtCore.box_node(Vector3(0.1, 0.55, s * 0.9), ArtCore.shade(wood, 0.9), Vector3(s * 0.42, 2.85, 0)))
			root.add_child(ArtCore.box_node(Vector3(0.1, 0.55, s * 0.9), ArtCore.shade(wood, 0.9), Vector3(-s * 0.42, 2.85, 0)))
			root.add_child(ArtCore.cyl_node(1.25, 0.05, 0.95, Color(0.45, 0.22, 0.18), Vector3(0, 3.65, 0), 4))
			var op_head := ArtCore.box_node(Vector3(0.32, 0.42, 0.32), Color(0.8, 0.62, 0.5), Vector3(0, 2.95, 0))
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
			var aw_v := _make_ammo_warn_label(3.75)
			root.add_child(aw_v)
			info["ammo_warn"] = aw_v
		"torre_vigia_piedra":
			var stone := Color(0.52, 0.52, 0.49)
			var dark_s := Color(0.36, 0.37, 0.35)
			root.add_child(ArtCore.box_node(Vector3(s * 0.92, 0.25, s * 0.92), dark_s, Vector3(0, 0.125, 0), 0.94, 0.0))
			for sx in [-0.62, 0.62]:
				for sz in [-0.62, 0.62]:
					root.add_child(ArtCore.box_node(Vector3(0.28, 2.6, 0.28), stone, Vector3(sx, 1.4, sz), 0.92, 0.0))
			root.add_child(ArtCore.box_node(Vector3(s * 0.95, 0.2, s * 0.95), dark_s, Vector3(0, 2.7, 0), 0.9, 0.0))
			for side in [Vector3(0, 3.05, s * 0.43), Vector3(0, 3.05, -s * 0.43)]:
				root.add_child(ArtCore.box_node(Vector3(s * 0.92, 0.62, 0.14), stone, side, 0.9, 0.0))
			for side2 in [Vector3(s * 0.43, 3.05, 0), Vector3(-s * 0.43, 3.05, 0)]:
				root.add_child(ArtCore.box_node(Vector3(0.14, 0.62, s * 0.92), stone, side2, 0.9, 0.0))
			root.add_child(ArtCore.box_node(Vector3(s * 0.98, 0.18, s * 0.98), Color(0.34, 0.4, 0.46), Vector3(0, 3.92, 0), 0.5, 0.5))
			var op_head_s := ArtCore.box_node(Vector3(0.32, 0.42, 0.32), Color(0.8, 0.62, 0.5), Vector3(0, 3.15, 0))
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
			var aw_s := _make_ammo_warn_label(4.05)
			root.add_child(aw_s)
			info["ammo_warn"] = aw_s
		"torreta":
			var m := Color(0.35, 0.55, 0.58)
			root.add_child(ArtCore.cyl_node(0.65, 0.55, 0.65, ArtCore.shade(m, 0.7), Vector3(0, 0.325, 0), 8))
			var head := Node3D.new()
			head.position = Vector3(0, 0.85, 0)
			head.add_child(ArtCore.box_node(Vector3(0.65, 0.42, 0.72), m, Vector3.ZERO, 0.4, 0.5))
			head.add_child(ArtCore.cyl_node(0.08, 0.07, 1.05, Color(0.16, 0.18, 0.22), Vector3(0, 0.04, 0.62), 6))
			head.get_child(1).rotation_degrees = Vector3(90, 0, 0)
			root.add_child(head)
			info["head"] = head
			var aw_t := _make_ammo_warn_label(2.05)
			root.add_child(aw_t)
			info["ammo_warn"] = aw_t
		"torreta_pesada":
			var m2 := Color(0.26, 0.42, 0.52)
			root.add_child(ArtCore.cyl_node(0.8, 0.68, 0.72, Color(0.24, 0.27, 0.32), Vector3(0, 0.36, 0), 8))
			root.add_child(ArtCore.box_node(Vector3(s * 0.82, 0.16, s * 0.82), Color(0.32, 0.36, 0.42), Vector3(0, 0.08, 0), 0.45, 0.7))
			var head2 := Node3D.new()
			head2.position = Vector3(0, 0.96, 0)
			head2.add_child(ArtCore.box_node(Vector3(0.86, 0.48, 0.9), m2, Vector3.ZERO, 0.38, 0.7))
			head2.add_child(ArtCore.box_node(Vector3(0.95, 0.18, 0.35), Color(0.75, 0.62, 0.22), Vector3(0, 0.12, -0.25), 0.4, 0.6))
			for bx in [-0.2, 0.2]:
				var bar2 := ArtCore.cyl_node(0.085, 0.075, 1.25, Color(0.14, 0.16, 0.2), Vector3(bx, 0.04, 0.72), 6)
				bar2.rotation_degrees = Vector3(90, 0, 0)
				head2.add_child(bar2)
			root.add_child(head2)
			info["head"] = head2
			var aw_tp := _make_ammo_warn_label(2.05)
			root.add_child(aw_tp)
			info["ammo_warn"] = aw_tp
		"huerto":
			root.add_child(ArtCore.box_node(Vector3(s * 0.9, 0.18, s * 0.9), Color(0.3, 0.2, 0.12), Vector3(0, 0.09, 0)))
			var crops: Array = []
			for rz in [-0.5, 0.0, 0.5]:
				for cx in [-0.55, -0.18, 0.18, 0.55]:
					var cr := ArtCore.cyl_node(0.12, 0.03, 0.38, Color(0.35, 0.75, 0.25), Vector3(cx, 0.35, rz), 5)
					root.add_child(cr)
					crops.append(cr)
			info["crops"] = crops
		"pozo":
			root.add_child(ArtCore.cyl_node(0.72, 0.72, 0.65, Color(0.5, 0.5, 0.48), Vector3(0, 0.325, 0), 12))
			root.add_child(ArtCore.cyl_node(0.5, 0.5, 0.68, Color(0.1, 0.2, 0.36), Vector3(0, 0.33, 0), 10))
			root.add_child(ArtCore.cyl_node(0.07, 0.07, 1.35, Color(0.35, 0.24, 0.13), Vector3(-0.62, 0.95, 0), 6))
			root.add_child(ArtCore.cyl_node(0.07, 0.07, 1.35, Color(0.35, 0.24, 0.13), Vector3(0.62, 0.95, 0), 6))
			root.add_child(ArtCore.cyl_node(1.05, 0.05, 0.65, Color(0.45, 0.25, 0.18), Vector3(0, 1.85, 0), 4))
		"puesto":
			root.add_child(ArtCore.box_node(Vector3(s * 1.1, 1.4, s * 1.1), Color(0.42, 0.28, 0.15), Vector3(0, 0.7, 0)))
			root.add_child(ArtCore.cyl_node(1.25, 0.05, 0.8, Color(0.24, 0.38, 0.54), Vector3(0, 1.8, 0), 4))
			root.add_child(ArtCore.box_node(Vector3(0.6, 1.05, 0.1), Color(0.14, 0.1, 0.07), Vector3(0, 0.52, s * 0.56)))
			root.add_child(ArtCore.cyl_node(0.05, 0.04, 1.35, Color(0.3, 0.22, 0.14), Vector3(0, 2.45, 0), 6))
			var flag := ArtCore.box_node(Vector3(0.8, 0.38, 0.05), Color(0.25, 0.55, 0.9), Vector3(0.4, 2.88, 0))
			root.add_child(flag)
			info["flag"] = flag
		"foco":
			root.add_child(ArtCore.box_node(Vector3(s * 0.55, 0.22, s * 0.55), Color(0.28, 0.3, 0.34), Vector3(0, 0.11, 0), 0.5, 0.6))
			root.add_child(ArtCore.cyl_node(0.08, 0.06, 2.8, Color(0.36, 0.4, 0.44), Vector3(0, 1.5, 0), 8))
			root.add_child(ArtCore.box_node(Vector3(0.55, 0.28, 0.36), Color(0.2, 0.22, 0.26), Vector3(0, 2.95, 0), 0.4, 0.7))
			var bulb := ArtCore.box_node(Vector3(0.42, 0.14, 0.28), Color(1.0, 0.95, 0.75), Vector3(0, 2.84, 0))
			bulb.material_override = ArtCore.mat(Color(1.0, 0.95, 0.75), 0.3, 0.0, false, Color(1.0, 0.9, 0.65), 2.8)
			root.add_child(bulb)
			var pool := MeshInstance3D.new()
			pool.mesh = ArtCore.ring_mesh(0.2, s * 3.8, 32)
			pool.position = Vector3(0, 0.03, 0)
			pool.material_override = ArtCore.mat(Color(1.0, 0.92, 0.65, 0.08), 1.0, 0.0, true)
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
			root.add_child(ArtCore.box_node(Vector3(s * 0.86, 0.22, s * 0.86), Color(0.36, 0.35, 0.33), Vector3(0, 0.11, 0), 0.94, 0.0))
			root.add_child(ArtCore.box_node(Vector3(s * 0.66, 0.96, s * 0.62), Color(0.46, 0.42, 0.38), Vector3(-0.08, 0.68, -0.08), 0.92, 0.0))
			root.add_child(ArtCore.cyl_node(0.32, 0.22, 1.05, Color(0.38, 0.34, 0.32), Vector3(-0.14, 1.62, -0.14), 8))
			var ember := ArtCore.box_node(Vector3(0.42, 0.34, 0.26), Color(1.0, 0.46, 0.12), Vector3(0.06, 0.44, 0.22))
			ember.material_override = ArtCore.mat(Color(1.0, 0.46, 0.12), 0.5, 0.0, false, Color(1.0, 0.38, 0.08), 2.4)
			root.add_child(ember)
			root.add_child(ArtCore.box_node(Vector3(0.38, 0.34, 0.24), Color(0.22, 0.25, 0.28), Vector3(0.42, 0.39, 0.34), 0.4, 0.8))
			var flight := OmniLight3D.new()
			flight.position = Vector3(0.15, 0.85, 0.35)
			flight.light_color = Color(1.0, 0.55, 0.2)
			flight.light_energy = 1.6
			flight.omni_range = 7.5
			root.add_child(flight)
		"mesa_municion":
			root.add_child(ArtCore.box_node(Vector3(s * 0.88, 0.16, s * 0.62), Color(0.32, 0.35, 0.38), Vector3(0, 0.76, 0), 0.5, 0.6))
			for lx in [-s * 0.36, s * 0.36]:
				for lz in [-s * 0.22, s * 0.22]:
					root.add_child(ArtCore.box_node(Vector3(0.12, 0.72, 0.12), Color(0.24, 0.26, 0.28), Vector3(lx, 0.36, lz), 0.5, 0.6))
			root.add_child(ArtCore.box_node(Vector3(0.42, 0.26, 0.32), Color(0.25, 0.38, 0.22), Vector3(-0.35, 0.97, 0.05)))
			root.add_child(ArtCore.box_node(Vector3(0.28, 0.32, 0.22), Color(0.75, 0.28, 0.2), Vector3(0.32, 1.0, -0.05), 0.4, 0.7))
			root.add_child(ArtCore.box_node(Vector3(0.26, 0.08, 0.22), Color(0.85, 0.72, 0.25), Vector3(0.04, 0.88, 0.14), 0.3, 0.85))
		_:
			root.add_child(ArtCore.box_node(Vector3(s * 0.85, 1.0, s * 0.85), Color.WHITE, Vector3(0, 0.5, 0)))

	var dmg_marks := _make_dmg_marks(s)
	root.add_child(dmg_marks)
	info["dmg_marks"] = dmg_marks

	var bar_y := 4.55 if id == "torre_vigia_piedra" else (4.3 if id == "torre_vigia" else (3.3 if id in ["puesto", "foco"] else 2.35))
	var hp := ArtCore.make_hp_bar(s * 0.85, bar_y)
	hp["root"].visible = false
	root.add_child(hp["root"])
	info["hp"] = hp
	var up_bar := ArtCore.make_hp_bar(s * 0.85, bar_y + 0.22)
	up_bar["mat"].albedo_color = Color(0.45, 0.9, 1.0)
	up_bar["root"].visible = false
	root.add_child(up_bar["root"])
	info["up"] = up_bar
	return info


static func _make_dmg_marks(s: float) -> Node3D:
	var dmg_marks := Node3D.new()
	dmg_marks.visible = false
	var crack_mat := ArtCore.mat(Color(0.08, 0.06, 0.05, 0.92), 0.95)
	for sz_z in [-s * 0.25, s * 0.25]:
		var cr := ArtCore.box_node(Vector3(s * 0.76, 0.09, 0.06), Color(0.08, 0.06, 0.05), Vector3(0, 0.95, sz_z))
		cr.rotation.z = 0.55 if sz_z > 0 else -0.55
		cr.material_override = crack_mat
		dmg_marks.add_child(cr)
	return dmg_marks


static func _make_ammo_warn_label(y: float) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = "! SIN BALAS"
	lbl.position = Vector3(0, y, 0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 44
	lbl.pixel_size = 0.015
	lbl.modulate = Color(1.0, 0.34, 0.25)
	lbl.outline_size = 8
	lbl.visible = false
	return lbl


static func _apply_ghost_mat(node: Node, gmat: StandardMaterial3D) -> void:
	for ch in node.get_children():
		if ch is MeshInstance3D:
			ch.material_override = gmat
		elif ch is Label3D or ch is Light3D or ch is CPUParticles3D:
			ch.visible = false
		_apply_ghost_mat(ch, gmat)


static func create_preview_ghost(id: String, tile_size: float) -> Dictionary:
	var info := create_piece(id, tile_size)
	var dir_arrow := MeshInstance3D.new()
	dir_arrow.name = "DirArrow"
	var ast := SurfaceTool.new()
	ast.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArtCore.tri(ast, Vector3(0.0, 0.07, tile_size * 0.66), Vector3(tile_size * 0.16, 0.07, tile_size * 0.44), Vector3(-tile_size * 0.16, 0.07, tile_size * 0.44), Color.WHITE)
	ast.generate_normals()
	dir_arrow.mesh = ast.commit()
	(info["root"] as Node3D).add_child(dir_arrow)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.3, 1.0, 0.45, 0.42)
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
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

	var bar := ArtCore.make_hp_bar(tile_size * 0.8, 1.35)
	bar["mat"].albedo_color = Color(1.0, 0.85, 0.2)
	root.add_child(bar["root"])
	return {"root": root, "hp": bar}
