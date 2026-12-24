## HOOD RP (hood_rp mod.json, docs/job_rows.md): one of the player's other jobs in the phone's Jobs app, under the one in front.
## A press puts it in front, where its steps and CANCEL JOB are.
func __hood_rp_other_job(job: Dictionary) -> Control:
	var btn := _make_text_button("%s  %s" % [String(job.get("title", "Job")), GameState.format_money(int(job.get("pay", 0)))])
	btn.name = "RPJob_%d" % int(job.get("uid", 0))
	btn.custom_minimum_size = Vector2(0, 40)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.pressed.connect(func() -> void: Jobs.__hood_rp_ask("show", int(job.get("uid", 0))))
	return btn
