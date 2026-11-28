class_name Hud
extends CanvasLayer
## HUD: retratos, reservas, oleada, barra de construcción, minimapa, equipo, avisos y pantallas.
## Solo lee el estado del core y emite comandos a través de la vista.

signal resume_requested
signal menu_requested
signal restart_requested
signal save_requested

const MINI := 184.0
const BUILD_ORDER := WorldView.BUILD_ORDER

var world: World
var view: WorldView
var paused_menu := false          # lo maneja game.gd
var active_pause := false         # pausa activa

var _root: Control
var _res_label: Label
var _wave_label: Label
var _time_label: Label
var _flash_label: Label
var _info_label: Label
var _pause_tag: Label
var _portraits: VBoxContainer
var _portrait_nodes: Array = []
var _hotbar_buttons: Array[Button] = []
var _upgrade_btn: Button
var _demolish_btn: Button
var _build_panel: PanelContainer
var _build_cat := "todas"
var _build_list: VBoxContainer
var _alerts: VBoxContainer
var _alert_items: Array = []     # {label, t}
var _mini: Control
var _mini_tex: ImageTexture
var _mini_img: Image
var _mini_version := -1
var _mini_tip: Label
var _equip_panel: PanelContainer
var _equip_box: VBoxContainer
var _equip_sig := ""
var _help_panel: PanelContainer
var _menu_overlay: Control
var _pause_label: Label
var _defeat_overlay: Control
var _defeat_label: Label
var _help_t := 25.0
var _hint_label: Label

func setup(w: World, v: WorldView) -> void:
	world = w
	view = v
	_build()
	world.alert.connect(_on_alert)
	world.defeated.connect(_on_defeated)
	view.equipment_toggled.connect(func(): _equip_panel.visible = not _equip_panel.visible)
	view.help_toggled.connect(func(): _help_panel.visible = not _help_panel.visible)
	view.build_menu_toggled.connect(func():
		_build_panel.visible = not _build_panel.visible
		if _build_panel.visible:
			_refresh_build_catalog())
	view.hotbar_changed.connect(_sync_hotbar)
	_sync_hotbar()

# ------------------------------------------------------------ construcción de nodos

func _panel_style(alpha: float = 0.82) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.1, alpha)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(6)
	return sb

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Barra superior
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", _panel_style())
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_root.add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 24)
	top.add_child(hb)
	_res_label = Label.new()
	hb.add_child(_res_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)
	_wave_label = Label.new()
	hb.add_child(_wave_label)
	_time_label = Label.new()
	hb.add_child(_time_label)

	_pause_tag = Label.new()
	_pause_tag.text = "PAUSA ACTIVA  (Espacio para continuar, podés dar órdenes)"
	_pause_tag.add_theme_color_override("font_color", Color(1, 0.9, 0.3))
	_pause_tag.add_theme_color_override("font_outline_color", Color.BLACK)
	_pause_tag.add_theme_constant_override("outline_size", 6)
	_top_center(_pause_tag, 44)
	_root.add_child(_pause_tag)

	_flash_label = Label.new()
	_flash_label.add_theme_color_override("font_color", Color(1, 0.6, 0.5))
	_flash_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_flash_label.add_theme_constant_override("outline_size", 6)
	_top_center(_flash_label, 74)
	_root.add_child(_flash_label)

	# Retratos
	_portraits = VBoxContainer.new()
	_portraits.position = Vector2(8, 48)
	_portraits.custom_minimum_size = Vector2(240, 0)
	_portraits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_portraits)

	# Avisos
	_alerts = VBoxContainer.new()
	_alerts.anchor_left = 1.0
	_alerts.anchor_right = 1.0
	_alerts.offset_left = -330.0
	_alerts.offset_right = -10.0
	_alerts.offset_top = 48.0
	_alerts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_alerts)

	# Barra rápida de construcción (7D2D hotbar configurable 1-9 + menú de piezas)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _panel_style())
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 8.0
	bar.offset_top = -62.0
	bar.offset_bottom = -6.0
	_root.add_child(bar)
	var bb := HBoxContainer.new()
	bar.add_child(bb)
	var cat_btn := Button.new()
	cat_btn.text = "G Piezas"
	cat_btn.custom_minimum_size = Vector2(66, 46)
	cat_btn.add_theme_font_size_override("font_size", 11)
	cat_btn.tooltip_text = "Abrir menú completo de construcción (G o Tab)"
	cat_btn.pressed.connect(func():
		_build_panel.visible = not _build_panel.visible
		if _build_panel.visible:
			_refresh_build_catalog())
	bb.add_child(cat_btn)
	for slot in 9:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(66, 46)
		b.add_theme_font_size_override("font_size", 10)
		b.pressed.connect(_on_hotbar_pressed.bind(slot))
		bb.add_child(b)
		_hotbar_buttons.append(b)
	_upgrade_btn = Button.new()
	_upgrade_btn.toggle_mode = true
	_upgrade_btn.text = "U Mejorar"
	_upgrade_btn.custom_minimum_size = Vector2(68, 46)
	_upgrade_btn.add_theme_font_size_override("font_size", 11)
	_upgrade_btn.tooltip_text = "Mejorar bloque/barricada/puerta/trampa en sitio (Madera -> Hormigón -> Metal)"
	_upgrade_btn.pressed.connect(func(): view.set_upgrade_mode(not view.upgrade_mode))
	bb.add_child(_upgrade_btn)
	_demolish_btn = Button.new()
	_demolish_btn.toggle_mode = true
	_demolish_btn.text = "X Demoler"
	_demolish_btn.custom_minimum_size = Vector2(68, 46)
	_demolish_btn.add_theme_font_size_override("font_size", 11)
	_demolish_btn.tooltip_text = "Demoler pieza (devuelve 50% de materiales según vida, 100% en obra)"
	_demolish_btn.pressed.connect(func(): view.set_demolish(not view.demolish))
	bb.add_child(_demolish_btn)
	var rep := Button.new()
	rep.text = "V Reparar"
	rep.custom_minimum_size = Vector2(66, 46)
	rep.add_theme_font_size_override("font_size", 11)
	rep.tooltip_text = "Reparar en cadena todas las piezas dañadas de la base (V)"
	rep.pressed.connect(func(): view.repair_damaged_selected())
	bb.add_child(rep)
	var hold_b := Button.new()
	hold_b.text = "K Guardia"
	hold_b.custom_minimum_size = Vector2(66, 46)
	hold_b.add_theme_font_size_override("font_size", 11)
	hold_b.tooltip_text = "Mantener posición sin retroceder / bajar de torre (K)"
	hold_b.pressed.connect(func(): view.hold_selected())
	bb.add_child(hold_b)
	var base_b := Button.new()
	base_b.text = "B Base"
	base_b.custom_minimum_size = Vector2(54, 46)
	base_b.add_theme_font_size_override("font_size", 11)
	base_b.tooltip_text = "Alternar cámara entre Base Central y Puestos Avanzados (B)"
	base_b.pressed.connect(func(): view.cycle_base_focus())
	bb.add_child(base_b)
	var eq := Button.new()
	eq.text = "E Equipo"
	eq.custom_minimum_size = Vector2(60, 46)
	eq.add_theme_font_size_override("font_size", 11)
	eq.pressed.connect(func(): _equip_panel.visible = not _equip_panel.visible)
	bb.add_child(eq)
	var hp := Button.new()
	hp.text = "H Ayuda"
	hp.custom_minimum_size = Vector2(60, 46)
	hp.add_theme_font_size_override("font_size", 11)
	hp.pressed.connect(func(): _help_panel.visible = not _help_panel.visible)
	bb.add_child(hp)

	_info_label = Label.new()
	_info_label.anchor_left = 0.0
	_info_label.anchor_right = 1.0
	_info_label.anchor_top = 1.0
	_info_label.anchor_bottom = 1.0
	_info_label.offset_top = -112.0
	_info_label.offset_bottom = -66.0
	_info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_info_label.add_theme_constant_override("outline_size", 5)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_info_label)

	_hint_label = Label.new()
	_hint_label.anchor_left = 1.0
	_hint_label.anchor_right = 1.0
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = -330.0
	_hint_label.offset_right = -10.0
	_hint_label.offset_top = -MINI - 92.0
	_hint_label.offset_bottom = -MINI - 30.0
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint_label.add_theme_font_size_override("font_size", 13)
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
	_mini_tip.offset_left = -MINI - 16.0
	_mini_tip.offset_right = -8.0
	_mini_tip.offset_top = -MINI - 28.0
	_mini_tip.offset_bottom = -MINI - 10.0
	_mini_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mini_tip.add_theme_font_size_override("font_size", 12)
	_mini_tip.add_theme_color_override("font_color", Color(0.95, 0.92, 0.65))
	_mini_tip.add_theme_color_override("font_outline_color", Color.BLACK)
	_mini_tip.add_theme_constant_override("outline_size", 5)
	_mini_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_mini_tip)

	# Minimapa
	_mini_img = Image.create(world.grid.width, world.grid.height, false, Image.FORMAT_RGBA8)
	_mini_tex = ImageTexture.create_from_image(_mini_img)
	_mini = Control.new()
	_mini.custom_minimum_size = Vector2(MINI, MINI)
	_mini.size = Vector2(MINI, MINI)
	_mini.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_mini.position = Vector2(-MINI - 8, -MINI - 8)
	_mini.size = Vector2(MINI, MINI)
	_mini.mouse_filter = Control.MOUSE_FILTER_STOP
	_mini.draw.connect(_draw_minimap)
	_mini.gui_input.connect(_on_mini_input)
	_mini.mouse_exited.connect(func(): _mini_tip.text = "")
	_root.add_child(_mini)

	# Panel completo de construcción (G / Tab)
	_build_panel = PanelContainer.new()
	_build_panel.add_theme_stylebox_override("panel", _panel_style(0.95))
	_build_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_build_panel.custom_minimum_size = Vector2(820, 480)
	_build_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_build_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_build_panel.visible = false
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 8)
	_build_panel.add_child(bvb)
	var bhdr := HBoxContainer.new()
	bvb.add_child(bhdr)
	var btitle := Label.new()
	btitle.text = "MENÚ DE CONSTRUCCIÓN (G / Tab) — 3 materiales y barra rápida 1-9"
	btitle.add_theme_font_size_override("font_size", 18)
	btitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhdr.add_child(btitle)
	var bclose := Button.new()
	bclose.text = "Cerrar"
	bclose.pressed.connect(func(): _build_panel.visible = false)
	bhdr.add_child(bclose)
	var btabs := HBoxContainer.new()
	btabs.add_theme_constant_override("separation", 6)
	bvb.add_child(btabs)
	for cat_pair in [["todas", "Todas"], ["bloques", "Bloques"], ["barricadas", "Barricadas"], ["puertas", "Puertas"], ["trampas", "Trampas"], ["defensas", "Defensas"], ["produccion", "Producción"]]:
		var cb := Button.new()
		cb.text = cat_pair[1]
		cb.pressed.connect(func():
			_build_cat = cat_pair[0]
			_refresh_build_catalog())
		btabs.add_child(cb)
	var bsc := ScrollContainer.new()
	bsc.custom_minimum_size = Vector2(800, 390)
	bsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bvb.add_child(bsc)
	_build_list = VBoxContainer.new()
	_build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_list.add_theme_constant_override("separation", 6)
	bsc.add_child(_build_list)
	_root.add_child(_build_panel)

	# Equipo
	_equip_panel = PanelContainer.new()
	_equip_panel.add_theme_stylebox_override("panel", _panel_style(0.94))
	_equip_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_equip_panel.custom_minimum_size = Vector2(460, 0)
	_equip_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_equip_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_equip_panel.visible = false
	_equip_box = VBoxContainer.new()
	_equip_panel.add_child(_equip_box)
	_root.add_child(_equip_panel)

	# Ayuda
	_help_panel = PanelContainer.new()
	_help_panel.add_theme_stylebox_override("panel", _panel_style(0.94))
	_help_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_help_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_help_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var hl := Label.new()
	hl.text = HELP_TEXT
	hl.add_theme_font_size_override("font_size", 14)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(760, 460)
	sc.add_child(hl)
	_help_panel.add_child(sc)
	_help_panel.visible = false
	_root.add_child(_help_panel)

	_menu_overlay = _make_overlay("PAUSA", [["Continuar", func(): resume_requested.emit()], ["Guardar partida", func(): save_requested.emit()], ["Guardar y volver al menú", func(): menu_requested.emit()]])
	_pause_label = _menu_overlay.get_meta("body")
	_defeat_overlay = _make_overlay("DERROTA", [["Reintentar", func(): restart_requested.emit()], ["Menú principal", func(): menu_requested.emit()]])
	_defeat_label = _defeat_overlay.get_meta("body")

func _top_center(l: Label, y: float) -> void:
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.offset_left = -300.0
	l.offset_right = 300.0
	l.offset_top = y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE

const HELP_TEXT := """CÓMO JUGAR

Objetivo: sobrevivir lo más posible. Cada tanto llega una oleada de zombies desde un sector anunciado a tu BASE (la tienda con fogata; cuadrado amarillo en el minimapa).
Si cae la base o mueren todos tus personajes, perdés.

Mouse
  Clic izquierdo: seleccionar un personaje (o arrastrar para varios)
  Doble clic en personaje: seleccionar a todos los visibles · Doble clic en retrato: centrar cámara
  Clic derecho: dar una orden según lo que hay bajo el cursor:
      suelo = mover · Shift+clic derecho = avanzar atacando (ataca zombies en el camino)
      zombie = atacar · caja/cuerpo = saquear · superviviente = reclutarlo (25 materiales)
      pieza dañada = reparar (gasta materiales) · torre de vigía = ocuparla (protege al operador)
      obra en curso = ayudar a construir · bandera azul = fundar puesto avanzado (sin zombies)
  Rueda: zoom · botón del medio o WASD/flechas: mover cámara · Q/R o Shift+botón del medio: rotar cámara 3D · 0: resetear ángulo

Construir (dentro del círculo celeste, estilo 7 Days to Die)
  G / Tab: abrir menú completo de piezas (bloques y barricadas de madera, hormigón y metal, puertas, trampas, defensas y producción)
  1-9: barra rápida (se actualiza con tus últimas piezas usadas o podés fijar cada slot desde el menú G)
  Clic izquierdo con pieza elegida: construir (con silueta 3D verde/roja); clic derecho o Esc cancela
  U: mejorar piezas en sitio (Madera -> Hormigón -> Metal, Pinchos -> Acero, Torre -> Atalaya, Torreta -> Pesada)
  X: demoler (devuelve 50% de materiales según vida, 100% si es obra sin terminar) · V: reparar piezas dañadas en cadena
  Las puertas las cruzan tus personajes, no los zombies. El alambre de púas ralentiza zombies.

Supervivencia
  Los materiales, la comida, el agua y la medicina salen de SAQUEAR los edificios del mapa
  (las cajas amarillas). Llevá el botín de vuelta a la base para depositarlo.
  Sin comida o agua tus personajes pierden vida. Huerto y pozo producen en la base.
  Cada personaje lleva su munición; en la base se recarga sola (mirá el stock en E Equipo).

Teclas
  Espacio: pausa activa (podés dar órdenes) · Esc: menú (guardar) · Ctrl+S: guardar · +/-: velocidad · M: sonido
  F1-F6: elegir personaje · Ctrl+A: todos · Ctrl+1-9: guardar grupo · Alt+1-9: llamarlo · C: curar al seleccionado (o '+' en retrato)
  K: mantener posición (guardia sin huir / bajar de torre) · B: alternar entre Base Central y Puestos (Home: Central)
  G/Tab: menú de piezas · U: mejorar · E: equipo · 0: resetear cámara 3D · H: esta ayuda

(H para cerrar)"""

func _make_overlay(title: String, buttons: Array) -> Control:
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _panel_style(0.97))
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(320, 0)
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
	var s: String = "%s%s\nVida %d · Costo %d materiales · Obra %ds" % [d["nombre"], (" [" + mat_txt + "]") if mat_txt != "" else "", d["vida"], d["costo"].get("materiales", 0), d.get("tiempo_construccion", 0)]
	if d.has("mejora_a"):
		s += "\nMejora a: %s (%d mat)" % [world.grid.defs[d["mejora_a"]]["nombre"], d.get("costo_mejora", {}).get("materiales", 0)]
	if d.get("requiere_operador", false):
		s += "\nRequiere un personaje en el puesto"
	if d.has("danio"):
		s += "\nDaño %d · Alcance %d" % [d["danio"], d["alcance"]]
	if d.has("danio_por_paso"):
		s += "\nDaño por zombie: %d (no bloquea)" % d["danio_por_paso"]
	if d.has("ralentiza"):
		s += "\nRalentiza zombies %d%%" % int(d["ralentiza"] * 100)
	if d.has("produce"):
		s += "\nProduce %s cada %ds" % [d["produce"].keys()[0], d["intervalo_produccion"]]
	return s

# ------------------------------------------------------------ eventos

func _on_alert(text: String, level: int) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(300, 0)
	l.add_theme_color_override("font_color", [Color(0.85, 0.9, 0.85), Color(1, 0.85, 0.35), Color(1, 0.4, 0.35)][level])
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_alerts.add_child(l)
	_alert_items.append({"label": l, "t": 7.0})
	while _alert_items.size() > 6:
		var old: Dictionary = _alert_items.pop_front()
		old["label"].queue_free()

func _stats_summary() -> String:
	var secs := int(world.game_time)
	return "Tiempo: %02d:%02d · Oleadas: %d · Abatidos: %d (%d por trampas)\nExplorado: %.1f%% · Puestos: %d · Puntaje: %d" % [
		secs / 60, secs % 60, world.wave_n, world.swarm.kills, world.swarm.trap_kills, world.explored_percent(), world.founded_count(), int(round(world.progress()))]

func _on_defeated(reason: String) -> void:
	_defeat_label.text = "%s\n\n%s" % [reason, _stats_summary()]
	_defeat_overlay.visible = true

# ------------------------------------------------------------ actualización

func _process(delta: float) -> void:
	if world == null:
		return
	var r: Dictionary = world.reserve
	_res_label.text = "Materiales %d    Comida %d    Agua %d    Medicina %d" % [r.get("materiales", 0), r.get("comida", 0), r.get("agua", 0), r.get("medicina", 0)]
	_res_label.add_theme_color_override("font_color", Color(1, 0.4, 0.35) if world.is_starving() else Color.WHITE)
	var cd := int(ceil(world.wave_countdown()))
	var warn := world.wave_countdown() <= world.warning_time()
	if warn:
		_wave_label.text = "¡¡ Oleada %d (%s) en %02d:%02d !!" % [world.wave_n + 1, world.wave_direction_name(), cd / 60, cd % 60]
	else:
		_wave_label.text = "Oleada %d en %02d:%02d" % [world.wave_n + 1, cd / 60, cd % 60]
	_wave_label.add_theme_color_override("font_color", Color(1, 0.4, 0.3) if warn else Color.WHITE)
	var secs := int(world.game_time)
	var spd_v: Variant = get_parent().get("speed") if get_parent() != null else null
	var spd := float(spd_v) if spd_v != null else 1.0
	var spd_txt := "%.1f" % spd if spd < 1.0 else "%d" % int(round(spd))
	_time_label.text = "Expl %d%%   Pts %d   Tiempo %02d:%02d   Furia %d   Vel x%s" % [
		int(world.explored_percent()), int(round(world.progress())), secs / 60, secs % 60, world.fury_level(), spd_txt]
	_pause_tag.visible = active_pause and not paused_menu
	_flash_label.text = view.current_flash()
	_menu_overlay.visible = paused_menu and not world.is_over
	if _menu_overlay.visible:
		_pause_label.text = _stats_summary()
	if _help_t > 0.0:
		_help_t -= delta
		if _flash_label.text == "":
			_flash_label.text = "Apretá H para ver cómo se juega"
	_hint_label.text = _hint()
	_update_portraits()
	_update_buttons()
	_update_info()
	_update_alerts(delta)
	_update_equipment()
	if world.fog_version != _mini_version:
		_update_mini_texture()
	_mini.queue_redraw()

## Sugerencia contextual de qué hacer ahora.
func _hint() -> String:
	var r: Dictionary = world.reserve
	if world.is_starving():
		return "Objetivo: ¡sin comida o agua! Saqueá supermercados o construí un huerto y un pozo (menú G)."
	if world.wave_countdown() <= world.warning_time():
		return "Objetivo: oleada inminente. Volvé a la base, reparás muros (V) y ocupá la torre."
	if r.get("materiales", 0) < 20:
		return "Objetivo: pocos materiales. Saqueá las cajas amarillas de las casas y talleres, y volvé a la base."
	if world.alive_chars().size() < 3 and world.recruits.any(func(x): return not x["taken"]):
		return "Objetivo: hay supervivientes en el mapa; reclutalos con clic derecho (25 materiales)."
	if world.founded_count() == 0 and world.explored_percent() > 6.0:
		return "Objetivo: fundá un puesto avanzado en una bandera azul (clic derecho, zona sin zombies)."
	return "Objetivo: reforzá la base con bloques (madera/hormigón/metal), trampas y torres (G/1-9)."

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
		if c.weapon != "":
			wname = c.weapon
			var def: Dictionary = world.items[c.weapon]["def"]
			if def.has("municion"):
				ammo_txt = "  (%d)" % c.ammo.get(def["municion"], 0)
		var order: String = {"idle": "", "hold": "en guardia", "move": "moviéndose", "attack_move": "avanzando", "attack": "atacando", "loot": "saqueando", "build": "construyendo",
			"upgrade": "mejorando", "repair": "reparando", "operate": "en el puesto", "recruit": "reclutando", "found": "fundando"}.get(c.order["type"], "")
		p["name"].text = "F%d %s%s" % [i + 1, c.char_name, "  (muerto)" if not c.alive else ""]
		p["info"].text = "%s%s%s" % [wname, ammo_txt, ("  · " + order) if order != "" else ""]
		p["bar"].max_value = c.max_hp
		p["bar"].value = c.hp
		var hb: Button = p["heal"]
		hb.visible = c.alive and c.hp < c.max_hp - 0.5
		hb.disabled = world.reserve.get("medicina", 0) < 1
		p["box"].modulate = Color(1, 1, 1, 1.0 if c.alive else 0.4)
		var sel := view.selected.has(i)
		var sb := _panel_style(0.85)
		if sel:
			sb.border_color = Color(0.4, 1.0, 0.5)
			sb.set_border_width_all(2)
		p["box"].add_theme_stylebox_override("panel", sb)

func _add_portrait(i: int) -> void:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(240, 0)
	box.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and world.chars[i].alive:
			if e.double_click:
				view.center_on(world.chars[i].pos)
			elif e.shift_pressed:
				view.toggle_select(i)
			else:
				view.select_only(i))
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(vb)
	var hdr := HBoxContainer.new()
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hdr)
	var name_l := Label.new()
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.add_theme_color_override("font_color", WorldView.CHAR_COLORS[i % 6])
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(name_l)
	var heal_b := Button.new()
	heal_b.text = "+ Med"
	heal_b.custom_minimum_size = Vector2(52, 20)
	heal_b.add_theme_font_size_override("font_size", 11)
	heal_b.tooltip_text = "Curar con medicina (+50 HP)"
	heal_b.pressed.connect(func(): view._report(world.cmd_heal(i)))
	hdr.add_child(heal_b)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.3, 0.85, 0.3)
	bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.25, 0.05, 0.05)
	bar.add_theme_stylebox_override("background", back)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bar)
	var info := Label.new()
	info.add_theme_font_size_override("font_size", 12)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(info)
	_portraits.add_child(box)
	_portrait_nodes.append({"box": box, "name": name_l, "heal": heal_b, "bar": bar, "info": info})

func _short_piece_name(d: Dictionary) -> String:
	var n: String = d["nombre"]
	n = n.replace("Torreta automatica", "Torreta").replace("Torreta pesada", "Torr. pes.").replace("Atalaya de hormigon", "Atalaya").replace("Barricada de ", "Barr. ").replace("Muro de ", "Muro ").replace("Puerta de ", "Puerta ").replace("Pinchos de ", "Pin. ")
	n = n.replace("hormigon", "horm.").replace("madera", "mad.").replace("Alambre de puas", "Alambre")
	return n

func _sync_hotbar() -> void:
	for slot in _hotbar_buttons.size():
		var b := _hotbar_buttons[slot]
		if slot >= view.hotbar.size():
			b.visible = false
			continue
		b.visible = true
		var pid := view.hotbar[slot]
		var d: Dictionary = world.grid.defs[pid]
		b.text = "%d %s\n%d mat · %ds" % [slot + 1, _short_piece_name(d), d["costo"].get("materiales", 0), d.get("tiempo_construccion", 0)]
		b.tooltip_text = _piece_tooltip(d)
	if _build_panel.visible:
		_refresh_build_catalog()

func _refresh_build_catalog() -> void:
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
		hb.add_theme_constant_override("separation", 8)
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
		var stats := "Vida %d · %d mat · Obra %ds" % [d["vida"], d["costo"].get("materiales", 0), d.get("tiempo_construccion", 0)]
		if d.has("mejora_a"):
			stats += "  ·  Mejora a %s (%d mat)" % [world.grid.defs[d["mejora_a"]]["nombre"], d.get("costo_mejora", {}).get("materiales", 0)]
		if d.has("danio"):
			stats += "  ·  Daño %d · Alcance %d" % [d["danio"], d["alcance"]]
		if d.has("danio_por_paso"):
			stats += "  ·  Daño %d" % d["danio_por_paso"]
		if d.has("ralentiza"):
			stats += " · Ralentiza %d%%" % int(d["ralentiza"] * 100)
		if d.has("produce"):
			stats += "  ·  Produce %s" % d["produce"].keys()[0]
		var info_l := Label.new()
		info_l.text = stats
		info_l.add_theme_font_size_override("font_size", 11)
		info_l.add_theme_color_override("font_color", Color(0.82, 0.84, 0.86))
		vbox.add_child(info_l)
		var pick := Button.new()
		pick.text = "Elegir"
		pick.custom_minimum_size = Vector2(68, 34)
		pick.pressed.connect(func():
			view.pick_catalog_piece(pid)
			_build_panel.visible = false)
		hb.add_child(pick)
		var lbl_s := Label.new()
		lbl_s.text = "Slot:"
		lbl_s.add_theme_font_size_override("font_size", 11)
		hb.add_child(lbl_s)
		for slot in 9:
			var sb := Button.new()
			sb.text = str(slot + 1)
			sb.custom_minimum_size = Vector2(24, 32)
			sb.add_theme_font_size_override("font_size", 11)
			sb.modulate = Color(0.45, 1.0, 0.55) if slot < view.hotbar.size() and view.hotbar[slot] == pid else Color.WHITE
			sb.pressed.connect(view.assign_hotbar_slot.bind(slot, pid))
			hb.add_child(sb)
		_build_list.add_child(row)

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

func _update_info() -> void:
	var sel := view.selected_chars()
	if sel.is_empty():
		_info_label.text = "Sin personaje seleccionado: clic izquierdo sobre uno, o F1-F%d" % world.chars.size()
		return
	var c := sel[0]
	var loot := []
	for k in c.loot:
		loot.append("%d %s" % [c.loot[k], k])
	for k in c.ammo:
		loot.append("%d %s" % [c.ammo[k], k])
	var txt := "%s · Vida %d/%d · Mochila %.1f/%d" % [c.char_name, c.hp, c.max_hp, world.carried_weight(c), world.capacity(c)]
	if sel.size() > 1:
		txt += "  (+%d seleccionados)" % (sel.size() - 1)
	if not loot.is_empty():
		txt += "\nLleva: " + ", ".join(loot)
	_info_label.text = txt

func _item_label(id: String) -> String:
	var it: Dictionary = world.items[id]
	var d: Dictionary = it["def"]
	match it["kind"]:
		"arma":
			return "%s (daño %d, alcance %.1f%s)" % [id, d["danio"], d["alcance"], ", usa " + d["municion"] if d.has("municion") else ""]
		"armadura":
			return "%s (-%d%% daño)" % [id, int(d["reduccion_danio"] * 100)]
	return "%s (+%d capacidad)" % [id, d["bonus_capacidad"]]

func _update_equipment() -> void:
	if not _equip_panel.visible:
		return
	var sel := view.selected_chars()
	var r := world.reserve
	var ammo_sig := "%d/%d/%d/%d" % [r.get("balas_pistola", 0), r.get("cartuchos", 0), r.get("balas_rifle", 0), r.get("flechas", 0)]
	var sig := "%s|%s|%s|%s" % [str(world.inventory), str(view.selected), ammo_sig, str(sel.map(func(c): return [c.weapon, c.armor, c.pack]))]
	if sig == _equip_sig:
		return
	_equip_sig = sig
	for ch in _equip_box.get_children():
		ch.queue_free()
	var t := Label.new()
	t.text = "EQUIPO Y MUNICIÓN (E para cerrar)"
	t.add_theme_font_size_override("font_size", 20)
	_equip_box.add_child(t)
	var al := Label.new()
	al.text = "Stock en base — Pistola: %d · Escopeta: %d · Rifle: %d · Flechas: %d" % [r.get("balas_pistola", 0), r.get("cartuchos", 0), r.get("balas_rifle", 0), r.get("flechas", 0)]
	al.add_theme_font_size_override("font_size", 12)
	al.add_theme_color_override("font_color", Color(0.85, 0.92, 0.65))
	_equip_box.add_child(al)
	for c in world.alive_chars():
		var l := Label.new()
		l.text = "%s — arma: %s · armadura: %s · mochila: %s\n   domina: %s" % [c.char_name, c.weapon if c.weapon != "" else "ninguna", c.armor if c.armor != "" else "ninguna", c.pack if c.pack != "" else "ninguna", ", ".join(c.dominated)]
		l.add_theme_font_size_override("font_size", 13)
		_equip_box.add_child(l)
	var h := Label.new()
	h.text = "\nInventario común (equipar en: %s)" % (sel[0].char_name if not sel.is_empty() else "— seleccioná un personaje —")
	_equip_box.add_child(h)
	if world.inventory.is_empty():
		var e := Label.new()
		e.text = "  vacío: saqueá armas y equipo"
		_equip_box.add_child(e)
	var seen := {}
	for id in world.inventory:
		if seen.has(id):
			continue
		seen[id] = true
		var b := Button.new()
		b.text = "Equipar " + _item_label(id)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = sel.is_empty()
		b.pressed.connect(func():
			var ss := view.selected_chars()
			if not ss.is_empty():
				var err := world.cmd_equip(ss[0].id, id)
				if err != "":
					view.flash("No domina ese tipo de arma" if err == "no_domina" else err))
		_equip_box.add_child(b)

# ------------------------------------------------------------ minimapa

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

func _draw_minimap() -> void:
	var s := MINI / float(world.grid.width)
	_mini.draw_texture_rect(_mini_tex, Rect2(Vector2.ZERO, Vector2(MINI, MINI)), false)
	var mapa: Dictionary = world.data["mapa"]
	for rv in mapa.get("rios", []):
		var rpts: Array = rv["puntos"]
		for k in rpts.size() - 1:
			var a := Vector2(rpts[k][0], rpts[k][1])
			var b := Vector2(rpts[k + 1][0], rpts[k + 1][1])
			if world.cell_explored(world.cell_of(a)) or world.cell_explored(world.cell_of(b)) or world.cell_explored(world.cell_of((a + b) * 0.5)):
				_mini.draw_line(a * s, b * s, Color(0.18, 0.42, 0.62, 0.85), maxf(2.0, float(rv.get("ancho", 4.0)) * s))
	for rd in mapa.get("carreteras", []):
		var pts: Array = rd["puntos"]
		var paved := str(rd.get("tipo", "tierra")) == "asfalto"
		var rcol := Color(0.36, 0.37, 0.4, 0.85) if paved else Color(0.45, 0.38, 0.27, 0.7)
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0], pts[k][1])
			var b := Vector2(pts[k + 1][0], pts[k + 1][1])
			if world.cell_explored(world.cell_of(a)) or world.cell_explored(world.cell_of(b)) or world.cell_explored(world.cell_of((a + b) * 0.5)):
				_mini.draw_line(a * s, b * s, rcol, 1.5 if paved else 1.0)
	for b in world.buildings:
		var r: Rect2i = b["rect"]
		if world.cell_explored(Vector2i(r.get_center())):
			_mini.draw_rect(Rect2(Vector2(r.position) * s, Vector2(r.size) * s), Color(0.55, 0.48, 0.36))
	for st in world.sites:
		if world.cell_explored(world.world_cell(st["pos"])):
			var sp: Vector2 = st["pos"] * s
			if st["founded"]:
				_mini.draw_rect(Rect2(sp - Vector2(2.5, 2.5), Vector2(5, 5)), Color(0.3, 0.7, 1.0))
			else:
				_mini.draw_circle(sp, 2.2, Color(0.45, 0.85, 1.0))
	for rc in world.recruits:
		if not rc["taken"] and world.cell_visible(world.cell_of(rc["pos"])):
			_mini.draw_circle(rc["pos"] * s, 2.2, Color(0.45, 1.0, 0.55))
	var sw := world.swarm
	for i in sw.count:
		if world.cell_visible(world.cell_of(sw.pos[i])):
			_mini.draw_rect(Rect2(sw.pos[i] * s - Vector2(1, 1), Vector2(2, 2)), Color(1, 0.3, 0.3))
	_mini.draw_rect(Rect2(world.central_pos() * s - Vector2(3, 3), Vector2(6, 6)), Color(1, 0.85, 0.2))
	if world.wave_countdown() <= world.warning_time():
		var wp: Vector2 = world.wave_origin_pos() * s
		var cp: Vector2 = world.central_pos() * s
		_mini.draw_line(wp, wp.lerp(cp, 0.35), Color(1.0, 0.25, 0.2, 0.9), 2.0)
		_mini.draw_circle(wp, 3.2, Color(1.0, 0.22, 0.2))
	for c in world.alive_chars():
		_mini.draw_circle(c.pos * s, 2.5, WorldView.CHAR_COLORS[c.id % 6])
	var vr := view.camera_view_rect()
	_mini.draw_rect(Rect2(vr.position * s, vr.size * s), Color(1, 1, 1, 0.8), false, 1.0)
	_mini.draw_rect(Rect2(Vector2.ZERO, Vector2(MINI, MINI)), Color(1, 1, 1, 0.5), false, 1.0)

func _mini_hover_label(tile_p: Vector2) -> String:
	if tile_p.distance_to(world.central_pos()) < 10.0:
		return "Base Central"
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
	if e is InputEventMouseMotion:
		_mini_tip.text = _mini_hover_label(e.position / MINI * world.grid.width)
	var down: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
		or (e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0)
	if down:
		view.center_on(e.position / MINI * world.grid.width)
