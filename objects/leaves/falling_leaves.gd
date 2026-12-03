class_name FallingLeaves
extends Node2D
## Leaves that come loose from visible trees, flutter down with the wind and
## land around the tree. On water they make a ring and drift for a while; on
## land they lie still and fade.
##
## Falling leaves draw above the trees; landed ones draw on a child canvas item
## below the objects.

const TREE_ATTEMPTS := 16
const VIEW_MARGIN := 64.0
# Pixels per second a leaf drifts at full wind strength.
const WIND_PUSH := 90.0
# Below the objects (ObjectContainer z 10), above water, rings and shadows.
const LANDED_Z_INDEX := 6


class Leaf:
	var ground := Vector2.ZERO
	var height := 0.0
	var phase := 0.0
	var color := Color.WHITE
	# Seconds since landing; negative while falling.
	var landed_age := -1.0
	var on_water := false


@export_range(0.0, 30.0, 0.1) var leaves_per_second: float = 1.5
@export_range(1, 1000, 1) var maximum_leaves: int = 150
@export var fall_speed := Vector2(14.0, 24.0)
@export_range(0.0, 16.0, 0.5) var sway_amplitude: float = 5.0
## How far below the foot pixel leaves may land, in pixels (negative: above).
@export var landing_spread := Vector2(-8.0, 28.0)
@export_range(0.5, 30.0, 0.5) var ground_fade_seconds: float = 3.0
@export_range(0.5, 30.0, 0.5) var water_fade_seconds: float = 7.0
@export var colors: Array[Color] = [
	Color(0.36, 0.55, 0.2),
	Color(0.55, 0.62, 0.22),
	Color(0.78, 0.6, 0.2),
	Color(0.72, 0.38, 0.16),
]

var _leaves: Array[Leaf] = []
var _trees: Array[ProjectedShadow] = []
var _spawn_debt := 0.0
var _clock := 0.0
var _random := RandomNumberGenerator.new()
var _landed_layer := Node2D.new()


func _ready() -> void:
	_random.randomize()
	_landed_layer.z_as_relative = false
	_landed_layer.z_index = LANDED_Z_INDEX
	_landed_layer.draw.connect(_draw_landed)
	add_child(_landed_layer)


func _process(delta: float) -> void:
	_clock += delta
	_spawn_due_leaves(delta)
	var drift := _get_wind_drift()
	for index in range(_leaves.size() - 1, -1, -1):
		if not _update_leaf(_leaves[index], drift, delta):
			_leaves.remove_at(index)
	queue_redraw()
	_landed_layer.queue_redraw()


func _draw() -> void:
	for leaf in _leaves:
		if leaf.landed_age < 0.0:
			_draw_leaf(self, leaf, leaf.ground - Vector2(0.0, leaf.height), leaf.color)


func _draw_landed() -> void:
	for leaf in _leaves:
		if leaf.landed_age >= 0.0:
			var fade := 1.0 - leaf.landed_age / _get_fade_seconds(leaf)
			var color := Color(leaf.color, leaf.color.a * ceilf(fade * 3.0) / 3.0)
			_draw_leaf(_landed_layer, leaf, leaf.ground, color)


# Two pixels that flip between flat and tilted, like a leaf turning in the air.
func _draw_leaf(canvas: CanvasItem, leaf: Leaf, at: Vector2, color: Color) -> void:
	var pixel := at.round()
	var tilted := leaf.landed_age < 0.0 and fmod(_clock * 3.0 + leaf.phase, 1.0) < 0.5
	canvas.draw_rect(Rect2(pixel, Vector2.ONE), color)
	var second := pixel + (Vector2(1.0, 1.0) if tilted else Vector2(1.0, 0.0))
	canvas.draw_rect(Rect2(second, Vector2.ONE), color.darkened(0.15))


func _spawn_due_leaves(delta: float) -> void:
	_spawn_debt = minf(_spawn_debt + delta * leaves_per_second, 4.0)
	while _spawn_debt >= 1.0:
		_spawn_debt -= 1.0
		if _leaves.size() < maximum_leaves:
			_spawn_leaf()


func _spawn_leaf() -> void:
	var shadow := _pick_visible_tree()
	if shadow == null:
		return
	var crown := _get_crown_rect(shadow)
	var start := crown.position + Vector2(_random.randf(), _random.randf()) * crown.size
	var foot := to_local(shadow.global_position)
	var leaf := Leaf.new()
	leaf.ground = Vector2(start.x, foot.y + _random.randf_range(landing_spread.x, landing_spread.y))
	leaf.height = maxf(leaf.ground.y - start.y, 0.0)
	leaf.phase = _random.randf()
	leaf.color = (
		colors[_random.randi_range(0, colors.size() - 1)] if not colors.is_empty() else Color.WHITE
	)
	_leaves.append(leaf)


# Returns false once the leaf has faded out.
func _update_leaf(leaf: Leaf, drift: Vector2, delta: float) -> bool:
	if leaf.landed_age >= 0.0:
		leaf.landed_age += delta
		if leaf.on_water:
			leaf.ground += drift * 0.15 * delta
		return leaf.landed_age < _get_fade_seconds(leaf)
	var speed := lerpf(fall_speed.x, fall_speed.y, leaf.phase)
	leaf.height -= speed * delta
	var sway := cos(_clock * 2.4 + leaf.phase * TAU) * sway_amplitude * 2.4
	leaf.ground += (drift + Vector2(sway, 0.0)) * delta
	if leaf.height <= 0.0:
		_land(leaf)
	return true


func _land(leaf: Leaf) -> void:
	leaf.height = 0.0
	leaf.landed_age = 0.0
	var dual_grid := DualGrid.find_in_tree(get_tree())
	leaf.on_water = dual_grid != null and dual_grid.is_water_at(to_global(leaf.ground))
	if leaf.on_water:
		WaterRipples.spawn_at(get_tree(), to_global(leaf.ground), 0.4)


func _get_fade_seconds(leaf: Leaf) -> float:
	return water_fade_seconds if leaf.on_water else ground_fade_seconds


# A few random tries instead of a scan, so ten thousand trees cost the same.
func _pick_visible_tree() -> ProjectedShadow:
	if _trees.is_empty():
		_trees.assign(get_tree().get_nodes_in_group(ProjectedShadow.GROUP))
	var view := _get_visible_rect().grow(VIEW_MARGIN)
	for _attempt in TREE_ATTEMPTS:
		if _trees.is_empty():
			return null
		var index := _random.randi_range(0, _trees.size() - 1)
		var shadow := _trees[index]
		if not is_instance_valid(shadow):
			_trees.remove_at(index)
		elif view.has_point(to_local(shadow.global_position)):
			return shadow
	return null


# Upper part of the sprite, where the foliage is.
func _get_crown_rect(shadow: ProjectedShadow) -> Rect2:
	var sprite := shadow.get_node_or_null(shadow.source_sprite_path) as Sprite2D
	if sprite == null:
		return Rect2(to_local(shadow.global_position), Vector2.ONE)
	var rect := sprite.get_rect()
	var crown := Rect2(
		rect.position + rect.size * Vector2(0.15, 0.1), rect.size * Vector2(0.7, 0.5)
	)
	var top_left := to_local(sprite.to_global(crown.position))
	return Rect2(top_left, crown.size * sprite.global_scale)


func _get_wind_drift() -> Vector2:
	var wind := (
		get_tree().get_first_node_in_group(WindController.CONTROLLER_GROUP) as WindController
	)
	if wind == null or not wind.wind_enabled:
		return Vector2.ZERO
	return (
		wind.get_direction_vector()
		* wind.wind_strength
		/ WindController.MAXIMUM_STRENGTH
		* WIND_PUSH
	)


func _get_visible_rect() -> Rect2:
	return get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
