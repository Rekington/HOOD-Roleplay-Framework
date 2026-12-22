extends Node
## The city's ATMs on an RP server (G12, Rekington 2026-12-11: "making the ATMs work for the vault system in-game,
## and displaying the number from the vault locally instead on the ATMs"). MIT License, Copyright (c) 2026 Rekington.
## Docs: docs/vault_bank.md "ATMs". Server: hood_rp_server modules/economy.gd (bank_open, bank_move).
##
## The game's ATM screen (scripts/ui/atm_window.gd, window id `atm`) shows the shared family bank, which an RP server
## keeps at $0. On an RP server our patches (hood_rp mod.json, patches/atm_vault_*.gd) make it show this player's own
## vault cash as the server holds it, and send DEPOSIT and WITHDRAW to the server as bank_move. The server checks
## everything (at an ATM or the bank, cash on you, room in your pockets, cash in your vault) and moves the money; the
## screen says Success only when the server's answer says money moved. Off an RP server none of this runs: the patch
## helpers fall back to the game's own numbers and calls.
##
## Engine meta `hood_rp_atm`, read by the patches:
##   on() -> bool                 RP is active (the ATM follows the vault)
##   bank() -> int                the vault cash the server last sent (0 until it answered)
##   known() -> bool              the server has answered since the screen opened
##   bank_text() -> String        "$N", or "..." while the server has not answered
##   room() -> int                deposit room: the RP vault has no weekly ATM cap (the Economy app has none either)
##   opened(window)               the screen opens: ask bank_open, and every POLL s while it stays open
##   confirm(window) -> bool      DEPOSIT / WITHDRAW pressed: send bank_move {dir, amount, req}, show Working...
##   timed_out(window)            the game's working timer ran out with no answer: back home, a toast
## bank_state (also read by the Economy app) carries `move` {req, dir, ok, amount, reason} after a bank_move; a `move`
## with our pending `req` ends the Working... screen: Success when ok, else back home (the server's alert says why).
##
## ATM cracking (J66, docs/atm_cracking.md, server hood_rp_server modules/atm_cracking.gd, which decides everything).
## Only while the server shares atm_cracking {on: true}: each street ATM gets the game's drill socket (so the game's
## own drill can be held up to it), its prompt names the next stage, and its screen reads OUT OF ORDER, or TAMPER ALARM
## while somebody is at it. `atm_crack` {on, stage, seconds} from the server shows the bar of our own step. On any other
## server nothing here touches an ATM.

const META := &"hood_rp_atm"
const WINDOW := &"atm"
## Real seconds between two balance requests while the screen is open (the server takes one per 0.4 s).
const POLL := 2.0
## Milliseconds the screen waits for the server's answer to a move before giving up.
const WAIT_MS := 6000
## The game's own Success time (atm_window.gd SUCCESS_MS).
const SUCCESS_MS := 700
## Milliseconds between two moves from this client (the server drops a second one within 0.4 s).
const MOVE_GAP_MS := 450
## "As much as you like": deposit room on RP (atm_window.gd caps a deposit at min(cash, room)).
const NO_CAP := 1 << 40
const NO_ANSWER := "The bank didn't answer. Try again."

## Keep the next four equal to hood_rp_server modules/atm_cracking.gd.
const TRANSPONDER := &"hood_rp_atm_transponder"
const TRANSPONDER_BASE := &"circuit_board"
const TRANSPONDER_FIELDS := {
	"display_name": "ATM Transponder",
	"description": "Cut out of a street ATM. Printer builders want these.",
	"illegal": true,
	"sell_value": 40,
	"buy_price": 0,
}
const DRILL_HOST := "HoodRpDrillHost"
const CRACK_EVERY := 1.0       # real seconds between passes over the city's ATMs
const SAME_PLACE := 0.5        # metres: the shared row belongs to this ATM
const STEP_TEXT := {"1": "PULLING THE NOTES OUT", "2": "CUTTING OUT THE BOARD", "3": "DRILLING"}
const SCREEN_IDLE := "ATM"
const SCREEN_BROKEN := "OUT OF ORDER"
const SCREEN_ALARM := "TAMPER ALARM"

var hood
var net: Node
var _state := {}          # the last bank_state with ok true
var _known := false       # an answer came since the screen opened
var _window: Object = null
var _pending := 0         # req of the move waiting for its answer, 0 when none
var _req := 0
var _last_move := -100000
var _poll_in := 0.0
## Every `move` row the server sent, newest last (the selftest reads it; at most 20 kept).
var moves: Array = []
var _step := {}           # our own running step {stage, seconds, from_ms}
var _step_hud: Control
var _step_label: Label
var _step_back: ColorRect
var _step_fill: ColorRect


## The drill's host on one ATM: the game's DrillSocket asks its parent before it lets a drill be held up.
class DrillHost extends Node3D:
	var part: Node
	var atm: Node3D

	func can_accept_drill(_player: Node) -> bool:
		return is_instance_valid(part) and String(part.call(&"drill_why", atm)) == ""

	func drill_refusal(_player: Node) -> String:
		return String(part.call(&"drill_why", atm)) if is_instance_valid(part) else ""

	func heist_site() -> StringName:
		return &""


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	register_transponder(hood)
	net.on("atm_crack", _on_step)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "atm_cracking":
			_crack_pass())
	var timer := Timer.new()
	timer.wait_time = CRACK_EVERY
	timer.autostart = true
	timer.timeout.connect(_crack_pass)
	add_child(timer)
	hood.ui.add_hud(_make_step_hud, "hood_rp")
	Engine.set_meta(META, self)
	net.on("bank_state", _on_state)
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_known = false
		_pending = 0
		_on_step({})
		_crack_pass())
	set_process(false)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ for the patches

func on() -> bool:
	return net != null and net.active


func bank() -> int:
	return maxi(0, int(_state.get("vault", 0)))


func known() -> bool:
	return _known and bool(_state.get("ok", false))


func bank_text() -> String:
	return GameState.format_money(bank()) if known() else "..."


func room() -> int:
	return NO_CAP


func opened(window: Object) -> void:
	_window = window
	_known = false
	_pending = 0
	_poll_in = POLL
	set_process(true)
	ask()


## Ask the server for the balance now (bank_open; the answer is bank_state).
func ask() -> bool:
	return net != null and net.request("bank_open", {})


func confirm(window: Object) -> bool:
	if not on():
		return false
	_window = window
	var job := String(window.get(&"_job"))
	var amount := int(window.get(&"_amount"))
	if String(window.get(&"_phase")) != "amount" or amount <= 0 or (job != "deposit" and job != "withdraw"):
		return true
	if _pending != 0 or Time.get_ticks_msec() - _last_move < MOVE_GAP_MS:
		return true   # one move at a time; the screen is already working on the last one
	if send_move(job, amount) == 0:
		hood.ui.toast(NO_ANSWER, 2)
		return true
	window.set(&"_phase", &"working")
	window.set(&"_phase_until", Time.get_ticks_msec() + WAIT_MS)
	window.call(&"_show_status", true, "Working...")
	return true


## bank_move {dir, amount, req}. Returns the req sent, 0 when nothing could be sent.
func send_move(dir: String, amount: int) -> int:
	_req += 1
	if net == null or not net.request("bank_move", {"dir": dir, "amount": amount, "req": _req}):
		return 0
	_pending = _req
	_last_move = Time.get_ticks_msec()
	return _req


func timed_out(window: Object) -> void:
	_pending = 0
	hood.ui.toast(NO_ANSWER, 2)
	window.call(&"_show_home")


# ------------------------------------------------------------------ the server's answers

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if bool(d.get("ok", false)):
		_state = d.duplicate(true)
		_known = true
	var move: Variant = d.get("move", null)
	if move is Dictionary:
		moves.append((move as Dictionary).duplicate())
		while moves.size() > 20:
			moves.pop_front()
	var win := _open_window()
	if move is Dictionary and _pending != 0 and int((move as Dictionary).get("req", 0)) == _pending:
		_pending = 0
		if win != null and String(win.get(&"_phase")) == "working":
			if bool((move as Dictionary).get("ok", false)):
				win.set(&"_phase", &"success")
				win.set(&"_phase_until", Time.get_ticks_msec() + SUCCESS_MS)
				win.call(&"_show_status", false, "Success")
			else:
				win.call(&"_show_home")   # the server's alert says why
	if win != null:
		win.call(&"_rebuild")


## The ATM screen when it is open, else null.
func _open_window() -> Object:
	if _window == null or not is_instance_valid(_window) or not bool(_window.get(&"is_open")):
		return null
	return _window


func _process(delta: float) -> void:
	_draw_step()
	if _open_window() == null or not on():
		if _step.is_empty():
			set_process(false)
		return
	_poll_in -= delta
	if _poll_in > 0.0:
		return
	_poll_in = POLL
	if _pending == 0:
		ask()


# ------------------------------------------------------------------ ATM cracking (J66): the item, the ATMs

static func register_transponder(api) -> void:
	if ItemDB.has_item(TRANSPONDER) or not ItemDB.has_item(TRANSPONDER_BASE):
		return
	api.items.derive(TRANSPONDER_BASE, TRANSPONDER, TRANSPONDER_FIELDS, "hood_rp")


func cracking_on() -> bool:
	if not on():
		return false
	var value: Variant = net.shared("atm_cracking", {})
	return value is Dictionary and bool((value as Dictionary).get("on", false))


## The server's row {at, stage, busy} of the ATM at this place, {} when it is whole.
func crack_row(at: Vector3) -> Dictionary:
	if not cracking_on():
		return {}
	var rows: Variant = (net.shared("atm_cracking", {}) as Dictionary).get("atms", [])
	if not rows is Array:
		return {}
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var p: Variant = (raw as Dictionary).get("at")
		if p is Array and (p as Array).size() == 3 \
				and at.distance_to(Vector3(float(p[0]), float(p[1]), float(p[2]))) <= SAME_PLACE:
			return raw
	return {}


## Why no drill goes on this ATM now, or "". The server checks again, with its limits.
func drill_why(atm: Node3D) -> String:
	if not cracking_on() or not is_instance_valid(atm):
		return "Not here."
	var row := crack_row(atm.global_position)
	if bool(row.get("busy", false)):
		return hood.t("Someone is already at it.")
	match int(row.get("stage", 0)):
		0:
			return hood.t("Pick the lock first.")
		1:
			return hood.t("Take the transponder out first.")
		2:
			return ""
	return hood.t("This ATM is cleaned out.")


## The prompt with a lockpick in hand at an opened ATM, or "" for the game's own words. Pure.
static func stage_prompt(row: Dictionary, tier: int) -> String:
	var stage := int(row.get("stage", 0))
	if tier <= 0 or stage <= 0:
		return ""
	if bool(row.get("busy", false)):
		return "Someone is at it"
	if stage == 1:
		return "Take the transponder" if tier >= 2 else "Needs an advanced lockpick"
	return "Drill the stockpile" if stage == 2 else "Cleaned out"


## What the machine's screen says. Pure.
static func screen_text(row: Dictionary, broken: bool) -> String:
	if bool(row.get("busy", false)):
		return SCREEN_ALARM
	return SCREEN_BROKEN if broken else SCREEN_IDLE


func _prompt(player: Node, atm: Node) -> String:
	if not is_instance_valid(atm):
		return ""
	var text := ""
	if cracking_on() and player is Player:
		var held: ItemData = ItemDB.held_lockpick(player as Player)
		var tier := 0 if held == null else maxi(1, int(held.lockpick_tier))
		text = stage_prompt(crack_row((atm as Node3D).global_position), tier)
	return hood.t(text) if text != "" else String(atm.call(&"_prompt", player))


## Once a second and on every change: dress the street ATMs, or undress them when the server has no cracking.
func _crack_pass() -> void:
	if not is_inside_tree():
		return
	var live := cracking_on()
	for node: Node in get_tree().get_nodes_in_group(&"atm"):
		var atm := node as Node3D
		if atm == null or atm.has_meta(&"prop_item_id") or atm.has_meta(&"build_ghost"):
			continue
		var host := atm.get_node_or_null(NodePath(DRILL_HOST))
		if live and host == null:
			_dress(atm)
		elif not live and host != null:
			_undress(atm, host)
		if live:
			_set_screen(atm, screen_text(crack_row(atm.global_position), bool(atm.get(&"net_broken"))))


func _dress(atm: Node3D) -> void:
	var area := atm.get_node_or_null(^"Interactable") as Interactable
	if area != null:
		area.prompt_provider = _prompt.bind(atm)
	var host := DrillHost.new()
	host.name = DRILL_HOST
	host.part = self
	host.atm = atm
	var socket := DrillSocket.new()
	socket.name = "DrillSocket"
	place_socket(atm, host, socket)
	atm.add_child(host)


func _undress(atm: Node3D, host: Node) -> void:
	atm.remove_child(host)
	host.queue_free()
	var area := atm.get_node_or_null(^"Interactable") as Interactable
	if area != null:
		area.prompt_provider = Callable(atm, &"_prompt")
	_set_screen(atm, SCREEN_IDLE)


## The game draws the ATM's idle screen once (props/atm.gd _ensure_idle_screen); a new text is drawn once too.
func _set_screen(atm: Node, text: String) -> void:
	var view := atm.get_node_or_null(^"IdleScreen") as SubViewport
	if view == null:
		return
	for child: Node in view.get_children():
		var label := child as Label
		if label == null:
			continue
		var want: String = text if text == SCREEN_IDLE else hood.t(text)
		if label.text != want:
			label.text = want
			label.modulate = UITheme.ERROR if text == SCREEN_ALARM else Color.WHITE
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
		return


## Where the drill stands. Keep equal to hood_rp_server modules/atm_cracking.gd place_socket.
static func place_socket(atm: Node3D, host: Node3D, socket: DrillSocket) -> void:
	var front := Vector3(0.0, 0.0, 1.0)
	var cam := atm.get_node_or_null(^"CameraPosition") as Node3D
	var look := atm.get_node_or_null(^"CameraFocus") as Node3D
	if cam != null and look != null:
		var out: Vector3 = cam.position - look.position
		if absf(out.x) > absf(out.z):
			front = Vector3(signf(out.x), 0.0, 0.0)
		elif out.z < 0.0:
			front = Vector3(0.0, 0.0, -1.0)
	var size := Vector3(0.8, 1.8, 0.7)
	var middle := Vector3(0.0, 0.9, 0.0)
	var body := atm.get_node_or_null(^"Shape") as CollisionShape3D
	if body != null and body.shape is BoxShape3D:
		size = (body.shape as BoxShape3D).size
		middle = body.position
	var half := absf(front.x) * size.x * 0.5 + absf(front.z) * size.z * 0.5
	socket.position = middle
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = size + Vector3(0.3, 0.2, 0.3)
	shape.shape = box
	shape.disabled = true   # only its size is read (DrillSocket.ray_hits); it must not cover the machine
	socket.add_child(shape)
	var attach := Marker3D.new()
	attach.name = "Attach"
	var into := -front
	attach.transform = Transform3D(Basis(into, Vector3.UP, into.cross(Vector3.UP)),
		front * (half + 1.4) - Vector3(0.0, middle.y, 0.0))
	socket.add_child(attach)
	host.add_child(socket)


# ------------------------------------------------------------------ ATM cracking: the bar of our own step

func _on_step(data: Variant) -> void:
	_step = {}
	if data is Dictionary and bool((data as Dictionary).get("on", false)):
		var d: Dictionary = data
		_step = {"stage": int(d.get("stage", 1)), "seconds": maxf(float(d.get("seconds", 10.0)), 1.0),
			"from_ms": Time.get_ticks_msec()}
		set_process(true)
	if is_instance_valid(_step_hud):
		_step_hud.visible = not _step.is_empty()
	_draw_step()


## The same bar as forcing a case's lock (views/cases.gd): a line and a bar at the bottom.
func _make_step_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpAtmHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -160.0
	box.offset_right = 160.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_step_label = hood.ui.text("", false)
	_step_label.name = "Line"
	_step_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_step_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_step_label)
	_step_back = ColorRect.new()
	_step_back.name = "Bar"
	_step_back.color = UITheme.PANEL_LIGHT
	_step_back.custom_minimum_size = Vector2(320, 8)
	_step_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_step_back)
	_step_fill = ColorRect.new()
	_step_fill.name = "Fill"
	_step_fill.color = UITheme.ACCENT
	_step_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_step_fill.size = Vector2(0, 8)
	_step_back.add_child(_step_fill)
	root.visible = not _step.is_empty()
	_step_hud = root
	return root


func _draw_step() -> void:
	if _step.is_empty() or not is_instance_valid(_step_hud):
		return
	var done := clampf((Time.get_ticks_msec() - int(_step["from_ms"])) / (float(_step["seconds"]) * 1000.0), 0.0, 1.0)
	_step_label.text = "%s   (%s)" % [hood.t(String(STEP_TEXT.get(str(_step["stage"]), "WORKING"))),
		hood.t("walk off to stop")]
	_step_fill.size = Vector2(_step_back.size.x * done, _step_back.size.y)
