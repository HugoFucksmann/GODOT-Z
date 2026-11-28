class_name SaveGame
extends RefCounted
## Guardado en disco (user://). Serializa el estado del core con WorldSave.

const PATH := "user://savegame.json"

## La escena de partida lee esto al arrancar: si es true, carga el guardado en vez de empezar de cero.
static var load_requested := false

static func exists() -> bool:
	return FileAccess.file_exists(PATH)

static func save(w: World) -> bool:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(WorldSave.to_dict(w)))
	return true

static func load_world(data: Dictionary) -> World:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return null
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY or int(d.get("v", 0)) != WorldSave.VERSION:
		return null
	return WorldSave.from_dict(data, d)

static func delete() -> void:
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
