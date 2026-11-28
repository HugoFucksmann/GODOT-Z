class_name OptionsPanel
extends PanelContainer
## Panel reutilizable de Opciones (audio, gráficos, jugabilidad y atajos de teclado reasignables).

signal settings_changed
signal closed

var _master_sl: HSlider
var _sfx_sl: HSlider
var _amb_sl: HSlider
var _muted_cb: CheckBox
var _full_cb: CheckBox
var _shadows_cb: CheckBox
var _cam_sl: HSlider
var _pause_cb: CheckBox
var _hide_dir_cb: CheckBox
var _key_btns := {}
var _rebinding := ""
var _status_lbl: Label

func _ready() -> void:
	GameSettings.ensure_loaded()
	theme = GameTheme.build()
	add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.07, 0.09, 0.11, 0.97), Color(0.28, 0.38, 0.42, 0.95), 8, 16, 1))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(560, 520)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	visibility_changed.connect(func():
		if not visible and _rebinding != "":
			_rebinding = ""
			if _status_lbl != null:
				_status_lbl.text = ""
			refresh())

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var title := Label.new()
	title.text = "OPCIONES Y CONTROLES"
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_b := Button.new()
	close_b.text = "Cerrar"
	close_b.pressed.connect(func():
		_rebinding = ""
		if _status_lbl != null:
			_status_lbl.text = ""
		visible = false
		closed.emit())
	hdr.add_child(close_b)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size = Vector2(530, 410)
	vb.add_child(sc)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	sc.add_child(body)

	_add_section(body, "Audio")
	_master_sl = _add_slider(body, "Volumen general", 0.0, 1.0, 0.05, func(v):
		GameSettings.master_vol = v
		_commit())
	_sfx_sl = _add_slider(body, "Efectos (SFX)", 0.0, 1.0, 0.05, func(v):
		GameSettings.sfx_vol = v
		_commit())
	_amb_sl = _add_slider(body, "Ambiente día/noche", 0.0, 1.0, 0.05, func(v):
		GameSettings.ambient_vol = v
		_commit())
	_muted_cb = _add_check(body, "Silenciar todo el sonido", func(on):
		GameSettings.muted = on
		_commit())

	_add_section(body, "Video y Cámara")
	_full_cb = _add_check(body, "Pantalla completa", func(on):
		GameSettings.fullscreen = on
		GameSettings.apply_display()
		_commit())
	_shadows_cb = _add_check(body, "Sombras 3D en tiempo real", func(on):
		GameSettings.shadows = on
		_commit())
	_cam_sl = _add_slider(body, "Velocidad de cámara", 0.5, 2.0, 0.1, func(v):
		GameSettings.cam_speed = v
		_commit())

	_add_section(body, "Reglas de partida")
	_pause_cb = _add_check(body, "Permitir pausa activa (Espacio)", func(on):
		GameSettings.active_pause = on
		_commit())
	_hide_dir_cb = _add_check(body, "Ocultar dirección cardinal de oleadas (modo estricto)", func(on):
		GameSettings.hide_wave_direction = on
		_commit())

	_add_section(body, "Atajos de teclado (clic para cambiar)")
	for act in GameSettings.DEFAULT_KEYS.keys():
		var act_id: String = str(act)
		var row := HBoxContainer.new()
		body.add_child(row)
		var lbl := Label.new()
		lbl.text = GameSettings.KEY_LABELS.get(act_id, act_id)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var kb := Button.new()
		kb.custom_minimum_size = Vector2(150, 28)
		kb.pressed.connect(func():
			kb.release_focus()
			_rebinding = act_id
			if _status_lbl != null:
				_status_lbl.text = "Presioná la nueva tecla para '%s' (Esc para cancelar)..." % GameSettings.KEY_LABELS.get(act_id, act_id)
			refresh())
		row.add_child(kb)
		_key_btns[act_id] = kb

	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.98, 0.72, 0.35))
	vb.add_child(_status_lbl)

	var foot := HBoxContainer.new()
	vb.add_child(foot)
	var rst := Button.new()
	rst.text = "Restaurar por defecto"
	rst.pressed.connect(func():
		_rebinding = ""
		if _status_lbl != null:
			_status_lbl.text = ""
		GameSettings.reset_defaults()
		GameSettings.apply_display()
		refresh()
		settings_changed.emit())
	foot.add_child(rst)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	var ok_b := Button.new()
	ok_b.text = "Aceptar"
	ok_b.custom_minimum_size = Vector2(120, 34)
	ok_b.pressed.connect(func():
		_rebinding = ""
		if _status_lbl != null:
			_status_lbl.text = ""
		visible = false
		closed.emit())
	foot.add_child(ok_b)
	refresh()

func _add_section(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(0.95, 0.85, 0.45))
	parent.add_child(l)

func _add_slider(parent: Control, label_text: String, mn: float, mx: float, st: float, cb: Callable) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(220, 0)
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = st
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(cb)
	row.add_child(sl)
	return sl

func _add_check(parent: Control, label_text: String, cb: Callable) -> CheckBox:
	var chk := CheckBox.new()
	chk.text = label_text
	chk.toggled.connect(cb)
	parent.add_child(chk)
	return chk

func _commit() -> void:
	GameSettings.save_cfg()
	settings_changed.emit()

func refresh() -> void:
	GameSettings.ensure_loaded()
	_master_sl.set_value_no_signal(GameSettings.master_vol)
	_sfx_sl.set_value_no_signal(GameSettings.sfx_vol)
	_amb_sl.set_value_no_signal(GameSettings.ambient_vol)
	_muted_cb.set_pressed_no_signal(GameSettings.muted)
	_full_cb.set_pressed_no_signal(GameSettings.fullscreen)
	_shadows_cb.set_pressed_no_signal(GameSettings.shadows)
	_cam_sl.set_value_no_signal(GameSettings.cam_speed)
	_pause_cb.set_pressed_no_signal(GameSettings.active_pause)
	_pause_cb.text = "Permitir pausa activa (%s)" % GameSettings.key_name("pause")
	_hide_dir_cb.set_pressed_no_signal(GameSettings.hide_wave_direction)
	for act in _key_btns:
		var b: Button = _key_btns[act]
		b.text = "<Presioná tecla...>" if _rebinding == act else GameSettings.key_name(act)

func _is_reserved_key(k: int) -> bool:
	if k >= KEY_0 and k <= KEY_9:
		return true
	if k >= KEY_F1 and k <= KEY_F6:
		return true
	return k in [
		KEY_W, KEY_A, KEY_S, KEY_D,
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
		KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK,
		KEY_Q, KEY_R, KEY_Y, KEY_HOME, KEY_TAB,
		KEY_EQUAL, KEY_PLUS, KEY_MINUS, KEY_KP_ADD, KEY_KP_SUBTRACT,
		KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE,
	]

func _input(e: InputEvent) -> void:
	if _rebinding == "" or not visible:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.keycode
		if k == KEY_ESCAPE:
			_rebinding = ""
			if _status_lbl != null:
				_status_lbl.text = ""
			refresh()
			get_viewport().set_input_as_handled()
			return
		if _is_reserved_key(k):
			if _status_lbl != null:
				_status_lbl.text = "Tecla reservada (%s). Elegí otra tecla o Esc para cancelar." % OS.get_keycode_string(k)
			get_viewport().set_input_as_handled()
			return
		var prev_k := int(GameSettings.keys.get(_rebinding, KEY_NONE))
		var swapped := ""
		for act in GameSettings.keys:
			var act_id := str(act)
			if act_id != _rebinding and int(GameSettings.keys[act_id]) == k:
				GameSettings.keys[act_id] = prev_k
				swapped = GameSettings.KEY_LABELS.get(act_id, act_id)
				break
		GameSettings.keys[_rebinding] = k
		_commit()
		_rebinding = ""
		if _status_lbl != null:
			_status_lbl.text = ("Teclas intercambiadas con '%s'." % swapped) if swapped != "" else ""
		refresh()
		get_viewport().set_input_as_handled()
