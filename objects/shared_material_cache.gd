class_name SharedMaterialCache
extends RefCounted
## Shared copies of object materials, one per base material and parameter set.
##
## Those values are material uniforms, not instance uniforms: instance uniforms
## live in a fixed-size buffer that holds only ~255 canvas items in the
## Compatibility renderer. Objects with equal values share one copy, so they batch.

const EDITOR_SYNC_INTERVAL_MILLISECONDS := 500

# [base material id, parameters] -> {material, base, parameters}.
static var _material_cache: Dictionary = {}
static var _last_editor_sync_milliseconds := 0
# Canvas item instance id -> the shared material apply_to() gave it.
static var _applied: Dictionary[int, Material] = {}


static func get_shared_material(base: Material, parameters: Dictionary) -> Material:
	var shader_material := base as ShaderMaterial
	if shader_material == null:
		return base
	var key := [shader_material.get_instance_id(), parameters]
	var entry: Dictionary = _material_cache.get(key, {})
	if not entry.is_empty():
		return entry.material
	_prune_unused_materials()
	var copy: ShaderMaterial = shader_material.duplicate()
	for parameter: StringName in parameters:
		copy.set_shader_parameter(parameter, parameters[parameter])
	_material_cache[key] = {"material": copy, "base": shader_material, "parameters": parameters}
	return copy


# Set on the RenderingServer only, so the saved `material` property (and the
# scene in the editor) stays untouched.
static func apply_to(canvas_item: CanvasItem, shared_material: Material) -> void:
	if shared_material != null:
		RenderingServer.canvas_item_set_material(
			canvas_item.get_canvas_item(), shared_material.get_rid()
		)
		_applied[canvas_item.get_instance_id()] = shared_material


## The material a canvas item is drawn with: its shared copy, else its own.
static func get_applied(canvas_item: CanvasItem) -> Material:
	return _applied.get(canvas_item.get_instance_id(), canvas_item.material)


# ShaderMaterial does not emit `changed` for parameter edits, so in the editor the
# copies have to be compared with their base materials.
static func sync_with_bases() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_editor_sync_milliseconds < EDITOR_SYNC_INTERVAL_MILLISECONDS:
		return
	_last_editor_sync_milliseconds = now
	for entry: Dictionary in _material_cache.values():
		_sync_copy_with_base(entry.material, entry.base, entry.parameters)


static func _prune_unused_materials() -> void:
	for key: Array in _material_cache.keys():
		var cached: ShaderMaterial = _material_cache[key].material
		# One reference is the cache's, one is `cached`.
		if cached.get_reference_count() <= 2:
			_material_cache.erase(key)


static func _sync_copy_with_base(
	copy: ShaderMaterial, base: ShaderMaterial, own_parameters: Dictionary
) -> void:
	if copy.shader != base.shader:
		copy.shader = base.shader
		for parameter: StringName in own_parameters:
			copy.set_shader_parameter(parameter, own_parameters[parameter])
	if base.shader == null:
		return
	for uniform: Dictionary in base.shader.get_shader_uniform_list():
		var parameter: StringName = uniform.name
		var value: Variant = base.get_shader_parameter(parameter)
		if not own_parameters.has(parameter) and copy.get_shader_parameter(parameter) != value:
			copy.set_shader_parameter(parameter, value)
