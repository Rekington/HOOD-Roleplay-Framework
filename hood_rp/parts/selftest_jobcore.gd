extends Node
## Tester checks for the job core of the jobs rework (server modules/job_levels.gd, job_tools.gd, job_depots.gd,
## data/job_kinds.gd), run by parts/selftest.gd. MIT, by Rekington. Design:
## docs/research/jobs_rework/7-build-contract.md, "B4 Job core". Same shape as parts/selftest_calls.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The server needs feature `job_levels` on.
##
## Checks (CHECKS, normal mode):
##   jobcore_titles       `job_levels` names the Maintenance (id scrap, J15: was the Electrician) and the Trash
##                        Collector (id trash) levels: "Maintenance Trainee", "Maintenance Worker", "Maintenance
##                        Chief" (no title says Electrician any more) and "Trainee Trash Collector",
##                        "Trash Collector", "Senior Trash Collector". No job is called a Recycler.
##   jobcore_scrap_board  the scrap row says whether it has offers to take (`board`): false while power_grid is on,
##                        true while it is off; a bool either way (the field exists). The detail says which.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

##   jobcore_scrap_text   (G8) no text on the Maintenance Jobs page talks about dumpsters: the page's blurb, how-it-runs
##                        lines and crafting tips (views/jobs_levels.gd BLURBS, HOW, HOW_REWORK, CRAFT_TIPS).
##   jobcore_duty_opens   (J17) views/jobs_levels.gd duty_job() is "" while off duty, and "scrap" or "trash" or "taxi"
##                        while that duty shows on in the state the server last sent (the Jobs app opens on that job).
##   jobcore_skills       (J36) `job_levels` carries `skills`: Engineering, Scavenging, Lockwork, Driving, Logistics, each
##                        with its job, a level that fits its XP on the one curve (L2 at 500, L3 at 1500; L1 with no XP
##                        only for a job started before 2026-12-15), next_xp 500 / 1500 / -1; xp_for_level is [0, 0, 500, 1500]; every job
##                        row's `skill` names its skill at the row's own level.
##   jobcore_skill_engine (J36) `job_skills_selftest`: the server's engine checks all pass (skills_curve, skills_names,
##                        skills_migrate, skills_sources, skills_duplicate, skills_api; skills_every_bag: each bag 4
##                        XP, five 20; skills_first_task: nothing finished is level 0; skills_pick_same_lock and
##                        skills_pick_hour: a lock once a day, any number an hour; skills_perks: the street radio at
##                        Engineering 3).
##   jobcore_skill_perk   `job_levels` skills: Engineering names the street radio perk, how it is earned, and `held`
##                        exactly from its level 3; no other skill has a perk. Scavenging's and the others' lists are empty.
##   jobcore_skills_two   (step 5, server modules/job_levels.gd, data/job_skills.gd, data/persuade.gd; client
##                        parts/gun_steady.gd, views/jobs_levels.gd) with `skills_two` on, `job_levels` carries Persuasion
##                        and Gun Proficiency after the five, with job "" and a level on the curve; the Jobs app has a look
##                        and a page text for both; the hand sway share is 1 - 0.1 x the Gun Proficiency level. With it
##                        off: neither is sent and the sway is the game's own.
const CHECKS := ["jobcore_titles", "jobcore_scrap_board", "jobcore_scrap_text", "jobcore_duty_opens", "jobcore_skills",
	"jobcore_skill_engine",
	"jobcore_skill_perk",
	"jobcore_skills_two"]
const SKILLS := {"engineering": ["Engineering", "scrap"], "scavenging": ["Scavenging", "trash"],
	"lockwork": ["Lockwork", "locksmith"], "driving": ["Driving", "taxi"], "logistics": ["Logistics", "courier"]}
const ENGINE_CHECKS := ["skills_curve", "skills_names", "skills_migrate", "skills_sources", "skills_duplicate",
	"skills_api", "skills_every_bag", "skills_first_task", "skills_pick_same_lock", "skills_pick_hour", "skills_perks",
	"jobs_kept_shift", "jobs_first_run", "jobs_extras", "jobs_trash_own_van",
	"skills_gun_xp", "skills_two_sources", "skills_persuade"]
## Step 5: the two skills no job earns (switch skills_two), sent after the five with job "".
const SKILLS_TWO := {"persuasion": "Persuasion", "guns": "Gun Proficiency"}
const SELFTEST_ARG := "--hood-rp-selftest="
const TITLES := {
	"scrap": ["Maintenance Trainee", "Maintenance Worker", "Maintenance Chief"],
	"trash": ["Trainee Trash Collector", "Trash Collector", "Senior Trash Collector"],
}
const WAIT := 10.0

var hood
var net: Node
var _on := false
var _levels: Array = []   # every job_levels message from the server, in order
var _engine: Array = []   # every job_skills_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("job_levels", func(d: Variant) -> void:
			if d is Dictionary:
				_levels.append((d as Dictionary).duplicate(true)))
		net.on("job_skills_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"jobcore_titles":
			return await _check_titles()
		"jobcore_scrap_board":
			return await _check_board()
		"jobcore_scrap_text":
			return _check_scrap_text()
		"jobcore_duty_opens":
			return _check_duty_opens()
		"jobcore_skills":
			return await _check_skills()
		"jobcore_skill_perk":
			return await _check_skill_perk()
		"jobcore_skill_engine":
			return await _check_skill_engine()
		"jobcore_skills_two":
			return await _check_skills_two()
	return _fail("no job core check named " + check)


func _jobs_view() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get("jobs_levels") if views is Dictionary else null
	return node if node is Object else null


func _check_scrap_text() -> Dictionary:
	var jobs := _jobs_view()
	if jobs == null:
		return _skip("no Jobs view in this loader")
	var script: Script = jobs.get_script()
	var consts: Dictionary = script.get_script_constant_map()
	var texts: Array[String] = [String((consts.get("BLURBS", {}) as Dictionary).get("scrap", "")),
		String((consts.get("HOW", {}) as Dictionary).get("scrap", "")),
		String((consts.get("HOW_REWORK", {}) as Dictionary).get("scrap", ""))]
	for tip: Variant in consts.get("CRAFT_TIPS", []):
		texts.append(String(tip))
	for text: String in texts:
		if text == "" or text.to_lower().contains("dumpster"):
			return _fail("the Maintenance text is empty or mentions dumpsters: \"%s\"" % text, {"texts": texts})
	return _pass("the Maintenance Jobs text is about crafting and repairs, no dumpsters", {"texts": texts.size()})


func _check_duty_opens() -> Dictionary:
	var jobs := _jobs_view()
	if jobs == null or not jobs.has_method(&"duty_job"):
		return _skip("no duty_job in this Jobs view")
	var duty := String(jobs.call(&"duty_job"))
	if not ["", "scrap", "trash", "taxi"].has(duty):
		return _fail("duty_job answered \"%s\"" % duty)
	return _pass("duty job is \"%s\"" % duty, {"duty": duty})


func _check_titles() -> Dictionary:
	var levels := await _ask_levels()
	if levels.is_empty():
		return _fail("no job_levels answer with levels within %d s (is job_levels on?)" % int(WAIT))
	var data := {}
	for job: String in TITLES:
		var row: Variant = levels.get(job)
		if not row is Dictionary:
			return _fail("job_levels has no %s row" % job, levels)
		var got: Array = []
		var tiers: Variant = (row as Dictionary).get("tiers")
		if tiers is Array:
			for tier: Variant in tiers:
				if tier is Dictionary:
					got.append(String((tier as Dictionary).get("title", "")))
		data[job] = got
		if got != (TITLES[job] as Array):
			return _fail("%s titles are %s, expected %s" % [job, got, TITLES[job]], data)
	for job: Variant in levels:
		var tiers2: Variant = (levels[job] as Dictionary).get("tiers") if levels[job] is Dictionary else null
		if tiers2 is Array:
			for tier: Variant in tiers2:
				if tier is Dictionary and String((tier as Dictionary).get("title", "")).contains("Recycler"):
					return _fail("%s still has a Recycler title" % job, data)
				if tier is Dictionary and String((tier as Dictionary).get("title", "")).contains("Electrician"):
					return _fail("%s still has an Electrician title (J15: Maintenance)" % job, data)
	return _pass("Maintenance and Trash Collector titles are in place", data)


func _check_board() -> Dictionary:
	var levels := await _ask_levels()
	if levels.is_empty():
		return _fail("no job_levels answer with levels within %d s (is job_levels on?)" % int(WAIT))
	var row: Variant = levels.get("scrap")
	if not row is Dictionary or not (row as Dictionary).get("board") is bool:
		return _fail("the scrap row has no board flag", {"scrap": row})
	var board: bool = bool((row as Dictionary)["board"])
	return _pass("scrap offers %s (power_grid %s)" % ["on the board" if board else "off the board",
		"off" if board else "on"], {"board": board})


func _check_skills() -> Dictionary:
	var levels := await _ask_levels()
	if levels.is_empty():
		return _fail("no job_levels answer with levels within %d s (is job_levels on?)" % int(WAIT))
	var last: Dictionary = _levels[-1]
	var curve: Array = []
	for x: Variant in (last.get("xp_for_level") if last.get("xp_for_level") is Array else []):
		curve.append(int(x))
	if curve != [0, 0, 500, 1500]:
		return _fail("xp_for_level is %s, want [0, 0, 500, 1500]" % str(last.get("xp_for_level")), last)
	var skills: Variant = last.get("skills")
	if skills is Array:   # step 5: Persuasion and Gun Proficiency (skills_two) are jobcore_skills_two's
		skills = (skills as Array).filter(func(s: Variant) -> bool:
			return not (s is Dictionary and SKILLS_TWO.has(String((s as Dictionary).get("id", "")))))
	if not skills is Array or (skills as Array).size() != SKILLS.size():
		return _fail("job_levels has no list of %d skills" % SKILLS.size(), {"skills": skills})
	var seen: Array = []
	for raw: Variant in skills:
		if not raw is Dictionary:
			return _fail("a skill is not a dictionary", {"skills": skills})
		var sk: Dictionary = raw
		var id := String(sk.get("id", ""))
		if not SKILLS.has(id) or String(sk.get("name", "")) != String(SKILLS[id][0]) \
				or String(sk.get("job", "")) != String(SKILLS[id][1]):
			return _fail("skill %s is wrong: %s" % [id, sk], {"skills": skills})
		var level := int(sk.get("level", -1))
		var xp := int(sk.get("xp", -1))
		var want := 3 if xp >= 1500 else (2 if xp >= 500 else -1)
		if xp < 0 or (want > 0 and level != want) or (want < 0 and level > 1) or (xp > 0 and level < 1):
			return _fail("%s is level %d with %d XP, off the curve" % [sk.get("name"), level, xp], sk)
		var next_want := -1 if level >= 3 else (500 if level <= 1 else 1500)
		if level >= 1 and int(sk.get("next_xp", 0)) != next_want:
			return _fail("%s next_xp %s, want %d" % [sk.get("name"), str(sk.get("next_xp")), next_want], sk)
		var row: Variant = levels.get(String(SKILLS[id][1]))
		if not row is Dictionary or not (row as Dictionary).get("skill") is Dictionary \
				or String(((row as Dictionary)["skill"] as Dictionary).get("id", "")) != id \
				or int((row as Dictionary).get("level", -1)) != level:
			return _fail("the %s job row does not carry its %s skill at level %d" % [SKILLS[id][1], id, level],
				{"row": row, "skill": sk})
		seen.append("%s %d (%d XP)" % [sk.get("name"), level, xp])
	var under: Array = skills.map(func(s: Dictionary) -> String: return String(s.get("job", "")))
	if under != ["courier", "scrap", "trash", "locksmith", "taxi"]:
		return _fail("the skills do not stand under their jobs: %s" % str(under), {"skills": skills})
	return _pass("skills: " + ", ".join(PackedStringArray(seen)), {"skills": skills})


func _check_skill_perk() -> Dictionary:
	if (await _ask_levels()).is_empty():
		return _fail("no job_levels answer with levels within %d s (is job_levels on?)" % int(WAIT))
	var skills: Variant = (_levels[-1] as Dictionary).get("skills")
	if not skills is Array or (skills as Array).is_empty():
		return _fail("job_levels carries no skills", {"skills": skills})
	var line := ""
	for raw: Variant in skills:
		var sk: Dictionary = raw if raw is Dictionary else {}
		if not sk.get("perks") is Array:
			return _fail("%s has no perks list (old server?)" % sk.get("name"), sk)
		var perks: Array = sk["perks"]
		if String(sk.get("id", "")) != "engineering":
			if not perks.is_empty():
				return _fail("%s has a perk nobody decided" % sk.get("name"), sk)
			continue
		if perks.size() != 1 or not perks[0] is Dictionary:
			return _fail("Engineering should have one perk", sk)
		var perk: Dictionary = perks[0]
		if String(perk.get("id", "")) != "street_radio" or int(perk.get("level", 0)) != 3 \
				or not String(perk.get("text", "")).contains("Engineering level 3") \
				or bool(perk.get("held", false)) != (int(sk.get("level", 0)) >= 3):
			return _fail("the street radio perk is wrong", sk)
		line = "%s (held: %s)" % [perk["text"], perk["held"]]
	if line == "":
		return _fail("no Engineering skill", {"skills": skills})
	return _pass(line, {"skills": skills})


func _check_skill_engine() -> Dictionary:
	await get_tree().create_timer(2.1, true, false, true).timeout   # the server answers one ask per 2 s
	var since := _engine.size()
	if not net.request("job_skills_selftest", {}):
		return _fail("could not ask job_skills_selftest (RP not active)")
	var waited := 0.0
	while waited < WAIT and _engine.size() == since:
		await get_tree().create_timer(0.25, true, false, true).timeout
		waited += 0.25
	if _engine.size() == since:
		return _fail("no job_skills_selftest_result within %d s (server without J36 job skills?)" % int(WAIT))
	var d: Dictionary = _engine[since]
	var names: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		names.append(String((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")], d)
	for want: String in ENGINE_CHECKS:
		if not names.has(want):
			return _fail("the server did not run " + want, d)
	return _pass("the server's skill checks all pass: " + ", ".join(PackedStringArray(names)), d)


func _check_skills_two() -> Dictionary:
	if (await _ask_levels()).is_empty():
		return _fail("no job_levels answer with levels within %d s (is job_levels on?)" % int(WAIT))
	var on := bool(net.feature_on("skills_two"))
	var skills: Array = (_levels[-1] as Dictionary).get("skills") if (_levels[-1] as Dictionary).get("skills") is Array else []
	var found := {}
	for i in skills.size():
		var sk: Dictionary = skills[i] if skills[i] is Dictionary else {}
		var id := String(sk.get("id", ""))
		if not SKILLS_TWO.has(id):
			continue
		if i < SKILLS.size():
			return _fail("%s comes before the five job skills" % id, {"skills": skills})
		var level := int(sk.get("level", -1))
		var xp := int(sk.get("xp", -1))
		var want := 3 if xp >= 1500 else (2 if xp >= 500 else (1 if xp > 0 else 0))
		if String(sk.get("name", "")) != String(SKILLS_TWO[id]) or String(sk.get("job", "?")) != "" or level != want:
			return _fail("%s is wrong: %s" % [id, sk], sk)
		found[id] = level
	if not on:
		if not found.is_empty():
			return _fail("skills_two is off but the server sent %s" % str(found.keys()), {"skills": skills})
	elif found.size() != SKILLS_TWO.size():
		return _fail("skills_two is on but only %s came" % str(found.keys()), {"skills": skills})
	var jobs := _jobs_view()
	if on and jobs != null:
		var consts: Dictionary = (jobs.get_script() as Script).get_script_constant_map()
		for id: String in SKILLS_TWO:
			if not (consts.get("LOOKS", {}) as Dictionary).has(id) or not (consts.get("SKILL_HOW", {}) as Dictionary).has(id) \
					or not (consts.get("SKILL_DOES", {}) as Dictionary).has(id):
				return _fail("the Jobs app has no look or text for " + id, {})
	var steady: Variant = Engine.get_meta(&"hood_rp_gun_steady") if Engine.has_meta(&"hood_rp_gun_steady") else null
	if not steady is Object:
		return _fail("no gun steady part (parts/gun_steady.gd)")
	var share := float((steady as Object).call(&"factor"))
	var share_want: float = 1.0 - 0.1 * int(found.get("guns", 0)) if on else 1.0
	if absf(share - share_want) > 0.001:
		return _fail("the hand sway share is %.2f, want %.2f" % [share, share_want], {"found": found})
	return _pass(("Persuasion %d, Gun Proficiency %d, sway x%.1f" % [int(found["persuasion"]), int(found["guns"]), share])
		if on else "skills_two is off: neither skill is sent, the game's own sway", {"found": found, "on": on})


## Asks the server for our levels and waits for the answer: the levels dictionary, or {} (none, or the feature off).
func _ask_levels() -> Dictionary:
	await get_tree().create_timer(1.1, true, false, true).timeout   # the server answers one ask per second
	var before := _levels.size()
	if not net.request("job_levels_get", {}):
		return {}
	var waited := 0.0
	while _levels.size() == before and waited < WAIT:
		await get_tree().create_timer(0.25, true, false, true).timeout
		waited += 0.25
	if _levels.size() == before:
		return {}
	var last: Dictionary = _levels[-1]
	var levels: Variant = last.get("levels")
	return levels if levels is Dictionary else {}


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
