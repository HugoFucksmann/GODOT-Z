# TD-Z

Supervivencia y defensa de base con zombies (Godot 4.7, GDScript). Documentación de diseño en `docs/`.

## Cómo correrlo
Abrí la carpeta en Godot 4.7 y apretá F5 (la escena principal es el menú), o desde la terminal:

```powershell
& "$env:USERPROFILE\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" --path .
```

Dentro de la partida, **H** muestra la ayuda con todos los controles.

## Qué hay (MVP jugable)
- Base central con vida, anillo de muros dañados (la base empieza rota), 2 personajes.
- Control RTS: seleccionar, mover (con pathfinding), atacar, saquear, reparar, construir, ocupar torres, reclutar.
- Construcción con materiales y tiempo de obra (9 piezas), radio de construcción, demolición.
- Zombies: oleadas con presupuesto de amenaza y aviso, zombies del mapa que detectan y persiguen, modo furia, colisión entre zombies.
- Economía: reserva común, hambre y sed, medicina, munición por personaje, mochila con peso, equipo.
- Exploración: mapa fijo de 128×128 con ciudades y base militar, niebla de guerra, botín por probabilidad con reposición, cuerpos saqueables.
- Puestos avanzados (hasta 2): se fundan en los sitios marcados con bandera azul, con la zona limpia y materiales; tienen su radio de construcción y zona de depósito.
- Guardado: Ctrl+S, autoguardado cada minuto y "Continuar partida" en el menú.
- Sonido sintetizado (disparos, golpes, botín, obra, oleada, gemidos). M lo apaga.
- Operadores de torre con ventaja según su manejo de defensas, retroceso de personajes heridos, grupos de selección (Ctrl+N / Alt+N), manchas de sangre y sugerencias de objetivo.
- HUD: retratos, reservas, cuenta regresiva de oleada, minimapa, barra de construcción, panel de equipo, menú, pausa activa, pantalla de derrota.

## Qué falta (ver `docs/10_ROADMAP.md`)
Otras comunidades controladas por la máquina, jefes, ciclo día/noche y los modelos 3D y sonidos finales (hoy son geometría 3D y síntesis propios: `ui/art.gd` y `ui/sfx.gd`).

## Estructura
- `core/`: reglas sin `Node` (`world.gd` es el estado de la partida).
- `data/`: catálogos y balance en JSON (todo provisorio, se calibra jugando).
- `ui/world_view.gd`: **toda la vista 3D del mundo** está acá; es el único lugar a tocar para usar modelos propios.
- `ui/hud.gd`: interfaz. `scenes/`: menú y partida.
- `tests/`: `run_tests.gd` (tests del core), `soak.gd` (simulación larga), `demo_shot.gd` (capturas).

```powershell
& "$env:USERPROFILE\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" --headless --path . -s tests/run_tests.gd
```
