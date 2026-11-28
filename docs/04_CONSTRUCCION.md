# Construcción

## Principios
- Construcción en grilla de tiles.
- Máxima libertad de combinación: sin plantillas ni posiciones fijas, para que cada base sea distinta.
- El terreno no se modifica: se construye en cualquier tile libre dentro del radio de una base (decisión 67).
- Inspirada en 7 Days to Die, pero mucho más simple.
- Para defender y crear barreras, más producción simple de comida y agua. No hay otra economía de edificios.
- Construye el personaje que el jugador controla u ordena. Cualquier personaje de la comunidad puede hacerlo; los personajes no construyen por su cuenta.
- La base empieza rota y se repara antes de ampliarla.
- La base central es una pieza fija con vida y es el corazón de la base (decisión 53).
- Solo se construye dentro del radio de una base (decisión 55).
- El objetivo es complicarles el acceso a los zombies de forma inteligente: laberintos, barreras y trampas bien ubicadas.

## Diseño de piezas
- Piezas pequeñas y combinables en **3 niveles de material** (madera, hormigón/piedra y metal): muros/bloques, barricadas, puertas, trampas (pinchos de madera/acero y alambre de púas que ralentiza), torres de vigía, torretas automáticas/pesadas y **Foco de luz** nocturno (`foco`).
- Mejora en el lugar (estilo 7 Days to Die): las piezas base (madera -> hormigón -> metal; puerta y pinchos de madera -> acero; torre de vigía -> atalaya de hormigón; torreta automática -> torreta pesada) pueden mejorarse sin demolerlas pagando la diferencia de materiales; mientras dura la obra de mejora, la pieza actual sigue defendiendo.
- Producción en base: **Huerto** (comida), **Pozo** (agua) y **Banco de munición** (`mesa_municion` para fabricar munición a partir de materiales).
- Reglas simples de colocación (tile libre, costo, requisitos), sin restricciones de forma global.
- Construir, mejorar y reparar consume materiales de la reserva común (ver `06_ECONOMIA.md`).
- Las propiedades de cada pieza (vida, costo, efecto, mejora, tiempo de construcción) viven en `data/piezas.json`.
- Tiempo de construcción (decisión 66): algunas piezas son instantáneas (barricadas y muros de madera) y otras lo tienen (hormigón, metal, torres, torretas, foco, banco de munición). Mientras construye o mejora, el personaje queda ocupado.
- Construir no pausa el juego: pueden llegar zombies durante la obra (decisión 62).
- El personaje construye, mejora o repara desde un alcance corto (configurable en `data/`). Sus estadísticas no influyen (decisión 70).
- **Obra en curso (decisión 71):** el costo se paga al empezar, tiene poca vida y no bloquea hasta terminar. Si se interrumpe se retoma; si la destruyen se pierden los materiales.
- **Reparar (decisión 72):** consume materiales proporcionales al daño. No hay mantenimiento pasivo.
- **Trampas (decisión 73):** permanentes, con vida, desgaste al activarse y reparables. No se consumen al primer golpe.
- **Comida y agua (decisión 74):** huerto y pozo producen con ritmo fijo en `data/`, sin operador.

## Base central (decisión 53)
- Pieza fija con vida, ya colocada al empezar. Es el objetivo fijo de las oleadas.
- Su alrededor es la zona de depósito de botín y reabastecimiento (ver `06_ECONOMIA.md`).
- Si cae, derrota.

## Puestos avanzados (decisiones 54 a 56)
- Hasta 2 además de la central (3 bases en total; número en `data/`).
- Se fundan solo en sitios predefinidos del mapa (comisaría, gasolinera, puente, cuartel, etc.). La base no es trasladable: la ubicación importa.
- Para fundar uno hay que limpiar el sitio de zombies y pagar materiales de la reserva, con costo creciente (el segundo cuesta menos que el tercero; valores en `data/`). No hay otro requisito de progreso (ver `07_PROGRESION.md`).
- Cada base tiene un radio de construcción, con la libertad de grilla de siempre dentro. Fuera de esos radios no se construye.
- Cada puesto tiene su zona de depósito y reabastecimiento, más chica que la de la central (ver `06_ECONOMIA.md`).
- Si cae un puesto se pierde con sus piezas, sin derrota. Solo la central define la derrota.
- Las oleadas apuntan a la base central (ver `05_ZOMBIES.md`).

## Tipos de defensa
- **Automáticas:** muros, puertas, barricadas, trampas, torretas y focos. Funcionan solas.
- **De puesto:** requieren un personaje ocupándolas (`torre_vigia`, `torre_vigia_piedra`). El modificador de daño/eficiencia se lee desde `tabla_manejo_defensas` en `data/piezas.json` y el operador queda protegido dentro de la torre.
- Qué piezas son de puesto se marca en `data/` de cada pieza (`requiere_operador`).

## Interacción con los zombies (decisiones 40 a 43)
- Los zombies van por el camino más corto. Si está bloqueado, rompen la pieza que les corta el paso. Si el desvío es extremadamente largo, rompen en algún punto.
- Por eso las piezas tienen vida y hay que repararlas.
- Las trampas no bloquean: se ubican donde los zombies pasan.
- Las puertas son barreras destructibles para los zombies y se pueden atravesar para los personajes.
- Detalle y cálculo en `05_ZOMBIES.md`.

## Referencias
Ver `DECISIONES.md` y `data/piezas.json`.
