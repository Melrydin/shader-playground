@tool
class_name ProjectedShadow
extends Sprite2D
## Ground shadow of a world object: a skewed copy of the source sprite.
##
## The shadow follows the nearest DayNightCycle and WindController (a controller
## that is a child of one of this node's ancestors). It connects to their signals
## once instead of searching for them on every update:
## - shadows_changed  -> update_projection(): direction, length, strength
## - wind_changed     -> update_wind(): shader parameters of sprite and shadow

const GROUP := &"projected_shadows"

@export_node_path("Sprite2D") var source_sprite_path := NodePath("../Sprite2D")

@export_group("Wind")
@export var follow_wind_controller: bool = true:
	set(value):
		follow_wind_controller = value
		connect_controllers()

@export var wind_enabled: bool = false:
	set(value):
		wind_enabled = value
		update_wind()

@export_range(0.0, 0.5, 0.01) var wind_strength: float = 0.12:
	set(value):
		wind_strength = clampf(value, 0.0, 0.5)
		update_wind()

@export_range(0.0, 360.0, 1.0) var wind_direction: float = 0.0:
	set(value):
		wind_direction = fposmod(value, 360.0)
		update_wind()

@export_range(0.0, 1.0, 0.01) var wind_speed: float = 0.08:
	set(value):
		wind_speed = maxf(value, 0.0)
		update_wind()

@export_range(0.0001, 0.02, 0.0001) var wind_noise_scale: float = 0.003:
	set(value):
		wind_noise_scale = maxf(value, 0.0001)
		update_wind()

@export_range(0.0, 0.8, 0.05) var wind_base_lock: float = 0.35:
	set(value):
		wind_base_lock = clampf(value, 0.0, 0.8)
		update_wind()

@export_group("Projection")
@export var follow_day_night_cycle: bool = true:
	set(value):
		follow_day_night_cycle = value
		connect_controllers()

@export_range(1.0, 512.0, 1.0) var object_height: float = 96.0:
	set(value):
		object_height = maxf(value, 1.0)
		update_projection()

# Negative coordinates use the bottom center of the image as a fallback.
@export var foot_pixel := Vector2(-1.0, -1.0):
	set(value):
		foot_pixel = value
		update_projection()
		update_wind()

@export_range(0.0, 360.0, 1.0) var shadow_angle: float = 45.0:
	set(value):
		shadow_angle = value
		update_projection()

@export_range(1.0, 512.0, 1.0) var shadow_length: float = 96.0:
	set(value):
		shadow_length = maxf(value, 1.0)
		update_projection()

@export_range(0.1, 2.0, 0.05) var shadow_width: float = 0.75:
	set(value):
		shadow_width = maxf(value, 0.1)
		update_projection()

var _cycle: DayNightCycle
var _wind: WindController
var _source: Sprite2D
# Last wind values sent to the shaders; unchanged values are not sent again.
var _wind_parameters: Dictionary = {}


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
	connect_controllers()


func _exit_tree() -> void:
	_set_cycle(null)
	_set_wind(null)


## Finds the controllers again and re-applies everything. Called on ready, when a
## follow_* option changes, and by controllers that enter the tree.
func connect_controllers() -> void:
	if not is_node_ready():
		return
	_set_cycle(_find_controller(DayNightCycle.CYCLE_GROUP) if follow_day_night_cycle else null)
	_set_wind(_find_controller(WindController.CONTROLLER_GROUP) if follow_wind_controller else null)
	_on_source_changed()


func update_projection() -> void:
	var anchor := _get_anchor()
	if anchor == Vector2.INF:
		return
	var source_foot := Vector2.ZERO
	if _source != null:
		source_foot = _source.transform * (_source.get_rect().position + anchor)

	# Use the same opaque trunk pixel in the sprite and the shadow.
	centered = false
	offset = -anchor

	var angle := shadow_angle
	var length := shadow_length
	var strength := 1.0
	if _cycle != null:
		angle = _cycle.shadow_angle
		length = _cycle.get_shadow_length(object_height)
		strength = _cycle.shadow_strength
	self_modulate = Color(1.0, 1.0, 1.0, strength)

	var direction := Vector2.from_angle(deg_to_rad(angle))
	var width_axis := Vector2(direction.y, -direction.x)
	# The selected foot pixel stays fixed when the light angle changes.
	transform = Transform2D(
		width_axis * shadow_width, -direction * length / maxf(anchor.y, 1.0), source_foot
	)


func update_wind() -> void:
	var anchor := _get_anchor()
	if _source == null or anchor == Vector2.INF:
		return
	var texture_size := texture.get_size()
	var enabled := wind_enabled
	var strength := wind_strength
	var direction := Vector2.from_angle(deg_to_rad(wind_direction))
	var speed := wind_speed
	var noise_scale := wind_noise_scale
	if _wind != null:
		enabled = enabled and _wind.wind_enabled
		strength = _wind.wind_strength
		direction = _wind.get_direction_vector()
		speed = _wind.wind_speed
		noise_scale = _wind.wind_noise_scale
	# The shader moves pixels outside the sprite; enlarge its quad accordingly.
	var padding := ceilf(texture_size.length() * strength) + 2.0 if enabled else 0.0
	var parameters := {
		"wind_enabled": enabled,
		"wind_strength": strength,
		"wind_direction": direction,
		"wind_speed": speed,
		"wind_noise_scale": noise_scale,
		"wind_pivot": anchor / texture_size,
		"wind_base_lock": wind_base_lock,
		"wind_texture_size": texture_size,
		"wind_padding": padding,
	}
	if parameters == _wind_parameters:
		return
	_wind_parameters = parameters
	for sprite: Sprite2D in [_source, self]:
		for parameter in parameters:
			sprite.set_instance_shader_parameter(parameter, parameters[parameter])
		# Match CPU culling bounds to the expanded shader quad near viewport edges.
		RenderingServer.canvas_item_set_custom_rect(
			sprite.get_canvas_item(), padding > 0.0, sprite.get_rect().grow(padding)
		)


func _on_source_changed() -> void:
	if _source != null and texture != _source.texture:
		texture = _source.texture
	update_projection()
	update_wind()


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
	if _cycle != null and _cycle.shadows_changed.is_connected(update_projection):
		_cycle.shadows_changed.disconnect(update_projection)
	_cycle = cycle
	if _cycle != null:
		_cycle.shadows_changed.connect(update_projection)


func _set_wind(wind: WindController) -> void:
	if _wind == wind:
		return
	if _wind != null and _wind.wind_changed.is_connected(update_wind):
		_wind.wind_changed.disconnect(update_wind)
	_wind = wind
	if _wind != null:
		_wind.wind_changed.connect(update_wind)
