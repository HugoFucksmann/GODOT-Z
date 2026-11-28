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
- Piezas pequeñas y combinables en **3 materiales diferenciados** (`madera`, `piedra` / hormigón y `metal`): marcos recuperables, muros/bloques, barricadas, puertas, trampas (pinchos de madera/acero, trampa de cuchillas, alambre de púas y concertina reforzada), torres de vigía, torretas automáticas/pesadas y **Foco de luz** nocturno (`foco`).
- **Marco de madera (`marco_madera`):** colocación instantánea y económica; al demolerlo intacto devuelve **100% de su madera** (estilo 7D2D para probar trazados o hacer andamios). Se puede mejorar en sitio al instante/obra hacia `muro_madera`.
- **Mejora en el lugar (estilo 7 Days to Die):** las cadenas completas (`marco_madera -> muro_madera -> muro_piedra -> muro_metal`, `barricada -> barricada_piedra -> barricada_metal`, `puerta_madera -> puerta_piedra -> puerta_metal`, `trampa_pinchos -> trampa_metal -> trampa_cuchillas`, `alambre_puas -> alambre_reforzado`, `torre_vigia -> torre_vigia_piedra`, `torreta -> torreta_pesada`) pueden mejorarse sin demolerlas pagando la diferencia de materiales; mientras dura la obra de mejora, la pieza actual sigue defendiendo.
- **Reparar antes de mejorar:** si una pieza está dañada no puede mejorarse (`requiere_reparar`) hasta repararla a su vida máxima.
- **Producción en base:** **Huerto** (comida), **Pozo** (agua), **Forja artesanal** (`forja`, produce `metal` periódico) y **Banco de munición** (`mesa_municion` para fabricar munición a partir de madera, piedra y metal).
- Reglas simples de colocación (tile libre, costo en madera/piedra/metal, dentro de radio de base), sin restricciones de forma global. Al completarse una pieza que bloquea o ocupa celda, las unidades dentro se desalojan al tile libre contiguo.
- Construir, mejorar y reparar consume `madera`, `piedra` y `metal` de la reserva común (ver `06_ECONOMIA.md`).
- Las propiedades de cada pieza (vida, costo, material principal, efecto, mejora, tiempo de construcción) viven en `data/piezas.json`.
- Tiempo de construcción (decisión 66): algunas piezas son instantáneas (`marco_madera`, `barricada` y `muro_madera`) y otras tienen tiempo de obra (hormigón, metal, puertas, torres, torretas, foco, forja, banco de munición). Mientras construye o mejora, el personaje queda ocupado.
- Construir no pausa el juego: pueden llegar zombies durante la obra (decisión 62).
- El personaje construye, mejora o repara desde un alcance corto (configurable en `data/`). Sus estadísticas no influyen (decisión 70).
- **Obra en curso (decisión 71):** el costo se paga al empezar, tiene poca vida y no bloquea hasta terminar. Si se interrumpe se retoma; si la destruyen se pierden los materiales.
- **Reparar (decisión 72):** consume el material principal de la pieza (`madera`, `piedra` o `metal`) proporcional al daño. No hay mantenimiento pasivo.
- **Demoler:** las obras en curso y los marcos intactos devuelven el 100% de sus recursos; el resto devuelve el 50% proporcional a la vida restante (redondeado, mínimo 1 en el material principal si supera 50% de vida).
- **Trampas (decisión 73):** permanentes, con vida, desgaste al activarse y reparables. No se consumen al primer golpe.
- **Comida, agua y metal (decisión 74):** huerto, pozo y forja producen con ritmo fijo en `data/`, sin operador.

## Base central (decisión 53)
- Pieza fija con vida, ya colocada al empezar. Es el objetivo fijo de las oleadas.
- Su alrededor es la zona de depósito de botín y reabastecimiento (ver `06_ECONOMIA.md`).
- Si cae, derrota.

## Puestos avanzados (decisiones 54 a 56)
- Hasta 2 además de la central (3 bases en total; número en `data/`).
- Se fundan solo en sitios predefinidos del mapa (comisaría, gasolinera, puente, cuartel, etc.). La base no es trasladable: la ubicación importa.
- Para fundar uno hay que limpiar el sitio de zombies y pagar madera, piedra y metal de la reserva, con costo creciente (el segundo cuesta menos que el tercero; valores en `data/`). No hay otro requisito de progreso (ver `07_PROGRESION.md`).
- Cada base tiene un radio de construcción, con la libertad de grilla de siempre dentro. Fuera de esos radios no se construye.
- Cada puesto tiene su zona de depósito y reabastecimiento, más chica que la de la central (ver `06_ECONOMIA.md`).
- Si cae un puesto se pierde con sus piezas, sin derrota. Solo la central define la derrota.
- Las oleadas apuntan a la base central (ver `05_ZOMBIES.md`).

## Tipos de defensa
- **Automáticas:** muros, marcos, puertas, barricadas, trampas, torretas y focos. Funcionan solas.
- **De puesto:** requieren un personaje ocupándolas (`torre_vigia`, `torre_vigia_piedra`). El modificador de daño/eficiencia se lee desde `tabla_manejo_defensas` en `data/piezas.json` y el operador queda protegido dentro de la torre.
- Qué piezas son de puesto se marca en `data/` de cada pieza (`requiere_operador`).

## Interacción con los zombies (decisiones 40 a 43)
- Los zombies van por el camino más corto. Si está bloqueado, rompen la pieza que les corta el paso. Si el desvío es extremadamente largo, rompen en algún punto.
- Cuando una pieza bloqueante sufre daño o es destruida, el campo de costos (`CostField`) marca brecha sucia y se recalcula automáticamente para que los zombies aprovechen muros debilitados o brechas abiertas.
- Por eso las piezas tienen vida, muestran grietas al bajar de ~68% de vida y hay que repararlas.
- Las trampas no bloquean: se ubican donde los zombies pasan.
- Las puertas son barreras destructibles para los zombies y se pueden atravesar para los personajes.
- Detalle y cálculo en `05_ZOMBIES.md`.

## Referencias
Ver `DECISIONES.md` y `data/piezas.json`.
