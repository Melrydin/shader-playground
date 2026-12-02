@tool
class_name WindController
extends Node2D
## Shared wind for every tree and its shadow below the same ancestor.
##
## The wind itself is animated in the shader. This node only hands out the
## parameters, so nothing here runs per frame.

## Emitted when any wind parameter changed.
signal wind_changed

const CONTROLLER_GROUP := &"wind_controllers"

@export var wind_enabled: bool = true:
	set(value):
		wind_enabled = value
		wind_changed.emit()

@export_range(0.0, 0.5, 0.01) var wind_strength: float = 0.12:
	set(value):
		wind_strength = clampf(value, 0.0, 0.5)
		wind_changed.emit()

# Direction toward which the foliage bends, in screen coordinates.
@export_range(0.0, 360.0, 1.0) var wind_direction: float = 0.0:
	set(value):
		wind_direction = fposmod(value, 360.0)
		wind_changed.emit()

@export_range(0.0, 1.0, 0.01) var wind_speed: float = 0.08:
	set(value):
		wind_speed = maxf(value, 0.0)
		wind_changed.emit()

@export_range(0.0001, 0.02, 0.0001) var wind_noise_scale: float = 0.003:
	set(value):
		wind_noise_scale = maxf(value, 0.0001)
		wind_changed.emit()


func _enter_tree() -> void:
	add_to_group(CONTROLLER_GROUP)
	# Shadows that entered the tree first may now find this controller.
	get_tree().call_group(ProjectedShadow.GROUP, "connect_controllers")


func get_direction_vector() -> Vector2:
	return Vector2.from_angle(deg_to_rad(wind_direction))
