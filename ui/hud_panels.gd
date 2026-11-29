class_name HudPanels
extends RefCounted
## Paneles modales del HUD: ventana unificada de equipo/mochila/intercambio/munición, comunidades IA, ranuras y guía.


static func item_label(h, id: String) -> String:
	var it: Dictionary = h.world.items[id]
	var d: Dictionary = it["def"]
	var label := str(d.get("nombre", id))
	var tier := int(d.get("tier", 1))
	match it["kind"]:
		"arma":
			var noise := float(d.get("ruido", 0.0 if d.get("tipo", "") == "arco" else (2.5 if not d.has("municion") else 14.0)))
			var noise_txt := "Sigilo" if noise <= 4.0 else ("Ruido %d" % int(round(noise)))
			var extra := " · x%d perd." % int(d["perdigones"]) if int(d.get("perdigones", 1)) > 1 else ""
			var ammo_txt := (", usa " + str(d["municion"]).replace("_", " ")) if d.has("municion") else " (mele)"
			return "%s [T%d] · Daño %d · Alc %.1f · Cad %.1f · %s%s%s" % [label, tier, d["danio"], d["alcance"], d["cadencia"], noise_txt, extra, ammo_txt]
		"armadura":
			return "%s [T%d] · -%d%% daño" % [label, tier, int(d["reduccion_danio"] * 100)]
	return "%s [T%d] · +%d capacidad" % [label, tier, d["bonus_capacidad"]]


static func _item_short_stats(it: Dictionary) -> String:
	var d: Dictionary = it["def"]
	match it["kind"]:
		"arma":
			var extra := " x%d" % int(d["perdigones"]) if int(d.get("perdigones", 1)) > 1 else ""
			var ammo := "mele" if not d.has("municion") else str(d["municion"]).replace("balas_", "")
			return "%d%s dmg · %.1fr · %s" % [int(d["danio"]), extra, float(d["alcance"]), ammo]
		"armadura":
			return "-%d%% daño" % int(round(float(d["reduccion_danio"]) * 100.0))
	return "+%d capacidad" % int(d["bonus_capacidad"])


static func _tier_color(tier: int) -> Color:
	if tier >= 3:
		return Color(0.98, 0.82, 0.36)
	if tier == 2:
		return Color(0.45, 0.84, 0.98)
	return Color(0.78, 0.84, 0.88)


static func _cost_chips(parent: Control, cost: Dictionary, icon_sz: int = 14) -> void:
	for k in cost:
		var v := int(cost[k])
		if v <= 0:
			continue
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 3)
		var ic := TextureRect.new()
		ic.texture = GameIcons.res_icon(str(k), icon_sz)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		hb.add_child(ic)
		var l := Label.new()
		l.text = "%d" % v
		l.add_theme_font_size_override("font_size", 11)
		hb.add_child(l)
		parent.add_child(hb)


static func update_equipment(h) -> void:
	if h._equip_panel == null or not h._equip_panel.visible:
		return
	var tab: int = h._equip_tab
	if h._equip_tab_btns.size() == 3:
		for ti in 3:
			var tb: Button = h._equip_tab_btns[ti]
			GameTheme.style_tab(tb, ti == tab)
	if h._equip_scroll != null:
		h._equip_scroll.visible = (tab == 0)
	if h._transfer_box != null:
		h._transfer_box.visible = (tab == 1)
	if h._craft_scroll != null:
		h._craft_scroll.visible = (tab == 2)

	if tab == 1:
		return

	var r: Dictionary = h.world.reserve
	var bench: bool = h.world.has_ammo_bench()
	if tab == 2:
		var craft_sig := "%d/%d/%d/%d/%d/%d/%d/%s" % [
			r.get("madera", 0), r.get("piedra", 0), r.get("metal", 0),
			r.get("balas_pistola", 0), r.get("cartuchos", 0), r.get("balas_rifle", 0), r.get("flechas", 0), str(bench)
		]
		if craft_sig == h._craft_sig:
			return
		h._craft_sig = craft_sig
		_rebuild_craft_tab(h, r, bench)
		return

	# Tab 0: Equipo y Mochila
	var target_c: Character = null
	for c in h.world.alive_chars():
		if c.id == h._equip_target_id:
			target_c = c
			break
	if target_c == null:
		target_c = h.view.active_controlled()
		if target_c == null:
			var sel: Array[Character] = h.view.selected_chars()
			if not sel.is_empty():
				target_c = sel[0]
		if target_c == null and not h.world.alive_chars().is_empty():
			target_c = h.world.alive_chars()[0]
		if target_c != null:
			h._equip_target_id = target_c.id

	var target_id := target_c.id if target_c != null else -1
	var sel_inv := str(target_c.loot) + str(target_c.ammo) if target_c != null else ""
	var char_states := str(h.world.alive_chars().map(func(c): return [c.id, int(ceil(c.hp)), c.weapon, c.armor, c.pack]))
	var sig := "%s|%d|%s|%s|%s" % [str(h.world.inventory), target_id, h._equip_filter, sel_inv, char_states]
	if sig == h._equip_sig:
		return
	h._equip_sig = sig
	var prev_scroll: int = h._equip_scroll.scroll_vertical if h._equip_scroll != null else 0
	_rebuild_equip_tab(h, target_c, target_id)
	if h._equip_scroll != null:
		h._equip_scroll.set_deferred("scroll_vertical", prev_scroll)


static func _rebuild_equip_tab(h, target_c: Character, target_id: int) -> void:
	for ch in h._equip_box.get_children():
		ch.queue_free()

	# Selector de superviviente en la parte superior
	var char_bar := HFlowContainer.new()
	char_bar.add_theme_constant_override("h_separation", 6)
	char_bar.add_theme_constant_override("v_separation", 4)
	h._equip_box.add_child(char_bar)
	for c in h.world.alive_chars():
		var cid: int = c.id
		var active: bool = (cid == target_id)
		var ccol: Color = WorldView.CHAR_COLORS[cid % 6]
		var cb := Button.new()
		var hp_pct := int(round(100.0 * c.hp / maxf(c.max_hp, 1.0)))
		cb.text = "F%d %s · %d%%" % [cid + 1, c.char_name, hp_pct]
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 11)
		GameTheme.style_tab(cb, active)
		if active:
			cb.add_theme_color_override("font_color", ccol.lightened(0.3))
		cb.pressed.connect(func():
			h._equip_target_id = cid
			h._equip_sig = "")
		char_bar.add_child(cb)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h._equip_box.add_child(cols)

	# Columna izquierda: Equipo puesto + Mochila del PJ
	var left_card := PanelContainer.new()
	left_card.custom_minimum_size = Vector2(335, 0)
	left_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tcol: Color = WorldView.CHAR_COLORS[target_id % 6] if target_id >= 0 else Color(0.35, 0.45, 0.5)
	left_card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.075, 0.095, 0.115, 0.94), Color(tcol.r, tcol.g, tcol.b, 0.65), 6, 10, 1))
	cols.add_child(left_card)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	left_card.add_child(lvb)

	if target_c == null:
		var empty_c := Label.new()
		empty_c.text = "Sin supervivientes vivos."
		lvb.add_child(empty_c)
	else:
		var sc: Character = target_c
		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 8)
		lvb.add_child(hdr)
		var nl := Label.new()
		nl.text = "F%d %s" % [sc.id + 1, sc.char_name]
		nl.add_theme_font_size_override("font_size", 15)
		nl.add_theme_color_override("font_color", tcol.lightened(0.25))
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_child(nl)
		var def_l := Label.new()
		def_l.text = "Def %d · %s" % [sc.manejo_defensas, ", ".join(sc.dominated)]
		def_l.add_theme_font_size_override("font_size", 10)
		def_l.add_theme_color_override("font_color", Color(0.68, 0.76, 0.82))
		hdr.add_child(def_l)

		# Barra de carga de mochila
		var cw: float = h.world.carried_weight(sc)
		var cap: float = maxf(h.world.capacity(sc), 1.0)
		var enc: bool = h.world.is_encumbered(sc)
		var wrow := HBoxContainer.new()
		wrow.add_theme_constant_override("separation", 6)
		lvb.add_child(wrow)
		var wic := TextureRect.new()
		wic.texture = GameIcons.get_icon("backpack", Color(1.0, 0.45, 0.35) if enc else Color(0.75, 0.86, 0.94), 16)
		wic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		wrow.add_child(wic)
		var wbar := ProgressBar.new()
		wbar.max_value = cap
		wbar.value = minf(cw, cap)
		wbar.show_percentage = false
		wbar.custom_minimum_size = Vector2(0, 8)
		wbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wbar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var wfill := StyleBoxFlat.new()
		wfill.bg_color = Color(0.96, 0.36, 0.28) if enc else Color(0.36, 0.78, 0.56)
		wfill.set_corner_radius_all(3)
		wbar.add_theme_stylebox_override("fill", wfill)
		wrow.add_child(wbar)
		var wtxt := Label.new()
		wtxt.text = "%.1f/%.0f" % [cw, cap]
		wtxt.add_theme_font_size_override("font_size", 11)
		wtxt.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if enc else Color(0.86, 0.90, 0.94))
		wrow.add_child(wtxt)

		# 3 Ranuras de equipo
		for spair in [["Arma", "arma", sc.weapon], ["Armadura", "armadura", sc.armor], ["Mochila", "mochila", sc.pack]]:
			var s_title: String = spair[0]
			var s_key: String = spair[1]
			var sl_v: String = spair[2]
			var slot_card := PanelContainer.new()
			var has_item: bool = (sl_v != "" and h.world.items.has(sl_v))
			slot_card.add_theme_stylebox_override("panel", GameTheme.panel_box(
				Color(0.10, 0.13, 0.16, 0.95) if has_item else Color(0.065, 0.08, 0.10, 0.8),
				Color(0.28, 0.40, 0.46, 0.9) if has_item else Color(0.16, 0.21, 0.25, 0.65), 6, 6, 1))
			lvb.add_child(slot_card)

			var shb := HBoxContainer.new()
			shb.add_theme_constant_override("separation", 8)
			slot_card.add_child(shb)

			var sic := TextureRect.new()
			if has_item:
				var it: Dictionary = h.world.items[sl_v]
				sic.texture = GameIcons.item_icon(str(it["kind"]), it["def"], 24)
			else:
				var fk := "arma_pistola" if s_key == "arma" else ("armadura" if s_key == "armadura" else "mochila")
				sic.texture = GameIcons.get_icon(fk, Color(0.32, 0.38, 0.44), 24)
			sic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			shb.add_child(sic)

			var svb := VBoxContainer.new()
			svb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			svb.add_theme_constant_override("separation", 1)
			shb.add_child(svb)

			var n_lbl := Label.new()
			n_lbl.text = str(h.world.items[sl_v]["def"].get("nombre", sl_v)) if has_item else ("Sin " + s_title.to_lower())
			n_lbl.add_theme_font_size_override("font_size", 12)
			if not has_item:
				n_lbl.add_theme_color_override("font_color", Color(0.48, 0.54, 0.60))
			svb.add_child(n_lbl)

			if has_item:
				var st_lbl := Label.new()
				st_lbl.text = _item_short_stats(h.world.items[sl_v])
				st_lbl.add_theme_font_size_override("font_size", 10)
				st_lbl.add_theme_color_override("font_color", Color(0.66, 0.78, 0.84))
				svb.add_child(st_lbl)
				slot_card.tooltip_text = item_label(h, sl_v)

				var ub := Button.new()
				ub.icon = GameIcons.get_icon("close", Color(0.95, 0.55, 0.50), 14)
				ub.custom_minimum_size = Vector2(26, 26)
				ub.tooltip_text = "Quitar y enviar al almacén"
				GameTheme.style_icon_btn(ub, 3)
				var cid_cap := sc.id
				ub.pressed.connect(func(): h.view._report(h.world.cmd_unequip(cid_cap, s_key)))
				shb.add_child(ub)

		# Mochila del personaje (recursos + munición encima)
		var bag_hdr := Label.new()
		bag_hdr.text = "CARGA EN MOCHILA"
		bag_hdr.add_theme_font_size_override("font_size", 10)
		bag_hdr.add_theme_color_override("font_color", Color(0.92, 0.82, 0.52))
		lvb.add_child(bag_hdr)

		if sc.loot.is_empty() and sc.ammo.is_empty():
			var eb := Label.new()
			eb.text = "Mochila vacía"
			eb.add_theme_font_size_override("font_size", 11)
			eb.add_theme_color_override("font_color", Color(0.48, 0.54, 0.58))
			lvb.add_child(eb)
		else:
			var dflow := HFlowContainer.new()
			dflow.add_theme_constant_override("h_separation", 5)
			dflow.add_theme_constant_override("v_separation", 5)
			lvb.add_child(dflow)
			for k in sc.ammo:
				_add_drop_chip(h, dflow, sc.id, str(k), int(sc.ammo.get(k, 1)))
			for k in sc.loot:
				_add_drop_chip(h, dflow, sc.id, str(k), int(sc.loot.get(k, 1)))

	# Columna derecha: Almacén común
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.075, 0.095, 0.115, 0.94), Color(0.22, 0.30, 0.35, 0.85), 6, 10, 1))
	cols.add_child(right_card)

	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 8)
	right_card.add_child(rvb)

	var rhdr := HBoxContainer.new()
	rhdr.add_theme_constant_override("separation", 6)
	rvb.add_child(rhdr)
	var rt := Label.new()
	rt.text = "ALMACÉN COMÚN (%d)" % h.world.inventory.size()
	rt.add_theme_font_size_override("font_size", 13)
	rt.add_theme_color_override("font_color", Color(0.84, 0.92, 0.96))
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhdr.add_child(rt)

	for fpair in [["todo", "Todo"], ["arma", "Armas"], ["armadura", "Armaduras"], ["mochila", "Mochilas"]]:
		var fk: String = fpair[0]
		var fb := Button.new()
		fb.text = str(fpair[1])
		fb.focus_mode = Control.FOCUS_NONE
		fb.add_theme_font_size_override("font_size", 10)
		GameTheme.style_tab(fb, h._equip_filter == fk)
		fb.pressed.connect(func():
			h._equip_filter = fk
			h._equip_sig = "")
		rhdr.add_child(fb)

	var counts := {}
	var order_ids: Array[String] = []
	for id in h.world.inventory:
		var item_id: String = str(id)
		if not h.world.items.has(item_id):
			continue
		var kind: String = str(h.world.items[item_id]["kind"])
		if h._equip_filter != "todo" and kind != h._equip_filter:
			continue
		if not counts.has(item_id):
			counts[item_id] = 0
			order_ids.append(item_id)
		counts[item_id] += 1

	if order_ids.is_empty():
		var e := Label.new()
		e.text = "Sin objetos en esta categoría. Saqueá casas, armerías o jefes."
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.add_theme_font_size_override("font_size", 12)
		e.add_theme_color_override("font_color", Color(0.55, 0.62, 0.68))
		rvb.add_child(e)
	else:
		var inv_grid := VBoxContainer.new()
		inv_grid.add_theme_constant_override("separation", 5)
		rvb.add_child(inv_grid)
		for item_id in order_ids:
			var it: Dictionary = h.world.items[item_id]
			var def: Dictionary = it["def"]
			var cnt: int = int(counts[item_id])
			var tier := int(def.get("tier", 1))
			var dom_ok := true
			if target_c != null and it["kind"] == "arma":
				dom_ok = target_c.dominated.has(str(def.get("tipo", "")))

			var row_card := PanelContainer.new()
			row_card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.10, 0.125, 0.15, 0.94), Color(0.22, 0.30, 0.36, 0.85), 6, 6, 1))
			row_card.tooltip_text = item_label(h, item_id)
			inv_grid.add_child(row_card)

			var rhb := HBoxContainer.new()
			rhb.add_theme_constant_override("separation", 8)
			row_card.add_child(rhb)

			var ic := TextureRect.new()
			ic.texture = GameIcons.item_icon(str(it["kind"]), def, 24)
			ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			rhb.add_child(ic)

			var ivb := VBoxContainer.new()
			ivb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ivb.add_theme_constant_override("separation", 1)
			rhb.add_child(ivb)

			var top_l := HBoxContainer.new()
			top_l.add_theme_constant_override("separation", 6)
			ivb.add_child(top_l)

			var nl := Label.new()
			nl.text = str(def.get("nombre", item_id))
			nl.add_theme_font_size_override("font_size", 12)
			nl.add_theme_color_override("font_color", _tier_color(tier))
			top_l.add_child(nl)

			var tl := Label.new()
			tl.text = "T%d" % tier
			tl.add_theme_font_size_override("font_size", 10)
			tl.add_theme_color_override("font_color", Color(0.65, 0.72, 0.78))
			top_l.add_child(tl)

			if cnt > 1:
				var cl := Label.new()
				cl.text = "x%d" % cnt
				cl.add_theme_font_size_override("font_size", 11)
				cl.add_theme_color_override("font_color", Color(0.95, 0.90, 0.60))
				top_l.add_child(cl)

			var sl := Label.new()
			sl.text = _item_short_stats(it) + ("" if dom_ok else " · No domina")
			sl.add_theme_font_size_override("font_size", 10)
			sl.add_theme_color_override("font_color", Color(0.70, 0.78, 0.84) if dom_ok else Color(0.95, 0.55, 0.45))
			ivb.add_child(sl)

			var eb := Button.new()
			eb.text = "Equipar"
			eb.focus_mode = Control.FOCUS_NONE
			eb.custom_minimum_size = Vector2(74, 28)
			eb.add_theme_font_size_override("font_size", 11)
			eb.disabled = (target_c == null or not dom_ok)
			var tc_id: int = target_id
			eb.pressed.connect(func():
				if tc_id >= 0:
					h.view._report(h.world.cmd_equip(tc_id, item_id)))
			rhb.add_child(eb)


static func _add_drop_chip(h, parent: Control, char_id: int, key: String, amt: int) -> void:
	var b := Button.new()
	b.icon = GameIcons.res_icon(key, 15)
	b.text = "%d ↓" % amt
	b.tooltip_text = "Soltar %d %s al suelo para liberar espacio" % [amt, key.replace("_", " ")]
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.pressed.connect(func(): h.world.cmd_drop_loot(char_id, key, amt))
	parent.add_child(b)


static func _rebuild_craft_tab(h, r: Dictionary, bench: bool) -> void:
	for ch in h._craft_box.get_children():
		ch.queue_free()

	var status_card := PanelContainer.new()
	status_card.add_theme_stylebox_override("panel", GameTheme.panel_box(
		Color(0.08, 0.14, 0.11, 0.94) if bench else Color(0.14, 0.11, 0.08, 0.94),
		Color(0.36, 0.86, 0.56, 0.9) if bench else Color(0.95, 0.68, 0.30, 0.9), 6, 8, 1))
	h._craft_box.add_child(status_card)

	var shb := HBoxContainer.new()
	shb.add_theme_constant_override("separation", 10)
	status_card.add_child(shb)

	var sic := TextureRect.new()
	sic.texture = GameIcons.get_icon("craft", Color(0.50, 0.95, 0.62) if bench else Color(0.98, 0.72, 0.35), 22)
	sic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	shb.add_child(sic)

	var sl := Label.new()
	sl.text = "Banco de munición operativo" if bench else ("Requiere construir 'Banco de munición' (%s → Producción)" % GameSettings.key_name("build_menu"))
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.add_theme_font_size_override("font_size", 13)
	sl.add_theme_color_override("font_color", Color(0.58, 0.96, 0.66) if bench else Color(0.98, 0.78, 0.42))
	shb.add_child(sl)

	# Reserva de materiales y munición actual
	var res_row := HFlowContainer.new()
	res_row.add_theme_constant_override("h_separation", 14)
	res_row.add_theme_constant_override("v_separation", 6)
	h._craft_box.add_child(res_row)
	for rk in ["madera", "piedra", "metal", "balas_pistola", "cartuchos", "balas_rifle", "flechas"]:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.09, 0.115, 0.14, 0.95), Color(0.22, 0.30, 0.36, 0.8), 5, 5, 1))
		chip.tooltip_text = rk.replace("_", " ").capitalize()
		var chb := HBoxContainer.new()
		chb.add_theme_constant_override("separation", 5)
		chip.add_child(chb)
		var ic := TextureRect.new()
		ic.texture = GameIcons.res_icon(rk, 16)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		chb.add_child(ic)
		var vl := Label.new()
		vl.text = "%d" % int(r.get(rk, 0))
		vl.add_theme_font_size_override("font_size", 12)
		chb.add_child(vl)
		res_row.add_child(chip)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	h._craft_box.add_child(grid)

	for rec in h.world.data["equipo"].get("recetas_municion", []):
		var rec_id := str(rec["id"])
		var ammo_id := str(rec.get("municion", rec_id))
		var can_pay: bool = bench and h.world.can_afford(rec["costo"])
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.09, 0.115, 0.14, 0.95), Color(0.28, 0.42, 0.48, 0.88) if can_pay else Color(0.20, 0.24, 0.28, 0.7), 6, 10, 1))
		grid.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 8)
		card.add_child(vb)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		vb.add_child(top)
		var aic := TextureRect.new()
		aic.texture = GameIcons.res_icon(ammo_id, 28)
		aic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		top.add_child(aic)
		var tvb := VBoxContainer.new()
		tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(tvb)
		var tl := Label.new()
		tl.text = "%s (+%d)" % [rec["nombre"], int(rec["cantidad"])]
		tl.add_theme_font_size_override("font_size", 14)
		tvb.add_child(tl)
		var sl2 := Label.new()
		sl2.text = "En reserva: %d" % int(r.get(ammo_id, 0))
		sl2.add_theme_font_size_override("font_size", 11)
		sl2.add_theme_color_override("font_color", Color(0.68, 0.76, 0.82))
		tvb.add_child(sl2)

		var bot := HBoxContainer.new()
		bot.add_theme_constant_override("separation", 10)
		vb.add_child(bot)
		var cbox := HBoxContainer.new()
		cbox.add_theme_constant_override("separation", 8)
		cbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_cost_chips(cbox, rec["costo"], 16)
		bot.add_child(cbox)

		var rb := Button.new()
		rb.text = "Fabricar"
		rb.icon = GameIcons.get_icon("craft", Color(0.85, 0.96, 0.88), 15)
		rb.focus_mode = Control.FOCUS_NONE
		rb.custom_minimum_size = Vector2(104, 30)
		rb.disabled = not can_pay
		rb.pressed.connect(func(): h.view._report(h.world.cmd_craft_ammo(rec_id)))
		bot.add_child(rb)


static func open_community(h, comm_idx: int) -> void:
	if comm_idx < 0 or comm_idx >= h.world.communities.size():
		return
	h._close_toggle_panels()
	h._comm_idx = comm_idx
	refresh_community(h)
	h._comm_panel.visible = true


static func comm_in_range(h, comm: Dictionary) -> bool:
	var reach := float(h.world.bal.get("comunidades_ia", {}).get("alcance_interaccion", 6.0)) + float(comm["radio"])
	for c in h.world.alive_chars():
		if c.pos.distance_to(comm["pos"]) <= reach:
			return true
	return false


static func refresh_community(h) -> void:
	var prev_scroll: int = h._comm_scroll.scroll_vertical if h._comm_scroll != null else 0
	for ch in h._comm_box.get_children():
		ch.queue_free()
	if h._comm_idx < 0 or h._comm_idx >= h.world.communities.size():
		return
	var comm: Dictionary = h.world.communities[h._comm_idx]
	var fac := str(comm["faction"])
	var fcol := Art.faction_color(fac) if comm["alive"] else Color(0.6, 0.6, 0.6)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	h._comm_box.add_child(hdr)

	var ic := TextureRect.new()
	ic.texture = GameIcons.get_icon("trade", fcol, 22)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	hdr.add_child(ic)

	var tl := Label.new()
	tl.text = comm["nombre"]
	tl.add_theme_font_size_override("font_size", 18)
	tl.add_theme_color_override("font_color", fcol)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)

	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(fcol.r * 0.25, fcol.g * 0.25, fcol.b * 0.25, 0.9), fcol, 5, 4, 1))
	var bl := Label.new()
	bl.text = "DESMANTELADO" if not comm["alive"] else fac.to_upper()
	bl.add_theme_font_size_override("font_size", 10)
	bl.add_theme_color_override("font_color", fcol.lightened(0.2))
	badge.add_child(bl)
	hdr.add_child(badge)

	var cls := Button.new()
	cls.icon = GameIcons.get_icon("close", Color(0.92, 0.95, 0.96), 16)
	cls.custom_minimum_size = Vector2(30, 30)
	cls.tooltip_text = "Cerrar (Esc)"
	GameTheme.style_icon_btn(cls, 4)
	cls.pressed.connect(func():
		h._comm_panel.visible = false
		h._release_focus())
	hdr.add_child(cls)

	var in_range := comm_in_range(h, comm)
	if not comm["alive"]:
		var info := Label.new()
		info.text = "Este campamento fue desmantelado."
		info.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		h._comm_box.add_child(info)
	else:
		var rel_card := PanelContainer.new()
		rel_card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.08, 0.10, 0.125, 0.92), Color(0.22, 0.30, 0.36, 0.8), 6, 8, 1))
		h._comm_box.add_child(rel_card)
		var rvb := VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 5)
		rel_card.add_child(rvb)

		var rtop := HBoxContainer.new()
		rvb.add_child(rtop)
		var rl := Label.new()
		rl.text = "Relación: %d/100" % int(comm["rel"])
		rl.add_theme_font_size_override("font_size", 12)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rtop.add_child(rl)

		var st_l := Label.new()
		if fac == "hostil":
			st_l.text = "Hostil: atacan a la vista"
			st_l.add_theme_color_override("font_color", Color(0.96, 0.44, 0.40))
		elif in_range:
			st_l.text = "En alcance"
			st_l.add_theme_color_override("font_color", Color(0.50, 0.95, 0.58))
		else:
			st_l.text = "Acercate para comerciar"
			st_l.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42))
		st_l.add_theme_font_size_override("font_size", 11)
		rtop.add_child(st_l)

		var rbar := ProgressBar.new()
		rbar.max_value = 100
		rbar.value = int(comm["rel"])
		rbar.show_percentage = false
		rbar.custom_minimum_size = Vector2(0, 8)
		var rfill := StyleBoxFlat.new()
		rfill.bg_color = fcol
		rfill.set_corner_radius_all(3)
		rbar.add_theme_stylebox_override("fill", rfill)
		rvb.add_child(rbar)

	if not in_range and comm["alive"] and fac != "hostil":
		var go_b := Button.new()
		go_b.text = "Enviar seleccionado"
		go_b.icon = GameIcons.get_icon("follow", Color(0.85, 0.95, 1.0), 15)
		go_b.focus_mode = Control.FOCUS_NONE
		go_b.disabled = h.view.selected_chars().is_empty()
		go_b.pressed.connect(func():
			var ids := []
			for c in h.view.selected_chars():
				ids.append(c.id)
			if not ids.is_empty():
				h.world.cmd_move(ids, comm["pos"] + Vector2(0.0, float(comm["radio"]) + 2.5))
				h._comm_panel.visible = false
				h.view.flash("En camino a " + comm["nombre"]))
		h._comm_box.add_child(go_b)

	if comm["alive"] and fac != "hostil":
		var offers: Array = comm.get("ofertas", [])
		for oi in offers.size():
			var of: Dictionary = offers[oi]
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.095, 0.12, 0.145, 0.94), Color(0.22, 0.30, 0.36, 0.85), 6, 8, 1))
			h._comm_box.add_child(card)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			card.add_child(row)

			_cost_chips(row, of["dar"], 16)
			var arr := Label.new()
			arr.text = "  →  "
			arr.add_theme_color_override("font_color", Color(0.55, 0.90, 0.68))
			row.add_child(arr)
			_cost_chips(row, of["recibir"], 16)

			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(sp)

			var ob := Button.new()
			ob.text = "Canjear"
			ob.icon = GameIcons.get_icon("trade", Color(0.85, 0.95, 0.90), 15)
			ob.focus_mode = Control.FOCUS_NONE
			ob.custom_minimum_size = Vector2(96, 28)
			ob.disabled = not in_range or not h.world.can_afford(of["dar"])
			var offer_i := oi
			ob.pressed.connect(func():
				var err: String = h.world.cmd_trade(h._comm_idx, offer_i)
				if err != "":
					h.view._report(err)
				refresh_community(h))
			row.add_child(ob)

		var act_row := HFlowContainer.new()
		act_row.add_theme_constant_override("h_separation", 8)
		act_row.add_theme_constant_override("v_separation", 6)
		h._comm_box.add_child(act_row)

		var gift_cost: Dictionary = h.world.bal.get("comunidades_ia", {}).get("costo_regalo", {"madera": 8, "metal": 4})
		var gift_b := Button.new()
		gift_b.text = "Regalar (+25 rel) · %s" % h._format_cost_short(gift_cost)
		gift_b.focus_mode = Control.FOCUS_NONE
		gift_b.disabled = not in_range or not h.world.can_afford(gift_cost)
		gift_b.pressed.connect(func():
			var err: String = h.world.cmd_gift_community(h._comm_idx)
			if err != "":
				h.view._report(err)
			refresh_community(h))
		act_row.add_child(gift_b)

		if fac == "aliada" and not bool(comm.get("recruited", false)):
			var rec_cost: Dictionary = h.world.bal.get("comunidades_ia", {}).get("costo_reclutar_aliado", {"madera": 10, "metal": 6, "comida": 6})
			var rec_b := Button.new()
			rec_b.text = "Reclutar aliado · %s" % h._format_cost_short(rec_cost)
			rec_b.icon = GameIcons.get_icon("follow", Color(0.55, 1.0, 0.65), 15)
			rec_b.focus_mode = Control.FOCUS_NONE
			rec_b.disabled = not in_range or not h.world.can_afford(rec_cost)
			rec_b.pressed.connect(func():
				var err: String = h.world.cmd_recruit_community(h._comm_idx)
				if err != "":
					h.view._report(err)
				refresh_community(h))
			act_row.add_child(rec_b)
	if h._comm_scroll != null:
		h._comm_scroll.set_deferred("scroll_vertical", prev_scroll)


static func open_slots_panel(h) -> void:
	refresh_slots_panel(h)
	h._slots_panel.visible = true
	h._slots_panel.move_to_front()


static func refresh_slots_panel(h) -> void:
	for ch in h._slots_box.get_children():
		ch.queue_free()
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	h._slots_box.add_child(hdr)

	var ic := TextureRect.new()
	ic.texture = GameIcons.get_icon("save", Color(0.65, 0.88, 0.96), 20)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	hdr.add_child(ic)

	var t := Label.new()
	t.text = "RANURAS DE GUARDADO"
	t.add_theme_font_size_override("font_size", 17)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t)

	var cb := Button.new()
	cb.icon = GameIcons.get_icon("close", Color(0.92, 0.95, 0.96), 16)
	cb.custom_minimum_size = Vector2(30, 30)
	cb.tooltip_text = "Cerrar"
	GameTheme.style_icon_btn(cb, 4)
	cb.pressed.connect(func():
		h._slots_panel.visible = false
		h._release_focus())
	hdr.add_child(cb)

	var slots: Array[int] = [-1, 0, 1, 2]
	for s in slots:
		var sum := SaveGame.slot_summary(s)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", GameTheme.panel_box(
			Color(0.085, 0.11, 0.135, 0.95),
			Color(0.24, 0.34, 0.40, 0.88) if not sum.is_empty() else Color(0.16, 0.21, 0.25, 0.65), 6, 8, 1))
		h._slots_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var sname := "Guardado rápido / Auto" if s < 0 else "Ranura %d" % (s + 1)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 2)
		row.add_child(vb)

		var nl := Label.new()
		nl.text = sname
		nl.add_theme_font_size_override("font_size", 13)
		vb.add_child(nl)

		var dl := Label.new()
		if not sum.is_empty():
			var secs := int(sum["time"])
			dl.text = "%02d:%02d · Oleada %d · %d bajas (%s)" % [secs / 60, secs % 60, int(sum["wave_n"]), int(sum["kills"]), str(sum["saved_at"])]
			dl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.86))
		else:
			dl.text = "Ranura vacía"
			dl.add_theme_color_override("font_color", Color(0.46, 0.52, 0.58))
		dl.add_theme_font_size_override("font_size", 11)
		vb.add_child(dl)

		var sb := Button.new()
		sb.text = "Guardar"
		sb.icon = GameIcons.get_icon("save", Color(0.85, 0.96, 0.88), 15)
		sb.focus_mode = Control.FOCUS_NONE
		sb.custom_minimum_size = Vector2(92, 32)
		sb.disabled = h.world.is_over
		var sl := s
		sb.pressed.connect(func():
			h.save_slot_requested.emit(sl)
			h.call_deferred("_refresh_slots_panel"))
		row.add_child(sb)

		var lb := Button.new()
		lb.text = "Cargar"
		lb.icon = GameIcons.get_icon("load", Color(0.85, 0.94, 1.0), 15)
		lb.focus_mode = Control.FOCUS_NONE
		lb.custom_minimum_size = Vector2(92, 32)
		lb.disabled = sum.is_empty()
		lb.pressed.connect(func(): h.load_slot_requested.emit(sl))
		row.add_child(lb)

		var db := Button.new()
		db.icon = GameIcons.get_icon("trash", Color(0.95, 0.48, 0.44), 15)
		db.custom_minimum_size = Vector2(32, 32)
		db.tooltip_text = "Borrar ranura"
		db.disabled = sum.is_empty()
		GameTheme.style_icon_btn(db, 4)
		db.pressed.connect(func():
			SaveGame.delete(sl)
			h.call_deferred("_refresh_slots_panel"))
		row.add_child(db)


static func build_help_text() -> String:
	return """GUÍA RÁPIDA DE TD-Z

Objetivo: sobreviví días y oleadas defendiendo tu BASE CENTRAL. La partida termina solo si caen todos tus personajes.

Control Directo y Escuadrón
  • WASD / Flechas: mover al PJ principal (Shift: esprintar)
  • %s: esquivar/rodar · %s: linterna
  • Clic izquierdo: apuntar y atacar (clic sobre otro PJ lo enfoca)
  • F1-F6 o clic en tarjeta: cambiar PJ principal · Icono mochila en tarjeta: abrir su inventario
  • Shift + clic izq. (o arrastrar en pausa activa): selección grupal
  • Clic derecho contextual: atacar enemigo, saquear caja/cuerpo, recolectar recurso, reclutar, comerciar, reparar o fundar puesto (Ctrl+clic der. encola)

Construcción y Defensa
  • %s / Tab: catálogo completo de piezas · 1-9: barra rápida · R: rotar 90°
  • %s: mejorar pieza intacta (Marco → Madera → Hormigón → Metal)
  • %s: demoler (100%% en obra/marco intacto) · %s: reparar dañadas en cadena
  • Forja artesanal: genera metal · Banco de munición: desbloquea fabricación en %s Equipo

Cámara y Atajos
  • Mouse: gira la cámara alrededor del PJ (la mira del centro es donde apuntás y das órdenes) · Alt (mantener): liberar el cursor para HUD, retratos y menús
  • Rueda: acercar/alejar un poco · Q/R: girar con teclado · 0: restablecer cámara · Clic der. sobre un aliado: controlarlo
  • %s: pausa activa · %s: intercambio · %s: mapa táctico · %s: bases · %s: guardia · %s: curar · %s: silencio · Ctrl+S: guardar
""" % [
		GameSettings.key_name("dodge"),
		GameSettings.key_name("flashlight"),
		GameSettings.key_name("build_menu"),
		GameSettings.key_name("upgrade"),
		GameSettings.key_name("demolish"),
		GameSettings.key_name("repair"),
		GameSettings.key_name("equip"),
		GameSettings.key_name("pause"),
		GameSettings.key_name("transfer"),
		GameSettings.key_name("tactical_map"),
		GameSettings.key_name("cycle_base"),
		GameSettings.key_name("hold"),
		GameSettings.key_name("heal"),
		GameSettings.key_name("mute"),
	]
