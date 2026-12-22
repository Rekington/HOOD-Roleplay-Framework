extends RefCounted
## What the Coming soon app shows (drawn by views/phone_layout.gd). MIT, by Rekington. Only what is still to come: a
## feature that is switched on for players is not listed here. docs/FEATURES.md lists what is live.
## When something ships, take its lines out here. Lines are player facing and semantic only: no code, no switch names, no
## numbers that may change, no dashes.
##
## The Discord bot mirrors this list to #coming-soon (discord_bot/hood_bot/modules/maintenance/comingsoon.py), one post per
## entry, matched BY TITLE. Nothing there is ever deleted:
##   - an entry taken out here: its post is edited once to say it is live now. Only do that for something that shipped.
##   - an entry renamed or merged: put the old titles in "was", else the bot takes the old one for shipped.
##   - an entry that was still "later" and is just gone is left alone, and #bot-log asks what became of it.
## Keep the list plain literals, and only the glyphs the bot's parser knows (its GLYPHS). A title has at most 40 characters.
## The bot's self test (comingsoon_selftest.py) checks all this, and that nothing in the list is switched on.
##
## group: the category the entry is under in the app (GROUPS, in that order).
## state (name, colour and meaning in phone_layout.gd STATES):
##   "later"          grey         planned, not built yet.
##   "in_development" red          being built.
##   "testing"        yellow       built, being checked before it is switched on for players.
##   "playable" and "complete" stay known to the app and the bot, for an entry that stays a while after it shipped.
## works / testing / todo: the three lists on an entry's page (Works in game, What it does, Still to do).
## was: titles this entry had before, or entries that became part of it (only the bot reads it).
## Police phones (asked 2026-12-11: a police phone shows nothing illegal, on duty or off) get `for_police(SOON)`:
## an entry with "police": false is left out whole, every other entry loses the lines that name something illegal
## (POLICE_SKIP_WORDS), and "police_line" / "police_title" replace the entry's own line / title when that names
## something illegal. A category with nothing left in it doesn't show.
## Every illegal entry carries "police": false; check a new legal entry's lines against POLICE_SKIP_WORDS.
const GROUPS := [
	["you", "You and your home"],
	["work", "Jobs and businesses"],
	["city", "The city"],
	["gangs", "Gangs"],
	["server", "The server"],
]
const SOON := [
	# You and your home
	{
		"group": "you", "glyph": &"card", "title": "More for your character", "line": "Titles, and giving things by hand", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Titles from your achievements, shown on your ID card.",
			"Give an item from hand to hand on the Z radial.",
		],
	},
	{
		"group": "you", "glyph": &"workbench", "title": "Build your own computer", "line": "Open it up, fit your own parts", "state": "in_development",
		"works": [], "testing": [],
		"todo": [
			"One computer for homes and shops. Switch it on, watch it start, log on with your own password.",
			"Look inside, take parts out and fit better ones by hand, with the right tools.",
			"Parts from three ages, 1989 to 2000. A new computer is worth what is in it.",
			"Make new parts yourself once your crafting is high enough.",
		],
	},
	{
		"group": "you", "glyph": &"globe", "title": "Servers and a safer network", "line": "Keep, print and guard what is yours", "state": "in_development",
		"works": [], "testing": [],
		"todo": [
			"Let one computer keep files, print for the others or hold copies.",
			"Users and rights for the whole house, and a log of who came by.",
			"Join two places you hold into one network.",
			"Your own page for other players to visit, and a message board.",
		],
	},
	{
		"group": "you", "glyph": &"cash_in", "title": "Rack Rigs", "line": "One rack, and you decide what it does", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"Empty racks in three sizes. The parts and wires you put in decide what they do.",
			"Take them apart again and use the parts elsewhere.",
			"Earnings and rent balanced again, so a good setup pays for its home.",
		],
	},
	{
		"group": "you", "glyph": &"phone", "title": "Things you can recognise", "line": "Every item looks like what it is", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Every item of ours gets its own picture.",
			"What you hold in your hand looks like that picture.",
		],
	},
	{
		"group": "you", "glyph": &"star", "title": "Your first hours, step by step", "line": "Learn the city and get paid for it", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Every path explained on your phone and in your quests, one clear step at a time.",
			"Each step leads you to the place and pays you.",
			"Paths for work, for the police, for business and for homes and computers.",
			"Turn parts of your phone on and off, so you only see what you use.",
		],
	},
	# Jobs and businesses
	{
		"group": "work", "glyph": &"taxi", "title": "Car dealer, fuel and V.I.P cars", "line": "Cars and fuel sold by players", "state": "later",
		"was": ["Car dealer and mechanic"],
		"works": [], "testing": [],
		"todo": [
			"A player dealership: buy at trade price, sell at yours.",
			"Fuel prices set by the station's holder.",
			"V.I.P cars for the best Cabbies.",
			"A salvage yard run by a player, who buys your scrap.",
		],
	},
	{
		"group": "work", "glyph": &"shop", "title": "More shops to own", "line": "Furniture, clothing, skating and more", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"The old furniture store opens again.",
			"The skate shop, clothing shop and gun store can be bought.",
			"Shops sell from a store room too, not only from the shelves.",
			"The hardware store sorted out, with all the parts for computers.",
		],
	},
	{
		"group": "work", "glyph": &"card", "title": "Computing Services", "line": "Get certified, get called", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Earn a certificate for computers and networks.",
			"List yourself, and players call you when theirs needs help.",
			"Simple gear that works by itself, or managed gear with a bonus for those who set it up.",
		],
	},
	{
		"group": "work", "glyph": &"bank", "title": "Two city exchanges", "line": "Local companies, moved by the city", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"An Inner City and an Outer City exchange, each with its own companies.",
			"Companies for couriers, taxis, locksmiths, bin men and salvage, and for computers and printing.",
			"A busy, calm city lifts them. Trouble brings them down.",
		],
	},
	{
		"group": "work", "glyph": &"jobs", "title": "Power stations and callouts", "line": "More to do for Maintenance", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Look after the power stations, with callouts through the day.",
			"Things put in a bin are for the bin man to collect and pass on.",
		],
	},
	# The city
	{
		"group": "city", "glyph": &"rank", "title": "More in Services", "line": "See who is on duty and call them", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Who is on duty for each service, with a Call button.",
			"A mechanic to call, and a taxi stand where drivers wait.",
		],
	},
	{
		"group": "city", "glyph": &"phone", "title": "Paying another player", "line": "Pay or bill a player by phone", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Pay another player by their phone number.",
			"Send a player a bill for a repair or a service.",
		],
	},
	{
		"group": "city", "glyph": &"gun", "title": "Wanted notices and gun serials", "line": "More for the police to go on", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Wanted notices for people.",
			"Serials on guns from the gun shop shelves too.",
		],
	},
	{
		"group": "city", "glyph": &"news", "title": "Mayor", "line": "Register at the bank; mind your back", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Register at the bank to become mayor, a title for now.",
			"Hire protection; others can take a contract on the mayor.",
		],
	},
	{
		"group": "city", "glyph": &"vest", "title": "A police career", "line": "From cadet to the top", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"A cadet learns the work step by step, then becomes an officer.",
			"Promotions take money, licences and time.",
			"A service record with commendations and reprimands.",
		],
	},
	{
		"group": "city", "glyph": &"news", "title": "A weekly Herald", "line": "A paper for every week in the city", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"A new edition every week in the city instead of once a day.",
			"Adverts stay in longer, until a newer one needs the place.",
			"A new look.",
		],
	},
	{
		"group": "city", "glyph": &"buildings", "title": "Homes, garages and residents", "line": "Everybody lives somewhere", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Every home and garage listed, for players and for residents.",
			"Residents take taxis and get through their day faster.",
			"You are told when somebody close by calls the police.",
		],
	},
	# Gangs
	{
		"group": "gangs", "glyph": &"plus", "title": "More for gangs", "line": "A shared place, and new heists", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"Share a leased place with your gang.",
			"More of the game's heists, once the ones you can play prove stable.",
			"A fence who buys stolen goods, reached through the Dark web.",
			"Illegal goods left at a logout go to the illegal vault at the Lucky 14.",
		],
	},
	{
		"group": "gangs", "glyph": &"jobs", "title": "The other side of every job", "line": "Quiet work, paid in coins", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"An illegal kind of every job, next to your legal one.",
			"Night drives, bags nobody should open, locks that are not yours, things that break.",
			"A cleaner, for problems that have to go away.",
		],
	},
	{
		"group": "gangs", "glyph": &"cash", "title": "Bars", "line": "Guests, owners and those who collect", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"Buy a bar, serve guests and sell your own goods.",
			"Gangs can take a cut, sell through a bar, or smash the place up.",
			"Bars count for the area they stand in.",
		],
	},
	{
		"group": "gangs", "glyph": &"map", "title": "Rivals on the move", "line": "Harbour Boys who walk in and stay", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"Harbour Boys come on foot, take a place, then guard it themselves.",
			"You only learn whose place it is by going there and asking.",
			"They leave you alone until your gang declares war. There is no way back from that.",
		],
	},
	{
		"group": "gangs", "glyph": &"person", "title": "New faces at the Lucky 14", "line": "A lawyer and a man from the harbour", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"Gaul Suedman has errands for his law firm.",
			"The Harbour Boys send somebody to talk to.",
			"What you do for them moves their shares, and so does failing.",
		],
	},
	{
		"group": "gangs", "glyph": &"truck", "title": "More to grow and dry", "line": "New plants, one drying rack", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"Coca plants, grown like the ones you know, with their own recipes.",
			"The drying rack also takes mushrooms and leaves.",
		],
	},
	# The server
	{
		"group": "server", "glyph": &"wrench", "title": "A leaner server, more for staff", "line": "Less delay, and a bigger F9 panel", "state": "in_development",
		"was": ["A leaner server"],
		"works": [], "testing": [],
		"todo": [
			"The server moves to JuCyCaaT's newest server tools, for the lowest latency we can run.",
			"Freeze, bans, cash and items from the staff panel.",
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
