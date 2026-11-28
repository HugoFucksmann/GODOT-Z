# Progresión

## Principios
- No hay niveles de personaje ni árbol de tecnología (decisión 34): la progresión sale de lo que construís, mejorás, equipás y explorás.
- Un puntaje de progreso mide el avance del jugador y escala la amenaza.
- El tiempo de juego sube la presión por su cuenta, con el modo furia.
- Entre partidas se registran récords históricos (tiempo sobrevivido, oleadas, bajas y progreso máximo) en `SaveGame`.

## Puntaje de progreso (decisión 59)
Lo calcula el core al armar cada oleada, no en cada tick. Cada componente tiene su peso en `data/`.

| Componente | Cómo se mide |
|---|---|
| Base | Valor de las piezas construidas y mejoradas (cada pieza declara su valor en `data/`) |
| Comunidad | Cantidad de personajes |
| Equipamiento | Valor del equipo que llevan puesto (cada ítem declara su valor en `data/`) |
| Exploración | Porcentaje del mapa descubierto |
| Puestos | Puestos avanzados fundados |

- Cuenta lo construido, equipado y explorado, no el stock de la reserva: acumular no sube la dificultad.
- Presupuesto de amenaza de una oleada: `base_por_tiempo + factor × progreso`. Así, quien no progresa igual recibe oleadas más grandes con el tiempo. Mecanismo de gasto en `05_ZOMBIES.md`.

## Modo furia (decisión 60)
- Lo dispara el tiempo de juego, por escalones (furia 1, 2 y 3), con tiempos en `data/`.
- Solo cuenta el tiempo de juego real: la pausa activa no suma.
- Cada escalón aplica multiplicadores de velocidad y/o daño sobre los tipos base. Afecta a todos los zombies, oleadas y del mapa.
- Los multiplicadores de oleadas y de zombies del mapa son independientes en `data/`, para poder ajustar uno sin el otro.
- Sin techo (decisión 69): después del último escalón la furia sigue creciendo con un incremento fijo por intervalo, en `data/`.

## Puestos avanzados (decisión 54)
- El segundo y el tercero se desbloquean pagando materiales de la reserva común, sin otro requisito de progreso.
- Costo creciente: el segundo cuesta menos que el tercero. Valores en `data/`.
- Siguen requiriendo un sitio predefinido y limpio de zombies (ver `04_CONSTRUCCION.md`).
- Fundar un puesto suma al puntaje de progreso, y por lo tanto a la amenaza.

## Objetivo del juego (decisión 69)
- Supervivencia infinita: el objetivo es resistir la mayor cantidad de tiempo y oleadas posible.
- La amenaza sube sin techo por dos vías: el presupuesto de amenaza (tiempo y progreso) y la furia (tiempo).

## Fuera de alcance actual
- Árbol de tecnología y niveles por experiencia de personaje (las mejoras se obtienen mediante equipamiento y mejora de piezas defensivas).
- Desbloqueos permanentes entre partidas más allá del registro de récords.

## Referencias
Ver `DECISIONES.md` y `10_ROADMAP.md`.
