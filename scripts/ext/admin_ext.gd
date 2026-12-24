class_name AdminExt
extends RefCounted
## Feature seat "admin": the owner's own control panel (F10). Only the HOST of a game, and only on a PC that has
## the owner's key file user://admin.key, gets it. Friends' PCs have no file, so a friend who hosts gets nothing.
## Files: scripts/ext/admin/ - admin_panel.gd (the panel), admin_do.gd (what each button does, host only),
## admin_shots.gd (the picture tour `--shot ext_admin`).
##
## Network: no new request word and no new message. Every button runs the host's own functions (the same ones
## Game._handle uses) and the normal sync tells the friends. The one thing the host cannot do with the old
## messages is move a friend ("bring to me"): that rides on the plug-in board's existing host -> friends state
## message (seat "admin": {"n": number, "tp": {peer: [x, y, z]}}); a friend only ever moves ITSELF when its own
## id is in it. Friends can never send it (the board message is host-only) and the seat has no handle().

## false = the game behaves exactly as if this feature did not exist.
const ON := true

const KEY_FILE := "user://admin.key"
const TEST_FLAG := "--admin-test"

## Host: friends to move ("bring to me"), sent once through the board message, then cleared.
static var _tp: Dictionary = {}
static var _tp_n := 0
## Friend: the last move number already done (so a repeat of the same message moves nobody twice).
static var _tp_seen := 0


## The rule, as a plain function the unit tests can check: host + (key file, or the test flag in a debug build).
static func allowed(is_host: bool, has_key: bool, has_flag: bool, debug_build: bool) -> bool:
	if not is_host:
		return false
	return has_key or (has_flag and debug_build)


## Only file_exists - nothing is ever read or loaded from user://.
## `--admin-nokey` (debug builds only) pretends the file is missing, to test a friend's PC on the owner's PC.
static func key_present() -> bool:
	if OS.is_debug_build() and OS.get_cmdline_user_args().has("--admin-nokey"):
		return false
	return FileAccess.file_exists(KEY_FILE)


static func flag_present() -> bool:
	return OS.get_cmdline_user_args().has(TEST_FLAG)


## "Host" = this PC really hosts the session (Net.hosting; a joining friend's world is built before it connects,
## when Net.is_host() alone would still say true).
static func is_admin() -> bool:
	return allowed(Net.hosting and Net.is_host(), key_present(), flag_present(), OS.is_debug_build())


## Build the place. Called once per world - BEFORE the game starts hosting or joining, so here only the key
## (or the debug test flag) is checked. No key = no node at all. Whether this PC hosts is checked again on
## every F10 press and every button (is_admin).
static func build(root: Node3D) -> void:
	if not allowed(true, key_present(), flag_present(), OS.is_debug_build()):
		return
	var p := AdminPanel.new()
	p.name = "AdminPanel"
	root.add_child(p)
	print("[admin] panel ready (F10)")


## Host -> friends: the seat state carries only pending "bring to me" moves.
static func state() -> Dictionary:
	if _tp.is_empty():
		return {}
	return {"n": _tp_n, "tp": _tp.duplicate()}


## Friend side: move my own player if the host asked for it. Never trust it: types and ranges are checked.
static func apply_state(d: Dictionary) -> void:
	if Net.is_host() or d.is_empty():
		return
	var nv: Variant = d.get("n", 0)
	var n := int(nv) if (nv is int or nv is float) else 0
	if n <= _tp_seen:
		return
	var tv: Variant = d.get("tp", {})
	if not tv is Dictionary:
		return
	var mine: Variant = (tv as Dictionary).get(str(Net.my_id()))
	if not mine is Array or (mine as Array).size() != 3:
		return
	var a: Array = mine
	for c in a:
		if not (c is float or c is int):
			return
	var pos := Vector3(float(a[0]), float(a[1]), float(a[2]))
	if not pos.is_finite() or absf(pos.x) > 4000.0 or absf(pos.z) > 4000.0 or pos.y < -200.0 or pos.y > 600.0:
		return
	_tp_seen = n
	AdminDo.place_local(pos)
	print("[admin] the host moved me to %s" % str(pos.snapped(Vector3.ONE * 0.1)))


## Host: queue a friend's move and send it with the next board flush; cleared again a moment later.
static func send_move(peer: int, pos: Vector3, tree: SceneTree) -> void:
	_tp_n += 1
	_tp[str(peer)] = [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)]
	Game.ext_sync("admin")
	var n := _tp_n
	tree.create_timer(1.5).timeout.connect(func() -> void:
		if _tp_n == n:
			_tp.clear())


## Rule checks for the unit tests: a list of failure texts, empty = all good.
static func selftest() -> Array:
	var fails: Array = []
	if allowed(true, false, false, true):
		fails.append("host without key file or flag counted as admin")
	if allowed(false, true, true, true):
		fails.append("a friend (client) counted as admin")
	if allowed(true, false, true, false):
		fails.append("the test flag counted in a release build")
	if not allowed(true, true, false, false):
		fails.append("host with the key file was not admin in a release build")
	if not allowed(true, false, true, true):
		fails.append("the test flag did not work in a debug build")
	# the friend side refuses junk (and the host never moves itself from a state)
	var keep := _tp_seen
	apply_state({"n": "x", "tp": 5})
	apply_state({"n": 999999, "tp": {"1": ["a", 0, 0]}})
	apply_state({"n": 999999, "tp": {"1": [1e30, 0.0, 0.0]}})
	if _tp_seen != keep:
		fails.append("apply_state took a bad move")
	if not state().is_empty() and _tp.is_empty():
		fails.append("state not empty with nothing to send")
	return fails


## Screenshot helper: `--shot ext_admin` lands here.
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await AdminShots.run(mode, main, player)
