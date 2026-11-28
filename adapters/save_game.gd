class_name SaveGame
extends RefCounted
## Guardado en disco (user://): múltiples slots + autoguardado + récords históricos de supervivencia.

const PATH := "user://savegame.json"
const RECORDS_PATH := "user://records.json"
const SLOT_COUNT := 3

## La escena de partida lee esto al arrancar: si >= 0 carga ese slot; -1 = slot rápido; -2 = nueva partida.
static var load_requested := false
static var requested_slot := -1

static func slot_path(slot: int) -> String:
	if slot < 0:
		return PATH
	return "user://save_slot_%d.json" % slot

static func exists(slot: int = -1) -> bool:
	return FileAccess.file_exists(slot_path(slot))

static func any_exists() -> bool:
	if exists(-1) and not read_raw(-1).is_empty():
		return true
	for s in SLOT_COUNT:
		if exists(s) and not read_raw(s).is_empty():
			return true
	return false

static func save(w: World, ui_state: Dictionary = {}, slot: int = -1) -> bool:
	var f := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	var d := WorldSave.to_dict(w, ui_state)
	d["saved_at"] = Time.get_datetime_string_from_system(false, true)
	f.store_string(JSON.stringify(d))
	return true

static func read_raw(slot: int = -1) -> Dictionary:
	var p := slot_path(slot)
	if not FileAccess.file_exists(p):
		return {}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	var ver := int(d.get("v", 0))
	if ver != WorldSave.VERSION:
		return {}
	if typeof(d.get("explored")) != TYPE_STRING or typeof(d.get("pieces")) != TYPE_ARRAY or typeof(d.get("chars")) != TYPE_ARRAY:
		return {}
	return d

static func load_world(data: Dictionary, slot: int = -1) -> World:
	var d := read_raw(slot)
	if d.is_empty():
		return null
	return WorldSave.from_dict(data, d)

static func slot_summary(slot: int) -> Dictionary:
	var d := read_raw(slot)
	if d.is_empty():
		return {}
	return {
		"slot": slot,
		"time": float(d.get("time", 0.0)),
		"wave_n": int(d.get("wave_n", 0)),
		"kills": int(d.get("kills", 0)),
		"saved_at": str(d.get("saved_at", "")),
	}

static func delete(slot: int = -1) -> void:
	if exists(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_path(slot)))

static func load_records() -> Array:
	if not FileAccess.file_exists(RECORDS_PATH):
		return []
	var f := FileAccess.open(RECORDS_PATH, FileAccess.READ)
	if f == null:
		return []
	var v: Variant = JSON.parse_string(f.get_as_text())
	if typeof(v) == TYPE_ARRAY:
		return v
	return []

static func record_run(w: World, reason: String = "") -> void:
	if w == null:
		return
	var recs := load_records()
	recs.append({
		"time": w.game_time,
		"day": w.day_number(),
		"waves": w.wave_n,
		"kills": w.swarm.kills,
		"score": int(round(w.progress())),
		"explored": w.explored_percent(),
		"reason": reason if reason != "" else w.over_reason,
		"date": Time.get_datetime_string_from_system(false, true),
	})
	recs.sort_custom(func(a, b): return float(a.get("time", 0.0)) > float(b.get("time", 0.0)))
	if recs.size() > 8:
		recs = recs.slice(0, 8)
	var f := FileAccess.open(RECORDS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(recs))
