# Zombies (borrador)

## Principios
- Muchos zombies, simples cada uno. El desafío está en cómo diseñás la base y las trampas, no en la IA de cada zombie.
- Todos usan el mismo modelo; los tipos se diferencian por datos en `data/`.
- Hay zombies repartidos por el mapa y oleadas periódicas hacia la base central (decisión 10).

## Cómo se mueven (decidido, decisión 40)
1. Van por el camino más corto: las oleadas hacia la base central y los zombies del mapa hacia los personajes que detectan (decisión 57).
2. Si el camino está bloqueado por estructuras, rompen directamente.
3. Si hay camino pero es extremadamente largo, rompen en algún punto en vez de dar toda la vuelta.

La idea de diseño: construir la base y las trampas para complicarles el acceso de forma inteligente. Un muro grueso hace que rompan; un laberinto bien pensado los hace dar vueltas dentro de la zona de tiro, pero si el desvío es demasiado largo, atraviesan.

## Cálculo (decisiones 42 y 43)
- Un solo criterio resuelve las tres reglas: el camino de **menor costo**.
- Cada tile libre cuesta lo mismo. Atravesar una pieza destructible tiene un costo de romper, proporcional a su vida y al daño del zombie, multiplicado por `factor_romper` en `data/`.
- Bloqueado: la única forma de pasar es romper. Muy largo: romper cuesta menos que el desvío.
- `factor_romper` regula qué es "extremadamente largo": más alto, más rodeos; más bajo, rompen antes.
- El zombie ataca la pieza que tiene delante en el camino elegido. Al caer, el camino se recalcula.
- **Trampas:** no bloquean ni suman al costo. Los zombies no las evitan, así sirven para armar embudos y zonas de tiro.
- **Puertas:** para los zombies son una barrera destructible; para los personajes se pueden atravesar.
- **Rendimiento:** en vez de un camino por zombie, un único mapa de costos compartido desde la base central, que siguen las oleadas. Solo cambia al construir o destruir y se recalcula de forma incremental (riesgo a validar con prototipo, ver `09_TECNICO.md`). Los zombies del mapa persiguen a su objetivo con una búsqueda local de corto alcance, sin mapa global.

## Objetivos y detección (decisión 44)
- **Oleadas:** siempre conocen su objetivo, la base central, y siguen el camino de menor costo hacia ella. Si tienen un personaje a corta distancia en el camino, lo atacan (radio en `data/`; decisión 57).
- **Zombies del mapa:** vagan o se quedan en su zona. Detectan a los personajes dentro de un radio (`data/`), los persiguen y pierden interés si se alejan. Su densidad depende del punto de interés (decisión 49; ver `03_EXPLORACION.md`).
- **Base central:** el objetivo fijo de las oleadas (decisión 53; ver `04_CONSTRUCCION.md`).
- **Puestos avanzados:** no son objetivo de ningún zombie. Los zombies del mapa solo reaccionan a los personajes que detectan, también en un puesto (decisión 56).

## Tipos iniciales (decisión 41)
| Tipo | Rol | Vida | Velocidad | Daño a estructuras |
|---|---|---|---|---|
| Caminante | La mayoría de la oleada | Media | Media | Medio |
| Corredor | Llega rápido, frágil | Baja | Alta | Bajo |
| Bruto | Tanque que rompe muros | Alta | Baja | Alto |

- Los valores numéricos se definen en `data/` con las pruebas de balance.
- Sin saltadores ni trepadores en el MVP, para que muros y caminos signifiquen algo.
- Jefes: post-MVP.

## Oleadas (decisión 18, complementa `02_BUCLE.md`)
- Cada oleada recibe un **presupuesto de amenaza** que crece con el tiempo y con el puntaje de progreso del jugador (ver `07_PROGRESION.md`).
- El presupuesto se gasta eligiendo tipos de zombie, cada uno con su costo. Con el tiempo la mezcla pasa de caminantes a más corredores y brutos.
- Todo configurable en `data/`: intervalo base, crecimiento y costos.
- **Aparición (decisión 51):** en un anillo alrededor de la base, a una distancia mayor que la visión del jugador (radio en `data/`). Desde ahí avanzan directo hacia la central.
- **Aviso (decisión 58):** cada oleada se anuncia con tiempo de anticipación para que el jugador regrese. El aviso es más generoso al inicio y se acorta con el progreso (valores en `data/`).

## Modo furia (decisión 52)
- Lo dispara el tiempo de juego real, por escalones; la pausa no suma (decisión 60; ver `07_PROGRESION.md`).
- Cada escalón aplica multiplicadores de velocidad y/o daño sobre los tipos base, a todos los zombies.
- Tiempos y multiplicadores en `data/`, independientes para oleadas y para zombies del mapa.

## Por definir
Ver la lista maestra en `DECISIONES.md`.
