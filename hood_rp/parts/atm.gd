extends Node
## The city's ATMs on an RP server (G12, Rekington 2026-12-11: "making the ATMs work for the vault system in-game,
## and displaying the number from the vault locally instead on the ATMs"). Copyright (c) 2026 Rekington.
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


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("bank_state", _on_state)
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_known = false
		_pending = 0)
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
	if _open_window() == null or not on():
		set_process(false)
		return
	_poll_in -= delta
	if _poll_in > 0.0:
		return
	_poll_in = POLL
	if _pending == 0:
		ask()
