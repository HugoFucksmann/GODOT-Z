# Decisiones

| # | Decisión | Motivo |
|---|---|---|
| 1 | Género: supervivencia y defensa de base con zombies, exploración y construcción defensiva. No es un tower defense clásico | Idea base, precisada |
| 2 | Vista 3D (cámara cenital/isométrica RTS, con lógica del core en grilla 2D) | Mayor profundidad visual e inmersión post-apocalíptica manteniendo la simulación simple |
| 3 | Plataforma: PC primero; mobile se evalúa después (decisión 61) | Alcance |
| 4 | Motor: Godot 4 (Forward Plus) | Export a PC y, si se adapta, a móvil; herramientas 3D incluidas |
| 5 | Lógica del core separada de UI y motor | Escalabilidad y tests |
| 6 | Todo en tiempo real | Exploración y defensa simultáneas |
| 7 | Construcción libre en la grilla (en cualquier tile libre dentro del radio de una base); el terreno no se modifica. Base inicial rota | La estrategia está en el diseño de la base |
| 8 | Comunidad de personajes controlables, cada uno con sus estadísticas y habilidades | Pilar del juego |
| 9 | Mapa oculto, ciudades y bases militares saqueables | Exploración con recompensa |
| 10 | Zombies por todo el mapa + oleadas periódicas hacia la base | Presión constante |
| 11 | Otras comunidades controladas 100% por la máquina, con su propia base: algunas comercian, otras atacan y otras son agresivas solo si te acercás | Post-MVP; da más dinámica al juego, se hace según complejidad |
| 12 | Control tipo RTS (estilo Baldur's Gate), selección de uno o varios personajes | Gestión de comunidad sin personaje único |
| 13 | Pocos personajes, muchos zombies | Rendimiento y peso de cada personaje |
| 14 | Pausa activa al inicio, removible más adelante | Facilita dar órdenes; se puede quitar si no funciona |
| 15 | Se encuentran personajes explorando y se reclutan con recursos | Recompensa de explorar |
| 16 | Máximo inicial de 6 personajes en la comunidad, configurable | Equilibra control manual y peso de cada personaje |
| 17 | Muerte permanente. Cualquier personaje, al morir, deja un cuerpo con su equipamiento e inventario hasta ser saqueado | Cada personaje importa; riesgo en la exploración |
| 18 | Oleadas: combinación de tiempo fijo y progreso del jugador. Cada oleada recibe un presupuesto de amenaza que se gasta en tipos de zombie | Escalado simple y configurable; los valores se ajustan con pruebas |
| 19 | Construcción en grilla de tiles con máxima libertad de combinación | Pathfinding y guardado simples, bases distintas |
| 20 | No hay personaje único: el jugador controla a cualquier personaje de su comunidad y puede cambiar entre ellos libremente. Cambian el personaje, sus estadísticas y sus habilidades, no lo que se puede hacer | Estilo Baldur's Gate; resuelve la contradicción entre visión y decisión 12 |
| 21 | La construcción la hace el personaje que el jugador controla u ordena. Los personajes no construyen por su cuenta | La base sigue siendo decisión del jugador |
| 22 | Se arranca con 2 personajes: el del jugador y 1 compañero | Comunidad mínima inicial; el resto se encuentra explorando |
| 23 | Construcción inspirada en 7 Days to Die pero mucho más simple: defensa y barreras, más producción simple de comida y agua | Foco en defender; sin economía de edificios más allá de lo básico |
| 24 | Controles pensados primero para teclado/mouse; el táctil se evalúa al adaptar a mobile (decisión 61) | Cambia respecto de la versión original, que priorizaba táctil |
| 25 | Si muere un personaje, se sigue con los demás. Derrota cuando mueren todos los de la comunidad o cae la base central (decisión 53) | Cada baja pesa sin terminar la partida |
| 26 | El máximo de 6 cuenta a todos los personajes de la comunidad | Un solo límite simple |
| 27 | Los personajes no recolectan recursos. Los recursos salen de saquear: el jugador elige con qué personajes saquear y traen el botín | Simplifica la economía y refuerza la exploración |
| 28 | Comida y agua simples: se pueden producir en la base sin ir a saquear. El resto de los recursos, solo por saqueo | Supervivencia básica sin economía de producción compleja |
| 29 | Hambre y sed simples: si la reserva de comida o de agua baja de un umbral, los personajes pierden vida | Mecánica estándar y fácil de entender |
| 30 | Comida y agua son una reserva común de la comunidad, no por personaje | Más simple |
| 31 | Cada personaje se define por: vida, tipos de arma que sabe manejar y nivel de manejo de defensas | Da razones para elegir a un personaje u otro |
| 32 | Algunas defensas requieren un personaje en el puesto. El jugador lo asigna y lo puede dejar o retirar cuando quiera. Cuánta ventaja da su habilidad se define más adelante | Las defensas de puesto cuestan mano de obra y el nivel del operador importa |
| 33 | Los personajes que no controlás quedan donde los dejaste. Solos solo atacan o disparan a los zombies que se acercan y, a lo sumo, retroceden para dar tiempo al jugador | El control es del jugador; no hay IA que decida por él |
| 34 | Sin subir de nivel. Cada personaje tiene estadísticas base distintas y la mejora viene del equipamiento | Simplicidad; el equipo es el motivo para saquear |
| 35 | Cada personaje solo equipa los tipos de arma que domina | Roles claros y destinatario natural de cada arma saqueada |
| 36 | Cada personaje lleva su propia munición. Su capacidad de carga base es igual para todos y el equipamiento la aumenta | Cada baja y cada salida pesan; el equipo suma valor |
| 37 | Las torres y defensas de la base no consumen la munición de las armas de los personajes. Para arrancar, no consumen munición | Simplicidad y menos riesgo de espiral; su costo es de materiales |
| 38 | La curación es solo a un personaje a la vez, con medicina. Sin regeneración automática ni curación de grupo | Simplicidad; la medicina es un recurso que importa |
| 39 | Al entrar en la zona de una base (central o puesto, decisión 55), el personaje deja el botín en la reserva y repone su munición automáticamente | Menos microgestión, sobre todo en móvil |
| 40 | Las oleadas toman el camino más corto hacia la base central y los zombies del mapa hacia los personajes que detectan (decisión 57). Si está bloqueado, rompen directamente. Si es extremadamente largo, rompen en algún punto | La base y las trampas se diseñan para complicarles el acceso de forma inteligente |
| 41 | Tipos iniciales de zombie: caminante, corredor (rápido, frágil) y bruto (lento, rompe muros). Sin saltadores ni trepadores en el MVP | Que muros y caminos signifiquen algo |
| 42 | El camino se calcula por menor costo: atravesar una pieza tiene un costo de romper (según su vida y el daño del zombie) multiplicado por `factor_romper`. "Extremadamente largo" es cuando romper cuesta menos que el desvío | Un solo criterio para las tres reglas de la decisión 40; un mapa de costos compartido es liviano en móvil |
| 43 | Las trampas no bloquean y los zombies no las evitan. Las puertas son barreras destructibles para los zombies y se atraviesan para los personajes | Las trampas sirven para armar embudos y zonas de tiro |
| 44 | Las oleadas siempre conocen su objetivo, la base central. Los zombies del mapa vagan o se quedan en su zona, detectan a los personajes dentro de un radio, los persiguen y pierden interés si se alejan | Presión constante sin IA compleja |
| 45 | Los personajes reclutables llegan con estadísticas generadas dentro de rangos definidos en `data/`. Los 2 iniciales se diseñan a mano | Que elegir a quién sumar tenga sentido |
| 46 | Todos los personajes tienen un ataque básico sin munición | No quedar indefensos sin munición |
| 47 | Por ahora, un único mapa fijo hecho a mano para calibrar, que puede servir de modo historia. A futuro, mapa distinto por partida y multijugador | Calibrar primero; el mapa es un dato cargado, no código |
| 48 | El botín sale por probabilidad según el tipo de lugar (la comisaría da más munición, etc.) y los lugares se reponen cada cierto tiempo | Variedad y razón para volver a explorar |
| 49 | La densidad de zombies sube con el tamaño y tipo del punto de interés (ciudades grandes, bases militares) | Más riesgo, más botín |
| 50 | Los reclutables están en distintos lugares del mapa | Recompensa de explorar (complementa la 15) |
| 51 | Las oleadas aparecen en un anillo cerca de la base pero fuera de la vista, y desde ahí avanzan directo hacia la central | Evita que "aparezcan de la nada" |
| 52 | Modo furia: el tiempo de juego sube por escalones la velocidad y/o el daño de todos los zombies (oleadas y del mapa), con multiplicadores en `data/` (ver 60) | Mantiene la presión cuando el jugador ya está fuerte |
| 53 | La base central es una pieza fija con vida, y coincide con la zona de depósito de botín y reabastecimiento. Si cae, derrota (se suma a la condición de la decisión 25) | Un solo punto claro que defender; objetivo estable para los zombies y el pathfinding |
| 54 | Además de la central, hasta 2 puestos avanzados (configurable), que solo se fundan en sitios predefinidos del mapa. Para fundar hay que limpiar el sitio de zombies y pagar materiales, con costo creciente; sin otro requisito de progreso | La ubicación importa y la base no es trasladable; fundar compite con reforzar la central |
| 55 | Solo se construye dentro del radio de una base (central o puesto). Cada puesto tiene su propia zona de depósito y reabastecimiento, más chica que la de la central | Libertad de grilla dentro de cada base, sin muros sueltos por el mapa |
| 56 | Las oleadas van solo hacia la central. Si cae un puesto se pierde con sus piezas, pero no hay derrota. Los puestos no son objetivo de ningún zombie | Pathfinding simple; las oleadas a los puestos se pueden sumar después |
| 57 | Las oleadas apuntan solo a la base central; los zombies del mapa persiguen a los personajes que detectan. Un zombie de oleada ataca a los personajes que tenga a corta distancia en su camino | Obliga a volver a la base cada tanto; el mapa de costos sale solo de la central, más liviano en móvil |
| 58 | Cada oleada se anuncia con tiempo de anticipación para que el jugador regrese. El aviso es más generoso al inicio y se acorta con el progreso | Evita que una oleada sorprenda a los personajes lejos de la base |
| 59 | El progreso del jugador es un puntaje que calcula el core al armar cada oleada, a partir de base, comunidad, equipamiento, exploración y puestos, con pesos en `data/`. No cuenta el stock de la reserva. El presupuesto de amenaza es `base_por_tiempo + factor × progreso` | Mide el avance sin castigar el ahorro; simple y configurable |
| 60 | El modo furia lo dispara el tiempo de juego real (la pausa no suma), por escalones. Afecta a todos los zombies, con multiplicadores independientes para oleadas y para zombies del mapa | Predecible, ajustable y límite al jugador que se queda defendiendo |
| 61 | El juego se piensa para PC. La adaptación a mobile y al control táctil se decide más adelante. La lógica del core sigue separada de la UI para no cerrar esa puerta (decisión 5) | Calibrar con un solo esquema de control y sin límites de pantalla ni rendimiento móvil |
| 62 | Se construye con un modo construcción que no pausa el juego (pueden llegar zombies mientras se construye): un panel con todas las piezas disponibles, vista previa en la grilla, y una barra rápida con las últimas piezas usadas o las que el jugador configure | Control preciso sin perder velocidad; construir tiene riesgo |
| 63 | La oleada se avisa con una cuenta regresiva en el HUD, más alerta sonora y visual al empezar | Claridad simple; el jugador sabe cuánto tiempo tiene para volver |
| 64 | El estado de los personajes se ve en retratos fijos, siempre visibles, con vida y munición | Con máximo 6 personajes caben todos; no hay que seleccionar para ver el estado |
| 65 | El aviso de oleada no indica dirección de llegada. Los zombies pueden venir de cualquier lado o rodear la base según cómo esté construida | La forma de la base importa; el jugador defiende todos los flancos |
| 66 | Cada pieza declara su tiempo de construcción en `data/`: algunas son instantáneas (barricadas y las que se definan) y otras lo tienen (torres, armas automáticas y similares). Mientras construye, el personaje queda ocupado | Da peso a las piezas fuertes y mantiene ágiles las básicas |
| 67 | El terreno no se modifica: se construye en cualquier tile libre, siempre dentro del radio de una base (anclado a la central o a un puesto) | Libertad de diseño sin sistema de terreno |
| 68 | Ambientación y tono: post-apocalipsis oscuro e intrigante. No busca dar miedo, pero intenta inquietar | Identidad del juego |
| 69 | No hay condición de victoria: el objetivo es sobrevivir lo más posible. La dificultad sube sin techo con el tiempo: más zombies y más duros | Simple y rejugable; la derrota mide cuánto aguantaste |
| 70 | Un personaje construye desde un alcance corto (1 o 2 tiles, en `data/`). Sus estadísticas no influyen en construir ni reparar | Coherente con la decisión 31: solo cuenta el manejo de defensas, y solo en puestos |
| 71 | Una pieza en construcción paga su costo al empezar, tiene poca vida y no bloquea hasta terminar. Si se interrumpe, se retoma; si la destruyen, se pierden los materiales | Reglas simples para obras bajo ataque |
| 72 | Reparar consume materiales proporcionales al daño. No hay mantenimiento pasivo | Sin microgestión |
| 73 | Las trampas son permanentes, tienen vida y se reparan como cualquier pieza. No se consumen | Menos reglas especiales |
| 74 | Comida y agua se producen con dos piezas (por ejemplo huerto y pozo) a ritmo fijo en `data/`, sin operador | Decisión 28 concretada, sin costar personajes |
| 75 | El máximo de 6 personajes no se amplía en el MVP; sigue configurable en `data/` | Sin vivienda, no hay forma de ampliarlo |
| 76 | Los cuerpos persisten hasta ser saqueados. No hay reanimación en el MVP | Simple |
| 77 | Sin ciclo día/noche en el MVP | Alcance |
| 78 | Un jugador. Cooperativo y multijugador quedan como futuro (ver decisión 47) | Alcance |
| 79 | Cada personaje lleva una sola armadura, que reduce un porcentaje del daño de los zombies, con un tope (50 % inicial, en `data/`). Pesa y cuenta contra la capacidad de carga. No afecta al hambre ni a la sed | Mejora por equipamiento (decisión 34), simple y con tensión de peso (decisión 36) |

## Pendientes (lista maestra)
Los demás documentos referencian esta lista en vez de repetirla. Detalle de personajes en `11_PERSONAJES.md`, de recursos en `06_ECONOMIA.md`, de zombies en `05_ZOMBIES.md` y de exploración en `03_EXPLORACION.md`.

**Visión**
- Adaptación a mobile: cuándo y qué cambia (controles táctiles, rendimiento, interfaz).
- Reclutar desde otras comunidades (post-MVP, ver decisión 11).

**Interfaz**
- Atajos definitivos y si se pueden reasignar.
- Pantallas adicionales (más allá de menú, partida, pausa y derrota).

**Exploración**
- Cómo se representan ciudades y bases en el mapa.
- Intervalo de reposición del botín y si exige que no haya personajes cerca.
- Catálogo de lugares y sus tablas de botín (borrador en `data/lugares.json`).
- Sitios fundables para puestos avanzados (tipos y ubicación en el mapa fijo).

**Economía**
- Costo de reclutar un personaje.
- Catálogo de equipamiento que aumenta la capacidad de carga (borrador en `data/equipo.json`).
- Tamaño y forma de la zona de depósito de la central y de los puestos.
- Valores de balance (incluye los pesos del puntaje de progreso). Se calibran con el prototipo.

**Personajes y defensas**
- Cuántos operadores admite cada puesto y si el operador queda expuesto al daño.
- Qué piezas concretas son de puesto.

**Construcción**
- Radio de construcción de cada base y costo de fundar cada puesto.
- Vida de la base central y de los puestos, y si se pueden mejorar.
- Catálogo inicial de piezas y variantes de material (borrador en `data/piezas.json`, incluye huerto y pozo).
- Tamaño de tile y tamaño máximo de la base.

**Zombies**
- Valores de vida, velocidad y daño, y el escalado concreto de las oleadas (intervalo y crecimiento).
- Tiempo de aviso de oleada y radio de ataque a personajes cercanos (decisiones 57 y 58).
- Escalones del modo furia y cómo sigue creciendo después del último (decisión 69).
