extends SceneTree
## Dev check: are the volume sliders really saved and restored?
## Saves odd volume values, puts the defaults back, loads the file again and reads the volume
## of every sound bus. Works on a THROW-AWAY settings folder, never on the player's real one:
##   APPDATA=<some empty temp folder> godot --headless --path . -s tools/dev/settings_roundtrip.gd
## (it refuses to run when APPDATA is not redirected). Prints [vol] lines and PASS / FAIL.


func _initialize() -> void:
	await process_frame
	await process_frame
	var s: Node = root.get_node("Settings")
	var dir := OS.get_user_data_dir()
	if not OS.has_environment("SETTINGS_TEST") or dir.findn(OS.get_environment("SETTINGS_TEST")) < 0:
		print("[vol] REFUSED: user folder is ", dir, " - set APPDATA to a temp folder and SETTINGS_TEST to a part of its name")
		quit(1)
		return
	print("[vol] user folder: ", dir)
	var want := {"master_volume": 0.33, "music_volume": 0.21, "sfx_volume": 0.47, "radio_volume": 1.1, "voice_volume": 1.6}
	var defaults := {}
	for k: String in want:
		defaults[k] = s.get(k)
		s.set(k, want[k])
	s.call("save_settings")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
	var ok := saved is Dictionary
	for k: String in want:
		var got := float((saved as Dictionary).get(k, -1.0)) if saved is Dictionary else -1.0
		print("[vol] in the file   %-14s %.2f (wanted %.2f)" % [k, got, want[k]])
		ok = ok and is_equal_approx(got, float(want[k]))
		s.set(k, defaults[k])   # as if the game was closed and started again
	s.call("apply_graphics")
	print("[vol] defaults      Master %.1f dB  Music %.1f  SFX %.1f  Radio %.1f  Voice %.1f" % _buses())
	s.call("load_settings")
	s.call("apply_graphics")
	var b := _buses()
	print("[vol] after restart Master %.1f dB  Music %.1f  SFX %.1f  Radio %.1f  Voice %.1f" % b)
	var expect := [linear_to_db(0.33), linear_to_db(0.21 * 0.55), linear_to_db(0.47), linear_to_db(1.1 * 0.6), linear_to_db(1.6) + 4.0]
	print("[vol] expected      Master %.1f dB  Music %.1f  SFX %.1f  Radio %.1f  Voice %.1f" % expect)
	for i in 5:
		ok = ok and absf(float(b[i]) - float(expect[i])) < 0.05
	# UI and Ambience follow the "Sound effects" slider because they send into the SFX bus
	for bus: String in ["UI", "Ambience"]:
		var send := String(AudioServer.get_bus_send(AudioServer.get_bus_index(bus)))
		print("[vol] bus %-8s sends to %s" % [bus, send])
		ok = ok and send == "SFX"
	print("[vol] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _buses() -> Array:
	var out: Array = []
	for bus: String in ["Master", "Music", "SFX", "Radio", "Voice"]:
		var i := AudioServer.get_bus_index(bus)
		out.append(AudioServer.get_bus_volume_db(i) if i >= 0 else -999.0)
	return out
