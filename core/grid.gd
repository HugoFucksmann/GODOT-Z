class_name Grid
extends RefCounted
## Estado de la grilla: terreno estático (ríos/puentes/paredes de edificio), pieza y vida de cada tile, obras en curso y operadores. Sin Nodes ni input.

signal cell_changed(i: int)
signal piece_destroyed(cell: Vector2i, piece_id: String)
signal central_destroyed

const CENTRAL_ID := "central"
const TERRAIN_OPEN := 0
const TERRAIN_WATER := 1
const TERRAIN_BRIDGE := 2
const TERRAIN_WALL := 3

var width: int
var height: int
var central: Vector2i
var central_idx: int
var build_radius: float
var obra_vida_rel := 0.25
var defs: Dictionary = {}              # id -> definición (piezas.json + central)
var terrain := PackedByteArray()       # 0 = abierto, 1 = agua, 2 = puente, 3 = pared edificio
var piece := PackedStringArray()        # id por tile ("" = libre)
var hp := PackedFloat32Array()
var blocks := PackedByteArray()         # 1 = bloquea a los zombies (piezas destructibles)
var piece_rot := PackedByteArray()      # orientación 0..3 (pasos de 90°: 0=Sur/+Z, 1=Este/+X, 2=Norte/-Z, 3=Oeste/-X)
var blueprints: Dictionary = {}         # idx -> {"id", "progress"}  (decisión 71: no bloquean)
var upgrades: Dictionary = {}           # idx -> {"id", "progress"}  (mejora en sitio de material)
var operators: Dictionary = {}          # idx -> id de personaje
var version := 0                        # sube con cada cambio de la grilla
var field_dirty := false                # marcado cuando un muro bloqueante recibe daño o se repara
var bases: Array = []                   # [{"cell": Vector2i, "radius": float}]: central y puestos avanzados

func _init(w: int, h: int, piece_defs: Array, central_def: Dictionary, radio_construccion: float, central_cell: Vector2i = Vector2i(-1, -1)) -> void:
	width = w
	height = h
	build_radius = radio_construccion
	for d in piece_defs:
		defs[d["id"]] = d
	var c := central_def.duplicate()
	c["id"] = CENTRAL_ID
	c["bloquea"] = true
	c["bloquea_balas"] = true
	defs[CENTRAL_ID] = c
	var n := w * h
	terrain.resize(n)
	terrain.fill(TERRAIN_OPEN)
	piece.resize(n)
	hp.resize(n)
	blocks.resize(n)
	piece_rot.resize(n)
	piece_rot.fill(0)
	central = central_cell if central_cell.x >= 0 else Vector2i(w / 2, h / 2)
	central_idx = idx(central.x, central.y)
	bases.append({"cell": central, "radius": radio_construccion})
	_put(central_idx, CENTRAL_ID)

func add_base(cell: Vector2i, radius: float) -> void:
	bases.append({"cell": cell, "radius": radius})

func remove_base(cell: Vector2i) -> void:
	for k in range(bases.size() - 1, 0, -1):
		if bases[k]["cell"] == cell:
			bases.remove_at(k)

func idx(x: int, y: int) -> int:
	return y * width + x

func cell_of(i: int) -> Vector2i:
	return Vector2i(i % width, i / width)

func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height

func is_terrain_blocked(i: int) -> bool:
	var t := terrain[i]
	return t == TERRAIN_WATER or t == TERRAIN_WALL

func set_terrain(cell: Vector2i, t: int) -> void:
	if in_bounds(cell.x, cell.y):
		terrain[idx(cell.x, cell.y)] = t

## ¿Hay alguna pieza construida cuya definición tenga esta propiedad en true? (p. ej. "desbloquea_craft_municion")
func has_piece_with_flag(flag: String) -> bool:
	var seen := {}
	for p in piece:
		if p == "" or seen.has(p):
			continue
		seen[p] = true
		if bool(defs[p].get(flag, false)):
			return true
	return false

func is_orientable(id: String) -> bool:
	return defs.has(id) and PieceRules.is_orientable(defs[id])

func has_piece(id: String) -> bool:
	for p in piece:
		if p == id:
			return true
	return false

func max_hp(id: String) -> float:
	return float(defs[id]["vida"])

static func rot_to_yaw(rot: int) -> float:
	return float(posmod(rot, 4)) * (PI * 0.5)

static func rot_to_dir(rot: int) -> Vector2i:
	match posmod(rot, 4):
		1:
			return Vector2i(1, 0)
		2:
			return Vector2i(0, -1)
		3:
			return Vector2i(-1, 0)
	return Vector2i(0, 1)

static func rot_label(rot: int) -> String:
	match posmod(rot, 4):
		1:
			return "Este"
		2:
			return "Norte"
		3:
			return "Oeste"
	return "Sur"

func _put(i: int, id: String, rot: int = 0) -> void:
	var d: Dictionary = defs[id]
	piece[i] = id
	hp[i] = d["vida"]
	blocks[i] = 1 if d.get("bloquea", true) else 0
	piece_rot[i] = posmod(rot, 4) if PieceRules.is_orientable(d) else 0
	version += 1
	cell_changed.emit(i)

func _clear(i: int) -> void:
	piece[i] = ""
	hp[i] = 0.0
	blocks[i] = 0
	piece_rot[i] = 0
	upgrades.erase(i)
	operators.erase(i)
	version += 1
	cell_changed.emit(i)

## Motivo del rechazo o "" si el tile es válido para construir (sin mirar materiales).
func can_build(cell: Vector2i, id: String) -> String:
	if not defs.has(id) or id == CENTRAL_ID or id == "puesto":
		return "pieza_desconocida"
	if not in_bounds(cell.x, cell.y):
		return "fuera_del_mapa"
	var in_range := false
	for b in bases:
		if Vector2(cell - b["cell"]).length() <= b["radius"]:
			in_range = true
			break
	if not in_range:
		return "fuera_de_radio"
	var i := idx(cell.x, cell.y)
	if is_terrain_blocked(i):
		return "terreno_bloqueado"
	if terrain[i] == TERRAIN_BRIDGE:
		return "terreno_puente"
	if piece[i] != "" or blueprints.has(i):
		return "ocupado"
	return ""

## Coloca una pieza ya terminada. Devuelve "" si pudo o el motivo del rechazo.
func place(cell: Vector2i, id: String, rot: int = 0) -> String:
	var err := can_build(cell, id)
	if err != "":
		return err
	_put(idx(cell.x, cell.y), id, rot)
	return ""

func set_piece_rot(cell: Vector2i, rot: int) -> bool:
	if not in_bounds(cell.x, cell.y):
		return false
	var i := idx(cell.x, cell.y)
	if piece[i] == "" or i == central_idx or not is_orientable(piece[i]):
		return false
	var nr := posmod(rot, 4)
	if piece_rot[i] == nr:
		return false
	piece_rot[i] = nr
	version += 1
	cell_changed.emit(i)
	return true

func start_blueprint(cell: Vector2i, id: String, rot: int = 0) -> String:
	var err := can_build(cell, id)
	if err != "":
		return err
	var max_bp_hp := maxf(float(defs[id]["vida"]) * obra_vida_rel, 10.0)
	blueprints[idx(cell.x, cell.y)] = {"id": id, "progress": 0.0, "hp": max_bp_hp, "max_hp": max_bp_hp, "rot": posmod(rot, 4) if PieceRules.is_orientable(defs[id]) else 0}
	version += 1
	cell_changed.emit(idx(cell.x, cell.y))
	return ""

func damage_blueprint(i: int, amount: float) -> bool:
	if not blueprints.has(i):
		return false
	var bp: Dictionary = blueprints[i]
	bp["hp"] = float(bp.get("hp", 20.0)) - amount
	if bp["hp"] > 0.0:
		return false
	var bp_id := str(bp["id"])
	blueprints.erase(i)
	version += 1
	cell_changed.emit(i)
	piece_destroyed.emit(cell_of(i), bp_id)
	return true

func finish_blueprint(i: int) -> void:
	var bp: Dictionary = blueprints[i]
	var rot := int(bp.get("rot", 0))
	blueprints.erase(i)
	_put(i, bp["id"], rot)

func cancel_blueprint(i: int) -> void:
	blueprints.erase(i)
	version += 1
	cell_changed.emit(i)

func can_upgrade(cell: Vector2i) -> String:
	if not in_bounds(cell.x, cell.y):
		return "fuera_del_mapa"
	var i := idx(cell.x, cell.y)
	var id := piece[i]
	if id == "":
		return "sin_pieza"
	if upgrades.has(i):
		return "ya_mejorando"
	if defs[id].get("mejora_a", "") == "":
		return "nivel_maximo"
	if hp[i] < max_hp(id) - 0.5:
		return "requiere_reparar"
	return ""

func start_upgrade(cell: Vector2i) -> String:
	var err := can_upgrade(cell)
	if err != "":
		return err
	var i := idx(cell.x, cell.y)
	var next_id: String = defs[piece[i]]["mejora_a"]
	upgrades[i] = {"id": next_id, "progress": 0.0}
	version += 1
	cell_changed.emit(i)
	return ""

func finish_upgrade(i: int) -> String:
	var up: Dictionary = upgrades[i]
	var next_id: String = up["id"]
	var rot := int(piece_rot[i])
	upgrades.erase(i)
	_put(i, next_id, rot)
	return next_id

func cancel_upgrade(i: int) -> void:
	upgrades.erase(i)
	version += 1
	cell_changed.emit(i)

func remove(cell: Vector2i) -> bool:
	if not in_bounds(cell.x, cell.y):
		return false
	var i := idx(cell.x, cell.y)
	if i == central_idx or piece[i] == "puesto":
		return false
	if blueprints.has(i):
		cancel_blueprint(i)
		return true
	if piece[i] == "":
		return false
	_clear(i)
	return true

## Aplica daño a la pieza del tile. Devuelve true si la destruyó.
func damage(i: int, amount: float) -> bool:
	if i == central_idx:
		return false   # la base central es indestructible: la derrota es solo por muerte de los personajes
	hp[i] -= amount
	if hp[i] > 0.0:
		if blocks[i] == 1:
			field_dirty = true
		return false
	var id := piece[i]
	if i == central_idx:
		hp[i] = 0.0
		central_destroyed.emit()
		return true
	_clear(i)
	piece_destroyed.emit(cell_of(i), id)
	return true

func repair(i: int, amount: float) -> void:
	hp[i] = minf(hp[i] + amount, max_hp(piece[i]))
	if blocks[i] == 1:
		field_dirty = true

func trap_damage(i: int) -> float:
	var id := piece[i]
	if id == "":
		return 0.0
	return defs[id].get("danio_por_paso", 0.0)

func trap_slow(i: int) -> float:
	var id := piece[i]
	if id == "":
		return 0.0
	return float(defs[id].get("ralentiza", 0.0))

## Un personaje puede pisar el tile (no es agua/pared de edificio, ni pieza sólida salvo puerta).
func walkable_for_characters(i: int) -> bool:
	if is_terrain_blocked(i):
		return false
	var id := piece[i]
	if id == "":
		return true
	if i == central_idx:
		return false
	var d: Dictionary = defs[id]
	return not d.get("bloquea", true) or d.get("atraviesan_personajes", false)
