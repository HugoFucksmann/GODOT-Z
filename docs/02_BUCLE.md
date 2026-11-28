# Bucle de juego

Todo ocurre en tiempo real. No hay condición de victoria: el objetivo es sobrevivir lo más posible, con una dificultad que sube sin techo (decisión 69).

## Bucle principal
1. **Reparar y construir** la base con los recursos disponibles, incluida la producción simple de comida y agua.
2. **Asignar personajes** a tareas: defender, explorar, saquear, ocupar puestos de defensa.
3. **Explorar** para revelar el mapa y encontrar puntos de interés.
4. **Saquear** ciudades abandonadas y bases militares (recursos, armas, armaduras). Es la fuente de casi todos los recursos y hay que llevar el botín a una base (ver `06_ECONOMIA.md`).
5. **Equipar** a los personajes con lo conseguido.
6. **Defender** la base central de las oleadas.
7. **Expandir** la base (incluidos hasta 2 puestos avanzados en sitios fijos del mapa) y la comunidad; vuelve al paso 1.

## Presiones
- Zombies repartidos por el mapa: explorar es peligroso.
- Oleadas periódicas hacia la base central: hay que volver con los personajes a tiempo.
- Los zombies rompen lo que les bloquea el camino: las defensas hay que repararlas.
- Modo furia: el tiempo de juego endurece a todos los zombies por escalones.
- Pocos personajes: cada baja pesa.
- Mientras un personaje construye, no está explorando ni defendiendo.
- Cada personaje lleva su propia munición y lejos de la base solo cuenta con esa.
- Hambre y sed: la comida y el agua son una reserva común; si bajan de un umbral (configurable), los personajes pierden vida.
- Los puestos de defensa ocupan personajes: cada uno en un puesto es uno menos para explorar o defender.

## Oleadas
- Combinación de dos factores: intervalo de tiempo y progreso del jugador.
- Tiempo: llegan cada cierto intervalo base.
- Progreso: la fuerza y el tamaño dependen de lo que hayas crecido (base, personajes, equipamiento, zona explorada, puestos). Ver `07_PROGRESION.md`.
- Modo furia: con el tiempo de juego, los zombies se vuelven más rápidos y fuertes por escalones.
- Se anuncian con tiempo de anticipación para dar margen al regreso (decisión 58). Aparecen fuera de la vista y van directo a la central.
- Cada oleada recibe un presupuesto de amenaza que se gasta en tipos de zombie (mecanismo en `05_ZOMBIES.md`). Los valores concretos se pulen con pruebas.

## Comunidad
- Se arranca con 2 personajes: el del jugador y 1 compañero.
- Se encuentran más al explorar y se reclutan con recursos.
- El jugador decide con quién sale a explorar (solo o con los que quiera); los demás quedan donde los dejó.
- Todos los personajes pueden hacer lo mismo (construir, saquear, combatir). Se diferencian por vida, armas que dominan, manejo de defensas y equipamiento (detalle en `11_PERSONAJES.md`).
- El jugador cambia libremente entre ellos. Los personajes no recolectan recursos por su cuenta: el botín sale del saqueo.
- Reclutar desde otras comunidades: es posible subir la relación mediante trueques o regalos y reclutar aliados con recursos (`balance.json`).
- Máximo de personajes: 6 (valor configurable en `data/`, no fijo en el código).
- Muerte permanente: un personaje muerto no vuelve.
- Cualquier personaje que muere deja un cuerpo con su equipamiento e inventario, hasta que otro lo saquee o se reanime como zombie tras un tiempo (`reanimacion_cuerpo_seg`).
- Si muere uno, se sigue con los demás. Derrota: mueren todos los de la comunidad o cae la base central.

## Control
- Cámara libre; selección individual, múltiple y por grupo (`Ctrl+1..9` / `Alt+1..9`).
- Cambio libre entre personajes.
- Los personajes que no controlás quedan donde los dejaste (en la base, en un puesto o donde sea). Solos atacan o disparan a los zombies que se acercan (y pueden mantener posición en modo guardia `K`).
- Órdenes: mover, atacar, atacar en movimiento (`Shift+clic derecho`), cola de órdenes (`Ctrl+clic derecho`), construir, reparar, saquear, ocupar puesto.
- Construir no pausa el juego (decisión 62).
- Pausa activa: se puede pausar para dar órdenes (configurable en `balance.json` y opciones).

## Referencias
Ver `DECISIONES.md` para el registro completo de reglas.
