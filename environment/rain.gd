class_name Rain
extends Node2D
## Falling raindrops over the visible area. Each drop has its own size, which
## sets its length, speed and brightness and the splash or ring it leaves. The
## rain comes in slow gusts, so it never falls evenly. The strength goes out as
## the global shader parameter global_rain_intensity for the reflections.

const GLOBAL_INTENSITY := &"global_rain_intensity"
const VIEW_MARGIN := 32.0
# Small drops are far more common than big ones.
const SIZE_EXPONENT := 2.2


class Drop:
	var position := Vector2.ZERO
	var direction := Vector2.DOWN
	var fall_left := 0.0
	var speed := 0.0
	# 0 = drizzle droplet, 1 = the biggest drop.
	var size := 0.0


## Copies its values onto this node when set; edit the fields below afterwards
## to fine-tune without changing the preset file.
@export var preset: RainPreset:
	set(value):
		preset = value
		apply_preset(value)
@export var raining: bool = true
@export_range(0.0, 1.0, 0.01) var intensity: float = 0.6
## Seconds to go from dry to full rain and back.
@export_range(0.1, 30.0, 0.1) var fade_seconds: float = 4.0
@export_range(0, 8000, 10) var maximum_drops: int = 700
## How much the gusts thin out the rain (0 = steady).
@export_range(0.0, 1.0, 0.01) var gust_strength: float = 0.45
@export_range(0.01, 2.0, 0.01) var gust_speed: float = 0.25

@export_group("Drops")
@export_range(50.0, 1500.0, 10.0) var fall_speed: float = 420.0
## Width in pixels for the smallest and the biggest drop: 1-2 are dots, from 3
## on the drop becomes a bun with a domed top and a flat bottom.
@export var drop_width := Vector2(1.0, 4.0)
## Length of the faint streak above each drop, and how visible it is (0 = none).
@export var drop_length := Vector2(2.0, 8.0)
@export_range(0.0, 1.0, 0.01) var trail_opacity: float = 0.2
## Sideways pixels per pixel of fall, and how much single drops stray from it.
@export_range(-1.0, 1.0, 0.01) var slant: float = 0.12
@export_range(0.0, 0.3, 0.01) var slant_spread: float = 0.04
@export var drop_color := Color(0.78, 0.85, 0.94, 0.6)
@export var splash_color := Color(0.82, 0.88, 0.95, 0.55)
@export var fall_distance_range := Vector2(60.0, 260.0)

@export_group("Rings")
## Ring radius in pixels for the smallest and the biggest drop.
@export var ring_radius := Vector2(1.0, 4.0)
@export var ring_seconds := Vector2(0.3, 0.75)

var _current_intensity := 0.0
var _published_intensity := -1.0
var _drops: Array[Drop] = []
# xy = position, z = seconds left, w = drop size.
var _splashes: Array[Vector4] = []
var _random := RandomNumberGenerator.new()
var _gust_noise := FastNoiseLite.new()
var _atlas := RaindropAtlas.new()
var _clock := 0.0


func _ready() -> void:
	_random.randomize()
	_gust_noise.seed = _random.randi()
	_gust_noise.frequency = 1.0


func apply_preset(rain_preset: RainPreset) -> void:
	if rain_preset == null:
		return
	maximum_drops = rain_preset.maximum_drops
	gust_strength = rain_preset.gust_strength
	fall_speed = rain_preset.fall_speed
	drop_length = rain_preset.drop_length
	drop_width = rain_preset.drop_width
	trail_opacity = rain_preset.trail_opacity
	drop_color = rain_preset.drop_color
	ring_radius = rain_preset.ring_radius
	ring_seconds = rain_preset.ring_seconds


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(GLOBAL_INTENSITY, 0.0)


func _process(delta: float) -> void:
	_clock += delta
	_update_intensity(delta)
	_spawn_drops()
	_update_drops(delta)
	_update_splashes(delta)
	queue_redraw()


func _draw() -> void:
	_atlas.update(drop_color, trail_opacity, slant)
	for drop in _drops:
		_draw_drop(drop)
	for splash in _splashes:
		_draw_splash(Vector2(splash.x, splash.y).round(), splash.w)


func _draw_drop(drop: Drop) -> void:
	var width := roundi(lerpf(drop_width.x, drop_width.y, drop.size))
	var trail := roundi(lerpf(drop_length.x, drop_length.y, drop.size))
	var corner := drop.position.round() - Vector2(RaindropAtlas.ANCHOR)
	var area := Rect2(corner, RaindropAtlas.CELL_SIZE)
	var shade := Color(1.0, 1.0, 1.0, lerpf(0.55, 1.0, drop.size))
	draw_texture_rect_region(_atlas.texture, area, _atlas.get_region(width, trail), shade)


# Small drops leave one pixel, big ones a pair that flies apart.
func _draw_splash(centre: Vector2, size: float) -> void:
	if size < 0.45:
		draw_rect(Rect2(centre, Vector2.ONE), splash_color)
		return
	var spread := 1.0 if size < 0.8 else 2.0
	draw_rect(Rect2(centre + Vector2(-spread, -1.0), Vector2.ONE), splash_color)
	draw_rect(Rect2(centre + Vector2(spread, -1.0), Vector2.ONE), splash_color)


func _update_intensity(delta: float) -> void:
	var target := intensity if raining else 0.0
	_current_intensity = move_toward(_current_intensity, target, delta / fade_seconds)
	var gust := (_gust_noise.get_noise_1d(_clock * gust_speed) + 1.0) * 0.5
	var gusty := _current_intensity * (1.0 - gust_strength * gust)
	# Rounded so the global only changes when the reflections would notice.
	var published := snappedf(gusty, 0.01)
	if published != _published_intensity:
		_published_intensity = published
		RenderingServer.global_shader_parameter_set(GLOBAL_INTENSITY, published)


func _spawn_drops() -> void:
	var wanted := roundi(maximum_drops * maxf(_published_intensity, 0.0))
	var missing := wanted - _drops.size()
	if missing <= 0:
		return
	# Fast drops live only a few frames, so most of the gap must refill at once;
	# the random share keeps them from arriving in step.
	for _index in ceili(missing * _random.randf_range(0.4, 1.0)):
		_drops.append(_create_drop())


func _update_drops(delta: float) -> void:
	for index in range(_drops.size() - 1, -1, -1):
		var drop := _drops[index]
		var step := drop.speed * delta
		drop.position += drop.direction * step
		drop.fall_left -= step
		if drop.fall_left <= 0.0:
			_land(drop)
			_drops.remove_at(index)


func _update_splashes(delta: float) -> void:
	for index in range(_splashes.size() - 1, -1, -1):
		var splash := _splashes[index]
		splash.z -= delta
		if splash.z <= 0.0:
			_splashes.remove_at(index)
		else:
			_splashes[index] = splash


func _land(drop: Drop) -> void:
	var world_position := to_global(drop.position)
	var dual_grid := DualGrid.find_in_tree(get_tree())
	var ripples := WaterRipples.find_in_tree(get_tree())
	if dual_grid != null and ripples != null and dual_grid.is_water_at(world_position):
		var radius := lerpf(ring_radius.x, ring_radius.y, drop.size) * _random.randf_range(0.8, 1.2)
		var seconds := (
			lerpf(ring_seconds.x, ring_seconds.y, drop.size) * _random.randf_range(0.8, 1.2)
		)
		ripples.spawn(world_position, radius, seconds, false)
		return
	var seconds_left := lerpf(0.05, 0.16, drop.size)
	_splashes.append(Vector4(drop.position.x, drop.position.y, seconds_left, drop.size))


func _create_drop() -> Drop:
	var drop := Drop.new()
	drop.size = pow(_random.randf(), SIZE_EXPONENT)
	var drift := slant + _random.randf_range(-slant_spread, slant_spread)
	drop.direction = Vector2(drift, 1.0).normalized()
	drop.speed = fall_speed * lerpf(0.7, 1.15, drop.size) * _random.randf_range(0.9, 1.1)
	drop.fall_left = _random.randf_range(fall_distance_range.x, fall_distance_range.y)
	var view := _get_visible_rect().grow(VIEW_MARGIN)
	var landing := view.position + Vector2(_random.randf(), _random.randf()) * view.size
	drop.position = landing - drop.direction * drop.fall_left
	return drop


func _get_visible_rect() -> Rect2:
	return get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
