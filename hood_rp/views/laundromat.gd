extends Node
## The laundromat, client side (J37, features `laundromat` and `laundromat_laundering`; docs/laundromat.md). MIT, by
## Rekington. The server (modules/laundromat.gd) decides everything: prices, shares, times, who may do what.
##
## 1. Dirty clothes: the shared value `laundry_soil` {"<peer>": {"<slot>": 1 dirty, 2 heavily soiled, 3 blood, 4 smells of the bins (no tint)}} tints the
##    worn body and leg pieces of every player here, and takes the tint off again when it is gone.
## 2. The LAUNDRY slice on the Quick menu, only inside the laundromat, and the manager's "Do my laundry": one window.
##    Its pages: home (your clothes, your wash), run (staff: prices, linen), back (the owner's back room).
##
## Messages: `laundry` {op, ...} -> `laundry_state`, `laundry_result`. Tester: preview(state), preview_sent().
## Game and loader pieces used: hood.ui.window / open / close / title / text / rule / button / toast, UIManager.find_window,
## GameState.format_money, Stores.shop_at, Player.character, peer_id, CharacterVisual._worn_pieces, set_worn_pieces;
## views/interact.gd add_slice.

const META := &"hood_rp_laundromat"
const WINDOW := &"hood_rp_laundromat"
const FEATURE := "laundromat"
const SLICE := "laundry"
const SHARED := "laundry_soil"
const SHOP := &"laundromat"
const LINEN := &"hood_rp_linen"   # same item as modules/laundromat.gd LINEN and linen_fields()
const LOOK_EVERY := 0.5
const POLL := 3.0
const ASK_WAIT_MS := 4000
const TINTS := {1: Color(0.8, 0.71, 0.58), 2: Color(0.52, 0.43, 0.33), 3: Color(0.76, 0.4, 0.36)}
const LEVELS := ["clean", "dirty", "heavily soiled", "blood on it", "smells of the bins"]
const STEPS := {"wash": "Loading the machine", "fold": "Folding", "linen_load": "Loading linen", "linen_fold": "Folding linen",
	"agree": "Counting it out", "fetch": "Getting your bag"}

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _page := "home"
var _amount := 0             # the bag the owner is about to offer
var _left := {}              # label name -> [text, seconds]: counted down here between two answers
var _asked_at := -100000
var _preview := false
var _sent: Array = []
var _near := false
var _tinted := false         # some player here wears a tint of ours
var _look_in := 0.0
var _poll_in := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	if not ItemDB.has_item(LINEN) and ItemDB.has_item(&"gear"):
		api.items.derive(&"gear", LINEN, {"display_name": "Clean Linen", "description": "Washed and folded sheets and towels.",
			"max_stack": 8, "sell_value": 0, "buy_price": 0, "illegal": false, "is_scrappable": false}, "hood_rp")
	hood.ui.window(WINDOW, "Laundry", _build, {"width": 460, "on_open": _on_open, "on_close": _on_close})
	net.on("laundry_state", _on_state)
	net.on("laundry_result", func(_d: Variant) -> void: _poll_in = 0.0)   # the text of it comes as an alert
	net.active_changed.connect(_on_active)
	_add_slice.call_deferred()   # views/interact.gd loads after this file


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on_active(on: bool) -> void:
	if not on:
		_near = false
		_shut()
		_wear({})


func _add_slice() -> void:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu is Object and is_instance_valid(menu) and (menu as Object).has_method(&"add_slice"):
		(menu as Object).call(&"add_slice", SLICE, {"label": "LAUNDRY", "key": "", "order": 17, "feature": FEATURE,
			"show": is_near, "run": ask_open})


func is_near() -> bool:
	return _near


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY
		_look()
	if not _is_open():
		return
	for id: String in _left:
		_left[id][1] = maxf(float(_left[id][1]) - delta, 0.0)
	_show_left()
	if _preview:
		return
	_poll_in -= delta
	if _poll_in <= 0.0:
		_poll_in = POLL
		net.request("laundry", {"op": "state"})


func _look() -> void:
	var on: bool = net != null and net.active and net.feature_on(FEATURE)
	_near = false
	if on:
		var me: Variant = hood.player()
		if me is Node3D and is_instance_valid(me) and (me as Node3D).is_inside_tree():
			_near = Stores.shop_at((me as Node3D).global_position) == SHOP
	if not on and not _tinted:
		return
	var soil: Variant = net.shared(SHARED, {}) if on else {}
	_wear(soil if soil is Dictionary else {})


# ------------------------------------------------------------------ dirty clothes

func _wear(soil: Dictionary) -> void:
	if soil.is_empty() and not _tinted:
		return
	var any := false
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var player := node as Player
		if player == null or player.character == null:
			continue
		var mine: Variant = soil.get(str(player.peer_id), {})
		if _tint(player.character, mine if mine is Dictionary else {}):
			any = true
	_tinted = any


## Puts the tints of one player's pieces right, and rebuilds them only when one changed. True while any is tinted.
func _tint(character: CharacterVisual, levels: Dictionary) -> bool:
	var pieces: Array = character._worn_pieces
	var next := tinted(pieces, levels)
	if next != pieces:
		character.set_worn_pieces(next)
	return next.any(func(p: Variant) -> bool: return p is Dictionary and TINTS.values().has((p as Dictionary).get("tint")))


## The pieces with our tint on the soiled ones and off the others; a piece with a colour of its own is left alone. Pure.
static func tinted(pieces: Array, levels: Dictionary) -> Array:
	var out: Array = []
	for value: Variant in pieces:
		if not value is Dictionary:
			out.append(value)
			continue
		var piece: Dictionary = (value as Dictionary).duplicate()
		var now: Variant = piece.get("tint", Color.WHITE)
		if now == Color.WHITE or TINTS.values().has(now):
			var want: Color = TINTS.get(int(levels.get(String(piece.get("slot", "")), 0)), Color.WHITE)
			if want != now:
				piece["tint"] = want
		out.append(piece)
	return out


# ------------------------------------------------------------------ the server

func ask_open() -> void:
	if not net.request("laundry", {"op": "state"}):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)
		return
	_asked_at = Time.get_ticks_msec()


func _on_state(data: Variant) -> void:
	if not data is Dictionary or _preview:
		return
	var d: Dictionary = data
	var asked: bool = Time.get_ticks_msec() - _asked_at < ASK_WAIT_MS or bool(d.get("open", false))
	if not bool(d.get("ok", false)):
		if asked or _is_open():
			hood.ui.toast(hood.t(String(d.get("reason", "Not now."))), 2)
			_shut()
		_asked_at = -100000
		return
	if not asked and not _is_open():
		return
	_asked_at = -100000
	_take(d)


func _take(d: Dictionary) -> void:
	var same: bool = _shape(d) == _shape(_data)
	if d.has("ask") and not _data.has("ask"):
		_page = "home"   # where it is answered
	_data = d.duplicate(true)
	if not _is_open():
		hood.ui.open(WINDOW)
	elif not same:
		_refresh()


## A state without what only counts down, so the window is not rebuilt under the mouse for it.
func _shape(d: Dictionary) -> Dictionary:
	var out := d.duplicate(true)
	out.erase("open")
	for key: String in ["step", "wash", "ask"]:
		if out.get(key) is Dictionary:
			(out[key] as Dictionary).erase("left")
	for bag: Variant in out.get("bags", []):
		(bag as Dictionary).erase("left")
	return out


func _send(op: String, more := {}) -> void:
	var ask: Dictionary = {"op": op}
	ask.merge(more)
	if _preview:
		_sent.append(ask)
		return
	_poll_in = POLL
	if not net.request("laundry", ask):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)


## Tester: shows a made-up state without asking the server; {} closes it again.
func preview(state: Dictionary, page := "home") -> void:
	_sent = []
	if state.is_empty():
		_shut()
		_preview = false
		return
	_preview = true
	_data = state.duplicate(true)
	if not _is_open():
		hood.ui.open(WINDOW)
	_go(page)


func preview_sent() -> Array:
	return _sent


# ------------------------------------------------------------------ the window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_poll_in = POLL
	_page = "home"
	_amount = 0
	_refresh()


func _on_close(_w: Node) -> void:
	_data = {}
	_left = {}


func _is_open() -> bool:
	var w: Variant = UIManager.find_window(WINDOW)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


func _shut() -> void:
	if _is_open():
		hood.ui.close(WINDOW)


func _go(page: String) -> void:
	_page = page
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_left = {}
	var step := _part("step")
	if not step.is_empty():
		_count("Step", hood.t(String(STEPS.get(String(step.get("op", "")), "Busy"))) + ": %s", float(step.get("left", 0.0)))
		_button("Stop", hood.t("STOP"), _send.bind("stop"))
		_box.add_child(hood.ui.rule())
	if _page == "run" and not _part("staff").is_empty():
		_draw_run()
	elif _page == "back" and not _part("back").is_empty():
		_draw_back()
	else:
		_page = "home"
		_draw_home()
	if _page != "home":
		_button("Back", hood.t("BACK"), _go.bind("home"))
	_button("Close", hood.t("CLOSE"), _shut)
	_show_left()


func _draw_home() -> void:
	var ask := _part("ask")
	if not ask.is_empty():
		_line("Ask", hood.t("%s in, %s back") % [_money(int(ask.get("amount", 0))), _money(int(ask.get("back", 0)))])
		_button("Agree", hood.t("COUNT IT OUT"), _send.bind("agree"), not _part("step").is_empty())
		_button("Refuse", hood.t("NO"), _send.bind("refuse"))
		_box.add_child(hood.ui.rule())
	_line("Machines", hood.t("%d of %d machines running") % [int(_data.get("busy", 0)), int(_data.get("machines", 0))])
	var clothes: Array = _data.get("clothes", [])
	for i: int in range(clothes.size()):
		_line("Piece%d" % i, "%s: %s" % [String(clothes[i].get("name", "?")), hood.t(String(LEVELS[clampi(int(clothes[i].get("level", 0)), 0, 4)]))])
	if clothes.is_empty():
		_line("Nothing", hood.t("Nothing to wash on you."))
	var wash := _part("wash")
	var job := _part("job")
	if not wash.is_empty():
		if bool(wash.get("ready", false)):
			_button("Fold", hood.t("FOLD YOUR LAUNDRY"), _send.bind("fold"), not _part("step").is_empty())
		else:
			_count("Wash", hood.t("Your machine: %s"), float(wash.get("left", 0)))
	elif not bool(_data.get("open_now", true)):
		_line("Closed", hood.t("The laundromat is closed."))
	elif not job.is_empty():
		_button("DoWash", hood.t("WASH %s, %d MIN") % [_money(int(job.get("price", 0))), int(job.get("minutes", 0))], _send.bind("wash"),
			not _part("step").is_empty())
	for bag: Dictionary in _data.get("bags", []):
		var id := String(bag.get("id", ""))
		if bool(bag.get("ready", false)):
			_button("Bag_" + id, hood.t("FETCH %s") % _money(int(bag.get("amount", 0))), _send.bind("fetch", {"id": id}), not _part("step").is_empty())
		else:
			_count("Bag_" + id, hood.t("The bag: %s"), float(bag.get("left", 0)))
	if not _part("staff").is_empty():
		_button("Run", hood.t("RUN THE PLACE"), _go.bind("run"))
	if not _part("back").is_empty():
		_button("BackRoom", hood.t("BACK ROOM"), _go.bind("back"))


func _draw_run() -> void:
	var s := _part("staff")
	var busy := not _part("step").is_empty()
	var rate := int(s.get("rate", 100))
	_line("Rate", hood.t("Prices: %d%%") % rate)
	if bool(s.get("prices", false)):
		_button("Lower", hood.t("LOWER"), _send.bind("rate", {"rate": rate - 10}), rate - 10 < int(s.get("low", 80)))
		_button("Higher", hood.t("HIGHER"), _send.bind("rate", {"rate": rate + 10}), rate + 10 > int(s.get("high", 150)))
	_box.add_child(hood.ui.rule())
	_line("Linen", hood.t("Linen: %d clean, %d used") % [int(s.get("clean", 0)), int(s.get("dirty", 0))])
	if int(s.get("running", 0)) > 0:
		_line("LinenRuns", hood.t("%d machines with linen") % int(s["running"]))
	if bool(s.get("stock", false)):
		if int(s.get("ready", 0)) > 0:
			_button("LinenFold", hood.t("FOLD LINEN"), _send.bind("linen_fold"), busy)
		if int(s.get("load", 0)) > 0:
			_button("LinenLoad", hood.t("WASH %d SETS, %s") % [int(s["load"]), _money(int(s.get("soap", 0)))], _send.bind("linen_load"), busy)
	if int(s.get("coming", 0)) > 0:
		_line("Coming", hood.t("New linen is on its way."))
	elif bool(s.get("till", false)):
		_button("LinenBuy", hood.t("ORDER %d SETS, %s") % [int(s.get("pack_sets", 0)), _money(int(s.get("pack_price", 0)))],
			_send.bind("linen_buy", {"amount": 1}))


func _draw_back() -> void:
	var b := _part("back")
	var left := int(b.get("left", 0))
	var step := maxi(int(b.get("step", 20)), 1)
	var most := mini(left, int(b.get("high", 0)))
	var low := int(b.get("low", 0))
	_line("Turnover", hood.t("Washed for customers, 7 days: %s") % _money(int(b.get("turnover", 0))))
	_line("Room", hood.t("Room this week: %s") % _money(left))
	if bool(b.get("rests", false)):
		_line("Rests", hood.t("Too quiet in the city."))
		return
	if int(b.get("turnover", 0)) < int(b.get("needs", 0)):
		_line("Needs", hood.t("The books need %s first.") % _money(int(b["needs"])))
		return
	if most < low:
		_line("Full", hood.t("The books are full."))
		return
	_amount = clampi(_amount if _amount > 0 else low, low, most - most % step)
	var jump := maxi(step * 5, 1)
	_line("Amount", hood.t("%s in: %s yours, %s theirs") % [_money(_amount), _money(floori(_amount * int(b.get("own", 0)) / 100.0)),
		_money(floori(_amount * int(b.get("cust", 0)) / 100.0))])
	_button("Less", hood.t("LESS"), _change.bind(-jump), _amount <= low)
	_button("More", hood.t("MORE"), _change.bind(jump), _amount + step > most)
	var near: Array = b.get("near", [])
	if near.is_empty():
		_line("Nobody", hood.t("Nobody stands by you."))
	for who: Dictionary in near:
		_button("Ask_%d" % int(who.get("peer", 0)), hood.t("OFFER IT TO %s") % String(who.get("name", "???")),
			_offer.bind(int(who.get("peer", 0))))


func _change(by: int) -> void:
	_amount = maxi(_amount + by, 1)
	_refresh()


func _offer(peer: int) -> void:
	_send("offer", {"to": peer, "amount": _amount})


# ------------------------------------------------------------------ helpers

func _part(key: String) -> Dictionary:
	var v: Variant = _data.get(key)
	return v if v is Dictionary else {}


func _money(amount: int) -> String:
	return GameState.format_money(amount)


func _line(id: String, text: String) -> void:
	var label: Label = hood.ui.text(text, true)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.name = id
	_box.add_child(label)


func _button(id: String, text: String, press: Callable, off := false) -> void:
	var button: Button = hood.ui.button(text, press)
	button.name = id
	if off:
		button.disabled = true
		button.modulate.a = 0.45
	_box.add_child(button)


## A line that counts down by itself; `text` holds one %s for the time.
func _count(id: String, text: String, seconds: float) -> void:
	_left[id] = [text, seconds]
	_line(id, "")


func _show_left() -> void:
	for id: String in _left:
		var label: Node = _box.get_node_or_null(NodePath(id)) if is_instance_valid(_box) else null
		if label is Label:
			var n := ceili(float(_left[id][1]))
			(label as Label).text = String(_left[id][0]) % (("%d s" % n) if n < 60 else ("%d min" % ceili(n / 60.0)))
