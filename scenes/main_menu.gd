extends Control
## Menú principal: continuar, cargar ranuras, nueva partida, récords y opciones.

var _slots_panel: PanelContainer
var _slots_box: VBoxContainer
var _records_panel: PanelContainer
var _records_box: VBoxContainer
var _confirm_panel: PanelContainer
var _options_panel: OptionsPanel

func _ready() -> void:
	GameSettings.ensure_loaded()
	GameSettings.apply_display()

	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.06)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	vb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	vb.grow_vertical = Control.GROW_DIRECTION_BOTH
	vb.custom_minimum_size = Vector2(400, 0)
	vb.add_theme_constant_override("separation", 12)
	add_child(vb)

	var t := Label.new()
	t.text = "TD-Z"
	t.add_theme_font_size_override("font_size", 72)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)

	var s := Label.new()
	s.text = "Defendé tu base. Explorá. Negociá. Sobreviví."
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.modulate = Color(1, 1, 1, 0.72)
	vb.add_child(s)

	var cont := Button.new()
	cont.text = "Continuar partida"
	cont.custom_minimum_size = Vector2(0, 46)
	cont.disabled = not SaveGame.any_exists()
	cont.pressed.connect(_continue_latest)
	vb.add_child(cont)

	var load_b := Button.new()
	load_b.text = "Cargar ranura"
	load_b.custom_minimum_size = Vector2(0, 44)
	load_b.disabled = not SaveGame.any_exists()
	load_b.pressed.connect(_open_slots)
	vb.add_child(load_b)

	var play := Button.new()
	play.text = "Nueva partida"
	play.custom_minimum_size = Vector2(0, 46)
	play.pressed.connect(func():
		if SaveGame.exists(-1):
			_confirm_panel.visible = true
		else:
			_start_new_game())
	vb.add_child(play)

	var rec_b := Button.new()
	rec_b.text = "Récords de supervivencia"
	rec_b.custom_minimum_size = Vector2(0, 42)
	rec_b.pressed.connect(_open_records)
	vb.add_child(rec_b)

	var opt_b := Button.new()
	opt_b.text = "Opciones y controles"
	opt_b.custom_minimum_size = Vector2(0, 42)
	opt_b.pressed.connect(func():
		_options_panel.refresh()
		_options_panel.visible = true)
	vb.add_child(opt_b)

	var quit := Button.new()
	quit.text = "Salir"
	quit.custom_minimum_size = Vector2(0, 42)
	quit.pressed.connect(func(): get_tree().quit())
	vb.add_child(quit)

	var tip := Label.new()
	tip.text = "Dentro de la partida apretá %s para ver la ayuda y %s para el mapa táctico." % [GameSettings.key_name("help"), GameSettings.key_name("tactical_map")]
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.modulate = Color(1, 1, 1, 0.62)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(tip)

	_build_modals()
	(cont if SaveGame.any_exists() else play).grab_focus()

func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.11, 0.97)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	return sb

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
	_records_box = VBoxContainer.new()
	_records_box.add_theme_constant_override("separation", 8)
	_records_panel.add_child(_records_box)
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
	add_child(_options_panel)

func _continue_latest() -> void:
	var slot := -1
	if not SaveGame.exists(-1):
		for s in SaveGame.SLOT_COUNT:
			if SaveGame.exists(s):
				slot = s
				break
	SaveGame.requested_slot = slot
	SaveGame.load_requested = true
	get_tree().change_scene_to_file("res://scenes/game.tscn")

func _start_new_game() -> void:
	SaveGame.load_requested = false
	SaveGame.requested_slot = -1
	get_tree().change_scene_to_file("res://scenes/game.tscn")

func _open_slots() -> void:
	for ch in _slots_box.get_children():
		ch.queue_free()
	var hdr := HBoxContainer.new()
	_slots_box.add_child(hdr)
	var tl := Label.new()
	tl.text = "CARGAR PARTIDA"
	tl.add_theme_font_size_override("font_size", 18)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)
	var cls := Button.new()
	cls.text = "Cerrar"
	cls.pressed.connect(func(): _slots_panel.visible = false)
	hdr.add_child(cls)

	var slots: Array[int] = [-1, 0, 1, 2]
	for s in slots:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var sum := SaveGame.slot_summary(s)
		var sname := "Guardado rápido / Auto" if s < 0 else "Ranura %d" % (s + 1)
		var desc := "Vacía"
		if not sum.is_empty():
			var secs := int(sum["time"])
			desc = "%02d:%02d · Oleada %d · %d bajas (%s)" % [secs / 60, secs % 60, int(sum["wave_n"]), int(sum["kills"]), str(sum["saved_at"])]
		var lbl := Label.new()
		lbl.text = "%s\n%s" % [sname, desc]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)
		var lb := Button.new()
		lb.text = "Cargar"
		lb.custom_minimum_size = Vector2(90, 34)
		lb.disabled = sum.is_empty()
		var sl := s
		lb.pressed.connect(func():
			SaveGame.requested_slot = sl
			SaveGame.load_requested = true
			get_tree().change_scene_to_file("res://scenes/game.tscn"))
		row.add_child(lb)
		var db := Button.new()
		db.text = "Borrar"
		db.custom_minimum_size = Vector2(76, 34)
		db.disabled = sum.is_empty()
		db.pressed.connect(func():
			SaveGame.delete(sl)
			_open_slots())
		row.add_child(db)
		_slots_box.add_child(row)
	_slots_panel.visible = true

func _open_records() -> void:
	for ch in _records_box.get_children():
		ch.queue_free()
	var hdr := HBoxContainer.new()
	_records_box.add_child(hdr)
	var tl := Label.new()
	tl.text = "MEJORES PARTIDAS"
	tl.add_theme_font_size_override("font_size", 18)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)
	var cls := Button.new()
	cls.text = "Cerrar"
	cls.pressed.connect(func(): _records_panel.visible = false)
	hdr.add_child(cls)

	var recs := SaveGame.load_records()
	if recs.is_empty():
		var e := Label.new()
		e.text = "Todavía no hay partidas terminadas registradas."
		_records_box.add_child(e)
	else:
		for k in recs.size():
			var rc: Dictionary = recs[k]
			var rt := int(rc.get("time", 0.0))
			var rl := Label.new()
			rl.text = "#%d · Día %d · %02d:%02d · %d oleadas · %d abatidos · %.1f%% expl · Pts %d\n    %s (%s)" % [
				k + 1, int(rc.get("day", 1)), rt / 60, rt % 60, int(rc.get("waves", 0)), int(rc.get("kills", 0)), float(rc.get("explored", 0.0)), int(rc.get("score", 0)), str(rc.get("reason", "")), str(rc.get("date", ""))]
			rl.add_theme_font_size_override("font_size", 12)
			_records_box.add_child(rl)
	_records_panel.visible = true

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		_slots_panel.visible = false
		_records_panel.visible = false
		_confirm_panel.visible = false
		_options_panel.visible = false
