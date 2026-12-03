class_name Rain
extends Node2D
## Raindrops over the visible area, drawn entirely on the GPU: one MultiMesh
## instance per drop, its size, fall, landing spot and timing worked out in
## rain_drop.gdshaderinc. A second MultiMesh with the same instances draws the
## ring on water or splash on land where each drop lands. This node only feeds
## the shaders the view, the drop count and the look, so ten thousand drops cost
## no more CPU time than ten.
##
## The rain comes in slow gusts, so it never falls evenly. The strength goes out
## as the global shader parameter global_rain_intensity for the reflections.

const GLOBAL_INTENSITY := &"global_rain_intensity"
const DROPS_SHADER := preload("res://environment/rain_drops.gdshader")
const IMPACTS_SHADER := preload("res://environment/rain_impacts.gdshader")
const VIEW_MARGIN := 32.0
const CELL_SIZE := 96.0
# Rings and splashes lie on the ground: above water and reflections, below objects.
const IMPACT_Z_INDEX := 5
# Allocated once at start (2 MB per batch), so a growing shower never stalls a
# frame; heavy rain needs about 27 000.
const MAXIMUM_INSTANCES := 65536
const CULL_EXTENT := 1.0e6
# Must match RAIN_SIZE_EXPONENT, RAIN_PERIOD_SLACK and RAIN_SPEED_RANGE in
# rain_drop.gdshaderinc. Small drops are far more common than big ones.
const SIZE_EXPONENT := 2.2
const PERIOD_SLACK := 0.5
const SPEED_RANGE := Vector2(0.7, 1.15)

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
var _random := RandomNumberGenerator.new()
var _gust_noise := FastNoiseLite.new()
var _atlas := RaindropAtlas.new()
var _clock := 0.0
var _drop_batch: MultiMeshInstance2D
var _impact_batch: MultiMeshInstance2D


func _ready() -> void:
	_random.randomize()
	_gust_noise.seed = _random.randi()
	_gust_noise.frequency = 1.0
	_drop_batch = _create_batch(DROPS_SHADER)
	_impact_batch = _create_batch(IMPACTS_SHADER)
	_impact_batch.z_as_relative = false
	_impact_batch.z_index = IMPACT_Z_INDEX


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


## Drop instances drawn this frame (a share of them is in the air).
func get_drop_instance_count() -> int:
	return _drop_batch.multimesh.visible_instance_count if _drop_batch != null else 0


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(GLOBAL_INTENSITY, 0.0)


func _process(delta: float) -> void:
	_clock += delta
	_update_intensity(delta)
	_atlas.update(drop_color, trail_opacity, slant)
	_drop_batch.texture = _atlas.texture
	var count := _get_instance_count()
	for batch: MultiMeshInstance2D in [_drop_batch, _impact_batch]:
		_set_instance_count(batch.multimesh, count)
		_push_parameters(batch.material as ShaderMaterial)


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


func _create_batch(shader: Shader) -> MultiMeshInstance2D:
	var batch := MultiMeshInstance2D.new()
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	batch.material = shader_material
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_2D
	batch.multimesh.mesh = StaticBatcher.get_quad(Rect2(0.0, 0.0, 1.0, 1.0))
	batch.multimesh.instance_count = MAXIMUM_INSTANCES
	# New instances start as zero matrices; the shaders need identities.
	batch.multimesh.buffer = _create_identity_buffer(MAXIMUM_INSTANCES)
	batch.multimesh.visible_instance_count = 0
	add_child(batch)
	# The shaders place every drop themselves, so the batch has no useful bounds.
	var everywhere := Rect2(-CULL_EXTENT, -CULL_EXTENT, CULL_EXTENT * 2.0, CULL_EXTENT * 2.0)
	RenderingServer.canvas_item_set_custom_rect(batch.get_canvas_item(), true, everywhere)
	return batch


func _set_instance_count(multimesh: MultiMesh, count: int) -> void:
	multimesh.visible_instance_count = mini(count, multimesh.instance_count)


# Doubling one identity block fills the buffer in a few copies; setting the
# instances one by one took tens of milliseconds.
static func _create_identity_buffer(instance_count: int) -> PackedFloat32Array:
	var buffer := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
	var wanted := instance_count * buffer.size()
	while buffer.size() < wanted:
		buffer.append_array(buffer)
	buffer.resize(wanted)
	return buffer


func _push_parameters(shader_material: ShaderMaterial) -> void:
	var view := _get_visible_rect().grow(VIEW_MARGIN)
	# Drops landing below the view still fall through its bottom edge.
	view.size.y += fall_distance_range.y
	var values := {
		"view_origin": view.position,
		"view_size": view.size,
		"cell_size": CELL_SIZE,
		"fall_speed": fall_speed,
		"fall_distance_range": fall_distance_range,
		"slant": slant,
		"slant_spread": slant_spread,
		"drop_width": drop_width,
		"drop_length": drop_length,
		"ring_radius": ring_radius,
		"ring_seconds": ring_seconds,
		"splash_color": splash_color,
	}
	for parameter: String in values:
		shader_material.set_shader_parameter(parameter, values[parameter])


# Every instance falls only part of its period; enough instances are drawn that
# maximum_drops * intensity of them are in the air at any time.
func _get_instance_count() -> int:
	var falling := maximum_drops * maxf(_published_intensity, 0.0)
	return mini(ceili(falling / _get_falling_share()), MAXIMUM_INSTANCES)


func _get_falling_share() -> float:
	var average_size := 1.0 / (1.0 + SIZE_EXPONENT)
	var average_speed := fall_speed * lerpf(SPEED_RANGE.x, SPEED_RANGE.y, average_size)
	var average_fall := (fall_distance_range.x + fall_distance_range.y) * 0.5 / average_speed
	var slowest := fall_speed * SPEED_RANGE.x * 0.9
	var period := fall_distance_range.y / slowest + ring_seconds.y * 1.2 + PERIOD_SLACK
	return clampf(average_fall / period, 0.01, 1.0)


func _get_visible_rect() -> Rect2:
	return get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
