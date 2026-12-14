extends Node
## Built tilt (J80, feature `build_tilt`; the server's modules/build_tilt.gd decides). By Rekington. All rights reserved (private test build, see LICENSE).
##
## In the game's build mode a piece turns around its up axis (R, or the wheel). Here it can also tilt:
##   hold N (binds.gd build_tilt) + wheel           tilt forward or back (the piece's X axis), STEP_DEG a notch
##   hold N + Shift + wheel                         tilt left or right (its Z axis)
##   hold Alt as well                               FINE_DEG a notch (Alt is the game's grid snap key)
##   hold N + R (the game's rotate key)             level again
## At most max_deg from level in total (the server's figure, 45). Only kinds the server lists (shared build_tilt
## {on, max_deg, step_deg, fine_deg, ids}) tilt; for any other the wheel with N held says "That one stays level."
##
## How it reaches the game (hood_rp mod.json, patches/build_tilt_*.gd on gameplay/build_controller.gd): the floor
## basis the ghost is built with (basis_from_surface, a yaw only) becomes yaw * tilt (Basis.from_euler, order YXZ),
## and the point is lifted so the tilted box's lowest corner rests on the floor (`lift`). That pose is the ghost's,
## the game's own placement check runs on it (an oriented box, so walls still block), and the game sends it with its
## place or move RPC. Wheel and R go through rotate_step and _unhandled_input, where N held turns them into tilt.
## Tilt starts level for every new build, a new piece in hand and every cancel; moving a placed piece picks up its
## tilt (`yaw_from`). Wall and rim poses, stands and mounts are never tilted.
##
## For patches and the tester: Engine.get_meta(&"hood_rp_build_tilt") is this node.

const STEP_DEG := 5.0
const FINE_DEG := 1.0
const MAX_DEG := 45.0
const FINE_KEY := KEY_ALT
const BIND := "build_tilt"
const FLOOR_DOT := 0.6
const DENY_GAP_MS := 700
const STAYS_LEVEL := "That one stays level."

var hood
var net: Node
## x: forward or back (around the piece's X axis), y: left or right (around its Z axis); radians.
var tilt := Vector2.ZERO
## The ghost basis patch ran at least once (the find/replace on _process is in the game).
var live := false
var _lift := 0.0
var _deny_ms := -DENY_GAP_MS


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_build_tilt", self)


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_build_tilt") and Engine.get_meta(&"hood_rp_build_tilt") == self:
		Engine.remove_meta(&"hood_rp_build_tilt")


# ------------------------------------------------------------------ rules (the server's)

func rules() -> Dictionary:
	if net == null or not net.active or not net.feature_on("build_tilt"):
		return {}
	var s: Variant = net.shared("build_tilt", {})
	return s if s is Dictionary and bool((s as Dictionary).get("on", false)) else {}


func max_deg() -> float:
	return float(rules().get("max_deg", MAX_DEG))


## The server lists this piece as one that may tilt.
func allowed(item: Variant) -> bool:
	if not item is ItemData:
		return false
	return (rules().get("ids", []) as Array).has(String((item as ItemData).id))


## N is held while the game has the focus.
func holding() -> bool:
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if not binds is Object or not is_instance_valid(binds):
		return false
	return bool((binds as Object).call(&"held", BIND)) and UIManager.gameplay_has_focus()


## Total degrees from level of a tilt (the angle between the tilted up axis and straight up).
static func total_deg(t: Vector2) -> float:
	return rad_to_deg(acos(clampf(cos(t.x) * cos(t.y), -1.0, 1.0)))


# ------------------------------------------------------------------ from the build controller patches

## The wheel turned (rotate_step). True when the turn was ours (N held): the game's own turn is skipped.
func wheel(item: Variant, direction: float) -> bool:
	if not holding():
		return false
	if not live or not allowed(item):
		_deny(STAYS_LEVEL)
		return true
	var deg: float = float(rules().get("fine_deg", FINE_DEG)) if Input.is_key_pressed(FINE_KEY) \
		else float(rules().get("step_deg", STEP_DEG))
	step(1 if Input.is_action_pressed(&"sprint") else 0, deg * signf(direction))
	return true


## One step of `deg` degrees on axis 0 (forward or back) or 1 (left or right). False (and nothing changes) past
## the limit.
func step(axis: int, deg: float) -> bool:
	var next := tilt
	var rounded := snappedf(rad_to_deg(next[axis]) + deg, 0.01)
	next[axis] = deg_to_rad(rounded)
	if total_deg(next) > max_deg() + 0.01:
		_deny("Tilted too far: %d degrees at most." % int(max_deg()))
		return false
	tilt = next
	Sfx.play_ui(&"ui_hover", -20.0)
	return true


## The game's rotate key (R) while previewing. True when it was ours (N held): back to level.
func level_key(_item: Variant) -> bool:
	if not holding():
		return false
	tilt = Vector2.ZERO
	Sfx.play_ui(&"ui_click", -14.0)
	return true


func reset() -> void:
	tilt = Vector2.ZERO


## The ghost's floor basis with our tilt (unchanged off the floor, for a kind that stays level, or untilted).
func tilted(basis: Basis, normal: Vector3, item: Variant) -> Basis:
	live = true
	_lift = 0.0
	if tilt == Vector2.ZERO or normal.normalized().dot(Vector3.UP) <= FLOOR_DOT or not allowed(item):
		return basis
	var out := basis * Basis.from_euler(Vector3(tilt.x, 0.0, tilt.y))
	_lift = lift_of(out, (item as ItemData).placement_size)
	return out


## How far up the ghost's point goes so the basis `tilted` just made rests on its lowest corner.
func lift() -> Vector3:
	return Vector3.UP * _lift


## Height of a tilted placement box's lowest bottom corner below its origin (the box stands on its origin).
static func lift_of(basis: Basis, size: Vector3) -> float:
	return absf(basis.x.y) * size.x * 0.5 + absf(basis.z.y) * size.z * 0.5


## Moving a placed piece: its yaw for the game, and its tilt kept here (a kind that stays level starts level).
func yaw_from(target: Node3D, item: Variant) -> float:
	var e := target.global_basis.orthonormalized().get_euler()
	var t := Vector2(e.x, e.z)
	tilt = t if allowed(item) and total_deg(t) > 0.5 else Vector2.ZERO
	return e.y


## The HUD's build hint for the rotate key.
func rotate_label(item: Variant) -> String:
	if not allowed(item):
		return "Rotate"
	var key := "N"
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds is Object and is_instance_valid(binds):
		key = String((binds as Object).call(&"key_text", BIND))
	if tilt == Vector2.ZERO:
		return "Rotate  (hold %s: tilt)" % key
	return "Rotate  (tilt %d, %d)" % [roundi(rad_to_deg(tilt.x)), roundi(rad_to_deg(tilt.y))]


func _deny(text: String) -> void:
	Sfx.play_ui(&"ui_error", -16.0)
	var now := Time.get_ticks_msec()
	if now - _deny_ms < DENY_GAP_MS:
		return
	_deny_ms = now
	UIManager.toast(text, UIManager.ToastKind.WARN, 1.2)
