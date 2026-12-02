@tool
class_name ProjectedShadow
extends Sprite2D
## Ground shadow of a world object. The shaders skew and bend it with the values
## DayNightCycle and WindController publish as global shader parameters; this node
## only hands them what is fixed per object.
##
## Those values are material uniforms, not instance uniforms: instance uniforms
## live in a fixed-size buffer that holds only ~255 canvas items in the
## Compatibility renderer. Objects with equal values share one material copy, so
## they also batch.

const GROUP := &"projected_shadows"
const EDITOR_SYNC_INTERVAL_MILLISECONDS := 500

# [base material id, parameters] -> {material, base, parameters}.
static var _material_cache: Dictionary = {}
static var _last_editor_sync_milliseconds := 0

@export_node_path("Sprite2D") var source_sprite_path := NodePath("../Sprite2D")

@export_group("Wind")
@export var follow_wind_controller: bool = true:
	set(value):
		follow_wind_controller = value
		connect_controllers()

@export var wind_enabled: bool = false:
	set(value):
		wind_enabled = value
		refresh()

@export_range(0.0, 0.5, 0.01) var wind_strength: float = 0.12:
	set(value):
		wind_strength = clampf(value, 0.0, 0.5)
		refresh()

@export_range(0.0, 360.0, 1.0) var wind_direction: float = 0.0:
	set(value):
		wind_direction = fposmod(value, 360.0)
		refresh()

@export_range(0.0, 1.0, 0.01) var wind_speed: float = 0.08:
	set(value):
		wind_speed = maxf(value, 0.0)
		refresh()

@export_range(0.0001, 0.02, 0.0001) var wind_noise_scale: float = 0.003:
	set(value):
		wind_noise_scale = maxf(value, 0.0001)
		refresh()

@export_range(0.0, 0.8, 0.05) var wind_base_lock: float = 0.35:
	set(value):
		wind_base_lock = clampf(value, 0.0, 0.8)
		refresh()

@export_group("Projection")
@export var follow_day_night_cycle: bool = true:
	set(value):
		follow_day_night_cycle = value
		connect_controllers()

@export_range(1.0, 512.0, 1.0) var object_height: float = 96.0:
	set(value):
		object_height = maxf(value, 1.0)
		refresh()

## Negative coordinates use the bottom centre of the image.
@export var foot_pixel := Vector2(-1.0, -1.0):
	set(value):
		foot_pixel = value
		refresh()

@export_range(0.0, 360.0, 1.0) var shadow_angle: float = 45.0:
	set(value):
		shadow_angle = value
		refresh()

@export_range(1.0, 512.0, 1.0) var shadow_length: float = 96.0:
	set(value):
		shadow_length = maxf(value, 1.0)
		refresh()

@export_range(0.1, 2.0, 0.05) var shadow_width: float = 0.75:
	set(value):
		shadow_width = maxf(value, 0.1)
		refresh()

var _day_night_cycle: DayNightCycle
var _wind_controller: WindController
var _source_sprite: Sprite2D
var _applied_values: Array = []
# Holds the shared copies so the cache can tell which ones are still in use.
var _shared_materials: Array[Material] = []


func _enter_tree() -> void:
	add_to_group(GROUP)
	# Reparenting can move the object below other controllers.
	connect_controllers()


func _ready() -> void:
	texture_changed.connect(_sync_texture_with_source)
	_source_sprite = get_node_or_null(source_sprite_path) as Sprite2D
	if _source_sprite != null:
		_source_sprite.texture_changed.connect(_sync_texture_with_source)
		_source_sprite.item_rect_changed.connect(_sync_texture_with_source)
	set_process(Engine.is_editor_hint())
	connect_controllers()


func _exit_tree() -> void:
	_set_day_night_cycle(null)
	_wind_controller = null


func _process(_delta: float) -> void:
	_sync_cache_with_bases()


func connect_controllers() -> void:
	if not is_node_ready():
		return
	var cycle: Node = (
		_find_controller(DayNightCycle.CYCLE_GROUP) if follow_day_night_cycle else null
	)
	_set_day_night_cycle(cycle as DayNightCycle)
	var wind: Node = (
		_find_controller(WindController.CONTROLLER_GROUP) if follow_wind_controller else null
	)
	_wind_controller = wind as WindController
	_sync_texture_with_source()


func refresh() -> void:
	var anchor := _get_foot_anchor()
	if _source_sprite == null or anchor == Vector2.INF:
		return
	_place_on_foot(anchor)
	var wind_parameters := _build_wind_parameters(anchor)
	var projection_parameters := _build_projection_parameters(wind_parameters)
	var padding := _calculate_wind_padding()
	var reach := _calculate_shadow_reach(anchor, padding)
	var values := [wind_parameters, projection_parameters, padding, reach]
	if values == _applied_values:
		return
	_applied_values = values
	_apply_shared_materials(wind_parameters, projection_parameters)
	_apply_culling_rects(padding, reach)


func _sync_texture_with_source() -> void:
	if _source_sprite != null and texture != _source_sprite.texture:
		texture = _source_sprite.texture
	refresh()


# The shader does the skew; the node itself only sits on the foot pixel.
func _place_on_foot(anchor: Vector2) -> void:
	centered = false
	offset = -anchor
	self_modulate = Color.WHITE
	var source_foot := _source_sprite.transform * (_source_sprite.get_rect().position + anchor)
	transform = Transform2D(0.0, source_foot)


func _build_wind_parameters(anchor: Vector2) -> Dictionary:
	var texture_size := texture.get_size()
	var parameters := {
		"wind_enabled": wind_enabled,
		"wind_pivot": anchor / texture_size,
		"wind_base_lock": wind_base_lock,
		"wind_texture_size": texture_size,
		"wind_follow_global": _wind_controller != null,
	}
	# Following objects leave the local values out so they all share one copy.
	if _wind_controller == null:
		(
			parameters
			. merge(
				{
					"wind_strength": wind_strength,
					"wind_direction": Vector2.from_angle(deg_to_rad(wind_direction)),
					"wind_speed": wind_speed,
					"wind_noise_scale": wind_noise_scale,
				}
			)
		)
	return parameters


func _build_projection_parameters(wind_parameters: Dictionary) -> Dictionary:
	var parameters := wind_parameters.duplicate()
	(
		parameters
		. merge(
			{
				"object_height": object_height,
				"shadow_width": shadow_width,
				"shadow_follow_global": _day_night_cycle != null,
			}
		)
	)
	if _day_night_cycle == null:
		(
			parameters
			. merge(
				{
					"shadow_direction": Vector2.from_angle(deg_to_rad(shadow_angle)),
					"shadow_length": shadow_length,
				}
			)
		)
	return parameters


# Same formula as foliage_wind_padding() in the shader, at the strongest wind.
func _calculate_wind_padding() -> float:
	if not wind_enabled:
		return 0.0
	var strength := WindController.MAXIMUM_STRENGTH if _wind_controller != null else wind_strength
	if strength <= 0.0:
		return 0.0
	return ceilf(texture.get_size().length() * strength) + 2.0


# Furthest the skewed shadow can reach from the foot pixel at the longest length.
func _calculate_shadow_reach(anchor: Vector2, padding: float) -> float:
	var texture_size := texture.get_size()
	var longest := (
		_day_night_cycle.maximum_shadow_length if _day_night_cycle != null else shadow_length
	)
	var anchor_height := maxf(anchor.y, 1.0)
	var widest := maxf(anchor.x, texture_size.x - anchor.x)
	return (anchor_height + padding) * longest / anchor_height + (widest + padding) * shadow_width


func _apply_shared_materials(
	wind_parameters: Dictionary, projection_parameters: Dictionary
) -> void:
	_shared_materials = [
		_get_shared_material(_source_sprite.material, wind_parameters),
		_get_shared_material(material, projection_parameters),
	]
	var sprites: Array[Sprite2D] = [_source_sprite, self]
	for index in sprites.size():
		# Set on the RenderingServer only, so the saved `material` property (and
		# the scene in the editor) stays untouched.
		if _shared_materials[index] != null:
			RenderingServer.canvas_item_set_material(
				sprites[index].get_canvas_item(), _shared_materials[index].get_rid()
			)


# The shaders draw outside the sprite rects, which the CPU would otherwise cull
# too early near the screen edges.
func _apply_culling_rects(padding: float, reach: float) -> void:
	RenderingServer.canvas_item_set_custom_rect(
		_source_sprite.get_canvas_item(), padding > 0.0, _source_sprite.get_rect().grow(padding)
	)
	RenderingServer.canvas_item_set_custom_rect(
		get_canvas_item(), true, Rect2(-reach, -reach, reach * 2.0, reach * 2.0)
	)


static func _get_shared_material(base: Material, parameters: Dictionary) -> Material:
	var shader_material := base as ShaderMaterial
	if shader_material == null:
		return base
	var key := [shader_material.get_instance_id(), parameters]
	var entry: Dictionary = _material_cache.get(key, {})
	if not entry.is_empty():
		return entry.material
	_prune_unused_materials()
	var copy: ShaderMaterial = shader_material.duplicate()
	for parameter: StringName in parameters:
		copy.set_shader_parameter(parameter, parameters[parameter])
	_material_cache[key] = {"material": copy, "base": shader_material, "parameters": parameters}
	return copy


static func _prune_unused_materials() -> void:
	for key: Array in _material_cache.keys():
		var cached: ShaderMaterial = _material_cache[key].material
		# One reference is the cache's, one is `cached`.
		if cached.get_reference_count() <= 2:
			_material_cache.erase(key)


# ShaderMaterial does not emit `changed` for parameter edits, so in the editor the
# copies have to be compared with their base materials.
static func _sync_cache_with_bases() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_editor_sync_milliseconds < EDITOR_SYNC_INTERVAL_MILLISECONDS:
		return
	_last_editor_sync_milliseconds = now
	for entry: Dictionary in _material_cache.values():
		_sync_copy_with_base(entry.material, entry.base, entry.parameters)


static func _sync_copy_with_base(
	copy: ShaderMaterial, base: ShaderMaterial, own_parameters: Dictionary
) -> void:
	if copy.shader != base.shader:
		copy.shader = base.shader
		for parameter: StringName in own_parameters:
			copy.set_shader_parameter(parameter, own_parameters[parameter])
	if base.shader == null:
		return
	for uniform: Dictionary in base.shader.get_shader_uniform_list():
		var parameter: StringName = uniform.name
		var value: Variant = base.get_shader_parameter(parameter)
		if not own_parameters.has(parameter) and copy.get_shader_parameter(parameter) != value:
			copy.set_shader_parameter(parameter, value)


# Vector2.INF while there is no usable texture.
func _get_foot_anchor() -> Vector2:
	if not is_node_ready() or texture == null:
		return Vector2.INF
	var texture_size := texture.get_size()
	if texture_size.y <= 0.0:
		return Vector2.INF
	return Vector2(
		foot_pixel.x if foot_pixel.x >= 0.0 else texture_size.x * 0.5,
		foot_pixel.y if foot_pixel.y >= 0.0 else texture_size.y
	)


# The nearest controller is a child of the closest ancestor that has one.
func _find_controller(group: StringName) -> Node:
	if not is_inside_tree():
		return null
	var controllers := get_tree().get_nodes_in_group(group)
	var ancestor := get_parent()
	while ancestor != null:
		for controller in controllers:
			if controller.get_parent() == ancestor:
				return controller
		ancestor = ancestor.get_parent()
	return null


func _set_day_night_cycle(cycle: DayNightCycle) -> void:
	if _day_night_cycle == cycle:
		return
	if _day_night_cycle != null and _day_night_cycle.shadows_changed.is_connected(refresh):
		_day_night_cycle.shadows_changed.disconnect(refresh)
	_day_night_cycle = cycle
	if _day_night_cycle != null:
		_day_night_cycle.shadows_changed.connect(refresh)
