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
		"group": "you", "glyph": &"card", "title": "More for your character", "line": "Titles, and giving things by hand", "state": "later",
		"works": [], "testing": [],
		"todo": [
			"Titles from your achievements, shown on your ID card.",
			"Give an item from hand to hand on the Z radial.",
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
