@tool
extends TextureRect

const SHORE_BANK := "res://water/shore_bank.gdshader"
const FOLIAGE_WIND := "res://objects/wind/foliage_wind.gdshader"
const PROJECTED_SHADOW := "res://objects/shadow/projected_shadow.gdshader"
const PREVIEW_SIZE := Vector2i(256, 128)
const GRASS = preload("res://terrain/textures/gras.png")
const TREE = preload("res://objects/tree/tree.png")
const TREE_FOOT := Vector2(46.5, 95.5)

var source_material: ShaderMaterial
var _sprite: Sprite2D
var _stock_preview: Control


static func supports(shader: Shader) -> bool:
	return shader.resource_path in [SHORE_BANK, FOLIAGE_WIND, PROJECTED_SHADOW]


func _ready() -> void:
	custom_minimum_size.y = PREVIEW_SIZE.y
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
	texture_filter = TEXTURE_FILTER_NEAREST
	mouse_filter = MOUSE_FILTER_IGNORE

	var viewport := SubViewport.new()
	viewport.world_2d = World2D.new()
	viewport.size = PREVIEW_SIZE
	viewport.transparent_bg = true
	viewport.gui_disable_input = true
	add_child(viewport)
	texture = viewport.get_texture()

	var shader_path := source_material.shader.resource_path
	if shader_path != FOLIAGE_WIND:
		var ground := TextureRect.new()
		ground.texture = GRASS
		ground.texture_filter = TEXTURE_FILTER_NEAREST
		ground.expand_mode = EXPAND_IGNORE_SIZE
		ground.stretch_mode = STRETCH_TILE
		ground.size = PREVIEW_SIZE
		viewport.add_child(ground)

	if shader_path == SHORE_BANK:
		var bank := ColorRect.new()
		bank.size = PREVIEW_SIZE
		bank.material = source_material
		viewport.add_child(bank)
	else:
		_sprite = Sprite2D.new()
		_sprite.texture = TREE
		_sprite.texture_filter = TEXTURE_FILTER_NEAREST
		_sprite.centered = false
		_sprite.position = Vector2(112, 52) if shader_path == PROJECTED_SHADOW else Vector2(128, 112)
		viewport.add_child(_sprite)
		_update_sprite_material()

		var history := EditorInterface.get_editor_undo_redo()
		history.history_changed.connect(_update_sprite_material)
		history.version_changed.connect(_update_sprite_material)

	_hide_stock_preview.call_deferred()


func _exit_tree() -> void:
	if is_instance_valid(_stock_preview):
		_stock_preview.show()


func _update_sprite_material() -> void:
	var sample := source_material.duplicate() as ShaderMaterial
	var sprite_size := TREE.get_size()
	var pivot := TREE_FOOT / sprite_size
	var configured_pivot: Variant = source_material.get_shader_parameter("wind_pivot")
	if configured_pivot is Vector2:
		pivot = configured_pivot
	_sprite.offset = -pivot * sprite_size
	sample.set_shader_parameter("wind_pivot", pivot)
	sample.set_shader_parameter("wind_texture_size", sprite_size)
	_sprite.material = sample


func _hide_stock_preview() -> void:
	# The built-in MaterialEditor is a sibling of controls injected by inspector plugins.
	for sibling in get_parent().get_children():
		if sibling.get_class() == "MaterialEditor" and sibling.visible:
			_stock_preview = sibling
			_stock_preview.hide()
			break
