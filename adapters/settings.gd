class_name GameSettings
extends RefCounted
## Configuración persistente del jugador en user://settings.cfg (audio, pantalla, jugabilidad y atajos reasignables).

const PATH := "user://settings.cfg"

const DEFAULT_KEYS := {
	"pause": KEY_SPACE,
	"build_menu": KEY_G,
	"upgrade": KEY_U,
	"demolish": KEY_X,
	"repair": KEY_V,
	"hold": KEY_K,
	"equip": KEY_E,
	"transfer": KEY_I,
	"tactical_map": KEY_T,
	"cycle_base": KEY_B,
	"heal": KEY_C,
	"dodge": KEY_F,
	"flashlight": KEY_L,
	"help": KEY_H,
	"mute": KEY_M,
}

const KEY_LABELS := {
	"pause": "Pausa activa",
	"build_menu": "Menú de piezas",
	"upgrade": "Modo mejorar",
	"demolish": "Modo demoler",
	"repair": "Reparar dañadas",
	"hold": "Posición de guardia",
	"equip": "Equipo y munición",
	"transfer": "Intercambiar PJs",
	"tactical_map": "Mapa táctico",
	"cycle_base": "Cambiar base",
	"heal": "Curar seleccionado",
	"dodge": "Esquivar / rodar",
	"flashlight": "Linterna",
	"help": "Ayuda",
	"mute": "Silenciar sonido",
}

static var master_vol := 1.0
static var sfx_vol := 0.9
static var ambient_vol := 0.75
static var muted := false
static var fullscreen := false
static var shadows := true
static var cam_speed := 1.0
static var mouse_look := true   # el mouse gira la cámara (cursor capturado, mira al centro)
static var active_pause := true
static var hide_wave_direction := false
static var keys: Dictionary = DEFAULT_KEYS.duplicate()
static var _loaded := false

static func ensure_loaded() -> void:
	if _loaded:
		return
	load_cfg()

static func load_cfg() -> void:
	_loaded = true
	keys = DEFAULT_KEYS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	master_vol = float(cfg.get_value("audio", "master_vol", 1.0))
	sfx_vol = float(cfg.get_value("audio", "sfx_vol", 0.9))
	ambient_vol = float(cfg.get_value("audio", "ambient_vol", 0.75))
	muted = bool(cfg.get_value("audio", "muted", false))
	fullscreen = bool(cfg.get_value("video", "fullscreen", false))
	shadows = bool(cfg.get_value("video", "shadows", true))
	cam_speed = float(cfg.get_value("gameplay", "cam_speed", 1.0))
	mouse_look = bool(cfg.get_value("gameplay", "mouse_look", true))
	active_pause = bool(cfg.get_value("gameplay", "active_pause", true))
	hide_wave_direction = bool(cfg.get_value("gameplay", "hide_wave_direction", false))
	for act in DEFAULT_KEYS:
		keys[act] = int(cfg.get_value("keys", act, DEFAULT_KEYS[act]))

static func save_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_vol", master_vol)
	cfg.set_value("audio", "sfx_vol", sfx_vol)
	cfg.set_value("audio", "ambient_vol", ambient_vol)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "shadows", shadows)
	cfg.set_value("gameplay", "cam_speed", cam_speed)
	cfg.set_value("gameplay", "mouse_look", mouse_look)
	cfg.set_value("gameplay", "active_pause", active_pause)
	cfg.set_value("gameplay", "hide_wave_direction", hide_wave_direction)
	for act in keys:
		cfg.set_value("keys", act, int(keys[act]))
	cfg.save(PATH)

static func reset_defaults() -> void:
	master_vol = 1.0
	sfx_vol = 0.9
	ambient_vol = 0.75
	muted = false
	fullscreen = false
	shadows = true
	cam_speed = 1.0
	mouse_look = true
	active_pause = true
	hide_wave_direction = false
	keys = DEFAULT_KEYS.duplicate()
	save_cfg()

static func key_of(action: String) -> int:
	ensure_loaded()
	return int(keys.get(action, DEFAULT_KEYS.get(action, KEY_NONE)))

static func key_name(action: String) -> String:
	return OS.get_keycode_string(key_of(action))

static func apply_display() -> void:
	ensure_loaded()
	if DisplayServer.get_name() == "headless":
		return
	var target := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target:
		DisplayServer.window_set_mode(target)

static func apply_to_world(w: World) -> void:
	ensure_loaded()
	if w == null:
		return
	w.bal["jugador"]["pausa_activa_habilitada"] = active_pause
	w.bal["oleadas"]["ocultar_direccion"] = hide_wave_direction
