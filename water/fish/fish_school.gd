class_name FishSchool
extends Node2D
## Puts fish_count fish at random water spots once the terrain is built.

@export_range(0, 200, 1) var fish_count: int = 6
## 0 picks a new layout on every start.
@export var random_seed: int = 0
## One fish variant per row, facing right: the first cell swims, all cells of
## the row play over a jump. Empty draws the pixel silhouette.
@export var fish_sheet: Texture2D
@export var frame_size := Vector2i(24, 24)

var _random := RandomNumberGenerator.new()
var _variants: Array[Array] = []


func _ready() -> void:
	if random_seed != 0:
		_random.seed = random_seed
	else:
		_random.randomize()
	_variants = _cut_variants()
	# The terrain is built in DualGrid._ready(), which may run after this one.
	_spawn_fish.call_deferred()


func _spawn_fish() -> void:
	var dual_grid := DualGrid.find_in_tree(get_tree())
	if dual_grid == null:
		return
	for _index in fish_count:
		var spot := dual_grid.pick_water_position(_random)
		if spot == Vector2.INF:
			return
		var fish := Fish.new()
		fish.random.seed = _random.randi()
		if not _variants.is_empty():
			fish.frames.assign(_variants[_random.randi_range(0, _variants.size() - 1)])
		fish.position = to_local(spot)
		add_child(fish)


# Rows whose first cell is empty are left out, so the sheet can have gaps.
func _cut_variants() -> Array[Array]:
	var variants: Array[Array] = []
	if fish_sheet == null or frame_size.x <= 0 or frame_size.y <= 0:
		return variants
	var image := fish_sheet.get_image()
	var columns := fish_sheet.get_width() / frame_size.x
	for row in fish_sheet.get_height() / frame_size.y:
		if _is_cell_empty(image, Vector2i(0, row)):
			continue
		var row_frames: Array[Texture2D] = []
		for column in columns:
			if not _is_cell_empty(image, Vector2i(column, row)):
				row_frames.append(_cut_frame(Vector2i(column, row)))
		variants.append(row_frames)
	return variants


func _cut_frame(cell: Vector2i) -> AtlasTexture:
	var frame := AtlasTexture.new()
	frame.atlas = fish_sheet
	frame.region = Rect2(cell * frame_size, frame_size)
	return frame


func _is_cell_empty(image: Image, cell: Vector2i) -> bool:
	return image.get_region(Rect2i(cell * frame_size, frame_size)).is_invisible()
