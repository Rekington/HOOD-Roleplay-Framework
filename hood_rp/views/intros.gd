extends Node
## Descriptions and introductions, client side (feature `intros`, docs/intros.md). Two game windows:
## - "How you look" (hood_rp_describe): the description builder (intros/desc_picker.gd) and SAVE (desc_set). Opened
##   from EDIT DESCRIPTION on the F5 menu's ME tab (views/main_menu.gd), and once by the server (intro_self with need: true) for a character made
##   before descriptions existed. Closing it then just leaves you "???" to strangers (desc_later, logged).
## - "Handshake" (hood_rp_handshake): someone nearby holds out a hand (intro_ask). SHAKE HANDS or NO THANKS
##   (intro_answer); it closes by itself when the offer runs out.
## Holding your own hand out is INTRODUCE YOURSELF on the RP actions radial (Z, views/interact.gd, intro_offer
## {to}); EDIT DESCRIPTION on the F5 menu's ME tab opens "How you look".
##
## Game and loader pieces used: hood.ui.window / open / close and the style kit (loader api/ui.gd, ModWindow);
## UIManager.find_window, UIManager.has_blocking_window (autoload/ui_manager.gd).

const DESCRIBE := &"hood_rp_describe"
const HANDSHAKE := &"hood_rp_handshake"
const PROMPT_RETRY := 2.0      # seconds between tries to open the one-time prompt while another window is up
const PROMPT_TRIES := 30

var hood
var net: Node
var _Picker: GDScript
var _Fit: GDScript
var _mine := {}                # our description {slot: word}, from intro_self
var _picker                    # the open builder
var _describe_box: VBoxContainer
var _saving := false
var _prompting := false        # this open is the server's one-time ask
var _ask := {}                 # the open handshake offer: {from, face, seconds}
var _ask_box: VBoxContainer
var _ask_timer: SceneTreeTimer


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Picker = load((get_script() as Script).resource_path.get_base_dir().path_join("intros/desc_picker.gd"))
	_Fit = load((get_script() as Script).resource_path.get_base_dir().path_join("intros/fit_scroll.gd"))
	hood.ui.window(DESCRIBE, "How you look", _build_describe,
		{"width": 540, "on_open": _on_describe_open, "on_close": _on_describe_close})
	hood.ui.window(HANDSHAKE, "Handshake", _build_ask,
		{"width": 420, "on_open": _on_ask_open, "on_close": _on_ask_close})
	net.on("intro_self", _on_self)
	net.on("intro_ask", _on_ask)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_mine = {}
			hood.ui.close(DESCRIBE)
			hood.ui.close(HANDSHAKE))


## The word bank slots from the server, [] when intros are off or not sent yet.
func word_slots() -> Array:
	var words: Variant = net.shared("desc_words", {})
	if not net.feature_on("intros") or not words is Dictionary or not (words as Dictionary).get("slots") is Array:
		return []
	return words["slots"]


# ------------------------------------------------------------------ "How you look"

## The windows are filled on every open (_on_describe_open, _on_ask_open); the build only keeps the box.
func _build_describe(box: VBoxContainer, _w: Node) -> void:
	_describe_box = box


func _build_ask(box: VBoxContainer, _w: Node) -> void:
	_ask_box = box


func _on_self(data: Variant) -> void:
	if not data is Dictionary:
		return
	_mine = data.get("desc", {}) if data.get("desc") is Dictionary else {}
	hood.log_info("intro_self: \"%s\"%s" % [data.get("text", ""), " (asked to describe)" if bool(data.get("need", false)) else ""], "hood_rp")
	if _saving:
		_saving = false
		hood.ui.close(DESCRIBE)
	if bool(data.get("need", false)):
		_prompt(PROMPT_TRIES)


## The server's one-time ask: open as soon as RP is active (the ask can come just before the server's pong) and no
## other window is in the way.
func _prompt(tries: int) -> void:
	if tries <= 0 or not _mine.is_empty():
		return
	if not net.active or UIManager.has_blocking_window():
		get_tree().create_timer(PROMPT_RETRY).timeout.connect(_prompt.bind(tries - 1))
		return
	_prompting = true
	hood.ui.open(DESCRIBE)


func _on_describe_open(w: Node) -> void:
	_saving = false
	if not is_instance_valid(_describe_box):
		return
	for child in _describe_box.get_children():
		_describe_box.remove_child(child)
		child.queue_free()
	var slots := word_slots()
	if slots.is_empty():
		_describe_box.add_child(hood.ui.text("Descriptions are off on this server.", true))
		_picker = null
		return
	var fit: ScrollContainer = _Fit.new()   # scrolls when the screen is too low; the button below always shows
	_describe_box.add_child(fit)
	if _prompting:
		fit.inner.add_child(hood.ui.text("Strangers don't know your name. Until they shake your hand or see your ID card, they only see what you look like, and right now that is \"???\". Describe yourself:"))
	else:
		fit.inner.add_child(hood.ui.text("This is what strangers see instead of your name. You can change it any time, for a new look.", true))
	_picker = _Picker.new(hood, slots, _mine)
	_picker.build(fit.inner)
	_describe_box.add_child(hood.ui.rule())
	_describe_box.add_child(hood.ui.button("SAVE DESCRIPTION", _save))
	fit.watch(w)


func _on_describe_close(_w: Node) -> void:
	if _prompting and _mine.is_empty():
		net.request("desc_later", {})
		hood.ui.toast("Strangers see you as ???. Describe yourself any time: F5 menu, ME, EDIT DESCRIPTION.", 0)
	_prompting = false
	_picker = null


func _save() -> void:
	if _picker == null or _saving:
		return
	var missing: String = _picker.missing()
	if missing != "":
		hood.ui.toast(hood.t("Pick a word for %s.") % missing.to_lower(), 2)
		return
	if net.request("desc_set", {"desc": _picker.value()}):
		_saving = true
		hood.log_info("desc_set sent", "hood_rp")


# ------------------------------------------------------------------ handshakes

func _on_ask(data: Variant) -> void:
	if not data is Dictionary or int(data.get("from", 0)) <= 0:
		return
	_ask = data
	hood.log_info("intro_ask from peer %d (%s)" % [int(data["from"]), data.get("face", "?")], "hood_rp")
	var w = UIManager.find_window(HANDSHAKE)
	if w != null and w.is_open:
		_on_ask_open(w)
	else:
		hood.ui.open(HANDSHAKE)
	var from := int(data["from"])
	_ask_timer = get_tree().create_timer(float(data.get("seconds", 30)))
	_ask_timer.timeout.connect(func() -> void:
		if int(_ask.get("from", 0)) == from:
			_ask = {}
			hood.ui.close(HANDSHAKE))


func _on_ask_open(_w: Node) -> void:
	if not is_instance_valid(_ask_box):
		return
	for child in _ask_box.get_children():
		_ask_box.remove_child(child)
		child.queue_free()
	if _ask.is_empty():
		_ask_box.add_child(hood.ui.text("Nobody is holding out a hand.", true))
		return
	var face := String(_ask.get("face", "Someone"))
	var line: Label = hood.ui.text_label(hood.t("%s holds out a hand to shake.") % face, 18, Color(1, 1, 1))
	_ask_box.add_child(line)
	_ask_box.add_child(hood.ui.text("Shaking hands tells you each other's name.", true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.add_child(hood.ui.button("SHAKE HANDS", _answer.bind(true)))
	row.add_child(hood.ui.button("NO THANKS", _answer.bind(false)))
	_ask_box.add_child(row)


func _on_ask_close(_w: Node) -> void:
	if not _ask.is_empty():
		_answer(false)   # closed with BACK or Esc: a no


func _answer(yes: bool) -> void:
	if _ask.is_empty():
		return
	var from := int(_ask["from"])
	_ask = {}
	net.request("intro_answer", {"from": from, "yes": yes})
	hood.log_info("intro_answer sent: %s" % ("yes" if yes else "no"), "hood_rp")
	hood.ui.close(HANDSHAKE)
