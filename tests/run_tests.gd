extends SceneTree
## Tests del core sin abrir escenas:
##   godot --headless --path . -s tests/run_tests.gd

var _fails := 0
var _data: Dictionary

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_fails += 1
		print("  FAIL ", msg)

## Mundo vacío (sin mapa ni base inicial) con los personajes lejos, para probar zombies y pathfinding.
func _bare_world() -> World:
	var w := World.new(_data, 1, false, false)
	for c in w.chars:
		c.pos = Vector2(3, 3)
		c.weapon = ""
		c.ammo.clear()   # sin arma no hay munición: si no, el depósito en base la devuelve a la reserva y falsea los conteos
	return w

## Pone al personaje 0 como cebo junto a la central (lado este, donde vienen los zombis de prueba): las oleadas persiguen personajes.
func _bait(w: World, dx: float = 1.5) -> void:
	var c := w.grid.central
	for ch in w.chars:
		ch.weapon = ""   # sin armas: que no maten al zombi de prueba antes de que cruce la trampa
		ch.pos = Vector2(c.x + dx, c.y + 0.5)
	w._recompute_field()

func _bait_hit(w: World) -> bool:
	return w.chars[0].hp < w.chars[0].max_hp or not w.chars[0].alive

func _run(w: World, max_ticks: int, until: Callable) -> int:
	for t in max_ticks:
		w.tick()
		if until.call():
			return t
	return max_ticks

func _init() -> void:
	_data = DataLoader.load_all()
	test_open_field_cost()
	test_wall_with_near_gap()
	test_long_detour_breaks_wall()
	test_destroy_recomputes()
	test_trap()
	test_build_rules()
	test_central_falls()
	test_zombies_do_not_overlap()
	test_map_generated()
	test_character_pathing()
	test_combat_and_ammo()
	test_loot_and_deposit()
	test_build_cmds()
	test_wave()
	test_hunger()
	test_map_zombie_chase()
	test_defeat_all_dead()
	test_operator_tower()
	test_outpost()
	test_save_load()
	test_operator_skill_and_retreat()
	test_attack_move()
	test_shotgun_knockback_demolish_and_traps()
	test_repair_damaged_and_tower_cover()
	test_three_materials_upgrade_and_wire()
	test_expanded_map_and_assets_manifest()
	test_guard_stance_and_directional_waves()
	test_defense_upgrades_and_trap_events()
	test_rivers_bridges_and_building_walls()
	test_day_night_cycle_and_floodlight()
	test_boss_wave_and_reanimation()
	test_ammo_bench_turret_ammo_unequip_and_queue()
	test_communities_diplomacy_trade_and_raids()
	test_world_save_v2()
	test_manual_combat_and_movement()
	test_follow_and_combat_mode()
	test_stamina_dodge_and_noise()
	test_loot_tables_and_zone_progression()
	test_expanded_weapons_and_noise()
	test_fatigue_and_encumbrance()
	test_bugfixes_ai_los_blueprints_and_map()
	test_7d2d_construction_and_resources()
	test_bugfixes_saves_operators_repair_and_bounds()
	test_bugfixes_towers_walls_fog_save_config_ff()
	test_bugfixes_tower_fog_lights_save()
	test_transfer_and_turret_ammo_alerts()
	test_phase1_sim_bugfixes()
	test_phase2_ui_helpers()
	test_phase3_perf_and_scaling()
	test_phase4_visual_audio_models()
	test_expansion_orientation()
	test_point2_json_rules()
	test_polish_phase1_fixes()
	test_polish_phase2_fixes()
	print("\n%s (%d fallos)" % ["OK" if _fails == 0 else "FALLÓ", _fails])
	quit(1 if _fails > 0 else 0)

func _vwall(w: World, x: int, y0: int, y1: int, skip_y: int = -1, id: String = "muro_madera") -> void:
	for y in range(y0, y1 + 1):
		if y != skip_y:
			assert(w.grid.place(Vector2i(x, y), id) == "")

func test_open_field_cost() -> void:
	print("campo abierto")
	var w := _bare_world()
	var c := w.grid.central
	w.field.recompute(w.grid, 10.0, 1.0)
	check(is_equal_approx(w.field.distance_at(c.x + 10, c.y), 10.0), "10 tiles en línea recta cuestan 10")
	# 4 pasos diagonales + 2 rectos: no se entra en diagonal a la central.
	check(absf(w.field.distance_at(c.x + 5, c.y + 5) - (4.0 * 1.4142135 + 2.0)) < 0.01, "diagonales cuestan raíz de 2")

func test_wall_with_near_gap() -> void:
	print("muro con hueco cercano")
	var w := _bare_world()
	var c := w.grid.central
	_vwall(w, c.x + 4, c.y - 8, c.y + 8, c.y)
	_bait(w)
	w.swarm.add("caminante", Vector2(c.x + 8.5, c.y + 0.5))
	var wall_hp := w.grid.hp[w.grid.idx(c.x + 4, c.y + 1)]
	var ticks := _run(w, 3000, func(): return _bait_hit(w))
	check(ticks < 3000, "el zombi llegó al personaje por el hueco")
	check(w.grid.hp[w.grid.idx(c.x + 4, c.y + 1)] == wall_hp, "no tocó el muro")

func test_long_detour_breaks_wall() -> void:
	print("muro sin hueco: rompe en vez de rodear")
	var w := _bare_world()
	var c := w.grid.central
	_vwall(w, c.x + 4, c.y - 8, c.y + 8)
	w.field.recompute(w.grid, 10.0, 1.0)
	var direct := w.field.distance_at(c.x + 8, c.y)
	check(direct > 12.0 and direct < 4000.0, "el costo de cruzar incluye romper (%.1f)" % direct)
	w.swarm.add("caminante", Vector2(c.x + 8.5, c.y + 0.5))
	var broke := [false]
	w.grid.piece_destroyed.connect(func(_cell, _id): broke[0] = true)
	_bait(w)
	var ticks := _run(w, 3000, func(): return _bait_hit(w))
	check(broke[0], "destruyó una pieza para pasar")
	check(ticks < 3000, "y alcanzó al personaje")

func test_destroy_recomputes() -> void:
	print("destruir recalcula")
	var w := _bare_world()
	var c := w.grid.central
	_vwall(w, c.x + 4, c.y - 8, c.y + 8)
	_bait(w)
	var before := w.field.distance_at(c.x + 8, c.y)
	w.grid.remove(Vector2i(c.x + 4, c.y))
	w.tick()
	for _k in 10:
		w.tick()
	var after := w.field.distance_at(c.x + 8, c.y)
	check(after < before, "abrir un hueco baja el costo (%.1f -> %.1f)" % [before, after])
	check(w.field.version == w.grid.version, "el campo está al día")

func test_trap() -> void:
	print("trampas")
	var w := _bare_world()
	var c := w.grid.central
	var cell := Vector2i(c.x + 6, c.y)
	w.field.recompute(w.grid, 10.0, 1.0)
	var before := w.field.distance_at(cell.x, cell.y)
	w.grid.place(cell, "trampa_pinchos")
	w.field.recompute(w.grid, 10.0, 1.0)
	check(is_equal_approx(w.field.distance_at(cell.x, cell.y), before), "no suma al costo")
	_bait(w)
	w.swarm.add("corredor", Vector2(c.x + 9.5, c.y + 0.5))
	_run(w, 600, func(): return w.swarm.count == 0 or w.swarm.hp[0] < 25.0)
	check(w.swarm.count == 0 or w.swarm.hp[0] < 25.0, "el zombie que pasa recibe daño")

func test_build_rules() -> void:
	print("reglas de construcción")
	var w := _bare_world()
	var c := w.grid.central
	check(w.grid.place(c, "muro_madera") == "ocupado", "no se construye sobre la central")
	check(w.grid.place(Vector2i(c.x + 30, c.y), "muro_madera") == "fuera_de_radio", "no se construye fuera del radio")
	check(w.grid.place(Vector2i(c.x + 3, c.y), "nada") == "pieza_desconocida", "pieza desconocida")
	check(w.grid.place(Vector2i(c.x + 3, c.y), "barricada") == "", "construye dentro del radio")
	check(not w.grid.remove(c), "la central no se demuele")

func test_central_falls() -> void:
	print("las oleadas no atacan la base: solo cuentan los personajes")
	var w := _bare_world()
	var c := w.grid.central
	for k in 30:
		w.swarm.add("bruto", Vector2(c.x + 2.5, c.y + 0.5))
	var hp0 := w.grid.hp[w.grid.central_idx]
	for _t in 600:
		w.tick()
	check(not w.is_over, "30 brutos junto a la central no terminan la partida")
	check(is_equal_approx(w.grid.hp[w.grid.central_idx], hp0), "la central no recibe daño de zombis")
	check(not w.grid.damage(w.grid.central_idx, 99999.0), "Grid.damage ignora la central (indestructible)")
	# Los zombis de oleada persiguen al personaje (aunque esté lejos de la base).
	var w2 := _bare_world()
	var c2 := w2.grid.central
	w2.chars[0].pos = Vector2(c2.x + 14.5, c2.y + 0.5)
	w2._recompute_field()
	var z := w2.swarm.add("corredor", Vector2(c2.x + 2.5, c2.y + 0.5))
	var d0 := w2.swarm.pos[w2.swarm.index_of(z)].distance_to(w2.chars[0].pos)
	for _t in 60:
		w2.tick()
	var zi2 := w2.swarm.index_of(z)
	check(zi2 >= 0 and w2.swarm.pos[zi2].distance_to(w2.chars[0].pos) < d0 - 3.0, "zombi de oleada avanza hacia el personaje, no hacia la central")

func test_zombies_do_not_overlap() -> void:
	print("colisión entre zombies")
	var w := _bare_world()
	var c := w.grid.central
	for k in 60:
		w.swarm.add("caminante", Vector2(c.x + 20.5, c.y + 0.5))
	for t in 90:
		w.tick()
	var worst := INF
	var sw := w.swarm
	for i in sw.count:
		for j in range(i + 1, sw.count):
			worst = minf(worst, sw.pos[i].distance_to(sw.pos[j]))
	check(worst > ZombieSwarm.MIN_DIST * 0.7, "tras 3 s nadie queda encima de otro (mínima %.2f)" % worst)

func test_map_generated() -> void:
	print("mapa fijo")
	var w := World.new(_data, 3)
	check(w.containers.size() > 20, "hay contenedores (%d)" % w.containers.size())
	check(w.swarm.count > 50, "hay zombies del mapa (%d)" % w.swarm.count)
	check(w.recruits.size() >= 2, "hay reclutas (%d)" % w.recruits.size())
	check(w.buildings.size() > 10, "hay edificios (%d)" % w.buildings.size())
	check(w.chars.size() == 2 and w.chars[0].weapon != "", "arrancan 2 personajes armados")
	check(w.reserve["madera"] == 40 and w.reserve["piedra"] == 25 and w.reserve["metal"] == 15, "reserva inicial de 3 materiales")

func test_character_pathing() -> void:
	print("personajes: caminar rodeando muros")
	var w := _bare_world()
	var c := w.grid.central
	_vwall(w, c.x + 4, c.y - 6, c.y + 6)
	var ch := w.chars[0]
	ch.pos = Vector2(c.x + 7.5, c.y + 0.5)
	var dest := Vector2(c.x + 1.5, c.y + 0.5)
	w.cmd_move([0], dest)
	_run(w, 900, func(): return ch.is_idle())
	check(ch.pos.distance_to(dest) < 0.6, "llegó al otro lado (%.2f)" % ch.pos.distance_to(dest))
	check(w.grid.hp[w.grid.idx(c.x + 4, c.y)] == 120.0, "sin romper el muro")
	# Las puertas se atraviesan.
	var w2 := _bare_world()
	_vwall(w2, c.x + 4, c.y - 6, c.y + 6, -1, "puerta_madera")
	var ch2 := w2.chars[0]
	ch2.pos = Vector2(c.x + 7.5, c.y + 0.5)
	w2.cmd_move([0], dest)
	var t2 := _run(w2, 300, func(): return ch2.is_idle())
	check(ch2.pos.distance_to(dest) < 0.6 and t2 < 300, "atraviesa una puerta directo")

func test_combat_and_ammo() -> void:
	print("combate y munición")
	var w := World.new(_data, 5, false, false)
	var ch := w.chars[0]
	check(w.weapon_stats(ch)["municion"] == "balas_pistola", "arranca con pistola")
	check(ch.ammo.get("balas_pistola", 0) > 0, "reabastecido en la base")
	var before: int = ch.ammo["balas_pistola"]
	w._deposit_t[ch.id] = 0.0   # evita que el reabastecimiento en base rellene la munición en el mismo tick del disparo
	w.swarm.add("caminante", ch.pos + Vector2(4, 0))
	_run(w, 300, func(): return w.swarm.count == 0)
	check(w.swarm.count == 0, "mató al zombie que se acercó")
	check(ch.ammo.get("balas_pistola", 0) < before, "gastó munición")
	ch.ammo.clear()
	check(w.weapon_stats(ch)["municion"] == "", "sin munición pasa al ataque básico")

func test_loot_and_deposit() -> void:
	print("saquear y depositar")
	var w := World.new(_data, 7, false, false)
	var cont := LootContainer.new()
	cont.id = 999
	cont.pos = Vector2(w.grid.central) + Vector2(14.5, 0.5)
	cont.lugar = "casa"
	cont.resources = {"madera": 7, "comida": 3}
	cont.items = ["bate"]
	w.containers[999] = cont
	var before: int = w.reserve["madera"]
	w.cmd_loot([0], 999)
	_run(w, 400, func(): return w.chars[0].loot.has("madera"))
	check(w.chars[0].loot.get("madera", 0) == 7, "se llevó la madera en la mochila")
	check(w.inventory.has("bate"), "el equipo va al inventario común")
	check(cont.restock_in > 0.0, "el contenedor vacío queda para reponerse")
	w.cmd_move([0], w.central_pos() + Vector2(0, 3))
	_run(w, 600, func(): return w.reserve["madera"] > before)
	check(w.reserve["madera"] == before + 7, "al entrar en la base deposita en la reserva")
	check(w.cmd_equip(1, "bate") == "", "el compañero también domina cuerpo a cuerpo")
	w.inventory.append("bate")
	w.inventory.append("rifle")
	check(w.cmd_equip(0, "rifle") == "no_domina", "equipar valida el dominio")
	check(w.cmd_equip(0, "bate") == "", "el protagonista domina cuerpo a cuerpo y equipa el bate")
	check(w.chars[0].weapon == "bate" and w.inventory.has("pistola"), "intercambia con el arma anterior")

func test_build_cmds() -> void:
	print("construcción con madera/piedra/metal y obra")
	var w := World.new(_data, 9, false, false)
	var c := w.grid.central
	var m0: int = w.reserve["madera"]
	check(w.cmd_build([], Vector2i(c.x + 3, c.y), "barricada") == "", "barricada instantánea sin personaje")
	check(w.reserve["madera"] == m0 - 2, "paga el costo en madera")
	check(w.cmd_build([], Vector2i(c.x + 4, c.y), "muro_metal") == "sin_personaje", "una obra con tiempo necesita personaje")
	check(w.cmd_build([0], Vector2i(c.x + 4, c.y), "muro_metal") == "", "inicia una obra")
	var i := w.grid.idx(c.x + 4, c.y)
	check(w.grid.blueprints.has(i) and w.grid.blocks[i] == 0, "la obra no bloquea hasta terminar")
	_run(w, 900, func(): return w.grid.piece[i] == "muro_metal")
	check(w.grid.piece[i] == "muro_metal" and w.grid.blocks[i] == 1, "se terminó la obra")
	w.reserve["madera"] = 0
	w.reserve["piedra"] = 0
	w.reserve["metal"] = 0
	check(w.cmd_build([0], Vector2i(c.x + 5, c.y), "muro_madera") == "sin_materiales", "sin materiales no construye")
	# Reparar muro de metal consume metal.
	w.reserve["metal"] = 10
	w.grid.hp[i] = 100.0
	w.cmd_repair([0], Vector2i(c.x + 4, c.y))
	_run(w, 900, func(): return w.grid.hp[i] >= 400.0)
	check(w.grid.hp[i] >= 399.0 and w.reserve["metal"] < 10, "reparar sube la vida y gasta el material de la pieza")

func test_wave() -> void:
	print("oleadas")
	var w := World.new(_data, 11, false, false)
	var warned := [false]
	w.alert.connect(func(t, _l):
		if t.contains("camino"):
			warned[0] = true)
	w.game_time = w.next_wave_t - 10.0
	w.tick()
	check(warned[0], "avisa con anticipación")
	check(w.wave_n == 0, "todavía no llegó")
	w.game_time = w.next_wave_t
	w.tick()
	check(w.wave_n == 1 and w.last_wave_size > 0, "llega la oleada 1 (%d zombies)" % w.last_wave_size)
	check(w.wave_countdown() > 100.0, "se programa la siguiente")
	w.game_time = 16.0 * 60.0
	w._update_fury()
	check(w.swarm.mult_speed[0] > 1.0 and w.swarm.mult_dmg[0] > 1.0, "modo furia sube la velocidad y el daño")

func test_hunger() -> void:
	print("hambre y sed")
	var w := World.new(_data, 13, false, false)
	w.reserve["comida"] = 0
	var hp0 := w.chars[0].hp
	for _t in 60:
		w.tick()
	check(w.is_starving() and w.chars[0].hp < hp0, "sin comida pierden vida")
	w.reserve["comida"] = 10
	w.reserve["agua"] = 10
	w.tick()
	check(not w.is_starving(), "con reserva se recuperan")

func test_map_zombie_chase() -> void:
	print("zombies del mapa")
	var w := _bare_world()
	var ch := w.chars[0]
	ch.pos = Vector2(40.5, 100.5)
	var zi := w.swarm.add("caminante", Vector2(46.5, 100.5), ZombieSwarm.Mode.MAP, Vector2(46.5, 100.5), 3.0)
	var hp0 := ch.hp
	_run(w, 300, func(): return ch.hp < hp0)
	check(ch.hp < hp0, "detecta, persigue y ataca al personaje")
	ch.pos = Vector2(10.5, 10.5)
	for _t in 60:
		w.tick()
	var i := w.swarm.index_of(zi)
	check(i < 0 or w.swarm.state[i] == 0, "pierde el interés si se alejan")

func test_defeat_all_dead() -> void:
	print("derrota por muerte")
	var w := World.new(_data, 15, false, false)
	for c in w.chars:
		w._hurt(c, 9999.0)
	check(w.containers.size() == 2, "cada muerto deja un cuerpo saqueable")
	w.tick()
	check(w.is_over and w.over_reason.contains("personajes"), "si mueren todos, derrota")

func test_outpost() -> void:
	print("puestos avanzados")
	var w := World.new(_data, 21, false, false)
	check(w.sites.size() >= 3, "hay sitios fundables (%d)" % w.sites.size())
	var s: Dictionary = w.sites[0]
	var cell := w.world_cell(s["pos"])
	check(w.grid.can_build(cell + Vector2i(2, 0), "muro_madera") == "fuera_de_radio", "antes de fundar no se construye ahí")
	w.chars[0].pos = s["pos"] + Vector2(3, 0)
	w.swarm.add("caminante", s["pos"] + Vector2(4, 2), ZombieSwarm.Mode.MAP, s["pos"] + Vector2(4, 2), 0.0)
	var mad0: int = w.reserve["madera"]
	var pie0: int = w.reserve["piedra"]
	var met0: int = w.reserve["metal"]
	check(w.cmd_found([0], 0) == "", "se puede ordenar fundar")
	_run(w, 200, func(): return w.chars[0].is_idle())
	check(not s["founded"], "con un zombie cerca no se funda")
	w.swarm.clear()
	w.cmd_found([0], 0)
	_run(w, 200, func(): return s["founded"])
	check(s["founded"] and w.grid.piece[w.grid.idx(cell.x, cell.y)] == "puesto", "se funda sin zombies cerca")
	check(w.reserve["madera"] == mad0 - 18 and w.reserve["piedra"] == pie0 - 10 and w.reserve["metal"] == met0 - 6, "paga el primer costo en 3 materiales")
	check(w.grid.place(cell + Vector2i(2, 0), "muro_madera") == "", "ahora se construye dentro de su radio")
	check(not w.grid.remove(cell), "el puesto no se demuele")
	check(w.in_deposit_zone(s["pos"] + Vector2(1, 0)), "tiene zona de depósito")
	w.grid.damage(w.grid.idx(cell.x, cell.y), 99999.0)
	check(not s["founded"] and not w.is_over, "si cae no hay derrota y se pierde el sitio")

func test_save_load() -> void:
	print("guardar y cargar")
	var w := World.new(_data, 31)
	var c := w.grid.central
	w.cmd_build([], Vector2i(c.x + 3, c.y), "barricada")
	w.cmd_build([0], Vector2i(c.x + 4, c.y + 1), "muro_metal")
	w.inventory.append("bate")
	w.reserve["comida"] = 7
	w.chars[1].pos = Vector2(c) + Vector2(20, 0)
	w.chars[1].loot = {"madera": 5}
	for _t in 90:
		w.tick()
	var d := WorldSave.to_dict(w)
	var json := JSON.stringify(d)
	var d2: Variant = JSON.parse_string(json)
	var w2 := WorldSave.from_dict(_data, d2)
	check(absf(w2.game_time - w.game_time) < 0.001, "tiempo de juego")
	var same_res := true
	for k in w.reserve:
		if absf(float(w.reserve[k]) - float(w2.reserve.get(k, -999))) > 0.001:
			same_res = false
	check(same_res, "reserva")
	check(w2.inventory == w.inventory, "inventario")
	check(w2.chars.size() == w.chars.size() and w2.chars[1].loot.get("madera", 0) == 5, "personajes y mochila")
	check(w2.swarm.count == w.swarm.count, "zombies (%d)" % w2.swarm.count)
	check(w2.containers.size() == w.containers.size(), "contenedores")
	check(w2.buildings.size() == w.buildings.size(), "edificios")
	var same := true
	for i in w.grid.piece.size():
		if w.grid.piece[i] != w2.grid.piece[i]:
			same = false
	check(same, "piezas de la grilla")
	check(w2.grid.blueprints.size() == w.grid.blueprints.size(), "obras en curso")
	check(w2.explored == w.explored, "mapa explorado")
	for _t in 60:
		w2.tick()
	check(not w2.is_over and w2.game_time > w.game_time, "la partida cargada sigue andando")

func test_operator_skill_and_retreat() -> void:
	print("habilidad de operador y retroceso")
	var w := World.new(_data, 41, false, false)
	w.chars[0].manejo_defensas = 0
	w.chars[1].manejo_defensas = 3
	check(w.operator_multiplier(w.chars[1]) > w.operator_multiplier(w.chars[0]), "más manejo de defensas, más daño de la torre")
	# Retroceso: un personaje herido con un zombie encima se aleja.
	var ch := w.chars[0]
	ch.weapon = ""
	ch.pos = Vector2(40.5, 100.5)
	ch.hp = ch.max_hp * 0.3
	w.swarm.add("caminante", ch.pos + Vector2(1.0, 0.0), ZombieSwarm.Mode.MAP, ch.pos + Vector2(1.0, 0.0), 0.0)
	var d0 := ch.pos.distance_to(w.swarm.pos[0])
	for _t in 20:
		w.tick()
	check(ch.order["type"] == "move" or ch.pos.distance_to(w.swarm.pos[0]) > d0 - 0.2 or ch.pos.x < 40.5, "se aleja del zombie cuando está herido")

func test_operator_tower() -> void:
	print("torre con operador")
	var w := World.new(_data, 17, false, false)
	var c := w.grid.central
	w.chars[0].weapon = ""
	w.chars[1].weapon = ""
	w.grid.place(Vector2i(c.x + 3, c.y + 3), "torre_vigia")
	w.swarm.add("caminante", Vector2(c.x + 9.5, c.y + 3.5))
	for _t in 120:
		w.tick()
	check(w.swarm.count == 1 and w.swarm.hp[0] == 50.0, "sin operador no dispara")
	check(w.cmd_operate(0, Vector2i(c.x + 3, c.y + 3)) == "", "se puede ocupar el puesto")
	var killed := _run(w, 900, func(): return w.swarm.count == 0)
	check(w.swarm.count == 0 and killed < 900, "con operador dispara y mata")

func test_attack_move() -> void:
	print("atacar en movimiento")
	var w := World.new(_data, 43, false, false)
	var ch := w.chars[0]
	ch.pos = Vector2(w.grid.central.x + 2.5, w.grid.central.y + 0.5)
	var dest := ch.pos + Vector2(18.0, 0.0)
	w.swarm.add("caminante", ch.pos + Vector2(8.0, 0.0), ZombieSwarm.Mode.MAP, ch.pos + Vector2(8.0, 0.0), 0.0)
	w.cmd_attack_move([0], dest)
	_run(w, 600, func(): return ch.is_idle() and w.swarm.count == 0)
	check(w.swarm.count == 0, "abate zombies que cruza en el camino")
	check(ch.pos.distance_to(dest) < 0.8, "y continúa hasta el destino final (%.2f)" % ch.pos.distance_to(dest))

func test_shotgun_knockback_demolish_and_traps() -> void:
	print("escopeta en cono, demolición y desgaste de trampa")
	var w := World.new(_data, 47, false, false)
	var ch := w.chars[1] # Companero domina escopeta
	w.inventory.append("escopeta")
	check(w.cmd_equip(1, "escopeta") == "", "compañero equipa escopeta")
	ch.ammo["cartuchos"] = 4
	ch.pos = Vector2(50.5, 50.5)
	w.swarm.add("caminante", ch.pos + Vector2(2.5, 0.0), ZombieSwarm.Mode.MAP, ch.pos + Vector2(2.5, 0.0), 0.0)
	w.swarm.add("caminante", ch.pos + Vector2(2.8, 0.5), ZombieSwarm.Mode.MAP, ch.pos + Vector2(2.8, 0.5), 0.0)
	var x0_a := w.swarm.pos[0].x
	var x0_b := w.swarm.pos[1].x
	w._fire(ch, w.swarm.uid[0], w.weapon_stats(ch))
	check(w.swarm.hp[0] < 50.0 and w.swarm.hp[1] < 50.0, "el cono de escopeta daña a múltiples objetivos")
	check(w.swarm.pos[0].x > x0_a and w.swarm.pos[1].x > x0_b, "la escopeta empuja hacia atrás")
	# Reembolso de demolición: 100% en obra sin terminar, 50% proporcional en pieza construida
	var c := w.grid.central
	var bp_cell := Vector2i(c.x + 3, c.y + 1)
	var m0: int = w.reserve["metal"]
	check(w.cmd_build([0], bp_cell, "muro_metal") == "", "inicia obra para demoler")
	check(w.cmd_demolish(bp_cell), "demuele obra en curso")
	check(w.reserve["metal"] == m0, "demoler obra sin terminar devuelve 100% de recursos")
	var wall_cell := Vector2i(c.x + 3, c.y - 1)
	w.grid.place(wall_cell, "muro_madera")
	var m1: int = w.reserve["madera"]
	check(w.cmd_demolish(wall_cell), "demuele muro sano")
	check(w.reserve["madera"] > m1, "demoler pieza construida devuelve madera")
	# Desgaste de trampa al activarse
	var trap_cell := Vector2i(c.x + 5, c.y)
	w.grid.place(trap_cell, "trampa_pinchos")
	var ti := w.grid.idx(trap_cell.x, trap_cell.y)
	var thp0 := w.grid.hp[ti]
	_bait(w)
	w.swarm.add("caminante", Vector2(trap_cell.x + 2.5, trap_cell.y + 0.5))
	_run(w, 400, func(): return w.grid.hp[ti] < thp0)
	check(w.grid.hp[ti] < thp0, "la trampa pierde durabilidad al dañar zombies")

func test_repair_damaged_and_tower_cover() -> void:
	print("reparación en cadena y cobertura en torre")
	var w := World.new(_data, 53, false, false)
	var c := w.grid.central
	var c1 := Vector2i(c.x + 2, c.y)
	var c2 := Vector2i(c.x + 2, c.y + 1)
	w.grid.place(c1, "muro_madera")
	w.grid.place(c2, "muro_madera")
	var i1 := w.grid.idx(c1.x, c1.y)
	var i2 := w.grid.idx(c2.x, c2.y)
	w.grid.hp[i1] = 60.0
	w.grid.hp[i2] = 60.0
	w.reserve["madera"] = 50
	check(w.cmd_repair_damaged([0]) == "", "inicia reparación en cadena")
	_run(w, 900, func(): return w.grid.hp[i1] >= 120.0 and w.grid.hp[i2] >= 120.0)
	check(w.grid.hp[i1] >= 119.0 and w.grid.hp[i2] >= 119.0, "repara todas las estructuras dañadas en secuencia")
	# Operador dentro de torre vigía queda protegido de golpes cuerpo a cuerpo directos
	var tc := Vector2i(c.x - 3, c.y)
	w.grid.place(tc, "torre_vigia")
	w.chars[1].pos = Vector2(tc) + Vector2(0.5, 0.5)
	w.cmd_operate(1, tc)
	w.tick()
	var hp_op0 := w.chars[1].hp
	w.swarm.add("caminante", Vector2(tc) + Vector2(1.1, 0.5))
	for _k in 60:
		w.tick()
	check(is_equal_approx(w.chars[1].hp, hp_op0), "el operador dentro de la torre no recibe golpes directos")

func test_three_materials_upgrade_and_wire() -> void:
	print("3 materiales, mejora en sitio y alambre de púas")
	var w := World.new(_data, 59, false, false)
	var c := w.grid.central
	var wc := Vector2i(c.x + 2, c.y)
	w.reserve["madera"] = 50
	w.reserve["piedra"] = 50
	w.reserve["metal"] = 50
	check(w.cmd_build([0], wc, "muro_madera") == "", "construye muro de madera")
	var wi := w.grid.idx(wc.x, wc.y)
	check(w.cmd_upgrade([0], wc) == "", "inicia mejora de madera a hormigón")
	check(w.grid.piece[wi] == "muro_madera" and w.grid.blocks[wi] == 1, "mantiene el muro bloqueando durante la mejora")
	_run(w, 300, func(): return w.grid.piece[wi] == "muro_piedra")
	check(w.grid.piece[wi] == "muro_piedra" and is_equal_approx(w.grid.hp[wi], 260.0), "completa mejora a hormigón con vida completa")
	check(w.cmd_upgrade([0], wc) == "", "inicia mejora de hormigón a metal")
	_run(w, 300, func(): return w.grid.piece[wi] == "muro_metal")
	check(w.grid.piece[wi] == "muro_metal" and is_equal_approx(w.grid.hp[wi], 450.0), "completa mejora a metal")
	check(w.cmd_upgrade([0], wc) == "nivel_maximo", "metal ya está en nivel máximo")
	# Barricadas de 3 materiales existen y son construibles
	check(w.grid.place(Vector2i(c.x + 3, c.y), "barricada_piedra") == "", "coloca barricada de hormigón")
	check(w.grid.place(Vector2i(c.x + 4, c.y), "barricada_metal") == "", "coloca barricada de metal")
	# Alambre de púas ralentiza al zombie que pasa
	var ac := Vector2i(c.x + 6, c.y)
	check(w.grid.place(ac, "alambre_puas") == "", "coloca alambre de púas")
	_bait(w, 5.5)
	w.swarm.clear()
	w.swarm.add("corredor", Vector2(ac.x + 2.2, ac.y + 0.5))
	_run(w, 240, func(): return w.swarm.count > 0 and w.swarm.slow_t[0] > 0.0)
	check(w.swarm.count > 0 and w.swarm.slow_t[0] > 0.0, "el alambre de púas ralentiza al zombie que lo cruza")

func test_expanded_map_and_assets_manifest() -> void:
	print("mapa ampliado y manifiesto de assets 3D")
	var w := World.new(_data, 61)
	check(w.grid.width >= 256 and w.grid.height >= 256, "mapa de 256x256 o mayor (%dx%d)" % [w.grid.width, w.grid.height])
	check(w.sites.size() >= 6, "múltiples sitios de puestos (%d)" % w.sites.size())
	check(w.recruits.size() >= 4, "reclutas en distintos cuadrantes (%d)" % w.recruits.size())
	check(w.data["mapa"].get("carreteras", []).size() >= 4, "red de carreteras configurada")
	var tipos := {}
	for b in w.buildings:
		tipos[b["lugar"]] = true
	check(tipos.size() >= 7, "variedad de tipos de edificios (%d)" % tipos.size())
	var assets: Dictionary = w.data.get("assets", {})
	var piezas_ref: Dictionary = assets.get("piezas", {})
	var edif_ref: Dictionary = assets.get("edificios", {})
	var all_p := true
	for pd in w.data["piezas"]:
		if not piezas_ref.has(pd["id"]):
			all_p = false
	check(all_p and piezas_ref.has("central") and piezas_ref.has("puesto"), "manifiesto de assets cubre todas las piezas")
	var all_e := true
	for ld in w.data["lugares"]["lugares"]:
		if not edif_ref.has(ld["id"]):
			all_e = false
	check(all_e, "manifiesto de assets cubre todos los edificios")

func test_guard_stance_and_directional_waves() -> void:
	print("guardia y oleadas direccionales")
	var w := World.new(_data, 67, false, false)
	var ch := w.chars[0]
	ch.weapon = ""
	ch.pos = Vector2(50.5, 50.5)
	ch.hp = ch.max_hp * 0.3
	w.cmd_hold([0])
	check(ch.order["type"] == "hold", "ordena mantener posición de guardia")
	w.swarm.add("caminante", ch.pos + Vector2(0.9, 0.0), ZombieSwarm.Mode.MAP, ch.pos + Vector2(0.9, 0.0), 0.0)
	var p0 := ch.pos
	for _t in 20:
		w.tick()
	check(ch.order["type"] == "hold" and ch.pos.distance_to(p0) < 0.05, "en guardia no retrocede aunque esté herido")
	# Salir de torre vigía con cmd_hold
	var tc := Vector2i(w.grid.central.x + 3, w.grid.central.y)
	w.grid.place(tc, "torre_vigia")
	var c1 := w.chars[1]
	c1.pos = Vector2(tc) + Vector2(0.5, 0.5)
	w.cmd_operate(1, tc)
	w.tick()
	check(w.grid.operators.has(w.grid.idx(tc.x, tc.y)), "ocupa torre antes de bajar")
	w.cmd_hold([1])
	check(not w.grid.operators.has(w.grid.idx(tc.x, tc.y)) and c1.order["type"] == "hold", "guardia baja al operador de la torre")
	# Oleada direccional y guardado
	w.swarm.clear()
	var origin0 := w.wave_origin_pos()
	var ang0 := w.next_wave_angle
	var dir_txt := w.wave_direction_name()
	check(dir_txt != "", "calcula dirección cardinal de la oleada (%s)" % dir_txt)
	var alerted := [""]
	w.alert.connect(func(t, _l): alerted[0] = t)
	w.game_time = w.next_wave_t
	w.tick()
	check(w.swarm.count > 0 and alerted[0].contains(dir_txt), "alerta y genera la oleada desde el sector %s" % dir_txt)
	var d_avg := 0.0
	for i in w.swarm.count:
		d_avg += w.swarm.pos[i].distance_to(origin0)
	d_avg /= float(w.swarm.count)
	check(d_avg < w._ring_radius * 0.95, "zombies agrupados cerca del origen de oleada (dist %.1f)" % d_avg)
	var dsave := WorldSave.to_dict(w)
	var w2 := WorldSave.from_dict(_data, dsave)
	check(is_equal_approx(w2.next_wave_angle, w.next_wave_angle) and not is_equal_approx(ang0, w.next_wave_angle), "persiste el ángulo de la próxima oleada")

func test_defense_upgrades_and_trap_events() -> void:
	print("mejora de torres/torretas, shot_kind y eventos de trampa")
	var w := World.new(_data, 71, false, false)
	var c := w.grid.central
	w.reserve["madera"] = 120
	w.reserve["piedra"] = 120
	w.reserve["metal"] = 120
	var tc := Vector2i(c.x + 2, c.y)
	var uc := Vector2i(c.x + 4, c.y)
	check(w.grid.place(tc, "torre_vigia") == "", "coloca torre vigía")
	check(w.grid.place(uc, "torreta") == "", "coloca torreta automática")
	check(w.cmd_upgrade([0], tc) == "", "inicia mejora torre vigía -> atalaya")
	_run(w, 300, func(): return w.grid.piece[w.grid.idx(tc.x, tc.y)] == "torre_vigia_piedra")
	check(w.grid.piece[w.grid.idx(tc.x, tc.y)] == "torre_vigia_piedra", "completa mejora a atalaya de hormigón")
	check(w.cmd_upgrade([0], uc) == "", "inicia mejora torreta -> pesada")
	_run(w, 300, func(): return w.grid.piece[w.grid.idx(uc.x, uc.y)] == "torreta_pesada")
	check(w.grid.piece[w.grid.idx(uc.x, uc.y)] == "torreta_pesada", "completa mejora a torreta pesada")
	var shots := []
	w.shot_kind.connect(func(_a, _b, k): shots.append(k))
	w.swarm.add("corredor", Vector2(uc.x + 2.5, uc.y + 0.5))
	_run(w, 90, func(): return shots.size() > 0)
	check(shots.has("turret"), "torreta pesada emite shot_kind=turret")
	# Eventos y muertes por trampas + guardado
	w.swarm.clear()
	var trap_hits := [0]
	w.trap_triggered.connect(func(_p): trap_hits[0] += 1)
	var pc := Vector2i(c.x + 6, c.y)
	check(w.grid.place(pc, "trampa_metal") == "", "coloca pinchos de acero")
	_bait(w, 5.5)
	w.swarm.add("corredor", Vector2(pc.x + 1.6, pc.y + 0.5))
	_run(w, 240, func(): return w.swarm.trap_kills > 0)
	check(trap_hits[0] > 0 and w.swarm.trap_kills > 0, "trampa emite evento trap_triggered y registra trap_kills")
	var w2 := WorldSave.from_dict(_data, WorldSave.to_dict(w))
	check(w2.swarm.trap_kills == w.swarm.trap_kills, "persiste trap_kills en WorldSave")

func test_rivers_bridges_and_building_walls() -> void:
	print("ríos, puentes y muros de edificios")
	var w := World.new(_data, 81)
	var g := w.grid
	check(g.terrain[g.idx(72, 46)] == Grid.TERRAIN_WATER and g.is_terrain_blocked(g.idx(72, 46)), "río bloquea paso y construcción")
	check(w.nav.is_point_solid(Vector2i(72, 46)), "río es sólido para pathfinding")
	check(g.terrain[g.idx(74, 126)] == Grid.TERRAIN_BRIDGE and not g.is_terrain_blocked(g.idx(74, 126)), "puente habilita cruce sobre el río")
	check(not w.nav.is_point_solid(Vector2i(74, 126)), "puente transitable en nav")
	check(g.can_build(Vector2i(72, 46), "barricada") != "", "no permite construir sobre terreno bloqueado/río")
	var b0: Dictionary = w.buildings[0]
	var r: Rect2i = b0["rect"]
	var wall_cell := Vector2i(r.position.x, r.position.y)
	var door_cell := WorldMapGen._doorway_exit_cell(r, int(b0.get("facing", 0))) - Grid.rot_to_dir(int(b0.get("facing", 0)))
	check(g.terrain[g.idx(wall_cell.x, wall_cell.y)] == Grid.TERRAIN_WALL, "borde de edificio queda como muro sólido")
	check(g.terrain[g.idx(door_cell.x, door_cell.y)] == Grid.TERRAIN_OPEN, "edificio mantiene puerta abierta según su facing")

func test_day_night_cycle_and_floodlight() -> void:
	print("ciclo día/noche y foco de luz")
	var w := _bare_world()
	check(not w.is_night() and w.day_number() == 1, "inicia de día en Día 1")
	var changed := [false]
	w.day_changed.connect(func(night_now, _d): changed[0] = night_now)
	var dur := float(w.bal["ciclo_dia"]["duracion_segundos"])
	w.day_time = dur * 0.72
	w.tick()
	check(w.is_night() and changed[0], "cambia a noche y emite señal day_changed")
	check(w.swarm.mult_speed[0] > 1.05 and w.swarm.mult_dmg[0] > 1.05, "zombies aceleran y pegan más de noche")
	var c := w.grid.central
	var fc := Vector2i(c.x + 11, c.y)
	w.grid.place(fc, "foco")
	for _t in 8:
		w.tick()
	check(w.cell_visible(Vector2i(fc.x + 6, fc.y)), "foco mantiene visibilidad alrededor durante la noche")

func test_boss_wave_and_reanimation() -> void:
	print("oleadas de jefe titán y reanimación de cuerpos")
	var w := World.new(_data, 83, false, false)
	w.wave_n = 3 # próxima es la 4 (jefe_desde_oleada = 4)
	w.game_time = w.next_wave_t
	w.tick()
	var titan_uid := -1
	for i in w.swarm.count:
		if w.swarm.is_boss(i):
			titan_uid = w.swarm.uid[i]
			break
	check(titan_uid >= 0, "oleada 4 genera jefe titán")
	w.swarm.damage_uid(titan_uid, 99999.0)
	w.tick()
	var has_boss_drop := false
	for cid in w.containers:
		if w.containers[cid].body_name.contains("Titán"):
			has_boss_drop = true
			break
	check(has_boss_drop, "al caer el titán deja contenedor de botín especial")
	# Reanimación de cuerpo caído
	w.swarm.clear()
	w._hurt(w.chars[0], 9999.0)
	var body_cont: LootContainer = null
	for cid in w.containers:
		if w.containers[cid].is_body and w.containers[cid].body_name == w.chars[0].char_name:
			body_cont = w.containers[cid]
			break
	check(body_cont != null and body_cont.reanimate_in > 0.0, "cuerpo caído programa reanimación")
	body_cont.reanimate_in = 0.01
	w.tick()
	check(w.swarm.count == 1 and w.swarm.type_ids[w.swarm.kind[0]] == "corredor", "cuerpo sin saquear se reanima como corredor")

func test_ammo_bench_turret_ammo_unequip_and_queue() -> void:
	print("banco de munición, consumo en torretas, desequipar y cola de órdenes")
	var w := World.new(_data, 89, false, false)
	w.reserve["madera"] = 80
	w.reserve["piedra"] = 80
	w.reserve["metal"] = 80
	check(w.cmd_craft_ammo("balas_pistola") == "requiere_banco", "no fabrica munición sin Banco de munición")
	var c := w.grid.central
	check(w.grid.place(Vector2i(c.x + 2, c.y), "mesa_municion") == "" and w.has_ammo_bench(), "coloca Banco de munición")
	var b0: int = w.reserve.get("balas_pistola", 0)
	check(w.cmd_craft_ammo("balas_pistola") == "", "fabrica balas de pistola")
	check(w.reserve["balas_pistola"] == b0 + 12, "suma munición fabricada a la reserva")
	# Desequipar y soltar carga
	check(w.cmd_unequip(0, "arma") == "" and w.chars[0].weapon == "" and w.inventory.has("pistola"), "desequipa arma al inventario común")
	w.chars[0].loot = {"madera": 5}
	check(w.cmd_drop_loot(0, "madera", 3) and w.chars[0].loot.get("madera", 0) == 2, "suelta carga de la mochila")
	# Cola de órdenes
	var p1 := Vector2(c) + Vector2(6.5, 0.5)
	var p2 := Vector2(c) + Vector2(6.5, 5.5)
	w.cmd_move([1], p1, false)
	w.cmd_move([1], p2, true)
	check(w.chars[1].order_queue.size() == 1, "encola orden secundaria con queue=true")
	_run(w, 600, func(): return w.chars[1].is_idle())
	check(w.chars[1].pos.distance_to(p2) < 0.8, "completa órdenes en secuencia hasta el destino final")
	# Consumo opcional de munición en torreta
	var tc := Vector2i(c.x + 3, c.y + 1)
	w.grid.place(tc, "torreta")
	var prev_cost: int = int(w.grid.defs["torreta"].get("consumo_municion", 0))
	w.grid.defs["torreta"]["consumo_municion"] = 2
	w.reserve["balas_pistola"] = 10
	w.swarm.add("caminante", Vector2(tc.x + 2.5, tc.y + 0.5))
	_run(w, 90, func(): return w.reserve["balas_pistola"] < 10)
	check(w.reserve["balas_pistola"] == 8, "torreta con consumo_municion descuenta balas de la reserva")
	w.grid.defs["torreta"]["consumo_municion"] = prev_cost

func test_communities_diplomacy_trade_and_raids() -> void:
	print("comunidades IA, trueque, regalos, reclutamiento y combate hostil")
	var w := World.new(_data, 97)
	check(w.communities.size() >= 3, "carga comunidades aliada, neutral y hostil (%d)" % w.communities.size())
	var neutral_idx := -1
	var hostile_idx := -1
	for cm in w.communities:
		if cm["faction"] == "neutral":
			neutral_idx = cm["idx"]
		elif cm["faction"] == "hostil":
			hostile_idx = cm["idx"]
	check(neutral_idx >= 0 and hostile_idx >= 0, "hay comunidad neutral y hostil")
	var ncomm: Dictionary = w.communities[neutral_idx]
	check(w.cmd_trade(neutral_idx, 0) == "muy_lejos", "trueque exige personaje cerca")
	w.chars[0].pos = ncomm["pos"] + Vector2(1.5, 0.0)
	w.reserve["madera"] = 120
	w.reserve["piedra"] = 120
	w.reserve["metal"] = 120
	w.reserve["comida"] = 40
	var rifle_before: int = w.reserve.get("balas_rifle", 0)
	check(w.cmd_trade(neutral_idx, 0) == "" and w.reserve.get("balas_rifle", 0) > rifle_before, "realiza trueque con comunidad neutral")
	check(w.cmd_gift_community(neutral_idx) == "" and w.cmd_gift_community(neutral_idx) == "", "regala recursos para subir relación")
	check(ncomm["faction"] == "aliada", "comunidad neutral pasa a aliada al subir relación")
	var chars_before := w.chars.size()
	check(w.cmd_recruit_community(neutral_idx) == "" and w.chars.size() == chars_before + 1, "recluta aliado de comunidad amiga")
	# Desmantelar campamento hostil eliminando sus guardias
	var hcomm: Dictionary = w.communities[hostile_idx]
	for npc in w.npcs.duplicate():
		if npc["cid"] == hostile_idx and npc["alive"]:
			w._damage_npc(npc["id"], 9999.0, 0)
	check(not hcomm["alive"], "desmantela campamento hostil al caer sus guardias")

func test_world_save_v2() -> void:
	print("guardado WorldSave v2 completo")
	var w := World.new(_data, 101)
	w.day_time = 180.0
	w._was_night = w.is_night()
	w.cmd_move([0], w.central_pos() + Vector2(4, 0), false)
	w.cmd_move([0], w.central_pos() + Vector2(8, 0), true)
	var d := WorldSave.to_dict(w, {"hotbar": ["foco"]})
	check(int(d["v"]) == 2 and d.has("ui"), "serializa versión 2 y estado de UI")
	var w2 := WorldSave.from_dict(_data, JSON.parse_string(JSON.stringify(d)))
	check(absf(w2.day_time - w.day_time) < 0.01 and w2.is_night() == w.is_night(), "persiste ciclo día/noche")
	check(w2.communities.size() == w.communities.size() and w2.npcs.size() == w.npcs.size(), "persiste comunidades IA y NPCs")
	check(w2.chars[0].order_queue.size() == 1, "persiste cola de órdenes")
	check(w2.grid.terrain[w2.grid.idx(72, 46)] == Grid.TERRAIN_WATER, "reconstruye terreno de ríos al cargar")

func test_manual_combat_and_movement() -> void:
	print("combate manual, apuntado, oclusión y movimiento directo")
	var w := World.new(_data, 107, false, false)
	var ch := w.chars[0]
	ch.pos = Vector2(50.5, 50.5)
	ch.weapon = "pistola"
	ch.ammo = {"balas_pistola": 10}
	w.chars[1].pos = Vector2(10.5, 10.5)
	w.set_manual_control(0, Vector2.ZERO)
	var z_uid := w.swarm.add("caminante", ch.pos + Vector2(3.5, 0.0), ZombieSwarm.Mode.MAP, ch.pos + Vector2(3.5, 0.0), 0.0)
	var z_hp0 := w.swarm.hp[w.swarm.index_of(z_uid)]
	for _t in 12:
		w.tick()
	check(w.swarm.index_of(z_uid) >= 0 and is_equal_approx(w.swarm.hp[w.swarm.index_of(z_uid)], z_hp0) and ch.ammo.get("balas_pistola", 0) == 10,
		"personaje bajo control manual no dispara automáticamente")
	# Disparo manual fallido (apuntando al lado contrario)
	check(w.cmd_manual_fire(0, ch.pos + Vector2(-5.0, 0.0)) == "", "disparo manual al vacío consume turno")
	check(ch.ammo.get("balas_pistola", 0) == 9 and is_equal_approx(w.swarm.hp[w.swarm.index_of(z_uid)], z_hp0),
		"disparo desviado gasta bala y no daña al zombie")
	# Esperar enfriamiento y apuntar directo al zombie
	ch.cooldown = 0.0
	var zp := w.swarm.pos[w.swarm.index_of(z_uid)]
	check(w.cmd_manual_fire(0, zp) == "", "disparo manual apuntado al zombie")
	check(w.swarm.index_of(z_uid) < 0 or w.swarm.hp[w.swarm.index_of(z_uid)] < z_hp0,
		"disparo manual en la línea de mira impacta al zombie")
	# Muro de edificio bloquea bala manual
	var z2 := w.swarm.add("caminante", ch.pos + Vector2(0.0, 4.0), ZombieSwarm.Mode.MAP, ch.pos + Vector2(0.0, 4.0), 0.0)
	var z2_hp0 := w.swarm.hp[w.swarm.index_of(z2)]
	w.grid.set_terrain(Vector2i(50, 52), Grid.TERRAIN_WALL)
	ch.cooldown = 0.0
	w.cmd_manual_fire(0, w.swarm.pos[w.swarm.index_of(z2)])
	check(is_equal_approx(w.swarm.hp[w.swarm.index_of(z2)], z2_hp0), "pared de edificio bloquea disparo manual")
	# Movimiento directo con colisión
	w.grid.set_terrain(Vector2i(52, 50), Grid.TERRAIN_WATER)
	w._sync_nav_terrain()
	var x0 := ch.pos.x
	w.set_manual_control(0, Vector2.RIGHT)
	for _t in 15:
		w.tick()
	check(ch.pos.x > x0 and ch.pos.x < 52.0, "movimiento directo avanza hacia la derecha y respeta agua sólida")
	w.set_manual_control(0, Vector2.ZERO)

func test_follow_and_combat_mode() -> void:
	print("seguimiento de compañeros y modo mele/distancia")
	var w := World.new(_data, 113, false, false)
	var leader := w.chars[0]
	var follower := w.chars[1]
	leader.pos = Vector2(50.5, 50.5)
	leader.weapon = ""
	w.set_manual_control(0, Vector2.ZERO)
	follower.pos = Vector2(58.5, 50.5)
	follower.weapon = "pistola"
	follower.ammo = {"balas_pistola": 10}
	w.cmd_follow(1, 0)
	_run(w, 240, func(): return follower.pos.distance_to(leader.pos) <= World.FOLLOW_DIST + 0.45)
	check(follower.pos.distance_to(leader.pos) <= World.FOLLOW_DIST + 0.45, "el compañero alcanza y mantiene distancia ~1.5 del principal (%.2f)" % follower.pos.distance_to(leader.pos))
	# En modo mele no gasta munición al atacar zombies cercanos
	w.cmd_set_prefer_melee(1, true)
	check(w.weapon_stats(follower)["municion"] == "", "en modo mele weapon_stats no usa munición")
	var z_uid := w.swarm.add("caminante", follower.pos + Vector2(0.9, 0.0), ZombieSwarm.Mode.MAP, follower.pos + Vector2(0.9, 0.0), 0.0)
	var z_hp0 := w.swarm.hp[w.swarm.index_of(z_uid)]
	for _t in 35:
		w.tick()
	check(follower.ammo.get("balas_pistola", 0) == 10 and (w.swarm.index_of(z_uid) < 0 or w.swarm.hp[w.swarm.index_of(z_uid)] < z_hp0),
		"seguidor en modo mele daña zombies sin gastar munición")
	# En modo distancia dispara usando arma y munición
	w.cmd_set_prefer_melee(1, false)
	check(w.weapon_stats(follower)["municion"] == "balas_pistola", "en modo distancia usa su arma con munición")
	w.swarm.add("caminante", follower.pos + Vector2(4.0, 0.0), ZombieSwarm.Mode.MAP, follower.pos + Vector2(4.0, 0.0), 0.0)
	_run(w, 60, func(): return follower.ammo.get("balas_pistola", 0) < 10)
	check(follower.ammo.get("balas_pistola", 0) < 10, "seguidor en modo distancia dispara a zombies al alcance")
	# Persistencia en WorldSave
	w.cmd_set_prefer_melee(1, true)
	var w2 := WorldSave.from_dict(_data, WorldSave.to_dict(w))
	check(w2.chars[1].follow_id == 0 and w2.chars[1].prefer_melee == true, "WorldSave persiste follow_id y prefer_melee")

func test_stamina_dodge_and_noise() -> void:
	print("estamina, sprint, esquive y ruido de armas")
	var w := World.new(_data, 127, false, false)
	var ch := w.chars[0]
	ch.pos = Vector2(50.5, 50.5)
	ch.weapon = "arco"
	ch.ammo = {"flechas": 5}
	var st0 := ch.stamina
	w.set_manual_control(0, Vector2.RIGHT, true)
	for _t in 10:
		w.tick()
	check(ch.stamina < st0 and ch.pos.x > 50.5, "esprintar consume estamina y acelera el desplazamiento")
	w.set_manual_control(0, Vector2.ZERO, false)
	var err := w.cmd_dodge(0, Vector2.RIGHT)
	check(err == "" and ch.dodge_t > 0.0, "esquivar activa impulso y consume estamina")
	var hp_before := ch.hp
	var z_near := w.swarm.add("caminante", ch.pos + Vector2(0.4, 0.0), ZombieSwarm.Mode.MAP, ch.pos + Vector2(0.4, 0.0), 0.0)
	for _t in 3:
		w.tick()
	check(is_equal_approx(ch.hp, hp_before), "esquivar evita daño cuerpo a cuerpo durante la maniobra")
	w.swarm.damage_uid(z_near, 9999.0)
	# Sigilo del arco vs ruido de escopeta
	var noise_hits := [0]
	w.noise_emitted.connect(func(_o, _r): noise_hits[0] += 1)
	var z_map := w.swarm.add("caminante", ch.pos + Vector2(18.0, 0.0), ZombieSwarm.Mode.MAP, ch.pos + Vector2(18.0, 0.0), 0.0)
	var zi := w.swarm.index_of(z_map)
	ch.cooldown = 0.0
	w.cmd_manual_fire(0, ch.pos + Vector2(5.0, 0.0))
	check(w.swarm.state[zi] == 0 and noise_hits[0] == 0, "disparar arco es sigiloso y no alerta zombies a 18 tiles")
	ch.weapon = "escopeta"
	ch.ammo = {"cartuchos": 4}
	ch.cooldown = 0.0
	w.cmd_manual_fire(0, ch.pos + Vector2(5.0, 0.0))
	check(w.swarm.state[zi] == 1 and w.swarm.alert_t[zi] > 0.0 and noise_hits[0] == 1, "disparar escopeta alerta zombies del mapa en su radio de ruido")

func test_loot_tables_and_zone_progression() -> void:
	print("tablas de botín y progresión por zona")
	var lug_by_id: Dictionary = {}
	for l in _data["lugares"]["lugares"]:
		lug_by_id[l["id"]] = l
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# 1. Casa en zona tier 1: debe poder soltar arco y flechas, pero nunca tier 3 endgame
	var saw_arco := false
	var saw_flechas := false
	var saw_tier3_in_casa := false
	for _i in 180:
		var c := LootContainer.new()
		Loot.roll(c, lug_by_id["casa"], _data["lugares"], _data["equipo"], rng, 1)
		if "arco" in c.items:
			saw_arco = true
		if c.ammo.get("flechas", 0) > 0:
			saw_flechas = true
		for it in c.items:
			if it in ["armadura_militar", "mochila_militar", "rifle"]:
				saw_tier3_in_casa = true
	check(saw_arco and saw_flechas, "casas civiles ahora pueden soltar arco y flechas")
	check(not saw_tier3_in_casa, "casas de zona tier 1 nunca sueltan equipo militar tier 3")
	# 2. Garantías temáticas por edificio
	var guar_map := {
		"hospital": "medicina",
		"farmacia": "medicina",
		"supermercado": "comida",
		"ferreteria": "madera",
		"taller_gasolinera": "metal",
		"almacen": "piedra",
	}
	var all_guar_ok := true
	for lid in guar_map:
		var res_key: String = guar_map[lid]
		for _j in 20:
			var cg := LootContainer.new()
			Loot.roll(cg, lug_by_id[lid], _data["lugares"], _data["equipo"], rng, 1)
			if cg.resources.get(res_key, 0) <= 0:
				all_guar_ok = false
				break
	for _k in 20:
		var cc := LootContainer.new()
		Loot.roll(cc, lug_by_id["comisaria"], _data["lugares"], _data["equipo"], rng, 2)
		if cc.ammo.is_empty():
			all_guar_ok = false
			break
	check(all_guar_ok, "cada edificio temático garantiza su recurso o munición clave")
	# 3. Depósito militar en zona tier 3: suelta equipo T2/T3 y escala cantidades frente a tier 1
	var saw_mil_t3 := false
	var total_t1 := 0
	var total_t3 := 0
	for _m in 80:
		var c1 := LootContainer.new()
		Loot.roll(c1, lug_by_id["deposito_militar"], _data["lugares"], _data["equipo"], rng, 1)
		for k in c1.resources:
			total_t1 += int(c1.resources[k])
		for a in c1.ammo:
			total_t1 += int(c1.ammo[a])
		var c3 := LootContainer.new()
		Loot.roll(c3, lug_by_id["deposito_militar"], _data["lugares"], _data["equipo"], rng, 3)
		for k in c3.resources:
			total_t3 += int(c3.resources[k])
		for a in c3.ammo:
			total_t3 += int(c3.ammo[a])
		for it in c3.items:
			if it in ["rifle", "armadura_militar", "mochila_militar"]:
				saw_mil_t3 = true
	check(saw_mil_t3, "depósito militar en zona tier 3 suelta armamento y equipo tier 3")
	check(total_t3 > total_t1, "zona tier 3 genera más cantidad y tiradas de botín que zona tier 1")
	# 4. WorldSave conserva zone_tier de contenedores
	var w := World.new(_data, 99)
	var has_t2_or_t3 := false
	for c in w.containers.values():
		if c.zone_tier >= 2:
			has_t2_or_t3 = true
			break
	check(has_t2_or_t3, "el mapa genera contenedores con zone_tier >= 2 en POIs peligrosos")
	if not w.containers.is_empty():
		var first_id: int = w.containers.keys()[0]
		w.containers[first_id].zone_tier = 3
		var w2 := WorldSave.from_dict(_data, WorldSave.to_dict(w))
		check(w2.containers[first_id].zone_tier == 3, "WorldSave persiste zone_tier de cada contenedor")

func test_expanded_weapons_and_noise() -> void:
	print("catálogo ampliado de armas y ruido desde JSON")
	var w := World.new(_data, 204, false, false)
	check(w.chars[0].weapon == "pistola" and w.chars[1].weapon == "escopeta", "personajes iniciales conservan pistola y escopeta base")
	check(_data["equipo"]["armas"].size() >= 19, "catálogo ampliado contiene todas las armas nuevas")
	for a in _data["equipo"]["armas"]:
		check(a.has("ruido") and a.has("nombre") and a.has("tier"), "arma %s tiene ruido, nombre y tier en JSON" % a["id"])
	# Pistola silenciada usa ruido=3.5 desde JSON y no alerta zombie a 8 tiles; revólver (ruido=18) sí alerta
	var ch := w.chars[0]
	ch.pos = Vector2(50.5, 50.5)
	ch.weapon = "pistola_silenciada"
	ch.ammo = {"balas_pistola": 6}
	var st_sil := w.weapon_stats(ch)
	check(is_equal_approx(float(st_sil["ruido"]), 3.5) and w._shot_fx_kind(st_sil) == "silenced", "pistola_silenciada lee ruido=3.5 del JSON y emite FX silencioso")
	var noise_rings := [0]
	w.noise_emitted.connect(func(_o, _r): noise_rings[0] += 1)
	var z_mid := w.swarm.add("caminante", ch.pos + Vector2(8.0, 0.0), ZombieSwarm.Mode.MAP, ch.pos + Vector2(8.0, 0.0), 0.0)
	var zi := w.swarm.index_of(z_mid)
	ch.cooldown = 0.0
	w.cmd_manual_fire(0, ch.pos + Vector2(0.0, 5.0))
	check(w.swarm.state[zi] == 0 and noise_rings[0] == 0, "pistola silenciada no alerta zombie a 8 tiles ni emite onda ruidosa")
	ch.weapon = "revolver"
	ch.cooldown = 0.0
	w.cmd_manual_fire(0, ch.pos + Vector2(0.0, 5.0))
	check(w.swarm.state[zi] == 1 and noise_rings[0] == 1, "revólver alerta zombie a 8 tiles según su ruido en JSON")
	# Ballesta sigilosa (ruido 0)
	ch.weapon = "ballesta"
	ch.ammo = {"flechas": 4}
	var st_xb := w.weapon_stats(ch)
	check(is_equal_approx(float(st_xb["ruido"]), 0.0) and w._shot_fx_kind(st_xb) == "bow", "ballesta es sigilosa (ruido 0)")
	# Escopeta táctica con múltiples perdigones y empuje
	var c1 := w.chars[1]
	c1.pos = Vector2(55.5, 55.5)
	c1.weapon = "escopeta_tactica"
	c1.ammo = {"cartuchos": 4}
	var za := w.swarm.add("caminante", c1.pos + Vector2(2.5, -0.4), ZombieSwarm.Mode.MAP, c1.pos + Vector2(2.5, -0.4), 0.0)
	var zb := w.swarm.add("caminante", c1.pos + Vector2(2.7, 0.4), ZombieSwarm.Mode.MAP, c1.pos + Vector2(2.7, 0.4), 0.0)
	c1.cooldown = 0.0
	w.cmd_manual_fire(1, c1.pos + Vector2(3.0, 0.0))
	check(w.swarm.hp[w.swarm.index_of(za)] < 50.0 and w.swarm.hp[w.swarm.index_of(zb)] < 50.0, "escopeta táctica impacta en cono a varios objetivos")
	# Nuevas armas aparecen en sus respectivos edificios/tiers
	var lug_by_id: Dictionary = {}
	for l in _data["lugares"]["lugares"]:
		lug_by_id[l["id"]] = l
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var seen_pol := {}
	var seen_mil := {}
	for _i in 250:
		var cp := LootContainer.new()
		Loot.roll(cp, lug_by_id["comisaria"], _data["lugares"], _data["equipo"], rng, 2)
		for it in cp.items:
			seen_pol[it] = true
		var cm := LootContainer.new()
		Loot.roll(cm, lug_by_id["deposito_militar"], _data["lugares"], _data["equipo"], rng, 3)
		for it in cm.items:
			seen_mil[it] = true
	check(seen_pol.has("pistola_silenciada") or seen_pol.has("revolver") or seen_pol.has("carabina"), "comisaría suelta armas nuevas Tier 2")
	check(seen_mil.has("rifle_asalto") or seen_mil.has("escopeta_tactica"), "depósito militar Tier 3 suelta armas nuevas Tier 3")

func test_fatigue_and_encumbrance() -> void:
	print("fatiga al correr y penalización de movimiento al >= 80% de carga")
	var w := World.new(_data, 129, false, false)
	for x in range(48, 66):
		for y in range(49, 54):
			w.grid.set_terrain(Vector2i(x, y), Grid.TERRAIN_OPEN)
	w._sync_nav_terrain()
	var ch := w.chars[0]
	ch.pos = Vector2(50.5, 50.5)
	ch.weapon = ""
	ch.armor = ""
	ch.pack = ""
	ch.loot = {}
	ch.ammo = {}
	ch.fatigue = 0.0
	ch.stamina = ch.max_stamina
	# 1. Correr (sprint) gasta estamina, acumula fatiga y reduce el máximo efectivo de estamina
	w.set_manual_control(0, Vector2.RIGHT, true)
	for _t in 90:
		w.tick()
	var fat_after_sprint := ch.fatigue
	check(fat_after_sprint > 1.0, "esprintar acumula fatiga en el personaje")
	check(w.effective_max_stamina(ch) < ch.max_stamina, "la fatiga reduce la estamina máxima recuperable")
	# Al detenerse, la estamina regenerada queda limitada por la estamina máxima efectiva
	w.set_manual_control(0, Vector2.ZERO, false)
	for _t in 180:
		w.tick()
	check(ch.stamina <= w.effective_max_stamina(ch) + 0.05, "la estamina no regenera por encima del tope reducido por fatiga")
	# 2. Descansar en base recupera fatiga mucho más rápido que fuera de base
	ch.fatigue = 30.0   # tras el sprint casi no queda fatiga: partimos de un valor alto para poder comparar
	var fat_out_before := ch.fatigue
	for _t in 60:
		w.tick()
	var rec_outside := fat_out_before - ch.fatigue
	ch.pos = Vector2(w.grid.central) + Vector2(1.5, 2.5)
	var fat_base_before := ch.fatigue
	for _t in 60:
		w.tick()
	var rec_inside := fat_base_before - ch.fatigue
	check(rec_inside > rec_outside * 3.0, "descansar en base recupera fatiga mucho más rápido que fuera")
	# 3. Curar alivia fatiga y WorldSave la persiste
	ch.fatigue = 40.0
	ch.hp = ch.max_hp * 0.5
	w.reserve["medicina"] = 5
	w.cmd_heal(0)
	check(ch.fatigue < 25.0, "curar con medicina también alivia fatiga")
	var w2 := WorldSave.from_dict(_data, WorldSave.to_dict(w))
	check(is_equal_approx(w2.chars[0].fatigue, ch.fatigue), "WorldSave persiste la fatiga del personaje")
	# 4. Penalización de movimiento al alcanzar 80% de carga
	ch.pos = Vector2(50.5, 50.5)
	ch.fatigue = 0.0
	ch.stamina = ch.max_stamina
	ch.loot = {"madera": 40} # 8.0 / 20.0 = 40%
	check(not w.is_encumbered(ch) and is_equal_approx(w.encumbrance_speed_mul(ch), 1.0), "por debajo del 80% no hay penalización de movimiento")
	var x0_light := ch.pos.x
	w.set_manual_control(0, Vector2.RIGHT, false)
	for _t in 20:
		w.tick()
	var dist_light := ch.pos.x - x0_light
	w.set_manual_control(0, Vector2.ZERO, false)
	ch.pos = Vector2(50.5, 50.5)
	ch.loot = {"madera": 80} # 16.0 / 20.0 = 80%
	check(w.is_encumbered(ch) and w.encumbrance_speed_mul(ch) < 0.80, "al llegar al 80% se activa sobrecarga y baja la velocidad")
	var x0_heavy := ch.pos.x
	w.set_manual_control(0, Vector2.RIGHT, false)
	for _t in 20:
		w.tick()
	var dist_heavy := ch.pos.x - x0_heavy
	w.set_manual_control(0, Vector2.ZERO, false)
	check(dist_heavy < dist_light * 0.80, "control manual se mueve más lento con >= 80% de carga")
	# 5. Penalización también aplica a órdenes automáticas (_walk)
	var c1 := w.chars[1]
	c1.weapon = ""
	c1.armor = ""
	c1.pack = ""
	c1.ammo = {}
	c1.loot = {}
	c1.pos = Vector2(50.5, 52.5)
	w.cmd_move([1], Vector2(62.5, 52.5))
	for _t in 25:
		w.tick()
	var auto_light := c1.pos.x - 50.5
	c1.pos = Vector2(50.5, 52.5)
	c1.loot = {"madera": 90} # 18.0 / 20.0 = 90%
	w.cmd_move([1], Vector2(62.5, 52.5))
	for _t in 25:
		w.tick()
	var auto_heavy := c1.pos.x - 50.5
	check(auto_heavy < auto_light * 0.80, "órdenes de movimiento también aplican penalización al >= 80% de carga")

func test_bugfixes_ai_los_blueprints_and_map() -> void:
	print("regresión de mapa, obras destructibles, línea de visión, torres, saqueadores y NPCs")
	# 1. Mapa: Puente del Oeste en tierra firme, keepout de reclutas/edificios, zombies fuera de edificios y campo de costos cubriendo anillo
	var w_map := World.new(_data, 303)
	for st in w_map.sites:
		var sc := w_map.world_cell(st["pos"])
		check(w_map.grid.terrain[w_map.grid.idx(sc.x, sc.y)] != Grid.TERRAIN_WATER, "sitio %s no cae sobre agua" % st["nombre"])
		check(w_map.grid.walkable_for_characters(w_map.grid.idx(sc.x, sc.y)), "sitio %s es transitable" % st["nombre"])
	for r in w_map.recruits:
		var rc := w_map.cell_of(r["pos"])
		var rec_blocked := false
		for b in w_map.buildings:
			if (b["rect"] as Rect2i).grow(1).has_point(rc):
				rec_blocked = true
				break
		check(not rec_blocked, "recluta %d no queda encerrado por edificios" % r["id"])
	var zombies_in_bld := 0
	for zi in w_map.swarm.count:
		var zc := w_map.cell_of(w_map.swarm.pos[zi])
		for b in w_map.buildings:
			if (b["rect"] as Rect2i).has_point(zc):
				zombies_in_bld += 1
				break
	check(zombies_in_bld == 0, "ningún zombie de mapa spawnea encerrado dentro de un edificio")
	var wop := w_map.wave_origin_pos()
	check(w_map.field.in_window(int(wop.x), int(wop.y)), "ventana de CostField cubre el anillo de oleadas")

	# 2. Obras (blueprints) tienen vida y son destruidas por zombies; persistencia en WorldSave
	var w := _bare_world()
	var c := w.grid.central
	var bp_cell := Vector2i(c.x + 2, c.y)
	w.reserve["madera"] = 50
	w.grid.start_blueprint(bp_cell, "muro_madera")
	var bp_idx := w.grid.idx(bp_cell.x, bp_cell.y)
	var bp_hp0: float = float(w.grid.blueprints[bp_idx]["hp"])
	check(is_equal_approx(bp_hp0, maxf(float(w.grid.defs["muro_madera"]["vida"]) * w.grid.obra_vida_rel, 10.0)), "obra inicia con vida proporcional configurada")
	var w_bp_save := WorldSave.from_dict(_data, WorldSave.to_dict(w))
	check(is_equal_approx(float(w_bp_save.grid.blueprints[bp_idx]["hp"]), bp_hp0), "WorldSave persiste vida de obra en construcción")
	_bait(w)
	w.swarm.add("caminante", Vector2(bp_cell) + Vector2(2.8, 0.5))
	var bp_ticks := _run(w, 600, func(): return not w.grid.blueprints.has(bp_idx) or float(w.grid.blueprints[bp_idx]["hp"]) < bp_hp0)
	check(bp_ticks < 600, "zombies dañan obras en construcción al pasar por encima camino al personaje")

	# 3. Zombies no atacan a NPCs ocultos en niebla; solo cuando son visibles para el jugador
	var wn := _bare_world()
	wn.communities.append({"idx": 0, "id": "test_ally", "nombre": "Aliados", "faction": "aliada", "pos": Vector2(60.5, 60.5),
		"radio": 6.0, "hp": 300.0, "max_hp": 300.0, "alive": true, "rel": 80, "ofertas": [], "botin": {}, "recruited": false, "raid_t": 999.0})
	var npc_id := wn._spawn_npc(0, Vector2(60.5, 60.5), Vector2(60.5, 60.5), "aliada", false)
	var comm_hits := [0]
	wn.community_updated.connect(func(_cidx): comm_hits[0] += 1)
	wn.swarm.add("caminante", Vector2(61.0, 60.5), ZombieSwarm.Mode.MAP, Vector2(61.0, 60.5), 0.0)
	for _t in 30:
		wn.tick()
	check(is_equal_approx(wn.npcs[0]["hp"], wn.npcs[0]["max_hp"]), "zombies no atacan a NPCs ocultos fuera de visión")
	wn.chars[0].pos = Vector2(56.5, 60.5)
	wn._update_fog()
	_run(wn, 60, func(): return wn.npcs[0]["hp"] < wn.npcs[0]["max_hp"])
	check(wn.npcs[0]["id"] == npc_id and wn.npcs[0]["hp"] < wn.npcs[0]["max_hp"] and comm_hits[0] > 0, "al entrar en visión zombies dañan al NPC y emiten community_updated")

	# 4. TERRAIN_WALL bloquea torretas y disparo automático de personajes, y _do_attack rodea paredes
	var wl := _bare_world()
	var lc := wl.grid.central
	wl.grid.place(Vector2i(lc.x + 2, lc.y), "torreta")
	wl.grid.set_terrain(Vector2i(lc.x + 4, lc.y), Grid.TERRAIN_WALL)
	wl._sync_nav_terrain()
	var z_wall := wl.swarm.add("caminante", Vector2(lc.x + 5.5, lc.y + 0.5), ZombieSwarm.Mode.MAP, Vector2(lc.x + 5.5, lc.y + 0.5), 0.0)
	var zw_hp0 := wl.swarm.hp[wl.swarm.index_of(z_wall)]
	for _t in 30:
		wl.tick()
	check(is_equal_approx(wl.swarm.hp[wl.swarm.index_of(z_wall)], zw_hp0), "torreta no dispara a través de TERRAIN_WALL")
	var ch := wl.chars[0]
	ch.pos = Vector2(50.5, 50.5)
	ch.weapon = "pistola"
	ch.ammo = {"balas_pistola": 10}
	wl.grid.set_terrain(Vector2i(52, 50), Grid.TERRAIN_WALL)
	wl._sync_nav_terrain()
	var z_ch := wl.swarm.add("caminante", Vector2(54.5, 50.5), ZombieSwarm.Mode.MAP, Vector2(54.5, 50.5), 0.0)
	wl.manual_control_id = -1
	wl.cmd_hold([0])
	for _t in 20:
		wl.tick()
	check(ch.ammo.get("balas_pistola", 0) == 10, "personaje en guardia no dispara a través de TERRAIN_WALL")
	wl.cmd_attack([0], z_ch)
	for _t in 60:
		wl.tick()
	check(absf(ch.pos.y - 50.5) > 0.25, "orden de ataque rodea TERRAIN_WALL en lugar de quedar trabado")

	# 5. _assign saca al operador de la celda sólida de la torre al recibir otra orden
	var wt := _bare_world()
	var tw := Vector2i(wt.grid.central.x + 2, wt.grid.central.y)
	wt.grid.place(tw, "torre_vigia")
	var tw_i := wt.grid.idx(tw.x, tw.y)
	wt.chars[0].pos = Vector2(tw) + Vector2(0.5, 0.5)
	wt.grid.operators[tw_i] = 0
	wt.chars[0].set_order({"type": "operate", "i": tw_i}, true)
	wt.cmd_move([0], Vector2(tw.x + 4, tw.y))
	check(not wt.nav.is_point_solid(wt.cell_of(wt.chars[0].pos)), "cambiar orden saca al operador fuera del tile sólido de la torre")

	# 6. Saqueador no dispara a la central atravesando muros; ataca el muro que bloquea el tiro
	var wr := _bare_world()
	var rc_c := wr.grid.central
	wr.communities.append({"idx": 0, "id": "raiders", "nombre": "Saqueadores", "faction": "hostil", "pos": Vector2(rc_c.x + 12, rc_c.y),
		"radio": 6.0, "hp": 500.0, "max_hp": 500.0, "alive": true, "rel": -100, "ofertas": [], "botin": {}, "recruited": false, "raid_t": 999.0})
	var wall_c := Vector2i(rc_c.x + 3, rc_c.y)
	wr.grid.place(wall_c, "muro_madera")
	var wall_i := wr.grid.idx(wall_c.x, wall_c.y)
	var wall_hp0 := wr.grid.hp[wall_i]
	wr._spawn_npc(0, Vector2(rc_c.x + 5.5, rc_c.y + 0.5), Vector2(rc_c.x + 12, rc_c.y), "hostil", true)
	for _t in 45:
		wr.tick()
	check(is_equal_approx(wr.grid.hp[wr.grid.central_idx], 1500.0), "saqueador no daña la base central atravesando muros")
	check(wr.grid.hp[wall_i] < wall_hp0, "saqueador dispara contra el muro del jugador que bloquea la línea de tiro")

func test_7d2d_construction_and_resources() -> void:
	print("construcción estilo 7D2D, 3 recursos, marcos, forja, desalojo y nodos del mapa")
	var w := World.new(_data, 311, false, false)
	var c := w.grid.central
	w.reserve["madera"] = 60
	w.reserve["piedra"] = 60
	w.reserve["metal"] = 60

	# 1. Marco de madera instantáneo con reembolso 100% intacto y mejora Marco -> Madera -> Hormigón -> Metal
	var fc := Vector2i(c.x + 2, c.y)
	var mad0: int = w.reserve["madera"]
	check(w.cmd_build([], fc, "marco_madera") == "", "coloca marco de madera instantáneo")
	check(w.reserve["madera"] == mad0 - 1, "marco de madera cuesta 1 madera")
	check(w.cmd_demolish(fc) and w.reserve["madera"] == mad0, "demoler marco intacto devuelve 100% de madera")
	check(w.cmd_build([], fc, "marco_madera") == "", "vuelve a colocar marco de madera")
	var fi := w.grid.idx(fc.x, fc.y)
	check(w.cmd_upgrade([0], fc) == "", "mejora marco_madera -> muro_madera")
	_run(w, 120, func(): return w.grid.piece[fi] == "muro_madera")
	check(w.grid.piece[fi] == "muro_madera", "completa mejora de marco a muro de madera")

	# 2. Reparar antes de mejorar + reparación por material principal
	w.grid.damage(fi, 30.0)
	check(w.cmd_upgrade([0], fc) == "requiere_reparar", "no permite mejorar pieza dañada sin reparar antes")
	var mad_rep0: int = w.reserve["madera"]
	w.cmd_repair([0], fc)
	_run(w, 240, func(): return w.grid.hp[fi] >= w.grid.max_hp("muro_madera") - 0.1)
	check(w.reserve["madera"] < mad_rep0 and w.cmd_upgrade([0], fc) == "", "repara con madera y habilita mejora")

	# Reparar pieza de metal falla si falta metal, aunque haya madera/piedra
	var mc := Vector2i(c.x + 3, c.y + 1)
	w.grid.place(mc, "muro_metal")
	var mi := w.grid.idx(mc.x, mc.y)
	w.grid.damage(mi, 250.0)
	var saved_metal: int = w.reserve["metal"]
	w.reserve["metal"] = 0
	w.chars[0].repair_acc = 0.0
	w.cmd_repair([0], mc)
	_run(w, 120, func(): return w.chars[0].is_idle())
	check(w.grid.hp[mi] < w.grid.max_hp("muro_metal"), "sin metal no completa reparación de muro metálico")
	w.reserve["metal"] = saved_metal

	# 3. Desalojo de unidades al completar una pieza bloqueante
	var ec := Vector2i(c.x + 4, c.y)
	w.chars[1].pos = Vector2(ec) + Vector2(0.5, 0.5)
	var z_evict := w.swarm.add("caminante", Vector2(ec) + Vector2(0.5, 0.5))
	check(w.cmd_build([], ec, "muro_madera") == "", "construye muro donde había unidades")
	check(w.cell_of(w.chars[1].pos) != ec, "desaloja al superviviente del tile sólido construido")
	var ezi := w.swarm.index_of(z_evict)
	check(ezi >= 0 and w.cell_of(w.swarm.pos[ezi]) != ec, "desaloja al zombie del tile sólido construido")

	# 4. Brecha sucia en CostField al dañar muro bloqueante
	var bi := w.grid.idx(ec.x, ec.y)
	w._recompute_field()
	var ver0 := w.field.version
	w.grid.damage(bi, 40.0)
	check(w.grid.field_dirty, "dañar pieza bloqueante marca brecha sucia en CostField")
	for _t in 48:
		w.tick()
	check(not w.grid.field_dirty and w.field.version >= ver0, "tick limpia field_dirty recalculando CostField")

	# 5. Forja artesanal produce metal, puerta reforzada, cuchillas y concertina reforzada
	var fgc := Vector2i(c.x - 2, c.y)
	check(w.grid.place(fgc, "forja") == "", "coloca forja artesanal")
	var met_before: int = w.reserve["metal"]
	var fi_fg := w.grid.idx(fgc.x, fgc.y)
	w._producers[fi_fg] = 31.99
	w.tick()
	check(w.reserve["metal"] == met_before + 1, "forja artesanal produce metal")
	check(w.grid.place(Vector2i(c.x - 2, c.y + 1), "puerta_piedra") == "", "coloca puerta reforzada (piedra)")
	var ktc := Vector2i(c.x + 6, c.y)
	check(w.grid.place(ktc, "trampa_cuchillas") == "", "coloca trampa de cuchillas")
	_bait(w, 5.5)
	w.swarm.add("bruto", Vector2(ktc) + Vector2(1.6, 0.5))
	var kti := w.swarm.count - 1
	var bhp0 := w.swarm.hp[kti]
	_run(w, 120, func(): return w.swarm.slow_t[kti] > 0.0)
	check(w.swarm.hp[kti] < bhp0 and w.swarm.slow_t[kti] > 0.0, "trampa de cuchillas daña y ralentiza zombies")
	var arc := Vector2i(c.x + 7, c.y)
	check(w.grid.place(arc, "alambre_reforzado") == "", "coloca concertina reforzada")

	# 6. Nodos de recursos en mapa: recolección a mochila + persistencia WorldSave
	var wm := World.new(_data, 317)
	check(wm.resource_nodes.size() >= 30, "mapa genera nodos de madera/piedra/metal (%d)" % wm.resource_nodes.size())
	var target_nid := -1
	for nid in wm.resource_nodes:
		target_nid = int(nid)
		break
	var node: Dictionary = wm.resource_nodes[target_nid]
	var amt0: int = int(node["amount"])
	var nkind := str(node["kind"])
	wm.chars[0].pos = node["pos"] + Vector2(1.0, 0.0)
	wm.chars[0].loot.clear()
	wm.cmd_gather([0], target_nid)
	_run(wm, 150, func(): return wm.chars[0].loot.get(nkind, 0) > 0)
	check(wm.chars[0].loot.get(nkind, 0) > 0 and int(wm.resource_nodes[target_nid]["amount"]) < amt0, "cmd_gather extrae recurso del nodo hacia la mochila")
	var wm_save := WorldSave.from_dict(_data, JSON.parse_string(JSON.stringify(WorldSave.to_dict(wm))))
	check(wm_save.resource_nodes.size() == wm.resource_nodes.size() and int(wm_save.resource_nodes[target_nid]["amount"]) == int(wm.resource_nodes[target_nid]["amount"]), "WorldSave persiste nodos de recursos y su cantidad")

func test_bugfixes_saves_operators_repair_and_bounds() -> void:
	print("regresión: WorldSave UIDs zombies, operadores, reparación sin material, no_restock y bordes")

	# 1. WorldSave preserva UIDs de zombies tras swap-remove y actualiza _next_uid
	var ws := _bare_world()
	var u1 := ws.swarm.add("caminante", Vector2(40.5, 40.5))
	var u2 := ws.swarm.add("caminante", Vector2(41.5, 40.5))
	var u3 := ws.swarm.add("caminante", Vector2(42.5, 40.5))
	ws.swarm.damage_uid(u1, 9999.0)
	var ws2 := WorldSave.from_dict(_data, JSON.parse_string(JSON.stringify(WorldSave.to_dict(ws))))
	check(ws2.swarm.count == 2 and ws2.swarm.index_of(u1) == -1, "WorldSave elimina zombie muerto sin reindexar UIDs")
	var i2 := ws2.swarm.index_of(u2)
	var i3 := ws2.swarm.index_of(u3)
	check(i2 >= 0 and i3 >= 0 and i2 != i3 and ws2.swarm._next_uid > maxi(u2, u3), "WorldSave preserva UIDs desordenados y _next_uid")

	# 2. Operadores: persistencia en slot > 0, anti-duplicado, salida por cola y cmd_demolish
	var wo := _bare_world()
	var tc := Vector2i(wo.grid.central.x + 3, wo.grid.central.y)
	var ti := wo.grid.idx(tc.x, tc.y)
	wo.grid.place(tc, "torre_vigia")
	wo.chars[1].pos = Vector2(tc) + Vector2(1.0, 0.5)
	wo.chars[0].pos = Vector2(tc) + Vector2(2.0, 0.5)
	check(wo.cmd_operate(1, tc) == "", "asigna operador en slot 1")
	_run(wo, 60, func(): return wo.grid.operators.get(ti, -1) == 1)
	check(wo.grid.operators.get(ti, -1) == 1, "operador slot 1 ocupa la torre")
	var wo_save := WorldSave.from_dict(_data, JSON.parse_string(JSON.stringify(WorldSave.to_dict(wo))))
	check(wo_save.grid.operators.get(ti, -1) == 1, "WorldSave conserva operador en slot >= 1")
	check(wo.cmd_operate(0, tc) == "ocupado", "impide asignar segundo operador a torre ocupada")
	var tc2 := Vector2i(tc.x, tc.y + 2)
	var ti2 := wo.grid.idx(tc2.x, tc2.y)
	wo.grid.place(tc2, "torre_vigia")
	wo.chars[0].pos = Vector2(tc2) + Vector2(1.2, 0.5)
	var c2 := Character.new()
	c2.id = 2
	c2.char_name = "Extra"
	c2.pos = Vector2(tc2) + Vector2(1.4, 0.5)
	wo.chars.append(c2)
	wo._deposit_t[2] = World.DEPOSIT_EVERY
	check(wo.cmd_operate(0, tc2) == "" and wo.cmd_operate(2, tc2) == "", "encola dos aspirantes antes de llegar a torre libre")
	_run(wo, 60, func(): return wo.grid.operators.has(ti2) and wo.chars[2].is_idle())
	check(wo.grid.operators.get(ti2, -1) == 0 and wo.chars[2].is_idle(), "solo el primer aspirante ocupa la torre; el segundo aborta sin sobreescribir")
	wo.cmd_move([1], Vector2(tc.x + 3, tc.y), true)
	wo.tick()
	check(not wo.grid.operators.has(ti) and not wo.nav.is_point_solid(wo.cell_of(wo.chars[1].pos)), "cola de movimiento libera torre y saca al operador del tile sólido")
	wo.chars[0].pos = Vector2(tc) + Vector2(1.0, 0.5)
	check(wo.cmd_operate(0, tc) == "", "reocupa torre para probar demolición")
	_run(wo, 60, func(): return wo.grid.operators.get(ti, -1) == 0)
	check(wo.cmd_demolish(tc), "demuele torre con operador activo")
	check(not wo.grid.operators.has(ti) and wo.chars[0].is_idle() and wo.cell_of(wo.chars[0].pos) != tc, "cmd_demolish libera al operador inmediatamente")

	# 3. Reparación sin material no regala HP parcial
	var wr := _bare_world()
	var rc := Vector2i(wr.grid.central.x + 2, wr.grid.central.y)
	var ri := wr.grid.idx(rc.x, rc.y)
	wr.grid.place(rc, "muro_metal")
	wr.grid.damage(ri, 250.0)
	var hp_damaged := wr.grid.hp[ri]
	wr.reserve["metal"] = 0
	wr.chars[0].pos = Vector2(rc) + Vector2(1.0, 0.5)
	wr.chars[0].repair_acc = 0.0
	wr.cmd_repair([0], rc)
	_run(wr, 90, func(): return wr.chars[0].is_idle())
	check(is_equal_approx(wr.grid.hp[ri], hp_damaged), "reparar con reserva 0 no suma vida gratuita")

	# 4. Botín de campamento hostil marcado no_restock y borrado al vaciarlo
	var wc := World.new(_data, 97)
	var hostile_idx := -1
	for cm in wc.communities:
		if cm["faction"] == "hostil":
			hostile_idx = cm["idx"]
			break
	for npc in wc.npcs.duplicate():
		if npc["cid"] == hostile_idx and npc["alive"]:
			wc._damage_npc(npc["id"], 9999.0, 0)
	var camp_cont: LootContainer = null
	for cont in wc.containers.values():
		if cont.lugar == "deposito_militar" and cont.no_restock:
			camp_cont = cont
			break
	check(camp_cont != null, "campamento hostil derrotado genera contenedor con no_restock = true")
	if camp_cont != null:
		var wc_save := WorldSave.from_dict(_data, JSON.parse_string(JSON.stringify(WorldSave.to_dict(wc))))
		check(wc_save.containers.has(camp_cont.id) and wc_save.containers[camp_cont.id].no_restock, "WorldSave persiste no_restock en contenedores")
		camp_cont.resources = {"metal": 1}
		camp_cont.ammo = {}
		wc.chars[0].loot.clear()
		wc.chars[0].pos = camp_cont.pos
		wc.cmd_loot([0], camp_cont.id)
		_run(wc, 120, func(): return not wc.containers.has(camp_cont.id))
		check(not wc.containers.has(camp_cont.id), "contenedor no_restock se elimina al vaciarse en lugar de reponerse")

	# 5. Clamping de bordes para zombies y consultas de niebla fuera de rango
	var wb := _bare_world()
	wb.swarm.add("caminante", Vector2(0.02, 0.02))
	wb.swarm.add("caminante", Vector2(0.03, 0.03))
	wb.swarm.add("caminante", Vector2(float(wb.grid.width) - 0.02, float(wb.grid.height) - 0.02))
	for _t in 15:
		wb.tick()
	var in_bounds_all := true
	for zi in wb.swarm.count:
		var zp := wb.swarm.pos[zi]
		if zp.x < 0.0 or zp.x >= float(wb.grid.width) or zp.y < 0.0 or zp.y >= float(wb.grid.height):
			in_bounds_all = false
	check(in_bounds_all, "zombies cerca de los bordes del mapa permanecen dentro de límites")
	check(not wb.cell_visible(Vector2i(-1, -1)) and not wb.cell_explored(Vector2i(wb.grid.width, wb.grid.height)), "consultas de niebla fuera de rango devuelven false sin error")

func test_bugfixes_towers_walls_fog_save_config_ff() -> void:
	print("regresión: torres vs saqueadores, muros vs balas, fuego amigo, niebla NPC, guardado y config")

	# 1. Torres y torretas disparan a saqueadores hostiles, pero no atraviesan muros del jugador
	var wt := _bare_world()
	var c := wt.grid.central
	wt.communities.append({"idx": 0, "id": "raiders", "nombre": "Saqueadores", "faction": "hostil", "pos": Vector2(c.x + 12, c.y),
		"radio": 6.0, "hp": 500.0, "max_hp": 500.0, "alive": true, "rel": -100, "ofertas": [], "botin": {}, "recruited": false, "raid_t": 999.0})
	var tc := Vector2i(c.x + 2, c.y)
	wt.grid.place(tc, "torreta")
	var r_id := wt._spawn_npc(0, Vector2(c.x + 6.5, c.y + 0.5), Vector2(c.x + 12, c.y), "hostil", true)
	var r_hp0 := float(wt.npcs[0]["hp"])
	_run(wt, 60, func(): return float(wt.npcs[0]["hp"]) < r_hp0)
	check(float(wt.npcs[0]["hp"]) < r_hp0, "torreta dispara y daña a saqueador hostil")

	# Muro entre torre vigía ocupada y objetivo bloquea la línea de tiro; barricada baja permite disparar
	var wt2 := _bare_world()
	var c2 := wt2.grid.central
	var vtc := Vector2i(c2.x + 2, c2.y)
	wt2.grid.place(vtc, "torre_vigia")
	wt2.chars[0].pos = Vector2(vtc) + Vector2(0.5, 0.5)
	wt2.cmd_operate(0, vtc)
	wt2.tick()
	wt2.grid.place(Vector2i(c2.x + 4, c2.y), "muro_madera")
	var z_behind := wt2.swarm.add("caminante", Vector2(c2.x + 6.5, c2.y + 0.5), ZombieSwarm.Mode.MAP, Vector2(c2.x + 6.5, c2.y + 0.5), 0.0)
	var zb_hp0 := wt2.swarm.hp[wt2.swarm.index_of(z_behind)]
	for _t in 35:
		wt2.tick()
	check(is_equal_approx(wt2.swarm.hp[wt2.swarm.index_of(z_behind)], zb_hp0), "torre vigía no dispara atravesando muro_madera")
	wt2.grid.remove(Vector2i(c2.x + 4, c2.y))
	wt2.grid.place(Vector2i(c2.x + 4, c2.y), "barricada")
	_run(wt2, 60, func(): return wt2.swarm.index_of(z_behind) < 0 or wt2.swarm.hp[wt2.swarm.index_of(z_behind)] < zb_hp0)
	check(wt2.swarm.index_of(z_behind) < 0 or wt2.swarm.hp[wt2.swarm.index_of(z_behind)] < zb_hp0, "torre vigía sí dispara sobre barricada baja")

	# 2. Balas manuales y escopeta no atraviesan muro_madera ni puerta_madera
	var wm := _bare_world()
	var mch := wm.chars[0]
	mch.pos = Vector2(50.5, 50.5)
	mch.weapon = "escopeta"
	mch.ammo = {"cartuchos": 10}
	wm.set_manual_control(0, Vector2.ZERO)
	wm.grid.add_base(Vector2i(50, 50), 10.0)
	wm.grid.place(Vector2i(52, 50), "muro_madera")
	var zm1 := wm.swarm.add("caminante", Vector2(54.5, 50.5), ZombieSwarm.Mode.MAP, Vector2(54.5, 50.5), 0.0)
	var zm_hp0 := wm.swarm.hp[wm.swarm.index_of(zm1)]
	wm.cmd_manual_fire(0, Vector2(54.5, 50.5))
	check(is_equal_approx(wm.swarm.hp[wm.swarm.index_of(zm1)], zm_hp0), "escopeta manual no daña zombies detrás de muro_madera")
	mch.weapon = "pistola"
	mch.ammo = {"balas_pistola": 10}
	mch.cooldown = 0.0
	wm.cmd_manual_fire(0, Vector2(54.5, 50.5))
	check(is_equal_approx(wm.swarm.hp[wm.swarm.index_of(zm1)], zm_hp0), "disparo único manual no atraviesa muro_madera")

	# 3. Sin fuego amigo contra NPCs aliados (ni manual ni automático ni cmd_attack_npc)
	var wf := _bare_world()
	wf.communities.append({"idx": 0, "id": "allies", "nombre": "Refugio", "faction": "aliada", "pos": Vector2(52.5, 50.5),
		"radio": 6.0, "hp": 300.0, "max_hp": 300.0, "alive": true, "rel": 80, "ofertas": [], "botin": {}, "recruited": false, "raid_t": 999.0})
	var ally_id := wf._spawn_npc(0, Vector2(52.5, 50.5), Vector2(52.5, 50.5), "aliada", false)
	var ach := wf.chars[0]
	ach.pos = Vector2(50.5, 50.5)
	ach.weapon = "pistola"
	ach.ammo = {"balas_pistola": 10}
	wf.set_manual_control(0, Vector2.ZERO)
	var ally_hp0 := float(wf.npcs[0]["hp"])
	wf.cmd_manual_fire(0, Vector2(52.5, 50.5))
	ach.weapon = "escopeta"
	ach.ammo = {"cartuchos": 4}
	ach.cooldown = 0.0
	wf.cmd_manual_fire(0, Vector2(52.5, 50.5))
	ach.weapon = ""
	ach.pos = Vector2(51.7, 50.5)
	ach.cooldown = 0.0
	wf.cmd_manual_fire(0, Vector2(52.5, 50.5))
	wf.cmd_attack_npc([0], ally_id)
	check(is_equal_approx(float(wf.npcs[0]["hp"]), ally_hp0) and wf.communities[0]["faction"] == "aliada" and ach.is_idle(), "sin fuego amigo sobre NPCs aliados ni ruptura de alianza")

	# 4. Guardado: retroceso reactivo guarda dest y WorldSave normaliza IDs enteros tras JSON
	var ws := _bare_world()
	var sc0 := ws.chars[0]
	sc0.pos = Vector2(40.5, 100.5)
	sc0.hp = sc0.max_hp * 0.3
	ws.swarm.add("caminante", sc0.pos + Vector2(1.0, 0.0), ZombieSwarm.Mode.MAP, sc0.pos + Vector2(1.0, 0.0), 0.0)
	ws.tick()
	check(sc0.order["type"] == "move" and sc0.order.has("dest"), "retroceso reactivo registra dest en la orden")
	var sc1 := ws.chars[1]
	var tc_save := Vector2i(ws.grid.central.x + 2, ws.grid.central.y)
	ws.grid.place(tc_save, "torre_vigia")
	sc1.pos = Vector2(tc_save) + Vector2(0.5, 0.5)
	ws.cmd_operate(1, tc_save)
	ws.tick()
	var ws_loaded := WorldSave.from_dict(_data, JSON.parse_string(JSON.stringify(WorldSave.to_dict(ws))))
	check(ws_loaded.chars[0].order.has("dest") and typeof(ws_loaded.chars[1].order.get("i", null)) == TYPE_INT, "WorldSave restaura dest de retroceso e índices enteros tras JSON")
	var x_before_retreat := ws_loaded.chars[0].pos.x
	for _t in 10:
		ws_loaded.tick()
	check(ws_loaded.chars[0].pos.x < x_before_retreat, "personaje en retroceso continúa alejándose al cargar partida")

	# 5. Configuracion balance.json respetada: reposicion_botin_pausa_si_hay_personajes_cerca y personajes_iniciales
	var cfg_off := _data.duplicate(true)
	cfg_off["balance"]["exploracion"]["reposicion_botin_pausa_si_hay_personajes_cerca"] = false
	cfg_off["balance"]["comunidad"]["personajes_iniciales"] = 1
	var wcfg := World.new(cfg_off, 55, false, false)
	check(wcfg.chars.size() == 1, "balance.comunidad.personajes_iniciales limita personajes iniciales")
	var cont := LootContainer.new()
	cont.id = 99
	cont.pos = wcfg.chars[0].pos + Vector2(2.0, 0.0)
	cont.lugar = "casa"
	cont.restock_in = 0.05
	wcfg.containers[99] = cont
	for _t in 5:
		wcfg.tick()
	check(cont.restock_in < 0.0, "reposicion_botin_pausa_si_hay_personajes_cerca = false repone botín incluso con personaje cerca")
	check(r_id > 0, "saqueador de prueba asignado correctamente")

func test_bugfixes_tower_fog_lights_save() -> void:
	print("regresión: operador en torre (disparo manual y visión nocturna), foco diurno y guardado dodge_dir/starving")

	# 1. Operador dentro de torre vigía no dispara arma personal manualmente ni gasta munición
	var wt := _bare_world()
	var c := wt.grid.central
	var tc := Vector2i(c.x + 2, c.y)
	wt.grid.place(tc, "torre_vigia")
	var ch := wt.chars[0]
	ch.pos = Vector2(tc) + Vector2(0.5, 0.5)
	ch.weapon = "pistola"
	ch.ammo = {"balas_pistola": 7}
	wt._deposit_t[ch.id] = 0.0   # evita el reabastecimiento en base durante el tick de la prueba
	wt.cmd_operate(0, tc)
	wt.tick()
	check(wt.is_operating(ch), "operador queda activo en torre vigía")
	check(wt.cmd_manual_fire(0, Vector2(tc) + Vector2(4.0, 0.0)) == "en_torre", "cmd_manual_fire devuelve en_torre si opera una torre")
	check(ch.ammo.get("balas_pistola", 0) == 7, "operar torre no gasta munición personal en disparo manual")

	# 2. Operador en torre vigía conserva visión nocturna acorde al alcance de la torre (alcance + 2)
	var dur := float(wt.bal["ciclo_dia"]["duracion_segundos"])
	wt.day_time = dur * 0.72
	wt.tick()
	check(wt.is_night(), "cambia a noche y actualiza niebla inmediatamente")
	wt.cmd_hold([0])
	var far_tc := Vector2i(c.x + 11, c.y)
	check(wt.grid.place(far_tc, "torre_vigia") == "", "coloca torre vigía dentro del radio de base")
	ch.pos = Vector2(far_tc) + Vector2(0.5, 0.5)
	wt.cmd_operate(0, far_tc)
	for _t in 8:
		wt.tick()
	var t_reach := float(wt.grid.defs["torre_vigia"]["alcance"])
	check(wt.is_operating(ch) and wt.cell_visible(Vector2i(far_tc.x + int(t_reach) + 1, far_tc.y)), "operador en torre vigía ve de noche al menos alcance + 2 tiles")

	# 3. Foco de luz ilumina de noche pero NO revela niebla de día
	var wf := _bare_world()
	var fc := Vector2i(wf.grid.central.x + 11, wf.grid.central.y)
	check(wf.grid.place(fc, "foco") == "", "coloca foco dentro del radio de base")
	wf.day_time = dur * 0.1
	for _t in 8:
		wf.tick()
	check(not wf.is_night() and not wf.cell_visible(Vector2i(fc.x + 6, fc.y)), "foco apagado de día no revela niebla")
	wf.day_time = dur * 0.72
	for _t in 8:
		wf.tick()
	check(wf.is_night() and wf.cell_visible(Vector2i(fc.x + 6, fc.y)), "foco encendido de noche revela niebla en su radio")

	# 4. WorldSave persiste dodge_dir y _starving
	var ws := _bare_world()
	ws.chars[0].dodge_dir = Vector2(0.6, -0.8).normalized()
	ws.chars[0].dodge_t = 0.2
	ws._starving = true
	var ws2 := WorldSave.from_dict(_data, JSON.parse_string(JSON.stringify(WorldSave.to_dict(ws))))
	check(ws2.chars[0].dodge_dir.distance_to(ws.chars[0].dodge_dir) < 0.01, "WorldSave persiste dodge_dir")
	check(ws2.is_starving(), "WorldSave persiste estado _starving")

func test_transfer_and_turret_ammo_alerts() -> void:
	print("intercambio entre personajes en campo y alertas de torre/torreta sin munición")

	# 1. Intercambio entre personajes: distancia, dominación, capacidad, transferencia y guardado
	var w := _bare_world()
	var c0 := w.chars[0] # domina cuerpo_a_cuerpo, pistola
	var c1 := w.chars[1] # domina cuerpo_a_cuerpo, escopeta
	c0.pos = Vector2(40.5, 40.5)
	c1.pos = Vector2(50.5, 40.5) # 10 tiles > TRANSFER_DIST
	c0.weapon = "pistola"
	c0.armor = "chaleco_policial"
	c0.pack = ""
	c0.loot = {"madera": 5}
	c0.ammo = {"cartuchos": 6}
	c1.weapon = "escopeta"
	c1.armor = ""
	c1.pack = "mochila_chica"
	c1.loot = {}
	c1.ammo = {}
	check(w.cmd_transfer_cargo(0, 1, "madera", 2) == "muy_lejos_pj", "rechaza intercambio si los personajes están a más de TRANSFER_DIST")
	c1.pos = Vector2(42.5, 40.5) # 2 tiles <= TRANSFER_DIST
	check(w.cmd_transfer_cargo(0, 1, "madera", 3) == "" and c0.loot.get("madera", 0) == 2 and c1.loot.get("madera", 0) == 3,
		"transfiere botín entre personajes cercanos")
	check(w.cmd_transfer_cargo(0, 1, "cartuchos", 6) == "" and not c0.ammo.has("cartuchos") and c1.ammo.get("cartuchos", 0) == 6,
		"transfiere munición completa entre personajes")
	check(w.cmd_transfer_gear(0, 1, "arma") == "no_domina", "impide intercambiar arma si el receptor no domina el tipo")
	c1.weapon = "machete" # cuerpo_a_cuerpo (ambos dominan) -> pero c0 tiene pistola (c1 no domina pistola)
	c0.weapon = "bate"    # cuerpo_a_cuerpo (ambos dominan)
	check(w.cmd_transfer_gear(0, 1, "arma") == "" and c0.weapon == "machete" and c1.weapon == "bate",
		"intercambia armas compatibles entre personajes")
	check(w.cmd_transfer_gear(0, 1, "armadura") == "" and c0.armor == "" and c1.armor == "chaleco_policial",
		"transfiere armadura entre personajes")
	c1.loot = {"madera": 140} # peso alto que requiere mochila_chica
	check(w.cmd_transfer_gear(1, 0, "mochila") == "sin_capacidad", "impide entregar mochila si el emisor superaría su capacidad base")
	c1.loot = {"madera": 10}
	check(w.cmd_transfer_gear(1, 0, "mochila") == "" and c0.pack == "mochila_chica" and c1.pack == "",
		"transfiere mochila cuando la carga restante cabe")
	var w2 := WorldSave.from_dict(_data, JSON.parse_string(JSON.stringify(WorldSave.to_dict(w))))
	check(w2.chars[0].weapon == "machete" and w2.chars[1].armor == "chaleco_policial" and w2.chars[1].ammo.get("cartuchos", 0) == 6,
		"WorldSave persiste equipo y carga intercambiada")

	# 2. Alerta e indicador sin munición en torreta / torre con consumo_municion > 0
	var cfg := _data.duplicate(true)
	for pd in cfg["piezas"]:
		if pd["id"] == "torreta":
			pd["consumo_municion"] = 1
			pd["tipo_municion"] = "balas_pistola"
	var wa := World.new(cfg, 77, false, false)
	for c in wa.chars:
		c.pos = Vector2(3, 3)
		c.weapon = ""
	var cen := wa.grid.central
	var tc := Vector2i(cen.x + 2, cen.y)
	wa.grid.place(tc, "torreta")
	var ti := wa.grid.idx(tc.x, tc.y)
	wa.reserve["balas_pistola"] = 1
	var alerts: Array = []
	wa.alert.connect(func(txt: String, _lvl: int): alerts.append(txt))
	check(not wa.defense_out_of_ammo(ti), "torreta con bala disponible no marca sin munición")
	wa.swarm.add("bruto", Vector2(tc.x + 3.0, tc.y + 0.5), ZombieSwarm.Mode.MAP, Vector2(tc.x + 3.0, tc.y + 0.5), 0.0)
	_run(wa, 45, func(): return wa.defense_out_of_ammo(ti))
	check(wa.defense_out_of_ammo(ti) and wa.reserve.get("balas_pistola", 0) == 0, "torreta gasta la última bala y activa defense_out_of_ammo")
	var no_ammo_alerts_1 := 0
	for a in alerts:
		if "sin munición" in str(a):
			no_ammo_alerts_1 += 1
	check(no_ammo_alerts_1 == 1, "emite una sola alerta al quedarse sin munición")
	for _t in 40:
		wa.tick()
	var no_ammo_alerts_2 := 0
	for a in alerts:
		if "sin munición" in str(a):
			no_ammo_alerts_2 += 1
	check(no_ammo_alerts_2 == 1, "no repite alerta en cada tick mientras sigue vacía")
	wa.reserve["balas_pistola"] = 2
	check(not wa.defense_out_of_ammo(ti), "reponer balas desactiva el aviso 3D de inmediato")
	_run(wa, 45, func(): return wa.reserve.get("balas_pistola", 0) < 2)
	check(wa.reserve.get("balas_pistola", 0) < 2, "torreta vuelve a disparar tras reponer munición")

func test_phase1_sim_bugfixes() -> void:
	print("fase 1: consumo por defecto en defensas, ruido de torretas, cadáveres vacíos, comunidades, reparación y capacidad")

	# 1. Consumo por defecto y emisión de ruido en torreta y torre de vigía
	var w := _bare_world()
	check(int(w.grid.defs["torreta"].get("consumo_municion", 0)) == 1 and str(w.grid.defs["torreta"].get("tipo_municion", "")) == "balas_pistola",
		"torreta consume 1 balas_pistola por defecto")
	check(int(w.grid.defs["torre_vigia"].get("consumo_municion", 0)) == 1 and str(w.grid.defs["torre_vigia"].get("tipo_municion", "")) == "balas_pistola",
		"torre_vigia consume 1 balas_pistola por defecto")
	var c := w.grid.central
	var tc := Vector2i(c.x + 2, c.y)
	w.grid.place(tc, "torreta")
	w.reserve["balas_pistola"] = 5
	var noises: Array = []
	w.noise_emitted.connect(func(_o, r): noises.append(r))
	w.swarm.add("caminante", Vector2(tc.x + 3.0, tc.y + 0.5), ZombieSwarm.Mode.MAP, Vector2(tc.x + 3.0, tc.y + 0.5), 0.0)
	var z_far := w.swarm.add("caminante", Vector2(tc.x + 15.0, tc.y + 0.5), ZombieSwarm.Mode.MAP, Vector2(tc.x + 15.0, tc.y + 0.5), 0.0)
	_run(w, 45, func(): return w.reserve["balas_pistola"] < 5)
	var zfi := w.swarm.index_of(z_far)
	check(w.reserve["balas_pistola"] < 5 and not noises.is_empty() and float(noises[0]) >= 18.0,
		"torreta gasta munición por defecto y emite ruido")
	check(zfi >= 0 and w.swarm.state[zfi] == 1 and w.swarm.alert_t[zfi] > 0.0,
		"ruido de torreta alerta a zombies del mapa dentro de su radio")
	var wt := _bare_world()
	var twc := Vector2i(wt.grid.central.x + 2, wt.grid.central.y)
	wt.grid.place(twc, "torre_vigia")
	var twi := wt.grid.idx(twc.x, twc.y)
	wt.chars[0].pos = Vector2(twc) + Vector2(0.5, 0.5)
	wt.grid.operators[twi] = 0
	wt.chars[0].set_order({"type": "operate", "i": twi}, true)
	wt.reserve["balas_pistola"] = 4
	var tw_noises: Array = []
	wt.noise_emitted.connect(func(_o, r): tw_noises.append(r))
	wt.swarm.add("caminante", Vector2(twc.x + 4.0, twc.y + 0.5), ZombieSwarm.Mode.MAP, Vector2(twc.x + 4.0, twc.y + 0.5), 0.0)
	_run(wt, 45, func(): return wt.reserve["balas_pistola"] < 4)
	check(wt.reserve["balas_pistola"] < 4 and not tw_noises.is_empty(),
		"torre_vigia operada gasta munición por defecto y emite ruido")

	# 2. Limpieza de cadáver vacío al reanimarse (y conservación si tiene botín)
	var wr := _bare_world()
	wr.chars[0].armor = ""
	wr.chars[0].pack = ""
	wr.chars[0].loot = {}
	wr.chars[0].ammo = {}
	wr._hurt(wr.chars[0], 9999.0)
	var empty_body: LootContainer = null
	for cid in wr.containers:
		if wr.containers[cid].is_body and wr.containers[cid].body_name == wr.chars[0].char_name:
			empty_body = wr.containers[cid]
			break
	check(empty_body != null and empty_body.is_empty(), "cadáver sin equipo ni botín inicia vacío")
	empty_body.reanimate_in = 0.01
	wr.tick()
	check(wr.swarm.count == 1 and wr.swarm.type_ids[wr.swarm.kind[0]] == "corredor" and not wr.containers.has(empty_body.id),
		"cadáver vacío se elimina al reanimarse como corredor")

	var wr2 := _bare_world()
	wr2.chars[0].loot = {"madera": 3}
	wr2._hurt(wr2.chars[0], 9999.0)
	var full_body: LootContainer = null
	for cid in wr2.containers:
		if wr2.containers[cid].is_body and wr2.containers[cid].body_name == wr2.chars[0].char_name:
			full_body = wr2.containers[cid]
			break
	full_body.reanimate_in = 0.01
	wr2.tick()
	check(wr2.containers.has(full_body.id) and full_body.reanimate_in < 0.0 and not full_body.is_empty(),
		"cadáver con botín sigue saqueable tras reanimarse")

	# 3. Derrota de comunidades no hostiles (neutral/aliada) y bloqueo de acciones con "destruida"
	var wc := World.new(_data, 98)
	var neutral_idx := -1
	var ally_idx := -1
	for cm in wc.communities:
		if cm["faction"] == "neutral" and neutral_idx < 0:
			neutral_idx = cm["idx"]
		elif cm["faction"] == "aliada" and ally_idx < 0:
			ally_idx = cm["idx"]
	check(neutral_idx >= 0 and ally_idx >= 0, "mundo incluye comunidad neutral y aliada")
	var ncomm: Dictionary = wc.communities[neutral_idx]
	wc.chars[0].pos = ncomm["pos"] + Vector2(1.5, 0.0)
	wc.reserve["madera"] = 120
	wc.reserve["comida"] = 40
	for npc in wc.npcs.duplicate():
		if npc["cid"] == neutral_idx and npc["alive"] and not npc["is_raider"]:
			wc._damage_npc_by_zombie(npc, 9999.0)
	check(not ncomm["alive"] and is_equal_approx(float(ncomm["hp"]), 0.0) and ncomm["faction"] == "neutral",
		"comunidad neutral pasa a alive=false y hp=0 al morir todos sus guardias")
	check(wc.cmd_gift_community(neutral_idx) == "destruida" and wc.cmd_trade(neutral_idx, 0) == "destruida" and wc.cmd_recruit_community(neutral_idx) == "destruida",
		"comunidad destruida rechaza regalos, trueques y reclutamiento")
	var acomm: Dictionary = wc.communities[ally_idx]
	wc.chars[0].pos = acomm["pos"] + Vector2(1.5, 0.0)
	for npc in wc.npcs.duplicate():
		if npc["cid"] == ally_idx and npc["alive"] and not npc["is_raider"]:
			wc._damage_npc_by_zombie(npc, 9999.0)
	check(not acomm["alive"] and is_equal_approx(float(acomm["hp"]), 0.0) and wc.cmd_gift_community(ally_idx) == "destruida",
		"comunidad aliada también marca derrota al perder sus guardias")

	# 4. Reparación con reserva escasa y encadenamiento omitiendo piezas sin material
	var wp := _bare_world()
	var mc := Vector2i(wp.grid.central.x + 2, wp.grid.central.y)
	wp.grid.place(mc, "muro_madera")
	var mi := wp.grid.idx(mc.x, mc.y)
	wp.grid.damage(mi, 70.0) # queda con 50/120 HP
	wp.chars[0].pos = Vector2(mc) + Vector2(1.0, 0.5)
	wp.reserve["madera"] = 1
	wp.cmd_repair([0], mc, false)
	wp.chars[0].repair_acc = 0.8   # después de la orden: set_order reinicia repair_acc
	WorldCharOrders.do_repair(wp, wp.chars[0], 10.0)
	check(wp.reserve["madera"] == 0 and is_equal_approx(wp.chars[0].repair_acc, 0.0) and wp.chars[0].is_idle(),
		"reparación con último material consume lo disponible, limpia repair_acc y termina la orden")
	check(wp.grid.hp[mi] > 50.0 and wp.grid.hp[mi] < 65.0,
		"reparación con saldo limitado aplica solo la fracción pagada (sin HP gratis)")

	var wch := _bare_world()
	var c_met := Vector2i(wch.grid.central.x + 2, wch.grid.central.y)
	var c_mad := Vector2i(wch.grid.central.x + 3, wch.grid.central.y)
	wch.grid.place(c_met, "muro_metal")
	wch.grid.place(c_mad, "muro_madera")
	var i_met := wch.grid.idx(c_met.x, c_met.y)
	var i_mad := wch.grid.idx(c_mad.x, c_mad.y)
	wch.grid.damage(i_met, 300.0)
	wch.grid.damage(i_mad, 40.0)
	wch.reserve["metal"] = 0
	wch.reserve["madera"] = 10
	wch.chars[0].pos = Vector2(c_met) + Vector2(0.0, 1.0)
	check(wch.cmd_repair_damaged([0]) == "", "cmd_repair_damaged inicia reparación en cadena")
	_run(wch, 180, func(): return wch.grid.hp[i_mad] >= wch.grid.max_hp("muro_madera") - 0.1)
	check(wch.grid.hp[i_mad] >= wch.grid.max_hp("muro_madera") - 0.1,
		"reparación en cadena salta pieza sin metal y repara muro de madera con reserva disponible")

	# 5. Validación de capacidad en cmd_equip y cmd_unequip
	var we := _bare_world()
	var ce := we.chars[0]
	ce.weapon = ""
	ce.armor = ""
	ce.pack = "mochila_chica"
	ce.loot = {"madera": 125} # 25.0 > 20.0 base
	check(we.cmd_unequip(0, "mochila") == "sin_capacidad" and ce.pack == "mochila_chica",
		"cmd_unequip rechaza quitar mochila si la carga supera capacidad base")
	we.inventory.append("cartuchera")
	ce.loot = {"madera": 126} # 25.2 > 25.0 con cartuchera
	check(we.cmd_equip(0, "cartuchera") == "sin_capacidad" and ce.pack == "mochila_chica" and we.inventory.has("cartuchera"),
		"cmd_equip rechaza cambiar a mochila más pequeña si no cabe la carga")
	ce.pack = ""
	ce.armor = "chaleco_improvisado" # peso 2
	ce.loot = {"madera": 85} # 17.0 + 2 = 19.0
	we.inventory.append("armadura_militar") # peso 6 -> sería 23.0 > 20.0
	check(we.cmd_equip(0, "armadura_militar") == "sin_capacidad" and ce.armor == "chaleco_improvisado",
		"cmd_equip rechaza equipar armadura más pesada si excede capacidad")
	ce.armor = ""
	ce.weapon = "cuchillo" # peso 1
	ce.loot = {"madera": 90} # 18.0 + 1 = 19.0
	we.inventory.append("maza") # peso 5 -> sería 23.0 > 20.0
	check(we.cmd_equip(0, "maza") == "sin_capacidad" and ce.weapon == "cuchillo",
		"cmd_equip rechaza equipar arma más pesada si excede capacidad")
	ce.loot = {"madera": 60} # 12.0 + 5 = 17.0 <= 20.0
	check(we.cmd_equip(0, "maza") == "" and ce.weapon == "maza" and we.inventory.has("cuchillo"),
		"cmd_equip equipa arma pesada cuando hay capacidad suficiente")


func test_phase2_ui_helpers() -> void:
	print("fase 2: atajos, textos de error y resolución de órdenes para overlays")
	check(GameSettings.DEFAULT_KEYS.has("transfer") and GameSettings.key_of("transfer") == KEY_I,
		"GameSettings incluye atajo configurable para intercambio (I)")
	check(WorldView.error_text("fuera_de_radio") != "" and WorldView.error_text("en_torre") != "" and WorldView.error_text("sin_materiales") != "",
		"WorldView.error_text devuelve mensajes claros para construcción y torre")
	var w := _bare_world()
	var c := w.grid.central
	var dest := Vector2(c.x + 6.0, c.y + 1.0)
	var tp_move: Variant = WorldViewSync.order_target_pos(w, {"type": "move", "dest": dest})
	check(tp_move != null and (tp_move as Vector2).is_equal_approx(dest),
		"order_target_pos resuelve destino de orden move")
	var zuid := w.swarm.add("caminante", Vector2(c.x + 5.0, c.y + 2.0))
	var tp_atk: Variant = WorldViewSync.order_target_pos(w, {"type": "attack", "uid": zuid})
	check(tp_atk != null and (tp_atk as Vector2).distance_to(Vector2(c.x + 5.0, c.y + 2.0)) < 0.01,
		"order_target_pos resuelve posición de zombi en orden attack")
	var bcell := Vector2i(c.x + 2, c.y)
	var bi := w.grid.idx(bcell.x, bcell.y)
	var tp_bld: Variant = WorldViewSync.order_target_pos(w, {"type": "build", "i": bi})
	check(tp_bld != null and (tp_bld as Vector2).is_equal_approx(Vector2(bcell) + Vector2(0.5, 0.5)),
		"order_target_pos resuelve centro de celda en órdenes de construcción/reparación")
	check(WorldViewSync.order_target_pos(w, {"type": "idle"}) == null,
		"order_target_pos devuelve null para estado idle")


func test_phase3_perf_and_scaling() -> void:
	print("fase 3: next_cell O(1), hash espacial enlazado, índice UID y niebla incremental")

	# 1. CostField.next_cell O(1) y respaldo dinámico si grid.version cambia antes de recompute
	var w := _bare_world()
	var c := w.grid.central
	_vwall(w, c.x + 3, c.y - 4, c.y + 4, c.y)
	w.field.recompute(w.grid, 10.0, 1.0)
	var cf_ok := true
	var gw := w.grid.width
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			var gx := c.x + dx
			var gy := c.y + dy
			var got := w.field.best_neighbor(w.grid, gx, gy)
			if gx == c.x and gy == c.y:
				if got != -1:
					cf_ok = false
				continue
			# Comparar contra el menor dist vecino alcanzable.
			var lx := gx - w.field.ox
			var ly := gy - w.field.oy
			var best_d := w.field.dist[ly * w.field.size_w + lx]
			var exp_b := -1
			var hg := gy * gw + gx
			for d in 8:
				var nx: int = lx + CostField.DX[d]
				var ny: int = ly + CostField.DY[d]
				if nx < 0 or ny < 0 or nx >= w.field.size_w or ny >= w.field.size_h:
					continue
				var nd := w.field.dist[ny * w.field.size_w + nx]
				if nd >= best_d:
					continue
				var ngx := nx + w.field.ox
				var ngy := ny + w.field.oy
				var ng := ngy * gw + ngx
				if w.grid.is_terrain_blocked(ng):
					continue
				if d >= 4:
					var g1 := gy * gw + ngx
					var g2 := ngy * gw + gx
					if w.grid.blocks[hg] == 1 or w.grid.blocks[ng] == 1 or w.grid.blocks[g1] == 1 or w.grid.blocks[g2] == 1:
						continue
					if w.grid.is_terrain_blocked(g1) or w.grid.is_terrain_blocked(g2):
						continue
				best_d = nd
				exp_b = ng
			if got != exp_b:
				cf_ok = false
	check(cf_ok, "CostField.next_cell O(1) coincide con búsqueda de 8 vecinos junto a muros")
	var gap_cell := Vector2i(c.x + 3, c.y)
	w.grid.place(gap_cell, "muro_madera")
	var dyn_b := w.field.best_neighbor(w.grid, c.x + 4, c.y + 1)
	check(w.field.version != w.grid.version and dyn_b != w.grid.idx(gap_cell.x, gap_cell.y),
		"CostField.best_neighbor evita esquina recién bloqueada antes de recompute")

	# 2. Índice O(1) _uid_to_idx y hash espacial enlazado en Swarm + consultas acotadas + WorldSave
	var ws := _bare_world()
	var sw := ws.swarm
	var u_ids: Array[int] = []
	for k in 6:
		u_ids.append(sw.add("caminante", Vector2(c.x + 6.5 + float(k), c.y + 0.5), ZombieSwarm.Mode.MAP, Vector2(c.x + 6.5 + float(k), c.y + 0.5), 4.0))
	sw.damage_uid(u_ids[1], 9999.0) # elimina medio
	sw.damage_uid(u_ids[5], 9999.0) # elimina último
	var idx_ok := sw.index_of(u_ids[1]) == -1 and sw.index_of(u_ids[5]) == -1
	for k in [0, 2, 3, 4]:
		var zi := sw.index_of(u_ids[k])
		if zi < 0 or sw.uid[zi] != u_ids[k]:
			idx_ok = false
	check(idx_ok, "ZombieSwarm._uid_to_idx mantiene consistencia O(1) tras swap-remove en medio y cola")

	sw.knockback_uid(u_ids[2], Vector2(0, 1), 2.5, ws.grid)
	var i2 := sw.index_of(u_ids[2])
	var exp_c2 := clampi(int(sw.pos[i2].y), 0, sw._sp_h - 1) * sw._sp_w + clampi(int(sw.pos[i2].x), 0, sw._sp_w - 1)
	check(sw._zcell[i2] == exp_c2, "knockback_uid reenlaza bucket espacial al cambiar de tile")

	var ws_loaded := WorldSave.from_dict(_data, JSON.parse_string(JSON.stringify(WorldSave.to_dict(ws))))
	check(ws_loaded.swarm.index_of(u_ids[2]) >= 0 and ws_loaded.swarm.nearest_uid(ws_loaded.swarm.pos[ws_loaded.swarm.index_of(u_ids[2])], 1.0) == u_ids[2],
		"WorldSave reconstruye _uid_to_idx y hash espacial al cargar")

	# Prueba de horda densa (150 zombies): step() mantiene _zcell exacto y consultas coinciden
	var wh := _bare_world()
	var hc := wh.grid.central
	for k in 150:
		var ang := float(k) * 0.41
		var rad := 8.0 + float(k % 7) * 0.45
		wh.swarm.add("caminante", Vector2(hc) + Vector2(cos(ang), sin(ang)) * rad, ZombieSwarm.Mode.MAP, Vector2(hc), 12.0)
	for _t in 6:
		wh.tick()
	var spatial_ok := wh.swarm._used_cells.size() > 0
	for zi in wh.swarm.count:
		var zp := wh.swarm.pos[zi]
		var zc := clampi(int(zp.y), 0, wh.swarm._sp_h - 1) * wh.swarm._sp_w + clampi(int(zp.x), 0, wh.swarm._sp_w - 1)
		if wh.swarm._zcell[zi] != zc:
			spatial_ok = false
			break
	check(spatial_ok, "hash espacial disperso conserva vínculo por tile para 150 zombies tras step()")
	var qpos := Vector2(hc) + Vector2(9.0, 0.0)
	var got_near := wh.swarm.nearest_uid(qpos, 10.0)
	var exp_near := -1
	var best_d2 := 100.0
	for zi in wh.swarm.count:
		var d2 := (wh.swarm.pos[zi] - qpos).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			exp_near = wh.swarm.uid[zi]
	check(got_near == exp_near and got_near >= 0, "nearest_uid espacial devuelve exactamente el zombi más cercano")
	var cone_uids := wh.swarm.uids_in_cone(qpos - Vector2(2.0, 0.0), Vector2(1.0, 0.0), 8.0, 0.6, 5)
	check(cone_uids.size() > 0 and cone_uids.size() <= 5, "uids_in_cone espacial encuentra objetivos en cono")
	wh.swarm.emit_noise(Vector2(hc) + Vector2(9.5, 0.0), 3.0)
	check(wh.swarm.state[wh.swarm.index_of(got_near)] == 1, "emit_noise espacial alerta a zombies cercanos")
	check(WorldCombat.nearest_visible_zombie(wh, Vector2(hc), 12.0) >= 0, "nearest_visible_zombie espacial detecta objetivo visible")
	wh.sites.append({"nombre": "Sitio Prueba", "pos": Vector2(hc) + Vector2(9.5, 0.0), "founded": false})
	check(not wh.site_cleared(wh.sites[wh.sites.size() - 1]), "site_cleared usa any_in_radius espacial y detecta ocupación")

	# 3. Niebla incremental: skip estacionario, limpieza selectiva al moverse y respaldo externo
	var wf := _bare_world()
	wf.chars[0].pos = Vector2(wf.grid.central) + Vector2(24.5, 0.5)
	wf._update_fog(true)
	var fv0 := wf.fog_version
	wf._update_fog()
	check(wf.fog_version == fv0, "_update_fog omite recálculo cuando las fuentes de visión no cambian")
	var far_left := wf.cell_of(wf.chars[0].pos)
	wf.chars[0].pos += Vector2(14.0, 0.0)
	wf._update_fog()
	var exp_manual := 0
	for b in wf.explored:
		if b == 1:
			exp_manual += 1
	check(wf.fog_version == fv0 + 1 and not wf.cell_visible(far_left) and wf._explored_count == exp_manual,
		"_update_fog incremental limpia celdas previas y mantiene _explored_count exacto")
	# Respaldo ante modificación externa estilo demo_city (se comprueba (200,200): (1,1) la ve el segundo personaje, que está en (3,3)) — visible.fill(1) + fog_version += 1
	wf.visible.fill(1)
	wf.explored.fill(1)
	wf.fog_version += 1
	wf.recount_explored()
	wf._update_fog()
	check(wf.cell_visible(wf.cell_of(wf.chars[0].pos)) and not wf.cell_visible(Vector2i(200, 200)),
		"_update_fog limpia visible completo si fog_version fue alterado externamente")


func test_phase4_visual_audio_models() -> void:
	print("fase 4: modelos 3D, hooks visuales, audio SFX y metadatos visuales")

	# 1. ArtCore.apply_model_transform: auto-ground, rot_y antes de escala y opt-out ground=false
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0, 2.0, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = Vector3(0.0, -0.5, 0.0) # parte inferior en y = -1.5
	var holder := ArtCore.apply_model_transform(mi, {"rot_y": 90.0, "scale": [1.0, 2.0, 1.0]}, Vector2(4.0, 2.0))
	var box_t: Array = []
	ArtCore.collect_mesh_aabb(holder, Transform3D.IDENTITY, box_t)
	var ab_t: AABB = box_t[0] if not box_t.is_empty() else AABB()
	check(not box_t.is_empty() and absf(ab_t.position.y) < 0.02,
		"ArtCore.apply_model_transform apoya el modelo en y=0 tras rotar y escalar")
	check(absf(ab_t.size.x - 4.0) < 0.05 and absf(ab_t.size.z - 2.0) < 0.05,
		"ArtCore.apply_model_transform aplica rot_y antes de fit_footprint")
	holder.free()

	var mi2 := MeshInstance3D.new()
	mi2.mesh = bm
	mi2.position = Vector3(0.0, 1.25, 0.0)
	var holder2 := ArtCore.apply_model_transform(mi2, {"ground": false})
	var box_f: Array = []
	ArtCore.collect_mesh_aabb(holder2, Transform3D.IDENTITY, box_f)
	var ab_f: AABB = box_f[0] if not box_f.is_empty() else AABB()
	check(not box_f.is_empty() and absf(ab_f.position.y - 0.25) < 0.02,
		"ArtCore.apply_model_transform respeta ground=false sin reasentar")
	holder2.free()

	# 2. ArtCore.transform_mesh para MultiMesh: rotación, escala, ground y offset en ArrayMesh
	var tm := ArtCore.transform_mesh(bm, {"rot_y": 90.0, "scale": [1.0, 2.0, 1.0], "offset": [0.0, 0.3, 0.0]})
	var tm_ab := tm.get_aabb()
	check(tm is ArrayMesh and absf(tm_ab.position.y - 0.3) < 0.02 and absf(tm_ab.size.x - 1.0) < 0.02 and absf(tm_ab.size.z - 2.0) < 0.02,
		"ArtCore.transform_mesh transforma vértices con rot_y, escala, ground y offset")

	# 3. Hooks visuales en edificios, piezas, cajas, cuerpos, personas y faroles
	var bld := ArtStructures.create_building(Rect2i(4, 4, 3, 2), "hospital", 2.0)
	var b_roofs: Array = bld.get("roof_mats", [])
	var b_walls: Array = bld.get("wall_mats", [])
	check(not b_roofs.is_empty() and not b_walls.is_empty(),
		"ArtStructures.create_building expone roof_mats y wall_mats para desvanecimiento")
	(bld["root"] as Node3D).free()

	var p_foco := ArtStructures.create_piece("foco", 2.0)
	var p_blade := ArtStructures.create_piece("trampa_cuchillas", 2.0)
	var p_tower := ArtStructures.create_piece("torre_vigia", 2.0)
	check(p_foco.has("pool") and p_foco.has("floodlight") and p_foco.has("dmg_marks"),
		"ArtStructures.create_piece(foco) crea pool, floodlight y dmg_marks")
	check(p_blade.has("rotor") and p_tower.has("op_head") and p_tower.has("op_q"),
		"ArtStructures.create_piece expone rotor y operadores de torre")
	(p_foco["root"] as Node3D).free()
	(p_blade["root"] as Node3D).free()
	(p_tower["root"] as Node3D).free()

	var cr := ArtEntities.create_crate("deposito_militar")
	var bd := ArtEntities.create_body()
	var ps := ArtEntities.create_person(Color.CORNFLOWER_BLUE, Color.SADDLE_BROWN, "Ana", false)
	var warn_node: Node = bd.get_node_or_null("ReanimWarn")
	check(cr.has("full_mat") and cr.has("rmat") and warn_node != null and not (warn_node as Node3D).visible,
		"ArtEntities crea caja con materiales y cuerpo con anillo ReanimWarn oculto")
	check(ps.has("lbl") and ps.has("ring") and ps.has("hp"),
		"ArtEntities.create_person expone lbl, ring y hp")
	(cr["root"] as Node3D).free()
	bd.free()
	(ps["root"] as Node3D).free()

	ArtCore.set_street_lamp_night(0.0)
	var day_e := ArtCore.street_lamp_mat().emission_energy_multiplier
	ArtCore.set_street_lamp_night(1.0)
	var night_e := ArtCore.street_lamp_mat().emission_energy_multiplier
	check(night_e > day_e * 5.0,
		"ArtCore.set_street_lamp_night incrementa la emisión de faroles de día a noche")
	ArtCore.set_street_lamp_night(0.0)

	# 4. Sfx: streams completos (incluidos hit/silenced/click/ambientes) y cooldowns por tipo
	var sfx := Sfx.new()
	sfx._build_streams()
	check(sfx._streams.size() >= 25 and sfx._streams.has("hit") and sfx._streams.has("silenced") and sfx._streams.has("click") and sfx._streams.has("dodge") and sfx._streams.has("amb_day") and sfx._streams.has("amb_night"),
		"Sfx._build_streams sintetiza los 25+ streams esperados incluyendo hit, silenced, click y ambientes")
	sfx._last_play_ms["hit"] = 1000
	check(not sfx.can_play_kind("hit", 1050) and sfx.can_play_kind("hit", 1120) and sfx.can_play_kind("boss", 1005),
		"Sfx.can_play_kind aplica cooldown por tipo y respeta sonidos prioritarios sin límite")
	sfx.free()

	# 5. Metadatos de mundo usados por lectura visual (radio de foco y max_amount de recursos)
	var w_meta := World.new(_data, 99, true, true)
	var foco_r: float = w_meta.piece_light_radius("foco")
	var rn_ok := not w_meta.resource_nodes.is_empty()
	for rnode_v in w_meta.resource_nodes.values():
		var rnode: Dictionary = rnode_v
		if not rnode.has("max_amount") or int(rnode["max_amount"]) <= 0:
			rn_ok = false
			break
	check(foco_r > 0.0 and rn_ok,
		"World expone radio_luz para foco y max_amount positivo en nodos de recurso")


func test_expansion_orientation() -> void:
	print("expansión punto 1: orientación en Grid, World, MapGen, Save y ArtStructures")

	# 1. Grid: helpers estáticos, place(rot), set_piece_rot, blueprint->finish y upgrade conservando rot
	check(is_equal_approx(Grid.rot_to_yaw(0), 0.0) and is_equal_approx(Grid.rot_to_yaw(1), PI * 0.5)
		and is_equal_approx(Grid.rot_to_yaw(2), PI) and is_equal_approx(Grid.rot_to_yaw(3), PI * 1.5)
		and Grid.rot_to_dir(0) == Vector2i(0, 1) and Grid.rot_to_dir(1) == Vector2i(1, 0)
		and Grid.rot_to_dir(2) == Vector2i(0, -1) and Grid.rot_to_dir(3) == Vector2i(-1, 0)
		and Grid.rot_label(0) == "Sur" and Grid.rot_label(1) == "Este"
		and Grid.rot_label(2) == "Norte" and Grid.rot_label(3) == "Oeste",
		"Grid helpers de rotación convierten pasos 0..3 a yaw, dirección y etiqueta")

	var wg := _bare_world()
	var g := wg.grid
	var cell_p := g.central + Vector2i(2, 0)
	check(g.place(cell_p, "muro_madera", 3) == "" and g.piece_rot[g.idx(cell_p.x, cell_p.y)] == 3,
		"Grid.place registra piece_rot inicial")
	check(g.set_piece_rot(cell_p, 1) and g.piece_rot[g.idx(cell_p.x, cell_p.y)] == 1,
		"Grid.set_piece_rot actualiza orientación de pieza existente")
	check(not g.set_piece_rot(g.central, 2),
		"Grid.set_piece_rot impide rotar la Base Central")
	check(g.start_upgrade(cell_p) == "", "Grid.start_upgrade acepta muro entero rotado")
	g.finish_upgrade(g.idx(cell_p.x, cell_p.y))
	check(g.piece[g.idx(cell_p.x, cell_p.y)] == "muro_piedra" and g.piece_rot[g.idx(cell_p.x, cell_p.y)] == 1,
		"Grid.finish_upgrade conserva la orientación original tras mejorar pieza")

	var cell_bp := g.central + Vector2i(3, 0)
	check(g.start_blueprint(cell_bp, "torreta", 2) == ""
		and int(g.blueprints[g.idx(cell_bp.x, cell_bp.y)].get("rot", -1)) == 2,
		"Grid.start_blueprint guarda rot en la obra")
	g.finish_blueprint(g.idx(cell_bp.x, cell_bp.y))
	check(g.piece[g.idx(cell_bp.x, cell_bp.y)] == "torreta"
		and g.piece_rot[g.idx(cell_bp.x, cell_bp.y)] == 2,
		"Grid.finish_blueprint aplica la orientación de la obra al completarse")

	g.remove(cell_p)
	check(g.piece_rot[g.idx(cell_p.x, cell_p.y)] == 0,
		"Grid.remove limpia piece_rot a 0")

	# 2. World.cmd_build con rot (blueprint e instantánea si hay material)
	var wc := _bare_world()
	wc.reserve["madera"] = 100
	wc.reserve["piedra"] = 100
	wc.reserve["metal"] = 100
	var c0: Character = wc.chars[0]
	c0.pos = Vector2(wc.grid.central) + Vector2(1.5, 1.5)
	var target_instant := wc.grid.central + Vector2i(2, 2)
	var target_bp := wc.grid.central + Vector2i(2, -2)
	check(wc.cmd_build([c0.id], target_instant, "barricada", false, 3) == ""
		and wc.grid.piece_rot[wc.grid.idx(target_instant.x, target_instant.y)] == 3,
		"World.cmd_build conserva rot=3 en construcción instantánea")
	check(wc.cmd_build([c0.id], target_bp, "muro_piedra", false, 2) == ""
		and int(wc.grid.blueprints[wc.grid.idx(target_bp.x, target_bp.y)].get("rot", -1)) == 2,
		"World.cmd_build conserva rot=2 en obra planificada")

	# 3. WorldMapGen: puerta de edificio en las 4 direcciones + mapa real y base inicial
	for f in 4:
		var wm := _bare_world()
		var rect := Rect2i(20, 20, 5, 5)
		WorldMapGen.mark_building_walls(wm, rect, f)
		var door_cell := Vector2i.ZERO
		match f:
			0:
				door_cell = Vector2i(rect.position.x + 2, rect.end.y - 1)
			1:
				door_cell = Vector2i(rect.end.x - 1, rect.position.y + 2)
			2:
				door_cell = Vector2i(rect.position.x + 2, rect.position.y)
			3:
				door_cell = Vector2i(rect.position.x, rect.position.y + 2)
		var ext := WorldMapGen._doorway_exit_cell(rect, f)
		check(wm.grid.terrain[wm.grid.idx(door_cell.x, door_cell.y)] == Grid.TERRAIN_OPEN
			and not wm.grid.is_terrain_blocked(wm.grid.idx(ext.x, ext.y)),
			"WorldMapGen.mark_building_walls abre puerta transitables para facing=%d" % f)

	var wmap := World.new(_data, 7, true, true)
	var bld_has_facing := not wmap.buildings.is_empty()
	for b in wmap.buildings:
		var bf := int(b.get("facing", -1))
		if bf < 0 or bf > 3:
			bld_has_facing = false
			break
	var start_wall_n := wmap.grid.central + Vector2i(0, -5)
	var start_wall_e := wmap.grid.central + Vector2i(5, 0)
	var sw_n_rot := wmap.grid.piece_rot[wmap.grid.idx(start_wall_n.x, start_wall_n.y)]
	var sw_e_rot := wmap.grid.piece_rot[wmap.grid.idx(start_wall_e.x, start_wall_e.y)]
	check(bld_has_facing and (wmap.grid.piece[wmap.grid.idx(start_wall_n.x, start_wall_n.y)] == "" or sw_n_rot == 2)
		and (wmap.grid.piece[wmap.grid.idx(start_wall_e.x, start_wall_e.y)] == "" or sw_e_rot == 1),
		"WorldMapGen asigna facing válido a edificios y orienta muros iniciales hacia afuera")

	# 4. WorldSave: persistencia de piece_rot, blueprint.rot, building.facing y compatibilidad v2 legado
	var raw_save: Dictionary = JSON.parse_string(JSON.stringify(WorldSave.to_dict(wc)))
	var wc_loaded := WorldSave.from_dict(_data, raw_save)
	check(wc_loaded != null
		and wc_loaded.grid.piece_rot[wc_loaded.grid.idx(target_instant.x, target_instant.y)] == 3
		and int(wc_loaded.grid.blueprints[wc_loaded.grid.idx(target_bp.x, target_bp.y)].get("rot", -1)) == 2,
		"WorldSave preserva orientación de piezas construidas y obras al guardar/cargar")

	var raw_map_save: Dictionary = JSON.parse_string(JSON.stringify(WorldSave.to_dict(wmap)))
	var wmap_loaded := WorldSave.from_dict(_data, raw_map_save)
	var facing_match := wmap_loaded != null and wmap_loaded.buildings.size() == wmap.buildings.size()
	if facing_match:
		for bi in wmap.buildings.size():
			if int(wmap_loaded.buildings[bi].get("facing", -1)) != int(wmap.buildings[bi].get("facing", 0)):
				facing_match = false
				break
	check(facing_match, "WorldSave preserva facing de edificios POI en guardado/carga")

	# Compatibilidad retroactiva: arrays v2 antiguos sin elemento extra de rotación/facing
	var legacy_save := raw_map_save.duplicate(true)
	for p_arr in legacy_save.get("pieces", []):
		if p_arr is Array and p_arr.size() >= 4:
			p_arr.resize(3)
	for bp_arr in legacy_save.get("blueprints", []):
		if bp_arr is Array and bp_arr.size() >= 6:
			bp_arr.resize(5)
	for b_arr in legacy_save.get("buildings", []):
		if b_arr is Array and b_arr.size() >= 6:
			b_arr.resize(5)
	var w_legacy := WorldSave.from_dict(_data, legacy_save)
	check(w_legacy != null and w_legacy.buildings.size() == wmap.buildings.size()
		and int(w_legacy.buildings[0].get("facing", -1)) == 0,
		"WorldSave carga partidas v2 previas sin campo rot/facing usando default 0")

	# 5. ArtStructures: rotación de edificios (facing 0..3) y flecha DirArrow en ghost
	var bld_ok := true
	for f in 4:
		var br := Rect2i(10, 10, 4, 3)
		var b_info := ArtStructures.create_building(br, "casa", 2.0, f)
		var b_root: Node3D = b_info["root"]
		if int(b_info.get("facing", -1)) != f or not is_equal_approx(b_root.rotation.y, Grid.rot_to_yaw(f)):
			bld_ok = false
		b_root.free()
	check(bld_ok, "ArtStructures.create_building aplica facing 0..3 y rotación Y acorde al Grid")

	var ghost := ArtStructures.create_preview_ghost("torreta", 2.0)
	var g_root: Node3D = ghost["root"]
	var arrow := g_root.get_node_or_null("DirArrow")
	check(arrow != null and arrow is MeshInstance3D,
		"ArtStructures.create_preview_ghost incluye marcador direccional DirArrow")
	g_root.free()


func test_point2_json_rules() -> void:
	print("expansión punto 2: reglas de piezas, lugares, zombis y assets leídas del JSON")
	var defs := {}
	for d in _data["piezas"]:
		defs[d["id"]] = d
	# 1. PieceRules interpreta flags y propiedades del catálogo (sin IDs fijos)
	check(PieceRules.blocks_bullets(defs["muro_metal"]) and PieceRules.blocks_bullets(defs["puerta_madera"])
		and not PieceRules.blocks_bullets(defs["barricada"]) and not PieceRules.blocks_bullets(defs["torreta"]),
		"bloquea_balas: muros y puertas sí; barricada y torreta no")
	check(PieceRules.is_tower(defs["torre_vigia"]) and PieceRules.is_turret(defs["torreta_pesada"])
		and not PieceRules.is_turret(defs["torre_vigia_piedra"]) and PieceRules.is_light(defs["foco"])
		and PieceRules.is_trap(defs["alambre_puas"]) and PieceRules.has_rotor(defs["trampa_cuchillas"]),
		"torre, torreta, luz, trampa y rotor se deducen de las propiedades del JSON")
	check(is_equal_approx(PieceRules.bar_height(defs["torre_vigia_piedra"]), 4.55)
		and is_equal_approx(PieceRules.shot_height(defs["torre_vigia"]), 2.85)
		and is_equal_approx(PieceRules.bar_height(defs["muro_madera"]), PieceRules.DEFAULT_BAR_HEIGHT),
		"alturas visuales y de disparo salen del JSON con valor por defecto")
	# 2. orientable: las trampas no rotan, el resto sí
	var wo := _bare_world()
	var co := wo.grid.central
	wo.reserve["madera"] = 99
	wo.reserve["metal"] = 99
	wo.reserve["piedra"] = 99
	check(wo.grid.place(Vector2i(co.x + 3, co.y), "trampa_pinchos", 2) == "" and wo.grid.piece_rot[wo.grid.idx(co.x + 3, co.y)] == 0,
		"pieza no orientable guarda rot 0 aunque se pida otra")
	check(not wo.grid.set_piece_rot(Vector2i(co.x + 3, co.y), 1), "set_piece_rot rechaza piezas no orientables")
	check(wo.grid.place(Vector2i(co.x + 4, co.y), "torreta", 3) == "" and wo.grid.piece_rot[wo.grid.idx(co.x + 4, co.y)] == 3,
		"pieza orientable conserva su rotación")
	# 3. Una pieza nueva solo necesita JSON: banco de munición y bloqueo de balas por flag
	wo.grid.defs["banco_nuevo"] = {"id": "banco_nuevo", "nombre": "Banco", "vida": 50, "costo": {}, "tiempo_construccion": 0,
		"bloquea": true, "desbloquea_craft_municion": true, "bloquea_balas": true}
	check(not wo.has_ammo_bench(), "sin banco no hay fabricación de munición")
	check(wo.grid.place(Vector2i(co.x + 5, co.y), "banco_nuevo") == "" and wo.has_ammo_bench(),
		"cualquier pieza con desbloquea_craft_municion habilita la fabricación")
	check(WorldCombat.tile_blocks_bullets(wo, wo.grid.idx(co.x + 5, co.y)) and not WorldCombat.tile_blocks_bullets(wo, wo.grid.idx(co.x + 3, co.y)),
		"tile_blocks_bullets usa bloquea_balas del JSON (pieza nueva sí, trampa no)")
	check(WorldCombat.tile_blocks_bullets(wo, wo.grid.central_idx), "la central bloquea balas")
	# 4. Lugares: tamaños y zombis de zona vienen del JSON
	var lug: Dictionary = _data["lugares"]
	var sizes_ok := true
	for l in lug["lugares"]:
		if not (l.has("ancho_tiles") and l.has("alto_tiles")):
			sizes_ok = false
	check(sizes_ok, "todos los lugares definen ancho_tiles y alto_tiles")
	check(WorldMapGen.tiles_range({"ancho_tiles": [6, 9]}, "ancho_tiles", Vector2i(4, 5)) == Vector2i(6, 9)
		and WorldMapGen.tiles_range({}, "ancho_tiles", Vector2i(4, 5)) == Vector2i(4, 5),
		"tiles_range lee el JSON y cae al valor por defecto")
	var zids := {}
	for z in _data["zombies"]:
		zids[z["id"]] = true
	var pools_ok := true
	for poi in lug["puntos_de_interes"]:
		var zm: Dictionary = poi.get("zombies_mapa", {})
		var tot := 0.0
		for zk in zm:
			tot += float(zm[zk])
			if not zids.has(zk):
				pools_ok = false
		if tot <= 0.0 or not poi.has("bioma"):
			pools_ok = false
	check(pools_ok, "cada POI define bioma y zombies_mapa con tipos de zombi válidos")
	check(WorldMapGen.pick_weighted({"a": 70, "b": 30}, 0.0, "x") == "a" and WorldMapGen.pick_weighted({"a": 70, "b": 30}, 0.69, "x") == "a"
		and WorldMapGen.pick_weighted({"a": 70, "b": 30}, 0.71, "x") == "b" and WorldMapGen.pick_weighted({}, 0.5, "x") == "x",
		"pick_weighted respeta los pesos y el valor por defecto")
	var wm := World.new(_data, 99, true, true)
	var ldefs := {}
	for l in lug["lugares"]:
		ldefs[l["id"]] = l
	var bld_ok := not wm.buildings.is_empty()
	for b in wm.buildings:
		var r: Rect2i = b["rect"]
		var ld: Dictionary = ldefs[b["lugar"]]
		if r.size.x < int(ld["ancho_tiles"][0]) or r.size.x > int(ld["ancho_tiles"][1]) or r.size.y < int(ld["alto_tiles"][0]) or r.size.y > int(ld["alto_tiles"][1]):
			bld_ok = false
	check(bld_ok, "los edificios generados respetan ancho_tiles y alto_tiles de su lugar")
	var types_ok := wm.swarm.count > 0
	for zi in wm.swarm.count:
		if not zids.has(wm.swarm.type_id_of(zi)):
			types_ok = false
	check(types_ok, "los zombis del mapa se generan con los pesos del POI")
	# 5. Zombis y datos visuales: sigiloso desde JSON
	check(bool(DataLoader.zombie_def("acechador").get("sigiloso", false)) and not DataLoader.zombie_def("bruto").has("sigiloso"),
		"el acechador es sigiloso por flag del JSON")
	check(bool(DataLoader.piece_def("muro_madera").get("bloquea_balas", false)) and DataLoader.piece_def("puesto").has("altura_visual"),
		"DataLoader.piece_def sirve definiciones a la capa visual (incluye puesto)")
	# 6. Assets: variantes de modelo por ID, deterministas
	var base := {"path": "a.glb", "scale": [1.0, 1.0, 1.0], "rot_y": 0.0}
	check(ArtCore.pick_variant(base, 5) == base, "sin variantes devuelve la entrada original")
	var with_v := {"path": "a.glb", "scale": [1.0, 1.0, 1.0], "rot_y": 0.0, "variantes": ["b.glb", {"path": "c.glb", "rot_y": 90.0}]}
	var v0 := ArtCore.pick_variant(with_v, 0)
	var v1 := ArtCore.pick_variant(with_v, 1)
	check(v0["path"] == "b.glb" and v1["path"] == "c.glb" and is_equal_approx(float(v1["rot_y"]), 90.0)
		and v1["scale"] == [1.0, 1.0, 1.0] and not v1.has("variantes"),
		"variantes: ruta o diccionario sobre la entrada base")
	check(ArtCore.pick_variant(with_v, 2)["path"] == "b.glb" and ArtCore.pick_variant(with_v, -1)["path"] == "c.glb"
		and ArtCore.pick_variant(with_v, 7) == ArtCore.pick_variant(with_v, 7),
		"la variante elegida es cíclica y estable para la misma semilla")


func test_polish_phase1_fixes() -> void:
	print("pulido fase 1: puentes sin construcción, cajas vacías sin reset, reparación con materiales")

	# 1. No se puede construir sobre TERRAIN_BRIDGE aunque esté dentro del radio de un puesto, pero sigue siendo transitable
	var wb := World.new(_data, 81)
	wb.grid.add_base(Vector2i(81, 126), 10.0)
	var bridge_cell := Vector2i(74, 126)
	check(wb.grid.terrain[wb.grid.idx(bridge_cell.x, bridge_cell.y)] == Grid.TERRAIN_BRIDGE,
		"puente existe dentro del radio de construcción de prueba")
	check(not wb.grid.is_terrain_blocked(wb.grid.idx(bridge_cell.x, bridge_cell.y)) and not wb.nav.is_point_solid(bridge_cell),
		"puente sigue siendo transitable para navegación")
	check(wb.grid.can_build(bridge_cell, "muro_madera") == "terreno_puente",
		"Grid.can_build rechaza construir sobre puente con terreno_puente")
	check(WorldView.error_text("terreno_puente") != "" and WorldView.error_text("contenedor_vacio") != "",
		"WorldView.error_text cubre terreno_puente y contenedor_vacio")

	# 2. Cajas vacías rechazan cmd_loot, abortan do_loot y take_from no reinicia restock_in activo
	var wl := _bare_world()
	var cont := LootContainer.new()
	cont.id = 500
	cont.pos = Vector2(wl.grid.central) + Vector2(3.5, 0.5)
	cont.lugar = "casa"
	cont.restock_in = 123.0
	wl.containers[500] = cont
	check(cont.is_empty() and wl.cmd_loot([0], 500) == "contenedor_vacio",
		"cmd_loot rechaza contenedor ya vacío con contenedor_vacio")
	check(wl.chars[0].is_idle(), "personaje no recibe orden de saqueo sobre caja vacía")
	wl.chars[0].pos = cont.pos
	wl._take_from(wl.chars[0], cont)
	check(is_equal_approx(cont.restock_in, 123.0),
		"take_from sobre caja vacía no reinicia el temporizador de reposición")
	wl.chars[0].set_order({"type": "loot", "cid": 500}, true)
	WorldCharOrders.do_loot(wl, wl.chars[0], 0.1)
	check(wl.chars[0].is_idle() and is_equal_approx(cont.restock_in, 123.0),
		"do_loot aborta de inmediato si el contenedor ya quedó vacío")

	# 3. cmd_repair_damaged filtra piezas reparables y devuelve sin_materiales si no hay saldo para ninguna
	var wr := _bare_world()
	var c_met := Vector2i(wr.grid.central.x + 2, wr.grid.central.y)
	var c_mad := Vector2i(wr.grid.central.x + 3, wr.grid.central.y)
	wr.grid.place(c_met, "muro_metal")
	wr.grid.place(c_mad, "muro_madera")
	var i_met := wr.grid.idx(c_met.x, c_met.y)
	var i_mad := wr.grid.idx(c_mad.x, c_mad.y)
	wr.grid.damage(i_met, 350.0) # peor ratio que muro_madera
	wr.grid.damage(i_mad, 30.0)
	wr.reserve["metal"] = 0
	wr.reserve["madera"] = 10
	check(wr.cmd_repair_damaged([0]) == "" and int(wr.chars[0].order.get("i", -1)) == i_mad,
		"cmd_repair_damaged apunta directo a la estructura reparable con materiales disponibles")
	wr.grid.repair(i_mad, 30.0) # solo queda muro_metal dañado sin metal
	wr.cmd_hold([0])
	check(wr.cmd_repair_damaged([0]) == "sin_materiales" and wr.chars[0].order["type"] == "hold",
		"cmd_repair_damaged devuelve sin_materiales sin mover al personaje si no hay stock para ninguna pieza")


func test_polish_phase2_fixes() -> void:
	print("pulido fase 2: escopeta, retroceso inteligente, saqueadores, guardias y puestos")

	# 1. Escopeta concentra perdigones en objetivo único a corta distancia vs menor daño a media distancia
	var ws := _bare_world()
	var sc := ws.chars[0]
	sc.pos = Vector2(50.5, 50.5)
	sc.weapon = "escopeta"
	sc.ammo = {"cartuchos": 10}
	sc.manejo_defensas = 0
	ws.chars[1].pos = Vector2(10.5, 10.5)
	var z_close := ws.swarm.add("bruto", sc.pos + Vector2(1.2, 0.0), ZombieSwarm.Mode.MAP, sc.pos + Vector2(1.2, 0.0), 0.0)
	check(ws.cmd_manual_fire(0, sc.pos + Vector2(1.2, 0.0)) == "", "dispara escopeta manual a quemarropa")
	var close_hp := ws.swarm.hp[ws.swarm.index_of(z_close)]
	check(close_hp < 155.0, "a quemarropa concentra perdigones adicionales sobre el objetivo (hp=%.1f)" % close_hp)
	sc.cooldown = 0.0
	var z_far := ws.swarm.add("bruto", sc.pos + Vector2(0.0, 3.2), ZombieSwarm.Mode.MAP, sc.pos + Vector2(0.0, 3.2), 0.0)
	ws.cmd_manual_fire(0, sc.pos + Vector2(0.0, 3.2))
	var far_hp := ws.swarm.hp[ws.swarm.index_of(z_far)]
	check(far_hp > close_hp and far_hp < 180.0, "a media distancia impactan menos perdigones extra (hp=%.1f > %.1f)" % [far_hp, close_hp])
	# También aplica al auto-disparo de combate
	sc.cooldown = 0.0
	var z_auto := ws.swarm.add("bruto", sc.pos + Vector2(-1.1, 0.0), ZombieSwarm.Mode.MAP, sc.pos + Vector2(-1.1, 0.0), 0.0)
	WorldCombat.fire(ws, sc, z_auto, WorldCombat.weapon_stats(ws, sc))
	check(ws.swarm.hp[ws.swarm.index_of(z_auto)] < 155.0, "auto-disparo de escopeta también concentra perdigones a corto alcance")

	# 2. Retroceso reactivo evita terreno bloqueado y sigue disparando durante la retirada
	var wt := _bare_world()
	var rc := wt.chars[0]
	rc.pos = Vector2(50.5, 50.5)
	rc.hp = 20.0
	rc.weapon = "pistola"
	rc.ammo = {"balas_pistola": 10}
	rc.cooldown = 0.0
	rc.retreat_t = 0.0
	wt.chars[1].pos = Vector2(10.5, 10.5)
	for dx in range(1, 5):
		wt.grid.terrain[wt.grid.idx(50 - dx, 50)] = Grid.TERRAIN_WATER
	wt._sync_nav_terrain()
	var z_ret := wt.swarm.add("bruto", Vector2(51.6, 50.5), ZombieSwarm.Mode.MAP, Vector2(51.6, 50.5), 0.0)
	wt.tick()
	var rhp_after_t1 := wt.swarm.hp[wt.swarm.index_of(z_ret)]
	check(rc.order.get("type", "") == "move" and bool(rc.order.get("reactive", false)),
		"retroceso reactivo genera orden de movimiento marcada como reactive")
	check(not wt.nav.is_point_solid(wt.cell_of(rc.order["dest"])),
		"retroceso reactivo esquiva agua/obstáculos tras la espalda")
	check(rhp_after_t1 < 200.0, "retroceso reactivo también dispara en el tick que inicia la retirada")
	for _t in 30:   # la pistola tarda ~0.67 s entre disparos: hay que esperar al segundo
		wt.tick()
	var rhp_later := wt.swarm.hp[wt.swarm.index_of(z_ret)]
	check(rhp_later < rhp_after_t1, "sigue disparando al zombi mientras se retira")

	# 3. Saqueadores atacan estructuras destructibles/torretas y cazan sobrevivientes si no quedan defensas
	var wr := _bare_world()
	var rcent := wr.grid.central
	wr.communities.append({"idx": 0, "id": "raiders", "nombre": "Saqueadores", "faction": "hostil", "pos": Vector2(rcent.x + 12, rcent.y),
		"radio": 6.0, "hp": 500.0, "max_hp": 500.0, "alive": true, "rel": -100, "ofertas": [], "botin": {}, "recruited": false,
		"raid_t": 999.0, "max_guards": 0, "guard_regen_t": 90.0})
	var tur_c := Vector2i(rcent.x + 2, rcent.y)
	var wal_c := Vector2i(rcent.x + 4, rcent.y)
	wr.grid.place(tur_c, "torreta")
	wr.grid.place(wal_c, "muro_madera")
	var tur_i := wr.grid.idx(tur_c.x, tur_c.y)
	var wal_i := wr.grid.idx(wal_c.x, wal_c.y)
	var tur_hp0 := wr.grid.hp[tur_i]
	var wal_hp0 := wr.grid.hp[wal_i]
	wr._spawn_npc(0, Vector2(rcent.x + 6.5, rcent.y + 0.5), Vector2(rcent.x + 12, rcent.y), "hostil", true)
	for _t in 45:
		wr.tick()
	check(wr.grid.hp[wal_i] < wal_hp0 and is_equal_approx(wr.grid.hp[wr.grid.central_idx], 1500.0),
		"saqueador abre brecha en el muro delante de la torreta sin dañar central")
	wr.grid.remove(wal_c)
	wr.npcs[0]["cd"] = 0.0
	for _t in 45:
		wr.tick()
	check(wr.grid.hp[tur_i] < tur_hp0, "saqueador destruye torreta expuesta como objetivo prioritario")

	var wr2 := _bare_world()
	var rc2 := wr2.grid.central
	wr2.chars[0].pos = Vector2(rc2.x - 18, rc2.y)
	wr2.chars[1].pos = Vector2(rc2.x - 18, rc2.y)
	wr2.communities.append({"idx": 0, "id": "raiders", "nombre": "Saqueadores", "faction": "hostil", "pos": Vector2(rc2.x + 12, rc2.y),
		"radio": 6.0, "hp": 500.0, "max_hp": 500.0, "alive": true, "rel": -100, "ofertas": [], "botin": {}, "recruited": false,
		"raid_t": 999.0, "max_guards": 0, "guard_regen_t": 90.0})
	wr2._spawn_npc(0, Vector2(rc2.x + 4.5, rc2.y + 0.5), Vector2(rc2.x + 12, rc2.y), "hostil", true)
	for _t in 100:   # rodea la central (tile sólido) a ~2.3 tiles/s: 50 ticks no alcanzan a cruzarla
		wr2.tick()
	check(wr2.npcs[0]["pos"].x < float(rc2.x),
		"sin defensas destructibles, el saqueador cruza para cazar sobrevivientes en lugar de disparar a central")

	# 4. Comunidades aliadas/neutrales curan guardias fuera de combate y refuerzan si queda alguno vivo
	var wc := _bare_world()
	wc.communities.append({"idx": 0, "id": "ally", "nombre": "Refugio", "faction": "aliada", "pos": Vector2(60.5, 60.5),
		"radio": 6.0, "hp": 400.0, "max_hp": 400.0, "alive": true, "rel": 80, "ofertas": [], "botin": {}, "recruited": false,
		"raid_t": 999.0, "max_guards": 2, "guard_regen_t": 90.0})
	wc._spawn_npc(0, Vector2(60.5, 60.5), Vector2(60.5, 60.5), "aliada", false)
	wc._spawn_npc(0, Vector2(61.5, 60.5), Vector2(60.5, 60.5), "aliada", false)
	wc.npcs[0]["hp"] = 50.0
	wc.npcs[0]["last_hit_t"] = 0.0
	wc.game_time = 25.0
	for _t in 90:   # la curación fuera de combate es de 3.5 HP/s: hacen falta ~3 s para superar el umbral
		wc.tick()
	check(float(wc.npcs[0]["hp"]) > 55.0 and wc.communities[0]["hp"] > 300.0,
		"guardias aliados recuperan salud fuera de combate")
	WorldCommunities.damage_npc_by_zombie(wc, wc.npcs[1], 999.0)
	check(wc.communities[0]["alive"], "comunidad aliada sigue viva mientras quede al menos un guardia")
	wc.game_time += 12.0
	wc.communities[0]["guard_regen_t"] = 0.3   # margen: con 0.5 y 15 ticks el redondeo float lo deja en un positivo mínimo
	for _t in 15:
		wc.tick()
	var alive_after_reinf := 0
	for n in wc.npcs:
		if int(n["cid"]) == 0 and bool(n["alive"]):
			alive_after_reinf += 1
	check(alive_after_reinf == 2, "comunidad regenera guardia faltante tras pausa de combate")
	for n in wc.npcs:
		if int(n["cid"]) == 0 and bool(n["alive"]):
			WorldCommunities.damage_npc_by_zombie(wc, n, 999.0)
	check(not wc.communities[0]["alive"], "al morir todos los guardias cae la comunidad sin regenerarse")

	# 5. Campo secundario en puestos lejanos guía oleadas alrededor de obstáculos
	var wo := _bare_world()
	wo.chars[0].pos = Vector2(40.5, 40.5)
	wo.chars[1].pos = Vector2(40.5, 40.5)
	wo.grid.add_base(Vector2i(40, 40), 10.0)
	for wy in range(37, 44):
		wo.grid.terrain[wo.grid.idx(43, wy)] = Grid.TERRAIN_WALL
	wo.grid.version += 1
	wo._sync_nav_terrain()
	wo._recompute_field()
	check(wo.outpost_fields.size() == 1 and wo.outpost_fields[0].in_window(46, 40),
		"puesto lejano crea su CostField secundario")
	var z_out := wo.swarm.add("caminante", Vector2(46.5, 40.5))
	for _t in 360:   # el rodeo del muro mide ~10 tiles a ~1.2 tiles/s
		wo.tick()
	var zoi := wo.swarm.index_of(z_out)
	check(zoi >= 0 and wo.swarm.pos[zoi].distance_to(wo.chars[0].pos) < 2.5,
		"zombi de oleada rodea muro de terreno hacia puesto lejano usando outpost_fields")


