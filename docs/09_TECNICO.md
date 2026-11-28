# Técnico

## Motor
Godot 4.7 (Forward Plus), proyecto único para PC. El core se mantiene desacoplado de la interfaz para facilitar pruebas automatizadas y futuras adaptaciones (decisión 61).

## Principios
- Lógica del juego separada de UI y motor.
- Datos y balance fuera del código (`data/*.json`).
- El core se puede testear sin abrir escenas (`tests/run_tests.gd`).

## Estructura del proyecto
```
project/
├── core/       # simulación pura, sin Node: world, grid, cost_field, zombie_swarm, world_save, etc.
├── data/       # catálogos y balance en JSON (piezas, zombies, equipo, lugares, personajes, mapa, assets, balance)
├── adapters/   # carga de datos (data_loader), guardado/récords (save_game) y opciones (settings)
├── scenes/     # escenas principales (main_menu, game)
├── ui/         # world_view, hud, options_panel, art (3D procedural + .glb), sfx (audio + overrides)
└── tests/      # run_tests.gd, bench.gd, soak.gd, demos
```

## Catálogos en `data/`
- `balance.json`, `piezas.json`, `zombies.json`, `equipo.json`, `lugares.json`, `personajes.json`, `mapa.json` y `assets.json`.

## Reglas de arquitectura
- `core/` no usa `Node`, escenas ni input.
- La UI lee el estado del core y emite comandos (`cmd_*`).
- El core emite señales/eventos; vista (`WorldView`) y audio (`Sfx`) reaccionan a ellos.
- `WorldSave` serializa y restaura el estado completo del core (versión de formato 2); `SaveGame` administra múltiples ranuras, autoguardado y récords históricos. `GameSettings` persiste opciones gráficas, audio y atajos en `user://settings.cfg`.

## Personajes
- Todos los personajes de la comunidad usan el mismo modelo: vida, estadísticas, mochila (botín y munición), equipamiento, órdenes y cola de órdenes.
- Cualquier personaje puede recibir cualquier comando (mover, atacar, atacar en movimiento, guardia, construir, mejorar, reparar, saquear, ocupar puesto, comerciar). Las diferencias salen de sus datos.
- La selección y el cambio de personaje son de la UI; el core solo recibe comandos dirigidos a un personaje.
- Atributos de cada personaje: vida máxima, tipos de arma que domina y nivel de manejo de defensas, en `data/personajes.json` (ver `11_PERSONAJES.md`).
- Reserva común en el estado de la comunidad: comida, agua, materiales, medicina y stock de munición para reponer (ver `06_ECONOMIA.md`). Umbral de hambre/sed y pérdida de vida configurables en `data/balance.json`.
- Cada personaje lleva su munición por tipo y una mochila con capacidad (base más modificadores de equipamiento). Puede equipar, desequipar y soltar carga.
- La armadura equipada reduce el daño de los zombies por porcentaje, con tope en `data/` (decisión 79).
- Sin niveles de personaje: las estadísticas base son datos fijos y la mejora viene del equipamiento.
- Un personaje sin órdenes ejecuta comportamiento reactivo: atacar o disparar dentro de su alcance y, si no está en modo guardia, retroceder cuando recibe daño bajo cierto umbral.
- Los puestos de defensa tienen un operador asignado; la pieza declara `requiere_operador` y `consumo_municion` en `data/piezas.json`. El operador queda protegido mientras ocupa el puesto.
- `tabla_manejo_defensas` en `data/piezas.json` traduce el nivel de manejo de defensas del operador a un multiplicador de efectividad.
- La derrota se evalúa en el core: no queda ningún personaje vivo o cae la base central.

## Zombies, ciclo día/noche y jefes
- Todos usan `ZombieSwarm` con stats de `data/zombies.json` (`caminante`, `corredor`, `bruto`, `acechador`, `titan`).
- Objetivos, detección y movimiento según `05_ZOMBIES.md`.
- Las oleadas se generan con presupuesto de amenaza y mezcla progresiva (`mezcla_por_minuto`), e incluyen jefes **Titán** periódicos desde `jefe_desde_oleada`.
- Aparecen en un anillo alrededor de la base y avanzan hacia la central; el core emite aviso anticipado configurable (`aviso`, `ocultar_direccion`).
- Modo furia: escalones por tiempo de juego real e incremento sin techo tras el último escalón.
- Ciclo día/noche (`ciclo_dia`): actualiza visibilidad nocturna (compensada por piezas `foco`) y multiplica velocidad/daño zombie durante la noche.

## Progreso y pausa activa
- El core calcula el puntaje de progreso al armar cada oleada, con los pesos de `data/balance.json` (ver `07_PROGRESION.md`).
- El tiempo de juego avanza solo con ticks de simulación (la pausa activa no suma). Durante la pausa se pueden emitir órdenes y construir.

## Cuerpos, reanimación y comunidades IA
- Al morir, cualquier personaje deja un contenedor saqueable con su inventario y equipamiento. Si transcurre `reanimacion_cuerpo_seg` sin ser saqueado, el cuerpo se reanima como zombie.
- Las comunidades IA (`mapa.json`, `balance.json`) mantienen su base, guardias, relación diplomática, ofertas de trueque y temporizador de incursiones hostiles en el core.

## Mundo y grilla
- El mundo lógico es una grilla de tiles `(x, y)` con terreno (pasto, asfalto, tierra, agua/río, puente, muro de edificio); la vista (`WorldView`) proyecta al espacio 3D `(x, altura, z)` con cámara libre (Forward Plus).
- El mapa se carga desde `data/mapa.json` mediante `DataLoader`.
- Los edificios saqueables guardan su tabla de botín y un temporizador de reposición (decisión 48).
- La base central y hasta 2 puestos avanzados comparten el mismo modelo de base (radio de construcción, zona de depósito y vida).
- Construir, mejorar o destruir actualiza la grilla y recalcula el campo de costos (`CostField`) que evita ríos y muros de edificios, cruza puentes y pondera la ruptura de defensas según `factor_romper`.
- Para los personajes, las puertas marcadas con `atraviesan_personajes` son transitables sin bloquear su paso.
