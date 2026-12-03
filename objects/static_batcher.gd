class_name StaticBatcher
extends RefCounted
## Draws many static sprites as one MultiMesh per texture, material and size.
##
## The renderer's CPU cost grows with the number of canvas items, not with what
## they draw: ten thousand trees, shadows and reflections were the whole frame
## budget as nodes. Each instance keeps the sprite's transform, so the shaders
## see the same MODEL_MATRIX, VERTEX and UV as before.

# Quad meshes by rect, shared between batches.
static var _meshes: Dictionary[Rect2, ArrayMesh] = {}

# [texture id, material id, rect, z] -> {texture, material, rect, z, entries}
var _groups: Dictionary = {}


## Adds a visible sprite; relative_to is the node the batch will be a child of.
func add(sprite: Sprite2D, relative_to: Node2D) -> bool:
	if sprite.texture == null or not sprite.is_visible_in_tree():
		return false
	var rect := sprite.get_rect()
	var sprite_material := SharedMaterialCache.get_applied(sprite)
	var material_id := sprite_material.get_instance_id() if sprite_material != null else 0
	var key := [sprite.texture.get_instance_id(), material_id, rect, sprite.z_index]
	if not _groups.has(key):
		_groups[key] = {
			"texture": sprite.texture,
			"material": sprite_material,
			"rect": rect,
			"z": sprite.z_index,
			"entries": [],
		}
	var transform := relative_to.global_transform.affine_inverse() * sprite.global_transform
	_groups[key].entries.append(transform)
	return true


## Adds one MultiMeshInstance2D per group to parent. margin grows the culling rect
## for shaders that draw outside the sprite (wind, shadows, reflections).
func build(parent: Node2D, margin: float) -> void:
	for group: Dictionary in _groups.values():
		var entries: Array = group.entries
		# Same order as Y-sorting, so overlapping instances draw as before.
		entries.sort_custom(
			func(a: Transform2D, b: Transform2D) -> bool: return a.origin.y < b.origin.y
		)
		var batch := MultiMeshInstance2D.new()
		batch.texture = group.texture
		batch.material = group.material
		batch.z_index = group.z
		batch.multimesh = _create_multimesh(group.rect, entries)
		parent.add_child(batch)
		var bounds := _get_bounds(group.rect, entries).grow(margin)
		RenderingServer.canvas_item_set_custom_rect(batch.get_canvas_item(), true, bounds)
	_groups.clear()


func _create_multimesh(rect: Rect2, transforms: Array) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.mesh = _get_quad(rect)
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform_2d(index, transforms[index])
	return multimesh


func _get_bounds(rect: Rect2, transforms: Array) -> Rect2:
	var bounds := (transforms[0] as Transform2D) * rect
	for transform: Transform2D in transforms:
		bounds = bounds.merge(transform * rect)
	return bounds


# Same corners and UVs as the Sprite2D it replaces.
static func _get_quad(rect: Rect2) -> ArrayMesh:
	if _meshes.has(rect):
		return _meshes[rect]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array(
		[
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y)
		]
	)
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(
		[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[rect] = mesh
	return mesh
