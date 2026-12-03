class_name RaindropAtlas
extends RefCounted
## Every raindrop shape in one small texture: one cell per drop width and trail
## length. Rain draws each drop as one region of it, so thousands of drops cost
## one draw command each and batch together.
##
## Falling drops are not tears but buns: domed on top, flat underneath, where
## the air pushes against them. The top row catches the light.

const MAXIMUM_WIDTH := 5
const MAXIMUM_TRAIL := 16
const BUN_HEIGHT := 3
const CELL_SIZE := Vector2i(MAXIMUM_WIDTH, BUN_HEIGHT + MAXIMUM_TRAIL)
## The cell pixel that sits on the drop position: the middle of the bottom row.
const ANCHOR := Vector2i(MAXIMUM_WIDTH / 2, BUN_HEIGHT + MAXIMUM_TRAIL - 1)
const HIGHLIGHT := 0.35

var texture := ImageTexture.new()

var _built_for: Array = []


## Rebuilds the texture only when one of the values changed.
func update(color: Color, trail_opacity: float, slant: float) -> void:
	var key := [color, trail_opacity, slant]
	if key == _built_for:
		return
	_built_for = key
	var image := Image.create_empty(
		CELL_SIZE.x * (MAXIMUM_TRAIL + 1), CELL_SIZE.y * MAXIMUM_WIDTH, false, Image.FORMAT_RGBA8
	)
	for width in range(1, MAXIMUM_WIDTH + 1):
		for trail in MAXIMUM_TRAIL + 1:
			var origin := Vector2i(trail * CELL_SIZE.x, (width - 1) * CELL_SIZE.y)
			var top := _paint_bun(image, origin, width, color)
			_paint_trail(image, origin, top, trail, Color(color, color.a * trail_opacity), slant)
	texture.set_image(image)


func get_region(width: int, trail: int) -> Rect2:
	var cell := Vector2i(clampi(trail, 0, MAXIMUM_TRAIL), clampi(width, 1, MAXIMUM_WIDTH) - 1)
	return Rect2(cell * CELL_SIZE, CELL_SIZE)


# Pixel widths of each row, top to bottom.
static func get_bun_rows(width: int) -> PackedInt32Array:
	if width <= 2:
		return PackedInt32Array([width])
	if width < 5:
		return PackedInt32Array([width - 2, width])
	return PackedInt32Array([width - 2, width, width])


# Returns the y of the bun's top row inside the cell.
func _paint_bun(image: Image, origin: Vector2i, width: int, color: Color) -> int:
	var rows := get_bun_rows(width)
	var top := ANCHOR.y - rows.size() + 1
	for row in rows.size():
		var row_color := color.lightened(HIGHLIGHT) if row == 0 and rows.size() > 1 else color
		var left := ANCHOR.x - rows[row] / 2
		image.fill_rect(
			Rect2i(origin + Vector2i(left, top + row), Vector2i(rows[row], 1)), row_color
		)
	return top


# The streak leans against the fall direction, so it trails behind the drop.
func _paint_trail(
	image: Image, origin: Vector2i, top: int, length: int, color: Color, slant: float
) -> void:
	if color.a <= 0.0:
		return
	for step in range(1, length + 1):
		var x := clampi(ANCHOR.x - roundi(slant * step), 0, CELL_SIZE.x - 1)
		image.set_pixelv(origin + Vector2i(x, top - step), color)
