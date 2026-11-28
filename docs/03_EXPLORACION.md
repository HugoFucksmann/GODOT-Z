# Exploración (borrador)

## Principios
- El mundo es un mapa oculto (fog of war) con ciudades y bases militares abandonadas de distintos tipos.
- Explorar da botín, reclutas y riesgo. Los recursos salen del saqueo (decisión 27).
- Para calibrar, un único mapa fijo, que puede servir de modo historia. A futuro, mapa distinto por partida y multijugador.

## Fog of war
- El mapa empieza oculto y se revela alrededor de los personajes (radio de visión en `data/`).
- Propuesta: lo descubierto queda marcado en el mapa; los zombies y contenedores fuera de vista no se muestran.

## Puntos de interés
| Tipo | Ejemplos | Riesgo | Botín |
|---|---|---|---|
| Ciudad abandonada | Casas, comercios, hospital, comisaría | Según tamaño | Variado según el lugar |
| Base militar abandonada | Cuartel, depósito | Alto | Armas, munición, equipo |

- Cada ciudad se compone de lugares con su propio tipo (comisaría, hospital, supermercado, etc.). Catálogo inicial en `data/`.
- Representación en el mapa: pendiente (ver `DECISIONES.md`).

## Botín (decisión 48)
- Cada lugar saqueable tiene una tabla de probabilidades en `data/`; al abrirlo se sortea el contenido.
- La tabla depende del tipo de lugar. Ejemplos: la comisaría tiene más probabilidad de munición, el hospital de medicina, el supermercado de comida.
- Los lugares se reponen cada cierto tiempo (intervalo en `data/`). Propuesta: reposición completa al vencer el intervalo, y solo si no hay personajes cerca.
- El flujo de la mochila y el depósito está en `06_ECONOMIA.md`.

## Riesgo por zona (decisión 49)
- La densidad de zombies depende del tipo y tamaño del punto de interés: más en ciudades grandes y bases militares.
- Más riesgo, más botín: la tabla y la densidad se ajustan juntas en `data/`.
- Comportamiento de los zombies del mapa: ver `05_ZOMBIES.md`.

## Sitios para puestos avanzados (decisión 54)
- El mapa define sitios donde se puede fundar un puesto (comisaría, gasolinera, puente, cuartel, etc.). En el mapa fijo se diseñan a mano.
- Hay que limpiarlos de zombies antes de fundar. Reglas y costos en `04_CONSTRUCCION.md`.

## Reclutas (decisión 50)
- Los personajes reclutables están en lugares distintos del mapa. En el mapa fijo, sus posiciones se definen a mano.
- Estadísticas y costo: ver `11_PERSONAJES.md` y `06_ECONOMIA.md`.

## Mapa
- Fase actual: un único mapa fijo, diseñado a mano, para calibrar (decisión 47).
- Futuro: generación por partida y multijugador. El core no debe asumir un mapa fijo: el mapa es un dato cargado.

## Por definir
Ver la lista maestra en `DECISIONES.md`.
