class_name HudPanels
extends RefCounted
## Paneles modales del HUD: equipo/munición, comercio/diplomacia con comunidades IA, ranuras de guardado y texto de ayuda.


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
			var ammo_txt := (", usa " + str(d["municion"])) if d.has("municion") else " (mele)"
			return "%s [T%d] (daño %d, alc %.1f, cad %.1f, %s%s%s)" % [label, tier, d["danio"], d["alcance"], d["cadencia"], noise_txt, extra, ammo_txt]
		"armadura":
			return "%s [T%d] (-%d%% daño)" % [label, tier, int(d["reduccion_danio"] * 100)]
	return "%s [T%d] (+%d capacidad)" % [label, tier, d["bonus_capacidad"]]


static func update_equipment(h) -> void:
	if not h._equip_panel.visible:
		return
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
	var r: Dictionary = h.world.reserve
	var bench: bool = h.world.has_ammo_bench()
	var ammo_sig := "%d/%d/%d/%d/%d/%d/%d/%s" % [r.get("madera", 0), r.get("piedra", 0), r.get("metal", 0), r.get("balas_pistola", 0), r.get("cartuchos", 0), r.get("balas_rifle", 0), r.get("flechas", 0), str(bench)]
	var sel_inv := str(target_c.loot) + str(target_c.ammo) if target_c != null else ""
	var target_id := target_c.id if target_c != null else -1
	var sig := "%s|%d|%s|%s|%s|%s" % [str(h.world.inventory), target_id, str(h.view.selected), ammo_sig, sel_inv, str(h.world.alive_chars().map(func(c): return [c.weapon, c.armor, c.pack]))]
	if sig == h._equip_sig:
		return
	h._equip_sig = sig
	var prev_scroll: int = h._equip_scroll.scroll_vertical if h._equip_scroll != null else 0
	for ch in h._equip_box.get_children():
		ch.queue_free()

	var hdr := HBoxContainer.new()
	h._equip_box.add_child(hdr)
	var t := Label.new()
	t.text = "EQUIPO, MOCHILA Y MUNICIÓN"
	t.add_theme_font_size_override("font_size", 18)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t)
	if h.world.alive_chars().size() >= 2:
		var tr_b := Button.new()
		tr_b.text = "⇄ Intercambiar PJs"
		tr_b.focus_mode = Control.FOCUS_NONE
		tr_b.pressed.connect(func(): h.toggle_transfer_panel(target_id))
		hdr.add_child(tr_b)
	var cls := Button.new()
	cls.text = "Cerrar"
	cls.focus_mode = Control.FOCUS_NONE
	cls.pressed.connect(func():
		h._equip_panel.visible = false
		h._release_focus())
	hdr.add_child(cls)

	var al := Label.new()
	al.text = "Reserva — Mad: %d · Pie: %d · Met: %d · Pistola: %d · Escopeta: %d · Rifle: %d · Flechas: %d" % [r.get("madera", 0), r.get("piedra", 0), r.get("metal", 0), r.get("balas_pistola", 0), r.get("cartuchos", 0), r.get("balas_rifle", 0), r.get("flechas", 0)]
	al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	al.add_theme_font_size_override("font_size", 12)
	al.add_theme_color_override("font_color", Color(0.85, 0.92, 0.65))
	h._equip_box.add_child(al)

	for c in h.world.alive_chars():
		var char_id: int = c.id
		var cbox := VBoxContainer.new()
		cbox.add_theme_constant_override("separation", 3)
		var chdr := HBoxContainer.new()
		chdr.add_theme_constant_override("separation", 6)
		cbox.add_child(chdr)
		var cl := Label.new()
		var is_target := (char_id == target_id)
		var role_tag := " ★" if is_target else ""
		cl.text = "%s%s (Def %d · domina: %s)" % [c.char_name, role_tag, c.manejo_defensas, ", ".join(c.dominated)]
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cl.add_theme_font_size_override("font_size", 13)
		cl.add_theme_color_override("font_color", WorldView.CHAR_COLORS[char_id % 6])
		chdr.add_child(cl)
		var sel_b := Button.new()
		sel_b.text = "Seleccionado" if is_target else "Equipar aquí"
		sel_b.disabled = is_target
		sel_b.focus_mode = Control.FOCUS_NONE
		sel_b.add_theme_font_size_override("font_size", 10)
		sel_b.pressed.connect(func():
			h._equip_target_id = char_id
			h._equip_sig = "")
		chdr.add_child(sel_b)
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
			var sl_name := str(h.world.items[sl_v]["def"].get("nombre", sl_v)) if (sl_v != "" and h.world.items.has(sl_v)) else "—"
			sl_lbl.text = "%s: %s" % [sl_k, sl_name]
			sl_lbl.add_theme_font_size_override("font_size", 11)
			pair_box.add_child(sl_lbl)
			if sl_v != "":
				var ub := Button.new()
				ub.text = "Quitar"
				ub.focus_mode = Control.FOCUS_NONE
				ub.add_theme_font_size_override("font_size", 10)
				ub.pressed.connect(func(): h.view._report(h.world.cmd_unequip(char_id, sl_k)))
				pair_box.add_child(ub)
			slot_row.add_child(pair_box)
		h._equip_box.add_child(cbox)

	if target_c != null:
		var sc: Character = target_c
		if not sc.loot.is_empty() or not sc.ammo.is_empty():
			var d_hdr := Label.new()
			d_hdr.text = "Mochila de %s (soltar para hacer espacio):" % sc.char_name
			d_hdr.add_theme_font_size_override("font_size", 12)
			d_hdr.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
			h._equip_box.add_child(d_hdr)
			var drow := HFlowContainer.new()
			drow.add_theme_constant_override("h_separation", 6)
			drow.add_theme_constant_override("v_separation", 4)
			h._equip_box.add_child(drow)
			for k in sc.loot:
				var loot_k: String = str(k)
				var loot_amt: int = int(sc.loot.get(k, 1))
				var db := Button.new()
				db.text = "Soltar %d %s" % [loot_amt, loot_k]
				db.focus_mode = Control.FOCUS_NONE
				db.add_theme_font_size_override("font_size", 11)
				db.pressed.connect(func(): h.world.cmd_drop_loot(sc.id, loot_k, loot_amt))
				drow.add_child(db)
			for k in sc.ammo:
				var ammo_k: String = str(k)
				var ammo_amt: int = int(sc.ammo.get(k, 1))
				var db := Button.new()
				db.text = "Soltar %d %s" % [ammo_amt, ammo_k]
				db.focus_mode = Control.FOCUS_NONE
				db.add_theme_font_size_override("font_size", 11)
				db.pressed.connect(func(): h.world.cmd_drop_loot(sc.id, ammo_k, ammo_amt))
				drow.add_child(db)

	var c_hdr := Label.new()
	c_hdr.text = "\nBanco de munición (%s)" % ("LISTO para fabricar" if bench else "requiere construir 'Banco de munición' en %s -> Producción" % GameSettings.key_name("build_menu"))
	c_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c_hdr.add_theme_font_size_override("font_size", 13)
	c_hdr.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55) if bench else Color(0.95, 0.72, 0.35))
	h._equip_box.add_child(c_hdr)
	for rec in h.world.data["equipo"].get("recetas_municion", []):
		var rrow := HBoxContainer.new()
		rrow.add_theme_constant_override("separation", 8)
		var rl := Label.new()
		rl.text = "%s x%d  (%s)" % [rec["nombre"], int(rec["cantidad"]), h._format_cost_short(rec["costo"])]
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rl.add_theme_font_size_override("font_size", 12)
		rrow.add_child(rl)
		var rb := Button.new()
		rb.text = "Fabricar"
		rb.focus_mode = Control.FOCUS_NONE
		rb.custom_minimum_size = Vector2(88, 26)
		rb.disabled = not bench or not h.world.can_afford(rec["costo"])
		var rec_id := str(rec["id"])
		rb.pressed.connect(func(): h.view._report(h.world.cmd_craft_ammo(rec_id)))
		rrow.add_child(rb)
		h._equip_box.add_child(rrow)

	var lbl_inv := Label.new()
	lbl_inv.text = "\nInventario común (equipar en: %s)" % (target_c.char_name if target_c != null else "— seleccioná un personaje —")
	lbl_inv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h._equip_box.add_child(lbl_inv)
	if h.world.inventory.is_empty():
		var e := Label.new()
		e.text = "  vacío: saqueá armas y equipo"
		h._equip_box.add_child(e)
	var counts := {}
	var order_ids: Array[String] = []
	for id in h.world.inventory:
		var item_id: String = str(id)
		if not counts.has(item_id):
			counts[item_id] = 0
			order_ids.append(item_id)
		counts[item_id] += 1
	for item_id in order_ids:
		var cnt: int = int(counts[item_id])
		var b := Button.new()
		var qty_txt := " (x%d)" % cnt if cnt > 1 else ""
		b.text = "Equipar " + item_label(h, item_id) + qty_txt
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.disabled = target_c == null
		var tc_id: int = target_id
		b.pressed.connect(func():
			if tc_id >= 0:
				h.view._report(h.world.cmd_equip(tc_id, item_id)))
		h._equip_box.add_child(b)
	if h._equip_scroll != null:
		h._equip_scroll.set_deferred("scroll_vertical", prev_scroll)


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
	var hdr := HBoxContainer.new()
	h._comm_box.add_child(hdr)
	var tl := Label.new()
	var fac := str(comm["faction"])
	tl.text = "%s  [%s]" % [comm["nombre"], "DESMANTELADO" if not comm["alive"] else fac.to_upper()]
	tl.add_theme_font_size_override("font_size", 18)
	tl.add_theme_color_override("font_color", Art.faction_color(fac) if comm["alive"] else Color(0.6, 0.6, 0.6))
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)
	var cls := Button.new()
	cls.text = "Cerrar"
	cls.focus_mode = Control.FOCUS_NONE
	cls.pressed.connect(func():
		h._comm_panel.visible = false
		h._release_focus())
	hdr.add_child(cls)

	var in_range := comm_in_range(h, comm)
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
	h._comm_box.add_child(info)

	if not in_range and comm["alive"] and fac != "hostil":
		var go_b := Button.new()
		go_b.text = "Enviar seleccionado al campamento"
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
		var oh := Label.new()
		oh.text = "Ofertas de trueque (suben +5 relación):"
		oh.add_theme_font_size_override("font_size", 13)
		h._comm_box.add_child(oh)
		var offers: Array = comm.get("ofertas", [])
		for oi in offers.size():
			var of: Dictionary = offers[oi]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var ol := Label.new()
			ol.text = "Entregar: %s   ->   Recibir: %s" % [h._format_cost(of["dar"]), h._format_cost(of["recibir"])]
			ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ol.add_theme_font_size_override("font_size", 12)
			row.add_child(ol)
			var ob := Button.new()
			ob.text = "Intercambiar"
			ob.focus_mode = Control.FOCUS_NONE
			ob.disabled = not in_range or not h.world.can_afford(of["dar"])
			var offer_i := oi
			ob.pressed.connect(func():
				var err: String = h.world.cmd_trade(h._comm_idx, offer_i)
				if err != "":
					h.view._report(err)
				refresh_community(h))
			row.add_child(ob)
			h._comm_box.add_child(row)

		var act_row := HFlowContainer.new()
		act_row.add_theme_constant_override("h_separation", 8)
		act_row.add_theme_constant_override("v_separation", 6)
		h._comm_box.add_child(act_row)
		var gift_cost: Dictionary = h.world.bal.get("comunidades_ia", {}).get("costo_regalo", {"madera": 8, "metal": 4})
		var gift_b := Button.new()
		gift_b.text = "Regalar %s (+25 relación)" % h._format_cost(gift_cost)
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
			rec_b.text = "Reclutar aliado (%s)" % h._format_cost(rec_cost)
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
	h._slots_box.add_child(hdr)
	var t := Label.new()
	t.text = "RANURAS DE GUARDADO"
	t.add_theme_font_size_override("font_size", 18)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t)
	var cb := Button.new()
	cb.text = "Cerrar"
	cb.focus_mode = Control.FOCUS_NONE
	cb.pressed.connect(func():
		h._slots_panel.visible = false
		h._release_focus())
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
		sb.focus_mode = Control.FOCUS_NONE
		sb.custom_minimum_size = Vector2(82, 34)
		sb.disabled = h.world.is_over
		var sl := s
		sb.pressed.connect(func():
			h.save_slot_requested.emit(sl)
			h.call_deferred("_refresh_slots_panel"))
		row.add_child(sb)
		var lb := Button.new()
		lb.text = "Cargar"
		lb.focus_mode = Control.FOCUS_NONE
		lb.custom_minimum_size = Vector2(82, 34)
		lb.disabled = sum.is_empty()
		lb.pressed.connect(func(): h.load_slot_requested.emit(sl))
		row.add_child(lb)
		var db := Button.new()
		db.text = "Borrar"
		db.focus_mode = Control.FOCUS_NONE
		db.custom_minimum_size = Vector2(74, 34)
		db.disabled = sum.is_empty()
		db.pressed.connect(func():
			SaveGame.delete(sl)
			h.call_deferred("_refresh_slots_panel"))
		row.add_child(db)
		h._slots_box.add_child(row)


static func build_help_text() -> String:
	return """CÓMO JUGAR A TD-Z

Objetivo: sobrevivir el mayor número de días y oleadas defendiendo tu BASE CENTRAL.
Las oleadas persiguen a tus personajes (rompen muros y barricadas que les bloquean el paso); la base central no puede destruirse. La partida termina solo si mueren todos tus personajes.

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
  Shift + clic izquierdo (o arrastre directo en pausa activa): seleccionar varios personajes para órdenes grupales
  Clic derecho contextual:
      suelo = mover · Shift+clic derecho = avanzar atacando · Ctrl+clic derecho = ENCOLAR orden
      zombie / saqueador hostil = atacar · caja o cuerpo = saquear · árbol/roca/chatarra = recolectar
      superviviente = reclutar · campamento aliado/neutral = abrir comercio y diplomacia
      pieza dañada = reparar · torre de vigía = ocupar puesto · obra = construir · bandera azul = fundar puesto

Construcción y Defensa (estilo 7 Days to Die)
  Recursos atados a construcción: Madera (MAD), Hormigón/Piedra (PIE) y Metal (MET). Se obtienen saqueando, en nodos del mapa o con Forja artesanal.
  %s / Tab: abrir menú completo (marcos, muros, barricadas, puertas, trampas, torres, focos, forja y banco de munición)
  1-9: barra rápida · R: rotar pieza (90°) · Clic izquierdo (o arrastrar) construye/mejora · Clic derecho o Esc cancela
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
  %s: pausa activa · %s: intercambio PJs · %s: mapa táctico · %s: cambiar base (Home: Central) · %s: guardia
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
		GameSettings.key_name("transfer"),
		GameSettings.key_name("tactical_map"),
		GameSettings.key_name("cycle_base"),
		GameSettings.key_name("hold"),
		GameSettings.key_name("heal"),
		GameSettings.key_name("mute"),
	]
