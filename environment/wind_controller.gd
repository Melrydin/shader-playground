@tool
extends Node2D

const CONTROLLER_GROUP := &"wind_controllers"
const SHADOW_GROUP := &"projected_shadows"

@export var wind_enabled: bool = true:
	set(value):
		wind_enabled = value
		update_foliage()

@export_range(0.0, 0.5, 0.01) var wind_strength: float = 0.12:
	set(value):
		wind_strength = clampf(value, 0.0, 0.5)
		update_foliage()

# Direction toward which the foliage bends, in screen coordinates.
@export_range(0.0, 360.0, 1.0) var wind_direction: float = 0.0:
	set(value):
		wind_direction = fposmod(value, 360.0)
		update_foliage()

@export_range(0.0, 1.0, 0.01) var wind_speed: float = 0.08:
	set(value):
		wind_speed = maxf(value, 0.0)
		update_foliage()

@export_range(0.0001, 0.02, 0.0001) var wind_noise_scale: float = 0.003:
	set(value):
		wind_noise_scale = maxf(value, 0.0001)
		update_foliage()


func _enter_tree() -> void:
	add_to_group(CONTROLLER_GROUP)


func _ready() -> void:
	update_foliage()


func get_wind_state() -> Dictionary:
	return {
		"enabled": wind_enabled,
		"strength": wind_strength,
		"direction": Vector2.from_angle(deg_to_rad(wind_direction)),
		"speed": wind_speed,
		"noise_scale": wind_noise_scale,
	}


func update_foliage() -> void:
	if not is_inside_tree():
		return
	for shadow in get_tree().get_nodes_in_group(SHADOW_GROUP):
		if shadow.call("get_wind_controller") == self:
			shadow.call("update_projection")
