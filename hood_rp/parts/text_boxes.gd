extends Node
## Text boxes without Godot's own right click menu (J86). MIT License, Copyright (c) 2026 Rekington.
##
## Right clicking a LineEdit or TextEdit opens the engine's edit menu (Emoji and Symbols, Cut, Copy, Paste, Text
## Writing Direction), which is not the game's look. This turns it off on every text box as it enters the tree, ours
## and the game's, so a new box needs nothing of its own. The inner box of a SpinBox is a LineEdit and enters the tree
## like any other node, so it is covered too. The keyboard (cut, copy, paste, undo, select all) is a separate setting
## (shortcut_keys_enabled) and stays as it was.
##
## A box that must have the menu can set context_menu_enabled = true in its _ready or later.


## main.gd calls this on every part; nothing is needed here.
func setup(_hood, _net) -> void:
	pass


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	_sweep(get_tree().root)


## Runs for every node in the world: type tests only, and one for anything that is not UI.
func _on_node_added(node: Node) -> void:
	if not node is Control:
		return
	if node is LineEdit:
		(node as LineEdit).context_menu_enabled = false
	elif node is TextEdit:
		(node as TextEdit).context_menu_enabled = false


## The boxes already there when the mod starts (once). Internal children too: a SpinBox's box is one.
func _sweep(from: Node) -> void:
	var left: Array[Node] = [from]
	while not left.is_empty():
		var node: Node = left.pop_back()
		_on_node_added(node)
		left.append_array(node.get_children(true))
