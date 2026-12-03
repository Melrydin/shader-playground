class_name DualGrid
extends Node2D
## Dual-grid terrain.
##
## The hidden WorldGrid stores one terrain type per world cell (painted in the
## editor). On start, every display layer gets one tile per display cell. A
## display cell sits between four world cells; which of its four corners are
## filled selects one of 16 atlas tiles (see MASK_TO_ATLAS).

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

const GROUP := &"dual_grids"
const WORLD_SOURCE_ID := 0
const WORLD_ATLAS_TO_TERRAIN := {
	Vector2i(0, 0): Terrain.GRASS,
	Vector2i(1, 0): Terrain.SAND,
	Vector2i(2, 0): Terrain.DIRT,
	Vector2i(0, 1): Terrain.WATER,
}
## The four display cells that touch a world cell.
const DISPLAY_OFFSETS: Array[Vector2i] = [
	Vector2i.ZERO, Vector2i.LEFT, Vector2i.UP, Vector2i(-1, -1)
]
## The four world cells at the corners of a display cell, in mask bit order:
## top left = 1, top right = 2, bottom left = 4, bottom right = 8.
const CORNER_OFFSETS: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]
const FULL_MASK := 15
const EDGE_OFFSETS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const DIAGONAL_OFFSETS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)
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

# Ground drawn below each water cell: the terrain of the nearest bank.
var _water_substrate: Dictionary[Vector2i, int] = {}
var _shore_field := ShoreField.new()
var _water_cells: Array[Vector2i] = []

@onready var world_grid: TileMapLayer = $GridContainer/WorldGrid
@onready var display_grass: TileMapLayer = $GridContainer/DisplayGras
@onready var display_sand: TileMapLayer = $GridContainer/DisplaySand
@onready var display_dirt: TileMapLayer = $GridContainer/DisplayDirt
@onready var display_water: TileMapLayer = $GridContainer/DisplayWater
@onready var display_water_bank: TileMapLayer = $GridContainer/DisplayWaterBank
@onready var display_riverbed: TileMapLayer = $GridContainer/DisplayRiverbed


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	rebuild_display()
	world_grid.hide()


static func find_in_tree(tree: SceneTree) -> DualGrid:
	return tree.get_first_node_in_group(GROUP) as DualGrid


func is_water_at(world_position: Vector2) -> bool:
	return is_water(world_grid.local_to_map(world_grid.to_local(world_position)))


## Painted area of the map in global coordinates.
func get_world_rect() -> Rect2:
	var used := world_grid.get_used_rect()
	var tile_size := Vector2(world_grid.tile_set.tile_size)
	var top_left := world_grid.to_global(Vector2(used.position) * tile_size)
	return Rect2(top_left, Vector2(used.size) * tile_size * world_grid.global_scale)


## A random water position, or Vector2.INF when the map has no water.
func pick_water_position(random: RandomNumberGenerator) -> Vector2:
	if _water_cells.is_empty():
		return Vector2.INF
	var cell: Vector2i = _water_cells[random.randi_range(0, _water_cells.size() - 1)]
	var tile_size := Vector2(world_grid.tile_set.tile_size)
	var offset := Vector2(random.randf(), random.randf()) * tile_size
	return world_grid.to_global(Vector2(cell) * tile_size + offset)


func rebuild_display() -> void:
	rebuild_water_substrate()
	_water_cells.assign(world_grid.get_used_cells().filter(is_water))
	_shore_field.rebuild(world_grid, is_water, get_ground)
	for layer: TileMapLayer in [
		display_dirt,
		display_sand,
		display_grass,
		display_water,
		display_water_bank,
		display_riverbed,
	]:
		layer.clear()

	var display_cells: Dictionary[Vector2i, bool] = {}
	for world_cell in world_grid.get_used_cells():
		for offset in DISPLAY_OFFSETS:
			display_cells[world_cell + offset] = true
	for display_cell in display_cells:
		update_display_cell(display_cell)
	get_tree().call_group(WaterReflection.GROUP, "update_water_visibility")


func get_terrain(cell: Vector2i) -> int:
	if world_grid.get_cell_source_id(cell) != WORLD_SOURCE_ID:
		return Terrain.EMPTY
	return WORLD_ATLAS_TO_TERRAIN.get(world_grid.get_cell_atlas_coords(cell), Terrain.EMPTY)


func is_water(cell: Vector2i) -> bool:
	return get_terrain(cell) == Terrain.WATER


## Land terrain of a cell; water cells return the terrain of their nearest bank.
func get_ground(cell: Vector2i) -> int:
	var terrain := get_terrain(cell)
	if terrain == Terrain.WATER:
		return _water_substrate.get(cell, Terrain.SAND)
	return terrain


## Whether a world cell counts as filled for a display layer. Layers stack:
## the dirt layer is filled by dirt, sand and grass, the sand layer by sand and
## grass. Water cells use the terrain of their nearest bank for the land layers.
func is_cell_filled(cell: Vector2i, layer_terrain: int) -> bool:
	if layer_terrain == Terrain.WATER:
		return is_water(cell)
	return get_ground(cell) >= layer_terrain


func is_beside_water(cell: Vector2i) -> bool:
	for y in range(-1, 2):
		for x in range(-1, 2):
			if is_water(cell + Vector2i(x, y)):
				return true
	return false


func get_corner_mask(display_cell: Vector2i, layer_terrain: int) -> int:
	var mask := 0
	for bit in range(CORNER_OFFSETS.size()):
		if is_cell_filled(display_cell + CORNER_OFFSETS[bit], layer_terrain):
			mask |= 1 << bit
	return mask


func update_display_cell(display_cell: Vector2i) -> void:
	_update_land_layers(display_cell)
	_update_layer_cell(display_cell, display_water, DisplaySource.WATER, Terrain.WATER)
	_update_layer_cell(display_cell, display_riverbed, DisplaySource.WATER, Terrain.WATER)
	# The wet bank shader computes its own irregular strip; the tile only marks the
	# area. It covers cells on the waterline and the land cells right beside them.
	var water_mask := get_corner_mask(display_cell, Terrain.WATER)
	var needs_bank := water_mask > 0 and water_mask < FULL_MASK
	if water_mask == 0:
		for offset in CORNER_OFFSETS:
			needs_bank = needs_bank or is_beside_water(display_cell + offset)
	if needs_bank:
		display_water_bank.set_cell(
			display_cell, DisplaySource.WATER_BANK, MASK_TO_ATLAS[FULL_MASK]
		)
	else:
		display_water_bank.erase_cell(display_cell)


## Gives every water cell the terrain of its nearest bank, so the land layers
## continue below the water without inventing a sand beach in a dirt lake.
func rebuild_water_substrate() -> void:
	_water_substrate.clear()
	var land_cells := _collect_land_cells()
	var frontier := _claim_water_beside_land(land_cells)
	_flood_fill_water(frontier)


# A stable terrain order makes ties in the flood fill deterministic.
func _collect_land_cells() -> Array[Vector2i]:
	var land_cells: Array[Vector2i] = []
	var cells := world_grid.get_used_cells()
	cells.sort()
	for terrain: int in [Terrain.DIRT, Terrain.SAND, Terrain.GRASS]:
		for cell in cells:
			if get_terrain(cell) == terrain:
				_water_substrate[cell] = terrain
				land_cells.append(cell)
	return land_cells


# A bank touching an edge wins before any diagonal corner contact.
func _claim_water_beside_land(land_cells: Array[Vector2i]) -> Array[Vector2i]:
	var frontier: Array[Vector2i] = []
	for offsets: Array[Vector2i] in [EDGE_OFFSETS, DIAGONAL_OFFSETS]:
		for cell in land_cells:
			for offset in offsets:
				_claim_water_cell(cell + offset, cell, frontier)
	return frontier


# Breadth-first: frontier grows while it is walked.
func _flood_fill_water(frontier: Array[Vector2i]) -> void:
	var index := 0
	while index < frontier.size():
		var cell := frontier[index]
		index += 1
		for y in range(-1, 2):
			for x in range(-1, 2):
				_claim_water_cell(cell + Vector2i(x, y), cell, frontier)


func _claim_water_cell(cell: Vector2i, from: Vector2i, frontier: Array[Vector2i]) -> void:
	if _water_substrate.has(cell) or not is_water(cell):
		return
	_water_substrate[cell] = _water_substrate[from]
	frontier.append(cell)


# A full tile is opaque, so the land layers below one are never seen at that cell
# and would only cost draw time: grass covers most of a map.
func _update_land_layers(display_cell: Vector2i) -> void:
	var layers: Array[TileMapLayer] = [display_grass, display_sand, display_dirt]
	var sources: Array[int] = [DisplaySource.GRASS, DisplaySource.SAND, DisplaySource.DIRT]
	var terrains: Array[int] = [Terrain.GRASS, Terrain.SAND, Terrain.DIRT]
	var covered := false
	for index in layers.size():
		if covered:
			layers[index].erase_cell(display_cell)
		else:
			_update_layer_cell(display_cell, layers[index], sources[index], terrains[index])
			covered = get_corner_mask(display_cell, terrains[index]) == FULL_MASK


func _update_layer_cell(
	display_cell: Vector2i, layer: TileMapLayer, source_id: int, layer_terrain: int
) -> void:
	var mask := get_corner_mask(display_cell, layer_terrain)
	if MASK_TO_ATLAS.has(mask):
		layer.set_cell(display_cell, source_id, MASK_TO_ATLAS[mask])
	else:
		layer.erase_cell(display_cell)
