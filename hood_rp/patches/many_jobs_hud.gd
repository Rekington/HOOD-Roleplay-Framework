## HOOD RP (hood_rp mod.json, docs/job_rows.md): the HUD's quest list, the most urgent job first and never longer than the screen
## has room for (parts/job_rows.gd hud_order). The Quests tab keeps every row.
func __hood_rp_order(quests: Array[Dictionary]) -> Array[Dictionary]:
	var part: Variant = Engine.get_meta(&"hood_rp_job_rows") if Engine.has_meta(&"hood_rp_job_rows") else null
	if not part is Object or not is_instance_valid(part) or not (part as Object).has_method(&"hud_order"):
		return quests
	var out: Array[Dictionary] = []
	for quest: Variant in (part as Object).call(&"hud_order", quests):
		if quest is Dictionary:
			out.append(quest)
	return out
