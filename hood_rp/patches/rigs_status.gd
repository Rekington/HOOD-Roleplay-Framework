## HOOD RP (hood_rp mod.json, rack rigs): a machine that shares its home or shop with better ones says so on its status line
## ("Half, 2 earn more here"), from parts/rigs.gd. MIT License, Copyright (c) 2026 Rekington.
var __rpc_rs = Engine.get_meta(&"hood_rp_rigs") if Engine.has_meta(&"hood_rp_rigs") else null
if __rpc_rs != null and is_instance_valid(__rpc_rs):
	var __rpc_rl := String(__rpc_rs.status_of(self))
	if __rpc_rl != "":
		return __rpc_rl
