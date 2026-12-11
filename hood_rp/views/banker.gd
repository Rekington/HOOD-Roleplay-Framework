extends Node
## Banker conversation (docs/underground.md, design: docs/research/menus_voice_hud_and_kastel_quest.md section 9).
## By Rekington. All rights reserved (private test build, see LICENSE). Talking to a banker NPC (E) opens a short list of what that banker offers, drawn like the
## interact menu (views/interact.gd): the game's window, its item rows and JuicyButton sounds.
##
## The server opens it: banker_open {kind}. Kinds:
##   "lucky14"  the cashiers downstairs at the casino (hood_rp_server modules/underground.gd sets itself as their
##              talk_owner, the game's own hook for E on an NPC). Entries: Illegal vault (views/stash_window.gd),
##              Stocks and Shares (illegal) and The biggest gang (waits on territory), both coming soon, and Crypto
##              (views/crypto.gd; coming soon while the server's `crypto` feature is off; never on a police phone).
##   "bank"     the bank's clerk. Entries: Vault (views/vault_window.gd open_at_counter; the server checks you are at
##              the counter), Stocks and Shares (legal, views/shares.gd; coming soon while the server's `stocks`
##              feature is off). No Crypto at the bank: coins are the Lucky 14's (Rekington, 2026-12-11). The bank
##              side replaces "bank_vault" with its own entry if it needs to.
## The client only asks: every entry sends a request the server checks again (the stash: at the cashier's counter).
##
## Hooks for other systems: Engine.get_meta(&"hood_rp_banker") is this node. Views that load before this file call it
## deferred (as views/robbery.gd does for interact).
##   add(id, entry)   add an entry or replace one with the same id. entry:
##                      kind: String       which banker shows it ("lucky14", "bank", or a new kind)
##                      label: String      row text, CAPITALS like the game's buttons
##                      sub: String        optional muted line under the list when the row is hovered
##                      run: Callable      run(): the window closes first. Ask the server; never decide here.
##                      order: int         position (lower first); kept from the replaced entry if left out
##                      feature: String    only while this server feature is on ("" = always)
##                      soon: bool         greyed out with "coming soon", not pressable
##                      soon_unless: String   shown as coming soon while this server feature is off
##                      no_police: bool    left out on a police phone (views/phone_layout.gd police_phone): illegal
##   remove(id)
##   entries(kind) -> Array   the entries a banker of that kind shows now, in order (the tester reads it)
##   open(kind)               open the list (the server's banker_open does this)
##
## Game pieces used: UIManager.find_window, UITheme (make_label, apply_item_button, font_title, FONT_*, TEXT_*,
## ACCENT_BRIGHT), JuicyButton; the loader's hood.ui.window / open / close / rule.

const WINDOW := &"hood_rp_banker"
const META := &"hood_rp_banker"
const TITLES := {"lucky14": "Cashier", "bank": "Bank clerk"}
const LINES := {"lucky14": "Downstairs, nobody asks questions.", "bank": "First Midtown Bank. How can I help?"}

var hood
var net: Node
var _entries := {}   # id -> entry
var _kind := ""
var _box: VBoxContainer
var _detail: Label


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Banker", _build, {"width": 400, "on_open": func(_w: Node) -> void: _refresh()})
	net.on("banker_open", _on_banker_open)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			hood.ui.close(WINDOW))
	_add_builtins()


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ entries

func add(id: String, entry: Dictionary) -> void:
	var e := entry.duplicate()
	var old: Dictionary = _entries.get(id, {})
	if not e.has("order"):
		e["order"] = int(old.get("order", 100 + _entries.size()))
	e["id"] = id
	_entries[id] = e
	if _is_open():
		_refresh()


func remove(id: String) -> void:
	_entries.erase(id)
	if _is_open():
		_refresh()


func entries(kind: String) -> Array:
	var out: Array = []
	for e: Dictionary in _entries.values():
		if String(e.get("kind", "")) != kind:
			continue
		var feature := String(e.get("feature", ""))
		if feature != "" and not net.feature_on(feature):
			continue
		if bool(e.get("no_police", false)) and _police_phone():
			continue
		var unless := String(e.get("soon_unless", ""))
		if unless != "" and not net.feature_on(unless):
			var greyed := e.duplicate()
			greyed["soon"] = true
			out.append(greyed)
			continue
		out.append(e)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["order"]) < int(b["order"]))
	return out


func open(kind: String) -> void:
	_kind = kind
	if _is_open():
		_refresh()
	else:
		hood.ui.open(WINDOW)


func _add_builtins() -> void:
	add("illegal_vault", {"kind": "lucky14", "label": "ILLEGAL VAULT", "order": 10, "feature": "underground",
		"sub": "Your stash: what the bank won't hold.", "run": _open_stash})
	add("shares_illegal", {"kind": "lucky14", "label": "STOCKS AND SHARES (ILLEGAL)", "order": 20, "soon": true})
	add("biggest_gang", {"kind": "lucky14", "label": "THE BIGGEST GANG", "order": 30, "soon": true,
		"sub": "A share in the gang that holds the most of the city. Waits on territory."})
	add("crypto_illegal", {"kind": "lucky14", "label": "CRYPTO", "order": 40, "soon_unless": "crypto", "no_police": true,
		"sub": "KastelKoin, Harbourium and ChromeCoin: prices, word downstairs and your wallet. Cash only.",
		"run": _open_crypto})
	add("bank_vault", {"kind": "bank", "label": "VAULT", "order": 10, "sub": "Your items, kept at the bank.",
		"run": _open_vault})
	add("shares_legal", {"kind": "bank", "label": "STOCKS AND SHARES (LEGAL)", "order": 20, "soon_unless": "stocks",
		"sub": "M-VIDI-YAR, BRRT Rockets and OUT-SPEAK. Prices, news and your shares.", "run": _open_shares})


func _open_stash() -> void:
	var stash = Engine.get_meta(&"hood_rp_stash") if Engine.has_meta(&"hood_rp_stash") else null
	if stash != null and stash.has_method(&"ask_open"):
		stash.ask_open()
	else:
		net.request("stash_open", {})


func _open_shares() -> void:
	var shares = Engine.get_meta(&"hood_rp_shares") if Engine.has_meta(&"hood_rp_shares") else null
	if shares != null and shares.has_method(&"ask_open"):
		shares.ask_open()   # views/shares.gd: stocks_open, the window opens on the answer
	else:
		net.request("stocks_open", {})


func _open_crypto() -> void:
	var crypto = Engine.get_meta(&"hood_rp_crypto") if Engine.has_meta(&"hood_rp_crypto") else null
	if crypto != null and crypto.has_method(&"ask_open"):
		crypto.ask_open()   # views/crypto.gd: crypto_open, the window opens on the answer
	else:
		net.request("crypto_open", {})


## A police phone (anyone in the force, on duty or off) shows nothing illegal.
func _police_phone() -> bool:
	var phone = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return phone != null and phone.has_method(&"police_phone") and bool(phone.police_phone())


func _open_vault() -> void:
	var vault = Engine.get_meta(&"hood_rp_vault") if Engine.has_meta(&"hood_rp_vault") else null
	if vault != null and vault.has_method(&"open_at_counter"):
		vault.open_at_counter()   # views/vault_window.gd: vault_open {open: true}
	else:
		net.request("vault_open", {"open": true})


func _run(id: String) -> void:
	var e: Dictionary = _entries.get(id, {})
	var run: Variant = e.get("run")
	if bool(e.get("soon", false)) or not run is Callable or not (run as Callable).is_valid():
		return
	hood.ui.close(WINDOW)
	(run as Callable).call()


func _on_banker_open(data: Variant) -> void:
	var kind := String((data as Dictionary).get("kind", "")) if data is Dictionary else ""
	if kind == "" or not net.active:
		return
	open(kind)


# ------------------------------------------------------------------ the window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_detail = null
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	var title: String = hood.t(String(TITLES.get(_kind, "Banker")))
	head.add_child(_label(title.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	var line := _label(hood.t(String(LINES.get(_kind, "What can I do for you?"))), UITheme.FONT_LG,
		UITheme.ACCENT_BRIGHT, true)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(340, 0)
	head.add_child(line)
	_box.add_child(head)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	_box.add_child(rows)
	var list := entries(_kind)
	if list.is_empty():
		rows.add_child(_label(hood.t("Nothing on offer here right now."), UITheme.FONT_MD, UITheme.TEXT_MUTED))
	for e: Dictionary in list:
		rows.add_child(_row(e))
	_box.add_child(hood.ui.rule())
	_detail = _label(" ", UITheme.FONT_SM, UITheme.TEXT_MUTED)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = Vector2(340, 0)
	_box.add_child(_detail)
	var bye := _row({"id": "", "label": "LEAVE", "order": 0})
	bye.pressed.connect(func() -> void: hood.ui.close(WINDOW))
	_box.add_child(bye)


## One entry: the game's item row on a JuicyButton, like views/interact.gd. Coming soon: the row's disabled look.
func _row(e: Dictionary) -> Button:
	var b := JuicyButton.new()
	var label: String = hood.t(String(e.get("label", "?")))
	var soon := bool(e.get("soon", false))
	if soon:
		var later: String = hood.t("coming soon")
		label = "%s   (%s)" % [label, later]
	b.text = label
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.apply_item_button(b)
	b.add_theme_font_override("font", UITheme.font_title())
	b.add_theme_font_size_override("font_size", UITheme.FONT_MD)
	b.add_theme_color_override("font_disabled_color", UITheme.TEXT_MUTED)
	b.disabled = soon
	b.play_sound = not soon
	var sub := String(e.get("sub", ""))
	b.mouse_entered.connect(func() -> void:
		if is_instance_valid(_detail):
			_detail.text = hood.t(sub) if sub != "" else " ")
	if not soon and String(e.get("id", "")) != "":
		b.pressed.connect(_run.bind(String(e["id"])))
	return b


func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
