extends Node
## The first hours, client side (F12.3; server modules/first_hours.gd and modules/questlines.gd, docs/first_hours.md). MIT, by
## Rekington. Shows and asks only:
## - The quest list: the open step of KASTEL's tour and of the player's path (`first_hours_state` quests) as rows of the game's own
##   tracker and Quests tab. patches/first_hours_rows.gd adds tracker_rows() to QuestLog.tracker_quests through the Engine meta META.
## - The map: a yellow mark for each open part until the player has been there once (`pins`), in QuestLog.capture_pins, the list
##   the game merges with every other system's pins (map, compass, the HUD markers, the way in to the sewers). Only ours are
##   touched: their ids start with PIN_PREFIX.
## - The cadet's training: Z (INTERACT, nobody in front) beside the volunteer asks first_hours {op: "drill"}. The bar is
##   views/territory.gd's (`territory_step`).
## - The service record: a section of the Police app (views/police.gd add_section, public), from `service_record_state`.
## On a server that isn't ours nothing is sent here, so nothing shows.
## Game parts used: QuestLog.capture_pins, WAYPOINT_YELLOW, quests_changed, _drop_waypoint_cache; UIManager.local_player.

const META := &"hood_rp_first_hours"
const PIN_PREFIX := "rp_first_"
const REACH := 2.5              # metres, as the server's drill_reach
const RECORD_EVERY_MS := 10000

var hood
var net: Node
var _state := {}
var _record := {}
var _record_ms := -100000


func setup(hood_in, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	Engine.set_meta(META, self)
	net.on("first_hours_state", _on_state)
	net.on("service_record_state", func(d: Variant) -> void:
		_record = d if d is Dictionary else {})
	net.active_changed.connect(func(on: bool) -> void:
		_state = {}
		_record = {}
		_apply()
		if on:
			net.request("first_hours", {"op": "state"}))
	_register.call_deferred()   # views/interact.gd and views/police.gd load after this file


func _exit_tree() -> void:
	_state = {}
	_apply()
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _register() -> void:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu is Object and (menu as Object).has_method(&"on_no_target"):
		(menu as Object).call(&"on_no_target", "first_hours", _on_z, _can_now)
	var police: Variant = Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null
	if police is Object and (police as Object).has_method(&"add_section"):
		(police as Object).call(&"add_section", "service_record", "Service record", _record_rows, "career", true)


func _on_state(d: Variant) -> void:
	_state = d if d is Dictionary and bool((d as Dictionary).get("on", false)) else {}
	_apply()


## The tracker and the pins follow the last state.
func _apply() -> void:
	if QuestLog == null:
		return
	var kept: Array[Dictionary] = []
	for pin: Dictionary in QuestLog.capture_pins:
		if not String(pin.get("id", "")).begins_with(PIN_PREFIX):
			kept.append(pin)
	for pin: Variant in _state.get("pins", []):
		if not pin is Dictionary or not (pin as Dictionary).get("at") is Array or ((pin as Dictionary)["at"] as Array).size() != 3:
			continue
		var at: Array = (pin as Dictionary)["at"]
		kept.append({"id": StringName(String((pin as Dictionary).get("id", PIN_PREFIX))), "label": String((pin as Dictionary).get("label", "")),
			"world": Vector3(float(at[0]), float(at[1]), float(at[2])), "color": QuestLog.WAYPOINT_YELLOW})
	QuestLog.capture_pins = kept
	if QuestLog.has_method(&"_drop_waypoint_cache"):
		QuestLog.call(&"_drop_waypoint_cache")
	QuestLog.quests_changed.emit()


## patches/first_hours_rows.gd: our rows for QuestLog.tracker_quests, in its own shape.
func tracker_rows() -> Array:
	var out: Array = []
	if not net.active:
		return out
	for q: Variant in _state.get("quests", []):
		if not q is Dictionary:
			continue
		var rows: Array = []
		for o: Variant in (q as Dictionary).get("objectives", []):
			if o is Dictionary:
				rows.append({"id": StringName(String((o as Dictionary).get("id", ""))), "text": _keys(String((o as Dictionary).get("text", ""))),
					"description": "", "done": bool((o as Dictionary).get("done", false)), "optional": false, "key": &""})
		out.append({"id": StringName(String((q as Dictionary).get("id", ""))), "title": String((q as Dictionary).get("title", "")),
			"description": _keys(String((q as Dictionary).get("description", ""))), "objectives": rows, "story": false})
	return out


## {key:..} and {game:..} as the player's own keys (views/contacts.gd with_keys).
func _keys(text: String) -> String:
	var contacts: Variant = Engine.get_meta(&"hood_rp_contacts") if Engine.has_meta(&"hood_rp_contacts") else null
	if contacts is Object and (contacts as Object).has_method(&"with_keys"):
		return String((contacts as Object).call(&"with_keys", text))
	return text


# ------------------------------------------------------------------ the training

func _on_z() -> bool:
	if not _can_now():
		return false
	net.request("first_hours", {"op": "drill"})
	return true


func _can_now() -> bool:
	var drill: Dictionary = _state.get("drill", {})
	var me: Variant = UIManager.local_player
	if drill.is_empty() or not net.active or not net.feature_on("first_hours") or not is_instance_valid(me) or not me is Node3D:
		return false
	if not drill.get("at") is Array or (drill["at"] as Array).size() != 3 or String(drill.get("step", "")) == "drive":
		return false
	var at: Array = drill["at"]
	return (me as Node3D).global_position.distance_to(Vector3(float(at[0]), float(at[1]), float(at[2]))) <= REACH + 0.5


# ------------------------------------------------------------------ the service record (Police app)

func _record_rows() -> Array:
	if not net.active or not net.feature_on("first_hours"):
		return []
	var now := Time.get_ticks_msec()
	if now - _record_ms >= RECORD_EVERY_MS:
		_record_ms = now
		net.request("service_record", {})
	if not bool(_record.get("on", false)):
		return []
	var rows: Array = []
	var mine: Dictionary = _record.get("mine", {})
	if not mine.is_empty():
		rows.append({"title": hood.t("Yours"), "value": "%+d" % int(mine.get("rating", 0)),
			"detail": hood.t("%d commendations, %d reprimands") % [int(mine.get("c", 0)), int(mine.get("r", 0))]})
		if int(mine.get("barred", 0)) > 0:
			rows.append({"title": hood.t("No promotion for now"), "value": "%dh" % ceili(int(mine["barred"]) / 3600.0),
				"detail": hood.t("The Kastel's pictures")})
		for line: Variant in mine.get("rows", []):
			if line is Dictionary:
				rows.append({"title": String((line as Dictionary).get("what", "")),
					"value": hood.t("Commendation") if String((line as Dictionary).get("k", "")) == "c" else hood.t("Reprimand")})
	for officer: Variant in _record.get("force", []):
		if officer is Dictionary:
			var o: Dictionary = officer
			rows.append({"title": String(o.get("name", "")), "value": "%+d" % int(o.get("rating", 0)),
				"detail": "%s, %d / %d" % [String(o.get("rank_name", "")), int(o.get("c", 0)), int(o.get("r", 0))]})
	return rows
