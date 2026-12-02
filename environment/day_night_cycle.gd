@tool
class_name DayNightCycle
extends Node2D
## Game clock with sun, moon and ambient light. Shadow values go out as global
## shader parameters (global_shadow_*), so only one cycle can be active at a time
## and no shadow node is touched per frame.

## Only for settings the shadows need on the CPU (their culling rect), never for
## the clock: re-projecting thousands of shadows per tick was the frame hitch.
signal shadows_changed

const CYCLE_GROUP := &"day_night_controllers"
const REFERENCE_INTENSITY := 0.7
# Keeps shadows from vanishing at noon.
const MINIMUM_SHADOW_LENGTH := 12.0

@export_group("Time")
@export_range(0.0, 24.0, 0.05) var time_of_day: float = 9.0:
	set(value):
		time_of_day = fposmod(value, 24.0)
		update_lighting()

## Real seconds for one 24-hour game day.
@export_range(10.0, 3600.0, 10.0) var cycle_duration: float = 600.0
@export var cycle_running: bool = true

@export_group("Lighting")
@export_range(0.0, 2.0, 0.05) var sun_intensity: float = 0.7:
	set(value):
		sun_intensity = maxf(value, 0.0)
		update_lighting(true)

@export_range(0.0, 1.0, 0.01) var moon_intensity: float = 0.22:
	set(value):
		moon_intensity = maxf(value, 0.0)
		update_lighting(true)

@export var day_ambient := Color(0.35, 0.38, 0.42):
	set(value):
		day_ambient = value
		update_lighting()

@export var night_ambient := Color(0.055, 0.075, 0.14):
	set(value):
		night_ambient = value
		update_lighting()

@export_group("Shadows")
@export_range(0.0, 360.0, 1.0) var orbit_rotation: float = 0.0:
	set(value):
		orbit_rotation = value
		update_lighting(true)

@export_range(0.1, 3.0, 0.05) var shadow_length_scale: float = 1.0:
	set(value):
		shadow_length_scale = maxf(value, 0.1)
		update_lighting(true)

@export_range(1.0, 512.0, 1.0) var maximum_shadow_length: float = 256.0:
	set(value):
		maximum_shadow_length = maxf(value, 1.0)
		update_lighting(true)

## Degrees, 0 = right, 90 = down.
var shadow_angle := 0.0
var shadow_strength := 0.0

# cot(light elevation) * shadow_length_scale, per pixel of object height.
var _shadow_length_factor := 0.0

@onready var _sun_light := get_node_or_null("SunLight") as DirectionalLight2D
@onready var _moon_light := get_node_or_null("MoonLight") as DirectionalLight2D
@onready var _ambient_light := get_node_or_null("AmbientLight") as CanvasModulate


func _enter_tree() -> void:
	add_to_group(CYCLE_GROUP)
	# Shadows that entered the tree first may now find this controller.
	get_tree().call_group(ProjectedShadow.GROUP, "connect_controllers")


func _ready() -> void:
	update_lighting(true)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not cycle_running:
		return
	time_of_day += delta * 24.0 / maxf(cycle_duration, 10.0)


## Sine of the sun elevation: 1 at noon, 0 at sunrise and sunset, -1 at midnight.
func get_sun_altitude() -> float:
	return sin((time_of_day - 6.0) * TAU / 24.0)


func get_sun_azimuth() -> float:
	return fposmod((time_of_day - 6.0) * 15.0 + orbit_rotation, 360.0)


func get_minimum_shadow_length() -> float:
	return minf(MINIMUM_SHADOW_LENGTH, maximum_shadow_length)


func update_lighting(notify_shadows := false) -> void:
	if not is_node_ready():
		return
	var altitude := get_sun_altitude()
	_update_lights(altitude)
	_update_shadow_values(altitude)
	_publish_shadow_values()
	if notify_shadows:
		shadows_changed.emit()


func _update_lights(altitude: float) -> void:
	if _sun_light == null or _moon_light == null or _ambient_light == null:
		return
	var sun_height := maxf(altitude, 0.0)
	var moon_height := maxf(-altitude, 0.0)
	_ambient_light.color = night_ambient.lerp(day_ambient, smoothstep(-0.15, 0.25, altitude))
	_sun_light.energy = sun_intensity * smoothstep(0.0, 0.25, sun_height)
	_moon_light.energy = moon_intensity * smoothstep(0.0, 0.25, moon_height)
	_sun_light.color = Color(1.0, 0.48, 0.22).lerp(
		Color(1.0, 0.96, 0.85), smoothstep(0.0, 0.6, sun_height)
	)
	_moon_light.color = Color(0.5, 0.64, 1.0)
	_sun_light.height = sun_height
	_moon_light.height = moon_height
	# DirectionalLight2D emits along local +Y; shadows point away from the source.
	_sun_light.rotation_degrees = get_sun_azimuth() + 90.0
	_moon_light.rotation_degrees = get_sun_azimuth() + 270.0


func _update_shadow_values(altitude: float) -> void:
	# Below the horizon the moon casts the shadows from the opposite side.
	var moon_active := altitude < 0.0
	var height := absf(altitude)
	var light_intensity := moon_intensity if moon_active else sun_intensity
	shadow_strength = (
		smoothstep(0.0, 0.25, height) * clampf(light_intensity / REFERENCE_INTENSITY, 0.0, 1.0)
	)
	var light_azimuth := get_sun_azimuth() + (180.0 if moon_active else 0.0)
	shadow_angle = fposmod(light_azimuth + 180.0, 360.0)
	# cot(elevation) gives long shadows at low light angles without tan(90).
	var horizontal := sqrt(maxf(0.0, 1.0 - height * height))
	_shadow_length_factor = shadow_length_scale * horizontal / maxf(height, 0.001)


func _publish_shadow_values() -> void:
	var direction := Vector2.from_angle(deg_to_rad(shadow_angle))
	RenderingServer.global_shader_parameter_set(&"global_shadow_direction", direction)
	RenderingServer.global_shader_parameter_set(
		&"global_shadow_length_factor", _shadow_length_factor
	)
	RenderingServer.global_shader_parameter_set(
		&"global_shadow_length_minimum", get_minimum_shadow_length()
	)
	RenderingServer.global_shader_parameter_set(
		&"global_shadow_length_maximum", maximum_shadow_length
	)
	RenderingServer.global_shader_parameter_set(&"global_shadow_strength", shadow_strength)
