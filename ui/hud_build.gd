class_name HudBuild
extends RefCounted
## Retratos del escuadrón con iconos, barra rápida de construcción, catálogo en tarjetas e info del superviviente activo.


static func update_portraits(h) -> void:
	while h._portrait_nodes.size() < h.world.chars.size():
		add_portrait(h, h._portrait_nodes.size())
	for i in h.world.chars.size():
		var c: Character = h.world.chars[i]
		var p: Dictionary = h._portrait_nodes[i]
		var wname := "Puños"
		var ammo_txt := ""
		var wicon_key := "arma_melee"
		if c.prefer_melee:
			if c.weapon != "" and h.world.items.has(c.weapon) and not h.world.items[c.weapon]["def"].has("municion"):
				wname = str(h.world.items[c.weapon]["def"].get("nombre", c.weapon))
			else:
				wname = "Mele"
		elif c.weapon != "" and h.world.items.has(c.weapon):
			var def: Dictionary = h.world.items[c.weapon]["def"]
			var tp := str(def.get("tipo", "pistola"))
			wicon_key = {"cuerpo_a_cuerpo": "arma_melee", "pistola": "arma_pistola", "escopeta": "arma_escopeta", "rifle": "arma_rifle", "arco": "arma_arco"}.get(tp, "arma_pistola")
			if def.has("municion"):
				var ammo_cnt := int(c.ammo.get(def["municion"], 0))
				if ammo_cnt <= 0:
					wname = "Sin balas"
					wicon_key = "arma_melee"
				else:
					wname = str(def.get("nombre", c.weapon))
					ammo_txt = " (%d)" % ammo_cnt
			else:
				wname = str(def.get("nombre", c.weapon))

		var order: String = {
			"idle": "", "hold": "Guardia", "follow": "Escolta", "move": "Moviendo",
			"attack_move": "Avanzando", "attack": "Atacando", "attack_npc": "Combate",
			"loot": "Saqueando", "gather": "Recolectando", "build": "Obra",
			"upgrade": "Mejorando", "repair": "Reparando", "operate": "Torre",
			"recruit": "Reclutando", "found": "Fundando"
		}.get(c.order["type"], "")
		var q_txt := " +%d" % c.order_queue.size() if not c.order_queue.is_empty() else ""
		var is_pilot: bool = c.alive and i == h.view.controlled_id
		var sel: bool = h.view.selected.has(i)
		var is_follower: bool = c.alive and not is_pilot and c.follow_id == h.view.controlled_id

		var tag := " ★" if is_pilot else (" ✕" if not c.alive else "")
		p["name"].text = "F%d %s%s" % [i + 1, c.char_name, tag]

		var enc_txt := " · Cargado" if h.world.is_encumbered(c) else ""
		var short_info := "%s%s%s%s%s" % [wname, ammo_txt, (" · " + order) if order != "" else "", q_txt, enc_txt]
		p["info"].text = short_info
		if p.get("w_key", "") != wicon_key:
			p["w_key"] = wicon_key
			(p["w_icon"] as TextureRect).texture = GameIcons.get_icon(wicon_key, Color(0.76, 0.84, 0.90), 14)

		var arm_red := int(round(h.world.armor_reduction(c) * 100.0))
		var fat_pct := int(round(100.0 * c.fatigue / maxf(c.max_stamina, 1.0)))
		var full_role := "Personaje principal" if is_pilot else ("Escoltando al principal" if is_follower else ("Caído" if not c.alive else "Disponible (clic para controlar)"))
		p["box"].tooltip_text = "F%d %s — %s\nDefensa %d · Armadura -%d%% · Fatiga %d%%\n%s" % [
			i + 1, c.char_name, full_role, c.manejo_defensas, arm_red, fat_pct, short_info]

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

		var inv_b: Button = p["inv"]
		inv_b.visible = c.alive
		var is_inv_open: bool = h._equip_panel != null and h._equip_panel.visible and h._equip_tab == 0 and h._equip_target_id == i
		inv_b.modulate = Color(0.55, 1.0, 0.72) if is_inv_open else Color(0.86, 0.92, 0.96)

		var fb: Button = p["follow"]
		fb.visible = c.alive and not is_pilot
		var f_state := 1 if is_follower else 0
		if int(p.get("follow_state", -1)) != f_state:
			p["follow_state"] = f_state
			fb.icon = GameIcons.get_icon("follow", Color(0.45, 0.98, 0.62) if is_follower else Color(0.75, 0.82, 0.88), 15)
		fb.modulate = Color(0.72, 1.0, 0.80) if is_follower else Color(0.84, 0.88, 0.92)
		fb.tooltip_text = "Dejar de escoltar al principal" if is_follower else "Escoltar al personaje principal"

		var cb: Button = p["combat"]
		cb.visible = c.alive
		var c_state := 1 if c.prefer_melee else 0
		if int(p.get("combat_state", -1)) != c_state:
			p["combat_state"] = c_state
			cb.icon = GameIcons.get_icon("melee" if c.prefer_melee else "ranged", Color(1.0, 0.78, 0.36) if c.prefer_melee else Color(0.50, 0.88, 1.0), 15)
		cb.tooltip_text = "Modo Mele (sin gastar balas) · Clic para cambiar a Distancia" if c.prefer_melee else "Modo Distancia · Clic para cambiar a Mele"

		var hb: Button = p["heal"]
		hb.visible = c.alive and c.hp < c.max_hp - 0.5
		hb.disabled = h.world.reserve.get("medicina", 0) < 1

		p["box"].modulate = Color(1, 1, 1, 1.0 if c.alive else 0.42)
		var sb_state := 2 if is_pilot else (1 if sel else 0)
		if int(p.get("sb_state", -1)) != sb_state:
			p["sb_state"] = sb_state
			var sb: StyleBoxFlat = h._portrait_sb_pilot if sb_state == 2 else (h._portrait_sb_sel if sb_state == 1 else h._portrait_sb_normal)
			p["box"].add_theme_stylebox_override("panel", sb)


static func add_portrait(h, i: int) -> void:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(252, 0)
	box.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and h.world.chars[i].alive:
			if e.shift_pressed:
				h.view.toggle_follower(i)
			else:
				h.view.focus_principal(i))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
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

	var inv_b := Button.new()
	inv_b.icon = GameIcons.get_icon("backpack", Color(0.86, 0.92, 0.96), 15)
	inv_b.custom_minimum_size = Vector2(22, 22)
	inv_b.tooltip_text = "Abrir equipo e inventario de este superviviente"
	GameTheme.style_icon_btn(inv_b, 2)
	inv_b.pressed.connect(func(): h.open_char_inventory(i))
	hdr.add_child(inv_b)

	var follow_b := Button.new()
	follow_b.icon = GameIcons.get_icon("follow", Color(0.75, 0.82, 0.88), 15)
	follow_b.custom_minimum_size = Vector2(22, 22)
	GameTheme.style_icon_btn(follow_b, 2)
	follow_b.pressed.connect(func(): h.view.toggle_follower(i))
	hdr.add_child(follow_b)

	var combat_b := Button.new()
	combat_b.icon = GameIcons.get_icon("ranged", Color(0.50, 0.88, 1.0), 15)
	combat_b.custom_minimum_size = Vector2(22, 22)
	GameTheme.style_icon_btn(combat_b, 2)
	combat_b.pressed.connect(func(): h.world.cmd_set_prefer_melee(i, not h.world.chars[i].prefer_melee))
	hdr.add_child(combat_b)

	var heal_b := Button.new()
	heal_b.icon = GameIcons.get_icon("heal", Color(0.96, 0.45, 0.54), 15)
	heal_b.custom_minimum_size = Vector2(22, 22)
	heal_b.tooltip_text = "Curar con medicina (+50 HP)"
	GameTheme.style_icon_btn(heal_b, 2)
	heal_b.pressed.connect(func(): h.view._report(h.world.cmd_heal(i)))
	hdr.add_child(heal_b)

	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.28, 0.82, 0.36)
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.20, 0.06, 0.06)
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

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 5)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(foot)

	var w_icon := TextureRect.new()
	w_icon.texture = GameIcons.get_icon("arma_pistola", Color(0.76, 0.84, 0.90), 14)
	w_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	w_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(w_icon)

	var info := Label.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.clip_text = true
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_theme_font_size_override("font_size", 10)
	info.add_theme_color_override("font_color", Color(0.76, 0.82, 0.86))
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(info)

	h._portraits.add_child(box)
	h._portrait_nodes.append({
		"box": box, "name": name_l, "inv": inv_b, "follow": follow_b, "combat": combat_b, "heal": heal_b,
		"bar": bar, "stam": stam, "stam_fill": sfill, "stam_fat": stam_fat, "hp_txt": hp_txt,
		"w_icon": w_icon, "w_key": "", "info": info, "sb_state": -1, "follow_state": -1, "combat_state": -1
	})


static func hotbar_cost(h, d: Dictionary) -> String:
	var abbr := {"madera": "m", "piedra": "p", "metal": "mt"}
	var parts := []
	for k in ["madera", "piedra", "metal"]:
		var v := int(d.get(k, 0))
		if v > 0:
			parts.append("%d%s" % [v, abbr[k]])
	if not parts.is_empty():
		return " ".join(parts)
	return h._format_cost_short(d)


static func piece_tooltip(h, d: Dictionary) -> String:
	var mat_txt: String = {"madera": "Madera", "piedra": "Hormigón", "metal": "Metal"}.get(d.get("material", ""), "")
	var s: String = "%s%s\nVida %d · Costo %s · Obra %ds" % [d["nombre"], (" [" + mat_txt + "]") if mat_txt != "" else "", d["vida"], h._format_cost_short(d["costo"]), d.get("tiempo_construccion", 0)]
	if d.get("reembolso_completo", false):
		s += "\nRecuperable 100% al demoler intacto"
	if d.has("mejora_a"):
		s += "\nMejora a: %s (%s)" % [h.world.grid.defs[d["mejora_a"]]["nombre"], h._format_cost_short(d.get("costo_mejora", {}))]
	if d.get("requiere_operador", false):
		s += "\nRequiere un personaje en el puesto"
	if d.has("danio"):
		s += "\nDaño %d · Alcance %d" % [d["danio"], d["alcance"]]
		if int(d.get("consumo_municion", 0)) > 0:
			s += " · Usa %d %s/tiro" % [int(d["consumo_municion"]), str(d.get("tipo_municion", "balas_pistola")).replace("_", " ")]
	if d.has("danio_por_paso"):
		s += "\nDaño por zombie: %d (no bloquea)" % d["danio_por_paso"]
	if d.has("ralentiza"):
		s += "\nRalentiza zombies %d%%" % int(d["ralentiza"] * 100)
	if d.has("radio_luz"):
		s += "\nIlumina radio %d durante la noche" % int(d["radio_luz"])
	if d.get("desbloquea_craft_municion", false):
		s += "\nPermite fabricar munición en Equipo (%s)" % GameSettings.key_name("equip")
	if d.has("produce"):
		var pk: String = str(d["produce"].keys()[0])
		s += "\nProduce %d %s cada %ds" % [int(d["produce"][pk]), pk, d["intervalo_produccion"]]
	return s


static func sync_hotbar(h) -> void:
	for slot in h._hotbar_buttons.size():
		var b: Button = h._hotbar_buttons[slot]
		if slot >= h.view.hotbar.size():
			b.visible = false
			continue
		b.visible = true
		var pid: String = h.view.hotbar[slot]
		var d: Dictionary = h.world.grid.defs[pid]
		b.text = ""
		b.tooltip_text = "%d · %s" % [slot + 1, piece_tooltip(h, d)]
		if b.has_meta("icon"):
			(b.get_meta("icon") as TextureRect).texture = GameIcons.piece_icon(pid, d, 24)
		if b.has_meta("key"):
			(b.get_meta("key") as Label).text = str(slot + 1)
		if b.has_meta("cost"):
			(b.get_meta("cost") as Label).text = hotbar_cost(h, d["costo"])
	if h._build_panel != null and h._build_panel.visible:
		refresh_build_catalog(h)


static func refresh_build_catalog(h) -> void:
	var prev_scroll: int = h._build_scroll.scroll_vertical if h._build_scroll != null else 0
	for cid in h._build_cat_btns:
		var cb: Button = h._build_cat_btns[cid]
		var active: bool = str(cid) == h._build_cat
		cb.set_pressed_no_signal(active)
		GameTheme.style_tab(cb, active)

	for ch in h._build_list.get_children():
		ch.queue_free()

	var mat_names := {"madera": "Madera", "piedra": "Hormigón", "metal": "Metal"}
	var mat_cols := {"madera": Color(0.88, 0.66, 0.36), "piedra": Color(0.76, 0.80, 0.84), "metal": Color(0.58, 0.82, 0.98)}

	if h._build_bind_pid == "" or not h.world.grid.defs.has(h._build_bind_pid):
		h._build_bind_pid = h.view.build_piece if (h.view.build_piece != "" and h.world.grid.defs.has(h.view.build_piece)) else (h.view.hotbar[0] if not h.view.hotbar.is_empty() else "")

	for d in h.world.data["piezas"]:
		if h._build_cat != "todas" and d.get("categoria", "") != h._build_cat:
			continue
		var pid: String = d["id"]
		var is_active: bool = h.view.build_piece == pid
		var is_pinned: bool = h._build_bind_pid == pid
		var can_pay: bool = h.world.can_afford(h.world.cost_of(pid))
		var mat_id: String = str(d.get("material", ""))
		var accent: Color = mat_cols.get(mat_id, Color(0.76, 0.84, 0.90))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var border_col := Color(0.45, 0.94, 0.62, 0.95) if is_active else (Color(0.98, 0.82, 0.36, 0.95) if is_pinned else (Color(0.24, 0.32, 0.38, 0.88) if can_pay else Color(0.55, 0.24, 0.24, 0.85)))
		card.add_theme_stylebox_override("panel", GameTheme.panel_box(
			Color(0.08, 0.125, 0.115, 0.94) if is_active else Color(0.075, 0.095, 0.115, 0.88),
			border_col, 7, 9, 2 if (is_active or is_pinned) else 1))
		card.tooltip_text = piece_tooltip(h, d)
		h._build_list.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		# Top: Icon + Name + Material Badge
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		vb.add_child(top)

		var ic := TextureRect.new()
		ic.texture = GameIcons.piece_icon(pid, d, 26)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		top.add_child(ic)

		var nvb := VBoxContainer.new()
		nvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nvb.add_theme_constant_override("separation", 1)
		top.add_child(nvb)

		var title_l := Label.new()
		title_l.text = str(d["nombre"])
		title_l.clip_text = true
		title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_l.add_theme_font_size_override("font_size", 13)
		title_l.add_theme_color_override("font_color", accent if can_pay else Color(0.95, 0.56, 0.52))
		nvb.add_child(title_l)

		var sub_parts := []
		if mat_names.has(mat_id):
			sub_parts.append(mat_names[mat_id])
		sub_parts.append("♥ %d" % int(d["vida"]))
		var bt := int(d.get("tiempo_construccion", 0))
		if bt > 0:
			sub_parts.append("⏱ %ds" % bt)
		else:
			sub_parts.append("Instant.")
		var sub_l := Label.new()
		sub_l.text = " · ".join(sub_parts)
		sub_l.add_theme_font_size_override("font_size", 10)
		sub_l.add_theme_color_override("font_color", Color(0.66, 0.74, 0.80))
		nvb.add_child(sub_l)

		# Middle: concise effect line
		var fx := _piece_short_fx(h, d)
		if fx != "":
			var fxl := Label.new()
			fxl.text = fx
			fxl.clip_text = true
			fxl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			fxl.add_theme_font_size_override("font_size", 10)
			fxl.add_theme_color_override("font_color", Color(0.72, 0.88, 0.78))
			vb.add_child(fxl)

		# Bottom: cost chips + pin-to-slot + build button
		var bot := HBoxContainer.new()
		bot.add_theme_constant_override("separation", 6)
		vb.add_child(bot)

		var cbox := HBoxContainer.new()
		cbox.add_theme_constant_override("separation", 6)
		cbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cost: Dictionary = d["costo"]
		for ck in ["madera", "piedra", "metal"]:
			var cv := int(cost.get(ck, 0))
			if cv <= 0:
				continue
			var chb := HBoxContainer.new()
			chb.add_theme_constant_override("separation", 2)
			var cic := TextureRect.new()
			cic.texture = GameIcons.res_icon(ck, 14)
			cic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			chb.add_child(cic)
			var cl := Label.new()
			cl.text = "%d" % cv
			cl.add_theme_font_size_override("font_size", 11)
			if not can_pay and int(h.world.reserve.get(ck, 0)) < cv:
				cl.add_theme_color_override("font_color", Color(0.98, 0.45, 0.40))
			chb.add_child(cl)
			cbox.add_child(chb)
		bot.add_child(cbox)

		var pin_b := Button.new()
		pin_b.text = "Slot"
		pin_b.focus_mode = Control.FOCUS_NONE
		pin_b.custom_minimum_size = Vector2(40, 26)
		pin_b.add_theme_font_size_override("font_size", 10)
		pin_b.tooltip_text = "Seleccionar para asignar a la barra rápida 1-9 abajo"
		pin_b.modulate = Color(1.0, 0.88, 0.45) if is_pinned else Color(0.82, 0.86, 0.90)
		pin_b.pressed.connect(func():
			h._build_bind_pid = pid
			refresh_build_catalog(h))
		bot.add_child(pin_b)

		var pick := Button.new()
		pick.text = "Activa" if is_active else "Construir"
		pick.focus_mode = Control.FOCUS_NONE
		pick.custom_minimum_size = Vector2(74, 26)
		pick.add_theme_font_size_override("font_size", 11)
		pick.modulate = Color(0.55, 1.0, 0.72) if is_active else (Color.WHITE if can_pay else Color(1.0, 0.72, 0.72))
		pick.pressed.connect(func():
			h.view.pick_catalog_piece(pid)
			h._build_panel.visible = false
			h._release_focus())
		bot.add_child(pick)

	_refresh_build_hotbar_strip(h)
	if h._build_scroll != null:
		h._build_scroll.set_deferred("scroll_vertical", prev_scroll)


static func _piece_short_fx(h, d: Dictionary) -> String:
	var parts := []
	if d.has("danio"):
		parts.append("⚔ %d · Alc %d" % [int(d["danio"]), int(d["alcance"])])
	if d.has("danio_por_paso"):
		parts.append("⚔ %d/paso" % int(d["danio_por_paso"]))
	if d.has("ralentiza"):
		parts.append("-%d%% vel." % int(round(float(d["ralentiza"]) * 100.0)))
	if d.has("radio_luz"):
		parts.append("Luz R%d" % int(d["radio_luz"]))
	if d.get("requiere_operador", false):
		parts.append("Operador")
	if d.get("desbloquea_craft_municion", false):
		parts.append("Fabrica munición")
	if d.has("produce"):
		var pk: String = str(d["produce"].keys()[0])
		parts.append("+%d %s/%ds" % [int(d["produce"][pk]), pk, int(d.get("intervalo_produccion", 30))])
	if d.get("reembolso_completo", false):
		parts.append("Reembolso 100%")
	elif d.has("mejora_a"):
		parts.append("→ " + str(h.world.grid.defs[d["mejora_a"]]["nombre"]))
	return " · ".join(parts)


static func _refresh_build_hotbar_strip(h) -> void:
	if h._build_hotbar_strip == null:
		return
	for ch in h._build_hotbar_strip.get_children():
		ch.queue_free()

	var bind_pid: String = h._build_bind_pid
	if bind_pid == "" or not h.world.grid.defs.has(bind_pid):
		return
	var bind_def: Dictionary = h.world.grid.defs[bind_pid]

	var lbl := Label.new()
	lbl.text = "Asignar '%s' a slot:" % str(bind_def["nombre"])
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.86, 0.48))
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h._build_hotbar_strip.add_child(lbl)

	for slot in 9:
		var cur_pid: String = h.view.hotbar[slot] if slot < h.view.hotbar.size() else ""
		var cur_def: Dictionary = h.world.grid.defs.get(cur_pid, {})
		var sb := Button.new()
		sb.custom_minimum_size = Vector2(40, 34)
		sb.focus_mode = Control.FOCUS_NONE
		var is_same := (cur_pid == bind_pid)
		sb.tooltip_text = "Slot %d (%s) — Clic para asignar %s" % [slot + 1, str(cur_def.get("nombre", "vacío")), str(bind_def["nombre"])]
		GameTheme.style_icon_btn(sb, 2)
		if is_same:
			sb.modulate = Color(0.55, 1.0, 0.72)

		var ic := TextureRect.new()
		if cur_pid != "":
			ic.texture = GameIcons.piece_icon(cur_pid, cur_def, 18)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sb.add_child(ic)

		var kl := Label.new()
		kl.text = str(slot + 1)
		kl.position = Vector2(3, 1)
		kl.add_theme_font_size_override("font_size", 9)
		kl.add_theme_color_override("font_outline_color", Color.BLACK)
		kl.add_theme_constant_override("outline_size", 3)
		kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sb.add_child(kl)

		sb.pressed.connect(func():
			h.view.assign_hotbar_slot(slot, bind_pid)
			refresh_build_catalog(h))
		h._build_hotbar_strip.add_child(sb)


static func update_buttons(h) -> void:
	for slot in h._hotbar_buttons.size():
		if slot >= h.view.hotbar.size():
			continue
		var pid: String = h.view.hotbar[slot]
		var b: Button = h._hotbar_buttons[slot]
		var can_pay: bool = h.world.can_afford(h.world.cost_of(pid))
		b.set_pressed_no_signal(h.view.build_piece == pid)
		b.modulate = Color.WHITE if can_pay else Color(1.0, 0.62, 0.62)
		if b.has_meta("cost"):
			(b.get_meta("cost") as Label).add_theme_color_override("font_color", Color(0.86, 0.92, 0.94) if can_pay else Color(1.0, 0.45, 0.40))
	h._upgrade_btn.set_pressed_no_signal(h.view.upgrade_mode)
	h._demolish_btn.set_pressed_no_signal(h.view.demolish)
	h._cat_btn.set_pressed_no_signal(h._build_panel.visible)
	h._equip_btn.set_pressed_no_signal(h._equip_panel.visible and h._equip_tab != 1)
	if h._transfer_btn != null:
		h._transfer_btn.set_pressed_no_signal(h._equip_panel.visible and h._equip_tab == 1)
		h._transfer_btn.disabled = h.world.alive_chars().size() < 2
	h._map_btn.set_pressed_no_signal(h._tact_panel.visible)
	h._help_btn.set_pressed_no_signal(h._help_panel.visible)


static func update_info(h) -> void:
	if h._info_panel == null:
		return
	var sel: Array[Character] = h.view.selected_chars()
	var c: Character = h.view.active_controlled()
	if c == null and not sel.is_empty():
		c = sel[0]
	if c == null:
		h._info_panel.visible = false
		return
	h._info_panel.visible = true
	var ccol: Color = WorldView.CHAR_COLORS[c.id % 6]
	h._info_dot.color = ccol
	var escort_txt := " (+%d)" % (sel.size() - 1) if sel.size() > 1 else ""
	h._info_name_lbl.text = "%s%s" % [c.char_name, escort_txt]

	var dodge_ready := c.dodge_cd <= 0.05 and c.stamina >= World.DODGE_COST
	h._dodge_lbl.text = "Listo" if dodge_ready else ("%.1fs" % c.dodge_cd if c.dodge_cd > 0.05 else "Sin est.")
	h._dodge_lbl.add_theme_color_override("font_color", Color(0.55, 0.96, 0.65) if dodge_ready else Color(0.95, 0.70, 0.35))

	var cw: float = h.world.carried_weight(c)
	var cap: float = h.world.capacity(c)
	var enc: bool = h.world.is_encumbered(c)
	h._bag_lbl.text = "%.1f/%d" % [cw, int(round(cap))]
	h._bag_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.38) if enc else Color(0.86, 0.90, 0.94))

	var fl_on: bool = h.view.is_flashlight_on()
	h._flash_btn.text = "ON" if fl_on else "OFF"
	h._flash_btn.modulate = Color(1.0, 0.92, 0.48) if fl_on else Color(0.70, 0.76, 0.82)

	h._cam_lbl.visible = not h.view._follow_cam
	if h._cam_lbl.visible:
		h._cam_lbl.text = "Libre [Y]"

	var loot_parts := []
	for k in c.loot:
		loot_parts.append("%d %s" % [c.loot[k], k])
	for k in c.ammo:
		loot_parts.append("%d %s" % [c.ammo[k], k])
	var stam_pct := int(round(100.0 * c.stamina / maxf(c.max_stamina, 1.0)))
	var fat_pct := int(round(100.0 * c.fatigue / maxf(c.max_stamina, 1.0)))
	var tip := "%s · Estamina %d%% · Fatiga %d%% · Carga %.1f/%d" % [c.char_name, stam_pct, fat_pct, cw, int(round(cap))]
	if not loot_parts.is_empty():
		tip += "\nMochila: " + ", ".join(loot_parts)
	h._info_panel.tooltip_text = tip
