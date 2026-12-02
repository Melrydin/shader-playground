@tool
class_name ProjectedShadow
extends Sprite2D
## Ground shadow of a world object: a skewed copy of the source sprite.
##
## Nothing here runs per frame. The shaders do the work:
## - projected_shadow.gdshader skews the sprite onto the ground with the light
##   values the DayNightCycle publishes every frame (global_shadow_*).
## - foliage_wind.gdshaderinc bends sprite and shadow with the values the
##   WindController publishes (global_wind_*).
## This node only hands the shaders the values that are fixed per object (foot
## pixel, height, width, overrides). Objects with the same values share one
## material copy (see _get_shared_material), so they also batch.
##
## The values are material uniforms, not instance uniforms: those live in a
## fixed-size buffer that holds only ~255 canvas items in the Compatibility
## renderer.

const GROUP := &"projected_shadows"

# [base material id, parameters] -> {material, base, parameters}.
static var _material_cache: Dictionary = {}
static var _last_editor_sync_msec := 0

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

# Negative coordinates use the bottom center of the image as a fallback.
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

var _cycle: DayNightCycle
var _wind: WindController
var _source: Sprite2D
# Values last sent to the shaders; unchanged values are not sent again.
var _applied: Array = []
# Shared materials of [source sprite, shadow], kept alive while in use.
var _shared_materials: Array[Material] = []


func _enter_tree() -> void:
	add_to_group(GROUP)
	# Re-entering the tree (e.g. after reparenting) may change the controllers.
	connect_controllers()


func _ready() -> void:
	texture_changed.connect(_on_source_changed)
	_source = get_node_or_null(source_sprite_path) as Sprite2D
	if _source != null:
		_source.texture_changed.connect(_on_source_changed)
		_source.item_rect_changed.connect(_on_source_changed)
	# Editor only: pick up edits of the base materials (see _sync_cache_with_bases).
	set_process(Engine.is_editor_hint())
	connect_controllers()


func _exit_tree() -> void:
	_set_cycle(null)
	_wind = null


func _process(_delta: float) -> void:
	_sync_cache_with_bases()


## Finds the controllers again and re-applies everything. Called on ready, when a
## follow_* option changes, and by controllers that enter the tree.
func connect_controllers() -> void:
	if not is_node_ready():
		return
	_set_cycle(_find_controller(DayNightCycle.CYCLE_GROUP) if follow_day_night_cycle else null)
	_wind = _find_controller(WindController.CONTROLLER_GROUP) if follow_wind_controller else null
	_on_source_changed()


## Sends the per-object values to the shaders and updates the culling rects.
func refresh() -> void:
	var anchor := _get_anchor()
	if _source == null or anchor == Vector2.INF:
		return
	var texture_size := texture.get_size()
	var follow_wind := _wind != null
	var follow_light := _cycle != null

	var wind := {
		"wind_enabled": wind_enabled,
		"wind_pivot": anchor / texture_size,
		"wind_base_lock": wind_base_lock,
		"wind_texture_size": texture_size,
		"wind_follow_global": follow_wind,
	}
	if not follow_wind:
		(
			wind
			. merge(
				{
					"wind_strength": wind_strength,
					"wind_direction": Vector2.from_angle(deg_to_rad(wind_direction)),
					"wind_speed": wind_speed,
					"wind_noise_scale": wind_noise_scale,
				}
			)
		)
	var projection := wind.duplicate()
	(
		projection
		. merge(
			{
				"object_height": object_height,
				"shadow_width": shadow_width,
				"shadow_follow_global": follow_light,
			}
		)
	)
	if not follow_light:
		(
			projection
			. merge(
				{
					"shadow_direction": Vector2.from_angle(deg_to_rad(shadow_angle)),
					"shadow_length": shadow_length,
				}
			)
		)

	# Culling bounds: the shaders draw outside the sprite rect (wind padding,
	# shadow skew), so the CPU must not cull them early near the screen edges.
	var max_strength := 0.0
	if wind_enabled:
		max_strength = WindController.MAX_STRENGTH if follow_wind else wind_strength
	var padding := ceilf(texture_size.length() * max_strength) + 2.0 if max_strength > 0.0 else 0.0
	var max_length := _cycle.maximum_shadow_length if follow_light else shadow_length
	var anchor_height := maxf(anchor.y, 1.0)
	var reach := (
		(anchor_height + padding) * max_length / anchor_height
		+ (maxf(anchor.x, texture_size.x - anchor.x) + padding) * shadow_width
	)

	# The shadow node only sits on the foot pixel; the shader does the skew.
	centered = false
	offset = -anchor
	self_modulate = Color.WHITE
	transform = Transform2D(0.0, _source.transform * (_source.get_rect().position + anchor))

	var applied := [wind, projection, padding, reach]
	if applied == _applied:
		return
	_applied = applied
	_shared_materials = [
		_get_shared_material(_source.material, wind),
		_get_shared_material(material, projection),
	]
	for index in 2:
		var sprite: Sprite2D = _source if index == 0 else self
		# Override on the RenderingServer only, so the saved `material` property
		# (and the scene in the editor) stays untouched.
		if _shared_materials[index] != null:
			RenderingServer.canvas_item_set_material(
				sprite.get_canvas_item(), _shared_materials[index].get_rid()
			)
	RenderingServer.canvas_item_set_custom_rect(
		_source.get_canvas_item(), padding > 0.0, _source.get_rect().grow(padding)
	)
	RenderingServer.canvas_item_set_custom_rect(
		get_canvas_item(), true, Rect2(-reach, -reach, reach * 2.0, reach * 2.0)
	)


func _on_source_changed() -> void:
	if _source != null and texture != _source.texture:
		texture = _source.texture
	refresh()


# A copy of base with the given parameters, shared by every object with the same
# base material and parameters.
static func _get_shared_material(base: Material, parameters: Dictionary) -> Material:
	var shader_material := base as ShaderMaterial
	if shader_material == null:
		return base
	var key := [shader_material.get_instance_id(), parameters]
	var entry: Dictionary = _material_cache.get(key, {})
	if not entry.is_empty():
		return entry.material
	# Drop copies that only the cache still holds (e.g. after a setting changed).
	for old_key in _material_cache.keys():
		var old: ShaderMaterial = _material_cache[old_key].material
		# One reference from the cache, one from `old`.
		if old.get_reference_count() <= 2:
			_material_cache.erase(old_key)
	var copy: ShaderMaterial = shader_material.duplicate()
	for parameter in parameters:
		copy.set_shader_parameter(parameter, parameters[parameter])
	_material_cache[key] = {"material": copy, "base": shader_material, "parameters": parameters}
	return copy


# Editor only, at most twice a second: copies edits of a base material (e.g.
# shadow_color or a new shader) into its shared copies. ShaderMaterial does not
# emit `changed` for parameter edits, so this has to compare.
static func _sync_cache_with_bases() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_editor_sync_msec < 500:
		return
	_last_editor_sync_msec = now
	for entry: Dictionary in _material_cache.values():
		var base: ShaderMaterial = entry.base
		var copy: ShaderMaterial = entry.material
		if copy.shader != base.shader:
			copy.shader = base.shader
			for parameter in entry.parameters:
				copy.set_shader_parameter(parameter, entry.parameters[parameter])
		if base.shader == null:
			continue
		for uniform in base.shader.get_shader_uniform_list():
			var parameter: StringName = uniform.name
			if entry.parameters.has(parameter):
				continue
			var value: Variant = base.get_shader_parameter(parameter)
			if copy.get_shader_parameter(parameter) != value:
				copy.set_shader_parameter(parameter, value)


# Foot pixel in texture coordinates, or Vector2.INF while there is no texture.
func _get_anchor() -> Vector2:
	if not is_node_ready() or texture == null:
		return Vector2.INF
	var texture_size := texture.get_size()
	if texture_size.y <= 0.0:
		return Vector2.INF
	return Vector2(
		foot_pixel.x if foot_pixel.x >= 0.0 else texture_size.x * 0.5,
		foot_pixel.y if foot_pixel.y >= 0.0 else texture_size.y
	)


# The nearest controller: a child of the closest ancestor that has one.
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


func _set_cycle(cycle: DayNightCycle) -> void:
	if _cycle == cycle:
		return
	if _cycle != null and _cycle.shadows_changed.is_connected(refresh):
		_cycle.shadows_changed.disconnect(refresh)
	_cycle = cycle
	if _cycle != null:
		# Only settings changes (e.g. maximum_shadow_length), not the clock.
		_cycle.shadows_changed.connect(refresh)
