@tool
extends Node2D

const CYCLE_GROUP := &"day_night_controllers"
const SHADOW_GROUP := &"projected_shadows"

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
		update_lighting()

@export_range(0.0, 1.0, 0.01) var moon_intensity: float = 0.22:
	set(value):
		moon_intensity = maxf(value, 0.0)
		update_lighting()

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
		update_lighting()

@export_range(0.1, 3.0, 0.05) var shadow_length_scale: float = 1.0:
	set(value):
		shadow_length_scale = maxf(value, 0.1)
		update_lighting()

@export_range(1.0, 512.0, 1.0) var maximum_shadow_length: float = 256.0:
	set(value):
		maximum_shadow_length = maxf(value, 1.0)
		update_lighting()


func _enter_tree() -> void:
	add_to_group(CYCLE_GROUP)


func _ready() -> void:
	update_lighting()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not cycle_running:
		return
	time_of_day += delta * 24.0 / maxf(cycle_duration, 10.0)


func get_sun_altitude() -> float:
	return sin((time_of_day - 6.0) * TAU / 24.0)


func get_sun_azimuth() -> float:
	return fposmod((time_of_day - 6.0) * 15.0 + orbit_rotation, 360.0)


func get_shadow_state(object_height: float) -> Dictionary:
	var altitude := get_sun_altitude()
	var moon_active := altitude < 0.0
	var height := absf(altitude)
	var horizon_fade := smoothstep(0.0, 0.25, height)
	var light_intensity := moon_intensity if moon_active else sun_intensity
	var reference_intensity := 0.7
	var strength := horizon_fade * clampf(light_intensity / reference_intensity, 0.0, 1.0)
	var azimuth := get_sun_azimuth() + (180.0 if moon_active else 0.0)

	# cot(elevation) gives long shadows at low light angles without tan(90).
	var horizontal := sqrt(maxf(0.0, 1.0 - height * height))
	var length := object_height * shadow_length_scale * horizontal / maxf(height, 0.001)
	return {
		"angle": fposmod(azimuth + 180.0, 360.0),
		"length": clampf(length, minf(12.0, maximum_shadow_length), maximum_shadow_length),
		"strength": strength,
	}


func update_lighting() -> void:
	if not is_inside_tree():
		return
	var sun := get_node_or_null("SunLight") as DirectionalLight2D
	var moon := get_node_or_null("MoonLight") as DirectionalLight2D
	var ambient := get_node_or_null("AmbientLight") as CanvasModulate
	if sun == null or moon == null or ambient == null:
		return

	var altitude := get_sun_altitude()
	var sun_height := maxf(altitude, 0.0)
	var moon_height := maxf(-altitude, 0.0)
	var daylight := smoothstep(-0.15, 0.25, altitude)
	ambient.color = night_ambient.lerp(day_ambient, daylight)
	sun.energy = sun_intensity * smoothstep(0.0, 0.25, sun_height)
	moon.energy = moon_intensity * smoothstep(0.0, 0.25, moon_height)
	sun.color = Color(1.0, 0.48, 0.22).lerp(
		Color(1.0, 0.96, 0.85), smoothstep(0.0, 0.6, sun_height)
	)
	moon.color = Color(0.5, 0.64, 1.0)
	sun.height = sun_height
	moon.height = moon_height
	# DirectionalLight2D emits along local +Y; shadows point away from the source.
	sun.rotation_degrees = get_sun_azimuth() + 90.0
	moon.rotation_degrees = get_sun_azimuth() + 270.0

	for shadow in get_tree().get_nodes_in_group(SHADOW_GROUP):
		if shadow.call("get_day_night_cycle") == self:
			shadow.call("update_projection")
