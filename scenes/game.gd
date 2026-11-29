extends Node
## Partida: crea o carga el mundo, aplica opciones, avanza los ticks, pausa activa, menú de pausa, slots y récords.

const AUTOSAVE_EVERY := 60.0

var data: Dictionary
var world: World
var view: WorldView
var hud: Hud
var sfx: Sfx
var paused := false          # pausa activa (se pueden dar órdenes)
var menu_open := false
var speed := 1.0
var _accum := 0.0
var _autosave_t := AUTOSAVE_EVERY
var _was_input_blocked := false

func _ready() -> void:
	GameSettings.ensure_loaded()
	GameSettings.apply_display()
	data = DataLoader.load_all()
	var saved_raw: Dictionary = {}
	if SaveGame.load_requested:
		SaveGame.load_requested = false
		saved_raw = SaveGame.read_raw(SaveGame.requested_slot)
		if not saved_raw.is_empty():
			world = WorldSave.from_dict(data, saved_raw)
	if world == null:
		world = World.new(data, randi())
	GameSettings.apply_to_world(world)

	view = WorldView.new()
	add_child(view)
	view.setup(world)
	if not saved_raw.is_empty() and saved_raw.has("ui") and saved_raw["ui"] is Dictionary:
		view.apply_ui_state(saved_raw["ui"])

	hud = Hud.new()
	add_child(hud)
	hud.setup(world, view)
	hud.sim_speed = speed

	sfx = Sfx.new()
	add_child(sfx)
	sfx.setup(world, view)

	hud.resume_requested.connect(func(): _set_menu(false))
	hud.menu_requested.connect(_to_menu)
	hud.menu_open_requested.connect(func(): _set_menu(not menu_open))
	hud.pause_toggled.connect(func():
		if world.active_pause_allowed():
			paused = not paused
		else:
			view.flash("La pausa activa está desactivada en Opciones"))
	hud.speed_requested.connect(func(spd: float):
		speed = clampf(spd, 0.5, 4.0)
		view.flash("Velocidad x%s" % ("%.1f" % speed if speed < 1.0 else "%d" % int(round(speed)))))
	hud.restart_requested.connect(func():
		SaveGame.delete(-1)
		SaveGame.load_requested = false
		SaveGame.requested_slot = -1
		get_tree().reload_current_scene())
	hud.save_requested.connect(func(): _save("Partida guardada"))
	hud.save_slot_requested.connect(func(slot: int):
		var lbl := "guardado rápido" if slot < 0 else "Ranura %d" % (slot + 1)
		_save("Guardado en " + lbl, slot))
	hud.load_slot_requested.connect(func(slot: int):
		SaveGame.requested_slot = slot
		SaveGame.load_requested = true
		get_tree().reload_current_scene())
	hud.options_changed.connect(func():
		GameSettings.apply_to_world(world)
		view.apply_settings()
		sfx.apply_settings())
	hud.ui_click.connect(func(): sfx.play("click", -14.0))
	hud.mute_toggled.connect(_toggle_mute)

	paused = bool(data["balance"]["jugador"]["inicio_pausado"]) and world.active_pause_allowed()
	world.defeated.connect(func(reason: String):
		SaveGame.record_run(world, reason)
		SaveGame.delete(-1))

func _save(msg: String, slot: int = -1) -> void:
	if world == null or world.is_over:
		return
	var ui_st := view.get_ui_state() if view != null else {}
	if SaveGame.save(world, ui_st, slot) and msg != "":
		view.flash(msg)

func _to_menu() -> void:
	_save("Partida guardada")
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _set_menu(open: bool) -> void:
	menu_open = open
	hud.paused_menu = open
	if open:
		if hud != null:
			hud.close_gameplay_modals()
		if view != null:
			view.clear_manual_input()
	else:
		var vp := get_viewport()
		if vp != null:
			vp.gui_release_focus()

func _unhandled_input(e: InputEvent) -> void:
	if world == null:
		return
	if world.is_over:
		if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
			if hud != null and hud._slots_panel.visible:
				hud.close_top_modal()
				get_viewport().set_input_as_handled()
		return
	var hard_modal := menu_open or (hud != null and hud.has_hard_modal())
	if e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.keycode
		if k == KEY_ESCAPE:
			if hud != null and hud.close_top_modal():
				get_viewport().set_input_as_handled()
			elif not hard_modal and view != null and view.cancel_build_mode():
				get_viewport().set_input_as_handled()
			else:
				_set_menu(not menu_open)
				get_viewport().set_input_as_handled()
			return
		if hard_modal:
			return
		if k == GameSettings.key_of("pause"):
			if world.active_pause_allowed():
				paused = not paused
			else:
				view.flash("La pausa activa está desactivada en Opciones")
			get_viewport().set_input_as_handled()
			return
		if k == KEY_S and e.ctrl_pressed:
			_save("Partida guardada")
			get_viewport().set_input_as_handled()
			return
		if k == GameSettings.key_of("mute"):
			_toggle_mute()
			get_viewport().set_input_as_handled()
			return
		if k == KEY_EQUAL or k == KEY_KP_ADD:
			speed = minf(speed * 2.0, 4.0)
			view.flash("Velocidad x%s" % ("%.1f" % speed if speed < 1.0 else "%d" % int(round(speed))))
			get_viewport().set_input_as_handled()
			return
		if k == KEY_MINUS or k == KEY_KP_SUBTRACT:
			speed = maxf(speed / 2.0, 0.5)
			view.flash("Velocidad x%s" % ("%.1f" % speed if speed < 1.0 else "%d" % int(round(speed))))
			get_viewport().set_input_as_handled()
			return
		if hud != null:
			if k == GameSettings.key_of("build_menu") or k == KEY_TAB:
				hud.toggle_build_panel()
				get_viewport().set_input_as_handled()
				return
			if k == GameSettings.key_of("equip"):
				hud.toggle_equip_panel()
				get_viewport().set_input_as_handled()
				return
			if k == GameSettings.key_of("transfer"):
				hud.toggle_transfer_panel()
				get_viewport().set_input_as_handled()
				return
			if k == GameSettings.key_of("tactical_map"):
				hud.toggle_tactical_map()
				get_viewport().set_input_as_handled()
				return
			if k == GameSettings.key_of("help"):
				hud.toggle_help_panel()
				get_viewport().set_input_as_handled()
				return
			if hud.has_blocking_modal():
				return
	if view != null:
		if hard_modal:
			if e is InputEventMouseButton and not e.pressed:
				view.handle_input(e)
			return
		view.handle_input(e)

func _process(delta: float) -> void:
	if not world.active_pause_allowed():
		paused = false
	hud.active_pause = paused
	hud.sim_speed = speed
	if view != null:
		view.sim_paused = paused or menu_open or world.is_over
		view.input_blocked = menu_open or world.is_over or hud.has_blocking_modal()
		if view.input_blocked and not _was_input_blocked:
			view.clear_manual_input()
		_was_input_blocked = view.input_blocked
	if paused or menu_open or world.is_over:
		return
	_autosave_t -= delta
	if _autosave_t <= 0.0:
		_autosave_t = AUTOSAVE_EVERY
		_save("Autoguardado")
	_accum += delta * speed
	var steps := 0
	while _accum >= world.tick_dt and steps < 6:
		world.tick()
		_accum -= world.tick_dt
		steps += 1
	if steps == 6:
		_accum = 0.0

func _toggle_mute() -> void:
	sfx.muted = not sfx.muted
	GameSettings.muted = sfx.muted
	GameSettings.save_cfg()
	sfx.apply_settings()
	view.flash("Sonido " + ("apagado" if sfx.muted else "encendido"))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and world != null:
		_save("")
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and view != null:
		view.clear_manual_input()
