extends RefCounted
## What the Coming soon app shows (views/phone_layout.gd). By Rekington. All rights reserved (private test build, see LICENSE). One entry per feature, in order of
## state. Each says what works in the game today, what is being tested right now, and what is left. Keep it true:
## update it with every dev cycle note (docs/devcycle) and test run. Lines are player facing and semantic only.
##
## Sources (full overhaul for v0.2.106, 2026-12-11): the switches in hood_rp_server/main.gd FEATURES, the module
## headers in hood_rp_server/modules/, the client views, the dev cycle notes up to 2026-12-11-2, the hand check plan
## docs/TESTING_handchecks.md and the to do list (LEFTOVERS.md: "Next build" B1 for what is designed but not built).
## Small steps for a live feature (titles on the ID card, sharing a lease with your gang, V.I.P cars, giving items,
## crafting, more heists) are "STILL TO DO" lines on that feature instead of entries of their own. No dashes in any
## line. The Discord bot mirrors this list into #coming-soon (discord_bot/hood_bot/modules/maintenance/comingsoon.py
## parses ENTRIES in Python): keep it plain literals, and only the glyphs that parser knows (its GLYPHS).
##
## state, the chip on the list (text and colour in phone_layout.gd STATES):
##   "complete"       green        shipped and confirmed in real play (the hand checks for it done).
##   "playable"       light green  shipped, live on the server and passing the automated tester; hand checks not all
##                                 done. When unsure between complete and playable, use playable.
##   "testing"        yellow       shipped, waiting on its hand checks (docs/TESTING_handchecks.md), or with no
##                                 automated check for its main path. Most of v0.2.105 and v0.2.106 is here.
##   "in_development" red          partly built, not on the server yet.
##   "later"          grey         designed, not built.
## works / testing / todo: the three lists on a feature's page (WORKS IN GAME, BEING TESTED, STILL TO DO).
## A "testing" entry keeps its lines under testing until its hand checks are done, then they move to works.
## glyph: the phone's own icon names (HubTile.paint_glyph).
## Police phones (asked 2026-12-11: a police phone shows nothing illegal, on duty or off) get `for_police(ENTRIES)`:
## an entry with "police": false is left out whole, every other entry loses the lines that name something illegal
## (POLICE_SKIP_WORDS), and "police_line" / "police_title" replace the entry's own line / title when that names
## something illegal.
## Every illegal entry carries "police": false; check a new legal entry's lines against POLICE_SKIP_WORDS.
const ENTRIES := [
	# Playable: shipped before v0.2.105, covered by the automated tester
	{
		"glyph": &"card", "title": "Your character and ID card", "line": "One character, F7 to show it", "state": "playable",
		"works": [
			"Your first join asks you to make one character: name, birth date, nationality, height and looks.",
			"You describe your look with a word bank, no typing.",
			"Until you meet, people see your description, not your name.",
			"F7 opens your card. SHOW holds it out to the nearest player, who then knows your name.",
			"Hold Z on a player, INTERACT: introduce yourself, show your card, give your number.",
			"Introductions stick, even after a restart. Only an admin can change your character.",
		],
		"testing": [],
		"todo": [
			"Later: titles from your achievements, shown on your card.",
			"Later: your licences on your card, to SHOW when asked.",
			"Later: give an item from hand to hand on the Z radial.",
		],
	},
	{
		"glyph": &"workbench", "title": "The HOOD RP menu and your keys", "line": "F5 for you, your keys, a guide and reports", "state": "playable",
		"works": [
			"F5 opens the HOOD RP menu: ME, CONTROLS, GUIDE and REPORT.",
			"ME shows how strangers see you, your description and your card.",
			"CONTROLS lists every HOOD RP key. CHANGE waits for your next key or mouse button; Esc cancels.",
			"Push to talk, radio and aim can be held or toggled. KEY GUIDE shows every key on one page.",
			"Keys that clash with the game show up red. RESET ALL puts every key back how it came.",
			"REPORT sends a line to the staff. F8 opens the menu right there.",
		],
		"testing": [
			"The GUIDE, brought up to date with the gun shops and the licences.",
		],
		"todo": [],
	},
	{
		"glyph": &"phone", "title": "Phone calls", "line": "Call another player's number", "state": "playable",
		"works": [
			"Call from a Texts conversation, the dial pad, or a player's file in Contacts.",
			"The phone rings with the game's own call screen; answer or hang up.",
			"Hold your voice key to talk; people next to you hear your side.",
			"Busy, declined, no answer and out of service each sound like it. Missed calls land in Texts.",
			"A call ends if the phone is dropped, robbed, seized or snapped.",
		],
		"testing": [
			"Real voices on a call between two players' PCs.",
		],
		"todo": [],
	},
	{
		"glyph": &"contact", "title": "Proximity voice", "line": "Hear the people near you", "state": "playable",
		"works": [
			"Hold V to talk: only the people near you hear you.",
			"Voices come from the speaker and fade with distance.",
			"A talking light, a mic meter and a mic test you can run alone.",
			"A speaker icon over people you can see talking.",
			"Downed and dead players stay quiet. Staff can mute someone who won't stop.",
		],
		"testing": [
			"Real voices between two players' PCs.",
		],
		"todo": [],
	},
	{
		"glyph": &"vest", "title": "Police and EMS radio", "line": "Channels for those on duty", "state": "playable",
		"works": [
			"Police and EMS on duty get a radio; a new one makes the old one go dead.",
			"F2 opens the radio: hear or mute each channel, pick one to talk on, set your volume.",
			"Hold Caps Lock to talk on the radio. One talker per channel.",
			"Who is talking shows top right, with the channel and a callsign.",
			"Down, cuffed or hands up: you still hear, but can't talk.",
			"Off duty, the radio goes back.",
		],
		"testing": [
			"Real voices over the radio between two players' PCs.",
		],
		"todo": [],
	},
	{
		"glyph": &"cash", "title": "The Economy app and pocket cash", "line": "Banking, Vault, Market, Invoices", "state": "playable",
		"works": [
			"Real pocket cash pays for leases, tickets, fares, licences and more.",
			"Banking: deposit and withdraw at the bank or a working ATM.",
			"Invoices: tickets, warrants, the pound and a lease near its end, paid from the cash on you.",
			"LAST MOVES, under Invoices, lists your recent vault cash moves.",
		],
		"testing": [
			"Economy grouped into sections, each with a line of context.",
		],
		"todo": [
			"Later: business management over the phone, in its own section.",
		],
	},
	{
		"glyph": &"bank", "title": "The bank and your vault", "line": "Talk to the clerk at the bank counter", "state": "playable",
		"works": [
			"Talk to the clerk at the bank counter (F) to open your vault, with real inventory slots.",
			"The phone's Economy app lists what is in your vault, from anywhere (read only).",
			"The bank refuses guns, ammo, drugs, contraband and unpaid goods.",
			"Bags keep their contents. Evicted things and lost cases end up here.",
			"Pay that doesn't fit in your pockets lands in your vault.",
		],
		"testing": [
			"The clerk now stands at the front end of the counter, where you can reach him.",
		],
		"todo": [],
	},
	{
		"glyph": &"jobs", "title": "Jobs and levels", "line": "Five legal jobs, three levels each", "state": "playable",
		"works": [
			"Courier, Maintenance, Trash Collector, Locksmith and Cabbie, three tiers each, in the Jobs app.",
			"Tap a job for its details, your level and your XP.",
			"Work gives XP; each level opens the next tier and better pay.",
			"Each tier needs its licence; your first one is free.",
			"No NPC dispatchers: collect the keys at the job's depot and bring the vehicle back to get paid.",
			"From level 2, Cabbies and Couriers may use their own vehicle. Only workers buy work vehicles.",
		],
		"testing": [
			"The Taxi job's page now holds taxi duty, ride share, the depot cab and your price level.",
		],
		"todo": [
			"Later: V.I.P cars for level 3 Cabbies.",
		],
	},
	{
		"glyph": &"wrench", "title": "Maintenance and the power grid", "line": "Crafting, and the city's lights", "state": "playable",
		"works": [
			"Maintenance is the city's crafter: buy junk, break it down at the Recycler, build from the parts.",
			"Junk comes from the pawn shop, the furniture shop and other players on the Market app.",
			"The Recycler is free for you; glass panes come only from it.",
			"A street lamp knocked over by a car stays down for everyone until it is fixed.",
			"Go on duty in the Jobs app with the Maintenance Trainee licence.",
			"On duty, every broken power line gets a marker on your HUD and map until it is fixed.",
			"Walk up to the pole on foot and press interact to fix it; you get paid by level and earn XP.",
			"Knocking down lamps in a row gets the police called.",
			"With you on duty nearby, anyone can use the Recycler machine for a fee to you.",
		],
		"testing": [],
		"todo": [],
	},
	{
		"glyph": &"jobs", "title": "Trash Collector and dumpsters", "line": "Clock on, clear the streets", "state": "playable",
		"works": [
			"Clock on and off in the Jobs app with Trash Collector level 1 and its licence.",
			"Every bag you drop in the Trash Facility chute pays at once, and bags add XP.",
			"A higher level sees more inside a dumpster.",
			"Litter comes back slowly, out of sight, while collectors work.",
			"Police or EMS on duty can't clock on. Standing around without a bag ends the shift.",
		],
		"testing": [
			"A dumpster opens only for a Trash Collector with the licence, on shift.",
		],
		"todo": [],
	},
	{
		"glyph": &"key", "title": "Cargo cases", "line": "Cases you carry and lock", "state": "playable",
		"works": [
			"Three cases to buy in the phone's Jobs app: Duffel bag, Cargo box and Strongbox.",
			"E picks a case up, G drops it; it fits a trunk or a van.",
			"O opens it. Only you and the people you trust can.",
			"Anyone can carry it off, and a lockpick can force it. Witnesses tell the police.",
			"Report a case stolen; a lost case's contents go to your vault.",
		],
		"testing": [],
		"todo": [],
	},
	{
		"glyph": &"car", "title": "Car keys and plates", "line": "Keys to your car, a plate the police can check", "state": "playable",
		"works": [
			"Every car you own gets a plate; look at the car to read it.",
			"You always hold a key: press L at your car to lock or unlock it.",
			"Give spare keys to players next to you, and take them back.",
			"Driving without a key flags the car as possibly stolen and tells the owner.",
			"Report a car stolen or found; change the locks at a car dealer.",
			"Police on duty look up a plate: owner, stolen or not, where it is, open tickets.",
		],
		"testing": [
			"Cars parked along the streets and the city's traffic carry plates too, so police can check them for theft.",
		],
		"todo": [],
	},
	{
		"glyph": &"person", "title": "Hands up, surrender and grabbing", "line": "H to give up, Z to take hold", "state": "playable",
		"works": [
			"Tap H for hands up: you can only walk.",
			"Hold H to surrender and stay where you are.",
			"Hold Z on someone who gave up, INTERACT: grab them and walk them, use them as a shield, or put them in a car.",
			"Let go and they are free again; you can't grab someone from too far away.",
		],
		"testing": [],
		"todo": [],
	},
	{
		"glyph": &"contact", "title": "The Kastel network", "line": "The people behind every phone line", "state": "playable",
		"police": false,
		"works": [
			"The Kastel contacts and their street crews have left the city.",
			"Their trade lives on in the Dark web's Black Market.",
			"Kastel stays as the network: they run every phone line and check if you're a cop.",
			"Your first phone gets a welcome text from the network.",
		],
		"testing": [
			"KASTEL Detection Firmware is a real call: it rings, picks up and tells you how busy the city is.",
			"Downstairs at the Lucky 14, the network is the one line that still reaches you.",
		],
		"todo": [],
	},
	{
		"glyph": &"wrench", "title": "The staff panel", "line": "F9 for staff, with staff roles", "state": "playable",
		"works": [
			"Staff roles: moderator, admin and owner, each allowed different actions.",
			"F9 opens the staff panel: players, reports and server announcements.",
			"Warn, kick, go to, bring, heal and revive, always with a reason.",
			"Your report lands on the reports page, where staff mark it handled.",
			"Admins can give or take any licence, so every job and every licence can be tried.",
			"Everyone else is told they have no admin access.",
		],
		"testing": [],
		"todo": [
			"Later: freeze, bans, cash and items from the panel.",
		],
	},
	{
		"glyph": &"rank", "title": "Services and achievements", "line": "Help from the city, careers and your record", "state": "playable",
		"works": [
			"The Services app: a panic button and Report a problem reach police on duty with your position.",
			"Police take a call, others join it, and the lead closes the case with a reason.",
			"Careers lives in Services too.",
			"Your character's record: playtime, money, rent, jobs, distance and more.",
			"30 achievements, each with its progress and the date you earned it.",
			"Everything belongs to the character, not your account.",
		],
		"testing": [
			"Ask for a lift here: a taxi driver on duty takes the call.",
		],
		"todo": [
			"Later: who is on duty for each service, with a CALL button.",
			"Later: a mechanic to call, and a taxi stand where drivers wait.",
		],
	},
	# Testing: shipped, waiting on hand checks (most of v0.2.105 and v0.2.106), or no automated check yet
	{
		"glyph": &"phone", "title": "Phone and its 9 apps", "line": "Nine apps, grouped for RP", "state": "testing",
		"works": [
			"Back goes back to the app you came from.",
		],
		"testing": [
			"Nine icons in three rows of three, the same layout on every phone.",
			"Jobs, Economy, Services, Contacts, Map, Vehicles, Dark web, Leases and Coming soon.",
			"Apps are grouped into sections, each with a line of context.",
			"The Taxi app is gone: driving lives on the Taxi job in Jobs, asking for a lift in Services.",
			"Texts and Police live in Contacts, Careers in Services.",
		],
		"todo": [],
	},
	{
		"glyph": &"phone", "title": "The police phone", "line": "A clean phone for the force", "state": "testing",
		"works": [],
		"testing": [
			"Everyone in the force carries a police phone, on duty or off.",
			"The Police app takes its own slot on the home screen, so the phone keeps nine icons.",
			"On duty: the police look, and every app that isn't work stays visible but locked until you go off duty.",
			"Off duty: it works like a normal phone.",
			"Nothing from the other side of the city shows on it, Coming soon included.",
		],
		"todo": [],
	},
	{
		"glyph": &"phone", "title": "Phones and numbers", "line": "A real phone, a real number", "state": "testing",
		"works": [],
		"testing": [
			"Your phone is an item with its own number: no phone in your pockets, no apps. Your first one is free.",
			"A phone taken off someone opens as theirs: texts, contacts and recent calls.",
			"Buy a new phone at the bank or a hardware store: new number, the old phone dies.",
			"Snap your phone to put its number out of service; a hit stops you.",
			"Snapped and replaced phones become fried phones that still show the old number.",
		],
		"todo": [],
	},
	{
		"glyph": &"contact", "title": "Texts", "line": "Message players by number", "state": "testing",
		"works": [],
		"testing": [
			"Text by number or saved contact; messages wait if they're offline.",
			"Texts live on the phone: whoever holds it reads them.",
			"Save, rename and block numbers; new texts ring the phone.",
			"Give your number with Z; they choose whether to save it.",
		],
		"todo": [],
	},
	{
		"glyph": &"key", "title": "Leases and your own place", "line": "Rent flats and garages a day at a time", "state": "testing",
		"works": [],
		"testing": [
			"The Leases app: pick a flat or garage and pay with pocket cash, one game day at a time.",
			"Renew to stack days; up to two places at once.",
			"A new lease comes locked. L at the door or the Leases app locks and unlocks it.",
			"Only you build inside and open the storage.",
			"Your phone warns you before a lease ends. Look at a door to see who leases it.",
			"When a lease ends, everything inside goes to your vault in bags.",
			"The Crib is leased like any other garage; new characters start at the city entry.",
			"Free flats, garages and buildings have their own map pins, and so do job depots and the public parking.",
		],
		"todo": [
			"Later: share a leased place with your gang.",
		],
	},
	{
		"glyph": &"car", "title": "Cars and impounds", "line": "Stored on logout, tickets, impounds", "state": "testing",
		"works": [],
		"testing": [
			"Your car is stored when you log off and comes back when you join.",
			"Stored cars come out at the public parking on Deck Street.",
			"The Vehicles app shows each car, its plate, where it is and its upgrades.",
			"Police ticket parked cars; ignore the ticket and the car can be impounded.",
			"Pay the release fee from the car's screen or Invoices to get it back.",
		],
		"todo": [],
	},
	{
		"glyph": &"car", "title": "Public parking", "line": "A marker, a car park and an attendant", "state": "testing",
		"works": [],
		"testing": [
			"The public parking on Deck Street has its own map and compass marker.",
			"On its bottom floor an attendant (F) lists your stored cars.",
			"Pick one and it comes out in a free spot, ground floor first, the roof last.",
			"A car you leave behind when you log off stays out 5 minutes, longer while someone uses it.",
			"The Vehicles screen in Leases still brings a stored car out by your garage.",
		],
		"todo": [],
	},
	{
		"glyph": &"shop", "title": "Markets", "line": "The Market and the Black Market", "state": "testing",
		"police_line": "Buy and sell legal goods",
		"works": [],
		"testing": [
			"List legal goods you carry on the Market, drugs and guns on the Black Market.",
			"Buyers get your number and you trade face to face; Black Market sellers stay anonymous.",
			"NPC buyers call about your listings and give you a drop off job.",
			"For Sale By Locals: rare goods on one board shared by the whole server.",
			"Police can't use the Black Market.",
		],
		"todo": [],
	},
	{
		"glyph": &"workbench", "title": "Lockpicks and the Recycler", "line": "Tools of the trade", "state": "testing",
		"works": [],
		"testing": [
			"Locksmiths pick street doors, then harder doors, then locked homes, which can trip an alarm.",
			"The Recycler machine breaks down Maintenance workers' junk and takes Trash Collectors' street bags.",
		],
		"todo": [],
	},
	{
		"glyph": &"truck", "title": "Hiring a courier", "line": "A player moves your cases", "state": "testing",
		"works": [],
		"testing": [
			"Set a marker, hold Z on a Courier, INTERACT, HIRE TO MOVE with a price.",
			"The price is held until they deliver; it comes back if they don't.",
			"The courier carries your cases but can't open them.",
			"Done at your marker: the courier gets paid plus XP.",
		],
		"todo": [],
	},
	{
		"glyph": &"workbench", "title": "Careers and job licences", "line": "Licences, records and revokes", "state": "testing",
		"works": [],
		"testing": [
			"Buy a licence for each job tier in Careers; your first one is free.",
			"Your second job's licences cost twice the list price, your third three times, never more than that job's top licence.",
			"Careers shows which job it is for you and the multiplier.",
			"Your record keeps tickets, warrants, arrests and felonies, tied to your ID card.",
			"An arrest while caught at a crime counts as a felony until it's cleared.",
			"Police search records by name or card number, nearby people first, and see the guns registered to a person.",
			"Sergeants and above can revoke a locksmith's licences on grounds: a week the first time, for good the second.",
		],
		"todo": [
			"Later: crafting tied to your job levels.",
		],
	},
	{
		"glyph": &"card", "title": "Weapon licences", "line": "Pistol, Shotgun and Rifle, for a clean record", "state": "testing",
		"works": [],
		"testing": [
			"Three legal levels in Careers: Pistol, Shotgun and Rifle, each after the one before.",
			"Only for a clean record: no ticket, warrant, arrest or felony, ever.",
			"An arrest or a felony takes the whole legal line, for good.",
			"Joining a gang does the same.",
			"Level 2 adds a vest, level 3 a medium vest.",
			"Gun stores check your licence before they sell.",
			"Officers get their gear from the police armoury and need no licence.",
		],
		"todo": [],
	},
	{
		"glyph": &"shop", "title": "The legal gun shop", "line": "Licensed guns with a serial", "state": "testing",
		"works": [],
		"testing": [
			"A licensed gun dealer now works the old market building on the street.",
			"Every gun sold there, and at the Narrows Guns counter, carries a serial registered to the buyer.",
			"The serial stays on the gun whoever holds it later, so a gun can be traced to its buyer.",
			"Police see the guns registered to a person on their record.",
			"No masks, grenades, trap bombs or drills on the legal side.",
		],
		"todo": [
			"Later: serials on guns from the gun shop shelves too.",
		],
	},
	{
		"glyph": &"shop", "title": "The black market downstairs", "line": "Lenny and the dealer, in the old market", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Lenny, the black market dealer, their guards and buyers work from the old market downstairs, by an ATM.",
			"Dark web contracts start with Lenny there.",
			"Guns from the illegal side carry no serial, and cost more for it.",
			"Masks come only from the illegal side.",
		],
		"todo": [
			"Still to decide: which illegal buys move to the Lucky 14 and its network.",
		],
	},
	{
		"glyph": &"card", "title": "Illegal licences", "line": "Explosives, Terror and Safecracking", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Three illegal levels from the Dark web: Explosives, Terror and Safecracking, each after the one before.",
			"Explosives for grenades, Terror for trap bombs, Safecracking for the heist drill.",
			"You never need the legal licences first, and arrests, felonies or gangs never take these away.",
			"Police can't buy them and never see them on a record.",
		],
		"todo": [],
	},
	{
		"glyph": &"crew", "title": "The street radio", "line": "Safecracking comes with a crew radio", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Buying Safecracking comes with a street radio. Lost it? F2, GET RADIO.",
			"It talks on your gang's own channel: only Safecracking holders in your gang hear it.",
			"Your callsign is your gang nickname, never your name.",
			"Police radios can't tune in, and it still works downstairs at the Lucky 14.",
			"It goes when the licence goes, or when you join the police.",
		],
		"todo": [],
	},
	{
		"glyph": &"cash", "title": "The Lucky 14", "line": "The casino downstairs, the city's other side", "state": "testing",
		"police": false,
		"works": [
			"Talk to a cashier (F) to see what they offer.",
		],
		"testing": [
			"It carries its right name, the Lucky 14, everywhere.",
			"Downstairs only the Kastel network works: other calls drop and texts wait for later.",
			"Police on duty are jammed down there: no phone, no Police app, no radio.",
			"The illegal vault at the cashier keeps what the bank refuses: guns, ammo, drugs and contraband.",
			"Crypto coins trade at the cashier.",
		],
		"todo": [
			"Later: Stocks and Shares, the illegal kind.",
			"Later: the biggest gang, once Territory is in.",
			"Later: illegal goods left at a logout go to the illegal vault.",
		],
	},
	{
		"glyph": &"bank", "title": "Stocks and Shares", "line": "Three companies at the bank clerk", "state": "testing",
		"works": [],
		"testing": [
			"Buy and sell shares at the bank clerk, with the money in your vault.",
			"Three companies on the board: M-VIDI-YAR, BRRT Rockets and OUT-SPEAK.",
			"Prices move once a market day, with news stories you read at the counter. Nobody knows where the week is heading.",
			"A company that sinks to its floor goes bust and is bailed out; shareholders lose most of their stake.",
			"Holders get warned while there's still time to sell.",
			"A small fee on every trade, so flipping shares within a day doesn't pay.",
		],
		"todo": [],
	},
	{
		"glyph": &"cash_in", "title": "Money printers", "line": "Quiet printers, the same pay", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"No more printing noise and no more floating dollars.",
			"Printers pay out every 15 seconds and earn the same per hour as before.",
			"A printer still prints only in a rack on a live circuit.",
		],
		"todo": [],
	},
	{
		"glyph": &"cash_in", "title": "Crypto", "line": "Miners, coins and the Lucky 14 cashier", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Crypto miners: grey cousins of the printer from the Black Market locals, mining coins slowly and quietly.",
			"They sit in the same racks as printers; right click a miner (hands free) to pick which coin it mines.",
			"Three coins: KastelKoin, Harbourium and ChromeCoin, traded at the Lucky 14 cashier.",
			"Coin prices follow the market's daily rhythm, and the more printers run in the city, the more coins are worth.",
			"An officer who collects a miner's coins seizes them.",
		],
		"todo": [
			"Later: pick which coin your home mines on the house computer.",
		],
	},
	{
		"glyph": &"vest", "title": "Police", "line": "The players are the police", "state": "testing",
		"works": [],
		"testing": [
			"The city's NPC police are gone.",
			"Join from Contacts with a clean record; you sign up for a set time.",
			"Gang members can't join.",
			"Duty goes on and off at the bank.",
			"On duty: uniform, work apps, a police car and a radio; the armoury gives gear and guns by rank, with city serials.",
			"Off duty, your police car and the armoury gear go back.",
			"Tickets, warrants, cuffs, arrests and jail.",
			"Ranks from Cadet to Chief, with promotions signed off by a superior.",
			"A wage by rank, fireteams, and a bodycam that fines bad driving; each bodycam incident opens on its own.",
			"Robberies, alarms and hit and runs put a pin on your map.",
		],
		"todo": [],
	},
	{
		"glyph": &"vest", "title": "Police jobs", "line": "Patrols, doors, disturbances and more", "state": "testing",
		"works": [],
		"testing": [
			"Apply for a job in the Police app, or a superior assigns it to you or your fireteam.",
			"Patrols, door knocks, business checks, disturbances, escorts and crew wipeouts, paid by the city.",
			"Disturbances start indoors: the troublemakers are already in the house when you get the job.",
			"Break up the brawl works again.",
			"Ask for the breaching hammer during a job; with no superior on duty, any rank may use it.",
			"Finished jobs leave the list.",
		],
		"todo": [],
	},
	{
		"glyph": &"plus", "title": "EMS and going down", "line": "Go down, wait for EMS, or give up", "state": "testing",
		"works": [],
		"testing": [
			"Everyone goes down instead of dying, for about 5 minutes.",
			"Heists keep the game's own rules for going down.",
			"Only EMS or police on duty can get you up. After a short wait, hold R to give up.",
			"Going down ends your job, taxi shift and Maintenance duty.",
			"Join EMS from the Police app with a clean record.",
			"On duty: whites, work apps, a radio, and every downed player rings your phone.",
			"EMS jobs: treat a patient where they are, or take one across town.",
			"Paid per revive plus a wage by rank, from Trainee to Chief Medic.",
		],
		"todo": [],
	},
	{
		"glyph": &"plus", "title": "Body bags", "line": "Police bag the dead, EMS take them in", "state": "testing",
		"works": [],
		"testing": [
			"A dead body stays where it fell until an officer on duty bags it (Z).",
			"Every medic on EMS duty gets the call, with a pin on the map.",
			"Only EMS on duty can carry a body bag.",
			"Load it into an EMS car and drive it to the drop off for pay.",
			"A bag nobody from EMS collects within 5 minutes is taken away.",
		],
		"todo": [],
	},
	{
		"glyph": &"crew", "title": "Gangs and contacts", "line": "Your own crew and its ladder", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Start a gang from Contacts with pocket cash, invite people online, no member cap.",
			"Ranks the Boss names, orders and gives powers to.",
			"Members see each other only by gang nickname; outsiders see nothing.",
			"Everyone online is listed; people you haven't met show as ???.",
			"Joining a gang costs your legal weapon licences for good and keeps you out of the police and EMS for a while.",
		],
		"todo": [
			"Later: share a leased place with your gang.",
		],
	},
	{
		"glyph": &"globe", "title": "Heists and the Dark web", "line": "Planned by your gang on the Dark web", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Gangs plan a heist from the Dark web and run it as a crew.",
			"Sewer Stash Room, Harbour Depot and the Narrows Purge are live.",
			"Loot is split evenly among the crew; one heist in the city at a time.",
			"Guards and rival crews walk in from out of sight and stay calm until provoked.",
			"Criminal jobs are off the public board: sign up alone or for your gang, and a draw hands them out.",
			"Dark web contracts start with Lenny, at the old market downstairs.",
		],
		"todo": [
			"Later: more of the game's heists, once these prove stable.",
		],
	},
	{
		"glyph": &"shop", "title": "Robbery", "line": "Players and shops, with roleplay", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Rob someone with hands up, downed or cuffed, a few things at a time.",
			"Search only with their yes; nothing is taken in a search.",
			"Shoplifting is gone: unpaid goods go back to the shelf.",
			"Keep a gun on the shopkeeper for a haul that's down to luck; an alarm calls the police.",
		],
		"todo": [],
	},
	{
		"glyph": &"taxi", "title": "Player taxis", "line": "Call a player driver, or drive one", "state": "testing",
		"works": [],
		"testing": [
			"Ask for a lift in the Services app; a driver on duty takes the call, or call one by name.",
			"Drivers find taxi duty, ride share, the depot cab and their price level on the Taxi job in Jobs.",
			"Rent a depot cab for a deposit; level 3 Cabbies can switch on ride share in their own car.",
			"A meter charges by distance driven; refusing to pay is noted for the police.",
			"On duty, one NPC fare at a time starts by itself and pays on the spot; players still come first.",
			"A new fare every 30 seconds at the best tier off its cooldown: Basic 30 s, Professional 3 min, V.I.P 5 min.",
			"New players ride free for their first 2 hours: the city pays the driver.",
			"Out of the car you get 30 seconds to get back in, 5 minutes if you ran out of fuel.",
		],
		"todo": [
			"Later: V.I.P cars for level 3 Cabbies.",
		],
	},
	{
		"glyph": &"person", "title": "Safety and fair play", "line": "No easy escapes, no easy theft", "state": "testing",
		"works": [],
		"testing": [
			"The bank is a safe zone, and new characters are protected for a while.",
			"Money never appears or vanishes, and a double press can't spend twice.",
			"I'm Stuck is off. Type /report in chat or use F8 to reach the staff.",
			"If a game update breaks one of our changes, only that feature switches off, and you're told.",
		],
		"todo": [],
	},
	{
		"glyph": &"buildings", "title": "Server rules that keep roleplay calm", "line": "No random NPC drama", "state": "testing",
		"works": [],
		"testing": [
			"No random street events.",
			"No random gang events.",
			"NPCs walk in from the city's entries and walk off when they're done.",
			"No NPC cops, patrols, chases or wanted stars.",
			"Kastel HQ is a no build zone.",
		],
		"todo": [],
	},
	{
		"glyph": &"news", "title": "The HOOD RP splash", "line": "A hello when the game starts", "state": "testing",
		"works": [],
		"testing": [
			"One HOOD RP logo, animated in, after the game's own card, once per launch.",
			"Any key, click or pad button skips it.",
			"No splash when you go straight into a server.",
		],
		"todo": [],
	},
	{
		"glyph": &"news", "title": "HOOD RP on Discord", "line": "The city's home outside the game", "state": "testing",
		"works": [
			"Apply for Tester on Discord; staff answer every application.",
			"Tickets reach the staff in private.",
			"Every release posts its dev log by itself.",
		],
		"testing": [
			"#coming-soon mirrors this app, one post per feature, updated with every build.",
		],
		"todo": [
			"Later: link your Discord account to your character with a code typed in game chat.",
		],
	},
	# Later: designed, not built yet
	{
		"glyph": &"contact", "title": "The full Kastel starter quest", "line": "The network shows you the city", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"Today's short version: a few texts in the KASTEL Network thread, a shift, your ID and the way to the Lucky 14.",
			"Calls that go with the network's texts.",
			"A guide contact you can ask questions, in the story's own style.",
			"Objectives that teach more of the city's systems, with $1,000 paid out along the way.",
			"The welcome and what this city is, told by the network.",
		],
	},
	{
		"glyph": &"crew", "title": "Territory", "line": "Gangs and the districts they hold", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"Territory waits in your gang screen (Contacts, Your Gang) as Coming soon.",
			"Gangs take districts from each other by what they do there.",
			"A territory page: districts held and what they pay.",
			"A gang account in the Economy app.",
			"The biggest gang, shown at the Lucky 14.",
		],
	},
	{
		"glyph": &"crew", "title": "Robbed radios", "line": "A stolen radio keeps talking", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"A police or EMS radio robbed off its holder keeps working on a gang frequency.",
			"Until the police kill it or catch whoever holds it.",
		],
	},
	{
		"glyph": &"buildings", "title": "Business management", "line": "Run a business from your phone", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"The Economy app's business section is waiting for this.",
			"Lease one of the city's shops the way you lease a flat.",
			"Order stock, set your prices, hire other players as staff.",
			"Collect the till into your vault.",
		],
	},
	{
		"glyph": &"workbench", "title": "The house computer", "line": "Your home's own computer", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"A computer in your home: your lease, what your home produces and its output.",
			"Pick which coin your home mines.",
		],
	},
	{
		"glyph": &"shop", "title": "Shop counters", "line": "Shops run by players", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Shopkeepers make way for counters: press F to buy from the player who runs the shop.",
			"The owner sets the stock and the prices; the till keeps selling while they're away.",
		],
	},
	{
		"glyph": &"truck", "title": "Store deliveries", "line": "Couriers keep the shelves full", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Store orders become courier runs: players deliver the stock.",
		],
	},
	{
		"glyph": &"cash_in", "title": "Buyers and fences", "line": "A yard boss, a pawnbroker, a fence", "state": "later",
		"police_title": "Yard boss and pawnbroker", "police_line": "A yard boss and a pawnbroker",
		"works": [], "testing": [],
		"todo": [
			"Sell scrap to a player who runs the salvage yard.",
			"A pawnbroker who sets the prices, and may turn away stolen goods.",
			"A fence at the black market, reached through the Dark web.",
		],
	},
	{
		"glyph": &"wrench", "title": "Car dealer and mechanic", "line": "Cars sold and tuned by players", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"A player dealership: buy at trade price, sell at yours.",
			"A mechanic runs the customs bay; fuel prices set by the station's holder.",
		],
	},
	{
		"glyph": &"vest", "title": "Witnesses and wanted notices", "line": "The city calls the police", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Witnesses call the officers on duty: a dispatch feed in the Police app.",
			"Wanted notices for people.",
		],
	},
	{
		"glyph": &"cash", "title": "Paying another player", "line": "Pay or bill a player by phone", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Pay another player by their phone number.",
			"Send a player an invoice for a repair or a service.",
		],
	},
	{
		"glyph": &"person", "title": "Mayor", "line": "Register at the bank; mind your back", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Register at the bank to become mayor, a title for now.",
			"Hire protection; others can take a contract on the mayor.",
		],
	},
	{
		"glyph": &"news", "title": "Tester reports on Discord", "line": "Every hand check report in one list", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Testers post what they find on Discord, by check.",
			"The bot gathers every report and its replies, weighs how sure each person was, and gives staff a list to go through.",
		],
	},
	{
		"glyph": &"buildings", "title": "A leaner server", "line": "Newer server tools from JuCyCaaT", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"The server moves to JuCyCaaT's newest server tools, for the lowest latency we can run.",
		],
	},
]


## Words that make a line illegal content for a police phone (case ignored). Stocks and Shares at the bank is legal,
## so "stocks" is not here; its illegal kind is named with "illegal" or "lucky 14".
const POLICE_SKIP_WORDS := ["dark web", "black market", "kastel", "heist", "fence", "gang", "lucky 14", "dirty",
	"illegal", "crypto", "printer", "miner", "mines", "coin", "street radio", "lenny", "no serial", "safecracking",
	"explosives", "terror"]


## The roadmap as a police phone shows it: no illegal entries, no illegal lines.
static func for_police(entries: Array) -> Array:
	var out: Array = []
	for e: Dictionary in entries:
		if not bool(e.get("police", true)):
			continue
		var copy := e.duplicate()
		if e.has("police_line"):
			copy["line"] = String(e["police_line"])
		if e.has("police_title"):
			copy["title"] = String(e["police_title"])
		for key: String in ["works", "testing", "todo"]:
			var kept: Array = []
			for line: Variant in e.get(key, []):
				if not illegal_line(String(line)):
					kept.append(line)
			copy[key] = kept
		out.append(copy)
	return out


static func illegal_line(text: String) -> bool:
	var t := text.to_lower()
	for word: String in POLICE_SKIP_WORDS:
		if t.contains(word):
			return true
	return false
