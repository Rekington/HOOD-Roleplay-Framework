extends Node
## Tester checks for the weapon and tool licences (server modules/careers.gd, data/weapon_licences.gd; design in
## docs/careers.md "Weapon and tool licences"), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as
## parts/selftest_jobcore.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Skips while `careers` is off (and the Dark web ones while `darkweb` is off).
##
## Checks:
##   weapons_careers_rows        (normal) careers_state `weapons` holds pistol, shotgun, rifle at levels 1, 2, 3 on
##                               the legal line, and nothing of the illegal line shows in Careers.
##   weapons_ladder              (normal) a legal level is never `available` while the one before it is not held
##                               (setting `ladder`, default on; a staff give can break the order, then it skips).
##   weapons_illegal_not_city    (normal) licence_buy {licence: "terror"} in Careers is refused ("isn't sold by the
##                               city"), no money taken.
##   weapons_darkweb_rows        (normal) weapon_licences_get answers street_pistol, street_shotgun, street_rifle, then
##                               the specials explosives, terror, safecracking, all on the illegal line.
##   weapons_shop_catalogue      (normal) gun_shop_locks_get: the legal shelf is exactly knife and the Pistol, Shotgun
##                               and Rifle goods (no mask, grenade, trap bomb, drill or lockpick); the underground shelf
##                               is the whole black market list; every locked row names the licence of the G6 layout.
##   weapons_shop_gating         (normal) both shelves: a row is locked exactly when no held licence covers it (the
##                               knife never), read against careers_state and weapon_licences.
##   weapons_specials_need_i1    (normal) without Street pistol no special is buyable and each names Street pistol;
##                               with it none is locked; no special waits for another.
##   weapons_respawn_timer       (both) gun_shops_state: the guards' respawn window (respawn_min..respawn_max, watch
##                               range) is sane and every waiting respawn on both shops is within it.
##   weapons_legal_crowd         (both) gun_shops_state `legal` (J9): the Security and Customer
##                               archetypes (rp_gun_guard, rp_gun_buyer) are in the server's DialogueBank and in this
##                               client's (hood_rp mod.json dialogue_bank.gd patch; off while the mod loader's
##                               list of switched off patches has it), and the dealer is not held back by an old
##                               "has not left" wait. Reports the dealer, guards and buyers standing now and why any is
##                               missing.
##   weapons_car_pick            (both) car_pick_check: picking a car lock is refused exactly when no Street pistol
##                               licence (or higher) is held, and an advanced lockpick also passes with Safecracking;
##                               the refusal names Street pistol. Police hold no street licence, so always refused.
##   weapons_dealer_pin          (both) the server shares gun_dealer {on, at, post, door} (gun_markets.gd) and the map
##                               and compass list a "Gun Dealer" pin (views/place_readout.gd GUN_ID) within 10 m (flat)
##                               of the shop's street door (`at`; the dealer post when the server found no door, said
##                               in the detail) and within 40 m of the dealer post. Police see it too (legal).
##   weapons_blackmarket_pin     (both) on a police phone no BLACK MARKET pin (the game's blackmarket_vendor pin) is
##                               listed, and every black market dealer in this client's world is hidden by us; on a
##                               civilian phone none of them is hidden by us (the game's own pin, as before).
##   weapons_police_refused      (officer) weapon_licences_get is refused for police ("Police can't buy here.").
##   weapons_radio_perk          (both) the street radio perk of the top illegal level (server modules/radio.gd):
##                               normal: the Dark web's Safecracking row names the radio perk (skipped with darkweb
##                               off). Both: radio_state `street` says whether the server lets this character use a
##                               street radio; police never (officer mode must say false), and no radio that is not
##                               a street radio ever lists the CREW channel, nor a street radio anything but CREW.
##   weapons_underground_only    (both) J24: gun_shop_locks `network` (gun_markets.gd): the underground gun store
##                               sells only downstairs on the KASTEL Network to a character who met the cashier. The
##                               refusal is empty exactly when `here` and `unlocked` are both true (police: never
##                               unlocked, so always refused), it names the reason, and `up_top` (weapon stock the
##                               Dark web Black Market's locals offer for a pickup up top) is empty.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["weapons_careers_rows", "weapons_ladder", "weapons_illegal_not_city", "weapons_darkweb_rows",
	"weapons_police_refused", "weapons_radio_perk", "weapons_shop_catalogue", "weapons_shop_gating",
	"weapons_specials_need_i1", "weapons_respawn_timer", "weapons_car_pick", "weapons_dealer_pin",
	"weapons_blackmarket_pin", "weapons_legal_crowd", "weapons_underground_only"]
const MODE_ARG := "--hood-rp-selftest-mode="
const CREW := "crew"
const SELFTEST_ARG := "--hood-rp-selftest="
const LEGAL := ["pistol", "shotgun", "rifle"]
const ILLEGAL := ["street_pistol", "street_shotgun", "street_rifle", "explosives", "terror", "safecracking"]
const SPECIALS := ["explosives", "terror", "safecracking"]
## The G6 layout (hood_rp_server data/weapon_licences.gd), written out again here so a server drift shows.
const LEGAL_SHELF := ["knife", "pistol", "pistol_ammo", "basic_helmet", "shotgun", "shotgun_shell", "body_vest", "rifle",
	"rifle_ammo", "body_vest_medium"]
const LEGAL_NEEDS := {"pistol": "pistol", "pistol_ammo": "pistol", "basic_helmet": "pistol", "shotgun": "shotgun",
	"shotgun_shell": "shotgun", "body_vest": "shotgun", "rifle": "rifle", "rifle_ammo": "rifle",
	"body_vest_medium": "rifle"}
const NEVER_LEGAL := ["robber_mask", "ski_mask_camo", "grenade", "trap_bomb", "drill", "lockpick", "advanced_lockpick"]
const ILLEGAL_SHELF := ["pistol", "pistol_ammo", "shotgun", "shotgun_shell", "rifle", "rifle_ammo", "lockpick",
	"advanced_lockpick", "robber_mask", "body_vest", "body_vest_medium", "drill", "grenade", "trap_bomb"]
const ILLEGAL_NEEDS := {"pistol": "street_pistol", "pistol_ammo": "street_pistol", "robber_mask": "street_pistol",
	"lockpick": "street_pistol", "shotgun": "street_shotgun", "shotgun_shell": "street_shotgun",
	"body_vest": "street_shotgun", "rifle": "street_rifle", "rifle_ammo": "street_rifle",
	"body_vest_medium": "street_rifle", "grenade": "explosives", "trap_bomb": "terror", "drill": "safecracking",
	"advanced_lockpick": "safecracking"}
## The legal gun shop's own people (hood_rp mod.json dialogue_bank.gd patch, server modules/gun_markets.gd).
const CROWD_KINDS := [&"rp_gun_guard", &"rp_gun_buyer"]
## Ladder ranks; a licence not listed (a special) covers only itself.
const RANK := {"pistol": 1, "shotgun": 2, "rifle": 3, "street_pistol": 1, "street_shotgun": 2, "street_rifle": 3}
const WAIT := 10.0

var hood
var net: Node
var _on := false
var _mode := "normal"
var _radio: Array = []       # every radio_state
var _careers: Array = []     # every careers_state
var _results: Array = []     # every careers_result
var _dark: Array = []        # every weapon_licences
var _locks: Array = []       # every gun_shop_locks
var _shops: Array = []       # every gun_shops_state
var _picks: Array = []       # every car_pick_state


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
	net.on("radio_state", func(d: Variant) -> void:
		if d is Dictionary:
			_radio.append((d as Dictionary).duplicate(true)))
	net.on("careers_state", func(d: Variant) -> void:
		if d is Dictionary:
			_careers.append((d as Dictionary).duplicate(true)))
	net.on("careers_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))
	net.on("weapon_licences", func(d: Variant) -> void:
		if d is Dictionary:
			_dark.append((d as Dictionary).duplicate(true)))
	net.on("gun_shop_locks", func(d: Variant) -> void:
		if d is Dictionary:
			_locks.append((d as Dictionary).duplicate(true)))
	net.on("gun_shops_state", func(d: Variant) -> void:
		if d is Dictionary:
			_shops.append((d as Dictionary).duplicate(true)))
	net.on("car_pick_state", func(d: Variant) -> void:
		if d is Dictionary:
			_picks.append((d as Dictionary).duplicate(true)))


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
		"weapons_darkweb_rows":
			return await _check_dark(false)
		"weapons_police_refused":
			return await _check_dark(true)
		"weapons_radio_perk":
			return await _check_radio_perk()
		"weapons_shop_catalogue":
			return await _check_catalogue()
		"weapons_shop_gating":
			return await _check_gating()
		"weapons_specials_need_i1":
			return await _check_specials()
		"weapons_respawn_timer":
			return await _check_respawn()
		"weapons_car_pick":
			return await _check_car_pick()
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
	for id: String in ILLEGAL:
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
		return _fail("Careers sold the illegal Terror licence", res)
	if not String(res.get("reason", "")).contains("city"):
		return _fail("refused, but not as an illegal licence: %s" % res.get("reason"), res)
	return _pass("Careers refuses the illegal line: %s" % res.get("reason"), res)


func _check_dark(police: bool) -> Dictionary:
	if not net.feature_on("darkweb"):
		return _skip("darkweb is off on the server")
	var state := await _ask(_dark, "weapon_licences_get")
	if state.is_empty():
		return _fail("no weapon_licences within %d s" % int(WAIT))
	if police:
		if bool(state.get("ok", false)):
			return _fail("police got the illegal licence list", state)
		return _pass("refused for police: %s" % state.get("reason"), state)
	if not bool(state.get("ok", false)):
		return _fail("refused: %s" % state.get("reason"), state)
	var ids: Array = []
	for row: Variant in state.get("rows", []):
		if row is Dictionary:
			ids.append(String((row as Dictionary).get("id", "")))
			if String((row as Dictionary).get("line", "")) != "illegal":
				return _fail("a non illegal row in the Dark web: %s" % row, state)
	if ids != ILLEGAL:
		return _fail("Dark web licences are %s, expected %s" % [ids, ILLEGAL], state)
	return _pass("Dark web lists the street ladder and the three specials (where: %s)" % state.get("where"), state)


func _check_radio_perk() -> Dictionary:
	var data := {"mode": _mode}
	if _mode != "officer" and net.feature_on("darkweb"):
		var dark := await _ask(_dark, "weapon_licences_get")
		if not bool(dark.get("ok", false)):
			return _fail("no Dark web licence list: %s" % dark.get("reason", "no answer"), dark)
		var top := {}
		for row: Variant in dark.get("rows", []):
			if row is Dictionary and String((row as Dictionary).get("id", "")) == "safecracking":
				top = row
		if not String(top.get("perk", "")).contains("radio") or not String(top.get("reason", "")).contains("radio"):
			return _fail("the Safecracking row does not name the radio perk", top)
		data["perk"] = top.get("perk")
	if not net.feature_on("voice_radio") or not net.feature_on("voice"):
		return _skip("radios are off on the server (Dark web perk text checked)", data)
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
	var ids: Array = []
	for row: Variant in st.get("channels", []):
		if row is Dictionary:
			ids.append(String((row as Dictionary).get("id", "")))
	var kind := String(st.get("kind", ""))
	if kind == "street" and ids != [CREW]:
		return _fail("a street radio lists %s, expected only %s" % [ids, CREW], data)
	if kind != "street" and ids.has(CREW):
		return _fail("a %s radio lists the crew channel" % kind, data)
	if kind == "street" and not street:
		return _fail("a working street radio without the Safecracking licence", data)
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
	for side: String in ["legal", "illegal"]:
		var needs: Dictionary = LEGAL_NEEDS if side == "legal" else ILLEGAL_NEEDS
		var rows: Dictionary = locks.get(side, {})
		for item: String in rows:
			var want := String(needs.get(item, ""))
			var got := String((rows[item] as Dictionary).get("needs", ""))
			if got != want:
				return _fail("%s row %s needs %s, expected %s" % [side, item, got, want], rows)
			if not String((rows[item] as Dictionary).get("reason", "")).begins_with("Needs the "):
				return _fail("%s row %s says %s" % [side, item, (rows[item] as Dictionary).get("reason")], rows)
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
	if here and not unlocked and not why.to_lower().contains("cashier"):
		return _fail("downstairs but not unlocked, and the refusal does not name the cashier: '%s'" % why, n)
	var up_top: Array = n.get("up_top", [])
	if not up_top.is_empty():
		return _fail("the Dark web Black Market still sells weapon stock up top: %s" % [up_top], n)
	return _pass("underground gun store: here %s, unlocked %s, dealer says '%s'; no weapon stock sold up top" % [here,
		unlocked, why if why != "" else "(sells)"], n)


func _check_gating() -> Dictionary:
	var owned: Variant = await _owned_ids()
	if owned == null:
		return _fail("no careers_state or weapon_licences within %d s" % int(WAIT))
	var locks := await _ask(_locks, "gun_shop_locks_get")
	if not bool(locks.get("ok", false)):
		return _skip("gun markets is off on the server", locks)
	var held: Array = owned
	for side: String in ["legal", "illegal"]:
		var needs: Dictionary = LEGAL_NEEDS if side == "legal" else ILLEGAL_NEEDS
		var rows: Dictionary = locks.get(side, {})
		for item: Variant in locks.get("%s_stock" % side, []):
			var need := String(needs.get(String(item), ""))
			var should: bool = need != "" and not _covered(held, need)
			if rows.has(String(item)) != should:
				return _fail("%s row %s is %s, but the held licences %s say %s" % [side, item,
					"locked" if rows.has(String(item)) else "open", held, "locked" if should else "open"], locks)
	return _pass("every row is locked exactly when no held licence covers it (held: %s)" % [held],
		{"legal": (locks.get("legal", {}) as Dictionary).keys(), "illegal": (locks.get("illegal", {}) as Dictionary).keys()})


func _check_specials() -> Dictionary:
	if not net.feature_on("darkweb"):
		return _skip("darkweb is off on the server")
	var state := await _ask(_dark, "weapon_licences_get")
	if not bool(state.get("ok", false)):
		return _fail("no licence list: %s" % state.get("reason", "no answer"), state)
	var rows := {}
	for row: Variant in state.get("rows", []):
		if row is Dictionary:
			rows[String((row as Dictionary).get("id", ""))] = row
	if not rows.has("street_pistol"):
		return _fail("no Street pistol row", state)
	var i1 := String((rows["street_pistol"] as Dictionary).get("state", "")) == "owned"
	for id: String in SPECIALS:
		var row: Dictionary = rows.get(id, {})
		var st := String(row.get("state", ""))
		var why := String(row.get("reason", ""))
		if not i1 and st == "available":
			return _fail("%s is buyable without Street pistol" % id, row)
		if not i1 and st == "locked" and not why.contains("Street pistol"):
			return _fail("%s is locked but does not name Street pistol: %s" % [id, why], row)
		if i1 and st == "locked":
			return _fail("%s is still locked with Street pistol held: %s" % [id, why], row)
		for other: String in SPECIALS:
			if other != id and st == "locked" and why.to_lower().contains(other):
				return _fail("%s waits for the special %s" % [id, other], row)
	return _pass("specials need Street pistol only (held: %s)" % i1, {"rows": rows.keys()})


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


func _check_car_pick() -> Dictionary:
	var st := await _ask(_picks, "car_pick_check")
	if st.is_empty():
		return _fail("no car_pick_state within %d s (old server?)" % int(WAIT))
	if not bool(st.get("ok", false)):
		return _skip("careers has no weapon licences on the server", st)
	if not bool(st.get("on", true)):
		return _skip("setting weapons.car_pick_licence is off", st)
	var owned: Variant = await _owned_ids()
	if owned == null:
		return _fail("no careers_state within %d s" % int(WAIT))
	var held: Array = owned
	var basic: bool = _covered(held, "street_pistol")
	var advanced: bool = basic or held.has("safecracking")
	var plain := String(st.get("lockpick", ""))
	var adv := String(st.get("advanced", ""))
	if _mode == "officer" and (plain == "" or adv == ""):
		return _fail("an officer may pick a car lock", st)
	if (plain == "") != basic:
		return _fail("a lockpick is %s, but the held licences %s say %s" % ["allowed" if plain == "" else "refused",
			held, "allowed" if basic else "refused"], st)
	if (adv == "") != advanced:
		return _fail("an advanced lockpick is %s, but the held licences %s say %s" % ["allowed" if adv == "" else
			"refused", held, "allowed" if advanced else "refused"], st)
	if plain != "" and not plain.contains("Street pistol"):
		return _fail("the refusal does not name Street pistol: %s" % plain, st)
	return _pass("car lockpick: lockpick %s, advanced %s (held: %s)" % ["ok" if basic else "refused",
		"ok" if advanced else "refused", held], st)


## The weapon licences the character holds now (both lines), or null without an answer.
func _owned_ids() -> Variant:
	var held: Array = []
	var state := await _ask(_careers, "careers_get")
	if state.is_empty():
		return null
	for row: Variant in state.get("weapons", []):
		if row is Dictionary and String((row as Dictionary).get("state", "")) == "owned":
			held.append(String((row as Dictionary).get("id", "")))
	if net.feature_on("darkweb"):
		var dark := await _ask(_dark, "weapon_licences_get")
		for row: Variant in dark.get("rows", []):
			if row is Dictionary and String((row as Dictionary).get("state", "")) == "owned":
				held.append(String((row as Dictionary).get("id", "")))
	return held


## Does a held licence cover `need`? On a ladder the same line at that rank or higher; a special only itself.
static func _covered(held: Array, need: String) -> bool:
	if not RANK.has(need):
		return held.has(need)
	var street := need.begins_with("street_")
	for id: Variant in held:
		var sid := String(id)
		if RANK.has(sid) and sid.begins_with("street_") == street and int(RANK[sid]) >= int(RANK[need]):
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
