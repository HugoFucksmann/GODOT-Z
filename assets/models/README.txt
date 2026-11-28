Carpeta de modelos 3D externos (opcional)
=======================================

Cómo reemplazar los modelos procedurales sin tocar el código:
1. Exportá tus modelos desde Blender en formato `.glb` (o escenas `.tscn` de Godot)
   y guardalos con el nombre indicado en `data/assets.json`:

   - piezas/:
     central.glb, puesto.glb,
     barricada.glb, barricada_piedra.glb, barricada_metal.glb,
     marco_madera.glb, muro_madera.glb, muro_piedra.glb, muro_metal.glb,
     puerta_madera.glb, puerta_piedra.glb, puerta_metal.glb,
     trampa_pinchos.glb, trampa_metal.glb, trampa_cuchillas.glb,
     alambre_puas.glb, alambre_reforzado.glb,
     torre_vigia.glb, torre_vigia_piedra.glb,
     torreta.glb, torreta_pesada.glb, foco.glb,
     huerto.glb, pozo.glb, forja.glb, mesa_municion.glb

   - edificios/:
     casa.glb, supermercado.glb, hospital.glb, farmacia.glb,
     comisaria.glb, taller_gasolinera.glb, ferreteria.glb,
     almacen.glb, deposito_militar.glb

   - entidades/:
     superviviente.glb, recluta.glb, npc.glb,
     caminante.glb, corredor.glb, bruto.glb, acechador.glb, titan.glb

   - props/:
     caja.glb, cuerpo.glb, bandera_sitio.glb,
     tree.glb, dead_tree.glb, bush.glb, rock.glb,
     nodo_madera.glb, nodo_piedra.glb, nodo_metal.glb

2. Convención de modelado recomendada:
   - Eje vertical: +Y arriba. Frente del modelo: +Z.
   - Origen (0, 0, 0) en el centro de la base apoyado en el suelo (y = 0).
   - Escala: 1 tile lógico = 2.0 metros en 3D (por ejemplo, un muro ocupa ~1.92m x 0.8m).
   - Para ajustar escala, rotación u offset sin re-exportar, editá `scale`, `rot_y`
     u `offset` de ese ID en `data/assets.json`.

3. Nombres de nodos opcionales (para animaciones automáticas):
   - En `torreta.glb` / `torreta_pesada.glb`: si hay un nodo hijo llamado `Head` o `Torreta`, rota hacia el zombie.
   - En `central.glb` / `puesto.glb`: un nodo `Flag` o `Bandera` ondea al viento.
   - En edificios: un nodo `Techo` o `Roof` se vuelve semitransparente al entrar personajes.
   - En zombies y árboles/rocas (MultiMesh): se extrae el Mesh del primer `MeshInstance3D`.

4. Audios externos opcionales (`res://assets/audio/`):
   - Podés sobrescribir cualquier sonido procedural colocando `.ogg`, `.wav` o `.mp3` en `res://assets/audio/` con el ID correspondiente:
     `shot`, `shotgun`, `rifle`, `turret`, `bow`, `melee`, `trap`, `loot`, `build`, `upgrade`, `craft`, `trade`, `boss`, `heal`, `death`, `wave`, `recruit`, `blip`, `break`, `groan`, `amb_day`, `amb_night`.
