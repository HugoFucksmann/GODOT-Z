class_name Hud
extends CanvasLayer
## HUD: retratos, reservas, día/noche, oleada, barra de construcción, minimapa, mapa táctico,
## comunidades IA, equipo/fabricación, opciones, slots y pantallas de pausa/derrota.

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

const MINI := 180.0
const TACT_SIZE := 480.0

var world: World
var view: WorldView
var paused_menu := false          # lo maneja game.gd
var active_pause := false         # pausa activa
var sim_speed := 1.0              # velocidad actual sincronizada desde game.gd

var _root: Control
var _res_lbls := {}
var _day_label: Label
var _wave_label: Label
var _wave_bar: ProgressBar
var _wave_fill: StyleBoxFlat
var _time_label: Label
var _pause_btn: Button
var _speed_btns := {}
var _flash_label: Label
var _info_label: Label
var _pause_tag: Label
var _portraits: VBoxContainer
var _portrait_nodes: Array = []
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
var _build_list: VBoxContainer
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
var _equip_scroll: ScrollContainer
var _equip_box: VBoxContainer
var _equip_sig := ""
var _equip_target_id := -1
var _transfer_panel: PanelContainer
var _transfer_box: VBoxContainer
var _transfer_scroll_l: ScrollContainer
var _transfer_scroll_r: ScrollContainer
var _transfer_left_id := -1
var _transfer_right_id := -1
var _transfer_sig := ""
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
var _help_t := 25.0
var _hint_label: Label
var _portrait_sb_normal: StyleBoxFlat
var _portrait_sb_sel: StyleBoxFlat
var _portrait_sb_pilot: StyleBoxFlat
var _res_warn_state := {}
var _last_night_state := -1
var _last_wave_warn_state := -1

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
	for p in [_build_panel, _equip_panel, _transfer_panel, _help_panel, _tact_panel]:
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

func toggle_equip_panel() -> void:
	ui_click.emit()
	var want := not _equip_panel.visible
	if want:
		_close_toggle_panels(_equip_panel)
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
	var want := (not _transfer_panel.visible) or left_id >= 0 or right_id >= 0
	if want:
		_close_toggle_panels(_transfer_panel)
		if left_id >= 0:
			_transfer_left_id = left_id
		if right_id >= 0:
			_transfer_right_id = right_id
		_transfer_sig = ""
	else:
		_release_focus()
	_transfer_panel.visible = want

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
	return _build_panel.visible or _equip_panel.visible or _transfer_panel.visible or _help_panel.visible \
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
	if _transfer_panel.visible:
		_transfer_panel.visible = false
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

func _panel_style(alpha: float = 0.88) -> StyleBoxFlat:
	return GameTheme.panel_box(Color(0.068, 0.084, 0.10, alpha), Color(0.22, 0.30, 0.34, 0.92), 6, 8, 1)

func _build() -> void:
	_portrait_sb_normal = GameTheme.panel_box(Color(0.068, 0.084, 0.10, 0.88), Color(0.22, 0.30, 0.34, 0.92), 6, 5, 1)
	_portrait_sb_sel = GameTheme.panel_box(Color(0.068, 0.084, 0.10, 0.88), Color(0.42, 0.98, 0.56), 6, 5, 2)
	_portrait_sb_pilot = GameTheme.panel_box(Color(0.068, 0.084, 0.10, 0.88), Color(1.0, 0.84, 0.28), 6, 5, 2)
	_root = Control.new()
	_root.theme = GameTheme.build()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Barra superior táctica
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.068, 0.084, 0.10, 0.92), Color(0.22, 0.30, 0.34, 0.92), 0, 4, 1))
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_root.add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	top.add_child(hb)

	for rpair in [
		["madera", "MAD", Color(0.86, 0.62, 0.30)],
		["piedra", "PIE", Color(0.76, 0.80, 0.82)],
		["metal", "MET", Color(0.58, 0.78, 0.96)],
		["comida", "COM", Color(0.48, 0.86, 0.45)],
		["agua", "AGU", Color(0.36, 0.76, 0.96)],
		["medicina", "MED", Color(0.96, 0.45, 0.52)],
	]:
		var rk: String = str(rpair[0])
		var rcol: Color = rpair[2]
		var chip := PanelContainer.new()
		chip.tooltip_text = rk.capitalize()
		chip.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.09, 0.11, 0.13, 0.95), Color(rcol.r, rcol.g, rcol.b, 0.55), 4, 2, 1))
		var chb := HBoxContainer.new()
		chb.add_theme_constant_override("separation", 2)
		chip.add_child(chb)
		var tag := Label.new()
		tag.text = str(rpair[1])
		tag.add_theme_font_size_override("font_size", 10)
		tag.add_theme_color_override("font_color", rcol)
		chb.add_child(tag)
		var val := Label.new()
		val.text = "0"
		val.add_theme_font_size_override("font_size", 11)
		val.custom_minimum_size = Vector2(18, 0)
		chb.add_child(val)
		hb.add_child(chip)
		_res_lbls[rk] = val

	_day_label = Label.new()
	_day_label.add_theme_font_size_override("font_size", 11)
	hb.add_child(_day_label)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)

	var wbox := VBoxContainer.new()
	wbox.add_theme_constant_override("separation", 2)
	wbox.custom_minimum_size = Vector2(160, 0)
	hb.add_child(wbox)
	_wave_label = Label.new()
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_label.add_theme_font_size_override("font_size", 11)
	wbox.add_child(_wave_label)
	_wave_bar = ProgressBar.new()
	_wave_bar.show_percentage = false
	_wave_bar.custom_minimum_size = Vector2(156, 4)
	_wave_fill = GameTheme.panel_box(Color(0.38, 0.72, 0.85), Color(0.45, 0.8, 0.95), 2, 0, 0)
	_wave_bar.add_theme_stylebox_override("fill", _wave_fill)
	_wave_bar.add_theme_stylebox_override("background", GameTheme.panel_box(Color(0.05, 0.06, 0.08), Color(0.2, 0.25, 0.28), 2, 0, 1))
	wbox.add_child(_wave_bar)

	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp2)

	_time_label = Label.new()
	_time_label.add_theme_font_size_override("font_size", 11)
	hb.add_child(_time_label)

	var compact_n := GameTheme.btn_box(Color(0.12, 0.15, 0.18, 0.96), Color(0.26, 0.34, 0.38, 0.95), 4, 1, 4, 2)
	var compact_h := GameTheme.btn_box(Color(0.18, 0.24, 0.26, 1.0), Color(0.42, 0.75, 0.58, 1.0), 4, 1, 4, 2)
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 2)
	hb.add_child(ctrl_row)
	_pause_btn = Button.new()
	_pause_btn.text = "||"
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.custom_minimum_size = Vector2(24, 22)
	_pause_btn.add_theme_font_size_override("font_size", 11)
	_pause_btn.add_theme_stylebox_override("normal", compact_n)
	_pause_btn.add_theme_stylebox_override("hover", compact_h)
	_pause_btn.pressed.connect(func():
		ui_click.emit()
		pause_toggled.emit())
	ctrl_row.add_child(_pause_btn)
	for spd_val in [0.5, 1.0, 2.0, 4.0]:
		var sv: float = float(spd_val)
		var sb := Button.new()
		sb.text = "x0.5" if sv < 1.0 else "x%d" % int(round(sv))
		sb.focus_mode = Control.FOCUS_NONE
		sb.custom_minimum_size = Vector2(28, 22)
		sb.add_theme_font_size_override("font_size", 10)
		sb.add_theme_stylebox_override("normal", compact_n)
		sb.add_theme_stylebox_override("hover", compact_h)
		sb.pressed.connect(func():
			ui_click.emit()
			speed_requested.emit(sv))
		ctrl_row.add_child(sb)
		_speed_btns[sv] = sb
	var menu_b := Button.new()
	menu_b.text = "Menú"
	menu_b.focus_mode = Control.FOCUS_NONE
	menu_b.custom_minimum_size = Vector2(44, 22)
	menu_b.add_theme_font_size_override("font_size", 10)
	menu_b.add_theme_stylebox_override("normal", compact_n)
	menu_b.add_theme_stylebox_override("hover", compact_h)
	menu_b.tooltip_text = "Abrir menú de pausa / opciones / guardar (Esc)"
	menu_b.pressed.connect(func():
		ui_click.emit()
		menu_open_requested.emit())
	ctrl_row.add_child(menu_b)

	# Retratos en contenedor con scroll seguro para no solaparse con la barra inferior
	var p_scroll := ScrollContainer.new()
	p_scroll.anchor_left = 0.0
	p_scroll.anchor_right = 0.0
	p_scroll.anchor_top = 0.0
	p_scroll.anchor_bottom = 1.0
	p_scroll.offset_left = 8.0
	p_scroll.offset_right = 294.0
	p_scroll.offset_top = 42.0
	p_scroll.offset_bottom = -114.0
	p_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(p_scroll)
	_portraits = VBoxContainer.new()
	_portraits.custom_minimum_size = Vector2(276, 0)
	_portraits.add_theme_constant_override("separation", 3)
	_portraits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_scroll.add_child(_portraits)

	# Avisos
	_alerts = VBoxContainer.new()
	_alerts.anchor_left = 1.0
	_alerts.anchor_right = 1.0
	_alerts.offset_left = -330.0
	_alerts.offset_right = -10.0
	_alerts.offset_top = 42.0
	_alerts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_alerts)

	# Barra rápida de construcción (hotbar configurable 1-9 + acciones tácticas)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.068, 0.084, 0.10, 0.90), Color(0.22, 0.30, 0.34, 0.92), 6, 4, 1))
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 8.0
	bar.offset_top = -50.0
	bar.offset_bottom = -6.0
	_root.add_child(bar)
	var hb_n := GameTheme.btn_box(Color(0.115, 0.145, 0.172, 0.96), Color(0.24, 0.32, 0.36, 0.95), 4, 1, 3, 2)
	var hb_h := GameTheme.btn_box(Color(0.16, 0.215, 0.235, 0.98), Color(0.42, 0.72, 0.56, 1.0), 4, 1, 3, 2)
	var hb_p := GameTheme.btn_box(Color(0.18, 0.31, 0.24, 1.0), Color(0.45, 0.92, 0.62, 1.0), 4, 2, 3, 2)
	var bb := HBoxContainer.new()
	bb.add_theme_constant_override("separation", 2)
	bar.add_child(bb)
	_cat_btn = Button.new()
	_cat_btn.toggle_mode = true
	_cat_btn.focus_mode = Control.FOCUS_NONE
	_cat_btn.custom_minimum_size = Vector2(41, 36)
	_cat_btn.add_theme_font_size_override("font_size", 9)
	_cat_btn.add_theme_stylebox_override("normal", hb_n)
	_cat_btn.add_theme_stylebox_override("hover", hb_h)
	_cat_btn.add_theme_stylebox_override("pressed", hb_p)
	_cat_btn.pressed.connect(toggle_build_panel)
	bb.add_child(_cat_btn)
	for slot in 9:
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(40, 36)
		b.add_theme_font_size_override("font_size", 9)
		b.add_theme_stylebox_override("normal", hb_n)
		b.add_theme_stylebox_override("hover", hb_h)
		b.add_theme_stylebox_override("pressed", hb_p)
		b.pressed.connect(_on_hotbar_pressed.bind(slot))
		bb.add_child(b)
		_hotbar_buttons.append(b)
	_upgrade_btn = Button.new()
	_upgrade_btn.toggle_mode = true
	_upgrade_btn.focus_mode = Control.FOCUS_NONE
	_upgrade_btn.custom_minimum_size = Vector2(42, 36)
	_upgrade_btn.add_theme_font_size_override("font_size", 9)
	_upgrade_btn.add_theme_stylebox_override("normal", hb_n)
	_upgrade_btn.add_theme_stylebox_override("hover", hb_h)
	_upgrade_btn.add_theme_stylebox_override("pressed", hb_p)
	_upgrade_btn.pressed.connect(func():
		ui_click.emit()
		view.set_upgrade_mode(not view.upgrade_mode))
	bb.add_child(_upgrade_btn)
	_demolish_btn = Button.new()
	_demolish_btn.toggle_mode = true
	_demolish_btn.focus_mode = Control.FOCUS_NONE
	_demolish_btn.custom_minimum_size = Vector2(42, 36)
	_demolish_btn.add_theme_font_size_override("font_size", 9)
	_demolish_btn.add_theme_stylebox_override("normal", hb_n)
	_demolish_btn.add_theme_stylebox_override("hover", hb_h)
	_demolish_btn.add_theme_stylebox_override("pressed", hb_p)
	_demolish_btn.pressed.connect(func():
		ui_click.emit()
		view.set_demolish(not view.demolish))
	bb.add_child(_demolish_btn)
	_rep_btn = Button.new()
	_rep_btn.focus_mode = Control.FOCUS_NONE
	_rep_btn.custom_minimum_size = Vector2(42, 36)
	_rep_btn.add_theme_font_size_override("font_size", 9)
	_rep_btn.add_theme_stylebox_override("normal", hb_n)
	_rep_btn.add_theme_stylebox_override("hover", hb_h)
	_rep_btn.pressed.connect(func():
		ui_click.emit()
		view.repair_damaged_selected())
	bb.add_child(_rep_btn)
	_hold_btn = Button.new()
	_hold_btn.focus_mode = Control.FOCUS_NONE
	_hold_btn.custom_minimum_size = Vector2(41, 36)
	_hold_btn.add_theme_font_size_override("font_size", 9)
	_hold_btn.add_theme_stylebox_override("normal", hb_n)
	_hold_btn.add_theme_stylebox_override("hover", hb_h)
	_hold_btn.pressed.connect(func():
		ui_click.emit()
		view.hold_selected())
	bb.add_child(_hold_btn)
	_base_btn = Button.new()
	_base_btn.focus_mode = Control.FOCUS_NONE
	_base_btn.custom_minimum_size = Vector2(36, 36)
	_base_btn.add_theme_font_size_override("font_size", 9)
	_base_btn.add_theme_stylebox_override("normal", hb_n)
	_base_btn.add_theme_stylebox_override("hover", hb_h)
	_base_btn.pressed.connect(func():
		ui_click.emit()
		view.cycle_base_focus())
	bb.add_child(_base_btn)
	_equip_btn = Button.new()
	_equip_btn.toggle_mode = true
	_equip_btn.focus_mode = Control.FOCUS_NONE
	_equip_btn.custom_minimum_size = Vector2(40, 36)
	_equip_btn.add_theme_font_size_override("font_size", 9)
	_equip_btn.add_theme_stylebox_override("normal", hb_n)
	_equip_btn.add_theme_stylebox_override("hover", hb_h)
	_equip_btn.add_theme_stylebox_override("pressed", hb_p)
	_equip_btn.pressed.connect(toggle_equip_panel)
	bb.add_child(_equip_btn)
	_transfer_btn = Button.new()
	_transfer_btn.toggle_mode = true
	_transfer_btn.focus_mode = Control.FOCUS_NONE
	_transfer_btn.custom_minimum_size = Vector2(40, 36)
	_transfer_btn.add_theme_font_size_override("font_size", 9)
	_transfer_btn.add_theme_stylebox_override("normal", hb_n)
	_transfer_btn.add_theme_stylebox_override("hover", hb_h)
	_transfer_btn.add_theme_stylebox_override("pressed", hb_p)
	_transfer_btn.pressed.connect(func(): toggle_transfer_panel())
	bb.add_child(_transfer_btn)
	_map_btn = Button.new()
	_map_btn.toggle_mode = true
	_map_btn.focus_mode = Control.FOCUS_NONE
	_map_btn.custom_minimum_size = Vector2(38, 36)
	_map_btn.add_theme_font_size_override("font_size", 9)
	_map_btn.add_theme_stylebox_override("normal", hb_n)
	_map_btn.add_theme_stylebox_override("hover", hb_h)
	_map_btn.add_theme_stylebox_override("pressed", hb_p)
	_map_btn.pressed.connect(toggle_tactical_map)
	bb.add_child(_map_btn)
	_help_btn = Button.new()
	_help_btn.toggle_mode = true
	_help_btn.focus_mode = Control.FOCUS_NONE
	_help_btn.custom_minimum_size = Vector2(39, 36)
	_help_btn.add_theme_font_size_override("font_size", 9)
	_help_btn.add_theme_stylebox_override("normal", hb_n)
	_help_btn.add_theme_stylebox_override("hover", hb_h)
	_help_btn.add_theme_stylebox_override("pressed", hb_p)
	_help_btn.pressed.connect(toggle_help_panel)
	bb.add_child(_help_btn)

	_info_label = Label.new()
	_info_label.anchor_left = 0.0
	_info_label.anchor_right = 1.0
	_info_label.anchor_top = 1.0
	_info_label.anchor_bottom = 1.0
	_info_label.offset_left = 10.0
	_info_label.offset_right = -MINI - 26.0
	_info_label.offset_top = -104.0
	_info_label.offset_bottom = -54.0
	_info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.clip_text = true
	_info_label.add_theme_font_size_override("font_size", 12)
	_info_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_info_label.add_theme_constant_override("outline_size", 5)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_root.add_child(_info_label)

	_hint_label = Label.new()
	_hint_label.anchor_left = 1.0
	_hint_label.anchor_right = 1.0
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = -330.0
	_hint_label.offset_right = -10.0
	_hint_label.offset_top = -MINI - 110.0
	_hint_label.offset_bottom = -MINI - 44.0
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", Color(0.8, 0.95, 1.0))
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
	_mini_tip.offset_top = -MINI - 40.0
	_mini_tip.offset_bottom = -MINI - 22.0
	_mini_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mini_tip.add_theme_font_size_override("font_size", 12)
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

	# Panel completo de construcción (G / Tab)
	_build_panel = PanelContainer.new()
	_build_panel.add_theme_stylebox_override("panel", _panel_style(0.95))
	_build_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_build_panel.custom_minimum_size = Vector2(800, 460)
	_build_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_build_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_build_panel.visible = false
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 8)
	_build_panel.add_child(bvb)
	var bhdr := HBoxContainer.new()
	bvb.add_child(bhdr)
	var btitle := Label.new()
	btitle.text = "MENÚ DE CONSTRUCCIÓN — Madera, Hormigón, Metal, Forja y Banco de munición"
	btitle.add_theme_font_size_override("font_size", 17)
	btitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhdr.add_child(btitle)
	var bclose := Button.new()
	bclose.text = "Cerrar"
	bclose.focus_mode = Control.FOCUS_NONE
	bclose.pressed.connect(func():
		_build_panel.visible = false
		_release_focus())
	bhdr.add_child(bclose)
	var btabs := HBoxContainer.new()
	btabs.add_theme_constant_override("separation", 6)
	bvb.add_child(btabs)
	_build_cat_btns.clear()
	for cat_pair in [["todas", "Todas"], ["bloques", "Bloques"], ["barricadas", "Barricadas"], ["puertas", "Puertas"], ["trampas", "Trampas"], ["defensas", "Defensas"], ["produccion", "Producción"]]:
		var cat_id: String = str(cat_pair[0])
		var cb := Button.new()
		cb.toggle_mode = true
		cb.focus_mode = Control.FOCUS_NONE
		cb.text = str(cat_pair[1])
		cb.pressed.connect(func():
			_build_cat = cat_id
			_build_scroll.scroll_vertical = 0
			_refresh_build_catalog())
		btabs.add_child(cb)
		_build_cat_btns[cat_id] = cb
	_build_scroll = ScrollContainer.new()
	_build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_build_scroll.custom_minimum_size = Vector2(780, 360)
	_build_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bvb.add_child(_build_scroll)
	_build_list = VBoxContainer.new()
	_build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_list.add_theme_constant_override("separation", 6)
	_build_scroll.add_child(_build_list)
	_root.add_child(_build_panel)

	# Mapa táctico completo (T)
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
	tvb.add_child(thdr)
	var ttitle := Label.new()
	ttitle.text = "MAPA TÁCTICO (clic izq.: cámara · clic der.: orden)"
	ttitle.add_theme_font_size_override("font_size", 15)
	ttitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thdr.add_child(ttitle)
	_tact_tip = Label.new()
	_tact_tip.add_theme_color_override("font_color", Color(0.95, 0.9, 0.6))
	thdr.add_child(_tact_tip)
	var tclose := Button.new()
	tclose.text = "Cerrar"
	tclose.focus_mode = Control.FOCUS_NONE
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
	tleg.text = "Edificios dorados: botín · Grises: vacíos · Naranja: cuerpos · Nodos: mad/pie/met · Amarillo: Base · Celeste: Puestos · Fucsia: saqueadores"
	tleg.add_theme_font_size_override("font_size", 10)
	tleg.add_theme_color_override("font_color", Color(0.8, 0.84, 0.86))
	tleg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tvb.add_child(tleg)
	_root.add_child(_tact_panel)

	# Panel de Comunidad IA (comercio y diplomacia)
	_comm_panel = PanelContainer.new()
	_comm_panel.add_theme_stylebox_override("panel", _panel_style(0.95))
	_comm_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_comm_panel.custom_minimum_size = Vector2(540, 360)
	_comm_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_comm_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_comm_panel.visible = false
	_comm_scroll = ScrollContainer.new()
	_comm_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_comm_scroll.custom_minimum_size = Vector2(520, 340)
	_comm_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_comm_panel.add_child(_comm_scroll)
	_comm_box = VBoxContainer.new()
	_comm_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_comm_box.add_theme_constant_override("separation", 8)
	_comm_scroll.add_child(_comm_box)
	_root.add_child(_comm_panel)

	# Equipo y fabricación de munición
	_equip_panel = PanelContainer.new()
	_equip_panel.add_theme_stylebox_override("panel", _panel_style(0.95))
	_equip_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_equip_panel.custom_minimum_size = Vector2(620, 470)
	_equip_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_equip_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_equip_panel.visible = false
	_equip_scroll = ScrollContainer.new()
	_equip_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_equip_scroll.custom_minimum_size = Vector2(600, 450)
	_equip_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_equip_panel.add_child(_equip_scroll)
	_equip_box = VBoxContainer.new()
	_equip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_box.add_theme_constant_override("separation", 6)
	_equip_scroll.add_child(_equip_box)
	_root.add_child(_equip_panel)

	# Intercambio lado a lado entre personajes
	_transfer_panel = PanelContainer.new()
	_transfer_panel.add_theme_stylebox_override("panel", _panel_style(0.96))
	_transfer_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_transfer_panel.custom_minimum_size = Vector2(780, 480)
	_transfer_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_transfer_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_transfer_panel.visible = false
	_transfer_box = VBoxContainer.new()
	_transfer_box.add_theme_constant_override("separation", 8)
	_transfer_panel.add_child(_transfer_box)
	_root.add_child(_transfer_panel)

	_world_tooltip = WorldTooltip.new()
	_root.add_child(_world_tooltip)

	# Ayuda
	_help_panel = PanelContainer.new()
	_help_panel.add_theme_stylebox_override("panel", _panel_style(0.94))
	_help_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_help_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_help_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var help_vb := VBoxContainer.new()
	help_vb.add_theme_constant_override("separation", 8)
	_help_panel.add_child(help_vb)
	var help_hdr := HBoxContainer.new()
	help_vb.add_child(help_hdr)
	var help_t := Label.new()
	help_t.text = "GUÍA DE CONTROLES Y MECÁNICAS"
	help_t.add_theme_font_size_override("font_size", 18)
	help_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_hdr.add_child(help_t)
	var help_cls := Button.new()
	help_cls.text = "Cerrar"
	help_cls.focus_mode = Control.FOCUS_NONE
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
	sc.custom_minimum_size = Vector2(760, 450)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(hl)
	help_vb.add_child(sc)
	_help_panel.visible = false
	_root.add_child(_help_panel)

	_pause_tag = Label.new()
	_pause_tag.add_theme_color_override("font_color", Color(1, 0.9, 0.3))
	_pause_tag.add_theme_color_override("font_outline_color", Color.BLACK)
	_pause_tag.add_theme_constant_override("outline_size", 6)
	_top_center(_pause_tag, 42)
	_root.add_child(_pause_tag)

	_flash_label = Label.new()
	_flash_label.add_theme_color_override("font_color", Color(1, 0.6, 0.5))
	_flash_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_flash_label.add_theme_constant_override("outline_size", 6)
	_top_center(_flash_label, 68)
	_root.add_child(_flash_label)

	_menu_overlay = _make_overlay("PAUSA", [
		["Continuar", func(): resume_requested.emit()],
		["Guardar rápido", func(): save_requested.emit()],
		["Guardar / Cargar Slots", _open_slots_panel],
		["Opciones y controles", func():
			_options_panel.refresh()
			_options_panel.visible = true
			_options_panel.move_to_front()],
		["Guardar y volver al menú", func(): menu_requested.emit()],
	])
	_pause_label = _menu_overlay.get_meta("body")

	# Slots de guardado/carga (se agregan después de _menu_overlay para quedar arriba al abrirlos desde Pausa)
	_slots_panel = PanelContainer.new()
	_slots_panel.add_theme_stylebox_override("panel", _panel_style(0.96))
	_slots_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_slots_panel.custom_minimum_size = Vector2(520, 320)
	_slots_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_slots_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_slots_panel.visible = false
	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 8)
	_slots_panel.add_child(_slots_box)
	_root.add_child(_slots_panel)

	# Opciones (también por encima de _menu_overlay)
	_options_panel = OptionsPanel.new()
	_options_panel.visible = false
	_options_panel.closed.connect(_release_focus)
	_options_panel.settings_changed.connect(func():
		options_changed.emit()
		if _help_panel.visible:
			_help_lbl.text = _build_help_text())
	_root.add_child(_options_panel)

	_defeat_overlay = _make_overlay("DERROTA", [
		["Reintentar", func(): restart_requested.emit()],
		["Cargar ranura", _open_slots_panel],
		["Menú principal", func(): menu_requested.emit()],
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
	dim.color = Color(0, 0, 0, 0.65)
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
	t.add_theme_font_size_override("font_size", 32)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var body := Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(body)
	o.set_meta("body", body)
	for bd in buttons:
		var b := Button.new()
		b.text = bd[0]
		b.custom_minimum_size = Vector2(0, 40)
		b.pressed.connect(bd[1])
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
	return "Día %d (%s) · Tiempo: %02d:%02d · Oleadas: %d\nAbatidos: %d (%d por trampas) · Explorado: %.1f%% · Puestos: %d · Puntaje: %d" % [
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
	_day_label.text = "Día %d · %s [%s]" % [world.day_number(), world.clock_string(), "Noche" if night else "Día"]
	var night_state := 1 if night else 0
	if _last_night_state != night_state:
		_last_night_state = night_state
		_day_label.add_theme_color_override("font_color", Color(0.6, 0.78, 1.0) if night else Color(1.0, 0.88, 0.45))

	var hide_dir := bool(world.bal["oleadas"].get("ocultar_direccion", false))
	var wave_cd := world.wave_countdown()
	var cd := int(ceil(wave_cd))
	var warn := wave_cd <= world.warning_time()
	if warn:
		if hide_dir:
			_wave_label.text = "¡¡ Oleada %d en %02d:%02d !!" % [world.wave_n + 1, cd / 60, cd % 60]
		else:
			_wave_label.text = "¡¡ Oleada %d (%s) en %02d:%02d !!" % [world.wave_n + 1, world.wave_direction_name(), cd / 60, cd % 60]
	else:
		_wave_label.text = "Oleada %d en %02d:%02d" % [world.wave_n + 1, cd / 60, cd % 60]
	var warn_state := 1 if warn else 0
	if _last_wave_warn_state != warn_state:
		_last_wave_warn_state = warn_state
		_wave_label.add_theme_color_override("font_color", Color(1, 0.42, 0.35) if warn else Color(0.9, 0.94, 0.96))
		_wave_fill.bg_color = Color(0.95, 0.28, 0.25) if warn else Color(0.32, 0.72, 0.85)
	var wave_span := maxf(float(world.bal["oleadas"].get("intervalo_base", 120.0)), 30.0)
	_wave_bar.max_value = wave_span
	_wave_bar.value = clampf(wave_span - wave_cd, 0.0, wave_span)
	var secs := int(world.game_time)
	var spd := sim_speed
	_time_label.text = "Expl %d%% · Bajas %d · Pts %d · Furia %d · %02d:%02d" % [
		int(world.explored_percent()), world.swarm.kills, int(round(world.progress())), world.fury_level(), secs / 60, secs % 60]
	_pause_btn.text = "▶" if active_pause else "||"
	_pause_btn.modulate = Color(1.0, 0.88, 0.35) if active_pause else Color.WHITE
	for sv in _speed_btns:
		var sb: Button = _speed_btns[sv]
		var on := is_equal_approx(float(sv), spd) and not active_pause
		sb.modulate = Color(0.55, 1.0, 0.72) if on else Color(0.75, 0.8, 0.82)
	_pause_tag.visible = active_pause and not paused_menu and world.active_pause_allowed()
	_flash_label.text = view.current_flash()
	_menu_overlay.visible = paused_menu and not world.is_over
	if _menu_overlay.visible:
		_pause_label.text = _stats_summary()
	if _help_t > 0.0:
		_help_t -= delta
		if _flash_label.text == "":
			_flash_label.text = "Apretá %s para ver cómo se juega · %s mapa táctico" % [GameSettings.key_name("help"), GameSettings.key_name("tactical_map")]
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
	var mp := vp.get_mouse_position()
	var data := WorldHover.resolve(view, mp, view._mouse_tile())
	_world_tooltip.show_data(data, mp, vp.get_visible_rect().size)

## Sugerencia contextual de qué hacer ahora.
func _hint() -> String:
	var r: Dictionary = world.reserve
	var k_build := GameSettings.key_name("build_menu")
	var k_rep := GameSettings.key_name("repair")
	var k_map := GameSettings.key_name("tactical_map")
	if world.is_starving():
		return "Objetivo: ¡sin comida o agua! Saqueá supermercados o construí un huerto y un pozo (menú %s)." % k_build
	if world.wave_countdown() <= world.warning_time():
		return "Objetivo: oleada inminente. Volvé a la base, repará muros (%s) y ocupá la torre." % k_rep
	if world.is_night():
		return "Objetivo: es de noche. Mantené a tu grupo cerca de la base o construí un Foco de luz (%s -> Defensas)." % k_build
	var total_mat := int(r.get("madera", 0)) + int(r.get("piedra", 0)) + int(r.get("metal", 0))
	if total_mat < 25:
		return "Objetivo: pocos recursos de construcción. Recolectá nodos del mapa (clic derecho) o saqueá talleres y casas."
	if world.alive_chars().size() < 3 and world.recruits.any(func(x): return not x["taken"]):
		return "Objetivo: hay supervivientes en el mapa; reclutalos con clic derecho (%s)." % _format_cost_short(world.data["personajes"]["reclutas"]["costo"])
	if world.founded_count() == 0 and world.explored_percent() > 6.0:
		return "Objetivo: fundá un puesto avanzado en una bandera azul (clic derecho, zona sin zombies)."
	return "Objetivo: reforzá defensas (%s), visitá comunidades en el mapa (%s) o armá una Forja / Banco de munición." % [k_build, k_map]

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
	if k.length() > 4:
		return k.substr(0, 4)
	return k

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
	_pause_btn.tooltip_text = "Pausa activa (%s)" % k_pause
	_pause_tag.text = "PAUSA ACTIVA  (%s para continuar, podés dar órdenes)" % k_pause
	_cat_btn.text = "%s\nPiezas" % _short_key("build_menu")
	_cat_btn.tooltip_text = "Abrir menú completo de construcción (%s o Tab)" % k_build
	_upgrade_btn.text = "%s\nMejorar" % _short_key("upgrade")
	_upgrade_btn.tooltip_text = "Mejorar pieza en sitio (%s) — requiere vida completa (Marco -> Madera -> Hormigón -> Metal)" % k_upg
	_demolish_btn.text = "%s\nDemoler" % _short_key("demolish")
	_demolish_btn.tooltip_text = "Demoler pieza (%s) — devuelve 100%% en marco intacto/obra o 50%% proporcional al daño" % k_dem
	_rep_btn.text = "%s\nReparar" % _short_key("repair")
	_rep_btn.tooltip_text = "Reparar en cadena todas las piezas dañadas de la base (%s)" % k_rep
	_hold_btn.text = "%s\nGuardia" % _short_key("hold")
	_hold_btn.tooltip_text = "Mantener posición sin retroceder / bajar de torre (%s)" % k_hold
	_base_btn.text = "%s\nBase" % _short_key("cycle_base")
	_base_btn.tooltip_text = "Alternar cámara entre Base Central y Puestos Avanzados (%s)" % k_base
	_equip_btn.text = "%s\nEquipo" % _short_key("equip")
	_equip_btn.tooltip_text = "Equipo, inventario y Banco de munición (%s)" % k_eq
	_transfer_btn.text = "%s\nInterc." % _short_key("transfer")
	_transfer_btn.tooltip_text = "Intercambiar equipo, munición y carga entre dos personajes (%s, ≤ 5 tiles)" % k_tr
	_map_btn.text = "%s\nMapa" % _short_key("tactical_map")
	_map_btn.tooltip_text = "Abrir mapa táctico completo (%s)" % k_map
	_help_btn.text = "%s\nAyuda" % _short_key("help")
	_help_btn.tooltip_text = "Abrir guía de controles y mecánicas (%s)" % k_help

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
