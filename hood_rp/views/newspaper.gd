extends Node
## The Brookhatten Herald in your hands (J57). MIT License, Copyright (c) 2026 Rekington.
## Server: hood_rp_server modules/newspaper.gd (message shapes there). Docs: docs/newspaper.md. Shows and asks only.
##
## - Registers the item `hood_rp_newspaper` with our own model, always (also with the feature off), so kept copies stay
##   in saves. The model is made here in code: a flat sheet bent a little at the middle fold, with a plain crinkle and
##   small black print on both sides. No file, nothing of anybody else.
## - A double-click on a copy in your pockets opens it (patches/newspaper_double_click.gd). The server checks the copy
##   and sends what that edition said. You see the sheet held up in front of you, printed with the real text and the
##   stamp of when the copy was bought, and a slim window under it: pages, Closer, BACK. The game draws its 3D world
##   in big pixels when the player wants that, so the sheet has a small 3D view of its own at full size, as the game
##   does for its phone and screens; small print stays sharp.
## - People nearby: the server shares who is reading (`herald_readers`). Their body holds the sheet in front of the
##   chest with the game's own two-handed hold. The text itself goes only to the reader: others see the front page as
##   it lies on the ground, name and grey print.
## - A weekly edition is the same sheet with its own masthead line. Readers' letters, statements and paid adverts stand
##   behind the news, each under its label with the signature its writer chose (writing one: views/herald_desk.gd).
## - Does nothing on a server that isn't ours: no shared value, no window, and a double-click is the game's own.
## - herald_hand (server switch): the paper is bigger in your hand, and opening it takes a moment: the server answers
##   {ok, unfold: seconds} first, the window shows the folded sheet opening with a bar (BACK stops it), and the text
##   comes when the server says it is open. People nearby see the sheet unfold in the reader's hands (shared
##   `herald_unfold`), then held open as before.
##
## Game pieces used: ItemDB, ItemData.world_scene; UIManager.find_window, close; UITheme.font_title, font_body;
## NetUtil.player_for_peer; Player.character, is_dead, is_in_vehicle; CharacterVisual._ctl, _tp_clip, _sync_overlay,
## carry_socket_transform (as parts/phone_item.gd uses them). Engine.get_meta(&"hood_rp_newspaper").

const META := &"hood_rp_newspaper"
const FEATURE := "newspaper"
const WINDOW := &"hood_rp_newspaper"
const SHARE := "herald_readers"
const ITEM_ID := &"hood_rp_newspaper"
## Equal to hood_rp_server modules/newspaper.gd ITEM_FIELDS. The model is added below.
const ITEM_FIELDS := {
	"display_name": "The Brookhatten Herald",
	"description": "A newspaper. Left click in your hand to read.",
	"category": 5,              # ItemData.Category.VALUABLE
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.84, 0.82, 0.74),
	"icon_shape": 0,            # ItemData.IconShape.SQUARE
	"mesh_kind": 1,             # ItemData.MeshKind.PLATE
	"mesh_size": Vector3(0.3, 0.03, 0.4),
}
const PAPER := "The Brookhatten Herald"
const HOLD_CLIP := &"TP_Hold_Carry"     # both hands in front, as parts/phone_item.gd
const HAND_FEATURE := "herald_hand"
const UNFOLD_SHARE := "herald_unfold"
const HAND_BIGGER := 2.0       # herald_hand: the copy in your own hand (the game caps a loose model at 0.13 m)
const TP_BIGGER := 1.2         # herald_hand: the copy in somebody's hand, as others see it
const FOLDED := Vector3(0.55, 0.5, 1.0)   # the sheet's size folded, against open
const FOLDED_TILT := 55.0      # degrees the folded half leans back before it opens

# the sheet, metres
const SHEET := Vector2(0.3, 0.4)
const FOLD_DEGREES := 7.0      # each half leans this far from flat, at the middle fold
const CRINKLE := 0.0016        # how far the crinkle lifts the paper
const GRID := Vector2i(14, 18)
# the page the print is laid out on, pixels
const PAGE := Vector2(1080, 1440)
const MARGIN := 52.0
const GUTTER := 36.0
const FOOT := 56.0
const PAPER_COLOR := Color(0.87, 0.85, 0.78)
const INK := Color(0.1, 0.1, 0.1)
const INK_SOFT := Color(0.3, 0.3, 0.3)
const SIZE_BODY := 23
const SIZE_HEAD := 33
const SIZE_LEAD := 54
const SIZE_LEAD_BODY := 27
const SIZE_SECTION := 24
const SIZE_SMALL := 20
# how it is held: distance from the eyes and height of its middle, metres
const HOLDS := [Vector2(0.45, 0.045), Vector2(0.27, -0.075), Vector2(0.27, 0.11)]   # whole, upper half, lower half
const EYE_FOV := 60.0
const BAR_HEIGHT := 190.0

var hood
var net: Node
var _edition := {}
var _bought := ""
var _pages: Array = []          # [[item]], see _Print
var _page := 0
var _hold := 0
var _uses := 0
var _sheet: ArrayMesh
var _front: StandardMaterial3D  # the page being read
var _plain: StandardMaterial3D  # the print everybody sees on a copy
var _page_view: SubViewport
var _page_print: _Print
var _eye_view: SubViewport
var _eye_sheet: Node3D
var _picture: TextureRect
var _window: Node
var _label: Label
var _prev: Button
var _next: Button
var _readers := {}              # peer -> edition, from the server
var _held := {}                 # peer -> the sheet node on their body
var _unfolds := {}              # peer -> {total: seconds, since: msec}, from the server (herald_hand)
var _unfolding := false         # our own copy is opening
var _unfold_total := 0.0
var _unfold_since := 0
var _unfold_bar: ProgressBar


## One printed page: draws its items, nothing else. item: {text, at: Vector2, width, size, font, align, color} or
## {rule: Rect2, color}.
class _Print extends Control:
	var items: Array = []

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), PAPER_COLOR)
		for item: Dictionary in items:
			if item.has("rule"):
				draw_rect(item["rule"], item["color"])
				continue
			if item.has("picture"):   # herald_blocks: a city photo in its slot (views/newspaper_flow.gd)
				draw_texture_rect(item["picture"], item["rect"], false)
				continue
			var font: Font = item["font"]
			draw_multiline_string(font, item["at"] + Vector2(0, font.get_ascent(item["size"])), item["text"], item["align"],
				item["width"], item["size"], -1, item["color"])


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_make_paper()
	if not ItemDB.has_item(ITEM_ID):
		hood.items.create(ITEM_ID, ITEM_FIELDS, "hood_rp")
	var item := ItemDB.get_item(ITEM_ID)
	if item != null and item.world_scene == null:
		item.world_scene = _packed()
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, PAPER, _build, {"width": 620, "on_open": _on_window_open, "on_close": _on_window_close})
	net.on("herald_paper", _on_paper)
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE:
			_set_readers(value)
		elif key == UNFOLD_SHARE:
			_set_unfolds(value)
		elif key == "features":
			_apply_hand())
	net.active_changed.connect(func(on: bool) -> void:
		_apply_hand()
		if on:
			_set_readers(net.shared(SHARE, {}))
			_set_unfolds(net.shared(UNFOLD_SHARE, {}))
			return
		_set_readers({})
		_set_unfolds({})
		hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


# ------------------------------------------------------------------ opening a copy

## InventoryWindow._on_slot_double_clicked (patches/newspaper_double_click.gd): a paper in this slot of our pockets?
## True when handled.
func open_slot(index: int) -> bool:
	if not is_on():
		return false
	var player = hood.player()
	if player == null or not is_instance_valid(player) or player.get(&"inventory") == null:
		return false
	var slots: Array = player.inventory.slots
	if index < 0 or index >= slots.size() or String(slots[index].get("id", "")) != String(ITEM_ID):
		return false
	net.request("herald_open", {"slot": index})
	return true


func _on_paper(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if bool(d.get("closed", false)):
		_uses = 0   # the server already knows
		hood.ui.close(WINDOW)
		return
	if not bool(d.get("ok", false)):
		_unfolding = false
		hood.ui.toast(String(d.get("reason", "")), 2)
		return
	var unfold: Variant = d.get("unfold")
	if unfold is float or unfold is int:
		begin_unfold(float(unfold))
		return
	if d.get("edition") is Dictionary:
		if net.feature_on(HAND_FEATURE) and not _unfolding and not is_open():
			return   # stopped while it unfolded: the server is told by the window closing
		show_edition(d["edition"], String(d.get("bought", "")), int(d.get("uses", 0)))


## herald_hand: the paper is bigger in your hand while the switch is on, the game's size when it is off. The game
## reads these when the paper is taken in hand.
func _apply_hand() -> void:
	var item := ItemDB.get_item(ITEM_ID)
	if item == null:
		return
	var on: bool = net != null and bool(net.feature_on(HAND_FEATURE))
	item.hand_scale = Vector3.ONE * (HAND_BIGGER if on else 1.0)
	item.tp_hold_scale = Vector3.ONE * (TP_BIGGER if on else 1.0)


## herald_hand: the copy is opening, the text comes when it is open. Also used by parts/selftest_newspaper.gd.
func begin_unfold(seconds: float) -> void:
	_unfolding = true
	_unfold_total = maxf(seconds, 0.1)
	_unfold_since = Time.get_ticks_msec()
	_edition = {}
	_pages = []
	_uses = 0
	for id: StringName in [&"inventory", &"phone"]:
		var w: Object = UIManager.find_window(id)
		if w != null and bool(w.get(&"is_open")):
			w.call(&"close")
	if is_open():
		_show_unfold()
	else:
		hood.ui.open(WINDOW)


## How far the opening is, 0 folded to 1 open.
func unfold_share() -> float:
	if not _unfolding:
		return 1.0
	return clampf((Time.get_ticks_msec() - _unfold_since) / (_unfold_total * 1000.0), 0.0, 1.0)


func _show_unfold() -> void:
	if not is_instance_valid(_label) or _eye_sheet == null:
		return
	_label.text = "Unfolding the paper..."
	_prev.disabled = true
	_next.disabled = true
	if is_instance_valid(_unfold_bar):
		_unfold_bar.visible = true
		_unfold_bar.value = 0.0
	_sheet_look(true)


## The sheet in front of you: plain print and folded while it opens, the page and open after.
func _sheet_look(folded: bool) -> void:
	if _eye_sheet == null or not is_instance_valid(_eye_sheet):
		return
	var sheet := _eye_sheet.get_node_or_null(^"Sheet") as MeshInstance3D
	if sheet != null:
		sheet.material_override = _plain if folded else _front
	_eye_sheet.scale = FOLDED if folded else Vector3.ONE
	_eye_sheet.rotation_degrees = Vector3(FOLDED_TILT if folded else -4.0, 0.0, 0.0)


## Holds an edition up. Also used by parts/selftest_newspaper.gd with a made up one (uses 0: the server isn't told).
func show_edition(edition: Dictionary, bought: String, uses: int) -> void:
	_unfolding = false
	if _eye_sheet != null:
		_sheet_look(false)
	if is_instance_valid(_unfold_bar):
		_unfold_bar.visible = false
	_edition = edition
	_bought = bought
	_uses = uses
	_page = 0
	_hold = 0
	_pages = pages_for(edition, bought)   # herald_blocks: the block pages, else today's layout
	for id: StringName in [&"inventory", &"phone"]:
		var w: Object = UIManager.find_window(id)
		if w != null and bool(w.get(&"is_open")):
			w.call(&"close")
	if is_open():
		_show_page()
	else:
		hood.ui.open(WINDOW)


func is_open() -> bool:
	var w: Object = UIManager.find_window(WINDOW)
	return w != null and bool(w.get(&"is_open"))


func _process(_delta: float) -> void:
	if not _readers.is_empty() or not _held.is_empty() or not _unfolds.is_empty():
		_hold_readers()
	if _eye_view == null or not is_open():
		return
	var player = hood.player()
	if _uses != 0 and (player == null or not is_instance_valid(player) or player.is_dead() or player.is_in_vehicle()):
		hood.ui.close(WINDOW)
		return
	_fit_view()
	var goal: Vector2 = HOLDS[_hold]
	var want := Vector3(0.0, goal.y, -goal.x)
	var sway := sin(Time.get_ticks_msec() * 0.0011) * 0.0012   # nobody holds a paper perfectly still
	_eye_sheet.position = _eye_sheet.position.lerp(want + Vector3(0.0, sway, 0.0), 0.16)
	if _unfolding:
		var t := unfold_share()
		var eased := t * t * (3.0 - 2.0 * t)
		_eye_sheet.scale = FOLDED.lerp(Vector3.ONE, eased)
		_eye_sheet.rotation_degrees = Vector3(lerpf(FOLDED_TILT, -4.0, eased), 0.0, 0.0)
		if is_instance_valid(_unfold_bar):
			_unfold_bar.value = t * 100.0


# ------------------------------------------------------------------ the window

func _build(box: VBoxContainer, w: Node) -> void:
	_window = w
	_label = hood.ui.text("", true)
	_label.name = "HeraldStamp"
	box.add_child(_label)
	var row := HBoxContainer.new()
	row.name = "HeraldButtons"
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_prev = hood.ui.button("Previous page", func() -> void: turn_page(-1))
	_prev.name = "HeraldPrev"
	_next = hood.ui.button("Next page", func() -> void: turn_page(1))
	_next.name = "HeraldNext"
	var closer: Button = hood.ui.button("Closer", func() -> void: _hold = (_hold + 1) % HOLDS.size())
	closer.name = "HeraldCloser"
	for button: Button in [_prev, _next, closer]:
		button.custom_minimum_size = Vector2(150, 0)
		row.add_child(button)
	_unfold_bar = ProgressBar.new()
	_unfold_bar.name = "HeraldUnfold"
	_unfold_bar.custom_minimum_size = Vector2(300, 18)
	_unfold_bar.show_percentage = false
	_unfold_bar.max_value = 100.0
	_unfold_bar.visible = _unfolding
	box.add_child(_unfold_bar)
	_make_views(w as Control)


func _on_window_open(w: Node) -> void:
	# the bar sits at the bottom, the game stays visible around the paper
	var backdrop := w.get_node_or_null(^"Backdrop") as ColorRect
	if backdrop != null:
		backdrop.color = Color(0, 0, 0, 0.25)
	var center := w.get_node_or_null(^"Center") as Control
	if center != null:
		center.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		center.offset_top = -BAR_HEIGHT
		center.offset_bottom = -8.0
		center.grow_vertical = Control.GROW_DIRECTION_BEGIN   # a taller bar grows up, never off the screen
	_eye_sheet.position = Vector3(0.0, -0.45, -0.45)   # it comes up from below
	_eye_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if _unfolding:
		_show_unfold()
		return
	_sheet_look(false)
	_show_page()


func _on_window_close(_w: Node) -> void:
	if _eye_view != null:
		_eye_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _uses != 0 or _unfolding:
		net.request("herald_close", {})
	_uses = 0
	_unfolding = false


func turn_page(by: int) -> void:
	var to := clampi(_page + by, 0, maxi(0, _pages.size() - 1))
	if to == _page:
		return
	_page = to
	_hold = 0
	_show_page()


func _show_page() -> void:
	if _pages.is_empty() or _page_print == null or not is_instance_valid(_label):
		return
	_page_print.items = _pages[_page]
	_page_print.queue_redraw()
	_page_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_prev.disabled = _page <= 0
	_next.disabled = _page >= _pages.size() - 1
	_label.text = "%s   Page %d of %d   Bought %s" % [number_line(_edition), _page + 1, _pages.size(), _bought]


## The page is printed in one small 2D view; a second, see-through 3D view holds the sheet up at full size.
func _make_views(w: Control) -> void:
	for old: Variant in [_page_view, _eye_view]:
		if is_instance_valid(old):
			(old as Node).queue_free()   # the window was built again
	_page_view = SubViewport.new()
	_page_view.name = "HeraldPage"
	_page_view.size = Vector2i(PAGE)
	_page_view.disable_3d = true
	_page_view.gui_disable_input = true
	_page_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_page_print = _Print.new()
	_page_print.size = PAGE
	_page_view.add_child(_page_print)
	add_child(_page_view)
	_front.albedo_texture = _page_view.get_texture()
	_front.emission_texture = _page_view.get_texture()

	_eye_view = SubViewport.new()
	_eye_view.name = "HeraldEyes"
	_eye_view.own_world_3d = true
	_eye_view.transparent_bg = true
	_eye_view.gui_disable_input = true
	_eye_view.msaa_3d = Viewport.MSAA_4X
	_eye_view.size = Vector2i(1280, 720)
	_eye_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var eye := Camera3D.new()
	eye.fov = EYE_FOV
	eye.near = 0.02
	eye.far = 4.0
	_eye_view.add_child(eye)
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-52.0, 24.0, 0.0)
	lamp.light_energy = 0.75
	_eye_view.add_child(lamp)
	_eye_sheet = Node3D.new()
	_eye_sheet.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	_eye_sheet.add_child(_sheet_node(_front))
	_eye_view.add_child(_eye_sheet)
	add_child(_eye_view)

	_picture = TextureRect.new()
	_picture.name = "HeraldPicture"
	_picture.texture = _eye_view.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_SCALE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.add_child(_picture)
	w.move_child(_picture, 1)   # over the backdrop, under the bar


## The view is as big as the screen it is shown on, so a point of print is a point of screen.
func _fit_view() -> void:
	if not is_instance_valid(_picture):
		return
	var want := Vector2i((_picture.size * _picture.get_global_transform_with_canvas().get_scale()).round())
	want = want.clamp(Vector2i(320, 180), Vector2i(3840, 2160))
	if _eye_view.size != want:
		_eye_view.size = want


# ------------------------------------------------------------------ laying out the pages

## "No. 12", or "Weekly No. 2", or "No. 40, out weekly" for the paper of the city week (herald_weekly).
static func number_line(edition: Dictionary) -> String:
	var line := "%s %d" % ["Weekly No." if bool(edition.get("weekly", false)) else "No.", int(edition.get("n", 0))]
	if String(edition.get("special", "")) == "extra":
		line += ", EXTRA"   # /herald extra
	line = _specials_line(edition, line)   # herald_specials (row 15)
	return line + (", out weekly" if String(edition.get("every", "")) == "week" else "")


## herald_specials (row 15): "Monthly No. 7" for a monthly review, ", SPECIAL EDITION" for a special. Neither field is
## there while the switch is off, so the line is as before.
static func _specials_line(edition: Dictionary, line: String) -> String:
	if bool(edition.get("monthly", false)):
		line = line.replace("Weekly No.", "Monthly No.")
	if String(edition.get("special_of", "")) != "":
		line += ", SPECIAL EDITION"
	return line


## The whole edition as pages of print items. Pure: the same edition always gives the same pages.
static func layout(edition: Dictionary, bought: String) -> Array:
	var title_font := UITheme.font_title()
	var body_font := UITheme.font_body()
	var wide := PAGE.x - MARGIN * 2.0
	var column := (wide - GUTTER) / 2.0
	var foot := PAGE.y - MARGIN - FOOT
	var pages: Array = [[]]
	var y := MARGIN
	y = _print(pages[0], PAPER, Vector2(MARGIN, y), wide, _fitting(title_font, PAPER, wide, 92), title_font, INK,
		HORIZONTAL_ALIGNMENT_CENTER) + 6.0
	y = _rule(pages[0], y, 3.0)
	_print(pages[0], number_line(edition), Vector2(MARGIN, y), wide, SIZE_SMALL, body_font, INK)
	y = _print(pages[0], long_date(String(edition.get("date", ""))), Vector2(MARGIN, y), wide, SIZE_SMALL, body_font, INK,
		HORIZONTAL_ALIGNMENT_RIGHT) + 6.0
	y = _rule(pages[0], y, 1.0) + 18.0
	var blocks: Array = []     # [[text, size, font, color, gap under it], ...], one block is never cut in two
	var lead := true
	var other_head := SIZE_HEAD   # herald_lead: the other heads stay under the lead's by HEAD_RATIO
	for section: Variant in edition.get("sections", []):
		if not section is Dictionary:
			continue
		var first := true
		for article: Variant in (section as Dictionary).get("articles", []):
			if not article is Dictionary:
				continue
			var head := String((article as Dictionary).get("head", ""))
			var text := " ".join(PackedStringArray((article as Dictionary).get("body", [])))
			if bool((article as Dictionary).get("cell", false)):   # herald_smallads: a small ad is one short line
				var cell: Array = []
				if first:
					cell.append([String((section as Dictionary).get("title", "")).to_upper(), SIZE_SECTION, title_font, INK_SOFT, 6.0])
				first = false
				cell.append(["%s. %s" % [head, text], SIZE_SMALL, body_font, INK, 10.0])
				blocks.append(cell)
				continue
			if lead:   # over the whole width
				lead = false
				var lead_size := lead_head_size(edition, head, wide, title_font)   # herald_lead: by the banner class, else 54
				other_head = mini(SIZE_HEAD, int(floor(lead_size / HEAD_RATIO)))
				y = _print(pages[0], head, Vector2(MARGIN, y), wide, lead_size, title_font, INK) + 12.0
				y = _print(pages[0], text, Vector2(MARGIN, y), wide, SIZE_LEAD_BODY, body_font, INK) + 22.0
				y = _rule(pages[0], y, 1.0) + 18.0
				continue
			var block: Array = []
			if first and String((section as Dictionary).get("id", "")) != "front":
				block.append([String((section as Dictionary).get("title", "")).to_upper(), SIZE_SECTION, title_font, INK_SOFT, 6.0])
			first = false
			if String((article as Dictionary).get("label", "")) != "":   # a reader's piece or a paid advert says so itself
				block.append([String(article["label"]), SIZE_SMALL, body_font, INK_SOFT, 2.0])
			block.append([head, other_head, title_font, INK, 6.0])   # herald_lead: SIZE_HEAD unless the lead is small
			var by := String((article as Dictionary).get("by", ""))
			block.append([text, SIZE_BODY, body_font, INK, 26.0 if by == "" else 4.0])
			if by != "":
				block.append([by, SIZE_SMALL, body_font, INK_SOFT, 26.0])
			blocks.append(block)
	var prices := PackedStringArray()
	for row: Variant in edition.get("market", []):
		if row is Dictionary:
			prices.append("%s  $%.2f  %+.1f%%" % [String(row.get("name", "")), float(row.get("price", 0.0)), float(row.get("change", 0.0))])
	_box(blocks, "PRICES", prices, title_font, body_font)
	var figures := PackedStringArray()
	for row: Variant in edition.get("figures", []):
		if row is Array and (row as Array).size() == 2:
			figures.append("%s: %s" % [str(row[0]), str(row[1])])
	_box(blocks, "CITY FIGURES", figures, title_font, body_font)
	if String(edition.get("weather", "")) != "":
		_box(blocks, "WEATHER", PackedStringArray([String(edition["weather"])]), title_font, body_font)
	var top := y
	var side := 0
	for block: Array in blocks:
		var tall := 0.0
		for line: Array in block:
			tall += _height(line[0], column, line[1], line[2]) + float(line[4])
		if y + tall > foot and y > top:
			side += 1
			if side > 1:
				side = 0
				pages.append([])
				top = MARGIN
			y = top
		for line: Array in block:
			y = _print(pages[-1], line[0], Vector2(MARGIN + side * (column + GUTTER), y), column, line[1], line[2], line[3]) \
				+ float(line[4])
	for i in pages.size():
		var at := Vector2(MARGIN, PAGE.y - MARGIN - 24.0)
		(pages[i] as Array).append({"rule": Rect2(MARGIN, at.y - 10.0, wide, 1.0), "color": INK})
		_print(pages[i], "%s, page %d of %d" % [PAPER, i + 1, pages.size()], at, wide, SIZE_SMALL, body_font, INK_SOFT)
		if bought != "":
			_print(pages[i], "Bought %s" % bought, at, wide, SIZE_SMALL, body_font, INK_SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
	return pages


static func _box(blocks: Array, title: String, lines: PackedStringArray, title_font: Font, body_font: Font) -> void:
	if not lines.is_empty():
		blocks.append([[title, SIZE_SECTION, title_font, INK_SOFT, 6.0], ["\n".join(lines), SIZE_BODY, body_font, INK, 26.0]])


## Adds one text to a page and returns the y under it.
static func _print(page: Array, text: String, at: Vector2, width: float, text_size: int, font: Font, color: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> float:
	page.append({"text": text, "at": at, "width": width, "size": text_size, "font": font, "color": color, "align": align})
	return at.y + _height(text, width, text_size, font)


static func _rule(page: Array, y: float, thick: float) -> float:
	page.append({"rule": Rect2(MARGIN, y, PAGE.x - MARGIN * 2.0, thick), "color": INK})
	return y + thick + 6.0


static func _height(text: String, width: float, text_size: int, font: Font) -> float:
	return font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, text_size).y


## The biggest size up to `most` at which the text is one line.
static func _fitting(font: Font, text: String, width: float, most: int) -> int:
	var now := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, most).x
	return most if now <= width else maxi(12, int(floor(most * width / now)) - 1)


## "2026-12-16" -> "Wednesday, December 16, 2026"
static func long_date(date: String) -> String:
	if date.length() != 10:
		return date
	var d: Dictionary = Time.get_datetime_dict_from_datetime_string(date, true)
	var city: Variant = Engine.get_meta(&"hood_rp_city_date", null)   # the city's date while city_date is on (../city_date.gd)
	if city != null and bool(city.on()):
		d = city.unix_dict(Time.get_unix_time_from_datetime_string(date) + 43200, d)
	var months := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
		"November", "December"]
	var days := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
	if not d.has("weekday") or int(d["month"]) < 1:
		return date
	return "%s, %s %d, %d" % [days[int(d["weekday"])], months[int(d["month"]) - 1], int(d["day"]), int(d["year"])]


# ------------------------------------------------------------------ the sheet

func _make_paper() -> void:
	_sheet = sheet_mesh()
	_plain = _paper_material()
	_front = _paper_material()
	_front.emission_enabled = true          # readable at night too
	_front.emission_energy_multiplier = 0.45
	_print_plain()


static func _paper_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.roughness = 1.0
	m.metallic_specular = 0.1
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## A standing sheet, print towards +Z, made once: two halves leaning back from the middle fold, a little crinkle, and a
## back side with the print the right way round too.
static func sheet_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for back: bool in [false, true]:
		var first := (GRID.x + 1) * (GRID.y + 1) if back else 0
		for iy in GRID.y + 1:
			for ix in GRID.x + 1:
				var u := float(ix) / GRID.x
				var v := float(iy) / GRID.y
				st.set_smooth_group(1 if back else 0)
				st.set_uv(Vector2(1.0 - u if back else u, v))
				var at := _bend(u, v)
				st.add_vertex(at - Vector3(0, 0, 0.0006) if back else at)
		for iy in GRID.y:
			for ix in GRID.x:
				var a := first + iy * (GRID.x + 1) + ix
				var b := a + 1
				var c := a + GRID.x + 1
				var e := c + 1
				for i: int in ([a, c, b, b, c, e] if back else [a, b, c, b, e, c]):
					st.add_index(i)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


## Where a point of the sheet is: u to the right, v down, the fold at v 0.5.
static func _bend(u: float, v: float) -> Vector3:
	var half := v - 0.5
	var lean := absf(half) * SHEET.y * sin(deg_to_rad(FOLD_DEGREES))
	var crinkle := (sin(u * 23.0 + v * 9.0) + sin(u * 11.0 - v * 31.0) + sin((u + v) * 47.0) * 0.5) * CRINKLE
	var edge := pow(absf(u - 0.5) * 2.0, 4.0) * 0.006   # the sides curl a little
	return Vector3((u - 0.5) * SHEET.x, -half * SHEET.y * cos(deg_to_rad(FOLD_DEGREES)), lean + crinkle + edge)


func _sheet_node(material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Sheet"
	mi.mesh = _sheet
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The model the game uses for a copy on the ground and in a hand: the sheet lying down.
func _packed() -> PackedScene:
	var root := Node3D.new()
	root.name = "Newspaper"
	var sheet := _sheet_node(_plain)
	sheet.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	root.add_child(sheet)
	sheet.owner = root
	var scene := PackedScene.new()
	var ok := scene.pack(root) == OK
	root.free()
	return scene if ok else null


## The print on a copy nobody is reading: the paper's name and columns of grey lines. Made once, into a plain picture.
func _print_plain() -> void:
	_plain.albedo_color = PAPER_COLOR
	if DisplayServer.get_name() == "headless":
		return
	var view := SubViewport.new()
	view.size = Vector2i(540, 720)
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var page := _Print.new()
	page.size = Vector2(540, 720)
	var font := UITheme.font_title()
	var items: Array = []
	_print(items, PAPER, Vector2(24, 22), 492.0, _fitting(font, PAPER, 492.0, 60), font, INK, HORIZONTAL_ALIGNMENT_CENTER)
	items.append({"rule": Rect2(24, 84, 492, 3), "color": INK})
	items.append({"rule": Rect2(24, 104, 360, 20), "color": INK})
	items.append({"rule": Rect2(24, 134, 250, 20), "color": INK})
	for side in 3:
		for line in 37:
			var short := 0.6 if line % 9 == 8 else 1.0
			items.append({"rule": Rect2(24 + side * 168, 176 + line * 14, 156.0 * short, 5), "color": INK_SOFT})
	page.items = items
	view.add_child(page)
	add_child(view)
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var picture := view.get_texture().get_image()
	view.queue_free()
	if picture == null or picture.is_empty():
		return
	picture.generate_mipmaps()
	_plain.albedo_color = Color.WHITE
	_plain.albedo_texture = ImageTexture.create_from_image(picture)


# ------------------------------------------------------------------ people nearby who read

func _set_readers(value: Variant) -> void:
	_readers = {}
	if value is Dictionary and net.active:
		for peer: Variant in value:
			_readers[int(str(peer))] = int(value[peer])


## Every frame: the sheet in the hands of everybody who reads, except us (we have our own view of it). The arms are set
## every frame because the game's own overlay sets them again.
func _hold_readers() -> void:
	var holding := _readers.duplicate()
	for peer: int in _unfolds:
		holding[peer] = 0
	for peer: int in _held.keys():
		if not holding.has(peer) or _body_of(peer) == null:
			_let_go(peer)
	var me = hood.player()
	for peer: int in holding:
		var player := NetUtil.player_for_peer(peer)
		if player == null or player == me:
			continue
		var body := _body_of(peer)
		if body == null or not body.has_method(&"carry_socket_transform"):
			continue
		var ctl: Object = body.get(&"_ctl")
		if ctl != null and body.has_method(&"_tp_clip"):
			var clip := StringName(String(body.call(&"_tp_clip", HOLD_CLIP)))
			if clip != &"":
				ctl.call(&"set_upper_clip", clip, false)
				ctl.set(&"arms_goal", 1.0)
				ctl.set(&"torso_goal", 0.0)
		var sheet: Variant = _held.get(peer)
		if not is_instance_valid(sheet):
			sheet = Node3D.new()
			sheet.name = "HeraldInHand"
			var paper := _sheet_node(_plain)
			paper.visibility_range_end = 60.0
			# print towards the reader (the socket's +Z points away from the chest), leaning back like a held paper
			paper.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			paper.position = Vector3(0.0, 0.2, 0.02)
			sheet.add_child(paper)
			player.add_child(sheet)
			_held[peer] = sheet
		var hold := (body.call(&"carry_socket_transform") as Transform3D).orthonormalized() \
			* Transform3D(Basis.from_euler(Vector3(deg_to_rad(18.0), 0.0, 0.0)), Vector3.ZERO)
		if _unfolds.has(peer):   # herald_hand: it opens in their hands
			var row: Dictionary = _unfolds[peer]
			var t := clampf((Time.get_ticks_msec() - int(row["since"])) / (float(row["total"]) * 1000.0), 0.0, 1.0)
			var eased := t * t * (3.0 - 2.0 * t)
			hold = hold * Transform3D(Basis.from_euler(Vector3(deg_to_rad(lerpf(-FOLDED_TILT, 0.0, eased)), 0.0, 0.0))
				* Basis.from_scale(FOLDED.lerp(Vector3.ONE, eased)), Vector3.ZERO)
		(sheet as Node3D).global_transform = hold
		(sheet as Node3D).visible = (body as Node3D).is_visible_in_tree()


## herald_hand: who is opening a copy now. A peer seen for the first time starts its own clock here.
func _set_unfolds(value: Variant) -> void:
	var now := {}
	if value is Dictionary and net.active:
		for key: Variant in value:
			var peer := int(str(key))
			var seconds: Variant = value[key]
			var total := float(seconds) if seconds is float or seconds is int else 2.5
			now[peer] = _unfolds[peer] if _unfolds.has(peer) else {"total": maxf(total, 0.1), "since": Time.get_ticks_msec()}
	_unfolds = now


func _let_go(peer: int) -> void:
	var sheet: Variant = _held.get(peer)
	if is_instance_valid(sheet):
		(sheet as Node).queue_free()
	_held.erase(peer)
	var body := _body_of(peer)
	if body != null and body.has_method(&"_sync_overlay"):
		body.call(&"_sync_overlay")


func _body_of(peer: int) -> Object:
	var player := NetUtil.player_for_peer(peer)
	if player == null or not is_instance_valid(player):
		return null
	var body: Variant = player.get(&"character")
	return body as Object if body is Object and is_instance_valid(body) else null


# ------------------------------------------------------------------ herald_blocks: the reserved blocks (6.3 to 6.14)
# Added for the switch herald_blocks (docs/herald_blocks.md). With it off, or for an edition without a layout, the
# paper is today's plain layout above, unchanged.

const BLOCKS_FEATURE := "herald_blocks"
var _photo_pictures := {}       # photo id or slot key -> Texture2D, put in by herald_photos (put_photo)
var _photo_slots: Array = []    # the photo slots of the edition held now
var blocks_problem := ""        # why the last edition fell back to the plain layout, "" when it did not


## The pages of an edition: its reserved blocks while herald_blocks is on and the edition carries a layout of our
## catalogue's version; on any failure the plain layout of the same edition, without photos (6.14).
func pages_for(edition: Dictionary, bought: String) -> Array:
	blocks_problem = ""
	_photo_slots = []
	if net == null or not net.feature_on(BLOCKS_FEATURE) or not edition.get("layout") is Dictionary:
		return layout(edition, bought)
	var made: Variant = block_pages(edition, bought, _photo_pictures)
	if not made is Dictionary or String((made as Dictionary).get("problem", "?")) != "":
		blocks_problem = String((made as Dictionary).get("problem", "?")) if made is Dictionary else "the blocks failed"
		hood.log_info("herald_blocks: the plain layout (%s)" % blocks_problem, "hood_rp")
		return layout(edition, bought)
	_photo_slots = (made as Dictionary)["slots"]
	return (made as Dictionary)["pages"]


## The block pages of an edition: {pages, blocks, slots, problem} (views/newspaper_flow.gd). Also used by
## parts/selftest_heraldblocks.gd.
func block_pages(edition: Dictionary, bought: String, pictures: Dictionary = {}) -> Variant:
	var dir := (get_script() as Script).resource_path.get_base_dir()
	var T: Variant = load(dir.path_join("newspaper_templates.gd"))
	var Flow: Variant = load(dir.path_join("newspaper_flow.gd"))
	if not T is GDScript or not Flow is GDScript:
		return {"problem": "the block scripts are missing"}
	var stands: Variant = net.shared("herald_stands", {}) if net != null else {}
	var price := int((stands as Dictionary).get("price", 0)) if stands is Dictionary else 0
	return (Flow as GDScript).pages(T, edition, {"bought": bought, "date": long_date(String(edition.get("date", ""))),
		"price": "$%d" % price if price > 0 else "", "photos": pictures})


## For herald_photos: puts a picture into a photo slot of the paper, by the edition's photo id (edition.photos[].id,
## set in the layout with herald_layout.gd set_photo) or by a slot key "<page>.<block>.<photo>" (photo_slots). The page
## is drawn again at once; the words and the layout never move (decision 42). True when the slot is in the edition
## held now; the picture is kept for the next time that edition is opened either way.
func put_photo(id: String, picture: Texture2D) -> bool:
	if id == "" or picture == null:
		return false
	_photo_pictures[id] = picture
	var known := false
	for slot: Dictionary in _photo_slots:
		known = known or String(slot["id"]) == id or String(slot["key"]) == id
	if known and not _edition.is_empty():
		var page := _page
		_pages = pages_for(_edition, _bought)
		_page = clampi(page, 0, maxi(0, _pages.size() - 1))
		if is_open():
			_show_page()
	return known


## The photo slots of the edition held now: [{key, id, page, rect}] (rect in page pixels).
func photo_slots() -> Array:
	return _photo_slots.duplicate(true)


# ------------------------------------------------------------------ herald_lead (row 11): the banner class on the plain sheet
# The server decides the class (hood_rp_server/data/herald_lead.gd) and puts the head's size and lines into the
# edition's `lead` only while herald_lead is on; without them the lead's head is SIZE_LEAD, as before.

const HEAD_RATIO := 1.4         # the lead's head is at least this many times any other head on the page
const HEAD_MIN := 24            # a head is never fitted under this


## The lead's head size: edition.lead.size (96, 78, 64, 54 or 44 by class), made smaller until the head takes no more
## than edition.lead.lines lines. SIZE_LEAD when the edition has no size for it.
static func lead_head_size(edition: Dictionary, head: String, width: float, font: Font) -> int:
	var lead: Variant = edition.get("lead")
	if not lead is Dictionary:
		return SIZE_LEAD
	var want: Variant = (lead as Dictionary).get("size")
	if not (want is int or want is float):
		return SIZE_LEAD
	var size := clampi(int(want), HEAD_MIN, 150)
	var lines_v: Variant = (lead as Dictionary).get("lines", 3)
	var lines := clampi(int(lines_v) if (lines_v is int or lines_v is float) else 3, 1, 4)
	while size > HEAD_MIN and _height(head, width, size, font) > font.get_height(size) * lines + 1.0:
		size -= 2
	return maxi(size, HEAD_MIN)
