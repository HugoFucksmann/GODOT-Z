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

static var _piece_defs: Dictionary = {}
static var _zombie_defs: Dictionary = {}

## Definición de una pieza por id (cache de piezas.json) para la capa visual, que no recibe el World.
## "central" y "puesto" son piezas internas y no están en el catálogo.
static func piece_def(id: String) -> Dictionary:
	if _piece_defs.is_empty():
		for d in _load_dict("res://data/piezas.json").get("piezas", []):
			_piece_defs[str(d["id"])] = d
		_piece_defs["puesto"] = {"id": "puesto", "bloquea_balas": true, "altura_visual": 3.3}
		_piece_defs["central"] = {"id": "central", "bloquea_balas": true}
	return _piece_defs.get(id, {})

## Definición de un tipo de zombi por id (cache de zombies.json).
static func zombie_def(id: String) -> Dictionary:
	if _zombie_defs.is_empty():
		for z in _load_dict("res://data/zombies.json").get("tipos", []):
			_zombie_defs[str(z["id"])] = z
	return _zombie_defs.get(id, {})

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
