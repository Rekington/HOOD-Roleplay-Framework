extends Node
## Chop shop window (J47; server hood_rp_server/modules/chop_shop.gd, docs/chop_shop.md). MIT, by Rekington.
## No NPC and no new key: near the workshop bay at Waterline Auto Body the Quick menu ring (hold Z) has a CHOP SHOP
## slice, and a short toast says so when you get there. The window has three choices for the stolen car beside you:
## STRIP, DISPOSE (pressed twice) and GETAWAY TUNE, each with what it gives or why it can't be done now.
## Never on a police phone. Shows and asks only: the server decides, prices and parts included.
##
## CUT TRACKER (server feature `car_gadgets`) is a fourth: the server takes its time over it, stay beside the car.
##
## Messages: chop_shop {op: open | strip | dispose | tune | untrack, car}; chop_shop_state {ok, reason, car {key, name, how,
## player_car}, stock [{id, name, count}], strip {why, parts}, dispose {why, pay}, tune {why, price, minutes, tier,
## driving, engineering, parts}, untrack? {why, seconds}}; chop_shop_result {ok, op, text}. While open it asks again every POLL seconds.
## Game and loader pieces used: hood.ui.window / open / close / title / text / rule / button / toast,
## UIManager.find_window, GameState.format_money; views/interact.gd add_slice.

const META := &"hood_rp_chop_shop"
const WINDOW := &"hood_rp_chop_shop"
const FEATURE := "chop_shop"
const SLICE := "chop_shop"
const PIN_GROUP := &"chop_shop"
const BAY_NODE := "ChopShopDropoff"
const NEAR := 14.0          # metres from the bay: the slice and the hint (the server's own limit is a little wider)
const HINT_EVERY := 300.0   # seconds between two hints
const LOOK_EVERY := 1.0
const POLL := 2.0
const ASK_WAIT_MS := 4000
const TIERS := {1: "STREET", 2: "SPORT", 3: "RACE"}

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _asked_at := -100000     # ticks msec of the ask that may open the window
var _sure := false           # DISPOSE was pressed once
var _shelf := false          # the shop's parts are unfolded
var _preview := false        # tester: made-up state, nothing is sent
var _bay: Node3D = null
var _near := false
var _look_in := 0.0
var _poll_in := 0.0
var _hint_in := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Waterline Auto Body", _build, {"width": 460, "on_open": _on_open, "on_close": _on_close})
	net.on("chop_shop_state", on_state)
	net.on("chop_shop_result", _on_result)
	net.active_changed.connect(_on_active)
	_add_slice.call_deferred()   # views/interact.gd loads after this file


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on_active(on: bool) -> void:
	if not on:
		_near = false
		_shut()


func _add_slice() -> void:
	var menu := _menu()
	if menu != null and menu.has_method(&"add_slice"):
		menu.call(&"add_slice", SLICE, {"label": "CHOP SHOP", "key": "", "order": 15, "feature": FEATURE,
			"illegal": true, "police": "never", "show": is_near, "run": ask_open})


func _process(delta: float) -> void:
	_hint_in = maxf(_hint_in - delta, 0.0)
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY
		_look()
	if _preview or not _is_open():
		return
	_poll_in -= delta
	if _poll_in <= 0.0:
		_poll_in = POLL
		net.request("chop_shop", {"op": "open"})


## Is the player at the workshop bay now? The slice shows only then.
func is_near() -> bool:
	return _near


func _look() -> void:
	var was := _near
	_near = false
	if net == null or not net.active or not net.feature_on(FEATURE) or _police():
		return
	var me: Variant = hood.player()
	var bay := _bay_node()
	if me == null or not me is Node3D or bay == null:
		return
	_near = (me as Node3D).global_position.distance_to(bay.global_position) <= NEAR
	if _near and not was and _hint_in <= 0.0:
		_hint_in = HINT_EVERY
		hood.ui.toast(hood.t("Chop shop: hold %s") % _quick_key(), 0)


func _bay_node() -> Node3D:
	if _bay != null and is_instance_valid(_bay) and _bay.is_inside_tree():
		return _bay
	_bay = null
	for pin: Node in get_tree().get_nodes_in_group(PIN_GROUP):
		if pin is Node3D and pin.get_parent() != null:
			var marker: Node = pin.get_parent().find_child(BAY_NODE, true, false)
			_bay = (marker as Node3D) if marker is Node3D else (pin as Node3D)
			return _bay
	return null


## The Quick menu key as it is bound now.
func _quick_key() -> String:
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds is Object and is_instance_valid(binds) and (binds as Object).has_method(&"guide_key"):
		return String((binds as Object).call(&"guide_key", {"bind": "quick", "key": "Z"}))
	return "Z"


func _menu() -> Object:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	return menu as Object if menu is Object and is_instance_valid(menu) else null


func _police() -> bool:
	var menu := _menu()
	return menu != null and menu.has_method(&"police_phone") and bool(menu.call(&"police_phone"))


# ------------------------------------------------------------------ the server

## Asks the server; the window opens on its answer.
func ask_open() -> void:
	if not net.request("chop_shop", {"op": "open"}):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)
		return
	_asked_at = Time.get_ticks_msec()


func on_state(data: Variant) -> void:
	if not data is Dictionary or _preview:
		return
	_take(data)


func _take(d: Dictionary) -> void:
	var asked := Time.get_ticks_msec() - _asked_at < ASK_WAIT_MS
	if not bool(d.get("ok", false)):
		if asked or _is_open():
			hood.ui.toast(hood.t(String(d.get("reason", "Not now."))), 2)
		_asked_at = -100000
		_shut()
		return
	if _is_open():
		if d != _data:
			if _car_key(d) != _car_key(_data):
				_sure = false
			_data = d.duplicate(true)
			_refresh()
		return
	if asked:
		_asked_at = -100000
		_data = d.duplicate(true)
		hood.ui.open(WINDOW)


func _on_result(data: Variant) -> void:
	if data is Dictionary and String(data.get("text", "")) != "":
		hood.ui.toast(hood.t(String(data["text"])), 1 if bool(data.get("ok", false)) else 2)


## Tester: shows a made-up state without asking the server; {} closes it again.
func preview(state: Dictionary) -> void:
	if state.is_empty():
		_shut()
		_preview = false
		return
	_preview = true
	_data = state.duplicate(true)
	if _is_open():
		_refresh()
	else:
		hood.ui.open(WINDOW)


# ------------------------------------------------------------------ the window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_poll_in = POLL
	_refresh()


func _on_close(_w: Node) -> void:
	_data = {}
	_sure = false
	_shelf = false


func _is_open() -> bool:
	var w: Variant = UIManager.find_window(WINDOW)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


func _shut() -> void:
	if _is_open():
		hood.ui.close(WINDOW)


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var car: Dictionary = _part("car")
	var tune: Dictionary = _part("tune")
	if car.is_empty():
		_box.add_child(_named("Car", hood.ui.title(hood.t("No car here"))))
		_box.add_child(_line(hood.t(String(_data.get("reason", "Park a stolen car in the bay.")))))
	else:
		_box.add_child(_named("Car", hood.ui.title(String(car.get("name", "Car")))))
		var strip: Dictionary = _part("strip")
		_choice("Strip", "STRIP", String(strip.get("why", "")), hood.t("You get: %s") % _parts(strip.get("parts", [])),
			_send.bind("strip"))
		var dispose: Dictionary = _part("dispose")
		_choice("Dispose", "SURE? DISPOSE" if _sure else "DISPOSE", String(dispose.get("why", "")),
			hood.t("Car gone, you get %s") % GameState.format_money(int(dispose.get("pay", 0))), _dispose)
		_choice("Tune", "GETAWAY TUNE", String(tune.get("why", "")), hood.t("%s for %d min, %s") % [
			hood.t(String(TIERS.get(int(tune.get("tier", 2)), "SPORT"))), roundi(float(tune.get("minutes", 0.0))),
			GameState.format_money(int(tune.get("price", 0)))], _send.bind("tune"))
		var untrack: Dictionary = _part("untrack")
		if not untrack.is_empty():
			_choice("Untrack", "CUT TRACKER", String(untrack.get("why", "")),
				hood.t("Takes %d s beside the car") % int(untrack.get("seconds", 0)), _send.bind("untrack"))
	_box.add_child(hood.ui.rule())
	_box.add_child(_named("Shelf", hood.ui.button("HIDE SHOP PARTS" if _shelf else "SHOP PARTS", _toggle_shelf)))
	if _shelf:
		var stock: Variant = _data.get("stock", [])
		_box.add_child(_named("Stock", _line(_parts(stock) if stock is Array and not (stock as Array).is_empty()
			else hood.t("Nothing on the shelf"))))
		_box.add_child(_line(hood.t("A tune takes: %s") % _parts(tune.get("parts", []))))
	_box.add_child(_named("Close", hood.ui.button("CLOSE", _shut)))


## One choice: its button, and under it what it gives, or why it can't be done now (then it is greyed).
func _choice(id: String, label: String, why: String, gives: String, press: Callable) -> void:
	var button: Control = _named(id, hood.ui.button(label, press))
	if why != "":
		if button is BaseButton:
			(button as BaseButton).disabled = true
		button.modulate.a = 0.45
	_box.add_child(button)
	_box.add_child(_named(id + "Line", _line(hood.t(why) if why != "" else gives)))


func _line(text: String) -> Label:
	var label: Label = hood.ui.text(text, true)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _named(id: String, c: Control) -> Control:
	c.name = id
	return c


func _part(key: String) -> Dictionary:
	var v: Variant = _data.get(key)
	return v if v is Dictionary else {}


func _car_key(d: Dictionary) -> String:
	var car: Variant = d.get("car")
	return String((car as Dictionary).get("key", "")) if car is Dictionary else ""


## [{name, count}] -> "2 Sheet Metal, 4 Metal Scrap".
func _parts(rows: Variant) -> String:
	var out := PackedStringArray()
	if rows is Array:
		for row: Variant in rows:
			if row is Dictionary:
				out.append("%d %s" % [int(row.get("count", 0)), String(row.get("name", "?"))])
	return ", ".join(out)


func _toggle_shelf() -> void:
	_shelf = not _shelf
	_refresh()


## There is no way back from DISPOSE: the first press only asks.
func _dispose() -> void:
	if not _sure:
		_sure = true
		_refresh()
		return
	_send("dispose")


func _send(op: String) -> void:
	_sure = false
	var key := _car_key(_data)
	if _preview or key == "":
		_refresh()
		return
	_poll_in = POLL
	if not net.request("chop_shop", {"op": op, "car": key}):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)
	_refresh()
