class_name OptionsPanel
extends PanelContainer
## Panel reutilizable de Opciones organizado por pestañas (Audio, Video, Partida y Controles).

signal settings_changed
signal closed

var _tab_idx := 0
var _tab_btns: Array[Button] = []
var _tab_pages: Array[Control] = []

var _master_sl: HSlider
var _sfx_sl: HSlider
var _amb_sl: HSlider
var _muted_cb: CheckBox
var _full_cb: CheckBox
var _shadows_cb: CheckBox
var _cam_sl: HSlider
var _pause_cb: CheckBox
var _look_cb: CheckBox
var _hide_dir_cb: CheckBox
var _key_btns := {}
var _rebinding := ""
var _status_lbl: Label


func _ready() -> void:
	GameSettings.ensure_loaded()
	theme = GameTheme.build()
	add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.06, 0.08, 0.10, 0.97), Color(0.28, 0.38, 0.42, 0.95), 10, 14, 1))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(580, 440)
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
	hdr.add_theme_constant_override("separation", 8)
	vb.add_child(hdr)
	var ico := TextureRect.new()
	ico.texture = GameIcons.get_icon("settings", Color(0.55, 0.88, 0.72), 20)
	ico.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	hdr.add_child(ico)
	var title := Label.new()
	title.text = "OPCIONES"
	title.add_theme_font_size_override("font_size", 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_b := Button.new()
	close_b.icon = GameIcons.get_icon("close", Color(0.92, 0.94, 0.96), 16)
	close_b.tooltip_text = "Cerrar (Esc)"
	close_b.custom_minimum_size = Vector2(32, 30)
	GameTheme.style_icon_btn(close_b, 4)
	close_b.pressed.connect(func():
		_rebinding = ""
		if _status_lbl != null:
			_status_lbl.text = ""
		visible = false
		closed.emit())
	hdr.add_child(close_b)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	vb.add_child(tabs)

	var stack := Control.new()
	stack.custom_minimum_size = Vector2(548, 285)
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(stack)

	_tab_btns.clear()
	_tab_pages.clear()
	for idx in 4:
		var page := VBoxContainer.new()
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.add_theme_constant_override("separation", 10)
		page.visible = (idx == 0)
		stack.add_child(page)
		_tab_pages.append(page)

	var tab_defs := [
		["Audio", "menu"],
		["Video", "flashlight"],
		["Partida", "guard"],
		["Controles", "settings"],
	]
	for idx in tab_defs.size():
		var tb := Button.new()
		tb.text = str(tab_defs[idx][0])
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ti := idx
		tb.pressed.connect(func(): _select_tab(ti))
		tabs.add_child(tb)
		_tab_btns.append(tb)

	# Tab 0: Audio
	var p_audio: VBoxContainer = _tab_pages[0] as VBoxContainer
	_master_sl = _add_slider(p_audio, "Volumen general", 0.0, 1.0, 0.05, func(v):
		GameSettings.master_vol = v
		_commit())
	_sfx_sl = _add_slider(p_audio, "Efectos (SFX)", 0.0, 1.0, 0.05, func(v):
		GameSettings.sfx_vol = v
		_commit())
	_amb_sl = _add_slider(p_audio, "Ambiente día/noche", 0.0, 1.0, 0.05, func(v):
		GameSettings.ambient_vol = v
		_commit())
	_muted_cb = _add_check(p_audio, "Silenciar todo el audio", func(on):
		GameSettings.muted = on
		_commit())

	# Tab 1: Video y cámara
	var p_vid: VBoxContainer = _tab_pages[1] as VBoxContainer
	_full_cb = _add_check(p_vid, "Pantalla completa", func(on):
		GameSettings.fullscreen = on
		GameSettings.apply_display()
		_commit())
	_shadows_cb = _add_check(p_vid, "Sombras 3D en tiempo real", func(on):
		GameSettings.shadows = on
		_commit())
	_cam_sl = _add_slider(p_vid, "Velocidad de cámara", 0.5, 2.0, 0.1, func(v):
		GameSettings.cam_speed = v
		_commit())
	_look_cb = _add_check(p_vid, "El mouse gira la cámara (mira al centro; Alt libera el cursor)", func(on):
		GameSettings.mouse_look = on
		_commit())

	# Tab 2: Partida
	var p_game: VBoxContainer = _tab_pages[2] as VBoxContainer
	_pause_cb = _add_check(p_game, "Permitir pausa activa (Espacio)", func(on):
		GameSettings.active_pause = on
		_commit())
	_hide_dir_cb = _add_check(p_game, "Ocultar dirección cardinal de oleadas (modo estricto)", func(on):
		GameSettings.hide_wave_direction = on
		_commit())

	# Tab 3: Controles en grilla limpia de 2 columnas con scroll interno
	var p_keys: VBoxContainer = _tab_pages[3] as VBoxContainer
	var kscroll := ScrollContainer.new()
	kscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	kscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p_keys.add_child(kscroll)
	var kgrid := GridContainer.new()
	kgrid.columns = 2
	kgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kgrid.add_theme_constant_override("h_separation", 12)
	kgrid.add_theme_constant_override("v_separation", 6)
	kscroll.add_child(kgrid)
	for act in GameSettings.DEFAULT_KEYS.keys():
		var act_id: String = str(act)
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 6)
		kgrid.add_child(row)
		var lbl := Label.new()
		lbl.text = GameSettings.KEY_LABELS.get(act_id, act_id)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)
		var kb := Button.new()
		kb.custom_minimum_size = Vector2(92, 28)
		kb.add_theme_font_size_override("font_size", 11)
		kb.pressed.connect(func():
			kb.release_focus()
			_rebinding = act_id
			if _status_lbl != null:
				_status_lbl.text = "Presioná la nueva tecla para '%s' (Esc cancela)" % GameSettings.KEY_LABELS.get(act_id, act_id)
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
	rst.text = "Restaurar"
	rst.focus_mode = Control.FOCUS_NONE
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
	ok_b.text = "Listo"
	ok_b.focus_mode = Control.FOCUS_NONE
	ok_b.custom_minimum_size = Vector2(110, 34)
	GameTheme.accent_button(ok_b, Color(0.15, 0.31, 0.23, 0.98), Color(0.45, 0.86, 0.58, 1.0))
	ok_b.pressed.connect(func():
		_rebinding = ""
		if _status_lbl != null:
			_status_lbl.text = ""
		visible = false
		closed.emit())
	foot.add_child(ok_b)
	_select_tab(0)
	refresh()


func _select_tab(idx: int) -> void:
	_tab_idx = clampi(idx, 0, _tab_pages.size() - 1)
	if _tab_idx != 3 and _rebinding != "":
		_rebinding = ""
		if _status_lbl != null:
			_status_lbl.text = ""
	for i in _tab_pages.size():
		_tab_pages[i].visible = (i == _tab_idx)
		GameTheme.style_tab(_tab_btns[i], i == _tab_idx)


func _add_slider(parent: Control, label_text: String, mn: float, mx: float, st: float, cb: Callable) -> HSlider:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.085, 0.11, 0.135, 0.9), Color(0.18, 0.24, 0.28, 0.75), 6, 8, 1))
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(210, 0)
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
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.085, 0.11, 0.135, 0.9), Color(0.18, 0.24, 0.28, 0.75), 6, 6, 1))
	parent.add_child(card)
	var chk := CheckBox.new()
	chk.text = label_text
	chk.focus_mode = Control.FOCUS_NONE
	chk.toggled.connect(cb)
	card.add_child(chk)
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
	_look_cb.set_pressed_no_signal(GameSettings.mouse_look)
	_pause_cb.set_pressed_no_signal(GameSettings.active_pause)
	_pause_cb.text = "Permitir pausa activa (%s)" % GameSettings.key_name("pause")
	_hide_dir_cb.set_pressed_no_signal(GameSettings.hide_wave_direction)
	for act in _key_btns:
		var b: Button = _key_btns[act]
		b.text = "..." if _rebinding == act else GameSettings.key_name(act)
		b.modulate = Color(1.0, 0.85, 0.40) if _rebinding == act else Color.WHITE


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
				_status_lbl.text = "Tecla reservada (%s). Elegí otra tecla." % OS.get_keycode_string(k)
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
			_status_lbl.text = ("Intercambiado con '%s'." % swapped) if swapped != "" else ""
		refresh()
		get_viewport().set_input_as_handled()
