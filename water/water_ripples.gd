class_name WaterRipples
extends Node2D
## Rings on the water: single splashes (leaves, fish) and rain.
##
## Draws one rectangle over the whole map; water_ripples.gdshader keeps only the
## rings on water. Rain rings come from the shader alone, splashes from spawn().

const GROUP := &"water_ripples"
const MAXIMUM_RIPPLES := 32

@export_range(0.2, 5.0, 0.1) var ripple_duration: float = 1.6
@export_range(2.0, 32.0, 1.0) var ripple_radius: float = 10.0

var _map_rect := Rect2()
var _clock := 0.0
# x, y = centre, z = start time, w = largest radius.
var _ripples: Array[Vector4] = []


static func spawn_at(tree: SceneTree, world_position: Vector2, size_scale := 1.0) -> void:
	var ripples := tree.get_first_node_in_group(GROUP) as WaterRipples
	if ripples != null:
		ripples.spawn(world_position, size_scale)


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	set_process(false)
	# The terrain is built in DualGrid._ready(), which may run after this one.
	_fit_to_map.call_deferred()


func _process(delta: float) -> void:
	_clock += delta
	while not _ripples.is_empty() and _clock - _ripples[0].z >= ripple_duration:
		_ripples.pop_front()
	_upload_ripples()
	set_process(not _ripples.is_empty())


func _draw() -> void:
	draw_rect(_map_rect, Color.WHITE)


func spawn(world_position: Vector2, size_scale := 1.0) -> void:
	if _ripples.size() >= MAXIMUM_RIPPLES:
		_ripples.pop_front()
	_ripples.append(Vector4(world_position.x, world_position.y, _clock, ripple_radius * size_scale))
	set_process(true)


func _fit_to_map() -> void:
	var dual_grid := DualGrid.find_in_tree(get_tree())
	if dual_grid == null:
		return
	var world_rect := dual_grid.get_world_rect()
	_map_rect = Rect2(to_local(world_rect.position), world_rect.size)
	queue_redraw()


func _upload_ripples() -> void:
	var shader_material := material as ShaderMaterial
	if shader_material == null:
		return
	var data := PackedVector4Array()
	data.resize(MAXIMUM_RIPPLES)
	for index in _ripples.size():
		var ripple := _ripples[index]
		var age := (_clock - ripple.z) / ripple_duration
		data[index] = Vector4(ripple.x, ripple.y, age, ripple.w)
	shader_material.set_shader_parameter(&"ripples", data)
	shader_material.set_shader_parameter(&"ripple_count", _ripples.size())
