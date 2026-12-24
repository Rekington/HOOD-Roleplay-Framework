extends Node
## The line box window on this computer (switches `line_box` and `line_cutting`; server hood_rp_server/modules/line_box.gd,
## docs/line_box.md; the boxes in the world, the bar and the watch: parts/line_box.gd). MIT, by Rekington.
##
## One window, four faces:
## - MENU at a power box (line_box_menu): the homes it looks after (your own with its power and its line), its lamp in words, what is inside, the box's own steps (open, look, padlock, take ...)
##   and, once open, every place of the box with FIND, LISTEN, BORROW, CUT and LEAVE.
## - A PUZZLE (line_box_puzzle {kind, ...}), our own small games before a bar: screws (press as the marker crosses the
##   slot), tumbler (the same, narrower), tags (the post whose three symbols match the hum), clips (the order shown for a
##   few seconds), pulse (press on the pulse), hide (pick a spot), aerial (turn it to the peak, a number 0 to 9), needle
##   (keep the drifting needle in the middle band with the two buttons or the arrow keys). Answers go to the server
##   (line_box {op: "answer", act, ...}), which knows the right one and checks the time taken.
## - The SATCHEL 89 (line_box_satchel): START, LINES, CHART, LOG, JOBS and, on a borrowed line, LINE.
## - The dealer's LINE GEAR list (line_box_shop).
## Closing the window during a puzzle stops the stage. Engine.get_meta(&"hood_rp_line_box"): open_box(id).
## Game pieces used: hood.ui window / open / close / text / title / button / toast; UIManager.find_window; LineEdit; Input.

const META := &"hood_rp_line_box"
const WINDOW := &"hood_rp_line_box"
const FEATURE := "line_box"
const WIDTH := 460
const TEXT_WIDTH := 420.0
const TRACK := 380.0
const SYMBOL_MARKS := {"circle": "O", "square": "#", "triangle": "^", "star": "*", "bar": "=", "cross": "X"}
const ZONE := 0.14                 # the screw's slot, of the track
const SWING := 0.9                 # sweeps a second
const PULSE_EVERY := 1.4           # seconds between pulses
const PULSE_WIDE := 0.22           # seconds a pulse is on
const CELL_MARKS := {-1: "?", 0: ".", 1: "#", 2: ":", 3: "@"}
const TABS := [["start", "START"], ["lines", "LINES"], ["chart", "CHART"], ["log", "LOG"], ["jobs", "JOBS"], ["line", "LINE"]]

var hood
var net: Node
var _box: VBoxContainer
var _face := ""                    # menu, puzzle, satchel, shop
var _menu := {}
var _puzzle := {}
var _satchel := {}
var _shop := {}
var _tab := "start"
var _pick := ""                    # the place picked in the menu
var _play := {}                    # the puzzle's state: {t, pos, dir, misses, done, needle, out, ...}
var _marker: ColorRect
var _zone: ColorRect
var _track: ColorRect
var _status: Label
var _slider: HSlider
var _field_host: LineEdit
var _field_title: LineEdit
var _field_text: LineEdit


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Power box", func(b: VBoxContainer, _w: Node) -> void: _box = b,
		{"width": WIDTH, "on_open": func(_w: Node) -> void: _draw(), "on_close": _on_close})
	net.on("line_box_menu", _on_menu)
	net.on("line_box_puzzle", _on_puzzle)
	net.on("line_box_satchel", _on_satchel)
	net.on("line_box_shop", _on_shop)
	net.on("line_box_result", _on_result)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_face = ""
			_puzzle = {}
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## The interact key on a box (parts/line_box.gd).
func open_box(id: String) -> void:
	_pick = ""
	net.request("line_box", {"op": "menu", "box": id})


# ------------------------------------------------------------------ the server's word

func _on_menu(data: Variant) -> void:
	if not data is Dictionary:
		return
	if bool((data as Dictionary).get("far", false)):
		hood.ui.toast(hood.t("Walk up to the box."), 0)
		return
	_menu = (data as Dictionary).duplicate(true)
	if not _puzzle.is_empty():
		return   # a puzzle is up: the menu waits behind it
	_show("menu")


func _on_puzzle(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if str(d.get("kind", "")) == "":
		var was := not _puzzle.is_empty()
		_puzzle = {}
		_play = {}
		if was and _face == "puzzle":
			if _menu.is_empty():
				hood.ui.close(WINDOW)
			else:
				_show("menu")
		return
	_puzzle = d.duplicate(true)
	_play = {"t": 0.0, "pos": 0.0, "dir": 1.0, "misses": [], "miss": 0, "done": 0, "order": [], "needle": 0.5,
		"push": 0.0, "out": 0.0, "was_in": true, "drift": randf_range(-1.0, 1.0), "sent": false, "ms": Time.get_ticks_msec()}
	_show("puzzle")


func _on_satchel(data: Variant) -> void:
	if not data is Dictionary:
		return
	if not bool((data as Dictionary).get("has", false)):
		hood.ui.toast(hood.t("You need a Satchel 89."), 0)
		return
	_satchel = (data as Dictionary).duplicate(true)
	if _face == "puzzle" and not _puzzle.is_empty():
		return
	_show("satchel")


func _on_shop(data: Variant) -> void:
	if not data is Dictionary:
		return
	_shop = (data as Dictionary).duplicate(true)
	if bool(_shop.get("open", false)):
		_show("shop")


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var text := str((data as Dictionary).get("text", ""))
	if text != "":
		hood.ui.toast(hood.t(text), 1 if bool((data as Dictionary).get("ok", false)) else 0)
	if _face == "satchel" and str((data as Dictionary).get("op", "")) in ["wipe", "post", "job_take", "stage"]:
		net.request("line_box", {"op": "satchel"})


func _show(face: String) -> void:
	_face = face
	var w = UIManager.find_window(WINDOW)
	if w != null and w.is_open:
		_draw()
	else:
		hood.ui.open(WINDOW)


func _on_close(_w: Node) -> void:
	if not _puzzle.is_empty():
		net.request("line_box", {"op": "stop"})
	_puzzle = {}
	_play = {}
	_face = ""


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_marker = null
	_zone = null
	_track = null
	_status = null
	_slider = null
	match _face:
		"menu":
			_draw_menu()
		"puzzle":
			_draw_puzzle()
		"satchel":
			_draw_satchel()
		"shop":
			_draw_shop()


func _draw_menu() -> void:
	var id := str(_menu.get("box", ""))
	_box.add_child(hood.ui.title(hood.t(str(_menu.get("label", "Power box")))))
	var lamp := str(_menu.get("lamp", "green"))
	var words := {"green": "green dot", "amber": "amber ring", "red": "red cross", "blink": "slow blinking dot", "out": "no light"}
	_say(hood.t("Lamp: %s.") % hood.t(String(words.get(lamp, lamp))) + ("  " + hood.t("A padlock hangs on it.") if bool(_menu.get("lock", false)) else ""))
	for line: Variant in _menu.get("notes", []) if _menu.get("notes") is Array else []:
		_say(hood.t(str(line)))
	_draw_homes()
	for line: Variant in _menu.get("inside", []):
		_say(hood.t(str(line)))
	var row := HFlowContainer.new()
	var by_place := ["find", "listen", "borrow", "cut", "leave"]
	for a: Variant in _menu.get("actions", []):
		if not a is Dictionary or by_place.has(str((a as Dictionary).get("id", ""))):
			continue
		var act := str((a as Dictionary)["id"])
		row.add_child(hood.ui.button(hood.t(str((a as Dictionary).get("label", act))), func() -> void: _start(id, act, "")))
	if row.get_child_count() > 0:
		_box.add_child(row)
	var places: Array = _menu.get("places", []) if _menu.get("places") is Array else []
	var has_place_acts := false
	for a: Variant in _menu.get("actions", []):
		has_place_acts = has_place_acts or (a is Dictionary and by_place.has(str((a as Dictionary).get("id", ""))))
	if not bool(_menu.get("open", false)) or not has_place_acts:
		return
	_box.add_child(hood.ui.title(hood.t("Lines in this box")))
	if places.is_empty():
		_say(hood.t("No place here has a line yet."))
		return
	for p: Variant in places:
		if not p is Dictionary:
			continue
		var pid := str((p as Dictionary).get("pid", ""))
		var found := bool((p as Dictionary).get("found", false))
		var label: String = str((p as Dictionary).get("label", pid)) + ("  [%s]" % hood.t("found") if found else "") \
			+ ("  [%s]" % hood.t("job") if bool((p as Dictionary).get("job", false)) else "")
		_say(label)
		var acts := HFlowContainer.new()
		for a: Variant in _menu.get("actions", []):
			if not a is Dictionary:
				continue
			var act := str((a as Dictionary).get("id", ""))
			if not by_place.has(act) or (act == "find") == found:
				continue
			acts.add_child(hood.ui.button(hood.t(str((a as Dictionary).get("label", act))), func() -> void: _start(id, act, pid)))
		_box.add_child(acts)


## The homes on this box. Yours has its power and its line under it; of the others only that they are there.
func _draw_homes() -> void:
	var homes: Array = _menu.get("homes", []) if _menu.get("homes") is Array else []
	if str(_menu.get("kind", "home")) != "shop":
		_box.add_child(hood.ui.title(hood.t("Homes on this box")))
		if homes.is_empty():
			var there := str(_menu.get("homes_at", ""))
			_say(hood.t("No homes on this floor.") + ("" if there == "" else "\n" + hood.t("The homes here are on another box: %s.") % there))
	for h: Variant in homes:
		if h is Dictionary:
			_say("\n".join(home_lines(h)))


## The lines of one home. Its own function for the tester.
func home_lines(h: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if not bool(h.get("mine", false)):
		out.append(str(h.get("label", "")))
		return out
	out.append("%s  [%s]" % [str(h.get("label", "")), hood.t("yours")])
	if not bool(h.get("fuse", false)):
		out.append(hood.t("Power: no fuse box in it yet."))
	elif not bool(h.get("live", false)):
		out.append(hood.t("Power: off at your fuse box."))
	else:
		out.append(hood.t("Power: %d W now, %d W with every shelf full.") % [int(h.get("used", 0)), maxi(int(h.get("peak", 0)), int(h.get("used", 0)))])
	out.append(hood.t(String({"up": "Internet line: up.", "down": "Internet line: down."}.get(str(h.get("line", "")), "Internet line: no broadband yet."))))
	return out


func _start(box_id: String, act: String, pid: String) -> void:
	net.request("line_box", {"op": "start", "box": box_id, "act": act, "pid": pid})


func _draw_puzzle() -> void:
	var kind := str(_puzzle.get("kind", ""))
	var titles := {"screws": "The four screws", "tumbler": "The padlock's tumblers", "tags": "Find the line", "clips": "Three clips",
		"pulse": "The pulse", "hide": "Where does it go?", "aerial": "Turn the aerial", "needle": "Hold the needle"}
	_box.add_child(hood.ui.title(hood.t(String(titles.get(kind, "Power box")))))
	match kind:
		"screws", "tumbler":
			_say(hood.t("Press TURN when the marker is in the slot. Too many misses on one strips it.") if kind == "screws"
				else hood.t("Press SET when the marker is in the slot. A miss may break the lockpick."))
			_make_track(ZONE if kind == "screws" else ZONE * 0.6)
			_status = _say("")
			_box.add_child(hood.ui.button(hood.t("TURN" if kind == "screws" else "SET"), _press_timing))
		"pulse":
			_say(hood.t("Press CUT when the pulse lights. A miss shorts the tester."))
			_make_track(0.0)
			_status = _say("")
			_box.add_child(hood.ui.button(hood.t("CUT"), _press_pulse))
		"tags":
			var hum: Array = _puzzle.get("hum", []) if _puzzle.get("hum") is Array else []
			_say(hood.t("For %s the tester hums: %s") % [str(_puzzle.get("place", "")), _symbols(hum)])
			_status = _say("")
			var grid := GridContainer.new()
			grid.columns = 3
			var grey: Array = _puzzle.get("grey", []) if _puzzle.get("grey") is Array else []
			var posts: Array = _puzzle.get("posts", []) if _puzzle.get("posts") is Array else []
			for i: int in posts.size():
				var post: Dictionary = posts[i] if posts[i] is Dictionary else {}
				var tag: Array = post.get("s", []) if post.get("s") is Array else []
				var b: Button = hood.ui.button("%s  %s" % [str(post.get("n", "")), _marks(tag)], _answer.bind({"post": i}))
				b.tooltip_text = _symbols(tag)
				b.disabled = grey.any(func(g: Variant) -> bool: return (g is int or g is float) and int(g) == i)
				grid.add_child(b)
			_box.add_child(grid)
		"clips":
			_status = _say(hood.t("Watch the order: %s") % _clip_words(_puzzle.get("order", [])))
			var row := HBoxContainer.new()
			for clip: Array in [[1, "circle"], [2, "square"], [3, "triangle"]]:
				row.add_child(hood.ui.button("%d %s" % [int(clip[0]), String(SYMBOL_MARKS[clip[1]])], _press_clip.bind(int(clip[0]))))
			_box.add_child(row)
		"hide":
			_say(hood.t("Behind the cable bundle is harder to see, and takes longer."))
			var spots: Array = _puzzle.get("spots", []) if _puzzle.get("spots") is Array else []
			for i: int in spots.size():
				_box.add_child(hood.ui.button(hood.t(str(spots[i])).to_upper(), _answer.bind({"spot": i})))
		"aerial":
			_say(hood.t("Turn it slowly. Clip it where the signal is 9."))
			_slider = HSlider.new()
			_slider.min_value = 0.0
			_slider.max_value = 1.0
			_slider.step = 0.005
			_slider.custom_minimum_size = Vector2(TRACK, 24)
			_slider.value_changed.connect(func(_v: float) -> void: _tell_aerial())
			_box.add_child(_slider)
			_status = _say("")
			_box.add_child(hood.ui.button(hood.t("CLIP IT HERE"), func() -> void: _answer({"turn": _slider.value})))
			_tell_aerial()
		"needle":
			_say(hood.t("Listening to %s. Keep the needle in the middle band: hold < and > or the arrow keys.") % str(_puzzle.get("place", "")))
			_make_track(float(_puzzle.get("band", 0.16)) * 2.0)
			_status = _say("")
			var row := HBoxContainer.new()
			var left: Button = hood.ui.button("<", func() -> void: pass)
			left.button_down.connect(func() -> void: _play["push"] = -1.0)
			left.button_up.connect(func() -> void: _play["push"] = 0.0)
			var right: Button = hood.ui.button(">", func() -> void: pass)
			right.button_down.connect(func() -> void: _play["push"] = 1.0)
			right.button_up.connect(func() -> void: _play["push"] = 0.0)
			row.add_child(left)
			row.add_child(right)
			_box.add_child(row)
	_box.add_child(hood.ui.button(hood.t("STOP"), func() -> void: hood.ui.close(WINDOW)))


func _make_track(zone: float) -> void:
	_track = ColorRect.new()
	_track.color = UITheme.PANEL_LIGHT
	_track.custom_minimum_size = Vector2(TRACK, 22)
	_track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.add_child(_track)
	_zone = ColorRect.new()
	_zone.color = Color(0.3, 0.75, 0.4, 0.8)
	_zone.size = Vector2(TRACK * zone, 22)
	_zone.position = Vector2(TRACK * (0.5 - zone * 0.5), 0)
	_zone.visible = zone > 0.0
	_track.add_child(_zone)
	_marker = ColorRect.new()
	_marker.color = UITheme.ACCENT
	_marker.size = Vector2(6, 22)
	_track.add_child(_marker)


func _process(delta: float) -> void:
	if _face != "puzzle" or _puzzle.is_empty() or _play.is_empty() or bool(_play.get("sent", false)):
		return
	_play["t"] = float(_play["t"]) + delta
	var kind := str(_puzzle.get("kind", ""))
	match kind:
		"screws", "tumbler":
			var pos := float(_play["pos"]) + float(_play["dir"]) * delta * SWING * (1.0 + 0.25 * int(_play["done"]))
			if pos >= 1.0 or pos <= 0.0:
				_play["dir"] = -float(_play["dir"])
				pos = clampf(pos, 0.0, 1.0)
			_play["pos"] = pos
			_put_marker(pos)
			var many := int(_puzzle.get("screws", _puzzle.get("rounds", 4)))
			if is_instance_valid(_status):
				_status.text = "%d / %d   %s %d" % [int(_play["done"]), many, hood.t("misses"), int(_play["miss"])]
		"pulse":
			var phase := fmod(float(_play["t"]), PULSE_EVERY)
			_play["lit"] = phase < PULSE_WIDE
			if is_instance_valid(_marker):
				_marker.color = Color(1.0, 0.85, 0.2) if bool(_play["lit"]) else UITheme.ACCENT
				_marker.size = Vector2(TRACK if bool(_play["lit"]) else 6.0, 22)
				_put_marker(0.0 if bool(_play["lit"]) else phase / PULSE_EVERY)
			if is_instance_valid(_status):
				_status.text = "%d / %d" % [int(_play["done"]), int(_puzzle.get("presses", 3))]
		"tags":
			var left := float(_puzzle.get("seconds", 30)) - float(_play["t"])
			if is_instance_valid(_status):
				_status.text = hood.t("%d s left") % maxi(ceili(left), 0)
		"clips":
			if float(_play["t"]) >= float(_puzzle.get("show", 3.0)) and is_instance_valid(_status) and not bool(_play.get("hid", false)):
				_play["hid"] = true
				_status.text = hood.t("Now clip them on in that order.")
		"needle":
			_needle(delta)


func _put_marker(pos: float) -> void:
	if is_instance_valid(_marker):
		_marker.position = Vector2(clampf(pos, 0.0, 1.0) * (TRACK - _marker.size.x), 0)


func _press_timing() -> void:
	if _play.is_empty() or bool(_play.get("sent", false)):
		return
	var zone := ZONE if str(_puzzle.get("kind", "")) == "screws" else ZONE * 0.6
	var pos := float(_play["pos"])
	var misses: Array = _play["misses"]
	while misses.size() <= int(_play["done"]):
		misses.append(0)
	if absf(pos - 0.5) <= zone * 0.5:
		_play["done"] = int(_play["done"]) + 1
	else:
		_play["miss"] = int(_play["miss"]) + 1
		misses[int(_play["done"])] = int(misses[int(_play["done"])]) + 1
		if str(_puzzle.get("kind", "")) == "screws" and int(misses[int(_play["done"])]) >= int(_puzzle.get("misses", 3)):
			_answer({"misses": misses, "stripped": true})
			return
	if str(_puzzle.get("kind", "")) == "screws" and int(_play["done"]) >= int(_puzzle.get("screws", 4)):
		_answer({"misses": misses, "stripped": false})
	elif str(_puzzle.get("kind", "")) == "tumbler":
		if int(_play["miss"]) > 6:
			_answer({"ok": false, "misses": int(_play["miss"])})
		elif int(_play["done"]) >= int(_puzzle.get("rounds", 2)):
			_answer({"ok": true, "misses": int(_play["miss"])})


func _press_pulse() -> void:
	if _play.is_empty() or bool(_play.get("sent", false)):
		return
	if not bool(_play.get("lit", false)):
		_answer({"misses": 1})
		return
	_play["done"] = int(_play["done"]) + 1
	_play["t"] = PULSE_WIDE   # the same pulse counts once
	if int(_play["done"]) >= int(_puzzle.get("presses", 3)):
		_answer({"misses": 0})


func _press_clip(n: int) -> void:
	if _play.is_empty() or bool(_play.get("sent", false)) or float(_play["t"]) < float(_puzzle.get("show", 3.0)):
		return
	(_play["order"] as Array).append(n)
	if is_instance_valid(_status):
		_status.text = hood.t("Clipped: %s") % _clip_words(_play["order"])
	if (_play["order"] as Array).size() >= 3:
		_answer({"order": _play["order"]})


func _tell_aerial() -> void:
	if not is_instance_valid(_slider) or not is_instance_valid(_status):
		return
	var peak := float(_puzzle.get("peak", 0.5))
	var strength := clampi(roundi(9.0 * maxf(0.0, 1.0 - absf(_slider.value - peak) / 0.35)), 0, 9)
	_status.text = "%s: %d   %s" % [hood.t("Signal"), strength, "|".repeat(strength)]


## The needle drifts; the player pushes it back. Leaving the band is a slip; out too long drops the line.
func _needle(delta: float) -> void:
	var push := float(_play["push"])
	if Input.is_key_pressed(KEY_LEFT):
		push = -1.0
	elif Input.is_key_pressed(KEY_RIGHT):
		push = 1.0
	if randf() < delta * 0.8:
		_play["drift"] = randf_range(-1.0, 1.0)
	var speed := 0.28 * float(_puzzle.get("drift", 1.0))
	var needle := clampf(float(_play["needle"]) + (float(_play["drift"]) * speed + push * 0.45) * delta, 0.0, 1.0)
	_play["needle"] = needle
	_put_marker(needle)
	var band := float(_puzzle.get("band", 0.16))
	var inside := absf(needle - 0.5) <= band
	if not inside:
		_play["out"] = float(_play["out"]) + delta
		if bool(_play["was_in"]):
			net.request("line_box", {"op": "slip"})
		if float(_play["out"]) >= float(_puzzle.get("out", 2.0)):
			_play["sent"] = true
			net.request("line_box", {"op": "drop"})
	else:
		_play["out"] = 0.0
	_play["was_in"] = inside
	if is_instance_valid(_status):
		var left := float(_puzzle.get("seconds", 60)) - float(_play["t"])
		_status.text = "%s   %d s" % [hood.t("On the band") if inside else hood.t("Off the band!"), maxi(ceili(left), 0)]


func _answer(more: Dictionary) -> void:
	if _play.is_empty() or bool(_play.get("sent", false)):
		return
	_play["sent"] = true
	var ask := {"op": "answer", "act": str(_puzzle.get("act", ""))}
	ask.merge(more, true)
	net.request("line_box", ask)


# ------------------------------------------------------------------ the Satchel 89

func _draw_satchel() -> void:
	_box.add_child(hood.ui.title("SATCHEL 89"))
	var tabs := HFlowContainer.new()
	for t: Array in TABS:
		if String(t[0]) == "line" and (_satchel.get("borrow", {}) as Dictionary).is_empty():
			continue
		var b: Button = hood.ui.button(("> " if _tab == String(t[0]) else "") + String(t[1]), _set_tab.bind(String(t[0])))
		tabs.add_child(b)
	_box.add_child(tabs)
	match _tab:
		"start":
			_say("%s  %s" % [hood.t("Satchel 89 ready."), str(_satchel.get("now", ""))])
			if int(_satchel.get("down", 0)) > 0:
				_say(hood.t("Down after a spark: %d s.") % int(_satchel["down"]))
			_say(hood.t("Lines found: %d") % (_satchel.get("lines", []) as Array).size())
			var job: Dictionary = _satchel.get("job", {}) if _satchel.get("job") is Dictionary else {}
			_say(hood.t("Job: %s") % (str(job.get("text", "")) if not job.is_empty() else hood.t("none")))
			if not (_satchel.get("borrow", {}) as Dictionary).is_empty():
				_say(hood.t("On a borrowed line: %d s left.") % int((_satchel["borrow"] as Dictionary).get("left", 0)))
		"lines":
			var lines: Array = _satchel.get("lines", []) if _satchel.get("lines") is Array else []
			if lines.is_empty():
				_say(hood.t("No lines found. Find one at a power box with the Line Tester."))
			for l: Variant in lines:
				if not l is Dictionary:
					continue
				var r: Dictionary = l
				_say("%s, %s  (%d min)" % [str(r.get("label", "")), str(r.get("where", "")), int(r.get("left", 0))])
				if bool(r.get("relay", false)):
					var row := HBoxContainer.new()
					row.add_child(hood.ui.button(hood.t("LISTEN BY RADIO"), _remote.bind(str(r.get("box", "")), "listen", str(r.get("pid", "")))))
					if bool(r.get("device", false)):
						row.add_child(hood.ui.button(hood.t("READ BY RADIO"), _remote.bind(str(r.get("box", "")), "read", str(r.get("pid", "")))))
					_box.add_child(row)
		"chart":
			_say(hood.t("Last 12 hours in %d minute blocks, oldest first. . quiet, # somebody in, : the line in use, @ both, ? not heard.")
				% int(_satchel.get("block_minutes", 10)))
			var charts: Array = _satchel.get("chart", []) if _satchel.get("chart") is Array else []
			if charts.is_empty():
				_say(hood.t("Nothing heard yet."))
			for c: Variant in charts:
				if not c is Dictionary:
					continue
				var marks := ""
				for cell: Variant in (c as Dictionary).get("cells", []):
					marks += String(CELL_MARKS.get(int(cell) if (cell is int or cell is float) else -1, "?"))
				_say(str((c as Dictionary).get("label", "")))
				var line: Label = hood.ui.text(marks, false)
				line.autowrap_mode = TextServer.AUTOWRAP_OFF
				line.clip_text = true
				line.custom_minimum_size.x = TEXT_WIDTH
				_box.add_child(line)
		"log":
			if str(_satchel.get("wiped", "")) != "":
				_say(hood.t("Log wiped at %s.") % str(_satchel["wiped"]))
			var rows: Array = _satchel.get("log", []) if _satchel.get("log") is Array else []
			if rows.is_empty():
				_say(hood.t("The log is empty."))
			for r: Variant in rows:
				if r is Dictionary:
					_say("%s  %s  %s" % [str((r as Dictionary).get("t", "")), str((r as Dictionary).get("p", "")), str((r as Dictionary).get("w", ""))])
			_box.add_child(hood.ui.button(hood.t("WIPE THE LOG"), func() -> void: net.request("line_box", {"op": "wipe"})))
		"jobs":
			var job: Dictionary = _satchel.get("job", {}) if _satchel.get("job") is Dictionary else {}
			if not job.is_empty():
				_say(hood.t("Yours: %s. $%d, %d min left.") % [str(job.get("text", "")), int(job.get("pay", 0)), int(job.get("left", 0))])
				_box.add_child(hood.ui.button(hood.t("DROP IT"), func() -> void: net.request("line_box", {"op": "job_drop"})))
				return
			_say(hood.t("KASTEL line jobs. One at a time, paid in cash."))
			var offers: Array = _satchel.get("jobs", []) if _satchel.get("jobs") is Array else []
			if offers.is_empty():
				_say(hood.t("Nothing on offer now."))
			for i: int in offers.size():
				var o: Dictionary = offers[i] if offers[i] is Dictionary else {}
				_say("%s  $%d" % [str(o.get("text", "")), int(o.get("pay", 0))])
				_box.add_child(hood.ui.button(hood.t("TAKE IT"), func() -> void: net.request("line_box", {"op": "job_take", "i": i})))
		"line":
			var b: Dictionary = _satchel.get("borrow", {}) if _satchel.get("borrow") is Dictionary else {}
			_say(hood.t("On the line of %s, %d s left.") % [str(b.get("label", "")), int(b.get("left", 0))])
			var names: Array = b.get("boxes", []) if b.get("boxes") is Array else []
			_say(hood.t("Boxes on it: %s") % (", ".join(PackedStringArray(names.map(func(v: Variant) -> String: return str(v)))) if not names.is_empty() else hood.t("none")))
			_say(hood.t("Computers on it: %d") % int(b.get("computers", 0)))
			_say(hood.t("Post on a board with no name:"))
			_field_host = _entry("Board address", 40)
			_field_title = _entry("Title", 40)
			_field_text = _entry("Text", 400)
			_box.add_child(hood.ui.button(hood.t("POST"), func() -> void:
				net.request("line_box", {"op": "post", "host": _field_host.text, "title": _field_title.text, "text": _field_text.text})))
	_box.add_child(hood.ui.button(hood.t("CLOSE"), func() -> void: hood.ui.close(WINDOW)))


func _set_tab(tab: String) -> void:
	_tab = tab
	net.request("line_box", {"op": "satchel"})
	_draw()


func _remote(box_id: String, act: String, pid: String) -> void:
	net.request("line_box", {"op": "remote", "box": box_id, "act": act, "pid": pid})


# ------------------------------------------------------------------ the dealer

func _draw_shop() -> void:
	_box.add_child(hood.ui.title(hood.t("Line gear")))
	_say(hood.t("Cash only. Keep it out of sight."))
	for r: Variant in _shop.get("rows", []):
		if not r is Dictionary:
			continue
		var id := str((r as Dictionary).get("id", ""))
		_say("%s, $%d. %s" % [str((r as Dictionary).get("name", id)), int((r as Dictionary).get("price", 0)), str((r as Dictionary).get("text", ""))])
		_box.add_child(hood.ui.button(hood.t("BUY"), func() -> void: net.request("line_box", {"op": "buy", "item": id})))
	_box.add_child(hood.ui.button(hood.t("CLOSE"), func() -> void: hood.ui.close(WINDOW)))


# ------------------------------------------------------------------ words

func _symbols(tag: Array) -> String:
	return ", ".join(PackedStringArray(tag.map(func(s: Variant) -> String: return "%s %s" % [str(SYMBOL_MARKS.get(str(s), "?")), hood.t(str(s))])))


func _marks(tag: Array) -> String:
	return " ".join(PackedStringArray(tag.map(func(s: Variant) -> String: return str(SYMBOL_MARKS.get(str(s), "?")))))


func _clip_words(order: Variant) -> String:
	var names := {1: "1 circle", 2: "2 square", 3: "3 triangle"}
	var out := PackedStringArray()
	if order is Array:
		for n: Variant in order:
			out.append(hood.t(String(names.get(int(n) if (n is int or n is float) else 0, "?"))))
	return ", then ".join(out)


func _say(text: String) -> Label:
	var line: Label = hood.ui.text(text, true)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = TEXT_WIDTH
	_box.add_child(line)
	return line


func _entry(hint: String, most: int) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = hood.t(hint)
	f.max_length = most
	f.keep_editing_on_text_submit = true
	f.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_box.add_child(f)
	return f
