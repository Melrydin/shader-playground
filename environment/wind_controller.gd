@tool
class_name WindController
extends Node2D
## Shared wind for every tree and its shadow.
##
## The wind itself is animated in the shader. This node publishes its values as
## global shader parameters (global_wind_*), so a change costs the same for one
## tree or ten thousand and nothing here runs per frame. Only one controller can
## be active at a time: the last one that entered the tree or changed a value.

## Emitted when any wind parameter changed (after the globals were updated).
signal wind_changed

const CONTROLLER_GROUP := &"wind_controllers"
## Upper limit of wind_strength; shadows size their culling rects for it.
const MAX_STRENGTH := 0.5

@export var wind_enabled: bool = true:
	set(value):
		wind_enabled = value
		_publish()

@export_range(0.0, 0.5, 0.01) var wind_strength: float = 0.12:
	set(value):
		wind_strength = clampf(value, 0.0, MAX_STRENGTH)
		_publish()

# Direction toward which the foliage bends, in screen coordinates.
@export_range(0.0, 360.0, 1.0) var wind_direction: float = 0.0:
	set(value):
		wind_direction = fposmod(value, 360.0)
		_publish()

@export_range(0.0, 1.0, 0.01) var wind_speed: float = 0.08:
	set(value):
		wind_speed = maxf(value, 0.0)
		_publish()

@export_range(0.0001, 0.02, 0.0001) var wind_noise_scale: float = 0.003:
	set(value):
		wind_noise_scale = maxf(value, 0.0001)
		_publish()


func _enter_tree() -> void:
	add_to_group(CONTROLLER_GROUP)
	_publish()
	# Shadows that entered the tree first may now find this controller.
	get_tree().call_group(ProjectedShadow.GROUP, "connect_controllers")


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"global_wind_enabled", false)


func get_direction_vector() -> Vector2:
	return Vector2.from_angle(deg_to_rad(wind_direction))


func _publish() -> void:
	if not is_inside_tree():
		return
	RenderingServer.global_shader_parameter_set(&"global_wind_enabled", wind_enabled)
	RenderingServer.global_shader_parameter_set(&"global_wind_strength", wind_strength)
	RenderingServer.global_shader_parameter_set(&"global_wind_speed", wind_speed)
	RenderingServer.global_shader_parameter_set(&"global_wind_noise_scale", wind_noise_scale)
	RenderingServer.global_shader_parameter_set(&"global_wind_direction", get_direction_vector())
	wind_changed.emit()
