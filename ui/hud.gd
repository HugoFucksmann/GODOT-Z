class_name Hud
extends CanvasLayer
## HUD táctico unificado: barra superior iconográfica, retratos con acceso directo a inventario,
## dock de construcción centrado, utilidades junto al minimapa y paneles modales ordenados.

signal resume_requested
signal menu_requested
signal menu_open_requested
signal pause_toggled
signal speed_requested(spd: float)
signal restart_requested
signal save_requested
signal save_slot_requested(slot: int)
signal load_slot_requested(slot: int)
signal options_changed
signal ui_click
signal mute_toggled

const MINI := 180.0
const TACT_SIZE := 480.0

var world: World
var view: WorldView
var paused_menu := false          # lo maneja game.gd
var active_pause := false         # pausa activa
var sim_speed := 1.0              # velocidad actual sincronizada desde game.gd

var _root: Control
var _res_lbls := {}
var _day_icon: TextureRect
var _day_label: Label
var _wave_label: Label
var _wave_bar: ProgressBar
var _wave_fill: StyleBoxFlat
var _expl_lbl: Label
var _kills_lbl: Label
var _stats_chip: PanelContainer
var _pause_btn: Button
var _mute_btn: Button
var _last_muted_state := -1
var _speed_btns := {}
var _flash_label: Label
var _pause_tag: Label

var _portraits: VBoxContainer
var _portrait_nodes: Array = []
var _portrait_sb_normal: StyleBoxFlat
var _portrait_sb_sel: StyleBoxFlat
var _portrait_sb_pilot: StyleBoxFlat

var _info_panel: PanelContainer
var _info_dot: ColorRect
var _info_name_lbl: Label
var _dodge_lbl: Label
var _bag_ic: TextureRect
var _bag_lbl: Label
var _flash_btn: Button
var _cam_lbl: Label

var _hotbar_buttons: Array[Button] = []
var _cat_btn: Button
var _upgrade_btn: Button
var _demolish_btn: Button
var _rep_btn: Button
var _hold_btn: Button
var _base_btn: Button
var _equip_btn: Button
var _transfer_btn: Button
var _map_btn: Button
var _help_btn: Button

var _build_panel: PanelContainer
var _build_cat := "todas"
var _build_cat_btns := {}
var _build_scroll: ScrollContainer
var _build_list: GridContainer
var _build_hotbar_strip: HBoxContainer
var _build_bind_pid := ""

var _alerts: VBoxContainer
var _alert_items: Array = []     # {label, t}
var _mini: Control
var _mini_tex: ImageTexture
var _mini_img: Image
var _mini_version := -1
var _mini_bytes := PackedByteArray()
var _mini_prev_vis := PackedInt32Array()
var _mini_sync_ver := -1
var _mini_tip: Label

var _tact_panel: PanelContainer
var _tact_canvas: Control
var _tact_tip: Label

var _comm_panel: PanelContainer
var _comm_scroll: ScrollContainer
var _comm_box: VBoxContainer
var _comm_idx := -1

var _equip_panel: PanelContainer
var _equip_tab := 0               # 0 = Equipo/Mochila, 1 = Intercambiar, 2 = Munición
var _equip_tab_btns: Array[Button] = []
var _equip_filter := "todo"
var _equip_scroll: ScrollContainer
var _equip_box: VBoxContainer
var _equip_sig := ""
var _equip_target_id := -1

var _transfer_box: VBoxContainer
var _transfer_scroll_l: ScrollContainer
var _transfer_scroll_r: ScrollContainer
var _transfer_left_id := -1
var _transfer_right_id := -1
var _transfer_sig := ""

var _craft_scroll: ScrollContainer
var _craft_box: VBoxContainer
var _craft_sig := ""

var _world_tooltip: WorldTooltip
var _help_panel: PanelContainer
var _help_lbl: Label
var _options_panel: OptionsPanel
var _slots_panel: PanelContainer
var _slots_box: VBoxContainer
var _menu_overlay: Control
var _pause_label: Label
var _defeat_overlay: Control
var _defeat_label: Label
var _help_t := 22.0
var _hint_label: Label

var _res_warn_state := {}
var _last_night_state := -1
var _last_wave_warn_state := -1
var _last_pause_btn_state := -1


func setup(w: World, v: WorldView) -> void:
	world = w
	view = v
	_build()
	world.alert.connect(_on_alert)
	world.defeated.connect(_on_defeated)
	world.community_updated.connect(func(idx: int):
		if _comm_panel.visible and idx == _comm_idx:
			_refresh_community())
	view.community_clicked.connect(_open_community)
	view.hotbar_changed.connect(_sync_hotbar)
	options_changed.connect(_sync_shortcut_labels)
	_sync_hotbar()
	_sync_shortcut_labels()


func _release_focus() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.gui_release_focus()


func _close_toggle_panels(except: Control = null) -> void:
	for p in [_build_panel, _equip_panel, _help_panel, _tact_panel]:
		if p != null and p != except:
			p.visible = false


func close_gameplay_modals() -> void:
	_close_toggle_panels()
	if _comm_panel != null:
		_comm_panel.visible = false
	_release_focus()


func toggle_build_panel() -> void:
	ui_click.emit()
	var want := not _build_panel.visible
	if want:
		_close_toggle_panels(_build_panel)
		_refresh_build_catalog()
	else:
		_release_focus()
	_build_panel.visible = want


func open_char_inventory(cid: int) -> void:
	ui_click.emit()
	_close_toggle_panels(_equip_panel)
	_equip_target_id = cid
	_equip_tab = 0
	_equip_sig = ""
	_equip_panel.visible = true


func toggle_equip_panel() -> void:
	ui_click.emit()
	var want := (not _equip_panel.visible) or (_equip_tab != 0)
	if want:
		_close_toggle_panels(_equip_panel)
		_equip_tab = 0
		var cur_ok := false
		if _equip_target_id >= 0:
			for c in world.alive_chars():
				if c.id == _equip_target_id:
					cur_ok = true
					break
		if not cur_ok:
			var ac := view.active_controlled()
			_equip_target_id = ac.id if ac != null else -1
		_equip_sig = ""
	else:
		_release_focus()
	_equip_panel.visible = want


func toggle_transfer_panel(left_id: int = -1, right_id: int = -1) -> void:
	ui_click.emit()
	var want := (not _equip_panel.visible) or (_equip_tab != 1) or left_id >= 0 or right_id >= 0
	if want:
		_close_toggle_panels(_equip_panel)
		_equip_tab = 1
		if left_id >= 0:
			_transfer_left_id = left_id
		if right_id >= 0:
			_transfer_right_id = right_id
		_transfer_sig = ""
	else:
		_release_focus()
	_equip_panel.visible = want


func toggle_help_panel() -> void:
	ui_click.emit()
	var want := not _help_panel.visible
	if want:
		_close_toggle_panels(_help_panel)
		_help_lbl.text = _build_help_text()
	else:
		_release_focus()
	_help_panel.visible = want


func has_hard_modal() -> bool:
	return _options_panel.visible or _slots_panel.visible or _comm_panel.visible or _defeat_overlay.visible


func has_blocking_modal() -> bool:
	return _build_panel.visible or _equip_panel.visible or _help_panel.visible \
		or _tact_panel.visible or _comm_panel.visible or _options_panel.visible or _slots_panel.visible


func close_top_modal() -> bool:
	if _options_panel.visible:
		_options_panel.visible = false
		_release_focus()
		return true
	if _slots_panel.visible:
		_slots_panel.visible = false
		_release_focus()
		return true
	if paused_menu:
		return false
	if _tact_panel.visible:
		_tact_panel.visible = false
		_release_focus()
		return true
	if _comm_panel.visible:
		_comm_panel.visible = false
		_release_focus()
		return true
	if _build_panel.visible:
		_build_panel.visible = false
		_release_focus()
		return true
	if _equip_panel.visible:
		_equip_panel.visible = false
		_release_focus()
		return true
	if _help_panel.visible:
		_help_panel.visible = false
		_release_focus()
		return true
	return false


func toggle_tactical_map() -> void:
	ui_click.emit()
	var want := not _tact_panel.visible
	if want:
		_close_toggle_panels(_tact_panel)
		if world.fog_version != _mini_version:
			HudMap.update_mini_texture(self)
		_tact_canvas.queue_redraw()
	else:
		_release_focus()
	_tact_panel.visible = want


# ------------------------------------------------------------ construcción de nodos

func _panel_style(alpha: float = 0.90) -> StyleBoxFlat:
	return GameTheme.panel_box(Color(0.056, 0.072, 0.088, alpha), Color(0.22, 0.30, 0.35, 0.92), 8, 10, 1)


func _make_icon_tool_btn(icon_key: String, tint: Color, sz: Vector2, toggle: bool, icon_sz: int = 20) -> Button:
	var b := Button.new()
	b.toggle_mode = toggle
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = sz
	var hb_n := GameTheme.btn_box(Color(0.105, 0.135, 0.162, 0.96), Color(0.23, 0.31, 0.36, 0.92), 6, 1, 2, 2)
	var hb_h := GameTheme.btn_box(Color(0.15, 0.205, 0.232, 0.98), Color(0.42, 0.74, 0.58, 1.0), 6, 1, 2, 2)
	var hb_p := GameTheme.btn_box(Color(0.17, 0.30, 0.23, 1.0), Color(0.48, 0.92, 0.64, 1.0), 6, 2, 2, 2)
	var hb_d := GameTheme.btn_box(Color(0.075, 0.09, 0.105, 0.7), Color(0.15, 0.19, 0.22, 0.5), 6, 1, 2, 2)
	b.add_theme_stylebox_override("normal", hb_n)
	b.add_theme_stylebox_override("hover", hb_h)
	b.add_theme_stylebox_override("pressed", hb_p)
	b.add_theme_stylebox_override("disabled", hb_d)

	var ic := TextureRect.new()
	ic.texture = GameIcons.get_icon(icon_key, tint, icon_sz)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)

	var kl := Label.new()
	kl.position = Vector2(3, 1)
	kl.add_theme_font_size_override("font_size", 9)
	kl.add_theme_color_override("font_color", Color(0.74, 0.82, 0.86))
	kl.add_theme_color_override("font_outline_color", Color.BLACK)
	kl.add_theme_constant_override("outline_size", 3)
	kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(kl)
	b.set_meta("key", kl)
	b.set_meta("icon", ic)
	return b


func _make_hotbar_slot(slot: int) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(46, 46)
	var hb_n := GameTheme.btn_box(Color(0.10, 0.13, 0.158, 0.96), Color(0.22, 0.30, 0.35, 0.92), 6, 1, 2, 2)
	var hb_h := GameTheme.btn_box(Color(0.15, 0.205, 0.232, 0.98), Color(0.42, 0.74, 0.58, 1.0), 6, 1, 2, 2)
	var hb_p := GameTheme.btn_box(Color(0.17, 0.30, 0.23, 1.0), Color(0.48, 0.92, 0.64, 1.0), 6, 2, 2, 2)
	b.add_theme_stylebox_override("normal", hb_n)
	b.add_theme_stylebox_override("hover", hb_h)
	b.add_theme_stylebox_override("pressed", hb_p)

	var ic := TextureRect.new()
	ic.anchor_left = 0.0
	ic.anchor_right = 1.0
	ic.anchor_top = 0.0
	ic.anchor_bottom = 1.0
	ic.offset_top = 3.0
	ic.offset_bottom = -9.0
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)

	var kl := Label.new()
	kl.text = str(slot + 1)
	kl.position = Vector2(4, 1)
	kl.add_theme_font_size_override("font_size", 9)
	kl.add_theme_color_override("font_color", Color(0.68, 0.76, 0.82))
	kl.add_theme_color_override("font_outline_color", Color.BLACK)
	kl.add_theme_constant_override("outline_size", 3)
	kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(kl)

	var cl := Label.new()
	cl.anchor_left = 0.0
	cl.anchor_right = 1.0
	cl.anchor_top = 1.0
	cl.anchor_bottom = 1.0
	cl.offset_top = -14.0
	cl.offset_bottom = -1.0
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.add_theme_font_size_override("font_size", 9)
	cl.add_theme_color_override("font_outline_color", Color.BLACK)
	cl.add_theme_constant_override("outline_size", 3)
	cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cl)

	b.set_meta("icon", ic)
	b.set_meta("key", kl)
	b.set_meta("cost", cl)
	b.pressed.connect(_on_hotbar_pressed.bind(slot))
	return b


func _build() -> void:
	_portrait_sb_normal = GameTheme.panel_box(Color(0.062, 0.078, 0.096, 0.90), Color(0.20, 0.28, 0.33, 0.90), 6, 6, 1)
	_portrait_sb_sel = GameTheme.panel_box(Color(0.068, 0.095, 0.105, 0.92), Color(0.42, 0.96, 0.56), 6, 6, 2)
	_portrait_sb_pilot = GameTheme.panel_box(Color(0.078, 0.092, 0.105, 0.94), Color(1.0, 0.84, 0.28), 6, 6, 2)

	_root = Control.new()
	_root.theme = GameTheme.build()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# ==================== BARRA SUPERIOR ICONOGRÁFICA ====================
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.056, 0.072, 0.088, 0.92), Color(0.20, 0.28, 0.33, 0.90), 0, 5, 1))
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_root.add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	top.add_child(hb)

	for rpair in [
		["madera", "Madera", Color(0.88, 0.64, 0.32)],
		["piedra", "Hormigón / Piedra", Color(0.76, 0.80, 0.84)],
		["metal", "Metal", Color(0.56, 0.80, 0.98)],
		["comida", "Comida", Color(0.50, 0.88, 0.46)],
		["agua", "Agua", Color(0.36, 0.78, 0.98)],
		["medicina", "Medicina", Color(0.96, 0.45, 0.52)],
	]:
		var rk: String = str(rpair[0])
		var rcol: Color = rpair[2]
		var chip := PanelContainer.new()
		chip.tooltip_text = str(rpair[1])
		chip.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.085, 0.108, 0.13, 0.95), Color(rcol.r, rcol.g, rcol.b, 0.48), 5, 3, 1))
		var chb := HBoxContainer.new()
		chb.add_theme_constant_override("separation", 4)
		chip.add_child(chb)
		var ric := TextureRect.new()
		ric.texture = GameIcons.res_icon(rk, 16)
		ric.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		chb.add_child(ric)
		var val := Label.new()
		val.text = "0"
		val.add_theme_font_size_override("font_size", 12)
		val.custom_minimum_size = Vector2(22, 0)
		chb.add_child(val)
		hb.add_child(chip)
		_res_lbls[rk] = val

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)

	# Chip Día/Noche + Chip Oleada centrados
	var day_chip := PanelContainer.new()
	day_chip.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.085, 0.108, 0.13, 0.95), Color(0.24, 0.32, 0.38, 0.85), 5, 3, 1))
	hb.add_child(day_chip)
	var dhb := HBoxContainer.new()
	dhb.add_theme_constant_override("separation", 5)
	day_chip.add_child(dhb)
	_day_icon = TextureRect.new()
	_day_icon.texture = GameIcons.get_icon("sun", Color(1.0, 0.88, 0.45), 16)
	_day_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	dhb.add_child(_day_icon)
	_day_label = Label.new()
	_day_label.add_theme_font_size_override("font_size", 12)
	dhb.add_child(_day_label)

	var wave_chip := PanelContainer.new()
	wave_chip.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.085, 0.108, 0.13, 0.95), Color(0.24, 0.34, 0.40, 0.85), 5, 3, 1))
	hb.add_child(wave_chip)
	var whb := HBoxContainer.new()
	whb.add_theme_constant_override("separation", 6)
	wave_chip.add_child(whb)
	var wic := TextureRect.new()
	wic.texture = GameIcons.get_icon("wave", Color(0.95, 0.55, 0.38), 16)
	wic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	whb.add_child(wic)
	var wbox := VBoxContainer.new()
	wbox.add_theme_constant_override("separation", 2)
	wbox.custom_minimum_size = Vector2(138, 0)
	whb.add_child(wbox)
	_wave_label = Label.new()
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_label.add_theme_font_size_override("font_size", 11)
	wbox.add_child(_wave_label)
	_wave_bar = ProgressBar.new()
	_wave_bar.show_percentage = false
	_wave_bar.custom_minimum_size = Vector2(134, 4)
	_wave_fill = GameTheme.panel_box(Color(0.34, 0.72, 0.86), Color(0.45, 0.8, 0.95), 2, 0, 0)
	_wave_bar.add_theme_stylebox_override("fill", _wave_fill)
	_wave_bar.add_theme_stylebox_override("background", GameTheme.panel_box(Color(0.05, 0.06, 0.08), Color(0.2, 0.25, 0.28), 2, 0, 1))
	wbox.add_child(_wave_bar)

	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp2)

	# Chip compacto de Exploración y Bajas
	_stats_chip = PanelContainer.new()
	_stats_chip.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.085, 0.108, 0.13, 0.95), Color(0.22, 0.30, 0.36, 0.85), 5, 3, 1))
	hb.add_child(_stats_chip)
	var shb := HBoxContainer.new()
	shb.add_theme_constant_override("separation", 6)
	_stats_chip.add_child(shb)
	var eic := TextureRect.new()
	eic.texture = GameIcons.get_icon("explore", Color(0.55, 0.88, 0.96), 15)
	eic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	shb.add_child(eic)
	_expl_lbl = Label.new()
	_expl_lbl.add_theme_font_size_override("font_size", 11)
	shb.add_child(_expl_lbl)
	var kic := TextureRect.new()
	kic.texture = GameIcons.get_icon("skull", Color(0.95, 0.56, 0.48), 15)
	kic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	shb.add_child(kic)
	_kills_lbl = Label.new()
	_kills_lbl.add_theme_font_size_override("font_size", 11)
	shb.add_child(_kills_lbl)

	# Velocidad + Pausa + Menú
	var compact_n := GameTheme.btn_box(Color(0.11, 0.14, 0.17, 0.96), Color(0.24, 0.32, 0.37, 0.95), 5, 1, 5, 3)
	var compact_h := GameTheme.btn_box(Color(0.17, 0.23, 0.25, 1.0), Color(0.42, 0.75, 0.58, 1.0), 5, 1, 5, 3)
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 3)
	hb.add_child(ctrl_row)

	_pause_btn = Button.new()
	_pause_btn.icon = GameIcons.get_icon("pause", Color(0.92, 0.95, 0.96), 14)
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.custom_minimum_size = Vector2(28, 24)
	GameTheme.style_icon_btn(_pause_btn, 3)
	_pause_btn.pressed.connect(func():
		ui_click.emit()
		pause_toggled.emit())
	ctrl_row.add_child(_pause_btn)

	for spd_val in [0.5, 1.0, 2.0, 4.0]:
		var sv: float = float(spd_val)
		var sb := Button.new()
		sb.text = "0.5x" if sv < 1.0 else "%dx" % int(round(sv))
		sb.focus_mode = Control.FOCUS_NONE
		sb.custom_minimum_size = Vector2(30, 24)
		sb.add_theme_font_size_override("font_size", 10)
		sb.add_theme_stylebox_override("normal", compact_n)
		sb.add_theme_stylebox_override("hover", compact_h)
		sb.pressed.connect(func():
			ui_click.emit()
			speed_requested.emit(sv))
		ctrl_row.add_child(sb)
		_speed_btns[sv] = sb

	_mute_btn = Button.new()
	_mute_btn.focus_mode = Control.FOCUS_NONE
	_mute_btn.custom_minimum_size = Vector2(28, 24)
	GameTheme.style_icon_btn(_mute_btn, 3)
	_mute_btn.pressed.connect(func():
		ui_click.emit()
		mute_toggled.emit())
	ctrl_row.add_child(_mute_btn)

	var menu_b := Button.new()
	menu_b.icon = GameIcons.get_icon("menu", Color(0.92, 0.95, 0.96), 15)
	menu_b.custom_minimum_size = Vector2(28, 24)
	menu_b.tooltip_text = "Menú de pausa, guardar y opciones (Esc)"
	GameTheme.style_icon_btn(menu_b, 3)
	menu_b.pressed.connect(func():
		ui_click.emit()
		menu_open_requested.emit())
	ctrl_row.add_child(menu_b)

	# ==================== RETRATOS IZQUIERDOS ====================
	var p_scroll := ScrollContainer.new()
	p_scroll.anchor_left = 0.0
	p_scroll.anchor_right = 0.0
	p_scroll.anchor_top = 0.0
	p_scroll.anchor_bottom = 1.0
	p_scroll.offset_left = 8.0
	p_scroll.offset_right = 272.0
	p_scroll.offset_top = 46.0
	p_scroll.offset_bottom = -64.0
	p_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(p_scroll)
	_portraits = VBoxContainer.new()
	_portraits.custom_minimum_size = Vector2(252, 0)
	_portraits.add_theme_constant_override("separation", 4)
	_portraits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_scroll.add_child(_portraits)

	# ==================== AVISOS DERECHA ====================
	_alerts = VBoxContainer.new()
	_alerts.anchor_left = 1.0
	_alerts.anchor_right = 1.0
	_alerts.offset_left = -330.0
	_alerts.offset_right = -10.0
	_alerts.offset_top = 46.0
	_alerts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_alerts)

	# ==================== INFERIOR IZQUIERDA: CHIP DEL PJ ACTIVO ====================
	_info_panel = PanelContainer.new()
	_info_panel.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.056, 0.072, 0.088, 0.90), Color(0.20, 0.28, 0.33, 0.90), 6, 5, 1))
	_info_panel.anchor_left = 0.0
	_info_panel.anchor_top = 1.0
	_info_panel.anchor_bottom = 1.0
	_info_panel.offset_left = 8.0
	_info_panel.offset_top = -46.0
	_info_panel.offset_bottom = -8.0
	_root.add_child(_info_panel)

	var ihb := HBoxContainer.new()
	ihb.add_theme_constant_override("separation", 7)
	_info_panel.add_child(ihb)

	_info_dot = ColorRect.new()
	_info_dot.custom_minimum_size = Vector2(8, 22)
	ihb.add_child(_info_dot)

	_info_name_lbl = Label.new()
	_info_name_lbl.add_theme_font_size_override("font_size", 12)
	ihb.add_child(_info_name_lbl)

	var dic := TextureRect.new()
	dic.texture = GameIcons.get_icon("dodge", Color(0.55, 0.94, 0.65), 14)
	dic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	dic.tooltip_text = "Esquive"
	ihb.add_child(dic)
	_dodge_lbl = Label.new()
	_dodge_lbl.add_theme_font_size_override("font_size", 11)
	ihb.add_child(_dodge_lbl)

	_bag_ic = TextureRect.new()
	_bag_ic.texture = GameIcons.get_icon("backpack", Color(0.75, 0.85, 0.92), 14)
	_bag_ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ihb.add_child(_bag_ic)
	_bag_lbl = Label.new()
	_bag_lbl.add_theme_font_size_override("font_size", 11)
	ihb.add_child(_bag_lbl)

	_flash_btn = Button.new()
	_flash_btn.icon = GameIcons.get_icon("flashlight", Color(1.0, 0.90, 0.45), 14)
	_flash_btn.focus_mode = Control.FOCUS_NONE
	_flash_btn.custom_minimum_size = Vector2(54, 24)
	_flash_btn.add_theme_font_size_override("font_size", 10)
	_flash_btn.pressed.connect(func():
		ui_click.emit()
		view._flashlight_on = not view._flashlight_on
		view.flash("Linterna encendida" if view._flashlight_on else "Linterna apagada"))
	ihb.add_child(_flash_btn)

	_cam_lbl = Label.new()
	_cam_lbl.add_theme_font_size_override("font_size", 10)
	_cam_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.42))
	_cam_lbl.visible = false
	ihb.add_child(_cam_lbl)

	# ==================== INFERIOR CENTRO: DOCK DE CONSTRUCCIÓN ====================
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.056, 0.072, 0.088, 0.92), Color(0.22, 0.30, 0.35, 0.92), 8, 5, 1))
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.offset_top = -62.0
	bar.offset_bottom = -8.0
	_root.add_child(bar)

	var bb := HBoxContainer.new()
	bb.add_theme_constant_override("separation", 4)
	bar.add_child(bb)

	_cat_btn = _make_icon_tool_btn("build", Color(0.92, 0.84, 0.46), Vector2(46, 46), true, 22)
	_cat_btn.pressed.connect(toggle_build_panel)
	bb.add_child(_cat_btn)

	for slot in 9:
		var hb_slot := _make_hotbar_slot(slot)
		bb.add_child(hb_slot)
		_hotbar_buttons.append(hb_slot)

	var sep := VSeparator.new()
	bb.add_child(sep)

	_upgrade_btn = _make_icon_tool_btn("upgrade", Color(0.48, 0.92, 0.65), Vector2(42, 46), true, 20)
	_upgrade_btn.pressed.connect(func():
		ui_click.emit()
		view.set_upgrade_mode(not view.upgrade_mode))
	bb.add_child(_upgrade_btn)

	_demolish_btn = _make_icon_tool_btn("demolish", Color(0.96, 0.46, 0.42), Vector2(42, 46), true, 18)
	_demolish_btn.pressed.connect(func():
		ui_click.emit()
		view.set_demolish(not view.demolish))
	bb.add_child(_demolish_btn)

	_rep_btn = _make_icon_tool_btn("repair", Color(0.55, 0.86, 0.98), Vector2(42, 46), false, 20)
	_rep_btn.pressed.connect(func():
		ui_click.emit()
		view.repair_damaged_selected())
	bb.add_child(_rep_btn)

	# ==================== INFERIOR DERECHA: CLÚSTER UTILIDADES + MINIMAPA ====================
	var util_panel := PanelContainer.new()
	util_panel.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.056, 0.072, 0.088, 0.92), Color(0.22, 0.30, 0.35, 0.92), 8, 5, 1))
	util_panel.anchor_left = 1.0
	util_panel.anchor_right = 1.0
	util_panel.anchor_top = 1.0
	util_panel.anchor_bottom = 1.0
	util_panel.offset_left = -MINI - 114.0
	util_panel.offset_right = -MINI - 24.0
	util_panel.offset_top = -132.0
	util_panel.offset_bottom = -8.0
	_root.add_child(util_panel)

	var ugrid := GridContainer.new()
	ugrid.columns = 2
	ugrid.add_theme_constant_override("h_separation", 4)
	ugrid.add_theme_constant_override("v_separation", 4)
	util_panel.add_child(ugrid)

	_equip_btn = _make_icon_tool_btn("backpack", Color(0.92, 0.84, 0.50), Vector2(38, 36), true, 18)
	_equip_btn.pressed.connect(toggle_equip_panel)
	ugrid.add_child(_equip_btn)

	_transfer_btn = _make_icon_tool_btn("swap", Color(0.56, 0.88, 0.96), Vector2(38, 36), true, 18)
	_transfer_btn.pressed.connect(func(): toggle_transfer_panel())
	ugrid.add_child(_transfer_btn)

	_map_btn = _make_icon_tool_btn("map", Color(0.56, 0.92, 0.66), Vector2(38, 36), true, 18)
	_map_btn.pressed.connect(toggle_tactical_map)
	ugrid.add_child(_map_btn)

	_base_btn = _make_icon_tool_btn("base", Color(0.96, 0.78, 0.42), Vector2(38, 36), false, 18)
	_base_btn.pressed.connect(func():
		ui_click.emit()
		view.cycle_base_focus())
	ugrid.add_child(_base_btn)

	_hold_btn = _make_icon_tool_btn("guard", Color(0.75, 0.85, 0.92), Vector2(38, 36), false, 18)
	_hold_btn.pressed.connect(func():
		ui_click.emit()
		view.hold_selected())
	ugrid.add_child(_hold_btn)

	_help_btn = _make_icon_tool_btn("help", Color(0.78, 0.86, 0.92), Vector2(38, 36), true, 18)
	_help_btn.pressed.connect(toggle_help_panel)
	ugrid.add_child(_help_btn)

	# Objetivo breve encima del minimapa
	_hint_label = Label.new()
	_hint_label.anchor_left = 1.0
	_hint_label.anchor_right = 1.0
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = -310.0
	_hint_label.offset_right = -10.0
	_hint_label.offset_top = -MINI - 66.0
	_hint_label.offset_bottom = -MINI - 42.0
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint_label.add_theme_font_size_override("font_size", 11)
	_hint_label.add_theme_color_override("font_color", Color(0.76, 0.92, 0.96))
	_hint_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint_label.add_theme_constant_override("outline_size", 5)
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint_label)

	_mini_tip = Label.new()
	_mini_tip.anchor_left = 1.0
	_mini_tip.anchor_right = 1.0
	_mini_tip.anchor_top = 1.0
	_mini_tip.anchor_bottom = 1.0
	_mini_tip.offset_left = -MINI - 20.0
	_mini_tip.offset_right = -8.0
	_mini_tip.offset_top = -MINI - 38.0
	_mini_tip.offset_bottom = -MINI - 20.0
	_mini_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mini_tip.add_theme_font_size_override("font_size", 11)
	_mini_tip.add_theme_color_override("font_color", Color(0.95, 0.92, 0.65))
	_mini_tip.add_theme_color_override("font_outline_color", Color.BLACK)
	_mini_tip.add_theme_constant_override("outline_size", 5)
	_mini_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_mini_tip)

	# Minimapa en marco táctico
	_mini_img = Image.create(world.grid.width, world.grid.height, false, Image.FORMAT_RGBA8)
	_mini_tex = ImageTexture.create_from_image(_mini_img)
	var mini_frame := PanelContainer.new()
	mini_frame.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.05, 0.065, 0.08, 0.94), Color(0.28, 0.38, 0.40, 0.95), 6, 4, 2))
	mini_frame.anchor_left = 1.0
	mini_frame.anchor_right = 1.0
	mini_frame.anchor_top = 1.0
	mini_frame.anchor_bottom = 1.0
	mini_frame.offset_left = -MINI - 18.0
	mini_frame.offset_right = -6.0
	mini_frame.offset_top = -MINI - 18.0
	mini_frame.offset_bottom = -6.0
	_root.add_child(mini_frame)
	_mini = Control.new()
	_mini.custom_minimum_size = Vector2(MINI, MINI)
	_mini.clip_contents = true
	_mini.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mini.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mini.mouse_filter = Control.MOUSE_FILTER_STOP
	_mini.draw.connect(_draw_minimap)
	_mini.gui_input.connect(_on_mini_input)
	_mini.mouse_exited.connect(func(): _mini_tip.text = "")
	mini_frame.add_child(_mini)

	# ==================== CATÁLOGO DE CONSTRUCCIÓN (G / TAB) ====================
	_build_panel = PanelContainer.new()
	_build_panel.add_theme_stylebox_override("panel", _panel_style(0.96))
	_build_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_build_panel.custom_minimum_size = Vector2(840, 520)
	_build_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_build_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_build_panel.visible = false
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 10)
	_build_panel.add_child(bvb)

	var bhdr := HBoxContainer.new()
	bhdr.add_theme_constant_override("separation", 8)
	bvb.add_child(bhdr)
	var bic := TextureRect.new()
	bic.texture = GameIcons.get_icon("build", Color(0.95, 0.85, 0.45), 22)
	bic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	bhdr.add_child(bic)
	var btitle := Label.new()
	btitle.text = "CONSTRUCCIÓN Y DEFENSAS"
	btitle.add_theme_font_size_override("font_size", 18)
	btitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhdr.add_child(btitle)
	var bclose := Button.new()
	bclose.icon = GameIcons.get_icon("close", Color(0.92, 0.95, 0.96), 16)
	bclose.custom_minimum_size = Vector2(30, 30)
	bclose.tooltip_text = "Cerrar (Esc)"
	GameTheme.style_icon_btn(bclose, 4)
	bclose.pressed.connect(func():
		_build_panel.visible = false
		_release_focus())
	bhdr.add_child(bclose)

	var btabs := HBoxContainer.new()
	btabs.add_theme_constant_override("separation", 6)
	bvb.add_child(btabs)
	_build_cat_btns.clear()
	for cat_pair in [
		["todas", "Todas", "build"],
		["bloques", "Bloques", "piece_muro"],
		["barricadas", "Barricadas", "piece_barricada"],
		["puertas", "Puertas", "piece_puerta"],
		["trampas", "Trampas", "piece_trampa"],
		["defensas", "Defensas", "piece_torreta"],
		["produccion", "Producción", "piece_forja"],
	]:
		var cat_id: String = str(cat_pair[0])
		var cb := Button.new()
		cb.toggle_mode = true
		cb.focus_mode = Control.FOCUS_NONE
		cb.text = str(cat_pair[1])
		cb.icon = GameIcons.get_icon(str(cat_pair[2]), Color(0.84, 0.90, 0.94), 16)
		cb.add_theme_font_size_override("font_size", 12)
		cb.pressed.connect(func():
			_build_cat = cat_id
			_build_scroll.scroll_vertical = 0
			_refresh_build_catalog())
		btabs.add_child(cb)
		_build_cat_btns[cat_id] = cb

	_build_scroll = ScrollContainer.new()
	_build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_build_scroll.custom_minimum_size = Vector2(816, 370)
	_build_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bvb.add_child(_build_scroll)
	_build_list = GridContainer.new()
	_build_list.columns = 3
	_build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_list.add_theme_constant_override("h_separation", 8)
	_build_list.add_theme_constant_override("v_separation", 8)
	_build_scroll.add_child(_build_list)

	var strip_panel := PanelContainer.new()
	strip_panel.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.08, 0.10, 0.12, 0.92), Color(0.22, 0.30, 0.35, 0.85), 6, 6, 1))
	bvb.add_child(strip_panel)
	_build_hotbar_strip = HBoxContainer.new()
	_build_hotbar_strip.add_theme_constant_override("separation", 5)
	strip_panel.add_child(_build_hotbar_strip)
	_root.add_child(_build_panel)

	# ==================== MAPA TÁCTICO COMPLETO (T) ====================
	_tact_panel = PanelContainer.new()
	_tact_panel.add_theme_stylebox_override("panel", _panel_style(0.96))
	_tact_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_tact_panel.custom_minimum_size = Vector2(TACT_SIZE + 28, TACT_SIZE + 76)
	_tact_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tact_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_tact_panel.visible = false
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 6)
	_tact_panel.add_child(tvb)
	var thdr := HBoxContainer.new()
	thdr.add_theme_constant_override("separation", 8)
	tvb.add_child(thdr)
	var tic := TextureRect.new()
	tic.texture = GameIcons.get_icon("map", Color(0.56, 0.92, 0.66), 20)
	tic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	thdr.add_child(tic)
	var ttitle := Label.new()
	ttitle.text = "MAPA TÁCTICO"
	ttitle.add_theme_font_size_override("font_size", 16)
	ttitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thdr.add_child(ttitle)
	_tact_tip = Label.new()
	_tact_tip.add_theme_color_override("font_color", Color(0.95, 0.9, 0.6))
	thdr.add_child(_tact_tip)
	var tclose := Button.new()
	tclose.icon = GameIcons.get_icon("close", Color(0.92, 0.95, 0.96), 16)
	tclose.custom_minimum_size = Vector2(30, 30)
	tclose.tooltip_text = "Cerrar (Esc)"
	GameTheme.style_icon_btn(tclose, 4)
	tclose.pressed.connect(func():
		_tact_panel.visible = false
		_release_focus())
	thdr.add_child(tclose)
	_tact_canvas = Control.new()
	_tact_canvas.custom_minimum_size = Vector2(TACT_SIZE, TACT_SIZE)
	_tact_canvas.clip_contents = true
	_tact_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_tact_canvas.draw.connect(_draw_tactical_map)
	_tact_canvas.gui_input.connect(_on_tactical_input)
	_tact_canvas.mouse_exited.connect(func(): _tact_tip.text = "")
	tvb.add_child(_tact_canvas)
	var tleg := Label.new()
	tleg.text = "Clic izq.: mover cámara · Clic der.: orden · Amarillo: Base · Celeste: Puestos · Dorado: botín · Fucsia: hostiles"
	tleg.add_theme_font_size_override("font_size", 10)
	tleg.add_theme_color_override("font_color", Color(0.78, 0.84, 0.88))
	tleg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tvb.add_child(tleg)
	_root.add_child(_tact_panel)

	# ==================== COMUNIDAD IA ====================
	_comm_panel = PanelContainer.new()
	_comm_panel.add_theme_stylebox_override("panel", _panel_style(0.96))
	_comm_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_comm_panel.custom_minimum_size = Vector2(560, 380)
	_comm_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_comm_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_comm_panel.visible = false
	_comm_scroll = ScrollContainer.new()
	_comm_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_comm_scroll.custom_minimum_size = Vector2(540, 360)
	_comm_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_comm_panel.add_child(_comm_scroll)
	_comm_box = VBoxContainer.new()
	_comm_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_comm_box.add_theme_constant_override("separation", 8)
	_comm_scroll.add_child(_comm_box)
	_root.add_child(_comm_panel)

	# ==================== PANEL UNIFICADO: EQUIPO / INTERCAMBIO / MUNICIÓN ====================
	_equip_panel = PanelContainer.new()
	_equip_panel.add_theme_stylebox_override("panel", _panel_style(0.96))
	_equip_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_equip_panel.custom_minimum_size = Vector2(860, 530)
	_equip_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_equip_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_equip_panel.visible = false
	var evb := VBoxContainer.new()
	evb.add_theme_constant_override("separation", 10)
	_equip_panel.add_child(evb)

	var ehdr := HBoxContainer.new()
	ehdr.add_theme_constant_override("separation", 8)
	evb.add_child(ehdr)
	var eqic := TextureRect.new()
	eqic.texture = GameIcons.get_icon("backpack", Color(0.92, 0.84, 0.50), 22)
	eqic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ehdr.add_child(eqic)
	var etitle := Label.new()
	etitle.text = "EQUIPO Y SUMINISTROS"
	etitle.add_theme_font_size_override("font_size", 18)
	etitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ehdr.add_child(etitle)

	_equip_tab_btns.clear()
	for tpair in [
		[0, "Equipo y Mochila", "backpack"],
		[1, "Intercambiar", "swap"],
		[2, "Munición", "craft"],
	]:
		var tid: int = int(tpair[0])
		var tb := Button.new()
		tb.text = str(tpair[1])
		tb.icon = GameIcons.get_icon(str(tpair[2]), Color(0.86, 0.92, 0.96), 16)
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 12)
		tb.pressed.connect(func():
			ui_click.emit()
			_equip_tab = tid
			_equip_sig = ""
			_transfer_sig = ""
			_craft_sig = "")
		ehdr.add_child(tb)
		_equip_tab_btns.append(tb)

	var eclose := Button.new()
	eclose.icon = GameIcons.get_icon("close", Color(0.92, 0.95, 0.96), 16)
	eclose.custom_minimum_size = Vector2(30, 30)
	eclose.tooltip_text = "Cerrar (Esc)"
	GameTheme.style_icon_btn(eclose, 4)
	eclose.pressed.connect(func():
		_equip_panel.visible = false
		_release_focus())
	ehdr.add_child(eclose)

	_equip_scroll = ScrollContainer.new()
	_equip_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_equip_scroll.custom_minimum_size = Vector2(836, 460)
	_equip_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	evb.add_child(_equip_scroll)
	_equip_box = VBoxContainer.new()
	_equip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_box.add_theme_constant_override("separation", 8)
	_equip_scroll.add_child(_equip_box)

	_transfer_box = VBoxContainer.new()
	_transfer_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_transfer_box.add_theme_constant_override("separation", 8)
	_transfer_box.visible = false
	evb.add_child(_transfer_box)

	_craft_scroll = ScrollContainer.new()
	_craft_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_craft_scroll.custom_minimum_size = Vector2(836, 460)
	_craft_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_craft_scroll.visible = false
	evb.add_child(_craft_scroll)
	_craft_box = VBoxContainer.new()
	_craft_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_box.add_theme_constant_override("separation", 10)
	_craft_scroll.add_child(_craft_box)

	_root.add_child(_equip_panel)

	_world_tooltip = WorldTooltip.new()
	_root.add_child(_world_tooltip)

	# ==================== AYUDA ====================
	_help_panel = PanelContainer.new()
	_help_panel.add_theme_stylebox_override("panel", _panel_style(0.95))
	_help_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_help_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_help_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var help_vb := VBoxContainer.new()
	help_vb.add_theme_constant_override("separation", 8)
	_help_panel.add_child(help_vb)
	var help_hdr := HBoxContainer.new()
	help_hdr.add_theme_constant_override("separation", 8)
	help_vb.add_child(help_hdr)
	var hic := TextureRect.new()
	hic.texture = GameIcons.get_icon("help", Color(0.75, 0.90, 0.98), 20)
	hic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	help_hdr.add_child(hic)
	var help_t := Label.new()
	help_t.text = "GUÍA RÁPIDA DE CONTROLES"
	help_t.add_theme_font_size_override("font_size", 18)
	help_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_hdr.add_child(help_t)
	var help_cls := Button.new()
	help_cls.icon = GameIcons.get_icon("close", Color(0.92, 0.95, 0.96), 16)
	help_cls.custom_minimum_size = Vector2(30, 30)
	help_cls.tooltip_text = "Cerrar (Esc)"
	GameTheme.style_icon_btn(help_cls, 4)
	help_cls.pressed.connect(func():
		_help_panel.visible = false
		_release_focus())
	help_hdr.add_child(help_cls)
	var hl := Label.new()
	hl.text = _build_help_text()
	hl.add_theme_font_size_override("font_size", 13)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_help_lbl = hl
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(720, 400)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(hl)
	help_vb.add_child(sc)
	_help_panel.visible = false
	_root.add_child(_help_panel)

	# ==================== BANNERS CENTRALES ====================
	_pause_tag = Label.new()
	_pause_tag.add_theme_color_override("font_color", Color(1, 0.9, 0.3))
	_pause_tag.add_theme_color_override("font_outline_color", Color.BLACK)
	_pause_tag.add_theme_constant_override("outline_size", 6)
	_top_center(_pause_tag, 46)
	_root.add_child(_pause_tag)

	_flash_label = Label.new()
	_flash_label.add_theme_color_override("font_color", Color(1, 0.65, 0.5))
	_flash_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_flash_label.add_theme_constant_override("outline_size", 6)
	_top_center(_flash_label, 72)
	_root.add_child(_flash_label)

	# ==================== OVERLAY PAUSA ====================
	_menu_overlay = _make_overlay("PAUSA", [
		["Continuar", "play", func(): resume_requested.emit()],
		["Guardar rápido", "save", func(): save_requested.emit()],
		["Guardar / Cargar ranuras", "load", _open_slots_panel],
		["Opciones y controles", "settings", func():
			_options_panel.refresh()
			_options_panel.visible = true
			_options_panel.move_to_front()],
		["Guardar y salir al menú", "close", func(): menu_requested.emit()],
	])
	_pause_label = _menu_overlay.get_meta("body")

	# ==================== SLOTS DE GUARDADO ====================
	_slots_panel = PanelContainer.new()
	_slots_panel.add_theme_stylebox_override("panel", _panel_style(0.97))
	_slots_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_slots_panel.custom_minimum_size = Vector2(560, 340)
	_slots_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_slots_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_slots_panel.visible = false
	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 8)
	_slots_panel.add_child(_slots_box)
	_root.add_child(_slots_panel)

	# ==================== OPCIONES ====================
	_options_panel = OptionsPanel.new()
	_options_panel.visible = false
	_options_panel.closed.connect(_release_focus)
	_options_panel.settings_changed.connect(func():
		options_changed.emit()
		if _help_panel.visible:
			_help_lbl.text = _build_help_text())
	_root.add_child(_options_panel)

	# ==================== OVERLAY DERROTA ====================
	_defeat_overlay = _make_overlay("DERROTA", [
		["Reintentar", "play", func(): restart_requested.emit()],
		["Cargar ranura", "load", _open_slots_panel],
		["Menú principal", "close", func(): menu_requested.emit()],
	])
	_defeat_label = _defeat_overlay.get_meta("body")
	_defeat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(_defeat_label.get_parent() as VBoxContainer).custom_minimum_size = Vector2(440, 0)


func _top_center(l: Label, y: float) -> void:
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.offset_left = -300.0
	l.offset_right = 300.0
	l.offset_top = y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_help_text() -> String:
	return HudPanels.build_help_text()


func _make_overlay(title: String, buttons: Array) -> Control:
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.68)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _panel_style(0.97))
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(360, 0)
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var body := Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 12)
	body.add_theme_color_override("font_color", Color(0.76, 0.84, 0.88))
	vb.add_child(body)
	o.set_meta("body", body)
	for bi in buttons.size():
		var bd: Array = buttons[bi]
		var b := Button.new()
		b.text = str(bd[0])
		b.icon = GameIcons.get_icon(str(bd[1]), Color(0.92, 0.96, 0.94), 18)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 42)
		if bi == 0:
			GameTheme.accent_button(b, Color(0.15, 0.30, 0.22, 0.98), Color(0.45, 0.88, 0.60, 1.0))
		b.pressed.connect(bd[2])
		vb.add_child(b)
	o.add_child(pc)
	_root.add_child(o)
	return o


# ------------------------------------------------------------ eventos

func _on_alert(text: String, level: int) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(300, 0)
	l.add_theme_color_override("font_color", [Color(0.85, 0.9, 0.85), Color(1, 0.85, 0.35), Color(1, 0.4, 0.35)][clampi(level, 0, 2)])
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_alerts.add_child(l)
	_alert_items.append({"label": l, "t": 7.0})
	while _alert_items.size() > 5:
		var old: Dictionary = _alert_items.pop_front()
		old["label"].queue_free()


func _stats_summary() -> String:
	var secs := int(world.game_time)
	return "Día %d (%s) · %02d:%02d · Oleada %d\nAbatidos: %d (%d trampas) · Explorado: %.1f%% · Puestos: %d · Pts: %d" % [
		world.day_number(), world.clock_string(), secs / 60, secs % 60, world.wave_n, world.swarm.kills, world.swarm.trap_kills, world.explored_percent(), world.founded_count(), int(round(world.progress()))]


func _on_defeated(reason: String) -> void:
	paused_menu = false
	close_gameplay_modals()
	_slots_panel.visible = false
	_options_panel.visible = false
	_defeat_label.text = "%s\n\n%s" % [reason, _stats_summary()]
	_defeat_overlay.visible = true
	call_deferred("_append_defeat_records", reason)


func _append_defeat_records(reason: String) -> void:
	var recs := SaveGame.load_records()
	if recs.is_empty():
		return
	var txt := "%s\n\n%s\n\nMejores récords:" % [reason, _stats_summary()]
	for k in mini(recs.size(), 3):
		var rc: Dictionary = recs[k]
		var rt := int(rc.get("time", 0.0))
		txt += "\n#%d — Día %d · %02d:%02d · %d oleadas · %d abatidos" % [k + 1, int(rc.get("day", 1)), rt / 60, rt % 60, int(rc.get("waves", 0)), int(rc.get("kills", 0))]
	_defeat_label.text = txt


# ------------------------------------------------------------ actualización

func _process(delta: float) -> void:
	if world == null:
		return
	var r: Dictionary = world.reserve
	var starving := world.is_starving()
	for rk in _res_lbls:
		var lbl: Label = _res_lbls[rk]
		var val := int(r.get(rk, 0))
		lbl.text = "%d" % val
		var is_warn: bool = starving and rk in ["comida", "agua"] and val <= 0
		if _res_warn_state.get(rk, null) != is_warn:
			_res_warn_state[rk] = is_warn
			lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3) if is_warn else Color(0.95, 0.97, 0.96))

	var night := world.is_night()
	_day_label.text = "D%d · %s" % [world.day_number(), world.clock_string()]
	var night_state := 1 if night else 0
	if _last_night_state != night_state:
		_last_night_state = night_state
		_day_icon.texture = GameIcons.get_icon("moon" if night else "sun", Color(0.65, 0.82, 1.0) if night else Color(1.0, 0.88, 0.45), 16)
		_day_label.add_theme_color_override("font_color", Color(0.68, 0.84, 1.0) if night else Color(1.0, 0.90, 0.50))

	var hide_dir := bool(world.bal["oleadas"].get("ocultar_direccion", false))
	var wave_cd := world.wave_countdown()
	var cd := int(ceil(wave_cd))
	var warn := wave_cd <= world.warning_time()
	if warn:
		if hide_dir:
			_wave_label.text = "¡O%d en %02d:%02d!" % [world.wave_n + 1, cd / 60, cd % 60]
		else:
			_wave_label.text = "¡O%d (%s) %02d:%02d!" % [world.wave_n + 1, world.wave_direction_name(), cd / 60, cd % 60]
	else:
		_wave_label.text = "O%d · %02d:%02d" % [world.wave_n + 1, cd / 60, cd % 60]

	var warn_state := 1 if warn else 0
	if _last_wave_warn_state != warn_state:
		_last_wave_warn_state = warn_state
		_wave_label.add_theme_color_override("font_color", Color(1, 0.42, 0.35) if warn else Color(0.9, 0.94, 0.96))
		_wave_fill.bg_color = Color(0.95, 0.28, 0.25) if warn else Color(0.32, 0.72, 0.85)
	var wave_span := maxf(float(world.bal["oleadas"].get("intervalo_base", 120.0)), 30.0)
	_wave_bar.max_value = wave_span
	_wave_bar.value = clampf(wave_span - wave_cd, 0.0, wave_span)

	var secs := int(world.game_time)
	_expl_lbl.text = "%d%%" % int(world.explored_percent())
	_kills_lbl.text = "%d" % world.swarm.kills
	_stats_chip.tooltip_text = "Explorado: %.1f%%\nBajas: %d (%d trampas)\nFuria: %d · Puntos: %d · Tiempo: %02d:%02d" % [
		world.explored_percent(), world.swarm.kills, world.swarm.trap_kills, world.fury_level(), int(round(world.progress())), secs / 60, secs % 60]

	var spd := sim_speed
	var p_state := 1 if active_pause else 0
	if _last_pause_btn_state != p_state:
		_last_pause_btn_state = p_state
		_pause_btn.icon = GameIcons.get_icon("play" if active_pause else "pause", Color(1.0, 0.88, 0.35) if active_pause else Color(0.92, 0.95, 0.96), 14)
	_pause_btn.modulate = Color(1.0, 0.92, 0.45) if active_pause else Color.WHITE
	var m_state := 1 if GameSettings.muted else 0
	if _last_muted_state != m_state:
		_last_muted_state = m_state
		_mute_btn.icon = GameIcons.get_icon("sound_off" if m_state == 1 else "sound_on", Color(1.0, 0.45, 0.40) if m_state == 1 else Color(0.92, 0.95, 0.96), 15)
		_mute_btn.tooltip_text = ("Activar sonido (%s)" if m_state == 1 else "Silenciar sonido (%s)") % GameSettings.key_name("mute")
	for sv in _speed_btns:
		var sb: Button = _speed_btns[sv]
		var on := is_equal_approx(float(sv), spd) and not active_pause
		sb.modulate = Color(0.55, 1.0, 0.72) if on else Color(0.72, 0.78, 0.82)

	_pause_tag.visible = active_pause and not paused_menu and world.active_pause_allowed()
	_flash_label.text = view.current_flash()
	_menu_overlay.visible = paused_menu and not world.is_over
	if _menu_overlay.visible:
		_pause_label.text = _stats_summary()
	if _help_t > 0.0:
		_help_t -= delta
		if _flash_label.text == "":
			_flash_label.text = "Apretá %s para ver controles · %s mapa táctico" % [GameSettings.key_name("help"), GameSettings.key_name("tactical_map")]

	_hint_label.text = _hint()
	HudBuild.update_portraits(self)
	HudBuild.update_buttons(self)
	HudBuild.update_info(self)
	_update_alerts(delta)
	HudPanels.update_equipment(self)
	HudTransfer.update(self)
	_update_world_tooltip()
	if world.fog_version != _mini_version:
		HudMap.update_mini_texture(self)
	_mini.queue_redraw()
	if _tact_panel.visible:
		_tact_canvas.queue_redraw()


func _update_world_tooltip() -> void:
	if _world_tooltip == null:
		return
	var vp := get_viewport()
	if vp == null or paused_menu or world.is_over or has_blocking_modal() or view.input_blocked \
			or view.build_piece != "" or view.demolish or view.upgrade_mode \
			or view._boxing or view._panning or view._rotating or vp.gui_get_hovered_control() != null:
		_world_tooltip.hide_tooltip()
		return
	var mp := WorldViewInput.aim_screen(view)
	var data := WorldHover.resolve(view, mp, view._mouse_tile())
	_world_tooltip.show_data(data, mp, vp.get_visible_rect().size)


func _hint() -> String:
	var r: Dictionary = world.reserve
	var k_build := GameSettings.key_name("build_menu")
	var k_rep := GameSettings.key_name("repair")
	var k_map := GameSettings.key_name("tactical_map")
	if world.is_starving():
		return "¡Sin comida o agua! Saqueá tiendas o construí huerto/pozo (%s)" % k_build
	if world.wave_countdown() <= world.warning_time():
		return "Oleada inminente · Reparar muros (%s) y cubrir base" % k_rep
	if world.is_night():
		return "Noche · Mantené el grupo cerca de la luz (%s)" % k_build
	var total_mat := int(r.get("madera", 0)) + int(r.get("piedra", 0)) + int(r.get("metal", 0))
	if total_mat < 25:
		return "Pocos materiales · Recolectá nodos o saqueá edificios"
	if world.alive_chars().size() < 3 and world.recruits.any(func(x): return not x["taken"]):
		return "Hay supervivientes cerca · Reclutalos con clic derecho"
	if world.founded_count() == 0 and world.explored_percent() > 6.0:
		return "Fundá un puesto avanzado en una bandera azul (clic der.)"
	return "Reforzá defensas (%s) o explorá el mapa (%s)" % [k_build, k_map]


func _update_alerts(delta: float) -> void:
	for it in _alert_items.duplicate():
		it["t"] -= delta
		it["label"].modulate.a = clampf(it["t"], 0.0, 1.0)
		if it["t"] <= 0.0:
			it["label"].queue_free()
			_alert_items.erase(it)


func _short_key(act: String) -> String:
	var k := GameSettings.key_name(act)
	if k == "Space":
		return "Esp"
	if k.length() > 3:
		return k.substr(0, 3)
	return k


func _set_btn_key(b: Button, act: String, tip: String) -> void:
	if b == null:
		return
	if b.has_meta("key"):
		(b.get_meta("key") as Label).text = _short_key(act)
	b.tooltip_text = tip


func _sync_shortcut_labels() -> void:
	var k_pause := GameSettings.key_name("pause")
	var k_build := GameSettings.key_name("build_menu")
	var k_upg := GameSettings.key_name("upgrade")
	var k_dem := GameSettings.key_name("demolish")
	var k_rep := GameSettings.key_name("repair")
	var k_hold := GameSettings.key_name("hold")
	var k_base := GameSettings.key_name("cycle_base")
	var k_eq := GameSettings.key_name("equip")
	var k_tr := GameSettings.key_name("transfer")
	var k_map := GameSettings.key_name("tactical_map")
	var k_help := GameSettings.key_name("help")
	var k_fl := GameSettings.key_name("flashlight")

	_pause_btn.tooltip_text = "Pausa activa (%s)" % k_pause
	_pause_tag.text = "PAUSA ACTIVA  (%s para continuar)" % k_pause
	_flash_btn.tooltip_text = "Encender / apagar linterna (%s)" % k_fl

	_set_btn_key(_cat_btn, "build_menu", "Catálogo de construcción (%s o Tab)" % k_build)
	_set_btn_key(_upgrade_btn, "upgrade", "Mejorar pieza intacta (%s)" % k_upg)
	_set_btn_key(_demolish_btn, "demolish", "Demoler pieza (%s)" % k_dem)
	_set_btn_key(_rep_btn, "repair", "Reparar piezas dañadas en cadena (%s)" % k_rep)
	_set_btn_key(_equip_btn, "equip", "Equipo, mochila y munición (%s)" % k_eq)
	_set_btn_key(_transfer_btn, "transfer", "Intercambiar entre personajes (%s)" % k_tr)
	_set_btn_key(_map_btn, "tactical_map", "Mapa táctico completo (%s)" % k_map)
	_set_btn_key(_base_btn, "cycle_base", "Alternar cámara entre bases (%s)" % k_base)
	_set_btn_key(_hold_btn, "hold", "Mantener posición / guardia (%s)" % k_hold)
	_set_btn_key(_help_btn, "help", "Guía rápida de controles (%s)" % k_help)


func _sync_hotbar() -> void:
	HudBuild.sync_hotbar(self)


func _refresh_build_catalog() -> void:
	HudBuild.refresh_build_catalog(self)


func _on_hotbar_pressed(slot: int) -> void:
	if slot < view.hotbar.size():
		ui_click.emit()
		view.set_build_piece(view.hotbar[slot])


# ------------------------------------------------------------ paneles modales y formatos

func _open_community(comm_idx: int) -> void:
	HudPanels.open_community(self, comm_idx)


func _format_cost(d: Dictionary) -> String:
	var parts := []
	for k in d:
		parts.append("%d %s" % [int(d[k]), str(k).replace("balas_", "balas ")])
	return ", ".join(parts)


func _format_cost_short(d: Dictionary) -> String:
	var abbr := {"madera": "mad", "piedra": "pie", "metal": "met", "comida": "com", "agua": "agu", "medicina": "med"}
	var parts := []
	for k in ["madera", "piedra", "metal", "comida", "agua", "medicina"]:
		var v := int(d.get(k, 0))
		if v > 0:
			parts.append("%d %s" % [v, abbr[k]])
	for k in d:
		if not abbr.has(k):
			var v := int(d[k])
			if v > 0:
				parts.append("%d %s" % [v, str(k).replace("balas_", "balas ")])
	return " · ".join(parts) if not parts.is_empty() else "0"


func _refresh_community() -> void:
	HudPanels.refresh_community(self)


func _open_slots_panel() -> void:
	HudPanels.open_slots_panel(self)


func _refresh_slots_panel() -> void:
	HudPanels.refresh_slots_panel(self)


func _draw_minimap() -> void:
	HudMap.draw_minimap(self)


func _draw_tactical_map() -> void:
	HudMap.draw_tactical_map(self)


func _on_mini_input(e: InputEvent) -> void:
	HudMap.on_mini_input(self, e)


func _on_tactical_input(e: InputEvent) -> void:
	HudMap.on_tactical_input(self, e)
