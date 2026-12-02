class_name YSortStrips
extends Node2D
## Y-sorted object container that sorts in horizontal strips.
##
## One big Y-sorted node re-sorts every object each frame, which with thousands
## of trees costs more CPU time than drawing them. At runtime this node moves its
## children into strips of strip_height pixels instead: every strip is Y-sorted on
## its own, and the strips themselves are ordered top to bottom. Every object in
## a strip lies above every object in the next one, so the draw order is the same
## as with a single Y-sort. In the editor the children stay where they are.
##
## Objects that move must stay in the strip that matches their y: add them with
## add_object(node, true) (checked every frame) or call update_object(node) after
## moving them.

@export_range(8.0, 1024.0, 1.0) var strip_height: float = 32.0

# Strip index -> strip node; _keys stays sorted and matches the child order.
var _strips: Dictionary[int, Node2D] = {}
var _keys: Array[int] = []
var _moving: Array[Node2D] = []


# Not a @tool script: in the editor the node is a plain Y-sorted container.
func _ready() -> void:
	y_sort_enabled = false
	for child in get_children():
		if child is Node2D:
			_place(child)
	set_process(false)


func _process(_delta: float) -> void:
	for index in range(_moving.size() - 1, -1, -1):
		var node := _moving[index]
		if not is_instance_valid(node):
			_moving.remove_at(index)
		else:
			update_object(node)
	set_process(not _moving.is_empty())


## Adds an object at its current position. moving = true keeps it in the right
## strip automatically while it moves.
func add_object(node: Node2D, moving := false) -> void:
	if not is_node_ready():
		add_child(node)
	else:
		_place(node)
	if moving and not _moving.has(node):
		_moving.append(node)
		set_process(true)


## Moves the object into the strip that matches its position, if it changed.
func update_object(node: Node2D) -> void:
	var strip := _get_strip(_strip_index(node))
	if node.get_parent() != strip:
		node.reparent(strip)


func _place(node: Node2D) -> void:
	var strip := _get_strip(_strip_index(node))
	if node.get_parent() == null:
		strip.add_child(node)
	else:
		node.reparent(strip)


# Strips sit at this node's origin, so a position means the same in both.
func _strip_index(node: Node2D) -> int:
	return floori(node.position.y / strip_height)


func _get_strip(key: int) -> Node2D:
	if _strips.has(key):
		return _strips[key]
	var strip := Node2D.new()
	strip.name = "Strip%d" % key
	strip.y_sort_enabled = true
	var at := _keys.bsearch(key)
	_keys.insert(at, key)
	_strips[key] = strip
	add_child(strip)
	# Strips come first and in order; objects not yet sorted follow them.
	move_child(strip, at)
	return strip
