# Economía (borrador)

## Principios
- Los recursos salen del saqueo, salvo comida y agua, que también se pueden producir en la base (decisiones 27 y 28).
- Materiales, comida, agua y medicina viven en una **reserva común** de la comunidad (decisión 30).
- La munición es **personal**: cada personaje lleva la suya (decisión 36).
- Lo simple primero: pocos recursos, sin almacenes ni cadenas de producción.
- La reserva común y el stock de munición son únicos y se acceden desde cualquier base (central o puesto); no hay logística entre bases.

## Recursos
| Recurso | Para qué sirve | Dónde vive | Fuente |
|---|---|---|---|
| Materiales | Construir y reparar | Reserva común | Solo saqueo |
| Comida | Evita pérdida de vida | Reserva común | Producción en base + saqueo |
| Agua | Evita pérdida de vida | Reserva común | Producción en base + saqueo |
| Medicina | Curar a un personaje | Reserva común | Solo saqueo |
| Munición (por tipo de arma) | Disparar armas a distancia | Cada personaje; en la base hay un stock para reponer | Solo saqueo |

- Tipos de munición: uno por tipo de arma a distancia (por ejemplo pistola, escopeta, rifle, flechas). Las armas cuerpo a cuerpo no usan.
- Las armas y armaduras no son recursos: son ítems que se equipan. El equipo sobrante se guarda en un inventario común de la comunidad (no hay edificio de almacenamiento).

## Capacidad de carga
- Cada personaje tiene una capacidad de carga con un valor base igual para todos (configurable en `data/`).
- El equipamiento la aumenta (mochilas, cartucheras, chalecos, etc.).
- Munición y botín comparten esa capacidad, así que llevar más balas es llevar menos botín.
- Cada ítem pesa según `data/`. La armadura puesta también cuenta (decisión 79).

Alternativa si se prefiere: una capacidad separada solo para munición.

## Flujo del botín y la munición
1. **Saquear:** un personaje abre un contenedor (ciudad, base militar, cuerpo) y lo que toma pasa a su mochila. La munición recogida se puede usar al instante. El contenido sale por probabilidad según el tipo de lugar y los lugares se reponen con el tiempo (decisión 48; ver `03_EXPLORACION.md`).
2. **Depositar:** al entrar en la zona de una base (alrededor de la central o de un puesto, decisiones 53 y 55), los recursos de la mochila (incluida la munición) pasan a la reserva común y el equipo al inventario común.
3. **Reabastecer (decisión 39):** dentro de una base, cada personaje recarga solo la munición de los tipos de sus armas, hasta su capacidad, con lo que haya en el stock. Así no hay que repartir balas a mano.
4. **Gastar:**
   - Construir y reparar consume materiales de la reserva.
   - Curar consume medicina de la reserva.
   - Comida y agua se consumen de forma continua de la reserva, esté donde esté el personaje.
   - Disparar consume la munición que lleva el propio personaje.
- Cuando un personaje muere, su munición queda en el cuerpo con el resto de lo que llevaba.

## Munición
- Cada disparo consume munición del tipo del arma, tomada de lo que lleva el personaje.
- Sin munición de ese tipo, el arma no dispara y el personaje pasa a su ataque básico.
- Todos los personajes tienen un ataque básico sin munición (puños o cuchillo), para no quedar indefensos (decisión 46).
- Lejos de la base, un personaje solo cuenta con la munición que llevó o encontró. Eso da riesgo a explorar.
- **Torres y defensas de la base no consumen munición por ahora** (decisión 37). Su costo es de materiales. Cada pieza declara `consumo_municion` en `data/` (0 al inicio). Si más adelante consumen, será una munición propia, distinta de la de las armas de los personajes.

## Curación
- La medicina cura a un personaje a la vez, el que elijas (decisión 38).
- No hay regeneración automática ni curación de grupo.
- La medicina sale solo del saqueo. Si resulta escasa, se puede repartir más en ciudades y hospitales.

## Presión y riesgo
La munición y la medicina empujan a salir: defender y explorar gastan, saquear repone. El riesgo es la espiral de muerte (sin munición ni medicina caen los defensores y no queda quién saquee). Válvulas disponibles, a ajustar con pruebas:
1. Ataque básico sin munición siempre disponible.
2. Defensas de la base que no usan munición (muros, trampas y torres por ahora).
3. Repartir la munición y la medicina en el mapa: abundante en bases militares y ciudades según el caso.
4. Si las pruebas lo piden: fabricar munición a partir de materiales (excepción a la decisión 28).

## Valores en `data/`
Capacidad base, bonus de cada equipo, peso de cada ítem, costos de construcción y reparación, costo de fundar cada puesto avanzado, consumo de munición por disparo y por pieza, efecto de la medicina, tablas de botín por tipo de lugar (ver `03_EXPLORACION.md`), intervalo de reposición, umbrales de hambre y sed, costo de reclutar.

## Por definir
Ver la lista maestra en `DECISIONES.md`.
