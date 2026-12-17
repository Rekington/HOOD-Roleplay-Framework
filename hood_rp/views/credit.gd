extends Node
## Loans on this client (J52; server hood_rp_server/modules/credit.gd, docs/credit.md). By Rekington. All rights reserved (private test build, see LICENSE).
## Shows and asks only: the server has the loans, the terms, the money and the record. Not on one of our servers, or with
## `credit` off: no Loans button, no entry in the Z menu and no window.
##
## - Economy, Agreements, Loans (views/bank_app.gd mode "credit" draws what fill() puts there): "" is four buttons, "bank"
##   (what the bank looks at), "owe" and "lent" (a row per loan; one is "loan": pay once, pay it all, or for the lender one
##   payment got by hand, let it go; each asks for a second press), "record" (your own).
## - Z menu, at a player: OFFER A LOAN, SEE LOAN RECORD.
## - Two windows. MINE: the bank's terms at the clerk (credit_open), the offer you write, the wait for their answer, the record
##   somebody showed you. ASKED: an offer to you, or somebody asking for your record. Closing ASKED is a no.
##
## Messages: credit {op, ...} and the answers, see modules/credit.gd.
## Hooks: Engine.get_meta(&"hood_rp_credit"): open(), back(), key(), part(), fill(entry, refresh) for bank_app.gd.
## Pieces used: views/phone_row.gd (the phone's kit); hood.ui.window, open, close, text, title, rule, button;
## UIManager.find_window; GameState.format_money; PhoneWindow.DIM.

const META := &"hood_rp_credit"
const FEATURE := "credit"
const MINE := &"hood_rp_loan"
const ASKED := &"hood_rp_loan_ask"
const POLL_MS := 4000
const CONFIRM_MS := 4000
const GOOD := Color(0.36, 0.86, 0.46)
const BAD := Color(0.93, 0.36, 0.30)
const OWED := Color(0.98, 0.80, 0.16)
const PLAIN := Color(0.92, 0.92, 0.86)
## stage -> [for the borrower, colour, for the lender]
const STAGES := {"ok": ["On time", GOOD, "On time"], "due": ["Payment due", OWED, "Payment due"],
	"late": ["Late", BAD, "They are late"], "closed": ["Closed, still owed", BAD, "Closed"]}
const RECORD_WORDS := {"kept": ["Kept", GOOD], "early": ["Paid early", GOOD], "late": ["Paid, but late", OWED],
	"missed": ["Missed payment", BAD], "closed": ["Closed by the bank", BAD], "forgiven": ["Let go", PLAIN]}

var hood
var net: Node
var _Row: GDScript                # phone_row.gd, the phone's kit
var _state := {}               # the last credit_state
var _held := false             # tester: made-up answers, nothing is sent
var _asked_ms := -POLL_MS
var _screen := ""              # "", "bank", "owe", "lent", "loan", "record"
var _loan_id := ""
var _confirm := ""
var _confirm_ms := 0
var _mine := {}                # what MINE shows: {view: "bank" | "lend" | "wait" | "record", ...}
var _ask_view := {}            # what ASKED shows: {view: "offer" | "ask", id, face, ...}
var _mine_box: VBoxContainer
var _ask_box: VBoxContainer
var _form := {}                # the offer being written: field -> text
var _sum: Label                # what they pay back, under the offer


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	hood.ui.window(MINE, "Loan", _build_mine,
		{"width": 440, "on_open": func(_w: Node) -> void: _draw_mine(), "on_close": _on_mine_close})
	hood.ui.window(ASKED, "Loan", _build_asked,
		{"width": 440, "on_open": func(_w: Node) -> void: _draw_asked(), "on_close": _on_asked_close})
	net.on("credit_state", _on_state)
	net.on("credit_result", _on_result)
	net.on("credit_open", func(_d: Variant) -> void:
		if on():
			_show_mine({"view": "bank", "pick": 0, "why": ""}))
	net.on("credit_offer", _on_asked.bind("offer"))
	net.on("credit_ask", _on_asked.bind("ask"))
	net.on("credit_closed", _on_closed)
	net.on("credit_record", func(d: Variant) -> void:
		if on() and d is Dictionary:
			_show_mine({"view": "record", "face": str((d as Dictionary).get("face", "")),
				"record": (d as Dictionary).get("record", {})}))
	net.shared_changed.connect(func(which: String, _value: Variant) -> void:
		if which == "features":
			_register_menu())
	net.active_changed.connect(func(_active: bool) -> void:
		_state = {}
		_mine = {}
		_ask_view = {}
		hood.ui.close(MINE)
		hood.ui.close(ASKED)
		_register_menu())
	_register_menu.call_deferred()   # views/interact.gd loads after this file


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## Is there a Loans part at all on this server?
func on() -> bool:
	return _held or (net != null and net.active and net.feature_on(FEATURE))


func _register_menu() -> void:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if not menu is Object or not is_instance_valid(menu) or not (menu as Object).has_method(&"add"):
		return
	if not net.active or not net.feature_on(FEATURE):
		(menu as Object).call(&"remove", "loan_offer")
		(menu as Object).call(&"remove", "loan_record")
		return
	(menu as Object).call(&"add", "loan_offer", {"label": "OFFER A LOAN", "who": "player", "order": 52, "feature": FEATURE,
		"run": func(peer: int) -> void: _show_mine({"view": "lend", "to": peer, "why": ""})})
	(menu as Object).call(&"add", "loan_record", {"label": "SEE LOAN RECORD", "who": "player", "order": 54, "feature": FEATURE,
		"run": func(peer: int) -> void: _send({"op": "ask", "to": peer})})


func _send(data: Dictionary) -> void:
	if not _held:
		net.request("credit", data)


func _money(amount: int) -> String:
	return GameState.format_money(amount)


# ------------------------------------------------------------------ the server's answers

func _on_state(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	var before: Variant = _state.get("bank")
	_state = data
	if String(_mine.get("view", "")) == "bank" and _state.get("bank") != before and _is_open(MINE):
		_draw_mine()


func _on_result(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	var d: Dictionary = data
	var ok := bool(d.get("ok", false))
	var view := String(_mine.get("view", ""))
	match str(d.get("op", "")):
		"bank":
			if view == "bank" and ok:
				_close_mine()
			elif view == "bank":
				_mine["why"] = str(d.get("text", ""))
				_mine["pick"] = 0
				_draw_mine()
		"offer":
			if view == "lend":
				_mine["why"] = "" if ok else str(d.get("text", ""))
				if ok:
					_mine["view"] = "wait"
				_draw_mine()


func _on_asked(data: Variant, view: String) -> void:
	if _held or not on() or not data is Dictionary:
		return
	_ask_view = (data as Dictionary).duplicate(true)
	_ask_view["view"] = view
	if _is_open(ASKED):
		_draw_asked()
	else:
		hood.ui.open(ASKED)


## A question or an offer is over, for both of them. why "": it was answered.
func _on_closed(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	var why := str((data as Dictionary).get("why", ""))
	if str(_ask_view.get("id", "")) == str((data as Dictionary).get("id", "")) and not _ask_view.is_empty():
		_ask_view = {}
		hood.ui.close(ASKED)
	if String(_mine.get("view", "")) == "wait":
		if why == "":
			_close_mine()
		else:
			_mine["view"] = "lend"   # what was written is still there
			_mine["why"] = why
			_draw_mine()


# ------------------------------------------------------------------ the phone: Economy, Agreements, Loans

## Agreements opened Loans: its first screen.
func open() -> void:
	_screen = ""
	_confirm = ""
	_ask_state()


func _ask_state() -> void:
	if net.active and net.feature_on(FEATURE) and not _held:
		_asked_ms = Time.get_ticks_msec()
		net.request("credit", {"op": "state"})


## One screen back. False: that was the first one.
func back() -> bool:
	_confirm = ""
	if _screen == "":
		return false
	_screen = String(_loan(_loan_id).get("side", "")) if _screen == "loan" else ""
	return true


## What the screen shows, to draw it again only when that changes. bank_app.gd asks this while Economy is open, so this is
## also where a new answer is asked for and where a question nobody answered ends.
func key() -> Array:
	if Time.get_ticks_msec() - _asked_ms > POLL_MS:
		_ask_state()
	if _confirm != "" and Time.get_ticks_msec() > _confirm_ms:
		_confirm = ""
	return [on(), _screen, _loan_id, _confirm, _state.duplicate(true)]


## The line on the Loans button in Agreements.
func part() -> Array:
	var owed := 0
	var late := false
	for l: Dictionary in _loans("owe"):
		owed += int(l.get("owed", 0))
		late = late or ["late", "closed"].has(str(l.get("stage", "")))
	if owed > 0:
		return [_money(owed), BAD if late else OWED]
	var out := _total("lent")
	return [hood.t("%s lent") % _money(out), GOOD] if out > 0 else [hood.t("None"), PhoneWindow.DIM]


func fill(entry: Dictionary, refresh: Callable) -> void:
	var list: VBoxContainer = entry["list"]
	if not bool(_state.get("ok", false)):
		list.add_child(_Row.para(str(_state.get("reason", hood.t("Asking...") if on()
			else hood.t("No loans on this server yet.")))))
		return
	match _screen:
		"bank":
			_fill_bank(entry, refresh)
		"owe":
			_fill_loans(entry, "owe", refresh)
		"lent":
			_fill_loans(entry, "lent", refresh)
		"loan":
			_fill_loan(entry, refresh)
		"record":
			_Row.set_header(entry["head"], hood.t("Your loan record"))
			for line: Array in _record_lines(_dict("record")):
				list.add_child(_Row.row(String(line[0]), String(line[1]), line[2], Callable(), String(line[3])))
			list.add_child(_Row.para(hood.t("A lender sees this only with your yes."), PhoneWindow.DIM))
		_:
			_fill_front(list, refresh)


func _dict(which: String) -> Dictionary:
	return _state[which] if _state.get(which) is Dictionary else {}


## side: "owe" or "lent".
func _loans(side: String) -> Array:
	var rows: Variant = _state.get("loans", [])
	return (rows as Array).filter(func(l: Variant) -> bool:
		return l is Dictionary and str((l as Dictionary).get("side", "")) == side) if rows is Array else []


func _loan(id: String) -> Dictionary:
	for l: Dictionary in _loans("owe") + _loans("lent"):
		if str(l.get("id", "")) == id:
			return l
	return {}


func _total(side: String) -> int:
	var sum := 0
	for l: Dictionary in _loans(side):
		sum += int(l.get("owed", 0))
	return sum


func _go(screen: String, id: String, refresh: Callable) -> void:
	_screen = screen
	_loan_id = id
	_confirm = ""
	_ask_state()
	refresh.call()


func _fill_front(list: VBoxContainer, refresh: Callable) -> void:
	var owed := _total("owe")
	var lent := _total("lent")
	var limit := int(_dict("bank").get("limit", 0))
	var record := _dict("record")
	var bad := int(record.get("missed", 0)) + int(record.get("closed", 0))
	list.add_child(_Row.grid([
		{"id": "Loan_owe", "title": hood.t("You owe"), "press": _go.bind("owe", "", refresh),
			"parts": [[_money(owed) if owed > 0 else hood.t("Nothing"), OWED if owed > 0 else PhoneWindow.DIM]]},
		{"id": "Loan_lent", "title": hood.t("You lent"), "press": _go.bind("lent", "", refresh),
			"parts": [[_money(lent) if lent > 0 else hood.t("Nothing"), GOOD if lent > 0 else PhoneWindow.DIM]]},
		{"id": "Loan_bank", "title": hood.t("Bank loan"), "press": _go.bind("bank", "", refresh),
			"parts": [[hood.t("Up to %s") % _money(limit) if limit > 0 else hood.t("Not now"),
				GOOD if limit > 0 else PhoneWindow.DIM]]},
		{"id": "Loan_record", "title": hood.t("Your record"), "press": _go.bind("record", "", refresh),
			"parts": [[hood.t("%d missed") % bad if bad > 0 else hood.t("Clean"), BAD if bad > 0 else GOOD]]},
	], {"columns": 2}))


## What the bank looks at, and how far along it is. Borrowing itself is at the counter.
func _fill_bank(entry: Dictionary, _refresh: Callable) -> void:
	var list: VBoxContainer = entry["list"]
	_Row.set_header(entry["head"], hood.t("Bank loan"))
	var bank := _dict("bank")
	var limit := int(bank.get("limit", 0))
	if limit > 0:
		list.add_child(_Row.row(hood.t("You can borrow"), _money(limit), GOOD, Callable(), hood.t("Ask the clerk at the bank.")))
	else:
		list.add_child(_Row.row(hood.t("No loan now"), "", PLAIN, Callable(), hood.t(str(bank.get("why", "")))))
	list.add_child(_Row.head(hood.t("What the bank looks at")))
	for line: Array in [["Time in the city", "city", "city_need", "%d of %d h"], ["City job pay", "pay", "pay_need", ""]]:
		var have := int(bank.get(line[1], 0))
		var need := int(bank.get(line[2], 0))
		var value: String = _money(have) if String(line[3]) == "" else hood.t(String(line[3])) % [have, need]
		list.add_child(_Row.row(hood.t(String(line[0])), value, GOOD if have >= need else OWED, Callable(),
			hood.t("%s needed") % _money(need) if String(line[3]) == "" and have < need else ""))
	list.add_child(_Row.row(hood.t("Bills paid"), str(int(bank.get("bills", 0)))))
	list.add_child(_Row.row(hood.t("Cars paid off"), str(int(bank.get("finance", 0)))))
	list.add_child(_Row.row(hood.t("Bank loans kept"), str(int(_dict("record").get("kept_bank", 0)))))


func _fill_loans(entry: Dictionary, side: String, refresh: Callable) -> void:
	var list: VBoxContainer = entry["list"]
	_Row.set_header(entry["head"], hood.t("You owe") if side == "owe" else hood.t("You lent"))
	var rows := _loans(side)
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("You owe nobody.") if side == "owe"
			else hood.t("Nobody owes you. Offer a loan face to face.")))
	for l: Dictionary in rows:
		var stage: Array = STAGES.get(str(l.get("stage", "")), STAGES["ok"])
		var line: Control = _Row.row(str(l.get("name", "")), _money(int(l.get("owed", 0))), stage[1],
			_go.bind("loan", str(l.get("id", "")), refresh), hood.t(String(stage[0 if side == "owe" else 2])))
		line.set_meta(&"rp_row", "loan")
		list.add_child(line)


func _fill_loan(entry: Dictionary, refresh: Callable) -> void:
	var list: VBoxContainer = entry["list"]
	var l := _loan(_loan_id)
	if l.is_empty():
		_Row.set_header(entry["head"], hood.t("Loans"))
		list.add_child(_Row.para(hood.t("That loan is paid off.")))
		return
	_Row.set_header(entry["head"], str(l.get("name", "")))
	var mine := str(l.get("side", "")) == "owe"
	var stage := str(l.get("stage", ""))
	var kind := str(l.get("kind", ""))
	var row: Array = STAGES.get(stage, STAGES["ok"])
	var minutes := int(l.get("minutes", 0))
	var note: String = hood.t("Next payment in %d min") % minutes
	if stage == "late":
		note = hood.t("%d min until the bank closes it") % minutes if kind == "bank" else hood.t("%d missed") % int(l.get("behind", 0))
	elif stage == "closed":
		note = hood.t("No new loan until it is paid")
	list.add_child(_Row.row(hood.t("Payments"), hood.t(String(row[0 if mine else 2])), row[1], Callable(), note))
	var owed := int(l.get("owed", 0))
	var next := int(l.get("next", 0))
	list.add_child(_Row.row(hood.t("Still owed"), _money(owed), OWED, Callable(),
		hood.t("%d of %d payments left") % [int(l.get("payments", 0)), int(l.get("count", 0))]))
	list.add_child(_Row.row(hood.t("Lent"), _money(int(l.get("amount", 0))), PLAIN, Callable(),
		hood.t("Charge %s, one payment every %d min") % [_money(int(l.get("charge", 0))), int(l.get("every", 0))]))
	if mine:
		if owed > next:
			_step(list, "pay", hood.t("Pay %s now") % _money(next), hood.t("Pay %s?") % _money(next), next, refresh)
		_step(list, "all", hood.t("Pay it all off"), hood.t("Pay %s?") % _money(owed), owed, refresh)
		list.add_child(_Row.para(hood.t("From your pocket cash.") if kind == "player" else hood.t("From your bank account."),
			PhoneWindow.DIM))
	elif kind == "player":
		_step(list, "got", hood.t("I got %s by hand") % _money(next), hood.t("Mark %s paid?") % _money(next), next, refresh)
		_step(list, "forgive", hood.t("Let it go"), hood.t("Let %s go?") % _money(owed), owed, refresh)
		list.add_child(_Row.para(hood.t("Late payments are yours to chase."), PhoneWindow.DIM))
	if mine:
		list.add_child(_Row.para(hood.t("Time counts only while you're in the city."), PhoneWindow.DIM))


## A button that does something: the first press asks, the second sends the amount that was shown.
func _step(list: VBoxContainer, op: String, text: String, question: String, amount: int, refresh: Callable) -> void:
	var mark := "%s:%s:%d" % [op, _loan_id, amount]
	var id := _loan_id
	var press := func() -> void:
		if _confirm == mark:
			_confirm = ""
			_send({"op": op, "id": id, "amount": amount})
		else:
			_confirm = mark
			_confirm_ms = Time.get_ticks_msec() + CONFIRM_MS
		refresh.call()
	var btn: Button = _Row.action(question if _confirm == mark else text, press, GOOD if _confirm == mark else PLAIN)
	btn.name = "Loan_" + op
	list.add_child(btn)


## A record as lines [title, value, colour, detail]: your own on the phone, somebody else's in MINE.
func _record_lines(r: Dictionary) -> Array:
	var missed := int(r.get("missed", 0))
	var closed := int(r.get("closed", 0))
	var out: Array = [
		[hood.t("Loans kept"), str(int(r.get("kept", 0)) + int(r.get("kept_bank", 0))), GOOD,
			hood.t("%d from the bank, %d from people") % [int(r.get("kept_bank", 0)), int(r.get("kept", 0))]],
		[hood.t("Missed payments"), str(missed), BAD if missed > 0 else GOOD, ""],
		[hood.t("Closed by the bank"), str(closed), BAD if closed > 0 else GOOD, ""],
		[hood.t("Owes now"), _money(int(r.get("owed", 0))), OWED if int(r.get("owed", 0)) > 0 else GOOD,
			hood.t("%d open, %d payments late") % [int(r.get("open", 0)), int(r.get("behind", 0))]]]
	var rows: Variant = r.get("rows", [])
	for row: Variant in (rows if rows is Array else []):
		if not row is Dictionary:
			continue
		var word: Array = RECORD_WORDS.get(str((row as Dictionary).get("what", "")), ["Loan", PLAIN])
		var days := int((row as Dictionary).get("days", 0))
		var from: String = hood.t("Bank loan") if str((row as Dictionary).get("kind", "")) == "bank" else hood.t("Loan")
		out.append([hood.t(String(word[0])), _money(int((row as Dictionary).get("amount", 0))), word[1],
			"%s, %s" % [from, hood.t("today") if days == 0 else hood.t("%d days ago") % days]])
	return out


# ------------------------------------------------------------------ MINE: the clerk, your offer, their record

func _is_open(id: StringName) -> bool:
	var w: Variant = UIManager.find_window(id)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


func _build_mine(box: VBoxContainer, _w: Node) -> void:
	_mine_box = box


func _build_asked(box: VBoxContainer, _w: Node) -> void:
	_ask_box = box


func _show_mine(view: Dictionary) -> void:
	if String(_mine.get("view", "")) == "wait":
		_send({"op": "cancel"})
	_mine = view
	if String(view["view"]) == "lend":
		_form = {"amount": "", "charge": "0", "payments": "4", "minutes": "84"}
	if _is_open(MINE):
		_draw_mine()
	else:
		hood.ui.open(MINE)


func _close_mine() -> void:
	_mine = {}
	hood.ui.close(MINE)


func _on_mine_close(_w: Node) -> void:
	if String(_mine.get("view", "")) == "wait":
		_send({"op": "cancel"})
	_mine = {}


func _draw_mine() -> void:
	if not is_instance_valid(_mine_box):
		return
	_clear(_mine_box)
	match String(_mine.get("view", "")):
		"bank":
			_draw_bank()
		"lend":
			_draw_lend()
		"wait":
			_mine_box.add_child(hood.ui.title("Offer a loan"))
			_mine_box.add_child(hood.ui.text("Waiting for their answer.", true))
			_button(_mine_box, "Back", "TAKE IT BACK", func() -> void: hood.ui.close(MINE))
		"record":
			_mine_box.add_child(hood.ui.title(hood.t("%s's loans") % str(_mine.get("face", ""))))
			var record: Variant = _mine.get("record")
			var list := VBoxContainer.new()
			list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for line: Array in _record_lines(record if record is Dictionary else {}):
				_line(list, ("%s  %s" % [line[0], "(%s)" % line[3] if String(line[3]) != "" else ""]).strip_edges(), String(line[1]), line[2])
			var scroll := ScrollContainer.new()
			scroll.custom_minimum_size = Vector2(0, 320)
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.add_child(list)
			_mine_box.add_child(scroll)
			_button(_mine_box, "Done", "DONE", func() -> void: hood.ui.close(MINE))


## The clerk's terms: pick a sum, read what it costs, agree.
func _draw_bank() -> void:
	var bank := _dict("bank")
	_mine_box.add_child(hood.ui.title("Bank loan"))
	var offers: Array = bank["offers"] if bank.get("offers") is Array else []
	var why := str(bank.get("why", ""))
	if why != "" or offers.is_empty():
		_mine_box.add_child(hood.ui.text(why if why != "" else "Asking..."))
		_mine_box.add_child(hood.ui.text("What the bank looks at is in Economy, Loans.", true))
		_button(_mine_box, "Done", "LEAVE", func() -> void: hood.ui.close(MINE))
		return
	var pick := clampi(int(_mine.get("pick", 0)), 0, offers.size() - 1)
	var sums := HBoxContainer.new()
	sums.add_theme_constant_override("separation", 24)
	for i: int in offers.size():
		var text := _money(int((offers[i] as Dictionary).get("amount", 0)))
		_button(sums, "Sum%d" % i, "[ %s ]" % text if i == pick else text, func() -> void:
			_mine["pick"] = i
			_mine["why"] = ""
			_draw_mine())
	_mine_box.add_child(sums)
	_mine_box.add_child(hood.ui.rule())
	var t: Dictionary = offers[pick]
	_terms(_mine_box, t, int(bank.get("every", 0)))
	_mine_box.add_child(hood.ui.text(hood.t("Into your bank account, and paid back from it. %d min late and the bank closes it.")
		% int(bank.get("late", 0)), true))
	if str(_mine.get("why", "")) != "":
		_mine_box.add_child(hood.ui.text(str(_mine["why"])))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	_button(row, "Agree", "AGREE", func() -> void:
		_send({"op": "bank", "amount": int(t.get("amount", 0)), "total": int(t.get("total", 0))}))
	_button(row, "Done", "LEAVE", func() -> void: hood.ui.close(MINE))
	_mine_box.add_child(row)


## What is lent, the charge, the payments and the total, the same for a bank loan and for one between players.
func _terms(box: Node, t: Dictionary, minutes: int) -> void:
	_line(box, hood.t("You get"), _money(int(t.get("amount", 0))), GOOD)
	_line(box, hood.t("Charge, once"), _money(int(t.get("charge", 0))), PLAIN)
	_line(box, hood.t("%d payments of") % int(t.get("count", 0)), _money(int(t.get("per", 0))), PLAIN)
	_line(box, hood.t("One every"), hood.t("%d min in the city") % minutes, PLAIN)
	_line(box, hood.t("You pay back"), _money(int(t.get("total", 0))), OWED)


func _draw_lend() -> void:
	_mine_box.add_child(hood.ui.title("Offer a loan"))
	for field: Array in [["amount", "Cash you lend"], ["charge", "Your charge, once"], ["payments", "Payments, 1 to 20"],
			["minutes", "Minutes between two"]]:
		var row := HBoxContainer.new()
		var caption: Label = hood.ui.text(String(field[1]), true)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(caption)
		var edit := LineEdit.new()
		edit.name = "Field_" + String(field[0])
		edit.custom_minimum_size = Vector2(130, 0)
		edit.max_length = 8
		edit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		edit.text = String(_form.get(field[0], ""))
		edit.text_changed.connect(func(text: String) -> void:
			_form[field[0]] = text
			_show_sum())
		row.add_child(edit)
		_mine_box.add_child(row)
		if String(field[0]) == "amount":
			edit.grab_focus.call_deferred()
	_sum = hood.ui.text("")
	_sum.name = "Sum"
	_mine_box.add_child(_sum)
	_mine_box.add_child(hood.ui.text("From your pocket cash. If they don't pay, chasing it is up to you.", true))
	if str(_mine.get("why", "")) != "":
		var said: Label = hood.ui.text(str(_mine["why"]))
		said.add_theme_color_override("font_color", BAD)
		_mine_box.add_child(said)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	_button(buttons, "Offer", "OFFER", func() -> void:
		_send({"op": "offer", "to": int(_mine.get("to", 0)), "amount": _number("amount"), "charge": _number("charge"),
			"payments": _number("payments"), "minutes": _number("minutes")}))
	_button(buttons, "Done", "LEAVE", func() -> void: hood.ui.close(MINE))
	_mine_box.add_child(buttons)
	_show_sum()


func _number(field: String) -> int:
	var text := String(_form.get(field, "")).strip_edges()
	return int(text) if text.is_valid_int() else -1


func _show_sum() -> void:
	if not is_instance_valid(_sum):
		return
	var amount := _number("amount")
	var charge := _number("charge")
	if amount <= 0 or charge < 0:
		_sum.text = hood.t("They pay back: type an amount.")
	else:
		_sum.text = hood.t("They pay back %s.") % _money(amount + charge)


# ------------------------------------------------------------------ ASKED: an offer to you, or your record

func _on_asked_close(_w: Node) -> void:
	if not _ask_view.is_empty():
		_reply({"op": "refuse"})   # closed with Esc: a no


func _reply(data: Dictionary) -> void:
	var out := data.duplicate()
	out["id"] = str(_ask_view.get("id", ""))
	_ask_view = {}
	_send(out)
	hood.ui.close(ASKED)


func _draw_asked() -> void:
	if not is_instance_valid(_ask_box):
		return
	_clear(_ask_box)
	var face := str(_ask_view.get("face", ""))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	match String(_ask_view.get("view", "")):
		"offer":
			_ask_box.add_child(hood.ui.title(hood.t("%s offers a loan") % face))
			_terms(_ask_box, _ask_view, int(_ask_view.get("minutes", 0)))
			_ask_box.add_child(hood.ui.text("Cash now. Missed payments go on your loan record.", true))
			_button(row, "Agree", "AGREE", _reply.bind({"op": "agree", "total": int(_ask_view.get("total", 0))}))
			_button(row, "No", "NO", _reply.bind({"op": "refuse"}))
		"ask":
			_ask_box.add_child(hood.ui.title("Show your loan record?"))
			_ask_box.add_child(hood.ui.text(hood.t("%s wants to see how you paid your loans.") % face))
			_ask_box.add_child(hood.ui.text("They see it once. No names are on it.", true))
			_button(row, "Agree", "SHOW IT", _reply.bind({"op": "answer", "yes": true}))
			_button(row, "No", "NO", _reply.bind({"op": "answer", "yes": false}))
	_ask_box.add_child(row)


# ------------------------------------------------------------------ pieces

func _button(box: Node, id: String, text: String, press: Callable) -> void:
	var btn: Button = hood.ui.button(text, press)
	btn.name = id
	box.add_child(btn)


func _line(box: Node, caption: String, value: String, colour: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var left: Label = hood.ui.text(caption, true)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	var right: Label = hood.ui.text(value)
	right.autowrap_mode = TextServer.AUTOWRAP_OFF
	right.add_theme_color_override("font_color", colour)
	row.add_child(right)
	box.add_child(row)


func _clear(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


# ------------------------------------------------------------------ the tester (parts/selftest_credit.gd)

## Made-up answers ({} ends it): nothing is sent while they show.
func preview(state: Dictionary) -> void:
	if state.is_empty():
		_mine = {}
		_ask_view = {}
		hood.ui.close(MINE)
		hood.ui.close(ASKED)
	_held = not state.is_empty()
	_state = state.duplicate(true)
	_screen = ""
	_confirm = ""
	_asked_ms = -POLL_MS


## Goes to a screen of Loans; the tester draws Economy again itself.
func preview_screen(screen: String, id := "") -> void:
	_screen = screen
	_loan_id = id
	_confirm = ""


## Opens one of the windows on made-up facts (only during a preview). which: "mine" or "asked". Returns its box.
func preview_window(which: String, view: Dictionary) -> Control:
	if not _held:
		return null
	if which == "mine":
		_show_mine(view.duplicate(true))
		return _mine_box
	_ask_view = view.duplicate(true)
	if _is_open(ASKED):
		_draw_asked()
	else:
		hood.ui.open(ASKED)
	return _ask_box
