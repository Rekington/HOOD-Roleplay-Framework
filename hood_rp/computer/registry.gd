extends RefCounted
## HOOD 2000: what the computer knows as data. The colour schemes, the editions, every program (its manifest), the folders
## of the STARTUP menu, the desktop's own icons and the words every menu uses. No drawing and no state of a sitting here.
## MIT License, Copyright (c) 2026 Rekington. See docs/computer_kit.md and docs/hood_2000_style.md (2.3, 15.1, 15.3).
##
## A new program is one row in PROGRAMS (or a call of add() by a part that brings its own), and a script. Everything that
## opens a program goes through os.open_program(id, args), which reads the row here.

const FULL := "full"       # a tools row of 46
const SLIM := "slim"       # a tools row of 30
const NONE := "none"

## desktop: behind the wallpaper. bar, bar_end, bar_text: title bars, banner, boot. accent, accent_text: STARTUP. focus: the
## pad's outline only. select, select_text: everything that is picked.
const SCHEMES := {
	"blue": {"title": "HOOD Blue", "desktop": Color("3b6a9c"), "bar": Color("12284a"), "bar_end": Color("3f78bd"),
		"bar_text": Color("cfe3ff"), "accent": Color("7aa7dd"), "accent_text": Color("151515"), "focus": Color("1b4480"),
		"select": Color("12284a"), "select_text": Color("ffffff")},
	"purple": {"title": "Hearth Purple", "desktop": Color("251a38"), "bar": Color("2b1747"), "bar_end": Color("7d5bc0"),
		"bar_text": Color("e2d3ff"), "accent": Color("ab8ee0"), "accent_text": Color("151515"), "focus": Color("4c2a86"),
		"select": Color("4c2a86"), "select_text": Color("ffffff")},
	"amber": {"title": "Amber", "desktop": Color("33291a"), "bar": Color("2a1e0c"), "bar_end": Color("a8651c"),
		"bar_text": Color("ffd796"), "accent": Color("e8a33d"), "accent_text": Color("151515"), "focus": Color("7a4a00"),
		"select": Color("7a4a00"), "select_text": Color("ffffff")},
	"teal": {"title": "Teal", "desktop": Color("0f2423"), "bar": Color("0a2e2d"), "bar_end": Color("1f8a80"),
		"bar_text": Color("a5f0e6"), "accent": Color("3fb3a8"), "accent_text": Color("151515"), "focus": Color("0b5750"),
		"select": Color("0b5750"), "select_text": Color("ffffff")},
	"rose": {"title": "Rose", "desktop": Color("4a2a38"), "bar": Color("5a1f38"), "bar_end": Color("b8607f"),
		"bar_text": Color("ffe0ea"), "accent": Color("e59ab3"), "accent_text": Color("151515"), "focus": Color("7a2a4a"),
		"select": Color("7a2a4a"), "select_text": Color("ffffff")},
	"graphite": {"title": "Graphite", "desktop": Color("3c3c3c"), "bar": Color("2e2e2e"), "bar_end": Color("8a8a8a"),
		"bar_text": Color("f0f0f0"), "accent": Color("b8b8b8"), "accent_text": Color("151515"), "focus": Color("3a3a3a"),
		"select": Color("3a3a3a"), "select_text": Color("ffffff")},
	"contrast": {"title": "High Contrast", "desktop": Color("000000"), "bar": Color("000000"), "bar_end": Color("000000"),
		"bar_text": Color("ffff00"), "accent": Color("ffff00"), "accent_text": Color("000000"), "focus": Color("ffffff"),
		"select": Color("ffff00"), "select_text": Color("000000")},
}

const LIVELINE := "Liveline 2000"
const LEDGERLINE := "Ledgerline 2000"
## Machine id (computer_item.gd) -> its edition, first scheme and programs. The ids stay as they were: saves hold them.
## machines_in, bills_in, deals_in: the program a tray sign opens.
const DEVICES := {
	"pressroom": {"os": LIVELINE, "about": "Home edition", "emblem": "liveline", "scheme": "amber", "kind": "home",
		"machines_in": "queue", "programs": ["queue", "rigs", "log"]},
	"nodeos": {"os": LIVELINE, "about": "Home edition", "emblem": "liveline", "scheme": "teal", "kind": "home",
		"machines_in": "rigwatch", "programs": ["overclock", "writer", "rigwatch"]},
	"hearth": {"os": LIVELINE, "about": "Home edition", "emblem": "liveline", "scheme": "purple", "kind": "home",
		"machines_in": "production", "bills_in": "bills", "programs": ["lease", "storage", "production", "bills"]},
	"ledgerline": {"os": LEDGERLINE, "about": "Business edition", "emblem": "ledgerline", "scheme": "blue", "kind": "shop",
		"deals_in": "contracts", "programs": ["stock", "prices", "takings", "staff", "contracts"]},
}

## What a row has when it doesn't say: see style sheet 15.1. who: whom a program of the system is for when a stranger sits
## there: "" whoever has the accessories, "all" a Guest too, "owner" nobody but the owner. when: the part of the state it needs, a|b either.
## hands: gone once parts are fitted by hand in the world (hw.by_hand).
## What a program takes, in MB: [disk while it is installed, memory while a window of it is open]. Those without a row are
## part of the system.
const COST := {"queue": [20, 8], "rigs": [20, 8], "log": [20, 8], "overclock": [30, 8], "writer": [10, 8], "rigwatch": [20, 8],
	"lease": [3, 6], "storage": [3, 6], "production": [3, 6], "bills": [3, 6], "stock": [10, 6], "prices": [10, 6],
	"takings": [10, 6], "staff": [10, 6], "contracts": [10, 6], "netmap": [3, 4], "hoodcmd": [0, 2], "filefinder": [0, 6], "word": [0, 4],
	"calculator": [0, 2], "address_book": [4, 4], "calendar": [4, 4], "document_viewer": [4, 4], "image_viewer": [6, 8],
	"sysinfo": [0, 4], "taskman": [0, 3], "disktools": [0, 4], "control_panel": [0, 4], "hardware": [0, 4], "pc_case": [0, 4], "shared": [0, 4], "servers": [40, 8], "pc_users": [0, 3], "network_wizard": [0, 3], "network_upgrade": [0, 3], "place_links": [0, 3], "crew_board": [3, 4], "crew_shelf": [3, 4],
	"crew_roster": [3, 4], "crew_output": [3, 4], "browser": [0, 8], "online": [0, 4], "mail": [0, 4], "printers": [0, 3], "camera": [0, 6], "wallet": [20, 8], "help": [0, 2], "this": [0, 2]}
const RAM_MB := 64
const DISK_MB := 320
const SYSTEM_RAM := 24
const SYSTEM_DISK := 120
const DEFAULTS := {"title": "Program", "icon": "", "size": Vector2(600, 440), "min": Vector2(320, 220), "fixed": false,
	"instances": 1, "system": false, "licence": "", "right": "", "private": false, "ram_mb": 0, "disk_mb": 0, "path": "",
	"words": "", "needs": [], "online": "never", "when": "", "who": "", "hands": false, "no_shortcut": false, "toolbar": FULL, "status": true, "close": "plain", "script": ""}

## program id -> manifest. path: its folder in the Programs menu (FOLDERS). system: every computer has it and no server
## list switches it off. Today's programs keep the sizes they have.
const PROGRAMS := {
	"queue": {"title": "Print Queue", "size": Vector2(780, 440), "min": Vector2(560, 300), "path": "print_room",
		"words": "printers miners tray output", "script": "press_room.gd"},
	"rigs": {"title": "Rig Setup", "size": Vector2(760, 540), "min": Vector2(680, 400), "path": "print_room",
		"words": "miners coin push down crypto", "script": "press_room.gd"},
	"log": {"title": "Output Log", "size": Vector2(640, 440), "min": Vector2(560, 300), "path": "print_room",
		"words": "history collected cash coins", "script": "press_room.gd"},
	"overclock": {"title": "Overclock", "size": Vector2(680, 500), "min": Vector2(680, 500), "path": "kastel", "private": true,
		"words": "boost miners puzzle codes", "script": "node_os.gd"},
	"writer": {"title": "Wallet Writer", "size": Vector2(700, 440), "min": Vector2(680, 400), "path": "kastel", "private": true,
		"words": "usb wallet load unload coins", "script": "node_os.gd"},
	"rigwatch": {"title": "Rig Watch", "size": Vector2(724, 440), "min": Vector2(560, 300), "path": "kastel", "private": true,
		"words": "miners boost tray output", "script": "node_os.gd"},
	"lease": {"title": "Lease", "size": Vector2(600, 400), "min": Vector2(440, 300), "path": "home_manager",
		"words": "rent renew doors keys access home", "script": "hearth_os.gd"},
	"storage": {"title": "Storage", "size": Vector2(680, 440), "min": Vector2(480, 300), "path": "home_manager",
		"words": "boxes fridge drawers items inside", "script": "hearth_os.gd"},
	"production": {"title": "Production", "size": Vector2(680, 400), "min": Vector2(520, 300), "path": "home_manager",
		"words": "printers miners output trays", "script": "hearth_os.gd"},
	"bills": {"title": "Bills", "size": Vector2(720, 480), "min": Vector2(520, 360), "path": "home_manager",
		"words": "invoices pay fines tickets", "script": "hearth_os.gd"},
	"stock": {"title": "Stock and Orders", "size": Vector2(776, 566), "min": Vector2(760, 540), "path": "shop",
		"words": "goods boxes van delivery open close", "script": "ledgerline_os.gd"},
	"prices": {"title": "Prices", "size": Vector2(776, 566), "min": Vector2(760, 540), "path": "shop",
		"words": "goods sell cost open close", "script": "ledgerline_os.gd"},
	"takings": {"title": "Takings", "size": Vector2(788, 590), "min": Vector2(760, 560), "path": "shop",
		"words": "till money sales graph cash", "script": "ledgerline_os.gd"},
	"staff": {"title": "Staff and Wages", "size": Vector2(776, 572), "min": Vector2(760, 550), "path": "shop",
		"words": "hire fire rights pay job", "script": "ledgerline_os.gd"},
	"contracts": {"title": "Contracts", "size": Vector2(776, 566), "min": Vector2(760, 540), "path": "shop",
		"words": "deals city goods work offer ask", "script": "ledgerline_os.gd"},
	"this": {"title": "My Computer", "icon": "my_computer", "size": Vector2(520, 360), "min": Vector2(400, 260),
		"system": true, "words": "system this computer", "script": "system.gd"},
	"netmap": {"title": "Network Map", "size": Vector2(640, 460), "min": Vector2(480, 340), "path": "settings",
		"when": "net", "no_shortcut": true, "devices": ["pressroom", "nodeos", "hearth", "ledgerline"], "toolbar": SLIM,
		"words": "network map cables hub switch racks address", "script": "netmap_view.gd"},
	"hoodcmd": {"title": "HOODCMD", "size": Vector2(640, 420), "min": Vector2(420, 260), "path": "accessories", "system": true,
		"when": "net", "toolbar": NONE, "status": false, "words": "prompt command cmd ping ipconfig address network", "script": "prompt.gd"},
	"filefinder": {"title": "FileFinder", "size": Vector2(700, 480), "min": Vector2(560, 320), "system": true, "instances": 4,
		"path": "accessories", "words": "files folders documents pictures browse recycle", "script": "filefinder.gd"},
	"word": {"who": "all", "title": "WordInTheHOOD", "size": Vector2(640, 480), "min": Vector2(400, 280), "system": true, "instances": 4,
		"path": "accessories", "toolbar": SLIM, "words": "note write text letter notepad", "script": "word.gd"},
	"calculator": {"who": "all", "title": "Calculator", "size": Vector2(300, 420), "min": Vector2(300, 420), "fixed": true, "system": true,
		"path": "accessories", "toolbar": NONE, "words": "sums numbers money count", "script": "calculator.gd"},
	"document_viewer": {"title": "Document Viewer", "size": Vector2(480, 480), "min": Vector2(360, 280), "system": true, "instances": 4,
		"path": "accessories", "toolbar": SLIM, "words": "papers receipt statement contract letter read", "script": "document_viewer.gd"},
	"image_viewer": {"title": "Image Viewer", "size": Vector2(600, 480), "min": Vector2(440, 340), "system": true,
		"path": "accessories", "toolbar": SLIM, "words": "pictures photo capture screen wallpaper", "script": "image_viewer.gd"},
	"address_book": {"title": "Address Book", "size": Vector2(600, 420), "min": Vector2(480, 320), "system": true,
		"path": "communications", "toolbar": SLIM, "words": "contacts people numbers phone friends", "script": "address_book.gd"},
	"calendar": {"title": "Calendar", "size": Vector2(660, 460), "min": Vector2(620, 420), "system": true,
		"path": "accessories", "toolbar": SLIM, "words": "days dates rent bills reminder", "script": "calendar.gd"},
	"sysinfo": {"title": "System Information", "size": Vector2(660, 440), "min": Vector2(520, 320), "system": true,
		"path": "system_tools", "toolbar": NONE, "words": "hardware memory drivers services", "script": "sys_tools.gd"},
	"taskman": {"title": "Task Manager", "size": Vector2(440, 460), "min": Vector2(400, 380), "system": true,
		"path": "system_tools", "toolbar": SLIM, "words": "processes memory end stuck", "script": "sys_tools.gd"},
	"disktools": {"title": "Disk Tools", "size": Vector2(460, 420), "min": Vector2(440, 400), "system": true,
		"path": "system_tools", "toolbar": SLIM, "words": "drive space clean defragment check storage", "script": "sys_tools.gd"},
	"add_remove": {"who": "owner", "title": "Add or Remove Programs", "size": Vector2(600, 420), "min": Vector2(520, 340), "system": true,
		"icon": "cp_programs", "path": "settings", "toolbar": SLIM, "words": "install downloads licence buy store hood.net more", "script": "add_remove.gd"},
	"control_panel": {"title": "Control Panel", "size": Vector2(560, 420), "min": Vector2(440, 320), "system": true,
		"toolbar": NONE, "words": "settings display sound mouse clock network programs", "script": "control_panel.gd"},
	"hardware": {"title": "Device Manager", "icon": "cp_hardware", "size": Vector2(600, 420), "min": Vector2(560, 380), "system": true,
		"path": "settings", "toolbar": NONE, "words": "hardware memory ram drive disk card monitor processor parts driver upgrade case", "script": "device_manager.gd"},
	"pc_case": {"title": "Inside the Case", "icon": "cp_hardware", "size": Vector2(600, 400), "min": Vector2(560, 380), "system": true, "when": "hw", "who": "owner",
		"hands": true, "no_shortcut": true, "needs": ["hw", "kst", "slot2"], "toolbar": NONE, "words": "memory ram drive disk card upgrade parts fit", "script": "hardware.gd"},
	"shared": {"title": "Shared Folder", "size": Vector2(620, 420), "min": Vector2(480, 300), "system": true, "when": "access", "who": "all",
		"path": "accessories", "toolbar": SLIM, "words": "files drop box others note share", "script": "shared_files.gd"},
	"servers": {"title": "Server Manager", "size": Vector2(640, 440), "min": Vector2(580, 340), "path": "system_tools", "private": true,
		"devices": ["hearth"], "toolbar": SLIM, "words": "file print backup service folder share copy restore network", "script": "servers.gd"},
	"pc_users": {"title": "Users", "size": Vector2(620, 420), "min": Vector2(560, 340), "system": true, "when": "access", "who": "all",
		"path": "system_tools", "toolbar": SLIM, "words": "password log on visitors guest event log accounts", "script": "pc_users.gd"},
	"network_wizard": {"title": "Network Setup Wizard", "size": Vector2(560, 420), "min": Vector2(520, 380), "system": true, "when": "links|net", "who": "owner",
		"path": "settings", "toolbar": NONE, "status": false, "words": "connect gang link join terminal share computers network home hub switch router first", "script": "net_wizard.gd"},
	"network_upgrade": {"title": "Network Upgrade Wizard", "icon": "network_wizard", "size": Vector2(560, 440), "min": Vector2(520, 400), "system": true, "when": "net_up", "who": "owner",
		"path": "settings", "toolbar": NONE, "status": false, "words": "managed switch hub router vlan trunk upgrade cables", "script": "net_upgrade.gd"},
	"place_links": {"title": "Place Links", "icon": "network_wizard", "size": Vector2(620, 440), "min": Vector2(560, 360), "system": true, "when": "vpn", "who": "owner",
		"path": "settings", "toolbar": SLIM, "words": "vpn link tunnel two places network join private remote", "script": "place_links.gd"},
	"browser": {"title": "HOOD Browser", "size": Vector2(720, 500), "min": Vector2(440, 320), "system": true, "when": "line", "who": "all", "instances": 4,
		"needs": ["line", "kst"], "path": "communications", "toolbar": SLIM, "words": "web internet sites pages herald bank market hood.net", "script": "browser.gd"},
	"online": {"title": "HOOD.Net Online", "icon": "browser", "size": Vector2(520, 440), "min": Vector2(460, 400), "system": true, "when": "line", "who": "all",
		"path": "communications", "toolbar": NONE, "words": "sign on dial modem internet connect screen name", "script": "online.gd"},
	"mail": {"title": "Mail", "size": Vector2(720, 500), "min": Vector2(620, 400), "system": true, "when": "mail",
		"needs": ["line", "mail"], "path": "communications", "toolbar": SLIM, "words": "letters post inbox send write email", "script": "mail.gd"},
	"printers": {"title": "Printer Manager", "size": Vector2(560, 380), "min": Vector2(460, 300), "system": true, "when": "print",
		"needs": ["print"], "path": "accessories", "toolbar": SLIM, "words": "paper ink queue jobs print sheets", "script": "printers.gd"},
	"camera": {"title": "Camera Link", "size": Vector2(680, 460), "min": Vector2(580, 340), "system": true, "when": "cam",
		"needs": ["cam"], "path": "accessories", "toolbar": SLIM, "words": "photo pictures copy cable connect", "script": "camera.gd"},
	"wallet": {"title": "Wallet", "size": Vector2(660, 460), "min": Vector2(560, 360), "path": "kastel", "when": "purse", "private": true,
		"needs": ["purse"], "toolbar": SLIM, "words": "coins crypto pay prices carried", "script": "hood_wallet.gd"},
	"crew_board": {"title": "Crew Board", "size": Vector2(620, 440), "min": Vector2(480, 340), "path": "crew", "when": "crew", "private": true,
		"devices": ["pressroom", "nodeos", "hearth"], "toolbar": SLIM, "words": "gang notes message", "script": "crew.gd"},
	"crew_shelf": {"title": "Crew Shelf", "size": Vector2(640, 440), "min": Vector2(480, 300), "path": "crew", "when": "crew", "private": true,
		"devices": ["pressroom", "nodeos", "hearth"], "toolbar": SLIM, "words": "gang files texts", "script": "shared_files.gd"},
	"crew_roster": {"title": "Crew Roster", "size": Vector2(560, 420), "min": Vector2(440, 300), "path": "crew", "when": "crew", "private": true,
		"devices": ["pressroom", "nodeos", "hearth"], "toolbar": SLIM, "words": "gang members ranks terminals", "script": "crew.gd"},
	"crew_output": {"title": "Crew Output", "size": Vector2(580, 360), "min": Vector2(480, 260), "path": "crew", "when": "crew", "private": true,
		"devices": ["pressroom", "nodeos", "hearth"], "toolbar": SLIM, "words": "gang machines printers money", "script": "crew.gd"},
	"help": {"who": "all", "title": "Help", "size": Vector2(560, 420), "min": Vector2(400, 300), "system": true, "toolbar": FULL,
		"words": "how keys", "script": "system.gd"},
}

## folder id -> its row in the Programs menu. in: the folder it lies in, "" for Programs itself. A folder nobody here has a
## program in is not shown. Folders come first, both by name. What lies in "settings" shows in STARTUP, Settings (os_start.gd).
const FOLDERS := {
	"accessories": {"title": "Accessories", "in": ""},
	"communications": {"title": "Communications", "in": "accessories"},
	"settings": {"title": "Settings", "in": "startup"},
	"system_tools": {"title": "System Tools", "in": "settings"},
	"home_manager": {"title": "Home Manager", "in": ""},
	"print_room": {"title": "Print Room", "in": ""},
	"shop": {"title": "Shop", "in": ""},
	"kastel": {"title": "KASTEL", "in": ""},
	"crew": {"title": "Crew", "in": ""},
}

## The five icons every desktop has, in this order. One whose program is not there yet is not shown: no dead icons.
const DESKTOP := [
	{"id": "my_documents", "title": "My Documents", "opens": "filefinder", "args": {"folder": "d"}},
	{"id": "my_computer", "title": "My Computer", "opens": "this"},
	{"id": "network", "title": "Network", "opens": "netmap"},
	{"id": "recycle", "title": "Recycle Bin", "icon": "recycle_empty", "opens": "filefinder", "args": {"folder": "bin"}},
	{"id": "browser", "title": "HOOD Browser", "opens": "browser"},
]

## What STARTUP > Run takes besides a program's own name: short name -> program id.
const RUN := {"calc": "calculator", "cmd": "hoodcmd", "ping": "hoodcmd", "ipconfig": "hoodcmd", "taskmgr": "taskman", "control": "control_panel", "devices": "hardware", "devmgmt": "hardware", "downloads": "add_remove", "cleanmgr": "disktools", "defrag": "disktools", "msinfo": "sysinfo", "notepad": "word",
	"files": "filefinder", "wizard": "network_wizard", "vpn": "place_links", "net": "netmap", "network": "netmap", "system": "this", "users": "pc_users", "web": "browser", "dial": "online"}

## The quick launch buttons. "" opens nothing: Show Desktop.
const QUICK := [["show_desktop", "Show Desktop", ""], ["browser", "HOOD Browser", "browser"], ["mail", "Mail", "mail"],
	["filefinder", "FileFinder", "filefinder"]]

## Every word a menu may use: id -> [text, keys]. A program takes them with os.word(id, do) and never writes its own.
const WORDS := {
	"new": ["New", "Ctrl+N"], "open": ["Open...", "Ctrl+O"], "save": ["Save", "Ctrl+S"], "save_as": ["Save As...", ""],
	"print": ["Print...", "Ctrl+P"], "properties": ["Properties", ""], "close": ["Close", "Ctrl+W"],
	"undo": ["Undo", "Ctrl+Z"], "cut": ["Cut", "Ctrl+X"], "copy": ["Copy", "Ctrl+C"], "paste": ["Paste", "Ctrl+V"],
	"delete": ["Delete", "Del"], "select_all": ["Select All", "Ctrl+A"], "invert": ["Invert Selection", ""],
	"find": ["Find...", "Ctrl+F"], "replace": ["Replace...", "Ctrl+H"], "time_date": ["Time/Date", "F5"],
	"mark_unread": ["Mark Unread", ""],
	"toolbar": ["Toolbar", ""], "status_bar": ["Status Bar", ""], "large_icons": ["Large Icons", ""],
	"small_icons": ["Small Icons", ""], "list": ["List", ""], "details": ["Details", ""], "sort_by": ["Sort By", ""],
	"zoom": ["Zoom", ""], "text_only": ["Text Only", ""], "standard": ["Standard", ""], "scientific": ["Scientific", ""],
	"money": ["Money", ""], "refresh": ["Refresh", "F5"],
	"back": ["Back", "Alt+Left"], "forward": ["Forward", "Alt+Right"], "up": ["Up", "Backspace"], "home": ["Home", ""],
	"add_favourite": ["Add to Favourites...", "Ctrl+D"], "organise": ["Organise Favourites...", ""],
	"word_wrap": ["Word Wrap", ""], "font_size": ["Font Size", ""],
	"link_status": ["Link Status", ""], "wizard": ["Network Setup Wizard", ""],
	"help_topics": ["Help Topics", "F1"], "about": ["About", ""],
	"restore": ["Restore", ""], "move": ["Move", ""], "size": ["Size", ""], "minimise": ["Minimise", ""],
	"maximise": ["Maximise", ""],
	"context_open": ["Open", ""], "explore": ["Explore", ""], "send_to": ["Send To", ""],
	"create_shortcut": ["Create Shortcut", ""], "rename": ["Rename", ""],
	"cascade": ["Cascade Windows", ""], "tile_h": ["Tile Horizontally", ""], "tile_v": ["Tile Vertically", ""],
	"minimise_all": ["Minimise All", ""], "empty_bin": ["Empty Recycle Bin", ""], "line_up": ["Line Up Icons", ""],
	"by_name": ["By Name", ""], "by_type": ["By Type", ""], "auto_arrange": ["Auto Arrange", ""], "at_start": ["Open at Log On", ""],
}
const MENUS := ["File", "Edit", "View", "Go", "Favourites", "Format", "Tools", "Network", "Help"]

var _added := {}      # program id -> row, from add()


## A program that a part brings itself. Its script may lie anywhere: give the full path. False when the id is taken.
func add(id: String, row: Dictionary) -> bool:
	if id == "" or PROGRAMS.has(id) or String(row.get("script", "")) == "":
		return false
	_added[id] = row
	return true


func has(id: String) -> bool:
	return PROGRAMS.has(id) or _added.has(id)


## The whole manifest of a program, with every field of DEFAULTS. {} when there is no such program.
func row(id: String) -> Dictionary:
	if not has(id):
		return {}
	var own: Dictionary = PROGRAMS[id] if PROGRAMS.has(id) else _added[id]
	var out := DEFAULTS.duplicate()
	out.merge(own, true)
	if COST.has(id):
		out["disk_mb"] = COST[id][0]
		out["ram_mb"] = COST[id][1]
	if String(out["icon"]) == "":
		out["icon"] = id
	return out


func ids() -> Array:
	return PROGRAMS.keys() + _added.keys()


## Every program as it was before: id -> row.
func all() -> Dictionary:
	var out := {}
	for id: String in ids():
		out[id] = row(id)
	return out


## The ids of `on` whose title or words hold the text, those of `recent` first. Pure.
func matches(on: Array, text: String, recent: Array) -> Array:
	var want := text.strip_edges().to_lower()
	var out: Array = []
	for id: Variant in recent + on:
		var name_of := String(id)
		if out.has(name_of) or not on.has(name_of) or not has(name_of):
			continue
		var r := row(name_of)
		if want == "" or (String(r["title"]) + " " + String(r["words"])).to_lower().contains(want):
			out.append(name_of)
	return out
