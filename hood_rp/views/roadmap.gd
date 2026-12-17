extends RefCounted
## What the Coming soon app shows (drawn by views/phone_layout.gd). By Rekington. All rights reserved (private test build, see LICENSE). Only what is still to come: a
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
		"group": "you", "glyph": &"workbench", "title": "Home computer and longer leases", "line": "Your home on one screen", "state": "testing",
		"was": ["The house computer"],
		"works": [],
		"testing": [
			"Sit down at a computer at home: your lease, who has access, what is in storage, and your bills.",
			"Lease a place for several days at once and pay less per day.",
		],
		"todo": [],
	},
	{
		"group": "you", "glyph": &"bank", "title": "Loans and insurance", "line": "Borrow money, cover what you own", "state": "testing",
		"works": [],
		"testing": [
			"Ask the bank clerk for a loan. Pay it back well and you can borrow more.",
			"Lend money to another player on terms you both see.",
			"Insure your car or what is in your home, and claim after a theft, a wreck or a break in.",
		],
		"todo": [],
	},
	{
		"group": "you", "glyph": &"car", "title": "Car payments, sales and auctions", "line": "New ways to get or sell a car", "state": "testing",
		"works": [],
		"testing": [
			"Take a dealer's car home on a deposit and pay the rest from your phone.",
			"Sell your car to the player beside you: keys, plate and papers go over.",
			"Bid on cars, goods and the city's lots in the Economy app.",
		],
		"todo": [],
	},
	{
		"group": "you", "glyph": &"plus", "title": "Medical records and bills", "line": "Treatment after a revive", "state": "testing",
		"works": [],
		"testing": [
			"A medic treats you after a revive, and the bill comes to your phone.",
			"Read your own medical record in Services. Police can't see it.",
		],
		"todo": [],
	},
	{
		"group": "you", "glyph": &"cash_in", "title": "Printers and miners on a computer", "line": "NodeOS, PressRoom and USB wallets", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"See every printer and miner in your home on one screen, and pick a miner's coin.",
			"Solve a code puzzle in KASTEL NodeOS and your miners run faster for a while.",
			"Put coins on a USB wallet to hand over, lose or sell at the Lucky 14.",
		],
		"todo": [],
	},
	{
		"group": "you", "glyph": &"card", "title": "More for your character", "line": "Titles, and giving things by hand", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Titles from your achievements, shown on your ID card.",
			"Give an item from hand to hand on the Z radial.",
		],
	},
	# Jobs and businesses
	{
		"group": "work", "glyph": &"buildings", "title": "Business management", "line": "Buy a shop and run it", "state": "testing",
		"was": ["Shop counters"],
		"works": [],
		"testing": [
			"Buy one of the city's shops, stock it, set your prices and keep what the till takes.",
			"Hire other players and choose what each may do.",
			"Make contracts with other shops for goods or work.",
			"Run it from your phone, or from the computer in the shop.",
		],
		"todo": [],
	},
	{
		"group": "work", "glyph": &"truck", "title": "Shop deliveries and more job work", "line": "For couriers, cabs and repairs", "state": "testing",
		"was": ["Store deliveries"],
		"works": [],
		"testing": [
			"Couriers fetch a shop's order from another shop and put it on the shelves.",
			"The courier and the taxi firm each get a building of their own, where shifts start.",
			"Now and then a street lamp fails by itself, so Maintenance has something to fix.",
		],
		"todo": [],
	},
	{
		"group": "work", "glyph": &"shop", "title": "The laundromat", "line": "Clean clothes, and a place to run", "state": "testing",
		"works": [],
		"testing": [
			"Work and blood show on your clothes. Wash them at the Spin Cycle: load, let it run, fold.",
			"Buy the place, set its prices and wash linen for the city.",
		],
		"todo": [],
	},
	{
		"group": "work", "glyph": &"cash", "title": "The pawnbroker", "line": "Leave things to sell; stolen goods", "state": "testing",
		"was": ["Buyers and fences"],
		"works": [],
		"testing": [
			"Leave things in a box at the pawnbroker, who sells them over time. Come back for the cash.",
			"Offer stolen goods and the pawnbroker may call the police, refuse, or take them this one time.",
		],
		"todo": [
			"Sell scrap to a player who runs the salvage yard.",
		],
	},
	{
		"group": "work", "glyph": &"taxi", "title": "Car dealer, fuel and V.I.P cars", "line": "Cars and fuel sold by players", "state": "later",
		"was": ["Car dealer and mechanic"],
		"works": [], "testing": [],
		"todo": [
			"A player dealership: buy at trade price, sell at yours.",
			"Fuel prices set by the station's holder.",
			"V.I.P cars for the best Cabbies.",
		],
	},
	# The city
	{
		"group": "city", "glyph": &"star", "title": "Questlines for new players", "line": "A path to follow, stage by stage", "state": "testing",
		"works": [],
		"testing": [
			"KASTEL offers three paths after the introduction: Police, Entrepreneur and Criminal. One at a time.",
			"Each stage ticks itself off and pays you for what you did.",
			"Officers get a Desk Sergeant in their contacts, who shows them the work.",
		],
		"todo": [],
	},
	{
		"group": "city", "glyph": &"person", "title": "Witnesses and citizens", "line": "People who live here, and saw you", "state": "testing",
		"was": ["Witnesses and wanted notices"],
		"works": [],
		"testing": [
			"People who saw a crime walk up to an officer and say what they saw, never who it was.",
			"Talk to a witness first, and pay them to forget it.",
			"The city's people have a name, a home and a day. Get to know one and text them.",
		],
		"todo": [],
	},
	{
		"group": "city", "glyph": &"vest", "title": "Police investigations", "line": "Case files, evidence and warrants", "state": "testing",
		"works": [],
		"testing": [
			"Officers open a case file, collect what is left at a scene and take statements.",
			"With enough in the file they ask a Lieutenant for a warrant.",
			"Anybody can clear up what they left before the police get there.",
		],
		"todo": [],
	},
	{
		"group": "city", "glyph": &"map", "title": "Harbour Boys on patrol", "line": "Seen on the street, and calmer", "state": "testing",
		"works": [],
		"testing": [
			"Harbour Boys walk and drive through the streets they hold. You can see them and go round.",
			"They warn you before they fight. Walk off, or put the gun away, and it is over.",
		],
		"todo": [],
	},
	{
		"group": "city", "glyph": &"cash", "title": "Poker, 8-ball and roulette", "line": "At the Lucky 14, by SirWiseKnight", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Sit down for Texas Hold'em or 8-ball and play other players for money.",
			"Enter a poker night or a pool league.",
			"More ways to bet at the roulette table.",
			"Poker, 8-ball and the roulette bets are by SirWiseKnight, with thanks.",
		],
		"todo": [],
	},
	{
		"group": "city", "glyph": &"lock", "title": "The black market knows you", "line": "Trust opens more of the shelf", "state": "testing",
		"police": false,
		"was": ["Illegal licences"],
		"works": [],
		"testing": [
			"Trade straight with the dealer and he sells you more, for a little less.",
			"Have somebody he trusts vouch for you, and you skip the wait.",
			"Scratch the serial off a gun at a bench, if your hand is steady.",
		],
		"todo": [
			"A fence who buys stolen goods, reached through the Dark web.",
		],
	},
	{
		"group": "city", "glyph": &"wrench", "title": "ATM cracking and bench work", "line": "From a cracked ATM to a printer", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Crack an ATM in stages, each with its own tool, while others can hear and see you.",
			"Build money printers, crypto miners and guns from parts at the crafting bench.",
		],
		"todo": [],
	},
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
	# Gangs
	{
		"group": "gangs", "glyph": &"crew", "title": "Territory", "line": "Gangs and the districts they hold", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Get shops and homes to pay your gang, by talking or with a gun, and collect in person.",
			"Hold the most in a district and it is yours, until another gang takes it over.",
		],
		"todo": [],
	},
	{
		"group": "gangs", "glyph": &"contact", "title": "Pacts, war and gang history", "line": "Deals between bosses", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Bosses agree on an alliance or a pact, declare war and make peace.",
			"Break a pact and your gang is marked for it.",
			"The highest rank leads while the boss is in jail.",
			"Your gang keeps a history of it all.",
		],
		"todo": [],
	},
	{
		"group": "gangs", "glyph": &"key", "title": "Gang headquarters and heists", "line": "Take a building and hold it", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Declare war on whoever holds a building, break in and hold it: it is your headquarters.",
			"Your gang gets its keys, and a gang stash inside.",
			"Look the black market gun dealer's room over, come back with a crew and rob him.",
		],
		"todo": [],
	},
	{
		"group": "gangs", "glyph": &"globe", "title": "Import lines and investors", "line": "Big business for big gangs", "state": "testing",
		"police": false,
		"works": [],
		"testing": [
			"Hold enough districts to import guns or drugs in bulk, and sell them on at your price.",
			"Open your gang to investors, who get a part of what it collects.",
		],
		"todo": [],
	},
	{
		"group": "gangs", "glyph": &"plus", "title": "More for gangs", "line": "A shared place, and new heists", "state": "later",
		"police": false,
		"works": [], "testing": [],
		"todo": [
			"Share a leased place with your gang.",
			"More of the game's heists, once the ones you can play prove stable.",
			"Illegal goods left at a logout go to the illegal vault at the Lucky 14.",
		],
	},
	# The server
	{
		"group": "server", "glyph": &"wrench", "title": "A leaner server, more for staff", "line": "Less delay, and a bigger F9 panel", "state": "later",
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
