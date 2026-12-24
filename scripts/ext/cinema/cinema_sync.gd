class_name CinemaSync
extends RefCounted
## The Snow Globe Picture House (cinema seat): the RULES. Which film names are allowed, where films are looked
## for on this PC, and the small clock maths that keeps every friend's screen on the same second.
## Only a film's file NAME and the film clock ever travel over the network - never the file itself.

const BUILTIN := "Snow Globe Reel.ogv"            # the tiny test film that ships inside the game
const BUILTIN_PATH := "res://assets/movies/snow_globe_reel.ogv"
const MAX_NAME := 96
const MAX_FILMS := 60
const MAX_LEN := 6.0 * 3600.0     # longest film we accept: 6 hours
const DRIFT := 1.5                # a picture more than this many seconds off jumps to the host's second
const SOFT := 0.15                # smaller gaps are closed gently by playing a little faster / slower
const RESYNC := 4.0               # while a film runs the host re-sends the clock this often
const JUMP := 10.0                # the << and >> buttons

# The host decides these; every friend holds a copy (state / apply_state in cinema_ext.gd).
static var film := ""             # file name only, never a path ("" = projector resting)
static var playing := false
static var pos := 0.0             # film second at the moment _at_ms
static var length := 0.0          # host only: length of the loaded film in seconds (0 = not known yet)
static var serial := 0            # goes up on every change
static var _at_ms := 0


## A film name we accept from a list, a click, a save or the network: a plain file name ending in .ogv.
static func name_ok(n: String) -> bool:
	if n.is_empty() or n.length() > MAX_NAME or n.begins_with(".") or n.begins_with(" "):
		return false
	for bad: String in ["/", "\\", "..", ":", "*", "?", "\"", "<", ">", "|"]:
		if n.contains(bad):
			return false
	for i in n.length():
		var c := n.unicode_at(i)
		if c < 32 or c == 127:
			return false
	return n.to_lower().ends_with(".ogv") and n.length() > 4


## The movies folders on THIS PC. Players put films in "movies" next to the game, or in the user folder.
## `-- --cinema-dir PATH` (test runs only) uses that one folder instead, so two test windows on one PC can
## have different films.
static func folders() -> Array[String]:
	var out: Array[String] = []
	var args := OS.get_cmdline_user_args()
	var i := args.find("--cinema-dir")
	if i >= 0 and i + 1 < args.size():
		out.append(String(args[i + 1]).replace("\\", "/"))
		return out
	out.append(OS.get_executable_path().get_base_dir().replace("\\", "/").path_join("movies"))
	out.append(ProjectSettings.globalize_path("user://movies").replace("\\", "/"))
	if not OS.has_feature("template"):
		# running from the project (not the exported game): the project's own "movies" folder too
		out.append(ProjectSettings.globalize_path("res://movies").replace("\\", "/"))
	return out


## Every film this PC can show, sorted, the built-in test reel first.
static func list_films() -> Array[String]:
	var out: Array[String] = [BUILTIN]
	for f: String in folders():
		var d := DirAccess.open(f)
		if d == null:
			continue
		for fn: String in d.get_files():
			if out.size() >= MAX_FILMS:
				break
			if name_ok(fn) and not out.has(fn) and fn != BUILTIN:
				out.append(fn)
	var rest := out.slice(1)
	rest.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	var res: Array[String] = [BUILTIN]
	res.append_array(rest)
	return res


## Full path of a film on this PC, or "" when this PC does not have it (or the name breaks a rule).
## The path is always <one of the movies folders>/<plain file name>, so it cannot point anywhere else.
static func resolve(n: String) -> String:
	if not name_ok(n):
		return ""
	if n == BUILTIN:
		return BUILTIN_PATH
	for f: String in folders():
		var p := f.path_join(n)
		if p.get_base_dir().simplify_path() != f.simplify_path():
			continue
		if FileAccess.file_exists(p):
			return p
	return ""


## Opens a checked film as a video stream. The built-in reel is a game resource (res://); a player's own film
## is opened by its file path from the checked movies folder - the ONE place where the game reads a file
## from outside res://. Nothing from the network or user:// is ever loaded as a Resource.
static func open_stream(n: String) -> VideoStream:
	var p := resolve(n)
	if p == "":
		return null
	if p == BUILTIN_PATH:
		return load(BUILTIN_PATH) as VideoStream if ResourceLoader.exists(BUILTIN_PATH) else null
	var vs := VideoStreamTheora.new()
	vs.file = p
	return vs


## Short title for signs: no ".ogv", underscores as spaces.
static func title(n: String) -> String:
	var t := n.get_basename().replace("_", " ").strip_edges()
	return t if t.length() <= 34 else t.substr(0, 32) + ".."


# ======================================================================== the film clock
static func now_ms() -> int:
	return Time.get_ticks_msec()


## Where the film should be right now.
static func now_pos() -> float:
	return expected(pos, playing, float(now_ms() - _at_ms) / 1000.0, length)


## Film second after `elapsed` real seconds, from a known second; never below 0, never past the end (when known).
static func expected(from: float, run: bool, elapsed: float, film_len: float) -> float:
	var p := from + (maxf(elapsed, 0.0) if run else 0.0)
	if film_len > 0.0:
		p = minf(p, film_len)
	return maxf(p, 0.0)


## True when a screen showing `local` should jump to `want`.
static func needs_seek(local: float, want: float, tol: float = DRIFT) -> bool:
	return absf(local - want) > tol


## Playback speed that closes a small gap: behind (off < 0) plays a bit faster, ahead plays a bit slower.
static func nudge(off: float) -> float:
	if absf(off) <= SOFT:
		return 1.0
	return clampf(1.0 - off * 0.3, 0.9, 1.1)


## Second after pressing << or >>.
static func jumped(from: float, delta: float, film_len: float) -> float:
	var p := maxf(from + delta, 0.0)
	if film_len > 0.0:
		p = minf(p, maxf(film_len - 1.0, 0.0))
	return p


## Sets the clock: film second `p`, counted from now.
static func set_clock(p: float, run: bool) -> void:
	pos = clampf(p, 0.0, MAX_LEN)
	playing = run
	_at_ms = now_ms()
	serial += 1


static func reset() -> void:
	film = ""
	length = 0.0
	set_clock(0.0, false)


## Rule checks (cinema_ext.gd selftest).
static func selftest() -> Array:
	var f: Array = []
	for good: String in ["Snow Globe Reel.ogv", "my film.ogv", "Holiday_2026.OGV", "a.ogv"]:
		if not name_ok(good):
			f.append("name refused but fine: " + good)
	for bad: String in ["", ".ogv", "../secret.ogv", "a/b.ogv", "a\\b.ogv", "C:film.ogv", "film.mp4", "film.ogv.exe",
			".hidden.ogv", "x..ogv", "tab\there.ogv", "res.tres", "user.ogv/", "a".repeat(120) + ".ogv"]:
		if name_ok(bad):
			f.append("name allowed but bad: " + bad.substr(0, 40))
	if resolve("../project.godot") != "" or resolve("nothing_here_12345.ogv") != "":
		f.append("resolve found a file it must not")
	if resolve(BUILTIN) != BUILTIN_PATH:
		f.append("built-in reel not found")
	if not is_equal_approx(expected(10.0, true, 2.5, 0.0), 12.5):
		f.append("clock: playing film does not move on")
	if not is_equal_approx(expected(10.0, false, 2.5, 0.0), 10.0):
		f.append("clock: paused film moves")
	if not is_equal_approx(expected(9.0, true, 5.0, 10.0), 10.0):
		f.append("clock: runs past the end")
	if not is_equal_approx(expected(3.0, true, -4.0, 10.0), 3.0):
		f.append("clock: goes back on a negative gap")
	if needs_seek(5.0, 5.4) or not needs_seek(5.0, 7.0) or not needs_seek(7.0, 5.0):
		f.append("drift check wrong")
	if nudge(0.05) != 1.0 or nudge(-0.5) <= 1.0 or nudge(0.5) >= 1.0 or nudge(-9.0) > 1.1 or nudge(9.0) < 0.9:
		f.append("soft catch-up speed wrong")
	if not is_equal_approx(jumped(3.0, -10.0, 100.0), 0.0) or not is_equal_approx(jumped(95.0, 10.0, 100.0), 99.0) \
			or not is_equal_approx(jumped(20.0, 10.0, 0.0), 30.0):
		f.append("jump maths wrong")
	return f
