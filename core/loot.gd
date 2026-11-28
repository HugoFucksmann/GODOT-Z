class_name Loot
extends RefCounted
## Sorteo del contenido de un contenedor según la tabla del tipo de lugar (decisión 48).

const QTY := {
	"materiales": [3, 8], "comida": [2, 5], "agua": [2, 5], "medicina": [1, 2], "municion": [6, 15],
}

static func pick_weighted(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	if total <= 0.0:
		return ""
	var r := rng.randf() * total
	for k in weights:
		r -= float(weights[k])
		if r <= 0.0:
			return k
	return weights.keys()[-1]

## Rellena `c` (resources, ammo, items) para un lugar.
static func roll(c: LootContainer, lugar_def: Dictionary, lugares: Dictionary, equipo: Dictionary, rng: RandomNumberGenerator) -> void:
	c.resources = {}
	c.ammo = {}
	c.items = []
	var rolls := rng.randi_range(2, 4)
	for _r in rolls:
		var cat := pick_weighted(lugar_def["tabla_botin"], rng)
		match cat:
			"materiales", "comida", "agua", "medicina":
				var q: Array = QTY[cat]
				c.resources[cat] = c.resources.get(cat, 0) + rng.randi_range(q[0], q[1])
			"municion":
				var t := pick_weighted(lugar_def.get("municion_tipos", {"balas_pistola": 100}), rng)
				if t != "":
					var q: Array = QTY["municion"]
					c.ammo[t] = c.ammo.get(t, 0) + rng.randi_range(q[0], q[1])
			"arma":
				var tipo := pick_weighted(lugar_def.get("armas_tipos", {"cuerpo_a_cuerpo": 100}), rng)
				var cands: Array = []
				for a in equipo["armas"]:
					if a["tipo"] == tipo:
						cands.append(a["id"])
				if not cands.is_empty():
					c.items.append(cands[rng.randi() % cands.size()])
			"equipo":
				var split: Dictionary = lugares["equipo_tipos_por_lugar"].get(lugar_def["id"], {"capacidad": 100, "armadura": 0})
				var which := pick_weighted(split, rng)
				var src: Array = equipo["capacidad"] if which == "capacidad" else equipo["armaduras"]
				if not src.is_empty():
					c.items.append(src[rng.randi() % src.size()]["id"])
