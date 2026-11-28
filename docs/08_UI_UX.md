# UI y UX (borrador)

Pensado para PC con teclado y mouse (decisión 61). La UI solo lee el estado y emite comandos al core (ver `09_TECNICO.md`).

## HUD
- **Retratos fijos (decisión 64):** uno por personaje de la comunidad (máximo 6), siempre visibles. Cada uno muestra vida y munición del arma equipada. El seleccionado se resalta.
- **Reservas:** comida, agua, materiales y medicina, en una barra fija. Alerta visual cuando comida o agua bajan del umbral.
- **Oleada (decisión 63):** cuenta regresiva en el HUD hasta que llega la próxima, con aviso sonoro y visual al empezar. Muestra también el escalón de furia actual.
- **Minimapa:** el mapa con fog of war y las bases.
- **Pausa activa:** indicador claro cuando está pausado.
- **Barra rápida de piezas (decisión 62):** siempre visible.

## Selección y órdenes (propuesta)
- Clic izquierdo selecciona; rectángulo para selección múltiple.
- Clic derecho da la orden según el contexto: mover, atacar, saquear un contenedor, ocupar un puesto.
- Los retratos también seleccionan: clic en uno lo selecciona; con teclas F1 a F6 se elige por posición.
- Grupos: Ctrl + número para crearlos, número para llamarlos.
- Los personajes sin órdenes solo reaccionan (ver `11_PERSONAJES.md`).

## Construcción (decisiones 62 y 66)
- Construir no pausa el juego: pueden llegar zombies mientras se construye.
- **Panel de piezas (`G` / `Tab`):** muestra todas las piezas disponibles por categoría y material (madera, hormigón y metal), con costo, mejora y tiempo de construcción. Al elegir una, aparece la grilla con vista previa 3D (silueta verde/roja) que indica si el tile es válido (libre, dentro del radio de una base, con materiales suficientes).
- **Barra rápida (`1-9`):** las últimas piezas usadas, o las que el jugador fije a cada slot desde el menú `G`, con atajos numéricos para colocar sin abrir el panel.
- **Mejora en sitio (`U`):** permite mejorar bloques, barricadas, puertas y trampas colocadas al siguiente nivel de material (madera -> hormigón -> metal).
- Colocar, mejorar o reparar crea una orden de trabajo para el personaje seleccionado. Las piezas instantáneas se colocan al momento y las que tienen tiempo muestran una barra de progreso mientras el personaje trabaja.
- El costo se muestra antes de confirmar.

## Mapa y exploración
- El fog of war se descubre y queda marcado; los lugares saqueados se indican.
- Los sitios fundables para puestos se muestran sobre el mapa.
- El botín de cada personaje se ve al seleccionarlo (mochila y capacidad).

## Avisos
- Personaje herido o muerto, comida o agua bajo el umbral, base atacada, oleada en camino, oleada por llegar.
- Los avisos de oleada no indican dirección de llegada (decisión 65).

## Pantallas
- Menú principal, partida, pausa y derrota.
- La pantalla de derrota muestra el tiempo sobrevivido (decisión 69).
- Resto de pantallas: por definir.

## Por definir
Ver la lista maestra en `DECISIONES.md`.
