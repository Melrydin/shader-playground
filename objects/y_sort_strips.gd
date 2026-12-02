class_name YSortStrips
extends Node2D
## Y-sorted object container that sorts in horizontal strips at runtime.
##
## One big Y-sorted node re-sorts every object each frame, which with thousands
## of trees costs more CPU time than drawing them. Each strip is Y-sorted on its
## own and the strips are ordered top to bottom; every object in a strip lies above
## every object in the next one, so the draw order stays the same.
##
## Moving objects must change strips with their y: add them with
## add_object(node, true), or call update_object(node) after moving them.

@export_range(8.0, 1024.0, 1.0) var strip_height: float = 32.0

var _strips: Dictionary[int, Node2D] = {}
# Sorted, and matches the order of the strip children.
var _strip_keys: Array[int] = []
var _moving_objects: Array[Node2D] = []


# Not a @tool script: in the editor the node stays a plain Y-sorted container.
func _ready() -> void:
	y_sort_enabled = false
	for child in get_children():
		if child is Node2D:
			_place_in_strip(child)
	set_process(false)


func _process(_delta: float) -> void:
	for index in range(_moving_objects.size() - 1, -1, -1):
		var moving_object := _moving_objects[index]
		if is_instance_valid(moving_object):
			update_object(moving_object)
		else:
			_moving_objects.remove_at(index)
	set_process(not _moving_objects.is_empty())


func add_object(node: Node2D, moving := false) -> void:
	# Before _ready() the node is sorted into its strip together with the others.
	if is_node_ready():
		_place_in_strip(node)
	else:
		add_child(node)
	if moving and not _moving_objects.has(node):
		_moving_objects.append(node)
		set_process(true)


func update_object(node: Node2D) -> void:
	var strip := _get_strip(_get_strip_key(node))
	if node.get_parent() != strip:
		node.reparent(strip)


func _place_in_strip(node: Node2D) -> void:
	var strip := _get_strip(_get_strip_key(node))
	if node.get_parent() == null:
		strip.add_child(node)
	else:
		node.reparent(strip)


# Strips sit at this node's origin, so a position means the same in both.
func _get_strip_key(node: Node2D) -> int:
	return floori(node.position.y / strip_height)


func _get_strip(key: int) -> Node2D:
	if _strips.has(key):
		return _strips[key]
	var strip := Node2D.new()
	strip.name = "Strip%d" % key
	strip.y_sort_enabled = true
	var index := _strip_keys.bsearch(key)
	_strip_keys.insert(index, key)
	_strips[key] = strip
	add_child(strip)
	# Strips come first and in order; objects not sorted yet follow them.
	move_child(strip, index)
	return strip
