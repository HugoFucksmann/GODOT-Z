# Economía

## Principios
- Los recursos salen del saqueo, de **nodos recolectables del mapa** (árboles, rocas y chatarra), del trueque con comunidades aliadas/neutrales, de la producción en base (comida, agua y metal en Forja) y de la fabricación de munición en el **Banco de munición**.
- Madera, piedra/hormigón, metal, comida, agua y medicina viven en una **reserva común** de la comunidad (decisión 30).
- La munición es **personal**: cada personaje lleva la suya (decisión 36), con un stock común en base para reabastecer.
- La reserva común y el stock de munición son únicos y se acceden desde cualquier base (central o puesto); no hay logística manual entre bases.

## Recursos
| Recurso | Para qué sirve | Dónde vive | Fuente |
|---|---|---|---|
| Madera | Marcos, estructuras iniciales, huerto, flechas, reparaciones y trueque | Reserva común | Nodos de madera + saqueo + trueque |
| Piedra (Hormigón) | Muros/barricadas/puertas reforzadas, atalayas, pozo, forja y pólvora/munición | Reserva común | Nodos de roca + saqueo + trueque |
| Metal | Defensas pesadas, cuchillas, torretas, focos, balas/cartuchos y reparaciones | Reserva común | Nodos de chatarra + Forja artesanal + saqueo + trueque |
| Comida | Evita pérdida de vida | Reserva común | Producción en base (Huerto) + saqueo + trueque |
| Agua | Evita pérdida de vida | Reserva común | Producción en base (Pozo) + saqueo + trueque |
| Medicina | Curar a un personaje | Reserva común | Saqueo + trueque |
| Munición (por tipo de arma) | Disparar armas a distancia | Cada personaje; stock común en base | Saqueo + trueque + Banco de munición |

- Tipos de munición: `balas_pistola`, `cartuchos`, `balas_rifle` y `flechas`. Las armas cuerpo a cuerpo no usan.
- Las armas y armaduras son ítems equipables. El equipo sobrante se guarda en el inventario común de la comunidad y puede equiparse, desequiparse o soltarse desde el panel del personaje.

## Capacidad de carga
- Cada personaje tiene una capacidad de carga con un valor base igual para todos (configurable en `data/`).
- El equipamiento la aumenta (mochilas, cartucheras, chalecos, etc.).
- Munición y botín comparten esa capacidad, así que llevar más balas es llevar menos botín.
- Cada ítem pesa según `data/`. La armadura puesta también cuenta (decisión 79). Si un personaje queda sobrecargado, puede soltar carga en el mundo para recuperar movilidad o espacio.

## Flujo del botín, recolección, trueque y munición
1. **Saquear y recolectar:** un personaje abre un contenedor (edificio, caja de jefe Titán, cuerpo, campamento hostil) o **recolecta nodos del mapa** (`madera`, `piedra`, `metal` mediante orden contextual) y lo obtenido pasa a su mochila respetando la capacidad libre. La munición recogida se puede usar al instante. Tanto contenedores como nodos del mapa se reponen con el tiempo si no hay personajes cerca (decisión 48; ver `03_EXPLORACION.md`).
2. **Depositar:** al entrar en la zona de una base (alrededor de la central o de un puesto, decisiones 53 y 55), los recursos de la mochila (incluida la munición) pasan a la reserva común y el equipo al inventario común.
3. **Reabastecer (decisión 39):** dentro de una base, cada personaje recarga automáticamente solo la munición del tipo de su arma equipada, hasta su capacidad disponible, desde el stock común.
4. **Fabricar, fundir y comerciar:**
   - Con un **Banco de munición** (`mesa_municion`) operativo en una base y un personaje cerca, es posible fabricar munición a partir de `madera`, `piedra` y `metal` según `recetas_municion` en `data/equipo.json`.
   - Con una **Forja artesanal** (`forja`), se genera `metal` automáticamente en la reserva común.
   - Al acercarse a una comunidad aliada o neutral se puede intercambiar recursos y entregar regalos (`madera`/`metal`) para mejorar la relación y habilitar el reclutamiento.
5. **Gastar:**
   - Construir, mejorar y reparar consume `madera`, `piedra` y/o `metal` de la reserva.
   - Curar consume medicina de la reserva.
   - Comida y agua se consumen de forma continua de la reserva, esté donde esté el personaje.
   - Disparar consume la munición que lleva el propio personaje.
- Cuando un personaje muere, su munición y equipo quedan en el cuerpo hasta que otro lo saquee (o se reanime si pasa `reanimacion_cuerpo_seg`).

## Munición y defensas
- Cada disparo consume munición del tipo del arma, tomada de lo que lleva el personaje.
- Sin munición de ese tipo, el arma no dispara y el personaje pasa a su ataque básico (`punos`).
- Todos los personajes tienen un ataque básico sin munición, para no quedar indefensos (decisión 46).
- Lejos de la base, un personaje solo cuenta con la munición que llevó o encontró.
- **Torres y torretas:** por defecto en `data/piezas.json` tienen `consumo_municion: 0` (solo cuestan materiales de construcción/reparación), pero el sistema soporta configurar `consumo_municion` > 0 con recarga desde el stock común de la base.

## Curación
- La medicina cura a un personaje a la vez, el que elijas (decisión 38).
- No hay regeneración automática ni curación de grupo.

## Referencias
Todos los valores de peso, recetas, costos, botín y consumo se configuran en `data/balance.json`, `data/equipo.json`, `data/piezas.json` y `data/lugares.json`. Ver `DECISIONES.md`.
