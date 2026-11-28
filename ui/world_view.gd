class_name WorldView
extends Node3D
## Vista 3D del mundo: proyecta el estado del core (grilla lógica 2D) al espacio 3D (x, altura, z),
## maneja cámara RTS 3D, iluminación, niebla de guerra, selección y órdenes.

signal equipment_toggled
signal help_toggled
signal build_menu_toggled
signal tactical_map_toggled
signal community_clicked(comm_idx: int)
signal hotbar_changed
signal order_failed(text: String)

const TILE := 2.0
const CHAR_SCALE := 1.0
const CHAR_COLORS := [Color(0.25, 0.55, 0.9), Color(0.9, 0.55, 0.15), Color(0.65, 0.4, 0.85), Color(0.3, 0.75, 0.5), Color(0.9, 0.35, 0.45), Color(0.85, 0.8, 0.3)]
const HAIR_COLORS := [Color(0.2, 0.12, 0.07), Color(0.55, 0.35, 0.12), Color(0.1, 0.1, 0.12), Color(0.7, 0.6, 0.3), Color(0.35, 0.15, 0.1), Color(0.5, 0.5, 0.5)]
const BUILD_ORDER := ["marco_madera", "muro_madera", "muro_piedra", "muro_metal", "puerta_madera", "trampa_pinchos", "alambre_puas", "torre_vigia", "torreta"]
const MAX_ZOMBIES_PER_KIND := 600
const MAX_DECALS := 160
const EDGE_PAN_PX := 18.0
const CAM_MIN_DIST := 4.5
const CAM_MAX_DIST := 96.0
const CAM_DEFAULT_DIST := 9.2
const CAM_RTS_DIST := 28.0
const CAM_MIN_PITCH := -78.0
const CAM_MAX_PITCH := -12.0
const CAM_DEFAULT_PITCH := -24.0
const CAM_RTS_PITCH := -54.0
const CAM_RPG_HEIGHT := 1.35
const CAM_RPG_FOV := 54.0
const CAM_RTS_FOV := 45.0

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

var world: World
var selected: Array[int] = []
var controlled_id := 0
var build_piece := ""
var demolish := false
var upgrade_mode := false
var hotbar: Array[String] = []
var _hotbar_cursor := 0
var show_help := true
var input_blocked := false
var hard_input_blocked := false
var sim_paused := false

var _cam_pivot: Node3D
var _cam_arm: Node3D
var _cam: Camera3D
var _cam_dist := CAM_DEFAULT_DIST
var _cam_dist_target := CAM_DEFAULT_DIST
var _cam_yaw := 0.0
var _cam_pitch := CAM_DEFAULT_PITCH
var _cam_pitch_target := CAM_DEFAULT_PITCH

var _fog_tex: ImageTexture
var _fog_img: Image
var _fog_version := -1
var _grid_version := -1

var _box_screen_start := Vector2.ZERO
var _boxing := false
var _panning := false
var _rotating := false
var _hover := Vector2i.ZERO
var _msg := ""
var _msg_t := 0.0
var _t := 0.0

var _decor_by_kind := {"tree": [], "dead_tree": [], "bush": [], "rock": []}
var _decor_mm := {}
var _zombie_mm: Array[MultiMeshInstance3D] = []
var _decal_mm: MultiMeshInstance3D
var _decals: Array = []             # {p: Vector2, age: float, r: float}
var _fx_nodes: Array = []           # {node: Node3D, t: float, dur: float}

var _building_nodes: Array = []
var _piece_nodes: Dictionary = {}   # cell_idx -> Dictionary
var _blueprint_nodes: Dictionary = {}
var _container_nodes: Dictionary = {}
var _node_meshes: Dictionary = {}
var _site_nodes: Dictionary = {}
var _recruit_nodes: Dictionary = {}
var _community_nodes: Array = []
var _npc_nodes: Dictionary = {}
var _char_nodes: Array = []
var _drag_building := false
var _drag_upgrading := false
var _last_drag_cell := Vector2i(-999, -999)

var _radius_root: Node3D
var _radius_version := -1
var _build_grid_mesh: MeshInstance3D
var _hover_box: MeshInstance3D
var _hover_mat: StandardMaterial3D
var _hover_lbl: Label3D
var _ghost_node: Node3D
var _ghost_mat: StandardMaterial3D
var _ghost_id := ""
var _range_ring: MeshInstance3D
var _path_mesh: MeshInstance3D
var _path_imm: ImmediateMesh
var _target_rings: Array[MeshInstance3D] = []
var _zombie_bars: Array = []        # [{"root","fill","mat","w"}]
var _sel_ctrl: Control

var _we_env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _poi_labels: Array = []          # [{"node": Label3D, "cell": Vector2i}]
var _road_props: Array = []          # [{"node": Node3D, "cell": Vector2i}]
var _wave_marker: Node3D
var _wave_lbl: Label3D
var _base_focus_idx := 0
var _box_double_click := false
var _box_additive := false
var _turret_aim: Dictionary = {}     # cell_idx -> float yaw
var _turret_aim_t: Dictionary = {}   # cell_idx -> float tiempo restante tras disparo

var _ring_sel_mat: StandardMaterial3D
var _ring_hold_mat: StandardMaterial3D
var _ring_pilot_mat: StandardMaterial3D
var _crate_full_mat: StandardMaterial3D
var _crate_empty_mat: StandardMaterial3D
var _op_head_mats: Array[StandardMaterial3D] = []

var _aim_reticle: Node3D
var _aim_reticle_mat: StandardMaterial3D
var _aim_line: MeshInstance3D
var _aim_line_mat: StandardMaterial3D
var _firing_held := false
var _follow_cam := true

var _groups := {}
var _last_pos := {}
var _face := {}
var _moving := {}
var _last_zpos := {}
var _next_zpos := {}
var _zombie_hit_t := {}
var _char_recoil := {}
var _char_dodge_t := {}
var _char_prev_hp := {}
var _flashlight_on := false
var _float_texts: Array = []        # [{"lbl": Label3D, "t": float, "dur": float, "vy": float}]
var _fx_mesh_pool: Array[MeshInstance3D] = []
var _fx_mat_pool: Array[StandardMaterial3D] = []
var _fx_box_meshes: Dictionary = {}
var _fx_sphere_meshes: Dictionary = {}
var _fx_ring_mesh: Mesh
var _float_label_pool: Array[Label3D] = []
var _frame_n := 0
var _hit_pop_cd := 0.0
var _ember_t := 0.0
var _shake_amp := 0.0

func setup(w: World) -> void:
	world = w
	Art.configure(world.data.get("assets", {}))
	hotbar.clear()
	for pid in BUILD_ORDER:
		if world.grid.defs.has(pid):
			hotbar.append(pid)
	_init_shared_mats()
	_setup_env()
	_setup_camera()
	_fog_img = Image.create(world.grid.width, world.grid.height, false, Image.FORMAT_RG8)
	_fog_tex = ImageTexture.create_from_image(_fog_img)
	_make_ground()
	_make_roads()
	_make_buildings()
	_make_decor()
	_make_zombies_mm()
	_make_decals_mm()
	_make_sites_and_recruits()
	_make_communities()
	_make_overlays()
	_make_selection_overlay()
	world.shot_kind.connect(_on_shot_kind)
	world.zombie_hit.connect(_on_zombie_hit)
	world.trap_triggered.connect(_on_trap_triggered)
	world.piece_built.connect(_on_piece_fx.bind(true))
	world.piece_broken.connect(_on_piece_fx.bind(false))
	world.char_dodged.connect(_on_char_dodged)
	world.noise_emitted.connect(_on_noise_emitted)
	world.day_changed.connect(_on_day_changed)
	_flashlight_on = world.is_night()
	selected = [0]
	controlled_id = 0
	_follow_cam = true
	if not world.chars.is_empty():
		focus_character(0, true)
	world.set_manual_control(0, Vector2.ZERO, false)
	apply_settings()
	_update_fog_texture()
	_sync_pieces()
	_sync_chars()

func apply_settings() -> void:
	GameSettings.ensure_loaded()
	if _sun != null:
		_sun.shadow_enabled = GameSettings.shadows

func get_ui_state() -> Dictionary:
	var gr := {}
	for k in _groups:
		gr[str(k)] = _groups[k]
	return {
		"hotbar": hotbar.duplicate(),
		"groups": gr,
		"selected": selected.duplicate(),
		"controlled_id": controlled_id,
		"follow_cam": _follow_cam,
		"cam_pos": [_cam_pivot.position.x / TILE, _cam_pivot.position.z / TILE] if _cam_pivot != null else [128.0, 128.0],
		"cam_yaw": _cam_yaw,
		"cam_pitch": _cam_pitch_target,
		"cam_dist": _cam_dist_target,
		"flashlight_on": _flashlight_on,
	}

func apply_ui_state(st: Dictionary) -> void:
	if st.is_empty():
		return
	var hb: Array = st.get("hotbar", [])
	if not hb.is_empty():
		var valid: Array[String] = []
		for pid in hb:
			if world.grid.defs.has(str(pid)):
				valid.append(str(pid))
		if not valid.is_empty():
			hotbar = valid
			hotbar_changed.emit()
	var gr: Variant = st.get("groups", {})
	if gr is Dictionary:
		_groups.clear()
		for k in gr:
			var arr: Array = []
			if gr[k] is Array:
				for vid in gr[k]:
					arr.append(int(vid))
			_groups[int(k)] = arr
	if st.has("controlled_id"):
		var cid := int(st["controlled_id"])
		if cid >= 0 and cid < world.chars.size() and world.chars[cid].alive:
			controlled_id = cid
	var sel_arr: Variant = st.get("selected", [])
	if sel_arr is Array and not sel_arr.is_empty():
		selected.clear()
		for id_v in sel_arr:
			var sid := int(id_v)
			if sid >= 0 and sid < world.chars.size() and world.chars[sid].alive and not selected.has(sid):
				selected.append(sid)
		if selected.is_empty() and controlled_id >= 0 and controlled_id < world.chars.size() and world.chars[controlled_id].alive:
			selected = [controlled_id]
		elif not selected.is_empty() and not selected.has(controlled_id):
			controlled_id = selected[0]
		_sync_followers_to_principal()
	var cp: Variant = st.get("cam_pos", [])
	if cp is Array and cp.size() >= 2:
		center_on(Vector2(float(cp[0]), float(cp[1])))
	_follow_cam = bool(st.get("follow_cam", true))
	if st.has("cam_yaw"):
		_cam_yaw = float(st["cam_yaw"])
	if st.has("cam_pitch"):
		_cam_pitch = clampf(float(st["cam_pitch"]), CAM_MIN_PITCH, CAM_MAX_PITCH)
		_cam_pitch_target = _cam_pitch
	if st.has("cam_dist"):
		_cam_dist = clampf(float(st["cam_dist"]), CAM_MIN_DIST, CAM_MAX_DIST)
		_cam_dist_target = _cam_dist
	if st.has("flashlight_on"):
		_flashlight_on = bool(st["flashlight_on"])
	_apply_camera_rig()

func _init_shared_mats() -> void:
	_ring_sel_mat = Art.mat(Color(0.35, 1.0, 0.5, 0.88), 1.0, 0.0, true)
	_ring_hold_mat = Art.mat(Color(0.35, 0.85, 1.0, 0.92), 1.0, 0.0, true)
	_ring_pilot_mat = Art.mat(Color(1.0, 0.84, 0.28, 0.95), 1.0, 0.0, true)
	_crate_full_mat = Art.mat(Color(0.56, 0.38, 0.18))
	_crate_empty_mat = Art.mat(Color(0.33, 0.28, 0.22))
	_op_head_mats.clear()
	for col in CHAR_COLORS:
		_op_head_mats.append(Art.mat(col))

# ------------------------------------------------------------------ escena 3D

func _setup_env() -> void:
	var env := Environment.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color(0.14, 0.24, 0.38)
	_sky_mat.sky_horizon_color = Color(0.42, 0.48, 0.52)
	_sky_mat.ground_bottom_color = Color(0.08, 0.1, 0.12)
	_sky_mat.ground_horizon_color = Color(0.32, 0.36, 0.38)
	var sky := Sky.new()
	sky.sky_material = _sky_mat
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
	_we_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-52.0, 34.0, 0.0)
	_sun.light_color = Color(0.88, 0.9, 0.96)
	_sun.light_energy = 1.32
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 175.0
	add_child(_sun)

func _apply_camera_rig() -> void:
	var rts_t := clampf((_cam_dist - 12.0) / 16.0, 0.0, 1.0)
	if _cam_pivot != null:
		_cam_pivot.rotation.y = _cam_yaw
	if _cam_arm != null:
		_cam_arm.position = Vector3(0.0, lerpf(CAM_RPG_HEIGHT, 0.0, rts_t), 0.0)
		_cam_arm.rotation_degrees.x = _cam_pitch
	if _cam != null:
		_cam.position = Vector3(0.0, 0.0, _cam_dist)
		_cam.fov = lerpf(CAM_RPG_FOV, CAM_RTS_FOV, rts_t)

func _setup_camera() -> void:
	_cam_pivot = Node3D.new()
	var c0 := world.central_pos()
	_cam_pivot.position = Vector3(c0.x * TILE, 0.0, c0.y * TILE)
	add_child(_cam_pivot)

	_cam_arm = Node3D.new()
	_cam_pivot.add_child(_cam_arm)

	_cam = Camera3D.new()
	_cam.fov = CAM_RPG_FOV
	_cam.near = 0.3
	_cam.far = 360.0
	_cam.current = true
	_cam_arm.add_child(_cam)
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
	_cam_pivot.add_child(ash)
	_apply_camera_rig()

func _make_ground() -> void:
	var w := float(world.grid.width) * TILE
	var h := float(world.grid.height) * TILE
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
	sm.set_shader_parameter("base_center", world.central_pos() * TILE)
	sm.set_shader_parameter("base_r", world.grid.build_radius * TILE * 0.55)
	sm.set_shader_parameter("fog_tex", _fog_tex)
	mi.material_override = sm
	add_child(mi)

func _add_strip(st: SurfaceTool, a: Vector2, b: Vector2, half_w: float, y: float, col: Color, map_w: float = 1.0, map_h: float = 1.0) -> void:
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

func _make_roads() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var mapa: Dictionary = world.data["mapa"]
	var mw := float(world.grid.width) * TILE
	var mh := float(world.grid.height) * TILE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Ríos (orillas en tierra + agua animada por shader)
	for rv in mapa.get("rios", []):
		var rpts: Array = rv["puntos"]
		var hw := float(rv.get("ancho", 4.0)) * 0.5 * TILE
		for k in rpts.size() - 1:
			var p0 := Vector2(rpts[k][0], rpts[k][1]) * TILE
			var p1 := Vector2(rpts[k + 1][0], rpts[k + 1][1]) * TILE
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
	wsm.set_shader_parameter("fog_tex", _fog_tex)
	wmi.material_override = wsm
	add_child(wmi)

	# Carreteras (asfalto principal y caminos de tierra) + utilería urbana
	var b_rects: Array[Rect2] = []
	for b in world.buildings:
		var r: Rect2i = b["rect"]
		b_rects.append(Rect2(Vector2(r.position), Vector2(r.size)).grow(2.2))
	var prop_places: Array[Vector2] = []
	var c0 := world.central_pos()
	var carreteras: Array = mapa.get("carreteras", []).duplicate()
	if carreteras.is_empty():
		for pt in mapa["puntos"]:
			carreteras.append({"tipo": "tierra", "puntos": [[world.grid.central.x, world.grid.central.y], pt["pos"]]})
	for rd in carreteras:
		var pts_raw: Array = rd["puntos"]
		var paved := str(rd.get("tipo", "tierra")) == "asfalto"
		var hw := 1.55 if paved else 0.88
		var road_col := Color(0.17, 0.18, 0.20) if paved else Color(0.42, 0.34, 0.23)
		var y := 0.028 if paved else 0.024
		for idx in pts_raw.size() - 1:
			var a0 := Vector2(pts_raw[idx][0], pts_raw[idx][1]) * TILE
			var b0 := Vector2(pts_raw[idx + 1][0], pts_raw[idx + 1][1]) * TILE
			var dir := b0 - a0
			var perp := dir.orthogonal().normalized()
			var steps := maxi(10, int(dir.length() / (TILE * 2.5)))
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
					var mid2 := pts[k].lerp(pts[k + 1], 0.5) / TILE
					var tang := (pts[k + 1] - pts[k]).normalized()
					var side_p := mid2 + tang.orthogonal() * (1.45 if rng.randf() < 0.5 else -1.45)
					if side_p.distance_to(c0) > world.grid.build_radius + 4.0 and not world.is_water_pos(side_p):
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
							pnode.position = Vector3(side_p.x * TILE, 0.0, side_p.y * TILE)
							pnode.rotation.y = atan2(tang.x, tang.y) + rng.randf_range(-0.22, 0.22)
							pnode.visible = false
							add_child(pnode)
							_road_props.append({"node": pnode, "cell": world.cell_of(side_p)})

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Art.vcolor_material()
	add_child(mi)

	# Puentes sobre el río
	for br in mapa.get("puentes", []):
		var bp := Vector2(br["pos"][0], br["pos"][1]) * TILE
		var bw := float(br.get("largo", 6.0)) * TILE
		var bd := float(br.get("ancho", 3.2)) * TILE
		var bridge := Node3D.new()
		bridge.position = Vector3(bp.x, 0.0, bp.y)
		bridge.rotation_degrees.y = float(br.get("angulo", 0.0))
		bridge.add_child(Art._box_node(Vector3(bw, 0.24, bd), Color(0.38, 0.37, 0.35), Vector3(0, 0.12, 0), 0.9))
		bridge.add_child(Art._box_node(Vector3(bw, 0.45, 0.24), Color(0.45, 0.34, 0.22), Vector3(0, 0.36, bd * 0.5 - 0.12)))
		bridge.add_child(Art._box_node(Vector3(bw, 0.45, 0.24), Color(0.45, 0.34, 0.22), Vector3(0, 0.36, -bd * 0.5 + 0.12)))
		add_child(bridge)

	# Etiquetas de distritos/POI visibles al explorar
	for pt in mapa["puntos"]:
		if pt.has("nombre"):
			var lbl := Label3D.new()
			lbl.text = str(pt["nombre"]).to_upper()
			var p2 := Vector2(pt["pos"][0], pt["pos"][1])
			lbl.position = Vector3(p2.x * TILE, 5.2, p2.y * TILE)
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lbl.font_size = 54
			lbl.pixel_size = 0.03
			lbl.modulate = Color(0.95, 0.9, 0.72, 0.9)
			lbl.outline_size = 10
			lbl.visible = false
			add_child(lbl)
			_poi_labels.append({"node": lbl, "cell": Vector2i(int(p2.x), int(p2.y))})

func _make_buildings() -> void:
	for b in world.buildings:
		var binfo := Art.create_building(b["rect"], b["lugar"], TILE)
		add_child(binfo["root"])
		_building_nodes.append(binfo)

func _make_decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var g := world.grid
	var mapa: Dictionary = world.data["mapa"]
	var rects: Array[Rect2] = []
	for b in world.buildings:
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
		_decor_by_kind[kind].append({"p": p, "s": rng.randf_range(0.85, 1.35), "yaw": rng.randf() * TAU, "vis": -1})

	for kind in _decor_by_kind:
		var list: Array = _decor_by_kind[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Art.decor_mesh(kind)
		mm.instance_count = list.size()
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = Art.vcolor_material()
		add_child(mmi)
		_decor_mm[kind] = mmi

func _make_zombies_mm() -> void:
	_zombie_mm.clear()
	var sw := world.swarm
	for k in sw.type_ids.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Art.zombie_mesh(k, sw.type_ids[k])
		mm.instance_count = MAX_ZOMBIES_PER_KIND
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = Art.vcolor_material()
		add_child(mmi)
		_zombie_mm.append(mmi)

func _make_decals_mm() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Art.disc_mesh()
	mm.instance_count = MAX_DECALS
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var dmat := StandardMaterial3D.new()
	dmat.vertex_color_use_as_albedo = true
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mmi.material_override = dmat
	add_child(mmi)
	_decal_mm = mmi

func _make_sites_and_recruits() -> void:
	for st in world.sites:
		var sn := Art.create_site_marker("Sitio: %s" % st["nombre"])
		sn["root"].position = Vector3(st["pos"].x * TILE, 0.0, st["pos"].y * TILE)
		add_child(sn["root"])
		_site_nodes[st["id"]] = sn
	for r in world.recruits:
		var rn := Art.create_person(Color(0.55, 0.55, 0.5), Color(0.3, 0.25, 0.2), "Superviviente", true)
		rn["root"].position = Vector3(r["pos"].x * TILE, 0.0, r["pos"].y * TILE)
		add_child(rn["root"])
		_recruit_nodes[r["id"]] = rn

func _make_communities() -> void:
	_community_nodes.clear()
	for comm in world.communities:
		var cn := Art.create_community_camp(comm, TILE)
		cn["root"].position = Vector3(comm["pos"].x * TILE, 0.0, comm["pos"].y * TILE)
		add_child(cn["root"])
		_community_nodes.append(cn)

func _make_overlays() -> void:
	_radius_root = Node3D.new()
	add_child(_radius_root)

	_build_grid_mesh = MeshInstance3D.new()
	_build_grid_mesh.visible = false
	add_child(_build_grid_mesh)

	_hover_box = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(TILE * 0.96, 0.14, TILE * 0.96)
	_hover_box.mesh = bm
	_hover_mat = StandardMaterial3D.new()
	_hover_mat.albedo_color = Color(0.3, 1.0, 0.4, 0.45)
	_hover_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hover_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hover_box.material_override = _hover_mat
	_hover_box.visible = false
	add_child(_hover_box)

	_hover_lbl = Label3D.new()
	_hover_lbl.position = Vector3(0, 1.5, 0)
	_hover_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hover_lbl.font_size = 34
	_hover_lbl.pixel_size = 0.015
	_hover_lbl.outline_size = 7
	_hover_box.add_child(_hover_lbl)

	_range_ring = MeshInstance3D.new()
	_range_ring.mesh = Art.ring_mesh(0.96, 1.0, 64)
	_range_ring.material_override = Art.mat(Color(0.35, 0.9, 1.0, 0.55), 1.0, 0.0, true)
	_range_ring.visible = false
	add_child(_range_ring)

	_path_imm = ImmediateMesh.new()
	_path_mesh = MeshInstance3D.new()
	_path_mesh.mesh = _path_imm
	_path_mesh.material_override = Art.mat(Color(0.45, 1.0, 0.6, 0.6), 1.0, 0.0, true)
	_path_mesh.visible = false
	add_child(_path_mesh)

	for _k in 16:
		var zb := Art._make_hp_bar(1.15, 0.0)
		zb["root"].visible = false
		add_child(zb["root"])
		_zombie_bars.append(zb)

	_wave_marker = Node3D.new()
	var wmat := Art.mat(Color(1.0, 0.25, 0.2, 0.85), 0.5, 0.0, true, Color(1.0, 0.2, 0.15), 1.4)
	var arrow := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Art._tri(st, Vector3(0.0, 0.15, 1.5), Vector3(-1.3, 0.15, -1.1), Vector3(1.3, 0.15, -1.1), Color.WHITE)
	st.generate_normals()
	arrow.mesh = st.commit()
	arrow.material_override = wmat
	_wave_marker.add_child(arrow)
	_wave_lbl = Label3D.new()
	_wave_lbl.position = Vector3(0.0, 2.2, 0.0)
	_wave_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_wave_lbl.font_size = 42
	_wave_lbl.pixel_size = 0.018
	_wave_lbl.modulate = Color(1.0, 0.35, 0.3)
	_wave_lbl.outline_size = 9
	_wave_marker.add_child(_wave_lbl)
	_wave_marker.visible = false
	add_child(_wave_marker)

	_aim_reticle = Node3D.new()
	_aim_reticle_mat = StandardMaterial3D.new()
	_aim_reticle_mat.albedo_color = Color(0.42, 0.96, 0.72, 0.9)
	_aim_reticle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_reticle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_reticle_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ret_ring := MeshInstance3D.new()
	ret_ring.mesh = Art.ring_mesh(0.42, 0.54, 24)
	ret_ring.material_override = _aim_reticle_mat
	_aim_reticle.add_child(ret_ring)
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
		tm.material_override = _aim_reticle_mat
		_aim_reticle.add_child(tm)
	_aim_reticle.visible = false
	add_child(_aim_reticle)

	_aim_line = MeshInstance3D.new()
	var al_bm := BoxMesh.new()
	al_bm.size = Vector3(0.045, 0.035, 1.0)
	_aim_line.mesh = al_bm
	_aim_line_mat = StandardMaterial3D.new()
	_aim_line_mat.albedo_color = Color(0.42, 0.96, 0.72, 0.45)
	_aim_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_aim_line.material_override = _aim_line_mat
	_aim_line.visible = false
	add_child(_aim_line)

func _make_selection_overlay() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 0
	add_child(cl)
	_sel_ctrl = Control.new()
	_sel_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sel_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sel_ctrl.draw.connect(_draw_selection_box)
	cl.add_child(_sel_ctrl)

func _draw_selection_box() -> void:
	if not _boxing:
		return
	var mp := get_viewport().get_mouse_position()
	var rect := Rect2(_box_screen_start, mp - _box_screen_start).abs()
	_sel_ctrl.draw_rect(rect, Color(0.4, 0.8, 1.0, 0.16))
	_sel_ctrl.draw_rect(rect, Color(0.4, 0.8, 1.0, 0.92), false, 1.5)

# ------------------------------------------------------------------ API cámara / selección

func set_zoom(factor: float) -> void:
	_cam_dist = clampf(25.0 / maxf(factor, 0.2), CAM_MIN_DIST, CAM_MAX_DIST)
	_cam_dist_target = _cam_dist
	_apply_camera_rig()

func camera_center() -> Vector2:
	return Vector2(_cam_pivot.position.x / TILE, _cam_pivot.position.z / TILE)

func camera_view_rect() -> Rect2:
	if _cam == null or get_viewport() == null:
		return Rect2(camera_center() - Vector2(12, 8), Vector2(24, 16))
	var vp := get_viewport().get_visible_rect().size
	var ground := Plane(Vector3.UP, 0.0)
	var min_x := INF
	var min_z := INF
	var max_x := -INF
	var max_z := -INF
	for corner in [Vector2.ZERO, Vector2(vp.x, 0), Vector2(vp.x, vp.y), Vector2(0, vp.y)]:
		var ro := _cam.project_ray_origin(corner)
		var rd := _cam.project_ray_normal(corner)
		var hit: Variant = ground.intersects_ray(ro, rd)
		if hit != null:
			var p3: Vector3 = hit
			min_x = minf(min_x, p3.x / TILE)
			max_x = maxf(max_x, p3.x / TILE)
			min_z = minf(min_z, p3.z / TILE)
			max_z = maxf(max_z, p3.z / TILE)
	if min_x == INF or max_x - min_x > 140.0 or max_z - min_z > 140.0:
		var c := camera_center()
		var span := _cam_dist * 0.75 / TILE
		return Rect2(c - Vector2(span * 1.4, span), Vector2(span * 2.8, span * 2.0))
	return Rect2(Vector2(min_x, min_z), Vector2(max_x - min_x, max_z - min_z))

func center_on(tile_pos: Vector2) -> void:
	_follow_cam = false
	_cam_pivot.position = Vector3(tile_pos.x * TILE, 0.0, tile_pos.y * TILE)

func focus_character(id: int, enable_follow: bool = true) -> void:
	if world == null or id < 0 or id >= world.chars.size() or not world.chars[id].alive:
		return
	var p := world.chars[id].pos
	_cam_pivot.position = Vector3(p.x * TILE, 0.0, p.y * TILE)
	_follow_cam = enable_follow

func clear_manual_input() -> void:
	_firing_held = false
	_boxing = false
	_box_double_click = false
	_box_additive = false
	_panning = false
	_rotating = false
	_drag_building = false
	_drag_upgrading = false
	_last_drag_cell = Vector2i(-999, -999)
	if world != null:
		world.manual_move_dir = Vector2.ZERO

## Orden directa desde el minimapa (clic derecho): mover o avanzar atacando sin capturar entidades bajo el cursor 3D.
func order_move_at(t: Vector2, attack_move: bool = false, queue: bool = false) -> void:
	if world == null or input_blocked:
		return
	var ids: Array = []
	for c in selected_chars():
		ids.append(c.id)
	if ids.is_empty():
		var ch := active_controlled()
		if ch != null:
			selected = [ch.id]
			ids.append(ch.id)
		else:
			flash("No hay personajes vivos")
			return
	var move_ids: Array = []
	for cid in ids:
		if int(cid) == controlled_id or world.chars[int(cid)].follow_id != controlled_id:
			move_ids.append(int(cid))
	if move_ids.is_empty():
		move_ids = ids
	if attack_move:
		world.cmd_attack_move(move_ids, t, queue)
		if queue:
			flash("Orden encolada")
	else:
		world.cmd_move(move_ids, t, queue)
		if queue:
			flash("Punto de ruta encolado")

func active_controlled() -> Character:
	if world == null:
		return null
	if controlled_id >= 0 and controlled_id < world.chars.size() and world.chars[controlled_id].alive:
		return world.chars[controlled_id]
	for ch in world.alive_chars():
		controlled_id = ch.id
		if not selected.has(ch.id):
			selected.append(ch.id)
		_sync_followers_to_principal()
		return ch
	return null

func flash(text: String) -> void:
	_msg = text
	_msg_t = 2.5

func selected_chars() -> Array[Character]:
	var out: Array[Character] = []
	for id in selected:
		if id >= 0 and id < world.chars.size() and world.chars[id].alive:
			out.append(world.chars[id])
	return out

func _sync_followers_to_principal() -> void:
	if world == null:
		return
	for ch in world.chars:
		if not ch.alive:
			continue
		if ch.id == controlled_id:
			if ch.follow_id >= 0 or ch.order["type"] == "follow":
				world.cmd_follow(ch.id, -1)
		elif selected.has(ch.id):
			if ch.follow_id != controlled_id:
				world.cmd_follow(ch.id, controlled_id)
		else:
			if ch.follow_id >= 0 or ch.order["type"] == "follow":
				world.cmd_follow(ch.id, -1)

func focus_principal(id: int) -> void:
	if world == null or id < 0 or id >= world.chars.size() or not world.chars[id].alive:
		return
	if selected.has(id) and selected.size() > 1:
		controlled_id = id
		_sync_followers_to_principal()
	else:
		selected = [id]
		controlled_id = id
		_sync_followers_to_principal()
	focus_character(id, true)

func select_only(id: int) -> void:
	focus_principal(id)

func toggle_follower(id: int) -> void:
	if world == null or id < 0 or id >= world.chars.size() or not world.chars[id].alive:
		return
	var principal := active_controlled()
	if principal == null:
		focus_principal(id)
		return
	if id == controlled_id:
		var alive_sel: Array[int] = []
		for sid in selected:
			if sid != id and sid >= 0 and sid < world.chars.size() and world.chars[sid].alive:
				alive_sel.append(sid)
		if not alive_sel.is_empty():
			selected.erase(id)
			world.cmd_follow(id, -1)
			controlled_id = alive_sel[0]
			_sync_followers_to_principal()
			focus_character(controlled_id, true)
		else:
			focus_character(id, true)
		return
	if selected.has(id):
		selected.erase(id)
		world.cmd_follow(id, -1)
	else:
		if not selected.has(controlled_id):
			selected.append(controlled_id)
		selected.append(id)
		world.cmd_follow(id, controlled_id)

func toggle_select(id: int) -> void:
	toggle_follower(id)

func set_build_piece(id: String) -> void:
	demolish = false
	upgrade_mode = false
	build_piece = "" if build_piece == id else id

func set_demolish(on: bool) -> void:
	build_piece = ""
	upgrade_mode = false
	demolish = on

func set_upgrade_mode(on: bool) -> void:
	build_piece = ""
	demolish = false
	upgrade_mode = on

func pick_catalog_piece(id: String, slot: int = -1) -> void:
	if not world.grid.defs.has(id):
		return
	if slot >= 0 and slot < hotbar.size():
		hotbar[slot] = id
	elif not hotbar.has(id) and not hotbar.is_empty():
		hotbar[_hotbar_cursor % hotbar.size()] = id
		_hotbar_cursor = (_hotbar_cursor + 1) % hotbar.size()
	hotbar_changed.emit()
	demolish = false
	upgrade_mode = false
	build_piece = id

func assign_hotbar_slot(slot: int, id: String) -> void:
	if slot < 0 or slot >= hotbar.size() or not world.grid.defs.has(id):
		return
	hotbar[slot] = id
	hotbar_changed.emit()

func repair_damaged_selected() -> void:
	var ids: Array = []
	for c in selected_chars():
		ids.append(c.id)
	_report(world.cmd_repair_damaged(ids))

func hold_selected() -> void:
	var ids: Array = []
	for c in selected_chars():
		ids.append(c.id)
	if ids.is_empty():
		flash("Seleccioná un personaje (clic izquierdo)")
		return
	world.cmd_hold(ids)
	for id in ids:
		if int(id) != controlled_id:
			selected.erase(id)
	flash("Posición de guardia activada")

func cycle_base_focus() -> void:
	var bases: Array = [{"name": "Base Central", "pos": world.central_pos()}]
	for s in world.sites:
		if s["founded"]:
			bases.append({"name": "Puesto: %s" % s["nombre"], "pos": s["pos"]})
	if camera_center().distance_to(bases[0]["pos"]) > 6.0 and _base_focus_idx == 0:
		center_on(bases[0]["pos"])
		flash(bases[0]["name"])
		return
	_base_focus_idx = (_base_focus_idx + 1) % bases.size()
	var target: Dictionary = bases[_base_focus_idx]
	center_on(target["pos"])
	flash(target["name"])

func current_flash() -> String:
	return _msg if _msg_t > 0.0 else ""

func is_flashlight_on() -> bool:
	return _flashlight_on

# ------------------------------------------------------------------ entrada 3D

func _mouse_tile() -> Vector2:
	if _cam == null:
		return camera_center()
	var mp := get_viewport().get_mouse_position()
	var ro := _cam.project_ray_origin(mp)
	var rd := _cam.project_ray_normal(mp)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ro, rd)
	if hit != null and rd.y < -0.015:
		var p3: Vector3 = hit
		if Vector2(p3.x - _cam_pivot.position.x, p3.z - _cam_pivot.position.z).length() <= 120.0:
			return Vector2(p3.x / TILE, p3.z / TILE)
	var hdir := Vector2(rd.x, rd.z)
	if hdir.length_squared() > 0.0001:
		return camera_center() + hdir.normalized() * 32.0
	return camera_center()

func _unhandled_input(e: InputEvent) -> void:
	if world == null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		_on_key(e)
	elif e is InputEventMouseButton:
		_on_mouse_button(e)
	elif e is InputEventMouseMotion:
		if _rotating:
			_cam_yaw -= e.relative.x * 0.006
			_cam_pitch = clampf(_cam_pitch - e.relative.y * 0.25, CAM_MIN_PITCH, CAM_MAX_PITCH)
			_cam_pitch_target = _cam_pitch
			_apply_camera_rig()
		elif _panning:
			var yaw_b := Basis(Vector3.UP, _cam_yaw)
			var right := yaw_b * Vector3.RIGHT
			var fwd := yaw_b * Vector3.BACK
			var speed_scale := maxf(_cam_dist * 0.0015, 0.012)
			_cam_pivot.position -= (right * e.relative.x + fwd * e.relative.y) * speed_scale

func _on_key(e: InputEventKey) -> void:
	if hard_input_blocked:
		return
	var k := e.keycode
	if input_blocked:
		if k == GameSettings.key_of("build_menu") or k == KEY_TAB:
			build_menu_toggled.emit()
		elif k == GameSettings.key_of("equip"):
			equipment_toggled.emit()
		elif k == GameSettings.key_of("tactical_map"):
			tactical_map_toggled.emit()
		elif k == GameSettings.key_of("help"):
			help_toggled.emit()
		return
	if k >= KEY_1 and k <= KEY_9:
		var i := k - KEY_1
		if e.ctrl_pressed:
			_groups[i] = selected.duplicate()
			flash("Grupo %d guardado (Alt+%d para llamarlo)" % [i + 1, i + 1])
			get_viewport().set_input_as_handled()
		elif e.alt_pressed:
			if _groups.has(i):
				selected.clear()
				for id in _groups[i]:
					if int(id) < world.chars.size() and world.chars[int(id)].alive:
						selected.append(int(id))
				if not selected.is_empty() and not selected.has(controlled_id):
					controlled_id = selected[0]
				_sync_followers_to_principal()
				if active_controlled() != null:
					focus_character(controlled_id, true)
			get_viewport().set_input_as_handled()
		elif i < hotbar.size():
			set_build_piece(hotbar[i])
			get_viewport().set_input_as_handled()
	elif k >= KEY_F1 and k <= KEY_F6:
		var i := k - KEY_F1
		if i < world.chars.size() and world.chars[i].alive:
			if e.shift_pressed:
				toggle_follower(i)
			else:
				focus_principal(i)
			get_viewport().set_input_as_handled()
	elif k == KEY_Y and not e.ctrl_pressed and not e.alt_pressed:
		var ch := active_controlled()
		if ch != null:
			if e.shift_pressed:
				_follow_cam = not _follow_cam
				flash("Seguir a %s: %s" % [ch.char_name, "Sí" if _follow_cam else "No"])
			else:
				focus_character(ch.id, true)
			get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("demolish"):
		set_demolish(not demolish)
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("upgrade"):
		set_upgrade_mode(not upgrade_mode)
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("build_menu") or k == KEY_TAB:
		build_menu_toggled.emit()
		get_viewport().set_input_as_handled()
	elif k == KEY_ESCAPE:
		if build_piece != "" or demolish or upgrade_mode:
			build_piece = ""
			demolish = false
			upgrade_mode = false
			_drag_building = false
			_drag_upgrading = false
			get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("heal"):
		var healed := false
		var primary := active_controlled()
		if primary != null and primary.hp < primary.max_hp - 0.01:
			_report(world.cmd_heal(primary.id))
			healed = true
		if not healed:
			for c in selected_chars():
				if c.hp < c.max_hp - 0.01:
					_report(world.cmd_heal(c.id))
					healed = true
					break
		if not healed:
			if primary != null:
				_report(world.cmd_heal(primary.id))
			else:
				var sel := selected_chars()
				if not sel.is_empty():
					_report(world.cmd_heal(sel[0].id))
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("dodge"):
		if not input_blocked and not sim_paused:
			var ch := active_controlled()
			if ch != null:
				var d := _manual_move_vector()
				if d == Vector2.ZERO:
					var aim_d := _mouse_tile() - ch.pos
					d = aim_d.normalized() if aim_d.length_squared() > 0.001 else (_face.get(ch.id, Vector2.DOWN) as Vector2)
				var err := world.cmd_dodge(ch.id, d)
				if err == "sin_estamina":
					flash("Sin estamina para esquivar")
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("flashlight"):
		_flashlight_on = not _flashlight_on
		world.sfx.emit("click")
		flash("Linterna encendida" if _flashlight_on else "Linterna apagada")
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("repair"):
		repair_damaged_selected()
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("hold"):
		hold_selected()
		get_viewport().set_input_as_handled()
	elif k == KEY_0:
		_cam_yaw = 0.0
		if e.shift_pressed:
			_cam_pitch_target = CAM_RTS_PITCH
			_cam_dist_target = CAM_RTS_DIST
			flash("Cámara táctica")
		else:
			_cam_pitch_target = CAM_DEFAULT_PITCH
			_cam_dist_target = CAM_DEFAULT_DIST
			flash("Cámara RPG")
		_cam_pivot.rotation.y = _cam_yaw
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("equip"):
		equipment_toggled.emit()
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("tactical_map"):
		tactical_map_toggled.emit()
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("help"):
		help_toggled.emit()
		get_viewport().set_input_as_handled()
	elif k == KEY_A and e.ctrl_pressed:
		selected.clear()
		for c in world.alive_chars():
			selected.append(c.id)
		var ch := active_controlled()
		if ch != null and not selected.is_empty() and not selected.has(controlled_id):
			controlled_id = selected[0]
		_sync_followers_to_principal()
		if active_controlled() != null:
			focus_character(controlled_id, true)
		get_viewport().set_input_as_handled()
	elif k == KEY_HOME:
		_base_focus_idx = 0
		center_on(world.central_pos())
		get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("cycle_base"):
		cycle_base_focus()
		get_viewport().set_input_as_handled()

func _pick_char_at_screen(screen_mp: Vector2, max_px: float = 24.0) -> int:
	var best := -1
	var bd := max_px
	for c in world.alive_chars():
		var in_tower: bool = c.order["type"] == "operate" and world.grid.operators.get(c.order.get("i", -1), -1) == c.id
		if in_tower:
			continue
		var d := _screen_pos(c.pos, 0.85).distance_to(screen_mp)
		if d < bd:
			bd = d
			best = c.id
	return best

func _on_mouse_button(e: InputEventMouseButton) -> void:
	if input_blocked and e.pressed:
		return
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed:
				_cam_dist_target = clampf(_cam_dist_target / 1.12, CAM_MIN_DIST, CAM_MAX_DIST)
				get_viewport().set_input_as_handled()
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed:
				_cam_dist_target = clampf(_cam_dist_target * 1.12, CAM_MIN_DIST, CAM_MAX_DIST)
				get_viewport().set_input_as_handled()
		MOUSE_BUTTON_MIDDLE:
			if e.pressed:
				_rotating = e.shift_pressed
				_panning = not e.shift_pressed
				if _panning:
					_follow_cam = false
			else:
				_rotating = false
				_panning = false
			get_viewport().set_input_as_handled()
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				if build_piece != "" or demolish or upgrade_mode:
					_drag_building = build_piece != ""
					_drag_upgrading = upgrade_mode
					var mt := _mouse_tile()
					_last_drag_cell = Vector2i(floori(mt.x), floori(mt.y))
					_use_build_tool()
				elif e.shift_pressed:
					_boxing = true
					_box_double_click = e.double_click
					_box_additive = true
					_box_screen_start = get_viewport().get_mouse_position()
				else:
					var mp := get_viewport().get_mouse_position()
					var enemy_near := false
					for zi in world.swarm.count:
						var zp := world.swarm.pos[zi]
						if world.cell_visible(world.cell_of(zp)) and _screen_pos(zp, 0.85).distance_to(mp) < 28.0:
							enemy_near = true
							break
					if not enemy_near:
						for npc in world.npcs:
							if npc["alive"] and npc["faction"] == "hostil" and world.cell_visible(world.cell_of(npc["pos"])) and _screen_pos(npc["pos"], 0.85).distance_to(mp) < 28.0:
								enemy_near = true
								break
					var picked_c := -1 if enemy_near else _pick_char_at_screen(mp, 24.0)
					if picked_c >= 0 and (picked_c != controlled_id or not _follow_cam or camera_center().distance_to(world.chars[picked_c].pos) >= 1.5):
						_firing_held = false
						focus_principal(picked_c)
					elif not sim_paused:
						_firing_held = true
						var ch := active_controlled()
						if ch != null:
							world.cmd_manual_fire(ch.id, _mouse_tile())
				get_viewport().set_input_as_handled()
			else:
				_drag_building = false
				_drag_upgrading = false
				_last_drag_cell = Vector2i(-999, -999)
				_firing_held = false
				if _boxing:
					_boxing = false
					var add := _box_additive or e.shift_pressed
					_finish_selection(add, _box_double_click)
					_box_double_click = false
					_box_additive = false
		MOUSE_BUTTON_RIGHT:
			if e.pressed:
				_firing_held = false
				if _boxing:
					_boxing = false
					_box_double_click = false
					_box_additive = false
				if build_piece != "" or demolish or upgrade_mode:
					build_piece = ""
					demolish = false
					upgrade_mode = false
					_drag_building = false
					_drag_upgrading = false
					_last_drag_cell = Vector2i(-999, -999)
				else:
					_context_order(_mouse_tile(), e.shift_pressed, e.ctrl_pressed)
				get_viewport().set_input_as_handled()

func _report(err: String) -> void:
	if err == "":
		return
	var texts := {
		"sin_materiales": "Faltan materiales", "fuera_de_radio": "Fuera del radio de construcción", "ocupado": "Tile ocupado",
		"terreno_bloqueado": "No se puede construir sobre agua o muros del mapa",
		"fuera_del_mapa": "Fuera del mapa", "sin_personaje": "Seleccioná un personaje para construir esto",
		"sin_medicina": "No hay medicina", "vida_completa": "Ya tiene la vida completa", "no_es_de_puesto": "No es una defensa de puesto",
		"ya_reclutado": "Ya está reclutado", "no_domina": "No domina ese tipo de arma",
		"ya_fundado": "Ya hay un puesto ahí", "limite_puestos": "Alcanzaste el máximo de puestos",
		"sin_danios": "No hay estructuras dañadas", "sin_pieza": "No hay ninguna estructura ahí",
		"ya_mejorando": "Esa pieza ya se está mejorando", "nivel_maximo": "Ya está en su nivel máximo",
		"requiere_reparar": "Repará la estructura antes de mejorarla (%s o clic derecho)" % GameSettings.key_name("repair"),
		"requiere_banco": "Necesitás construir un Banco de munición",
		"muy_lejos": "Acercá un personaje al campamento para interactuar",
		"sin_recursos": "Recursos insuficientes", "hostil": "Esa comunidad es hostil",
	}
	flash(texts.get(err, err))

func _fmt_cost(d: Dictionary) -> String:
	var tags := {"madera": "mad", "piedra": "pie", "metal": "met", "comida": "com", "agua": "agu", "medicina": "med"}
	var parts: Array[String] = []
	for k in ["madera", "piedra", "metal", "comida", "agua", "medicina"]:
		var v := int(d.get(k, 0))
		if v > 0:
			parts.append("%d %s" % [v, tags.get(k, k)])
	for k in d:
		if not tags.has(k) and int(d[k]) > 0:
			parts.append("%d %s" % [int(d[k]), str(k)])
	return " · ".join(parts) if not parts.is_empty() else "Gratis"

func _use_build_tool() -> void:
	var t := _mouse_tile()
	var cell := Vector2i(floori(t.x), floori(t.y))
	if demolish:
		world.cmd_demolish(cell)
		return
	var ids: Array = []
	for c in selected_chars():
		ids.append(c.id)
	if upgrade_mode:
		_report(world.cmd_upgrade(ids, cell))
		return
	_report(world.cmd_build(ids, cell, build_piece))

func _screen_pos(tile_p: Vector2, height: float = 0.8) -> Vector2:
	var p3 := Vector3(tile_p.x * TILE, height, tile_p.y * TILE)
	if _cam.is_position_behind(p3):
		return Vector2(-99999, -99999)
	return _cam.unproject_position(p3)

func _finish_selection(additive: bool, select_screen_on_unit: bool = false) -> void:
	var end_px := get_viewport().get_mouse_position()
	var rect := Rect2(_box_screen_start, end_px - _box_screen_start).abs()
	var picked: Array[int] = []
	if rect.size.length() < 10.0:
		var best := -1
		var bd := 38.0
		for c in world.alive_chars():
			var d := _screen_pos(c.pos, 0.85).distance_to(end_px)
			if d < bd:
				bd = d
				best = c.id
		if best >= 0:
			if select_screen_on_unit:
				var vp_rect := get_viewport().get_visible_rect()
				for c in world.alive_chars():
					if vp_rect.has_point(_screen_pos(c.pos, 0.85)):
						picked.append(c.id)
			else:
				picked.append(best)
	else:
		for c in world.alive_chars():
			if rect.has_point(_screen_pos(c.pos, 0.85)):
				picked.append(c.id)
	if additive:
		if rect.size.length() < 10.0 and picked.size() == 1:
			toggle_follower(picked[0])
			return
		for id in picked:
			if not selected.has(id):
				selected.append(id)
	elif not picked.is_empty():
		selected = picked
	if not selected.is_empty() and not selected.has(controlled_id):
		controlled_id = selected[0]
	_sync_followers_to_principal()
	if not additive and not picked.is_empty():
		focus_character(controlled_id, true)

## Clic derecho: la orden depende de lo que hay bajo el cursor 3D (Shift = atacar en movimiento, Ctrl = encolar orden).
func _context_order(t: Vector2, attack_move: bool = false, queue: bool = false) -> void:
	var mp := get_viewport().get_mouse_position()
	var ids: Array = []
	for c in selected_chars():
		ids.append(c.id)
	if ids.is_empty():
		var ch := active_controlled()
		if ch != null:
			selected = [ch.id]
			ids.append(ch.id)
		else:
			if not attack_move:
				for comm in world.communities:
					if comm["alive"] and comm["faction"] != "hostil" and world.cell_explored(world.cell_of(comm["pos"])):
						if _screen_pos(comm["pos"], 1.0).distance_to(mp) < 34.0 or comm["pos"].distance_to(t) < 1.8:
							community_clicked.emit(comm["idx"])
							return
			flash("No hay personajes vivos")
			return
	var actor_ids: Array = ids.duplicate()
	if actor_ids.has(controlled_id):
		actor_ids.erase(controlled_id)
		actor_ids.push_front(controlled_id)
	var move_ids: Array = []
	for cid in actor_ids:
		if cid == controlled_id or world.chars[cid].follow_id != controlled_id:
			move_ids.append(cid)
	if move_ids.is_empty():
		move_ids = actor_ids
	if attack_move:
		world.cmd_attack_move(move_ids, t, queue)
		if queue:
			flash("Orden encolada")
		return
	var cell := world.cell_of(t)
	var sw := world.swarm
	var best_z := -1
	var bd_px := 30.0
	for i in sw.count:
		if world.cell_visible(world.cell_of(sw.pos[i])):
			var d_px := _screen_pos(sw.pos[i], 0.85).distance_to(mp)
			if d_px < bd_px:
				bd_px = d_px
				best_z = sw.uid[i]
	if best_z < 0:
		var bd := 0.9 * 0.9
		for i in sw.count:
			var d2 := (sw.pos[i] - t).length_squared()
			if d2 < bd and world.cell_visible(world.cell_of(sw.pos[i])):
				bd = d2
				best_z = sw.uid[i]
	if best_z >= 0:
		world.cmd_attack(ids, best_z, queue)
		return
	for npc in world.npcs:
		if npc["alive"] and npc["faction"] == "hostil" and world.cell_visible(world.cell_of(npc["pos"])):
			if _screen_pos(npc["pos"], 0.85).distance_to(mp) < 32.0 or npc["pos"].distance_to(t) < 1.1:
				world.cmd_attack_npc(ids, npc["id"], queue)
				return
	for cid in world.containers:
		var c: LootContainer = world.containers[cid]
		if c.is_body or world.cell_visible(world.cell_of(c.pos)):
			if _screen_pos(c.pos, 0.4).distance_to(mp) < 30.0 or c.pos.distance_to(t) < 0.95:
				world.cmd_loot(ids, cid, queue)
				return
	for r in world.recruits:
		if not r["taken"] and world.cell_visible(world.cell_of(r["pos"])) and (_screen_pos(r["pos"], 0.85).distance_to(mp) < 32.0 or r["pos"].distance_to(t) < 1.0):
			_report(world.cmd_recruit(actor_ids, r["id"]))
			return
	for npc in world.npcs:
		if npc["alive"] and world.cell_visible(world.cell_of(npc["pos"])):
			if _screen_pos(npc["pos"], 0.85).distance_to(mp) < 32.0 or npc["pos"].distance_to(t) < 1.1:
				if npc["faction"] == "hostil" or attack_move:
					world.cmd_attack_npc(ids, npc["id"], queue)
				else:
					community_clicked.emit(npc["cid"])
				return
	for comm in world.communities:
		if comm["alive"] and comm["faction"] != "hostil" and world.cell_explored(world.cell_of(comm["pos"])):
			if _screen_pos(comm["pos"], 1.0).distance_to(mp) < 34.0 or comm["pos"].distance_to(t) < 1.8:
				community_clicked.emit(comm["idx"])
				return
	for st in world.sites:
		if not st["founded"] and world.cell_explored(world.world_cell(st["pos"])) and (_screen_pos(st["pos"], 1.0).distance_to(mp) < 38.0 or st["pos"].distance_to(t) < 1.6):
			_report(world.cmd_found(actor_ids, st["id"], queue))
			return
	for nid in world.resource_nodes:
		var nd: Dictionary = world.resource_nodes[nid]
		if int(nd.get("amount", 0)) > 0 and world.cell_explored(world.cell_of(nd["pos"])):
			if _screen_pos(nd["pos"], 0.45).distance_to(mp) < 30.0 or nd["pos"].distance_to(t) < 1.0:
				world.cmd_gather(ids, nid, queue)
				return
	var g := world.grid
	var i := g.idx(cell.x, cell.y)
	if g.blueprints.has(i):
		world.cmd_help_build(ids, cell, queue)
		return
	if g.upgrades.has(i):
		world.cmd_help_upgrade(ids, cell, queue)
		return
	var pid := g.piece[i]
	if pid != "" and i != g.central_idx:
		if g.defs[pid].get("requiere_operador", false):
			var cur_op := int(g.operators.get(i, -1))
			var already_manned := cur_op >= 0 and cur_op < world.chars.size() and world.chars[cur_op].alive
			if already_manned:
				if g.hp[i] < g.max_hp(pid):
					world.cmd_repair(ids, cell, false, queue)
				else:
					flash("Puesto ocupado por %s" % world.chars[cur_op].char_name)
				return
			var op_id := int(actor_ids[0])
			if actor_ids.size() > 1:
				for cid in actor_ids:
					if int(cid) != controlled_id:
						op_id = int(cid)
						break
			var err_op := world.cmd_operate(op_id, cell)
			if err_op == "" and op_id != controlled_id:
				selected.erase(op_id)
			_report(err_op)
			return
		if g.hp[i] < g.max_hp(pid):
			world.cmd_repair(ids, cell, false, queue)
			return
	if pid == Grid.CENTRAL_ID and g.hp[i] < g.max_hp(pid):
		world.cmd_repair(ids, cell, false, queue)
		return
	world.cmd_move(move_ids, t, queue)
	if queue:
		flash("Punto de ruta encolado")

# ------------------------------------------------------------------ actualización 3D por frame

func _process(delta: float) -> void:
	if world == null:
		return
	_t += delta
	if (_drag_building or _drag_upgrading) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_drag_building = false
		_drag_upgrading = false
		_last_drag_cell = Vector2i(-999, -999)
	if _boxing and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_boxing = false
		_finish_selection(_box_additive, _box_double_click)
		_box_double_click = false
		_box_additive = false
	if (_rotating or _panning) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		_rotating = false
		_panning = false
	_update_manual_input()
	_update_camera(delta)
	var t := _mouse_tile()
	_hover = Vector2i(floori(t.x), floori(t.y))
	if not input_blocked and (_drag_building or _drag_upgrading) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _hover != _last_drag_cell and get_viewport() != null and get_viewport().gui_get_hovered_control() == null:
		if _drag_building and build_piece != "" and world.grid.defs.has(build_piece):
			_last_drag_cell = _hover
			if world.grid.defs[build_piece].get("tiempo_construccion", 0) <= 0:
				world.cmd_build([], _hover, build_piece)
			else:
				var ids: Array = []
				for c in selected_chars():
					ids.append(c.id)
				if not ids.is_empty():
					world.cmd_build(ids, _hover, build_piece, true)
		elif _drag_upgrading and upgrade_mode:
			_last_drag_cell = _hover
			var ids: Array = []
			for c in selected_chars():
				ids.append(c.id)
			if not ids.is_empty():
				world.cmd_upgrade(ids, _hover, true)
	if _msg_t > 0.0:
		_msg_t -= delta

	_frame_n += 1
	if world.fog_version != _fog_version:
		_update_fog_texture()
	_update_atmosphere(delta)
	_sync_buildings()
	_sync_pieces(delta)
	_sync_containers()
	_sync_resource_nodes()
	_sync_sites_and_recruits()
	_sync_communities_and_npcs()
	_sync_chars()
	_sync_zombies()
	_update_decals(delta)
	_update_fx(delta)
	_update_float_texts(delta)
	_update_ambient_fx(delta)
	_update_overlays()
	_sel_ctrl.queue_redraw()
	if _hit_pop_cd > 0.0:
		_hit_pop_cd -= delta
	if _cam != null:
		if _shake_amp > 0.005:
			_cam.h_offset = randf_range(-_shake_amp, _shake_amp)
			_cam.v_offset = randf_range(-_shake_amp, _shake_amp)
			_shake_amp = maxf(_shake_amp - delta * 1.4, 0.0)
		else:
			_cam.h_offset = 0.0
			_cam.v_offset = 0.0

func _update_atmosphere(delta: float) -> void:
	if _sun == null or _we_env == null:
		return
	var warn := world.wave_countdown() <= world.warning_time()
	var fury := float(mini(world.fury_level(), 4)) / 4.0
	var night := world.is_night()
	var df := world.day_fraction()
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

	var target_energy := (0.45 if night else 1.38) - fury * 0.12 + (0.07 * sin(_t * 4.0) if warn else 0.0)
	var target_amb_energy := 0.54 if night else 0.84
	var target_fog_density := 0.0042 if night else 0.0025

	var k := minf(delta * 2.2, 1.0)
	_sun.light_color = _sun.light_color.lerp(target_sun, k)
	_sun.light_energy = lerpf(_sun.light_energy, target_energy, k)
	_sun.rotation_degrees.x = lerpf(_sun.rotation_degrees.x, -38.0 - 24.0 * sin(df * PI), k)
	_we_env.ambient_light_color = _we_env.ambient_light_color.lerp(target_amb, k)
	_we_env.ambient_light_energy = lerpf(_we_env.ambient_light_energy, target_amb_energy, k)
	_we_env.fog_light_color = _we_env.fog_light_color.lerp(target_fog, k)
	_we_env.fog_density = lerpf(_we_env.fog_density, target_fog_density, k)
	if _sky_mat != null:
		var sky_top := Color(0.03, 0.05, 0.10) if night else Color(0.14, 0.25, 0.42)
		var sky_hor := Color(0.07, 0.10, 0.16) if night else Color(0.46, 0.54, 0.58)
		if dusk > 0.05:
			sky_top = sky_top.lerp(Color(0.28, 0.16, 0.24), dusk * 0.7)
			sky_hor = sky_hor.lerp(Color(0.88, 0.45, 0.25), dusk * 0.8)
		if warn or fury > 0.25:
			sky_hor = sky_hor.lerp(Color(0.55, 0.18, 0.16), fury * 0.35 + (0.3 if warn else 0.0))
		_sky_mat.sky_top_color = _sky_mat.sky_top_color.lerp(sky_top, k)
		_sky_mat.sky_horizon_color = _sky_mat.sky_horizon_color.lerp(sky_hor, k)
		_sky_mat.ground_horizon_color = _sky_mat.sky_horizon_color * 0.72

func _manual_move_vector() -> Vector2:
	var no_mod := not Input.is_key_pressed(KEY_CTRL) and not Input.is_key_pressed(KEY_ALT)
	var move_inp := Vector2(
		float(Input.is_key_pressed(KEY_RIGHT) or (no_mod and Input.is_key_pressed(KEY_D))) - float(Input.is_key_pressed(KEY_LEFT) or (no_mod and Input.is_key_pressed(KEY_A))),
		float(Input.is_key_pressed(KEY_DOWN) or (no_mod and Input.is_key_pressed(KEY_S))) - float(Input.is_key_pressed(KEY_UP) or (no_mod and Input.is_key_pressed(KEY_W))))
	if move_inp == Vector2.ZERO:
		return Vector2.ZERO
	var yaw_b := Basis(Vector3.UP, _cam_yaw)
	var m3 := yaw_b * Vector3(move_inp.x, 0.0, move_inp.y).normalized()
	return Vector2(m3.x, m3.z)

func _update_manual_input() -> void:
	var ch := active_controlled()
	if ch == null:
		world.set_manual_control(-1, Vector2.ZERO, false)
		_firing_held = false
		return
	if input_blocked:
		world.set_manual_control(ch.id, Vector2.ZERO, false)
		_firing_held = false
		return
	var move_dir := _manual_move_vector()
	var sprint := move_dir != Vector2.ZERO and Input.is_key_pressed(KEY_SHIFT)
	world.set_manual_control(ch.id, move_dir, sprint)
	if _firing_held:
		if sim_paused or build_piece != "" or demolish or upgrade_mode or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_firing_held = false
		else:
			world.cmd_manual_fire(ch.id, _mouse_tile())

func _update_camera(delta: float) -> void:
	if absf(_cam_dist - _cam_dist_target) > 0.005 or absf(_cam_pitch - _cam_pitch_target) > 0.01:
		var zk := minf(delta * 12.0, 1.0)
		_cam_dist = lerpf(_cam_dist, _cam_dist_target, zk)
		_cam_pitch = lerpf(_cam_pitch, _cam_pitch_target, zk)
		_apply_camera_rig()
	if not input_blocked and not Input.is_key_pressed(KEY_CTRL):
		var rot := float(Input.is_key_pressed(KEY_R)) - float(Input.is_key_pressed(KEY_Q))
		if rot != 0.0:
			_cam_yaw += rot * 1.8 * delta
			_cam_pivot.rotation.y = _cam_yaw
	if _follow_cam:
		var ch := active_controlled()
		if ch != null:
			var target3 := Vector3(ch.pos.x * TILE, 0.0, ch.pos.y * TILE)
			_cam_pivot.position = _cam_pivot.position.lerp(target3, minf(delta * 10.0, 1.0))
	if not input_blocked and not _panning and not _rotating and not _boxing and get_viewport() != null and get_viewport().gui_get_hovered_control() == null:
		var win := get_window()
		if win == null or win.has_focus():
			var vp := get_viewport().get_visible_rect().size
			var mp := get_viewport().get_mouse_position()
			if vp.x > 0.0 and vp.y > 0.0 and mp.x >= 0.0 and mp.y >= 0.0 and mp.x <= vp.x and mp.y <= vp.y:
				var edge := Vector2.ZERO
				if mp.x <= EDGE_PAN_PX:
					edge.x -= 1.0 - clampf(mp.x / EDGE_PAN_PX, 0.0, 1.0) * 0.45
				elif mp.x >= vp.x - EDGE_PAN_PX:
					edge.x += 1.0 - clampf((vp.x - mp.x) / EDGE_PAN_PX, 0.0, 1.0) * 0.45
				if mp.y <= EDGE_PAN_PX:
					edge.y -= 1.0 - clampf(mp.y / EDGE_PAN_PX, 0.0, 1.0) * 0.45
				elif mp.y >= vp.y - EDGE_PAN_PX:
					edge.y += 1.0 - clampf((vp.y - mp.y) / EDGE_PAN_PX, 0.0, 1.0) * 0.45
				if edge != Vector2.ZERO:
					_follow_cam = false
					var yaw_b := Basis(Vector3.UP, _cam_yaw)
					var move3 := yaw_b * Vector3(edge.x, 0.0, edge.y)
					_cam_pivot.position += move3 * (14.0 + _cam_dist * 0.7) * GameSettings.cam_speed * delta
	var max_x := float(world.grid.width) * TILE
	var max_z := float(world.grid.height) * TILE
	_cam_pivot.position.x = clampf(_cam_pivot.position.x, 0.0, max_x)
	_cam_pivot.position.z = clampf(_cam_pivot.position.z, 0.0, max_z)

func _update_fog_texture() -> void:
	_fog_version = world.fog_version
	var n := world.grid.width * world.grid.height
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data[i * 2] = 255 if world.explored[i] == 1 else 0
		data[i * 2 + 1] = 255 if world.visible[i] == 1 else 0
	_fog_img.set_data(world.grid.width, world.grid.height, false, Image.FORMAT_RG8, data)
	_fog_tex.update(_fog_img)
	_sync_decor_fog()

func _sync_decor_fog() -> void:
	for kind in _decor_by_kind:
		var list: Array = _decor_by_kind[kind]
		var mm: MultiMesh = _decor_mm[kind].multimesh
		for i in list.size():
			var d: Dictionary = list[i]
			var cell := world.cell_of(d["p"])
			var exp := world.cell_explored(cell)
			var vis_now := world.cell_visible(cell) if exp else false
			var state := 2 if vis_now else (1 if exp else 0)
			if int(d.get("vis", -1)) == state:
				continue
			d["vis"] = state
			if state == 0:
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			else:
				var s: float = d["s"]
				var b := Basis(Vector3.UP, d["yaw"]).scaled(Vector3(s, s, s))
				var pos3 := Vector3(d["p"].x * TILE, 0.0, d["p"].y * TILE)
				mm.set_instance_transform(i, Transform3D(b, pos3))
				var c := Color.WHITE if state == 2 else Color(0.45, 0.46, 0.52)
				mm.set_instance_color(i, c)

func _sync_buildings() -> void:
	var cam_pos2 := Vector2(_cam.global_position.x / TILE, _cam.global_position.z / TILE) if _cam != null else camera_center()
	var pch := active_controlled()
	var ch_pos2 := pch.pos if pch != null else camera_center()
	for binfo in _building_nodes:
		var br: Rect2i = binfo["rect"]
		var center_cell := Vector2i(br.position.x + br.size.x / 2, br.position.y + br.size.y / 2)
		var root: Node3D = binfo["root"]
		var exp_ok := world.cell_explored(center_cell)
		root.visible = exp_ok
		if not exp_ok:
			continue
		var inside := false
		var b_rect := Rect2(Vector2(br.position), Vector2(br.size))
		var r2 := b_rect.grow(1.0)
		for ch in world.chars:
			if ch.alive and r2.has_point(ch.pos):
				inside = true
				break
		var occluding := pch != null and not inside and Geometry2D.segment_intersects_rect(cam_pos2, ch_pos2, b_rect.grow(0.3))
		var rmat: StandardMaterial3D = binfo["roof_mat"]
		var col: Color = binfo["roof_col"]
		var vis := world.cell_visible(center_cell)
		var target_a := 0.08 if inside else (0.18 if occluding else 1.0)
		var shade := 1.0 if vis else 0.48
		rmat.albedo_color = Color(col.r * shade, col.g * shade, col.b * shade, target_a)
		if binfo.has("wall_mat"):
			var wmat: StandardMaterial3D = binfo["wall_mat"]
			var wcol: Color = binfo["wall_col"]
			var target_wall_a := 0.20 if inside else (0.28 if occluding else 1.0)
			var want_mode := BaseMaterial3D.TRANSPARENCY_ALPHA if target_wall_a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
			if wmat.transparency != want_mode:
				wmat.transparency = want_mode
			wmat.albedo_color = Color(wcol.r * shade, wcol.g * shade, wcol.b * shade, target_wall_a)

func _set_hp_bar(hp: Dictionary, ratio: float, col: Color) -> void:
	var root: Node3D = hp["root"]
	root.global_basis = _cam.global_basis
	var fill: MeshInstance3D = hp["fill"]
	var fmat: StandardMaterial3D = hp["mat"]
	var r := clampf(ratio, 0.0, 1.0)
	var w: float = hp["w"]
	fill.scale.x = maxf(r, 0.001)
	fill.position.x = -(1.0 - r) * w * 0.5
	fmat.albedo_color = col

func _sync_pieces(delta: float = 0.016) -> void:
	var g := world.grid
	if _grid_version != g.version:
		_grid_version = g.version
		# Eliminar piezas que ya no existen o cambiaron de tipo
		for i in _piece_nodes.keys():
			var pn: Dictionary = _piece_nodes[i]
			if g.piece[i] != pn.get("type_id", ""):
				pn["root"].queue_free()
				_piece_nodes.erase(i)
				_turret_aim.erase(i)
				_turret_aim_t.erase(i)
		for i in _blueprint_nodes.keys():
			if not g.blueprints.has(i):
				_blueprint_nodes[i]["root"].queue_free()
				_blueprint_nodes.erase(i)
		# Crear piezas nuevas
		for i in g.piece.size():
			var pid := g.piece[i]
			if pid != "":
				if not _piece_nodes.has(i):
					var cell := g.cell_of(i)
					var pn := Art.create_central(TILE) if pid == Grid.CENTRAL_ID else Art.create_piece(pid, TILE)
					pn["type_id"] = pid
					pn["root"].position = Vector3((cell.x + 0.5) * TILE, 0.0, (cell.y + 0.5) * TILE)
					add_child(pn["root"])
					_piece_nodes[i] = pn
			elif g.blueprints.has(i) and not _blueprint_nodes.has(i):
				var cell := g.cell_of(i)
				var bp := Art.create_blueprint(TILE)
				bp["root"].position = Vector3((cell.x + 0.5) * TILE, 0.0, (cell.y + 0.5) * TILE)
				add_child(bp["root"])
				_blueprint_nodes[i] = bp

	# Actualizar animaciones, barras de vida y progreso
	var cam_c := camera_center()
	for i in _piece_nodes:
		var pn: Dictionary = _piece_nodes[i]
		var pid: String = pn["type_id"]
		var cell := g.cell_of(i)
		var root: Node3D = pn["root"]
		root.visible = pid == Grid.CENTRAL_ID or pid == "puesto" or world.cell_explored(cell)
		if not root.visible:
			continue
		var near_cam := pid == Grid.CENTRAL_ID or Vector2(cell).distance_squared_to(cam_c) < 5600.0
		var ratio := g.hp[i] / g.max_hp(pid)
		var hp: Dictionary = pn["hp"]
		if pid == Grid.CENTRAL_ID:
			_set_hp_bar(hp, ratio, Color(0.95, 0.8, 0.25))
			if pn.has("flag"):
				(pn["flag"] as Node3D).rotation.y = sin(_t * 4.0) * 0.22
			if pn.has("flame1"):
				var fl := 1.0 + sin(_t * 11.0) * 0.16
				pn["flame1"].scale = Vector3(1.0, fl, 1.0)
				pn["flame2"].scale = Vector3(1.0, 1.0 + cos(_t * 14.0) * 0.2, 1.0)
				var base_e := 4.1 if world.is_night() else 2.2
				pn["light"].light_energy = base_e + sin(_t * 13.0) * 0.4
		else:
			hp["root"].visible = near_cam and ratio < 0.999
			if hp["root"].visible:
				var col := Color(0.35, 0.95, 0.3) if ratio > 0.4 else Color(1.0, 0.3, 0.2)
				_set_hp_bar(hp, ratio, col)
			if pid == "puesto" and pn.has("flag"):
				(pn["flag"] as Node3D).rotation.y = sin(_t * 4.0 + i) * 0.22
			elif pid == "foco" and pn.has("floodlight"):
				var flg: OmniLight3D = pn["floodlight"]
				flg.light_energy = 4.2 if world.is_night() else 0.35
				if pn.has("pool"):
					pn["pool"].visible = world.is_night()
			elif pid in ["torre_vigia", "torre_vigia_piedra"]:
				var manned := g.operators.has(i)
				if pn.has("op_head"):
					pn["op_head"].visible = manned
					if manned:
						pn["op_head"].material_override = _op_head_mats[int(g.operators[i]) % 6]
				if pn.has("op_q"):
					pn["op_q"].visible = not manned
					if not manned:
						pn["op_q"].modulate.a = 0.55 + 0.45 * sin(_t * 5.0)
			elif pid in ["torreta", "torreta_pesada"] and pn.has("head"):
				var aim_hold := float(_turret_aim_t.get(i, 0.0))
				if aim_hold > 0.0:
					_turret_aim_t[i] = maxf(aim_hold - delta, 0.0)
				var target_yaw: float = _turret_aim.get(i, INF)
				if aim_hold <= 0.0 and near_cam and (_frame_n + i) % 6 == 0:
					var pos2 := Vector2(cell) + Vector2(0.5, 0.5)
					var reach_t := float(g.defs[pid]["alcance"])
					var best_tpos := Vector2.ZERO
					var best_td2 := INF
					var u := world._nearest_visible_zombie(pos2, reach_t)
					if u >= 0:
						var zi := world.swarm.index_of(u)
						if zi >= 0:
							best_tpos = world.swarm.pos[zi]
							best_td2 = pos2.distance_squared_to(best_tpos)
					var hnpc := world._nearest_visible_hostile_npc(pos2, reach_t)
					if not hnpc.is_empty():
						var hp2: Vector2 = hnpc["pos"]
						var nd2 := pos2.distance_squared_to(hp2)
						if nd2 < best_td2:
							best_tpos = hp2
							best_td2 = nd2
					if best_td2 < INF:
						var dir := best_tpos - pos2
						target_yaw = atan2(dir.x, dir.y)
						_turret_aim[i] = target_yaw
				if target_yaw != INF:
					pn["head"].rotation.y = lerp_angle(pn["head"].rotation.y, target_yaw, 0.3)
			elif pid == "huerto" and pn.has("crops"):
				var crops: Array = pn["crops"]
				for k in crops.size():
					crops[k].rotation.z = sin(_t * 2.2 + k) * 0.08
			elif pid == "trampa_cuchillas" and pn.has("rotor"):
				(pn["rotor"] as Node3D).rotation.y = fposmod(_t * 6.0 + float(i), TAU)
			if pn.has("dmg_marks"):
				pn["dmg_marks"].visible = ratio < 0.68
			if pn.has("up"):
				var up_bar: Dictionary = pn["up"]
				if near_cam and g.upgrades.has(i):
					var up: Dictionary = g.upgrades[i]
					var need: float = float(g.defs[pid].get("tiempo_mejora", 1.5))
					up_bar["root"].visible = true
					_set_hp_bar(up_bar, clampf(up["progress"] / need, 0.0, 1.0), Color(0.45, 0.9, 1.0))
				else:
					up_bar["root"].visible = false

	for i in _blueprint_nodes:
		var bn: Dictionary = _blueprint_nodes[i]
		var bp: Dictionary = g.blueprints[i]
		var need: float = g.defs[bp["id"]].get("tiempo_construccion", 1.0)
		var prog := clampf(bp["progress"] / need, 0.0, 1.0)
		_set_hp_bar(bn["hp"], prog, Color(1.0, 0.85, 0.2))

func _sync_containers() -> void:
	for cid in _container_nodes.keys():
		if not world.containers.has(cid):
			_container_nodes[cid]["root"].queue_free()
			_container_nodes.erase(cid)
	for cid in world.containers:
		var c: LootContainer = world.containers[cid]
		if not _container_nodes.has(cid):
			if c.is_body:
				var body := Art.create_body()
				body.position = Vector3(c.pos.x * TILE, 0.0, c.pos.y * TILE)
				add_child(body)
				_container_nodes[cid] = {"root": body, "is_body": true}
			else:
				var cr := Art.create_crate(c.lugar)
				cr["root"].position = Vector3(c.pos.x * TILE, 0.0, c.pos.y * TILE)
				add_child(cr["root"])
				_container_nodes[cid] = cr
		var cn: Dictionary = _container_nodes[cid]
		var cell := world.cell_of(c.pos)
		var vis := world.cell_visible(cell) or (c.is_body and world.cell_explored(cell))
		cn["root"].visible = vis
		if vis and not c.is_body:
			var full := not c.is_empty()
			cn["ring"].visible = full
			if full:
				cn["rmat"].albedo_color.a = 0.35 + 0.25 * sin(_t * 3.0)
			if cn.has("box"):
				cn["box"].material_override = cn.get("full_mat", _crate_full_mat) if full else _crate_empty_mat

func _sync_resource_nodes() -> void:
	for nid in _node_meshes.keys():
		if not world.resource_nodes.has(nid):
			_node_meshes[nid]["root"].queue_free()
			_node_meshes.erase(nid)
	for nid in world.resource_nodes:
		var nd: Dictionary = world.resource_nodes[nid]
		if not _node_meshes.has(nid):
			var nm := Art.create_resource_node(str(nd["kind"]))
			nm["root"].position = Vector3(nd["pos"].x * TILE, 0.0, nd["pos"].y * TILE)
			add_child(nm["root"])
			_node_meshes[nid] = nm
		var nmesh: Dictionary = _node_meshes[nid]
		var cell := world.cell_of(nd["pos"])
		nmesh["root"].visible = int(nd.get("amount", 0)) > 0 and world.cell_explored(cell)

func _sync_sites_and_recruits() -> void:
	for pl in _poi_labels:
		pl["node"].visible = world.cell_explored(pl["cell"])
	for rp in _road_props:
		rp["node"].visible = world.cell_explored(rp["cell"])
	var cost_txt := _fmt_cost(world.next_outpost_cost())
	for st in world.sites:
		var sn: Dictionary = _site_nodes[st["id"]]
		var show: bool = not st["founded"] and world.cell_explored(world.world_cell(st["pos"]))
		sn["root"].visible = show
		if show:
			if sn.has("flag"):
				(sn["flag"] as Node3D).rotation.y = sin(_t * 3.5 + st["id"]) * 0.2
			sn["lbl"].text = "Sitio: %s (%s)" % [st["nombre"], cost_txt]
	for r in world.recruits:
		var rn: Dictionary = _recruit_nodes[r["id"]]
		rn["root"].visible = not r["taken"] and world.cell_visible(world.cell_of(r["pos"]))

func _sync_communities_and_npcs() -> void:
	for k in world.communities.size():
		if k >= _community_nodes.size():
			break
		var comm: Dictionary = world.communities[k]
		var cn: Dictionary = _community_nodes[k]
		var vis := world.cell_explored(world.cell_of(comm["pos"]))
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
				cn["flag"].rotation.y = sin(_t * 3.5 + k) * 0.2
				cn["flag_mat"].albedo_color = fcol
				cn["flag_mat"].emission = fcol * 0.4
			cn["light"].light_energy = (2.8 if world.is_night() else 1.2) if comm["alive"] else 0.0
	var active_ids := {}
	for npc in world.npcs:
		if not npc["alive"]:
			continue
		var nid: int = npc["id"]
		active_ids[nid] = true
		if not _npc_nodes.has(nid):
			var nn := Art.create_npc(npc["faction"], npc["is_raider"])
			add_child(nn["root"])
			_npc_nodes[nid] = nn
		var node_d: Dictionary = _npc_nodes[nid]
		var vis := world.cell_visible(world.cell_of(npc["pos"]))
		node_d["root"].visible = vis
		if vis:
			node_d["root"].position = Vector3(npc["pos"].x * TILE, 0.0, npc["pos"].y * TILE)
			var fcol := Art.faction_color(npc["faction"])
			node_d["lbl"].modulate = fcol
			var r_hp := float(npc["hp"]) / maxf(float(npc["max_hp"]), 1.0)
			node_d["hp"]["root"].visible = r_hp < 0.999
			if node_d["hp"]["root"].visible:
				_set_hp_bar(node_d["hp"], r_hp, fcol)
	for nid in _npc_nodes.keys():
		if not active_ids.has(nid):
			_npc_nodes[nid]["root"].queue_free()
			_npc_nodes.erase(nid)

func _sync_chars() -> void:
	while _char_nodes.size() < world.chars.size():
		var c := world.chars[_char_nodes.size()]
		var cn := Art.create_person(CHAR_COLORS[c.id % 6], HAIR_COLORS[c.id % 6], c.char_name, false)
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
		add_child(cn["root"])
		_char_nodes.append(cn)

	var dt := get_process_delta_time()
	for c in world.chars:
		var cn: Dictionary = _char_nodes[c.id]
		var root: Node3D = cn["root"]
		var in_tower: bool = c.alive and c.order["type"] == "operate" and world.grid.operators.get(c.order.get("i", -1), -1) == c.id
		root.visible = c.alive and not in_tower
		if not root.visible:
			if cn.has("flashlight"):
				(cn["flashlight"] as SpotLight3D).visible = false
			continue
		var last: Vector2 = _last_pos.get(c.id, c.pos)
		var d := c.pos - last
		_last_pos[c.id] = c.pos
		var moving := d.length() > 0.004
		_moving[c.id] = moving
		var f: Vector2 = _face.get(c.id, Vector2.DOWN)
		if c.id == controlled_id and not input_blocked:
			var aim_d := _mouse_tile() - c.pos
			if aim_d.length_squared() > 0.004:
				f = f.lerp(aim_d.normalized(), 0.55).normalized()
		elif moving:
			f = f.lerp(d.normalized(), 0.35).normalized()
		else:
			var u := world.swarm.nearest_uid(c.pos, 8.0)
			if u >= 0:
				var zi := world.swarm.index_of(u)
				if zi >= 0:
					f = f.lerp((world.swarm.pos[zi] - c.pos).normalized(), 0.4).normalized()
		_face[c.id] = f

		root.position = Vector3(c.pos.x * TILE, 0.0, c.pos.y * TILE)
		var rig: Node3D = cn["rig"]
		rig.rotation.y = atan2(f.x, f.y)

		var enc := world.is_encumbered(c)
		var dodge_fx: float = float(_char_dodge_t.get(c.id, 0.0))
		if dodge_fx > 0.0:
			dodge_fx = maxf(dodge_fx - dt, 0.0)
			_char_dodge_t[c.id] = dodge_fx
			rig.rotation.x = 0.42 * (dodge_fx / 0.24)
		else:
			rig.rotation.x = 0.11 if c.sprinting else (0.06 if (enc or c.fatigue >= 45.0) else 0.0)

		if cn.has("flashlight"):
			var fl: SpotLight3D = cn["flashlight"]
			fl.visible = (c.id == controlled_id) and _flashlight_on
			if fl.visible:
				fl.light_energy = 4.8 if world.is_night() else 2.0

		var cadence := 16.0 if c.sprinting else (7.8 if enc else 11.0)
		var phase := _t * cadence + float(c.id)
		var swing := sin(phase) * (0.75 if c.sprinting else (0.42 if enc else 0.55)) if moving else 0.0
		var rec: float = float(_char_recoil.get(c.id, 0.0))
		if rec > 0.0:
			rec = maxf(rec - dt * 4.5, 0.0)
			_char_recoil[c.id] = rec
		if cn.has("leg_l"):
			cn["leg_l"].rotation.x = swing
			cn["leg_r"].rotation.x = -swing
			cn["arm_l"].rotation.x = -swing * 0.7
		if cn.has("arm_r"):
			cn["arm_r"].rotation.x = -rec * 0.72
		rig.position.y = absf(sin(phase)) * (0.10 if c.sprinting else 0.07) if moving else 0.0

		var prev_hp: float = float(_char_prev_hp.get(c.id, c.hp))
		if c.hp > prev_hp + 2.0:
			_spawn_float_text(c.pos, "+%d HP" % int(round(c.hp - prev_hp)), Color(0.4, 1.0, 0.55))
		elif c.hp < prev_hp - 3.0 and world.cell_visible(world.cell_of(c.pos)):
			_spawn_float_text(c.pos, "-%d" % int(round(prev_hp - c.hp)), Color(1.0, 0.35, 0.3))
		_char_prev_hp[c.id] = c.hp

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

		var visual_wid := c.weapon
		if c.prefer_melee and visual_wid != "" and world.items.has(visual_wid) and world.items[visual_wid]["def"].has("municion"):
			visual_wid = ""
		if cn["weapon_id"] != visual_wid and cn.has("weapon_mesh"):
			cn["weapon_id"] = visual_wid
			var wm: MeshInstance3D = cn["weapon_mesh"]
			if visual_wid == "" or not world.items.has(visual_wid):
				wm.visible = false
			else:
				wm.visible = true
				_apply_weapon_visual(wm, visual_wid, world.items[visual_wid]["def"])

		var is_sel := selected.has(c.id)
		var is_pilot := c.id == controlled_id
		var is_hold: bool = c.order["type"] == "hold"
		cn["ring"].visible = is_sel or is_hold or is_pilot
		if cn["ring"].visible:
			cn["ring"].material_override = _ring_pilot_mat if is_pilot else (_ring_hold_mat if is_hold else _ring_sel_mat)
		var ratio := c.hp / c.max_hp
		_set_hp_bar(cn["hp"], ratio, Color(0.35, 0.95, 0.3) if ratio > 0.4 else Color(1.0, 0.35, 0.25))

		var work: Dictionary = cn["work"]
		var work_ratio := -1.0
		var work_col := Color(1.0, 0.88, 0.25)
		match c.order["type"]:
			"loot":
				if c.work > 0.0:
					work_ratio = c.work / world.bal["jugador"]["tiempo_saqueo"]
			"gather":
				if c.work > 0.0:
					work_ratio = c.work / World.NODE_GATHER_TIME
					work_col = Color(0.95, 0.72, 0.35)
			"build":
				var bi := int(c.order.get("i", -1))
				if world.grid.blueprints.has(bi):
					var bp: Dictionary = world.grid.blueprints[bi]
					work_ratio = bp["progress"] / maxf(float(world.grid.defs[bp["id"]].get("tiempo_construccion", 1.0)), 0.1)
			"upgrade":
				var ui := int(c.order.get("i", -1))
				if world.grid.upgrades.has(ui) and world.grid.piece[ui] != "":
					work_ratio = world.grid.upgrades[ui]["progress"] / maxf(float(world.grid.defs[world.grid.piece[ui]].get("tiempo_mejora", 1.5)), 0.1)
					work_col = Color(0.4, 0.9, 1.0)
			"repair":
				var ri := int(c.order.get("i", -1))
				if ri >= 0 and ri < world.grid.piece.size() and world.grid.piece[ri] != "":
					work_ratio = world.grid.hp[ri] / world.grid.max_hp(world.grid.piece[ri])
					work_col = Color(0.4, 0.95, 0.45)
		if work_ratio >= 0.0:
			work["root"].visible = true
			_set_hp_bar(work, work_ratio, work_col)
		else:
			work["root"].visible = false

func _apply_weapon_visual(wm: MeshInstance3D, wid: String, wd: Dictionary) -> void:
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

func _sync_zombies() -> void:
	var sw := world.swarm
	var n_kinds := _zombie_mm.size()
	var counts: Array[int] = []
	counts.resize(n_kinds)
	counts.fill(0)
	var c0 := world.central_pos()
	var bar_i := 0
	var cam_c := camera_center()
	_next_zpos.clear()
	for i in sw.count:
		var p := sw.pos[i]
		if not world.cell_visible(world.cell_of(p)):
			continue
		var k := sw.kind[i]
		if k < 0 or k >= n_kinds:
			continue
		var slot: int = counts[k]
		if slot >= MAX_ZOMBIES_PER_KIND:
			continue
		counts[k] = slot + 1
		var uid := sw.uid[i]
		var prev: Vector2 = _last_zpos.get(uid, p)
		var vel := p - prev
		_next_zpos[uid] = p
		var dir := vel if vel.length_squared() > 0.0001 else (c0 - p)
		var yaw := atan2(dir.x, dir.y)
		var phase := _t * (4.0 + sw.speed_mul[i] * 3.0) + float(uid) * 0.7
		var hit_t: float = float(_zombie_hit_t.get(uid, 0.0))
		var lurch := sin(phase) * 0.09 + (0.28 * (hit_t / 0.14) if hit_t > 0.0 else 0.0)
		var bob := absf(sin(phase)) * 0.06
		var s: float = sw.scale_of(i)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, lurch).scaled(Vector3(s, s, s))
		_zombie_mm[k].multimesh.set_instance_transform(slot, Transform3D(basis, Vector3(p.x * TILE, bob, p.y * TILE)))
		var zcol := Color(2.4, 0.65, 0.5) if hit_t > 0.0 else Color.WHITE
		_zombie_mm[k].multimesh.set_instance_color(slot, zcol)
		var max_z_hp := sw.max_hp_of(i)
		var boss := sw.is_boss(i)
		if bar_i < _zombie_bars.size() and (boss or (sw.hp[i] < max_z_hp and p.distance_squared_to(cam_c) < 400.0)):
			var zb: Dictionary = _zombie_bars[bar_i]
			zb["root"].visible = true
			zb["root"].position = Vector3(p.x * TILE, 1.68 * s, p.y * TILE)
			_set_hp_bar(zb, sw.hp[i] / max_z_hp, Color(1.0, 0.72, 0.15) if boss else Color(0.95, 0.25, 0.2))
			bar_i += 1
	var tmp := _last_zpos
	_last_zpos = _next_zpos
	_next_zpos = tmp
	for k in n_kinds:
		_zombie_mm[k].multimesh.visible_instance_count = counts[k]
	for b in range(bar_i, _zombie_bars.size()):
		_zombie_bars[b]["root"].visible = false

func _update_decals(delta: float) -> void:
	var sw := world.swarm
	for p in sw.death_log:
		if world.cell_visible(world.cell_of(p)):
			_decals.append({"p": p, "age": 0.0, "r": randf_range(0.45, 0.75)})
	sw.death_log.clear()
	for d in _decals:
		d["age"] += delta
	_decals = _decals.filter(func(d): return d["age"] < 30.0)
	if _decals.size() > MAX_DECALS:
		_decals = _decals.slice(_decals.size() - MAX_DECALS)
	var mm := _decal_mm.multimesh
	for i in _decals.size():
		var d: Dictionary = _decals[i]
		var r: float = d["r"]
		var a := clampf(1.0 - d["age"] / 30.0, 0.0, 1.0) * 0.65
		var pos3 := Vector3(d["p"].x * TILE, 0.02, d["p"].y * TILE)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(r, 1.0, r * 0.85)), pos3))
		mm.set_instance_color(i, Color(0.34, 0.03, 0.03, a))
	mm.visible_instance_count = _decals.size()

func _fx_box_mesh(sz: Vector3) -> BoxMesh:
	var key := "%d_%d_%d" % [roundi(sz.x * 100.0), roundi(sz.y * 100.0), roundi(sz.z * 100.0)]
	if _fx_box_meshes.has(key):
		return _fx_box_meshes[key]
	var bm := BoxMesh.new()
	bm.size = sz
	_fx_box_meshes[key] = bm
	return bm

func _fx_sphere_mesh(r: float) -> SphereMesh:
	var key := roundi(r * 100.0)
	if _fx_sphere_meshes.has(key):
		return _fx_sphere_meshes[key]
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	_fx_sphere_meshes[key] = sm
	return sm

func _fx_ring() -> Mesh:
	if _fx_ring_mesh == null:
		_fx_ring_mesh = Art.ring_mesh(0.92, 1.0, 36)
	return _fx_ring_mesh

func _acquire_fx_mat(col: Color, unshaded: bool = false, emit_col: Color = Color.BLACK, emit_e: float = 0.0, double_sided: bool = false) -> StandardMaterial3D:
	var m: StandardMaterial3D = _fx_mat_pool.pop_back() if not _fx_mat_pool.is_empty() else StandardMaterial3D.new()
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

func _acquire_fx_mesh(mesh: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi: MeshInstance3D
	if not _fx_mesh_pool.is_empty():
		mi = _fx_mesh_pool.pop_back()
		mi.rotation = Vector3.ZERO
		mi.scale = Vector3.ONE
		mi.visible = true
	else:
		mi = MeshInstance3D.new()
		add_child(mi)
	mi.mesh = mesh
	mi.material_override = mat
	return mi

func _on_shot_kind(from: Vector2, to: Vector2, kind: String) -> void:
	if kind == "turret":
		var fcell := world.cell_of(from)
		if world.grid.in_bounds(fcell.x, fcell.y):
			var fi := world.grid.idx(fcell.x, fcell.y)
			var d2 := to - from
			if d2.length_squared() > 0.001:
				_turret_aim[fi] = atan2(d2.x, d2.y)
				_turret_aim_t[fi] = 1.4
		if from.distance_to(camera_center()) < 16.0:
			_shake_amp = maxf(_shake_amp, 0.055)
	else:
		for ch in world.alive_chars():
			if ch.pos.distance_squared_to(from) < 0.2:
				_char_recoil[ch.id] = 1.0
				break
		if kind == "shotgun" and from.distance_to(camera_center()) < 16.0:
			_shake_amp = maxf(_shake_amp, 0.08)

	var p0 := Vector3(from.x * TILE, 1.15, from.y * TILE)
	var p1 := Vector3(to.x * TILE, 0.95, to.y * TILE)
	if kind != "melee":
		var d := p0.distance_to(p1)
		if d < 0.05:
			return
		var w := 0.095 if kind == "turret" else (0.08 if kind == "rifle" else (0.04 if kind in ["bow", "silenced"] else 0.065))
		var bcol := Color(0.55, 0.95, 1.0, 0.95) if kind == "turret" else (Color(0.82, 0.9, 0.7, 0.88) if kind == "bow" else (Color(0.75, 0.88, 0.96, 0.72) if kind == "silenced" else Color(1.0, 0.95, 0.55, 0.95)))
		var m := _acquire_fx_mat(bcol, true, bcol, 2.0 if kind == "silenced" else 3.0)
		var beam := _acquire_fx_mesh(_fx_box_mesh(Vector3(w, w, 1.0)), m)
		beam.global_position = (p0 + p1) * 0.5
		if Vector2(p1.x - p0.x, p1.z - p0.z).length() > 0.01:
			beam.look_at(p1, Vector3.UP)
		beam.scale = Vector3(1.0, 1.0, d)
		_fx_nodes.append({"node": beam, "mat": m, "pooled": true, "t": 0.0, "dur": 0.16 if kind == "bow" else (0.10 if kind == "silenced" else 0.13)})
		if not kind in ["bow", "silenced"]:
			var mm := _acquire_fx_mat(Color(1.0, 0.88, 0.45, 0.95), true, Color(1.0, 0.75, 0.25), 3.2)
			var muz := _acquire_fx_mesh(_fx_sphere_mesh(0.22 if kind == "shotgun" else 0.15), mm)
			muz.position = p0
			_fx_nodes.append({"node": muz, "mat": mm, "pooled": true, "t": 0.0, "dur": 0.07})
			if p0.distance_to(_cam_pivot.position) < 42.0:
				var flash_l := OmniLight3D.new()
				flash_l.light_color = Color(0.65, 0.9, 1.0) if kind == "turret" else Color(1.0, 0.82, 0.45)
				flash_l.light_energy = 3.0
				flash_l.omni_range = 6.5
				flash_l.position = p0
				add_child(flash_l)
				_fx_nodes.append({"node": flash_l, "light": flash_l, "t": 0.0, "dur": 0.07})
	else:
		var m := _acquire_fx_mat(Color(1.0, 0.72, 0.35, 0.92), true, Color(1.0, 0.48, 0.22), 2.2)
		var slash := _acquire_fx_mesh(_fx_box_mesh(Vector3(1.25, 0.07, 0.24)), m)
		slash.global_position = (p0 + p1) * 0.5
		if Vector2(p1.x - p0.x, p1.z - p0.z).length() > 0.01:
			slash.look_at(p1, Vector3.UP)
		slash.rotate_y(-0.6)
		_fx_nodes.append({"node": slash, "mat": m, "pooled": true, "spin_y": 9.5, "t": 0.0, "dur": 0.14})

func _on_day_changed(is_night: bool, _day_n: int) -> void:
	_flashlight_on = is_night

func _on_noise_emitted(origin: Vector2, radius: float) -> void:
	if _fx_nodes.size() > 160 or not world.cell_visible(world.cell_of(origin)):
		return
	var m := _acquire_fx_mat(Color(1.0, 0.86, 0.45, 0.42), true, Color.BLACK, 0.0, true)
	var ring := _acquire_fx_mesh(_fx_ring(), m)
	ring.position = Vector3(origin.x * TILE, 0.06, origin.y * TILE)
	ring.scale = Vector3(0.6, 1.0, 0.6)
	var max_s := clampf(radius * 0.28 * TILE, 3.0, 13.0)
	_fx_nodes.append({"node": ring, "mat": m, "pooled": true, "base_alpha": 0.42, "grow_to": max_s, "t": 0.0, "dur": 0.42})

func _on_char_dodged(cid: int, dir: Vector2) -> void:
	_char_dodge_t[cid] = 0.24
	if cid < 0 or cid >= world.chars.size() or _fx_nodes.size() > 160:
		return
	var p := world.chars[cid].pos
	var p3 := Vector3(p.x * TILE, 0.18, p.y * TILE)
	var bm := _fx_box_mesh(Vector3(0.16, 0.16, 0.16))
	for _k in 4:
		var m := _acquire_fx_mat(Color(0.68, 0.64, 0.56, 0.75))
		var sp := _acquire_fx_mesh(bm, m)
		sp.position = p3 + Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))
		var vel := Vector3(-dir.x * 1.4 + randf_range(-0.8, 0.8), randf_range(0.7, 1.5), -dir.y * 1.4 + randf_range(-0.8, 0.8))
		_fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": vel, "no_grav": true, "t": 0.0, "dur": 0.26})

func _on_trap_triggered(pos2: Vector2) -> void:
	if _fx_nodes.size() > 160 or not world.cell_visible(world.cell_of(pos2)):
		return
	var p3 := Vector3(pos2.x * TILE, 0.28, pos2.y * TILE)
	var bm := _fx_box_mesh(Vector3(0.12, 0.12, 0.12))
	for _k in 2:
		var m := _acquire_fx_mat(Color(0.95, 0.78, 0.35, 0.95), false, Color(1.0, 0.65, 0.2), 1.0)
		var sp := _acquire_fx_mesh(bm, m)
		sp.position = p3
		var vel := Vector3(randf_range(-1.8, 1.8), randf_range(1.6, 3.0), randf_range(-1.8, 1.8))
		_fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": vel, "t": 0.0, "dur": 0.24})

func _on_zombie_hit(pos2: Vector2, amount: float) -> void:
	if not world.cell_visible(world.cell_of(pos2)):
		return
	var uid := world.swarm.nearest_uid(pos2, 0.95)
	if uid >= 0:
		_zombie_hit_t[uid] = 0.14
	if amount >= 14.0 or _hit_pop_cd <= 0.0:
		var dmg_col := Color(1.0, 0.85, 0.25) if amount >= 28.0 else Color(1.0, 0.38, 0.32)
		_spawn_float_text(pos2, "-%d" % int(round(amount)), dmg_col)
		_hit_pop_cd = 0.06
	var p3 := Vector3(pos2.x * TILE, 0.9, pos2.y * TILE)
	var bm := _fx_box_mesh(Vector3(0.14, 0.14, 0.14))
	for _k in 3:
		var m := _acquire_fx_mat(Color(0.75, 0.06, 0.06, 0.95))
		var sp := _acquire_fx_mesh(bm, m)
		sp.position = p3
		var vel := Vector3(randf_range(-2.4, 2.4), randf_range(1.4, 3.4), randf_range(-2.4, 2.4))
		_fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": vel, "t": 0.0, "dur": 0.28})

func _on_piece_fx(cell: Vector2i, id: String, built: bool) -> void:
	if not world.cell_explored(cell):
		return
	if not built and Vector2(cell).distance_to(camera_center()) < 22.0:
		_shake_amp = maxf(_shake_amp, 0.22)
	var p3 := Vector3((cell.x + 0.5) * TILE, 0.6, (cell.y + 0.5) * TILE)
	var mat_id := str(world.grid.defs.get(id, {}).get("material", ""))
	var col := Color(0.75, 0.65, 0.45, 0.9) if built else Color(0.45, 0.3, 0.18, 0.95)
	if mat_id == "metal":
		col = Color(0.6, 0.65, 0.7, 0.95)
	elif mat_id == "piedra":
		col = Color(0.64, 0.64, 0.60, 0.95) if built else Color(0.46, 0.46, 0.44, 0.95)
	var bm := _fx_box_mesh(Vector3(0.2, 0.2, 0.2))
	for _k in 6:
		var m := _acquire_fx_mat(col)
		var sp := _acquire_fx_mesh(bm, m)
		sp.position = p3
		var vel := Vector3(randf_range(-2.6, 2.6), randf_range(1.8, 4.2), randf_range(-2.6, 2.6))
		_fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": vel, "t": 0.0, "dur": 0.42})

func _recycle_float_label(lbl: Label3D) -> void:
	if _float_label_pool.size() < 32:
		lbl.visible = false
		_float_label_pool.append(lbl)
	else:
		lbl.queue_free()

func _spawn_float_text(pos2: Vector2, txt: String, col: Color) -> void:
	if _float_texts.size() > 24:
		var old: Dictionary = _float_texts.pop_front()
		_recycle_float_label(old["lbl"] as Label3D)
	var lbl: Label3D
	if not _float_label_pool.is_empty():
		lbl = _float_label_pool.pop_back()
		lbl.visible = true
	else:
		lbl = Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 38
		lbl.pixel_size = 0.015
		lbl.outline_size = 8
		add_child(lbl)
	lbl.text = txt
	lbl.position = Vector3(pos2.x * TILE + randf_range(-0.35, 0.35), 2.15, pos2.y * TILE)
	lbl.modulate = col
	_float_texts.append({"lbl": lbl, "t": 0.0, "dur": 0.72, "vy": 1.65})

func _update_float_texts(delta: float) -> void:
	var keep: Array = []
	for ft in _float_texts:
		ft["t"] += delta
		var lbl: Label3D = ft["lbl"]
		if ft["t"] < ft["dur"]:
			lbl.position.y += float(ft["vy"]) * delta
			lbl.modulate.a = clampf(1.0 - ft["t"] / ft["dur"], 0.0, 1.0)
			keep.append(ft)
		else:
			_recycle_float_label(lbl)
	_float_texts = keep

func _update_ambient_fx(delta: float) -> void:
	for k in _zombie_hit_t.keys():
		var nt: float = float(_zombie_hit_t[k]) - delta
		if nt <= 0.0:
			_zombie_hit_t.erase(k)
		else:
			_zombie_hit_t[k] = nt
	_ember_t -= delta
	if _ember_t <= 0.0 and _fx_nodes.size() < 120:
		_ember_t = 0.16
		var c0 := world.central_pos()
		var cam_c := camera_center()
		if c0.distance_to(cam_c) < 28.0:
			var m := _acquire_fx_mat(Color(1.0, 0.62, 0.18, 0.9), true, Color(1.0, 0.45, 0.1), 2.4)
			var sp := _acquire_fx_mesh(_fx_box_mesh(Vector3(0.08, 0.08, 0.08)), m)
			sp.position = Vector3(c0.x * TILE - 2.5 + randf_range(-0.25, 0.25), 0.55, c0.y * TILE + 1.1 + randf_range(-0.25, 0.25))
			_fx_nodes.append({"node": sp, "mat": m, "pooled": true, "vel": Vector3(randf_range(-0.3, 0.3), 1.4, randf_range(-0.3, 0.3)), "no_grav": true, "t": 0.0, "dur": 0.75})
		var ci := world.grid.central_idx
		if world.grid.hp[ci] / world.grid.max_hp(Grid.CENTRAL_ID) < 0.6:
			var smm := _acquire_fx_mat(Color(0.22, 0.22, 0.24, 0.55))
			var sm := _acquire_fx_mesh(_fx_box_mesh(Vector3(0.38, 0.38, 0.38)), smm)
			sm.position = Vector3(c0.x * TILE + randf_range(-0.8, 0.8), 2.1, c0.y * TILE + randf_range(-0.8, 0.8))
			_fx_nodes.append({"node": sm, "mat": smm, "pooled": true, "vel": Vector3(0.25, 1.5, -0.2), "no_grav": true, "t": 0.0, "dur": 1.1})

func _update_fx(delta: float) -> void:
	var keep: Array = []
	for f in _fx_nodes:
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
				if _fx_mesh_pool.size() < 180:
					_fx_mesh_pool.append(mi)
				else:
					mi.queue_free()
				if f.has("mat") and _fx_mat_pool.size() < 180:
					_fx_mat_pool.append(f["mat"] as StandardMaterial3D)
			else:
				f["node"].queue_free()
	_fx_nodes = keep

func _sync_ghost(pid: String) -> void:
	if pid == "":
		if _ghost_node != null:
			_ghost_node.visible = false
		return
	if _ghost_id != pid:
		if _ghost_node != null:
			_ghost_node.queue_free()
		var ginfo := Art.create_preview_ghost(pid, TILE)
		_ghost_node = ginfo["root"]
		_ghost_mat = ginfo["mat"]
		_ghost_id = pid
		add_child(_ghost_node)
	_ghost_node.visible = true

func _update_overlays() -> void:
	var g := world.grid
	var show_radius := not input_blocked and (build_piece != "" or demolish or upgrade_mode)
	if _radius_version != g.version:
		_radius_version = g.version
		for ch in _radius_root.get_children():
			ch.queue_free()
		var c0 := world.central_pos() * TILE
		_add_ground_ring(_radius_root, c0, world.bal["bases"]["central"]["radio_deposito"] * TILE, Color(1.0, 0.9, 0.4, 0.22))
		_add_ground_ring(_radius_root, c0, g.build_radius * TILE, Color(0.45, 0.85, 1.0, 0.45))
		for bs in g.bases:
			if bs["cell"] != g.central:
				var p := (Vector2(bs["cell"]) + Vector2(0.5, 0.5)) * TILE
				_add_ground_ring(_radius_root, p, world.bal["bases"]["puesto"]["radio_deposito"] * TILE, Color(1.0, 0.9, 0.4, 0.22))
				_add_ground_ring(_radius_root, p, bs["radius"] * TILE, Color(0.45, 0.85, 1.0, 0.45))
		_rebuild_build_grid()

	_build_grid_mesh.visible = show_radius
	var show_range := false
	var range_pos := Vector2.ZERO
	var range_r := 0.0
	if show_radius:
		_hover_box.visible = true
		_hover_box.position = Vector3((_hover.x + 0.5) * TILE, 0.09, (_hover.y + 0.5) * TILE)
		if demolish:
			_sync_ghost("")
			_hover_mat.albedo_color = Color(1.0, 0.2, 0.2, 0.5)
			var d_i := g.idx(_hover.x, _hover.y) if g.in_bounds(_hover.x, _hover.y) else -1
			var full_d := false
			if d_i >= 0:
				if g.blueprints.has(d_i):
					full_d = true
				elif g.piece[d_i] != "":
					var dpid := g.piece[d_i]
					full_d = bool(g.defs[dpid].get("reembolso_completo", false)) and g.hp[d_i] / g.max_hp(dpid) >= 0.99
			_hover_lbl.text = "Recoger / cancelar (100%)" if full_d else "Demoler (devuelve 50% según vida)"
		elif upgrade_mode:
			_sync_ghost("")
			var err := g.can_upgrade(_hover)
			if err == "":
				var cur_pid := g.piece[g.idx(_hover.x, _hover.y)]
				var next_id := world.upgrade_target(cur_pid)
				var ucost := world.upgrade_cost(cur_pid)
				var ok := world.can_afford(ucost)
				_hover_mat.albedo_color = Color(0.35, 0.85, 1.0, 0.52) if ok else Color(1.0, 0.3, 0.3, 0.5)
				var nd: Dictionary = g.defs[next_id]
				_hover_lbl.text = "Mejorar -> %s (%s · %.1fs)" % [nd["nombre"], _fmt_cost(ucost), float(g.defs[cur_pid].get("tiempo_mejora", 1.5))]
			else:
				_hover_mat.albedo_color = Color(1.0, 0.3, 0.3, 0.4)
				if err == "requiere_reparar":
					_hover_lbl.text = "Reparar antes de mejorar (clic der. / %s)" % GameSettings.key_name("repair")
				elif err == "sin_pieza":
					_hover_lbl.text = "Sin pieza"
				elif err == "ya_mejorando":
					_hover_lbl.text = "Ya mejorando"
				else:
					_hover_lbl.text = "Nivel máximo"
		else:
			var err := g.can_build(_hover, build_piece)
			var ok := err == "" and world.can_afford(world.cost_of(build_piece))
			_hover_mat.albedo_color = Color(0.3, 1.0, 0.4, 0.48) if ok else Color(1.0, 0.3, 0.3, 0.48)
			_sync_ghost(build_piece)
			_ghost_node.position = Vector3((_hover.x + 0.5) * TILE, 0.0, (_hover.y + 0.5) * TILE)
			_ghost_mat.albedo_color = Color(0.3, 1.0, 0.45, 0.42) if ok else Color(1.0, 0.25, 0.25, 0.42)
			_ghost_mat.emission = Color(0.2, 0.9, 0.4) if ok else Color(0.9, 0.2, 0.2)
			var d: Dictionary = g.defs[build_piece]
			_hover_lbl.text = "%s · %s · %ds" % [d["nombre"], _fmt_cost(d["costo"]), int(d.get("tiempo_construccion", 0))]
			if d.has("alcance"):
				show_range = true
				range_pos = (Vector2(_hover) + Vector2(0.5, 0.5)) * TILE
				range_r = float(d["alcance"]) * TILE
	else:
		_sync_ghost("")
		_hover_box.visible = false
		if not input_blocked and g.in_bounds(_hover.x, _hover.y):
			var hi := g.idx(_hover.x, _hover.y)
			var hpid := g.piece[hi]
			if hpid != "" and g.defs[hpid].has("alcance"):
				show_range = true
				range_pos = (Vector2(_hover) + Vector2(0.5, 0.5)) * TILE
				range_r = float(g.defs[hpid]["alcance"]) * TILE
	_range_ring.visible = show_range
	if show_range:
		_range_ring.position = Vector3(range_pos.x, 0.06, range_pos.y)
		_range_ring.scale = Vector3(range_r, 1.0, range_r)
	_update_aim_overlay(show_radius)

	# Anillos de órdenes de destino/ataque y trazado de camino 3D para seleccionados
	var ring_idx := 0
	_path_imm.clear_surfaces()
	var has_paths := false
	for id in selected:
		if id < 0 or id >= world.chars.size():
			continue
		var c := world.chars[id]
		if not c.alive:
			continue
		if c.order["type"] == "attack":
			var zi := world.swarm.index_of(c.order["uid"])
			if zi >= 0:
				_set_target_ring(ring_idx, world.swarm.pos[zi] * TILE, 0.72, Color(1.0, 0.3, 0.3, 0.9))
				ring_idx += 1
		elif (c.order["type"] == "move" or c.order["type"] == "attack_move") and c.path_i < c.path.size():
			var dest: Vector2 = c.path[c.path.size() - 1] * TILE
			var col := Color(1.0, 0.45, 0.3, 0.85) if c.order["type"] == "attack_move" else Color(0.4, 1.0, 0.5, 0.85)
			_set_target_ring(ring_idx, dest, 0.48, col)
			ring_idx += 1
			var prev3 := Vector3(c.pos.x * TILE, 0.08, c.pos.y * TILE)
			for pk in range(c.path_i, c.path.size()):
				var pt2: Vector2 = c.path[pk] * TILE
				var next3 := Vector3(pt2.x, 0.08, pt2.y)
				if not has_paths:
					_path_imm.surface_begin(Mesh.PRIMITIVE_LINES)
					has_paths = true
				_path_imm.surface_add_vertex(prev3)
				_path_imm.surface_add_vertex(next3)
				prev3 = next3
	if has_paths:
		_path_imm.surface_end()
	_path_mesh.visible = has_paths
	for k in range(ring_idx, _target_rings.size()):
		_target_rings[k].visible = false

	var hide_dir := bool(world.bal["oleadas"].get("ocultar_direccion", false))
	var show_warn := not hide_dir and world.wave_countdown() <= world.warning_time()
	_wave_marker.visible = show_warn
	if show_warn:
		var c0 := world.central_pos()
		var dir2 := Vector2(cos(world.next_wave_angle), sin(world.next_wave_angle))
		var pulse := 1.0 + 0.16 * sin(_t * 6.0)
		var pos2 := (c0 + dir2 * (world.grid.build_radius + 3.2)) * TILE
		_wave_marker.position = Vector3(pos2.x, 0.18 + 0.15 * sin(_t * 5.0), pos2.y)
		_wave_marker.rotation.y = atan2(-dir2.x, -dir2.y)
		_wave_marker.scale = Vector3(pulse, 1.0, pulse)
		_wave_lbl.text = "OLEADA %d (%s)" % [world.wave_n + 1, world.wave_direction_name().to_upper()]

func _set_target_ring(idx: int, pos2: Vector2, radius: float, col: Color) -> void:
	while _target_rings.size() <= idx:
		var mi := MeshInstance3D.new()
		mi.mesh = Art.ring_mesh(0.8, 1.0, 32)
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = col
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = rmat
		add_child(mi)
		_target_rings.append(mi)
	var r := _target_rings[idx]
	r.visible = true
	r.position = Vector3(pos2.x, 0.05, pos2.y)
	r.scale = Vector3(radius, 1.0, radius)
	(r.material_override as StandardMaterial3D).albedo_color = col

func _add_ground_ring(parent: Node3D, pos2: Vector2, radius: float, col: Color, thickness: float = 0.18) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Art.ring_mesh(maxf(radius - thickness, 0.05), radius, 48)
	mi.position = Vector3(pos2.x, 0.045, pos2.y)
	mi.material_override = Art.mat(col, 1.0, 0.0, true)
	parent.add_child(mi)

func _aim_has_target(origin: Vector2, aim: Vector2, d_norm: Vector2, occ_range: float, st: Dictionary) -> bool:
	var pellets := int(st.get("perdigones", 1))
	var max_r := float(st["alcance"])
	var sw := world.swarm
	if max_r <= 1.6 or pellets > 1:
		var ang_cos := cos(1.22 if max_r <= 1.6 else float(st.get("dispersion", 0.55)))
		var reach := minf(max_r + 0.35, occ_range) if max_r <= 1.6 else (max_r + 0.5)
		for i in sw.count:
			var zp := sw.pos[i]
			var v := zp - origin
			var l := v.length()
			if l <= reach and (l < 0.05 or v.normalized().dot(d_norm) >= ang_cos) and world.cell_visible(world.cell_of(zp)) and world._has_los(origin, zp, false):
				return true
		for npc in world.npcs:
			if npc["alive"] and npc["faction"] == "hostil":
				var np: Vector2 = npc["pos"]
				var v := np - origin
				var l := v.length()
				if l <= reach and (l < 0.05 or v.normalized().dot(d_norm) >= ang_cos) and world.cell_visible(world.cell_of(np)) and world._has_los(origin, np, false):
					return true
		return false
	for i in sw.count:
		var zp := sw.pos[i]
		if not world.cell_visible(world.cell_of(zp)):
			continue
		var v := zp - origin
		var proj := v.dot(d_norm)
		if proj <= 0.05 or proj > occ_range:
			continue
		var perp := absf(v.x * d_norm.y - v.y * d_norm.x)
		var hit_r := 0.56 * sw.scale_of(i)
		if (perp <= hit_r or zp.distance_to(aim) <= hit_r) and world._has_los(origin, zp, false):
			return true
	for npc in world.npcs:
		if not npc["alive"] or npc["faction"] != "hostil":
			continue
		var np: Vector2 = npc["pos"]
		if not world.cell_visible(world.cell_of(np)):
			continue
		var v := np - origin
		var proj := v.dot(d_norm)
		if proj <= 0.05 or proj > occ_range:
			continue
		var perp := absf(v.x * d_norm.y - v.y * d_norm.x)
		if (perp <= 0.55 or np.distance_to(aim) <= 0.65) and world._has_los(origin, np, false):
			return true
	return false

func _update_aim_overlay(show_radius: bool) -> void:
	var ch := active_controlled()
	if show_radius or input_blocked or ch == null or _cam == null:
		_aim_reticle.visible = false
		_aim_line.visible = false
		return
	var aim := _mouse_tile()
	var dir := aim - ch.pos
	var dist := dir.length()
	var d_norm: Vector2 = (dir / dist) if dist > 0.001 else (_face.get(ch.id, Vector2.DOWN) as Vector2)
	var st := world.weapon_stats(ch)
	var max_r := float(st["alcance"])
	var occ_r := world._ray_wall_dist(ch.pos, d_norm, max_r)
	var has_target := _aim_has_target(ch.pos, aim, d_norm, occ_r, st)
	var in_range := dist <= occ_r + (0.35 if max_r <= 1.6 else 0.0)
	var col := Color(1.0, 0.32, 0.24, 0.94) if has_target else (Color(0.45, 0.96, 0.72, 0.88) if in_range else Color(1.0, 0.72, 0.28, 0.78))
	_aim_reticle_mat.albedo_color = col
	_aim_reticle.visible = true
	_aim_reticle.position = Vector3(aim.x * TILE, 0.08, aim.y * TILE)
	_aim_reticle.rotation.y = _t * 0.9 if has_target else 0.0

	var end_d := minf(dist, occ_r)
	if end_d < 0.25:
		_aim_line.visible = false
		return
	var end_p := ch.pos + d_norm * end_d
	var p0 := Vector3(ch.pos.x * TILE, 1.05, ch.pos.y * TILE)
	var p1 := Vector3(end_p.x * TILE, 0.85, end_p.y * TILE)
	var line_len := p0.distance_to(p1)
	if line_len < 0.1:
		_aim_line.visible = false
		return
	_aim_line.visible = true
	_aim_line_mat.albedo_color = Color(col.r, col.g, col.b, 0.52 if has_target else 0.28)
	_aim_line.global_position = (p0 + p1) * 0.5
	_aim_line.scale = Vector3(1.0, 1.0, line_len)
	if Vector2(p1.x - p0.x, p1.z - p0.z).length() > 0.01:
		_aim_line.look_at(p1, Vector3.UP)

func _rebuild_build_grid() -> void:
	if world.grid.bases.is_empty():
		_build_grid_mesh.mesh = null
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	for bs in world.grid.bases:
		var r := int(ceil(bs["radius"]))
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if Vector2(dx, dy).length() <= bs["radius"]:
					var cell: Vector2i = bs["cell"] + Vector2i(dx, dy)
					var x0 := float(cell.x) * TILE
					var z0 := float(cell.y) * TILE
					var x1 := x0 + TILE
					var z1 := z0 + TILE
					var y := 0.04
					for seg in [
						[Vector3(x0, y, z0), Vector3(x1, y, z0)],
						[Vector3(x1, y, z0), Vector3(x1, y, z1)],
						[Vector3(x1, y, z1), Vector3(x0, y, z1)],
						[Vector3(x0, y, z1), Vector3(x0, y, z0)]
					]:
						st.add_vertex(seg[0])
						st.add_vertex(seg[1])
	_build_grid_mesh.mesh = st.commit()
	_build_grid_mesh.material_override = Art.mat(Color(1.0, 1.0, 1.0, 0.14), 1.0, 0.0, true)
