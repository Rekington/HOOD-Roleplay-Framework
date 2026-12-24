extends Node
## Couriers for businesses on the phone (J21, feature `business_couriers`; docs/business_couriers.md). MIT, by Rekington.
## No screen of its own. It fills two that are there:
## - the Jobs app, Courier, Shop deliveries (views/jobs_levels.gd sub "shops": page, key): the shift, the deliveries that
##   wait, and the one you have;
## - a running contract for goods in the Economy app (views/businesses.gd: fill_deal): ask for a courier, see how it goes.
## The server (modules/business_couriers.gd) decides everything. With the feature off, nothing here asks or shows anything.
## Messages: `business_courier` {op, ...} -> `business_courier_state`. Tester: preview(state) shows a made-up answer.

signal changed

const META := &"hood_rp_business_couriers"
const FEATURE := "business_couriers"
const JOBS_META := &"hood_rp_jobs"
const SHOPS_META := &"hood_rp_businesses"
const GOOD := Color(0.35, 0.85, 0.4)
const OWED := Color(1.0, 0.75, 0.3)
const BAD := Color(0.95, 0.4, 0.35)
const PLAIN := Color(0.92, 0.92, 0.86)
const POLL := 3.0
const ASK_TIME := 4000   # ms a second press is waited for
const FEW := 6           # more deliveries than this are listed by shop

var hood
var net: Node
var _Row: GDScript
var _state := {}
var _held := false       # a made-up answer on show
var _left := 0.0
var _confirm := ""
var _confirm_until := 0
var _from := ""          # the shop whose deliveries are listed
var _asking := ""        # the contract a courier is being asked for
var _pay := 0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.on("business_courier_state", _on_state)
	net.active_changed.connect(func(_active: bool) -> void:
		_state = {}
		_confirm = ""
		_asking = ""
		_from = "")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return _held or (net.active and net.feature_on(FEATURE))


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = POLL
	if _held or not is_on():
		return
	if _confirm != "" and Time.get_ticks_msec() > _confirm_until:
		_confirm = ""
		changed.emit()
	if _watched():
		ask()


## Is one of our two screens on show?
func _watched() -> bool:
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if phone == null or not bool(phone.get(&"is_open")):
		return false
	var jobs := _other(JOBS_META)
	if jobs != null and ["courier", "courier/shops"].has(String(jobs.call(&"page"))):
		return true
	var shops := _other(SHOPS_META)
	return shops != null and String(shops.get(&"_screen")) == "deal"


func _other(meta: StringName) -> Object:
	var v: Variant = Engine.get_meta(meta) if Engine.has_meta(meta) else null
	return v as Object if v is Object and is_instance_valid(v) else null


## Asks for a fresh answer, with the shop the Economy app shows a contract of.
func ask() -> void:
	if _held or not is_on():
		return
	var shops := _other(SHOPS_META)
	var shop := String(shops.get(&"_shop")) if shops != null and String(shops.get(&"_screen")) == "deal" else ""
	net.request("business_courier", {"op": "state", "shop": shop})


func _do(op: String, more := {}) -> void:
	_confirm = ""
	if not _held:
		var message := {"op": op}
		message.merge(more)
		net.request("business_courier", message)
	changed.emit()


func _on_state(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	var next: Dictionary = (data as Dictionary).duplicate(true)
	if String(next.get("shop", "")) == "":   # an answer about the courier only: what we know of the shop stays
		for part: String in ["shop", "posts", "asks"]:
			if _state.has(part):
				next[part] = _state[part]
	if next == _state:
		return
	_state = next
	changed.emit()
	var shops := _other(SHOPS_META)
	if shops != null and String(shops.get(&"_screen")) == "deal":
		shops.call(&"_draw")


## A made-up answer for the tester; {} ends it.
func preview(state: Dictionary) -> void:
	_held = not state.is_empty()
	_state = state
	_confirm = ""
	_asking = ""
	_from = ""
	changed.emit()


# ------------------------------------------------------------------ the Jobs app

## Changes when the page has to be drawn again.
func key() -> String:
	return "%d|%s|%s" % [_state.hash(), _confirm, _from]


## The words on the page's own row: "Waiting" or "".
func waiting() -> String:
	if not (_state.get("run", {}) as Dictionary).is_empty():
		return hood.t("On the way")
	return hood.t("Waiting") if int(_state.get("waiting", 0)) > 0 else ""


func page() -> Array[Control]:
	var out: Array[Control] = []
	if _state.is_empty():
		out.append(_Row.para(hood.t("Loading...")))
		return out
	if not bool(_state.get("ok", false)):
		out.append(_Row.para(String(_state.get("reason", ""))))
		return out
	if not bool(_state["courier"]):
		out.append(_Row.para(hood.t("Couriers only. Do a Courier Run first.")))
		return out
	var runs: Array = _state.get("runs", [])
	if runs.is_empty() and not (_state["run"] as Dictionary).is_empty():
		runs = [_state["run"]]
	for run: Dictionary in runs:
		_run_rows(out, run)
	if bool(_state["duty"]):
		_job_rows(out)
		if runs.is_empty():
			out.append(_named("Off", _Row.action(hood.t("Go off duty"), _do.bind("duty", {"on": false}), PLAIN)))
		return out
	var why := String(_state["duty_why"])
	if why == "":
		out.append(_named("On", _Row.action(hood.t("Go on duty"), _do.bind("duty", {"on": true}), GOOD)))
	else:
		out.append(_Row.row(hood.t("Go on duty"), "", PhoneWindow.DIM, Callable(), why))
	out.append(_Row.para(hood.t("Shops waiting: %d") % int(_state["waiting"])))
	return out


func _job_rows(out: Array[Control]) -> void:
	var jobs: Array = _state["jobs"]
	out.append(_Row.head(hood.t("Shops are waiting")))
	if jobs.is_empty():
		out.append(_Row.para(hood.t("Nothing now. You hear it when a shop asks.")))
		return
	var shops := {}
	for job: Dictionary in jobs:
		shops[String(job["from"])] = int(shops.get(String(job["from"]), 0)) + 1
	if _from != "" and not shops.has(_from):
		_from = ""
	if jobs.size() > FEW and _from == "":
		for shop: String in shops:
			out.append(_named("From_" + shop, _Row.row(shop, str(shops[shop]), PLAIN, _show_from.bind(shop))))
		return
	if _from != "":
		out.append(_named("AllShops", _Row.action(hood.t("All shops"), _show_from.bind(""), PLAIN)))
	for job: Dictionary in jobs:
		if _from != "" and String(job["from"]) != _from:
			continue
		var id := String(job["id"])
		var bond := int(job.get("bond", 0))
		var bond_why := String(job.get("bond_why", ""))
		var what: String = hood.t("%s to %s, boxes: %d, %d min") % [String(job["from"]), String(job["to"]), int(job["boxes"]), int(job["minutes"])]
		if bond_why != "":
			out.append(_Row.row(String(job["title"]), _money(int(job["pay"])), PhoneWindow.DIM, Callable(), "%s\n%s" % [what, bond_why]))
			continue
		if bond > 0:
			what += "\n" + hood.t("%s bond, back when it's there") % _money(bond)
		out.append(_named("Take_" + id, _Row.row(String(job["title"]), hood.t("Sure?") if _confirm == "take" + id else _money(int(job["pay"])),
			OWED if _confirm == "take" + id else GOOD, _sure.bind("take" + id, "take", {"id": id, "pay": int(job["pay"]), "bond": bond}), what)))


func _run_rows(out: Array[Control], run: Dictionary) -> void:
	var id := {"id": String(run["id"])}
	out.append(_Row.head(hood.t("Your delivery")))
	out.append(_Row.row(String(run["title"]), _money(int(run["pay"])), GOOD, Callable(), hood.t("All of it when every box is there")))
	if int(run.get("bond", 0)) > 0:
		out.append(_Row.row(hood.t("Your bond"), _money(int(run["bond"])), OWED, Callable(), hood.t("Back when every box is there")))
	out.append(_named("From", _Row.row(hood.t("From"), hood.t("Map"), PLAIN, _mark.bind(run["from_at"]), String(run["from"]))))
	out.append(_named("To", _Row.row(hood.t("To"), hood.t("Map"), PLAIN, _mark.bind(run["to_at"]), String(run["to"]))))
	out.append(_Row.row(hood.t("Delivered"), hood.t("%d of %d") % [int(run["done"]), int(run["units"])], GOOD))
	out.append(_Row.row(hood.t("Time left"), hood.t("%d min") % int(run["minutes"]), OWED))
	if int(run["boxes_left"]) > 0:
		out.append(_Row.row(hood.t("Boxes to get"), str(int(run["boxes_left"])), PLAIN))
		if bool(run["here"]):
			out.append(_named("Load", _Row.action(hood.t("Take out a box"), _do.bind("load", id), GOOD)))
		else:
			out.append(_Row.para(hood.t("Get the boxes at the depot.") if bool(run.get("depot", false)) else hood.t("Get the boxes at the shop.")))
	out.append(_Row.para(hood.t("Set each box down by the counter.") if bool(run.get("counter", false)) else hood.t("Throw each box at a shelf over there.")))
	if int(run["out"]) > 0:
		out.append(_named("Lost", _Row.action(hood.t("Really lost?") if _confirm == "lost" + String(run["id"]) else hood.t("Boxes are lost"), _sure.bind("lost" + String(run["id"]), "lost", id), PLAIN)))
	out.append(_named("Drop", _Row.action(hood.t("Really give it up?") if _confirm == "drop" + String(run["id"]) else hood.t("Give it up"), _sure.bind("drop" + String(run["id"]), "drop", id), BAD)))


func _show_from(shop: String) -> void:
	_from = shop
	changed.emit()


## The first press asks, the second does it.
func _sure(what: String, op: String, more: Dictionary) -> void:
	if _confirm == what:
		_do(op, more)
		return
	_confirm = what
	_confirm_until = Time.get_ticks_msec() + ASK_TIME
	changed.emit()


func _mark(at: Array) -> void:
	if at.size() < 3:
		hood.ui.toast(hood.t("Not on the map."), 0)
		return
	MapWindow.set_marker(Vector3(float(at[0]), float(at[1]), float(at[2])))
	hood.ui.toast(hood.t("Marked on your map."), 1)


func _named(what: String, node: Control) -> Control:
	node.set_meta(&"rp_row", "shops_" + what)
	return node


func _money(amount: int) -> String:
	return GameState.format_money(amount)


# ------------------------------------------------------------------ the Economy app

## The courier's part of a running contract for goods. True when a courier is asked for: its boxes are not the staff's then.
## `view` is views/businesses.gd.
func fill_deal(view: Object, list: VBoxContainer, c: Dictionary) -> bool:
	if not is_on() or not bool(_state.get("ok", false)) or String(_state.get("shop", "")) != String(view.get(&"_shop")):
		if is_on() and not _held:
			_left = minf(_left, 0.3)   # ask soon
		return false
	var id := String(c["id"])
	var post: Dictionary = (_state["posts"] as Dictionary).get(id, {})
	if not post.is_empty():
		_post_rows(view, list, post)
		return true
	var offer: Dictionary = (_state["asks"] as Dictionary).get(id, {})
	if offer.is_empty():
		return false
	var why := String(offer["why"])
	if why != "":
		list.add_child(_Row.row(hood.t("Ask for a courier"), "", PhoneWindow.DIM, Callable(), why))
	elif _asking != id:
		view.call(&"_action", list, "Courier", hood.t("Ask for a courier"), _start_ask.bind(view, id, int(offer["pay"])))
	else:
		list.add_child(_Row.row(hood.t("Courier's pay"), _money(_pay), OWED, Callable(), hood.t("Held until it is delivered")))
		view.call(&"_stepper", list, _pay, int(_state["least"]), int(_state["most"]), [10, 100], _set_pay.bind(view))
		view.call(&"_action", list, "CourierAsk", view.call(&"_asked", "courier", hood.t("Pay %s?") % _money(_pay), hood.t("Ask for a courier")),
			_ask_for.bind(view, id), GOOD)
	return false


func _post_rows(view: Object, list: VBoxContainer, post: Dictionary) -> void:
	var active := String(post["state"]) == "active"
	list.add_child(_Row.row(hood.t("Courier"), hood.t("On the way") if active else hood.t("Asked for"), GOOD if active else OWED, Callable(),
		hood.t("%s, %d min left") % [_money(int(post["pay"])), int(post["minutes"])] if active else _money(int(post["pay"]))))
	if not active and bool(post["ours"]):
		view.call(&"_action", list, "CourierBack", view.call(&"_asked", "courier_back", hood.t("Really take it back?"), hood.t("No courier")),
			_take_back.bind(view, String(post["id"])), BAD)


func _start_ask(view: Object, id: String, pay: int) -> void:
	_asking = id
	_pay = pay
	view.call(&"_draw")


## The stepper's number first, then what was bound.
func _set_pay(to: int, view: Object) -> void:
	_pay = to
	view.call(&"_draw")


func _ask_for(view: Object, id: String) -> void:
	if bool(view.call(&"_sure", "courier")):
		_asking = ""
		_do("ask", {"shop": String(view.get(&"_shop")), "contract": id, "pay": _pay})


func _take_back(view: Object, id: String) -> void:
	if bool(view.call(&"_sure", "courier_back")):
		_do("withdraw", {"shop": String(view.get(&"_shop")), "id": id})
