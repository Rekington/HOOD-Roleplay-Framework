## docs/job_rows.md: any job of theirs, not only the one in front.
var __rp_job := __hood_rp_job(player, uid)
return _step_of(__rp_job) if not __rp_job.is_empty() and int(__rp_job.get("step", 0)) == step_index else {}
