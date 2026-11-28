# Personajes

## Principios
- "Personaje" es un miembro de tu comunidad, controlable por el jugador. "NPC" queda para los controlados por la máquina (otras comunidades, post-MVP).
- Todos usan el mismo modelo y pueden hacer lo mismo (mover, atacar, construir, saquear, ocupar puestos).
- El jugador controla a cualquiera y cambia libremente entre ellos. Cambian los datos del personaje, no las acciones posibles.
- Máximo de 6 en la comunidad (configurable en `data/`). Se arranca con 2.
- Muerte permanente; el cuerpo queda con su equipamiento e inventario hasta ser saqueado, sin reanimación en el MVP (decisión 76).

## Qué define a un personaje
| Atributo | Qué hace |
|---|---|
| Vida máxima | Cuánto daño aguanta |
| Armas que domina | Tipos de arma que puede equipar |
| Manejo de defensas | Nivel que determina qué tan bien opera un puesto de defensa |

- Cada personaje tiene estadísticas base distintas. No suben de nivel: la mejora viene del equipamiento.
- Solo puede equipar los tipos de arma que domina. Los tipos son una lista cerrada en `data/` (por ejemplo cuerpo a cuerpo, pistola, escopeta, rifle, arco).
- El nivel de manejo de defensas es un número. Su efecto concreto se define después: cada defensa de puesto lee el nivel de su operador y una tabla en `data/` (vacía al inicio) lo traduce a una ventaja.

## Armadura (decisión 79)
- Cada personaje lleva una sola armadura, que reduce un porcentaje del daño de los zombies.
- Hay un tope de reducción (en `data/`). No afecta al daño por hambre o sed.
- Pesa y cuenta contra la capacidad de carga aunque esté puesta.
- Se consigue saqueando, sobre todo en comisarías y depósitos militares.

## Mochila y munición
- Cada personaje lleva una mochila con capacidad de carga: valor base igual para todos y aumentada por equipamiento.
- Lleva su propia munición, que comparte capacidad con el botín (ver `06_ECONOMIA.md`).
- Cuando muere, la munición queda en el cuerpo con el resto de lo que llevaba.

## Defensas de puesto
- **Automáticas:** muros, puertas, barricadas, trampas. Funcionan solas.
- **De puesto:** requieren un personaje ocupándolas. Sin operador no funcionan.
- El jugador asigna un personaje al puesto y lo puede dejar o retirar cuando quiera.
- Si el jugador sale a explorar solo o con los que elija, los demás quedan en la base o donde los dejó, incluido en un puesto.
- Por ahora las defensas de puesto no consumen munición (ver `06_ECONOMIA.md`).
- Si el operador muere, el puesto queda libre.
- Qué piezas son de puesto se marca en `data/` de cada pieza (`requiere_operador`).
- La tensión: con 6 personajes como máximo, cada uno ocupando un puesto es uno menos para explorar o defender.

## Comportamiento sin órdenes
- Un personaje que no controlás queda donde lo dejaste.
- Solo reacciona: ataca o dispara a los zombies que se acercan, según su arma.
- A lo sumo retrocede caminando por su cuenta para darle tiempo al jugador de tomarlo y darle una orden (comportamiento opcional, a probar).
- No persigue, no construye ni saquea por su cuenta.
- Alcance de reacción y distancia de retroceso: valores en `data/`.

## Comida y agua
- Reserva común de la comunidad, una de comida y una de agua.
- Cada personaje consume de la reserva esté donde esté, aunque esté explorando.
- Si una reserva baja de un umbral (configurable, puede ser 0), los personajes pierden vida de forma continua hasta que se recupere.
- Detalle de recursos y botín: `06_ECONOMIA.md`.

## Reclutas y ataque básico
- Los personajes reclutables llegan con estadísticas generadas dentro de rangos definidos en `data/` (decisión 45). Los 2 iniciales se diseñan a mano.
- Todos los personajes tienen un ataque básico sin munición, para no quedar indefensos (decisión 46; ver `06_ECONOMIA.md`).

## Por definir
Ver la lista maestra en `DECISIONES.md`: operadores por puesto y exposición al daño.
