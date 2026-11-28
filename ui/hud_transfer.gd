class_name HudTransfer
extends RefCounted
## Panel de intercambio lado a lado entre personajes en el campo (equipo, munición y carga).


static func _alive_ids(h) -> Array[int]:
	var out: Array[int] = []
	for c in h.world.alive_chars():
		out.append(c.id)
	return out


static func ensure_pair(h) -> Array[Character]:
	var alive: Array = h.world.alive_chars()
	if alive.size() < 2:
		h._transfer_left_id = alive[0].id if alive.size() == 1 else -1
		h._transfer_right_id = -1
		return []
	var alive_map := {}
	for c in alive:
		alive_map[c.id] = c
	if not alive_map.has(h._transfer_left_id):
		var ac: Character = h.view.active_controlled()
		h._transfer_left_id = ac.id if (ac != null and alive_map.has(ac.id)) else alive[0].id
	var lc: Character = alive_map[h._transfer_left_id]
	if not alive_map.has(h._transfer_right_id) or h._transfer_right_id == lc.id:
		var best_c: Character = null
		var best_d := INF
		for c in alive:
			if c.id == lc.id:
				continue
			var d := lc.pos.distance_to(c.pos)
			if d < best_d:
				best_d = d
				best_c = c
		h._transfer_right_id = best_c.id
	var rc: Character = alive_map[h._transfer_right_id]
	return [lc, rc]


static func _char_sig(c: Character) -> String:
	return "%d:%.0f:%s:%s:%s:%s:%s" % [c.id, c.hp, c.weapon, c.armor, c.pack, str(c.ammo), str(c.loot)]


static func update(h) -> void:
	if h._transfer_panel == null or not h._transfer_panel.visible:
		return
	var pair := ensure_pair(h)
	var alive: Array = h.world.alive_chars()
	if pair.size() < 2:
		var empty_sig := "empty:%d" % alive.size()
		if empty_sig == h._transfer_sig:
			return
		h._transfer_sig = empty_sig
		for ch in h._transfer_box.get_children():
			ch.queue_free()
		_build_header(h, null, null, 0.0, false)
		var msg := Label.new()
		msg.text = "Necesitás al menos 2 personajes vivos para intercambiar equipamiento y carga."
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg.add_theme_color_override("font_color", Color(0.85, 0.88, 0.9))
		h._transfer_box.add_child(msg)
		return

	var lc: Character = pair[0]
	var rc: Character = pair[1]
	var dist := lc.pos.distance_to(rc.pos)
	var in_range := dist <= World.TRANSFER_DIST
	var dist_step := int(round(dist * 2.0))
	var sig := "%s|%s|%s|%d|%s" % [_alive_ids(h), _char_sig(lc), _char_sig(rc), dist_step, str(in_range)]
	if sig == h._transfer_sig:
		return
	h._transfer_sig = sig

	var prev_l: int = h._transfer_scroll_l.scroll_vertical if h._transfer_scroll_l != null else 0
	var prev_r: int = h._transfer_scroll_r.scroll_vertical if h._transfer_scroll_r != null else 0
	for ch in h._transfer_box.get_children():
		ch.queue_free()

	_build_header(h, lc, rc, dist, in_range)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h._transfer_box.add_child(cols)

	h._transfer_scroll_l = _build_char_column(h, cols, lc, rc, true, in_range)
	h._transfer_scroll_r = _build_char_column(h, cols, rc, lc, false, in_range)
	if h._transfer_scroll_l != null:
		h._transfer_scroll_l.set_deferred("scroll_vertical", prev_l)
	if h._transfer_scroll_r != null:
		h._transfer_scroll_r.set_deferred("scroll_vertical", prev_r)


static func _build_header(h, lc: Character, rc: Character, dist: float, in_range: bool) -> void:
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	h._transfer_box.add_child(hdr)

	var title := Label.new()
	title.text = "INTERCAMBIO ENTRE PERSONAJES"
	title.add_theme_font_size_override("font_size", 17)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	if lc != null and rc != null:
		var dist_lbl := Label.new()
		if in_range:
			dist_lbl.text = "En alcance (%.1f / %.0f tiles)" % [dist, World.TRANSFER_DIST]
			dist_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.58))
		else:
			dist_lbl.text = "Muy lejos (%.1f > %.0f tiles)" % [dist, World.TRANSFER_DIST]
			dist_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.32))
		dist_lbl.add_theme_font_size_override("font_size", 12)
		hdr.add_child(dist_lbl)

		if not in_range:
			var move_b := Button.new()
			move_b.text = "Acercar a %s" % rc.char_name
			move_b.focus_mode = Control.FOCUS_NONE
			move_b.add_theme_font_size_override("font_size", 11)
			var dest := lc.pos + Vector2(1.1, 0.0)
			var r_id := rc.id
			move_b.pressed.connect(func():
				h.world.cmd_move([r_id], dest)
				h.view.flash("%s se acerca a %s" % [rc.char_name, lc.char_name]))
			hdr.add_child(move_b)

		var swap_b := Button.new()
		swap_b.text = "⇄ Invertir lados"
		swap_b.focus_mode = Control.FOCUS_NONE
		swap_b.add_theme_font_size_override("font_size", 11)
		swap_b.pressed.connect(func():
			var tmp: int = h._transfer_left_id
			h._transfer_left_id = h._transfer_right_id
			h._transfer_right_id = tmp
			h._transfer_sig = "")
		hdr.add_child(swap_b)

	var cls := Button.new()
	cls.text = "Cerrar"
	cls.focus_mode = Control.FOCUS_NONE
	cls.pressed.connect(func():
		h._transfer_panel.visible = false
		h._release_focus())
	hdr.add_child(cls)


static func _build_char_column(h, parent: HBoxContainer, ch: Character, other: Character, is_left: bool, in_range: bool) -> ScrollContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ccol: Color = WorldView.CHAR_COLORS[ch.id % 6]
	card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.085, 0.105, 0.125, 0.95), Color(ccol.r, ccol.g, ccol.b, 0.72), 6, 8, 1))
	parent.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	# Selector de personaje de esta columna
	var sel_row := HFlowContainer.new()
	sel_row.add_theme_constant_override("h_separation", 4)
	sel_row.add_theme_constant_override("v_separation", 4)
	vb.add_child(sel_row)
	for candidate in h.world.alive_chars():
		var cand_id: int = candidate.id
		var sb := Button.new()
		sb.text = "F%d %s" % [cand_id + 1, candidate.char_name]
		sb.focus_mode = Control.FOCUS_NONE
		sb.add_theme_font_size_override("font_size", 10)
		var is_cur := (cand_id == ch.id)
		sb.disabled = is_cur
		sb.modulate = WorldView.CHAR_COLORS[cand_id % 6].lightened(0.25) if is_cur else Color(0.84, 0.88, 0.90)
		sb.pressed.connect(func():
			if is_left:
				if cand_id == h._transfer_right_id:
					h._transfer_right_id = h._transfer_left_id
				h._transfer_left_id = cand_id
			else:
				if cand_id == h._transfer_left_id:
					h._transfer_left_id = h._transfer_right_id
				h._transfer_right_id = cand_id
			h._transfer_sig = "")
		sel_row.add_child(sb)

	# Cabecera del personaje
	var cap: float = h.world.capacity(ch)
	var cw: float = h.world.carried_weight(ch)
	var enc_tag := " [CARGADO]" if h.world.is_encumbered(ch) else ""
	var stats_l := Label.new()
	stats_l.text = "%s · Vida %d/%d · Mochila %.1f/%.0f%s\nDomina: %s" % [
		ch.char_name, int(ceil(ch.hp)), int(round(ch.max_hp)), cw, cap, enc_tag, ", ".join(ch.dominated)]
	stats_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_l.add_theme_font_size_override("font_size", 11)
	stats_l.add_theme_color_override("font_color", ccol.lightened(0.25))
	vb.add_child(stats_l)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(360, 320)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 5)
	scroll.add_child(body)

	var dir_lbl := "Pasar →" if is_left else "← Pasar"

	# Equipo equipado
	var eq_hdr := Label.new()
	eq_hdr.text = "EQUIPO (intercambia ranura)"
	eq_hdr.add_theme_font_size_override("font_size", 11)
	eq_hdr.add_theme_color_override("font_color", Color(0.75, 0.88, 0.96))
	body.add_child(eq_hdr)

	for spair in [["Arma", "arma", ch.weapon], ["Armadura", "armadura", ch.armor], ["Mochila", "mochila", ch.pack]]:
		var s_title: String = spair[0]
		var s_key: String = spair[1]
		var item_id: String = spair[2]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var lbl := Label.new()
		var item_name := str(h.world.items[item_id]["def"].get("nombre", item_id)) if (item_id != "" and h.world.items.has(item_id)) else "—"
		lbl.text = "%s: %s" % [s_title, item_name]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.add_theme_font_size_override("font_size", 11)
		if item_id != "" and h.world.items.has(item_id):
			lbl.tooltip_text = HudPanels.item_label(h, item_id)
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = dir_lbl
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(72, 24)
		btn.add_theme_font_size_override("font_size", 10)
		btn.disabled = (item_id == "" or not in_range)
		if item_id != "" and s_key == "arma" and h.world.items.has(item_id):
			var wtype := str(h.world.items[item_id]["def"].get("tipo", ""))
			if not other.dominated.has(wtype):
				btn.tooltip_text = "%s no domina armas de tipo %s" % [other.char_name, wtype]
		var from_id := ch.id
		var to_id := other.id
		btn.pressed.connect(func():
			h.view._report(h.world.cmd_transfer_gear(from_id, to_id, s_key))
			h._transfer_sig = "")
		row.add_child(btn)
		body.add_child(row)

	# Munición
	var ammo_hdr := Label.new()
	ammo_hdr.text = "\nMUNICIÓN"
	ammo_hdr.add_theme_font_size_override("font_size", 11)
	ammo_hdr.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	body.add_child(ammo_hdr)
	if ch.ammo.is_empty():
		var empty_a := Label.new()
		empty_a.text = "  sin munición"
		empty_a.add_theme_font_size_override("font_size", 11)
		empty_a.add_theme_color_override("font_color", Color(0.55, 0.6, 0.65))
		body.add_child(empty_a)
	else:
		var akeys := ch.ammo.keys()
		akeys.sort()
		for ak_v in akeys:
			var ak := str(ak_v)
			var qty := int(ch.ammo[ak_v])
			_add_cargo_row(h, body, ch.id, other.id, ak, qty, is_left, in_range)

	# Carga / Botín
	var loot_hdr := Label.new()
	loot_hdr.text = "\nBOTÍN Y RECURSOS"
	loot_hdr.add_theme_font_size_override("font_size", 11)
	loot_hdr.add_theme_color_override("font_color", Color(0.68, 0.92, 0.65))
	body.add_child(loot_hdr)
	if ch.loot.is_empty():
		var empty_l := Label.new()
		empty_l.text = "  mochila sin recursos"
		empty_l.add_theme_font_size_override("font_size", 11)
		empty_l.add_theme_color_override("font_color", Color(0.55, 0.6, 0.65))
		body.add_child(empty_l)
	else:
		var lkeys := ch.loot.keys()
		lkeys.sort()
		for lk_v in lkeys:
			var lk := str(lk_v)
			var qty := int(ch.loot[lk_v])
			_add_cargo_row(h, body, ch.id, other.id, lk, qty, is_left, in_range)

	return scroll


static func _add_cargo_row(h, body: VBoxContainer, from_id: int, to_id: int, key: String, qty: int, is_left: bool, in_range: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var lbl := Label.new()
	lbl.text = "%s: %d" % [key.replace("_", " ").capitalize(), qty]
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.clip_text = true
	lbl.add_theme_font_size_override("font_size", 11)
	row.add_child(lbl)
	var arrow := "→" if is_left else "←"
	for step in [1, 5, -1]:
		if step == 5 and qty <= 1:
			continue
		var amt: int = qty if step < 0 else mini(step, qty)
		var b := Button.new()
		b.text = "%s%s" % [arrow, "Todo" if step < 0 else str(amt)]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(36 if step > 0 else 44, 22)
		b.add_theme_font_size_override("font_size", 10)
		b.disabled = not in_range
		b.pressed.connect(func():
			h.view._report(h.world.cmd_transfer_cargo(from_id, to_id, key, amt))
			h._transfer_sig = "")
		row.add_child(b)
	body.add_child(row)
