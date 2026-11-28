# Exploración

## Principios
- El mundo es un mapa oculto (fog of war) con ciudades, zonas industriales, puestos de control y bases militares abandonadas de distintos tipos.
- Explorar da botín, reclutas, comercio con comunidades y riesgo.
- El mapa actual es de 256×256 con carreteras, un río navegable por puente y sitios de interés definidos en `data/mapa.json`. El core carga cualquier mapa en datos, lo que permite incorporar generación por semilla a futuro.

## Fog of war
- El mapa empieza oculto y se revela alrededor de los personajes (radio de visión en `data/`, reducido de noche salvo alrededor de focos).
- Lo descubierto queda marcado tanto en el minimapa como en el mapa táctico (`T`) y en las etiquetas 3D de puntos de interés; los zombies fuera de vista directa no se muestran.

## Puntos de interés
| Tipo | Ejemplos | Riesgo | Botín |
|---|---|---|---|
| Ciudad abandonada | Casas, comercios, hospital, farmacia, comisaría | Según tamaño | Variado según el lugar |
| Zona industrial / Control | Talleres, ferreterías, almacenes | Medio | Materiales y herramientas |
| Base militar abandonada | Cuartel, depósito militar | Alto | Armas, munición, armaduras |
| Comunidades IA | Aliada, neutral y hostil (`mapa.json`) | Variable según facción | Trueque, reclutas o botín de campamento |

- Cada ciudad se compone de edificios con paredes, puerta de acceso y su propio tipo de lugar (`data/lugares.json`).
- Representación en el mapa: iconos, radios, estado de saqueo y progreso de reposición visibles en el mapa táctico (`T`), minimapa y etiquetas sobre los edificios descubiertos.

## Botín (decisión 48)
- Cada lugar saqueable tiene una tabla de probabilidades en `data/`; al abrirlo se sortea el contenido.
- La tabla depende del tipo de lugar. Ejemplos: la comisaría tiene más probabilidad de munición, el hospital de medicina, el supermercado de comida.
- Los lugares se reponen cada cierto tiempo (intervalo en `data/`, pausado si hay personajes cerca cuando así está configurado).
- El flujo de la mochila y el depósito está en `06_ECONOMIA.md`.

## Riesgo por zona (decisión 49)
- La densidad de zombies depende del tipo y tamaño del punto de interés: más en ciudades grandes y bases militares.
- Además de los zombies del mapa, los campamentos hostiles envían incursiones periódicas y atacan a cualquier personaje que invada su radio.
- Comportamiento de los zombies del mapa: ver `05_ZOMBIES.md`.

## Terreno, ríos y puentes
- El mapa incluye carreteras de asfalto y tierra (que aceleran o facilitan la circulación) y un río infranqueable salvo por puentes.
- Tanto los personajes como el campo de costos zombie respetan el agua, las paredes de edificios y los pasos por puente.

## Sitios para puestos avanzados (decisión 54)
- El mapa define sitios donde se puede fundar un puesto (comisaría, gasolinera, puente, cuartel, etc.).
- Hay que limpiarlos de zombies antes de fundar. Reglas y costos en `04_CONSTRUCCION.md`.

## Reclutas (decisión 50)
- Hay personajes reclutables repartidos por el mapa y también pueden sumarse aliados desde comunidades con buena relación.
- Estadísticas y costo: ver `11_PERSONAJES.md` y `06_ECONOMIA.md`.

## Referencias
Ver `DECISIONES.md` y `10_ROADMAP.md`.
