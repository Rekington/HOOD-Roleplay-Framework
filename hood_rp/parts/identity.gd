extends Node
## Client side of the account key (cycle 3). The server holds our join until we prove we hold this account's key;
## see hood_rp_server/modules/identity.gd for the whole handshake and the message shapes.
##
## Keys live in user://hood_mods/hood_rp/keys/<server id>.json as {"server_id", "keys": {account: {private_key,
## created}}}: one RSA key pair per account and server, made on this PC the first time a server asks. Only the
## signature over the server's random nonce and the public key are sent; the private key never leaves this PC.
## Accounts are keyed separately so two game windows on one PC (--account-id=test:player2) each keep their own.
##
## These messages arrive while the game still waits for its character, before net.active is true, so the answer is
## sent with net.send_now (net.request only works once RP is active).

const MOD := "hood_rp"
const SERVER_MOD := "hood_rp_server"
const KEY_DIR := "user://hood_mods/hood_rp/keys"
const SIGN_PREFIX := "hood_rp_key|1|"   # must match hood_rp_server/modules/identity.gd
const RSA_BITS := 2048

var hood
var net
var _crypto := Crypto.new()
var _id_check := RegEx.new()
var _nonce_check := RegEx.new()
var _answered := ""      # the nonce we already answered (the server resends until our answer lands)
var _refusal := ""       # the server's reason, shown again once we are back in the menu


func setup(hood_in, net_in) -> void:
	hood = hood_in
	net = net_in
	_id_check.compile("^[A-Za-z0-9_-]{1,64}$")   # the server id becomes a file name: nothing else gets through
	_nonce_check.compile("^[0-9a-f]{16,64}$")
	net.on("key_challenge", _on_challenge)
	net.on("key_issued", _on_issued)
	net.on("key_refused", _on_refused)
	multiplayer.server_disconnected.connect(_on_disconnected)


func _on_challenge(data: Variant) -> void:
	if not data is Dictionary:
		return
	var server_id := String(data.get("server_id", ""))
	var account := String(data.get("account", ""))
	var nonce := String(data.get("nonce", ""))
	if _id_check.search(server_id) == null or account == "" or account.length() > 64 \
			or _nonce_check.search(nonce) == null:
		hood.log_info("key check: the server sent a challenge this client can't use", MOD)
		return
	Engine.set_meta(&"hood_rp_account", [server_id, account])   # computer/os_store.gd keeps the desktop per server and account
	if nonce == _answered:
		return
	_refusal = ""
	var key := _load_key(server_id, account)
	if key == null:
		var t0 := Time.get_ticks_msec()
		key = _crypto.generate_rsa(RSA_BITS)
		var entry := {"private_key": key.save_to_string(false), "created": int(Time.get_unix_time_from_system())}
		if not _save_key(server_id, account, entry):
			# an answer now would tie the account to a key this PC can't keep: better to be refused this time
			hood.ui.toast("HOOD RP couldn't save your account key, so you can't join this server. Check that the game can write to its user folder.", 2, 10.0)
			return
		hood.log_info("key check: made a new key for %s on this server in %d ms" % [account, Time.get_ticks_msec() - t0], MOD)
		if bool(data.get("known", false)):
			hood.log_info("key check: this server already has a different key for %s: it will refuse this one until an admin resets it" % account, MOD)
	var digest := _sha256(SIGN_PREFIX + server_id + "|" + account + "|" + nonce)
	var signature := _crypto.sign(HashingContext.HASH_SHA256, digest, key)
	if net.send_now("key_answer", {"nonce": nonce, "public_key": key.save_to_string(true),
			"signature": signature.hex_encode()}):
		_answered = nonce
		hood.log_info("key check: answered for %s" % account, MOD)


func _on_issued(data: Variant) -> void:
	if data is Dictionary:
		hood.log_info("key check: this server registered your key for %s" % String(data.get("account", "?")), MOD)


func _on_refused(data: Variant) -> void:
	_refusal = String((data as Dictionary).get("reason", "")) if data is Dictionary else ""
	if _refusal == "":
		_refusal = "The server refused your account key."
	hood.log_info("key check: refused: %s" % _refusal, MOD)
	hood.ui.toast(_refusal, 2, 10.0)


## The kick takes us back to the menu, which can hide the first toast: say it once more there.
func _on_disconnected() -> void:
	_answered = ""
	if Engine.has_meta(&"hood_rp_account"):
		Engine.remove_meta(&"hood_rp_account")
	if _refusal == "":
		return
	var text := _refusal
	_refusal = ""
	get_tree().create_timer(2.0, true).timeout.connect(func() -> void: hood.ui.toast(text, 2, 10.0))


# ------------------------------------------------------------------ key file

func _path(server_id: String) -> String:
	return KEY_DIR.path_join(server_id + ".json")


func _load_key(server_id: String, account: String) -> CryptoKey:
	var entry = _read(server_id).get(account)
	if not entry is Dictionary:
		return null
	var key := CryptoKey.new()
	if key.load_from_string(String((entry as Dictionary).get("private_key", "")), false) != OK:
		hood.log_info("key check: the stored key for %s can't be read" % account, MOD)
		return null
	return key


## {account: entry} from the server's key file. A damaged file is moved aside (never overwritten) and reads as empty.
func _read(server_id: String) -> Dictionary:
	var path := _path(server_id)
	if not FileAccess.file_exists(path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary and (data as Dictionary).get("keys") is Dictionary:
		return data["keys"]
	var aside := "%s.damaged-%d" % [path, int(Time.get_unix_time_from_system())]
	DirAccess.rename_absolute(path, aside)
	hood.log_info("key check: the key file for this server was damaged and was moved to %s" % aside.get_file(), MOD)
	return {}


## Adds one account's key to the file (read fresh, so another game window's keys are kept). Temp file, then rename.
func _save_key(server_id: String, account: String, entry: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(KEY_DIR)
	var keys := _read(server_id)
	keys[account] = entry
	var path := _path(server_id)
	var text := JSON.stringify({"server_id": server_id, "keys": keys}, "\t")
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.flush()
	var write_error := f.get_error()
	f.close()
	if write_error != OK:
		return false
	return DirAccess.rename_absolute(path + ".tmp", path) == OK and _read(server_id).has(account)


func _sha256(text: String) -> PackedByteArray:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	return ctx.finish()
