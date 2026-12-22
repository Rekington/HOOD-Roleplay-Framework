extends Node
## Crypto wallets on the client (J87). MIT License, Copyright (c) 2026 Rekington. Server:
## hood_rp_server/modules/crypto_wallets.gd (message shapes there). Docs: docs/crypto.md "Wallets".
## Shows and asks only: the server holds every balance and decides every move and payment.
##
## - The three wallet items, always registered (also with crypto off), equal to the server's fields.
## - The Crypto wallets window: one card per coin in its own frame (KastelKoin green, Harbourium blue, ChromeCoin red)
##   with the wallets you carry, what they hold and buy, and PAY WITH THIS. Opened from the cashier's CRYPTO WALLETS or
##   the bank teller's MY WALLETS it also has GET WALLET, the coins on the blockchain, TOP UP and MOVE TO BLOCKCHAIN.
##   At the bank the wallets in your vault are there too, with TAKE OUT and PUT IN VAULT. A double-click on a wallet in
##   your pockets opens it anywhere (patches/wallet_double_click.gd), without those.
## - While a wallet pays, the game's shop windows read it (patches/wallet_*.gd on GameState and PayLine): pays(player),
##   worth(), price_text(), short_text(), line_text(). The server checks again at every payment.
## Engine.get_meta(&"hood_rp_wallets").

const META := &"hood_rp_wallets"
const WINDOW := &"hood_rp_wallets"
const FEATURE := "crypto"
const UNIT := 1000000
const MAX_HEIGHT := 480.0   # a longer list scrolls
const COINS := ["kastelkoin", "harbourium", "chromecoin"]
## Equal to hood_rp_server modules/crypto_wallets.gd ITEM_PREFIX, ITEM_FIELDS, NAMES and TINTS.
const ITEM_PREFIX := "hood_rp_wallet_"
const ITEM_FIELDS := {
	"description": "Holds one coin. Double-click to use.",
	"category": 3,              # ItemData.Category.TOOL
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"icon_shape": 4,            # ItemData.IconShape.BAR
	"mesh_kind": 0,             # ItemData.MeshKind.BOX
	"mesh_size": Vector3(0.06, 0.1, 0.012),
}
const NAMES := {"kastelkoin": "KastelKoin Wallet", "harbourium": "Harbourium Wallet", "chromecoin": "ChromeCoin Wallet"}
const TINTS := {"kastelkoin": Color(0.2, 0.75, 0.35), "harbourium": Color(0.2, 0.5, 0.95),
	"chromecoin": Color(0.9, 0.22, 0.2)}

var hood
var net: Node
var _box: VBoxContainer
var _state := {}         # the last wallet_state
var _typed := {}         # serial -> the amount typed, kept over a redraw
var _test := false       # a tester's own state is shown (parts/selftest_wallets.gd): server states wait


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for coin: String in COINS:
		var id := StringName(ITEM_PREFIX + coin)
		if not ItemDB.has_item(id):
			var fields := ITEM_FIELDS.duplicate()
			fields["display_name"] = NAMES[coin]
			fields["tint"] = TINTS[coin]
			hood.items.create(id, fields, "hood_rp")
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Crypto wallets", func(b: VBoxContainer, _w: Node) -> void: _box = b,
		{"width": 780, "on_open": func(_w: Node) -> void: _draw()})
	net.on("wallet_state", _on_state)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_state = {}
			_typed = {}
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ paying (patches/wallet_*.gd)

## Does this player (null: us) pay with a wallet now?
func pays(player: Object = null) -> bool:
	if net == null or not net.active or not net.feature_on(FEATURE) or _paying().is_empty():
		return false
	return player == null or player == hood.player()


func _paying() -> Dictionary:
	var p: Variant = _state.get("paying")
	return p if p is Dictionary else {}


func worth() -> int:
	return int(_paying().get("worth", 0))


func price_text(amount: int) -> String:
	return "$%d %s" % [amount, String(_paying().get("tag", ""))]


func short_text(amount: int) -> String:
	return "%s wallet short. Need $%d." % [String(_paying().get("tag", "")), amount]


func line_text(amount: int) -> String:
	if amount <= 0:
		return "%s wallet" % String(_paying().get("tag", ""))
	return price_text(amount) if amount <= worth() else "%s wallet short" % String(_paying().get("tag", ""))


# ------------------------------------------------------------------ the window

## InventoryWindow._on_slot_double_clicked: a wallet in this slot of our pockets? True when handled.
func open_slot(index: int) -> bool:
	if not net.active or not net.feature_on(FEATURE):
		return false
	var player = hood.player()
	if player == null or not is_instance_valid(player) or player.get(&"inventory") == null:
		return false
	var slots: Array = player.inventory.slots
	if index < 0 or index >= slots.size() or not String(slots[index].get("id", "")).begins_with(ITEM_PREFIX):
		return false
	_state.erase("at_cashier")
	_state.erase("at_bank")
	net.request("wallet_open", {})
	hood.ui.open(WINDOW)
	return true


func _on_state(data: Variant) -> void:
	if not data is Dictionary or _test:
		return
	_state = data
	if _is_open():
		_draw()
	elif bool(_state.get("open", false)):
		_open_from_cashier()


## The cashier's talk closes in the same moment (as views/stash_window.gd).
func _open_from_cashier() -> void:
	await get_tree().process_frame
	hood.ui.open(WINDOW)
	await get_tree().create_timer(0.3).timeout
	if net.active and not _is_open():
		hood.ui.open(WINDOW)


func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


func _draw() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	if _state.is_empty():
		_box.add_child(hood.ui.text("Opening your wallets...", true))
		return
	if not bool(_state.get("ok", false)):
		_box.add_child(hood.ui.text(String(_state.get("reason", "")), true))
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(row)
	_box.add_child(scroll)
	row.minimum_size_changed.connect(_fit.bind(scroll, row))
	_fit.call_deferred(scroll, row)
	for coin: Variant in _state.get("coins", []):
		if coin is Dictionary:
			row.add_child(_card(coin))


## As tall as the wallets need, up to MAX_HEIGHT.
func _fit(scroll: ScrollContainer, row: Control) -> void:
	if is_instance_valid(scroll) and is_instance_valid(row):
		scroll.custom_minimum_size.y = minf(row.get_combined_minimum_size().y, MAX_HEIGHT)


## One coin: its frame, the wallets you carry, and at a counter its coins on the blockchain and the vault's wallets.
func _card(coin: Dictionary) -> PanelContainer:
	var id := String(coin.get("id", ""))
	var tag := String(coin.get("tag", ""))
	var at_bank := bool(_state.get("at_bank", false))
	var at_counter := at_bank or bool(_state.get("at_cashier", false))
	var frame := PanelContainer.new()
	frame.name = "WalletCard_" + id
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", frame_style(id))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	frame.add_child(box)
	var heading: Control = hood.ui.title(String(coin.get("name", id)))
	heading.add_theme_color_override("font_color", TINTS.get(id, UITheme.TEXT))
	box.add_child(heading)
	if at_counter:
		_line(box, "On the blockchain: %s %s" % [coins_text(int(coin.get("banked", 0))), tag])
	var count := 0
	for w: Variant in _state.get("carried", []):
		if w is Dictionary and String((w as Dictionary).get("coin", "")) == id:
			count += 1
			_wallet(box, w, tag, at_counter, at_bank)
	if count == 0:
		_line(box, "No wallet on you")
		if at_counter:
			var price := int(_state.get("price", 0))
			box.add_child(_button("GET WALLET (FREE)" if price <= 0 else "GET WALLET ($%d)" % price, "WalletGet_" + id,
				net.request.bind("wallet_get", {"coin": id})))
	if at_bank:
		for w: Variant in _state.get("vaulted", []):
			if w is Dictionary and String((w as Dictionary).get("coin", "")) == id:
				_wallet(box, w, tag, true, true, true)
	return frame


func _wallet(box: VBoxContainer, w: Dictionary, tag: String, at_counter: bool, at_bank: bool, in_vault := false) -> void:
	var serial := int(w.get("serial", 0))
	var u := int(w.get("u", 0))
	box.add_child(hood.ui.rule())
	_line(box, ("In your vault: %s %s" if in_vault else "Wallet: %s %s") % [coins_text(u), tag])
	_line(box, "Buys $%d of goods" % int(w.get("worth", 0)))
	if not in_vault:
		var on: bool = int(_paying().get("serial", 0)) == serial and serial > 0
		box.add_child(_button("STOP PAYING WITH THIS" if on else "PAY WITH THIS", "WalletPay_%d" % serial,
			net.request.bind("wallet_pay", {"serial": serial, "on": not on})))
	if not at_counter:
		return
	var field := LineEdit.new()
	field.name = "WalletAmount_%d" % serial
	field.placeholder_text = hood.t("All coins")
	field.max_length = 16
	field.text = String(_typed.get(serial, ""))
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.text_changed.connect(func(text: String) -> void: _typed[serial] = text)
	box.add_child(field)
	box.add_child(_button("TOP UP", "WalletWithdraw_%d" % serial, _move.bind("withdraw", serial)))
	box.add_child(_button("MOVE TO BLOCKCHAIN", "WalletBank_%d" % serial, _move.bind("bank", serial)))
	if at_bank:
		box.add_child(_button("TAKE OUT" if in_vault else "PUT IN VAULT", "WalletVault_%d" % serial,
			net.request.bind("wallet_vault", {"op": "take" if in_vault else "put", "serial": serial})))


## wallet_bank with the amount typed for this wallet; nothing typed: all of them.
func _move(op: String, serial: int) -> void:
	var text := String(_typed.get(serial, "")).strip_edges()
	var req := {"op": op, "serial": serial}
	if text == "":
		req["all"] = true
	else:
		req["u"] = read_coins(text)   # 0 when it is no amount: the server refuses it
	_typed.erase(serial)
	net.request("wallet_bank", req)


## "1.25" -> 1250000 millionths, read digit by digit (no rounding). 0 for anything that is no amount of coins.
static func read_coins(text: String) -> int:
	var parts := text.replace(",", ".").split(".")
	var whole := parts[0]
	var part: String = parts[1] if parts.size() > 1 else ""
	if parts.size() > 2 or whole.length() > 9 or part.length() > 6 or whole + part == "":
		return 0
	for c: String in whole + part:
		if not c in "0123456789":
			return 0
	return int(whole) * UNIT + int(part.rpad(6, "0"))


## Millionths as text: "3", "0.104166".
static func coins_text(u: int) -> String:
	var part := u % UNIT
	var whole := int(float(u - part) / float(UNIT))
	return str(whole) if part == 0 else ("%d.%06d" % [whole, part]).rstrip("0")


## A coin's frame: the theme's dark panel with the coin's colour as its edge. Also views/stash_window.gd's slots.
static func frame_style(coin: String, margin := 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = UITheme.PANEL
	style.border_color = TINTS.get(coin, UITheme.BORDER)
	style.set_border_width_all(2)
	style.set_content_margin_all(margin)
	return style


func _line(box: VBoxContainer, text: String) -> void:
	var line: Label = hood.ui.text(text, true)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(line)


func _button(text: String, node_name: String, pressed: Callable) -> Control:
	var b: Control = hood.ui.button(text, pressed)
	b.name = node_name
	return b


# ------------------------------------------------------------------ for parts/selftest_wallets.gd

## Shows a state of the tester's own until test_end(): the server's states are ignored meanwhile, nothing is sent.
func test_state(state: Dictionary) -> void:
	_test = true
	_state = state
	if _is_open():
		_draw()


func test_end() -> void:
	_test = false
	_state = {}
	if net.active:
		net.request("wallet_open", {})


func window_box() -> VBoxContainer:
	return _box
