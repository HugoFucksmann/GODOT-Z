class_name Hud
extends CanvasLayer
## HUD: retratos, reservas, oleada, barra de construcción, minimapa, equipo, avisos y pantallas.
## Solo lee el estado del core y emite comandos a través de la vista.

signal resume_requested
signal menu_requested
signal restart_requested
signal save_requested

const MINI := 160.0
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
var _build_buttons := {}
var _demolish_btn: Button
var _alerts: VBoxContainer
var _alert_items: Array = []     # {label, t}
var _mini: Control
var _mini_tex: ImageTexture
var _mini_img: Image
var _mini_version := -1
var _equip_panel: PanelContainer
var _equip_box: VBoxContainer
var _equip_sig := ""
var _help_panel: PanelContainer
var _menu_overlay: Control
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

	# Barra de construcción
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
	var k := 1
	for pid in BUILD_ORDER:
		var d: Dictionary = world.grid.defs[pid]
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(74, 46)
		b.text = "%d %s\n%d mat · %ds" % [k, d["nombre"].replace("Torreta automatica", "Torreta"), d["costo"].get("materiales", 0), d.get("tiempo_construccion", 0)]
		b.add_theme_font_size_override("font_size", 11)
		b.tooltip_text = _piece_tooltip(d)
		b.pressed.connect(func(): view.set_build_piece(pid))
		bb.add_child(b)
		_build_buttons[pid] = b
		k += 1
	_demolish_btn = Button.new()
	_demolish_btn.toggle_mode = true
	_demolish_btn.text = "X Demoler"
	_demolish_btn.custom_minimum_size = Vector2(84, 46)
	_demolish_btn.add_theme_font_size_override("font_size", 11)
	_demolish_btn.pressed.connect(func(): view.set_demolish(not view.demolish))
	bb.add_child(_demolish_btn)
	var eq := Button.new()
	eq.text = "E Equipo"
	eq.custom_minimum_size = Vector2(70, 46)
	eq.add_theme_font_size_override("font_size", 11)
	eq.pressed.connect(func(): _equip_panel.visible = not _equip_panel.visible)
	bb.add_child(eq)
	var hp := Button.new()
	hp.text = "H Ayuda"
	hp.custom_minimum_size = Vector2(70, 46)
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
	_hint_label.offset_top = -MINI - 74.0
	_hint_label.offset_bottom = -MINI - 12.0
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color(0.8, 0.95, 1.0))
	_hint_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint_label.add_theme_constant_override("outline_size", 5)
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint_label)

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
	_root.add_child(_mini)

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

Objetivo: sobrevivir lo más posible. Cada tanto llega una oleada de zombies a tu BASE (el cuadrado amarillo).
Si cae la base o mueren todos tus personajes, perdés.

Mouse
  Clic izquierdo: seleccionar un personaje (o arrastrar para varios)
  Clic derecho: dar una orden según lo que hay bajo el cursor:
      suelo = mover · zombie = atacar · caja/cuerpo = saquear
      superviviente = reclutarlo (25 materiales)
      pieza dañada = reparar (gasta materiales) · torre de vigía = ocuparla
      obra en curso = ayudar a construir
      bandera azul = fundar un puesto avanzado (hay que limpiar la zona de zombies)
  Rueda: zoom · botón del medio o WASD/flechas: mover la cámara

Construir (dentro del círculo celeste)
  1-9: elegir pieza y clic izquierdo para colocarla (clic derecho o Esc cancela)
  Las piezas con tiempo necesitan un personaje seleccionado que trabaje en la obra.
  X: demoler · Las puertas las cruzan tus personajes, no los zombies.

Supervivencia
  Los materiales, la comida, el agua y la medicina salen de SAQUEAR los edificios del mapa
  (las cajas amarillas). Llevá el botín de vuelta a la base para depositarlo.
  Sin comida o agua tus personajes pierden vida. Huerto y pozo producen en la base.
  Cada personaje lleva su munición; en la base se recarga sola.

Teclas
  Espacio: pausa activa (podés dar órdenes) · Esc: menú (guardar) · Ctrl+S: guardar · +/-: velocidad · M: sonido
  F1-F6: elegir personaje · Ctrl+A: todos · Ctrl+1-9: guardar grupo · Alt+1-9: llamarlo · C: curar al seleccionado (medicina)
  E: equipo · B: centrar en la base · H: esta ayuda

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
	var s: String = "%s\nVida %d · Costo %d materiales · Obra %ds" % [d["nombre"], d["vida"], d["costo"].get("materiales", 0), d.get("tiempo_construccion", 0)]
	if d.get("requiere_operador", false):
		s += "\nRequiere un personaje en el puesto"
	if d.has("danio"):
		s += "\nDaño %d · Alcance %d" % [d["danio"], d["alcance"]]
	if d.has("danio_por_paso"):
		s += "\nDaño por zombie que pasa: %d (no bloquea)" % d["danio_por_paso"]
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

func _on_defeated(reason: String) -> void:
	var secs := int(world.game_time)
	_defeat_label.text = "%s\n\nSobreviviste %02d:%02d\nOleadas: %d · Zombies abatidos: %d" % [reason, secs / 60, secs % 60, world.wave_n, world.swarm.kills]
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
	_wave_label.text = "%sOleada %d en %02d:%02d" % ["¡¡ " if warn else "", world.wave_n + 1, cd / 60, cd % 60] + (" !!" if warn else "")
	_wave_label.add_theme_color_override("font_color", Color(1, 0.4, 0.3) if warn else Color.WHITE)
	var secs := int(world.game_time)
	_time_label.text = "Tiempo %02d:%02d   Furia %d" % [secs / 60, secs % 60, world.fury_level()]
	_pause_tag.visible = active_pause and not paused_menu
	_flash_label.text = view.current_flash()
	_menu_overlay.visible = paused_menu and not world.is_over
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
		return "Objetivo: ¡sin comida o agua! Saqueá supermercados o construí un huerto (8) y un pozo (9)."
	if world.wave_countdown() <= world.warning_time():
		return "Objetivo: oleada inminente. Volvé a la base, reparás muros (clic derecho) y ocupá la torre."
	if r.get("materiales", 0) < 20:
		return "Objetivo: pocos materiales. Saqueá las cajas amarillas de las casas y talleres, y volvé a la base."
	if world.alive_chars().size() < 3 and world.recruits.any(func(x): return not x["taken"]):
		return "Objetivo: hay supervivientes en el mapa; reclutalos con clic derecho (25 materiales)."
	if world.founded_count() == 0 and world.explored_percent() > 6.0:
		return "Objetivo: fundá un puesto avanzado en una bandera azul (clic derecho, zona sin zombies)."
	return "Objetivo: reforzá la base con muros, trampas y torres, y seguí explorando."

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
		var order: String = {"idle": "", "move": "moviéndose", "attack": "atacando", "loot": "saqueando", "build": "construyendo",
			"repair": "reparando", "operate": "en el puesto", "recruit": "reclutando"}.get(c.order["type"], "")
		p["name"].text = "F%d %s%s" % [i + 1, c.char_name, "  (muerto)" if not c.alive else ""]
		p["info"].text = "%s%s%s" % [wname, ammo_txt, ("  · " + order) if order != "" else ""]
		p["bar"].max_value = c.max_hp
		p["bar"].value = c.hp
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
	var name_l := Label.new()
	name_l.add_theme_color_override("font_color", WorldView.CHAR_COLORS[i % 6])
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(name_l)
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
	_portrait_nodes.append({"box": box, "name": name_l, "bar": bar, "info": info})

func _update_buttons() -> void:
	for pid in _build_buttons:
		var b: Button = _build_buttons[pid]
		b.set_pressed_no_signal(view.build_piece == pid)
		b.modulate = Color.WHITE if world.can_afford(world.cost_of(pid)) else Color(1, 0.5, 0.5)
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
	var sig := "%s|%s|%s" % [str(world.inventory), str(view.selected), str(sel.map(func(c): return [c.weapon, c.armor, c.pack]))]
	if sig == _equip_sig:
		return
	_equip_sig = sig
	for ch in _equip_box.get_children():
		ch.queue_free()
	var t := Label.new()
	t.text = "EQUIPO (E para cerrar)"
	t.add_theme_font_size_override("font_size", 20)
	_equip_box.add_child(t)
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
	for b in world.buildings:
		var r: Rect2i = b["rect"]
		if world.cell_explored(Vector2i(r.get_center())):
			_mini.draw_rect(Rect2(Vector2(r.position) * s, Vector2(r.size) * s), Color(0.5, 0.45, 0.35))
	var sw := world.swarm
	for i in sw.count:
		if world.cell_visible(world.cell_of(sw.pos[i])):
			_mini.draw_rect(Rect2(sw.pos[i] * s - Vector2(1, 1), Vector2(2, 2)), Color(1, 0.3, 0.3))
	_mini.draw_rect(Rect2(world.central_pos() * s - Vector2(3, 3), Vector2(6, 6)), Color(1, 0.85, 0.2))
	for c in world.alive_chars():
		_mini.draw_circle(c.pos * s, 2.5, WorldView.CHAR_COLORS[c.id % 6])
	var vr := view.camera_view_rect()
	_mini.draw_rect(Rect2(vr.position * s, vr.size * s), Color(1, 1, 1, 0.8), false, 1.0)
	_mini.draw_rect(Rect2(Vector2.ZERO, Vector2(MINI, MINI)), Color(1, 1, 1, 0.5), false, 1.0)

func _on_mini_input(e: InputEvent) -> void:
	var down: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
		or (e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0)
	if down:
		view.center_on(e.position / MINI * world.grid.width)
