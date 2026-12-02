class_name ShoreField
extends RefCounted
## Distance-to-coast texture for the shoreline shaders (shore_field.gdshaderinc).
##
## Every world cell is split into TEXELS_PER_CELL x TEXELS_PER_CELL texels. Red
## stores the signed distance of the texel centre to the coast in pixels:
## 128 is the coast, +STEPS_PER_PIXEL per pixel into the water, minus onto land.
## The fine grid keeps the coast along the cell edges with rounded corners; the
## shaders interpolate it to a per-pixel distance.
## Green stores the ground of the nearest land texel as ground * GROUND_STEP, so
## the shore can match dirt, sand or grass on each side of narrow water.

## Extra cells around the map that still receive a distance.
const MARGIN := 2
const TEXELS_PER_CELL := 2
const COAST_VALUE := 128.0
const STEPS_PER_PIXEL := 4.0
const GROUND_STEP := 64
const DIAGONAL_STEP := 1.4142135623730951
const LAND := 0
const WATER := 1

var _texture := ImageTexture.new()


## is_water(cell) returns a bool, ground_at(cell) the terrain value (0 .. 3).
func rebuild(grid: TileMapLayer, is_water: Callable, ground_at: Callable) -> void:
	var rect := grid.get_used_rect().grow(MARGIN)
	var size := rect.size * TEXELS_PER_CELL
	var texel_size := float(grid.tile_set.tile_size.x) / TEXELS_PER_CELL
	var water := _rasterize_cells(
		rect, func(cell: Vector2i) -> int: return int(is_water.call(cell))
	)
	var ground := _rasterize_cells(
		rect, func(cell: Vector2i) -> int: return maxi(0, ground_at.call(cell)) * GROUND_STEP
	)
	# Also carries the ground of the nearest land texel into the water.
	var distance_to_land := _compute_distance_to(water, size, LAND, ground)
	var distance_to_water := _compute_distance_to(water, size, WATER, PackedByteArray())
	_texture.set_image(
		_encode_image(size, water, ground, distance_to_land, distance_to_water, texel_size)
	)
	_publish_globals(grid, rect, size, texel_size)


static func _rasterize_cells(rect: Rect2i, value_at: Callable) -> PackedByteArray:
	var row_length := rect.size.x * TEXELS_PER_CELL
	var texels := PackedByteArray()
	texels.resize(row_length * rect.size.y * TEXELS_PER_CELL)
	for cell_y in range(rect.size.y):
		for cell_x in range(rect.size.x):
			var value: int = value_at.call(rect.position + Vector2i(cell_x, cell_y))
			_fill_cell(texels, row_length, Vector2i(cell_x, cell_y) * TEXELS_PER_CELL, value)
	return texels


static func _encode_image(
	size: Vector2i,
	water: PackedByteArray,
	ground: PackedByteArray,
	distance_to_land: PackedFloat32Array,
	distance_to_water: PackedFloat32Array,
	texel_size: float
) -> Image:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in range(size.y):
		for x in range(size.x):
			var index := y * size.x + x
			# The coast lies halfway between a water and a land texel centre.
			var texels := (
				distance_to_land[index] - 0.5
				if water[index] == WATER
				else 0.5 - distance_to_water[index]
			)
			var encoded := clampi(
				roundi(COAST_VALUE + texels * texel_size * STEPS_PER_PIXEL), 0, 255
			)
			image.set_pixel(x, y, Color8(encoded, ground[index], 0, 255))
	return image


func _publish_globals(grid: TileMapLayer, rect: Rect2i, size: Vector2i, texel_size: float) -> void:
	# map_to_local returns the cell centre; the field starts at its top left corner.
	var origin := grid.to_global(
		grid.map_to_local(rect.position) - Vector2(grid.tile_set.tile_size) * 0.5
	)
	RenderingServer.global_shader_parameter_set("shore_field", _texture)
	RenderingServer.global_shader_parameter_set("shore_field_origin", origin)
	RenderingServer.global_shader_parameter_set("shore_field_size", Vector2(size))
	RenderingServer.global_shader_parameter_set("shore_texel_size", texel_size)


static func _fill_cell(
	texels: PackedByteArray, row_length: int, first_texel: Vector2i, value: int
) -> void:
	for y in range(TEXELS_PER_CELL):
		var start := (first_texel.y + y) * row_length + first_texel.x
		for x in range(TEXELS_PER_CELL):
			texels[start + x] = value


# Two-pass chamfer distance in texels to the nearest texel whose value equals
# target. Diagonal steps cost sqrt(2), so coasts stay round. A non-empty labels
# array takes over the label of that nearest texel.
static func _compute_distance_to(
	values: PackedByteArray, size: Vector2i, target: int, labels: PackedByteArray
) -> PackedFloat32Array:
	var far := float(size.x + size.y)
	var distance := PackedFloat32Array()
	distance.resize(values.size())
	for index in range(values.size()):
		distance[index] = 0.0 if values[index] == target else far
	_relax_forward(distance, labels, size)
	_relax_backward(distance, labels, size)
	return distance


static func _relax_forward(
	distance: PackedFloat32Array, labels: PackedByteArray, size: Vector2i
) -> void:
	for y in range(size.y):
		for x in range(size.x):
			var index := y * size.x + x
			if x > 0:
				_relax(distance, labels, index, index - 1, 1.0)
			if y > 0:
				_relax(distance, labels, index, index - size.x, 1.0)
				if x > 0:
					_relax(distance, labels, index, index - size.x - 1, DIAGONAL_STEP)
				if x < size.x - 1:
					_relax(distance, labels, index, index - size.x + 1, DIAGONAL_STEP)


static func _relax_backward(
	distance: PackedFloat32Array, labels: PackedByteArray, size: Vector2i
) -> void:
	for y in range(size.y - 1, -1, -1):
		for x in range(size.x - 1, -1, -1):
			var index := y * size.x + x
			if x < size.x - 1:
				_relax(distance, labels, index, index + 1, 1.0)
			if y < size.y - 1:
				_relax(distance, labels, index, index + size.x, 1.0)
				if x < size.x - 1:
					_relax(distance, labels, index, index + size.x + 1, DIAGONAL_STEP)
				if x > 0:
					_relax(distance, labels, index, index + size.x - 1, DIAGONAL_STEP)


static func _relax(
	distance: PackedFloat32Array, labels: PackedByteArray, index: int, neighbour: int, step: float
) -> void:
	var candidate := distance[neighbour] + step
	if candidate < distance[index]:
		distance[index] = candidate
		if not labels.is_empty():
			labels[index] = labels[neighbour]
