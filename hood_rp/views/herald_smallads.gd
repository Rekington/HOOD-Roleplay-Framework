extends Node
## The Herald's Small Ads at the counter: composing a coded ad, replying to a box, closing a box, the replies collected
## (row 8; design docs/research/herald_newsroom.md 4.13.6 and 4.13.15). MIT License, Copyright (c) 2026 Rekington.
## Server: hood_rp_server modules/herald_smallads.gd (message shapes there). Docs: docs/herald_smallads.md.
## Shows and asks only: who may compose, the words, the price, the cash, the boxes and every step are the server's.
##
## Ways in, all at a shopkeeper who sells the Herald: "Write to the Herald", SMALL AD (views/herald_desk.gd, only offered
## to somebody the network knows); "More from the Herald", "Herald boxes": Reply to a box, Close my box, Collect box
## replies. Nothing is typed in a composed ad (Decision 10): what it says, the goods or the work, how many, the price, a
## district, a time, who may come and how people answer are picked from lists; long lists open as their own page. SEE IT
## shows the ad as this week's words print it; HAND IN pays and hands it in with a bar. Walking off the counter closes
## the window (the server sends {closed}).
## Engine.get_meta(&"hood_rp_herald_smallads"): open_compose(), preview(data) for the tester.
##
## Messages: smallads_open {page}; smallads_preview {meaning}; smallads_compose {meaning}; smallads_reply {box, text};
## smallads_close {box}; smallads_stop {}; smallads {open, page, ...} | {preview} | {done, ok, text} | {closed}.
## Game pieces used: hood.ui window / open / close / text / title / button / rule / toast; UIManager.find_window;
## GameState.format_money; LineEdit; GridContainer.

const META := &"hood_rp_herald_smallads"
const WINDOW := &"hood_rp_herald_smallads"
const FEATURE := "smallads"
const WIDTH := 560
const TEXT_WIDTH := 520.0
const ANSWER_MS := 8000
const SLOT_NAMES := {"goods": "Goods", "work": "Work", "qty": "How many", "price": "Price", "where": "District",
	"when": "Time", "trust": "Who may come"}
const DEAL_NAMES := {"selling": "SELLING", "buying": "BUYING", "crew": "CREW WANTED", "service": "A SERVICE"}

var hood
var net: Node
var _box: VBoxContainer
var _offer := {}           # the server's open message
var _page := ""            # compose, pick, preview, reply, close, replies
var _meaning := {}         # what the composer picked so far
var _slot := ""            # the slot being picked
var _shown := {}           # the server's preview {ok, label, text, price}
var _replies: Array = []
var _said := ""
var _sent_at := 0
var _preview_only := false # the tester's made up window: nothing is sent
var _reply_box: LineEdit
var _reply_text: LineEdit
var _status: Label


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "The Herald: Small Ads", func(b: VBoxContainer, _w: Node) -> void: _box = b,
		{"width": WIDTH, "on_open": _on_open, "on_close": _on_close})
	net.on("smallads", _on_message)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_offer = {}
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


func is_open() -> bool:
	var w: Object = UIManager.find_window(WINDOW)
	return w != null and bool(w.get(&"is_open"))


## views/herald_desk.gd: SMALL AD. The server checks the counter and the writer, then opens the composer.
func open_compose() -> void:
	if is_on():
		net.request("smallads_open", {"page": "compose"})


## For parts/selftest_smallads.gd: a message as the server would send it; nothing that follows is sent.
func preview(data: Dictionary) -> void:
	_preview_only = true
	_on_message(data)


func _on_message(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if bool(d.get("closed", false)):
		_offer = {}
		hood.ui.close(WINDOW)
		return
	if bool(d.get("open", false)):
		_sent_at = 0
		_said = ""
		if String(d.get("page", "")) == "replies":
			_replies = (d.get("replies", []) as Array) if d.get("replies") is Array else []
			_page = "replies"
		else:
			_offer = d
			_page = String(d.get("page", "compose"))
			if _page == "compose":
				_meaning = {"deal": "selling", "contact": "box", "box": "new"}
		_show()
		return
	if d.get("preview") is Dictionary:
		_sent_at = 0
		_shown = d["preview"]
		if bool(_shown.get("ok", false)):
			_page = "preview"
			_said = ""
		else:
			_said = String(_shown.get("reason", ""))
		_show()
		return
	if bool(d.get("done", false)):
		_sent_at = 0
		var text := String(d.get("text", ""))
		if bool(d.get("ok", false)) and ["preview", "reply", "close"].has(_page):
			hood.ui.toast(text, 1)
			if _page == "preview":
				_offer = {}
				hood.ui.close(WINDOW)
				return
			if _page == "close":
				var boxes: Array = (_offer.get("boxes", []) as Array).duplicate() if _offer.get("boxes") is Array else []
				_offer["boxes"] = boxes.filter(func(b: Variant) -> bool: return not text.contains(str(int(b))))
			if _page == "reply" and is_instance_valid(_reply_text):
				_reply_text.text = ""
		elif not is_open():
			hood.ui.toast(text, 2 if not bool(d.get("ok", false)) else 1)
		_said = text
		_show()


func _show() -> void:
	if is_open():
		_draw()
	else:
		hood.ui.open(WINDOW)


func _on_open(w: Node) -> void:
	hide_window_back(w)
	_draw()


## The game's window puts a BACK of its own under the content (loader api/mod_window.gd), which only shuts it. Every page here
## has its own way out, so that one stays hidden: one button, and it says what it does.
static func hide_window_back(w: Node) -> void:
	var content: Node = w.get(&"content") as Node if w != null else null
	var col: Node = content.get_parent() if content != null else null
	var last: Node = col.get_child(col.get_child_count() - 1) if col != null else null
	if last is Button:
		(last as Button).visible = false


func _on_close(_w: Node) -> void:
	if not _offer.is_empty() and not _preview_only and net != null:
		net.request("smallads_stop", {})
	_offer = {}
	_sent_at = 0
	_preview_only = false


func _process(_delta: float) -> void:
	if _sent_at != 0 and Time.get_ticks_msec() - _sent_at > ANSWER_MS:
		_sent_at = 0
		_say("No answer. Try again.")


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_reply_box = null
	_reply_text = null
	_status = null
	match _page:
		"compose":
			_draw_compose()
		"pick":
			_draw_pick()
		"preview":
			_draw_preview()
		"reply":
			_draw_reply()
		"close":
			_draw_close()
		"replies":
			_draw_replies()
	_status = _para("")
	_status.name = "SmallAdsStatus"
	_say(_said)


func _draw_compose() -> void:
	_box.add_child(hood.ui.title("SMALL AD"))
	_para("Nothing is typed: pick what it says. This week's words print it.")
	var deals := GridContainer.new()
	deals.name = "SmallAdsDeals"
	deals.columns = 2
	for deal: Variant in _offer.get("deals", []):
		var id := String(deal)
		var b: Button = hood.ui.button(String(DEAL_NAMES.get(id, id.to_upper())), _set_deal.bind(id))
		b.name = "Deal_" + id
		b.modulate.a = 1.0 if String(_meaning.get("deal", "")) == id else 0.45
		deals.add_child(b)
	_box.add_child(deals)
	var slots: Array = (_offer.get("slots", {}) as Dictionary).get(String(_meaning.get("deal", "")), [[], []])
	for i in 2:
		for slot: Variant in slots[i]:
			var value := String(_meaning.get(String(slot), ""))
			var shown := _says(value) if value != "" else ("pick one" if i == 0 else "any")
			var b: Button = hood.ui.button("%s: %s" % [hood.t(String(SLOT_NAMES.get(slot, slot))), hood.t(shown)],
				_open_pick.bind(String(slot)))
			b.name = "Slot_" + String(slot)
			_box.add_child(b)
	_box.add_child(hood.ui.rule())
	_box.add_child(hood.ui.text("Answers come to", true))
	var ways := GridContainer.new()
	ways.name = "SmallAdsContact"
	ways.columns = 3
	ways.add_child(_choice("NEW BOX", "box", "new"))
	for n: Variant in _offer.get("boxes", []):
		ways.add_child(_choice("BOX %d" % int(n), "box", int(n)))
	ways.add_child(_choice("THE BOARD", "board", ""))
	_box.add_child(ways)
	_box.add_child(hood.ui.rule())
	var see: Button = hood.ui.button("SEE IT", _ask_preview)
	see.name = "SmallAdsSee"
	see.disabled = not _complete()
	see.modulate.a = 1.0 if _complete() else 0.45
	_box.add_child(see)
	_box.add_child(_named("SmallAdsClose", hood.ui.button("CLOSE", func() -> void: hood.ui.close(WINDOW))))


func _choice(label: String, contact: String, box: Variant) -> Button:
	var picked := String(_meaning.get("contact", "")) == contact and str(_meaning.get("box", "")) == str(box)
	var b: Button = hood.ui.button(label, func() -> void:
		_meaning["contact"] = contact
		if contact == "box":
			_meaning["box"] = box
		else:
			_meaning.erase("box")
		_draw())
	b.name = "Contact_%s" % str(box if contact == "box" else contact)
	b.modulate.a = 1.0 if picked else 0.45
	return b


## The list of one slot's values on a page of its own (a long list drills down).
func _draw_pick() -> void:
	_box.add_child(hood.ui.title(String(SLOT_NAMES.get(_slot, _slot)).to_upper()))
	var grid := GridContainer.new()
	grid.name = "SmallAdsPick"
	grid.columns = 2
	var slots: Array = (_offer.get("slots", {}) as Dictionary).get(String(_meaning.get("deal", "")), [[], []])
	if (slots[1] as Array).has(_slot):
		grid.add_child(_value_button("ANY", ""))
	for value: Variant in ((_offer.get("values", {}) as Dictionary).get(_slot, []) as Array):
		grid.add_child(_value_button(_says(String(value)).to_upper(), String(value)))
	_box.add_child(grid)
	_box.add_child(_named("SmallAdsBack", hood.ui.button("BACK", _back_to_compose)))


func _value_button(label: String, value: String) -> Button:
	var b: Button = hood.ui.button(label, func() -> void:
		if value == "":
			_meaning.erase(_slot)
		else:
			_meaning[_slot] = value
		_back_to_compose())
	b.name = "Value_" + (value if value != "" else "any")
	b.modulate.a = 1.0 if String(_meaning.get(_slot, "")) == value else 0.6
	return b


func _draw_preview() -> void:
	_box.add_child(hood.ui.title("AS IT WILL PRINT"))
	var cell: Label = _para("%s. %s" % [String(_shown.get("label", "")), String(_shown.get("text", ""))])
	cell.name = "SmallAdsCell"
	_para("This week's words. If the week turns before it prints, the new words print it, meaning the same.")
	var price := int(_shown.get("price", _offer.get("price", 0)))
	var hand: Button = hood.ui.button(hood.t("HAND IN %s") % GameState.format_money(price), _hand_in)
	hand.name = "SmallAdsHandIn"
	hand.disabled = _sent_at != 0
	_box.add_child(hand)
	_box.add_child(_named("SmallAdsBack", hood.ui.button("BACK", _back_to_compose)))


func _draw_reply() -> void:
	_box.add_child(hood.ui.title("REPLY TO A BOX"))
	_para("The box number from the paper, and your reply. The clerk passes it on; nobody is told who wrote it.")
	_reply_box = _entry("Box number", 3)
	_reply_box.name = "SmallAdsBoxNumber"
	_reply_text = _entry("Your reply", int(_offer.get("reply_max", 200)))
	_reply_text.name = "SmallAdsReplyText"
	var send: Button = hood.ui.button("HAND IT IN", _send_reply)
	send.name = "SmallAdsSend"
	_box.add_child(send)
	_box.add_child(_named("SmallAdsClose", hood.ui.button("CLOSE", func() -> void: hood.ui.close(WINDOW))))


func _draw_close() -> void:
	_box.add_child(hood.ui.title("CLOSE MY BOX"))
	_para("A closed box takes no more replies, and what waits in it goes.")
	var boxes: Array = _offer.get("boxes", []) if _offer.get("boxes") is Array else []
	if boxes.is_empty():
		_para("You have no box with us.")
	for n: Variant in boxes:
		var b: Button = hood.ui.button("CLOSE BOX %d" % int(n), _close_box.bind(int(n)))
		b.name = "SmallAdsCloseBox_%d" % int(n)
		_box.add_child(b)
	_box.add_child(_named("SmallAdsClose", hood.ui.button("CLOSE", func() -> void: hood.ui.close(WINDOW))))


func _draw_replies() -> void:
	_box.add_child(hood.ui.title("YOUR BOX REPLIES"))
	if _replies.is_empty():
		_para("Nothing for you today.")
	for row: Variant in _replies:
		if row is Dictionary:
			var line: Label = _para("Box %d: %s" % [int((row as Dictionary).get("box", 0)), str((row as Dictionary).get("text", ""))])
			line.name = "SmallAdsReply"
	_box.add_child(_named("SmallAdsClose", hood.ui.button("CLOSE", func() -> void: hood.ui.close(WINDOW))))


# ------------------------------------------------------------------ asking

func _set_deal(deal: String) -> void:
	var keep := {"deal": deal, "contact": _meaning.get("contact", "box")}
	if _meaning.has("box"):
		keep["box"] = _meaning["box"]
	_meaning = keep
	_said = ""
	_draw()


func _open_pick(slot: String) -> void:
	_slot = slot
	_page = "pick"
	_draw()


func _back_to_compose() -> void:
	_page = "compose"
	_draw()


## Every slot the deal needs is picked, and how people answer.
func _complete() -> bool:
	var slots: Array = (_offer.get("slots", {}) as Dictionary).get(String(_meaning.get("deal", "")), [[], []])
	for slot: Variant in slots[0]:
		if String(_meaning.get(String(slot), "")) == "":
			return false
	return String(_meaning.get("contact", "")) != ""


func _ask_preview() -> void:
	if _preview_only or _sent_at != 0 or not _complete():
		return
	if net.request("smallads_preview", {"meaning": _meaning}):
		_sent_at = Time.get_ticks_msec()
		_say("One moment...")


func _hand_in() -> void:
	if _preview_only or _sent_at != 0:
		return
	if net.request("smallads_compose", {"meaning": _meaning}):
		_sent_at = Time.get_ticks_msec()
		_say("Stay at the counter while it is written out.")


func _send_reply() -> void:
	if _preview_only or _sent_at != 0 or not is_instance_valid(_reply_box) or not is_instance_valid(_reply_text):
		return
	if not _reply_box.text.is_valid_int():
		_say("Which box?")
		return
	if net.request("smallads_reply", {"box": int(_reply_box.text), "text": _reply_text.text}):
		_sent_at = Time.get_ticks_msec()
		_say("Stay at the counter while you write it.")


func _close_box(n: int) -> void:
	if _preview_only or _sent_at != 0:
		return
	if net.request("smallads_close", {"box": n}):
		_sent_at = Time.get_ticks_msec()
		_say("Stay at the counter.")


# ------------------------------------------------------------------ small pieces

func _says(value: String) -> String:
	var says: Dictionary = _offer.get("says", {}) if _offer.get("says") is Dictionary else {}
	return String(says.get(value, value))


func _say(text: String) -> void:
	_said = text
	if is_instance_valid(_status):
		_status.text = hood.t(text) if text != "" else ""


func _para(text: String) -> Label:
	var line: Label = hood.ui.text(text, true)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = TEXT_WIDTH
	line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_box.add_child(line)
	return line


func _entry(hint: String, most: int) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = hood.t(hint)
	f.max_length = most
	f.keep_editing_on_text_submit = true
	f.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	f.custom_minimum_size.x = TEXT_WIDTH
	_box.add_child(f)
	return f


func _named(id: String, c: Control) -> Control:
	c.name = id
	return c
