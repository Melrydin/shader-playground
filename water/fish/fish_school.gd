class_name FishSchool
extends Node2D
## Puts fish_count fish at random water spots once the terrain is built.

@export_range(0, 200, 1) var fish_count: int = 6
## 0 picks a new layout on every start.
@export var random_seed: int = 0
## Each fish picks one of these sprites; an empty list draws the pixel silhouette.
@export var fish_textures: Array[Texture2D] = []

var _random := RandomNumberGenerator.new()


func _ready() -> void:
	if random_seed != 0:
		_random.seed = random_seed
	else:
		_random.randomize()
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
		if not fish_textures.is_empty():
			fish.texture = fish_textures[_random.randi_range(0, fish_textures.size() - 1)]
		fish.position = to_local(spot)
		add_child(fish)
