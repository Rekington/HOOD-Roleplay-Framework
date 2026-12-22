extends Node
## Police investigations, client side (J39; server: hood_rp_server modules/investigations.gd, docs/investigations.md).
## MIT License, Copyright (c) 2026 Rekington.
##
## Asks only; the server decides, and never says who did it. Does nothing on a server without the `investigations` switch.
##
## - The "invest*" screens of the Police app. views/police.gd shows them: screen(mode) and back(mode), in the shape of its
##   own rows, like views/ems.gd. "Investigations" is in its lookups. Never called "cases": those are the couriers'.
## - What lies at a scene is seen, picked up, wiped and bagged in views/evidence.gd. Here: the toast for who notices it
##   (an officer who stands close and sees it, or `yours`: we left it), and INTERACT (Z) with nobody in front for the pawnbroker's note.
## - Planted evidence (switch `planted_evidence`, docs/investigations.md): with something to leave, INTERACT next to a trace
##   opens a small window with it. An officer's piece they hold has "Leave it at a scene" and "Say they
##   had it", and every piece "Look closer". The server says what can be done (`leave`, `plant`, `look`), so with the switch off
##   nothing of it shows. Whoever sees a step being done gets a toast, without a name (investigations_seen).
## - CID (a duty an officer signs on to): two more record checks, and only the buttons for them.
## - Prints of a person (`suspect_prints`): "Take prints" lists who stands next to us in cuffs, and a piece with hand prints can be
##   compared with one person we name. The end of seized goods (`seized_end`): a Lieutenant gives a piece back or destroys it,
##   asked twice while a case file uses it (`again`); its owner fetches it with INTERACT (Z) at the bank (`claim`).
##   The server says what can be done (`take_prints`, `ends`, `seized`), so with the switches off nothing of it shows.
## - The line and bar while a step runs (the server's clock ends it), the same as kitting up.
## - The window a witness gets: the words, and YES or NO. Closing it is a no.

const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_YELLOW := Color(0.98, 0.80, 0.16)
const ASK_WINDOW := &"hood_rp_invest_ask"
const LEAVE_WINDOW := &"hood_rp_invest_leave"
const TEXT_MAX := 160          # the server cuts at the same length
const SHORT_MAX := 40          # a name, a plate, a serial
const FIELD_W := 270.0
const CONFIRM_MS := 6000
const FULL := "invest_file"

## The fixed choices, as the server has them: [id, text].
const KINDS := [["break_in", "Break in"], ["shop", "Shop robbery"], ["robbery", "Street robbery"], ["kidnap", "Kidnap"],
	["atm", "ATM robbery"], ["heist", "Heist"], ["car", "Car theft"], ["shooting", "Shooting"], ["goods", "Illegal goods"],
	["other", "Something else"], ["line", "Line tampering"]]
const PARTS := [["evidence", "Evidence"], ["statements", "Statements"], ["checks", "Record checks"], ["people", "People"],
	["leads", "Leads"], ["notes", "Notes"], ["warrants", "Warrants"], ["log", "Log"]]
const NOTES := [["visited", "Went to the scene"], ["talked", "Talked to someone"], ["nothing", "Found nothing new"],
	["differs", "Stories differ"], ["watch", "Watched a place"], ["other", "Note"]]
const LEADS := [["car", "Find the car"], ["owner", "Talk to the owner"], ["again", "Ask the witness again"],
	["near", "Ask people nearby"], ["gun", "Check the gun's serial"], ["shops", "Ask at the shops"]]
const ROLES := [["suspect", "Suspect"], ["witness", "Witness"], ["victim", "Victim"], ["other", "Other"]]
const SAW := [["person", "A person"], ["vehicle", "A vehicle"], ["weapon", "A weapon"], ["way", "Which way they went"],
	["sound", "A sound"], ["nothing", "Nothing"]]
const HOW := [["saw", "Saw it"], ["heard", "Heard it"], ["guess", "Guessing"]]
const TAKE_WHY := [["look", "Look at it again"], ["show", "Show it to someone"], ["hand", "Hand it to an officer"]]
const WHY := [["stolen", "Stolen goods"], ["weapons", "Weapons"], ["illegal", "Illegal goods"], ["robbery", "Robbery"],
	["break_in", "Break in"], ["car", "Car theft"], ["shooting", "Shooting"]]
const END_WHY := {"give_back": [["over", "The case is over"], ["nothing", "No crime after all"], ["mistake", "Taken by mistake"]],
	"destroy": [["over", "The case is over"], ["illegal", "Illegal to have"], ["danger", "Not safe to keep"], ["nobody", "Nobody comes for it"]]}
const STATES := {"open": "Open", "hold": "On hold", "closed": "Closed"}
const WARRANTS := {"waiting": "Waiting", "approved": "Signed", "refused": "Refused", "served": "Served", "expired": "Ran out",
	"withdrawn": "Taken back"}

var hood
var net: Node
var _Row: GDScript
var _list := {}              # investigations_list
var _file := {}              # investigations_file: the front of one case file and the rows of one part
var _file_id := ""
var _part := ""
var _piece := {}             # investigations_piece
var _piece_back := "invest"
var _people: Array = []      # who stands next to us, for a statement
var _form := {}              # what is picked on a form: peer, name, saw, how, kind, person, plate, why
var _text := ""              # the text box of the open form
var _text_mode := ""         # the form it was typed on: still there when a refused one is opened again
var _sign := {}              # the warrant to sign
var _sure := ""              # the button tapped once
var _sure_ms := -100000
var _spots: Array = []       # [{id, at, clear?, yours?}]
var _reach := 2.5
var _told := {}              # spot id -> true: pointed out once
var _step := {}              # {seconds, label, from_ms}
var _hud: Control
var _hud_label: Label
var _hud_back: ColorRect
var _hud_fill: ColorRect
var test_on := false         # the self-test only: draws the screens with the switch off too
var _ask := {}               # the statement somebody wants us to confirm
var _ask_box: VBoxContainer
var _leave: Array = []       # [{id, text}]: what we could leave at the trace next to us
var _leave_box: VBoxContainer
var _claim := false          # we stand at the bank and goods of ours wait there


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(&"hood_rp_investigations_view", self)
	net.on("investigations_list", _on_list)
	net.on("investigations_file", _on_file)
	net.on("investigations_piece", _on_piece)
	net.on("investigations_people", _on_people)
	net.on("investigations_result", _on_result)
	net.on("investigations_near", _on_near)
	net.on("investigations_step", _on_step)
	net.on("investigations_ask", _on_ask)
	net.on("investigations_seen", _on_seen)
	net.active_changed.connect(func(_active: bool) -> void: _forget())
	hood.ui.window(ASK_WINDOW, "Your statement", _build_ask, {"width": 440, "on_open": _on_ask_open, "on_close": _on_ask_close})
	hood.ui.window(LEAVE_WINDOW, "What do you do here?", func(box: VBoxContainer, _w: Node) -> void: _leave_box = box,
		{"width": 440, "on_open": _on_leave_open})
	hood.ui.add_hud(_make_hud, "hood_rp")
	_register.call_deferred()   # views/interact.gd has its own place in the order


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_investigations_view") and Engine.get_meta(&"hood_rp_investigations_view") == self:
		Engine.remove_meta(&"hood_rp_investigations_view")


func _register() -> void:
	var menu = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu != null and menu.has_method(&"on_no_target"):
		menu.on_no_target("investigations", _on_z, _can_collect)


## On this server?
func enabled() -> bool:
	return test_on or (net != null and net.active and net.feature_on("investigations") and net.feature_on("police"))


func _forget() -> void:
	_list = {}
	_file = {}
	_file_id = ""
	_piece = {}
	_people = []
	_form = {}
	_text = ""
	_spots = []
	_told = {}
	_claim = false
	if not _leave.is_empty():
		_leave = []
		hood.ui.close(LEAVE_WINDOW)
	_set_step({})
	if not _ask.is_empty():
		_ask = {}
		hood.ui.close(ASK_WINDOW)


func _police():
	return Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null


func _refresh() -> void:
	var police = _police()
	if police != null:
		police.refresh()


func _mode() -> String:
	var police = _police()
	return String(police.get(&"_mode")) if police != null else ""


# ------------------------------------------------------------------ server messages

func _on_list(data: Variant) -> void:
	if data is Dictionary:
		_list = data
		_refresh()


func _on_file(data: Variant) -> void:
	if not data is Dictionary:
		return
	var id := String((data as Dictionary).get("id", ""))
	if _file_id == "" or id == _file_id or _mode() == "invest_new":
		_file = data
		_file_id = id
		if _mode() == "invest_new":   # the one we just opened
			_go(FULL)
	_refresh()


func _on_piece(data: Variant) -> void:
	if data is Dictionary:
		if _piece.is_empty() or String(_piece.get("id", "")) == String((data as Dictionary).get("id", "")):
			_piece = data
		_refresh()


func _on_people(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("people") is Array:
		_people = data["people"]
		_refresh()


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var ok := bool((data as Dictionary).get("ok", false))
	var reason: String = hood.t(String((data as Dictionary).get("reason", "")))
	if ok:
		_text = ""   # kept after a refusal, so nothing typed is lost
	if not ok and _file.is_empty() and _mode() == FULL:   # a case file that doesn't open for us
		_file_id = ""
		_go("invest_files")
	if String((data as Dictionary).get("again", "")) == "end" and _mode() == "invest_end":
		_form["again"] = true   # a case file uses it: the button asks once more
	if reason != "":
		hood.ui.toast(reason, 1 if ok else 2)
		var police = _police()
		if police != null and _mode().begins_with("invest"):
			police.set(&"_status", reason)
	_refresh()


# ------------------------------------------------------------------ collecting at the spot

func _on_near(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("spots") is Array:
		return
	_spots = data["spots"]
	_leave = data["leave"] if data.get("leave") is Array else []
	_reach = float((data as Dictionary).get("reach", 2.5))
	var waits := bool((data as Dictionary).get("claim", false))
	if waits and not _claim:
		hood.ui.toast(hood.t("Your things are here. Hold Z."), 0)
	_claim = waits
	var fresh := ""
	for spot: Variant in _spots:
		if not spot is Dictionary or _told.has(String(spot.get("id", ""))):
			continue
		if not bool(spot.get("clear", false)):
			fresh = "Something was left here. Go close, hold Z." if bool(spot.get("step", false)) else "Something was left here. Look around."
		elif bool(spot.get("yours", false)):
			fresh = "You left traces here. Look around."
		else:
			continue   # somebody else's: they have eyes
		_told[String(spot.get("id", ""))] = true
	if fresh != "":
		hood.ui.toast(hood.t(fresh), 0)


## What lies at a scene is picked up, wiped or bagged by looking at it (views/evidence.gd). INTERACT is only for the
## pawnbroker's note (`step`), and for leaving something of ours at a spot.
func _for_z(spot: Dictionary) -> bool:
	return bool(spot.get("step", false)) or (bool(spot.get("clear", false)) and not _leave.is_empty())


## The spot within reach that INTERACT is for, the nearest first, or {}.
func _spot_here() -> Dictionary:
	var me = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Node3D:
		return {}
	var best := {}
	var best_d := _reach
	for spot: Variant in _spots:
		if not spot is Dictionary or not spot.get("at") is Array or (spot["at"] as Array).size() != 3 or not _for_z(spot):
			continue
		var at := Vector3(float(spot["at"][0]), float(spot["at"][1]), float(spot["at"][2]))
		var d := (me as Node3D).global_position.distance_to(at)
		if d <= best_d:
			best_d = d
			best = spot
	return best


func _can_collect() -> bool:
	return enabled() and _step.is_empty() and (_claim or not _spot_here().is_empty())


func _on_z() -> bool:
	if not _can_collect():
		return false
	var spot := _spot_here()
	if spot.is_empty():
		_send("claim")
		return true
	if bool(spot.get("clear", false)):
		hood.ui.open(LEAVE_WINDOW)
		return true
	_send("collect", {"spot": String(spot.get("id", ""))})
	return true


# ------------------------------------------------------------------ leaving something at a scene

## One button for each thing we could leave. The server says where it goes, and presses there put it down
## (views/evidence.gd), or why not.
func _on_leave_open(_w: Node) -> void:
	if not is_instance_valid(_leave_box):
		return
	for child: Node in _leave_box.get_children():
		_leave_box.remove_child(child)
		child.queue_free()
	for thing: Variant in _leave:
		if not thing is Dictionary:
			continue
		var line: Label = hood.ui.text(String((thing as Dictionary).get("text", "")))
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		line.name = "Thing%d" % _leave_box.get_child_count()
		_leave_box.add_child(line)
		_leave_box.add_child(hood.ui.button("LEAVE THIS HERE", _leave_pick.bind(String((thing as Dictionary).get("id", "")))))
	_leave_box.add_child(hood.ui.text("You won't get it back. Others can see you.", true))


func _leave_pick(thing: String) -> void:
	hood.ui.close(LEAVE_WINDOW)
	_send("leave", {"thing": thing})


func _on_seen(data: Variant) -> void:
	if data is Dictionary and String((data as Dictionary).get("text", "")) != "":
		hood.ui.toast(hood.t(String(data["text"])), 0)


func _on_step(data: Variant) -> void:
	if data is Dictionary:
		_set_step(data if bool((data as Dictionary).get("on", false)) else {})
		if not _step.is_empty() and _mode() == "invest_end":
			_go("invest_piece")
		elif not _step.is_empty() and _mode() == "invest_match":
			_go("invest_piece")


func _set_step(d: Dictionary) -> void:
	_step = {}
	if not d.is_empty():
		_step = {"seconds": maxf(float(d.get("seconds", 5.0)), 0.5), "label": String(d.get("label", "")),
			"from_ms": Time.get_ticks_msec()}
	if is_instance_valid(_hud):
		_hud.visible = not _step.is_empty()


## The same line and bar as kitting up (views/kit.gd) and a cargo case's lock (views/cases.gd).
func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpInvestHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -160.0
	box.offset_right = 160.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_hud_label = hood.ui.text("", false)
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_hud_label)
	_hud_back = ColorRect.new()
	_hud_back.color = UITheme.PANEL_LIGHT
	_hud_back.custom_minimum_size = Vector2(320, 8)
	_hud_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_hud_back)
	_hud_fill = ColorRect.new()
	_hud_fill.color = UITheme.ACCENT
	_hud_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_fill.size = Vector2(0, 8)
	_hud_back.add_child(_hud_fill)
	root.visible = not _step.is_empty()
	_hud = root
	return root


func _process(_delta: float) -> void:
	if _step.is_empty() or not is_instance_valid(_hud):
		return
	var done := clampf((Time.get_ticks_msec() - int(_step["from_ms"])) / (float(_step["seconds"]) * 1000.0), 0.0, 1.0)
	_hud_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(), hood.t("walk off to stop")]
	_hud_fill.size = Vector2(_hud_back.size.x * done, _hud_back.size.y)


# ------------------------------------------------------------------ the witness's window

func _on_ask(data: Variant) -> void:
	if not data is Dictionary or int((data as Dictionary).get("ask", 0)) <= 0:
		return
	_ask = (data as Dictionary).duplicate()
	var ask := int(_ask["ask"])
	var w = UIManager.find_window(ASK_WINDOW)
	if w != null and w.is_open:
		_on_ask_open(w)
	else:
		hood.ui.open(ASK_WINDOW)
	get_tree().create_timer(float(_ask.get("seconds", 45.0))).timeout.connect(func() -> void:
		if int(_ask.get("ask", 0)) == ask:
			_ask = {}
			hood.ui.close(ASK_WINDOW))


func _build_ask(box: VBoxContainer, _w: Node) -> void:
	_ask_box = box


func _on_ask_open(_w: Node) -> void:
	if not is_instance_valid(_ask_box):
		return
	for child: Node in _ask_box.get_children():
		_ask_box.remove_child(child)
		child.queue_free()
	if _ask.is_empty():
		_ask_box.add_child(hood.ui.text("Nobody is asking.", true))
		return
	var lines: Array = [hood.t("%s wrote down what you said. Is this right?") % String(_ask.get("by", "")),
		"%s: %s" % [hood.t(String(_ask.get("how", ""))), hood.t(String(_ask.get("saw", "")))]]
	if String(_ask.get("text", "")) != "":
		lines.append("\"%s\"" % String(_ask["text"]))
	for i in lines.size():
		var line: Label = hood.ui.text(String(lines[i]))
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		line.name = "Line%d" % i
		_ask_box.add_child(line)
	var row := HBoxContainer.new()
	row.name = "Answers"
	row.add_theme_constant_override("separation", 24)
	row.add_child(hood.ui.button("YES, THAT'S RIGHT", _answer.bind(true)))
	row.add_child(hood.ui.button("NO", _answer.bind(false)))
	_ask_box.add_child(row)


func _on_ask_close(_w: Node) -> void:
	if not _ask.is_empty():
		_answer(false)   # closed with Back or Esc: a no


func _answer(yes: bool) -> void:
	if _ask.is_empty():
		return
	var ask := int(_ask["ask"])
	_ask = {}
	net.request("investigations_answer", {"ask": ask, "yes": yes})
	hood.ui.close(ASK_WINDOW)


# ------------------------------------------------------------------ asking

func _send(op: String, extra := {}) -> void:
	var data := {"op": op, "file": _file_id, "part": _part}
	data.merge(extra, true)
	net.request("investigations", data)


func _go(mode: String) -> void:
	_stop_typing()
	_sure = ""
	var police = _police()
	if police != null:
		police.go(mode)


## From the Police app's lookups.
func open() -> void:
	_file_id = ""
	_file = {}
	_part = ""
	_send("list")
	_go("invest")


func _open_file(id: String) -> void:
	_file_id = id
	_part = ""
	if String(_file.get("id", "")) != id:
		_file = {}
	_send("file")
	_go(FULL)


func _open_part(part: String) -> void:
	_part = part
	_send("file")
	_go("invest_part")


func _open_piece(row: Dictionary, back_to: String) -> void:
	_piece = row.duplicate()
	_piece_back = back_to
	net.request("investigations", {"op": "piece", "evidence": String(row.get("id", ""))})
	_go("invest_piece")


func _form_for(mode: String, start := {}) -> void:
	_form = start.duplicate()
	if mode != _text_mode:
		_text = ""
	_text_mode = mode
	_go(mode)


## One of a form's choices tapped (the choice comes first: _choices binds it last).
func _pick(value: String, key: String) -> void:
	_form[key] = value
	_refresh()


func _add_note(kind: String) -> void:
	_submit("note", {"kind": kind, "text": _text})


func _add_lead(kind: String) -> void:
	_submit("lead", {"kind": kind})


func _add_person(role: String) -> void:
	_submit("person", {"role": role, "who": _text})


## Sends a form and goes back to the part it belongs to.
func _submit(op: String, extra := {}) -> void:
	_send(op, extra)
	_go("invest_part")


func _open_new(kind: String) -> void:
	_file_id = ""
	_send("open", {"kind": kind})   # _on_file opens it


func _ask_people() -> void:
	_people = []
	_send("near")
	_go("invest_say_who")


## Who stands next to us in cuffs, to take their prints.
func _ask_cuffed() -> void:
	_people = []
	_send("cuffed")
	_go("invest_cuffed")


func _ask_cuffed_again() -> void:
	_people = []
	_send("cuffed")


func _take_prints(person: Dictionary) -> void:
	_send("take_prints", {"peer": int(person.get("peer", 0))})


func _match_prints() -> void:
	_send("match_prints", {"evidence": String(_piece.get("id", "")), "who": _text})


func _end_piece() -> void:
	_send("end", {"evidence": String(_piece.get("id", "")), "how": String(_form.get("how", "")), "why": String(_form.get("why", "")),
		"yes": bool(_form.get("again", false))})


func _pick_person(person: Dictionary) -> void:
	_form_for("invest_say", {"peer": int(person.get("peer", 0)), "name": String(person.get("name", ""))})


func _set_state(state: String) -> void:
	_send("state", {"state": state})
	_go(FULL)


func _attach() -> void:
	_send("attach", {"file": String(_list.get("working", "")), "evidence": String(_piece.get("id", ""))})
	_piece = {}
	_file_id = ""
	_go("invest")


func _set_cid(on: bool) -> void:
	_send("cid", {"yes": on, "file": "", "part": ""})


## What the officer writes a piece down as. The words it had stay in its list.
func _describe() -> void:
	_send("describe", {"evidence": String(_piece.get("id", "")), "text": _text})
	_go("invest_piece")


func _on_piece_do(op: String) -> void:
	_send(op, {"evidence": String(_piece.get("id", ""))})


func _plant(how: String) -> void:
	_send("plant", {"evidence": String(_piece.get("id", "")), "how": how})


func _check_money(person: String) -> void:
	_part = "checks"
	_send("check_money", {"person": person})
	_refresh()


## A button that asks once more: the first tap arms it.
func _twice(id: String, run: Callable) -> void:
	if _sure == id and Time.get_ticks_msec() - _sure_ms < CONFIRM_MS:
		_sure = ""
		run.call()
	else:
		_sure = id
		_sure_ms = Time.get_ticks_msec()
	_refresh()


func _is_sure(id: String) -> bool:
	return _sure == id and Time.get_ticks_msec() - _sure_ms < CONFIRM_MS


func _decide(yes: bool) -> void:
	_send("decide", {"warrant": String(_sign.get("id", "")), "yes": yes, "file": "", "part": ""})
	_sign = {}
	_go("invest")


# ------------------------------------------------------------------ the screens (views/police.gd draws them)

## The mode one step back.
func back(mode: String) -> String:
	_stop_typing()
	_sure = ""
	match mode:
		"invest":
			return "home"
		"invest_piece":
			return _piece_back
		"invest_take", "invest_describe", "invest_match", "invest_end":
			return "invest_piece"
		"invest_part", "invest_state":
			return FULL
		"invest_say":
			_ask_people_again()
			return "invest_say_who"
		"invest_note", "invest_lead", "invest_person", "invest_check", "invest_warrant", "invest_say_who":
			return "invest_part"
		"invest_sign_one":
			return "invest_sign"
	_file_id = ""
	_send("list")
	return "invest"


func _ask_people_again() -> void:
	_people = []
	_send("near")


func screen(mode: String) -> Dictionary:
	var police = _police()
	if police == null or not enabled():
		return {"title": hood.t("Investigations"), "rows": []}
	match mode:
		"invest_new":
			return _page("Open a case file", [_para("What happened?"), _choices(KINDS, _open_new)])
		"invest_files":
			return _files_page()
		"invest_held":
			return _held_page()
		"invest_sign":
			return _sign_page()
		"invest_sign_one":
			return _sign_one_page()
		"invest_piece":
			return _piece_page()
		"invest_take":
			return _page("Take it out", [_para("Why?"), _choices(TAKE_WHY, _take)])
		"invest_describe":
			return _page("Write it down", [_said(String(_piece.get("text", ""))), _field_row("Tap here: what it is"), _long_text(),
				_para("The old words stay in its list, with your name.", PhoneWindow.DIM), _button("Write", "Write it down", _describe, CHIP_GOOD)])
		"invest_say_who":
			return _say_who_page()
		"invest_cuffed":
			return _cuffed_page()
		"invest_loose":
			return _loose_page()
		"invest_match":
			return _page("Compare the prints", [_said(String(_piece.get("text", ""))), _para("With whom? Their prints must be on file."),
				_field_row("Tap here: name or ID card number"), _button("Match", "Compare", _match_prints, CHIP_GOOD),
				_para("At the bank. The check is logged.", PhoneWindow.DIM)])
		"invest_end":
			return _end_page()
	if mode == "invest" or mode == "":
		return _front_page()
	if _file.is_empty():
		return _page("Case file", [_para("Looking it up...")])
	match mode:
		"invest_part":
			return _part_page()
		"invest_state":
			return _state_page()
		"invest_note":
			return _page("Add a note", [_field_row("Tap here: a few words"), _long_text(), _para("What kind of note?"),
				_choices(NOTES, _add_note)])
		"invest_lead":
			return _page("Add a lead", [_choices(LEADS, _add_lead)])
		"invest_person":
			return _page("Add a person", [_para("Your theory, not proof."), _field_row("Tap here: name or ID card number"),
				_choices(ROLES, _add_person)])
		"invest_check":
			return _check_page()
		"invest_say":
			return _say_page()
		"invest_warrant":
			return _warrant_page()
	return _file_page()


func _page(title: String, rows: Array) -> Dictionary:
	return {"title": hood.t(title), "rows": rows.filter(func(r: Dictionary) -> bool: return not r.is_empty())}


func _para(text: String, colour := PhoneWindow.FG) -> Dictionary:
	return {"style": "para", "title": hood.t(text), "colour": colour}


func _said(text: String, colour := PhoneWindow.FG) -> Dictionary:
	return {"style": "para", "title": text, "colour": colour}


func _head(text: String) -> Dictionary:
	return {"style": "head", "title": hood.t(text)}


func _row(title: String, value := "", colour := PhoneWindow.FG, action := Callable(), detail := "") -> Dictionary:
	return {"title": title, "value": value, "colour": colour, "action": action, "detail": detail}


func _button(id: String, text: String, action: Callable, colour := PhoneWindow.FG) -> Dictionary:
	return {"style": "button", "id": id, "title": hood.t(text), "action": action, "selected": false, "colour": colour}


func _grid(entries: Array) -> Dictionary:
	return {"grid": entries, "columns": 2}


func _entry(id: String, text: String, action: Callable, value := "", selected := false) -> Dictionary:
	return {"id": id, "title": hood.t(text), "action": action, "selected": selected,
		"parts": [[value, PhoneWindow.DIM]] if value != "" else []}


## A set of buttons from fixed choices; `picked` is the one chosen.
func _choices(from: Array, run: Callable, picked := "") -> Dictionary:
	return _grid(from.map(func(c: Array) -> Dictionary:
		return _entry(String(c[0]), String(c[1]), run.bind(String(c[0])), "", String(c[0]) == picked)))


func _grouped(rows: Array) -> Array:
	var police = _police()
	return police._grouped(rows) if police != null else rows


func _ago(seconds: int) -> String:
	if seconds >= 86400:
		return hood.t("%d d ago") % (seconds / 86400)
	return hood.t("%d h ago") % (seconds / 3600) if seconds >= 3600 else hood.t("%d min ago") % (seconds / 60)


func _left(seconds: int) -> String:
	return hood.t("%d h left") % (seconds / 3600) if seconds >= 3600 else hood.t("%d min left") % maxi(seconds / 60, 1)


func _file_name(id: String) -> String:
	return hood.t("Case file %s") % id


func _front_page() -> Dictionary:
	if _list.is_empty():
		return _page("Investigations", [_para("Looking it up...")])
	var working := String(_list.get("working", ""))
	var files: Array = _list.get("files", [])
	var rows: Array = []
	for f: Dictionary in files:
		if String(f["id"]) == working:
			rows.append(_row(_file_name(working), hood.t("Working on it"), CHIP_GOOD, _open_file.bind(working), _about(f)))
	if rows.is_empty():
		rows.append(_para("Open a case file, or work on one. What you find goes into it."))
	var entries: Array = [_entry("New", "Open a case file", _form_for.bind("invest_new")),
		_entry("Files", "All case files", _go.bind("invest_files"), str(files.size())),
		_entry("Held", "My evidence", _go.bind("invest_held"), str((_list.get("held", []) as Array).size()))]
	var to_sign: Array = _list.get("to_sign", [])
	if not to_sign.is_empty():
		entries.append(_entry("Sign", "To sign", _go.bind("invest_sign"), str(to_sign.size())))
	if bool(_list.get("take_prints", false)):
		entries.append(_entry("TakePrints", "Take prints", _ask_cuffed))
	if bool(_list.get("ends", false)):
		entries.append(_entry("Loose", "Seized goods", _go.bind("invest_loose"), str((_list.get("loose", []) as Array).size())))
	rows.append(_grid(entries))
	var cid := bool(_list.get("cid", false))
	rows.append(_row("CID", hood.t("On") if cid else hood.t("Off"), CHIP_GOOD if cid else PhoneWindow.DIM, Callable(),
		hood.t("Compares hand prints, asks the bank")))
	rows.append(_button("CID", "Leave CID" if cid else "Sign on to CID", _set_cid.bind(not cid)))
	if not cid:
		rows.append(_para("At the bank.", PhoneWindow.DIM))
	return _page("Investigations", rows)


func _about(f: Dictionary) -> String:
	var parts: Array = [hood.t(String(f.get("kind", "")))]
	if String(f.get("where", "")) != "":
		parts.append(String(f["where"]))
	parts.append(_ago(int(f.get("ago", 0))))
	return ", ".join(PackedStringArray(parts))


func _files_page() -> Dictionary:
	var rows: Array = []
	for f: Dictionary in _list.get("files", []):
		var state := String(f.get("state", ""))
		var r := _row(_file_name(String(f["id"])), hood.t("Yours") if bool(f.get("mine", false)) else "", CHIP_GOOD,
			_open_file.bind(String(f["id"])), _about(f))
		r["group"] = hood.t(String(STATES.get(state, state)))
		rows.append(r)
	return _page("Case files", _grouped(rows) if not rows.is_empty() else [_para("No case files yet.")])


func _held_page() -> Dictionary:
	var rows: Array = []
	for ev: Dictionary in _list.get("held", []):
		rows.append(_row(String(ev.get("text", "")), hood.t("With you") if String(ev.get("state", "")) == "held" else hood.t("Locker"),
			CHIP_YELLOW, _open_piece.bind(ev, "invest_held"),
			_file_name(String(ev["file"])) if String(ev.get("file", "")) != "" else hood.t("In no case file")))
	return _page("My evidence", rows if not rows.is_empty() else [_para("You hold no evidence.")])


## Who is in cuffs next to us, as we know them.
func _cuffed_page() -> Dictionary:
	var rows: Array = [_para("Whose? In cuffs, next to you, at the bank.")]
	for p: Dictionary in _people:
		rows.append(_row(String(p.get("name", "")), "", PhoneWindow.FG, _take_prints.bind(p)))
	if _people.is_empty():
		rows.append(_para("Nobody in cuffs is close enough.", PhoneWindow.DIM))
	rows.append(_button("Again", "Look again", _ask_cuffed_again))
	return _page("Take prints", rows)


## A Lieutenant: seized goods in the locker that are in no case file.
func _loose_page() -> Dictionary:
	var rows: Array = [_para("In no case file. The others are in theirs.", PhoneWindow.DIM)]
	var loose: Array = _list.get("loose", [])
	for i in range(loose.size() - 1, -1, -1):
		var ev: Dictionary = loose[i]
		rows.append(_row(String(ev.get("text", "")), hood.t("Locker"), CHIP_YELLOW, _open_piece.bind(ev, "invest_loose"), _place_and_time(ev)))
	if loose.is_empty():
		rows.append(_para("Nothing in the locker."))
	return _page("Seized goods", rows)


## Giving a seized piece back, or destroying it: why, then the button. While a case file uses it the server asks once more.
func _end_page() -> Dictionary:
	var how := String(_form.get("how", "destroy"))
	var back_to := how == "give_back"
	var again := bool(_form.get("again", false))
	var words := "Give it back" if back_to else "Destroy it"
	return _page(words, [_said(String(_piece.get("text", ""))),
		_para("Its owner can fetch it at the bank." if back_to else "Gone for good. The record stays."),
		_head("Why?"), _choices(END_WHY.get(how, []), _pick.bind("why"), String(_form.get("why", ""))),
		_para("A case file still uses it. It won't count any more.", CHIP_BAD) if again else {},
		_button("End", "Do it anyway" if again else words, _end_piece, CHIP_BAD if _form.has("why") else PhoneWindow.DIM),
		_para("At the bank. The list keeps your name.", PhoneWindow.DIM)])


## The front of a case file: what it is about, who works on it, and a button for each part.
func _file_page() -> Dictionary:
	var counts: Dictionary = _file.get("counts", {})
	var state := String(_file.get("state", ""))
	var rows: Array = [_row(hood.t(String(_file.get("kind", ""))), hood.t(String(STATES.get(state, state))),
		CHIP_GOOD if state == "open" else PhoneWindow.DIM, Callable(), _about(_file)),
		_said(hood.t("Officers: %s") % ", ".join(PackedStringArray(_file.get("officers", []))), PhoneWindow.DIM)]
	if state != "closed" and not bool(_file.get("working", false)):
		rows.append(_button("Work", "Work on it", _send.bind("join"), CHIP_GOOD))
	rows.append(_grid(PARTS.map(func(p: Array) -> Dictionary:
		return _entry("Part " + String(p[0]), String(p[1]), _open_part.bind(String(p[0])), str(int(counts.get(p[0], 0))) if counts.has(p[0]) else ""))))
	if bool(_file.get("can_close", false)):
		rows.append(_button("State", "Open, on hold or closed", _go.bind("invest_state")))
	var page := _page("Case file", rows)
	page["title"] = _file_name(String(_file.get("id", "")))
	return page


func _state_page() -> Dictionary:
	var rows: Array = [_para("Closing it ends its warrants. Nothing is deleted.")]
	for id: String in STATES:
		if id == String(_file.get("state", "")):
			continue
		if id == "closed":
			rows.append(_button("closed", "Tap again to close it" if _is_sure("closed") else "Close it", _twice.bind("closed", _set_state.bind("closed")), CHIP_BAD))
		else:
			rows.append(_button(id, "Open it again" if id == "open" else "Put it on hold", _set_state.bind(id)))
	return _page("Case file", rows)


func _part_page() -> Dictionary:
	var title := ""
	for p: Array in PARTS:
		if String(p[0]) == _part:
			title = String(p[1])
	if String(_file.get("part", "")) != _part:
		return _page(title, [_para("Looking it up...")])
	var on_it: bool = bool(_file.get("mine", false)) and String(_file.get("state", "")) != "closed"
	var rows: Array = []
	match _part:
		"statements":
			rows.append(_button("Say", "Take a statement", _ask_people) if on_it else {})
		"checks":
			rows.append(_button("Check", "Check a plate or serial", _form_for.bind("invest_check")) if on_it else {})
		"people":
			rows.append(_button("Person", "Add a person", _form_for.bind("invest_person")) if on_it else {})
		"leads":
			rows.append(_button("Lead", "Add a lead", _form_for.bind("invest_lead")) if on_it else {})
		"notes":
			rows.append(_button("Note", "Add a note", _form_for.bind("invest_note")) if on_it else {})
		"warrants":
			var g: Dictionary = _file.get("grounds", {})
			rows.append(_row(hood.t("Separate sources"), str(int(g.get("sources", 0))), CHIP_YELLOW, Callable(),
				hood.t("A search needs %d") % int((_file.get("need", {}) as Dictionary).get("search", 2))))
			rows.append(_row(hood.t("Kinds of evidence"), str(int(g.get("kinds", 0))), CHIP_YELLOW, Callable(),
				hood.t("An arrest needs %d") % int((_file.get("need", {}) as Dictionary).get("arrest", 2))))
			rows.append(_button("Warrant", "Ask for a warrant", _form_for.bind("invest_warrant", {"kind": "search"})) if on_it else {})
	var items: Array = _file.get("rows", [])
	for i in range(items.size() - 1, -1, -1):   # the newest on top
		rows.append_array(_item_rows(items[i], on_it))
	if items.is_empty():
		rows.append(_para("Go to the scene and look around." if _part == "evidence" else "Nothing yet."))
	return _page(title, rows)


func _item_rows(r: Dictionary, on_it: bool) -> Array:
	var by := "%s, %s" % [String(r.get("by", "")), _ago(int(r.get("ago", 0)))]
	if String(r.get("by", "")) == "":
		by = _ago(int(r.get("ago", 0)))
	match _part:
		"evidence":
			return [_row(String(r.get("text", "")), _where_is(r), CHIP_BAD if bool(r.get("doubt", false)) else (
				CHIP_GOOD if bool(r.get("logged", false)) else CHIP_YELLOW),
				_open_piece.bind(r, "invest_part"), _place_and_time(r))]
		"statements":
			var out: Array = [_row(String(r.get("who", "")), hood.t(String(r.get("how", ""))),
				CHIP_GOOD if bool(r.get("counts", false)) else PhoneWindow.DIM, Callable(), hood.t(String(r.get("saw", ""))))]
			if String(r.get("text", "")) != "":
				out.append(_said(String(r["text"])))
			out.append(_said(hood.t("Taken by %s") % by, PhoneWindow.DIM))
			return out
		"checks":
			var out: Array = [_row(String(r.get("text", "")), "", PhoneWindow.FG, Callable(),
				hood.t("Copied by %s") % by if String(r.get("what", "")) == "copy" else hood.t("%d days back, %s") % [int(r.get("days", 0)), by])]
			for line: Variant in r.get("lines", []):
				out.append(_said(String(line)))
			return out
		"people":
			var out: Array = [_row(String(r.get("name", "")), hood.t(String(r.get("role", ""))), CHIP_YELLOW, Callable(),
				hood.t("Added by %s") % String(r.get("by", "")))]
			if on_it and bool(_file.get("cid", false)) and String(r.get("role", "")) == "Suspect":
				out.append(_button("Money" + String(r.get("id", "")), "Ask the bank about them", _check_money.bind(String(r.get("id", "")))))
			return out
		"notes":
			var out: Array = [_row(hood.t(String(r.get("kind", ""))), "", PhoneWindow.FG, Callable(), by)]
			if String(r.get("text", "")) != "":
				out.append(_said(String(r["text"])))
			return out
		"warrants":
			return _warrant_rows(r, on_it)
	return [_row(hood.t(String(r.get("text", ""))), "", PhoneWindow.FG, Callable(), by)]


func _place_and_time(r: Dictionary) -> String:
	var where := String(r.get("where", ""))
	return (where + ", " if where != "" else "") + _ago(int(r.get("ago", 0)))


func _where_is(r: Dictionary) -> String:
	if String(r.get("state", "")) == "lost":
		return hood.t("Lost")
	if _is_ended(r):
		return hood.t("Returned") if String(r["state"]) == "returned" else hood.t("Destroyed")
	if bool(r.get("doubt", false)):
		return hood.t("Doesn't fit")
	return hood.t("Locker") if String(r.get("state", "")) == "locker" else hood.t("With an officer")


func _is_ended(r: Dictionary) -> bool:
	return ["returned", "destroyed"].has(String(r.get("state", "")))


func _warrant_rows(w: Dictionary, on_it: bool) -> Array:
	var state := String(w.get("state", ""))
	var detail: String = hood.t(String(w.get("why", "")))
	if state == "approved":
		detail += ", " + _left(int(w.get("left", 0)))
	if String(w.get("signed_by", "")) != "":
		detail += ", " + hood.t("by %s") % String(w["signed_by"])
	var out: Array = [_row("%s: %s" % [_kind_name(w), String(w.get("name", ""))], hood.t(String(WARRANTS.get(state, state))),
		CHIP_GOOD if state == "approved" else (CHIP_YELLOW if state == "waiting" else PhoneWindow.DIM), Callable(), detail)]
	if String(w.get("signed_by", "")) != "" and w.has("pieces"):
		out.append(_said(hood.t("Pieces reviewed: %d") % int(w["pieces"]), PhoneWindow.DIM))
	if on_it and (state == "waiting" or state == "approved"):
		var id := "back" + String(w["id"])
		out.append(_button(id, "Tap again to take it back" if _is_sure(id) else "Take it back",
			_twice.bind(id, _send.bind("withdraw", {"warrant": String(w["id"])})), CHIP_BAD))
	return out


func _kind_name(w: Dictionary) -> String:
	return hood.t("Arrest") if String(w.get("kind", "")) == "arrest" else hood.t("Search")


## One piece: where it is, and every hand it went through.
func _piece_page() -> Dictionary:
	var rows: Array = [_said(String(_piece.get("text", ""))),
		_row(hood.t(String(_piece.get("type", ""))), _where_is(_piece), CHIP_YELLOW, Callable(), String(_piece.get("where", "")))]
	if bool(_piece.get("doubt", false)):
		rows.append(_para("Doesn't fit. It counts for no warrant.", CHIP_BAD))
	var mine := false
	for ev: Dictionary in _list.get("held", []):
		mine = mine or String(ev.get("id", "")) == String(_piece.get("id", ""))
	var held := String(_piece.get("state", "")) == "held"
	if mine and String(_piece.get("file", "")) == "" and String(_list.get("working", "")) != "":
		rows.append(_button("Attach", "Put it in my case file", _attach))
	if held and mine:
		rows.append(_button("Store", "Hand it in", _send.bind("store", {"evidence": String(_piece.get("id", ""))}), CHIP_GOOD))
		rows.append(_para("At the bank.", PhoneWindow.DIM))
		rows.append(_button("Describe", "Write it down", _form_for.bind("invest_describe")))
		rows.append(_button("Lose", "Tap again to lose it" if _is_sure("lose") else "Lose it", _twice.bind("lose", _on_piece_do.bind("lose")), CHIP_BAD))
		if bool(_piece.get("plant", false)):
			rows.append(_button("Drop", "Tap again to leave it" if _is_sure("drop") else "Leave it at a scene",
				_twice.bind("drop", _plant.bind("scene")), CHIP_BAD))
			rows.append(_button("Pin", "Tap again to say so" if _is_sure("pin") else "Say they had it",
				_twice.bind("pin", _plant.bind("person")), CHIP_BAD))
			rows.append(_para("They: who you just searched.", PhoneWindow.DIM))
	elif String(_piece.get("state", "")) == "lost" and String(_piece.get("file", "")) != "":
		rows.append(_button("Find", "Look for it", _on_piece_do.bind("find")))
		rows.append(_para("At the bank. Not by who lost it.", PhoneWindow.DIM))
	elif not held and String(_piece.get("file", "")) != "" and String(_piece.get("state", "")) == "locker":
		rows.append(_button("Take", "Take it out", _go.bind("invest_take")))
		rows.append(_para("At the bank.", PhoneWindow.DIM))
	if bool(_piece.get("look", false)) and (mine or not held):
		rows.append(_button("Look", "Look closer", _on_piece_do.bind("look")))
		rows.append(_para("At the bank. Does it fit?", PhoneWindow.DIM))
	if bool(_list.get("cid", false)) and bool(_piece.get("prints", false)) and String(_piece.get("file", "")) != "" \
			and String(_piece.get("state", "")) != "lost" and not _is_ended(_piece):
		rows.append(_button("Prints", "Compare the prints", _on_piece_do.bind("check_prints")))
		if bool(_list.get("take_prints", false)):
			rows.append(_button("Match", "Compare with a person", _form_for.bind("invest_match")))
		rows.append(_para("At the bank.", PhoneWindow.DIM))
	if bool(_list.get("ends", false)) and bool(_piece.get("seized", false)) and String(_piece.get("state", "")) == "locker":
		rows.append(_button("GiveBack", "Give it back", _form_for.bind("invest_end", {"how": "give_back"})))
		rows.append(_button("Destroy", "Destroy it", _form_for.bind("invest_end", {"how": "destroy"}), CHIP_BAD))
		rows.append(_para("A Lieutenant, at the bank.", PhoneWindow.DIM))
	rows.append(_head("Who had it"))
	var custody: Array = _piece.get("custody", [])
	for i in range(custody.size() - 1, -1, -1):
		var line: Dictionary = custody[i]
		var why := String(line.get("why", ""))
		var words := why.length() > SHORT_MAX or String(line.get("act", "")).begins_with("Wrote it down") \
			or String(line.get("act", "")) == "Looked closer"   # somebody's own words
		rows.append(_row(hood.t(String(line.get("act", ""))) + (": " + hood.t(why) if why != "" and not words else ""), "", PhoneWindow.FG,
			Callable(), "%s, %s" % [hood.t(String(line.get("by", ""))), _ago(int(line.get("ago", 0)))]))
		if why != "" and words:
			rows.append(_said("\"%s\"" % why))
	return _page("Evidence", rows)


func _take(why: String) -> void:
	_send("take", {"evidence": String(_piece.get("id", "")), "why": why})
	_go("invest_piece")


func _say_who_page() -> Dictionary:
	var rows: Array = [_para("Who tells you? Stand next to them.")]
	for p: Dictionary in _people:
		rows.append(_row(String(p.get("name", "")), "", PhoneWindow.FG, _pick_person.bind(p)))
	if _people.is_empty():
		rows.append(_para("Nobody is close enough.", PhoneWindow.DIM))
	rows.append(_button("Again", "Look again", _ask_people_again))
	return _page("Take a statement", rows)


func _say_page() -> Dictionary:
	var ready: bool = _form.has("saw") and _form.has("how")
	return _page("Take a statement", [_said(hood.t("What did %s tell you?") % String(_form.get("name", ""))), _field_row("Tap here: their words"),
		_long_text(), _choices(SAW, _pick.bind("saw"), String(_form.get("saw", ""))), _head("How do they know?"),
		_choices(HOW, _pick.bind("how"), String(_form.get("how", ""))),
		_button("Ask", "Ask them to confirm it", _ask_them, CHIP_GOOD if ready else PhoneWindow.DIM)])


func _ask_them() -> void:
	_submit("statement", {"peer": int(_form.get("peer", 0)), "saw": String(_form.get("saw", "")), "how": String(_form.get("how", "")),
		"text": _text})


func _check_page() -> Dictionary:
	return _page("Record check", [_said(hood.t("The last %d days. Each check is logged.") % int(_file.get("days", 7))),
		_field_row("Tap here: plate or serial number"), _para("Only serials you found.", PhoneWindow.DIM),
		_grid([_entry("Plate", "Check the plate", _check.bind("check_car", "plate")),
			_entry("Serial", "Check the serial", _check.bind("check_item", "serial"))])])


func _check(op: String, key: String) -> void:
	_submit(op, {key: _text})


func _warrant_page() -> Dictionary:
	var kind := String(_form.get("kind", "search"))
	var rows: Array = [_choices([["search", "Search"], ["arrest", "Arrest"]], _pick.bind("kind"), kind), _head("On whom?")]
	var any := false
	for t: Dictionary in _file.get("targets", []):
		if kind == "arrest" and String(t.get("person", "")) == "":
			continue
		any = true
		var on: bool = String(t.get("person", "")) == String(_form.get("person", "")) and String(t.get("plate", "")) == String(_form.get("plate", "")) \
			and String(t.get("shop", "")) == String(_form.get("shop", "")) \
			and _form.has("person")
		rows.append(_row(String(t.get("name", "")), hood.t("Picked") if on else "", CHIP_GOOD, _pick_target.bind(t)))
	if not any:
		rows.append(_para("Add a suspect first." if kind == "arrest" else "Add a suspect or check a plate first.", CHIP_BAD))
	if kind == "arrest":
		rows.append(_para("One piece must point at them.", PhoneWindow.DIM))
	elif bool(_file.get("shops", false)):
		rows.append(_para("A shop's books? Stand in that shop.", PhoneWindow.DIM))
	rows.append(_head("What for?"))
	rows.append(_choices(WHY, _pick.bind("why"), String(_form.get("why", ""))))
	rows.append(_button("Send", "Ask for it", _ask_warrant, CHIP_GOOD if _form.has("person") and _form.has("why") else PhoneWindow.DIM))
	rows.append(_para("A Lieutenant who is not on the case signs it. It waits until one does.", PhoneWindow.DIM))
	return _page("Ask for a warrant", rows)


func _pick_target(t: Dictionary) -> void:
	_form["person"] = String(t.get("person", ""))
	_form["plate"] = String(t.get("plate", ""))
	_form["shop"] = String(t.get("shop", ""))
	_refresh()


func _ask_warrant() -> void:
	_submit("warrant", {"kind": String(_form.get("kind", "")), "person": String(_form.get("person", "")),
		"plate": String(_form.get("plate", "")), "shop": String(_form.get("shop", "")), "why": String(_form.get("why", ""))})


func _sign_page() -> Dictionary:
	var rows: Array = []
	for w: Dictionary in _list.get("to_sign", []):
		rows.append(_row("%s: %s" % [_kind_name(w), String(w.get("name", ""))], "", PhoneWindow.FG, _open_sign.bind(w),
			"%s, %s" % [_file_name(String(w.get("file", ""))), _ago(int(w.get("ago", 0)))]))
	return _page("To sign", rows if not rows.is_empty() else [_para("Nothing to sign.")])


func _open_sign(w: Dictionary) -> void:
	_sign = w.duplicate()
	_go("invest_sign_one")


func _sign_one_page() -> Dictionary:
	if _sign.is_empty():
		return _page("To sign", [_para("Nothing to sign.")])
	return _page("To sign", [_row(_kind_name(_sign), hood.t(String(_sign.get("why", ""))), CHIP_YELLOW, Callable(), String(_sign.get("name", ""))),
		_row(hood.t("Asked by"), String(_sign.get("by", ""))),
		_row(hood.t("Pieces that count"), str(int(_sign.get("pieces", 0)))),
		_row(hood.t("Separate sources"), str(int(_sign.get("sources", 0)))), _row(hood.t("Kinds of evidence"), str(int(_sign.get("kinds", 0)))),
		_button("Read", "Read the case file", _open_file.bind(String(_sign.get("file", "")))),
		_button("Yes", "Tap again to sign" if _is_sure("yes") else "Sign it", _twice.bind("yes", _decide.bind(true)), CHIP_GOOD),
		_button("No", "Refuse it", _decide.bind(false), CHIP_BAD)])


# ------------------------------------------------------------------ typing (parts/phone_keys.gd, as in views/police.gd)

## The text box of a form, one line; the whole text stands under it when it is longer (_long_text).
func _field_row(hint: String) -> Dictionary:
	return {"title": "", "render": _add_field.bind(hint), "sig": "%s|%s" % [_text, _typing()]}


func _long_text() -> Dictionary:
	return _said(_text) if _Row.text_width(_text, _Row.TEXT) > FIELD_W else {}


func _add_field(_ui, list: VBoxContainer, hint: String) -> void:
	var page: Control = null
	var police = _police()
	for entry: Dictionary in (police.get(&"_pages") if police != null else []):
		if entry["list"] == list:
			page = entry["page"]
	var field := LineEdit.new()
	field.name = "InvestText"
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.placeholder_text = hood.t(hint)
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size = Vector2(0, _Row.ROW_H)
	field.add_theme_font_override("font", _Row.font())
	field.add_theme_font_size_override("font_size", _Row.TEXT)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var typing := _typing()
	var sb: StyleBoxFlat = _Row.frame_box(PhoneWindow.BG, PhoneWindow.FG if typing else PhoneWindow.OUTLINE, _Row.BORDER)
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, sb)
	field.text = _text + ("_" if typing else "")
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_typing(page)
			field.accept_event())
	list.add_child(field)


func _keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _typing() -> bool:
	var keys = _keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


func _start_typing(page: Control) -> void:
	var keys = _keys()
	if keys == null or not is_instance_valid(keys):
		return
	if not keys.stopped.is_connected(_on_keys_stopped):
		keys.stopped.connect(_on_keys_stopped)
	keys.begin(self, _on_key, page)
	_refresh()


func _stop_typing() -> void:
	var keys = _keys()
	if keys != null and is_instance_valid(keys) and bool(keys.typing_for(self)):
		keys.end(self)


func _on_keys_stopped(who: Object) -> void:
	if who == self:
		_refresh()


## One key typed. Enter and Esc stop typing: the buttons under the box send it.
func _on_key(event: InputEventKey) -> void:
	var keys = _keys()
	if keys == null or not is_instance_valid(keys):
		return
	if event.keycode == KEY_ESCAPE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		_stop_typing()
		return
	var most := TEXT_MAX if _mode() in ["invest_note", "invest_say", "invest_describe"] else SHORT_MAX
	var typed: String = keys.edit(_text, event, most)
	if typed != _text:
		_text = typed
		_refresh()
