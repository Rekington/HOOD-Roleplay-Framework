## HOOD RP (hood_rp mod.json, F12.3 the first hours): the rows of the first hours for QuestLog.tracker_quests, from
## parts/first_hours.gd (Engine meta hood_rp_first_hours). Without that part (not an RP client) there are none.
func __hood_rp_first_hours_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var part: Variant = Engine.get_meta(&"hood_rp_first_hours") if Engine.has_meta(&"hood_rp_first_hours") else null
	if not part is Object or not is_instance_valid(part) or not (part as Object).has_method(&"tracker_rows"):
		return out
	for row: Variant in (part as Object).call(&"tracker_rows"):
		if row is Dictionary:
			out.append(row)
	return out
