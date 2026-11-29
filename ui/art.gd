class_name Art
extends RefCounted
## Fachada de geometría y materiales 3D procedurales (delega en ArtCore, ArtStructures y ArtEntities).


static func configure(assets_cfg: Dictionary) -> void:
	ArtCore.configure(assets_cfg)
	ArtEntities.clear_caches()


static func vcolor_material() -> StandardMaterial3D:
	return ArtCore.vcolor_material()


static func vcolor_unshaded_material() -> StandardMaterial3D:
	return ArtCore.vcolor_unshaded_material()


static func mat(col: Color, rough: float = 0.85, metal: float = 0.0, unshaded: bool = false, emit: Color = Color.BLACK, emit_energy: float = 1.0) -> StandardMaterial3D:
	return ArtCore.mat(col, rough, metal, unshaded, emit, emit_energy)


static func _shade(c: Color, k: float) -> Color:
	return ArtCore.shade(c, k)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	ArtCore.tri(st, a, b, c, col)


static func _box_node(sz: Vector3, col: Color, pos: Vector3 = Vector3.ZERO, rough: float = 0.85, metal: float = 0.0) -> MeshInstance3D:
	return ArtCore.box_node(sz, col, pos, rough, metal)


static func _make_hp_bar(width: float, y: float) -> Dictionary:
	return ArtCore.make_hp_bar(width, y)


static func faction_color(faction: String) -> Color:
	return ArtCore.faction_color(faction)


static func ring_mesh(r_in: float, r_out: float, segs: int = 48) -> ArrayMesh:
	return ArtCore.ring_mesh(r_in, r_out, segs)


static func disc_mesh() -> ArrayMesh:
	return ArtCore.disc_mesh()


static func decor_mesh(kind: String) -> Mesh:
	return ArtEntities.decor_mesh(kind)


static func zombie_mesh(kind: int, type_id: String = "") -> Mesh:
	return ArtEntities.zombie_mesh(kind, type_id)


static func create_building(rect_tiles: Rect2i, lugar: String, tile_size: float, facing: int = 0) -> Dictionary:
	return ArtStructures.create_building(rect_tiles, lugar, tile_size, facing)


static func create_central(tile_size: float) -> Dictionary:
	return ArtStructures.create_central(tile_size)


static func create_piece(id: String, tile_size: float) -> Dictionary:
	return ArtStructures.create_piece(id, tile_size)


static func create_preview_ghost(id: String, tile_size: float) -> Dictionary:
	return ArtStructures.create_preview_ghost(id, tile_size)


static func create_blueprint(tile_size: float) -> Dictionary:
	return ArtStructures.create_blueprint(tile_size)


static func create_crate(lugar: String = "") -> Dictionary:
	return ArtEntities.create_crate(lugar)


static func create_body() -> Node3D:
	return ArtEntities.create_body()


static func create_site_marker(label_text: String) -> Dictionary:
	return ArtEntities.create_site_marker(label_text)


static func create_person(cloth: Color, hair: Color, char_label: String, is_recruit: bool = false) -> Dictionary:
	return ArtEntities.create_person(cloth, hair, char_label, is_recruit)


static func create_community_camp(comm: Dictionary, tile_size: float) -> Dictionary:
	return ArtEntities.create_community_camp(comm, tile_size)


static func create_npc(faction: String, is_raider: bool = false) -> Dictionary:
	return ArtEntities.create_npc(faction, is_raider)


static func create_road_prop(kind: String, tint: Color = Color(0.45, 0.22, 0.18)) -> Node3D:
	return ArtEntities.create_road_prop(kind, tint)


static func create_resource_node(kind: String) -> Dictionary:
	return ArtEntities.create_resource_node(kind)
