extends Node2D
## Stress test: a generated map (default 100 x 100 cells, about 17 % water),
## thousands of trees and heavy rain. Measures each camera zoom with VSync off and
## prints average FPS, the 99th percentile frame time and the FPS it allows.
##
## Every setting below can also be given on the command line after `--`, e.g.
## `-- trees=5000 map_width=50 rain=shower zooms=1,0.5 measure=5 day_night=0`;
## rain=none turns the rain off.

const WORLD_SCENE := preload("res://world/dual_grid.tscn")
const TREE_SCENE := preload("res://objects/tree/tree.tscn")
const RAIN_PRESET_PATH := "res://environment/rain_presets/%s.tres"
const RESULTS_PATH := "user://benchmark_results.txt"
const GRASS := Vector2i(0, 0)
const SAND := Vector2i(1, 0)
const DIRT := Vector2i(2, 0)
const WATER := Vector2i(0, 1)
# Command-line name -> property.
const ARGUMENTS := {
	"map_width": "map_width",
	"map_height": "map_height",
	"water": "water_share",
	"trees": "tree_count",
	"intensity": "rain_intensity",
	"warmup": "warmup_seconds",
	"measure": "measure_seconds",
	"seed": "random_seed",
	"fish": "fish_count",
	"reflections": "reflections_enabled",
	"leaves": "leaves_enabled",
	"day_night": "day_night_enabled",
	"day_seconds": "day_seconds",
	"start_hour": "start_hour",
}
const METRICS: Array[String] = ["render_cpu", "render_gpu", "draw_calls", "objects"]

@export_group("World")
@export_range(10, 400, 1) var map_width: int = 100
@export_range(10, 400, 1) var map_height: int = 100
@export_range(0.0, 0.9, 0.01) var water_share: float = 0.17
@export_range(0, 100000, 100) var tree_count: int = 10000
@export var random_seed: int = 1

@export_group("Rain")
## Empty: no rain.
@export var rain_preset: RainPreset = preload("res://environment/rain_presets/heavy_rain.tres")
@export_range(0.0, 1.0, 0.01) var rain_intensity: float = 1.0

@export_group("Features")
## -1 keeps the scene's fish count.
@export_range(-1, 1000, 1) var fish_count: int = -1
@export var reflections_enabled: bool = true
@export var leaves_enabled: bool = true

@export_group("Day and night")
## Off: the time stays at start_hour.
@export var day_night_enabled: bool = true
## Real seconds for one game day; 0 = the measuring time, so every view sees a
## whole day: long shadows at dawn and dusk, moonlight at night.
@export_range(0.0, 3600.0, 1.0) var day_seconds: float = 0.0
## Time of day when each view starts measuring.
@export_range(0.0, 24.0, 0.25) var start_hour: float = 6.0

@export_group("Measurement")
## One measurement per zoom; 1 = 1:1, smaller shows more of the map.
@export var view_zooms: Array[float] = [1.0, 0.5, 0.225]
@export_range(0.0, 30.0, 0.5) var warmup_seconds: float = 2.0
@export_range(1.0, 300.0, 1.0) var measure_seconds: float = 10.0

var _random := RandomNumberGenerator.new()
var _camera := Camera2D.new()
var _land_cells: Array[Vector2i] = []
var _tile_size := Vector2.ZERO
var _view_index := 0
var _elapsed := 0.0
var _last_ticks := 0
var _frame_times := PackedFloat64Array()
# Metric name -> sum over the measured frames.
var _metric_totals: Dictionary[String, float] = {}
var _report: Array[String] = []
var _rain: Rain
var _day_night: DayNightCycle


func _ready() -> void:
	_apply_command_line(OS.get_cmdline_user_args())
	_random.seed = random_seed
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var world := WORLD_SCENE.instantiate()
	_fill_world_grid(world.get_node("GridContainer/WorldGrid") as TileMapLayer)
	_plant_trees(world.get_node("ObjectContainer"))
	_set_up_features_before_start(world)
	add_child(world)
	if not _has_required_nodes(world):
		get_tree().quit(1)
		return
	_set_up_features_after_start()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	add_child(_camera)
	_camera.make_current()
	_set_up_rain(world)
	_day_night = world.find_child("DayNightCycle", true, false) as DayNightCycle
	_report.append(_get_header())
	_start_view(0)


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var frame_milliseconds := (now - _last_ticks) / 1000.0
	_last_ticks = now
	_elapsed += delta
	if _elapsed > warmup_seconds:
		_frame_times.append(frame_milliseconds)
		_add_metrics()
	if _elapsed >= warmup_seconds + measure_seconds:
		_finish_view()


func _add_metrics() -> void:
	var viewport := get_viewport().get_viewport_rid()
	var values: Array[float] = [
		RenderingServer.viewport_get_measured_render_time_cpu(viewport),
		RenderingServer.viewport_get_measured_render_time_gpu(viewport),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
	]
	for index in METRICS.size():
		_metric_totals[METRICS[index]] = _metric_totals.get(METRICS[index], 0.0) + values[index]


# Without WaterLife the run would measure no rain or fish yet still label itself
# as heavy rain, so it refuses to report anything.
func _has_required_nodes(world: Node) -> bool:
	var missing: Array[String] = []
	for node_name: String in ["Rain", "WeatherCycle", "FishSchool", "DayNightCycle"]:
		if world.find_child(node_name, true, false) == null:
			missing.append(node_name)
	if not missing.is_empty():
		push_error(
			"Benchmark aborted, the main scene lacks: %s (is WaterLife in it?)" % ", ".join(missing)
		)
	return missing.is_empty()


func _set_up_features_before_start(world: Node) -> void:
	var school := world.find_child("FishSchool", true, false) as FishSchool
	if school != null and fish_count >= 0:
		school.fish_count = fish_count
	var leaves := world.find_child("FallingLeaves", true, false) as FallingLeaves
	if leaves != null and not leaves_enabled:
		leaves.process_mode = Node.PROCESS_MODE_DISABLED
		leaves.hide()


# Reflections decide their visibility while the terrain is built.
func _set_up_features_after_start() -> void:
	if reflections_enabled:
		return
	for reflection: WaterReflection in get_tree().get_nodes_in_group(WaterReflection.GROUP):
		reflection.hide_without_water = false
		reflection.hide()


func _apply_command_line(arguments: PackedStringArray) -> void:
	for argument in arguments:
		var parts := argument.trim_prefix("--").split("=", true, 1)
		if parts.size() != 2:
			continue
		var key := parts[0]
		if key == "rain":
			rain_preset = null if parts[1] == "none" else load(RAIN_PRESET_PATH % parts[1])
		elif key == "zooms":
			view_zooms.assign(Array(parts[1].split_floats(",", false)))
		elif ARGUMENTS.has(key):
			var property: String = ARGUMENTS[key]
			set(property, type_convert(parts[1].to_float(), typeof(get(property))))
		else:
			push_warning("Unknown benchmark argument: " + argument)


func _fill_world_grid(world_grid: TileMapLayer) -> void:
	world_grid.clear()
	_tile_size = Vector2(world_grid.tile_set.tile_size)
	var lakes := _create_noise(0.06)
	var ground := _create_noise(0.04)
	var water_level := _find_water_level(lakes)
	for y in map_height:
		for x in map_width:
			var cell := Vector2i(x, y)
			var atlas := _pick_terrain(
				lakes.get_noise_2dv(cell), ground.get_noise_2dv(cell), water_level
			)
			world_grid.set_cell(cell, 0, atlas)
			if atlas != WATER:
				_land_cells.append(cell)


# The noise value below which water_share of all cells lie.
func _find_water_level(lakes: FastNoiseLite) -> float:
	if water_share <= 0.0:
		return -INF
	var values := PackedFloat32Array()
	for y in map_height:
		for x in map_width:
			values.append(lakes.get_noise_2d(x, y))
	values.sort()
	return values[mini(int(values.size() * water_share), values.size() - 1)]


func _pick_terrain(lake_value: float, ground_value: float, water_level: float) -> Vector2i:
	if lake_value < water_level:
		return WATER
	if ground_value < -0.35:
		return DIRT
	if ground_value > 0.45:
		return SAND
	return GRASS


func _create_noise(frequency: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = _random.randi()
	noise.frequency = frequency
	return noise


# The demo trees of the main scene go; the benchmark plants its own.
func _plant_trees(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.free()
	if _land_cells.is_empty():
		return
	for _index in tree_count:
		var cell := _land_cells[_random.randi_range(0, _land_cells.size() - 1)]
		var offset := Vector2(_random.randf_range(4.0, 28.0), _random.randf_range(4.0, 28.0))
		var tree := TREE_SCENE.instantiate() as Node2D
		tree.position = Vector2(cell) * _tile_size + offset
		container.add_child(tree)


func _set_up_rain(world: Node) -> void:
	var weather := world.find_child("WeatherCycle", true, false) as WeatherCycle
	if weather != null:
		weather.cycle_enabled = false
	var rain := world.find_child("Rain", true, false) as Rain
	if rain == null:
		return
	_rain = rain
	rain.fade_seconds = 0.1
	rain.raining = rain_preset != null
	if rain_preset != null:
		rain.preset = rain_preset
		rain.intensity = rain_intensity


func _start_view(index: int) -> void:
	_view_index = index
	_camera.zoom = Vector2.ONE * view_zooms[index]
	_camera.position = Vector2(map_width, map_height) * _tile_size * 0.5
	_elapsed = 0.0
	_reset_day_night()
	_frame_times.clear()
	_metric_totals.clear()
	_last_ticks = Time.get_ticks_usec()


# The warmup runs before start_hour, so the measured day starts there.
func _reset_day_night() -> void:
	_day_night.cycle_running = day_night_enabled
	_day_night.cycle_duration = _get_day_seconds()
	var warmup_hours := (
		warmup_seconds * 24.0 / _day_night.cycle_duration if day_night_enabled else 0.0
	)
	_day_night.time_of_day = start_hour - warmup_hours


# DayNightCycle runs no faster than one day in 10 seconds.
func _get_day_seconds() -> float:
	return maxf(day_seconds if day_seconds > 0.0 else measure_seconds, 10.0)


func _finish_view() -> void:
	if rain_preset != null and _rain.get_drop_instance_count() == 0:
		push_error("Benchmark aborted: rain was asked for, but no drops are drawn.")
		get_tree().quit(1)
		return
	var line := _format_result(_get_view_name(view_zooms[_view_index]), _frame_times)
	_report.append(line)
	print(line)
	if _view_index + 1 < view_zooms.size():
		_start_view(_view_index + 1)
	else:
		_write_report()
		get_tree().quit()


func _get_view_name(zoom: float) -> String:
	return "1:1" if is_equal_approx(zoom, 1.0) else "Zoom %s" % str(zoom)


func _format_result(view_name: String, frame_times: PackedFloat64Array) -> String:
	var sorted := frame_times.duplicate()
	sorted.sort()
	var total := 0.0
	for frame_time in sorted:
		total += frame_time
	var average := total / sorted.size()
	var p99 := sorted[clampi(ceili(sorted.size() * 0.99) - 1, 0, sorted.size() - 1)]
	var count := float(sorted.size())
	return (
		"| %s | %.0f | %.2f ms | %.0f | %.2f | %.2f | %.0f | %.0f | %d |"
		% [
			view_name,
			1000.0 / average,
			p99,
			1000.0 / p99,
			_metric_totals.get("render_cpu", 0.0) / count,
			_metric_totals.get("render_gpu", 0.0) / count,
			_metric_totals.get("draw_calls", 0.0) / count,
			_metric_totals.get("objects", 0.0) / count,
			sorted.size(),
		]
	)


func _get_header() -> String:
	var size := DisplayServer.window_get_size()
	var rain_name := rain_preset.display_name if rain_preset != null else "no rain"
	var day_text := (
		"day/night: one day in %.0f s from %.1f h" % [_get_day_seconds(), start_hour]
		if day_night_enabled
		else "day/night off at %.1f h" % start_hour
	)
	var setup := (
		"Benchmark: %d x %d cells, %.0f %% water, %d trees, %s at %.2f, %s, %d x %d, VSync off, %s"
		% [
			map_width,
			map_height,
			water_share * 100.0,
			tree_count,
			rain_name,
			rain_intensity,
			day_text,
			size.x,
			size.y,
			RenderingServer.get_video_adapter_name(),
		]
	)
	return (
		setup
		+ (
			"\n| View | Avg FPS | p99 frame time | p99 FPS | Render CPU ms"
			+ " | GPU ms | Draw calls | Objects | Frames |\n|---|---:|---:|---:|---:|---:|---:|---:|---:|"
		)
	)


func _write_report() -> void:
	var text := "\n".join(_report)
	var file := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(text + "\n")
	print(text)
	print("Saved to ", ProjectSettings.globalize_path(RESULTS_PATH))
