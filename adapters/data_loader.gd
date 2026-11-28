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

static func _load_dict(path: String) -> Dictionary:
	var v: Variant = load_json(path)
	if v is Dictionary:
		return v
	if v != null:
		push_error("Se esperaba un objeto JSON en %s" % path)
	return {}

static func load_all() -> Dictionary:
	var piezas_doc := _load_dict("res://data/piezas.json")
	var zombies_doc := _load_dict("res://data/zombies.json")
	return {
		"balance": _load_dict("res://data/balance.json"),
		"piezas": piezas_doc.get("piezas", []),
		"tabla_manejo": piezas_doc.get("tabla_manejo_defensas", {}),
		"zombies": zombies_doc.get("tipos", []),
		"equipo": _load_dict("res://data/equipo.json"),
		"lugares": _load_dict("res://data/lugares.json"),
		"personajes": _load_dict("res://data/personajes.json"),
		"mapa": _load_dict("res://data/mapa.json"),
		"assets": _load_dict("res://data/assets.json"),
	}
