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

const MINI := 180.0
const TACT_SIZE := 480.0

var world: World
var view: WorldView
var paused_menu := false          # lo maneja game.gd
var active_pause := false         # pausa activa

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
	view.equipment_toggled.connect(_toggle_equip_panel)
	view.help_toggled.connect(_toggle_help_panel)
	view.build_menu_toggled.connect(_toggle_build_panel)
	view.tactical_map_toggled.connect(_toggle_tactical_map)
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

func _toggle_build_panel() -> void:
	var want := not _build_panel.visible
	if want:
		_close_toggle_panels(_build_panel)
		_refresh_build_catalog()
	else:
		_release_focus()
	_build_panel.visible = want

func _toggle_equip_panel() -> void:
	var want := not _equip_panel.visible
	if want:
		_close_toggle_panels(_equip_panel)
		_equip_sig = ""
	else:
		_release_focus()
	_equip_panel.visible = want

func _toggle_help_panel() -> void:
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

func _toggle_tactical_map() -> void:
	var want := not _tact_panel.visible
	if want:
		_close_toggle_panels(_tact_panel)
		if world.fog_version != _mini_version:
			_update_mini_texture()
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
	_pause_btn.pressed.connect(func(): pause_toggled.emit())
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
		sb.pressed.connect(func(): speed_requested.emit(sv))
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
	menu_b.pressed.connect(func(): menu_open_requested.emit())
	ctrl_row.add_child(menu_b)

	# Retratos
	_portraits = VBoxContainer.new()
	_portraits.position = Vector2(8, 42)
	_portraits.custom_minimum_size = Vector2(276, 0)
	_portraits.add_theme_constant_override("separation", 3)
	_portraits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_portraits)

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
	_cat_btn.custom_minimum_size = Vector2(46, 36)
	_cat_btn.add_theme_font_size_override("font_size", 9)
	_cat_btn.add_theme_stylebox_override("normal", hb_n)
	_cat_btn.add_theme_stylebox_override("hover", hb_h)
	_cat_btn.add_theme_stylebox_override("pressed", hb_p)
	_cat_btn.pressed.connect(_toggle_build_panel)
	bb.add_child(_cat_btn)
	for slot in 9:
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(46, 36)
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
	_upgrade_btn.custom_minimum_size = Vector2(48, 36)
	_upgrade_btn.add_theme_font_size_override("font_size", 9)
	_upgrade_btn.add_theme_stylebox_override("normal", hb_n)
	_upgrade_btn.add_theme_stylebox_override("hover", hb_h)
	_upgrade_btn.add_theme_stylebox_override("pressed", hb_p)
	_upgrade_btn.pressed.connect(func(): view.set_upgrade_mode(not view.upgrade_mode))
	bb.add_child(_upgrade_btn)
	_demolish_btn = Button.new()
	_demolish_btn.toggle_mode = true
	_demolish_btn.focus_mode = Control.FOCUS_NONE
	_demolish_btn.custom_minimum_size = Vector2(48, 36)
	_demolish_btn.add_theme_font_size_override("font_size", 9)
	_demolish_btn.add_theme_stylebox_override("normal", hb_n)
	_demolish_btn.add_theme_stylebox_override("hover", hb_h)
	_demolish_btn.add_theme_stylebox_override("pressed", hb_p)
	_demolish_btn.pressed.connect(func(): view.set_demolish(not view.demolish))
	bb.add_child(_demolish_btn)
	_rep_btn = Button.new()
	_rep_btn.focus_mode = Control.FOCUS_NONE
	_rep_btn.custom_minimum_size = Vector2(48, 36)
	_rep_btn.add_theme_font_size_override("font_size", 9)
	_rep_btn.add_theme_stylebox_override("normal", hb_n)
	_rep_btn.add_theme_stylebox_override("hover", hb_h)
	_rep_btn.pressed.connect(func(): view.repair_damaged_selected())
	bb.add_child(_rep_btn)
	_hold_btn = Button.new()
	_hold_btn.focus_mode = Control.FOCUS_NONE
	_hold_btn.custom_minimum_size = Vector2(46, 36)
	_hold_btn.add_theme_font_size_override("font_size", 9)
	_hold_btn.add_theme_stylebox_override("normal", hb_n)
	_hold_btn.add_theme_stylebox_override("hover", hb_h)
	_hold_btn.pressed.connect(func(): view.hold_selected())
	bb.add_child(_hold_btn)
	_base_btn = Button.new()
	_base_btn.focus_mode = Control.FOCUS_NONE
	_base_btn.custom_minimum_size = Vector2(40, 36)
	_base_btn.add_theme_font_size_override("font_size", 9)
	_base_btn.add_theme_stylebox_override("normal", hb_n)
	_base_btn.add_theme_stylebox_override("hover", hb_h)
	_base_btn.pressed.connect(func(): view.cycle_base_focus())
	bb.add_child(_base_btn)
	_equip_btn = Button.new()
	_equip_btn.toggle_mode = true
	_equip_btn.focus_mode = Control.FOCUS_NONE
	_equip_btn.custom_minimum_size = Vector2(44, 36)
	_equip_btn.add_theme_font_size_override("font_size", 9)
	_equip_btn.add_theme_stylebox_override("normal", hb_n)
	_equip_btn.add_theme_stylebox_override("hover", hb_h)
	_equip_btn.add_theme_stylebox_override("pressed", hb_p)
	_equip_btn.pressed.connect(_toggle_equip_panel)
	bb.add_child(_equip_btn)
	_map_btn = Button.new()
	_map_btn.toggle_mode = true
	_map_btn.focus_mode = Control.FOCUS_NONE
	_map_btn.custom_minimum_size = Vector2(42, 36)
	_map_btn.add_theme_font_size_override("font_size", 9)
	_map_btn.add_theme_stylebox_override("normal", hb_n)
	_map_btn.add_theme_stylebox_override("hover", hb_h)
	_map_btn.add_theme_stylebox_override("pressed", hb_p)
	_map_btn.pressed.connect(_toggle_tactical_map)
	bb.add_child(_map_btn)
	_help_btn = Button.new()
	_help_btn.toggle_mode = true
	_help_btn.focus_mode = Control.FOCUS_NONE
	_help_btn.custom_minimum_size = Vector2(44, 36)
	_help_btn.add_theme_font_size_override("font_size", 9)
	_help_btn.add_theme_stylebox_override("normal", hb_n)
	_help_btn.add_theme_stylebox_override("hover", hb_h)
	_help_btn.add_theme_stylebox_override("pressed", hb_p)
	_help_btn.pressed.connect(_toggle_help_panel)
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
	ttitle.text = "MAPA TÁCTICO (clic izq.: mover cámara)"
	ttitle.add_theme_font_size_override("font_size", 15)
	ttitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thdr.add_child(ttitle)
	_tact_tip = Label.new()
	_tact_tip.add_theme_color_override("font_color", Color(0.95, 0.9, 0.6))
	thdr.add_child(_tact_tip)
	var tclose := Button.new()
	tclose.text = "Cerrar"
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
	tleg.text = "Edificios dorados: botín · Grises: vacíos · Cuadro amarillo: Base · Celeste: Puestos · Verde/Ámbar/Rojo: Comunidades"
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
	_options_panel.settings_changed.connect(func():
		options_changed.emit()
		if _help_panel.visible:
			_help_lbl.text = _build_help_text())
	_root.add_child(_options_panel)

	_defeat_overlay = _make_overlay("DERROTA", [
		["Reintentar", func(): restart_requested.emit()],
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
	return """CÓMO JUGAR A TD-Z

Objetivo: sobrevivir el mayor número de días y oleadas defendiendo tu BASE CENTRAL.
Si cae la base central o mueren todos tus personajes, termina la partida.

Combate Manual y Movimiento Directo
  Flechas (↑ ↓ ← →) o WASD: mover directamente al superviviente principal (Shift: esprintar)
  %s: esquivar / rodar (evita golpes cuerpo a cuerpo) · %s: encender / apagar linterna
  Mouse + Clic izquierdo: apuntar con la mira y disparar / golpear (clic sobre otro PJ lo enfoca y sigue)
  F1-F6 o clic en tarjeta: elegir PJ principal y llevar la cámara hacia él (la cámara lo sigue automáticamente)
  Botón Seguir / Shift+clic en tarjeta: activar o desactivar compañeros extra para que escolten al principal
  Botón Dist. / Mele en tarjeta: configurar si usa arma a distancia (con munición) o cuerpo a cuerpo sin gastar balas (arco/mele son sigilosos)

Cámara (estilo RPG / Táctica)
  Mouse contra los bordes de pantalla o botón del medio: mover la cámara (pausa el seguimiento)
  Rueda: zoom (cerca = vista RPG, lejos = táctica) · Q/R o Shift+medio: rotar/inclinar 3D · 0: vista RPG · Shift+0: vista táctica · Y: seguir PJ (Shift+Y alterna) · Home/%s: bases

Órdenes RTS al Escuadrón
  Shift + clic izquierdo (o arrastre): seleccionar varios personajes para órdenes grupales
  Clic derecho contextual:
      suelo = mover · Shift+clic derecho = avanzar atacando · Ctrl+clic derecho = ENCOLAR orden
      zombie / saqueador hostil = atacar · caja o cuerpo = saquear · árbol/roca/chatarra = recolectar
      superviviente = reclutar · campamento aliado/neutral = abrir comercio y diplomacia
      pieza dañada = reparar · torre de vigía = ocupar puesto · obra = construir · bandera azul = fundar puesto

Construcción y Defensa (estilo 7 Days to Die)
  Recursos atados a construcción: Madera (MAD), Hormigón/Piedra (PIE) y Metal (MET). Se obtienen saqueando, en nodos del mapa o con Forja artesanal.
  %s / Tab: abrir menú completo (marcos, muros, barricadas, puertas, trampas, torres, focos, forja y banco de munición)
  1-9: barra rápida · Clic izquierdo (o arrastrar) construye/mejora · Clic derecho o Esc cancela
  Marco de madera: colocación rápida y recuperable al 100%% intacto; base de la cadena Marco -> Madera -> Hormigón -> Metal
  %s: mejorar piezas (requiere vida completa; repará primero con su material principal)
  %s: demoler (100%% en obra o marco intacto, 50%% proporcional al daño) · %s: reparar dañadas en cadena
  Foco de luz: ilumina tu perímetro durante la noche. Forja artesanal: produce metal cada 32s.
  Banco de munición: construilo en Producción para fabricar balas, cartuchos y flechas desde %s Equipo.

Ciclo Día/Noche, Jefes y Comunidades
  De noche baja la visibilidad y los zombies son más rápidos y peligrosos. Los cuerpos caídos se reaniman si no los saqueás.
  Desde la oleada 4 aparecen jefes TITÁN acompañados de valioso botín al caer.
  Visitá comunidades cercanas para comerciar, hacer regalos (ganar relación y reclutar aliados) o combatir saqueadores hostiles.

Atajos configurables (modificalos en Opciones)
  %s: pausa activa · %s: mapa táctico · %s: cambiar base (Home: Central) · %s: guardia
  %s: curar · %s: silencio · Ctrl+S: guardar · +/-: velocidad · Ctrl+A: todos · Ctrl/Alt+1-9 grupos
""" % [
		GameSettings.key_name("dodge"),
		GameSettings.key_name("flashlight"),
		GameSettings.key_name("cycle_base"),
		GameSettings.key_name("build_menu"),
		GameSettings.key_name("upgrade"),
		GameSettings.key_name("demolish"),
		GameSettings.key_name("repair"),
		GameSettings.key_name("equip"),
		GameSettings.key_name("pause"),
		GameSettings.key_name("tactical_map"),
		GameSettings.key_name("cycle_base"),
		GameSettings.key_name("hold"),
		GameSettings.key_name("heal"),
		GameSettings.key_name("mute"),
	]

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

func _piece_tooltip(d: Dictionary) -> String:
	var mat_txt: String = {"madera": "Madera", "piedra": "Hormigón", "metal": "Metal"}.get(d.get("material", ""), "")
	var s: String = "%s%s\nVida %d · Costo %s · Obra %ds" % [d["nombre"], (" [" + mat_txt + "]") if mat_txt != "" else "", d["vida"], _format_cost_short(d["costo"]), d.get("tiempo_construccion", 0)]
	if d.get("reembolso_completo", false):
		s += "\nRecuperable 100% al demoler intacto"
	if d.has("mejora_a"):
		s += "\nMejora a: %s (%s)" % [world.grid.defs[d["mejora_a"]]["nombre"], _format_cost_short(d.get("costo_mejora", {}))]
	if d.get("requiere_operador", false):
		s += "\nRequiere un personaje en el puesto"
	if d.has("danio"):
		s += "\nDaño %d · Alcance %d" % [d["danio"], d["alcance"]]
	if d.has("danio_por_paso"):
		s += "\nDaño por zombie: %d (no bloquea)" % d["danio_por_paso"]
	if d.has("ralentiza"):
		s += "\nRalentiza zombies %d%%" % int(d["ralentiza"] * 100)
	if d.has("radio_luz"):
		s += "\nIlumina radio %d durante la noche" % int(d["radio_luz"])
	if d.get("desbloquea_craft_municion", false):
		s += "\nPermite fabricar munición en el menú Equipo (%s)" % GameSettings.key_name("equip")
	if d.has("produce"):
		var pk: String = str(d["produce"].keys()[0])
		s += "\nProduce %d %s cada %ds" % [int(d["produce"][pk]), pk, d["intervalo_produccion"]]
	return s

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
		var is_warn := starving and rk in ["comida", "agua"] and val <= 0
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
	var spd_v: Variant = get_parent().get("speed") if get_parent() != null else null
	var spd := float(spd_v) if spd_v != null else 1.0
	_time_label.text = "Expl %d%% · Bajas %d · Pts %d · F%d · %02d:%02d" % [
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
	_update_portraits()
	_update_buttons()
	_update_info()
	_update_alerts(delta)
	_update_equipment()
	if world.fog_version != _mini_version:
		_update_mini_texture()
	_mini.queue_redraw()
	if _tact_panel.visible:
		_tact_canvas.queue_redraw()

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

func _update_portraits() -> void:
	while _portrait_nodes.size() < world.chars.size():
		_add_portrait(_portrait_nodes.size())
	for i in world.chars.size():
		var c: Character = world.chars[i]
		var p: Dictionary = _portrait_nodes[i]
		var wname := "puños"
		var ammo_txt := ""
		if c.prefer_melee:
			if c.weapon != "" and world.items.has(c.weapon) and not world.items[c.weapon]["def"].has("municion"):
				wname = str(world.items[c.weapon]["def"].get("nombre", c.weapon))
			else:
				wname = "mele"
		elif c.weapon != "" and world.items.has(c.weapon):
			var def: Dictionary = world.items[c.weapon]["def"]
			wname = str(def.get("nombre", c.weapon))
			if def.has("municion"):
				ammo_txt = " (%d)" % c.ammo.get(def["municion"], 0)
		var arm_red := int(round(world.armor_reduction(c) * 100.0))
		var arm_txt := " · -%d%%" % arm_red if arm_red > 0 else ""
		var order: String = {"idle": "", "hold": "guardia", "follow": "siguiendo", "move": "moviendo", "attack_move": "avanzando", "attack": "atacando", "attack_npc": "combate", "loot": "saqueando", "gather": "recolectando", "build": "obra",
			"upgrade": "mejorando", "repair": "reparando", "operate": "torre", "recruit": "reclutando", "found": "fundando"}.get(c.order["type"], "")
		var q_txt := " (+%d)" % c.order_queue.size() if not c.order_queue.is_empty() else ""
		var is_pilot := c.alive and i == view.controlled_id
		var sel := view.selected.has(i)
		var is_follower := c.alive and not is_pilot and c.follow_id == view.controlled_id
		var tag := " ★" if is_pilot else (" (muerto)" if not c.alive else "")
		p["name"].text = "F%d %s%s" % [i + 1, c.char_name, tag]
		var enc_txt := " · CARGADO" if world.is_encumbered(c) else ""
		var fat_pct := int(round(100.0 * c.fatigue / maxf(c.max_stamina, 1.0)))
		var fat_txt := " · Fat %d%%" % fat_pct if fat_pct >= 8 else ""
		var info_txt := "%s%s%s · Def %d%s%s%s%s" % [wname, ammo_txt, arm_txt, c.manejo_defensas, (" · " + order) if order != "" else "", q_txt, enc_txt, fat_txt]
		p["info"].text = info_txt
		var full_role := "Personaje principal" if is_pilot else ("Escoltando al principal" if is_follower else ("Caído" if not c.alive else "Disponible (clic para controlar)"))
		p["box"].tooltip_text = "F%d %s — %s\n%s" % [i + 1, c.char_name, full_role, info_txt]
		p["bar"].max_value = c.max_hp
		p["bar"].value = c.hp
		p["hp_txt"].text = "%d/%d" % [int(ceil(c.hp)), int(round(c.max_hp))]
		p["stam"].max_value = c.max_stamina
		p["stam"].value = c.stamina
		(p["stam_fill"] as StyleBoxFlat).bg_color = Color(0.28, 0.78, 0.94) if c.stamina >= World.DODGE_COST else Color(0.95, 0.62, 0.22)
		if p.has("stam_fat"):
			var sf: ColorRect = p["stam_fat"]
			var fat_frac := clampf(c.fatigue / maxf(c.max_stamina, 1.0), 0.0, 0.80)
			sf.visible = fat_frac > 0.02
			sf.anchor_left = 1.0 - fat_frac
		var fb: Button = p["follow"]
		fb.visible = c.alive and not is_pilot
		fb.text = "Siguiendo" if is_follower else "Seguir"
		fb.modulate = Color(0.55, 1.0, 0.65) if is_follower else Color(0.84, 0.88, 0.92)
		fb.tooltip_text = "Desactivar seguimiento de este personaje" if is_follower else "Activar para que siga y escolte al PJ principal"
		var cb: Button = p["combat"]
		cb.visible = c.alive
		cb.text = "Mele" if c.prefer_melee else "Dist."
		cb.modulate = Color(1.0, 0.78, 0.35) if c.prefer_melee else Color(0.6, 0.9, 1.0)
		cb.tooltip_text = "Combate cuerpo a cuerpo (sin gastar munición). Clic para usar arma a distancia" if c.prefer_melee else "Combate a distancia (si tiene arma y munición). Clic para cambiar a Mele sin gastar balas"
		var hb: Button = p["heal"]
		hb.visible = c.alive and c.hp < c.max_hp - 0.5
		hb.disabled = world.reserve.get("medicina", 0) < 1
		p["box"].modulate = Color(1, 1, 1, 1.0 if c.alive else 0.4)
		var sb_state := 2 if is_pilot else (1 if sel else 0)
		if int(p.get("sb_state", -1)) != sb_state:
			p["sb_state"] = sb_state
			var sb := _portrait_sb_pilot if sb_state == 2 else (_portrait_sb_sel if sb_state == 1 else _portrait_sb_normal)
			p["box"].add_theme_stylebox_override("panel", sb)

func _add_portrait(i: int) -> void:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(276, 0)
	box.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and world.chars[i].alive:
			if e.shift_pressed:
				view.toggle_follower(i)
			else:
				view.focus_principal(i))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(vb)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 3)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hdr)
	var name_l := Label.new()
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.add_theme_font_size_override("font_size", 12)
	name_l.add_theme_color_override("font_color", WorldView.CHAR_COLORS[i % 6])
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(name_l)
	var follow_b := Button.new()
	follow_b.text = "Seguir"
	follow_b.focus_mode = Control.FOCUS_NONE
	follow_b.custom_minimum_size = Vector2(58, 20)
	follow_b.add_theme_font_size_override("font_size", 10)
	follow_b.pressed.connect(func(): view.toggle_follower(i))
	hdr.add_child(follow_b)
	var combat_b := Button.new()
	combat_b.text = "Dist."
	combat_b.focus_mode = Control.FOCUS_NONE
	combat_b.custom_minimum_size = Vector2(40, 20)
	combat_b.add_theme_font_size_override("font_size", 10)
	combat_b.pressed.connect(func():
		world.cmd_set_prefer_melee(i, not world.chars[i].prefer_melee))
	hdr.add_child(combat_b)
	var heal_b := Button.new()
	heal_b.text = "+ Med"
	heal_b.focus_mode = Control.FOCUS_NONE
	heal_b.custom_minimum_size = Vector2(44, 20)
	heal_b.add_theme_font_size_override("font_size", 10)
	heal_b.tooltip_text = "Curar con medicina (+50 HP)"
	heal_b.pressed.connect(func(): view._report(world.cmd_heal(i)))
	hdr.add_child(heal_b)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.28, 0.82, 0.36)
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.22, 0.06, 0.06)
	back.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", back)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hp_txt := Label.new()
	hp_txt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_txt.add_theme_font_size_override("font_size", 9)
	hp_txt.add_theme_color_override("font_outline_color", Color.BLACK)
	hp_txt.add_theme_constant_override("outline_size", 4)
	hp_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(hp_txt)
	vb.add_child(bar)
	var stam := ProgressBar.new()
	stam.show_percentage = false
	stam.custom_minimum_size = Vector2(0, 4)
	var sfill := StyleBoxFlat.new()
	sfill.bg_color = Color(0.28, 0.78, 0.94)
	sfill.set_corner_radius_all(2)
	stam.add_theme_stylebox_override("fill", sfill)
	var sback := StyleBoxFlat.new()
	sback.bg_color = Color(0.08, 0.14, 0.18)
	sback.set_corner_radius_all(2)
	stam.add_theme_stylebox_override("background", sback)
	stam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stam_fat := ColorRect.new()
	stam_fat.color = Color(0.48, 0.26, 0.14, 0.92)
	stam_fat.anchor_left = 1.0
	stam_fat.anchor_right = 1.0
	stam_fat.anchor_top = 0.0
	stam_fat.anchor_bottom = 1.0
	stam_fat.visible = false
	stam_fat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stam.add_child(stam_fat)
	vb.add_child(stam)
	var info := Label.new()
	info.clip_text = true
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_theme_font_size_override("font_size", 10)
	info.add_theme_color_override("font_color", Color(0.78, 0.83, 0.85))
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(info)
	_portraits.add_child(box)
	_portrait_nodes.append({"box": box, "name": name_l, "follow": follow_b, "combat": combat_b, "heal": heal_b, "bar": bar, "stam": stam, "stam_fill": sfill, "stam_fat": stam_fat, "hp_txt": hp_txt, "info": info, "sb_state": -1})

func _short_piece_name(d: Dictionary) -> String:
	var n: String = d["nombre"]
	n = n.replace("Torreta automatica", "Torreta").replace("Torreta pesada", "Torr. pes.").replace("Atalaya de hormigon", "Atalaya")
	n = n.replace("Marco de madera", "Marco").replace("Puerta reforzada", "Pta. ref.").replace("Puerta blindada", "Pta. blin.")
	n = n.replace("Trampa de cuchillas", "Cuchillas").replace("Concertina reforzada", "Concert.").replace("Forja artesanal", "Forja")
	n = n.replace("Barricada de ", "Barr. ").replace("Muro de ", "Muro ").replace("Puerta de ", "Puerta ").replace("Pinchos de ", "Pin. ")
	n = n.replace("hormigon", "horm.").replace("madera", "mad.").replace("Alambre de puas", "Alambre").replace("Banco de municion", "Munición").replace("Foco de luz", "Foco")
	return n

func _hotbar_cost(d: Dictionary) -> String:
	var abbr := {"madera": "m", "piedra": "p", "metal": "mt"}
	var out := ""
	for k in ["madera", "piedra", "metal"]:
		var v := int(d.get(k, 0))
		if v > 0:
			out += "%d%s" % [v, abbr[k]]
	if out != "":
		return out
	return _format_cost_short(d)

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
	_map_btn.text = "%s\nMapa" % _short_key("tactical_map")
	_map_btn.tooltip_text = "Abrir mapa táctico completo (%s)" % k_map
	_help_btn.text = "%s\nAyuda" % _short_key("help")
	_help_btn.tooltip_text = "Abrir guía de controles y mecánicas (%s)" % k_help

func _sync_hotbar() -> void:
	for slot in _hotbar_buttons.size():
		var b := _hotbar_buttons[slot]
		if slot >= view.hotbar.size():
			b.visible = false
			continue
		b.visible = true
		var pid := view.hotbar[slot]
		var d: Dictionary = world.grid.defs[pid]
		b.text = "%d %s\n%s·%ds" % [slot + 1, _short_piece_name(d), _hotbar_cost(d["costo"]), d.get("tiempo_construccion", 0)]
		b.tooltip_text = _piece_tooltip(d)
	if _build_panel.visible:
		_refresh_build_catalog()

func _refresh_build_catalog() -> void:
	var prev_scroll := _build_scroll.scroll_vertical if _build_scroll != null else 0
	for cid in _build_cat_btns:
		var cb: Button = _build_cat_btns[cid]
		var active := str(cid) == _build_cat
		cb.set_pressed_no_signal(active)
		cb.modulate = Color(0.55, 1.0, 0.72) if active else Color.WHITE
	for ch in _build_list.get_children():
		ch.queue_free()
	var mat_names := {"madera": "Madera", "piedra": "Hormigón", "metal": "Metal"}
	var mat_cols := {"madera": Color(0.85, 0.65, 0.35), "piedra": Color(0.75, 0.78, 0.75), "metal": Color(0.65, 0.82, 0.98)}
	for d in world.data["piezas"]:
		if _build_cat != "todas" and d.get("categoria", "") != _build_cat:
			continue
		var pid: String = d["id"]
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _panel_style(0.72))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		row.add_child(hb)
		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(vbox)
		var mat_id: String = d.get("material", "")
		var title_l := Label.new()
		title_l.text = "%s%s" % [d["nombre"], ("  [%s]" % mat_names[mat_id]) if mat_names.has(mat_id) else ""]
		title_l.add_theme_font_size_override("font_size", 14)
		title_l.add_theme_color_override("font_color", mat_cols.get(mat_id, Color.WHITE))
		vbox.add_child(title_l)
		var stats := "Vida %d · %s · Obra %ds" % [d["vida"], _format_cost_short(d["costo"]), d.get("tiempo_construccion", 0)]
		if d.get("reembolso_completo", false):
			stats += " · Reembolso 100% intacto"
		if d.has("mejora_a"):
			stats += " · Mejora a %s (%s)" % [world.grid.defs[d["mejora_a"]]["nombre"], _format_cost_short(d.get("costo_mejora", {}))]
		if d.has("danio"):
			stats += " · Daño %d · Alcance %d" % [d["danio"], d["alcance"]]
		if d.has("danio_por_paso"):
			stats += " · Daño %d" % d["danio_por_paso"]
		if d.has("ralentiza"):
			stats += " · Ralentiza %d%%" % int(d["ralentiza"] * 100)
		if d.has("radio_luz"):
			stats += " · Luz radio %d" % int(d["radio_luz"])
		if d.get("desbloquea_craft_municion", false):
			stats += " · Desbloquea fabricación de munición"
		if d.has("produce"):
			var pk: String = str(d["produce"].keys()[0])
			stats += " · Produce %d %s / %ds" % [int(d["produce"][pk]), pk, int(d.get("intervalo_produccion", 30))]
		var info_l := Label.new()
		info_l.text = stats
		info_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_l.add_theme_font_size_override("font_size", 11)
		info_l.add_theme_color_override("font_color", Color(0.82, 0.84, 0.86))
		vbox.add_child(info_l)
		var right_col := HBoxContainer.new()
		right_col.add_theme_constant_override("separation", 2)
		hb.add_child(right_col)
		var pick := Button.new()
		pick.text = "Elegir"
		pick.custom_minimum_size = Vector2(64, 32)
		pick.pressed.connect(func():
			view.pick_catalog_piece(pid)
			_build_panel.visible = false
			_release_focus())
		right_col.add_child(pick)
		var lbl_s := Label.new()
		lbl_s.text = " Slot:"
		lbl_s.add_theme_font_size_override("font_size", 10)
		right_col.add_child(lbl_s)
		for slot in 9:
			var sb := Button.new()
			sb.text = str(slot + 1)
			sb.custom_minimum_size = Vector2(22, 30)
			sb.add_theme_font_size_override("font_size", 10)
			sb.modulate = Color(0.45, 1.0, 0.55) if slot < view.hotbar.size() and view.hotbar[slot] == pid else Color.WHITE
			sb.pressed.connect(view.assign_hotbar_slot.bind(slot, pid))
			right_col.add_child(sb)
		_build_list.add_child(row)
	if _build_scroll != null:
		_build_scroll.set_deferred("scroll_vertical", prev_scroll)

func _on_hotbar_pressed(slot: int) -> void:
	if slot < view.hotbar.size():
		view.set_build_piece(view.hotbar[slot])

func _update_buttons() -> void:
	for slot in _hotbar_buttons.size():
		if slot >= view.hotbar.size():
			continue
		var pid := view.hotbar[slot]
		var b := _hotbar_buttons[slot]
		b.set_pressed_no_signal(view.build_piece == pid)
		b.modulate = Color.WHITE if world.can_afford(world.cost_of(pid)) else Color(1, 0.5, 0.5)
	_upgrade_btn.set_pressed_no_signal(view.upgrade_mode)
	_demolish_btn.set_pressed_no_signal(view.demolish)
	_cat_btn.set_pressed_no_signal(_build_panel.visible)
	_equip_btn.set_pressed_no_signal(_equip_panel.visible)
	_map_btn.set_pressed_no_signal(_tact_panel.visible)
	_help_btn.set_pressed_no_signal(_help_panel.visible)

func _update_info() -> void:
	var sel := view.selected_chars()
	var c: Character = view.active_controlled()
	if c == null and not sel.is_empty():
		c = sel[0]
	if c == null:
		_info_label.text = "Sin supervivientes activos"
		return
	var loot := []
	for k in c.loot:
		loot.append("%d %s" % [c.loot[k], k])
	for k in c.ammo:
		loot.append("%d %s" % [c.ammo[k], k])
	var mode_txt := "Mele" if c.prefer_melee else "Dist."
	var stam_pct := int(round(100.0 * c.stamina / maxf(c.max_stamina, 1.0)))
	var fat_pct := int(round(100.0 * c.fatigue / maxf(c.max_stamina, 1.0)))
	var dodge_txt := ("%.1fs" % c.dodge_cd) if c.dodge_cd > 0.05 else ("Listo" if c.stamina >= World.DODGE_COST else "Sin est.")
	var light_txt := "ON" if view.is_flashlight_on() else "OFF"
	var load_tag := " [CARGADO -%d%% vel]" % int(round((1.0 - world.encumbrance_speed_mul(c)) * 100.0)) if world.is_encumbered(c) else ""
	var fat_tag := " · Fatiga %d%%" % fat_pct if fat_pct >= 5 else ""
	var txt := "%s (%s) · Vida %d/%d · Est %d%%%s · Mochila %.1f/%d%s · Esquive [%s]: %s · Linterna [%s]: %s" % [
		c.char_name, mode_txt, c.hp, c.max_hp, stam_pct, fat_tag, world.carried_weight(c), world.capacity(c), load_tag,
		GameSettings.key_name("dodge"), dodge_txt, GameSettings.key_name("flashlight"), light_txt]
	if not c.order_queue.is_empty():
		txt += " · %d en cola" % c.order_queue.size()
	if sel.size() > 1:
		txt += "  (+%d escoltando)" % (sel.size() - 1)
	if not loot.is_empty():
		txt += "\nLleva: " + ", ".join(loot)
	_info_label.text = txt

func _item_label(id: String) -> String:
	var it: Dictionary = world.items[id]
	var d: Dictionary = it["def"]
	var label := str(d.get("nombre", id))
	var tier := int(d.get("tier", 1))
	match it["kind"]:
		"arma":
			var noise := float(d.get("ruido", 0.0 if d.get("tipo", "") == "arco" else (2.5 if not d.has("municion") else 14.0)))
			var noise_txt := "Sigilo" if noise <= 4.0 else ("Ruido %d" % int(round(noise)))
			var extra := " · x%d perd." % int(d["perdigones"]) if int(d.get("perdigones", 1)) > 1 else ""
			var ammo_txt := (", usa " + str(d["municion"])) if d.has("municion") else " (mele)"
			return "%s [T%d] (daño %d, alc %.1f, cad %.1f, %s%s%s)" % [label, tier, d["danio"], d["alcance"], d["cadencia"], noise_txt, extra, ammo_txt]
		"armadura":
			return "%s [T%d] (-%d%% daño)" % [label, tier, int(d["reduccion_danio"] * 100)]
	return "%s [T%d] (+%d capacidad)" % [label, tier, d["bonus_capacidad"]]

# ------------------------------------------------------------ equipo, inventario y fabricación

func _update_equipment() -> void:
	if not _equip_panel.visible:
		return
	var target_c: Character = view.active_controlled()
	var sel := view.selected_chars()
	if target_c == null and not sel.is_empty():
		target_c = sel[0]
	var r := world.reserve
	var bench := world.has_ammo_bench()
	var ammo_sig := "%d/%d/%d/%d/%d/%d/%d/%s" % [r.get("madera", 0), r.get("piedra", 0), r.get("metal", 0), r.get("balas_pistola", 0), r.get("cartuchos", 0), r.get("balas_rifle", 0), r.get("flechas", 0), str(bench)]
	var sel_inv := str(target_c.loot) + str(target_c.ammo) if target_c != null else ""
	var target_id := target_c.id if target_c != null else -1
	var sig := "%s|%d|%s|%s|%s|%s" % [str(world.inventory), target_id, str(view.selected), ammo_sig, sel_inv, str(world.alive_chars().map(func(c): return [c.weapon, c.armor, c.pack]))]
	if sig == _equip_sig:
		return
	_equip_sig = sig
	var prev_scroll := _equip_scroll.scroll_vertical if _equip_scroll != null else 0
	for ch in _equip_box.get_children():
		ch.queue_free()

	var hdr := HBoxContainer.new()
	_equip_box.add_child(hdr)
	var t := Label.new()
	t.text = "EQUIPO, MOCHILA Y MUNICIÓN"
	t.add_theme_font_size_override("font_size", 18)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t)
	var cls := Button.new()
	cls.text = "Cerrar"
	cls.pressed.connect(func():
		_equip_panel.visible = false
		_release_focus())
	hdr.add_child(cls)

	var al := Label.new()
	al.text = "Reserva — Mad: %d · Pie: %d · Met: %d · Pistola: %d · Escopeta: %d · Rifle: %d · Flechas: %d" % [r.get("madera", 0), r.get("piedra", 0), r.get("metal", 0), r.get("balas_pistola", 0), r.get("cartuchos", 0), r.get("balas_rifle", 0), r.get("flechas", 0)]
	al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	al.add_theme_font_size_override("font_size", 12)
	al.add_theme_color_override("font_color", Color(0.85, 0.92, 0.65))
	_equip_box.add_child(al)

	for c in world.alive_chars():
		var cbox := VBoxContainer.new()
		cbox.add_theme_constant_override("separation", 3)
		var cl := Label.new()
		var role_tag := " ★" if c.id == target_id else ""
		cl.text = "%s%s (Def %d · domina: %s)" % [c.char_name, role_tag, c.manejo_defensas, ", ".join(c.dominated)]
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cl.add_theme_font_size_override("font_size", 13)
		cl.add_theme_color_override("font_color", WorldView.CHAR_COLORS[c.id % 6])
		cbox.add_child(cl)
		var slot_row := HFlowContainer.new()
		slot_row.add_theme_constant_override("h_separation", 8)
		slot_row.add_theme_constant_override("v_separation", 4)
		cbox.add_child(slot_row)
		for spair in [["arma", c.weapon], ["armadura", c.armor], ["mochila", c.pack]]:
			var sl_k: String = spair[0]
			var sl_v: String = spair[1]
			var pair_box := HBoxContainer.new()
			pair_box.add_theme_constant_override("separation", 4)
			var sl_lbl := Label.new()
			var sl_name := str(world.items[sl_v]["def"].get("nombre", sl_v)) if (sl_v != "" and world.items.has(sl_v)) else "—"
			sl_lbl.text = "%s: %s" % [sl_k, sl_name]
			sl_lbl.add_theme_font_size_override("font_size", 11)
			pair_box.add_child(sl_lbl)
			if sl_v != "":
				var char_id: int = c.id
				var ub := Button.new()
				ub.text = "Quitar"
				ub.add_theme_font_size_override("font_size", 10)
				ub.pressed.connect(func(): view._report(world.cmd_unequip(char_id, sl_k)))
				pair_box.add_child(ub)
			slot_row.add_child(pair_box)
		_equip_box.add_child(cbox)

	if target_c != null:
		var sc: Character = target_c
		if not sc.loot.is_empty() or not sc.ammo.is_empty():
			var d_hdr := Label.new()
			d_hdr.text = "Mochila de %s (soltar para hacer espacio):" % sc.char_name
			d_hdr.add_theme_font_size_override("font_size", 12)
			d_hdr.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
			_equip_box.add_child(d_hdr)
			var drow := HFlowContainer.new()
			drow.add_theme_constant_override("h_separation", 6)
			drow.add_theme_constant_override("v_separation", 4)
			_equip_box.add_child(drow)
			for k in sc.loot:
				var loot_k: String = str(k)
				var loot_amt: int = int(sc.loot.get(k, 1))
				var db := Button.new()
				db.text = "Soltar %d %s" % [loot_amt, loot_k]
				db.add_theme_font_size_override("font_size", 11)
				db.pressed.connect(func(): world.cmd_drop_loot(sc.id, loot_k, loot_amt))
				drow.add_child(db)
			for k in sc.ammo:
				var ammo_k: String = str(k)
				var ammo_amt: int = int(sc.ammo.get(k, 1))
				var db := Button.new()
				db.text = "Soltar %d %s" % [ammo_amt, ammo_k]
				db.add_theme_font_size_override("font_size", 11)
				db.pressed.connect(func(): world.cmd_drop_loot(sc.id, ammo_k, ammo_amt))
				drow.add_child(db)

	var c_hdr := Label.new()
	c_hdr.text = "\nBanco de munición (%s)" % ("LISTO para fabricar" if bench else "requiere construir 'Banco de munición' en %s -> Producción" % GameSettings.key_name("build_menu"))
	c_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c_hdr.add_theme_font_size_override("font_size", 13)
	c_hdr.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55) if bench else Color(0.95, 0.72, 0.35))
	_equip_box.add_child(c_hdr)
	for rec in world.data["equipo"].get("recetas_municion", []):
		var rrow := HBoxContainer.new()
		rrow.add_theme_constant_override("separation", 8)
		var rl := Label.new()
		rl.text = "%s x%d  (%s)" % [rec["nombre"], int(rec["cantidad"]), _format_cost_short(rec["costo"])]
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rl.add_theme_font_size_override("font_size", 12)
		rrow.add_child(rl)
		var rb := Button.new()
		rb.text = "Fabricar"
		rb.custom_minimum_size = Vector2(88, 26)
		rb.disabled = not bench or not world.can_afford(rec["costo"])
		var rec_id := str(rec["id"])
		rb.pressed.connect(func(): view._report(world.cmd_craft_ammo(rec_id)))
		rrow.add_child(rb)
		_equip_box.add_child(rrow)

	var h := Label.new()
	h.text = "\nInventario común (equipar en: %s)" % (target_c.char_name if target_c != null else "— seleccioná un personaje —")
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_equip_box.add_child(h)
	if world.inventory.is_empty():
		var e := Label.new()
		e.text = "  vacío: saqueá armas y equipo"
		_equip_box.add_child(e)
	var counts := {}
	var order_ids: Array[String] = []
	for id in world.inventory:
		var item_id: String = str(id)
		if not counts.has(item_id):
			counts[item_id] = 0
			order_ids.append(item_id)
		counts[item_id] += 1
	for item_id in order_ids:
		var cnt: int = int(counts[item_id])
		var b := Button.new()
		var qty_txt := " (x%d)" % cnt if cnt > 1 else ""
		b.text = "Equipar " + _item_label(item_id) + qty_txt
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.disabled = target_c == null
		b.pressed.connect(func():
			var tc: Character = view.active_controlled()
			if tc == null:
				var sel_now := view.selected_chars()
				if not sel_now.is_empty():
					tc = sel_now[0]
			if tc != null:
				var err := world.cmd_equip(tc.id, item_id)
				if err != "":
					view.flash("No domina ese tipo de arma" if err == "no_domina" else err))
		_equip_box.add_child(b)
	if _equip_scroll != null:
		_equip_scroll.set_deferred("scroll_vertical", prev_scroll)

# ------------------------------------------------------------ comunidades IA (comercio y diplomacia)

func _open_community(comm_idx: int) -> void:
	if comm_idx < 0 or comm_idx >= world.communities.size():
		return
	_close_toggle_panels()
	_comm_idx = comm_idx
	_refresh_community()
	_comm_panel.visible = true

func _comm_in_range(comm: Dictionary) -> bool:
	var reach := float(world.bal.get("comunidades_ia", {}).get("alcance_interaccion", 6.0)) + float(comm["radio"])
	for c in world.alive_chars():
		if c.pos.distance_to(comm["pos"]) <= reach:
			return true
	return false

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
	var prev_scroll := _comm_scroll.scroll_vertical if _comm_scroll != null else 0
	for ch in _comm_box.get_children():
		ch.queue_free()
	if _comm_idx < 0 or _comm_idx >= world.communities.size():
		return
	var comm: Dictionary = world.communities[_comm_idx]
	var hdr := HBoxContainer.new()
	_comm_box.add_child(hdr)
	var tl := Label.new()
	var fac := str(comm["faction"])
	tl.text = "%s  [%s]" % [comm["nombre"], "DESMANTELADO" if not comm["alive"] else fac.to_upper()]
	tl.add_theme_font_size_override("font_size", 18)
	tl.add_theme_color_override("font_color", Art.faction_color(fac) if comm["alive"] else Color(0.6, 0.6, 0.6))
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)
	var cls := Button.new()
	cls.text = "Cerrar"
	cls.pressed.connect(func():
		_comm_panel.visible = false
		_release_focus())
	hdr.add_child(cls)

	var in_range := _comm_in_range(comm)
	var info := Label.new()
	if not comm["alive"]:
		info.text = "Este campamento fue desmantelado."
		info.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	elif fac == "hostil":
		info.text = "Relación: %d/100 · Campamento hostil: sus guardias atacan a la vista." % int(comm["rel"])
		info.add_theme_color_override("font_color", Color(0.95, 0.42, 0.38))
	else:
		info.text = "Relación: %d/100 · %s" % [int(comm["rel"]), "Personaje en alcance de intercambio" if in_range else "Acercá un personaje al campamento para comerciar o reclutar"]
		info.add_theme_color_override("font_color", Color(0.5, 0.95, 0.55) if in_range else Color(1.0, 0.8, 0.45))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comm_box.add_child(info)

	if not in_range and comm["alive"] and fac != "hostil":
		var go_b := Button.new()
		go_b.text = "Enviar seleccionado al campamento"
		go_b.disabled = view.selected_chars().is_empty()
		go_b.pressed.connect(func():
			var ids := []
			for c in view.selected_chars():
				ids.append(c.id)
			if not ids.is_empty():
				world.cmd_move(ids, comm["pos"] + Vector2(0.0, float(comm["radio"]) + 2.5))
				_comm_panel.visible = false
				view.flash("En camino a " + comm["nombre"]))
		_comm_box.add_child(go_b)

	if comm["alive"] and fac != "hostil":
		var oh := Label.new()
		oh.text = "Ofertas de trueque (suben +5 relación):"
		oh.add_theme_font_size_override("font_size", 13)
		_comm_box.add_child(oh)
		var offers: Array = comm.get("ofertas", [])
		for oi in offers.size():
			var of: Dictionary = offers[oi]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var ol := Label.new()
			ol.text = "Entregar: %s   ->   Recibir: %s" % [_format_cost(of["dar"]), _format_cost(of["recibir"])]
			ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ol.add_theme_font_size_override("font_size", 12)
			row.add_child(ol)
			var ob := Button.new()
			ob.text = "Intercambiar"
			ob.disabled = not in_range or not world.can_afford(of["dar"])
			var offer_i := oi
			ob.pressed.connect(func():
				var err := world.cmd_trade(_comm_idx, offer_i)
				if err != "":
					view._report(err)
				_refresh_community())
			row.add_child(ob)
			_comm_box.add_child(row)

		var act_row := HFlowContainer.new()
		act_row.add_theme_constant_override("h_separation", 8)
		act_row.add_theme_constant_override("v_separation", 6)
		_comm_box.add_child(act_row)
		var gift_cost: Dictionary = world.bal.get("comunidades_ia", {}).get("costo_regalo", {"madera": 8, "metal": 4})
		var gift_b := Button.new()
		gift_b.text = "Regalar %s (+25 relación)" % _format_cost(gift_cost)
		gift_b.disabled = not in_range or not world.can_afford(gift_cost)
		gift_b.pressed.connect(func():
			var err := world.cmd_gift_community(_comm_idx)
			if err != "":
				view._report(err)
			_refresh_community())
		act_row.add_child(gift_b)

		if fac == "aliada" and not bool(comm.get("recruited", false)):
			var rec_cost: Dictionary = world.bal.get("comunidades_ia", {}).get("costo_reclutar_aliado", {"madera": 10, "metal": 6, "comida": 6})
			var rec_b := Button.new()
			rec_b.text = "Reclutar aliado (%s)" % _format_cost(rec_cost)
			rec_b.disabled = not in_range or not world.can_afford(rec_cost)
			rec_b.pressed.connect(func():
				var err := world.cmd_recruit_community(_comm_idx)
				if err != "":
					view._report(err)
				_refresh_community())
			act_row.add_child(rec_b)
	if _comm_scroll != null:
		_comm_scroll.set_deferred("scroll_vertical", prev_scroll)

# ------------------------------------------------------------ slots guardar/cargar

func _open_slots_panel() -> void:
	_refresh_slots_panel()
	_slots_panel.visible = true
	_slots_panel.move_to_front()

func _refresh_slots_panel() -> void:
	for ch in _slots_box.get_children():
		ch.queue_free()
	var hdr := HBoxContainer.new()
	_slots_box.add_child(hdr)
	var t := Label.new()
	t.text = "RANURAS DE GUARDADO"
	t.add_theme_font_size_override("font_size", 18)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t)
	var cb := Button.new()
	cb.text = "Cerrar"
	cb.pressed.connect(func(): _slots_panel.visible = false)
	hdr.add_child(cb)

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
		var sb := Button.new()
		sb.text = "Guardar"
		sb.custom_minimum_size = Vector2(82, 34)
		var sl := s
		sb.pressed.connect(func():
			save_slot_requested.emit(sl)
			call_deferred("_refresh_slots_panel"))
		row.add_child(sb)
		var lb := Button.new()
		lb.text = "Cargar"
		lb.custom_minimum_size = Vector2(82, 34)
		lb.disabled = sum.is_empty()
		lb.pressed.connect(func(): load_slot_requested.emit(sl))
		row.add_child(lb)
		_slots_box.add_child(row)

# ------------------------------------------------------------ minimapa y mapa táctico

func _update_mini_texture() -> void:
	_mini_version = world.fog_version
	var n := world.grid.width * world.grid.height
	var data := PackedByteArray()
	data.resize(n * 4)
	for i in n:
		var col := Color(0.02, 0.02, 0.03)
		if world.visible[i] == 1:
			col = Color(0.2, 0.3, 0.2)
		elif world.explored[i] == 1:
			col = Color(0.1, 0.16, 0.12)
		data[i * 4] = int(col.r * 255)
		data[i * 4 + 1] = int(col.g * 255)
		data[i * 4 + 2] = int(col.b * 255)
		data[i * 4 + 3] = 255
	_mini_img.set_data(world.grid.width, world.grid.height, false, Image.FORMAT_RGBA8, data)
	_mini_tex.update(_mini_img)

func _draw_map_layers(ctrl: Control, px_size: float, detailed: bool) -> void:
	var s := px_size / float(world.grid.width)
	ctrl.draw_texture_rect(_mini_tex, Rect2(Vector2.ZERO, Vector2(px_size, px_size)), false)
	var mapa: Dictionary = world.data["mapa"]
	for rv in mapa.get("rios", []):
		var rpts: Array = rv["puntos"]
		for k in rpts.size() - 1:
			var a := Vector2(rpts[k][0], rpts[k][1])
			var b := Vector2(rpts[k + 1][0], rpts[k + 1][1])
			if world.cell_explored(world.cell_of(a)) or world.cell_explored(world.cell_of(b)) or world.cell_explored(world.cell_of((a + b) * 0.5)):
				ctrl.draw_line(a * s, b * s, Color(0.18, 0.44, 0.68, 0.9), maxf(2.0, float(rv.get("ancho", 4.0)) * s))
	for br in mapa.get("puentes", []):
		var bp := Vector2(br["pos"][0], br["pos"][1])
		if world.cell_explored(world.cell_of(bp)):
			ctrl.draw_rect(Rect2(bp * s - Vector2(3.5 * s, 2.0 * s), Vector2(7.0 * s, 4.0 * s)), Color(0.62, 0.55, 0.44))
	for rd in mapa.get("carreteras", []):
		var pts: Array = rd["puntos"]
		var paved := str(rd.get("tipo", "tierra")) == "asfalto"
		var rcol := Color(0.36, 0.37, 0.4, 0.85) if paved else Color(0.45, 0.38, 0.27, 0.7)
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0], pts[k][1])
			var b := Vector2(pts[k + 1][0], pts[k + 1][1])
			if world.cell_explored(world.cell_of(a)) or world.cell_explored(world.cell_of(b)) or world.cell_explored(world.cell_of((a + b) * 0.5)):
				ctrl.draw_line(a * s, b * s, rcol, (2.2 if paved else 1.4) if detailed else (1.5 if paved else 1.0))

	var b_full := {}
	if detailed:
		for cid in world.containers:
			var cont: LootContainer = world.containers[cid]
			if not cont.is_body and not cont.is_empty():
				for bi in world.buildings.size():
					if (world.buildings[bi]["rect"] as Rect2i).has_point(world.cell_of(cont.pos)):
						b_full[bi] = true
						break
	for bi in world.buildings.size():
		var b: Dictionary = world.buildings[bi]
		var r: Rect2i = b["rect"]
		if world.cell_explored(Vector2i(r.get_center())):
			var bcol := Color(0.55, 0.48, 0.36)
			if detailed:
				bcol = Color(0.84, 0.7, 0.26) if b_full.has(bi) else Color(0.42, 0.43, 0.46)
			ctrl.draw_rect(Rect2(Vector2(r.position) * s, Vector2(r.size) * s), bcol)

	if detailed:
		var font := ThemeDB.fallback_font
		for pt in mapa.get("puntos", []):
			if pt.has("nombre"):
				var p2 := Vector2(pt["pos"][0], pt["pos"][1])
				if world.cell_explored(world.cell_of(p2)):
					ctrl.draw_string(font, p2 * s + Vector2(-36, -8), str(pt["nombre"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.95, 0.9, 0.7))

	for st in world.sites:
		if world.cell_explored(world.world_cell(st["pos"])):
			var sp: Vector2 = st["pos"] * s
			if st["founded"]:
				var sz := 8.0 if detailed else 5.0
				ctrl.draw_rect(Rect2(sp - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), Color(0.3, 0.7, 1.0))
			else:
				ctrl.draw_circle(sp, 4.0 if detailed else 2.2, Color(0.45, 0.85, 1.0))

	for comm in world.communities:
		if world.cell_explored(world.cell_of(comm["pos"])):
			var cp: Vector2 = comm["pos"] * s
			var fcol := Art.faction_color(comm["faction"]) if comm["alive"] else Color(0.5, 0.5, 0.5)
			var csz := 9.0 if detailed else 4.8
			ctrl.draw_rect(Rect2(cp - Vector2(csz * 0.5, csz * 0.5), Vector2(csz, csz)), fcol)
			if detailed:
				ctrl.draw_string(ThemeDB.fallback_font, cp + Vector2(-42, -9), comm["nombre"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, fcol)

	for rc in world.recruits:
		if not rc["taken"] and world.cell_visible(world.cell_of(rc["pos"])):
			ctrl.draw_circle(rc["pos"] * s, 4.0 if detailed else 2.2, Color(0.45, 1.0, 0.55))

	var sw := world.swarm
	for i in sw.count:
		if world.cell_visible(world.cell_of(sw.pos[i])):
			var boss := sw.is_boss(i)
			var zsz := (6.0 if boss else 3.0) if detailed else (3.5 if boss else 2.0)
			var zcol := Color(1.0, 0.75, 0.15) if boss else Color(1, 0.3, 0.3)
			ctrl.draw_rect(Rect2(sw.pos[i] * s - Vector2(zsz * 0.5, zsz * 0.5), Vector2(zsz, zsz)), zcol)

	var bsz := 10.0 if detailed else 6.0
	ctrl.draw_rect(Rect2(world.central_pos() * s - Vector2(bsz * 0.5, bsz * 0.5), Vector2(bsz, bsz)), Color(1, 0.85, 0.2))
	var hide_dir := bool(world.bal["oleadas"].get("ocultar_direccion", false))
	if not hide_dir and world.wave_countdown() <= world.warning_time():
		var wp: Vector2 = world.wave_origin_pos() * s
		var cp: Vector2 = world.central_pos() * s
		ctrl.draw_line(wp, wp.lerp(cp, 0.35), Color(1.0, 0.25, 0.2, 0.9), 3.0 if detailed else 2.0)
		ctrl.draw_circle(wp, 5.5 if detailed else 3.2, Color(1.0, 0.22, 0.2))

	for c in world.alive_chars():
		var col: Color = WorldView.CHAR_COLORS[c.id % 6]
		ctrl.draw_circle(c.pos * s, 4.5 if detailed else 2.5, col)
		if detailed:
			ctrl.draw_string(ThemeDB.fallback_font, c.pos * s + Vector2(6, 4), "F%d" % (c.id + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)

	var vr := view.camera_view_rect()
	ctrl.draw_rect(Rect2(vr.position * s, vr.size * s), Color(1, 1, 1, 0.85), false, 1.5 if detailed else 1.0)
	ctrl.draw_rect(Rect2(Vector2.ZERO, Vector2(px_size, px_size)), Color(1, 1, 1, 0.5), false, 1.0)

func _draw_minimap() -> void:
	_draw_map_layers(_mini, MINI, false)
	var font := ThemeDB.fallback_font
	var cc := Color(0.85, 0.9, 0.92, 0.72)
	_mini.draw_string(font, Vector2(MINI * 0.5 - 4, 11), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, cc)
	_mini.draw_string(font, Vector2(MINI * 0.5 - 4, MINI - 4), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, cc)
	_mini.draw_string(font, Vector2(4, MINI * 0.5 + 4), "O", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, cc)
	_mini.draw_string(font, Vector2(MINI - 11, MINI * 0.5 + 4), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, cc)

func _draw_tactical_map() -> void:
	_draw_map_layers(_tact_canvas, TACT_SIZE, true)

func _mini_hover_label(tile_p: Vector2) -> String:
	if tile_p.distance_to(world.central_pos()) < 10.0:
		return "Base Central"
	for comm in world.communities:
		if world.cell_explored(world.cell_of(comm["pos"])) and tile_p.distance_to(comm["pos"]) < 10.0:
			return "%s (%s)" % [comm["nombre"], comm["faction"] if comm["alive"] else "desmantelado"]
	for st in world.sites:
		if world.cell_explored(world.world_cell(st["pos"])) and tile_p.distance_to(st["pos"]) < 8.0:
			return ("Puesto: " if st["founded"] else "Sitio: ") + st["nombre"]
	for pt in world.data["mapa"]["puntos"]:
		if pt.has("nombre"):
			var p2 := Vector2(pt["pos"][0], pt["pos"][1])
			if world.cell_explored(world.cell_of(p2)) and tile_p.distance_to(p2) <= float(pt["radio"]) + 4.0:
				return str(pt["nombre"])
	return ""

func _on_mini_input(e: InputEvent) -> void:
	var mp := (e.position as Vector2).clamp(Vector2.ZERO, Vector2(MINI, MINI))
	var tile_p := mp / MINI * world.grid.width
	if e is InputEventMouseMotion:
		_mini_tip.text = _mini_hover_label(tile_p)
	var down: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
		or (e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0)
	if down:
		view.center_on(tile_p)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		if view.build_piece != "" or view.demolish or view.upgrade_mode:
			view.build_piece = ""
			view.demolish = false
			view.upgrade_mode = false
		else:
			view.order_move_at(tile_p, e.shift_pressed, e.ctrl_pressed)

func _on_tactical_input(e: InputEvent) -> void:
	var mp := (e.position as Vector2).clamp(Vector2.ZERO, Vector2(TACT_SIZE, TACT_SIZE))
	if e is InputEventMouseMotion:
		_tact_tip.text = _mini_hover_label(mp / TACT_SIZE * world.grid.width)
	var down: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
		or (e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0)
	if down:
		view.center_on(mp / TACT_SIZE * world.grid.width)
