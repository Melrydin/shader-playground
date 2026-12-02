class_name ShoreField
extends RefCounted
## Distance-to-coast texture for the shoreline shaders (shore_field.gdshaderinc).
##
## One texel per world cell. Red stores the signed distance of the cell centre to
## the coast: 128 is the coast, every cell into the water adds 32, every cell
## onto land subtracts 32. The shaders interpolate it to a per-pixel distance.

## Extra cells around the map that still receive a distance.
const MARGIN := 4
const COAST_VALUE := 128.0
const STEPS_PER_CELL := 32.0

var _texture := ImageTexture.new()


## Rebuilds the texture from the given water cells and publishes it as global
## shader parameters. is_water is called with a world cell and returns a bool.
func rebuild(grid: TileMapLayer, is_water: Callable) -> void:
	var rect := grid.get_used_rect().grow(MARGIN)
	var size := rect.size
	var water := PackedByteArray()
	water.resize(size.x * size.y)
	for y in range(size.y):
		for x in range(size.x):
			water[y * size.x + x] = int(is_water.call(rect.position + Vector2i(x, y)))

	var to_land := _distance_to(water, size, 0)
	var to_water := _distance_to(water, size, 1)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in range(size.y):
		for x in range(size.x):
			var index := y * size.x + x
			# The coast lies halfway between a water and a land cell centre.
			var distance := to_land[index] - 0.5 if water[index] == 1 else 0.5 - to_water[index]
			var encoded := clampi(roundi(COAST_VALUE + distance * STEPS_PER_CELL), 0, 255)
			image.set_pixel(x, y, Color8(encoded, 0, 0, 255))
	_texture.set_image(image)

	var origin := grid.to_global(grid.map_to_local(rect.position))
	RenderingServer.global_shader_parameter_set("shore_field", _texture)
	RenderingServer.global_shader_parameter_set("shore_field_origin", origin)
	RenderingServer.global_shader_parameter_set("shore_field_size", Vector2(size))
	RenderingServer.global_shader_parameter_set("shore_cell_size", float(grid.tile_set.tile_size.x))


# Two-pass chamfer distance in cells from every cell to the nearest cell whose
# value equals target. Diagonal steps cost sqrt(2), so coasts stay round.
static func _distance_to(
	values: PackedByteArray, size: Vector2i, target: int
) -> PackedFloat32Array:
	var far := float(size.x + size.y)
	var diagonal := sqrt(2.0)
	var distance := PackedFloat32Array()
	distance.resize(values.size())
	for index in range(values.size()):
		distance[index] = 0.0 if values[index] == target else far

	# Forward pass: neighbours left and above.
	for y in range(size.y):
		for x in range(size.x):
			var index := y * size.x + x
			var best := distance[index]
			if x > 0:
				best = minf(best, distance[index - 1] + 1.0)
			if y > 0:
				best = minf(best, distance[index - size.x] + 1.0)
				if x > 0:
					best = minf(best, distance[index - size.x - 1] + diagonal)
				if x < size.x - 1:
					best = minf(best, distance[index - size.x + 1] + diagonal)
			distance[index] = best

	# Backward pass: neighbours right and below.
	for y in range(size.y - 1, -1, -1):
		for x in range(size.x - 1, -1, -1):
			var index := y * size.x + x
			var best := distance[index]
			if x < size.x - 1:
				best = minf(best, distance[index + 1] + 1.0)
			if y < size.y - 1:
				best = minf(best, distance[index + size.x] + 1.0)
				if x < size.x - 1:
					best = minf(best, distance[index + size.x + 1] + diagonal)
				if x > 0:
					best = minf(best, distance[index + size.x - 1] + diagonal)
			distance[index] = best
	return distance
