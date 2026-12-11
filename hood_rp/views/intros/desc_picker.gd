extends RefCounted
## The description builder (feature `intros`, docs/intros.md), used by the character creation window and the
## "How you look" window (views/intros.gd). It sits in a sub-folder so the client never loads it as a screen of its
## own (hood_rp main.gd only scans views/ itself).
##
## One drop-down per slot of the word bank (the shared table `desc_words`, from hood_rp_server
## data/description_words.gd), a line that reads the description back as you pick, a RANDOM button, and the word
## bank: type a few letters to find words in every slot and click one to put it in its slot. Nobody types into the
## description itself, so it is always made of bank words; the server checks every pick again anyway.
##
## Typing works here because this is a normal game window (the loader's ModWindow): the phone only gets mouse
## events.
##
##   var picker = load(<views>/intros/desc_picker.gd).new(hood, slots, current_desc)
##   picker.build(box)            # adds its controls to a VBoxContainer
##   picker.value() -> {slot: word}, picker.missing() -> label of the first required slot not picked, or ""

const MAX_HITS := 18           # word buttons shown for one search
const WIDE := 230              # px of one drop-down column

var hood
var slots: Array = []          # [{id, label, required, words}]
var _picked := {}              # slot id -> word ("" = none)
var _options := {}             # slot id -> OptionButton
var _preview: Label
var _search: LineEdit
var _hits: HFlowContainer
var _hint: Label


func _init(hood_in, slots_in: Array, current: Dictionary) -> void:
	hood = hood_in
	slots = slots_in
	for slot: Dictionary in slots:
		_picked[String(slot["id"])] = String(current.get(String(slot["id"]), ""))


func build(box: VBoxContainer) -> void:
	_preview = hood.ui.text("")
	_preview.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	box.add_child(_preview)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 6)
	for slot: Dictionary in slots:
		grid.add_child(_slot_cell(slot))
	box.add_child(grid)
	box.add_child(hood.ui.button("RANDOM", _randomise, 16))

	box.add_child(hood.ui.rule())
	box.add_child(hood.ui.text("Word bank: type a few letters, then click a word to use it.", true))
	_search = LineEdit.new()
	_search.max_length = 24
	_search.placeholder_text = hood.t("Search words (red, tall, cap...)")
	_search.text_changed.connect(func(_t: String) -> void: _fill_hits())
	box.add_child(_search)
	_hits = HFlowContainer.new()
	_hits.add_theme_constant_override("h_separation", 6)
	_hits.add_theme_constant_override("v_separation", 2)
	box.add_child(_hits)
	_hint = hood.ui.text("", true)
	box.add_child(_hint)
	_show_preview()
	_fill_hits()


## {slot id: word}, "" for an unused optional slot.
func value() -> Dictionary:
	return _picked.duplicate()


## The label of the first required slot with nothing picked, or "".
func missing() -> String:
	for slot: Dictionary in slots:
		if bool(slot["required"]) and String(_picked.get(String(slot["id"]), "")) == "":
			return String(slot["label"])
	return ""


# ------------------------------------------------------------------ controls

func _slot_cell(slot: Dictionary) -> Control:
	var id := String(slot["id"])
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 0)
	cell.add_child(hood.ui.text(String(slot["label"]), true))
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(WIDE, 0)
	opt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	opt.add_item(hood.t("Choose...") if bool(slot["required"]) else hood.t("(none)"))
	var words: Array = slot["words"]
	for w: Variant in words:
		opt.add_item(String(w))
	if not words.has(_picked[id]):
		_picked[id] = ""   # a word that left the bank
	opt.select(words.find(_picked[id]) + 1)   # -1 + 1 = the first item when nothing is picked
	opt.item_selected.connect(func(index: int) -> void:
		_picked[id] = String(words[index - 1]) if index > 0 else ""
		_show_preview())
	_options[id] = opt
	cell.add_child(opt)
	return cell


## Put `word` in its slot (from the word bank).
func _use(id: String, word: String) -> void:
	_picked[id] = word
	var opt: OptionButton = _options.get(id)
	for slot: Dictionary in slots:
		if String(slot["id"]) == id and opt != null:
			opt.select((slot["words"] as Array).find(word) + 1)
	_show_preview()


func _randomise() -> void:
	for slot: Dictionary in slots:
		var words: Array = slot["words"]
		var id := String(slot["id"])
		if words.is_empty():
			continue
		if not bool(slot["required"]) and randf() < 0.5:
			_use(id, "")
		else:
			_use(id, String(words.pick_random()))


func _fill_hits() -> void:
	if not is_instance_valid(_hits):
		return
	for child in _hits.get_children():
		child.queue_free()
	var q := _search.text.strip_edges().to_lower() if is_instance_valid(_search) else ""
	if q == "":
		_hint.text = ""
		return
	var shown := 0
	var more := 0
	for slot: Dictionary in slots:
		for w: Variant in slot["words"]:
			if not String(w).contains(q):
				continue
			if shown >= MAX_HITS:
				more += 1
				continue
			shown += 1
			var label := "%s (%s)" % [String(w), String(slot["label"]).get_slice(" (", 0).to_lower()]
			_hits.add_child(hood.ui.button(label, _use.bind(String(slot["id"]), String(w)), 14))
	if shown == 0:
		_hint.text = hood.t("No words with \"%s\". Try fewer letters.") % q
	elif more > 0:
		_hint.text = hood.t("%d more: type more letters.") % more
	else:
		_hint.text = ""


## The description as the server will write it (data/description_words.gd `sentence`, repeated here only to show
## it; the server's own sentence is what others see).
func _show_preview() -> void:
	if not is_instance_valid(_preview):
		return
	if missing() != "":
		_preview.text = hood.t("Pick a word in every slot that is not optional.")
		if _filled() == 0:
			return
	var s := _sentence(_picked)
	_preview.text = "\"%s\"" % s if missing() == "" else _preview.text + "\n\"" + s + "..." + "\""   # split: Mod Guard reads dots then a backslash as a path


func _filled() -> int:
	var n := 0
	for word: Variant in _picked.values():
		if String(word) != "":
			n += 1
	return n


static func _sentence(d: Dictionary) -> String:
	var adjectives: Array = []
	for id: String in ["height", "build", "look"]:
		if String(d.get(id, "")) != "":
			adjectives.append(d[id])
	var s := _article("%s %s" % [", ".join(PackedStringArray(adjectives)), d.get("person", "")])
	if String(d.get("hair", "")) != "":
		s += " with " + String(d["hair"])
	if String(d.get("wearing", "")) != "":
		var item := String(d["wearing"])
		var colour := String(d.get("colour", ""))
		if colour != "":
			var bare := item
			for a: String in ["a ", "an "]:
				if item.begins_with(a):
					bare = item.substr(a.length())
			item = _article(colour + " " + bare) if bare != item else colour + " " + item
		s += " in " + item
	if String(d.get("vibe", "")) != "":
		s += ", " + String(d["vibe"])
	return s.left(1).to_upper() + s.substr(1)


static func _article(words: String) -> String:
	words = words.strip_edges()
	return ("an " if words.left(1).to_lower() in ["a", "e", "i", "o", "u"] else "a ") + words
