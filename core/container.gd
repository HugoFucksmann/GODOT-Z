class_name LootContainer
extends RefCounted
## Contenedor saqueable: ciudades, bases militares y cuerpos (docs/03_EXPLORACION.md).

var id := 0
var pos := Vector2.ZERO
var lugar := ""                        # tipo de lugar ("casa", "hospital", ... o "cuerpo")
var zone_tier := 1                     # nivel de peligro del POI donde se generó (1..3)
var resources: Dictionary = {}         # madera, piedra, metal, comida, agua, medicina
var ammo: Dictionary = {}
var items: Array = []                  # ids de armas/equipo
var restock_in := -1.0                 # segundos para reponerse (-1 = no se repone, ej. cuerpos)
var reanimate_in := -1.0               # segundos para reanimarse si es cuerpo (-1 = desactivado)
var is_body := false
var body_name := ""
var no_restock := false                # true para botines únicos (campamentos desmantelados)

func is_empty() -> bool:
	return resources.is_empty() and ammo.is_empty() and items.is_empty()
