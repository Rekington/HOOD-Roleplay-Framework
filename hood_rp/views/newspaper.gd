extends Node
## The Brookhatten Herald in your hands (J57). MIT License, Copyright (c) 2026 Rekington.
## Server: hood_rp_server modules/newspaper.gd (message shapes there). Docs: docs/newspaper.md. Shows and asks only.
##
## - Registers the item `hood_rp_newspaper` with our own models, always (also with the feature off), so kept copies stay
##   in saves. They are made in code (views/newspaper_hold.gd): a copy folded shut with the front page on it, lying on
##   the ground, upright in your own hand and along the leg in anybody's right hand. No file, nothing of anybody else.
## - Left click with a copy in the hand opens it, and so does a double-click on it in your pockets
##   (patches/newspaper_double_click.gd). The server checks the copy and sends what that edition said. You hold the paper
##   out in front of you with both hands, printed with the real text. No window and no buttons: you keep walking, looking
##   round and talking. Closed it shows page 1, your hands at its sides. Mouse wheel or Page Down / Page Up turn the
##   page: the paper opens to a spread, pages 2 and 3, then 4 and 5 and so on, your hands at the outer edges; back
##   past 2 and 3 closes it. Right click takes it closer (closed: upper half, lower half; a spread: left page upper and
##   lower half, right page upper and lower half) and then back, left click or Esc puts it away. One line at the bottom
##   says so for a few seconds. When the copy was bought is printed at the foot of the page.
## - There is one paper: class Paper of views/newspaper_hold.gd, on your body in the city for everybody and for yourself in
##   third person. In first person the same model, with the same turn and the same hands, is drawn in a small 3D view of
##   its own over the game's picture, for two reasons: the game draws its 3D world in big pixels when the player wants
##   that, which small print doesn't survive, and a paper in the world would go into walls, doors and people you stand
##   close to. It gets its light from the city: the sun when nothing is in its way, the lamps that reach you and the
##   sky, measured five times a second (_measure_light), and a little of its own so it can be read at night.
## - It comes down by itself for what needs hands or eyes: a weapon or another item taken in hand, another quick slot,
##   something carried, hands up, cuffs, a kidnapper, going down, any vehicle, the phone or a window.
## - People nearby: the server shares who is reading (`herald_readers`) and how far it is turned (`herald_turns`). Their
##   arms hold the same paper in front of the chest: the outside is the real front page of that edition, and as a spread
##   the front page on one half and the last page on the other. Those two pages, as print and nothing else, come from the
##   server once per edition (`herald_outside`); each game makes the photos on them itself. What is inside is grey print
##   to everybody but the reader. In third person you see your own paper the same way, with your own pages inside, and
##   right click brings the page close.
## - A weekly edition is the same sheet with its own masthead line. Readers' letters, statements and paid adverts stand
##   behind the news, each under its label with the signature its writer chose (writing one: views/herald_desk.gd).
## - Does nothing on a server that isn't ours: no shared value, no paper, and a double-click is the game's own.
## - herald_hand (server switch): the paper is bigger in your hand, and opening it takes a moment: the server answers
##   {ok, unfold: seconds} first, the folded sheet opens in your hands, and the text comes when the server says it is
##   open. You may walk while it does. People nearby see it unfold (shared `herald_unfold`), then held open.
##
## Game pieces used: ItemDB, ItemData.world_scene, hand_scene, tp_hold_*; UIManager.find_window, gameplay_has_focus,
## has_blocking_window; InputHints.key_line; UITheme.font_title, font_body; NetUtil.player_for_peer; Player.character,
## hand, arms_view, inventory, request_toggle_holster, _fp_hands_ok, _apply_view_mode; CharacterVisual.skeleton,
## held_visual. Engine.get_meta(&"hood_rp_newspaper").

const META := &"hood_rp_newspaper"
const FEATURE := "newspaper"
const SHARE := "herald_readers"
const TURN_SHARE := "herald_turns"
const ITEM_ID := &"hood_rp_newspaper"
## Equal to hood_rp_server modules/newspaper.gd ITEM_FIELDS. The models are added below.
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
	"mesh_size": Vector3(0.21, 0.014, 0.28),
}
const PAPER := "The Brookhatten Herald"
const HAND_FEATURE := "herald_hand"
const UNFOLD_SHARE := "herald_unfold"
const HAND_BIGGER := 2.0       # herald_hand: the copy in your own hand
const HAND_LONG := 0.13        # how long it is there without herald_hand: the game's cap for a loose model, metres
const TP_BIGGER := 1.2         # herald_hand: the copy in somebody's hand, as others see it
const SHEET := Vector2(0.3, 0.4)   # one page, metres: equal to views/newspaper_hold.gd LEAF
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
# how it is held in front of the eyes, metres
const FAR := Vector3(0.0, 0.012, -0.41)      # the whole paper
const NEAR_UPPER := Vector3(0.0, -0.075, -0.27)   # half a page: a line of print is half as big again
const NEAR_LOWER := Vector3(0.0, 0.11, -0.27)
const SHEET_TILT := -4.0
const EYE_FOV := 60.0
const GRIP := Vector2(0.324, -0.115)   # the hands: from a page's inner edge out, and from its middle up
const LIFT_SECONDS := 0.19     # it comes up and goes down in this
# the light on it
const LIGHT_EVERY := 0.2       # seconds between two looks at the city's light
const LAMP_MOST := 0.75        # brighter than this it would be white
const AIR_MOST := 0.4
const GLOW_NIGHT := 0.26       # the paper's own light, in the dark and by day
const GLOW_DAY := 0.42
# the outside, as others see it
const OUTSIDE_SIZE := Vector2i(540, 720)
const OUTSIDE_KEPT := 8        # editions; equal in the server's modules/newspaper.gd
const HINT_SECONDS := 5.0
const HINT := "[hotbar_next] Turn the page   [alt_use_item] Closer   [use_item] Put away"
const GRACE_MS := 900          # after opening: the pockets close and a weapon goes away in this time
const CLICK_AGAIN_MS := 450
const TIED := ["cuffed", "hands_up", "surrendered", "kidnap"]   # shared tables of people whose hands aren't free

var hood
var net: Node
var _edition := {}
var _bought := ""
var _pages: Array = []          # [[item]], see _Print
var _spread := 0                # 0 the closed paper, k the pages 2k and 2k + 1
var _page := 0                  # the first page in view, from 0 (parts/herald_camera.gd makes its photos first)
var _hold := 0                  # which of steps() it is held at; -1 in third person: only on the body
var _third := false
var _uses := 0
var _plain: StandardMaterial3D  # the print everybody sees on a copy
var _grey: StandardMaterial3D   # the same without the paper's name: the inside of somebody else's
var _blank: StandardMaterial3D  # no print
var _hold_tools: Variant        # views/newspaper_hold.gd
var _prints: Array = []         # [{page, view: SubViewport, print: _Print, material}], the four pages a turn needs
var _eye_view: SubViewport
var _eye_sheet: Node3D          # where it is held; the paper is in it
var _eye_paper: Variant         # newspaper_hold.gd Paper
var _lamp: DirectionalLight3D
var _air: Environment
var _light_in := 0.0
var _light := {"color": Color.WHITE, "energy": 0.6, "way": Vector3(-0.35, 0.75, 0.55), "air": Color.WHITE, "air_energy": 0.15, "glow": GLOW_DAY}
var _hands: Node3D
var _layer: CanvasLayer
var _picture: TextureRect
var _hint: Control
var _hint_until := 0
var _open := false              # a paper is up (is_open)
var _lift := 0.0                # 0 down to 1 up
var _held_at := Vector3.ZERO    # where the sheet's middle is, before lift and sway
var _step := 0.0                # walking: the paper goes with the steps
var _slot := -1                 # the quick slot when it was opened
var _opened_ms := 0
var _dot_hidden := false
var _readers := {}              # peer -> edition, from the server
var _held := {}                 # peer -> newspaper_hold.gd Reader on their skeleton
var _fresh := {}                # peers who began just now: their paper comes up, everybody else's is up already
var _spreads := {}              # peer -> how far it is turned (as _spread), from the server
var _outsides := {}             # edition number (minus for a weekly) -> {edition, front, last, pages, ids, busy, again}
var _own_outside := {}          # the same for the copy in our own hands
var _preview := false           # shown by preview(): no server, no player
var _unfolds := {}              # peer -> {total: seconds, since: msec}, from the server (herald_hand)
var _unfolding := false         # our own copy is opening
var _unfold_total := 0.0
var _unfold_since := 0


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
			if item.has("line"):   # an exchange's graph: the tint under it, then its line
				draw_polyline(item["line"], item["color"], float(item["width"]), true)
				continue
			if item.has("area"):
				draw_colored_polygon(item["area"], item["color"])
				continue
			var font: Font = item["font"]
			draw_multiline_string(font, item["at"] + Vector2(0, font.get_ascent(item["size"])), item["text"], item["align"],
				item["width"], item["size"], -1, item["color"])


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_hold_tools = load((get_script() as Script).resource_path.get_base_dir().path_join("newspaper_hold.gd"))
	_make_paper()
	if not ItemDB.has_item(ITEM_ID):
		hood.items.create(ITEM_ID, ITEM_FIELDS, "hood_rp")
	var item := ItemDB.get_item(ITEM_ID)
	if item != null and item.world_scene == null:
		item.world_scene = _packed()
		item.hand_scene = _packed_hand()
		_seat_in_hand(item)
	Engine.set_meta(META, self)
	net.on("herald_paper", _on_paper)
	net.on("herald_outside", _on_outside)
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE:
			_set_readers(value)
		elif key == UNFOLD_SHARE:
			_set_unfolds(value)
		elif key == TURN_SHARE:
			_set_spreads(value)
		elif key == "features":
			_apply_hand())
	net.active_changed.connect(func(on: bool) -> void:
		_apply_hand()
		if on:
			_set_spreads(net.shared(TURN_SHARE, {}))
			_set_unfolds(net.shared(UNFOLD_SHARE, {}))
			_set_readers(net.shared(SHARE, {}))
			_fresh = {}   # they were reading before we came
			return
		_set_readers({})
		_set_unfolds({})
		_outsides = {}
		_uses = 0
		_unfolding = false
		close_paper())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)
	for peer: int in _held.keys():   # nobody goes on holding a paper printed by this view
		var reader: Variant = _held[peer]
		if is_instance_valid(reader):
			(reader as Node).queue_free()
	_held.clear()
	if _hold_tools is GDScript:
		_hold_tools.forget()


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
	_preview = false
	if bool(d.get("closed", false)):
		_uses = 0   # the server already knows
		_unfolding = false
		close_paper()
		return
	if not bool(d.get("ok", false)):
		_unfolding = false
		if _open and _edition.is_empty():
			close_paper()   # it was opening
		hood.ui.toast(String(d.get("reason", "")), 2)
		return
	var unfold: Variant = d.get("unfold")
	if unfold is float or unfold is int:
		begin_unfold(float(unfold))
		return
	if d.get("edition") is Dictionary:
		if net.feature_on(HAND_FEATURE) and not _unfolding and not is_open():
			return   # stopped while it unfolded: the server was told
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
	_own_outside = {}
	_edition = {}
	_spread = 0
	_page = 0
	_hold = 0
	_third = false
	_pages = []
	_uses = 0
	_take_up()
	_eye_paper.jump(0)   # its own print comes with the text


## How far the opening is, 0 folded to 1 open.
func unfold_share() -> float:
	if not _unfolding:
		return 1.0
	return clampf((Time.get_ticks_msec() - _unfold_since) / (_unfold_total * 1000.0), 0.0, 1.0)


## Holds an edition up. Also used by parts/selftest_newspaper.gd with a made up one (uses 0: the server isn't told).
func show_edition(edition: Dictionary, bought: String, uses: int) -> void:
	_unfolding = false
	_edition = edition
	_bought = bought
	_uses = uses
	_page = 0
	_spread = 0
	_hold = 0
	_own_outside = {}
	_pages = pages_for(edition, bought)   # herald_blocks: the block pages, else today's layout
	if not _open:
		_take_up()
	_third = false
	_ready_pages(0, 0)
	_repaint()
	_eye_paper.open = 1.0
	_eye_paper.jump(0)
	_show_hint()


func is_open() -> bool:
	return _open


## Up it comes: the pockets and the phone close, what the hands hold is put away.
func _take_up() -> void:
	if _eye_view == null:
		_make_views()
	for id: StringName in [&"inventory", &"phone"]:
		var w: Object = UIManager.find_window(id)
		if w != null and bool(w.get(&"is_open")):
			w.call(&"close")
	var player = hood.player()
	_slot = -1
	if player != null and is_instance_valid(player) and player.get(&"inventory") != null:
		_slot = int(player.inventory.selected_index)
		if _hand_is_taken(player) and player.can_holster():
			player.request_toggle_holster()
		if _hands != null and player.get(&"arms_view") != null:
			_hands.call(&"set_tone", player.arms_view.skin_tone())
	if not _open:
		_opened_ms = Time.get_ticks_msec()
		_hint_until = 0
		_held_at = _held_goal(player)
	_open = true
	_layer.visible = true
	_eye_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Down it goes, and the server is told. Safe to call when nothing is up.
func close_paper() -> void:
	if not _open:
		return
	_open = false
	if _uses != 0 or _unfolding:
		net.request("herald_close", {})
	_uses = 0
	_unfolding = false
	_hint_until = 0


# ------------------------------------------------------------------ keys while reading

## Before the game sees them: only the wheel, both mouse buttons, Esc and our two keys, only while the paper is up and
## the player is playing (not in a window, not writing in the chat). Everything else goes on as always.
func _input(event: InputEvent) -> void:
	if not _open or event.is_echo() or not UIManager.gameplay_has_focus():
		return
	if read_key(event):
		get_viewport().set_input_as_handled()


## What a press does while reading; true when it was ours.
func read_key(event: InputEvent) -> bool:
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if event.is_action_pressed(&"hotbar_next") or (binds != null and bool(binds.pressed(event, "herald_next"))):
		turn_page(1)
	elif event.is_action_pressed(&"hotbar_prev") or (binds != null and bool(binds.pressed(event, "herald_prev"))):
		turn_page(-1)
	elif event.is_action_pressed(&"alt_use_item"):
		if not _unfolding:
			_hold += 1
			if _hold >= steps(_spread > 0, 1.0).size():
				_hold = -1 if _third else 0
	elif event.is_action_pressed(&"use_item"):
		if Time.get_ticks_msec() - _opened_ms > CLICK_AGAIN_MS:   # a second click in a hurry doesn't put it away again
			close_paper()
	elif event.is_action_pressed(&"ui_pause"):
		close_paper()
	else:
		return false
	return true


## The pages of a spread as [left, right], from 1; 0 where there is none.
static func pages_at(spread: int, count: int) -> Array:
	if spread <= 0:
		return [0, 1]
	return [spread * 2 if spread * 2 <= count else 0, spread * 2 + 1 if spread * 2 + 1 <= count else 0]


static func last_spread(count: int) -> int:
	return maxi(0, floori(count / 2.0))


func turn_page(by: int) -> void:
	if _unfolding or _pages.is_empty():
		return
	var to := clampi(_spread + by, 0, last_spread(_pages.size()))
	if to == _spread:
		return
	var from := _spread
	_spread = to
	_page = maxi(0, to * 2 - 1)
	_hold = mini(_hold, 1)   # close up: the next pages begin at their top
	_ready_pages(from, to)
	_eye_paper.go(to)
	if _uses != 0:
		net.request("herald_turn", {"at": to})


## Has the pages of both spreads printed: four at most, and there are four to print on.
func _ready_pages(from: int, to: int) -> void:
	var want: Array = (pages_at(from, _pages.size()) + pages_at(to, _pages.size())).filter(func(p: int) -> bool: return p > 0)
	for page: int in want:   # without the 0 of "no page": that is also what an unused print has, and it was then never used
		if not _print_of(page).is_empty():
			continue
		for row: Dictionary in _prints:
			if not want.has(int(row["page"])):
				row["page"] = page
				_paint(row)
				break


func _print_of(page: int) -> Dictionary:
	for row: Dictionary in _prints:
		if int(row["page"]) == page:
			return row
	return {}


## A page of our own copy as we see it (newspaper_hold.gd Paper.wear).
func _face(page: int) -> Material:
	if _pages.is_empty():
		return _plain if page == 1 else _blank   # it is unfolding: the text comes when it is open
	var row := _print_of(page)
	return row["material"] if not row.is_empty() else _blank


## A page of somebody else's copy: the front page is on the outside too, the rest is theirs.
func _others_face(page: int, front: Material) -> Material:
	return front if page == 1 else _grey


func _paint(row: Dictionary) -> void:
	var page := int(row["page"])
	(row["print"] as _Print).items = _pages[page - 1] if page >= 1 and page <= _pages.size() else []
	(row["print"] as _Print).queue_redraw()
	(row["view"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


## The pages printed now once more: other text, or a photo has come.
func _repaint() -> void:
	for row: Dictionary in _prints:
		if int(row["page"]) > 0:
			_paint(row)


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	if _open or not _readers.is_empty() or not _held.is_empty() or not _unfolds.is_empty():
		_hold_readers()
	if _eye_view == null or not _layer.visible:
		return
	var player = hood.player()
	if player != null and not is_instance_valid(player):
		player = null
	if _open and not _preview and _must_stop(player):
		close_paper()
	_lift = move_toward(_lift, 1.0 if _open else 0.0, delta / LIFT_SECONDS)
	if not _open and _lift <= 0.0:
		_put_down(player)
		return
	_free_hands(player)
	_fit_view()
	_move_sheet(player, delta)
	_eye_paper.step(delta)
	_move_hands()
	_shine(player, delta)
	var left := (_hint_until - Time.get_ticks_msec()) / 1000.0
	_hint.modulate.a = clampf(left, 0.0, 1.0)
	_hint.visible = left > 0.0


func _put_down(player: Variant) -> void:
	_layer.visible = false
	_eye_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_show_dot(true)
	if player != null and player.has_method(&"_apply_view_mode"):
		player.call(&"_apply_view_mode")   # the game's own hands come back


## Our own hands hold the paper: the game's first-person hand and arms stay away (its own flag, set again whenever the
## view mode changes), and the aiming dot is not drawn over the print.
func _free_hands(player: Variant) -> void:
	if player == null:
		return
	if player.get(&"_fp_hands_ok") != null:
		player.set(&"_fp_hands_ok", false)
	var hand: Variant = player.get(&"hand")
	if hand is Node3D and is_instance_valid(hand):
		(hand as Node3D).visible = false
	_show_dot(false)


func _show_dot(on: bool) -> void:
	if on != _dot_hidden:
		return
	var hud := UIManager.hud_node()
	var dot: Variant = hud.get(&"crosshair") if hud != null else null
	if dot is CanvasItem and is_instance_valid(dot):
		(dot as CanvasItem).modulate.a = 1.0 if on else 0.0
		_dot_hidden = not on


## Something in the hand that isn't the paper and isn't put away.
func _hand_is_taken(player: Variant) -> bool:
	var item: ItemData = player.inventory.selected_item()
	return item != null and player.inventory.selected_item_id() != ITEM_ID and item.is_holsterable() \
		and not player.is_weapon_holstered()


## What takes the paper down by itself. The server has its own look once a second (modules/newspaper.gd _reads_on).
func _must_stop(player: Variant) -> bool:
	if player == null:
		return _uses != 0
	if player.is_dead() or player.is_ragdolling() or player.is_in_vehicle():
		return true
	var me := str(int(player.peer_id))
	for table: String in TIED:
		var rows: Variant = net.shared(table, {})
		if rows is Dictionary and (rows as Dictionary).has(me):
			return true
	if Time.get_ticks_msec() - _opened_ms < GRACE_MS:
		return false
	if UIManager.has_blocking_window() or bool(UIManager.cinematic):
		return true
	var phone: Variant = player.get(&"phone")
	if phone is Object and is_instance_valid(phone) and bool(phone.is_raised()):
		return true
	var carry: Variant = player.get(&"carry")
	if carry is Object and is_instance_valid(carry) and bool(carry.is_carrying()):
		return true
	if player.is_store_building() or player.is_playing_billiards():
		return true
	if player.get(&"inventory") == null:
		return false
	return int(player.inventory.selected_index) != _slot or _hand_is_taken(player)


## The places it is held at, one after the other with right click. A spread is held as far as a narrow screen needs.
static func steps(spread: bool, aspect: float) -> Array:
	if not spread:
		return [FAR, NEAR_UPPER, NEAR_LOWER]
	var side := Vector3(SHEET.x / 2.0, 0.0, 0.0)
	var far := maxf(0.425, (SHEET.x + 0.05) / (tan(deg_to_rad(EYE_FOV / 2.0)) * maxf(aspect, 0.5)) + 0.042)
	return [Vector3(0.0, FAR.y, -far), NEAR_UPPER + side, NEAR_LOWER + side, NEAR_UPPER - side, NEAR_LOWER - side]


func _held_goal(player: Variant) -> Vector3:
	var third := player != null and bool(player.is_third_person())
	if third != _third:   # third person: the paper is on the body, until right click brings it close
		_third = third
		_hold = -1 if third and _hold <= 0 else maxi(_hold, 0)
	var aspect := float(_eye_view.size.x) / maxf(1.0, float(_eye_view.size.y))
	return steps(_spread > 0, aspect)[maxi(_hold, 0)]


func _move_sheet(player: Variant, delta: float) -> void:
	_held_at = _held_at.lerp(_held_goal(player), 1.0 - exp(-11.0 * delta))
	var speed := 0.0
	if player != null and player.get(&"velocity") is Vector3:
		var v: Vector3 = player.velocity
		speed = Vector2(v.x, v.z).length()
	_step = fmod(_step + delta * speed * 2.2, TAU)
	var walk := clampf(speed / 4.0, 0.0, 1.0)
	var bob := Vector3(sin(_step) * 0.0022, absf(cos(_step)) * -0.0032, 0.0) * walk
	var sway := sin(Time.get_ticks_msec() * 0.0011) * 0.0012   # nobody holds a paper perfectly still
	var up := smoothstep(0.0, 1.0, _lift)
	_eye_sheet.position = _held_at + bob + Vector3(0.0, sway - (1.0 - up) * 0.55, 0.0)
	_eye_sheet.visible = _hold >= 0
	_eye_paper.open = smoothstep(0.0, 1.0, unfold_share())
	_eye_paper.basis = Basis(Vector3.UP, PI) * _eye_paper.fold_basis()   # the reader is on its -Z side, the eye looks along -Z


func _move_hands() -> void:
	if _hands == null:
		return
	_hands.visible = not _third
	if not _hands.visible:
		return
	var at: Transform3D = _eye_sheet.transform * _eye_paper.transform
	_hands.call(&"place", at * (_eye_paper.left_hand as Vector3), at * (_eye_paper.right_hand as Vector3))


# ------------------------------------------------------------------ the city's light on it

## What lights the paper in front of the eyes goes slowly to what lights the place.
func _shine(player: Variant, delta: float) -> void:
	_light_in -= delta
	if _light_in <= 0.0:
		_light_in = LIGHT_EVERY
		if player != null and WorldRuntime.current != null and is_instance_valid(WorldRuntime.current):
			_light = _measure_light(player, WorldRuntime.current)
	var t := 1.0 - exp(-6.0 * delta)
	_lamp.light_color = _lamp.light_color.lerp(_light["color"], t)
	_lamp.light_energy = lerpf(_lamp.light_energy, _light["energy"], t)
	var way := _lamp.basis.z.lerp(_light["way"], t)
	if way.length() > 0.01 and absf(way.normalized().y) < 0.999:
		_lamp.basis = Basis.looking_at(-way.normalized(), Vector3.UP)
	_air.ambient_light_color = _air.ambient_light_color.lerp(_light["air"], t)
	_air.ambient_light_energy = lerpf(_air.ambient_light_energy, _light["air_energy"], t)
	for row: Dictionary in _prints:
		var m: StandardMaterial3D = row["material"]
		m.emission_energy_multiplier = lerpf(m.emission_energy_multiplier, _light["glow"], t)


## {color, energy, way (towards the light, as the eye sees it), air, air_energy, glow}: the sun if nothing is between,
## every lamp that reaches the eyes, and the sky's own light.
func _measure_light(player: Variant, world: Node) -> Dictionary:
	var camera: Variant = player.get(&"camera")
	var eye: Transform3D = (camera as Node3D).global_transform if camera is Node3D and is_instance_valid(camera) else (player as Node3D).global_transform
	var sum := Vector3.ZERO
	var way := Vector3.ZERO
	var space := (player as Node3D).get_world_3d()
	var me: Array[RID] = []
	if player is CollisionObject3D:
		me.append((player as CollisionObject3D).get_rid())
	var sun: Variant = world.get(&"sun")
	if sun is DirectionalLight3D and is_instance_valid(sun) and (sun as Node3D).is_visible_in_tree():
		var to: Vector3 = (sun as Node3D).global_basis.z.normalized()
		var ray := PhysicsRayQueryParameters3D.create(eye.origin, eye.origin + to * 60.0)
		ray.exclude = me
		if to.y > 0.0 and space.direct_space_state.intersect_ray(ray).is_empty():
			var c := _light_of(sun)
			sum += c
			way += to * c.length()
	for id: int in RenderingServer.instances_cull_aabb(AABB(eye.origin - Vector3.ONE * 0.2, Vector3.ONE * 0.4), space.scenario):
		var lamp := instance_from_id(id) as Light3D
		if lamp == null or lamp is DirectionalLight3D or not lamp.is_visible_in_tree() or lamp.light_energy <= 0.0 \
				or lamp.light_cull_mask & BuildingInterior.FP_MASK == 0:   # the lamps that light the game's own hands
			continue
		var gap := lamp.global_position - eye.origin
		var c := _light_of(lamp) * _reach_of(lamp, gap)
		if c.length() < 0.02:
			continue
		var line := PhysicsRayQueryParameters3D.create(eye.origin, eye.origin + gap * 0.85)   # the lamp's own post is not in its way
		line.exclude = me
		if not space.direct_space_state.intersect_ray(line).is_empty():
			c *= 0.15   # behind a wall or a floor
		sum += c
		way += gap.normalized() * c.length()
	var seen := eye.basis.orthonormalized().inverse() * way
	seen = seen.normalized() if seen.length() > 0.0001 else Vector3(-0.35, 0.75, 0.55)
	seen.z = maxf(seen.z, 0.3)   # from behind, light comes through the thin paper
	var most := maxf(sum.x, maxf(sum.y, sum.z))
	var air := Vector3.ONE * 0.1
	var around: Variant = world.get(&"world_environment")
	if around is WorldEnvironment and is_instance_valid(around) and (around as WorldEnvironment).environment != null:
		var env := (around as WorldEnvironment).environment
		var a := env.ambient_light_color.srgb_to_linear()
		air = Vector3(a.r, a.g, a.b) * env.ambient_light_energy
	air += sum * 0.12   # what the walls and the ground give back
	var air_most := maxf(air.x, maxf(air.y, air.z))
	return {"color": _tint(sum, most), "energy": minf(most, LAMP_MOST), "way": seen.normalized(), "air": _tint(air, air_most),
		"air_energy": minf(air_most, AIR_MOST), "glow": lerpf(GLOW_NIGHT, GLOW_DAY, clampf(most + air_most, 0.0, 1.0))}


static func _light_of(light: Light3D) -> Vector3:
	var c := light.light_color.srgb_to_linear()
	return Vector3(c.r, c.g, c.b) * light.light_energy


static func _tint(light: Vector3, most: float) -> Color:
	return Color(light.x / most, light.y / most, light.z / most).linear_to_srgb() if most > 0.0001 else Color.WHITE


## How much of a lamp is left at that distance, by the engine's own rule.
static func _reach_of(lamp: Light3D, gap: Vector3) -> float:
	var reach := 0.0
	var fall := 1.0
	var cone := 1.0
	if lamp is OmniLight3D:
		reach = (lamp as OmniLight3D).omni_range
		fall = (lamp as OmniLight3D).omni_attenuation
	elif lamp is SpotLight3D:
		var spot := lamp as SpotLight3D
		reach = spot.spot_range
		fall = spot.spot_attenuation
		if rad_to_deg(spot.global_basis.z.angle_to(gap)) > spot.spot_angle:
			cone = 0.0
	var far := gap.length()
	if reach <= 0.0 or far >= reach:
		return 0.0
	return cone * pow(1.0 - pow(far / reach, 4.0), 2.0) * minf(4.0, pow(maxf(far, 0.05), -fall))


# ------------------------------------------------------------------ what it is shown with

## Four small 2D views to print pages on (the two of a spread, and the two of the next one while a page goes over), and a
## see-through 3D view with the paper and the hands at full size. Shown over the game's picture and under its HUD; it
## takes no mouse and no focus.
func _make_views() -> void:
	for i in 4:
		var view := _print_view("HeraldPage%d" % (i + 1))
		var material := _paper_material()
		material.albedo_texture = view.get_texture()
		material.emission_enabled = true
		material.emission_texture = view.get_texture()
		material.emission_energy_multiplier = GLOW_DAY
		_prints.append({"page": 0, "view": view, "print": view.get_child(0) as _Print, "material": material})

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
	_air = Environment.new()
	_air.background_mode = Environment.BG_CLEAR_COLOR
	_air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_air.ambient_light_color = _light["air"]
	_air.ambient_light_energy = _light["air_energy"]
	_air.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	eye.environment = _air
	_eye_view.add_child(eye)
	_lamp = DirectionalLight3D.new()
	_lamp.basis = Basis.looking_at(-(_light["way"] as Vector3).normalized(), Vector3.UP)
	_lamp.light_energy = _light["energy"]
	_eye_view.add_child(_lamp)
	_eye_sheet = Node3D.new()
	_eye_sheet.rotation_degrees = Vector3(SHEET_TILT, 0.0, 0.0)
	_eye_paper = _hold_tools.paper(_face, _plain, _grey, GRIP)
	_eye_sheet.add_child(_eye_paper)
	_eye_view.add_child(_eye_sheet)
	_hands = _hold_tools.own_hands()
	_eye_view.add_child(_hands)
	add_child(_eye_view)

	_layer = CanvasLayer.new()
	_layer.name = "HeraldLayer"
	_layer.layer = 1   # the game's picture is on 0, its HUD and windows on 2
	_layer.visible = false
	add_child(_layer)
	_picture = TextureRect.new()
	_picture.name = "HeraldPicture"
	_picture.texture = _eye_view.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_SCALE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_picture)
	var line := InputHints.key_line(HINT)
	line.alignment = FlowContainer.ALIGNMENT_CENTER
	_hint = line
	_hint.name = "HeraldHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -34.0
	_hint.offset_bottom = -6.0
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.visible = false
	_layer.add_child(_hint)


func _print_view(view_name: String) -> SubViewport:
	var view := SubViewport.new()
	view.name = view_name
	view.size = Vector2i(PAGE)
	view.disable_3d = true
	view.gui_disable_input = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var print_on := _Print.new()
	print_on.size = PAGE
	view.add_child(print_on)
	add_child(view)
	return view


## One small line under the page with the keys, gone after a few seconds.
func _show_hint() -> void:
	_hint_until = Time.get_ticks_msec() + int(HINT_SECONDS * 1000.0)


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
	_plain = _paper_material()
	_grey = _paper_material()
	_grey.uv1_scale = Vector3(1.0, 0.76, 1.0)   # the print's lower part has no name on it
	_grey.uv1_offset = Vector3(0.0, 0.24, 0.0)
	_blank = _paper_material()
	_blank.albedo_color = PAPER_COLOR
	_print_plain()


static func _paper_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.roughness = 1.0
	m.metallic_specular = 0.1
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## The model the game uses for a copy on the ground and in anybody's hand: folded shut, lying, front page up.
func _packed() -> PackedScene:
	var root := Node3D.new()
	root.name = "Newspaper"
	var copy := _folded_node()
	root.add_child(copy)
	copy.owner = root
	return _pack(root)


## The same copy in your own hand: upright, its front page towards you, leaning back a little.
func _packed_hand() -> PackedScene:
	var root := Node3D.new()
	root.name = "NewspaperHand"
	var copy := _folded_node()
	copy.basis = Basis.from_euler(Vector3(deg_to_rad(-16.0), deg_to_rad(-14.0), deg_to_rad(-3.0))) \
		* Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3.ONE * (HAND_LONG / float((ITEM_FIELDS["mesh_size"] as Vector3).z)))
	root.add_child(copy)
	copy.owner = root
	return _pack(root)


func _folded_node() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Folded"
	mi.mesh = _hold_tools.folded_mesh()
	mi.material_override = _plain
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _pack(root: Node3D) -> PackedScene:
	var scene := PackedScene.new()
	var ok := scene.pack(root) == OK
	root.free()
	return scene if ok else null


## Where it sits in a body's right hand (CharacterVisual's Grip: x out of the palm, y ahead, z down the fingers): flat
## between the palm and the leg, its long side along the way the body looks, front page out.
func _seat_in_hand(item: ItemData) -> void:
	var seat := Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0)).get_euler()
	item.tp_hold_rotation = Vector3(rad_to_deg(seat.x), rad_to_deg(seat.y), rad_to_deg(seat.z))
	item.tp_hold_offset = Vector3(0.02, 0.02, -0.055)


## The print on a copy nobody is reading: the paper's name and columns of grey lines. Made once, into a plain picture.
func _print_plain() -> void:
	_plain.albedo_color = PAPER_COLOR
	_grey.albedo_color = PAPER_COLOR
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
	_grey.albedo_color = Color.WHITE
	_grey.albedo_texture = _plain.albedo_texture


# ------------------------------------------------------------------ pictures of it without a server

## What preview and preview_on can show: [the spread it comes from, the spread it goes to, how far the page is over].
const PREVIEWS := {"closed": [0, 0, -1.0], "2-3": [1, 1, -1.0], "4-5": [2, 2, -1.0], "6-7": [3, 3, -1.0], "8-9": [4, 4, -1.0],
	"opening": [0, 1, 0.45], "opened": [0, 1, 0.7], "turning": [1, 2, 0.45]}


## Holds a made up edition (or the given one) in front of the eyes and keeps it there, with no server and no player.
## `closer`: 0 the whole paper, then as right click goes on. False for a state that isn't in PREVIEWS.
func preview(state := "closed", closer := 0, edition: Dictionary = {}) -> bool:
	if not PREVIEWS.has(state):
		return false
	_preview = true
	show_edition(edition if not edition.is_empty() else _preview_edition(), "2026-12-16 18:05", 0)
	var row: Array = PREVIEWS[state]
	_spread = int(row[1])
	_page = maxi(0, _spread * 2 - 1)
	_ready_pages(int(row[0]), int(row[1]))
	if float(row[2]) < 0.0:
		_eye_paper.jump(_spread)
	else:
		_eye_paper.stand(int(row[0]), int(row[1]), float(row[2]))
	_hold = clampi(closer, 0, steps(_spread > 0, 1.0).size() - 1)
	_lift = 1.0
	_held_at = _held_goal(null)
	return true


## Puts the same paper into the hands of a body (a CharacterVisual or its Skeleton3D) as everybody sees a reader, and
## gives the node that holds it (free it to take the paper away). `own`: with the pages of preview() inside, as your own
## body has them in third person; call preview() with the same state first. The print is there after three frames.
func preview_on(body: Node, state := "closed", own := false, edition: Dictionary = {}) -> Node:
	var skeleton: Skeleton3D = body as Skeleton3D if body is Skeleton3D else body.get(&"skeleton") as Skeleton3D
	if skeleton == null or not PREVIEWS.has(state):
		return null
	var outside := _outside_row(edition if not edition.is_empty() else _preview_edition())
	_print_outside(outside)
	var front: Material = outside["front"]
	var faces: Callable = _face if own else _others_face.bind(front)
	var row: Array = PREVIEWS[state]
	var reader: Variant = _hold_tools.hold_on(skeleton, faces, front, outside["last"], 1.0, int(row[1]))
	if float(row[2]) >= 0.0:
		reader.paper.stand(int(row[0]), int(row[1]), float(row[2]))
	return reader


## Takes the preview down.
func preview_off() -> void:
	close_paper()
	_preview = false


func _preview_edition() -> Dictionary:
	var dir := (get_script() as Script).resource_path.get_base_dir().get_base_dir()
	var maker: Variant = load(dir.path_join("parts/selftest_newspaper.gd")).new()
	var edition: Dictionary = maker._made_up()
	maker.free()
	return edition


# ------------------------------------------------------------------ people who read, as everybody sees them

func _set_readers(value: Variant) -> void:
	var now := {}
	if value is Dictionary and net.active:
		for key: Variant in value:
			var peer := int(str(key))
			now[peer] = int(value[key])
			if not _readers.has(peer) and not _unfolds.has(peer) and not _held.has(peer):
				_fresh[peer] = true
	_readers = now


## herald_hand: who is opening a copy now. A peer seen for the first time starts its own clock here.
func _set_unfolds(value: Variant) -> void:
	var now := {}
	if value is Dictionary and net.active:
		for key: Variant in value:
			var peer := int(str(key))
			var seconds: Variant = value[key]
			var total := float(seconds) if seconds is float or seconds is int else 1.7
			if not _unfolds.has(peer) and not _held.has(peer):
				_fresh[peer] = true
			now[peer] = _unfolds[peer] if _unfolds.has(peer) else {"total": maxf(total, 0.1), "since": Time.get_ticks_msec()}
	_unfolds = now


## How far everybody's paper is turned. The turn itself is seen when it changes (_hold_one).
func _set_spreads(value: Variant) -> void:
	_spreads = {}
	if value is Dictionary and net.active:
		for key: Variant in value:
			_spreads[int(str(key))] = maxi(0, int(value[key]))


# the outside: the front page and the last page of an edition

## herald_outside: those two pages of an edition somebody near us reads, as print.
func _on_outside(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("edition") is Dictionary:
		return
	var key := edition_key((data as Dictionary)["edition"])
	if key == 0:
		return
	_outsides.erase(key)
	_outsides[key] = _outside_row((data as Dictionary)["edition"])
	while _outsides.size() > OUTSIDE_KEPT:
		_outsides.erase(_outsides.keys()[0])
	_print_outside(_outsides[key])


## The number an edition goes by in `herald_readers`: minus for a weekly, whose numbers are its own.
static func edition_key(edition: Dictionary) -> int:
	return int(edition.get("n", 0)) * (-1 if bool(edition.get("weekly", false)) else 1)


func _outside_row(edition: Dictionary) -> Dictionary:
	return {"edition": edition, "front": _plain.duplicate(), "last": _grey.duplicate(), "pages": [], "ids": {}, "busy": false, "again": false}


## Prints both pages into plain pictures, once, and once more when one of their photos comes.
func _print_outside(row: Dictionary) -> void:
	if bool(row["busy"]):
		row["again"] = true
		return
	row["busy"] = true
	row["again"] = true
	while bool(row["again"]):
		row["again"] = false
		var edition: Dictionary = row["edition"]
		row["ids"] = _outside_ids(edition)
		var made: Variant = block_pages(edition, "", _outside_photos(edition, row["ids"]))
		var pages: Array = []
		if made is Dictionary and String((made as Dictionary).get("problem", "?")) == "":
			pages = made["pages"]
		elif not edition.has("outside"):   # our own copy without the set pages
			pages = layout(edition, "")
		if pages.is_empty():
			break
		row["pages"] = [pages[0], pages[-1]]
		if DisplayServer.get_name() == "headless":
			break
		var views: Array = []
		for items: Array in row["pages"]:
			var view := SubViewport.new()
			view.size = OUTSIDE_SIZE
			view.size_2d_override = Vector2i(PAGE)
			view.size_2d_override_stretch = true
			view.disable_3d = true
			view.gui_disable_input = true
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
			var print_on := _Print.new()
			print_on.size = PAGE
			print_on.items = items
			view.add_child(print_on)
			add_child(view)
			views.append(view)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not is_inside_tree():   # the game is closing
			break
		for i in 2:
			var picture: Image = (views[i] as SubViewport).get_texture().get_image()
			(views[i] as Node).queue_free()
			if picture == null or picture.is_empty():
				continue
			picture.generate_mipmaps()
			var m: StandardMaterial3D = row["front" if i == 0 else "last"]
			m.albedo_color = Color.WHITE
			m.albedo_texture = ImageTexture.create_from_image(picture)
			m.uv1_scale = Vector3.ONE
			m.uv1_offset = Vector3.ZERO
	row["busy"] = false


## The photo ids on the first and the last page.
static func _outside_ids(edition: Dictionary) -> Dictionary:
	var ids := {}
	var pages: Array = (edition["layout"] as Dictionary).get("pages", []) if edition.get("layout") is Dictionary else []
	for i in pages.size():
		if i == 0 or i == pages.size() - 1:
			for b: Dictionary in (pages[i] as Dictionary).get("blocks", []):
				for id: Variant in b.get("photos", []):
					if String(id) != "":
						ids[String(id)] = true
	return ids


## Those of them this game has made (parts/herald_camera.gd keeps them by edition).
func _outside_photos(edition: Dictionary, ids: Dictionary) -> Dictionary:
	var out := {}
	var camera: Variant = Engine.get_meta(&"hood_rp_herald_camera") if Engine.has_meta(&"hood_rp_herald_camera") else null
	if not is_instance_valid(camera) or bool(edition.get("weekly", false)):
		return out
	for id: String in ids:
		var picture: Variant = camera.photo_texture(int(edition.get("n", 0)), id)
		if picture is Texture2D:
			out[id] = picture
	return out


## What a reader's paper is printed with: [faces, front, last].
func _print_for(peer: int, own: bool) -> Array:
	if own:
		if _own_outside.is_empty() and _third and not _edition.is_empty():   # nobody sees his own outside in first person
			_own_outside = _outside_row(_edition)
			_print_outside(_own_outside)
		return [_face, _own_outside.get("front", _plain), _own_outside.get("last", _grey)]
	var row: Dictionary = _outsides.get(int(_readers.get(peer, 0)), {})
	var front: Material = row.get("front", _plain)
	return [_others_face.bind(front), front, row.get("last", _grey)]


## Every frame: each reader's arms and paper (views/newspaper_hold.gd Reader does the posing). Our own body is held by
## what we do ourselves, not by the server's answer, and shows in third person.
func _hold_readers() -> void:
	var holding := _readers.duplicate()
	for peer: int in _unfolds:
		holding[peer] = 0
	var me = hood.player()
	var own := int(me.peer_id) if me != null and is_instance_valid(me) else 0
	holding.erase(own)
	if _open and own != 0:
		holding[own] = 0
	for peer: int in _held.keys():
		var reader: Variant = _held[peer]
		if not is_instance_valid(reader) or _body_of(peer) == null:
			_let_go(peer)
		elif not holding.has(peer):
			reader.goal = 0.0
			if reader.amount <= 0.0:
				_let_go(peer)
	for peer: int in holding:
		_hold_one(peer, own)


func _hold_one(peer: int, own: int) -> void:
	var player := NetUtil.player_for_peer(peer)
	var body := _body_of(peer)
	var skeleton: Skeleton3D = body.get(&"skeleton") as Skeleton3D if body != null else null
	if player == null or skeleton == null or not _hold_tools is GDScript:
		return
	if player.is_dead() or player.is_ragdolling() or player.is_in_vehicle():
		_let_go(peer)   # the server takes it away within a second
		return
	var reader: Variant = _held.get(peer)
	if is_instance_valid(reader) and (reader as Node).get_parent() != skeleton:
		_let_go(peer)   # another body was put on
		reader = null
	var print_on := _print_for(peer, peer == own)
	var spread := _spread if peer == own else int(_spreads.get(peer, 0))
	if not is_instance_valid(reader):
		reader = _hold_tools.hold_on(skeleton, print_on[0], print_on[1], print_on[2], 0.0 if peer == own or _fresh.has(peer) else 1.0, spread)
		_held[peer] = reader
	elif reader.paper.front != print_on[1]:
		reader.paper.wear(print_on[0], print_on[1], print_on[2])
	reader.paper.go(spread)
	_fresh.erase(peer)
	var last := skeleton.get_child_count() - 1
	if (reader as Node).get_index() != last:
		skeleton.move_child(reader, last)   # after the game's aiming and our leaning, so the paper goes with both
	reader.goal = 1.0
	if peer == own:
		reader.paper.open = smoothstep(0.0, 1.0, unfold_share())
	elif _unfolds.has(peer):
		var row: Dictionary = _unfolds[peer]
		reader.paper.open = smoothstep(0.0, float(row["total"]) * 1000.0, float(Time.get_ticks_msec() - int(row["since"])))
	else:
		reader.paper.open = 1.0
	_show_carried(body, false)


## The folded copy in the right hand is the one being read: it is not seen twice.
func _show_carried(body: Object, on: bool) -> void:
	if body == null or not body.has_method(&"held_visual"):
		return
	var carried: Variant = body.call(&"held_visual")
	if carried is Node3D and is_instance_valid(carried):
		(carried as Node3D).visible = on


func _let_go(peer: int) -> void:
	var reader: Variant = _held.get(peer)
	if is_instance_valid(reader):
		(reader as Node).queue_free()
	_held.erase(peer)
	_show_carried(_body_of(peer), true)


func _body_of(peer: int) -> Object:
	var player := NetUtil.player_for_peer(peer)
	if player == null or not is_instance_valid(player):
		return null
	var body: Variant = player.get(&"character")
	return body as Object if body is Object and is_instance_valid(body) else null


# ------------------------------------------------------------------ herald_blocks: the reserved blocks (6.3 to 6.14)
# Added for the switch herald_blocks (docs/herald_blocks.md): the set pages. With it off, or when the pages can't
# be drawn, the paper is the plain layout above.

const BLOCKS_FEATURE := "herald_blocks"
var _photo_pictures := {}       # photo id or slot key -> Texture2D, put in by herald_photos (put_photo)
var _photo_slots: Array = []    # the photo slots of the edition held now
var blocks_problem := ""        # why the last edition fell back to the plain layout, "" when it did not


## The pages of an edition while herald_blocks is on: those the server laid out, or the same made here for an
## old copy; on any failure the plain layout of the same edition, without photos (6.14).
func pages_for(edition: Dictionary, bought: String) -> Array:
	blocks_problem = ""
	_photo_slots = []
	if not _preview and (net == null or not net.feature_on(BLOCKS_FEATURE)):
		return layout(edition, bought)
	var made: Variant = block_pages(edition, bought, _photo_pictures)
	if not made is Dictionary or String((made as Dictionary).get("problem", "?")) != "":
		blocks_problem = String((made as Dictionary).get("problem", "?")) if made is Dictionary else "the blocks failed"
		hood.log_info("herald_blocks: the plain layout (%s)" % blocks_problem, "hood_rp")
		return layout(edition, bought)
	_photo_slots = (made as Dictionary)["slots"]
	return (made as Dictionary)["pages"]


## The block pages of an edition: {pages, blocks, slots, empty, problem} (views/newspaper_flow.gd). Also used by
## parts/selftest_heraldblocks.gd.
func block_pages(edition: Dictionary, bought: String, pictures: Dictionary = {}) -> Variant:
	var dir := (get_script() as Script).resource_path.get_base_dir()
	var T: Variant = load(dir.path_join("newspaper_templates.gd"))
	var Flow: Variant = load(dir.path_join("newspaper_flow.gd"))
	if not T is GDScript or not Flow is GDScript:
		return {"problem": "the block scripts are missing"}
	var stands: Variant = net.shared("herald_stands", {}) if net != null else {}
	var price := int((stands as Dictionary).get("price", 0)) if stands is Dictionary else 0
	return (Flow as GDScript).pages(T, edition, {"bought": long_date(bought.left(10)), "date": long_date(String(edition.get("date", ""))),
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
		_pages = pages_for(_edition, _bought)
		if is_open():
			_repaint()
	for row: Dictionary in _outsides.values() + [_own_outside]:
		if (row.get("ids", {}) as Dictionary).has(id):
			_print_outside(row)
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
