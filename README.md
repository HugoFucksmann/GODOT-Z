# TD-Z

Supervivencia, exploración, construcción defensiva y diplomacia con zombies (Godot 4.7, GDScript, Forward Plus). Documentación de diseño en `docs/`.

## Cómo correrlo
Abrí la carpeta en Godot 4.7 y apretá F5 (la escena principal es `scenes/main_menu.tscn`), o desde la terminal:

```powershell
& "$env:USERPROFILE\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" --path .
```

Dentro de la partida, **H** muestra la ayuda interactiva y **T** abre el mapa táctico completo.

## Qué incluye (Juego completo)
- **Base central y puestos avanzados (hasta 2):** anillo inicial roto, construcción libre en grilla dentro de radios de base, mejora en sitio de piezas en 3 materiales (Madera -> Hormigón -> Metal), puertas que solo cruzan los personajes, trampas y alambre de púas, torres con operador (protegido), torretas automáticas y pesadas, **Foco de luz** nocturno y **Banco de munición**.
- **Control RTS completo:** selección simple o por recuadro, doble clic para visibles, mover, atacar en movimiento (`Shift+clic derecho`), **cola de órdenes (`Ctrl+clic derecho`)**, guardia (`K`), reparar en cadena (`V`), grupos (`Ctrl+1..9` / `Alt+1..9`), pausa activa configurable (`Espacio`).
- **Ciclo día/noche e iluminación 3D:** iluminación solar/nocturna dinámica, menor visibilidad nocturna mitigada con focos, mayor velocidad/daño zombie de noche y sonido ambiente diferenciado.
- **Zombies, jefes y reanimación:** Caminante, Corredor, Bruto, **Acechador** y jefe **Titán** (desde oleada 4 con botín especial), modo furia sin techo, colisión y campo de costos que evita ríos/muros de edificios y cruza por puentes. Los cuerpos sin saquear se reaniman tras un tiempo.
- **Comunidades IA y diplomacia:** asentamientos **aliados**, **neutrales** y **hostiles** con guardias, trueque de recursos, regalos para subir relación y reclutar aliados, e incursiones hostiles o desmantelamiento de campamentos enemigos.
- **Economía, equipo y fabricación:** reserva común, hambre/sed con huerto/pozo, medicina, munición por personaje con recarga en base, peso/mochila con opción de desequipar y soltar carga, y **fabricación de munición** en el Banco de munición (`E`).
- **Mapa 256×256, HUD y guardado:** río navegable por puente, edificios con muros y botín con reposición, mapa táctico (`T`), múltiples ranuras de guardado + autoguardado (`Ctrl+S`), **récords históricos** de supervivencia y panel completo de **Opciones y atajos reasignables** (`user://settings.cfg`).
- **Gráficos y audio extensibles:** renderizado 3D procedural (`ui/art.gd`) y síntesis de audio (`ui/sfx.gd`) con carga automática de modelos `.glb` desde `data/assets.json` y audios en `res://assets/audio/`.

## Estructura
- `core/`: simulación determinista desacoplada de nodos (`world.gd`, `grid.gd`, `cost_field.gd`, `zombie_swarm.gd`, `world_save.gd`).
- `adapters/`: `data_loader.gd`, `save_game.gd` (múltiples slots + récords) y `settings.gd` (`GameSettings`).
- `data/`: catálogos y balance en JSON (`balance.json`, `piezas.json`, `equipo.json`, `zombies.json`, `lugares.json`, `mapa.json`, `personajes.json`, `assets.json`).
- `ui/`: `world_view.gd`, `hud.gd`, `options_panel.gd`, `art.gd`, `sfx.gd`.
- `scenes/`: `main_menu.gd/.tscn` y `game.gd/.tscn`.
- `tests/`: `run_tests.gd` (tests del core), `bench.gd` (benchmark 1000 zombies), `soak.gd` (simulación larga), `demo_shot.gd`.

```powershell
& "$env:USERPROFILE\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" --headless --path . -s tests/run_tests.gd
```
