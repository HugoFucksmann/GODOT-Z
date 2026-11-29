class_name PieceRules
extends RefCounted
## Reglas de piezas leídas de data/piezas.json. El código pregunta por propiedades (flags y
## valores del JSON), no por IDs: una pieza nueva solo necesita su entrada en el catálogo.
##
## Propiedades opcionales por pieza (todas con valor por defecto):
##   orientable (true)        puede rotarse con R y se guarda su orientación
##   bloquea_balas (false)    corta la línea de tiro (muros, puertas)
##   requiere_operador        torre que necesita un personaje dentro
##   danio + alcance          defensa que dispara (torreta si no requiere operador)
##   radio_luz                ilumina de noche (foco)
##   categoria == "trampas"   trampa de paso
##   rotor_visual (false)     modelo con pieza giratoria que se anima al activarse
##   altura_visual            altura de la barra de vida (m), por defecto 2.35
##   altura_aviso             altura del aviso de falta de munición (m), por defecto 2.05
##   altura_disparo           altura desde la que sale el disparo de un operador (m), por defecto 2.85
##   altura_operador          altura del "?" de torre sin operador (m), por defecto 3.05

const DEFAULT_BAR_HEIGHT := 2.35
const DEFAULT_WARN_HEIGHT := 2.05
const DEFAULT_SHOT_HEIGHT := 2.85
const DEFAULT_OPERATOR_HEIGHT := 3.05


static func is_orientable(d: Dictionary) -> bool:
	return bool(d.get("orientable", true))


static func blocks_bullets(d: Dictionary) -> bool:
	return bool(d.get("bloquea_balas", false))


static func is_tower(d: Dictionary) -> bool:
	return bool(d.get("requiere_operador", false))


static func is_turret(d: Dictionary) -> bool:
	return d.has("danio") and d.has("alcance") and not is_tower(d)


static func is_shooter(d: Dictionary) -> bool:
	return d.has("danio") and d.has("alcance")


static func is_light(d: Dictionary) -> bool:
	return d.has("radio_luz")


static func is_trap(d: Dictionary) -> bool:
	return str(d.get("categoria", "")) == "trampas"


static func has_rotor(d: Dictionary) -> bool:
	return bool(d.get("rotor_visual", false))


static func bar_height(d: Dictionary) -> float:
	return float(d.get("altura_visual", DEFAULT_BAR_HEIGHT))


static func warn_height(d: Dictionary) -> float:
	return float(d.get("altura_aviso", DEFAULT_WARN_HEIGHT))


static func shot_height(d: Dictionary) -> float:
	return float(d.get("altura_disparo", DEFAULT_SHOT_HEIGHT))


static func operator_height(d: Dictionary) -> float:
	return float(d.get("altura_operador", DEFAULT_OPERATOR_HEIGHT))
