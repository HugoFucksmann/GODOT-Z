class_name WorldViewInput
extends RefCounted
## Entrada 3D, raycast de cursor, selección por caja, órdenes contextuales y movimiento de cámara para WorldView.


static func is_mouse_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


## Punto de pantalla con el que se apunta y se interactúa: el centro si el cursor está capturado, o el cursor.
static func aim_screen(v) -> Vector2:
	var vp: Viewport = v.get_viewport()
	if is_mouse_captured():
		return vp.get_visible_rect().size * 0.5
	return vp.get_mouse_position()


## Captura el cursor (el mouse gira la cámara) mientras se juega; lo libera para construir, menús, pausa o con Alt.
static func update_mouse_mode(v) -> void:
	var win: Window = v.get_window()
	var want: bool = GameSettings.mouse_look 		and v.world != null and not v.world.is_over 		and not v.input_blocked and not v.sim_paused 		and v.build_piece == "" and not v.demolish and not v.upgrade_mode 		and not Input.is_key_pressed(KEY_ALT) 		and (win == null or win.has_focus()) 		and v.active_controlled() != null
	var captured := is_mouse_captured()
	if want and not captured:
		# Se centra antes de capturar: así ningún botón del HUD queda bajo el cursor congelado.
		v.get_viewport().warp_mouse(v.get_viewport().get_visible_rect().size * 0.5)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		v._panning = false
		v._rotating = false
		v._boxing = false
	elif not want and captured:
		v.get_viewport().warp_mouse(v.get_viewport().get_visible_rect().size * 0.5)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


static func release_mouse() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


static func mouse_tile(v) -> Vector2:
	if v._cam == null:
		return v.camera_center()
	var mp: Vector2 = aim_screen(v)
	var ro: Vector3 = v._cam.project_ray_origin(mp)
	var rd: Vector3 = v._cam.project_ray_normal(mp)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ro, rd)
	if hit != null and rd.y < -0.015:
		var p3: Vector3 = hit
		if Vector2(p3.x - v._cam_pivot.position.x, p3.z - v._cam_pivot.position.z).length() <= 120.0:
			return Vector2(p3.x / v.TILE, p3.z / v.TILE)
	var hdir := Vector2(rd.x, rd.z)
	if hdir.length_squared() > 0.0001:
		return v.camera_center() + hdir.normalized() * 32.0
	return v.camera_center()


static func screen_pos(v, tile_p: Vector2, height: float = 0.8) -> Vector2:
	var p3 := Vector3(tile_p.x * v.TILE, height, tile_p.y * v.TILE)
	if v._cam.is_position_behind(p3):
		return Vector2(-99999, -99999)
	return v._cam.unproject_position(p3)


static func handle_input(v, e: InputEvent) -> void:
	if v.world == null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		on_key(v, e)
	elif e is InputEventMouseButton:
		on_mouse_button(v, e)
	elif e is InputEventMouseMotion and not v.input_blocked:
		if is_mouse_captured():
			# Como State of Decay: mover el mouse orbita la cámara alrededor del personaje.
			var sens: float = GameSettings.cam_speed
			v._cam_yaw -= e.relative.x * v.MOUSE_LOOK_YAW * sens
			v._cam_yaw_target = v._cam_yaw
			v._cam_pitch = clampf(v._cam_pitch - e.relative.y * v.MOUSE_LOOK_PITCH * sens, v.CAM_MIN_PITCH, v.CAM_MAX_PITCH)
			v._cam_pitch_target = v._cam_pitch
			v._apply_camera_rig()
		elif v._rotating:
			v._cam_yaw -= e.relative.x * 0.006
			v._cam_yaw_target = v._cam_yaw
			v._cam_pitch = clampf(v._cam_pitch - e.relative.y * 0.25, v.CAM_MIN_PITCH, v.CAM_MAX_PITCH)
			v._cam_pitch_target = v._cam_pitch
			v._apply_camera_rig()
		elif v._panning:
			var yaw_b := Basis(Vector3.UP, v._cam_yaw)
			var right := yaw_b * Vector3.RIGHT
			var fwd := yaw_b * Vector3.BACK
			var vp_h := maxf(v.get_viewport().get_visible_rect().size.y if v.get_viewport() != null else 720.0, 360.0)
			var fov_scale := tan(deg_to_rad(v._cam.fov if v._cam != null else 48.0) * 0.5) * 2.0
			var speed_scale := maxf(v._cam_dist * fov_scale / vp_h * GameSettings.cam_speed, 0.012)
			v._cam_pivot.position -= (right * e.relative.x + fwd * e.relative.y) * speed_scale
			var max_x: float = float(v.world.grid.width) * v.TILE
			var max_z: float = float(v.world.grid.height) * v.TILE
			v._cam_pivot.position.x = clampf(v._cam_pivot.position.x, 0.0, max_x)
			v._cam_pivot.position.z = clampf(v._cam_pivot.position.z, 0.0, max_z)


static func on_key(v, e: InputEventKey) -> void:
	if v.input_blocked:
		return
	var k := e.keycode
	if k >= KEY_1 and k <= KEY_9:
		var i := k - KEY_1
		if e.ctrl_pressed:
			v._groups[i] = v.selected.duplicate()
			v.flash("Grupo %d guardado (Alt+%d para llamarlo)" % [i + 1, i + 1])
			v.get_viewport().set_input_as_handled()
		elif e.alt_pressed:
			if v._groups.has(i):
				var alive_grp: Array[int] = []
				for id in v._groups[i]:
					var cid := int(id)
					if cid >= 0 and cid < v.world.chars.size() and v.world.chars[cid].alive and not alive_grp.has(cid):
						alive_grp.append(cid)
				if alive_grp.is_empty():
					v.flash("Grupo %d sin supervivientes vivos" % (i + 1))
				else:
					v.selected = alive_grp
					if not v.selected.has(v.controlled_id):
						v.controlled_id = v.selected[0]
					v._sync_followers_to_principal()
					if v.active_controlled() != null:
						v.focus_character(v.controlled_id, true)
			v.get_viewport().set_input_as_handled()
		elif i < v.hotbar.size():
			v.set_build_piece(v.hotbar[i])
			v.get_viewport().set_input_as_handled()
	elif k >= KEY_F1 and k <= KEY_F6:
		var i := k - KEY_F1
		if i < v.world.chars.size() and v.world.chars[i].alive:
			if e.shift_pressed:
				v.toggle_follower(i)
			else:
				v.focus_principal(i)
			v.get_viewport().set_input_as_handled()
	elif k == KEY_Y and not e.ctrl_pressed and not e.alt_pressed:
		var ch: Character = v.active_controlled()
		if ch != null:
			if e.shift_pressed:
				v._follow_cam = not v._follow_cam
				v.flash("Seguir a %s: %s" % [ch.char_name, "Sí" if v._follow_cam else "No"])
			else:
				v.focus_character(ch.id, true)
			v.get_viewport().set_input_as_handled()
	elif k == KEY_R and not e.ctrl_pressed and not e.alt_pressed and v.build_piece != "" and v.world.grid.is_orientable(v.build_piece):
		v.build_rot = posmod(v.build_rot + (3 if e.shift_pressed else 1), 4)
		v.world.sfx.emit("click")
		v.get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("demolish"):
		v.set_demolish(not v.demolish)
		v.get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("upgrade"):
		v.set_upgrade_mode(not v.upgrade_mode)
		v.get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("heal"):
		var healed := false
		var primary: Character = v.active_controlled()
		if primary != null and primary.hp < primary.max_hp - 0.01:
			v._report(v.world.cmd_heal(primary.id))
			healed = true
		if not healed:
			for c in v.selected_chars():
				if c.hp < c.max_hp - 0.01:
					v._report(v.world.cmd_heal(c.id))
					healed = true
					break
		if not healed:
			if primary != null:
				v._report(v.world.cmd_heal(primary.id))
			else:
				var sel: Array[Character] = v.selected_chars()
				if not sel.is_empty():
					v._report(v.world.cmd_heal(sel[0].id))
		v.get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("dodge"):
		if not v.sim_paused:
			var ch: Character = v.active_controlled()
			if ch != null:
				var d := manual_move_vector(v)
				if d == Vector2.ZERO:
					var aim_d := mouse_tile(v) - ch.pos
					d = aim_d.normalized() if aim_d.length_squared() > 0.001 else (v._face.get(ch.id, Vector2.DOWN) as Vector2)
				var err: String = v.world.cmd_dodge(ch.id, d)
				if err == "sin_estamina":
					v.flash("Sin estamina para esquivar")
		v.get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("flashlight"):
		v._flashlight_on = not v._flashlight_on
		v.world.sfx.emit("click")
		v.flash("Linterna encendida" if v._flashlight_on else "Linterna apagada")
		v.get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("repair"):
		v.repair_damaged_selected()
		v.get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("hold"):
		v.hold_selected()
		v.get_viewport().set_input_as_handled()
	elif k == KEY_0:
		v._cam_yaw_target = 0.0
		v._cam_pitch_target = v.CAM_DEFAULT_PITCH
		v._cam_dist_target = v.CAM_DEFAULT_DIST
		v.flash("Cámara restablecida")
		v.get_viewport().set_input_as_handled()
	elif k == KEY_A and e.ctrl_pressed:
		v.selected.clear()
		for c in v.world.alive_chars():
			v.selected.append(c.id)
		var ch: Character = v.active_controlled()
		if ch != null and not v.selected.is_empty() and not v.selected.has(v.controlled_id):
			v.controlled_id = v.selected[0]
		v._sync_followers_to_principal()
		if v.active_controlled() != null:
			v.focus_character(v.controlled_id, true)
		v.get_viewport().set_input_as_handled()
	elif k == KEY_HOME:
		v._base_focus_idx = 0
		v.center_on(v.world.central_pos())
		v.get_viewport().set_input_as_handled()
	elif k == GameSettings.key_of("cycle_base"):
		v.cycle_base_focus()
		v.get_viewport().set_input_as_handled()


static func pick_char_at_screen(v, screen_mp: Vector2, max_px: float = 24.0, exclude_id: int = -1) -> int:
	var best := -1
	var bd := max_px
	for c in v.world.alive_chars():
		if c.id == exclude_id:
			continue
		var h := 1.25 if v.world.is_operating(c) else 0.85
		var d := screen_pos(v, c.pos, h).distance_to(screen_mp)
		if d < bd:
			bd = d
			best = c.id
	return best


static func on_mouse_button(v, e: InputEventMouseButton) -> void:
	if v.input_blocked and e.pressed:
		return
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed:
				v._cam_dist_target = clampf(v._cam_dist_target / 1.12, v.CAM_MIN_DIST, v.CAM_MAX_DIST)
				v.get_viewport().set_input_as_handled()
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed:
				v._cam_dist_target = clampf(v._cam_dist_target * 1.12, v.CAM_MIN_DIST, v.CAM_MAX_DIST)
				v.get_viewport().set_input_as_handled()
		MOUSE_BUTTON_MIDDLE:
			if is_mouse_captured():
				v.get_viewport().set_input_as_handled()
				return
			if e.pressed:
				v._rotating = e.shift_pressed
				v._panning = not e.shift_pressed
				if v._panning:
					v._follow_cam = false
			else:
				v._rotating = false
				v._panning = false
			v.get_viewport().set_input_as_handled()
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				if v.build_piece != "" or v.demolish or v.upgrade_mode:
					v._drag_building = v.build_piece != ""
					v._drag_upgrading = v.upgrade_mode
					var mt := mouse_tile(v)
					v._last_drag_cell = Vector2i(floori(mt.x), floori(mt.y))
					use_build_tool(v)
				elif (e.shift_pressed or v.sim_paused) and not is_mouse_captured():
					v._boxing = true
					v._box_double_click = e.double_click
					v._box_additive = e.shift_pressed
					v._box_screen_start = v.get_viewport().get_mouse_position()
				else:
					var mp: Vector2 = aim_screen(v)
					var ch: Character = v.active_controlled()
					var enemy_near := false
					for zi in v.world.swarm.count:
						var zp: Vector2 = v.world.swarm.pos[zi]
						if v.world.cell_visible(v.world.cell_of(zp)) and screen_pos(v, zp, 0.85).distance_to(mp) < 48.0:
							enemy_near = true
							break
					if not enemy_near:
						for npc in v.world.npcs:
							if npc["alive"] and npc["faction"] == "hostil" and v.world.cell_visible(v.world.cell_of(npc["pos"])) and screen_pos(v, npc["pos"], 0.85).distance_to(mp) < 48.0:
								enemy_near = true
								break
					if not enemy_near and ch != null and not v.world.is_operating(ch):
						var aim_t := mouse_tile(v)
						var aim_dir := aim_t - ch.pos
						var d_norm := aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else (v._face.get(ch.id, Vector2.DOWN) as Vector2)
						var st: Dictionary = v.world.weapon_stats(ch)
						var occ_r: float = v.world._ray_wall_dist(ch.pos, d_norm, float(st["alcance"]))
						if WorldViewSync.aim_has_target(v, ch.pos, aim_t, d_norm, occ_r, st):
							enemy_near = true
					# Con la mira central el clic siempre dispara: cambiar de personaje es con clic derecho o Alt + retratos.
					var picked_c := -1 if (enemy_near or is_mouse_captured()) else pick_char_at_screen(v, mp, 24.0)
					var should_focus := false
					if picked_c >= 0:
						var picked_ch: Character = v.world.chars[picked_c]
						if picked_c == v.controlled_id:
							should_focus = not v._follow_cam and v.camera_center().distance_to(picked_ch.pos) >= 4.0
						elif picked_ch.follow_id == v.controlled_id and v.controlled_id >= 0:
							should_focus = e.double_click or e.ctrl_pressed
						else:
							should_focus = true
					if should_focus:
						v._firing_held = false
						v.focus_principal(picked_c)
					else:
						if ch != null and v.world.is_operating(ch):
							v._firing_held = false
							v._report("en_torre")
						elif ch != null:
							v._firing_held = true
							v.world.cmd_manual_fire(ch.id, mouse_tile(v))
						else:
							v._firing_held = false
				v.get_viewport().set_input_as_handled()
			else:
				v._drag_building = false
				v._drag_upgrading = false
				v._last_drag_cell = Vector2i(-999, -999)
				v._firing_held = false
				if v._boxing:
					v._boxing = false
					var add: bool = v._box_additive or e.shift_pressed
					finish_selection(v, add, v._box_double_click)
					v._box_double_click = false
					v._box_additive = false
		MOUSE_BUTTON_RIGHT:
			if e.pressed:
				v._firing_held = false
				if v._boxing:
					v._boxing = false
					v._box_double_click = false
					v._box_additive = false
				if not v.cancel_build_mode():
					context_order(v, mouse_tile(v), e.shift_pressed, e.ctrl_pressed)
				v.get_viewport().set_input_as_handled()


static func use_build_tool(v) -> void:
	var t := mouse_tile(v)
	var cell := Vector2i(floori(t.x), floori(t.y))
	if v.demolish:
		v.world.cmd_demolish(cell)
		return
	var ids: Array = []
	for c in v.selected_chars():
		ids.append(c.id)
	if v.upgrade_mode:
		v._report(v.world.cmd_upgrade(ids, cell))
		return
	v._report(v.world.cmd_build(ids, cell, v.build_piece, false, v.build_rot))


static func finish_selection(v, additive: bool, select_screen_on_unit: bool = false) -> void:
	var end_px: Vector2 = v.get_viewport().get_mouse_position()
	var rect := Rect2(v._box_screen_start, end_px - v._box_screen_start).abs()
	var picked: Array[int] = []
	if rect.size.length() < 10.0:
		var best := -1
		var bd := 38.0
		for c in v.world.alive_chars():
			var d := screen_pos(v, c.pos, 0.85).distance_to(end_px)
			if d < bd:
				bd = d
				best = c.id
		if best >= 0:
			if select_screen_on_unit:
				var vp_rect: Rect2 = v.get_viewport().get_visible_rect()
				for c in v.world.alive_chars():
					if vp_rect.has_point(screen_pos(v, c.pos, 0.85)):
						picked.append(c.id)
			else:
				picked.append(best)
	else:
		for c in v.world.alive_chars():
			if rect.has_point(screen_pos(v, c.pos, 0.85)):
				picked.append(c.id)
	if additive:
		if rect.size.length() < 10.0 and picked.size() == 1:
			v.toggle_follower(picked[0])
			return
		for id in picked:
			if not v.selected.has(id):
				v.selected.append(id)
	elif not picked.is_empty():
		v.selected = picked
	if not v.selected.is_empty() and not v.selected.has(v.controlled_id):
		v.controlled_id = v.selected[0]
	v._sync_followers_to_principal()
	if not additive and not picked.is_empty():
		v.focus_character(v.controlled_id, true)


## Clic derecho: interactúa con objetos, estructuras, objetivos u otros personajes bajo el cursor 3D (Shift+clic der. en PJ = escoltar, Ctrl = encolar).
static func context_order(v, t: Vector2, attack_move: bool = false, queue: bool = false) -> void:
	var mp: Vector2 = aim_screen(v)
	var ids: Array = []
	for c in v.selected_chars():
		ids.append(c.id)
	if ids.is_empty():
		var ch: Character = v.active_controlled()
		if ch != null:
			v.selected = [ch.id]
			ids.append(ch.id)
		else:
			if not attack_move:
				for comm in v.world.communities:
					if comm["alive"] and comm["faction"] != "hostil" and v.world.cell_explored(v.world.cell_of(comm["pos"])):
						if screen_pos(v, comm["pos"], 1.0).distance_to(mp) < 34.0 or comm["pos"].distance_to(t) < 1.8:
							v.community_clicked.emit(comm["idx"])
							return
			v.flash("No hay personajes vivos")
			return
	var actor_ids: Array = ids.duplicate()
	if actor_ids.has(v.controlled_id):
		actor_ids.erase(v.controlled_id)
		actor_ids.push_front(v.controlled_id)
	var cell: Vector2i = v.world.cell_of(t)
	var sw: ZombieSwarm = v.world.swarm
	var best_z := -1
	var bd_px := 30.0
	for i in sw.count:
		if v.world.cell_visible(v.world.cell_of(sw.pos[i])):
			var d_px := screen_pos(v, sw.pos[i], 0.85).distance_to(mp)
			if d_px < bd_px:
				bd_px = d_px
				best_z = sw.uid[i]
	if best_z < 0:
		var bd := 0.9 * 0.9
		for i in sw.count:
			var d2 := (sw.pos[i] - t).length_squared()
			if d2 < bd and v.world.cell_visible(v.world.cell_of(sw.pos[i])):
				bd = d2
				best_z = sw.uid[i]
	var picked_rc := pick_char_at_screen(v, mp, 24.0, v.controlled_id)
	if picked_rc >= 0:
		var rc_ch: Character = v.world.chars[picked_rc]
		var rc_h := 1.25 if v.world.is_operating(rc_ch) else 0.85
		var rc_px := screen_pos(v, rc_ch.pos, rc_h).distance_to(mp)
		if best_z < 0 or attack_move or rc_px <= bd_px:
			if attack_move:
				v.toggle_follower(picked_rc)
				v.flash("%s ahora te escolta" % rc_ch.char_name if rc_ch.follow_id == v.controlled_id else "%s dejó de escoltar" % rc_ch.char_name)
			else:
				v.focus_principal(picked_rc)
				v.flash("Controlando a %s" % rc_ch.char_name)
			return
	if best_z >= 0:
		v.world.cmd_attack(ids, best_z, queue)
		return
	for npc in v.world.npcs:
		if npc["alive"] and npc["faction"] == "hostil" and v.world.cell_visible(v.world.cell_of(npc["pos"])):
			if screen_pos(v, npc["pos"], 0.85).distance_to(mp) < 32.0 or npc["pos"].distance_to(t) < 1.1:
				v.world.cmd_attack_npc(ids, npc["id"], queue)
				return
	for cid in v.world.containers:
		var c: LootContainer = v.world.containers[cid]
		if c.is_body or v.world.cell_visible(v.world.cell_of(c.pos)):
			if screen_pos(v, c.pos, 0.4).distance_to(mp) < 30.0 or c.pos.distance_to(t) < 0.95:
				if c.is_empty():
					if not c.is_body:
						if c.restock_in > 0.0:
							v.flash("Caja vacía (se repone en %ds)" % int(ceil(c.restock_in)))
						else:
							v.flash("Caja vacía")
						return
					continue
				v.world.cmd_loot(ids, cid, queue)
				return
	for r in v.world.recruits:
		if not r["taken"] and v.world.cell_visible(v.world.cell_of(r["pos"])) and (screen_pos(v, r["pos"], 0.85).distance_to(mp) < 32.0 or r["pos"].distance_to(t) < 1.0):
			v._report(v.world.cmd_recruit(actor_ids, r["id"]))
			return
	for npc in v.world.npcs:
		if npc["alive"] and v.world.cell_visible(v.world.cell_of(npc["pos"])):
			if screen_pos(v, npc["pos"], 0.85).distance_to(mp) < 32.0 or npc["pos"].distance_to(t) < 1.1:
				if npc["faction"] == "hostil" or attack_move:
					v.world.cmd_attack_npc(ids, npc["id"], queue)
				else:
					v.community_clicked.emit(npc["cid"])
				return
	for comm in v.world.communities:
		if comm["alive"] and comm["faction"] != "hostil" and v.world.cell_explored(v.world.cell_of(comm["pos"])):
			if screen_pos(v, comm["pos"], 1.0).distance_to(mp) < 34.0 or comm["pos"].distance_to(t) < 1.8:
				v.community_clicked.emit(comm["idx"])
				return
	for st in v.world.sites:
		if not st["founded"] and v.world.cell_explored(v.world.world_cell(st["pos"])) and (screen_pos(v, st["pos"], 1.0).distance_to(mp) < 38.0 or st["pos"].distance_to(t) < 1.6):
			v._report(v.world.cmd_found(actor_ids, st["id"], queue))
			return
	for nid in v.world.resource_nodes:
		var nd: Dictionary = v.world.resource_nodes[nid]
		if int(nd.get("amount", 0)) > 0 and v.world.cell_explored(v.world.cell_of(nd["pos"])):
			if screen_pos(v, nd["pos"], 0.45).distance_to(mp) < 30.0 or nd["pos"].distance_to(t) < 1.0:
				v.world.cmd_gather(ids, nid, queue)
				return
	var g: Grid = v.world.grid
	var i := g.idx(cell.x, cell.y)
	if g.blueprints.has(i):
		v.world.cmd_help_build(ids, cell, queue)
		return
	if g.upgrades.has(i):
		v.world.cmd_help_upgrade(ids, cell, queue)
		return
	var pid := g.piece[i]
	if pid != "" and i != g.central_idx:
		if g.defs[pid].get("requiere_operador", false):
			var cur_op := int(g.operators.get(i, -1))
			var already_manned: bool = cur_op >= 0 and cur_op < v.world.chars.size() and v.world.chars[cur_op].alive
			if already_manned:
				if g.hp[i] < g.max_hp(pid):
					v.world.cmd_repair(ids, cell, false, queue)
				else:
					v.flash("Puesto ocupado por %s" % v.world.chars[cur_op].char_name)
				return
			var op_id := int(actor_ids[0])
			if actor_ids.size() > 1:
				for cid in actor_ids:
					if int(cid) != v.controlled_id:
						op_id = int(cid)
						break
			var err_op: String = v.world.cmd_operate(op_id, cell)
			if err_op == "" and op_id != v.controlled_id:
				v.selected.erase(op_id)
			v._report(err_op)
			return
		if g.hp[i] < g.max_hp(pid):
			v.world.cmd_repair(ids, cell, false, queue)
			return
	if pid == Grid.CENTRAL_ID and g.hp[i] < g.max_hp(pid):
		v.world.cmd_repair(ids, cell, false, queue)
		return


static func manual_move_vector(v) -> Vector2:
	var no_mod := not Input.is_key_pressed(KEY_CTRL) and not Input.is_key_pressed(KEY_ALT)
	var move_inp := Vector2(
		float(Input.is_key_pressed(KEY_RIGHT) or (no_mod and Input.is_key_pressed(KEY_D))) - float(Input.is_key_pressed(KEY_LEFT) or (no_mod and Input.is_key_pressed(KEY_A))),
		float(Input.is_key_pressed(KEY_DOWN) or (no_mod and Input.is_key_pressed(KEY_S))) - float(Input.is_key_pressed(KEY_UP) or (no_mod and Input.is_key_pressed(KEY_W))))
	if move_inp == Vector2.ZERO:
		return Vector2.ZERO
	var yaw_b := Basis(Vector3.UP, v._cam_yaw)
	var m3 := yaw_b * Vector3(move_inp.x, 0.0, move_inp.y).normalized()
	return Vector2(m3.x, m3.z)


static func update_manual_input(v) -> void:
	var ch: Character = v.active_controlled()
	if ch == null:
		v.world.set_manual_control(-1, Vector2.ZERO, false)
		v._firing_held = false
		return
	if v.input_blocked:
		v.world.set_manual_control(ch.id, Vector2.ZERO, false)
		v._firing_held = false
		return
	var move_dir := manual_move_vector(v)
	var sprint := move_dir != Vector2.ZERO and Input.is_key_pressed(KEY_SHIFT)
	v.world.set_manual_control(ch.id, move_dir, sprint)
	if v._firing_held:
		if v.sim_paused or v.build_piece != "" or v.demolish or v.upgrade_mode or v.world.is_operating(ch) or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			v._firing_held = false
		else:
			v.world.cmd_manual_fire(ch.id, mouse_tile(v))


static func update_camera(v, delta: float) -> void:
	if absf(v._cam_dist - v._cam_dist_target) > 0.005 or absf(v._cam_pitch - v._cam_pitch_target) > 0.01:
		var zk := minf(delta * 12.0, 1.0)
		v._cam_dist = lerpf(v._cam_dist, v._cam_dist_target, zk)
		v._cam_pitch = lerpf(v._cam_pitch, v._cam_pitch_target, zk)
		v._apply_camera_rig()
	if not v.input_blocked and not Input.is_key_pressed(KEY_CTRL):
		var rotating_piece: bool = v.build_piece != "" and v.world.grid.is_orientable(v.build_piece)
		var rot_r := 0.0 if rotating_piece else float(Input.is_key_pressed(KEY_R))
		var rot := rot_r - float(Input.is_key_pressed(KEY_Q))
		if rot != 0.0:
			v._cam_yaw += rot * 1.8 * delta
			v._cam_yaw_target = v._cam_yaw
			v._cam_pivot.rotation.y = v._cam_yaw
	if absf(angle_difference(v._cam_yaw, v._cam_yaw_target)) > 0.002:
		v._cam_yaw = lerp_angle(v._cam_yaw, v._cam_yaw_target, minf(delta * 10.0, 1.0))
		v._cam_pivot.rotation.y = v._cam_yaw
	# Siempre hay un personaje seleccionado y, con la mira central, la cámara siempre lo sigue.
	var sel_ch: Character = v.active_controlled()
	if sel_ch != null and v.selected.is_empty():
		v.selected = [sel_ch.id]
		v._sync_followers_to_principal()
	if is_mouse_captured():
		v._follow_cam = true
	if v._follow_cam:
		var ch: Character = v.active_controlled()
		if ch != null:
			var target3 := Vector3(ch.pos.x * v.TILE, 0.0, ch.pos.y * v.TILE)
			v._cam_pivot.position = v._cam_pivot.position.lerp(target3, minf(delta * 10.0, 1.0))
	if not v.input_blocked and not is_mouse_captured() and not v._panning and not v._rotating and not v._boxing and v.get_viewport() != null and v.get_viewport().gui_get_hovered_control() == null:
		var win: Window = v.get_window()
		if win == null or win.has_focus():
			var vp: Vector2 = v.get_viewport().get_visible_rect().size
			var mp: Vector2 = v.get_viewport().get_mouse_position()
			if vp.x > 0.0 and vp.y > 0.0 and mp.x >= 0.0 and mp.y >= 0.0 and mp.x <= vp.x and mp.y <= vp.y:
				var edge := Vector2.ZERO
				var edge_px: float = v.EDGE_PAN_PX
				if mp.x <= edge_px:
					edge.x -= 1.0 - clampf(mp.x / edge_px, 0.0, 1.0) * 0.45
				elif mp.x >= vp.x - edge_px:
					edge.x += 1.0 - clampf((vp.x - mp.x) / edge_px, 0.0, 1.0) * 0.45
				if mp.y <= edge_px:
					edge.y -= 1.0 - clampf(mp.y / edge_px, 0.0, 1.0) * 0.45
				elif mp.y >= vp.y - edge_px:
					edge.y += 1.0 - clampf((vp.y - mp.y) / edge_px, 0.0, 1.0) * 0.45
				if edge != Vector2.ZERO:
					v._follow_cam = false
					var yaw_b := Basis(Vector3.UP, v._cam_yaw)
					var move3 := yaw_b * Vector3(edge.x, 0.0, edge.y)
					v._cam_pivot.position += move3 * (14.0 + v._cam_dist * 0.7) * GameSettings.cam_speed * delta
	var max_x: float = float(v.world.grid.width) * v.TILE
	var max_z: float = float(v.world.grid.height) * v.TILE
	v._cam_pivot.position.x = clampf(v._cam_pivot.position.x, 0.0, max_x)
	v._cam_pivot.position.z = clampf(v._cam_pivot.position.z, 0.0, max_z)
