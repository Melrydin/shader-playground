class_name Fish
extends Node2D
## A fish below the water surface. It wanders between water spots, now and then
## touches the surface (one ring) or jumps out (rings on take-off and landing).
## Drawn as a pixel silhouette; the water layer above tints it.

const BODY_ROWS: Array[String] = [
	"#...####..",
	"##.######.",
	"##########",
	"##.######.",
	"#...####..",
]
const TAIL_ROWS: Array[String] = [
	"....####..",
	"#..######.",
	"##########",
	"#..######.",
	"....####..",
]
const TARGET_ATTEMPTS := 8
const PATH_SAMPLES := 6
const SHORE_PROBES := 8
# Size of the pixel silhouette, for the shore distance.
const SILHOUETTE_SIZE := Vector2(10.0, 5.0)
# Above the water layer and the rings while in the air.
const JUMP_Z_INDEX := 3

@export_range(4.0, 80.0, 1.0) var swim_speed: float = 18.0
@export_range(16.0, 256.0, 1.0) var wander_radius: float = 72.0
## Pixels between the fish's outline and the shore. The coast bulges a few
## pixels around the painted cells, and the rim and waves take a few more.
@export_range(0.0, 48.0, 1.0) var shore_margin: float = 10.0
@export var rest_seconds := Vector2(0.5, 3.0)
@export var surface_seconds := Vector2(5.0, 14.0)
@export_range(0.0, 1.0, 0.01) var jump_chance: float = 0.35
@export_range(0.2, 2.0, 0.05) var jump_seconds: float = 0.7
@export_range(2.0, 48.0, 1.0) var jump_height: float = 14.0
@export var underwater_color := Color(0.08, 0.12, 0.16, 0.6)
@export var jump_color := Color(0.74, 0.78, 0.8)
## Sprites facing right, drawn instead of the pixel silhouette: the first one
## below the surface, all of them in turn over the jump.
@export var frames: Array[Texture2D] = []
## Tint of the sprite below the surface; the water layer above dims it further.
@export var underwater_modulate := Color(0.8, 0.9, 0.95, 0.95)

var random := RandomNumberGenerator.new()

var _dual_grid: DualGrid
var _target := Vector2.ZERO
var _rest_left := 0.0
var _surface_left := 0.0
var _jump_elapsed := -1.0
var _jump_drift := 0.0
var _facing := 1.0
var _clock := 0.0


func _ready() -> void:
	_dual_grid = DualGrid.find_in_tree(get_tree())
	_surface_left = random.randf_range(surface_seconds.x, surface_seconds.y)
	_target = position
	_rest_left = random.randf_range(rest_seconds.x, rest_seconds.y)


func _process(delta: float) -> void:
	_clock += delta
	if is_jumping():
		_update_jump(delta)
	else:
		_swim(delta)
		_count_down_to_surface(delta)
	queue_redraw()


func _draw() -> void:
	if not frames.is_empty():
		_draw_frame()
	else:
		_draw_silhouette()


func _draw_frame() -> void:
	var texture := frames[_get_frame_index()]
	var size := texture.get_size()
	# Whole pixels on screen, wherever the fish is between them.
	var origin := (position.round() - position) - Vector2(0.0, roundf(_get_jump_lift()))
	draw_set_transform(origin, 0.0, Vector2(_facing, 1.0))
	var tint := Color.WHITE if is_jumping() else underwater_modulate
	draw_texture(texture, -(size * 0.5).floor(), tint)


func _draw_silhouette() -> void:
	var moving := is_jumping() or _rest_left <= 0.0
	var beat := 5.0 if moving else 1.5
	var rows := TAIL_ROWS if fmod(_clock * beat, 1.0) < 0.5 else BODY_ROWS
	var color := jump_color if is_jumping() else underwater_color
	var size := Vector2(rows[0].length(), rows.size())
	# Whole pixels on screen, wherever the fish is between them.
	var origin := (position.round() - position) - (size * 0.5).floor()
	origin.y -= roundf(_get_jump_lift())
	for row in rows.size():
		for column in rows[row].length():
			if rows[row][column] == "#":
				var x: float = column if _facing > 0.0 else size.x - 1.0 - column
				draw_rect(Rect2(origin + Vector2(x, row), Vector2.ONE), color)


static func is_open_water_at(dual_grid: DualGrid, world_point: Vector2, clearance: float) -> bool:
	if dual_grid == null or not dual_grid.is_water_at(world_point):
		return false
	for index in SHORE_PROBES:
		var probe := world_point + Vector2.from_angle(TAU * index / SHORE_PROBES) * clearance
		if not dual_grid.is_water_at(probe):
			return false
	return true


func is_jumping() -> bool:
	return _jump_elapsed >= 0.0


## Distance the centre keeps from the shore: half the sprite plus shore_margin.
func get_shore_clearance() -> float:
	var size := frames[0].get_size() if not frames.is_empty() else SILHOUETTE_SIZE
	return maxf(size.x, size.y) * 0.5 + shore_margin


func _swim(delta: float) -> void:
	if _rest_left > 0.0:
		_rest_left -= delta
		return
	var to_target := _target - position
	var distance := to_target.length()
	if distance < 1.0:
		_rest_left = random.randf_range(rest_seconds.x, rest_seconds.y)
		_target = _choose_target()
		return
	position += to_target / distance * minf(swim_speed * delta, distance)
	if absf(to_target.x) > 0.5:
		_facing = signf(to_target.x)


func _choose_target() -> Vector2:
	for _attempt in TARGET_ATTEMPTS:
		var direction := Vector2.from_angle(random.randf() * TAU) * Vector2(1.0, 0.6)
		var candidate := position + direction * random.randf_range(16.0, wander_radius)
		if _is_path_in_water(position, candidate):
			return candidate
	return position


func _is_path_in_water(from: Vector2, to: Vector2) -> bool:
	for sample in PATH_SAMPLES + 1:
		var point := from.lerp(to, float(sample) / PATH_SAMPLES)
		if not _is_open_water(point):
			return false
	return true


func _is_open_water(point: Vector2) -> bool:
	var parent := get_parent() as Node2D
	if parent == null:
		return false
	return is_open_water_at(_dual_grid, parent.to_global(point), get_shore_clearance())


func _count_down_to_surface(delta: float) -> void:
	_surface_left -= delta
	if _surface_left > 0.0:
		return
	_surface_left = random.randf_range(surface_seconds.x, surface_seconds.y)
	if random.randf() < jump_chance:
		_start_jump()
	else:
		WaterRipples.spawn_at(get_tree(), global_position, 0.5)


func _start_jump() -> void:
	_jump_elapsed = 0.0
	var reach := _facing * swim_speed * 1.5 * jump_seconds
	_jump_drift = reach if _is_path_in_water(position, position + Vector2(reach, 0.0)) else 0.0
	z_index = JUMP_Z_INDEX
	WaterRipples.spawn_at(get_tree(), global_position, 0.8)


func _update_jump(delta: float) -> void:
	_jump_elapsed += delta
	position.x += _jump_drift / jump_seconds * delta
	if _jump_elapsed < jump_seconds:
		return
	_jump_elapsed = -1.0
	z_index = 0
	_target = position
	WaterRipples.spawn_at(get_tree(), global_position, 1.0)


# Spread evenly over the jump, so the last frame shows the dive.
func _get_frame_index() -> int:
	if not is_jumping():
		return 0
	var progress := _jump_elapsed / jump_seconds
	return clampi(floori(progress * frames.size()), 0, frames.size() - 1)


func _get_jump_lift() -> float:
	if not is_jumping():
		return 0.0
	return sin(PI * _jump_elapsed / jump_seconds) * jump_height
