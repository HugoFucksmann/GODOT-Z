# Personajes

## Principios
- "Personaje" es un miembro de tu comunidad, controlable por el jugador. "NPC" queda para los integrantes de otras comunidades IA.
- Todos usan el mismo modelo y pueden hacer lo mismo (mover, atacar, construir, saquear, ocupar puestos).
- El jugador controla a cualquiera y cambia libremente entre ellos. Cambian los datos del personaje, no las acciones posibles.
- Máximo de 6 en la comunidad (configurable en `data/`). Se arranca con 2.
- Muerte permanente; el cuerpo queda con su equipamiento e inventario hasta ser saqueado, y si pasa `reanimacion_cuerpo_seg` sin ser saqueado se reanima como zombie (decisión 76).

## Qué define a un personaje
| Atributo | Qué hace |
|---|---|
| Vida máxima | Cuánto daño aguanta |
| Armas que domina | Tipos de arma que puede equipar |
| Manejo de defensas | Nivel que determina qué tan bien opera un puesto de defensa |

- Cada personaje tiene estadísticas base distintas. No suben de nivel: la mejora viene del equipamiento.
- Solo puede equipar los tipos de arma que domina. Los tipos son una lista cerrada en `data/equipo.json` (`cuerpo_a_cuerpo`, `pistola`, `escopeta`, `rifle`, `arco`).
- El nivel de manejo de defensas es un número; `tabla_manejo_defensas` en `data/piezas.json` lo traduce a un multiplicador de efectividad en torres y atalayas.

## Armadura y equipo (decisión 79)
- Cada personaje lleva una sola armadura, que reduce un porcentaje del daño de los zombies.
- Hay un tope de reducción (en `data/`). No afecta al daño por hambre o sed.
- Pesa y cuenta contra la capacidad de carga aunque esté puesta.
- Se consigue saqueando o comerciando, sobre todo en comisarías y depósitos militares, y puede equiparse, desequiparse o soltarse desde el panel de personaje.

## Mochila y munición
- Cada personaje lleva una mochila con capacidad de carga: valor base igual para todos y aumentada por equipamiento.
- Lleva su propia munición, que comparte capacidad con el botín (ver `06_ECONOMIA.md`).
- Cuando muere, la munición queda en el cuerpo con el resto de lo que llevaba.

## Defensas de puesto
- **Automáticas:** muros, puertas, barricadas, trampas, torretas y focos. Funcionan solas.
- **De puesto:** requieren un personaje ocupándolas (`torre_vigia`, `torre_vigia_piedra`). Sin operador no disparan.
- El jugador asigna un personaje al puesto y lo puede dejar o retirar cuando quiera; mientras opera, queda protegido dentro de la estructura.
- Por defecto en `data/piezas.json` no consumen munición (`consumo_municion: 0`), aunque puede habilitarse por configuración.
- Qué piezas son de puesto se marca en `data/` de cada pieza (`requiere_operador`).
- La tensión: con 6 personajes como máximo, cada uno ocupando un puesto es uno menos para explorar o defender.

## Comportamiento sin órdenes
- Un personaje que no controlás queda donde lo dejaste.
- Solo reacciona: ataca o dispara a los zombies que se acercan, según su arma.
- Si no está en modo guardia (`K`), retrocede brevemente cuando queda bajo de vida para darle tiempo al jugador de reaccionar.
- No persigue, no construye ni saquea por su cuenta.
- Alcance de reacción y distancia de retroceso: valores en `data/balance.json`.

## Comida y agua
- Reserva común de la comunidad, una de comida y una de agua.
- Cada personaje consume de la reserva esté donde esté, aunque esté explorando.
- Si una reserva baja de un umbral (configurable, puede ser 0), los personajes pierden vida de forma continua hasta que se recupere.
- Detalle de recursos y botín: `06_ECONOMIA.md`.

## Reclutas y ataque básico
- Los personajes reclutables se encuentran en el mapa o pueden sumarse desde comunidades con buena relación, con estadísticas generadas dentro de rangos definidos en `data/personajes.json` (decisión 45). Los 2 iniciales se diseñan a mano.
- Todos los personajes tienen un ataque básico sin munición (`punos`), para no quedar indefensos (decisión 46; ver `06_ECONOMIA.md`).

## Referencias
Ver `DECISIONES.md` y `data/personajes.json`.
