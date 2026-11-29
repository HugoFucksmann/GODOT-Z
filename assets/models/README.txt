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
     superviviente.glb, superviviente_hombre.glb, superviviente_mujer.glb,
     recluta.glb, npc.glb, guardia_aliado.glb, guardia_neutral.glb, saqueador.glb,
     caminante.glb, corredor.glb, bruto.glb, acechador.glb, titan.glb,
     oficinista.glb, enfermera.glb, mecanico.glb, policia_mujer.glb, obrero.glb, bombera.glb

   - armas/:
     cuchillo.glb, bate.glb, palanca.glb, hacha.glb, machete.glb, katana.glb, maza.glb,
     pistola.glb, revolver.glb, pistola_silenciada.glb, subfusil.glb,
     escopeta.glb, recortada.glb, escopeta_tactica.glb,
     carabina.glb, rifle.glb, rifle_asalto.glb, arco.glb, ballesta.glb

   - equipo/:
     chaleco_improvisado.glb, chaleco_policial.glb, armadura_militar.glb,
     mochila_chica.glb, cartuchera.glb, chaleco_tactico.glb, mochila_militar.glb,
     balas_pistola.glb, cartuchos.glb, balas_rifle.glb, flechas.glb

   - props/:
     caja.glb, cuerpo.glb, bandera_sitio.glb,
     tree.glb, dead_tree.glb, bush.glb, rock.glb,
     nodo_madera.glb, nodo_piedra.glb, nodo_metal.glb,
     recurso_madera.glb, recurso_piedra.glb, recurso_metal.glb,
     recurso_comida.glb, recurso_agua.glb, recurso_medicina.glb

2. Convención de modelado recomendada:
   - Eje vertical: +Y arriba. Frente del modelo: +Z.
   - Origen (0, 0, 0) en el centro de la base; los modelos importados se apoyan automáticamente en y = 0 según su AABB (si querés mantener el Y original, agregá `"ground": false` en `data/assets.json`).
   - Escala: 1 tile lógico = 2.0 metros en 3D (por ejemplo, un muro ocupa ~1.92m x 0.8m).
   - Para ajustar escala, rotación (`rot_y`), ajuste a tile (`fit_tile`) u `offset` sin re-exportar, editá esa entrada en `data/assets.json` (también aplica a zombies y props de MultiMesh).

3. Nombres de nodos y animaciones opcionales (para hooks automáticos):
   - En `torreta.glb` / `torreta_pesada.glb`: un nodo `Head`, `Torreta` o `Cabezal` rota hacia el zombie y retrocede al disparar.
   - En `torre_vigia.glb` / `torre_vigia_piedra.glb`: un nodo `OpHead`, `Operator` u `Operador` se muestra cuando hay guardia asignado y rota al disparar.
   - En `trampa_cuchillas.glb`: un nodo `Rotor`, `Blades` o `Cuchillas` gira continuamente y acelera al activarse.
   - En `central.glb` / `puesto.glb` / `bandera_sitio.glb`: un nodo `Flag` o `Bandera` ondea al viento.
   - En edificios: los grupos o mallas bajo `Techo` / `Roof` y `Muros` / `Walls` / `Paredes` se vuelven semitransparentes al entrar personajes (conservando sus texturas y materiales originales).
   - En `superviviente.glb` / `recluta.glb`: si incluye un `AnimationPlayer` con clips `walk` / `run` / `caminar` / `correr` e `idle` / `quieto` / `stand`, se reproducen automáticamente; opcionalmente un nodo `Weapon` / `Arma` / `HandR` / `ManoD` sostiene el arma equipada.
   - En zombies y árboles/rocas (MultiMesh): se extrae el Mesh del primer `MeshInstance3D` (respetando su material/textura propio si trae uno, o usando vertex colors si no).

4. Audios externos opcionales (`res://assets/audio/`):
   - Podés sobrescribir cualquier sonido procedural colocando `.ogg`, `.wav` o `.mp3` en `res://assets/audio/` con el ID correspondiente:
     `shot`, `shotgun`, `rifle`, `turret`, `bow`, `silenced`, `melee`, `hit`, `trap`, `loot`, `build`, `upgrade`, `craft`, `trade`, `boss`, `heal`, `death`, `wave`, `recruit`, `blip`, `click`, `break`, `dodge`, `groan`, `amb_day`, `amb_night`.

