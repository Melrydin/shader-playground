extends Node2D

enum Terrain {
	EMPTY = -1,
	DIRT = 0,
	SAND = 1,
	GRASS = 2,
	WATER = 3,
}

enum DisplaySource {
	GRASS = 0,
	DIRT = 1,
	SAND = 2,
	WATER = 3,
	WATER_BANK = 4,
}

const WORLD_SOURCE_ID := 0
# Cells around the map that still receive a shore distance.
const SHORE_FIELD_RANGE := 4
const DISPLAY_OFFSETS: Array[Vector2i] = [
	Vector2i.ZERO, Vector2i.LEFT, Vector2i.UP, Vector2i(-1, -1)
]

const MASK_TO_ATLAS := {
	1: Vector2i(3, 3),
	2: Vector2i(0, 2),
	3: Vector2i(1, 2),
	4: Vector2i(0, 0),
	5: Vector2i(3, 2),
	6: Vector2i(2, 3),
	7: Vector2i(3, 1),
	8: Vector2i(1, 3),
	9: Vector2i(0, 1),
	10: Vector2i(1, 0),
	11: Vector2i(2, 2),
	12: Vector2i(3, 0),
	13: Vector2i(2, 0),
	14: Vector2i(1, 1),
	15: Vector2i(2, 1),
}

var _water_substrate: Dictionary[Vector2i, int] = {}
var _shore_field := ImageTexture.new()

@onready var world_grid: TileMapLayer = $GridContainer/WorldGrid
@onready var display_grass: TileMapLayer = $GridContainer/DisplayGras
@onready var display_sand: TileMapLayer = $GridContainer/DisplaySand
@onready var display_dirt: TileMapLayer = $GridContainer/DisplayDirt
@onready var display_water: TileMapLayer = $GridContainer/DisplayWater
@onready var display_water_bank: TileMapLayer = $GridContainer/DisplayWaterBank
@onready var display_riverbed: TileMapLayer = $GridContainer/DisplayRiverbed


func get_terrain(cell: Vector2i) -> int:
	if world_grid.get_cell_source_id(cell) != WORLD_SOURCE_ID:
		return Terrain.EMPTY

	var atlas_coords := world_grid.get_cell_atlas_coords(cell)

	match atlas_coords:
		Vector2i(0, 0):
			return Terrain.GRASS
		Vector2i(1, 0):
			return Terrain.SAND
		Vector2i(2, 0):
			return Terrain.DIRT
		Vector2i(0, 1):
			return Terrain.WATER
		_:
			return Terrain.EMPTY


func is_cell_filled(cell: Vector2i, minimum_terrain: int) -> bool:
	var terrain := get_terrain(cell)
	if minimum_terrain == Terrain.WATER:
		return terrain == Terrain.WATER
	if terrain == Terrain.WATER:
		terrain = _water_substrate.get(cell, Terrain.SAND)
	return terrain >= minimum_terrain


func rebuild_water_substrate() -> void:
	_water_substrate.clear()
	var land_cells: Array[Vector2i] = []
	var cells := world_grid.get_used_cells()
	cells.sort()
	# A multi-source flood gives each water corner the nearest bank's terrain.
	# Stable terrain order makes ties deterministic and avoids inventing sand.
	for terrain in [Terrain.DIRT, Terrain.SAND, Terrain.GRASS]:
		for cell in cells:
			if get_terrain(cell) == terrain:
				_water_substrate[cell] = terrain
				land_cells.append(cell)
	var frontier: Array[Vector2i] = []
	# A bank touching an edge wins before any diagonal corner contact.
	for offsets in [
		[Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN],
		[Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)],
	]:
		for cell in land_cells:
			for offset in offsets:
				var neighbor: Vector2i = cell + offset
				if _water_substrate.has(neighbor) or get_terrain(neighbor) != Terrain.WATER:
					continue
				_water_substrate[neighbor] = _water_substrate[cell]
				frontier.append(neighbor)
	var index := 0
	while index < frontier.size():
		var cell := frontier[index]
		index += 1
		for y in range(-1, 2):
			for x in range(-1, 2):
				var neighbor := cell + Vector2i(x, y)
				if _water_substrate.has(neighbor) or get_terrain(neighbor) != Terrain.WATER:
					continue
				_water_substrate[neighbor] = _water_substrate[cell]
				frontier.append(neighbor)


# Writes one texel per world cell for the shared shoreline shaders:
# R = signed distance to the coast (128 = coast, +32 per cell into the water).
func rebuild_shore_field() -> void:
	var rect := world_grid.get_used_rect().grow(SHORE_FIELD_RANGE)
	var size := rect.size
	var water := PackedByteArray()
	water.resize(size.x * size.y)
	for y in range(size.y):
		for x in range(size.x):
			water[y * size.x + x] = int(
				get_terrain(rect.position + Vector2i(x, y)) == Terrain.WATER
			)
	var to_land := _chamfer_distance(water, size, 0)
	var to_water := _chamfer_distance(water, size, 1)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in range(size.y):
		for x in range(size.x):
			var index := y * size.x + x
			var is_water := water[index] == 1
			var distance := to_land[index] - 0.5 if is_water else 0.5 - to_water[index]
			var encoded := clampi(roundi(128.0 + distance * 32.0), 0, 255)
			image.set_pixel(x, y, Color8(encoded, 0, 0, 255))
	_shore_field.set_image(image)
	var origin := world_grid.to_global(world_grid.map_to_local(rect.position))
	RenderingServer.global_shader_parameter_set("shore_field", _shore_field)
	RenderingServer.global_shader_parameter_set("shore_field_origin", origin)
	RenderingServer.global_shader_parameter_set("shore_field_size", Vector2(size))
	RenderingServer.global_shader_parameter_set(
		"shore_cell_size", float(world_grid.tile_set.tile_size.x)
	)


# Two-pass chamfer distance (in cells) from every cell to the nearest cell
# whose value equals target.
func _chamfer_distance(values: PackedByteArray, size: Vector2i, target: int) -> PackedFloat32Array:
	var far := float(size.x + size.y)
	var distance := PackedFloat32Array()
	distance.resize(size.x * size.y)
	for index in range(values.size()):
		distance[index] = 0.0 if values[index] == target else far
	var diagonal := sqrt(2.0)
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


func is_beside_water(cell: Vector2i) -> bool:
	for y in range(-1, 2):
		for x in range(-1, 2):
			if get_terrain(cell + Vector2i(x, y)) == Terrain.WATER:
				return true
	return false


func get_world_corners(display_cell: Vector2i, minimum_terrain: int) -> Array[bool]:
	var top_left := is_cell_filled(display_cell, minimum_terrain)
	var top_right := is_cell_filled(display_cell + Vector2i(1, 0), minimum_terrain)
	var bottom_left := is_cell_filled(display_cell + Vector2i(0, 1), minimum_terrain)
	var bottom_right := is_cell_filled(display_cell + Vector2i(1, 1), minimum_terrain)

	return [top_left, top_right, bottom_left, bottom_right]


func get_corner_mask(display_cell: Vector2i, minimum_terrain: int) -> int:
	var corners := get_world_corners(display_cell, minimum_terrain)
	var mask := 0

	if corners[0]:
		mask += 1
	if corners[1]:
		mask += 2
	if corners[2]:
		mask += 4
	if corners[3]:
		mask += 8

	return mask


func update_terrain_cell(
	display_cell: Vector2i, layer: TileMapLayer, source_id: int, minimum_terrain: int
) -> void:
	var mask := get_corner_mask(display_cell, minimum_terrain)

	if MASK_TO_ATLAS.has(mask):
		var atlas_coords: Vector2i = MASK_TO_ATLAS[mask]
		layer.set_cell(display_cell, source_id, atlas_coords)
	else:
		layer.erase_cell(display_cell)


func update_display_cell(display_cell: Vector2i) -> void:
	update_terrain_cell(display_cell, display_dirt, DisplaySource.DIRT, Terrain.DIRT)
	update_terrain_cell(display_cell, display_sand, DisplaySource.SAND, Terrain.SAND)
	update_terrain_cell(display_cell, display_grass, DisplaySource.GRASS, Terrain.GRASS)
	update_terrain_cell(display_cell, display_water, DisplaySource.WATER, Terrain.WATER)
	update_terrain_cell(display_cell, display_riverbed, DisplaySource.WATER, Terrain.WATER)
	# The beach shader draws its own irregular strip; the tile only provides the
	# area. It covers partial water cells and the land cells right beside them.
	var water_mask := get_corner_mask(display_cell, Terrain.WATER)
	var needs_bank := water_mask > 0 and water_mask < 15
	if water_mask == 0:
		for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
			needs_bank = needs_bank or is_beside_water(display_cell + offset)
	if needs_bank:
		display_water_bank.set_cell(display_cell, DisplaySource.WATER_BANK, MASK_TO_ATLAS[15])
	else:
		display_water_bank.erase_cell(display_cell)


func rebuild_display() -> void:
	rebuild_water_substrate()
	rebuild_shore_field()
	display_dirt.clear()
	display_sand.clear()
	display_grass.clear()
	display_water.clear()
	display_water_bank.clear()
	display_riverbed.clear()

	var display_cells: Dictionary[Vector2i, bool] = {}
	for world_cell in world_grid.get_used_cells():
		for offset in DISPLAY_OFFSETS:
			display_cells[world_cell + offset] = true

	for display_cell in display_cells:
		update_display_cell(display_cell)


func _ready() -> void:
	rebuild_display()
	world_grid.hide()
