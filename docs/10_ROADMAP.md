# Roadmap (borrador)

Desarrollo para PC (decisión 61). Se arranca por lo más riesgoso y cada hito deja algo jugable y testeable sin abrir escenas (ver `09_TECNICO.md`).

## Alcance del MVP
**Entra**
- Grilla, base central con vida, piezas básicas (muro, puerta, barricada, trampa, torre, huerto, pozo), reparación.
- 3 tipos de zombie, oleadas con presupuesto de amenaza y aviso, modo furia sin techo, derrota.
- Comunidad de hasta 6 personajes (se arranca con 2), control RTS, pausa activa, combate con ataque básico y armas con munición.
- Reserva común, mochila, hambre y sed, medicina.
- Un mapa fijo con fog of war, ciudades y bases militares, botín por probabilidad con reposición, reclutas, cuerpos saqueables.
- Puestos avanzados, puntaje de progreso, zombies del mapa con densidad por zona.
- HUD completo y guardado.

**No entra (post-MVP)**
- Otras comunidades controladas por la máquina (decisión 11).
- Mapa generado por partida, multijugador y mobile.
- Jefes, saltadores y trepadores.
- Fabricación de munición, ciclo día/noche, reanimación de cuerpos.

## Hitos
| # | Hito | Listo cuando |
|---|---|---|
| 0 | **Prototipo de pathfinding:** grilla, mapa de costos desde la central, muchos zombies, construir y destruir recalcula | Se sostiene la cantidad de zombies objetivo a la tasa de cuadros objetivo en PC (valores a fijar en el prototipo) |
| 1 | **Núcleo defensivo:** base central, piezas básicas, 3 tipos de zombie, oleadas con aviso, derrota | Se puede defender una base contra oleadas crecientes, sin exploración |
| 2 | **Personajes y control:** 2 personajes, selección y órdenes, combate, munición, pausa activa, retratos | Se defiende la base controlando y alternando entre personajes |
| 3 | **Supervivencia y economía:** reserva común, hambre y sed, piezas de comida y agua, reparación, medicina | La base se sostiene con materiales y recursos propios |
| 4 | **Exploración:** mapa fijo, fog, lugares con botín, mochila y depósito, reposición, reclutas, cuerpos | Se sale a saquear, se vuelve a tiempo de la oleada y se suma gente |
| 5 | **Expansión y presión:** puestos avanzados, puntaje de progreso, modo furia, zombies del mapa | La dificultad sube sin techo y expandirse tiene costo y riesgo |
| 6 | **Calibración y cierre:** balance, atajos, pantallas, guardado | Una partida completa es estable, equilibrada y se puede guardar |

## Riesgos
- **Pathfinding con muchos zombies y base cambiante:** se valida primero (hito 0). Plan B: limitar zombies activos o recalcular por zonas.
- **Espiral de muerte por munición y medicina:** válvulas en `06_ECONOMIA.md`; se ajusta en el hito 6.
- **Construir bajo ataque:** que obras, tiempos y alcance se sientan justos; se prueba desde el hito 1.
- **Control RTS con muchos zombies en pantalla:** se prueba en el hito 2.

## Contenido pendiente
Catálogos de piezas, equipamiento y lugares (borrador en `data/`), mapa fijo con sitios para puestos y reclutas, y valores de balance. Ver la lista maestra en `DECISIONES.md`.
