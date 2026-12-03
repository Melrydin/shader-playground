class_name WeatherCycle
extends Node
## Drives a Rain node through dry spells and showers. Each shower starts as a
## drizzle, swells to a random peak and dies away again; Rain fades every change.

signal shower_started(peak_intensity: float)
signal shower_ended

@export_node_path("Rain") var rain_path := NodePath("..")
@export var cycle_enabled: bool = true:
	set(value):
		cycle_enabled = value
		set_process(value)
## Starts with a shower instead of a dry spell.
@export var start_raining: bool = false
## Random range in seconds for each dry spell and each shower.
@export var dry_seconds := Vector2(40.0, 120.0)
@export var shower_seconds := Vector2(60.0, 180.0)
## Random range for the strongest point of each shower.
@export var peak_intensity := Vector2(0.4, 1.0)
## Share of the shower spent at the top; the rest swells up and dies away.
@export_range(0.0, 0.9, 0.05) var peak_share: float = 0.3
## Each shower picks one of these at random and takes its look, peak and
## length from it; an empty list uses the values above with Rain as it is.
@export var presets: Array[RainPreset] = []
## Intensity while a shower is just starting or ending.
@export_range(0.0, 0.5, 0.01) var drizzle_intensity: float = 0.08

var _rain: Rain
var _random := RandomNumberGenerator.new()
var _showering := false
var _phase_elapsed := 0.0
var _phase_length := 0.0
var _peak := 0.0


func _ready() -> void:
	_random.randomize()
	_rain = get_node_or_null(rain_path) as Rain
	if _rain == null:
		set_process(false)
		return
	if start_raining:
		_start_shower()
	else:
		_start_dry_spell()
	set_process(cycle_enabled)


func _process(delta: float) -> void:
	_phase_elapsed += delta
	if _phase_elapsed >= _phase_length:
		if _showering:
			_start_dry_spell()
		else:
			_start_shower()
	elif _showering:
		_rain.intensity = _get_shower_intensity(_phase_elapsed / _phase_length)


func is_showering() -> bool:
	return _showering


func _start_shower() -> void:
	_showering = true
	_phase_elapsed = 0.0
	var lengths := shower_seconds
	var peaks := peak_intensity
	if not presets.is_empty():
		var chosen := presets[_random.randi_range(0, presets.size() - 1)]
		_rain.apply_preset(chosen)
		lengths = chosen.shower_seconds
		peaks = chosen.peak_intensity
	_phase_length = maxf(_random.randf_range(lengths.x, lengths.y), 1.0)
	_peak = _random.randf_range(peaks.x, peaks.y)
	_rain.intensity = drizzle_intensity
	_rain.raining = true
	shower_started.emit(_peak)


func _start_dry_spell() -> void:
	var was_showering := _showering
	_showering = false
	_phase_elapsed = 0.0
	_phase_length = maxf(_random.randf_range(dry_seconds.x, dry_seconds.y), 1.0)
	_rain.raining = false
	if was_showering:
		shower_ended.emit()


# Rises from drizzle to the peak, holds for peak_share, then falls back.
func _get_shower_intensity(progress: float) -> float:
	var ramp := (1.0 - peak_share) * 0.5
	var strength := 1.0
	if ramp > 0.0 and progress < ramp:
		strength = progress / ramp
	elif ramp > 0.0 and progress > 1.0 - ramp:
		strength = (1.0 - progress) / ramp
	return lerpf(drizzle_intensity, _peak, smoothstep(0.0, 1.0, strength))
