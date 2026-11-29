class_name WorldView
extends Node3D
## Vista 3D del mundo: coordina la escena 3D, entrada, sincronización de entidades y efectos visuales.

signal community_clicked(comm_idx: int)
signal hotbar_changed
signal order_failed(text: String)

const TILE := 2.0
const CHAR_SCALE := 1.0
const CHAR_COLORS := [Color(0.25, 0.55, 0.9), Color(0.9, 0.55, 0.15), Color(0.65, 0.4, 0.85), Color(0.3, 0.75, 0.5), Color(0.9, 0.35, 0.45), Color(0.85, 0.8, 0.3)]
const HAIR_COLORS := [Color(0.2, 0.12, 0.07), Color(0.55, 0.35, 0.12), Color(0.1, 0.1, 0.12), Color(0.7, 0.6, 0.3), Color(0.35, 0.15, 0.1), Color(0.5, 0.5, 0.5)]
const BUILD_ORDER := ["marco_madera", "muro_madera", "muro_piedra", "muro_metal", "puerta_madera", "trampa_pinchos", "alambre_puas", "torre_vigia", "torreta"]
const MAX_ZOMBIES_PER_KIND := 600
const MAX_ZOMBIES_HARD_CAP := 4096
const MAX_DECALS := 160
const EDGE_PAN_PX := 18.0
const CAM_MIN_DIST := 3.4
const CAM_MAX_DIST := 13.0   # se puede alejar un poco, no demasiado (el panorama general es el mapa táctico)
const CAM_DEFAULT_DIST := 5.8
const CAM_RTS_DIST := 28.0
const CAM_MIN_PITCH := -50.0
const CAM_MAX_PITCH := -6.0
const CAM_DEFAULT_PITCH := -13.0
const CAM_RTS_PITCH := -54.0
const CAM_RPG_HEIGHT := 2.0   # altura del punto que mira la cámara: define a qué distancia cae la mira central
const MOUSE_LOOK_YAW := 0.0028
const MOUSE_LOOK_PITCH := 0.12
const CAM_RPG_FOV := 54.0
const CAM_RTS_FOV := 45.0
const GROUND_SHADER := WorldViewScene.GROUND_SHADER
const WATER_SHADER := WorldViewScene.WATER_SHADER

var world: World
var selected: Array[int] = []
var controlled_id := 0
var build_piece := ""
var build_rot := 0
var demolish := false
var upgrade_mode := false
var hotbar: Array[String] = []
var _hotbar_cursor := 0
var show_help := true
var input_blocked := false
var sim_paused := false

var _cam_pivot: Node3D
var _cam_arm: Node3D
var _cam: Camera3D
var _cam_dist := CAM_DEFAULT_DIST
var _cam_dist_target := CAM_DEFAULT_DIST
var _cam_yaw := 0.0
var _cam_yaw_target := 0.0
var _cam_pitch := CAM_DEFAULT_PITCH
var _cam_pitch_target := CAM_DEFAULT_PITCH

var _fog_tex: ImageTexture
var _fog_img: Image
var _fog_version := -1
var _fog_bytes := PackedByteArray()
var _fog_prev_vis := PackedInt32Array()
var _fog_sync_ver := -1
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
var _decor_chunks := {}
var _decor_chunk_w := 0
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
var _range_ring_mat: StandardMaterial3D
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
var _turret_recoil: Dictionary = {}  # cell_idx -> float retroceso de disparo
var _trap_pulse: Dictionary = {}     # cell_idx -> float pulso visual al activarse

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
	WorldViewScene.setup_env(self)
	WorldViewScene.setup_camera(self)
	_fog_img = Image.create(world.grid.width, world.grid.height, false, Image.FORMAT_RG8)
	_fog_tex = ImageTexture.create_from_image(_fog_img)
	WorldViewScene.make_ground(self)
	WorldViewScene.make_roads(self)
	WorldViewScene.make_buildings(self)
	WorldViewScene.make_decor(self)
	WorldViewScene.make_zombies_mm(self)
	WorldViewScene.make_decals_mm(self)
	WorldViewScene.make_sites_and_recruits(self)
	WorldViewScene.make_communities(self)
	WorldViewScene.make_overlays(self)
	WorldViewScene.make_selection_overlay(self)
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
		_cam_yaw_target = _cam_yaw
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


func _draw_selection_box() -> void:
	if WorldViewInput.is_mouse_captured():
		_draw_crosshair()
	if not _boxing:
		return
	var mp := get_viewport().get_mouse_position()
	var rect := Rect2(_box_screen_start, mp - _box_screen_start).abs()
	_sel_ctrl.draw_rect(rect, Color(0.4, 0.8, 1.0, 0.16))
	_sel_ctrl.draw_rect(rect, Color(0.4, 0.8, 1.0, 0.92), false, 1.5)


## Mira del centro de la pantalla (con el cursor capturado se apunta y se dan órdenes ahí).
func _draw_crosshair() -> void:
	var c := WorldViewInput.aim_screen(self)
	var col := Color(1.0, 1.0, 1.0, 0.85)
	var shade := Color(0.0, 0.0, 0.0, 0.55)
	for off in [Vector2(1, 1), Vector2.ZERO]:
		var k: Color = shade if off != Vector2.ZERO else col
		_sel_ctrl.draw_line(c + off + Vector2(-11, 0), c + off + Vector2(-4, 0), k, 2.0)
		_sel_ctrl.draw_line(c + off + Vector2(4, 0), c + off + Vector2(11, 0), k, 2.0)
		_sel_ctrl.draw_line(c + off + Vector2(0, -11), c + off + Vector2(0, -4), k, 2.0)
		_sel_ctrl.draw_line(c + off + Vector2(0, 4), c + off + Vector2(0, 11), k, 2.0)
	_sel_ctrl.draw_circle(c + Vector2(1, 1), 1.6, shade)
	_sel_ctrl.draw_circle(c, 1.6, col)


func _exit_tree() -> void:
	WorldViewInput.release_mouse()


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


func cancel_build_mode() -> bool:
	if build_piece == "" and not demolish and not upgrade_mode:
		return false
	build_piece = ""
	demolish = false
	upgrade_mode = false
	_drag_building = false
	_drag_upgrading = false
	_last_drag_cell = Vector2i(-999, -999)
	return true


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


static func error_text(err: String) -> String:
	if err == "":
		return ""
	var texts := {
		"sin_materiales": "Faltan materiales", "fuera_de_radio": "Fuera del radio de construcción", "ocupado": "Tile ocupado",
		"terreno_bloqueado": "No se puede construir sobre agua o muros del mapa",
		"terreno_puente": "No se puede construir sobre puentes",
		"contenedor_vacio": "Ese contenedor ya está vacío",
		"fuera_del_mapa": "Fuera del mapa", "sin_personaje": "Seleccioná un personaje para construir esto",
		"sin_medicina": "No hay medicina", "vida_completa": "Ya tiene la vida completa", "no_es_de_puesto": "No es una defensa de puesto",
		"ya_reclutado": "Ya está reclutado", "no_domina": "No domina ese tipo de arma",
		"ya_fundado": "Ya hay un puesto ahí", "limite_puestos": "Alcanzaste el máximo de puestos",
		"sin_danios": "No hay estructuras dañadas", "sin_pieza": "No hay ninguna estructura ahí",
		"ya_mejorando": "Esa pieza ya se está mejorando", "nivel_maximo": "Ya está en su nivel máximo",
		"requiere_reparar": "Repará la estructura antes de mejorarla (%s o clic derecho)" % GameSettings.key_name("repair"),
		"requiere_banco": "Necesitás construir un Banco de munición",
		"en_torre": "El operador dispara desde la torre (movete para salir)",
		"muy_lejos": "Acercá un personaje al campamento para interactuar",
		"muy_lejos_pj": "Acercá a los personajes (máx. 5 tiles)",
		"sin_capacidad": "Mochila sin capacidad suficiente",
		"vacio": "La ranura está vacía",
		"sin_recursos": "Recursos insuficientes", "hostil": "Esa comunidad es hostil",
		"destruida": "Esa comunidad fue destruida",
	}
	return texts.get(err, err)


func _report(err: String) -> void:
	var txt := error_text(err)
	if txt != "":
		flash(txt)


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


# ------------------------------------------------------------------ ciclo de entrada y frame

func handle_input(e: InputEvent) -> void:
	WorldViewInput.handle_input(self, e)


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
	WorldViewInput.update_mouse_mode(self)
	WorldViewInput.update_manual_input(self)
	WorldViewInput.update_camera(self, delta)
	var t := _mouse_tile()
	_hover = Vector2i(floori(t.x), floori(t.y))
	if not input_blocked and (_drag_building or _drag_upgrading) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _hover != _last_drag_cell and get_viewport() != null and get_viewport().gui_get_hovered_control() == null:
		if _drag_building and build_piece != "" and world.grid.defs.has(build_piece):
			_last_drag_cell = _hover
			if world.grid.defs[build_piece].get("tiempo_construccion", 0) <= 0:
				world.cmd_build([], _hover, build_piece, false, build_rot)
			else:
				var ids: Array = []
				for c in selected_chars():
					ids.append(c.id)
				if not ids.is_empty():
					world.cmd_build(ids, _hover, build_piece, true, build_rot)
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
	WorldViewScene.update_atmosphere(self, delta)
	WorldViewSync.sync_buildings(self)
	_sync_pieces(delta)
	WorldViewSync.sync_containers(self)
	WorldViewSync.sync_resource_nodes(self)
	WorldViewSync.sync_sites_and_recruits(self)
	WorldViewSync.sync_communities_and_npcs(self)
	_sync_chars()
	WorldViewSync.sync_zombies(self)
	WorldViewFx.update_decals(self, delta)
	WorldViewFx.update_fx(self, delta)
	WorldViewFx.update_float_texts(self, delta)
	WorldViewFx.update_ambient_fx(self, delta)
	WorldViewSync.update_overlays(self)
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


# ------------------------------------------------------------------ delegaciones internas y señales

func _apply_camera_rig() -> void:
	WorldViewScene.apply_camera_rig(self)


func _update_fog_texture() -> void:
	WorldViewScene.update_fog_texture(self)


func _mouse_tile() -> Vector2:
	return WorldViewInput.mouse_tile(self)


func _screen_pos(tile_p: Vector2, height: float = 0.8) -> Vector2:
	return WorldViewInput.screen_pos(self, tile_p, height)


func _finish_selection(additive: bool, select_screen_on_unit: bool = false) -> void:
	WorldViewInput.finish_selection(self, additive, select_screen_on_unit)


func _manual_move_vector() -> Vector2:
	return WorldViewInput.manual_move_vector(self)


func _sync_pieces(delta: float = 0.016) -> void:
	WorldViewSync.sync_pieces(self, delta)


func _sync_chars() -> void:
	WorldViewSync.sync_chars(self)


func _spawn_float_text(pos2: Vector2, txt: String, col: Color) -> void:
	WorldViewFx.spawn_float_text(self, pos2, txt, col)


func _on_shot_kind(from: Vector2, to: Vector2, kind: String) -> void:
	WorldViewFx.on_shot_kind(self, from, to, kind)


func _on_day_changed(is_night: bool, _day_n: int) -> void:
	_flashlight_on = is_night


func _on_noise_emitted(origin: Vector2, radius: float) -> void:
	WorldViewFx.on_noise_emitted(self, origin, radius)


func _on_char_dodged(cid: int, dir: Vector2) -> void:
	WorldViewFx.on_char_dodged(self, cid, dir)


func _on_trap_triggered(pos2: Vector2) -> void:
	WorldViewFx.on_trap_triggered(self, pos2)


func _on_zombie_hit(pos2: Vector2, amount: float) -> void:
	WorldViewFx.on_zombie_hit(self, pos2, amount)


func _on_piece_fx(cell: Vector2i, id: String, built: bool) -> void:
	WorldViewFx.on_piece_fx(self, cell, id, built)
