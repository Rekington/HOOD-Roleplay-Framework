extends VBoxContainer
## HOOD 2000: HOOD.Net Online: the screen name, the Sign On window with the noises of a modem as words, and the welcome
## screen. The server holds the line (modules/webnet.gd). MIT License, Copyright (c) 2026 Rekington. Docs:
## docs/hoodnet_web.md.

## seconds after SIGN ON, the light, the noise, what is going on
const STEPS := {
	"modem": [[0.0, 0, "(dial tone)", "Dialling the city exchange..."], [0.6, 0, "(beep boop beep boop beep boop beep)", "Dialling the city exchange..."],
		[1.5, 1, "(screech... kshhh... hiss... bong bong)", "Connecting at BPS bps"], [5.0, 2, "(a soft bong)", "Checking your screen name..."]],
	"hub": [[0.0, 1, "(click)", "Connected, broadband"], [0.6, 2, "(a soft bong)", "Checking your screen name..."]]}
const CHANNELS := [["News", "herald.bkh"], ["Money", "bank.bkh"], ["Shares", "exchange.bkh"], ["Market", "market.bkh"], ["Homes", "homes.bkh"],
	["Cars", "motors.bkh"], ["Work", "work.bkh"], ["City Hall", "city.bkh"], ["Account", "account.bkh"], ["Help", "help.bkh"]]
const SPEEDS := ["26,400", "31,200", "44,000", "45,333", "49,333"]
const GIVES_UP := 9.0          # seconds without the line after SIGN ON

var _os
var _for := false              # HOOD Browser waits for the line: no welcome, this window closes by itself
var _via := ""
var _since := -1.0             # seconds since SIGN ON was pressed, -1 when it was not
var _shown := ""
var _speed := ""
var _noise: Label
var _says: Label
var _lights: Array = []
var _sign: Button
var _off: Button
var _clock: Label
var _today: ScrollContainer
var _asked := false


func setup(os, _id: String, args: Dictionary) -> void:
	_os = os
	_for = bool(args.get("for", false))
	_via = "hub" if bool(line().get("hub", false)) else "modem"
	add_theme_constant_override(&"separation", 8)
	_build()


func open_args(args: Dictionary) -> void:
	_for = bool(args.get("for", false)) and not bool(line().get("on", false))


func line() -> Dictionary:
	return _os.state["line"] if _os.state.get("line") is Dictionary else {}


func _stage() -> String:
	if bool(line().get("on", false)):
		return "welcome"
	return "name" if str(line().get("handle", "")) == "" else "sign"


func _mark() -> String:
	return "%s|%s|%s|%s|%s" % [_stage(), line().get("handle", ""), line().get("hub", false), line().get("modem", true), line().get("why", "")]


func refresh(_state: Dictionary) -> void:
	if _stage() == "welcome":
		_since = -1.0
		if _for:
			_for = false
			var id: String = _os.window_of(self).id
			(func() -> void: _os.close_window(id, true)).call_deferred()
			return
	if _mark() != _shown:
		_build()


func status_text() -> String:
	return "Signed on as %s" % line().get("handle", "") if bool(line().get("on", false)) else "Not signed on"


func _build() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_lights = []
	_sign = null
	_off = null
	_clock = null
	_today = null
	_shown = _mark()
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 12)
	var mark: TextureRect = _os.picture("browser", 32)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(mark)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override(&"separation", 0)
	head.add_child(words)
	add_child(head)
	words.add_child(_os.bold("HOOD.Net Online", 22, _os.TEXT))
	match _stage():
		"name":
			words.add_child(_os.label("Choose your screen name.", 15, _os.TEXT_OFF))
			_name_box()
		"sign":
			words.add_child(_os.label("The city, on the line.", 15, _os.TEXT_OFF))
			_sign_box()
		"welcome":
			words.add_child(_os.label("Welcome, %s." % line().get("handle", ""), 16, _os.TEXT))
			_clock = _os.label("Connected", 15, _os.TEXT_OFF)
			words.add_child(_clock)
			_off = _os.button("Sign Off", func() -> void: _os.ask_for(_off, "signoff"), Vector2(96, 30))
			_off.name = "SignOff"
			_off.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			head.add_child(_off)
			_welcome()


func _name_box() -> void:
	var row := HBoxContainer.new()
	var f: LineEdit = _os.field("", Callable(), 220)
	f.name = "Name"
	f.max_length = 16
	var send := func(_text := "") -> void:
		if f.text.strip_edges() != "":
			_os.ask_for(f, "net_handle", {"name": f.text.strip_edges().to_lower()}, true)
	f.text_submitted.connect(send)
	row.add_child(f)
	row.add_child(_os.label("@hood.net", 16, _os.TEXT))
	var ok: Button = _os.button("OK", send, Vector2(80, 30))
	ok.name = "TakeName"
	row.add_child(ok)
	add_child(row)
	add_child(_os.label("3 to 16 of a to z, 0 to 9, _ . and -", 15, _os.TEXT_OFF))
	add_child(_os.label("The first name is free. It is yours on every computer.", 15, _os.TEXT_OFF))


func _sign_box() -> void:
	add_child(_os.label("Screen name:  %s" % line().get("handle", ""), 16, _os.TEXT))
	if not bool(line().get("modem", true)):
		if not bool(line().get("hub", false)):
			_nothing_there()
			return
		_via = "hub"
		add_child(_os.label("Connect by:  %s (broadband)" % str(line().get("box", "Home Hub")), 16, _os.TEXT))
	elif bool(line().get("hub", false)):
		add_child(_os.radios([["hub", "%s (broadband)" % str(line().get("box", "Home Hub"))], ["modem", "Modem 56k"]], _via, func(id: String) -> void: _via = id))
	else:
		_via = "modem"
		add_child(_os.label("Connect by:  Modem 56k", 16, _os.TEXT))
		add_child(_os.label("With a %s on its line it goes faster." % str(line().get("box", "Home Hub")), 14, _os.TEXT_OFF))
	var lights := HBoxContainer.new()
	lights.add_theme_constant_override(&"separation", 6)
	for word: String in ["1 Dial", "2 Talk", "3 Check"]:
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(110, 34)
		var l: Label = _os.label(word, 16, _os.TEXT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		box.add_child(l)
		lights.add_child(box)
		_lights.append(box)
	add_child(lights)
	_noise = _os.label(" ", 15, _os.TEXT_OFF)
	add_child(_noise)
	_says = _os.label(" ", 16, _os.TEXT)
	add_child(_says)
	_sign = _os.button("SIGN ON", _sign_on, Vector2(130, 36))
	_sign.name = "SignOn"
	_sign.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(_sign)
	_paint()


## This computer has a network and it is not whole: what is missing, and where to see all of it.
func _nothing_there() -> void:
	add_child(_os.bold("This computer is not online.", 17, _os.BAD))
	var why: Label = _os.label(str(line().get("why", "")), 16, _os.TEXT)
	why.name = "Why"
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size.x = 400.0
	add_child(why)
	if _os.can_open("netmap"):
		var to: Button = _os.button("Network Map", func() -> void: _os.open_program("netmap"), Vector2(150, 34))
		to.name = "ToMap"
		to.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add_child(to)


func _maker() -> RefCounted:
	return (load((get_script() as Script).resource_path.get_base_dir().path_join("web_blocks.gd")) as GDScript).new(_os, self)


func _welcome() -> void:
	var rows: Array = CHANNELS if not bool(line().get("guest", false)) else CHANNELS.filter(func(row: Array) -> bool: return row[0] in ["News", "Homes", "Help"])
	add_child(_maker().build([{"b": "tiles", "rows": rows.map(func(row: Array) -> Dictionary: return {"text": row[0], "go": row[1]})},
		{"b": "form", "fields": [{"id": "find", "label": "Go word"}], "do": {"text": "Go"}}]))
	var post: Variant = _os.state.get("mail")
	if post is Dictionary and int(post.get("new", 0)) > 0:
		var line := HBoxContainer.new()
		line.add_theme_constant_override(&"separation", 8)
		line.add_child(_os.picture("mail_new", 32))
		line.add_child(_os.label("(a cheery voice) Post's in!", 16, _os.TEXT))
		var read: Button = _os.button("Read Mail", func() -> void: _os.open_program("mail"), Vector2(110, 30))
		read.name = "ReadMail"
		line.add_child(read)
		add_child(line)
	add_child(_os.bold("Today", 17, _os.TEXT))
	var sheet := PanelContainer.new()
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.add_theme_stylebox_override(&"panel", _os.field_box(_os.PAGE))
	_today = ScrollContainer.new()
	_today.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(_today)
	add_child(sheet)
	_asked = false


# ------------------------------------------------------------------ signing on

func _sign_on() -> void:
	if _since < 0.0 and _os.ask_for(_sign, "signon", {"via": _via}):
		_speed = SPEEDS.pick_random()
		_since = 0.0
		_paint()


func answered(ok: bool, op: String) -> void:
	if op == "signon" and not ok:
		_since = -1.0
		if _sign != null:
			_noise.text = " "
			_says.text = " "   # the reason is in the status bar
			_paint()


func _process(delta: float) -> void:
	if _clock != null:
		var n := int(line().get("since", 0)) / 60
		var text := "Connected %s through %s" % ["just now" if n < 1 else "%d min ago" % n, "the " + str(line().get("box", "Home Hub")) if line().get("via") == "hub" else "the modem"]
		if _clock.text != text:
			_clock.text = text
		if not _asked and _os.ask_for(self, "web", {"addr": "start.bkh", "win": "today"}):
			_asked = true
	if _since >= 0.0:
		_since += delta
		if _since > GIVES_UP:
			_since = -1.0
		_paint()


func data_seen(d: Dictionary) -> void:
	if str(d.get("kind", "")) != "web" or str(d.get("win", "")) != "today" or _today == null or not d.get("blocks") is Array:
		return
	for child: Node in _today.get_children():
		_today.remove_child(child)
		child.queue_free()
	_today.add_child(_maker().build((d["blocks"] as Array).filter(func(b: Variant) -> bool: return b is Dictionary and str(b.get("b", "")) == "row")))


func _paint() -> void:
	if _sign == null:
		return
	var at := -1
	for step: Array in STEPS[_via] if _since >= 0.0 else []:
		if _since >= float(step[0]):
			at = int(step[1])
			_noise.text = step[2]
			_says.text = String(step[3]).replace("BPS", _speed)
	for i: int in _lights.size():
		var box := _lights[i] as PanelContainer
		box.add_theme_stylebox_override(&"panel", _os.thin(_os.look["accent"] if i <= at else _os.PANEL, i <= at))
		(box.get_child(0) as Label).add_theme_color_override(&"font_color", _os.look["accent_text"] if i <= at else _os.TEXT_OFF)
	_sign.disabled = _since >= 0.0


# ------------------------------------------------------------------ for web_blocks.gd

func go(addr: String) -> void:
	if bool(line().get("on", false)):
		_os.open_program("browser", {"addr": addr})


func seen(_addr: String) -> bool:
	return false


func press(_act: Dictionary, values: Dictionary, _from: Control) -> void:
	go(str(values.get("find", "")).strip_edges())
