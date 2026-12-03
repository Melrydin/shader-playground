class_name WaterRipples
extends Node2D
## Rings on the water: raindrops, leaves and fish.
##
## Every ring is one small quad; water_ripples.gdshader draws the ring line in it
## and keeps it on water only. There is no limit on rings, and none cost
## anything once they have faded.

const GROUP := &"water_ripples"
# Must match RADIUS_SCALE and QUAD_MARGIN in water_ripples.gdshader.
const RADIUS_SCALE := 64.0
const QUAD_MARGIN := 3.0
const SQUASH_PARAMETER := &"ring_squash"

## Radius of a splash with size 1, in pixels.
@export_range(2.0, 32.0, 1.0) var ripple_radius: float = 10.0
@export_range(0.2, 5.0, 0.1) var ripple_duration: float = 1.6

var _clock := 0.0
# x, y = centre, z = start time, w = largest radius.
var _rings: Array[Vector4] = []
# x = duration, y = 1 for a double ring, z = seed.
var _ring_details: Array[Vector3] = []
var _random := RandomNumberGenerator.new()


## A splash (outer and inner ring) for fish and leaves; size 1 = ripple_radius.
static func spawn_at(tree: SceneTree, world_position: Vector2, size_scale := 1.0) -> void:
	var ripples := find_in_tree(tree)
	if ripples != null:
		ripples.spawn(world_position, ripples.ripple_radius * size_scale, ripples.ripple_duration)


static func find_in_tree(tree: SceneTree) -> WaterRipples:
	return tree.get_first_node_in_group(GROUP) as WaterRipples


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_random.randomize()
	set_process(false)


func _process(delta: float) -> void:
	_clock += delta
	for index in range(_rings.size() - 1, -1, -1):
		if _clock - _rings[index].z >= _ring_details[index].x:
			_rings.remove_at(index)
			_ring_details.remove_at(index)
	queue_redraw()
	set_process(not _rings.is_empty())


func _draw() -> void:
	var squash := _get_squash()
	for index in _rings.size():
		var ring := _rings[index]
		var details := _ring_details[index]
		var age := clampf((_clock - ring.z) / details.x, 0.0, 1.0)
		var half_size := Vector2(ring.w, ring.w * squash) + Vector2.ONE * QUAD_MARGIN
		var centre := to_local(Vector2(ring.x, ring.y))
		var packed := Color(age, ring.w / RADIUS_SCALE, details.y, details.z)
		draw_rect(Rect2(centre - half_size, half_size * 2.0), packed)


## largest_radius in pixels; a single ring suits raindrops, a double one splashes.
func spawn(world_position: Vector2, largest_radius: float, duration: float, double := true) -> void:
	var radius := clampf(largest_radius, 0.5, RADIUS_SCALE)
	_rings.append(Vector4(world_position.round().x, world_position.round().y, _clock, radius))
	_ring_details.append(Vector3(maxf(duration, 0.05), 1.0 if double else 0.0, _random.randf()))
	set_process(true)


func _get_squash() -> float:
	var shader_material := material as ShaderMaterial
	if shader_material == null or shader_material.shader == null:
		return 1.0
	var squash: Variant = shader_material.get_shader_parameter(SQUASH_PARAMETER)
	# Unset parameters read as null; the shader's default applies then.
	if squash == null:
		squash = RenderingServer.shader_get_parameter_default(
			shader_material.shader.get_rid(), SQUASH_PARAMETER
		)
	return squash if squash is float else 1.0
