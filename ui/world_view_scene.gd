class_name WorldViewScene
extends RefCounted
## Construcción inicial de la escena 3D, shaders de terreno/agua, atmósfera y niebla de guerra para WorldView.

const GROUND_SHADER := """
shader_type spatial;
uniform vec2 map_size;
uniform vec2 base_center;
uniform float base_r;
uniform sampler2D fog_tex : filter_linear, repeat_disable;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void fragment() {
	vec2 wp = UV * map_size;
	float n = fbm(wp / 7.5);
	float n2 = fbm(wp / 1.15 + 7.0);
	float n3 = fbm(wp / 0.28 + 19.0);
	vec3 grass_a = vec3(0.15, 0.24, 0.11);
	vec3 grass_b = vec3(0.25, 0.35, 0.14);
	vec3 dry = vec3(0.35, 0.31, 0.18);
	vec3 stone_patch = vec3(0.28, 0.29, 0.27);
	vec3 col = mix(grass_a, grass_b, n);
	col = mix(col, dry, smoothstep(0.54, 0.78, fbm(wp / 13.0 + 30.0)));
	col = mix(col, stone_patch, smoothstep(0.70, 0.86, fbm(wp / 5.5 + 91.0)) * 0.55);
	col *= 0.85 + 0.22 * n2 + 0.10 * n3;
	float d = distance(wp, base_center);
	float dirt = 1.0 - smoothstep(base_r * 0.72, base_r * 1.12, d + (n2 - 0.5) * 4.5);
	vec3 soil = vec3(0.40, 0.33, 0.22) * (0.88 + 0.2 * n2 + 0.12 * n3);
	col = mix(col, soil, dirt * 0.92);

	vec2 fog = texture(fog_tex, UV).rg;
	float exp_m = smoothstep(0.15, 0.65, fog.r);
	float vis_m = smoothstep(0.15, 0.65, fog.g);
	vec3 unseen = vec3(0.025, 0.032, 0.042);
	vec3 explored_col = col * mix(0.44, 1.0, vis_m);
	col = mix(unseen, explored_col, exp_m);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.82, n3 * 0.4);
	METALLIC = 0.0;
}
"""

const WATER_SHADER := """
shader_type spatial;
uniform vec2 map_size;
uniform sampler2D fog_tex : filter_linear, repeat_disable;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 wp = UV * map_size;
	float w1 = noise(wp * 0.55 + vec2(TIME * 0.45, TIME * 0.22));
	float w2 = noise(wp * 1.35 - vec2(TIME * 0.35, -TIME * 0.28));
	float crest = smoothstep(0.62, 0.86, w1 * 0.6 + w2 * 0.4);
	vec3 deep = vec3(0.08, 0.22, 0.33);
	vec3 shallow = vec3(0.15, 0.36, 0.47);
	vec3 col = mix(deep, shallow, w1 * 0.7);
	col += vec3(0.24, 0.32, 0.36) * crest;
	vec2 fog = texture(fog_tex, UV).rg;
	float exp_m = smoothstep(0.15, 0.65, fog.r);
	float vis_m = smoothstep(0.15, 0.65, fog.g);
	col = mix(vec3(0.02, 0.025, 0.035), col * mix(0.42, 1.0, vis_m), exp_m);
	ALBEDO = col;
	ROUGHNESS = mix(0.18, 0.08, crest);
	METALLIC = 0.16;
	SPECULAR = 0.65;
}
"""


static func setup_env(v) -> void:
	var env := Environment.new()
	v._sky_mat = ProceduralSkyMaterial.new()
	v._sky_mat.sky_top_color = Color(0.14, 0.24, 0.38)
	v._sky_mat.sky_horizon_color = Color(0.42, 0.48, 0.52)
	v._sky_mat.ground_bottom_color = Color(0.08, 0.1, 0.12)
	v._sky_mat.ground_horizon_color = Color(0.32, 0.36, 0.38)
	var sky := Sky.new()
	sky.sky_material = v._sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.26, 0.29, 0.36)
	env.ambient_light_energy = 0.78
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.25
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.12, 0.16, 0.20)
	env.fog_density = 0.0028
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.18
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	v._we_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	v.add_child(we)

	v._sun = DirectionalLight3D.new()
	v._sun.rotation_degrees = Vector3(-52.0, 34.0, 0.0)
	v._sun.light_color = Color(0.88, 0.9, 0.96)
	v._sun.light_energy = 1.32
	v._sun.shadow_enabled = true
	v._sun.directional_shadow_max_distance = 175.0
	v.add_child(v._sun)


static func apply_camera_rig(v) -> void:
	var rts_t := clampf((v._cam_dist - 12.0) / 16.0, 0.0, 1.0)
	if v._cam_pivot != null:
		v._cam_pivot.rotation.y = v._cam_yaw
	if v._cam_arm != null:
		v._cam_arm.position = Vector3(0.0, lerpf(v.CAM_RPG_HEIGHT, 0.0, rts_t), 0.0)
		v._cam_arm.rotation_degrees.x = v._cam_pitch
	if v._cam != null:
		v._cam.position = Vector3(0.0, 0.0, v._cam_dist)
		v._cam.fov = lerpf(v.CAM_RPG_FOV, v.CAM_RTS_FOV, rts_t)


static func setup_camera(v) -> void:
	v._cam_pivot = Node3D.new()
	var c0: Vector2 = v.world.central_pos()
	v._cam_pivot.position = Vector3(c0.x * v.TILE, 0.0, c0.y * v.TILE)
	v.add_child(v._cam_pivot)

	v._cam_arm = Node3D.new()
	v._cam_pivot.add_child(v._cam_arm)

	v._cam = Camera3D.new()
	v._cam.fov = v.CAM_RPG_FOV
	v._cam.near = 0.3
	v._cam.far = 360.0
	v._cam.current = true
	v._cam_arm.add_child(v._cam)
	var ash := CPUParticles3D.new()
	ash.position = Vector3(0, 3.5, 0)
	ash.amount = 36
	ash.lifetime = 5.5
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash.emission_box_extents = Vector3(24.0, 2.5, 24.0)
	ash.direction = Vector3(0.45, -0.15, 0.25)
	ash.spread = 35.0
	ash.gravity = Vector3(0, -0.05, 0)
	ash.initial_velocity_min = 0.25
	ash.initial_velocity_max = 0.7
	ash.scale_amount_min = 0.04
	ash.scale_amount_max = 0.09
	var am := BoxMesh.new()
	am.size = Vector3(0.06, 0.06, 0.06)
	ash.mesh = am
	ash.material_override = Art.mat(Color(0.75, 0.74, 0.70, 0.45), 1.0, 0.0, true)
	v._cam_pivot.add_child(ash)
	apply_camera_rig(v)


static func make_ground(v) -> void:
	var w: float = float(v.world.grid.width) * v.TILE
	var h: float = float(v.world.grid.height) * v.TILE
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, h)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = Vector3(w * 0.5, 0.0, h * 0.5)
	var sh := Shader.new()
	sh.code = GROUND_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("map_size", Vector2(w, h))
	sm.set_shader_parameter("base_center", v.world.central_pos() * v.TILE)
	sm.set_shader_parameter("base_r", v.world.grid.build_radius * v.TILE * 0.55)
	sm.set_shader_parameter("fog_tex", v._fog_tex)
	mi.material_override = sm
	v.add_child(mi)


static func _add_strip(st: SurfaceTool, a: Vector2, b: Vector2, half_w: float, y: float, col: Color, map_w: float = 1.0, map_h: float = 1.0) -> void:
	var n := (b - a).orthogonal().normalized() * half_w
	var v0 := Vector3(a.x - n.x, y, a.y - n.y)
	var v1 := Vector3(a.x + n.x, y, a.y + n.y)
	var v2 := Vector3(b.x + n.x, y, b.y + n.y)
	var v3 := Vector3(b.x - n.x, y, b.y - n.y)
	var uv0 := Vector2(v0.x / map_w, v0.z / map_h)
	var uv1 := Vector2(v1.x / map_w, v1.z / map_h)
	var uv2 := Vector2(v2.x / map_w, v2.z / map_h)
	var uv3 := Vector2(v3.x / map_w, v3.z / map_h)
	st.set_color(col); st.set_uv(uv0); st.add_vertex(v0)
	st.set_color(col); st.set_uv(uv1); st.add_vertex(v1)
	st.set_color(col); st.set_uv(uv2); st.add_vertex(v2)
	st.set_color(col); st.set_uv(uv0); st.add_vertex(v0)
	st.set_color(col); st.set_uv(uv2); st.add_vertex(v2)
	st.set_color(col); st.set_uv(uv3); st.add_vertex(v3)


static func make_roads(v) -> void:
	var tile: float = v.TILE
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var mapa: Dictionary = v.world.data["mapa"]
	var mw := float(v.world.grid.width) * tile
	var mh := float(v.world.grid.height) * tile
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Ríos (orillas en tierra + agua animada por shader)
	for rv in mapa.get("rios", []):
		var rpts: Array = rv["puntos"]
		var hw := float(rv.get("ancho", 4.0)) * 0.5 * tile
		for k in rpts.size() - 1:
			var p0 := Vector2(rpts[k][0], rpts[k][1]) * tile
			var p1 := Vector2(rpts[k + 1][0], rpts[k + 1][1]) * tile
			var steps := 14
			for s in steps:
				var f0 := float(s) / steps
				var f1 := float(s + 1) / steps
				var a := p0.lerp(p1, f0)
				var b := p0.lerp(p1, f1)
				_add_strip(st, a, b, hw + 0.95, 0.014, Color(0.32, 0.28, 0.20), mw, mh)
				_add_strip(wst, a, b, hw, 0.022, Color.WHITE, mw, mh)

	wst.generate_normals()
	var wmi := MeshInstance3D.new()
	wmi.mesh = wst.commit()
	var wsh := Shader.new()
	wsh.code = WATER_SHADER
	var wsm := ShaderMaterial.new()
	wsm.shader = wsh
	wsm.set_shader_parameter("map_size", Vector2(mw, mh))
	wsm.set_shader_parameter("fog_tex", v._fog_tex)
	wmi.material_override = wsm
	v.add_child(wmi)

	# Carreteras (asfalto principal y caminos de tierra) + utilería urbana
	var b_rects: Array[Rect2] = []
	for b in v.world.buildings:
		var r: Rect2i = b["rect"]
		b_rects.append(Rect2(Vector2(r.position), Vector2(r.size)).grow(2.2))
	var prop_places: Array[Vector2] = []
	var c0: Vector2 = v.world.central_pos()
	var carreteras: Array = mapa.get("carreteras", []).duplicate()
	if carreteras.is_empty():
		for pt in mapa["puntos"]:
			carreteras.append({"tipo": "tierra", "puntos": [[v.world.grid.central.x, v.world.grid.central.y], pt["pos"]]})
	for rd in carreteras:
		var pts_raw: Array = rd["puntos"]
		var paved := str(rd.get("tipo", "tierra")) == "asfalto"
		var hw := 1.55 if paved else 0.88
		var road_col := Color(0.17, 0.18, 0.20) if paved else Color(0.42, 0.34, 0.23)
		var y := 0.028 if paved else 0.024
		for idx in pts_raw.size() - 1:
			var a0 := Vector2(pts_raw[idx][0], pts_raw[idx][1]) * tile
			var b0 := Vector2(pts_raw[idx + 1][0], pts_raw[idx + 1][1]) * tile
			var dir := b0 - a0
			var perp := dir.orthogonal().normalized()
			var steps := maxi(10, int(dir.length() / (tile * 2.5)))
			var wob := rng.randf_range(-1.0, 1.0)
			var sway := 1.2 if paved else 2.8
			var pts: Array[Vector2] = []
			for k in range(steps + 1):
				var f := float(k) / steps
				pts.append(a0 + dir * f + perp * sin(f * PI * 1.5 + wob * 2.5) * sway * sin(f * PI))
			for k in steps:
				_add_strip(st, pts[k], pts[k + 1], hw, y, road_col, mw, mh)
				if paved and k % 2 == 0:
					_add_strip(st, pts[k].lerp(pts[k + 1], 0.15), pts[k].lerp(pts[k + 1], 0.85), 0.1, y + 0.005, Color(0.76, 0.66, 0.25), mw, mh)
				if paved and k % 5 == 2:
					var mid2 := pts[k].lerp(pts[k + 1], 0.5) / tile
					var tang := (pts[k + 1] - pts[k]).normalized()
					var side_p := mid2 + tang.orthogonal() * (1.45 if rng.randf() < 0.5 else -1.45)
					if side_p.distance_to(c0) > v.world.grid.build_radius + 4.0 and not v.world.is_water_pos(side_p):
						var skip := false
						for br2 in b_rects:
							if br2.has_point(side_p):
								skip = true
								break
						for pp in prop_places:
							if pp.distance_to(side_p) < 4.5:
								skip = true
								break
						if not skip:
							prop_places.append(side_p)
							var roll_p := rng.randf()
							var pkind := "lamp" if roll_p < 0.30 else ("car" if roll_p < 0.56 else ("wreck" if roll_p < 0.72 else ("barrier" if roll_p < 0.84 else ("sign" if roll_p < 0.92 else "drum"))))
							var tint_pal := [Color(0.52, 0.22, 0.18), Color(0.24, 0.34, 0.44), Color(0.48, 0.44, 0.26), Color(0.32, 0.34, 0.32)]
							var pnode := Art.create_road_prop(pkind, tint_pal[rng.randi() % tint_pal.size()])
							pnode.position = Vector3(side_p.x * tile, 0.0, side_p.y * tile)
							pnode.rotation.y = atan2(tang.x, tang.y) + rng.randf_range(-0.22, 0.22)
							pnode.visible = false
							v.add_child(pnode)
							v._road_props.append({"node": pnode, "cell": v.world.cell_of(side_p)})

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Art.vcolor_material()
	v.add_child(mi)

	# Puentes sobre el río
	for br in mapa.get("puentes", []):
		var bp := Vector2(br["pos"][0], br["pos"][1]) * tile
		var bw := float(br.get("largo", 6.0)) * tile
		var bd := float(br.get("ancho", 3.2)) * tile
		var bridge := Node3D.new()
		bridge.position = Vector3(bp.x, 0.0, bp.y)
		bridge.rotation_degrees.y = float(br.get("angulo", 0.0))
		bridge.add_child(Art._box_node(Vector3(bw, 0.24, bd), Color(0.38, 0.37, 0.35), Vector3(0, 0.12, 0), 0.9))
		bridge.add_child(Art._box_node(Vector3(bw, 0.45, 0.24), Color(0.45, 0.34, 0.22), Vector3(0, 0.36, bd * 0.5 - 0.12)))
		bridge.add_child(Art._box_node(Vector3(bw, 0.45, 0.24), Color(0.45, 0.34, 0.22), Vector3(0, 0.36, -bd * 0.5 + 0.12)))
		v.add_child(bridge)

	# Etiquetas de distritos/POI visibles al explorar
	for pt in mapa["puntos"]:
		if pt.has("nombre"):
			var lbl := Label3D.new()
			lbl.text = str(pt["nombre"]).to_upper()
			var p2 := Vector2(pt["pos"][0], pt["pos"][1])
			lbl.position = Vector3(p2.x * tile, 5.2, p2.y * tile)
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lbl.font_size = 54
			lbl.pixel_size = 0.03
			lbl.modulate = Color(0.95, 0.9, 0.72, 0.9)
			lbl.outline_size = 10
			lbl.visible = false
			v.add_child(lbl)
			v._poi_labels.append({"node": lbl, "cell": Vector2i(int(p2.x), int(p2.y))})


static func make_buildings(v) -> void:
	for b in v.world.buildings:
		var binfo := Art.create_building(b["rect"], b["lugar"], v.TILE, int(b.get("facing", 0)))
		v.add_child(binfo["root"])
		v._building_nodes.append(binfo)


static func make_decor(v) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var g: Grid = v.world.grid
	var mapa: Dictionary = v.world.data["mapa"]
	var rects: Array[Rect2] = []
	for b in v.world.buildings:
		var r: Rect2i = b["rect"]
		rects.append(Rect2(Vector2(r.position), Vector2(r.size)).grow(1.6))
	var corridors: Array = []
	for rd in mapa.get("carreteras", []):
		var rpts: Array = rd["puntos"]
		for k in rpts.size() - 1:
			corridors.append([Vector2(rpts[k][0], rpts[k][1]), Vector2(rpts[k + 1][0], rpts[k + 1][1]), 2.6])
	for rv in mapa.get("rios", []):
		var vpts: Array = rv["puntos"]
		for k in vpts.size() - 1:
			corridors.append([Vector2(vpts[k][0], vpts[k][1]), Vector2(vpts[k + 1][0], vpts[k + 1][1]), 3.5])
	var pois: Array = mapa["puntos"]
	var prop_count := maxi(1500, int(g.width * g.height * 0.055))
	for _i in prop_count:
		var p := Vector2(rng.randf_range(1.0, g.width - 1.0), rng.randf_range(1.0, g.height - 1.0))
		if p.distance_to(Vector2(g.central)) < g.build_radius + 3.0:
			continue
		var blocked := false
		for r in rects:
			if r.has_point(p):
				blocked = true
				break
		if not blocked:
			for seg in corridors:
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) < seg[2]:
					blocked = true
					break
		if blocked:
			continue
		var in_poi := false
		for pt in pois:
			if p.distance_to(Vector2(pt["pos"][0], pt["pos"][1])) < pt["radio"]:
				in_poi = true
		if in_poi and rng.randf() < 0.72:
			continue
		var roll := rng.randf()
		var kind := "tree" if roll < 0.52 else ("bush" if roll < 0.74 else ("rock" if roll < 0.88 else ("dead_tree" if roll < 0.95 else "tree")))
		var cx := clampi(int(p.x), 0, g.width - 1)
		var cy := clampi(int(p.y), 0, g.height - 1)
		var list_k: Array = v._decor_by_kind[kind]
		var idx_k := list_k.size()
		var dd := {"p": p, "s": rng.randf_range(0.85, 1.35), "yaw": rng.randf() * TAU, "vis": -1, "ci": cy * g.width + cx, "idx": idx_k}
		list_k.append(dd)

	v._decor_chunks.clear()
	var ch_w := int((g.width + 15) / 16)
	v._decor_chunk_w = ch_w
	for kind in v._decor_by_kind:
		var list: Array = v._decor_by_kind[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var dmesh := Art.decor_mesh(kind)
		mm.mesh = dmesh
		mm.instance_count = list.size()
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if dmesh.get_surface_count() == 0 or dmesh.surface_get_material(0) == null:
			mmi.material_override = Art.vcolor_material()
		v.add_child(mmi)
		v._decor_mm[kind] = mmi
		for i in list.size():
			var d: Dictionary = list[i]
			var ci := int(d["ci"])
			var cx := ci % g.width
			var cy := int(ci / g.width)
			var ch := (cy >> 4) * ch_w + (cx >> 4)
			if not v._decor_chunks.has(ch):
				v._decor_chunks[ch] = []
			(v._decor_chunks[ch] as Array).append({"kind": kind, "d": d})


static func make_zombies_mm(v) -> void:
	v._zombie_mm.clear()
	var sw: ZombieSwarm = v.world.swarm
	for k in sw.type_ids.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var zmesh := Art.zombie_mesh(k, sw.type_ids[k])
		mm.mesh = zmesh
		mm.instance_count = v.MAX_ZOMBIES_PER_KIND
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if zmesh.get_surface_count() == 0 or zmesh.surface_get_material(0) == null:
			mmi.material_override = Art.vcolor_material()
		v.add_child(mmi)
		v._zombie_mm.append(mmi)


static func make_decals_mm(v) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Art.disc_mesh()
	mm.instance_count = v.MAX_DECALS
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var dmat := StandardMaterial3D.new()
	dmat.vertex_color_use_as_albedo = true
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mmi.material_override = dmat
	v.add_child(mmi)
	v._decal_mm = mmi


static func make_sites_and_recruits(v) -> void:
	for st in v.world.sites:
		var sn := Art.create_site_marker("Sitio: %s" % st["nombre"])
		sn["root"].position = Vector3(st["pos"].x * v.TILE, 0.0, st["pos"].y * v.TILE)
		v.add_child(sn["root"])
		v._site_nodes[st["id"]] = sn
	for r in v.world.recruits:
		var rn := Art.create_person(Color(0.55, 0.55, 0.5), Color(0.3, 0.25, 0.2), "Superviviente", true)
		rn["root"].position = Vector3(r["pos"].x * v.TILE, 0.0, r["pos"].y * v.TILE)
		v.add_child(rn["root"])
		v._recruit_nodes[r["id"]] = rn


static func make_communities(v) -> void:
	v._community_nodes.clear()
	for comm in v.world.communities:
		var cn := Art.create_community_camp(comm, v.TILE)
		cn["root"].position = Vector3(comm["pos"].x * v.TILE, 0.0, comm["pos"].y * v.TILE)
		v.add_child(cn["root"])
		v._community_nodes.append(cn)


static func make_overlays(v) -> void:
	v._radius_root = Node3D.new()
	v.add_child(v._radius_root)

	v._build_grid_mesh = MeshInstance3D.new()
	v._build_grid_mesh.visible = false
	v.add_child(v._build_grid_mesh)

	v._hover_box = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(v.TILE * 0.96, 0.14, v.TILE * 0.96)
	v._hover_box.mesh = bm
	v._hover_mat = StandardMaterial3D.new()
	v._hover_mat.albedo_color = Color(0.3, 1.0, 0.4, 0.45)
	v._hover_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	v._hover_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	v._hover_box.material_override = v._hover_mat
	v._hover_box.visible = false
	v.add_child(v._hover_box)

	v._hover_lbl = Label3D.new()
	v._hover_lbl.position = Vector3(0, 1.5, 0)
	v._hover_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	v._hover_lbl.font_size = 34
	v._hover_lbl.pixel_size = 0.015
	v._hover_lbl.outline_size = 7
	v._hover_box.add_child(v._hover_lbl)

	v._range_ring = MeshInstance3D.new()
	v._range_ring.mesh = Art.ring_mesh(0.96, 1.0, 64)
	v._range_ring_mat = StandardMaterial3D.new()
	v._range_ring_mat.albedo_color = Color(0.35, 0.9, 1.0, 0.55)
	v._range_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	v._range_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	v._range_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	v._range_ring.material_override = v._range_ring_mat
	v._range_ring.visible = false
	v.add_child(v._range_ring)

	v._path_imm = ImmediateMesh.new()
	v._path_mesh = MeshInstance3D.new()
	v._path_mesh.mesh = v._path_imm
	v._path_mesh.material_override = Art.mat(Color(0.45, 1.0, 0.6, 0.6), 1.0, 0.0, true)
	v._path_mesh.visible = false
	v.add_child(v._path_mesh)

	for _k in 16:
		var zb := Art._make_hp_bar(1.15, 0.0)
		zb["root"].visible = false
		v.add_child(zb["root"])
		v._zombie_bars.append(zb)

	v._wave_marker = Node3D.new()
	var wmat := Art.mat(Color(1.0, 0.25, 0.2, 0.85), 0.5, 0.0, true, Color(1.0, 0.2, 0.15), 1.4)
	var arrow := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Art._tri(st, Vector3(0.0, 0.15, 1.5), Vector3(-1.3, 0.15, -1.1), Vector3(1.3, 0.15, -1.1), Color.WHITE)
	st.generate_normals()
	arrow.mesh = st.commit()
	arrow.material_override = wmat
	v._wave_marker.add_child(arrow)
	v._wave_lbl = Label3D.new()
	v._wave_lbl.position = Vector3(0.0, 2.2, 0.0)
	v._wave_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	v._wave_lbl.font_size = 42
	v._wave_lbl.pixel_size = 0.018
	v._wave_lbl.modulate = Color(1.0, 0.35, 0.3)
	v._wave_lbl.outline_size = 9
	v._wave_marker.add_child(v._wave_lbl)
	v._wave_marker.visible = false
	v.add_child(v._wave_marker)

	v._aim_reticle = Node3D.new()
	v._aim_reticle_mat = StandardMaterial3D.new()
	v._aim_reticle_mat.albedo_color = Color(0.42, 0.96, 0.72, 0.9)
	v._aim_reticle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	v._aim_reticle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	v._aim_reticle_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ret_ring := MeshInstance3D.new()
	ret_ring.mesh = Art.ring_mesh(0.42, 0.54, 24)
	ret_ring.material_override = v._aim_reticle_mat
	v._aim_reticle.add_child(ret_ring)
	for tick_off in [
		[Vector3(0.7, 0.02, 0.0), Vector3(0.28, 0.03, 0.06)],
		[Vector3(-0.7, 0.02, 0.0), Vector3(0.28, 0.03, 0.06)],
		[Vector3(0.0, 0.02, 0.7), Vector3(0.06, 0.03, 0.28)],
		[Vector3(0.0, 0.02, -0.7), Vector3(0.06, 0.03, 0.28)],
	]:
		var tm := MeshInstance3D.new()
		var tbm := BoxMesh.new()
		tbm.size = tick_off[1] as Vector3
		tm.mesh = tbm
		tm.position = tick_off[0] as Vector3
		tm.material_override = v._aim_reticle_mat
		v._aim_reticle.add_child(tm)
	v._aim_reticle.visible = false
	v.add_child(v._aim_reticle)

	v._aim_line = MeshInstance3D.new()
	var al_bm := BoxMesh.new()
	al_bm.size = Vector3(0.045, 0.035, 1.0)
	v._aim_line.mesh = al_bm
	v._aim_line_mat = StandardMaterial3D.new()
	v._aim_line_mat.albedo_color = Color(0.42, 0.96, 0.72, 0.45)
	v._aim_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	v._aim_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	v._aim_line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	v._aim_line.material_override = v._aim_line_mat
	v._aim_line.visible = false
	v.add_child(v._aim_line)


static func make_selection_overlay(v) -> void:
	var cl := CanvasLayer.new()
	cl.layer = 0
	v.add_child(cl)
	v._sel_ctrl = Control.new()
	v._sel_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v._sel_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v._sel_ctrl.draw.connect(v._draw_selection_box)
	cl.add_child(v._sel_ctrl)


static func update_atmosphere(v, delta: float) -> void:
	if v._sun == null or v._we_env == null:
		return
	var warn: bool = v.world.wave_countdown() <= v.world.warning_time()
	var fury := float(mini(v.world.fury_level(), 4)) / 4.0
	var night: bool = v.world.is_night()
	var df: float = v.world.day_fraction()
	var dusk := 0.0
	if df >= 0.56 and df < 0.7:
		dusk = sin(((df - 0.56) / 0.14) * PI)
	elif df >= 0.94 or df < 0.06:
		dusk = 0.65

	var day_sun := Color(0.95, 0.94, 0.89)
	var night_sun := Color(0.30, 0.42, 0.68)
	var base_sun := night_sun if night else day_sun
	if dusk > 0.05:
		base_sun = base_sun.lerp(Color(0.98, 0.54, 0.32), dusk * 0.8)
	var target_sun := base_sun.lerp(Color(0.95, 0.48, 0.38), fury * 0.45 + (0.28 if warn else 0.0))

	var day_amb := Color(0.32, 0.34, 0.38)
	var night_amb := Color(0.10, 0.13, 0.22)
	var target_amb := night_amb if night else day_amb

	var day_fog := Color(0.15, 0.19, 0.23)
	var night_fog := Color(0.03, 0.045, 0.085)
	var base_fog := night_fog if night else day_fog
	var target_fog := base_fog.lerp(Color(0.18, 0.06, 0.07), fury * 0.5 + (0.28 if warn else 0.0))

	var target_energy: float = (0.45 if night else 1.38) - fury * 0.12 + (0.07 * sin(v._t * 4.0) if warn else 0.0)
	var target_amb_energy := 0.54 if night else 0.84
	var target_fog_density := 0.0042 if night else 0.0025

	var k := minf(delta * 2.2, 1.0)
	v._sun.light_color = v._sun.light_color.lerp(target_sun, k)
	v._sun.light_energy = lerpf(v._sun.light_energy, target_energy, k)
	v._sun.rotation_degrees.x = lerpf(v._sun.rotation_degrees.x, -38.0 - 24.0 * sin(df * PI), k)
	v._we_env.ambient_light_color = v._we_env.ambient_light_color.lerp(target_amb, k)
	v._we_env.ambient_light_energy = lerpf(v._we_env.ambient_light_energy, target_amb_energy, k)
	v._we_env.fog_light_color = v._we_env.fog_light_color.lerp(target_fog, k)
	v._we_env.fog_density = lerpf(v._we_env.fog_density, target_fog_density, k)
	if v._sky_mat != null:
		var sky_top := Color(0.03, 0.05, 0.10) if night else Color(0.14, 0.25, 0.42)
		var sky_hor := Color(0.07, 0.10, 0.16) if night else Color(0.46, 0.54, 0.58)
		if dusk > 0.05:
			sky_top = sky_top.lerp(Color(0.28, 0.16, 0.24), dusk * 0.7)
			sky_hor = sky_hor.lerp(Color(0.88, 0.45, 0.25), dusk * 0.8)
		if warn or fury > 0.25:
			sky_hor = sky_hor.lerp(Color(0.55, 0.18, 0.16), fury * 0.35 + (0.3 if warn else 0.0))
		v._sky_mat.sky_top_color = v._sky_mat.sky_top_color.lerp(sky_top, k)
		v._sky_mat.sky_horizon_color = v._sky_mat.sky_horizon_color.lerp(sky_hor, k)
		v._sky_mat.ground_horizon_color = v._sky_mat.sky_horizon_color * 0.72
	ArtCore.set_street_lamp_night(1.0 if night else clampf(dusk * 0.75, 0.0, 1.0))


static func update_fog_texture(v) -> void:
	var w: World = v.world
	var gw: int = w.grid.width
	var gh: int = w.grid.height
	var n: int = gw * gh
	v._fog_version = w.fog_version
	var can_inc: bool = v._fog_bytes.size() == n * 2 and v._fog_sync_ver >= 0 and w._fog_incremental_ver == w.fog_version
	if not can_inc:
		v._fog_bytes.resize(n * 2)
		var exp_arr: PackedByteArray = w.explored
		var vis_arr: PackedByteArray = w.visible
		for i in n:
			v._fog_bytes[i * 2] = 255 if exp_arr[i] == 1 else 0
			v._fog_bytes[i * 2 + 1] = 255 if vis_arr[i] == 1 else 0
		v._fog_img.set_data(gw, gh, false, Image.FORMAT_RG8, v._fog_bytes)
		v._fog_tex.update(v._fog_img)
		sync_decor_fog(v, true)
		if w._fog_incremental_ver == w.fog_version:
			v._fog_prev_vis = w._visible_cells.duplicate()
			v._fog_sync_ver = w.fog_version
		else:
			v._fog_prev_vis = PackedInt32Array()
			v._fog_sync_ver = -1
		return

	var prev_vis: PackedInt32Array = v._fog_prev_vis
	var cur_vis: PackedInt32Array = w._visible_cells
	for vi in prev_vis:
		v._fog_bytes[vi * 2 + 1] = 0
	for vi in cur_vis:
		v._fog_bytes[vi * 2] = 255
		v._fog_bytes[vi * 2 + 1] = 255
	v._fog_img.set_data(gw, gh, false, Image.FORMAT_RG8, v._fog_bytes)
	v._fog_tex.update(v._fog_img)
	sync_decor_fog(v, false, prev_vis, cur_vis)
	v._fog_prev_vis = cur_vis.duplicate()
	v._fog_sync_ver = w.fog_version


static func _apply_decor_state(d: Dictionary, mm: MultiMesh, exp_arr: PackedByteArray, vis_arr: PackedByteArray, tile: float) -> void:
	var ci := int(d["ci"])
	var exp: bool = exp_arr[ci] == 1
	var vis_now: bool = vis_arr[ci] == 1 if exp else false
	var state := 2 if vis_now else (1 if exp else 0)
	if int(d.get("vis", -1)) == state:
		return
	d["vis"] = state
	var idx := int(d["idx"])
	if state == 0:
		mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	else:
		var s: float = d["s"]
		var b := Basis(Vector3.UP, d["yaw"]).scaled(Vector3(s, s, s))
		var pos3 := Vector3(d["p"].x * tile, 0.0, d["p"].y * tile)
		mm.set_instance_transform(idx, Transform3D(b, pos3))
		var c := Color.WHITE if state == 2 else Color(0.45, 0.46, 0.52)
		mm.set_instance_color(idx, c)


static func sync_decor_fog(v, full_scan: bool = true, prev_vis: PackedInt32Array = PackedInt32Array(), cur_vis: PackedInt32Array = PackedInt32Array()) -> void:
	var tile: float = v.TILE
	var exp_arr: PackedByteArray = v.world.explored
	var vis_arr: PackedByteArray = v.world.visible
	if full_scan or v._decor_chunk_w <= 0:
		for kind in v._decor_by_kind:
			var list: Array = v._decor_by_kind[kind]
			var mm: MultiMesh = v._decor_mm[kind].multimesh
			for d in list:
				_apply_decor_state(d, mm, exp_arr, vis_arr, tile)
		return
	var gw: int = v.world.grid.width
	var ch_w: int = v._decor_chunk_w
	var touched := {}
	for vi in prev_vis:
		var ch := (int(vi / gw) >> 4) * ch_w + ((vi % gw) >> 4)
		if v._decor_chunks.has(ch):
			touched[ch] = true
	for vi in cur_vis:
		var ch := (int(vi / gw) >> 4) * ch_w + ((vi % gw) >> 4)
		if v._decor_chunks.has(ch):
			touched[ch] = true
	for ch in touched:
		var items: Array = v._decor_chunks[ch]
		for entry in items:
			var mm: MultiMesh = v._decor_mm[entry["kind"]].multimesh
			_apply_decor_state(entry["d"], mm, exp_arr, vis_arr, tile)
