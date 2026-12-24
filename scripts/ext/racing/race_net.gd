class_name RaceNet
extends Node
## The race system: one node with a fixed name under the World node on every PC.
## The HOST runs the race (lobby, who is in which lane, start lights, result, prize). Every driver's own PC
## times its own car against the lights it sees and reports to the host; the host checks each report.
## Race positions are never part of the saved state - only the records board is (RacingExt.state()).

enum {IDLE, LOBBY, STAGED, TREE, RUN, RESULT}
const EV_LOBBY := 1
const EV_STAGE := 2
const EV_TREE := 3
const EV_RESULT := 4
const EV_IDLE := 5
const EV_JUMP := 6
const REP_JUMP := 1
const REP_LAUNCH := 2
const REP_FINISH := 3

const INK := Color("#3b2a20")
const PAPER := Color("#f6ecda")
const GOLD := Color("#d9962b")

static var inst: RaceNet

# --- what every PC knows
var phase := IDLE
var lanes: Array = [0, 0]          # peer id in each lane, 0 = empty
var _phase_t := 0.0
var _lobby_left := 0.0
var _green_ms := 0                 # this PC's clock at green
var _jumped: Array = [false, false]
var _result: Array = []
var _light_key := -99

# --- host only
var _h_rows: Array = []            # per lane {peer, status, ms, react, kmh, prize, lost}
var _h_green_ms := 0
var _h_scan_t := 0.0
var _h_lobby_left := 0.0
var _h_hold := 0.0
var _h_clear := true               # the start boxes were empty since the last race

# --- this PC's own car in the race
var _my_lane := -1
var _my_car: Vehicle
var _launched := false
var _finished := false
var _jump_sent := false
var _top := 0.0
var _my_ms := 0

# --- HUD
var _layer: CanvasLayer
var _panel: PanelContainer
var _title: Label
var _body: Label
var _dots: Array = []
var _dot_row: HBoxContainer


func _ready() -> void:
	inst = self
	Game.ext_changed.connect(_on_ext_changed)
	_build_hud()


func _exit_tree() -> void:
	if inst == self:
		inst = null


func _on_ext_changed(seat: String) -> void:
	if seat == "racing":
		DragStrip.refresh_board()


func _physics_process(delta: float) -> void:
	_phase_t += delta
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		_host_step(delta)
	_lights_step()
	_local_step()
	_hud_step(delta)


# ============================================================================ host
func _is_here(peer: int) -> bool:
	return peer != 0 and (peer == Net.my_id() or Net.players.has(peer))


func _car_of(peer: int) -> Vehicle:
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v and Game.driver_of(String(v.name)) == peer:
			return v
	return null


## Who is parked in each start box right now.
func _boxes() -> Array:
	var out: Array = [0, 0]
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v == null:
			continue
		var lane := DragStrip.box_at(DragStrip.tt(v.global_position))   # --- rh2 seat ---
		if lane < 0 or int(out[lane]) != 0:
			continue
		var drv := Game.driver_of(String(v.name))
		if not _is_here(drv) or v.net_velocity().length() > 1.5:
			continue
		out[lane] = drv
	return out


## Host: open the lobby (from the start board, or because somebody parked in a start box).
func host_open_lobby() -> bool:
	if phase != IDLE:
		return false
	_h_lobby_left = RaceRules.LOBBY_SECS
	_h_scan_t = 0.0
	_send(EV_LOBBY, [int(RaceRules.LOBBY_SECS)])
	return true


func _host_step(delta: float) -> void:
	match phase:
		IDLE:
			_h_scan_t -= delta
			if _h_scan_t <= 0.0:
				_h_scan_t = 0.25
				var b := _boxes()
				if int(b[0]) == 0 and int(b[1]) == 0:
					_h_clear = true
				elif _h_clear:
					host_open_lobby()
		LOBBY:
			_h_lobby_left -= delta
			_h_scan_t -= delta
			if _h_scan_t <= 0.0:
				_h_scan_t = 0.25
				var b := _boxes()
				var parked := (1 if int(b[0]) != 0 else 0) + (1 if int(b[1]) != 0 else 0)
				if RaceRules.lobby_full(parked, 2, Net.players.size()) and _h_lobby_left > RaceRules.LOBBY_FULL_SECS:
					_h_lobby_left = RaceRules.LOBBY_FULL_SECS
					_send(EV_LOBBY, [int(RaceRules.LOBBY_FULL_SECS)])
			if _h_lobby_left <= 0.0:
				var b := _boxes()
				if int(b[0]) == 0 and int(b[1]) == 0:
					_h_clear = true
					_send(EV_IDLE, [1])
				else:
					_h_rows = []
					for lane in 2:
						_h_rows.append({"peer": int(b[lane]), "status": RaceRules.NONE, "ms": 0, "react": -1, "kmh": 0, "prize": 0, "lost": 0.0})
					_h_hold = 1.5 + randf() * 1.5   # nobody can guess when the lights start
					_h_green_ms = 0
					_send(EV_STAGE, [int(b[0]), int(b[1])])
		STAGED:
			_host_watch(delta)
			_h_hold -= delta
			if phase == STAGED and _h_hold <= 0.0:
				_h_green_ms = Time.get_ticks_msec() + int(RaceRules.TREE_GREEN * 1000.0)
				_send(EV_TREE, [])
		TREE, RUN:
			_host_watch(delta)
		RESULT:
			if _phase_t > RaceRules.RESULT_SECS:
				_h_clear = false
				_send(EV_IDLE, [0])


## Ends the race for anyone who left, flipped, drove away or took too long; closes the race when all are done.
func _host_watch(delta: float) -> void:
	var open := 0
	var now := Time.get_ticks_msec()
	for lane in _h_rows.size():
		var r: Dictionary = _h_rows[lane]
		var peer := int(r.peer)
		if peer == 0 or int(r.status) != RaceRules.NONE:
			continue
		var car := _car_of(peer)
		var bad := car == null or car.global_transform.basis.y.y < 0.25 or absf(DragStrip.tt(car.global_position).x - DragStrip.STRIP_X) > 16.0   # --- rh2 seat ---
		r.lost = float(r.lost) + delta if bad else 0.0
		var late := _h_green_ms > 0 and RaceRules.run_over(now - _h_green_ms)
		if not _is_here(peer) or float(r.lost) > 2.5 or late:
			r.status = RaceRules.DNF
			continue
		open += 1
	if open == 0:
		_host_finish()


func _host_finish() -> void:
	var win := RaceRules.winner(_h_rows)
	var rec_lane := -1
	if win >= 0 and RaceRules.is_record(RacingExt.drag_board, int(_h_rows[win].ms)):
		rec_lane = win
	var total := 0
	var changed := false
	for lane in _h_rows.size():
		var r: Dictionary = _h_rows[lane]
		r.prize = RaceRules.prize(_h_rows, lane, lane == rec_lane)
		total += int(r.prize)
		if int(r.status) == RaceRules.FINISHED:
			RacingExt.drag_board = RaceRules.board_add(RacingExt.drag_board, Net.player_name(int(r.peer)), int(r.ms), int(r.kmh))
			changed = true
	if total > 0:
		Game.wallet += total
		Game._mark("econ")
	if changed:
		Game.ext_sync("racing")
	var data: Array = [win, rec_lane]
	for r: Dictionary in _h_rows:
		data.append_array([int(r.peer), int(r.status), int(r.ms), int(r.react), int(r.kmh), int(r.prize)])
	if win >= 0 and RaceRules.racers(_h_rows) > 1:
		Game._announce("%s won the drag race at %s in %s" % [Net.player_name(int(_h_rows[win].peer)), DragStrip.NAME, RaceRules.time_text(int(_h_rows[win].ms))])
	elif rec_lane >= 0:
		Game._announce("New record at %s: %s by %s" % [DragStrip.NAME, RaceRules.time_text(int(_h_rows[win].ms)), Net.player_name(int(_h_rows[win].peer))])
	_send(EV_RESULT, data)


func _send(kind: int, data: Array) -> void:
	_apply(kind, data)
	for id in Net.targets():
		_ev.rpc_id(id, kind, data)


## Host -> everyone: the race moved on.
@rpc("authority", "call_remote", "reliable")
func _ev(kind: Variant, data: Variant) -> void:
	if typeof(kind) != TYPE_INT or typeof(data) != TYPE_ARRAY or (data as Array).size() > 16:
		return
	for x: Variant in data:
		if typeof(x) != TYPE_INT:
			return
	_apply(kind, data)


## A driver's PC -> host: "I left early" / "I launched" / "I crossed the finish line".
@rpc("any_peer", "call_remote", "reliable")
func _report(kind: Variant, ms: Variant, kmh: Variant) -> void:
	if not multiplayer.is_server():
		return
	_take_report(multiplayer.get_remote_sender_id(), kind, ms, kmh)


func _take_report(peer: int, kind: Variant, ms: Variant, kmh: Variant) -> void:
	if typeof(kind) != TYPE_INT or typeof(ms) != TYPE_INT or typeof(kmh) != TYPE_INT:
		return
	if phase != STAGED and phase != TREE and phase != RUN:
		return
	var lane := -1
	for i in _h_rows.size():
		if int(_h_rows[i].peer) == peer and peer != 0:
			lane = i
	if lane < 0:
		return   # not in this race
	var r: Dictionary = _h_rows[lane]
	if int(r.status) != RaceRules.NONE:
		return   # already finished, jumped or out
	var host_ms := Time.get_ticks_msec() - _h_green_ms if _h_green_ms > 0 else -1
	match int(kind):
		REP_JUMP:
			if host_ms > 800:
				return   # the lights were green long ago: that is no jump start
			r.status = RaceRules.JUMPED
			_send(EV_JUMP, [lane])
		REP_LAUNCH:
			if phase != STAGED and int(r.react) < 0 and RaceRules.plausible_reaction(int(ms)):
				r.react = int(ms)
		REP_FINISH:
			var car := _car_of(peer)
			if phase != RUN or car == null or DragStrip.tt(car.global_position).z > DragStrip.FINISH_Z + 60.0:   # --- rh2 seat ---
				return   # the host does not see that car near the line
			if not RaceRules.plausible_finish(int(ms), host_ms, DragStrip.LENGTH):
				return
			r.status = RaceRules.FINISHED
			r.ms = int(ms)
			r.kmh = clampi(int(kmh), 0, 999)


# ============================================================================ every PC
func _apply(kind: int, d: Array) -> void:
	match kind:
		EV_LOBBY:
			if d.size() != 1:
				return
			if phase != LOBBY:
				_jumped = [false, false]
				_result = []
				lanes = [0, 0]
				_my_lane = -1
			phase = LOBBY
			_phase_t = 0.0
			_lobby_left = float(clampi(int(d[0]), 0, 60))
			print("[racing] lobby open, %d s" % int(_lobby_left))
		EV_STAGE:
			if d.size() != 2:
				return
			lanes = [int(d[0]), int(d[1])]
			phase = STAGED
			_phase_t = 0.0
			_my_lane = lanes.find(Net.my_id())
			_my_car = null
			_launched = false
			_finished = false
			_jump_sent = false
			_top = 0.0
			_my_ms = 0
			_jumped = [false, false]
			print("[racing] staged: lanes ", lanes)
		EV_TREE:
			if phase != STAGED:
				return
			phase = TREE
			_phase_t = 0.0
			_green_ms = Time.get_ticks_msec() + int(RaceRules.TREE_GREEN * 1000.0)
		EV_JUMP:
			if d.size() != 1 or int(d[0]) < 0 or int(d[0]) > 1:
				return
			_jumped[int(d[0])] = true
			_light_key = -99
			print("[racing] jump start in lane ", int(d[0]))
		EV_RESULT:
			if d.size() != 14:
				return
			phase = RESULT
			_phase_t = 0.0
			_result = d
			print("[racing] RESULT ", _result_text().replace("\n", " | "))
		EV_IDLE:
			if phase != IDLE:
				print("[racing] race over, strip is free")
			phase = IDLE
			_phase_t = 0.0
			_my_lane = -1
	_light_key = -99


func _lights_step() -> void:
	var key := -1
	if phase == TREE:
		if Time.get_ticks_msec() >= _green_ms:
			phase = RUN
			_phase_t = 0.0
		else:
			key = clampi(int(_phase_t / RaceRules.TREE_STEP), 0, 2)
	if phase == RUN:
		key = 3
	if key != _light_key:
		_light_key = key
		DragStrip.set_lights(key, key == 3, _jumped)
		_show_dots(key)


func _find_my_car() -> Vehicle:
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v and v.is_driver_local():
			return v
	return null


func _tell(kind: int, a: int, b: int) -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		_take_report(Net.my_id(), kind, a, b)
	else:
		_report.rpc_id(1, kind, a, b)


## Times this PC's own car: jump start, reaction, finish.
func _local_step() -> void:
	if _my_lane < 0 or (phase != STAGED and phase != TREE and phase != RUN):
		return
	if _my_car == null or not is_instance_valid(_my_car) or not _my_car.is_driver_local():
		_my_car = _find_my_car()
		if _my_car == null:
			return
	if _jump_sent or _finished:
		return
	var pos := DragStrip.tt(_my_car.global_position)   # --- rh2 seat --- the strip's own numbers
	var now := Time.get_ticks_msec()
	if phase != RUN:
		if pos.z < DragStrip.JUMP_Z:
			_jump_sent = true
			_tell(REP_JUMP, 0, 0)
		return
	var vel := MapPlan.rehouse_xf("dragstrip").basis.inverse() * _my_car.linear_velocity   # --- rh2 seat ---
	_top = maxf(_top, vel.length())
	if not _launched and vel.length() > 1.0:
		_launched = true
		_tell(REP_LAUNCH, maxi(now - _green_ms, 0), 0)
	if pos.z <= DragStrip.FINISH_Z:
		_finished = true
		var over := DragStrip.FINISH_Z - pos.z
		_my_ms = now - _green_ms - int(over / maxf(-vel.z, 1.0) * 1000.0)
		_tell(REP_FINISH, _my_ms, int(_top * 3.6))


# ============================================================================ HUD
func _font(path: String) -> Font:
	return load(path) if ResourceLoader.exists(path) else null


func _build_hud() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 6
	add_child(_layer)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PAPER, 0.96)
	sb.border_color = Color(INK, 0.9)
	sb.set_border_width_all(2)
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 10
	sb.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", sb)
	_layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 18)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	_title = Label.new()
	_title.text = DragStrip.NAME
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_color", INK)
	_title.add_theme_font_size_override("font_size", 26)
	var hand := _font("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf")
	if hand:
		_title.add_theme_font_override("font", hand)
	box.add_child(_title)
	_dot_row = HBoxContainer.new()
	_dot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_dot_row.add_theme_constant_override("separation", 12)
	box.add_child(_dot_row)
	for i in 4:
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(30, 30)
		_dot_row.add_child(dot)
		_dots.append(dot)
	_body = Label.new()
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_theme_color_override("font_color", INK)
	_body.add_theme_font_size_override("font_size", 20)
	var body_font := _font("res://assets/fonts/fredoka/Fredoka-Variable.ttf")
	if body_font:
		_body.add_theme_font_override("font", body_font)
	box.add_child(_body)
	_panel.visible = false
	_show_dots(-1)


func _dot_style(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(15)
	sb.border_color = Color(INK, 0.85)
	sb.set_border_width_all(2)
	return sb


func _show_dots(key: int) -> void:
	if _dots.is_empty():
		return
	var mine_jumped := _my_lane >= 0 and bool(_jumped[_my_lane])
	for i in 4:
		var c := Color(INK, 0.12)
		if mine_jumped:
			c = DragStrip.RED
		elif i < 3 and key >= i and key < 3:
			c = GOLD
		elif i == 3 and key == 3:
			c = DragStrip.GREEN
		(_dots[i] as Panel).add_theme_stylebox_override("panel", _dot_style(c))


func _near() -> bool:
	if _my_lane >= 0:
		return true
	var p := get_tree().get_first_node_in_group("local_player") as Node3D
	if p == null:
		return false
	var pos := DragStrip.tt(p.global_position)   # --- rh2 seat ---
	return absf(pos.x - DragStrip.STRIP_X) < 45.0 and pos.z > DragStrip.Z_NORTH - 20.0 and pos.z < DragStrip.Z_SOUTH + 30.0


func _lane_line() -> String:
	var parts: Array = []
	for lane in 2:
		if int(lanes[lane]) != 0:
			parts.append("%s: %s" % [String(DragStrip.LANE_NAMES[lane]).capitalize(), Net.player_name(int(lanes[lane]))])
	return "     ".join(parts)


func _result_text() -> String:
	if _result.size() != 14:
		return ""
	var win := int(_result[0])
	var rec := int(_result[1])
	var lines: Array = []
	for lane in 2:
		var o := 2 + lane * 6
		var peer := int(_result[o])
		if peer == 0:
			continue
		var who := Net.player_name(peer)
		match int(_result[o + 1]):
			RaceRules.FINISHED:
				var line := "%s%s   %s   %d km/h" % ["Winner: " if lane == win and RaceRules.racers(_rows_of_result()) > 1 else "", who, RaceRules.time_text(int(_result[o + 2])), int(_result[o + 4])]
				if int(_result[o + 3]) >= 0:
					line += "   reaction %s" % RaceRules.time_text(int(_result[o + 3]))
				if int(_result[o + 5]) > 0:
					line += "   +%s" % RaceRules.money_text(int(_result[o + 5]))
				lines.append(line)
			RaceRules.JUMPED:
				lines.append("%s   jumped the start - red light" % who)
			_:
				lines.append("%s   did not finish" % who)
	if rec >= 0:
		lines.append("New track record!")
	if lines.is_empty():
		lines.append("Nobody finished.")
	return "\n".join(lines)


func _rows_of_result() -> Array:
	var rows: Array = []
	for lane in 2:
		var o := 2 + lane * 6
		rows.append({"status": int(_result[o + 1]) if int(_result[o]) != 0 else RaceRules.NONE, "ms": int(_result[o + 2])})
	return rows


func _hud_step(delta: float) -> void:
	if _panel == null:
		return
	if phase == LOBBY:
		_lobby_left = maxf(_lobby_left - delta, 0.0)
	var show := phase != IDLE and _near()
	if _panel.visible != show:
		_panel.visible = show
	if not show:
		return
	_dot_row.visible = phase == STAGED or phase == TREE or phase == RUN
	var text := ""
	match phase:
		LOBBY:
			text = "Race starts in %d s\nPark your car in a start box to join" % int(ceil(_lobby_left))
		STAGED, TREE:
			text = _lane_line() + "\nWatch the lights - go on green!"
			if _my_lane >= 0 and bool(_jumped[_my_lane]):
				text = _lane_line() + "\nYou left before the green light"
		RUN:
			if _my_lane >= 0 and bool(_jumped[_my_lane]):
				text = "Red light - you left too early"
			elif _my_lane >= 0 and _finished:
				text = "%s   top speed %d km/h" % [RaceRules.time_text(_my_ms), int(_top * 3.6)]
			elif _my_lane >= 0:
				var v := _my_car.linear_velocity.length() if _my_car and is_instance_valid(_my_car) else 0.0
				text = "%s   %d km/h" % [RaceRules.time_text(maxi(Time.get_ticks_msec() - _green_ms, 0)), int(v * 3.6)]
			else:
				text = _lane_line() + "\nRace on!"
		RESULT:
			text = _result_text()
	if _body.text != text:
		_body.text = text
