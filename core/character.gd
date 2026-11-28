class_name Character
extends RefCounted
## Miembro de la comunidad. Todos usan este mismo modelo (docs/09_TECNICO.md).

var id := 0
var char_name := ""
var pos := Vector2.ZERO
var max_hp := 100.0
var hp := 100.0
var alive := true
var dominated: Array = []             # tipos de arma que domina
var manejo_defensas := 0

var weapon := ""                       # id de arma ("" = ataque básico)
var armor := ""
var pack := ""                         # ítem de capacidad equipado
var ammo: Dictionary = {}              # id munición -> cantidad
var loot: Dictionary = {}              # recurso -> cantidad (botín en la mochila)

# Órdenes: {"type": "idle|move|attack|loot|build|repair|operate|recruit", ...}
var order: Dictionary = {"type": "idle"}
var path := PackedVector2Array()
var path_i := 0
var repath_t := 0.0
var cooldown := 0.0
var work := 0.0
var repair_acc := 0.0
var last_hit_t := -100.0
var retreat_t := 0.0

func is_idle() -> bool:
	return order["type"] == "idle"

func set_order(o: Dictionary) -> void:
	order = o
	path = PackedVector2Array()
	path_i = 0
	repath_t = 0.0
	work = 0.0
	repair_acc = 0.0
