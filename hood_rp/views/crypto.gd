extends Node
## Crypto's way in, kept for callers: the coins are on the phone, in the KASTEL Network app (views/darkweb.gd, Crypto).
## MIT License, Copyright (c) 2026 Rekington. Server: hood_rp_server modules/crypto.gd. Docs: docs/crypto.md.
##
## The coin window that was here (BUY 1, BUY 10, SELL 1, SELL ALL, no quote) had no way to open it since I3. With the
## phone kit (J55) it is gone, so every coin trade shows its quote first.
##
## Hook: Engine.get_meta(&"hood_rp_crypto") is this node; ask_open() takes the phone out on the KASTEL Network app's
## Crypto screen. Downstairs at the Lucky 14 only: up top nothing opens.

const META := &"hood_rp_crypto"

var net: Node


func setup(_hood, net_in: Node) -> void:
	net = net_in
	Engine.set_meta(META, self)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func ask_open() -> void:
	var app: Object = Engine.get_meta(&"hood_rp_darkweb") if Engine.has_meta(&"hood_rp_darkweb") else null
	var phone: Object = UIManager.find_window(&"phone")
	if not net.active or app == null or phone == null or not bool(app.call(&"kastel")):
		return
	if not bool(phone.get(&"is_open")):
		UIManager.open(&"phone")
	app.call(&"open_screen", phone, "crypto")
