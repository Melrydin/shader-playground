@tool
class_name WaterReflection
extends Sprite2D
## Mirror image of a world object on the water, flipped at its foot pixel.
##
## Takes foot pixel and wind from the sibling ProjectedShadow, so reflection,
## sprite and shadow sway together. The shader shows it only on water; objects
## without water below them hide the reflection and cost nothing to draw.

const GROUP := &"water_reflections"
# Rows the shader may shift the image sideways, in pixels.
const MAXIMUM_WAVE_SHIFT := 6.0
const WATER_PROBE_STEP := 8.0

@export_node_path("ProjectedShadow") var shadow_path := NodePath("../ProjectedShadow")
## Off for moving objects: they may walk up to water later.
@export var hide_without_water: bool = true:
	set(value):
		hide_without_water = value
		update_water_visibility()

## Pixels below the foot after which the reflection has faded out.
@export_range(8.0, 512.0, 1.0) var reflection_length: float = 110.0:
	set(value):
		reflection_length = maxf(value, 8.0)
		refresh()

var _shadow: ProjectedShadow
var _applied_values: Array = []
# Holds the shared copy so the cache can tell it is still in use.
var _shared_material: Material


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_shadow = get_node_or_null(shadow_path) as ProjectedShadow
	if _shadow == null:
		return
	_shadow.refreshed.connect(refresh)
	refresh()


func refresh() -> void:
	if _shadow == null or _shadow.foot_anchor == Vector2.INF:
		return
	texture = _shadow.texture
	centered = false
	offset = -_shadow.foot_anchor
	transform = _shadow.transform
	var parameters := _shadow.wind_parameters.duplicate()
	parameters["reflection_length"] = reflection_length
	var values := [parameters, _shadow.wind_padding]
	if values == _applied_values:
		return
	_applied_values = values
	_shared_material = SharedMaterialCache.get_shared_material(material, parameters)
	SharedMaterialCache.apply_to(self, _shared_material)
	_apply_culling_rect()
	update_water_visibility()


func update_water_visibility() -> void:
	if Engine.is_editor_hint() or not hide_without_water:
		visible = true
		return
	var dual_grid := DualGrid.find_in_tree(get_tree()) if is_inside_tree() else null
	if dual_grid != null and dual_grid.is_node_ready():
		visible = _has_water_below(dual_grid)


func _get_reflection_rect() -> Rect2:
	var padding := _shadow.wind_padding + MAXIMUM_WAVE_SHIFT
	var anchor := _shadow.foot_anchor
	var widest := maxf(anchor.x, texture.get_size().x - anchor.x) + padding
	var depth := minf(anchor.y + _shadow.wind_padding, reflection_length)
	return Rect2(-widest, 0.0, widest * 2.0, depth)


# The mirrored image lies below the foot, outside the sprite rect the CPU culls by.
func _apply_culling_rect() -> void:
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, _get_reflection_rect())


func _has_water_below(dual_grid: DualGrid) -> bool:
	var rect := _get_reflection_rect()
	var columns := ceili(rect.size.x / WATER_PROBE_STEP)
	var rows := ceili(rect.size.y / WATER_PROBE_STEP)
	for row in range(rows + 1):
		for column in range(columns + 1):
			var local := rect.position + Vector2(column, row) * WATER_PROBE_STEP
			if dual_grid.is_water_at(to_global(local.min(rect.end))):
				return true
	return false
