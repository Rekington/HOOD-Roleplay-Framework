extends Node
## Works around a HOOD Mod Loader v0.9-Wave join hang (found 2026-12-07, cycle 0).
##
## When you join a server whose world has no character for you yet, the game opens its character creator. The
## loader's join screen (a CanvasLayer on layer 120 that blocks the mouse) stays on top of it until your character
## exists, but your character only exists once you finish the creator, so the join hangs on "Waiting for your
## character".
##
## This node hides the join screen while the character creator is open. Once the character exists, the loader closes
## its join screen as it normally does. This node does nothing on a dedicated server and nothing once the loader is
## fixed: it only acts when both windows are on screen at the same time.
##
## Only the community loader has HoodJoinScreen. On the game's built-in mod loader (HOOD 0.14.38) the path never
## exists, so this node only polls and does nothing. Kept for players still on the community loader; remove it once
## they are no longer supported.

const JOIN_SCREEN := ^"/root/HoodModLoader/HoodJoinScreen"
const CREATOR := &"character_creator"
const CHECK_EVERY := 0.25

var _wait := 0.0


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = CHECK_EVERY
	var screen := get_node_or_null(JOIN_SCREEN) as CanvasLayer
	if screen == null or not screen.visible:
		return
	if _creator_open():
		screen.visible = false


func _creator_open() -> bool:
	if UIManager == null or not UIManager.has_method(&"find_window"):
		return false
	var window = UIManager.find_window(CREATOR)
	return window != null and bool(window.get(&"is_open"))
