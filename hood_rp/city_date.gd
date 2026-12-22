extends RefCounted
## The city's own date, from 1989 (feature `city_date`; docs/city_date.md, design docs/research/game_date.md). MIT, by Rekington.
## Two copies, kept equal: hood_rp/city_date.gd and hood_rp_server/data/city_date.gd. Every date a player reads is made here;
## no screen puts a date together itself.
##
## How it runs: one real day is one city date (speed 1, Rekington's open question Q9: rp_admin/city_date.json "speed"). The
## game's clock goes on as it does now, with its short days and nights; its day number stays underneath, never changed, and
## stored rows keep their day numbers. Only what is shown changes.
##
## The settings come from the server (modules/city_date.gd, shared value `city_date`), handed to use():
##   on: bool; start: real unix time of the start of the real day the city began; year, month, day: the city's date on
##   that day; speed: city days per real day; marks: [[game day, city day], ...], one each time the city's date turned, so
##   an old game day number finds the date it really fell on, even across days the server was off.
## Off, or before the settings came: every function gives back the text it was handed, so a screen reads as before.

const GAME_DAY := 720.0   # real seconds in a game day (the game's GameState.DAY_LENGTH_SECONDS)
const REAL_DAY := 86400.0
const WEEKDAYS := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
	"November", "December"]

static var _s := {}


## The server's `city_date` settings (anything else switches it off).
static func use(value: Variant) -> void:
	_s = (value as Dictionary).duplicate(true) if value is Dictionary else {}


static func on() -> bool:
	var v: Variant = _s.get("on", false)
	return v is bool and bool(v)


static func settings() -> Dictionary:
	return _s.duplicate(true)


# ------------------------------------------------------------------ city days (0 = the day the city began)

static func _speed() -> float:
	var v: Variant = _s.get("speed", 1.0)
	return clampf(float(v), 0.01, 1000.0) if (v is float or v is int) else 1.0


## The city day a real unix time falls on.
static func city_day_of_unix(unix: float) -> int:
	return int(floor((unix - float(_s.get("start", 0))) * _speed() / REAL_DAY))


static func city_day_now() -> int:
	return city_day_of_unix(Time.get_unix_time_from_system())


## The city day a game day number fell on: the last mark at or before it; before the first mark, counted back at the
## game's own pace (a game day is 12 real minutes).
static func city_day_of_game_day(game_day: int) -> int:
	var marks: Array = _s.get("marks", []) if _s.get("marks") is Array else []
	var found := false
	var best_game := -2147483647
	var best := 0
	for m: Variant in marks:
		if m is Array and (m as Array).size() >= 2 and int(m[0]) <= game_day and int(m[0]) >= best_game:
			best_game = int(m[0])
			best = int(m[1])
			found = true
	if found:
		return best
	var ref_game := int(GameState.day)
	var ref_city := city_day_now()
	if not marks.is_empty() and marks[0] is Array and (marks[0] as Array).size() >= 2:
		ref_game = int(marks[0][0])
		ref_city = int(marks[0][1])
	return ref_city + int(floor(float(game_day - ref_game) * GAME_DAY * _speed() / REAL_DAY))


## {year, month, day, weekday (0 = Sunday)} of a city day.
static func dict_of(city_day: int) -> Dictionary:
	var base := int(Time.get_unix_time_from_datetime_dict({"year": int(_s.get("year", 1989)), "month": int(_s.get("month", 1)),
		"day": int(_s.get("day", 1)), "hour": 12, "minute": 0, "second": 0}))
	var d := Time.get_datetime_dict_from_unix_time(base + city_day * int(REAL_DAY))
	return {"year": int(d["year"]), "month": int(d["month"]), "day": int(d["day"]), "weekday": int(d["weekday"])}


# ------------------------------------------------------------------ the words (pure, the self tests run them)

## "Monday 4 December 1989"
static func long_words(d: Dictionary) -> String:
	return "%s %d %s %d" % [WEEKDAYS[clampi(int(d["weekday"]), 0, 6)], int(d["day"]), MONTHS[clampi(int(d["month"]) - 1, 0, 11)],
		int(d["year"])]


## "Mon 4 Dec 1989"
static func weekday_words(d: Dictionary) -> String:
	return "%s %s" % [String(WEEKDAYS[clampi(int(d["weekday"]), 0, 6)]).left(3), date_words(d)]


## "4 Dec 1989"
static func date_words(d: Dictionary) -> String:
	return "%d %s %d" % [int(d["day"]), String(MONTHS[clampi(int(d["month"]) - 1, 0, 11)]).left(3), int(d["year"])]


## "4 Dec 89"
static func short_words(d: Dictionary) -> String:
	return "%d %s %02d" % [int(d["day"]), String(MONTHS[clampi(int(d["month"]) - 1, 0, 11)]).left(3), int(d["year"]) % 100]


# ------------------------------------------------------------------ what screens call: each gives `off` back while off

## A game day: "4 Dec 89".
static func day(game_day: int, off: String) -> String:
	return short_words(dict_of(city_day_of_game_day(game_day))) if on() else off


## A game day and its clock: "4 Dec 89, 14:05".
static func stamp(game_day: int, time: String, off: String) -> String:
	if not on():
		return off
	var words := short_words(dict_of(city_day_of_game_day(game_day)))
	return words if time.strip_edges() == "" else "%s, %s" % [words, time.strip_edges()]


## A game day that may be still to come: its date once here, before that how long is left in real time ("in 36 min",
## "in 2 h 24 min"), as the design asks for things counted in game days.
static func due(game_day: int, off: String) -> String:
	if not on():
		return off
	var ahead := game_day - int(GameState.day)
	if ahead <= 0:
		return day(game_day, off)
	return left_words(roundi(float(ahead) * GAME_DAY / 60.0))


## Real minutes left: "in 36 min", "in 2 h 24 min".
static func left_words(minutes: int) -> String:
	return "in %d min" % minutes if minutes < 60 else "in %d h %02d min" % [floori(minutes / 60.0), minutes % 60]


## Today: "Mon 4 Dec 1989".
static func today(off: String) -> String:
	return weekday_words(dict_of(city_day_now())) if on() else off


## Today in full: "Monday 4 December 1989".
static func today_long(off: String) -> String:
	return long_words(dict_of(city_day_now())) if on() else off


## Now: "Mon 4 Dec 1989, 14:05" (the game's clock).
static func now(off: String) -> String:
	return "%s, %s" % [weekday_words(dict_of(city_day_now())), GameState.clock_string()] if on() else off


## A real time, as the city's date: "4 Dec 1989".
static func unix_day(unix: float, off: String) -> String:
	return date_words(dict_of(city_day_of_unix(unix))) if on() else off


## Today's date as {year, month, day, weekday}: the city's while on, `off` (a real date dict) while off.
static func today_dict(off: Dictionary) -> Dictionary:
	return dict_of(city_day_now()) if on() else off


## A real time's date as {year, month, day, weekday}: the city's while on, `off` while off.
static func unix_dict(unix: float, off: Dictionary) -> Dictionary:
	return dict_of(city_day_of_unix(unix)) if on() else off


## The game's own stores' log line "DAY 3 14:05" as the city's date; any other text as it is.
static func store_stamp(text: String) -> String:
	if not on():
		return text
	var parts := text.strip_edges().split(" ", false)
	if parts.size() != 3 or parts[0] != "DAY" or not parts[1].is_valid_int():
		return text
	return stamp(int(parts[1]), parts[2], text)


## The city day after the newest mark has turned: the mark to add, or [] when today's is already there. Server side.
static func next_mark(marks: Array, game_day: int, city_day: int) -> Array:
	if not marks.is_empty() and marks[-1] is Array and (marks[-1] as Array).size() >= 2 and int(marks[-1][1]) == city_day:
		return []
	return [game_day, city_day]


## The city's start date for a real date: the same day and month in `year`; 29 February (1989 has none) is the 28th.
static func start_for(real: Dictionary, year: int) -> Dictionary:
	var month := int(real.get("month", 1))
	var d := int(real.get("day", 1))
	if month == 2 and d == 29:
		d = 28
	return {"year": year, "month": month, "day": d}


## The real unix time of the start (00:00 UTC) of the real day `unix` is in.
static func day_start(unix: float) -> int:
	return int(floor(unix / REAL_DAY)) * int(REAL_DAY)
