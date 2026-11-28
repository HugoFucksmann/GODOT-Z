# Visión

## Pitch
Juego 3D de supervivencia y defensa de base contra zombies, en tiempo real. Empezás con dos personajes y una base rota; la reconstruís, explorás un mapa oculto, saqueás ruinas, sumás gente a tu comunidad y resistís oleadas.

No es un tower defense clásico: la construcción es defensiva y simple (muros, barreras, torres, trampas), al estilo de 7 Days to Die pero mucho más liviana.

## Ambientación y tono
Post-apocalipsis oscuro e intrigante. No busca dar miedo, pero intenta inquietar (decisión 68).

## Objetivo
No hay condición de victoria: se trata de sobrevivir lo más posible. La dificultad sube sin techo con el tiempo (decisión 69).

## Pilares
- **Construir libre:** la base se diseña y se levanta en una grilla sin plantillas; la estrategia está en cómo la armás.
- **Comunidad:** un grupo pequeño de personajes que controlás y alternás libremente, cada uno con sus estadísticas y habilidades.
- **Explorar:** mapa oculto que se revela; ciudades abandonadas y bases militares como puntos de saqueo. Los recursos salen del saqueo.
- **Defender:** zombies repartidos por el mapa y oleadas periódicas hacia la base central, que te obligan a volver. Toman el camino más corto y rompen lo que los bloquea; la base y las trampas se diseñan para complicarles el acceso.
- **Supervivencia simple:** comida y agua básicas en una reserva común, que se producen en la base o se saquean.

## Plataforma
- PC primero, 3D con cámara cenital/isométrica libre (RTS), Godot 4. Mobile se evalúa después (decisión 61).
- Controles pensados para teclado/mouse; el táctil se define al adaptar a mobile.

## Modo de juego
- Todo en tiempo real: exploración y defensa ocurren a la vez.
- Mapa completo oculto (fog of war), se descubre al explorar.

## Control
- Estilo RTS desde la cámara, al estilo Baldur's Gate: se selecciona uno o varios personajes y se les dan órdenes.
- No hay personaje único: podés cambiar libremente entre los personajes de tu comunidad. Cambian las estadísticas y habilidades, no lo que se puede hacer.
- Cambio rápido entre personajes (selección individual, múltiple y por grupo).
- Pocos personajes (cada uno importa, con rol y equipamiento) frente a muchos zombies.
- Los personajes que no controlás quedan donde los dejaste y solo reaccionan ante zombies cercanos.

## Elementos principales
- Base inicial dañada que hay que reparar. Su núcleo es la base central: si cae, termina la partida.
- Puestos avanzados: hasta 2 más, en sitios fijos del mapa, para expandirte sin mudar tu base.
- Defensas automáticas y defensas de puesto, que necesitan a un personaje ocupándolas. Vos lo asignás y lo retirás cuando querés.
- Comunidad: se arranca con 2 personajes y se suman más explorando. Máximo de 6.
- Si muere un personaje, se sigue con los demás. Se pierde cuando mueren todos o cae la base central.
- Equipamiento: armas y armaduras para cada personaje. Cada uno domina ciertos tipos de arma, lleva su propia munición y su capacidad de carga mejora con equipamiento.
- Puntos de interés: ciudades abandonadas y bases militares (más recursos, más peligro).
- Modo furia: con el tiempo de juego, los zombies se vuelven más rápidos y fuertes.
- Zombies: presentes en todo el mapa + oleadas periódicas hacia la base central, anunciadas con tiempo.
- Hambre y sed simples: si la reserva común de comida o agua baja de un umbral, los personajes pierden vida.
- Ciclo día/noche: menor visibilidad durante la noche (mitigable con focos) y zombies nocturnos más rápidos y peligrosos.
- Otras comunidades controladas por la máquina, con su propia base y guardias: facciones aliadas, neutrales y hostiles para comerciar, mejorar relación, reclutar o defenderse de incursiones.

## Referencias
- 7 Days to Die: construcción defensiva y presión de oleadas.
- Baldur's Gate: control RTS con pausa activa y grupo de personajes.

## Extensiones a futuro
Ver `10_ROADMAP.md` y `DECISIONES.md`.
