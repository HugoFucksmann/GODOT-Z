class_name HudBuild
extends RefCounted
## Retratos del escuadrón, barra rápida de construcción, catálogo de piezas e información del superviviente activo para Hud.


static func update_portraits(h) -> void:
	while h._portrait_nodes.size() < h.world.chars.size():
		add_portrait(h, h._portrait_nodes.size())
	for i in h.world.chars.size():
		var c: Character = h.world.chars[i]
		var p: Dictionary = h._portrait_nodes[i]
		var wname := "puños"
		var ammo_txt := ""
		if c.prefer_melee:
			if c.weapon != "" and h.world.items.has(c.weapon) and not h.world.items[c.weapon]["def"].has("municion"):
				wname = str(h.world.items[c.weapon]["def"].get("nombre", c.weapon))
			else:
				wname = "mele"
		elif c.weapon != "" and h.world.items.has(c.weapon):
			var def: Dictionary = h.world.items[c.weapon]["def"]
			if def.has("municion"):
				var ammo_cnt := int(c.ammo.get(def["municion"], 0))
				if ammo_cnt <= 0:
					wname = "puños"
					ammo_txt = " [%s: 0]" % str(def.get("nombre", c.weapon))
				else:
					wname = str(def.get("nombre", c.weapon))
					ammo_txt = " (%d)" % ammo_cnt
			else:
				wname = str(def.get("nombre", c.weapon))
		var arm_red := int(round(h.world.armor_reduction(c) * 100.0))
		var arm_txt := " · -%d%%" % arm_red if arm_red > 0 else ""
		var order: String = {"idle": "", "hold": "guardia", "follow": "siguiendo", "move": "moviendo", "attack_move": "avanzando", "attack": "atacando", "attack_npc": "combate", "loot": "saqueando", "gather": "recolectando", "build": "obra",
			"upgrade": "mejorando", "repair": "reparando", "operate": "torre", "recruit": "reclutando", "found": "fundando"}.get(c.order["type"], "")
		var q_txt := " (+%d)" % c.order_queue.size() if not c.order_queue.is_empty() else ""
		var is_pilot: bool = c.alive and i == h.view.controlled_id
		var sel: bool = h.view.selected.has(i)
		var is_follower: bool = c.alive and not is_pilot and c.follow_id == h.view.controlled_id
		var tag := " ★" if is_pilot else (" (muerto)" if not c.alive else "")
		p["name"].text = "F%d %s%s" % [i + 1, c.char_name, tag]
		var enc_txt := " · CARGADO" if h.world.is_encumbered(c) else ""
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
		hb.disabled = h.world.reserve.get("medicina", 0) < 1
		p["box"].modulate = Color(1, 1, 1, 1.0 if c.alive else 0.4)
		var sb_state := 2 if is_pilot else (1 if sel else 0)
		if int(p.get("sb_state", -1)) != sb_state:
			p["sb_state"] = sb_state
			var sb: StyleBoxFlat = h._portrait_sb_pilot if sb_state == 2 else (h._portrait_sb_sel if sb_state == 1 else h._portrait_sb_normal)
			p["box"].add_theme_stylebox_override("panel", sb)


static func add_portrait(h, i: int) -> void:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(276, 0)
	box.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and h.world.chars[i].alive:
			if e.shift_pressed:
				h.view.toggle_follower(i)
			else:
				h.view.focus_principal(i))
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
	follow_b.pressed.connect(func(): h.view.toggle_follower(i))
	hdr.add_child(follow_b)
	var combat_b := Button.new()
	combat_b.text = "Dist."
	combat_b.focus_mode = Control.FOCUS_NONE
	combat_b.custom_minimum_size = Vector2(40, 20)
	combat_b.add_theme_font_size_override("font_size", 10)
	combat_b.pressed.connect(func():
		h.world.cmd_set_prefer_melee(i, not h.world.chars[i].prefer_melee))
	hdr.add_child(combat_b)
	var heal_b := Button.new()
	heal_b.text = "+ Med"
	heal_b.focus_mode = Control.FOCUS_NONE
	heal_b.custom_minimum_size = Vector2(44, 20)
	heal_b.add_theme_font_size_override("font_size", 10)
	heal_b.tooltip_text = "Curar con medicina (+50 HP)"
	heal_b.pressed.connect(func(): h.view._report(h.world.cmd_heal(i)))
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
	h._portraits.add_child(box)
	h._portrait_nodes.append({"box": box, "name": name_l, "follow": follow_b, "combat": combat_b, "heal": heal_b, "bar": bar, "stam": stam, "stam_fill": sfill, "stam_fat": stam_fat, "hp_txt": hp_txt, "info": info, "sb_state": -1})


static func short_piece_name(d: Dictionary) -> String:
	var n: String = d["nombre"]
	n = n.replace("Torreta automatica", "Torreta").replace("Torreta pesada", "Torr. pes.").replace("Atalaya de hormigon", "Atalaya")
	n = n.replace("Marco de madera", "Marco").replace("Puerta reforzada", "Pta. ref.").replace("Puerta blindada", "Pta. blin.")
	n = n.replace("Trampa de cuchillas", "Cuchillas").replace("Concertina reforzada", "Concert.").replace("Forja artesanal", "Forja")
	n = n.replace("Barricada de ", "Barr. ").replace("Muro de ", "Muro ").replace("Puerta de ", "Puerta ").replace("Pinchos de ", "Pin. ")
	n = n.replace("hormigon", "horm.").replace("madera", "mad.").replace("Alambre de puas", "Alambre").replace("Banco de municion", "Munición").replace("Foco de luz", "Foco")
	return n


static func hotbar_cost(h, d: Dictionary) -> String:
	var abbr := {"madera": "m", "piedra": "p", "metal": "mt"}
	var out := ""
	for k in ["madera", "piedra", "metal"]:
		var v := int(d.get(k, 0))
		if v > 0:
			out += "%d%s" % [v, abbr[k]]
	if out != "":
		return out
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
		s += "\nPermite fabricar munición en el menú Equipo (%s)" % GameSettings.key_name("equip")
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
		b.text = "%d %s\n%s·%ds" % [slot + 1, short_piece_name(d), hotbar_cost(h, d["costo"]), d.get("tiempo_construccion", 0)]
		b.tooltip_text = piece_tooltip(h, d)
	if h._build_panel.visible:
		refresh_build_catalog(h)


static func refresh_build_catalog(h) -> void:
	var prev_scroll: int = h._build_scroll.scroll_vertical if h._build_scroll != null else 0
	for cid in h._build_cat_btns:
		var cb: Button = h._build_cat_btns[cid]
		var active: bool = str(cid) == h._build_cat
		cb.set_pressed_no_signal(active)
		cb.modulate = Color(0.55, 1.0, 0.72) if active else Color.WHITE
	for ch in h._build_list.get_children():
		ch.queue_free()
	var mat_names := {"madera": "Madera", "piedra": "Hormigón", "metal": "Metal"}
	var mat_cols := {"madera": Color(0.85, 0.65, 0.35), "piedra": Color(0.75, 0.78, 0.75), "metal": Color(0.65, 0.82, 0.98)}
	for d in h.world.data["piezas"]:
		if h._build_cat != "todas" and d.get("categoria", "") != h._build_cat:
			continue
		var pid: String = d["id"]
		var is_active: bool = h.view.build_piece == pid
		var can_pay: bool = h.world.can_afford(h.world.cost_of(pid))
		var row := PanelContainer.new()
		var row_col := Color(0.45, 0.92, 0.62, 0.95) if is_active else (Color(0.22, 0.30, 0.34, 0.85) if can_pay else Color(0.55, 0.24, 0.24, 0.85))
		row.add_theme_stylebox_override("panel", GameTheme.panel_box(Color(0.068, 0.095, 0.11, 0.85) if is_active else Color(0.068, 0.084, 0.10, 0.72), row_col, 6, 8, 2 if is_active else 1))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		row.add_child(hb)
		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(vbox)
		var mat_id: String = d.get("material", "")
		var title_l := Label.new()
		var afford_tag := "" if can_pay else "  (faltan mat.)"
		var active_tag := "  [ACTIVA]" if is_active else ""
		title_l.text = "%s%s%s%s" % [d["nombre"], ("  [%s]" % mat_names[mat_id]) if mat_names.has(mat_id) else "", active_tag, afford_tag]
		title_l.add_theme_font_size_override("font_size", 14)
		title_l.add_theme_color_override("font_color", mat_cols.get(mat_id, Color.WHITE) if can_pay else Color(0.95, 0.52, 0.48))
		vbox.add_child(title_l)
		var stats: String = "Vida %d · %s · Obra %ds" % [d["vida"], h._format_cost_short(d["costo"]), d.get("tiempo_construccion", 0)]
		if d.get("reembolso_completo", false):
			stats += " · Reembolso 100% intacto"
		if d.has("mejora_a"):
			stats += " · Mejora a %s (%s)" % [h.world.grid.defs[d["mejora_a"]]["nombre"], h._format_cost_short(d.get("costo_mejora", {}))]
		if d.has("danio"):
			stats += " · Daño %d · Alcance %d" % [d["danio"], d["alcance"]]
			if int(d.get("consumo_municion", 0)) > 0:
				stats += " · Usa %d %s/tiro" % [int(d["consumo_municion"]), str(d.get("tipo_municion", "balas_pistola")).replace("_", " ")]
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
		info_l.add_theme_color_override("font_color", Color(0.82, 0.84, 0.86) if can_pay else Color(0.68, 0.65, 0.65))
		vbox.add_child(info_l)
		var right_col := HBoxContainer.new()
		right_col.add_theme_constant_override("separation", 2)
		hb.add_child(right_col)
		var pick := Button.new()
		pick.text = "Activa" if is_active else "Elegir"
		pick.focus_mode = Control.FOCUS_NONE
		pick.custom_minimum_size = Vector2(64, 32)
		pick.modulate = Color(0.55, 1.0, 0.72) if is_active else (Color.WHITE if can_pay else Color(1.0, 0.7, 0.7))
		pick.pressed.connect(func():
			h.view.pick_catalog_piece(pid)
			h._build_panel.visible = false
			h._release_focus())
		right_col.add_child(pick)
		var lbl_s := Label.new()
		lbl_s.text = " Slot:"
		lbl_s.add_theme_font_size_override("font_size", 10)
		right_col.add_child(lbl_s)
		for slot in 9:
			var sb := Button.new()
			sb.text = str(slot + 1)
			sb.focus_mode = Control.FOCUS_NONE
			sb.custom_minimum_size = Vector2(22, 30)
			sb.add_theme_font_size_override("font_size", 10)
			sb.modulate = Color(0.45, 1.0, 0.55) if slot < h.view.hotbar.size() and h.view.hotbar[slot] == pid else Color.WHITE
			sb.pressed.connect(h.view.assign_hotbar_slot.bind(slot, pid))
			right_col.add_child(sb)
		h._build_list.add_child(row)
	if h._build_scroll != null:
		h._build_scroll.set_deferred("scroll_vertical", prev_scroll)


static func update_buttons(h) -> void:
	for slot in h._hotbar_buttons.size():
		if slot >= h.view.hotbar.size():
			continue
		var pid: String = h.view.hotbar[slot]
		var b: Button = h._hotbar_buttons[slot]
		b.set_pressed_no_signal(h.view.build_piece == pid)
		b.modulate = Color.WHITE if h.world.can_afford(h.world.cost_of(pid)) else Color(1, 0.5, 0.5)
	h._upgrade_btn.set_pressed_no_signal(h.view.upgrade_mode)
	h._demolish_btn.set_pressed_no_signal(h.view.demolish)
	h._cat_btn.set_pressed_no_signal(h._build_panel.visible)
	h._equip_btn.set_pressed_no_signal(h._equip_panel.visible)
	if h._transfer_btn != null:
		h._transfer_btn.set_pressed_no_signal(h._transfer_panel.visible)
		h._transfer_btn.disabled = h.world.alive_chars().size() < 2
	h._map_btn.set_pressed_no_signal(h._tact_panel.visible)
	h._help_btn.set_pressed_no_signal(h._help_panel.visible)


static func update_info(h) -> void:
	var sel: Array[Character] = h.view.selected_chars()
	var c: Character = h.view.active_controlled()
	if c == null and not sel.is_empty():
		c = sel[0]
	if c == null:
		h._info_label.text = "Sin supervivientes activos"
		return
	var loot := []
	for k in c.loot:
		loot.append("%d %s" % [c.loot[k], k])
	for k in c.ammo:
		loot.append("%d %s" % [c.ammo[k], k])
	var mode_txt := "Mele" if c.prefer_melee else "Dist."
	if not c.prefer_melee and c.weapon != "" and h.world.items.has(c.weapon):
		var wdef: Dictionary = h.world.items[c.weapon]["def"]
		if wdef.has("municion") and int(c.ammo.get(wdef["municion"], 0)) <= 0:
			mode_txt = "Sin balas (Puños)"
	var stam_pct := int(round(100.0 * c.stamina / maxf(c.max_stamina, 1.0)))
	var fat_pct := int(round(100.0 * c.fatigue / maxf(c.max_stamina, 1.0)))
	var dodge_txt := ("%.1fs" % c.dodge_cd) if c.dodge_cd > 0.05 else ("Listo" if c.stamina >= World.DODGE_COST else "Sin est.")
	var light_txt := "ON" if h.view.is_flashlight_on() else "OFF"
	var load_tag := " [CARGADO -%d%% vel]" % int(round((1.0 - h.world.encumbrance_speed_mul(c)) * 100.0)) if h.world.is_encumbered(c) else ""
	var fat_tag := " · Fatiga %d%%" % fat_pct if fat_pct >= 5 else ""
	var txt := "%s (%s) · Vida %d/%d · Est %d%%%s · Mochila %.1f/%d%s · Esquive [%s]: %s · Linterna [%s]: %s" % [
		c.char_name, mode_txt, c.hp, c.max_hp, stam_pct, fat_tag, h.world.carried_weight(c), h.world.capacity(c), load_tag,
		GameSettings.key_name("dodge"), dodge_txt, GameSettings.key_name("flashlight"), light_txt]
	if not c.order_queue.is_empty():
		txt += " · %d en cola" % c.order_queue.size()
	if sel.size() > 1:
		txt += "  (+%d escoltando)" % (sel.size() - 1)
	if not h.view._follow_cam:
		txt += " · Cám. libre [Y]"
	if not loot.is_empty():
		txt += "\nLleva: " + ", ".join(loot)
	h._info_label.text = txt
