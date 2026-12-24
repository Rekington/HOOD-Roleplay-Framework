extends Node
## Tester checks for the weapon licences and the underground dealer (server modules/careers.gd, data/weapon_licences.gd; design in
## docs/careers.md "Weapon licences"), run by parts/selftest.gd. MIT, by Rekington. Same shape as
## parts/selftest_jobcore.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Skips while `careers` is off.
##
## Checks:
##   weapons_careers_rows        (normal) careers_state `weapons` holds pistol, shotgun, rifle at levels 1, 2, 3 on
##                               the legal line, and nothing of the illegal line shows in Careers.
##   weapons_ladder              (normal) a legal level is never `available` while the one before it is not held
##                               (setting `ladder`, default on; a staff give can break the order, then it skips).
##   weapons_illegal_not_city    (normal) licence_buy {licence: "terror"} is refused: there is no such licence any
##                               more (J35), no money taken.
##   weapons_street_engine       (normal) J35: the server's own checks (street_selftest, STREET_ENGINE lists them) on
##                               scratch data: the underground prices and their floor, no resale profit, no licence
##                               asked there, the legal side as before, and the old street licences paid back once.
##   weapons_black_prices        (normal) J35: gun_shop_locks `prices` has a price for the whole underground shelf, dearer
##                               than the game's own, the shop view answers with it, and a dealer in this client's
##                               world asks exactly that (skipped after the rest when none is near).
##   weapons_shop_catalogue      (normal) gun_shop_locks_get: the legal shelf is exactly knife and the Pistol, Shotgun
##                               and Rifle goods (no mask, grenade, trap bomb, drill or lockpick); the underground shelf
##                               is the whole black market list; every locked legal row names the licence of the G6
##                               layout.
##   weapons_shop_gating         (normal) a legal row is locked exactly when no held licence covers it (the knife
##                               never), read against careers_state; no underground row is ever locked (J35).
##   weapons_respawn_timer       (both) gun_shops_state: the guards' respawn window (respawn_min..respawn_max, watch
##                               range) is sane and every waiting respawn on both shops is within it.
##   weapons_legal_crowd         (both) gun_shops_state `legal` (J9): the Security and Customer
##                               archetypes (rp_gun_guard, rp_gun_buyer) are in the server's DialogueBank and in this
##                               client's (hood_rp mod.json dialogue_bank.gd patch; off while the mod loader's
##                               list of switched off patches has it), and the dealer is not held back by an old
##                               "has not left" wait. Reports the dealer, guards and buyers standing now and why any is
##                               missing.
##   weapons_dealer_pin          (both) the server shares gun_dealer {on, at, post, door} (gun_markets.gd) and the map
##                               and compass list a "Gun Dealer" pin (views/place_readout.gd GUN_ID) within 10 m (flat)
##                               of the shop's street door (`at`; the dealer post when the server found no door, said
##                               in the detail) and within 40 m of the dealer post. Police see it too (legal).
##   weapons_blackmarket_pin     (both) on a police phone no BLACK MARKET pin (the game's blackmarket_vendor pin) is
##                               listed, and every black market dealer in this client's world is hidden by us; on a
##                               civilian phone none of them is hidden by us (the game's own pin, as before).
##   weapons_police_refused      (officer) every underground row is locked for police (NOT FOR POLICE).
##   weapons_radio_perk          (both) the street radio comes with Engineering level 3, not with a licence any more:
##                               radio_state `street` (whether the server would issue this character one) is true
##                               exactly at that level; police never (officer mode must say false), and no radio that is not
##                               a street radio ever lists the CREW channel, nor a street radio anything else.
##   weapons_underground_only    (both) J24: gun_shop_locks `network` (gun_markets.gd): the underground gun store
##                               sells only downstairs on the KASTEL Network to a character who met the cashier. The
##                               refusal is empty exactly when `here` and `unlocked` are both true (police: always
##                               refused, and told so), it names the reason, and `up_top` (weapon stock the
##                               Dark web Black Market's locals offer for a pickup up top) is empty.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["weapons_careers_rows", "weapons_ladder", "weapons_illegal_not_city", "weapons_street_engine",
	"weapons_police_refused", "weapons_radio_perk", "weapons_shop_catalogue", "weapons_shop_gating",
	"weapons_black_prices", "weapons_respawn_timer", "weapons_dealer_pin",
	"weapons_blackmarket_pin", "weapons_legal_crowd", "weapons_underground_only"]
const MODE_ARG := "--hood-rp-selftest-mode="
const CREW := "crew"
const SELFTEST_ARG := "--hood-rp-selftest="
const LEGAL := ["pistol", "shotgun", "rifle"]
## The illegal licences sold until J35: they must show nowhere.
const RETIRED := ["street_pistol", "street_shotgun", "street_rifle", "explosives", "terror", "safecracking"]
## What street_selftest must answer (gun_markets.gd run_street_selftest, careers.gd street_checks).
const STREET_ENGINE := ["prices_set", "dearer_than_legal", "no_resale_profit", "price_floor", "dealer_asks", "no_licence",
	"legal_unchanged", "police_refused", "pay_back_amount", "pay_back_once", "pay_back_none", "old_rows_ignored",
	"felony_wait", "registry"]
## The G6 layout (hood_rp_server data/weapon_licences.gd), written out again here so a server drift shows.
const LEGAL_SHELF := ["knife", "pistol", "pistol_ammo", "basic_helmet", "shotgun", "shotgun_shell", "body_vest", "rifle",
	"rifle_ammo", "body_vest_medium"]
const LEGAL_NEEDS := {"pistol": "pistol", "pistol_ammo": "pistol", "basic_helmet": "pistol", "shotgun": "shotgun",
	"shotgun_shell": "shotgun", "body_vest": "shotgun", "rifle": "rifle", "rifle_ammo": "rifle",
	"body_vest_medium": "rifle"}
const NEVER_LEGAL := ["robber_mask", "ski_mask_camo", "grenade", "trap_bomb", "drill", "lockpick", "advanced_lockpick"]
const ILLEGAL_SHELF := ["pistol", "pistol_ammo", "shotgun", "shotgun_shell", "rifle", "rifle_ammo", "lockpick",
	"advanced_lockpick", "robber_mask", "body_vest", "body_vest_medium", "drill", "grenade", "trap_bomb"]
## The legal gun shop's own people (hood_rp mod.json dialogue_bank.gd patch, server modules/gun_markets.gd).
const CROWD_KINDS := [&"rp_gun_guard", &"rp_gun_buyer"]
const RANK := {"pistol": 1, "shotgun": 2, "rifle": 3}
const WAIT := 10.0

var hood
var net: Node
var _on := false
var _mode := "normal"
var _radio: Array = []       # every radio_state
var _skills: Array = []      # the `skills` list of every job_levels
var _careers: Array = []     # every careers_state
var _results: Array = []     # every careers_result
var _engine: Array = []      # every street_selftest_result
var _locks: Array = []       # every gun_shop_locks
var _shops: Array = []       # every gun_shops_state


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
		elif arg.begins_with(MODE_ARG):
			_mode = arg.trim_prefix(MODE_ARG).strip_edges()
	if not _on:
		return
	net.on("job_levels", func(d: Variant) -> void:
		if d is Dictionary and (d as Dictionary).get("skills") is Array:
			_skills.append((d as Dictionary)["skills"]))
	net.on("radio_state", func(d: Variant) -> void:
		if d is Dictionary:
			_radio.append((d as Dictionary).duplicate(true)))
	net.on("careers_state", func(d: Variant) -> void:
		if d is Dictionary:
			_careers.append((d as Dictionary).duplicate(true)))
	net.on("careers_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))
	net.on("street_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("gun_shop_locks", func(d: Variant) -> void:
		if d is Dictionary:
			_locks.append((d as Dictionary).duplicate(true)))
	net.on("gun_shops_state", func(d: Variant) -> void:
		if d is Dictionary:
			_shops.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on("careers"):
		return _skip("careers is off on the server")
	match check:
		"weapons_careers_rows":
			return await _check_rows()
		"weapons_ladder":
			return await _check_ladder()
		"weapons_illegal_not_city":
			return await _check_not_city()
		"weapons_street_engine":
			return await _check_street_engine()
		"weapons_black_prices":
			return await _check_black_prices()
		"weapons_police_refused":
			return await _check_police()
		"weapons_radio_perk":
			return await _check_radio_perk()
		"weapons_shop_catalogue":
			return await _check_catalogue()
		"weapons_shop_gating":
			return await _check_gating()
		"weapons_respawn_timer":
			return await _check_respawn()
		"weapons_dealer_pin":
			return await _check_dealer_pin()
		"weapons_blackmarket_pin":
			return await _check_blackmarket_pin()
		"weapons_legal_crowd":
			return await _check_legal_crowd()
		"weapons_underground_only":
			return await _check_underground_only()
	return _fail("no licence check named " + check)


func _check_rows() -> Dictionary:
	var state := await _ask(_careers, "careers_get")
	if state.is_empty():
		return _fail("no careers_state within %d s" % int(WAIT))
	var rows: Variant = state.get("weapons")
	if not rows is Array:
		return _fail("careers_state has no weapons list (old server?)", state)
	var ids: Array = []
	for i in (rows as Array).size():
		var row: Dictionary = rows[i] if rows[i] is Dictionary else {}
		ids.append(String(row.get("id", "")))
		if int(row.get("level", 0)) != i + 1 or String(row.get("line", "")) != "legal":
			return _fail("weapons row %d is %s, expected level %d on the legal line" % [i, row, i + 1], rows)
	if ids != LEGAL:
		return _fail("weapons rows are %s, expected %s" % [ids, LEGAL], rows)
	var text := JSON.stringify(state)
	for id: String in RETIRED:
		if text.contains("\"%s\"" % id):
			return _fail("the illegal %s licence shows in Careers" % id, state)
	return _pass("Careers lists Pistol, Shotgun, Rifle; no illegal licence", {"weapons": rows})


func _check_ladder() -> Dictionary:
	var state := await _ask(_careers, "careers_get")
	var rows: Variant = state.get("weapons")
	if not rows is Array or (rows as Array).size() != 3:
		return _fail("no weapons rows in careers_state", state)
	for i in range(1, 3):
		var row: Dictionary = rows[i]
		var before: Dictionary = rows[i - 1]
		if String(before.get("state", "")) == "owned":
			continue
		if String(row.get("state", "")) == "owned":
			return _skip("%s held without %s (a staff give)" % [row.get("id"), before.get("id")], rows)
		if String(row.get("state", "")) == "available":
			return _fail("%s is available without %s" % [row.get("id"), before.get("id")], rows)
	return _pass("no legal level is available before the one below it", {"states": (rows as Array).map(
		func(r) -> String: return "%s %s" % [r.get("id"), r.get("state")])})


func _check_not_city() -> Dictionary:
	await get_tree().create_timer(3.2, true, false, true).timeout   # past the buy gap of an earlier check
	var before := _results.size()
	if not net.request("licence_buy", {"licence": "terror"}):
		return _fail("not connected")
	if not await _wait(func() -> bool: return _results.size() > before):
		return _fail("no careers_result within %d s" % int(WAIT))
	var res: Dictionary = _results[-1]
	if bool(res.get("ok", false)):
		return _fail("Careers sold the old Terror licence", res)
	if not String(res.get("reason", "")).contains("no such licence"):
		return _fail("refused, but the licence still exists: %s" % res.get("reason"), res)
	return _pass("no illegal licence left to buy: %s" % res.get("reason"), res)


func _check_street_engine() -> Dictionary:
	var d := await _ask(_engine, "street_selftest")
	if d.is_empty():
		return _fail("no street_selftest_result within %d s (server before J35?)" % int(WAIT))
	var seen: Array = []
	var bad := PackedStringArray()
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		var row: Dictionary = r
		seen.append(String(row.get("name", "")))
		if seen[-1] == "on" and not net.feature_on("gun_markets"):
			return _skip("gun markets is off on the server", d)
		if not bool(row.get("ok", false)):
			bad.append("%s: %s" % [row.get("name"), row.get("detail")])
	for want: String in STREET_ENGINE:
		if not seen.has(want):
			bad.append("%s did not run" % want)
	if not bad.is_empty():
		return _fail("; ".join(bad), d)
	return _pass("%d server checks: prices, no resale profit, no licence, paid back once" % seen.size(), d)


func _check_black_prices() -> Dictionary:
	var locks := await _ask(_locks, "gun_shop_locks_get")
	if not bool(locks.get("ok", false)):
		return _skip("gun markets is off on the server", locks)
	var prices: Dictionary = locks.get("prices", {}) if locks.get("prices") is Dictionary else {}
	var view: Variant = Engine.get_meta(&"hood_rp_gun_shops") if Engine.has_meta(&"hood_rp_gun_shops") else null
	if not view is Object or not (view as Object).has_method(&"black_price"):
		return _fail("views/gun_shops.gd has no black_price", prices)
	for id: String in ILLEGAL_SHELF:
		var item := ItemDB.get_item(StringName(id))
		var usual: int = Npc.vendor_price(item, &"blackmarket_vendor") if item != null else 0
		var price := int(prices.get(id, 0))
		if price <= usual:
			return _fail("%s costs $%d underground, the game's own price is $%d" % [id, price, usual], prices)
		if int((view as Object).call(&"black_price", StringName(id))) != price:
			return _fail("the shop window would show another price for %s" % id, prices)
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		if not node is Npc or (node as Npc).archetype != &"blackmarket_vendor":
			continue
		for id: String in ILLEGAL_SHELF:
			var asks := (node as Npc).price_of(ItemDB.get_item(StringName(id)))
			if asks != int(prices[id]):
				return _fail("the dealer shows $%d for %s, the server charges $%d (patches/black_price.gd off?)" % [asks,
					id, int(prices[id])], prices)
		return _pass("the dealer here shows the server's price on all %d rows" % ILLEGAL_SHELF.size(), prices)
	return _skip("prices and shop view are right; no underground dealer in this client's world to read", prices)


## An officer sees the whole underground shelf locked.
func _check_police() -> Dictionary:
	var locks := await _ask(_locks, "gun_shop_locks_get")
	if not bool(locks.get("ok", false)):
		return _skip("gun markets is off on the server", locks)
	var rows: Dictionary = locks.get("illegal", {})
	for id: String in ILLEGAL_SHELF:
		var row: Dictionary = rows.get(id, {})
		if String(row.get("needs", "")) != "police" or String(row.get("hint", "")) != "NOT FOR POLICE":
			return _fail("%s is not locked for police: %s" % [id, row], locks)
	return _pass("all %d underground rows are locked for police" % ILLEGAL_SHELF.size(), rows)


func _check_radio_perk() -> Dictionary:
	var data := {"mode": _mode}
	if not net.feature_on("voice_radio") or not net.feature_on("voice"):
		return _skip("radios are off on the server", data)
	_skills.clear()
	net.request("job_levels_get", {})
	var asked: bool = await _wait(func() -> bool: return not _skills.is_empty())
	var before := _radio.size()
	if not net.request("radio", {"op": "state"}):
		return _fail("not connected")
	if not await _wait(func() -> bool: return _radio.size() > before):
		return _fail("no radio_state within %d s" % int(WAIT), data)
	var st: Dictionary = _radio[-1]
	data["state"] = st
	if not st.has("street"):
		return _fail("radio_state has no street field (old server?)", data)
	var street := bool(st["street"])
	if _mode == "officer" and street:
		return _fail("the server lets a police officer use a street radio", data)
	if _mode != "officer" and asked:
		var engineering := -1
		for sk: Variant in _skills[-1]:
			if sk is Dictionary and String((sk as Dictionary).get("id", "")) == "engineering":
				engineering = int((sk as Dictionary).get("level", 0))
		data["engineering"] = engineering
		if engineering >= 0 and street != (engineering >= 3):
			return _fail("Engineering level %d, but a street radio allowed: %s" % [engineering, street], data)
	var ids: Array = []
	for row: Variant in st.get("channels", []):
		if row is Dictionary:
			ids.append(String((row as Dictionary).get("id", "")))
	var kind := String(st.get("kind", ""))
	if kind == "street" and ids != [CREW]:
		return _fail("a street radio lists %s, expected only %s" % [ids, CREW], data)
	if kind != "street" and ids.has(CREW):
		return _fail("a %s radio lists the crew channel" % kind, data)
	return _pass("street radio perk: allowed %s, radio '%s', channels %s" % [street, kind, ids], data)


func _check_catalogue() -> Dictionary:
	var locks := await _ask(_locks, "gun_shop_locks_get")
	if locks.is_empty():
		return _fail("no gun_shop_locks within %d s (old server?)" % int(WAIT))
	if not bool(locks.get("ok", false)):
		return _skip("gun markets is off on the server", locks)
	var legal: Array = locks.get("legal_stock", [])
	if legal != LEGAL_SHELF:
		return _fail("the legal shelf is %s, expected %s" % [legal, LEGAL_SHELF], locks)
	for item: String in NEVER_LEGAL:
		if legal.has(item):
			return _fail("street gear %s is on the legal shelf" % item, locks)
	if locks.get("illegal_stock", []) != ILLEGAL_SHELF:
		return _fail("the underground shelf is %s, expected %s" % [locks.get("illegal_stock"), ILLEGAL_SHELF], locks)
	var rows: Dictionary = locks.get("legal", {})
	for item: String in rows:
		var want := String(LEGAL_NEEDS.get(item, ""))
		var got := String((rows[item] as Dictionary).get("needs", ""))
		if got != want:
			return _fail("legal row %s needs %s, expected %s" % [item, got, want], rows)
		if not String((rows[item] as Dictionary).get("reason", "")).begins_with("Needs the "):
			return _fail("legal row %s says %s" % [item, (rows[item] as Dictionary).get("reason")], rows)
	# a lockpick says before the money that doors need a Locksmith licence, or nothing to somebody who has it
	var notes: Variant = locks.get("notes")
	if not notes is Dictionary:
		return _fail("gun_shop_locks has no notes", locks)
	for item: String in (notes as Dictionary):
		var note: Dictionary = notes[item]
		if not item in ["lockpick", "advanced_lockpick"] or not String(note.get("text", "")).begins_with("For doors: ") \
				or not String(note.get("short", "")).begins_with("Doors: "):
			return _fail("the shelf note of %s is %s" % [item, note], notes)
	return _pass("both shelves follow the G6 layout (%d legal rows, %d underground rows)" % [legal.size(),
		ILLEGAL_SHELF.size()], {"legal": locks.get("legal"), "illegal": locks.get("illegal")})


## J24: the underground gun store is downstairs only, on the KASTEL Network (see the header).
func _check_underground_only() -> Dictionary:
	var locks := await _ask(_locks, "gun_shop_locks_get")
	if locks.is_empty():
		return _fail("no gun_shop_locks within %d s (old server?)" % int(WAIT))
	if not bool(locks.get("ok", false)):
		return _skip("gun markets is off on the server", locks)
	var net_row: Variant = locks.get("network")
	if not net_row is Dictionary:
		return _fail("gun_shop_locks has no network row (server before J24)", locks)
	var n: Dictionary = net_row
	var here := bool(n.get("here", false))
	var unlocked := bool(n.get("unlocked", false))
	var why := String(n.get("refusal", ""))
	if _mode == "officer" and unlocked:
		return _fail("an officer counts as unlocked on the KASTEL Network", n)
	if (here and unlocked) != (why == ""):
		return _fail("the dealer's answer '%s' does not fit here %s, unlocked %s" % [why, here, unlocked], n)
	if not here and not why.to_lower().contains("downstairs"):
		return _fail("up top the refusal does not say downstairs: '%s'" % why, n)
	if here and _mode == "officer" and not why.contains("police"):
		return _fail("downstairs an officer is refused without the police line: '%s'" % why, n)
	if here and not unlocked and _mode != "officer" and not why.to_lower().contains("cashier"):
		return _fail("downstairs but not unlocked, and the refusal does not name the cashier: '%s'" % why, n)
	var up_top: Array = n.get("up_top", [])
	if not up_top.is_empty():
		return _fail("the Dark web Black Market still sells weapon stock up top: %s" % [up_top], n)
	return _pass("underground gun store: here %s, unlocked %s, dealer says '%s'; no weapon stock sold up top" % [here,
		unlocked, why if why != "" else "(sells)"], n)


func _check_gating() -> Dictionary:
	var owned: Variant = await _owned_ids()
	if owned == null:
		return _fail("no careers_state within %d s" % int(WAIT))
	var locks := await _ask(_locks, "gun_shop_locks_get")
	if not bool(locks.get("ok", false)):
		return _skip("gun markets is off on the server", locks)
	var held: Array = owned
	var rows: Dictionary = locks.get("legal", {})
	for item: Variant in locks.get("legal_stock", []):
		var need := String(LEGAL_NEEDS.get(String(item), ""))
		var should: bool = need != "" and not _covered(held, need)
		if rows.has(String(item)) != should:
			return _fail("legal row %s is %s, but the held licences %s say %s" % [item,
				"locked" if rows.has(String(item)) else "open", held, "locked" if should else "open"], locks)
	for id: Variant in (locks.get("illegal", {}) as Dictionary).keys():
		if String((locks["illegal"][id] as Dictionary).get("needs", "")) == "trust" and net.feature_on("underground_trust"):
			(locks["illegal"] as Dictionary).erase(id)   # J35: kept from strangers, no licence
	if not (locks.get("illegal", {}) as Dictionary).is_empty():
		return _fail("underground rows are locked for a civilian: %s" % [(locks["illegal"] as Dictionary).keys()], locks)
	return _pass("legal rows are locked exactly when no held licence covers them, underground none (held: %s)" % [held],
		{"legal": (locks.get("legal", {}) as Dictionary).keys(), "illegal": (locks.get("illegal", {}) as Dictionary).keys()})


func _check_respawn() -> Dictionary:
	var st := await _ask(_shops, "gun_shops_state")
	if st.is_empty():
		return _fail("no gun_shops_state within %d s (old server?)" % int(WAIT))
	if not bool(st.get("ok", false)):
		return _skip("gun markets is off on the server", st)
	var rule: Dictionary = st.get("respawn", {})
	var lo := float(rule.get("min", -1.0))
	var hi := float(rule.get("max", -1.0))
	if lo < 60.0 or hi < lo or float(rule.get("watch", 0.0)) <= 0.0:
		return _fail("the respawn rule is not sane: %s" % rule, st)
	var waits: Array = []
	for row: Variant in (st.get("legal", {}) as Dictionary).get("pending", []):
		waits.append(int((row as Dictionary).get("in", 0)))
	var under: Variant = (st.get("under", {}) as Dictionary).get("pending", {})
	if under is Dictionary:
		for kind: Variant in under:
			waits.append(int((under as Dictionary)[kind]))
	for w: int in waits:
		if w < 0 or w > int(hi) + 1:
			return _fail("a respawn waits %d s, outside 0..%d" % [w, int(hi)], st)
	return _pass("guards come back %d to %d s after they fall, unseen within %d m; %d waiting" % [int(lo), int(hi),
		int(float(rule.get("watch", 0.0))), waits.size()], st)


func _check_legal_crowd() -> Dictionary:
	var st := await _ask(_shops, "gun_shops_state")
	if st.is_empty():
		return _fail("no gun_shops_state within %d s (old server?)" % int(WAIT))
	if not bool(st.get("ok", false)):
		return _skip("gun markets is off on the server", st)
	var legal: Dictionary = st.get("legal", {})
	if not legal.has("archetypes"):
		return _fail("gun_shops_state has no legal.archetypes (old server)", st)
	if not bool(legal["archetypes"]):
		return _fail("the server has no rp_gun_guard / rp_gun_buyer archetypes: %s" % String(legal.get("why", "")), st)
	for kind: StringName in CROWD_KINDS:
		if not DialogueBank.ARCHETYPES.has(kind):
			return _fail("this client's DialogueBank has no %s (hood_rp dialogue_bank.gd patch off: check the mod "
				% kind + "loader's hood_cache list of switched off patches)", st)
	var held := String(legal.get("dealer_why", ""))
	if held.contains("has not left"):
		return _fail("the licensed dealer still waits for the black market dealer to leave: " + held, st)
	return _pass("crowd archetypes on both sides; dealer %s, %d guards, %d buyers standing%s" % [
		"up" if bool(legal.get("dealer", false)) else "not up", int(legal.get("guards", 0)), int(legal.get("buyers", 0)),
		(" (dealer: %s)" % held) if held != "" else ""], st)


## The weapon licences the character holds now, or null without an answer.
func _owned_ids() -> Variant:
	var held: Array = []
	var state := await _ask(_careers, "careers_get")
	if state.is_empty():
		return null
	for row: Variant in state.get("weapons", []):
		if row is Dictionary and String((row as Dictionary).get("state", "")) == "owned":
			held.append(String((row as Dictionary).get("id", "")))
	return held


## Does a held licence cover `need`: the same rank or higher?
static func _covered(held: Array, need: String) -> bool:
	for id: Variant in held:
		if int(RANK.get(String(id), 0)) >= int(RANK[need]):
			return true
	return false


## Sends `channel` {} and waits for a new entry in `into`: the newest one, or {}.
func _ask(into: Array, channel: String) -> Dictionary:
	var before := into.size()
	if not net.request(channel, {}):
		return {}
	if not await _wait(func() -> bool: return into.size() > before):
		return {}
	return into[-1]


func _wait(done: Callable) -> bool:
	var waited := 0.0
	while not done.call() and waited < WAIT:
		await get_tree().create_timer(0.25, true, false, true).timeout
		waited += 0.25
	return bool(done.call())


func _check_dealer_pin() -> Dictionary:
	if not net.feature_on("gun_markets"):
		return _skip("the gun_markets feature is off")
	var info: Dictionary = {}
	var waited := 0.0
	while waited < 10.0:
		var v: Variant = net.shared("gun_dealer", {})
		if v is Dictionary and bool((v as Dictionary).get("on", false)):
			info = v
			break
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	if info.is_empty():
		return _fail("the server shares no gun_dealer pin within 10 s (gun_markets.gd _share_pin)")
	var door: Variant = _vec3(info.get("at"))
	var post: Variant = _vec3(info.get("post"))
	if door == null or post == null:
		return _fail("gun_dealer has no at or post", info)
	var seen: Array = []
	waited = 0.0
	while waited < 8.0:
		seen.clear()
		for mark: Dictionary in CompassCatalog.places(get_tree()):
			if StringName(mark.get("kind", &"")) != &"hood_rp_gun_dealer":
				continue
			var at: Vector3 = mark.get("world", Vector3.ZERO)
			seen.append({"title": String(mark.get("title", "")), "at": [at.x, at.y, at.z]})
			var off := Vector2(at.x - (door as Vector3).x, at.z - (door as Vector3).z).length()
			var from_post := Vector2(at.x - (post as Vector3).x, at.z - (post as Vector3).z).length()
			if String(mark.get("title", "")) == "Gun Dealer" and off <= 10.0 and from_post <= 40.0:
				return _pass("\"Gun Dealer\" pinned %.1f m from the %s, %.1f m from the dealer post" % [off,
					"street door" if bool(info.get("door", false)) else "dealer post (no door node found)", from_post],
					{"info": info, "marks": seen})
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	if seen.is_empty():
		return _fail("no Gun Dealer pin on the map or compass within 8 s", info)
	return _fail("a Gun Dealer pin is listed but not titled Gun Dealer within 10 m of the door", {"info": info,
		"marks": seen})


func _check_blackmarket_pin() -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var got: Variant = (views as Dictionary).get("place_readout") if views is Dictionary else null
	var readout: Object = got if got is Object else null
	if readout == null or not readout.has_method(&"pin_hidden"):
		return _fail("views/place_readout.gd has no pin_hidden (an old build)")
	await get_tree().create_timer(1.5).timeout   # a pass of place_readout (every 0.5 s)
	var phone = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	var police: bool = phone != null and phone.has_method(&"police_phone") and bool(phone.police_phone())
	var dealers: Array = []
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		if node is Npc and (node as Npc).archetype == &"blackmarket_vendor":
			dealers.append(node)
	var listed := 0
	for mark: Dictionary in CompassCatalog.places(get_tree()):
		if StringName(mark.get("kind", &"")) == &"blackmarket_vendor":
			listed += 1
	var hidden := 0
	for npc: Node in dealers:
		if bool(readout.call(&"pin_hidden", npc)):
			hidden += 1
	var data := {"police": police, "dealers": dealers.size(), "listed": listed, "hidden": hidden}
	if police:
		if listed > 0 or hidden < dealers.size():
			return _fail("a police phone still lists %d BLACK MARKET pin(s)" % listed, data)
		return _pass("police phone: no BLACK MARKET pin (%d dealer(s) in this world, all hidden)" % dealers.size(), data)
	if hidden > 0:
		return _fail("a civilian phone has the black market dealer's pin hidden", data)
	if dealers.is_empty():
		return _skip("civilian phone; no black market dealer in this client's world right now (the game pins him only near)", data)
	return _pass("civilian phone: the game's BLACK MARKET pin as before (%d listed)" % listed, data)


func _vec3(v: Variant) -> Variant:
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
