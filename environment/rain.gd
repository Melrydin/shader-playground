class_name Rain
extends Node2D
## Falling raindrops over the visible area. The strength goes out as the global
## shader parameter global_rain_intensity: the water draws one ring per drop
## cell from it and the reflections ripple harder.

const GLOBAL_INTENSITY := &"global_rain_intensity"
const SPLASH_SECONDS := 0.12
const VIEW_MARGIN := 32.0

@export var raining: bool = true
@export_range(0.0, 1.0, 0.01) var intensity: float = 0.6
## Seconds to go from dry to full rain and back.
@export_range(0.1, 30.0, 0.1) var fade_seconds: float = 4.0
@export_range(0, 3000, 10) var maximum_drops: int = 700

@export_group("Drops")
@export_range(50.0, 1500.0, 10.0) var fall_speed: float = 420.0
@export_range(1.0, 24.0, 1.0) var drop_length: float = 6.0
## Sideways pixels per pixel of fall.
@export_range(-1.0, 1.0, 0.01) var slant: float = 0.12
@export var drop_color := Color(0.78, 0.85, 0.94, 0.55)
@export var splash_color := Color(0.82, 0.88, 0.95, 0.5)
@export var fall_distance_range := Vector2(60.0, 260.0)

var _current_intensity := -1.0
# xy = position, z = fall distance left.
var _drops: Array[Vector3] = []
# xy = position, z = seconds left.
var _splashes: Array[Vector3] = []
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	_random.randomize()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(GLOBAL_INTENSITY, 0.0)


func _process(delta: float) -> void:
	_update_intensity(delta)
	_update_drops(delta)
	_update_splashes(delta)
	queue_redraw()


func _draw() -> void:
	var streak := _get_fall_direction() * drop_length
	for drop in _drops:
		var head := Vector2(drop.x, drop.y).round()
		draw_line(head - streak, head, drop_color)
	for splash in _splashes:
		var centre := Vector2(splash.x, splash.y).round()
		draw_rect(Rect2(centre + Vector2(-2.0, -1.0), Vector2.ONE), splash_color)
		draw_rect(Rect2(centre + Vector2(1.0, -1.0), Vector2.ONE), splash_color)


func _update_intensity(delta: float) -> void:
	var target := intensity if raining else 0.0
	var next := move_toward(maxf(_current_intensity, 0.0), target, delta / fade_seconds)
	if next != _current_intensity:
		_current_intensity = next
		RenderingServer.global_shader_parameter_set(GLOBAL_INTENSITY, next)


func _update_drops(delta: float) -> void:
	var wanted := roundi(maximum_drops * _current_intensity)
	# A few per frame, so the rain does not start as one flat sheet.
	for _index in mini(wanted - _drops.size(), maxi(wanted / 20, 1)):
		_drops.append(_create_drop())
	var step := fall_speed * delta
	var direction := _get_fall_direction()
	for index in range(_drops.size() - 1, -1, -1):
		var drop := _drops[index]
		var moved := Vector2(drop.x, drop.y) + direction * step
		if drop.z <= step:
			_land(moved)
			_drops.remove_at(index)
		else:
			_drops[index] = Vector3(moved.x, moved.y, drop.z - step)


func _update_splashes(delta: float) -> void:
	for index in range(_splashes.size() - 1, -1, -1):
		var splash := _splashes[index]
		if splash.z <= delta:
			_splashes.remove_at(index)
		else:
			_splashes[index] = Vector3(splash.x, splash.y, splash.z - delta)


# The water draws its own rings, so only land gets a splash.
func _land(position_on_ground: Vector2) -> void:
	var dual_grid := DualGrid.find_in_tree(get_tree())
	if dual_grid != null and dual_grid.is_water_at(to_global(position_on_ground)):
		return
	_splashes.append(Vector3(position_on_ground.x, position_on_ground.y, SPLASH_SECONDS))


func _create_drop() -> Vector3:
	var view := _get_visible_rect().grow(VIEW_MARGIN)
	var landing := view.position + Vector2(_random.randf(), _random.randf()) * view.size
	var distance := _random.randf_range(fall_distance_range.x, fall_distance_range.y)
	var start := landing - _get_fall_direction() * distance
	return Vector3(start.x, start.y, distance)


func _get_fall_direction() -> Vector2:
	return Vector2(slant, 1.0).normalized()


func _get_visible_rect() -> Rect2:
	var to_canvas := (get_global_transform_with_canvas()).affine_inverse()
	return to_canvas * get_viewport_rect()
