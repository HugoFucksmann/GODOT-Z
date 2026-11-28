class_name Loot
extends RefCounted
## Sorteo del contenido de un contenedor según la tabla del tipo de lugar (decisión 48).

const QTY := {
	"madera": [4, 9], "piedra": [3, 7], "metal": [2, 6],
	"comida": [2, 5], "agua": [2, 5], "medicina": [1, 2], "municion": [6, 15],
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

static func _effective_tier_weights(lugar_def: Dictionary, zone_tier: int) -> Dictionary:
	var base_w: Dictionary = lugar_def.get("tier_pesos", {"1": 90, "2": 10, "3": 0})
	var out := {
		"1": float(base_w.get("1", 0)),
		"2": float(base_w.get("2", 0)),
		"3": float(base_w.get("3", 0)),
	}
	var lugar_tier := int(lugar_def.get("tier", 1))
	if zone_tier >= 2:
		out["2"] += 12.0 * float(zone_tier - 1)
		out["1"] = maxf(out["1"] - 10.0 * float(zone_tier - 1), 4.0)
	if zone_tier >= 3 and (out["3"] > 0.0 or lugar_tier >= 2):
		out["3"] += 16.0
		out["1"] = maxf(out["1"] - 8.0, 2.0)
	return out

static func _pick_by_tier(entries: Array, tier_weights: Dictionary, rng: RandomNumberGenerator, filter_key: String = "", filter_val: String = "") -> String:
	var pool: Array = []
	for e in entries:
		if filter_key == "" or str(e.get(filter_key, "")) == filter_val:
			pool.append(e)
	if pool.is_empty():
		return ""
	var target_tier := int(pick_weighted(tier_weights, rng))
	var exact: Array = []
	for e in pool:
		if int(e.get("tier", 1)) == target_tier:
			exact.append(e["id"])
	if not exact.is_empty():
		return exact[rng.randi() % exact.size()]
	var best_dist := 99
	var fallback: Array = []
	for e in pool:
		var t := int(e.get("tier", 1))
		var d := absi(t - target_tier)
		if d < best_dist:
			best_dist = d
			fallback = [e["id"]]
		elif d == best_dist:
			fallback.append(e["id"])
	return fallback[rng.randi() % fallback.size()]

## Rellena `c` (resources, ammo, items) para un lugar respetando el tier de edificio y zona.
static func roll(c: LootContainer, lugar_def: Dictionary, lugares: Dictionary, equipo: Dictionary, rng: RandomNumberGenerator, zone_tier: int = 1) -> void:
	c.resources = {}
	c.ammo = {}
	c.items = []
	c.zone_tier = zone_tier
	var tier_weights := _effective_tier_weights(lugar_def, zone_tier)
	var rolls := rng.randi_range(2, 4)
	if zone_tier >= 3 or (zone_tier == 2 and rng.randf() < 0.5):
		rolls += 1
	var qty_mul := 1.0 + 0.25 * float(maxi(zone_tier - 1, 0))
	var guaranteed := str(lugar_def.get("garantizado", ""))
	for r_i in rolls:
		var cat := guaranteed if (r_i == 0 and guaranteed != "") else pick_weighted(lugar_def["tabla_botin"], rng)
		match cat:
			"madera", "piedra", "metal", "comida", "agua", "medicina":
				var q: Array = QTY[cat]
				var amt := int(round(float(rng.randi_range(q[0], q[1])) * qty_mul))
				c.resources[cat] = c.resources.get(cat, 0) + maxi(amt, 1)
			"municion":
				var t := pick_weighted(lugar_def.get("municion_tipos", {"balas_pistola": 100}), rng)
				if t != "":
					var q: Array = QTY["municion"]
					var amt := int(round(float(rng.randi_range(q[0], q[1])) * qty_mul))
					c.ammo[t] = c.ammo.get(t, 0) + maxi(amt, 1)
			"arma":
				var tipo := pick_weighted(lugar_def.get("armas_tipos", {"cuerpo_a_cuerpo": 100}), rng)
				var aid := _pick_by_tier(equipo["armas"], tier_weights, rng, "tipo", tipo)
				if aid != "":
					c.items.append(aid)
			"equipo":
				var split: Dictionary = lugares["equipo_tipos_por_lugar"].get(lugar_def["id"], {"capacidad": 100, "armadura": 0})
				var which := pick_weighted(split, rng)
				var src: Array = equipo["capacidad"] if which == "capacidad" else equipo["armaduras"]
				var eid := _pick_by_tier(src, tier_weights, rng)
				if eid != "":
					c.items.append(eid)
