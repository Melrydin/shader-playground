@tool
class_name DayNightCycle
extends Node2D
## Game clock with sun, moon and ambient light.
##
## Lights follow the clock every frame. Projected shadows are only told to update
## when their direction, length or strength changed noticeably, because moving
## every shadow by a fraction of a pixel each frame costs CPU time for nothing.

## Emitted when the shadow direction, length or strength changed noticeably.
signal shadows_changed

const CYCLE_GROUP := &"day_night_controllers"
## Light intensity at which shadows reach their full strength.
const REFERENCE_INTENSITY := 0.7
## Shortest shadow length in pixels, so shadows never vanish at noon.
const MINIMUM_SHADOW_LENGTH := 12.0

@export_group("Time")
@export_range(0.0, 24.0, 0.05) var time_of_day: float = 9.0:
	set(value):
		time_of_day = fposmod(value, 24.0)
		update_lighting()

# Real seconds for one complete 24-hour game day.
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

## Shadows are re-projected once their angle moved by this many degrees
## (or their length or strength changed by a similar visible amount).
@export_range(0.01, 2.0, 0.01) var shadow_update_step: float = 0.2

## Direction in which shadows point, in degrees (0 = right, 90 = down).
var shadow_angle := 0.0
## 0 = no shadow (light at the horizon), 1 = full shadow.
var shadow_strength := 0.0

# Shadow length per pixel of object height: cot(light elevation) * scale.
var _shadow_length_factor := 0.0
# Values the shadows were last projected with.
var _published_angle := 0.0
var _published_factor := 0.0
var _published_strength := 0.0

@onready var _sun := get_node_or_null("SunLight") as DirectionalLight2D
@onready var _moon := get_node_or_null("MoonLight") as DirectionalLight2D
@onready var _ambient := get_node_or_null("AmbientLight") as CanvasModulate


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


## Sine of the sun elevation: 1 at noon, 0 at sunrise/sunset, -1 at midnight.
func get_sun_altitude() -> float:
	return sin((time_of_day - 6.0) * TAU / 24.0)


func get_sun_azimuth() -> float:
	return fposmod((time_of_day - 6.0) * 15.0 + orbit_rotation, 360.0)


## Shadow length in pixels for an object of the given height.
func get_shadow_length(object_height: float) -> float:
	var minimum := minf(MINIMUM_SHADOW_LENGTH, maximum_shadow_length)
	return clampf(object_height * _shadow_length_factor, minimum, maximum_shadow_length)


## Updates lights and shadow values. force = true always notifies the shadows.
func update_lighting(force := false) -> void:
	if not is_node_ready():
		return
	var altitude := get_sun_altitude()
	_update_lights(altitude)
	_update_shadow_values(altitude)
	if force or _shadow_values_moved():
		_published_angle = shadow_angle
		_published_factor = _shadow_length_factor
		_published_strength = shadow_strength
		shadows_changed.emit()


func _update_lights(altitude: float) -> void:
	if _sun == null or _moon == null or _ambient == null:
		return
	var sun_height := maxf(altitude, 0.0)
	var moon_height := maxf(-altitude, 0.0)
	_ambient.color = night_ambient.lerp(day_ambient, smoothstep(-0.15, 0.25, altitude))
	_sun.energy = sun_intensity * smoothstep(0.0, 0.25, sun_height)
	_moon.energy = moon_intensity * smoothstep(0.0, 0.25, moon_height)
	_sun.color = Color(1.0, 0.48, 0.22).lerp(
		Color(1.0, 0.96, 0.85), smoothstep(0.0, 0.6, sun_height)
	)
	_moon.color = Color(0.5, 0.64, 1.0)
	_sun.height = sun_height
	_moon.height = moon_height
	# DirectionalLight2D emits along local +Y; shadows point away from the source.
	_sun.rotation_degrees = get_sun_azimuth() + 90.0
	_moon.rotation_degrees = get_sun_azimuth() + 270.0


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


func _shadow_values_moved() -> bool:
	var step_ratio := deg_to_rad(shadow_update_step)
	if absf(angle_difference(deg_to_rad(_published_angle), deg_to_rad(shadow_angle))) >= step_ratio:
		return true
	if absf(shadow_strength - _published_strength) >= step_ratio:
		return true
	# Relative length change: the angle step in radians moves the tip by a
	# similar distance as this length change.
	var reference := maxf(absf(_published_factor), 0.001)
	return absf(_shadow_length_factor - _published_factor) / reference >= step_ratio
