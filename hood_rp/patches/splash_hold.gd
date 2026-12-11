## HOOD RP (hood_rp mod.json): the game's "made by AOZ" card hands over to the HOOD RP splash (parts/splash.gd) before
## it lets the city load start, the same way it already waits for the mod loader's own splash. The splash calls
## _finish again when it ends, and the card then hands over as usual. Without this the splash ran on top of the city
## load, which stalls the main thread for seconds, so it stuttered and skipped.
var __rp_splash = Engine.get_meta(&"hood_rp_splash_play") if Engine.has_meta(&"hood_rp_splash_play") else null
if not _done and not has_meta(&"hood_rp_splash") and __rp_splash is Callable and (__rp_splash as Callable).is_valid():
	set_meta(&"hood_rp_splash", true)
	if _timeline != null and _timeline.is_valid():
		_timeline.kill()
	set_process_input(false)
	(__rp_splash as Callable).call(self, _finish)
	return
