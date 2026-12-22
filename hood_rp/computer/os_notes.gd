extends Control
## HOOD 2000: Hearth Notes: the cards at the right of the desktop, which say what the numbers of this machine say, and the
## words in the corner. A press on a card opens its program. MIT License, Copyright (c) 2026 Rekington. The cards are
## drawn and filled by decor.gd, as before; here they get their place.

const COUNT := 0.35            # seconds a number counts up
const FACES := {"note": [Color("f4e27a"), Color("3a2a10")], "job": [Color("c9b48a"), Color("2a1c08")],
	"console": [Color("051413"), Color("58d8a0")], "receipt": [Color("f3efe2"), Color("1c2c40")]}

var _os
var _decor: GDScript
var _cards: Control
var _about: Label
var _shows := ""
var _shape := ""
var _counted := {}             # line of a card -> the number it last showed
var _tip_of_the_day := ""


func setup(os) -> void:
	_os = os
	_decor = load((get_script() as Script).resource_path.get_base_dir().path_join("decor.gd"))
	size = os.work_area().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_of_the_day = String(_decor.TIPS[GameState.day % _decor.TIPS.size()])
	_cards = Control.new()
	_cards.name = "Cards"
	_cards.size = size
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cards)
	_about = os.label("", 16, os.look["bar_text"])
	_about.name = "About"
	_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_about.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_about.clip_text = true
	_about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_about.add_theme_color_override(&"font_shadow_color", os.LABEL_SHADOW)
	_about.position = Vector2(size.x - 408, size.y - 88)
	_about.size = Vector2(400, 80)
	add_child(_about)
	write_about()
	fill()


## The corner of the desktop: the system, the day with its weather, and the Herald's front page or a word from KASTEL.
func write_about() -> void:
	var day: String = "Brookhatten, " + _cdate().today("day %d" % GameState.day)
	var sky: Node = _os.get_node_or_null(^"/root/Weather")
	if sky != null and bool(sky.get(&"enabled")) and sky.has_method(&"state_name"):
		day += ", %s" % String(sky.call(&"state_name"))
	var news := String(_os.state.get("news", ""))
	var words := "The Herald: %s" % news if news != "" else ("KASTEL says: %s" % _tip_of_the_day if _os.device == "nodeos" else "")
	var text := "%s\n%s" % [_os.DEVICES[_os.device]["os"], day] + ("\n" + words if words != "" else "")
	if _about.text != text:
		_about.text = text


## Made anew only when there are others; new numbers are written on those that are there.
func fill() -> void:
	var all: Array = _decor.cards(_os.device, _os.state, _os.programs_on())
	if str(all) == _shows:
		return
	_shows = str(all)
	var shape := str(all.map(func(row: Dictionary) -> String: return "%s %d" % [row["opens"], (row["lines"] as Array).size()]))
	if shape == _shape and _cards.get_child_count() == all.size():
		for i: int in all.size():
			_write(_cards.get_child(i) as Button, all[i])
		return
	_shape = shape
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	var top := 12.0
	for i: int in all.size():
		var row: Dictionary = all[i]
		var kind := String(row["kind"])
		var card: Button = _decor.Card.new()
		card.name = "Card%d" % i
		card.set(&"kind", kind)
		card.set(&"face", FACES[kind][0])
		card.set(&"ink", FACES[kind][1])
		card.set(&"type", _os.font("terminal" if kind == "console" else "main"))
		for part: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			card.add_theme_stylebox_override(part, StyleBoxEmpty.new())
		card.focus_mode = Control.FOCUS_ALL
		card.position = Vector2(size.x - _decor.CARD_WIDE - 8.0, top)
		card.size = Vector2(_decor.CARD_WIDE, 36.0 + (row["lines"] as Array).size() * 19.0 + (46.0 if row.has("bars") else 0.0))
		top += card.size.y + 16.0
		var opens := String(row["opens"])
		card.pressed.connect(func() -> void: _os.open_program(opens))
		_os.context(card, func(_at: Vector2) -> Array: return [])
		_cards.add_child(card)
		_write(card, row)


func _write(card: Button, row: Dictionary) -> void:
	card.set(&"head", String(row["head"]))
	card.set(&"lines", (row["lines"] as Array).duplicate(true))
	card.set(&"bars", row.get("bars", []))
	card.queue_redraw()
	if row.has("count"):
		_count_up(card, int(row["count"][0]), int(row["count"][1]))


## A sum on a card counts from what it was to what it is.
func _count_up(card: Button, at: int, to: int) -> void:
	var from := int(_counted.get(at, 0))
	_counted[at] = to
	if from == to or not _os.lively() or _os.instant:
		return
	var show_sum := func(v: float) -> void:
		var lines: Array = card.get(&"lines")
		lines[at][1] = GameState.format_money(roundi(v))
		card.queue_redraw()
	show_sum.call(float(from))
	card.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_method(show_sum, float(from), float(to), COUNT)


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
