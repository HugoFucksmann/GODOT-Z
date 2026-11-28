class_name DataLoader
extends RefCounted
## Lee los catálogos JSON de res://data. Es el único punto que toca el sistema de archivos.

static func load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("No se pudo abrir %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed == null:
		push_error("JSON inválido: %s" % path)
	return parsed

static func load_all() -> Dictionary:
	return {
		"balance": load_json("res://data/balance.json"),
		"piezas": load_json("res://data/piezas.json")["piezas"],
		"tabla_manejo": load_json("res://data/piezas.json")["tabla_manejo_defensas"],
		"zombies": load_json("res://data/zombies.json")["tipos"],
		"equipo": load_json("res://data/equipo.json"),
		"lugares": load_json("res://data/lugares.json"),
		"personajes": load_json("res://data/personajes.json"),
		"mapa": load_json("res://data/mapa.json"),
		"assets": load_json("res://data/assets.json"),
	}
