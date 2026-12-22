extends Node
## Gun Proficiency (step 5, F9.1, server switch `skills_two`; docs/job_skills.md). Client side, MIT, by Rekington.
##
## The server keeps the skill and its level (hood_rp_server modules/job_levels.gd, `job_levels` message, skill "guns").
## This part only shows it: the game's own hand sway of the held gun in first person (HandHolder.sway_amount, the hand
## lagging behind the mouse) is GUN_SWAY_LESS less a level, so 0.7 of it at level 3. It is a look only: the game's
## rounds always fly to the crosshair, so aim itself is never changed here. With the switch off, a level 0 or no
## answer, the game's own sway stands.
##
## For the tester (parts/selftest_jobcore.gd): Engine.get_meta(&"hood_rp_gun_steady") is this node: level, factor().

const META := &"hood_rp_gun_steady"
const FEATURE := "skills_two"
const SKILL := "guns"
## data/job_skills.gd GUN_SWAY_LESS on the server: the sway this much less a level.
const GUN_SWAY_LESS := 0.1
const TOP := 3
## The hand's own sway before we touched it, kept on the hand node.
const BASE_META := &"hood_rp_sway_base"
const EVERY := 1.0   # seconds between looks at the hand (a new body after a respawn has a new hand)

var hood
var net: Node
var level := 0
var _wait := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("job_levels", _on_levels)
	net.active_changed.connect(func(_on: bool) -> void:
		if not net.active:
			level = 0
			_apply())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on_levels(data: Variant) -> void:
	level = 0
	var skills: Variant = (data as Dictionary).get("skills") if data is Dictionary else null
	if skills is Array:
		for raw: Variant in skills:
			if raw is Dictionary and String((raw as Dictionary).get("id", "")) == SKILL:
				var got: Variant = (raw as Dictionary).get("level", 0)
				level = clampi(int(got), 0, TOP) if got is int or got is float else 0
	_apply()


## The share of the game's own sway this level keeps: 1.0 at level 0 or with the switch off, 0.7 at level 3.
func factor() -> float:
	if net == null or not net.feature_on(FEATURE):
		return 1.0
	return 1.0 - GUN_SWAY_LESS * clampi(level, 0, TOP)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	_apply()


## Sets the local player's hand sway from its own first value and factor(); puts it back at 1.0.
func _apply() -> void:
	var me: Variant = UIManager.local_player if UIManager != null else null
	if not is_instance_valid(me) or not me is Node:
		return
	var hand := (me as Node).get(&"hand") as Node
	if hand == null or not is_instance_valid(hand) or not &"sway_amount" in hand:
		return
	if not hand.has_meta(BASE_META):
		hand.set_meta(BASE_META, float(hand.get(&"sway_amount")))
	var want := float(hand.get_meta(BASE_META)) * factor()
	if not is_equal_approx(float(hand.get(&"sway_amount")), want):
		hand.set(&"sway_amount", want)
