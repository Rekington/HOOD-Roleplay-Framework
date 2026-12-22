extends VBoxContainer
## HOOD 2000: Server Manager: what this computer does for the others on its network: the folders of a File Server, a Print
## Server, the copies of a Backup Server, and the log of it all. Only its owner has it. The server keeps everything and says
## whether a service answers (hood_rp_server modules/pc_servers.gd). MIT License, Copyright (c) 2026 Rekington.
## Docs: docs/computer_servers.md.

const DOES := {
	"file": "Folders that every computer on this network can open: FileFinder, Network, or Shared Folder. You say who reads and who writes.",
	"print": "The Desk Printers this computer reaches print for every computer that reaches it, without a cable too. Jobs wait here, and the log says who printed.",
	"backup": "Keeps the last 3 copies of the Shared Folders and File Server folders of your other computers.",
	"logon": "One list of users for every computer here that joins it: in Users, at each computer. When it does not answer, whoever was there lately may still log on for one real hour.",
	"page": "A web page of your own in the city. Write it in HOOD Browser: City Pages, Your own page. It is there while this computer runs and is online.",
	"board": "A message board for the city. Give it an address in HOOD Browser: City Pages, Your own page. You may take off what others write.",
}
const SERVICES := [["all", "Everything"], ["files", "Files"], ["print", "Printing"], ["logon", "Log on"], ["web", "Web pages"]]
const DO := [["1", "Allow"], ["0", "Block"]]
const LOGS := [["", "Everything"], ["files", "Files"], ["logon", "Log on"], ["block", "Blocked"], ["police", "Police"]]
const MAY := [["0", "Nothing"], ["1", "Read"], ["2", "Read and write"]]
const TIMES := [["0", "By hand"], ["1", "Every hour"], ["6", "Every 6 hours"], ["24", "Every day"]]
const DOING := {"srv_install": "Installing", "srv_start": "Starting", "srv_stop": "Stopping", "srv_backup_now": "Copying", "srv_restore": "Restoring"}
const TOOLS := [["services", "Install"], ["services", "Start"], ["services", "Stop"], ["services", "Remove"],
	["folders", "New"], ["folders", "Change"], ["folders", "Delete"],
	["backup", "Set Up"], ["backup", "Back Up Now"], ["backup", "Restore"], ["backup", "Restore All"], ["backup", "Copy Here"],
	["users", "Add", "UserAdd"], ["users", "Password", "UserPass"], ["users", "Rights", "UserRights"], ["users", "Remove", "UserDel"],
	["fire", "Add", "RuleAdd"], ["fire", "Change", "RuleChange"], ["fire", "Delete", "RuleDel"], ["fire", "Up", "RuleUp"], ["fire", "Down", "RuleDown"], ["fire", "Reset", "RuleReset"]]

var _os
var _got := {}
var _tab := "services"
var _tables := {}              # tab -> its table
var _files                     # the files of the picked copy
var _in: Array = []            # their rows
var _copy := {}                # the picked copy
var _about: Label
var _rest: Button              # the firewall: what no rule names
var _filter: Button            # the log: only one kind of line
var _only := ""
var _tab_row: Control
var _work: HBoxContainer
var _doing: Label
var _bar: ProgressBar
var _halt: Button
var _tools := {}
var _end := 0                  # when the work is done, in ticks
var _long := 1.0


func setup(os, _id: String) -> void:
	_os = os
	add_theme_constant_override(&"separation", 6)
	_tab_row = os.tabs([["services", "Services"], ["folders", "Folders"], ["backup", "Backups"], ["users", "Users"], ["fire", "Firewall"], ["log", "Log"]], _tab, func(id: String) -> void:
		_tab = id
		_paint())
	add_child(_tab_row)
	_filter = os.drop(LOGS, "", func(id: String) -> void:
		_only = id
		_show_log(), 170)
	_filter.name = "Filter"
	_filter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(_filter)
	_new_table("services", [{"title": "Service", "wide": 1.2}, {"title": "State", "wide": 1.4}, {"title": "Memory", "wide": 0.6, "right": true}], "Asking")
	_new_table("folders", [{"title": "Folder", "wide": 1.3}, {"title": "Files", "wide": 0.7, "right": true}, {"title": "Users", "wide": 1.0}, {"title": "The gang", "wide": 1.0}], "Install the File Server first")
	_new_table("backup", [{"title": "Computer", "wide": 1.1}, {"title": "Copied", "wide": 1.1}, {"title": "Files", "wide": 0.5, "right": true}], "No copies yet")
	_new_table("users", [{"title": "User", "wide": 1.0}, {"title": "Last here", "wide": 1.2}], "Install the Log On Server first")
	_new_table("fire", [{"title": "Rule", "wide": 0.4, "fixed": true}, {"title": "From", "wide": 0.8, "fixed": true}, {"title": "To", "wide": 0.8, "fixed": true},
		{"title": "What", "wide": 1.0, "fixed": true}, {"title": "", "wide": 0.6}], "No rules")
	_new_table("log", [{"title": "When", "wide": 0.9}, {"title": "Who", "wide": 0.8}, {"title": "What", "wide": 2.0}], "Nothing happened yet")
	_rest = os.check("Let through what no rule names", _set_rest, Vector2(280, 24))
	_rest.name = "Rest"
	add_child(_rest)
	_files = os.table([{"title": "File", "wide": 1.2}, {"title": "Folder", "wide": 1.0}], true, "Pick a copy to see its files")
	_files.name = "Files"
	_files.picked.connect(func(_i: int) -> void: _paint())
	add_child(_files)
	_about = os.label("", 15, os.TEXT)
	_about.name = "About"
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size = Vector2(200, os.fs(15) * 4.2)
	add_child(_about)
	_work = HBoxContainer.new()
	_work.name = "Work"
	_work.add_theme_constant_override(&"separation", 8)
	_doing = os.label("", 15, os.TEXT)
	_work.add_child(_doing)
	_bar = os.progress(Vector2(200, 20))
	_bar.max_value = 100.0
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_work.add_child(_bar)
	_halt = os.button("Stop", func() -> void: _os.ask_for(_halt, "srv_halt", {}, true), Vector2(90, 30))
	_halt.name = "Halt"
	_work.add_child(_halt)
	add_child(_work)
	_paint()
	os.ask.call_deferred("srv_view")


func _new_table(id: String, cols: Array, empty: String) -> void:
	var t = _os.table(cols, id != "log", empty)
	t.name = "Table_" + id
	if id == "backup":
		t.picked.connect(_pick_copy)
	else:
		t.picked.connect(func(_i: int) -> void: _paint())
	_tables[id] = t
	add_child(t)


func fill_toolbar(box: HBoxContainer) -> void:
	var work := {"Install": _install, "Start": _ask_role.bind("Start", "srv_start"), "Stop": _ask_role.bind("Stop", "srv_stop"), "Remove": _remove,
		"New": _folder.bind({}), "Change": func() -> void: _folder(_picked()), "Delete": _delete, "Set Up": _set_up,
		"Back Up Now": func() -> void: _ask("BackUpNow", "srv_backup_now", {}), "Restore": _restore.bind("Restore", false, false),
		"Restore All": _restore.bind("RestoreAll", true, false), "Copy Here": _restore.bind("CopyHere", false, true),
		"UserAdd": _user_add, "UserPass": _user_pass, "UserRights": _user_rights, "UserDel": _user_del, "RuleAdd": func() -> void: _rule(-1),
		"RuleChange": func() -> void: _rule(_tables["fire"].selected), "RuleDel": _rule_del, "RuleUp": _rule_move.bind("RuleUp", -1), "RuleDown": _rule_move.bind("RuleDown", 1), "RuleReset": _rule_reset}
	for row: Array in TOOLS:
		var b: Button = _os.tool_button("", row[1], work[row[2] if row.size() > 2 else row[1]])
		b.name = _tool_name(row)
		_tools[b.name] = b
		box.add_child(b)
	_paint()


func refresh(_state: Dictionary) -> void:
	pass


static func _tool_name(row: Array) -> String:
	return String(row[2]) if row.size() > 2 else String(row[1]).replace(" ", "")


func _fire() -> Dictionary:
	return _got["fire"] if _got.get("fire") is Dictionary else {}


## The rules as they are kept: a copy to change and send whole.
func _rules() -> Array:
	return (_fire()["list"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary).duplicate(true) if _fire().get("list") is Array else []


func _list(key: String) -> Array:
	return (_got[key] as Array).filter(func(row: Variant) -> bool: return row is Dictionary) if _got.get(key) is Array else []


func _backup() -> Dictionary:
	return _got["backup"] if _got.get("backup") is Dictionary else {}


func _rows(tab: String) -> Array:
	if tab == "backup":
		return (_backup()["copies"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary) if _backup().get("copies") is Array else []
	if tab == "fire":
		return _rules()
	return _list(tab)


func _picked() -> Dictionary:
	var rows := _rows(_tab)
	var i: int = _tables[_tab].selected
	return rows[i] if i >= 0 and i < rows.size() else {}


func status_text() -> String:
	if _got.is_empty():
		return "Asking"
	return "%d of %d memory in use    %d of %d files on the drive" % [int(_got.get("load", 0)), int(_got.get("most", 0)), int(_got.get("used", 0)), int(_got.get("room", 0))]


func data_seen(d: Dictionary) -> void:
	var kind := str(d.get("kind", ""))
	if kind == "srv_files":
		if str(d.get("from", "")) == str(_copy.get("from", "")) and int(d.get("id", 0)) == int(_copy.get("id", -1)) and d.get("rows") is Array:
			_in = (d["rows"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary)
			_show_files()
		return
	if kind != "srv":
		return
	_got = d
	var job: Variant = d.get("job")
	_end = Time.get_ticks_msec() + int(float(job.get("left", 0.0)) * 1000.0) if job is Dictionary else 0
	if job is Dictionary:
		_long = maxf(float(job.get("long", 1.0)), 0.1)
		_doing.text = String(DOING.get(str(job.get("op", "")), "Working"))
	_tables["services"].set_rows(_list("services").map(func(row: Dictionary) -> Array:
		return [str(row.get("title", "")), _state_of(row), str(int(row.get("load", 0)))]))
	_tables["folders"].set_rows(_list("folders").map(func(row: Dictionary) -> Array:
		return [str(row.get("name", "")), "%d of %d" % [int(row.get("n", 0)), int(_got.get("files_most", 24))], _may(row.get("user")), _may(row.get("crew"))]))
	_tables["backup"].set_rows(_rows("backup").map(func(row: Dictionary) -> Array: return [str(row.get("name", "")), str(row.get("t", "")), str(int(row.get("n", 0)))]))
	_tables["users"].set_rows(_list("users").map(func(row: Dictionary) -> Array:
		return [str(row.get("name", "")), str(row.get("last", "")) if str(row.get("last", "")) != "" else "Never"]))
	var rules := _rules()
	_tables["fire"].set_rows(range(rules.size()).map(func(i: int) -> Array:
		return [str(i + 1), _vlan(rules[i].get("from")), _vlan(rules[i].get("to")), _word_for(SERVICES, str(rules[i].get("service", ""))), "Allow" if bool(rules[i].get("allow", false)) else "Block"]))
	_show_log()
	if not _copy.is_empty():   # the same copy stays picked when a new one came
		var rows := _rows("backup")
		var at := -1
		for i: int in rows.size():
			if str(rows[i].get("from", "")) == str(_copy["from"]) and int(rows[i].get("id", 0)) == int(_copy["id"]):
				at = i
		_tables["backup"].select(at)
		if at < 0:
			_copy = {}
			_in = []
			_show_files()
	_paint()


func _show_log() -> void:
	_tables["log"].set_rows(_list("log").filter(func(row: Dictionary) -> bool: return _only == "" or str(row.get("k", "")) == _only).map(func(row: Dictionary) -> Array:
		return [str(row.get("t", "")), str(row.get("who", "")), str(row.get("text", ""))]))


static func _vlan(v: Variant) -> String:
	return "VLAN %d" % int(v) if (v is int or v is float) and int(v) > 0 else "Any"


static func _word_for(options: Array, id: String) -> String:
	for row: Array in options:
		if String(row[0]) == id:
			return String(row[1])
	return ""


static func _state_of(row: Dictionary) -> String:
	if not bool(row.get("have", false)):
		return "Not installed"
	return "Running" if str(row.get("why", "")) == "" else str(row["why"])


static func _may(level: Variant) -> String:
	return String(MAY[clampi(int(level) if level is int or level is float else 0, 0, 2)][1])


func _paint() -> void:
	_tab_row.get_node(^"Tab_users").visible = _got.has("users") or _list("services").any(func(one: Dictionary) -> bool: return one.get("id") == "logon")
	_tab_row.get_node(^"Tab_fire").visible = _got.has("fire")
	_filter.visible = _tab == "log" and _got.has("fire")
	_rest.visible = _tab == "fire" and str(_fire().get("why", "x")) == ""
	_os.tick(_rest, bool(_fire().get("rest", false)))
	for id: String in _tables:
		_tables[id].visible = id == _tab
	_files.visible = _tab == "backup" and not _copy.is_empty()
	_work.visible = _end > 0
	_about.visible = _tab != "log"
	var row := _picked()
	var busy := _end > 0 or _got.is_empty()
	_about.text = _words(row)
	if _tools.is_empty():
		return
	for pair: Array in TOOLS:
		_tools[_tool_name(pair)].visible = pair[0] == _tab
	_tools["UserAdd"].disabled = not _got.has("users") or _list("users").size() >= int(_got.get("users_most", 12))
	for id: String in ["UserPass", "UserRights", "UserDel"]:
		_tools[id].disabled = row.is_empty()
	var at: int = _tables["fire"].selected
	var rules := _rules().size()
	var locked: bool = str(_fire().get("why", "x")) != ""
	_tools["RuleAdd"].disabled = locked or rules >= int(_fire().get("most", 16))
	_tools["RuleChange"].disabled = locked or row.is_empty()
	_tools["RuleDel"].disabled = locked or row.is_empty()
	_tools["RuleUp"].disabled = locked or row.is_empty() or at < 1
	_tools["RuleDown"].disabled = locked or row.is_empty() or at >= rules - 1
	_tools["RuleReset"].disabled = locked or not bool(_fire().get("own", false))
	var have := bool(row.get("have", false))
	_tools["Install"].disabled = busy or row.is_empty() or have
	_tools["Start"].disabled = busy or not have or bool(row.get("on", false))
	_tools["Stop"].disabled = busy or not have or not bool(row.get("on", false))
	_tools["Remove"].disabled = busy or not have or bool(row.get("on", false))
	var files_on := _list("services").any(func(one: Dictionary) -> bool: return one.get("id") == "file" and bool(one.get("have", false)))
	_tools["New"].disabled = not files_on or _list("folders").size() >= int(_got.get("folders_most", 6))
	_tools["Change"].disabled = row.is_empty()
	_tools["Delete"].disabled = row.is_empty()
	_tools["SetUp"].disabled = _backup().is_empty()
	_tools["BackUpNow"].disabled = busy or _backup().is_empty()
	_tools["Restore"].disabled = busy or _file() == ""
	_tools["RestoreAll"].disabled = busy or _copy.is_empty()
	_tools["CopyHere"].disabled = busy or _file() == ""
	_os.write_status()


func _words(row: Dictionary) -> String:
	match _tab:
		"services":
			return String(DOES.get(str(row.get("id", "")), "Pick a service. It answers while this computer has power and its network works, whether or not somebody sits here."))
		"folders":
			return "Users are the people you added in Users, at any computer on this network. A Guest sees none of this. You may do everything."
		"users":
			if not _got.has("users"):
				return "Install the Log On Server in Services first."
			var in_it: Array = _got["joined"] if _got.get("joined") is Array else []
			return "Joined: %s. A computer joins in its own Users program." % ", ".join(PackedStringArray(in_it.map(func(one: Variant) -> String: return str(one)))) if not in_it.is_empty() \
				else "No computer has joined yet. At each computer: Users, Log on server."
		"fire":
			if str(_fire().get("why", "")) != "":
				return str(_fire()["why"])
			return "%s: the first rule from the top that fits decides. Inside one VLAN no rule counts." % str(_fire().get("name", ""))
	if _backup().is_empty():
		return "Install the Backup Server first."
	var on: Array = (_backup()["pcs"] as Array).filter(func(one: Variant) -> bool: return one is Dictionary and bool(one.get("on", false))) if _backup().get("pcs") is Array else []
	if on.is_empty():
		return "No computer is copied yet. Press Set Up."
	var when := ""
	for pair: Array in TIMES:
		if int(pair[0]) == int(_backup().get("every", 0)):
			when = String(pair[1])
	return "%s: %s. Nothing is copied while nobody of this home is in the city." % [when, ", ".join(PackedStringArray(on.map(func(one: Dictionary) -> String:
		return str(one.get("name", "")) + ("" if bool(one.get("ok", false)) else " (does not answer)"))))]


func _process(_delta: float) -> void:
	if _end > 0:
		_bar.value = clampf(1.0 - (_end - Time.get_ticks_msec()) / (_long * 1000.0), 0.0, 1.0) * 100.0


func _ask(tool: String, op: String, data: Dictionary) -> void:
	_os.ask_for(_tools[tool], op, data, true)


# ------------------------------------------------------------------ Services

func _ask_role(tool: String, op: String) -> void:
	_ask(tool, op, {"role": str(_picked().get("id", ""))})


func _install() -> void:
	_ask_role("Install", "srv_install")


func _remove() -> void:
	var row := _picked()
	_os.dialog(self, {"title": "Remove a service", "kind": "ask", "text": "Remove the %s? What it keeps here is deleted with it." % str(row.get("title", "")),
		"buttons": [["Yes", _ask_role.bind("Remove", "srv_remove")], ["No", Callable()]]})


# ------------------------------------------------------------------ Folders

## `row`: the folder to change, {} for a new one.
func _folder(row: Dictionary) -> void:
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 6)
	var may := {"user": str(int(row.get("user", 2))), "crew": str(int(row.get("crew", 0)))}
	var held: Dictionary = (row["users"] as Dictionary).duplicate() if row.get("users") is Dictionary else {}
	var box := []
	var bad: Label = _os.label("", 15, _os.BAD)
	bad.name = "Bad"
	var send := func() -> void:
		var name_of := (body.find_child("NameField", true, false) as LineEdit).text.strip_edges()
		if name_of.length() < 3 or name_of.length() > 20:
			bad.text = "A name has 3 to 20 letters or digits."
			return
		_os.shut_box(box[0])
		_ask("Change" if not row.is_empty() else "New", "srv_folder", {"id": str(row.get("id", "")), "name": name_of, "user": int(may["user"]), "crew": int(may["crew"]), "users": held})
	var field: LineEdit = _os.field(str(row.get("name", "")), func(_text: String) -> void: send.call(), 190)
	field.name = "NameField"
	field.max_length = 20
	_line(body, "Name:", field)
	for pair: Array in [["user", "Users may:"], ["crew", "The gang may:"]]:
		var key := String(pair[0])
		var pick: Button = _os.drop(MAY, may[key], func(id: String) -> void: may[key] = id, 190)
		pick.name = "May_" + key
		_line(body, pair[1], pick)
	if _got.has("fire"):
		one_user(_os, body, _got["names"] if _got.get("names") is Array else [], held)
	body.add_child(bad)
	box.append(_os.dialog(self, {"title": "New Folder" if row.is_empty() else "Change the folder", "body": body, "wide": 360, "right": true, "stay": true,
		"buttons": [["OK", send], ["Cancel", func() -> void: _os.shut_box(box[0])]]}))


func _line(body: Control, text: String, what: Control) -> void:
	line_in(_os, body, text, what)


static func line_in(os, body: Control, text: String, what: Control) -> void:
	var line := HBoxContainer.new()
	var said: Label = os.label(text, 16, os.TEXT)
	said.custom_minimum_size.x = 120.0 * (1.2 if os.large else 1.0)
	line.add_child(said)
	line.add_child(what)
	body.add_child(line)


## Two lines of a box: one user, and what that one may do here. `held` {name: 0 to 2} is changed as it is picked. Also for shared_files.gd.
static func one_user(os, body: Control, names: Array, held: Dictionary) -> void:
	if names.is_empty():
		return
	var who := [str(names[0])]
	var holder := HBoxContainer.new()
	holder.name = "OneMay"
	var fill := func() -> void:
		for old: Node in holder.get_children():
			holder.remove_child(old)
			old.queue_free()
		var key := String(who[0]).to_lower()
		var pick: Button = os.drop([["", "As all users"]] + MAY, str(int(held[key])) if held.has(key) else "", func(id: String) -> void:
			if id == "":
				held.erase(key)
			else:
				held[key] = int(id), 190)
		pick.name = "MayOne"
		holder.add_child(pick)
	var list: Button = os.drop(names.map(func(one: Variant) -> Array: return [str(one), str(one)]), who[0], func(id: String) -> void:
		who[0] = id
		fill.call(), 190)
	list.name = "One"
	line_in(os, body, "One user:", list)
	line_in(os, body, "may:", holder)
	fill.call()


func _delete() -> void:
	var row := _picked()
	_os.dialog(self, {"title": "Delete", "kind": "ask", "text": "Delete '%s' and the %d files in it for everybody?" % [str(row.get("name", "")), int(row.get("n", 0))],
		"buttons": [["Yes", func() -> void: _ask("Delete", "srv_folder_del", {"id": str(row.get("id", ""))})], ["No", Callable()]]})


# ------------------------------------------------------------------ Users

## The boxes of the Users program (pc_users.gd): the same words, rules and rights.
func _form(heading: String, words: String, fields: Array, rights: Dictionary, send: Callable) -> void:
	_users_page().form(_os, self, heading, words, fields, rights, send)


func _users_page():
	return load((get_script() as Script).resource_path.get_base_dir().path_join("pc_users.gd"))


func _user_add() -> void:
	_form("New User", _users_page().MADE_UP, [["user", "User name", 12, false], ["pass", "Password", 16, true], ["again", "Once more", 16, true], ["hint", "Hint", 60, false]], _users_page().FIRST,
		func(got: Dictionary, rights: Dictionary) -> void: _ask("UserAdd", "srv_user_add", {"user": got["user"], "pass": got["pass"], "hint": got["hint"], "rights": rights}))


func _user_pass() -> void:
	var who := str(_picked().get("name", ""))
	_form("Password of %s" % who, _users_page().MADE_UP, [["pass", "New", 16, true], ["again", "Once more", 16, true], ["hint", "Hint", 60, false]], {},
		func(got: Dictionary, _r: Dictionary) -> void: _ask("UserPass", "srv_user_pass", {"user": who, "pass": got["pass"], "hint": got["hint"]}))


func _user_rights() -> void:
	var who := str(_picked().get("name", ""))
	var now: Dictionary = _picked()["rights"] if _picked().get("rights") is Dictionary else {}
	_form("Rights of %s" % who, "On every computer that joined.", [], _users_page().FIRST.merged(now, true), func(_g: Dictionary, rights: Dictionary) -> void:
		_ask("UserRights", "srv_user_rights", {"user": who, "rights": rights}))


func _user_del() -> void:
	var who := str(_picked().get("name", ""))
	_os.dialog(self, {"title": "Remove User", "kind": "ask", "text": "%s cannot log on at any computer that joined then. Remove?" % who,
		"buttons": [["Yes", func() -> void: _ask("UserDel", "srv_user_del", {"user": who})], ["No", Callable()]]})


# ------------------------------------------------------------------ Firewall

func _send_rules(from: Control, list: Array, rest: bool) -> void:
	_os.ask_for(from, "srv_fire", {"rules": {"list": list, "rest": rest}}, true)


func _set_rest() -> void:
	_send_rules(_rest, _rules(), not bool(_fire().get("rest", false)))


## `at`: the rule to change, -1 for a new one, which goes on top.
func _rule(at: int) -> void:
	var list := _rules()
	var row: Dictionary = list[at] if at >= 0 and at < list.size() else {}
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 6)
	var picked := {"service": str(row.get("service", "files")), "allow": "1" if bool(row.get("allow", true)) else "0"}
	var fields := {}
	var box := []
	var bad: Label = _os.label("", 15, _os.BAD)
	bad.name = "Bad"
	var send := func() -> void:
		var fresh := {"service": picked["service"], "allow": picked["allow"] == "1"}
		for key: String in ["from", "to"]:
			var text: String = (fields[key] as LineEdit).text.strip_edges()
			if text != "" and (not text.is_valid_int() or int(text) < 2 or int(text) > 254):
				bad.text = "A VLAN is a number from 2 to 254."
				return
			fresh[key] = int(text) if text != "" else 0
		if fresh["from"] == fresh["to"] and fresh["from"] != 0:
			bad.text = "A rule is between two VLANs."
			return
		_os.shut_box(box[0])
		if at < 0:
			list.push_front(fresh)
		else:
			list[at] = fresh
		_send_rules(_tools["RuleAdd" if at < 0 else "RuleChange"], list, bool(_fire().get("rest", false)))
	for pair: Array in [["from", "From VLAN:"], ["to", "To VLAN:"]]:
		var now := int(row.get(pair[0], 0))
		var field: LineEdit = _os.field(str(now) if now > 0 else "", func(_text: String) -> void: send.call(), 70)
		field.name = "Vlan_" + String(pair[0])
		field.max_length = 3
		field.placeholder_text = "Any"
		fields[pair[0]] = field
		_line(body, pair[1], field)
	var what: Button = _os.drop(SERVICES, picked["service"], func(id: String) -> void: picked["service"] = id, 170)
	what.name = "Service"
	_line(body, "What:", what)
	var act: Button = _os.drop(DO, picked["allow"], func(id: String) -> void: picked["allow"] = id, 170)
	act.name = "Do"
	_line(body, "Then:", act)
	body.add_child(bad)
	box.append(_os.dialog(self, {"title": "New Rule" if at < 0 else "Rule %d" % (at + 1), "body": body, "wide": 340, "right": true, "stay": true,
		"buttons": [["OK", send], ["Cancel", func() -> void: _os.shut_box(box[0])]]}))


func _rule_del() -> void:
	var list := _rules()
	var at: int = _tables["fire"].selected
	if at >= 0 and at < list.size():
		list.remove_at(at)
		_tables["fire"].select(-1)
		_send_rules(_tools["RuleDel"], list, bool(_fire().get("rest", false)))


func _rule_move(tool: String, by: int) -> void:
	var list := _rules()
	var at: int = _tables["fire"].selected
	if at < 0 or at >= list.size() or at + by < 0 or at + by >= list.size():
		return
	var row: Dictionary = list[at]
	list.remove_at(at)
	list.insert(at + by, row)
	_tables["fire"].select(at + by)
	_send_rules(_tools[tool], list, bool(_fire().get("rest", false)))


func _rule_reset() -> void:
	_os.dialog(self, {"title": "Reset", "kind": "ask", "text": "Put the rules back as they came with the box?",
		"buttons": [["Yes", func() -> void: _ask("RuleReset", "srv_fire_reset", {})], ["No", Callable()]]})


# ------------------------------------------------------------------ Backups

func _pick_copy(i: int) -> void:
	var rows := _rows("backup")
	_copy = rows[i] if i >= 0 and i < rows.size() else {}
	_in = []
	_show_files()
	if not _copy.is_empty():
		_os.ask("srv_files", {"from": str(_copy.get("from", "")), "id": int(_copy.get("id", 0))})


func _show_files() -> void:
	_files.set_rows(_in.map(func(row: Dictionary) -> Array: return [str(row.get("name", "")), str(row.get("folder", ""))]))
	_files.select(-1)
	_paint()


## The key of the picked file, "".
func _file() -> String:
	return str(_in[_files.selected].get("key", "")) if not _copy.is_empty() and _files.selected >= 0 and _files.selected < _in.size() else ""


func _restore(tool: String, all: bool, here: bool) -> void:
	var data := {"from": str(_copy.get("from", "")), "id": int(_copy.get("id", 0)), "file": "" if all else _file(), "here": here}
	if here:
		_ask(tool, "srv_restore", data)
		return
	_os.dialog(self, {"title": "Restore", "kind": "ask", "text": "Put %s back on '%s' as of %s? A newer file of the same name is written over." % [
		"every file" if all else "'%s'" % str(_in[_files.selected].get("name", "")), str(_copy.get("name", "")), str(_copy.get("t", ""))],
		"buttons": [["Yes", func() -> void: _ask(tool, "srv_restore", data)], ["No", Callable()]]})


func _set_up() -> void:
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 4)
	var picked: Array = []
	var pcs: Array = _backup().get("pcs", []) if _backup().get("pcs") is Array else []
	for one: Variant in pcs:
		if not one is Dictionary:
			continue
		var at := str(one.get("at", ""))
		if bool(one.get("on", false)):
			picked.append(at)
		var b: Button = _os.check(str(one.get("name", "")) + ("" if bool(one.get("ok", false)) else " (does not answer)"), Callable(), Vector2(260, 24))
		b.name = "Pc_" + at
		_os.tick(b, picked.has(at))
		b.pressed.connect(func() -> void:
			if picked.has(at):
				picked.erase(at)
			else:
				picked.append(at)
			_os.tick(b, picked.has(at)))
		body.add_child(b)
	if pcs.is_empty():
		var none: Label = _os.label("There is no other computer set up in this home.", 15, _os.TEXT)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.custom_minimum_size.x = 260
		body.add_child(none)
	var every := [str(int(_backup().get("every", 0)))]
	var drop: Button = _os.drop(TIMES, every[0], func(id: String) -> void: every[0] = id, 170)
	drop.name = "Every"
	_line(body, "Copy them:", drop)
	_os.dialog(self, {"title": "Backups", "body": body, "wide": 360, "right": true, "buttons": [["OK", func() -> void:
		_ask("SetUp", "srv_backup_set", {"every": int(every[0]), "from": picked})], ["Cancel", Callable()]]})


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
			return [_os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "View", "items": func() -> Array:
			return [_os.word("refresh", func() -> void: _os.ask("srv_view"))]}]
