# UI y UX

Pensado para PC con teclado y mouse (decisión 61). La UI solo lee el estado y emite comandos al core (ver `09_TECNICO.md`).

## HUD
- **Retratos fijos (decisión 64):** uno por personaje de la comunidad (máximo 6), siempre visibles. Cada uno muestra vida, munición del arma equipada y estado actual. El seleccionado se resalta.
- **Reservas:** comida, agua, materiales, medicina y stock de munición en una barra fija superior, junto con reloj del ciclo día/noche y alerta visual cuando comida o agua bajan del umbral.
- **Oleada (decisión 63):** cuenta regresiva en el HUD hasta que llega la próxima, con aviso sonoro y visual al empezar, escalón de furia actual e indicador de jefe Titán cuando corresponde.
- **Minimapa:** el mapa con fog of war, edificios, comunidades y bases.
- **Pausa activa:** indicador claro cuando está pausado y controles de velocidad (`1x`, `2x`, `3x`).
- **Barra rápida de piezas (`1-9`, decisión 62):** siempre visible.

## Selección y órdenes
- Clic izquierdo selecciona; doble clic selecciona visibles; rectángulo para selección múltiple.
- Clic derecho da la orden contextual: mover, atacar, saquear un contenedor/cuerpo, ocupar un puesto, interactuar con comunidad o reparar.
- `Shift+clic derecho`: atacar en movimiento. `Ctrl+clic derecho`: encolar órdenes sucesivas.
- `K`: modo guardia (mantener posición y disparar en alcance). `V`: reparación rápida en cadena.
- Los retratos también seleccionan: clic en uno lo selecciona; con teclas `F1` a `F6` se elige por posición.
- Grupos: `Ctrl + número` para guardarlos, `Alt + número` para llamarlos (o la tecla asignada en Opciones).
- Todos los atajos pueden reasignarse en el panel de **Opciones** (`GameSettings`).

## Construcción, equipo y fabricación
- Construir no pausa el juego: pueden llegar zombies mientras se construye.
- **Panel de piezas (`G` / `Tab`):** muestra todas las piezas disponibles por categoría y material (madera, hormigón y metal), con costo, mejora y tiempo de construcción. Al elegir una, aparece la grilla con vista previa 3D (silueta verde/roja) que indica si el tile es válido.
- **Mejora en sitio (`U`):** permite mejorar bloques, barricadas, puertas, trampas, torres y torretas al siguiente nivel de material.
- **Equipamiento y carga:** permite equipar, desequipar y soltar armas, armaduras o carga para liberar peso.
- **Banco de munición (`E`):** abre el diálogo de fabricación de munición a partir de materiales cuando hay un banco operativo cerca.
- **Comunidades IA (`B` / clic en comunidad):** abre el panel de diplomacia para comerciar ofertas, entregar regalos, reclutar aliados o atacar campamentos hostiles.

## Mapa y exploración
- El fog of war se descubre y queda marcado; los lugares saqueados y su reposición se indican.
- **Mapa táctico completo (`T`):** vista global de 256×256 con puntos de interés, río y puente, sitios de puestos, comunidades y personajes, con clic para mover la cámara.
- Los sitios fundables para puestos se muestran sobre el mapa y en 3D con bandera de sitio.
- El botín de cada personaje se ve al seleccionarlo (mochila y capacidad).

## Avisos
- Personaje herido o muerto, comida o agua bajo el umbral, base atacada, oleada en camino, llegada de jefe Titán, incursión hostil.
- La indicación de dirección de oleada es configurable en `data/balance.json` (`ocultar_direccion`).

## Pantallas
- **Menú principal:** Nueva partida, Continuar, Cargar partida (múltiples ranuras + autoguardado), Récords históricos, Opciones y Salir.
- **Partida y Pausa (`Esc`):** menú de pausa con Guardar en ranura, Cargar, Opciones, Ayuda (`H`) y volver al menú principal.
- **Derrota:** resumen con tiempo sobrevivido, oleadas resistidas, bajas, progreso y actualización automática de récords.

## Referencias
Ver `DECISIONES.md` para el registro de diseño.
