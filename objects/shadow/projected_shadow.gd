@tool
extends Sprite2D

@export_node_path("Sprite2D") var source_sprite_path := NodePath("../Sprite2D")

@export_group("Wind")
@export var follow_wind_controller: bool = true:
	set(value):
		follow_wind_controller = value
		update_projection()

@export var wind_enabled: bool = false:
	set(value):
		wind_enabled = value
		update_projection()

@export_range(0.0, 0.5, 0.01) var wind_strength: float = 0.12:
	set(value):
		wind_strength = clampf(value, 0.0, 0.5)
		update_projection()

@export_range(0.0, 360.0, 1.0) var wind_direction: float = 0.0:
	set(value):
		wind_direction = fposmod(value, 360.0)
		update_projection()

@export_range(0.0, 1.0, 0.01) var wind_speed: float = 0.08:
	set(value):
		wind_speed = maxf(value, 0.0)
		update_projection()

@export_range(0.0001, 0.02, 0.0001) var wind_noise_scale: float = 0.003:
	set(value):
		wind_noise_scale = maxf(value, 0.0001)
		update_projection()

@export_range(0.0, 0.8, 0.05) var wind_base_lock: float = 0.35:
	set(value):
		wind_base_lock = clampf(value, 0.0, 0.8)
		update_projection()

@export_group("Projection")
@export var follow_day_night_cycle: bool = true:
	set(value):
		follow_day_night_cycle = value
		update_projection()

@export_range(1.0, 512.0, 1.0) var object_height: float = 96.0:
	set(value):
		object_height = maxf(value, 1.0)
		update_projection()

# Negative coordinates use the bottom center of the image as a fallback.
@export var foot_pixel := Vector2(-1.0, -1.0):
	set(value):
		foot_pixel = value
		update_projection()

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

var _wind_parameters: Dictionary = {}


func _enter_tree() -> void:
	add_to_group(&"projected_shadows")


func _ready() -> void:
	texture_changed.connect(update_projection)
	var source := get_node_or_null(source_sprite_path) as Sprite2D
	if source != null:
		source.texture_changed.connect(update_projection)
		source.item_rect_changed.connect(update_projection)
	update_projection()


func get_day_night_cycle() -> Node:
	if not follow_day_night_cycle:
		return null
	return find_environment_controller(&"day_night_controllers")


func get_wind_controller() -> Node:
	if not follow_wind_controller:
		return null
	return find_environment_controller(&"wind_controllers")


func find_environment_controller(group: StringName) -> Node:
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


func update_projection() -> void:
	var source := get_node_or_null(source_sprite_path) as Sprite2D
	if source != null and texture != source.texture:
		texture = source.texture

	if texture == null:
		return

	var texture_size := texture.get_size()
	if texture_size.y <= 0.0:
		return

	var anchor := Vector2(
		foot_pixel.x if foot_pixel.x >= 0.0 else texture_size.x * 0.5,
		foot_pixel.y if foot_pixel.y >= 0.0 else texture_size.y
	)
	var source_foot := Vector2.ZERO
	if source != null:
		source_foot = source.transform * (source.get_rect().position + anchor)

	# Use the same opaque trunk pixel in the sprite and the shadow.
	centered = false
	offset = -anchor

	var effective_angle := shadow_angle
	var effective_length := shadow_length
	var strength := 1.0
	var cycle := get_day_night_cycle()
	if cycle != null:
		var state: Dictionary = cycle.call("get_shadow_state", object_height)
		effective_angle = state["angle"]
		effective_length = state["length"]
		strength = state["strength"]
	self_modulate = Color(1.0, 1.0, 1.0, strength)

	var angle := deg_to_rad(effective_angle)
	var direction := Vector2(cos(angle), sin(angle))
	var width_axis := Vector2(direction.y, -direction.x)

	# The selected foot pixel stays fixed when the sun angle changes.
	transform = Transform2D(
		width_axis * shadow_width, -direction * effective_length / maxf(anchor.y, 1.0), source_foot
	)
	update_wind(source, anchor, texture_size)


func update_wind(source: Sprite2D, anchor: Vector2, texture_size: Vector2) -> void:
	if source == null:
		return
	var enabled := wind_enabled
	var strength := wind_strength
	var direction := Vector2.from_angle(deg_to_rad(wind_direction))
	var speed := wind_speed
	var noise_scale := wind_noise_scale
	var controller := get_wind_controller()
	if controller != null:
		var state: Dictionary = controller.call("get_wind_state")
		enabled = enabled and state["enabled"]
		strength = state["strength"]
		direction = state["direction"]
		speed = state["speed"]
		noise_scale = state["noise_scale"]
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
	for sprite: Sprite2D in [source, self]:
		for parameter in parameters:
			sprite.set_instance_shader_parameter(parameter, parameters[parameter])
		# Match CPU culling bounds to the expanded shader quad near viewport edges.
		RenderingServer.canvas_item_set_custom_rect(
			sprite.get_canvas_item(), padding > 0.0, sprite.get_rect().grow(padding)
		)
