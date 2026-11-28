extends Node
## Partida: crea o carga el mundo, avanza los ticks, pausa activa, menú de pausa y guardado.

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

func _ready() -> void:
	data = DataLoader.load_all()
	if SaveGame.load_requested:
		SaveGame.load_requested = false
		world = SaveGame.load_world(data)
	if world == null:
		world = World.new(data, randi())
	view = WorldView.new()
	add_child(view)
	view.setup(world)
	hud = Hud.new()
	add_child(hud)
	hud.setup(world, view)
	sfx = Sfx.new()
	add_child(sfx)
	sfx.setup(world, view)
	hud.resume_requested.connect(func(): _set_menu(false))
	hud.menu_requested.connect(_to_menu)
	hud.restart_requested.connect(func():
		SaveGame.delete()
		get_tree().reload_current_scene())
	hud.save_requested.connect(func(): _save("Partida guardada"))
	paused = data["balance"]["jugador"]["inicio_pausado"]
	world.defeated.connect(func(_r): SaveGame.delete())

func _save(msg: String) -> void:
	if world.is_over:
		return
	if SaveGame.save(world):
		view.flash(msg)

func _to_menu() -> void:
	_save("Partida guardada")
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _set_menu(open: bool) -> void:
	menu_open = open
	hud.paused_menu = open

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_SPACE and not menu_open:
			paused = not paused
		elif e.keycode == KEY_ESCAPE:
			_set_menu(not menu_open)
		elif e.keycode == KEY_S and e.ctrl_pressed:
			_save("Partida guardada")
		elif e.keycode == KEY_M:
			sfx.muted = not sfx.muted
			view.flash("Sonido " + ("apagado" if sfx.muted else "encendido"))
		elif e.keycode == KEY_EQUAL or e.keycode == KEY_KP_ADD:
			speed = minf(speed * 2.0, 4.0)
			view.flash("Velocidad x%s" % str(speed))
		elif e.keycode == KEY_MINUS or e.keycode == KEY_KP_SUBTRACT:
			speed = maxf(speed / 2.0, 0.5)
			view.flash("Velocidad x%s" % str(speed))

func _process(delta: float) -> void:
	hud.active_pause = paused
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

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and world != null:
		_save("")
