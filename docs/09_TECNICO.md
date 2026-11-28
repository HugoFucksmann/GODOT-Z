# Técnico

## Motor
Godot 4, proyecto único. Se desarrolla para PC; el export a Android (iOS requiere Mac) se evalúa después (decisión 61).

## Principios
- Lógica del juego separada de UI y motor.
- Datos fuera del código.
- El core se puede testear sin abrir escenas.

## Estructura propuesta
```
project/
├── core/       # reglas, oleadas, economía, pathfinding, estado (clases puras, sin Node)
├── data/       # stats de torres, zombies, oleadas (Resource/JSON)
├── adapters/   # render, input, audio, guardado
├── scenes/     # escenas de Godot
├── ui/         # HUD y menús
└── tests/
```

## Datos iniciales
Borrador de catálogos en `data/`: `piezas.json`, `zombies.json`, `equipo.json`, `lugares.json`, `personajes.json` y `balance.json`. Todos los valores son provisorios y se calibran con el prototipo.

## Reglas
- `core/` no usa `Node`, escenas ni input.
- La UI lee el estado y emite comandos al core.
- El core emite eventos; render y audio reaccionan a ellos.
- Guardado serializa solo el estado del core.

## Personajes
- Todos los personajes de la comunidad usan el mismo modelo: vida, estadísticas, habilidades, mochila (botín y munición), equipamiento y órdenes.
- Cualquier personaje puede recibir cualquier comando (mover, atacar, construir, saquear, ocupar puesto). Las diferencias salen de sus datos, no de tipos distintos.
- La selección y el cambio de personaje son de la UI; el core solo recibe comandos dirigidos a un personaje.
- Atributos de cada personaje: vida máxima, tipos de arma que domina y nivel de manejo de defensas, en `data/` (ver `11_PERSONAJES.md`).
- Reserva común en el estado de la comunidad: comida, agua, materiales, medicina y un stock de munición para reponer (ver `06_ECONOMIA.md`). Umbral de hambre/sed y pérdida de vida configurables en `data/`.
- Cada personaje lleva su munición por tipo y una mochila con capacidad (base más modificadores de equipamiento).
- La armadura equipada reduce el daño de los zombies por porcentaje, con tope en `data/` (decisión 79).
- Sin niveles de personaje: las estadísticas base son datos fijos por personaje y la mejora viene del equipamiento.
- Un personaje sin órdenes ejecuta solo un comportamiento reactivo: atacar o disparar a zombies dentro de su alcance y, opcionalmente, retroceder. No inicia otras acciones.
- Los puestos de defensa tienen un operador asignado; la pieza declara `requiere_operador` y `consumo_municion` (0 al inicio) en `data/` y el core activa o desactiva su efecto según haya operador.
- Una tabla en `data/` traduce el nivel de manejo de defensas del operador a un modificador (vacía al inicio).
- La derrota se evalúa en el core: no queda ningún personaje vivo o cae la base central.

## Zombies
- Todos usan el mismo modelo; los tipos se definen en `data/` (vida, velocidad, daño, daño a estructuras, costo de amenaza).
- Objetivos, detección y movimiento según `05_ZOMBIES.md`.
- Las oleadas se generan con un presupuesto de amenaza configurable en `data/` (intervalo, crecimiento y costos).
- Aparecen en un anillo alrededor de la base, fuera de la vista (radio en `data/`), y avanzan hacia la central.
- El core emite un evento de aviso de oleada con anticipación configurable en `data/` (decisión 58).
- Modo furia: escalones por tiempo de juego y multiplicadores en `data/` (independientes para oleadas y zombies del mapa), aplicados por el core sobre los tipos base.
- Sin techo: tras el último escalón, la furia crece con un incremento fijo por intervalo (decisión 69).
- La densidad de zombies del mapa se define por punto de interés en `data/`.

## Progreso
- El core calcula el puntaje de progreso al armar cada oleada, con los pesos de `data/` (ver `07_PROGRESION.md`). No se recalcula por tick.
- El tiempo de juego es un contador del core que avanza solo con ticks, así que la pausa no suma.

## Pausa activa
- El core avanza por ticks con paso fijo; la pausa detiene los ticks.
- Durante la pausa la UI sigue aceptando comandos, que se encolan o se aplican al reanudar.
- La pausa es una opción de configuración del core, para poder quitarla sin tocar la lógica.

## Cuerpos y botín
- Al morir, cualquier personaje se convierte en un contenedor saqueable en el mundo con su inventario y equipamiento.
- Mismo sistema de contenedor que las ciudades y bases militares.
- El cuerpo persiste hasta que se saquea y no se reanima en el MVP (decisión 76).

## Mundo y grilla
- El mundo lógico es una grilla de tiles `(x, y)`; el core guarda el estado de cada tile y la vista (`WorldView`) lo proyecta al espacio 3D `(x, altura, z)` con cámara cenital/isométrica libre (Forward Plus).
- El mapa es un dato cargado, no código: mapa fijo ahora, generación por partida después (decisión 47).
- Los lugares saqueables guardan su tabla de botín y un temporizador de reposición; el core los repone (decisión 48).
- La base central es una pieza con vida en la grilla; si cae, el core evalúa derrota (decisión 53).
- Los puestos avanzados usan el mismo modelo de base que la central: radio de construcción, zona de depósito y vida. Solo se pueden fundar en los sitios definidos en el mapa; el límite y los costos están en `data/` (decisión 54).
- El core rechaza construir fuera del radio de una base (decisión 55). El terreno no se modifica (decisión 67).
- Una pieza en construcción es una entidad en la grilla con vida reducida que no suma al pathfinding hasta terminar (decisión 71).
- Cada pieza declara `tiempo_construccion` en `data/` (0 = instantánea). Una pieza con tiempo ocupa al personaje hasta terminar (decisión 66). Construir no pausa el core.
- El objetivo de las oleadas es solo la central; los puestos no son objetivo (decisiones 56 y 57).
- El botín viaja en la mochila del personaje (capacidad limitada) y pasa a la reserva común al entrar en la zona de una base, donde también se repone su munición.
- Construir o destruir modifica la grilla y recalcula el pathfinding de forma incremental.
- Pathfinding de zombies: un único mapa de costos compartido desde la base central, que siguen las oleadas. Los zombies del mapa persiguen con una búsqueda local de corto alcance. Las piezas destructibles se pueden atravesar con un costo de romper (ver `05_ZOMBIES.md`), con `factor_romper` configurable en `data/`. Las trampas no suman al costo.
- Para los personajes, las puertas se pueden atravesar.
- Riesgo: pathfinding con muchos zombies y base cambiante (a validar con prototipo en PC; en móvil, al evaluar la adaptación).
