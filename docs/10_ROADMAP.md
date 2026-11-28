# Roadmap — Estado del Juego Completo

Desarrollo para PC en Godot 4.7 (Forward Plus), manteniendo el core desacoplado de la interfaz y testeable headless (`tests/run_tests.gd`).

## Hitos completados (Juego Completo)
| # | Hito | Estado |
|---|---|---|
| 0 | **Prototipo de pathfinding:** grilla, CostField con terreno/ríos/puentes/muros, 1000+ zombies | Completado (`tests/bench.gd`) |
| 1 | **Núcleo defensivo:** base central, 3 materiales (madera/hormigón/metal), mejora en sitio, puertas, trampas, torres, torretas y focos | Completado |
| 2 | **Personajes y control RTS:** selección múltiple, órdenes contextuales, atacar en movimiento, cola de órdenes (`Ctrl+clic derecho`), guardia, grupos | Completado |
| 3 | **Supervivencia y economía:** hambre/sed, producción en base, medicina, munición, equipo/desequipar/soltar y **Banco de munición** | Completado |
| 4 | **Exploración 256×256:** río con puente, edificios con paredes y puerta, fog of war, reposición de botín, reclutas y cuerpos reanimables | Completado |
| 5 | **Presión, ciclo día/noche y jefes:** ciclo día/noche con iluminación 3D y ambiente sonoro, Acechador, jefe Titán con botín y puestos avanzados | Completado |
| 6 | **Comunidades IA y cierre completo:** facciones aliada/neutral/hostil, trueque, diplomacia, incursiones, mapa táctico (`T`), múltiples slots, récords y opciones con atajos reasignables | Completado |

## Futuras extensiones opcionales
- Reemplazo progresivo de primitivas 3D y audio procedural por `.glb`/`.ogg` externos vía `data/assets.json` y `assets/audio/`.
- Generación procedural de mapas por semilla y modos de dificultad adicionales o cooperativo.
