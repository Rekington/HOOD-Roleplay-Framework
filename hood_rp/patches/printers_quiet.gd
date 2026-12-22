## HOOD RP (hood_rp mod.json, printers): no green "+$1" pop and no printing sound from money printers while we are
## on a HOOD RP server (the server's slow printer pass sends none either: hood_rp_server/modules/printers.gd).
## MIT License, Copyright (c) 2026 Rekington.
var __rpn_pq = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpn_pq != null and is_instance_valid(__rpn_pq) and __rpn_pq.active:
	return
