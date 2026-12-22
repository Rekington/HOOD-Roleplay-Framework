extends Node
## The city's own date on this client (feature `city_date`; server modules/city_date.gd, docs/city_date.md). MIT, by Rekington.
## Hands the server's shared value `city_date` to ../city_date.gd, which every screen asks for its dates, and puts that
## script in Engine meta `hood_rp_city_date` for the game's own two lines (patches in mod.json: the stores' sales log and
## the Mission Planner). On a server that isn't ours, or after leaving, there is no value: every screen reads as before.

const SHARE_KEY := "city_date"
const META := &"hood_rp_city_date"

var hood
var net: Node
var CD: GDScript


func setup(hood_in, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	CD = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
	Engine.set_meta(META, CD)
	CD.use(net.shared(SHARE_KEY, {}))
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE_KEY:
			CD.use(value))
	net.active_changed.connect(func(on: bool) -> void:
		CD.use(net.shared(SHARE_KEY, {}) if on else {}))
