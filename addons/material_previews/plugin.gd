@tool
extends EditorPlugin

const MaterialPreview = preload("res://addons/material_previews/material_preview.gd")

var _inspector_plugin: PreviewInspector


func _enter_tree() -> void:
	_inspector_plugin = PreviewInspector.new()
	add_inspector_plugin(_inspector_plugin)


func _exit_tree() -> void:
	remove_inspector_plugin(_inspector_plugin)


class PreviewInspector extends EditorInspectorPlugin:
	func _can_handle(object: Object) -> bool:
		return object is ShaderMaterial and object.shader != null and MaterialPreview.supports(object.shader)

	func _parse_begin(object: Object) -> void:
		var preview := MaterialPreview.new()
		preview.name = "ShaderPreview"
		preview.source_material = object as ShaderMaterial
		add_custom_control(preview)
