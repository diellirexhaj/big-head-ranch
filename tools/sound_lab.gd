extends RefCounted
## Sound lab: proves by numbers what nobody can hear in an automatic run.
##   steps:  `-- --host --port P --new --nosave --shot sound`
##           walks / sprints / stands the player on snow, a road and a store floor, sits in a car,
##           and counts step sounds against the feet of the animation. When a second player is in
##           the game (a `--bot` client), also checks that THEIR steps are heard near and not far.
##   hooks:  `--shot soundhooks`: walks into every store (door bell), takes a thing off a shelf and
##           puts it back, builds and removes a decoration, stands at a campfire, waits for the
##           owl and the wolf at night, gets in and out of a car (no crash sound allowed).
##   places: `--shot soundplaces`: every sound file of the mix table loads, every place sound
##           (arcade, casino, rink, races, fights, garage, guide, young animals) plays by name,
##           looping place sounds start near / stop far / stop when their node is freed, never
##           more than SoundDirector.LOOP_VOICES at once, unknown names do nothing.
##   mix:    add `--write-movie shots/mix.avi --fixed-fps 30` and use `--shot soundmix`:
##           plays every sound of the mix table at 4 m, the loops, the UI sounds and all music
##           with a printed time line, so tools/audio_levels.py can measure the recording.
## Prints "[lab] DONE" at the end and quits.


class Driver extends Node:
	var move_input := Vector2.ZERO
	var want_jump := false
	var want_sprint := false
	var want_yaw := 0.0
	var want_throw := false
	var car_throttle := 0.0
	var car_brake := 0.0
	var car_steer := 0.0
	var turn := 0.0

	func _physics_process(delta: float) -> void:
		want_yaw += turn * delta


static var _ev: Array = []       # [id, pos, db, came from the other player]
static var _other: Player = null
static var _old := 0             # steps the old timer would have played


static func run(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var sd := SoundDirector.inst
	if sd == null:
		print("[lab] no SoundDirector")
		tree.quit()
		return
	Game.minutes = 12.0 * 60.0
	sd.played.connect(func(id: String, pos: Vector3, db: float) -> void:
		_ev.append([id, pos, db, is_instance_valid(_other) and pos.is_finite() and pos.distance_to(_other.global_position) < 1.5]))
	var drv := Driver.new()
	drv.name = "LabDriver"
	p.add_child(drv)
	p.bot = drv
	p.is_bot = true
	if p.rig:
		p.rig.footfall.connect(func(_r: bool) -> void: _old += 1)
	await tree.create_timer(2.5).timeout   # past the quiet start
	if Settings.cl_shot.begins_with("soundwalk"):
		# second window of the two-player check: just keeps walking / sprinting / standing
		p.global_position = _find(p, "snow")
		while is_instance_valid(p) and is_instance_valid(drv):
			await _walk(tree, p, drv, "walker walk", Vector2(0, -1), false, 7.0, false)
			if not is_instance_valid(p) or not is_instance_valid(drv):
				return
			await _walk(tree, p, drv, "walker sprint", Vector2(0, -1), true, 7.0, false)
			await tree.create_timer(3.0).timeout
		return
	if Settings.cl_shot.begins_with("soundremote"):
		await _remote(tree, p, 60.0)
		print("[lab] DONE")
		tree.quit()
		return
	if Settings.cl_shot.begins_with("soundplaces"):
		await _places(main, p)
		print("[lab] DONE")
		tree.quit()
		return
	if Settings.cl_shot.begins_with("soundhooks"):
		await _hooks(main, p)
		print("[lab] DONE")
		tree.quit()
		return
	var mix := Settings.cl_shot.begins_with("soundmix")
	if Settings.cl_shot.begins_with("soundmixq"):
		# quick mix: only the one-by-one part (every sound alone, no wind), no walking / car tour
		await _mix(main, p)
		print("[lab] DONE")
		tree.quit()
		return
	if mix:
		await _slot(tree, "wind_only", 3.0)
	# ---- footsteps on every surface
	var spots := {"snow": _find(p, "snow"), "road": _find(p, "road"), "wood": StoreInteriors.room_center("general") + Vector3(0, 0.3, 0)}
	for surf in ["snow", "road", "wood"]:
		var spot: Vector3 = spots[surf]
		if not spot.is_finite():
			print("[lab] no spot for ", surf)
			continue
		p.global_position = spot
		p.velocity = Vector3.ZERO
		drv.want_yaw = 0.0
		await tree.create_timer(1.2).timeout
		print("[lab] at %s -> surface '%s'" % [str(Vector3i(p.global_position)), SoundDirector.surface_at(p.global_position)])
		await _walk(tree, p, drv, surf + " stand", Vector2.ZERO, false, 3.0, mix)
		await _walk(tree, p, drv, surf + " walk", Vector2(0, -1), false, 5.0, mix)
		await _walk(tree, p, drv, surf + " sprint", Vector2(0, -1), true, 5.0, mix)
	# ---- jump + land
	p.global_position = spots["snow"]
	await tree.create_timer(1.0).timeout
	_ev.clear()
	drv.want_jump = true
	await tree.physics_frame
	await tree.physics_frame
	drv.want_jump = false
	await tree.create_timer(1.5).timeout
	print("[lab] jump: ", _ids())
	# ---- in a car: no steps, doors + engine
	var car: Vehicle = null
	for v in tree.get_nodes_in_group("vehicles"):
		if v is Vehicle and not ((v as Vehicle).vtype in ["sled", "gizmo", "tumbleweed"]) and Game.driver_of(String(v.name)) == 0:
			if car == null or v.global_position.distance_to(p.global_position) < car.global_position.distance_to(p.global_position):
				car = v
	if car:
		p.global_position = car.global_position + car.global_transform.basis.x * 2.2 + Vector3(0, 0.4, 0)
		await tree.create_timer(0.8).timeout
		_ev.clear()
		p.do_interact_bot()
		await tree.create_timer(2.0).timeout
		print("[lab] car %s: seated=%s sounds=%s" % [car.vtype, str(p.seat_vehicle != null), str(_ids())])
		if p.seat_vehicle:
			_ev.clear()
			_old = 0
			drv.car_throttle = 0.75
			if mix:
				await _slot(tree, "drive_engine", 6.0)
			else:
				await tree.create_timer(6.0).timeout
			print("[lab] driving 6 s at %.0f km/h: steps=%d (must be 0) sounds=%s" % [car.linear_velocity.length() * 3.6, _steps(), str(_ids())])
			drv.car_throttle = 0.0
			drv.car_brake = 1.0
			await tree.create_timer(2.0).timeout
			drv.car_brake = 0.0
			if mix:
				car._horn_t = 0.15
				await _slot(tree, "horn_own_car", 2.5)
			_ev.clear()
			p.do_interact_bot()
			await tree.create_timer(1.5).timeout
			print("[lab] car exit: seated=%s sounds=%s" % [str(p.seat_vehicle != null), str(_ids())])
	await _remote(tree, p, 0.0)
	if mix:
		await _mix(main, p)
	print("[lab] pool: %d 3D players, busy now %d" % [sd._pool.size(), sd._pool.filter(func(a: AudioStreamPlayer3D) -> bool: return a.playing).size()])
	print("[lab] DONE")
	tree.quit()


## Another player's steps: heard at their place, softer with distance, gone when far.
## (`--shot soundremote` on the host + a second window with `--join ... --shot soundwalk`)
static func _remote(tree: SceneTree, p: Player, wait: float) -> void:
	var other: Player = null
	var waited := 0.0
	while other == null and waited <= wait:
		for n in tree.get_nodes_in_group("players"):
			if n is Player and n != p:
				other = n
		if other == null:
			await tree.create_timer(1.0).timeout
			waited += 1.0
	if other == null:
		print("[lab] no second player in the game (other player's steps not checked)")
		return
	_other = other
	await tree.create_timer(6.0).timeout
	var cam := p.get_viewport().get_camera_3d()
	var tick := 1.0 / float(Engine.physics_ticks_per_second)
	for d: float in [3.0, 10.0, 20.0, 26.0, 40.0]:
		_ev.clear()
		var t := 0.0
		var feet := 0.0
		var dsum := 0.0
		var nfr := 0
		var wraps := 0
		var last_pos := 0.0
		var vsum := 0.0
		var vy_hi := 0
		var scale_sum := 0.0
		var moving := 0
		while t < 9.0 and is_instance_valid(other):
			await tree.physics_frame
			t += tick
			p.global_position = other.global_position + Vector3(d, 0.5, 0)
			p.velocity = Vector3.ZERO
			dsum += cam.global_position.distance_to(other.global_position)
			nfr += 1
			var hb: HumanBody = other.rig.human if other.rig else null
			if hb and hb.anim and hb.anim.current_animation != "" and hb.anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE:
				var cur := String(hb.anim.current_animation)
				if cur == String(hb._names.get("Walk", "-")) or cur == String(hb._names.get("Run", "-")):
					feet += hb.anim.speed_scale / hb.anim.current_animation_length * 2.0 * tick
					moving += 1
					scale_sum += hb.anim.speed_scale
					vsum += Vector2(other._net_vel.x, other._net_vel.z).length()
					if absf(other._net_vel.y) > 2.5:
						vy_hi += 1
					if hb.anim.current_animation_position < last_pos - 0.2:
						wraps += 1
					last_pos = hb.anim.current_animation_position
		print("[lab]   (their clip looped %d times = %d steps; moving %.1f s at %.1f m/s, clip speed x%.2f, frames with fast up/down %d)" % [wraps, wraps * 2, moving * tick, vsum / maxf(moving, 1), scale_sum / maxf(moving, 1), vy_hi])
		var n := 0
		var mine := 0
		var db_lo := INF
		var db_hi := -INF
		for e in _ev:
			if String(e[0]).begins_with("step_"):
				if bool(e[3]):
					n += 1
					var dist := (e[1] as Vector3).distance_to(cam.global_position)
					var heard := float(e[2]) + 20.0 * log(3.0 / maxf(dist, 0.1)) / log(10.0)
					db_lo = minf(db_lo, heard)
					db_hi = maxf(db_hi, heard)
				else:
					mine += 1
		print("[lab] other player ~%.0f m from my camera: their step sounds=%d, their feet touched the ground=%.1f, volume after distance %s dB (my own steps: %d)" % [dsum / maxf(nfr, 1), n, feet, ("%.0f..%.0f" % [db_lo, db_hi]) if n > 0 else "-", mine])


static func _find(p: Player, want: String) -> Vector3:
	for x in range(-140, 320, 3):
		for z in [0, 2, -2, 4, -4, 6, -6, 30, -30, 60, -60]:
			var pos := Vector3(x, 0, z)
			pos.y = MapBuilder.height(pos.x, pos.z) + 0.3
			if SoundDirector.surface_at(pos) != want:
				continue
			# free flat ground: the same surface 5 m around
			var ok := true
			for o: Vector3 in [Vector3(5, 0, 0), Vector3(-5, 0, 0), Vector3(0, 0, 5), Vector3(0, 0, -5)]:
				var q: Vector3 = pos + o
				q.y = MapBuilder.height(q.x, q.z) + 0.3
				if SoundDirector.surface_at(q) != want:
					ok = false
			var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3(0, 30, 0), pos + Vector3(0, 0.6, 0)))
			if ok and hit.is_empty():
				return pos
	return Vector3.INF


static func _steps() -> int:
	var n := 0
	for e in _ev:
		if String(e[0]).begins_with("step_"):
			n += 1
	return n


static func _ids() -> Dictionary:
	var d: Dictionary = {}
	for e in _ev:
		d[e[0]] = int(d.get(e[0], 0)) + 1
	return d


static func _walk(tree: SceneTree, p: Player, drv: Driver, label: String, input: Vector2, sprint: bool, secs: float, mix: bool) -> void:
	drv.move_input = input
	drv.want_sprint = sprint
	drv.turn = 2.6 if input != Vector2.ZERO else 0.0   # walk in a small circle, stays on the surface
	await tree.create_timer(0.7).timeout   # get up to speed
	_ev.clear()
	_old = 0
	if mix:
		print("[labmix] frame=%d dur=%.2f label=%s" % [Engine.get_process_frames(), secs, label.replace(" ", "_")])
	var t := 0.0
	var feet := 0.0
	var spd := 0.0
	var n := 0
	var hb: HumanBody = p.rig.human if p.rig else null
	var clip := ""
	while t < secs:
		await tree.physics_frame
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		t += dt
		n += 1
		spd += Vector2(p.velocity.x, p.velocity.z).length()
		if hb and hb.anim and hb.anim.current_animation != "":
			var cur := String(hb.anim.current_animation)
			if cur == String(hb._names.get("Walk", "-")) or cur == String(hb._names.get("Run", "-")):
				feet += dt * hb.anim.speed_scale / hb.anim.current_animation_length * 2.0
				clip = "Walk" if cur == String(hb._names.get("Walk", "-")) else "Run"
	drv.move_input = Vector2.ZERO
	drv.want_sprint = false
	drv.turn = 0.0
	print("[lab] %-12s %.1f m/s clip=%-4s  step sounds=%2d (%.2f/s)  feet touch the ground=%4.1f (%.2f/s)  old timer=%2d (%.2f/s)  %s" % [label, spd / maxf(n, 1), clip, _steps(), _steps() / secs, feet, feet / secs, _old, _old / secs, str(_ids())])


# ------------------------------------------------------------------------------ recorded mix
static var _peaks: Dictionary = {}


static func _slot(tree: SceneTree, label: String, secs: float) -> void:
	print("[labmix] frame=%d dur=%.2f label=%s" % [Engine.get_process_frames(), secs, label])
	var t := 0.0
	var pk := {"SFX": -99.0, "UI": -99.0, "Music": -99.0, "Master": -99.0}
	while t < secs:
		await tree.process_frame
		t += tree.root.get_process_delta_time()
		for b: String in pk.keys():
			var i := AudioServer.get_bus_index(b)
			if i >= 0:
				pk[b] = maxf(float(pk[b]), maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)))
	_peaks[label] = pk


static func _len(sd: SoundDirector, id: String) -> float:
	var longest := 0.5
	for f in sd.bank[id].f:
		var s := sd._stream(String(f))
		if s:
			longest = maxf(longest, s.get_length() / float(sd.bank[id].p0))
	return longest


static func _loop3d(p: Player, path: String, db: float, unit: float, pos: Vector3) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.bus = "SFX"
	a.stream = SoundDirector.inst._loop(path)
	a.volume_db = db
	a.unit_size = unit
	a.max_distance = 200.0
	p.get_parent().add_child(a)
	a.global_position = pos
	a.play()
	return a


static func _mix(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var sd := SoundDirector.inst
	p.global_position = _find(p, "snow")
	await tree.create_timer(1.0).timeout
	# every sound alone: no wind, no animal calls, no traffic hum while this part runs
	sd.set_process(false)
	sd._wind.stop()
	for h in sd._hum:
		h.stop()
	await tree.create_timer(0.5).timeout
	var cam := p.get_viewport().get_camera_3d()
	var ids: Array = sd.bank.keys()
	# far-away sounds are measured where the game plays them, everything else 4 m in front
	var far_m := {"owl": 50.0, "wolf": 160.0, "firework": 80.0, "church_bell": 120.0, "sleigh": 70.0}
	for id: String in ids:
		var front := cam.global_position - cam.global_transform.basis.z * float(far_m.get(id, 4.0))
		var ln := _len(sd, id)
		var times := 3 if ln < 0.7 else 1   # short sounds three times (they pick a random file / pitch)
		var label := id if not far_m.has(id) else "%s_%dm" % [id, int(far_m[id])]
		print("[labmix] frame=%d dur=%.2f label=%s" % [Engine.get_process_frames(), minf(ln + 0.5, 7.0) + (times - 1) * 0.6, label])
		for k in times:
			sd._last.erase(id)
			if String(sd.bank[id].bus) == "UI":
				sd.play_ui(id)
			else:
				sd.play_at(id, front)
			if k < times - 1:
				await tree.create_timer(0.6).timeout
		await tree.create_timer(minf(ln + 0.5, 7.0)).timeout
	# the player's own steps, alone, as heard from the game camera
	var drv0: Driver = p.bot
	var spots := {"snow": _find(p, "snow"), "road": _find(p, "road"), "wood": StoreInteriors.room_center("general") + Vector3(0, 0.3, 0)}
	for surf: String in spots:
		if not (spots[surf] as Vector3).is_finite():
			continue
		p.global_position = spots[surf]
		p.velocity = Vector3.ZERO
		await tree.create_timer(1.0).timeout
		cam = p.get_viewport().get_camera_3d()
		print("[lab] own steps on %s: camera is %.1f m from the player" % [surf, cam.global_position.distance_to(p.global_position)])
		for sprint: bool in [false, true]:
			drv0.move_input = Vector2(0, -1)
			drv0.want_sprint = sprint
			drv0.turn = 2.6
			await tree.create_timer(0.7).timeout
			await _slot(tree, "own_steps_%s_%s" % [surf, "sprint" if sprint else "walk"], 3.0)
		drv0.move_input = Vector2.ZERO
		drv0.want_sprint = false
		drv0.turn = 0.0
	p.global_position = spots["snow"]
	await tree.create_timer(1.0).timeout
	cam = p.get_viewport().get_camera_3d()
	# loops, as loud as they get, at a typical distance
	var front := cam.global_position - cam.global_transform.basis.z * 6.0
	for row: Array in [["skid_squeal_full_6m", "tire_squeal_loop.wav", -15.0, 7.0], ["skid_snow_full_6m", "snow_skid_loop.wav", -10.0, 7.0], ["traffic_hum_6m", "engine_loop_idle.wav", -21.0, 6.0], ["engine_full_6m", "engine_loop_mid.wav", -10.0, 7.0], ["car_horn_6m", "car_horn.wav", -4.0, 10.0], ["campfire_3m", "fire_crackle_loop.wav", -1.0, 4.0]]:
		if String(row[0]) == "campfire_3m":
			front = cam.global_position - cam.global_transform.basis.z * 3.0
		var a := _loop3d(p, SoundDirector.SFX + String(row[1]), float(row[2]), float(row[3]), front)
		await _slot(tree, String(row[0]), 3.0)
		a.queue_free()
		await tree.create_timer(0.3).timeout
	var far := cam.global_position - cam.global_transform.basis.z * 20.0
	var sir := _loop3d(p, SoundDirector.SFX + "siren_wail.wav", -12.0, 10.0, far)
	await _slot(tree, "police_siren_20m", 3.0)
	sir.queue_free()
	# UI
	if UIJuice.inst:
		for row: Array in [["ui_click", UIJuice.CLICKS[0], UIJuice.CLICK_DB], ["ui_click_b", UIJuice.CLICKS[1], UIJuice.CLICK_DB], ["ui_hover", UIJuice.HOVER, UIJuice.HOVER_DB], ["ui_open", UIJuice.OPEN, UIJuice.OPEN_DB], ["ui_close", UIJuice.CLOSE, UIJuice.CLOSE_DB]]:
			UIJuice.inst.play(String(row[1]), float(row[2]))
			await _slot(tree, String(row[0]), 1.0)
	# music, each song from its middle, at the level the game plays it
	var mp := AudioStreamPlayer.new()
	mp.bus = "Music"
	main.add_child(mp)
	for track: String in SoundDirector.TRACK_GAIN.keys():
		if Settings.cl_shot.begins_with("soundmixq"):
			break   # the quick pass skips the songs (they are measured in the full "soundmix" pass)
		var path := "res://assets/audio/music/%s.mp3" % track
		if not ResourceLoader.exists(path):
			continue
		mp.stream = load(path)
		mp.volume_db = SoundDirector.track_db(track)
		mp.play(mp.stream.get_length() * 0.45)
		await _slot(tree, "music_" + track, 12.0)
		mp.stop()
		await tree.create_timer(0.3).timeout
	# music + walking: the everyday mix (wind and animals back on)
	sd.set_process(true)
	mp.stream = load("res://assets/audio/music/jingle_bells.mp3")
	mp.volume_db = SoundDirector.track_db("jingle_bells")
	mp.play(20.0)
	var drv: Driver = p.bot
	drv.move_input = Vector2(0, -1)
	drv.turn = 2.6
	await _slot(tree, "everyday_music_plus_walking", 8.0)
	drv.move_input = Vector2.ZERO
	mp.stop()
	for label: String in _peaks:
		var pk: Dictionary = _peaks[label]
		print("[labpeak] %-34s SFX %6.1f  UI %6.1f  Music %6.1f  Master %6.1f" % [label, pk.SFX, pk.UI, pk.Music, pk.Master])


# ------------------------------------------------------------------------------ event hooks
static func _n(id: String) -> int:
	var n := 0
	for e in _ev:
		if String(e[0]) == id:
			n += 1
	return n


static func _check(what: String, ok: bool, extra: String = "") -> void:
	print("[hook] %s %s %s" % ["PASS" if ok else "FAIL", what, extra])


static func _hooks(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var sd := SoundDirector.inst
	# ---- door bell: in and out of every walk-in store
	for shop: String in StoreInteriors.WALK_IN:
		_ev.clear()
		p.global_position = StoreInteriors.room_center(shop) + Vector3(0, 0.3, 0)
		p.velocity = Vector3.ZERO
		await tree.create_timer(1.0).timeout
		var n_in := _n("shop_bell")
		p.global_position = StoreInteriors.outside(shop) + Vector3(0, 0.3, 0)
		p.velocity = Vector3.ZERO
		await tree.create_timer(1.0).timeout
		_check("door bell " + shop, n_in == 1 and _n("shop_bell") == 2, "in=%d out=%d" % [n_in, _n("shop_bell") - n_in])
	# ---- hands: take a thing off a shelf, put it back
	var shop0 := String(StoreInteriors.WALK_IN[0])
	p.global_position = StoreInteriors.room_center(shop0) + Vector3(0, 0.3, 0)
	await tree.create_timer(1.2).timeout
	var sells: Array = Defs.SHOPS[shop0].get("sells", [])
	if not sells.is_empty():
		_ev.clear()
		Game.request("shelf_take", [shop0, String(sells[0])])
		await tree.create_timer(0.8).timeout
		var held := String(Game.carry.get(p.peer_id, ""))
		_check("take off the shelf", _n("pickup") == 1, "carrying '%s' sounds=%s" % [held, str(_ids())])
		_ev.clear()
		Game.request("shelf_return", [shop0, String(sells[0])])
		await tree.create_timer(0.8).timeout
		_check("put back on the shelf", _n("putdown") == 1, "carrying '%s' sounds=%s" % [String(Game.carry.get(p.peer_id, "")), str(_ids())])
	# ---- build and remove a decoration on the ranch
	var rc := MapBuilder.RANCH.get_center()
	p.global_position = Vector3(rc.x + 3.0, MapBuilder.height(rc.x + 3.0, rc.y) + 0.5, rc.y)
	await tree.create_timer(1.5).timeout
	var btype := String(Defs.BUILDS.keys()[0])
	var before := Game.buildings.size()
	_ev.clear()
	Game.request("build", [btype, float(rc.x), float(rc.y), 0.0])
	await tree.create_timer(0.8).timeout
	_check("build " + btype, Game.buildings.size() == before + 1 and _n("pop") == 1, "sounds=%s" % str(_ids()))
	if Game.buildings.size() > before:
		_ev.clear()
		Game.request("unbuild", [int(Game.buildings[Game.buildings.size() - 1].id)])
		await tree.create_timer(0.8).timeout
		_check("remove it again", Game.buildings.size() == before and _n("remove") == 1, "sounds=%s" % str(_ids()))
	# ---- campfire crackle
	var fire: Node3D = null
	for l in tree.get_nodes_in_group("always_light"):
		var par := l.get_parent() as Node3D
		if par and "campfire" in par.scene_file_path:
			fire = par
	if fire == null:
		_check("campfire", false, "no campfire found on the map")
	else:
		p.global_position = fire.global_position + Vector3(4.0, 0.6, 0)
		await tree.create_timer(4.0).timeout
		var cam := p.get_viewport().get_camera_3d()
		var on := sd._fire_snd != null and sd._fire_snd.playing
		_check("campfire crackles when near", on, "fire at %s, camera %.1f m away, sound %.1f m away" % [str(Vector3i(fire.global_position)), cam.global_position.distance_to(fire.global_position), (sd._fire_snd.global_position.distance_to(cam.global_position) if sd._fire_snd else -1.0)])
		p.global_position = fire.global_position + Vector3(90.0, 0, 0)
		p.global_position.y = MapBuilder.height(p.global_position.x, p.global_position.z) + 0.5
		await tree.create_timer(4.0).timeout
		_check("campfire stops when far", sd._fire_snd != null and not sd._fire_snd.playing)
	# ---- night: owl and wolf
	Game.minutes = 23.0 * 60.0
	p.global_position = _find(p, "snow")
	await tree.create_timer(1.0).timeout
	_ev.clear()
	sd._owl_t = 0.5
	sd._wolf_t = 1.5
	await tree.create_timer(4.0).timeout
	var cam2 := p.get_viewport().get_camera_3d()
	for id: String in ["owl", "wolf"]:
		var far := -1.0
		for e in _ev:
			if String(e[0]) == id:
				far = (e[1] as Vector3).distance_to(cam2.global_position)
		_check("night " + id, _n(id) == 1, "night=%s, %.0f m away, next one in %.0f s" % [str(Game.is_night()), far, sd._owl_t if id == "owl" else sd._wolf_t])
	Game.minutes = 12.0 * 60.0
	_ev.clear()
	sd._owl_t = 0.5
	sd._wolf_t = 0.5
	await tree.create_timer(2.5).timeout
	_check("no owl / wolf by day", _n("owl") + _n("wolf") == 0)
	# ---- in and out of a parked car: doors yes, crash no
	var car: Vehicle = null
	for v in tree.get_nodes_in_group("vehicles"):
		if v is Vehicle and not ((v as Vehicle).vtype in ["sled", "gizmo", "tumbleweed"]) and Game.driver_of(String(v.name)) == 0:
			if car == null or v.global_position.distance_to(p.global_position) < car.global_position.distance_to(p.global_position):
				car = v
	if car:
		for round_i in 3:
			p.global_position = car.global_position + car.global_transform.basis.x * 2.2 + Vector3(0, 0.4, 0)
			await tree.create_timer(1.0).timeout
			_ev.clear()
			p.do_interact_bot()
			await tree.create_timer(2.2).timeout
			var seated := p.seat_vehicle != null
			var got_in := _ids()
			_ev.clear()
			p.do_interact_bot()
			await tree.create_timer(2.5).timeout
			_check("car in/out %d (%s)" % [round_i + 1, car.vtype], seated and p.seat_vehicle == null and _n("crash") + _n("crash_body") == 0, "in=%s out=%s car speed now %.1f m/s" % [str(got_in), str(_ids()), car.linear_velocity.length()])
	print("[lab] pool: %d 3D players, busy now %d" % [sd._pool.size(), sd._pool.filter(func(a: AudioStreamPlayer3D) -> bool: return a.playing).size()])


# ------------------------------------------------------------------------------ place sounds
static func _places(main: Node, p: Player) -> void:
	var tree := main.get_tree()
	var sd := SoundDirector.inst
	p.global_position = _find(p, "snow")
	await tree.create_timer(1.5).timeout
	# ---- every file named in the mix table is there
	var missing: Array = []
	var files := 0
	for id: String in sd.bank.keys():
		for f in sd.bank[id].f:
			files += 1
			if sd._stream(String(f)) == null:
				missing.append("%s: %s" % [id, String(f).get_file()])
	for id: String in sd.loops.keys():
		files += 1
		if sd._loop(String(sd.loops[id].f)) == null:
			missing.append("loop %s: %s" % [id, String(sd.loops[id].f).get_file()])
	_check("every sound file loads", missing.is_empty(), "%d files, %d names, %d loops, missing=%s" % [files, sd.bank.size(), sd.loops.size(), str(missing)])
	# ---- every place sound plays by name through the one call other seats use
	var names: Array = ["arc_coin", "arc_jump", "arc_hit", "arc_over", "arc_high", "arc_blip", "slot_stop", "slot_win",
		"wheel_tick", "card_flip", "card_shuffle", "chip", "skate", "skate_stop", "mug_clink", "race_beep", "race_go",
		"crowd_cheer", "punch", "punch_big", "tumble", "bear_growl", "bear_roar", "air_wrench", "spray", "spray_shake",
		"nav_arrived", "nav_set", "baby_chicken", "baby_duck", "baby_turkey", "baby_cow", "baby_goat", "baby_sheep",
		"baby_pig", "baby_horse", "baby_donkey", "baby_dog"]
	var silent: Array = []
	for id: String in names:
		_ev.clear()
		var cam := p.get_viewport().get_camera_3d()
		SoundDirector.at(id, cam.global_position + Vector3(0, 0, -3.0))
		await tree.create_timer(0.35).timeout
		if _n(id) != 1:
			silent.append(id)
	_check("place sounds play by name", silent.is_empty(), "%d names, silent=%s" % [names.size(), str(silent)])
	_ev.clear()
	SoundDirector.at("no_such_sound", p.global_position)
	SoundDirector.ui("no_such_sound")
	SoundDirector.loop(null, "river")
	SoundDirector.loop(p, "no_such_loop")
	await tree.create_timer(0.6).timeout
	_check("unknown names do nothing", _ev.is_empty() and sd._loop_snd.is_empty())
	SoundDirector.loop(p, "no_such_loop", false)
	# ---- loops: start near, follow, stop far, stop when the node goes, at most LOOP_VOICES
	var here := p.global_position
	var spot := Node3D.new()
	main.add_child(spot)
	spot.global_position = here + Vector3(5, 1, 0)
	for id: String in sd.loops.keys():
		if bool(sd.loops[id].night):
			Game.minutes = 23.0 * 60.0
		SoundDirector.loop(spot, id)
		await tree.create_timer(1.0).timeout
		var on := sd._loop_snd.size() == 1 and (sd._loop_snd.values()[0] as AudioStreamPlayer3D).playing
		var bus := String((sd._loop_snd.values()[0] as AudioStreamPlayer3D).bus) if on else "-"
		SoundDirector.loop(spot, id, false)
		await tree.create_timer(0.9).timeout
		_check("loop " + id, on and sd._loop_snd.is_empty(), "bus %s" % bus)
		Game.minutes = 12.0 * 60.0
	SoundDirector.loop(spot, "city_night")
	await tree.create_timer(1.0).timeout
	_check("city night loop is silent by day", sd._loop_snd.is_empty())
	SoundDirector.loop(spot, "city_night", false)
	SoundDirector.loop(spot, "river")
	await tree.create_timer(1.0).timeout
	spot.global_position = here + Vector3(12, 1, 0)
	await tree.create_timer(0.3).timeout
	var follows := sd._loop_snd.size() == 1 and (sd._loop_snd.values()[0] as AudioStreamPlayer3D).global_position.distance_to(spot.global_position) < 0.1
	spot.global_position = here + Vector3(200, 1, 0)
	await tree.create_timer(1.0).timeout
	var far_off := sd._loop_snd.is_empty()
	spot.global_position = here + Vector3(5, 1, 0)
	await tree.create_timer(1.0).timeout
	var back := sd._loop_snd.size() == 1
	spot.queue_free()
	await tree.create_timer(1.0).timeout
	_check("loop follows its node, stops far away, comes back, ends with the node", follows and far_off and back and sd._loop_snd.is_empty() and SoundDirector._loop_req.is_empty(), "follows=%s far=%s back=%s left=%d asked=%d" % [str(follows), str(far_off), str(back), sd._loop_snd.size(), SoundDirector._loop_req.size()])
	var many: Array = []
	for i in 14:
		var n := Node3D.new()
		main.add_child(n)
		n.global_position = here + Vector3(2.0 + i * 2.0, 1, 3)
		SoundDirector.loop(n, "river")
		many.append(n)
	await tree.create_timer(1.2).timeout
	var playing := sd._loop_snd.size()
	var nearest := true
	for key: String in sd._loop_snd.keys():
		if (sd._loop_snd[key] as AudioStreamPlayer3D).global_position.distance_to(here) > 2.0 + SoundDirector.LOOP_VOICES * 2.0 + 4.0:
			nearest = false
	for n: Node3D in many:
		n.queue_free()
	await tree.create_timer(1.0).timeout
	_check("14 river pieces -> only the nearest %d play" % SoundDirector.LOOP_VOICES, playing == SoundDirector.LOOP_VOICES and nearest and sd._loop_snd.is_empty(), "played %d, after freeing %d" % [playing, sd._loop_snd.size()])
	print("[lab] pool: %d 3D players, loop players now %d" % [sd._pool.size(), sd._loop_snd.size()])
