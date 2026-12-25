extends ScrollContainer
## A scrolling part of one of our windows that never lets the window grow past the screen: whatever stands below it
## (the CREATE CHARACTER button) stays in view on every screen size and UI scale. The loader's ModWindow only grows.
## It sits in a sub-folder so the client never loads it as a screen of its own.
##
##   var fit = load(<views>/intros/fit_scroll.gd).new()
##   box.add_child(fit)            # box: the window's content
##   fit.watch(window)
##   fit.inner.add_child(...)      # what scrolls

const EDGE := 24.0             # px kept free above and below the window together
const LEAST := 96.0            # px, so there is always something to scroll

var inner := VBoxContainer.new()
var _window: Control
var _queued := false


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true          # Tab brings the next field into view
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 8)
	add_child(inner)


func watch(window: Node) -> void:
	_window = window as Control
	if _window == null:
		return
	_window.resized.connect(fit)
	inner.minimum_size_changed.connect(fit)
	var panel := _panel()
	if panel != null:
		panel.minimum_size_changed.connect(fit)
	fit()


func fit() -> void:
	if _queued:
		return
	_queued = true
	_fit.call_deferred()


func _panel() -> Control:
	return _window.get_node_or_null(^"Center/Panel") as Control if is_instance_valid(_window) else null


func _fit() -> void:
	_queued = false
	var panel := _panel()
	if panel == null or not is_inside_tree():
		return
	var rest: float = panel.get_combined_minimum_size().y - custom_minimum_size.y   # title, message, button, borders
	var room: float = maxf(LEAST, _window.size.y - rest - EDGE)
	var want: float = minf(inner.get_combined_minimum_size().y, room)
	if not is_equal_approx(want, custom_minimum_size.y):
		custom_minimum_size.y = want
