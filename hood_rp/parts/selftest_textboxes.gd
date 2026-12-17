extends Node
## Tester check for parts/text_boxes.gd (J86), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE).
## Same shape as parts/selftest_npcexits.gd. Inert for players: it only answers run_check() in a game started with
## --hood-rp-selftest.
##
##   textbox_no_menu   a new LineEdit, TextEdit and SpinBox's inner box lose the engine's right click menu on entering
##                     the tree and keep their keyboard shortcuts; so does the amount box of the bank clerk's DEPOSIT
##                     window, opened here on this client only (nothing is sent). A right click on that box opens no
##                     menu and leaves the window open and the text alone.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["textbox_no_menu"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WINDOW := &"hood_rp_teller"
const OPEN_WAIT := 3.0
const SETTLE := 0.8           # the window's opening animation
const TYPED := "25"

var hood
var net: Node
var _on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _result("skip", "not a selftest run")
	match check:
		"textbox_no_menu":
			return await _check_no_menu()
	return _result("fail", "no check named %s" % check)


func _check_no_menu() -> Dictionary:
	var problems: Array[String] = _scratch_problems()
	var banker: Object = Engine.get_meta(&"hood_rp_banker") if Engine.has_meta(&"hood_rp_banker") else null
	if banker == null:
		problems.append("views/banker.gd is not loaded: no real box to look at")
		return _result("fail", "; ".join(problems))
	# the server's own message, handed over here: the window opens and nothing is sent
	banker.call(&"_on_amount", {"dir": "deposit", "pocket": banker.get(&"_pocket"), "vault": banker.get(&"_vault")})
	var waited := 0.0
	while waited < OPEN_WAIT and not bool(banker.call(&"amount_open")):
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	await get_tree().create_timer(SETTLE).timeout
	var found: Variant = banker.get(&"_field")
	var reached := false
	if not bool(banker.call(&"amount_open")) or not is_instance_valid(found) or not found is LineEdit:
		problems.append("the DEPOSIT window did not open with its amount box")
	else:
		var field: LineEdit = found
		problems.append_array(_box_problems("the DEPOSIT amount box", field))
		field.text = TYPED
		var heard: Array[bool] = [false]
		var listen := func(event: InputEvent) -> void:
			if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
				heard[0] = true
		field.gui_input.connect(listen)
		_right_click(field)
		await get_tree().create_timer(0.4).timeout
		reached = heard[0]
		if not bool(banker.call(&"amount_open")):
			problems.append("a right click on the amount box closed its window")
		if is_instance_valid(field):
			field.gui_input.disconnect(listen)
			if field.is_menu_visible():
				problems.append("a right click on the amount box opened the engine's menu")
			if field.text != TYPED:
				problems.append("a right click changed the amount to \"%s\"" % field.text)
	hood.ui.close(WINDOW)
	var data := {"click_reached_box": reached}
	if not problems.is_empty():
		return _result("fail", "; ".join(problems), data)
	return _result("pass", "no engine menu on a new LineEdit, TextEdit and SpinBox, nor on the DEPOSIT box (right click %s)"
		% ("reached it, nothing happened" if reached else "did not reach it in this run, the setting is off"), data)


## New boxes, put in the tree and freed again.
func _scratch_problems() -> Array[String]:
	var out: Array[String] = []
	var holder := Control.new()
	holder.visible = false
	var line := LineEdit.new()
	var area := TextEdit.new()
	var spin := SpinBox.new()
	if not line.context_menu_enabled or not area.context_menu_enabled or not spin.get_line_edit().context_menu_enabled:
		out.append("a box outside the tree already has its menu off: this check proves nothing")
	holder.add_child(line)
	holder.add_child(area)
	holder.add_child(spin)
	add_child(holder)
	out.append_array(_box_problems("a new LineEdit", line))
	out.append_array(_box_problems("a new TextEdit", area))
	out.append_array(_box_problems("a new SpinBox's box", spin.get_line_edit()))
	remove_child(holder)
	holder.free()
	return out


func _box_problems(what: String, box: Control) -> Array[String]:
	var out: Array[String] = []
	if bool(box.get(&"context_menu_enabled")):
		out.append("%s still has the engine's right click menu" % what)
	if not bool(box.get(&"shortcut_keys_enabled")):
		out.append("%s lost its keyboard shortcuts" % what)
	return out


## A right click in the middle of `box`, pushed into its viewport like the player's mouse.
func _right_click(box: Control) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.pressed = true
	down.position = box.get_global_transform_with_canvas() * (box.size * 0.5)
	down.global_position = down.position
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	box.get_viewport().push_input(down, true)
	box.get_viewport().push_input(up, true)


func _result(status: String, detail: String, data: Variant = {}) -> Dictionary:
	return {"status": status, "detail": detail, "data": data}
