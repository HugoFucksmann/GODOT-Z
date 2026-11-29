extends Control
## Menú principal con diorama 3D animado en vivo: continuar, ranuras, nueva partida, récords y opciones.

var _slots_panel: PanelContainer
var _slots_box: VBoxContainer
var _records_panel: PanelContainer
var _records_scroll: ScrollContainer
var _records_box: VBoxContainer
var _confirm_panel: PanelContainer
var _options_panel: OptionsPanel
var _cont_btn: Button
var _load_btn: Button
var _play_btn: Button
var _tip_lbl: Label

var _cam_pivot: Node3D
var _fire_light: OmniLight3D
var _flame1: Node3D
var _flame2: Node3D
var _flag: Node3D
var _t := 0.0

func _ready() -> void:
	GameSettings.ensure_loaded()
	GameSettings.apply_display()
	theme = GameTheme.build()

	_build_3d_backdrop()

	# Degradado sutil izquierdo para legibilidad sobre el diorama 3D
	var scrim := Panel.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	scrim.offset_right = 430.0
	var sb_scrim := StyleBoxFlat.new()
	sb_scrim.bg_color = Color(0.036, 0.048, 0.062, 0.90)
	sb_scrim.border_color = Color(0.24, 0.34, 0.32, 0.72)
	sb_scrim.border_width_right = 2
	scrim.add_theme_stylebox_override("panel", sb_scrim)
	add_child(scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	margin.offset_right = 416.0
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 9)
	margin.add_child(vb)

	var badge := Label.new()
	badge.text = "SUPERVIVENCIA TÁCTICA 3D"
	badge.add_theme_font_size_override("font_size", 11)
	badge.add_theme_color_override("font_color", Color(0.48, 0.88, 0.62))
	vb.add_child(badge)

	var t := Label.new()
	t.text = "TD-Z"
	t.add_theme_font_size_override("font_size", 58)
	t.add_theme_color_override("font_color", Color(0.96, 0.98, 0.97))
	vb.add_child(t)

	var s := Label.new()
	s.text = "Construí, defendé y sobreviví."
	s.add_theme_font_size_override("font_size", 13)
	s.add_theme_color_override("font_color", Color(0.70, 0.77, 0.80))
	vb.add_child(s)

	var sep := HSeparator.new()
	vb.add_child(sep)

	var has_save := SaveGame.any_exists()
	_cont_btn = Button.new()
	_cont_btn.text = "  Continuar"
	_cont_btn.icon = GameIcons.get_icon("play", Color(0.85, 1.0, 0.88), 18)
	_cont_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_cont_btn.custom_minimum_size = Vector2(0, 44)
	_cont_btn.pressed.connect(_continue_latest)
	vb.add_child(_cont_btn)

	_play_btn = Button.new()
	_play_btn.text = "  Nueva partida"
	_play_btn.icon = GameIcons.get_icon("base", Color(0.86, 0.94, 0.98), 18)
	_play_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_play_btn.custom_minimum_size = Vector2(0, 42)
	_play_btn.pressed.connect(func():
		if not SaveGame.read_raw(-1).is_empty():
			_close_modals()
			_confirm_panel.visible = true
		else:
			_start_new_game())
	vb.add_child(_play_btn)

	_load_btn = Button.new()
	_load_btn.text = "  Cargar ranura"
	_load_btn.icon = GameIcons.get_icon("load", Color(0.84, 0.90, 0.96), 18)
	_load_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_load_btn.custom_minimum_size = Vector2(0, 38)
	_load_btn.pressed.connect(_open_slots)
	vb.add_child(_load_btn)

	var row_sub := HBoxContainer.new()
	row_sub.add_theme_constant_override("separation", 8)
	vb.add_child(row_sub)

	var rec_b := Button.new()
	rec_b.text = " Récords"
	rec_b.icon = GameIcons.get_icon("trophy", Color(0.98, 0.84, 0.42), 16)
	rec_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rec_b.custom_minimum_size = Vector2(0, 36)
	rec_b.pressed.connect(_open_records)
	row_sub.add_child(rec_b)

	var opt_b := Button.new()
	opt_b.text = " Opciones"
	opt_b.icon = GameIcons.get_icon("settings", Color(0.76, 0.88, 0.94), 16)
	opt_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_b.custom_minimum_size = Vector2(0, 36)
	opt_b.pressed.connect(func():
		_close_modals()
		_options_panel.refresh()
		_options_panel.visible = true)
	row_sub.add_child(opt_b)

	var quit := Button.new()
	quit.text = "  Salir"
	quit.icon = GameIcons.get_icon("close", Color(0.92, 0.62, 0.62), 16)
	quit.alignment = HORIZONTAL_ALIGNMENT_LEFT
	quit.custom_minimum_size = Vector2(0, 34)
	quit.pressed.connect(func(): get_tree().quit())
	vb.add_child(quit)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	var recs := SaveGame.load_records()
	if not recs.is_empty():
		var best: Dictionary = recs[0]
		var rt := int(best.get("time", 0.0))
		var rcard := PanelContainer.new()
		rcard.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.08, 0.11, 0.13, 0.9), Color(0.35, 0.48, 0.42, 0.85), 6, 8, 1))
		var rhb := HBoxContainer.new()
		rhb.add_theme_constant_override("separation", 8)
		rcard.add_child(rhb)
		var rico := TextureRect.new()
		rico.texture = GameIcons.get_icon("trophy", Color(0.98, 0.84, 0.42), 18)
		rico.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		rhb.add_child(rico)
		var rlbl := Label.new()
		rlbl.text = "Día %d · %02d:%02d · %d oleadas · %d bajas" % [
			int(best.get("day", 1)), rt / 60, rt % 60, int(best.get("waves", 0)), int(best.get("kills", 0))]
		rlbl.add_theme_font_size_override("font_size", 12)
		rlbl.add_theme_color_override("font_color", Color(0.95, 0.86, 0.50))
		rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rhb.add_child(rlbl)
		vb.add_child(rcard)

	_tip_lbl = Label.new()
	_tip_lbl.add_theme_font_size_override("font_size", 11)
	_tip_lbl.add_theme_color_override("font_color", Color(0.60, 0.68, 0.72))
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_tip_lbl)
	_update_tip_text()

	_refresh_save_buttons()
	_build_modals()
	(_cont_btn if has_save else _play_btn).grab_focus()

func _build_3d_backdrop() -> void:
	var svc := SubViewportContainer.new()
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)

	var vp := SubViewport.new()
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	svc.add_child(vp)

	var scene := Node3D.new()
	vp.add_child(scene)

	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.05, 0.08, 0.15)
	sky_mat.sky_horizon_color = Color(0.32, 0.22, 0.24)
	sky_mat.ground_bottom_color = Color(0.04, 0.05, 0.06)
	sky_mat.ground_horizon_color = Color(0.22, 0.16, 0.18)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.18, 0.22, 0.30)
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.16, 0.13, 0.16)
	env.fog_density = 0.018
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28.0, 42.0, 0.0)
	sun.light_color = Color(0.75, 0.62, 0.68)
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	scene.add_child(sun)

	# Suelo de campamento
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(72.0, 72.0)
	ground.mesh = pm
	ground.material_override = Art.mat(Color(0.17, 0.22, 0.14), 0.95)
	scene.add_child(ground)

	var central := Art.create_central(2.0)
	central["root"].position = Vector3(3.0, 0.0, 0.0)
	scene.add_child(central["root"])
	_fire_light = central.get("light", null)
	_flame1 = central.get("flame1", null)
	_flame2 = central.get("flame2", null)
	_flag = central.get("flag", null)

	# Anillo defensivo de muestra
	for p_info in [
		["torre_vigia", Vector3(-1.5, 0.0, -3.5), 0.0],
		["foco", Vector3(6.5, 0.0, 3.2), 0.0],
		["muro_madera", Vector3(0.5, 0.0, -4.5), 0.0],
		["muro_madera", Vector3(2.5, 0.0, -4.5), 0.0],
		["barricada_piedra", Vector3(6.2, 0.0, -2.5), 1.57],
		["torreta", Vector3(5.8, 0.0, -0.4), 0.0],
		["huerto", Vector3(0.8, 0.0, 3.8), 0.0],
	]:
		var pn := Art.create_piece(str(p_info[0]), 2.0)
		pn["root"].position = p_info[1] as Vector3
		pn["root"].rotation.y = float(p_info[2])
		if pn.has("op_q"):
			pn["op_q"].visible = false
		if pn.has("op_head"):
			pn["op_head"].visible = true
		scene.add_child(pn["root"])

	# Supervivientes de guardia y coche abandonado
	var s1 := Art.create_person(Color(0.25, 0.55, 0.9), Color(0.2, 0.12, 0.07), "", false)
	s1["root"].position = Vector3(1.4, 0.0, 1.5)
	s1["rig"].rotation.y = 2.4
	s1["lbl"].visible = false
	s1["hp"]["root"].visible = false
	scene.add_child(s1["root"])

	var s2 := Art.create_person(Color(0.9, 0.55, 0.15), Color(0.1, 0.1, 0.12), "", false)
	s2["root"].position = Vector3(4.6, 0.0, 1.8)
	s2["rig"].rotation.y = -0.6
	s2["lbl"].visible = false
	s2["hp"]["root"].visible = false
	scene.add_child(s2["root"])

	var car := Art.create_road_prop("car", Color(0.5, 0.22, 0.18))
	car.position = Vector3(9.0, 0.0, -5.0)
	car.rotation.y = 0.45
	scene.add_child(car)

	# Árboles alrededor
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for _i in 36:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(9.5, 24.0)
		var prop := MeshInstance3D.new()
		prop.mesh = Art.decor_mesh("tree" if rng.randf() < 0.72 else "rock")
		prop.material_override = Art.vcolor_material()
		var sc := rng.randf_range(0.9, 1.45)
		prop.position = Vector3(3.0 + cos(ang) * dist, 0.0, sin(ang) * dist)
		prop.rotation.y = rng.randf() * TAU
		prop.scale = Vector3(sc, sc, sc)
		scene.add_child(prop)

	_cam_pivot = Node3D.new()
	_cam_pivot.position = Vector3(1.5, 0.8, 0.0)
	scene.add_child(_cam_pivot)
	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.position = Vector3(0.0, 8.2, 14.5)
	cam.rotation_degrees = Vector3(-26.0, 0.0, 0.0)
	cam.current = true
	_cam_pivot.add_child(cam)

func _process(delta: float) -> void:
	_t += delta
	if _cam_pivot != null:
		_cam_pivot.rotation.y = sin(_t * 0.14) * 0.42 + 0.35
	if _flag != null:
		_flag.rotation.y = sin(_t * 3.8) * 0.22
	if _flame1 != null:
		_flame1.scale = Vector3(1.0, 1.0 + sin(_t * 11.0) * 0.16, 1.0)
	if _flame2 != null:
		_flame2.scale = Vector3(1.0, 1.0 + cos(_t * 14.0) * 0.2, 1.0)
	if _fire_light != null:
		_fire_light.light_energy = 3.8 + sin(_t * 13.0) * 0.5

func _panel_style() -> StyleBoxFlat:
	return GameTheme.panel_box(Color(0.075, 0.092, 0.11, 0.97), Color(0.28, 0.38, 0.42, 0.95), 8, 16, 1)

func _build_modals() -> void:
	_slots_panel = PanelContainer.new()
	_slots_panel.add_theme_stylebox_override("panel", _panel_style())
	_slots_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_slots_panel.custom_minimum_size = Vector2(540, 320)
	_slots_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_slots_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_slots_panel.visible = false
	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 8)
	_slots_panel.add_child(_slots_box)
	add_child(_slots_panel)

	_records_panel = PanelContainer.new()
	_records_panel.add_theme_stylebox_override("panel", _panel_style())
	_records_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_records_panel.custom_minimum_size = Vector2(560, 340)
	_records_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_records_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_records_panel.visible = false
	_records_scroll = ScrollContainer.new()
	_records_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_records_scroll.custom_minimum_size = Vector2(540, 320)
	_records_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_records_panel.add_child(_records_scroll)
	_records_box = VBoxContainer.new()
	_records_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_records_box.add_theme_constant_override("separation", 8)
	_records_scroll.add_child(_records_box)
	add_child(_records_panel)

	_confirm_panel = PanelContainer.new()
	_confirm_panel.add_theme_stylebox_override("panel", _panel_style())
	_confirm_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_confirm_panel.custom_minimum_size = Vector2(420, 160)
	_confirm_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_confirm_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_confirm_panel.visible = false
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 12)
	_confirm_panel.add_child(cvb)
	var cl := Label.new()
	cl.text = "Hay una partida guardada en el guardado rápido.\n¿Querés iniciar una partida nueva igual?"
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cvb.add_child(cl)
	var chb := HBoxContainer.new()
	chb.add_theme_constant_override("separation", 10)
	chb.alignment = BoxContainer.ALIGNMENT_CENTER
	cvb.add_child(chb)
	var yes_b := Button.new()
	yes_b.text = "Sí, nueva partida"
	yes_b.custom_minimum_size = Vector2(150, 36)
	yes_b.pressed.connect(_start_new_game)
	chb.add_child(yes_b)
	var no_b := Button.new()
	no_b.text = "Cancelar"
	no_b.custom_minimum_size = Vector2(120, 36)
	no_b.pressed.connect(func(): _confirm_panel.visible = false)
	chb.add_child(no_b)
	add_child(_confirm_panel)

	_options_panel = OptionsPanel.new()
	_options_panel.visible = false
	_options_panel.settings_changed.connect(_update_tip_text)
	add_child(_options_panel)

func _update_tip_text() -> void:
	if _tip_lbl != null:
		_tip_lbl.text = "Combate: WASD/Flechas mover · Mouse apuntar/disparar · Bordes cámara · %s Ayuda" % GameSettings.key_name("help")

func _refresh_save_buttons() -> void:
	var has_save := SaveGame.any_exists()
	if _cont_btn != null:
		_cont_btn.disabled = not has_save
		if has_save:
			GameTheme.accent_button(_cont_btn, Color(0.16, 0.34, 0.24, 0.98), Color(0.45, 0.86, 0.58, 1.0))
		else:
			_cont_btn.remove_theme_stylebox_override("normal")
			_cont_btn.remove_theme_stylebox_override("hover")
			_cont_btn.remove_theme_stylebox_override("pressed")
	if _load_btn != null:
		_load_btn.disabled = not has_save
	if _play_btn != null:
		if not has_save:
			GameTheme.accent_button(_play_btn, Color(0.16, 0.34, 0.24, 0.98), Color(0.45, 0.86, 0.58, 1.0))
		else:
			_play_btn.remove_theme_stylebox_override("normal")
			_play_btn.remove_theme_stylebox_override("hover")
			_play_btn.remove_theme_stylebox_override("pressed")

func _continue_latest() -> void:
	var best_slot := -1
	var best_ts := ""
	var found := false
	for s in [-1, 0, 1, 2]:
		var d := SaveGame.read_raw(s)
		if d.is_empty():
			continue
		var ts := str(d.get("saved_at", ""))
		if not found or ts > best_ts:
			found = true
			best_ts = ts
			best_slot = s
	SaveGame.requested_slot = best_slot
	SaveGame.load_requested = true
	get_tree().change_scene_to_file("res://scenes/game.tscn")

func _start_new_game() -> void:
	SaveGame.load_requested = false
	SaveGame.requested_slot = -1
	get_tree().change_scene_to_file("res://scenes/game.tscn")

func _close_modals() -> void:
	if _slots_panel != null:
		_slots_panel.visible = false
	if _records_panel != null:
		_records_panel.visible = false
	if _confirm_panel != null:
		_confirm_panel.visible = false
	if _options_panel != null:
		_options_panel.visible = false

func _open_slots() -> void:
	_close_modals()
	for ch in _slots_box.get_children():
		ch.queue_free()
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	_slots_box.add_child(hdr)
	var ico := TextureRect.new()
	ico.texture = GameIcons.get_icon("load", Color(0.55, 0.86, 0.96), 18)
	ico.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	hdr.add_child(ico)
	var tl := Label.new()
	tl.text = "CARGAR PARTIDA"
	tl.add_theme_font_size_override("font_size", 17)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)
	var cls := Button.new()
	cls.icon = GameIcons.get_icon("close", Color(0.92, 0.94, 0.96), 16)
	cls.tooltip_text = "Cerrar (Esc)"
	cls.custom_minimum_size = Vector2(32, 30)
	GameTheme.style_icon_btn(cls, 4)
	cls.pressed.connect(func(): _slots_panel.visible = false)
	hdr.add_child(cls)

	var slots: Array[int] = [-1, 0, 1, 2]
	for s in slots:
		var sum := SaveGame.slot_summary(s)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.085, 0.11, 0.135, 0.92), Color(0.22, 0.30, 0.35, 0.85), 6, 8, 1))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var sname := "Autoguardado" if s < 0 else "Ranura %d" % (s + 1)
		var desc := "Vacía"
		if not sum.is_empty():
			var secs := int(sum["time"])
			desc = "%02d:%02d · O%d · %d bajas · %s" % [secs / 60, secs % 60, int(sum["wave_n"]), int(sum["kills"]), str(sum["saved_at"])]
		var lbl := Label.new()
		lbl.text = "%s\n%s" % [sname, desc]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.55, 0.62, 0.66) if sum.is_empty() else Color(0.90, 0.94, 0.95))
		row.add_child(lbl)
		var lb := Button.new()
		lb.text = " Cargar"
		lb.icon = GameIcons.get_icon("play", Color(0.58, 0.96, 0.68), 15)
		lb.focus_mode = Control.FOCUS_NONE
		lb.custom_minimum_size = Vector2(92, 34)
		lb.disabled = sum.is_empty()
		var sl := s
		lb.pressed.connect(func():
			SaveGame.requested_slot = sl
			SaveGame.load_requested = true
			get_tree().change_scene_to_file("res://scenes/game.tscn"))
		row.add_child(lb)
		var db := Button.new()
		db.icon = GameIcons.get_icon("trash", Color(0.95, 0.50, 0.48), 15)
		db.tooltip_text = "Borrar ranura"
		db.custom_minimum_size = Vector2(36, 34)
		db.disabled = sum.is_empty()
		GameTheme.style_icon_btn(db, 4)
		db.pressed.connect(func():
			SaveGame.delete(sl)
			_refresh_save_buttons()
			_open_slots())
		row.add_child(db)
		_slots_box.add_child(card)
	_refresh_save_buttons()
	_slots_panel.visible = true

func _open_records() -> void:
	_close_modals()
	for ch in _records_box.get_children():
		ch.queue_free()
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	_records_box.add_child(hdr)
	var ico := TextureRect.new()
	ico.texture = GameIcons.get_icon("trophy", Color(0.98, 0.84, 0.42), 18)
	ico.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	hdr.add_child(ico)
	var tl := Label.new()
	tl.text = "MEJORES PARTIDAS"
	tl.add_theme_font_size_override("font_size", 17)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)
	var cls := Button.new()
	cls.icon = GameIcons.get_icon("close", Color(0.92, 0.94, 0.96), 16)
	cls.tooltip_text = "Cerrar (Esc)"
	cls.custom_minimum_size = Vector2(32, 30)
	GameTheme.style_icon_btn(cls, 4)
	cls.pressed.connect(func(): _records_panel.visible = false)
	hdr.add_child(cls)

	var recs := SaveGame.load_records()
	if recs.is_empty():
		var e := Label.new()
		e.text = "Sin partidas registradas."
		e.add_theme_color_override("font_color", Color(0.65, 0.72, 0.76))
		_records_box.add_child(e)
	else:
		for k in recs.size():
			var rc: Dictionary = recs[k]
			var rt := int(rc.get("time", 0.0))
			var card := PanelContainer.new()
			var top_col := Color(0.95, 0.82, 0.36, 0.75) if k == 0 else Color(0.22, 0.30, 0.34, 0.75)
			card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.085, 0.11, 0.135, 0.92), top_col, 6, 8, 1))
			var rl := Label.new()
			rl.text = "#%d · Día %d · %02d:%02d · O%d · %d bajas · %.0f%% expl · %d pts\n%s (%s)" % [
				k + 1, int(rc.get("day", 1)), rt / 60, rt % 60, int(rc.get("waves", 0)), int(rc.get("kills", 0)), float(rc.get("explored", 0.0)), int(rc.get("score", 0)), str(rc.get("reason", "")), str(rc.get("date", ""))]
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rl.add_theme_font_size_override("font_size", 12)
			card.add_child(rl)
			_records_box.add_child(card)
	if _records_scroll != null:
		_records_scroll.scroll_vertical = 0
	_records_panel.visible = true

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		_slots_panel.visible = false
		_records_panel.visible = false
		_confirm_panel.visible = false
		_options_panel.visible = false
