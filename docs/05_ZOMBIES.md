# Zombies

## Principios
- Muchos zombies, simples cada uno. El desafío está en cómo diseñás la base y las trampas, no en la IA de cada zombie.
- Todos usan el mismo simulador de enjambre; los tipos se diferencian por datos en `data/zombies.json`.
- Hay zombies repartidos por el mapa y oleadas periódicas hacia la base central (decisión 10).

## Cómo se mueven (decidido, decisión 40)
1. Van por el camino más corto: las oleadas hacia la base central y los zombies del mapa hacia los personajes que detectan (decisión 57).
2. Si el camino está bloqueado por estructuras, rompen directamente.
3. Si hay camino pero es extremadamente largo, rompen en algún punto en vez de dar toda la vuelta.

La idea de diseño: construir la base y las trampas para complicarles el acceso de forma inteligente. Un muro grueso hace que rompan; un laberinto bien pensado los hace dar vueltas dentro de la zona de tiro, pero si el desvío es demasiado largo, atraviesan.

## Cálculo (decisiones 42 y 43)
- Un solo criterio resuelve las tres reglas: el camino de **menor costo**.
- Cada tile libre cuesta lo mismo; el río es infranqueable y los puentes habilitan el cruce. Atravesar una pieza destructible tiene un costo de romper proporcional a su vida y al daño de referencia, multiplicado por `factor_romper` en `data/`.
- Bloqueado: la única forma de pasar es romper. Muy largo: romper cuesta menos que el desvío.
- `factor_romper` regula qué es "extremadamente largo": más alto, más rodeos; más bajo, rompen antes.
- El zombie ataca la pieza que tiene delante en el camino elegido. Al caer, el camino se recalcula.
- **Trampas:** no bloquean ni suman al costo. Los zombies no las evitan, así sirven para armar embudos y zonas de tiro.
- **Puertas:** para los zombies son una barrera destructible; para los personajes se pueden atravesar.
- **Rendimiento:** en vez de un camino por zombie, un único campo de costos (`CostField`) compartido desde la base central, que siguen las oleadas y se recalcula al construir o destruir. Los zombies del mapa persiguen a su objetivo con búsqueda local que respeta muros y ríos.

## Objetivos y detección (decisión 44)
- **Oleadas:** siempre conocen su objetivo, la base central, y siguen el camino de menor costo hacia ella. Si tienen un personaje a corta distancia en el camino, lo atacan (radio en `data/`; decisión 57).
- **Zombies del mapa:** vagan o se quedan en su zona. Detectan a los personajes dentro de un radio (`data/`), los persiguen y pierden interés si se alejan. Su densidad depende del punto de interés (decisión 49; ver `03_EXPLORACION.md`).
- **Base central:** el objetivo fijo de las oleadas (decisión 53; ver `04_CONSTRUCCION.md`).
- **Puestos avanzados:** no son objetivo directo de las oleadas. Los zombies del mapa y los rezagados reaccionan a los personajes que detectan, también en un puesto (decisión 56).

## Tipos de zombie y jefes
| Tipo | Rol | Vida | Velocidad | Daño a estructuras |
|---|---|---|---|---|
| Caminante | Base de la horda | Media | Media | Medio |
| Corredor | Llega rápido, frágil | Baja | Alta | Bajo |
| Bruto | Tanque que rompe muros | Alta | Baja | Alto |
| Acechador | Cazador ágil de amplio radio | Media-alta | Alta | Medio |
| Titán (jefe) | Coloso de asedio desde la oleada 4 (`es_jefe`) | Muy alta | Baja | Muy alto |

- Todos los valores numéricos viven en `data/zombies.json`.
- A partir de `jefe_desde_oleada` (y cada `jefe_cada_oleadas`), la oleada incluye un jefe **Titán** cuya muerte suelta botín especial en el lugar.
- Sin saltadores ni trepadores por diseño, para que muros y corredores sigan teniendo valor táctico (pueden añadirse como extensión futura).

## Reanimación de cuerpos
- Los personajes caídos dejan un cuerpo saqueable con su equipo e inventario. Si transcurre `reanimacion_cuerpo_seg` sin ser saqueado, el cuerpo se reanima como zombie cerca del lugar.

## Oleadas (decisión 18, complementa `02_BUCLE.md`)
- Cada oleada recibe un **presupuesto de amenaza** que crece con el tiempo y con el puntaje de progreso del jugador (ver `07_PROGRESION.md`).
- El presupuesto se gasta eligiendo tipos de zombie según los pesos progresivos por minuto (`mezcla_por_minuto` en `balance.json`).
- Todo configurable en `data/`: intervalo base, crecimiento, jefes y costos.
- **Aparición (decisión 51):** en un anillo alrededor de la base, fuera de la vista inicial (radio en `data/`). Desde ahí avanzan hacia la central.
- **Aviso (decisión 58):** cada oleada se anuncia con tiempo de anticipación para que el jugador regrese. El aviso es más generoso al inicio y se acorta con el progreso (valores en `data/`).

## Modo furia y noche (decisión 52)
- **Modo furia:** lo dispara el tiempo de juego real, por escalones; la pausa no suma (decisión 60; ver `07_PROGRESION.md`). Cada escalón aplica multiplicadores independientes a oleadas y a zombies del mapa.
- **Noche:** durante la franja nocturna (`ciclo_dia`), todos los zombies reciben multiplicadores extra de velocidad y daño (`velocidad_zombie_noche`, `danio_zombie_noche`).

## Referencias
Ver `DECISIONES.md` para detalles de diseño.
