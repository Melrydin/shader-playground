class_name RainPreset
extends Resource
## A kind of rain: how dense, how strong and how the drops look. Set one on
## Rain, or give WeatherCycle a list to pick one per shower.

@export var display_name: String = ""
@export_range(0, 8000, 10) var maximum_drops: int = 700
## Strongest point of a shower, picked at random in this range.
@export var peak_intensity := Vector2(0.4, 1.0)
## Shower length in seconds, picked at random in this range.
@export var shower_seconds := Vector2(60.0, 180.0)
@export_range(0.0, 1.0, 0.01) var gust_strength: float = 0.45

@export_group("Drops")
@export_range(50.0, 1500.0, 10.0) var fall_speed: float = 420.0
## Width in pixels for the smallest and the biggest drop (3 and up are buns).
@export var drop_width := Vector2(1.0, 4.0)
## Length of the faint streak above each drop, and how visible it is (0 = none).
@export var drop_length := Vector2(2.0, 8.0)
@export_range(0.0, 1.0, 0.01) var trail_opacity: float = 0.2
@export var drop_color := Color(0.78, 0.85, 0.94, 0.6)

@export_group("Rings")
@export var ring_radius := Vector2(1.0, 4.0)
@export var ring_seconds := Vector2(0.3, 0.75)
