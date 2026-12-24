class_name RaceRules
extends RefCounted
## The rules of the race events as plain functions (no nodes, no network), so they can be checked
## by RacingExt.selftest(): who wins, what is paid, which reported times the host believes.

# what a racer ended as
const NONE := 0
const FINISHED := 1
const JUMPED := 2    # left before the green light
const DNF := 3       # left the car, left the game or ran out of time

# prize table, integer cents (paid into the ranch wallet by the host)
const PRIZE_WIN := 12000      # beat a friend
const PRIZE_SECOND := 3000    # finished behind a friend
const PRIZE_SOLO := 2000      # finished a run alone
const PRIZE_RECORD := 5000    # new track record

const BOARD_ROWS := 5
const LOBBY_SECS := 20.0
const LOBBY_FULL_SECS := 4.0   # every start box is taken: go sooner
const TREE_STEP := 0.5         # seconds between the lights
const TREE_GREEN := 1.5        # green comes this long after the first amber
const RUN_TIMEOUT := 60.0      # a run that is not over by then is ended by the host
const RESULT_SECS := 9.0
## Nobody covers the strip faster than this (it would be over 300 km/h on average).
const MIN_SPEED_MS_PER_M := 12.0
const CLOCK_SLACK_MS := 2500   # a driver's own clock may differ this much from the host's


## Can the host believe a finish time a driver's PC reported? `host_ms` is the host's own clock since green.
static func plausible_finish(ms: int, host_ms: int, length_m: float) -> bool:
	if ms < int(length_m * MIN_SPEED_MS_PER_M) or ms > int(RUN_TIMEOUT * 1000.0):
		return false
	return absi(host_ms - ms) <= CLOCK_SLACK_MS


static func plausible_reaction(ms: int) -> bool:
	return ms >= 0 and ms <= int(RUN_TIMEOUT * 1000.0)


## The host ends a run that is still open this long after the green light.
static func run_over(ms_since_green: int) -> bool:
	return ms_since_green > int(RUN_TIMEOUT * 1000.0)


## Everybody who can race is parked in a start box: no need to wait the whole lobby time.
static func lobby_full(parked: int, boxes: int, players: int) -> bool:
	return parked > 0 and parked >= mini(boxes, maxi(players, 1))


## Lane of the winner, -1 when nobody finished cleanly. rows: one {status, ms} per lane.
static func winner(rows: Array) -> int:
	var best := -1
	for i in rows.size():
		var r: Dictionary = rows[i]
		if int(r.get("status", NONE)) != FINISHED:
			continue
		if best < 0 or int(r.ms) < int(rows[best].ms):
			best = i
	return best


## How many racers took part (a lane can be empty).
static func racers(rows: Array) -> int:
	var n := 0
	for r: Dictionary in rows:
		if int(r.get("status", NONE)) != NONE:
			n += 1
	return n


## Prize in cents for the racer in `lane`.
static func prize(rows: Array, lane: int, new_record: bool) -> int:
	var r: Dictionary = rows[lane]
	if int(r.get("status", NONE)) != FINISHED:
		return 0
	var cents := 0
	if racers(rows) <= 1:
		cents = PRIZE_SOLO
	elif winner(rows) == lane:
		cents = PRIZE_WIN
	else:
		cents = PRIZE_SECOND
	if new_record:
		cents += PRIZE_RECORD
	return cents


## Put a time on a records board (rows [name, ms, kmh], best first, one row per name, BOARD_ROWS at most).
## Returns the new board; `board` itself is not changed.
static func board_add(board: Array, who: String, ms: int, kmh: int) -> Array:
	var out: Array = []
	var placed := false
	for row: Array in board:
		if String(row[0]) == who:
			if int(row[1]) <= ms:
				return board.duplicate(true)   # the old time was better
			continue
		out.append(row.duplicate())
	for i in out.size() + 1:
		if i == out.size() or ms < int(out[i][1]):
			out.insert(i, [who, ms, kmh])
			placed = true
			break
	if not placed:
		out.append([who, ms, kmh])
	return out.slice(0, BOARD_ROWS)


## Is `ms` better than everything on the board?
static func is_record(board: Array, ms: int) -> bool:
	return board.is_empty() or ms < int(board[0][1])


## A board from a save file or from the host: keep only rows that make sense.
static func clean_board(v: Variant) -> Array:
	var out: Array = []
	if not (v is Array):
		return out
	for row: Variant in v:
		if not (row is Array) or (row as Array).size() != 3:
			continue
		var a: Array = row
		if not (a[0] is String) or not (a[1] is float or a[1] is int) or not (a[2] is float or a[2] is int):
			continue
		var ms := int(a[1])
		var kmh := int(a[2])
		if ms < 1000 or ms > 600000 or kmh < 0 or kmh > 999:
			continue
		out.append([String(a[0]).substr(0, 32), ms, kmh])
		if out.size() >= BOARD_ROWS:
			break
	out.sort_custom(func(x: Array, y: Array) -> bool: return int(x[1]) < int(y[1]))
	return out


static func time_text(ms: int) -> String:
	return "%d.%02d s" % [ms / 1000, (ms % 1000) / 10]


static func money_text(cents: int) -> String:
	return "$%d" % (cents / 100)


static func selftest() -> Array:
	var bad: Array = []
	var two := [{"status": FINISHED, "ms": 9800}, {"status": FINISHED, "ms": 9500}]
	if winner(two) != 1:
		bad.append("winner: the lower time must win")
	if prize(two, 1, false) != PRIZE_WIN or prize(two, 0, false) != PRIZE_SECOND:
		bad.append("prize: winner / second against a friend")
	if prize(two, 1, true) != PRIZE_WIN + PRIZE_RECORD:
		bad.append("prize: record bonus")
	var jump := [{"status": JUMPED, "ms": 0}, {"status": FINISHED, "ms": 15000}]
	if winner(jump) != 1 or prize(jump, 0, false) != 0 or prize(jump, 1, false) != PRIZE_WIN:
		bad.append("jump start: the jumper loses and gets nothing")
	var both := [{"status": JUMPED, "ms": 0}, {"status": DNF, "ms": 0}]
	if winner(both) != -1:
		bad.append("winner: nobody when nobody finished")
	var solo := [{"status": FINISHED, "ms": 11000}, {"status": NONE, "ms": 0}]
	if winner(solo) != 0 or prize(solo, 0, false) != PRIZE_SOLO or racers(solo) != 1:
		bad.append("solo run: small prize")
	if plausible_finish(2000, 2000, 300.0):
		bad.append("finish time: 300 m in 2 s must be refused")
	if not plausible_finish(9000, 9300, 300.0):
		bad.append("finish time: an honest time must be accepted")
	if plausible_finish(9000, 14000, 300.0):
		bad.append("finish time: far from the host's clock must be refused")
	if plausible_finish(61000, 61000, 300.0):
		bad.append("finish time: after the timeout must be refused")
	if plausible_reaction(-5):
		bad.append("reaction: negative must be refused")
	if run_over(20000) or not run_over(int(RUN_TIMEOUT * 1000.0) + 1):
		bad.append("timeout: a run is ended after %d s, not before" % int(RUN_TIMEOUT))
	if not lobby_full(1, 2, 1) or lobby_full(1, 2, 2) or not lobby_full(2, 2, 6) or lobby_full(0, 2, 1):
		bad.append("lobby: starts early only when everybody who can race is parked")
	var b: Array = []
	b = board_add(b, "Ann", 9000, 150)
	b = board_add(b, "Ben", 8500, 160)
	b = board_add(b, "Ann", 9900, 140)
	if b.size() != 2 or String(b[0][0]) != "Ben" or int(b[1][1]) != 9000:
		bad.append("board: best first, a slower run does not replace a better one")
	b = board_add(b, "Ann", 8000, 170)
	if b.size() != 2 or String(b[0][0]) != "Ann" or int(b[0][1]) != 8000:
		bad.append("board: a better run replaces the old row")
	for i in 8:
		b = board_add(b, "P%d" % i, 20000 + i, 100)
	if b.size() != BOARD_ROWS:
		bad.append("board: never more than %d rows" % BOARD_ROWS)
	if not is_record(b, 7000) or is_record(b, 8000):
		bad.append("record: only a better time is a record")
	var dirty: Array = [["A", 9000.0, 150.0], "x", ["B", -4, 1], ["C", 8000.0, 99999.0], [5, 5, 5], ["D", 7000.0, 120.0]]
	var c := clean_board(dirty)
	if c.size() != 2 or String(c[0][0]) != "D" or typeof(c[0][1]) != TYPE_INT:
		bad.append("board from a save: bad rows dropped, numbers back to whole numbers")
	if clean_board("nonsense").size() != 0:
		bad.append("board from a save: nonsense gives an empty board")
	if time_text(9837) != "9.83 s" or money_text(12000) != "$120":
		bad.append("texts: time / money")
	return bad
