## HOOD RP (hood_rp mod.json, newspaper): double-clicking a Herald in your pockets opens it. MIT License, Copyright (c) 2026 Rekington.
var __hnp = Engine.get_meta(&"hood_rp_newspaper") if Engine.has_meta(&"hood_rp_newspaper") else null
if __hnp != null and is_instance_valid(__hnp) and _player != null and not _storage_mode() and __hnp.open_slot(index):
	return
var __hps = Engine.get_meta(&"hood_rp_desk_printer") if Engine.has_meta(&"hood_rp_desk_printer") else null   # a printed sheet
if __hps != null and is_instance_valid(__hps) and _player != null and not _storage_mode() and __hps.open_slot(index):
	return
var __hhk = Engine.get_meta(&"hood_rp_herald_key") if Engine.has_meta(&"hood_rp_herald_key") else null   # herald_smallads: the folded note
if __hhk != null and is_instance_valid(__hhk) and _player != null and not _storage_mode() and __hhk.open_slot(index):
	return
