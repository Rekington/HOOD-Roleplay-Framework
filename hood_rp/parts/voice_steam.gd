extends Node
## Steam voice for HOOD RP voice (parts/voice.gd): capture, compress and decode through the game's own GodotSteam.
## By Rekington. All rights reserved (private test build, see LICENSE). Design: docs/research/voice_radio_admin.md, part A 1.1.
##
## Every Steam call of the voice feature is in this file, made with Steam.call(&"name", ...) after Steam.has_method:
## a GodotSteam update that renames a method or changes its arguments then only turns voice off (listen only), it
## never stops a script from loading. The game pumps Steam's callbacks itself (net_manager.gd Steam.run_callbacks).
##
## parts/voice.gd makes its own copy of this script. hood_rp main.gd lists it in NOT_PIECES, so it is never loaded as a
## piece; setup() stays so a stray piece copy would only sit idle.
##
## Steam methods used (GodotSteam, HOOD 0.14.38 libgodotsteam): startVoiceRecording, stopVoiceRecording, getVoice
## (dict result, voice_data or buffer, size or written), decompressVoice (voice, [size,] sample rate; dict result,
## uncompressed or decompressed or buffer, size). Net.steam_available() (net_manager.gd).

const RESULT_OK := 0            # Steam VOICE_RESULT_OK
const READS_PER_CALL := 4       # getVoice calls per read(), each returns what Steam had buffered
const NEEDED := [&"startVoiceRecording", &"stopVoiceRecording", &"getVoice", &"decompressVoice"]

var recording := false
var _decode_args := -1          # decompressVoice argument count, read once


func setup(_hood, _net) -> void:
	set_process(false)   # the piece copy: nothing to do


## Steam runs, is logged in, and has every voice method we use.
func available() -> bool:
	if not ClassDB.class_exists(&"Steam"):
		return false
	if not Net.has_method(&"steam_available") or not bool(Net.call(&"steam_available")):
		return false
	for method: StringName in NEEDED:
		if not Steam.has_method(method):
			return false
	return true


func start() -> void:
	if recording:
		return
	Steam.call(&"startVoiceRecording")
	recording = true


func stop() -> void:
	if not recording:
		return
	Steam.call(&"stopVoiceRecording")
	recording = false


## Compressed voice Steam has ready (empty while silent). Steam keeps returning buffered data briefly after stop().
func read() -> PackedByteArray:
	var out := PackedByteArray()
	for i in READS_PER_CALL:
		var r: Variant = Steam.call(&"getVoice")
		if not r is Dictionary:
			break
		var d := r as Dictionary
		if int(d.get("result", -1)) != RESULT_OK:
			break
		var buf := _bytes(d, ["voice_data", "buffer", "data"])
		var size := _size(d, buf)
		if size <= 0:
			break
		out.append_array(buf if size >= buf.size() else buf.slice(0, size))
	return out


## Mono frames at `rate` Hz (both channels the same) from one Steam voice payload; empty on any failure.
func decode(data: PackedByteArray, rate: int) -> PackedVector2Array:
	var frames := PackedVector2Array()
	if data.is_empty():
		return frames
	if _decode_args < 0:
		_decode_args = Steam.get_method_argument_count(&"decompressVoice") if Steam.has_method(&"decompressVoice") else 0
	var r: Variant
	if _decode_args >= 3:
		r = Steam.call(&"decompressVoice", data, data.size(), rate)
	elif _decode_args == 2:
		r = Steam.call(&"decompressVoice", data, rate)
	else:
		return frames
	if not r is Dictionary:
		return frames
	var d := r as Dictionary
	if int(d.get("result", -1)) != RESULT_OK:
		return frames
	var pcm := _bytes(d, ["uncompressed", "decompressed", "buffer", "data"])
	var size := mini(_size(d, pcm), pcm.size())
	var n := size >> 1
	frames.resize(n)
	for i in n:
		var s := float(pcm.decode_s16(i * 2)) / 32768.0
		frames[i] = Vector2(s, s)
	return frames


func _bytes(d: Dictionary, keys: Array) -> PackedByteArray:
	for key: String in keys:
		var v: Variant = d.get(key)
		if v is PackedByteArray:
			return v
	return PackedByteArray()


## The used length of `buf`: "size", then "written", else the whole buffer.
func _size(d: Dictionary, buf: PackedByteArray) -> int:
	for key: String in ["size", "written"]:
		var v: Variant = d.get(key)
		if v is int or v is float:
			return mini(int(v), buf.size())
	return buf.size()
