class_name PerfProbe
extends Node
## Test tool: measures where a frame goes. Two helper nodes run first and last in every physics tick and every
## drawn frame; the time between "first" and "last" is the game's own node work (scripts, animations), the gaps
## after "last" are the engine's work (physics engine step after a tick, drawing after a frame).
## Used by `--shot checknp_prof` (tools/check_newplayer.gd, _prof()) and `--shot checknp_hitch` (tools/hitch_tour.gd).
##
## One picture (one turn of the main loop) is split into:
##   node physics  - every _physics_process, all ticks of this picture
##   physics engine - the engine step after each tick (Jolt, body callbacks, navigation)
##   node frame    - every _process and every animation player
##   after-work    - after the last _process until drawing starts: deferred calls, skeleton and bone-attachment
##                   updates, timers (and the scripts that `await` them), tweens, freeing nodes
##   render        - RenderingServer frame_pre_draw -> frame_post_draw (culling, draw calls, present)
##   rest          - window events, input handlers, waiting, until the next picture starts
## The old "drawing" number of read() is after-work + render + rest.
##
## Hitch log: every picture slower than `hitch_ms` is kept with that split, the watched script groups that ran
## long in it (watch()) and what changed in it (nodes added and freed, resources made, pipelines compiled).


class Edge extends Node:
	var probe: PerfProbe
	var last := false
	var band := -1   # -1 = the outer first/last pair; >= 0 = one side of a watched group

	func _physics_process(_d: float) -> void:
		if band < 0:
			probe.phys_edge(last)
		else:
			probe.band_edge(band, last, true)

	func _process(_d: float) -> void:
		if band < 0:
			probe.proc_edge(last)
		else:
			probe.band_edge(band, last, false)


var us_node_phys := 0     # node work inside physics ticks (all _physics_process)
var us_engine_phys := 0   # physics engine step + callbacks between ticks
var us_node_proc := 0     # node work inside drawn frames (all _process, animations, tweens)
var us_draw := 0          # everything after the last _process until the next frame starts (= after + render + rest)
var us_after := 0         # last _process -> frame_pre_draw
var us_render := 0        # frame_pre_draw -> frame_post_draw
var us_rest := 0          # frame_post_draw -> next picture
var ticks := 0
var frames := 0
var ms_render_cpu := 0.0  # the renderer's own count of its processor time per frame (summed)
var ms_render_gpu := 0.0
var _t_prev := 0
var _kind_prev := 0       # 1 = a tick's node work just ended, 2 = a frame's node work just ended, 3 = drawing, 4 = drawn
var _ta := 0
var _tp := 0
var _t0 := 0

# ---- hitch log
var hitch_ms := 30.0
var log_hitches := false
var tag := ""                         # what the tour is doing now (shown with each hitch)
var hitches: Array = []               # one Dictionary per slow picture
var frame_ms := PackedFloat32Array()  # every picture's length since reset() (for percentiles)
var work_ms := PackedFloat32Array()   # every picture's node frame work + after-work (the per-picture side alone)
var _mute_until := 0
var _it_start := 0
var _it := PackedInt64Array([0, 0, 0, 0, 0, 0, 0])   # phys, engine, proc, after, render, rest, ticks
var _it_added := 0
var _it_removed := 0
var _it_kinds: Dictionary = {}
var _last_res := 0
var _last_pipe := 0
var _tracking := false

# ---- watched groups (own priority band each, timed on both sides)
var band_names: PackedStringArray = []
var band_count: PackedInt32Array = []
var band_proc_us := PackedInt64Array()   # summed since reset()
var band_phys_us := PackedInt64Array()
var _it_band := PackedInt64Array()       # this picture, proc + phys together
var _band_t0 := 0
var _band_edges: Array[Node] = []
var _moved: Array = []                   # [node, physics?] whose priority watch() changed


func _ready() -> void:
	for is_last: bool in [false, true]:
		var e := Edge.new()
		e.probe = self
		e.last = is_last
		e.process_priority = 1000000 if is_last else -1000000
		e.process_physics_priority = e.process_priority
		add_child(e)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.frame_post_draw.connect(_post_draw)
	reset()


func _exit_tree() -> void:
	unwatch()
	track_changes(false)
	if RenderingServer.frame_pre_draw.is_connected(_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_pre_draw)
		RenderingServer.frame_post_draw.disconnect(_post_draw)


func reset() -> void:
	us_node_phys = 0
	us_engine_phys = 0
	us_node_proc = 0
	us_draw = 0
	us_after = 0
	us_render = 0
	us_rest = 0
	ticks = 0
	frames = 0
	ms_render_cpu = 0.0
	ms_render_gpu = 0.0
	_kind_prev = 0
	_t0 = Time.get_ticks_usec()
	_it_start = 0
	frame_ms.clear()
	work_ms.clear()
	hitches.clear()
	band_proc_us.fill(0)
	band_phys_us.fill(0)


## Pictures in the next `secs` seconds are neither logged as hitches nor counted (teleports, scans).
func mute(secs: float) -> void:
	_mute_until = maxi(_mute_until, Time.get_ticks_usec() + int(secs * 1e6))


func _gap(now: int) -> void:
	match _kind_prev:
		1:
			us_engine_phys += now - _t_prev
			_it[1] += now - _t_prev
		2:
			us_after += now - _t_prev
			us_draw += now - _t_prev
			_it[3] += now - _t_prev
			_close(now)
		4:
			us_rest += now - _t_prev
			us_draw += now - _t_prev
			_it[5] += now - _t_prev
			_close(now)


func _pre_draw() -> void:
	if _kind_prev != 2:
		return
	var now := Time.get_ticks_usec()
	us_after += now - _t_prev
	us_draw += now - _t_prev
	_it[3] += now - _t_prev
	_t_prev = now
	_kind_prev = 3


func _post_draw() -> void:
	if _kind_prev != 3:
		return
	var now := Time.get_ticks_usec()
	us_render += now - _t_prev
	us_draw += now - _t_prev
	_it[4] += now - _t_prev
	_t_prev = now
	_kind_prev = 4


func phys_edge(is_last: bool) -> void:
	var now := Time.get_ticks_usec()
	if not is_last:
		_gap(now)
		_kind_prev = 0
		_ta = now
	else:
		us_node_phys += now - _ta
		_it[0] += now - _ta
		_it[6] += 1
		ticks += 1
		_t_prev = now
		_kind_prev = 1


func proc_edge(is_last: bool) -> void:
	var now := Time.get_ticks_usec()
	if not is_last:
		_gap(now)
		_kind_prev = 0
		_tp = now
	else:
		us_node_proc += now - _tp
		_it[2] += now - _tp
		frames += 1
		var vp := get_viewport().get_viewport_rid()
		ms_render_cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		ms_render_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		_t_prev = now
		_kind_prev = 2


func band_edge(b: int, is_last: bool, physics: bool) -> void:
	var now := Time.get_ticks_usec()
	if not is_last:
		_band_t0 = now
		return
	var d := now - _band_t0
	if b < _it_band.size():
		_it_band[b] += d
		if physics:
			band_phys_us[b] += d
		else:
			band_proc_us[b] += d


## One picture is over (the next one starts at `now`): remember its length, log it if it was slow.
func _close(now: int) -> void:
	var start := _it_start
	_it_start = now
	var res := int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	var pipe := _pipelines()
	var d_res := res - _last_res
	var d_pipe := pipe - _last_pipe
	_last_res = res
	_last_pipe = pipe
	if start != 0 and now >= _mute_until:
		var ms := float(now - start) / 1000.0
		frame_ms.append(ms)
		work_ms.append(float(_it[2] + _it[3]) / 1000.0)
		if log_hitches and ms >= hitch_ms:
			_keep_hitch(ms, now, d_res, d_pipe)
	_it.fill(0)
	if not _it_band.is_empty():
		_it_band.fill(0)
	_it_added = 0
	_it_removed = 0
	if not _it_kinds.is_empty():
		_it_kinds.clear()


func _keep_hitch(ms: float, now: int, d_res: int, d_pipe: int) -> void:
	var slow: Array = []
	for b in _it_band.size():
		if _it_band[b] >= 400:
			slow.append([float(_it_band[b]) / 1000.0, band_names[b]])
	slow.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
	var sl: PackedStringArray = []
	for s: Array in slow.slice(0, 6):
		sl.append("%s %.1f" % [String(s[1]).get_file().get_basename(), float(s[0])])
	var kinds: Array = _it_kinds.keys()
	kinds.sort_custom(func(a: Variant, b: Variant) -> bool: return int(_it_kinds[a]) > int(_it_kinds[b]))
	var kl: PackedStringArray = []
	for k: Variant in kinds.slice(0, 4):
		kl.append("%s %d" % [String(k), int(_it_kinds[k])])
	hitches.append({
		"t": float(now - _t0) / 1e6, "tag": tag, "ms": ms, "ticks": int(_it[6]),
		"phys": float(_it[0]) / 1000.0, "engine": float(_it[1]) / 1000.0, "proc": float(_it[2]) / 1000.0,
		"after": float(_it[3]) / 1000.0, "render": float(_it[4]) / 1000.0, "rest": float(_it[5]) / 1000.0,
		"added": _it_added, "removed": _it_removed, "kinds": ", ".join(kl), "res": d_res, "pipe": d_pipe,
		"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"slow": ", ".join(sl),
	})


static func _pipelines() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


static func hitch_line(h: Dictionary) -> String:
	var s := "%6.1fs %-16s %5.1f ms = %d ticks (nodes %.1f + engine %.1f) + frame nodes %.1f + after %.1f + render %.1f + rest %.1f" % [
		float(h.t), String(h.tag), float(h.ms), int(h.ticks), float(h.phys), float(h.engine), float(h.proc), float(h.after), float(h.render), float(h.rest)]
	if int(h.added) > 0 or int(h.removed) > 0:
		s += " | nodes +%d -%d (%s)" % [int(h.added), int(h.removed), String(h.kinds)]
	if int(h.res) != 0:
		s += " | resources %+d" % int(h.res)
	if int(h.pipe) != 0:
		s += " | pipelines +%d" % int(h.pipe)
	if String(h.slow) != "":
		s += " | long: " + String(h.slow)
	return s


## Count nodes entering / leaving the tree per picture (and what kind), for the hitch log.
func track_changes(on: bool) -> void:
	var tree := get_tree()
	if tree == null or on == _tracking:
		return
	_tracking = on
	if on:
		tree.node_added.connect(_on_added)
		tree.node_removed.connect(_on_removed)
	else:
		tree.node_added.disconnect(_on_added)
		tree.node_removed.disconnect(_on_removed)


func _on_added(n: Node) -> void:
	_it_added += 1
	if _it_added <= 300:
		var k := _kind_of(n)
		_it_kinds[k] = int(_it_kinds.get(k, 0)) + 1


func _on_removed(_n: Node) -> void:
	_it_removed += 1


static func _kind_of(n: Node) -> String:
	var sc := n.get_script() as Script
	if sc != null and sc.resource_path != "":
		return sc.resource_path.get_file().get_basename()
	return n.get_class()


## Time these node groups separately (name -> Array of nodes, see groups()): each group gets its own process
## priority band with a timing edge on each side, so every picture knows what each group cost. Only nodes at
## priority 0 are moved (they then run after the other priority-0 nodes, in group order); unwatch() puts them back.
func watch(proc_groups: Dictionary, phys_groups: Dictionary) -> void:
	unwatch()
	var names: Array = proc_groups.keys()
	for k: String in phys_groups:
		if not names.has(k):
			names.append(k)
	band_names = PackedStringArray()
	band_count = PackedInt32Array()
	for i in names.size():
		var nm: String = names[i]
		var pri := 1000 + i * 4
		var has_proc := false
		var has_phys := false
		var cnt := 0
		for n: Variant in proc_groups.get(nm, []):
			if is_instance_valid(n) and (n as Node).process_priority == 0:
				(n as Node).process_priority = pri
				_moved.append([n, false])
				has_proc = true
				cnt += 1
		for n: Variant in phys_groups.get(nm, []):
			if is_instance_valid(n) and (n as Node).process_physics_priority == 0:
				(n as Node).process_physics_priority = pri
				_moved.append([n, true])
				has_phys = true
				cnt += 1
		band_names.append(nm)
		band_count.append(cnt)
		for is_last: bool in [false, true]:
			var e := Edge.new()
			e.probe = self
			e.last = is_last
			e.band = i
			e.process_priority = pri + (1 if is_last else -1)
			e.process_physics_priority = e.process_priority
			add_child(e)
			e.set_process(has_proc)
			e.set_physics_process(has_phys)
			_band_edges.append(e)
	band_proc_us.resize(names.size())
	band_phys_us.resize(names.size())
	band_proc_us.fill(0)
	band_phys_us.fill(0)
	_it_band.resize(names.size())
	_it_band.fill(0)


func unwatch() -> void:
	for m: Array in _moved:
		if is_instance_valid(m[0]):
			if bool(m[1]):
				(m[0] as Node).process_physics_priority = 0
			else:
				(m[0] as Node).process_priority = 0
	_moved.clear()
	for e: Node in _band_edges:
		if is_instance_valid(e):
			e.queue_free()
	_band_edges.clear()
	band_names = PackedStringArray()
	band_count = PackedInt32Array()
	band_proc_us.resize(0)
	band_phys_us.resize(0)
	_it_band.resize(0)


## Watched groups by cost since reset(): [[ms per picture (frame work), ms per picture (ticks), name, nodes], ...]
func band_table() -> Array:
	var f := maxf(float(frames), 1.0)
	var rows: Array = []
	for b in band_names.size():
		rows.append([float(band_proc_us[b]) / 1000.0 / f, float(band_phys_us[b]) / 1000.0 / f, band_names[b], band_count[b]])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) + float(x[1]) > float(y[0]) + float(y[1]))
	return rows


## The per-picture side alone (node frame work + after-work, no ticks, no drawing) since reset(): average,
## slowest 1 %, worst, and how many pictures it alone made longer than 5 / 10 ms.
func work_stats() -> Dictionary:
	var a := work_ms.duplicate()
	a.sort()
	var n := a.size()
	if n == 0:
		return {"n": 0, "avg": 0.0, "p99": 0.0, "worst": 0.0, "over5": 0, "over10": 0}
	var sum := 0.0
	var o5 := 0
	var o10 := 0
	for v in a:
		sum += v
		if v >= 5.0:
			o5 += 1
		if v >= 10.0:
			o10 += 1
	return {"n": n, "avg": sum / n, "p99": a[mini(n - 1, int(n * 0.99))], "worst": a[n - 1], "over5": o5, "over10": o10}


## Frame-length statistics since reset(): average, the slowest 1 % and 0.1 %, worst, how many over the limits.
func frame_stats() -> Dictionary:
	var a := frame_ms.duplicate()
	a.sort()
	var n := a.size()
	if n == 0:
		return {"n": 0, "avg": 0.0, "p99": 0.0, "p999": 0.0, "worst": 0.0, "over": 0, "over50": 0, "secs": 0.0}
	var sum := 0.0
	var over := 0
	var over50 := 0
	for v in a:
		sum += v
		if v >= hitch_ms:
			over += 1
		if v >= 50.0:
			over50 += 1
	return {"n": n, "avg": sum / n, "p99": a[mini(n - 1, int(n * 0.99))], "p999": a[mini(n - 1, int(n * 0.999))],
		"worst": a[n - 1], "over": over, "over50": over50, "secs": sum / 1000.0}


## Averages since reset(): milliseconds per drawn frame for each part, plus rates.
func read() -> Dictionary:
	var f := maxf(float(frames), 1.0)
	var secs := maxf(float(Time.get_ticks_usec() - _t0) / 1e6, 0.001)
	return {
		"fps": float(frames) / secs,
		"ticks_per_s": float(ticks) / secs,
		"ticks_per_frame": float(ticks) / f,
		"node_phys": float(us_node_phys) / 1000.0 / f,
		"engine_phys": float(us_engine_phys) / 1000.0 / f,
		"node_proc": float(us_node_proc) / 1000.0 / f,
		"draw": float(us_draw) / 1000.0 / f,
		"after": float(us_after) / 1000.0 / f,
		"render": float(us_render) / 1000.0 / f,
		"rest": float(us_rest) / 1000.0 / f,
		"node_phys_tick": float(us_node_phys) / 1000.0 / maxf(float(ticks), 1.0),
		"engine_phys_tick": float(us_engine_phys) / 1000.0 / maxf(float(ticks), 1.0),
		"render_cpu": ms_render_cpu / f,
		"render_gpu": ms_render_gpu / f,
	}


## All nodes that take part in physics ticks (physics = true) or drawn frames, grouped by script path
## (or "class:AnimationPlayer" for built-in animation players). name -> Array of nodes.
static func groups(root: Node, physics: bool) -> Dictionary:
	var out: Dictionary = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c: Node in n.get_children():
			stack.append(c)
		if n is PerfProbe or n is Edge:
			continue
		var key := ""
		var sc := n.get_script() as Script
		if sc != null and (n.is_physics_processing() if physics else n.is_processing()):
			key = sc.resource_path
			if key == "":
				key = "inner:" + n.get_class()
		elif not physics and n is AnimationMixer and (n as AnimationMixer).active:
			key = "class:" + n.get_class()
		if key != "":
			if not out.has(key):
				out[key] = []
			(out[key] as Array).append(n)
	return out


static func set_group(nodes: Array, physics: bool, on: bool) -> void:
	for n: Variant in nodes:
		if not is_instance_valid(n):
			continue
		var node := n as Node
		if node is AnimationMixer and node.get_script() == null:
			(node as AnimationMixer).active = on
		elif physics:
			node.set_physics_process(on)
		else:
			node.set_process(on)


## How many nodes of each engine class the world holds (the 30 biggest), as one line of text.
static func census(root: Node) -> String:
	var cnt: Dictionary = {}
	var extra := {"shadow lights": 0, "lights": 0, "areas watching": 0, "bodies awake": 0, "meshes casting shadow": 0, "particles on": 0, "animations playing": 0}
	var stack: Array[Node] = [root]
	var total := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		total += 1
		for c: Node in n.get_children():
			stack.append(c)
		var k := n.get_class()
		cnt[k] = int(cnt.get(k, 0)) + 1
		if n is Light3D and (n as Light3D).visible:
			extra["lights"] += 1
			if (n as Light3D).shadow_enabled:
				extra["shadow lights"] += 1
		elif n is Area3D and (n as Area3D).monitoring:
			extra["areas watching"] += 1
		elif n is RigidBody3D and not (n as RigidBody3D).sleeping and not (n as RigidBody3D).freeze:
			extra["bodies awake"] += 1
		elif n is MeshInstance3D and (n as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			extra["meshes casting shadow"] += 1
		elif n is GPUParticles3D and (n as GPUParticles3D).emitting:
			extra["particles on"] += 1
		elif n is AnimationPlayer and (n as AnimationPlayer).is_playing():
			extra["animations playing"] += 1
	var keys: Array = cnt.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(cnt[a]) > int(cnt[b]))
	var parts: PackedStringArray = []
	for i in mini(30, keys.size()):
		parts.append("%s %d" % [keys[i], cnt[keys[i]]])
	var ex: PackedStringArray = []
	for k2: String in extra:
		ex.append("%s %d" % [k2, extra[k2]])
	return "%d nodes: %s | %s" % [total, ", ".join(parts), ", ".join(ex)]
