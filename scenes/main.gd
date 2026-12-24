extends Node
## Root: owns the UI layer and the World; handles starting/stopping sessions.

var world: World = null
var ui: GameUI
var _quit_t := 0.0
var _starting := false
var pending_new_ranch := false
var _attempt := 0
var pending_sandbox := false


const DAY_TRACKS := ["jingle_bells", "deck_the_halls", "we_wish_you_a_merry_christmas", "nouvelle_noel", "adeste_fideles_waltz"]
const NIGHT_TRACKS := ["silent_night", "adeste_fideles_waltz"]
var music: AudioStreamPlayer
var _track_i := 0


func _start_music() -> void:
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	add_child(music)
	music.finished.connect(_next_track)
	# the shared Ranch Radio replaces the background music while it is on
	Events.radio_changed.connect(func() -> void:
		if Radio.is_audible():
			music.stop()
		elif not music.playing:
			_next_track())
	_track_i = randi() % DAY_TRACKS.size()
	_next_track()


func _next_track() -> void:
	if Settings.cl_bot or Settings.cl_shot != "" or DisplayServer.get_name() == "headless" or Radio.is_audible():
		return
	var list: Array = NIGHT_TRACKS if (Game.active and Game.is_night()) else DAY_TRACKS
	_track_i = (_track_i + 1) % list.size()
	var path := "res://assets/audio/music/%s.mp3" % list[_track_i]
	if ResourceLoader.exists(path):
		music.stream = load(path)
		music.volume_db = SoundDirector.track_db(list[_track_i])
		music.play()


func _ready() -> void:
	get_tree().auto_accept_quit = true
	print("[yard] %d ms since the game started: engine, autoloads and scripts are loaded" % Time.get_ticks_msec())   # --- yard --- start-up clock
	_start_music()
	ui = GameUI.new()
	ui.name = "UI"
	add_child(ui)
	print("[yard] %d ms since the game started: music and menus are made" % Time.get_ticks_msec())   # --- yard ---
	Net.connection_failed.connect(_on_connection_failed)
	Net.server_closed.connect(func() -> void: end_session("The host closed the game."))
	Steamworks.join_requested_from_overlay.connect(func(id: int) -> void: start_join_steam(id))
	if Settings.cl_steam_host:
		call_deferred("start_host", true)
	elif Settings.cl_host:
		call_deferred("start_host", false)
	elif Settings.cl_join != "":
		call_deferred("start_join_ip", Settings.cl_join)
	elif OS.get_cmdline_user_args().has("--restart-test"):   # proof of the restart after a session (looks like a player's game)
		ui.show_menu()
		call_deferred("_restart_test")
	else:
		ui.show_menu()
		if Settings.cl_menu_msg != "":
			ui.show_error(Settings.cl_menu_msg)
	if Settings.cl_shot == "ui":
		call_deferred("_shot_ui")
	elif Settings.cl_shot == "uimotion":
		call_deferred("_shot_ui_motion")
	elif Settings.cl_shot == "uimap":
		call_deferred("_shot_ui_map")
	elif Settings.cl_shot == "uikeys":
		call_deferred("_test_ui_keys")
	elif Settings.cl_shot == "uiinv":
		call_deferred("_test_ui_inventory")
	elif Settings.cl_shot == "uimenu":
		call_deferred("_shot_ui_menu")
	elif Settings.cl_shot == "uihud":
		call_deferred("_shot_ui_hud")
	elif Settings.cl_shot == "uipanels":
		call_deferred("_shot_ui_panels")
	elif Settings.cl_shot == "menuclick":
		call_deferred("_test_menu_click")
	elif Settings.cl_shot.begins_with("creator"):
		call_deferred("_shot_creator")
	elif Settings.cl_shot != "":
		call_deferred("_shot_mode")


var _perf_t := 0.0
var _frames := 0
var _worst_ms := 0.0
var _last_sent := 0
var _last_recv := 0


func _log_perf(delta: float) -> void:
	_frames += 1
	_worst_ms = maxf(_worst_ms, delta * 1000.0)
	_perf_t += delta
	if _perf_t < 10.0:
		return
	var fps := _frames / _perf_t
	var line := "[perf] fps=%.1f worst_frame=%.1fms draw_calls=%d objects=%d players=%d" % [fps, _worst_ms, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)), Net.players.size()]
	var peer := multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer and multiplayer.is_server():
		var host := (peer as ENetMultiplayerPeer).host
		if host:
			var sent := int(host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA))
			var recv := int(host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA))
			line += " up=%.1fKB/s down=%.1fKB/s" % [sent / 1024.0 / _perf_t, recv / 1024.0 / _perf_t]
	if multiplayer.is_server() and Game.active:
		line += " wallet=%d plots=%s animals=%d" % [Game.wallet, str(Game.plots.map(func(p: Dictionary) -> int: return int(p.s) + (10 if p.c != "" else 0)).reduce(func(a: int, b: int) -> int: return a + b, 0)), Game.animals.size()]
	elif Game.active:
		line += " wallet=%d plots=%s animals=%d" % [Game.wallet, str(Game.plots.map(func(p: Dictionary) -> int: return int(p.s) + (10 if p.c != "" else 0)).reduce(func(a: int, b: int) -> int: return a + b, 0)), Game.animals.size()]
	print(line)
	_perf_t = 0.0
	_frames = 0
	_worst_ms = 0.0


func _process(delta: float) -> void:
	if world != null and (Settings.cl_bot or Settings.cl_host):
		_log_perf(delta)
	if Settings.cl_quit_after > 0.0:
		_quit_t += delta
		if _quit_t >= Settings.cl_quit_after:
			print("[main] quit-after reached")
			if multiplayer.is_server() and world:
				Game.save_game()
			get_tree().quit()


func _restart_test() -> void:
	start_host(false)
	await Events.session_started
	print("[restart-test] session started, leaving in 5 s")
	await get_tree().create_timer(5.0).timeout
	end_session("restart test: back at the menu")


var _built_world := false   # a world was built in this process (the next one gets a fresh process: end_session)


func _make_world() -> void:
	_built_world = true
	print("[yard] %d ms since the game started: the world build begins" % Time.get_ticks_msec())   # --- yard --- start-up clock
	if world:
		world.queue_free()
		world = null
	world = World.new()
	world.name = "World"
	add_child(world)
	move_child(world, 0)


func start_host(steam: bool) -> void:
	if _starting:
		return
	if steam and not Steamworks.available:
		Steamworks.retry_init()   # Steam may have been started after the game
		if not Steamworks.available:
			# say it BEFORE the valley is built (it used to build for 30 s, then drop back to the menu)
			ui.show_error("Steam isn't running, so friends can't join through Steam.
Start Steam (and sign in), then press Host again - or choose \"Host without Steam\".")
			return
	_starting = true
	_attempt += 1
	ui.show_loading("Building the ranch...")
	await get_tree().process_frame
	await get_tree().process_frame
	var sandbox := pending_sandbox or Settings.cl_sandbox
	Game.set_aside_old_saves(sandbox)   # --- full version, step 0 --- a first-playtest ranch is kept on disk under another name before anything new is saved
	if pending_new_ranch or Settings.cl_new or not Game.load_game(sandbox):
		Game.new_world(sandbox)
	_make_world()
	world._on_state_loaded()
	if steam:
		Net.call_deferred("host_steam")
		var ok: bool = await _await_connection()
		if not ok:
			return
	else:
		Net.host_enet(Settings.cl_port if Settings.cl_port > 0 else Net.PORT)
		if not Net.is_online():
			_starting = false
			return
	_starting = false
	ui.enter_game()
	Events.session_started.emit()


func _await_connection() -> bool:
	var my_attempt := _attempt
	var result := [false, false]
	var ok_cb := func() -> void:
		result[0] = true
		result[1] = true
	var fail_cb := func(_r: String) -> void:
		result[0] = true
	Net.connection_ok.connect(ok_cb, CONNECT_ONE_SHOT)
	Net.connection_failed.connect(fail_cb, CONNECT_ONE_SHOT)
	var t := 0.0
	while not result[0] and t < 20.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	if Net.connection_ok.is_connected(ok_cb):
		Net.connection_ok.disconnect(ok_cb)
	if Net.connection_failed.is_connected(fail_cb):
		Net.connection_failed.disconnect(fail_cb)
	if my_attempt != _attempt:
		return false  # a newer attempt (or a cancel) superseded this one
	if not result[1]:
		if not result[0]:
			_on_connection_failed("Timed out while connecting.")
		return false
	return true


func start_join_ip(address: String) -> void:
	if _starting:
		return
	_starting = true
	_attempt += 1
	ui.show_loading("Connecting to %s..." % address)
	await get_tree().process_frame
	_make_world()
	Net.call_deferred("join_enet", address)
	var ok: bool = await _await_connection()
	_starting = false
	if ok:
		ui.enter_game()
		Events.session_started.emit()


func start_join_steam(lobby_id: int) -> void:
	if _starting or world != null:
		return
	_starting = true
	_attempt += 1
	ui.show_loading("Joining your friend's ranch...")
	await get_tree().process_frame
	_make_world()
	Net.call_deferred("join_steam", lobby_id)
	var ok: bool = await _await_connection()
	_starting = false
	if ok:
		ui.enter_game()
		Events.session_started.emit()


func _on_connection_failed(reason: String) -> void:
	_starting = false
	print("[main] connection failed: %s" % reason)
	end_session(reason)


func end_session(reason: String = "") -> void:
	_attempt += 1
	_starting = false
	if Net.hosting and Game.active:
		Game.save_game()
	Net.leave()
	Game.end_session()
	if world:
		world.queue_free()
		world = null
	ui.show_menu()
	if reason != "":
		ui.show_error(reason)
	Events.session_ended.emit(reason)
	# A second or third valley built in the same process crashed the game (owner, 18:03: old worlds leave
	# caches and memory behind). Back at the menu, a player's game restarts itself, so every ranch gets a clean
	# process (about 10 s). Test runs (host/join/bot/flow/shots on the command line) never restart.
	if _built_world and not (Settings.cl_autostart or Settings.cl_bot or Settings.cl_flow or Settings.cl_shot != "" 			or Settings.cl_steam_host or Settings.cl_drive_test != ""):
		ui.show_loading("Back to the main menu...")
		await get_tree().process_frame
		await get_tree().process_frame
		var a := PackedStringArray(["--"])
		if reason != "":
			a.append_array(PackedStringArray(["--menu-msg", reason]))
		OS.set_restart_on_exit(true, a)
		get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if world and Net.hosting and Game.active:
			Game.save_game()


# Screenshot helper: --shot <prefix> runs a scripted camera tour and saves PNGs to shots/.
func _shot_mode() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	while world == null or get_tree().get_first_node_in_group("local_player") == null:
		await get_tree().process_frame
	ui.visible = false
	var p := get_tree().get_first_node_in_group("local_player") as Player
	await get_tree().create_timer(2.0).timeout
	if Settings.cl_shot.begins_with("ext_"):
		# feature seats (scripts/ext): --shot ext_<seat>...
		await Ext.shot(Settings.cl_shot.substr(4), self, p)
		return
	if Settings.cl_shot.begins_with("checkmp"):
		await (load("res://tools/check_coop.gd") as GDScript).call("run", self, p)   # (check) co-op driver
		return
	if Settings.cl_shot.begins_with("place"):
		await Poi.shot(self, p)
		return
	if Settings.cl_shot.begins_with("checknp"):   # final playability check "newplayer" (tools/check_newplayer.gd)
		await (load("res://tools/check_newplayer.gd") as GDScript).call("run", self, p)
		return
	if Settings.cl_shot.begins_with("qabuild"):   # building as a friend, the unpleasant moments (tools/qa_build_friend.gd)
		await (load("res://tools/qa_build_friend.gd") as GDScript).call("run", self, p)
		return
	if Settings.cl_shot.begins_with("qaland"):   # a friend clears wild land over the network (tools/qa_land_friend.gd)
		await (load("res://tools/qa_land_friend.gd") as GDScript).call("run", self, p)
		return
	# --- mapc seat --- the roads of the new map: proof tour (tools/mapc_tour.gd)
	if Settings.cl_shot.begins_with("mapc"):
		await (load("res://tools/mapc_tour.gd") as GDScript).call("run", self, p)
		return
	# --- mapc seat end ---
	# --- mape seat --- traffic of the new map: pictures, soak, cost (tools/plan_traffic_shots.gd)
	if Settings.cl_shot.begins_with("mape"):
		await (load("res://tools/plan_traffic_shots.gd") as GDScript).call("run", self, p)
		return
	# --- mape seat end ---
	# --- map seat --- what is wrong with the roads and what stands on them (tools/map_audit.gd)
	if Settings.cl_shot.begins_with("mapaudit"):
		await (load("res://tools/map_audit.gd") as GDScript).call("run", self, p)
		return
	if Settings.cl_shot.begins_with("mapguard"):   # the ground guard: ten far teleports never fall through (tools/map_guard_tour.gd)
		await (load("res://tools/map_guard_tour.gd") as GDScript).call("run", self, p)
		return
	if Settings.cl_shot.begins_with("maprehouse"):   # the re-housing recipe on three places (tools/map_rehouse_tour.gd)
		await (load("res://tools/map_rehouse_tour.gd") as GDScript).call("run", self, p)
		return
	if Settings.cl_shot.begins_with("rh1town"):   # --- rh1 seat --- the town's re-housed places (tools/rh1_tour.gd)
		await (load("res://tools/rh1_tour.gd") as GDScript).call("run", self, p)
		return
	if Settings.cl_shot.begins_with("rh2fish"):   # --- rh2 seat --- fishing on the new map with a friend watching (tools/rh2_fish.gd)
		await (load("res://tools/rh2_fish.gd") as GDScript).call("run", self, p)
		return
	if Settings.cl_shot.begins_with("rh2"):   # --- rh2 seat --- the country places on their pads (tools/rh2_tour.gd)
		await (load("res://tools/rh2_tour.gd") as GDScript).call("run", self, p)
		return
	if Settings.cl_shot.begins_with("mapcorner"):   # the new map's proof corner: six pictures and its numbers (tools/map_corner_tour.gd)
		await (load("res://tools/map_corner_tour.gd") as GDScript).call("run", self, p)
		return
	# --- map seat end ---
	# --- mapd seat --- lots and ordinary buildings of the new map: pictures, audit, numbers (tools/mapd_tour.gd)
	if Settings.cl_shot.begins_with("mapd"):
		await (load("res://tools/mapd_tour.gd") as GDScript).call("run", self, p)
		return
	# --- mapd seat end ---
	# --- mapb seat --- ground, water and forest of the new map: pictures and numbers (tools/mapb_tour.gd)
	if Settings.cl_shot.begins_with("mapb"):
		await (load("res://tools/mapb_tour.gd") as GDScript).call("run", self, p)
		return
	# --- mapb seat end ---
	if Settings.cl_shot.begins_with("census"):   # what the renderer has to draw, per place (tools/draw_census.gd)
		await (load("res://tools/draw_census.gd") as GDScript).call("run", self, p)
		return
	if Settings.cl_shot.begins_with("trafficlab") or Settings.cl_shot.begins_with("trafficsoak") or Settings.cl_shot.begins_with("trafficwheels") 			or Settings.cl_shot.begins_with("trafficpark") or Settings.cl_shot.begins_with("trafficrush"):
		await _traffic_lab(p)
		return
	if Settings.cl_shot.begins_with("rag"):
		await _shot_ragdoll(p)
		return
	if Settings.cl_shot.begins_with("xmas"):
		await _shot_xmas(p)
		return
	if Settings.cl_shot.begins_with("group"):
		await _shot_group(p)
		return
	if Settings.cl_shot.begins_with("walk"):
		await _shot_walk()
		return
	if Settings.cl_shot.begins_with("ranchshot"):   # ranch layout before/after cameras (tools/shot_ranch.gd)
		await ShotRanch.run(self, p)
		return
	if Settings.cl_shot.begins_with("roads"):   # road look before/after tour (tools/shot_roads.gd)
		await ShotRoads.run(self, p)
		return
	if Settings.cl_shot.begins_with("pen_"):   # newer ranch animals in their pen (tools/shot_animals.gd)
		await ShotAnimals.run(self, p)
		return
	if Settings.cl_shot.begins_with("motion"):
		await _shot_motion()
		return
	if Settings.cl_shot.begins_with("perfprof"):
		await _perf_prof()
		return
	if Settings.cl_shot.begins_with("bench"):
		await _bench()
		return
	if Settings.cl_shot.begins_with("fish"):
		# play one round of ice fishing automatically and photograph each phase
		var sp: Vector3 = MapDense.fish_spots()[0]
		var away := (Vector3(MapBuilder.POND_C.x, sp.y, MapBuilder.POND_C.y) - sp).normalized()
		p.global_position = sp + away * 1.3 + Vector3(0, 0.3, 0)
		await get_tree().create_timer(0.6).timeout
		ui.visible = true
		if Settings.cl_shot == "fishside":
			# close side view for judging the cast, the bobber and the catch in motion
			var ice := FishingSession.ice_point(sp)
			var side := away.cross(Vector3.UP).normalized()
			var fcam := Camera3D.new()
			fcam.fov = 50
			world.add_child(fcam)
			_attach_fx(fcam)
			fcam.current = true
			fcam.global_position = ice + side * 3.4 + away * 1.6 + Vector3(0, 1.5, 0)
			fcam.look_at(ice + away * 0.7 + Vector3(0, 0.85, 0))
		p.start_fishing(sp)
		await get_tree().create_timer(0.25).timeout
		_save_shot("cast")
		await get_tree().create_timer(1.0).timeout
		_save_shot("wait")
		p.fishing.wait_for = 0.0
		await get_tree().create_timer(0.3).timeout
		_save_shot("bite")
		p.fishing.press()
		var tt := 0.0
		var shot_reel := false
		while p.fishing and p.fishing.phase == "reel" and tt < 15.0:
			if p.fishing.tension < 0.45:
				p.fishing.press()
			await get_tree().create_timer(0.12).timeout
			tt += 0.12
			if tt > 1.5 and not shot_reel:
				_save_shot("reel")
				shot_reel = true
		await get_tree().create_timer(0.3).timeout
		_save_shot("landed")
		await get_tree().create_timer(0.9).timeout
		_save_shot("holdup")
		await get_tree().create_timer(2.6).timeout
		_save_shot("again")
		print("[fish] inventory after: ", Game.inventory)
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("bedspot"):
		await _shot_bedspot(p)
		return
	if Settings.cl_shot.begins_with("babies"):
		await _shot_babies(p)
		return
	if Settings.cl_shot.begins_with("cropgrow"):
		await _shot_cropgrow(p)
		return
	if Settings.cl_shot.begins_with("pens"):
		await _shot_pens(p)
		return
	if Settings.cl_shot.begins_with("sound"):
		await preload("res://tools/sound_lab.gd").run(self, p)
		return
	if Settings.cl_shot.begins_with("heistai"):
		await preload("res://tools/heist_ai_test.gd").run(self, p)
		return
	if Settings.cl_shot.begins_with("heistchase"):
		await preload("res://tools/heist_chase_test.gd").run(self, p, _save_shot)
		return
	if Settings.cl_shot.begins_with("heist"):
		PoliceCar.debug = true
		var hh: Heist = get_tree().get_first_node_in_group("heist")
		hh._refresh_cargo()
		await _shot_heist(p)
		return
	if Settings.cl_shot.begins_with("pallet"):
		var pp := Defs.pallet_pos("general")
		pp.y = MapBuilder.height(pp.x, pp.z)
		var pcam := Camera3D.new()
		world.add_child(pcam)
		pcam.current = true
		pcam.global_position = pp + Vector3(5.5, 3.0, 6.0)
		pcam.look_at(pp + Vector3(0, 0.8, 0), Vector3.UP)
		await get_tree().create_timer(1.0).timeout
		_save_shot("general")
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("faces"):
		# a line-up of derpy faces, up close
		ui.visible = false
		var base := p.global_position + Vector3(0, 0, -6)
		var looks := [["googly", "none", "button"], ["googly", "buck_teeth", "big"], ["wonky", "tongue", "button"], ["sleepy", "both", "long"], ["googly", "tongue", "big"], ["normal", "buck_teeth", "button"]]
		var rigs: Array = []
		for i in looks.size():
			var a := Settings.random_appearance()
			a.eyes = looks[i][0]
			a.derp = looks[i][1]
			a.nose = looks[i][2]
			var r := CharacterRig.new()
			world.add_child(r)
			r.build(a)
			r.global_position = base + Vector3(-3.0 + i * 1.2, 0, 0)
			rigs.append(r)
		var fcam := Camera3D.new()
		fcam.fov = 35
		world.add_child(fcam)
		fcam.current = true
		fcam.global_position = base + Vector3(0, 1.25, 4.2)
		fcam.look_at(base + Vector3(0, 1.05, 0), Vector3.UP)
		for k in 3:
			for r in rigs:
				(r as CharacterRig).animate(0.016, Vector3.ZERO, true, "walk")
			await get_tree().create_timer(0.7).timeout
			_save_shot("lineup_%d" % k)
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("trailer2"):   # the beat-cut trailer: scripts/trailer2.gd, tools/make_trailer2.sh
		var tr2: Node = (load("res://scripts/trailer2.gd") as GDScript).new()
		add_child(tr2)
		await tr2.call("run", self, world, p, ui)
		return
	if Settings.cl_shot.begins_with("trailer"):
		var tr := Trailer.new()
		add_child(tr)
		await tr.run(self, world, p, ui)
		return
	if Settings.cl_shot.begins_with("stores"):
		await _shot_stores(p)
		return
	if Settings.cl_shot.begins_with("roster"):
		# every playable character: the people, then the animals
		ui.visible = false
		p.visible = false
		Game.minutes = 11.5 * 60.0
		var rcam := Camera3D.new()
		rcam.fov = 36
		world.add_child(rcam)
		_attach_fx(rcam)
		rcam.current = true
		for group in [HumanBody.PEOPLE, HumanBody.ANIMALS]:
			var base := p.global_position + Vector3(0, 0, -8)
			var rigs: Array = []
			var n: int = group.size()
			for i in n:
				var a := Settings.random_appearance()
				a.char = group[i]
				a.hat = "none"
				a.glasses = false
				var r := CharacterRig.new()
				world.add_child(r)
				r.build(a)
				var ang := (float(i) / float(n - 1) - 0.5) * 1.6
				r.global_position = base + Vector3(sin(ang) * 7.0, 0, -cos(ang) * 3.0 + 2.0)
				r.global_position.y = MapBuilder.height(r.global_position.x, r.global_position.z)
				r.rotation.y = -ang * 0.5
				rigs.append(r)
			rcam.global_position = base + Vector3(0, 2.0, 9.5)
			rcam.look_at(base + Vector3(0, 0.9, 0), Vector3.UP)
			var t := 0.0
			var k := 0
			while t < 1.4:
				for r in rigs:
					(r as CharacterRig).animate(0.016, Vector3.ZERO, true, "walk")
				await get_tree().process_frame
				t += get_process_delta_time()
				if k == 10:
					(rigs[0] as CharacterRig).play_emote("wave")
				k += 1
			_save_shot("people" if group == HumanBody.PEOPLE else "animals")
			for r in rigs:
				(r as Node).queue_free()
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("humans"):
		await _shot_humans(p)
		return
	if Settings.cl_shot.begins_with("seats"):
		await _shot_seats(p)
		return
	if Settings.cl_shot.begins_with("hats"):
		await _shot_hats(p)
		return
	if Settings.cl_shot.begins_with("heads"):
		await _shot_heads(p)
		return
	if Settings.cl_shot.begins_with("animlab"):
		await _shot_animlab(p)
		return
	if Settings.cl_shot.begins_with("film"):
		await _shot_film(p)
		return
	if Settings.cl_shot.begins_with("carry"):
		# close-ups of every kind of carried thing: is it held the way a person would hold it?
		ui.visible = false
		Game.minutes = 11.0 * 60.0
		var ccam := Camera3D.new()
		ccam.fov = 38
		world.add_child(ccam)
		ccam.current = true
		var cf := -p.global_transform.basis.z
		var cr := p.global_transform.basis.x
		# "carry_all" = a spread of body sizes and animals; "carry_<char>" = one character
		var cwho: Array = [""]
		var csel := Settings.cl_shot.trim_prefix("carry").trim_prefix("_")
		if csel == "all":
			cwho = ["hoodie", "king", "beach", "farmer", "shiba", "deer", "cow", "horse"]
		elif HumanBody.MODELS.has(csel):
			cwho = [csel]
		for cid in cwho:
			var ctag := ""
			if cid != "":
				_shot_set_char(p, String(cid))
				ctag = String(cid) + "_"
				await get_tree().create_timer(0.4).timeout
			var ctall: float = maxf(p.rig.human.height, 1.0) if p.rig.human else 1.75
			for it in ["goods:seed_carrot:5", "goods:feed:3", "goods:kit_fence:1", "goods:fish_trout:1", "xmas_tree", "gift_sack", "food:burger:3"]:
				Game._set_carry(Net.my_id(), it)
				await get_tree().create_timer(0.9).timeout
				ccam.global_position = p.global_position + cf * 2.3 + cr * 1.4 + Vector3(0, 1.25, 0)
				ccam.look_at(p.global_position + Vector3(0, 0.85, 0), Vector3.UP)
				await get_tree().process_frame
				_save_shot(ctag + it.replace(":", "_") + "_front")
				ccam.global_position = p.global_position + cr * 2.6 + Vector3(0, 1.1, 0)
				ccam.look_at(p.global_position + Vector3(0, 0.85, 0), Vector3.UP)
				await get_tree().process_frame
				_save_shot(ctag + it.replace(":", "_") + "_side")
				if cid != "" and it in ["xmas_tree", "gift_sack"]:
					# close on the head and shoulder: does the load touch the face?
					ccam.global_position = p.global_position + cf * 1.5 + cr * 0.5 + Vector3(0, ctall * 0.95, 0)
					ccam.look_at(p.global_position + Vector3(0, ctall * 0.85, 0), Vector3.UP)
					await get_tree().process_frame
					_save_shot(ctag + it + "_close")
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("hold"):
		# close-ups of the character holding each hand item, in rest and action poses
		ui.visible = false
		var hcam := Camera3D.new()
		hcam.fov = 40
		world.add_child(hcam)
		hcam.current = true
		var fwd := -p.global_transform.basis.z
		var right := p.global_transform.basis.x
		hcam.global_position = p.global_position + fwd * 2.4 - right * 1.3 + Vector3(0, 1.3, 0)
		hcam.look_at(p.global_position + Vector3(0, 0.95, 0), Vector3.UP)
		var hsel := Settings.cl_shot.trim_prefix("hold").trim_prefix("_")
		if HumanBody.MODELS.has(hsel):
			_shot_set_char(p, hsel)   # "hold_<char>"
			await get_tree().create_timer(0.4).timeout
		for it in [["hoe", "use"], ["axe", "use"], ["watering_can", "use"], ["fishing_rod", ""], ["burger", "eat"], ["cocoa_mug", ""], ["fish_trout", "use"]]:
			p.hold_in_hand(it[0])
			await get_tree().create_timer(0.5).timeout
			_save_shot("%s_rest" % it[0])
			if it[1] != "":
				# the same motion the game plays for that thing
				var motion: String = Player.tool_motion(it[0]) if it[1] == "use" else String(it[1])
				p.rig.play_emote(motion)
				await get_tree().create_timer({"chop": 0.56, "pour": 0.6, "cheer": 0.6}.get(motion, 0.28)).timeout
				_save_shot("%s_%s" % [it[0], it[1]])
				await get_tree().create_timer(1.6).timeout   # let the motion finish before the next thing
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("kits"):
		# every ranch vehicle fully upgraded, photographed one by one
		var full := {"engine": 2, "tires": 2, "suspension": 2, "cargo": 2, "festive": 2}
		for v in Game.vehicles:
			Game._sync_upgrades(String(v.name), full)
		Game.minutes = 17.5 * 60.0
		var kcam := Camera3D.new()
		world.add_child(kcam)
		kcam.current = true
		var shots := 0
		for v in Game.vehicles:
			if String(v.type) in ["sled"] or shots >= 6:
				continue
			var car: Node3D = world.get_vehicle(String(v.name))
			if car == null:
				continue
			var fwd := -car.global_transform.basis.z
			kcam.global_position = car.global_position + fwd * 5.5 + car.global_transform.basis.x * 3.0 + Vector3(0, 2.4, 0)
			kcam.look_at(car.global_position + Vector3(0, 0.8, 0), Vector3.UP)
			await get_tree().create_timer(0.6).timeout
			_save_shot(String(v.type))
			shots += 1
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("traffic"):
		# camera in front of a traffic car, looking back at it: we should see its face
		var tc := get_tree().get_first_node_in_group("traffic") as Node3D
		if tc:
			var cam := Camera3D.new()
			world.add_child(cam)
			cam.current = true
			for k in 3:
				await get_tree().create_timer(0.5).timeout
				var fwd := -tc.global_transform.basis.z
				if k == 2:
					cam.global_position = tc.global_position + Vector3(0, 14, 0.5)
				else:
					cam.global_position = tc.global_position + fwd * 7.0 + Vector3(2.0, 2.2, 0)
				cam.look_at(tc.global_position + Vector3(0, 0.6, 0), Vector3.UP)
				await RenderingServer.frame_post_draw
				_save_shot("front_%d" % k)
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("gfx"):
		await _shot_gfx(p)
		return
	if Settings.cl_shot.begins_with("tour"):
		await _shot_tour(p)
		return
	if Settings.cl_shot.begins_with("poi"):
		await _shot_list(p, [
			["aerial_north", Vector3(20, 150, 40), Vector3(20, 0, -200), 11.0],
			["aerial_south", Vector3(20, 150, -40), Vector3(20, 0, 200), 11.0],
			["pinewood", Vector3(-70, 8, -205), Vector3(40, 2, -210), 10.5],
			["riverside", Vector3(140, 8, 215), Vector3(20, 2, 220), 15.5],
			["east_avenue", Vector3(295, 7, -160), Vector3(295, 4, -60), 16.5],
			["north_pole", Vector3(-135, 7, -258), Vector3(-150, 3, -296), 16.8],
			["sled_hill", Vector3(-190, 12, 215), Vector3(-268, 20, 268), 12.0],
			["train_station", Vector3(232, 6, -92), Vector3(262, 3, -120), 12.5],
			["lumber_mill", Vector3(270, 8, 205), Vector3(300, 3, 234), 11.0],
			["campground", Vector3(185, 6, -270), Vector3(205, 1, -298), 17.2],
			["north_pole_night", Vector3(-135, 7, -258), Vector3(-150, 3, -296), 21.0],
			["east_avenue_night", Vector3(282, 6, -130), Vector3(300, 4, -80), 21.0],
		])
		return
	if Settings.cl_drive_test != "":
		await _shot_drive(p)
		return
	if Settings.cl_shot.begins_with("vkey"):
		ui.visible = true
		Game.minutes = 12.0 * 60.0
		var key_lab := VehicleLab.new()
		key_lab.main = self
		world.add_child(key_lab)
		await key_lab.run_key(world, _save_shot, Settings.cl_shot.substr(4))
		print("[vlab] key done")
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("vcourse") or Settings.cl_shot.begins_with("vnet"):
		ui.visible = false
		Game.minutes = 12.0 * 60.0
		var course: Node = load("res://scripts/vehicle_course.gd").new()
		course.set("main", self)
		world.add_child(course)
		if Settings.cl_shot == "vnetdrive":
			await course.call("run_net_drive", world, p)
		elif Settings.cl_shot == "vnetwatch":
			await course.call("run_net_watch", world)
		elif Settings.cl_shot == "vnetride":
			await course.call("run_net_watch", world, p)
		else:
			await course.call("run", world, _save_shot, Settings.cl_shot.substr(8) if Settings.cl_shot.length() > 8 else "")
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("vtyre"):
		ui.visible = false
		Game.minutes = 12.0 * 60.0
		var tyre_lab := VehicleLab.new()
		tyre_lab.main = self
		world.add_child(tyre_lab)
		await tyre_lab.run_tyres(world, _save_shot, Settings.cl_shot.substr(6) if Settings.cl_shot.length() > 6 else "")
		print("[vlab] tyres done")
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("vexit"):
		Game.minutes = 12.0 * 60.0
		var exit_lab := VehicleLab.new()
		exit_lab.main = self
		world.add_child(exit_lab)
		await exit_lab.run_exit(world, _save_shot, Settings.cl_shot.substr(6) if Settings.cl_shot.length() > 6 else "")
		print("[vlab] exit done")
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("vslope"):
		ui.visible = false
		Game.minutes = 12.0 * 60.0
		var slope_lab := VehicleLab.new()
		slope_lab.main = self
		world.add_child(slope_lab)
		await slope_lab.run_slope(world, _save_shot, Settings.cl_shot.substr(7) if Settings.cl_shot.length() > 7 else "")
		print("[vlab] slope done")
		get_tree().quit()
		return
	if Settings.cl_shot.begins_with("vlab") or Settings.cl_shot.begins_with("vfilm"):
		await _shot_vlab()
		return
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 900
	world.add_child(cam)
	var shots := [
		["aerial_west", Vector3(-60, 120, 160), Vector3(-60, 0, -40)],
		["aerial_east", Vector3(150, 110, 170), Vector3(170, 0, -20)],
		["maple_lane", Vector3(-30, 7, -70), Vector3(40, 2, -66)],
		["newer_city", Vector3(250, 6, 4), Vector3(330, 8, 0)],
		["snowberry", Vector3(-30, 9, 20), Vector3(-65, 2, 50)],
		["ranch_overview", Vector3(-170, 28, 40), Vector3(-220, 0, -5)],
		["player_close", p.global_position + Vector3(2.2, 1.4, 2.6), p.global_position + Vector3(0, 0.9, 0)],
		["fields", Vector3(-200, 8, -22), Vector3(-215, 0, -42)],
		["pens", Vector3(-205, 7, 50), Vector3(-220, 0, 28)],
		["town_street", Vector3(100, 6, 3), Vector3(170, 3, 0)],
		["plaza", Vector3(160, 6, 20), Vector3(176, 3, 48)],
		["cars", Vector3(-176, 3.5, 22), Vector3(-187, 0.8, 14)],
		["pond", Vector3(0, 15, 20), Vector3(30, 0, 62)],
	]
	var hours := [11.0, 11.0, 12.0, 16.8, 10.5, 10.0, 10.0, 12.0, 15.0, 13.0, 17.6, 9.5, 11.0]
	var i := 0
	for s in shots:
		Game.minutes = hours[i] * 60.0
		i += 1
		cam.global_position = s[1]
		cam.look_at(s[2], Vector3.UP)
		cam.current = true
		_attach_fx(cam)
		await get_tree().create_timer(1.2).timeout
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://shots/%s_%s.png" % [Settings.cl_shot, s[0]])
		print("[shot] saved ", s[0])
	# night shot of the plaza and the player cam
	Game.minutes = 21.0 * 60.0
	cam.global_position = Vector3(150, 7, 15)
	cam.look_at(Vector3(176, 3, 48), Vector3.UP)
	await get_tree().create_timer(1.2).timeout
	get_viewport().get_texture().get_image().save_png("res://shots/%s_night_plaza.png" % Settings.cl_shot)
	cam.current = false
	p.camera.current = true
	Game.minutes = 11.0 * 60.0
	await get_tree().create_timer(1.2).timeout
	get_viewport().get_texture().get_image().save_png("res://shots/%s_player_cam.png" % Settings.cl_shot)
	print("[shot] done")
	get_tree().quit()


## Clicks the "Join a friend" plank on the 3D signpost with a real mouse event and checks the card opens.
func _test_menu_click() -> void:
	await get_tree().create_timer(2.0).timeout
	var d: MenuDiorama = ui.diorama
	var plank: Node3D = d.planks["join"]
	var pos := d.cam.unproject_position(plank.global_transform * Vector3(0.8, 0, 0))
	pos *= get_viewport().get_visible_rect().size / Vector2(d.vp.size)
	pos = get_viewport().get_final_transform() * pos  # window pixels, like a real mouse
	print("[menuclick] signpost picture %s, screen %s, window %s" % [d.vp.size, get_viewport().get_visible_rect().size, get_window().size])
	# pointing: a mouse that really moves lights the plank under it, and puts the light out when it leaves
	for id: String in ["host", "creator", "", "join"]:
		var at := Vector2(1250, 520)
		if id != "":
			at = d.cam.unproject_position((d.planks[id] as Node3D).global_transform * Vector3(0.8, 0, 0))
			at *= get_viewport().get_visible_rect().size / Vector2(d.vp.size)
		var trace := ""
		for k in 40:
			if k < 4:
				get_viewport().warp_mouse(at + Vector2(k * 3 - 9, 0))  # moves the real pointer: the engine reads it too
			await get_tree().process_frame
			var now := "%s/%s" % [d._under, d._hovered]
			if not trace.ends_with(now + " "):
				trace += now + " "
		print("[menuclick] %s pointing at %s lights \"%s\" (under/lit over time: %s; pointer %s of %s, %d fps)" % ["ok   " if d._hovered == id else "WRONG", id if id != "" else "the snow", d._hovered, trace, get_viewport().get_mouse_position().round(), at.round(), Engine.get_frames_per_second()])
	for pressed in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = pressed
		mb.position = pos
		Input.parse_input_event(mb)
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(0.5).timeout
	print("[menuclick] clicked at %s -> join card visible: %s" % [pos, ui.join_box.visible])
	_save_shot("after")
	get_tree().quit()


## --shot ui: photographs every menu, card and HUD state (shots/ui_*.png). Run it at several
## window sizes (--window 0,0,W,H) to check scaling.
func _shot_ui() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	await _ui_wait(1.6)
	_save_shot("menu")
	ui._on_plank("host")
	await _ui_wait(0.7)
	_save_shot("menu_host")
	ui._on_plank("join")
	await _ui_wait(0.7)
	_save_shot("menu_join")
	ui._on_lobbies([{"id": 1, "name": "Mabel's ranch", "members": 3, "code": "XMAS42", "friend": true},
		{"id": 2, "name": "A very long lobby name that goes on and on and on", "members": 9, "code": "SNOW77", "friend": false}])
	ui.show_error("Could not open port 24640 (is another game already hosting?)")
	await _ui_wait(0.7)
	_save_shot("menu_join_lobbies")
	ui.show_error("Different game version: the host has 0.9.4 (net 12), you have 0.9.3 (net 11). Everyone needs the same build of Big Head Ranch.")
	await _ui_wait(0.4)
	_save_shot("menu_error_version")
	ui.show_error("That ranch is full (10 players max).")
	await _ui_wait(0.4)
	_save_shot("menu_error_full")
	ui._menu_show("")
	if ui.diorama:
		ui.diorama.nav(1)
		ui.diorama.nav(1)
	await _ui_wait(0.6)
	_save_shot("menu_keyboard")
	ui._on_plank("help")
	await _ui_wait(0.9)
	_save_shot("menu_help")
	ui._close_panel()
	ui.open_creator(false)
	await _ui_wait(1.4)
	_save_shot("creator")
	ui._creator_app["char"] = "horse"
	ui._build_creator()
	await _ui_wait(1.4)
	_save_shot("creator_animal")
	ui._creator_app["char"] = "astronaut"
	ui._build_creator()
	await _ui_wait(1.4)
	_save_shot("creator_ownhat")
	ui._close_panel()
	ui.open_settings()
	await _ui_wait(0.8)
	_save_shot("settings_menu")
	ui._close_panel()
	ui.open_credits()
	await _ui_wait(0.8)
	_save_shot("credits")
	ui._close_panel()
	ui.show_loading("Connecting to 192.168.0.100...")
	await _ui_wait(0.7)
	_save_shot("loading_join")
	ui.loading.visible = false
	Settings.cl_new = true
	start_host(false)
	while get_tree().get_first_node_in_group("local_player") == null:
		await get_tree().process_frame
	Game.minutes = 10.0 * 60.0
	Settings.tutorial_step = 0
	await _ui_wait(2.0)
	_save_shot("hud_new_player")
	Settings.tutorial_step = 3
	var tr_was: Variant = Game.missions.get("tree_rush", {})
	Game.missions["tree_rush"] = {"state": "active", "delivered": 2, "target": 5, "deadline": Game.abs_hours() + 5.5}
	ui._refresh_hud()
	await _ui_wait(0.6)
	_save_shot("hud_new_player_job")
	Game.missions["tree_rush"] = tr_was
	ui._refresh_hud()
	Settings.tutorial_step = Settings.TUTORIAL.size()  # the rest of the tour shows the normal jobs list
	await _ui_wait(0.6)
	_save_shot("hud_full")  # full Food and Energy: no bars at all
	var np := get_tree().get_first_node_in_group("local_player")
	np.set("hunger", 64.0)
	np.set("energy", 41.0)
	Events.needs_changed.emit(64.0, 41.0)
	await _ui_wait(0.3)
	_save_shot("hud")
	Game.minutes = 23.0 * 60.0
	await _ui_wait(1.5)
	_save_shot("hud_night")
	Game.minutes = 10.0 * 60.0
	await _ui_wait(0.8)
	ui._show_intro()
	await _ui_wait(0.9)
	_save_shot("intro")
	ui._close_panel()
	await _ui_wait(0.3)
	var pp := get_tree().get_first_node_in_group("local_player") as Node
	pp.set_process(false)  # keep the player from replacing the test prompt
	Events.interact_prompt.emit("E: Plant Carrot seeds (6)   Q: change seed")
	Events.carry_changed.emit("goods:carrot:5")
	for t in ["Ranch saved.", "Mabel joined the ranch!", "SPLAT! Pip got you with a charged snowball!"]:
		Events.toast.emit(t)
	ui.wanted_stars.stars = 2
	ui.wanted_stars.visible = true
	Radio._rate.clear()
	Radio._handle(1, "mode", ["fm"])
	ui.big_message("BUSTED!", "$500 fine, and the Sheriff took the loot")
	await _ui_wait(1.2)
	_save_shot("hud_busy")
	ui.wanted_stars.visible = false
	Events.carry_changed.emit("")
	Events.interact_prompt.emit("E: Sell all stored produce at your Ranch Stand (60% price - stores in town pay full)")
	await _ui_wait(0.5)
	_save_shot("hud_long_prompt")
	Events.interact_prompt.emit("")
	for sv in get_tree().get_nodes_in_group("vehicles"):
		if sv is Vehicle and (sv as Vehicle).vtype == "sled":
			pp.set_physics_process(false)
			pp.seat_vehicle = sv
			await _ui_wait(0.4)
			_save_shot("hud_sled")
			pp.seat_vehicle = null
			pp.set_physics_process(true)
			break
	pp.set_process(true)
	ui.chat_edit.visible = true
	ui.chat_edit.text = "anyone want to go fishing?"
	await _ui_wait(0.4)
	_save_shot("chat")
	ui._close_chat()
	Input.action_press("player_list")
	await _ui_wait(0.5)
	_save_shot("players")
	Input.action_release("player_list")
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p and p.build:
		p.build.toggle()
		p.set_process(false)
		Events.interact_prompt.emit("E: Put Carrot x5 into ranch storage")
		await _ui_wait(0.8)
		_save_shot("build")
		p.build.toggle()
		Events.interact_prompt.emit("")
		p.set_process(true)
	ui.open_help()
	await _ui_wait(0.9)
	_save_shot("help")
	ui._close_panel()
	for sid in ["general", "dealer", "garage", "bank", "livestock", "hardware", "diner", "clinic", "market", "realty", "gas", "stand"]:
		ui.open_shop(sid)
		await _ui_wait(0.8)
		_save_shot("shop_" + sid)
	ui._close_panel()
	ui.open_pause()
	await _ui_wait(0.8)
	_save_shot("pause")
	ui.open_map()
	await _ui_wait(0.9)
	_save_shot("map")
	ui._close_panel()
	ui.open_settings()
	await _ui_wait(0.8)
	_save_shot("settings")
	ui._close_panel()
	ui.open_radio()
	await _ui_wait(0.9)
	_save_shot("radio")
	ui._close_panel()
	ui.big_message("Good morning!", "Winter day 2")
	await _ui_wait(0.9)
	_save_shot("morning")
	end_session("The host closed the game.")
	await _ui_wait(1.2)
	_save_shot("menu_error")
	print("[shot] ui done")
	get_tree().quit()


## Every business card in its own skin (ui seat): shots/uipanels_<w>_<shop>.png. No --host.
func _shot_ui_panels() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	var tag := "uipanels_%d" % DisplayServer.window_get_size().x
	Settings.cl_new = true
	start_host(false)
	while get_tree().get_first_node_in_group("local_player") == null:
		await get_tree().process_frame
	Settings.tutorial_step = Settings.TUTORIAL.size()
	Game.minutes = 11.0 * 60.0
	Game.inventory["carrot"] = 12
	Game.inventory["egg"] = 6
	await _ui_wait(2.0)
	var only := OS.get_environment("UI_PANELS")
	for sid in ["general", "stand", "diner", "livestock", "dealer", "hardware", "market", "clinic", "garage", "realty", "gas", "coffee"]:
		if only != "" and not only.split(",").has(sid):
			continue
		var tabs: Array = ui.GEN_TABS if sid == "general" else [""]
		for tb in tabs:
			if tb != "":
				ui._shop_tab["general"] = tb   # the everything-store: one picture per aisle tab
			ui.open_shop(sid)
			await _ui_wait(0.9)
			var nm: String = sid if tb == "" else "%s_%s" % [sid, String(tb).to_lower()]
			get_viewport().get_texture().get_image().save_png("res://shots/%s_%s.png" % [tag, nm])
			print("[shot] saved ", nm)
	ui._close_panel()
	print("[shot] uipanels done")
	get_tree().quit()


## Slim play screen WITH the minimap, the loading page and the small panels (ui seat).
## Pictures: shots/uihud_<w>_<name>.png. No --host (the tour hosts by itself).
func _shot_ui_hud() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	var tag := "uihud_%d" % DisplayServer.window_get_size().x
	var snap := func(n: String) -> void:
		get_viewport().get_texture().get_image().save_png("res://shots/%s_%s.png" % [tag, n])
		print("[shot] saved ", n)
	await _ui_wait(1.2)
	ui.show_loading("Building the ranch...")
	await _ui_wait(1.6)
	snap.call("loading_a")
	await _ui_wait(3.0)
	snap.call("loading_b")
	ui.show_loading("Joining your friend's ranch...")
	await _ui_wait(5.6)
	snap.call("loading_join")
	ui.loading.visible = false
	Settings.cl_new = true
	start_host(false)
	while get_tree().get_first_node_in_group("local_player") == null:
		await get_tree().process_frame
	Settings.cl_shot = "ext_nav_uihud"  # the minimap hides itself in picture tours; this one wants it
	Settings.tutorial_step = Settings.TUTORIAL.size()
	Game.minutes = 10.0 * 60.0
	await _ui_wait(2.5)
	snap.call("walk_first")  # key hint still up, full bars
	var np := get_tree().get_first_node_in_group("local_player") as Player
	np.set("hunger", 64.0)
	np.set("energy", 41.0)
	Events.needs_changed.emit(64.0, 41.0)
	ui._hint_left = 0.01
	await _ui_wait(0.6)
	snap.call("walk_day")
	Game.minutes = 23.0 * 60.0
	await _ui_wait(1.5)
	snap.call("walk_night")
	Game.minutes = 10.0 * 60.0
	# a car with the fuel bar
	np.set_process(false)
	for cv in get_tree().get_nodes_in_group("vehicles"):
		if cv is Vehicle and (cv as Vehicle).vtype != "sled":
			np.set_physics_process(false)
			(cv as Vehicle).fuel = 0.42
			np.seat_vehicle = cv
			await _ui_wait(1.2)
			snap.call("car_" + (cv as Vehicle).vtype)
			np.seat_vehicle = null
			np.set_physics_process(true)
			break
	await _ui_wait(0.8)
	# busy: prompt, notes, banner, wanted stars, backpack strip, carrying
	var me := Net.my_id()
	Game.wallet = maxi(Game.wallet, 500000)
	Game._handle(me, "buy_backpack", [6])
	for c: String in ["food:cocoa:3", "goods:feed:3", "food:burger:2"]:
		Game._set_carry(me, c)
		Game._handle(me, "stash", [])
	Game._set_carry(me, "goods:carrot:5")
	Events.interact_prompt.emit("E: Plant Carrot seeds (6)   Q: change seed")
	for t in ["Ranch saved.", "Mabel joined the ranch!", "SPLAT! Pip got you with a charged snowball!"]:
		Events.toast.emit(t)
	ui.wanted_stars.stars = 2
	ui.wanted_stars.visible = true
	Radio._rate.clear()
	Radio._handle(1, "mode", ["fm"])
	ui.big_message("BUSTED!", "$500 fine, and the Sheriff took the loot")
	await _ui_wait(1.2)
	snap.call("busy")
	ui.wanted_stars.visible = false
	Events.interact_prompt.emit("E: Sell all stored produce at your Ranch Stand (60% price, stores in town pay full)")
	await _ui_wait(0.6)
	snap.call("long_prompt")
	Events.interact_prompt.emit("")
	Game._set_carry(me, "")
	# the Tab list
	Input.action_press("player_list")
	await _ui_wait(0.5)
	snap.call("players")
	Input.action_release("player_list")
	# build bar
	if np.build:
		np.build.toggle()
		await _ui_wait(0.8)
		snap.call("build")
		np.build.toggle()
	np.set_process(true)
	await _ui_wait(0.4)
	# panels
	for sid in ["gas", "stand"]:
		ui.open_shop(sid)
		await _ui_wait(0.8)
		snap.call("panel_" + sid)
	ui._close_panel()
	ui.open_pause()
	await _ui_wait(0.8)
	snap.call("panel_pause")
	ui._close_panel()
	ui.open_settings()
	await _ui_wait(0.8)
	snap.call("panel_settings")
	ui._close_panel()
	ui.open_help()
	await _ui_wait(0.9)
	snap.call("panel_help")
	ui._close_panel()
	print("[shot] uihud done")
	get_tree().quit()


func _ui_wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


## Quick look at the main menu only (plain, then with a plank picked by keyboard).
func _shot_ui_menu() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	await _ui_wait(1.6)
	_save_shot("menu")
	if ui.diorama:
		ui.diorama.nav(1)
		ui.diorama.nav(1)
	await _ui_wait(0.8)
	_save_shot("keyboard")
	print("[shot] uimenu done")
	get_tree().quit()


## One real key press and release through the normal input path.
func _ui_key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame
	await _ui_wait(0.25)


func _keys_say(ok: bool, what: String) -> void:
	print("[keys] %s %s" % ["ok   " if ok else "WRONG", what])


## The words on the button that has keyboard focus ("" when nothing has it).
func _focus_text() -> String:
	var f := get_viewport().gui_get_focus_owner()
	if f is Button:
		return (f as Button).text
	return "" if f == null else String(f.get_class())


## Presses Down / Tab until the focused button's words contain `word` (at most 40 presses).
func _keys_walk_to(word: String, key: Key = KEY_DOWN) -> bool:
	for i in 40:
		if _focus_text().contains(word):
			return true
		await _ui_key(key)
	return _focus_text().contains(word)


## Keyboard-only pass: walks the main menu and the in-game cards with real key presses and
## prints one "[keys] ok / WRONG" line per step. `-- --new --nosave --shot uikeys` (no --host).
func _test_ui_keys() -> void:
	await _ui_wait(1.6)
	var vp := get_viewport()
	if ui.diorama == null:
		print("[keys] WRONG no signpost menu (run with a window, not --headless)")
		get_tree().quit()
		return
	await _ui_key(KEY_ESCAPE)
	_keys_say(ui.menu.visible and ui.open_panel == "", "menu: Esc with nothing open changes nothing")
	await _ui_key(KEY_DOWN)
	_keys_say(ui.diorama.nav_id() == "host", "menu: Down picks the first plank (%s)" % ui.diorama.nav_id())
	await _ui_key(KEY_ENTER)
	_keys_say(ui.host_box.visible and vp.gui_get_focus_owner() is BaseButton, "menu: Enter opens the Host card with a button picked (%s)" % _focus_text())
	var first := _focus_text()
	await _ui_key(KEY_DOWN)
	_keys_say(_focus_text() != first and _focus_text() != "", "host card: Down moves to the next button (%s)" % _focus_text())
	await _ui_key(KEY_ESCAPE)
	_keys_say(not ui.host_box.visible and ui.diorama.nav_id() == "host", "host card: Esc closes it and the Host plank stays picked")
	await _ui_key(KEY_DOWN)
	await _ui_key(KEY_ENTER)
	_keys_say(ui.join_box.visible, "menu: Down + Enter opens the Join card (%s)" % _focus_text())
	await _ui_key(KEY_ESCAPE)
	_keys_say(not ui.join_box.visible, "join card: Esc closes it")
	await _ui_key(KEY_DOWN)
	await _ui_key(KEY_DOWN)
	_keys_say(ui.diorama.nav_id() == "settings", "menu: two more Downs reach Settings (%s)" % ui.diorama.nav_id())
	await _ui_key(KEY_ENTER)
	await _ui_wait(0.4)
	_keys_say(ui.open_panel == "settings" and _focus_text() != "", "menu: Enter opens Settings with something picked (%s)" % _focus_text())
	var seen := {}
	for i in 30:
		seen[vp.gui_get_focus_owner()] = true
		await _ui_key(KEY_TAB)
	_keys_say(seen.size() >= 12, "settings: Tab walks through %d different controls" % seen.size())
	_keys_say(await _keys_walk_to("Done", KEY_TAB), "settings: Tab reaches Done")
	await _ui_key(KEY_ENTER)
	await _ui_wait(0.3)
	_keys_say(ui.open_panel == "" and ui.menu_panel.visible, "settings: Enter on Done goes back to the menu")
	ui.diorama._mouse_hover("host", true)  # a plank sliding under a mouse pointer that is not moving
	_keys_say(ui.diorama.nav_id() == "settings", "menu: a resting mouse pointer does not steal the keyboard highlight (%s)" % ui.diorama.nav_id())
	ui.diorama._mouse_hover("host", false)
	await _ui_key(KEY_DOWN)
	await _ui_key(KEY_ENTER)
	await _ui_wait(0.4)
	_keys_say(ui.open_panel == "help", "menu: next plank + Enter opens How to play (%s)" % ui.open_panel)
	await _ui_key(KEY_ESCAPE)
	await _ui_wait(0.3)
	_keys_say(ui.open_panel == "", "how to play: Esc closes it")
	# ---- in the game
	Settings.cl_new = true
	start_host(false)
	while get_tree().get_first_node_in_group("local_player") == null:
		await get_tree().process_frame
	await _ui_wait(3.0)
	ui._close_panel()
	await _ui_wait(0.4)
	await _ui_key(KEY_ESCAPE)
	_keys_say(ui.open_panel == "pause", "game: Esc opens the pause card")
	_keys_say(_focus_text() == "Resume", "pause: Resume is picked when it opens with a key (%s)" % _focus_text())
	await _ui_key(KEY_DOWN)
	_keys_say(_focus_text() == "Character / outfit", "pause: Down goes to the next row (%s)" % _focus_text())
	await _ui_key(KEY_RIGHT)
	_keys_say(_focus_text() == "Settings", "pause: Right goes to the button beside it (%s)" % _focus_text())
	await _ui_key(KEY_UP)
	_keys_say(_focus_text() == "Resume", "pause: Up goes back to Resume (%s)" % _focus_text())
	await _ui_key(KEY_DOWN)
	await _ui_key(KEY_RIGHT)
	await _ui_key(KEY_ENTER)
	await _ui_wait(0.4)
	_keys_say(ui.open_panel == "settings" and _focus_text() != "", "pause: Enter opens Settings over it with something picked (%s)" % _focus_text())
	await _ui_key(KEY_ESCAPE)
	await _ui_wait(0.3)
	_keys_say(ui.open_panel == "" and ui.hud.visible, "settings in game: Esc closes it, back to the game (%s)" % ui.open_panel)
	for step: Array in [[KEY_M, "map"], [KEY_N, "radio"], [KEY_F1, "help"]]:
		await _ui_key(step[0])
		await _ui_wait(0.3)
		var opened: bool = ui.open_panel == step[1]
		await _ui_key(step[0])
		await _ui_wait(0.3)
		_keys_say(opened and ui.open_panel == "", "game: the %s key opens and closes its card" % step[1])
	await _ui_key(KEY_ESCAPE)
	_keys_say(await _keys_walk_to("How to play", KEY_TAB), "pause: Tab reaches How to play")
	await _ui_key(KEY_ENTER)
	await _ui_wait(0.4)
	await _ui_key(KEY_ESCAPE)
	await _ui_wait(0.3)
	_keys_say(ui.open_panel == "", "how to play from pause: Esc closes it")
	for shop: String in ["dealer", "hardware", "garage", "livestock"]:
		ui.open_shop(shop)
		await _ui_wait(0.5)
		var had := vp.gui_get_focus_owner() != null
		await _ui_key(KEY_DOWN)
		var top := _focus_text()
		var reached := await _keys_walk_to("Close")
		await _ui_key(KEY_ENTER)
		await _ui_wait(0.3)
		_keys_say(had and reached and ui.open_panel == "", "%s: something is picked on open (%s), Down goes to \"%s\", Down reaches Close (%s), Enter closes (%s)" % [shop, had, top, reached, ui.open_panel == ""])
	print("[shot] uikeys done")
	get_tree().quit()


## The map card at several zooms and places. `-- --new --nosave --shot uimap` (no --host).
func _shot_ui_map() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	await _ui_wait(1.6)
	Settings.cl_new = true
	start_host(false)
	while get_tree().get_first_node_in_group("local_player") == null:
		await get_tree().process_frame
	Game.minutes = 10.0 * 60.0
	await _ui_wait(3.0)
	ui._close_panel()
	await _ui_wait(0.4)
	var me := get_tree().get_first_node_in_group("local_player") as Node3D
	me.set_physics_process(false)
	for st: Array in [["valley", 0.0, Vector3.ZERO], ["ranch", 1.8, Vector3.ZERO], ["town", 1.8, Vector3(200, 3, 20)], ["town_close", 3.2, Vector3(200, 3, 20)], ["pond", 3.2, Vector3(40, 3, 80)], ["in_store", 1.8, StoreInteriors.entrance("clothes")]]:
		if st[2] != Vector3.ZERO:
			me.global_position = st[2]
		ui.open_map()
		await _ui_wait(0.2)
		for c in ui.panel_root.find_children("*", "Control", true, false):
			if c is MapScreen and float(st[1]) > 0.0:
				(c as MapScreen).zoom = st[1]
		await _ui_wait(0.6)
		_save_shot("map_" + String(st[0]))
		ui._close_panel()
		await _ui_wait(0.3)
	# still inside Cozy Threads: a prompt waits while a card is open and comes back after it
	Events.interact_prompt.emit("E: Leave Cozy Threads")
	await _ui_wait(0.4)
	ui.open_creator(true)
	await _ui_wait(0.9)
	print("[shot] prompt hidden under the mirror card: %s" % [not ui.prompt_box.visible])
	_save_shot("store_mirror")
	ui._close_panel()
	await _ui_wait(0.6)
	print("[shot] prompt back after the card: %s" % [ui.prompt_box.visible])
	_save_shot("store_prompt")
	print("[shot] uimap done")
	get_tree().quit()


func _inv_say(ok: bool, what: String) -> void:
	print("[inv] %s %s" % ["ok   " if ok else "WRONG", what])


## The button on the open card whose words begin with `word` (null when there is none).
func _card_button(word: String) -> Button:
	for b in ui.panel_root.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(word) and (b as Button).is_visible_in_tree() and not b.is_queued_for_deletion():
			return b as Button
	return null


## Inventory check with real key presses and clicks: the backpack strip, the card and its tabs,
## number keys, Take out / Swap, Next seed. `-- --new --nosave --shot uiinv` (no --host; a window).
func _test_ui_inventory() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	await _ui_wait(1.6)
	Settings.cl_new = true
	start_host(false)
	while get_tree().get_first_node_in_group("local_player") == null:
		await get_tree().process_frame
	Game.minutes = 10.0 * 60.0
	await _ui_wait(3.0)
	ui._close_panel()
	await _ui_wait(0.4)
	var me := Net.my_id()
	var p := get_tree().get_first_node_in_group("local_player") as Player
	p.set_physics_process(false)
	# --- no backpack yet
	await _ui_key(KEY_I)
	await _ui_wait(0.5)
	_inv_say(ui.open_panel == "inventory", "I opens the inventory card")
	_inv_say(not ui.backpack_bar.visible, "no backpack: no strip on the screen")
	_save_shot("no_backpack")
	await _ui_key(KEY_I)
	await _ui_wait(0.4)
	_inv_say(ui.open_panel == "", "I closes it again")
	# --- a 6-pocket backpack with three things, a pie in the hands
	Game.wallet = 500000
	Game._handle(me, "buy_backpack", [6])
	for c: String in ["food:cocoa:3", "goods:feed:3", "food:burger:2"]:
		Game._set_carry(me, c)
		Game._handle(me, "stash", [])
	Game._set_carry(me, "food:pie:3")
	Game.inventory["egg"] = 4
	Game.inventory["milk"] = 2
	Game.inventory["kit_lantern"] = 1
	Game.inventory["fish_perch"] = 3
	Events.inventory_changed.emit()
	await _ui_wait(0.8)
	_inv_say(ui.backpack_bar.visible and Game.backpack_items(me).size() == 3, "the strip shows once the backpack holds something (%s)" % str(Game.backpack_items(me)))
	_save_shot("strip")
	# --- 2 in the world: the feed crate comes out, the pie goes into pocket 2
	await _ui_key(KEY_2)
	await _ui_wait(0.4)
	_inv_say(String(Game.carry.get(me, "")) == "goods:feed:3" and String(Game.backpack_items(me)[1]) == "food:pie:3", "key 2 swaps pocket 2 with what you hold (holding %s)" % Game.carry.get(me, ""))
	await _ui_key(KEY_5)
	_inv_say(String(Game.carry.get(me, "")) == "goods:feed:3", "key 5 (an empty pocket) changes nothing")
	# --- the card: every tab, with the keyboard
	await _ui_key(KEY_I)
	await _ui_wait(0.6)
	_save_shot("all")
	var card_ok := true
	for c in ui.panel_root.find_children("*", "PanelContainer", true, false):
		var r := (c as Control).get_global_rect()
		if r.size.y > 200.0 and (r.position.y < 0.0 or r.end.y > get_viewport().get_visible_rect().size.y):
			card_ok = false
	_inv_say(card_ok, "the card fits on the screen")
	_inv_say(_focus_text() == "All", "keyboard: the card opens with the All tab picked (%s)" % _focus_text())
	for want: String in ["Tools", "Weapons and toys", "Food", "Drinks", "Seeds and ranch", "Other"]:
		await _ui_key(KEY_RIGHT)
		var on_tab := _focus_text()
		await _ui_key(KEY_ENTER)
		await _ui_wait(0.35)
		_inv_say(on_tab == want and _focus_text() == want and ui.open_panel == "inventory", "keyboard: Right + Enter shows the %s tab (%s)" % [want, ui._inv_tab])
		_save_shot("tab_" + ui._inv_tab)
	# --- mouse: back to All, Swap pocket 1, Next seed
	_ui_click(_card_button("All"))
	await _ui_wait(0.5)
	_inv_say(ui._inv_tab == "all", "mouse: a click on All goes back to everything")
	var swap := _card_button("Swap")
	_inv_say(swap != null, "full hands: the pocket buttons say Swap")
	if swap:
		_ui_click(swap)
		await _ui_wait(0.5)
	_inv_say(String(Game.carry.get(me, "")) == "food:cocoa:3" and String(Game.backpack_items(me)[0]) == "goods:feed:3", "mouse: Swap on pocket 1 hands you the cocoa (holding %s)" % Game.carry.get(me, ""))
	var w := get_tree().get_first_node_in_group("world")
	var seed0: String = w.selected_seed()
	var ns := _card_button("Next seed")
	var had_ns := ns != null  # the card is drawn again after the press, the old button is gone then
	if ns:
		ns.grab_focus()
		await _ui_key(KEY_ENTER)
		await _ui_wait(0.4)
	_inv_say(had_ns and String(w.selected_seed()) != seed0 and ui.open_panel == "inventory", "Next seed changes the seed and the card stays open (%s -> %s)" % [Defs.item_name(seed0), Defs.item_name(w.selected_seed())])
	# --- empty hands: Take out
	Game._set_carry(me, "")
	await _ui_wait(0.5)
	var take := _card_button("Take out")
	_inv_say(take != null, "empty hands: the pocket buttons say Take out")
	await _ui_key(KEY_3)
	await _ui_wait(0.5)
	_inv_say(String(Game.carry.get(me, "")) == "food:burger:2" and Game.backpack_items(me).size() == 2 and ui.open_panel == "inventory", "key 3 with the card open takes the burger out (%s left in the backpack)" % str(Game.backpack_items(me)))
	_save_shot("after_take")
	await _ui_key(KEY_ESCAPE)
	await _ui_wait(0.5)
	_inv_say(ui.open_panel == "", "Esc closes the card")
	_save_shot("strip_after")
	print("[shot] uiinv done")
	get_tree().quit()


## A real left click on the middle of a control, through the normal mouse input path.
func _ui_click(c: Control) -> void:
	var at := c.global_position + c.size * 0.5
	# the spot is in screen-layout units; when the window is smaller than the layout the plain
	# way lands beside the control, so take whichever way really puts the pointer on it
	var local := true
	for attempt in 2:
		var mm := InputEventMouseMotion.new()
		mm.position = at
		mm.global_position = at
		get_viewport().push_input(mm, local)
		var h := get_viewport().gui_get_hovered_control()
		if h == c or (h != null and c.is_ancestor_of(h)):
			break
		local = not local
	for down: bool in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = down
		mb.position = at
		mb.global_position = at
		get_viewport().push_input(mb, local)


## One picture strip of the UI in motion: `frames` crops of `rect`, one every `step` frames.
## Run with --fixed-fps 60 so every frame is exactly 1/60 s of animation.
func _film(n: String, frames: int, step: int, rect: Rect2i) -> void:
	var strip: Image = null
	for i in frames:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image().get_region(rect)
		if strip == null:
			strip = Image.create(rect.size.x * frames, rect.size.y, false, img.get_format())
		strip.blit_rect(img, Rect2i(Vector2i.ZERO, rect.size), Vector2i(rect.size.x * i, 0))
		for k in step:
			await get_tree().process_frame
	strip.save_png("res://shots/uimotion_%s.png" % n)
	print("[shot] saved ", n)


## UI motion check: film strips of cards opening / closing, button hover / press, toast notes,
## the money counter and the big banner. `-- --new --nosave --shot uimotion` (no --host).
func _shot_ui_motion() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	await _ui_wait(1.6)
	ui._on_plank("host")
	await _film("menu_card", 8, 3, Rect2i(1020, 140, 580, 380))
	Settings.cl_new = true
	start_host(false)
	while get_tree().get_first_node_in_group("local_player") == null:
		await get_tree().process_frame
	Game.minutes = 10.0 * 60.0
	await _ui_wait(3.0)
	ui._close_panel()
	await _ui_wait(0.5)
	var mid := Rect2i(480, 150, 640, 420)
	ui.open_pause()
	await _film("card_open", 12, 3, mid)
	await _ui_wait(0.6)
	var btn: BaseButton = null
	for nb in ui.panel_root.find_children("*", "Button", true, false):
		if (nb as Button).text == "Settings":
			btn = nb
	if btn:
		var br := Rect2i(Vector2i(btn.global_position) - Vector2i(30, 20), Vector2i(btn.size) + Vector2i(60, 40))
		btn.mouse_entered.emit()
		await _film("btn_hover", 6, 2, br)
		btn.button_down.emit()
		await _film("btn_down", 5, 1, br)
		btn.button_up.emit()
		await _film("btn_up", 6, 2, br)
		btn.mouse_exited.emit()
		await _film("btn_leave", 6, 2, br)
	# real mouse clicks from here: the pressed button sits on the card that is fading away
	if btn:
		_ui_click(btn)
	else:
		ui.open_settings()
	await _film("card_swap", 8, 2, mid)
	await _ui_wait(0.5)
	var done: Button = null
	for nb in ui.panel_root.find_children("*", "Button", true, false):
		if (nb as Button).text == "Done":
			done = nb
	print("[shot] after click on Settings: panel '", ui.open_panel, "', Done button found: ", done != null)
	if done:
		_ui_click(done)
	else:
		ui._close_panel()
	await _film("card_close", 6, 2, mid)
	await _ui_wait(0.4)
	print("[shot] after click on Done: panel '", ui.open_panel, "', leftovers: ", ui.panel_root.get_child_count() + ui.fade_root.get_child_count())
	Events.toast.emit("Ranch saved.")
	await _film("toast_in", 8, 3, Rect2i(1140, 380, 460, 140))
	Events.toast.emit("Mabel joined the ranch!")
	await _film("toast_second", 8, 3, Rect2i(1140, 340, 460, 220))
	await _ui_wait(3.4)
	await _film("toast_out", 12, 6, Rect2i(1140, 340, 460, 220))
	await _ui_wait(1.5)
	Game.wallet += 123400
	Events.wallet_changed.emit(Game.wallet)
	await _film("money", 10, 6, Rect2i(0, 0, 400, 130))
	await _ui_wait(1.0)
	Game.wallet -= 4500
	Events.wallet_changed.emit(Game.wallet)
	await _film("money_spend", 6, 6, Rect2i(0, 0, 400, 130))
	ui.big_message("Good morning!", "Winter day 2")
	await _film("banner_in", 8, 2, Rect2i(480, 80, 640, 170))
	ui._big_t = 1.1
	await _film("banner_out", 8, 9, Rect2i(480, 80, 640, 170))
	await _ui_wait(1.2)
	var mp := get_tree().get_first_node_in_group("local_player")
	if mp:
		mp.set_process(false)  # the player would clear our test prompt on its next frame
	Events.interact_prompt.emit("E: Plant Carrot seeds (6)   Q: change seed")
	await _film("prompt_in", 6, 2, Rect2i(400, 700, 800, 110))
	Events.interact_prompt.emit("E: Water the Carrot seeds")
	await _film("prompt_change", 4, 2, Rect2i(400, 700, 800, 110))
	Events.interact_prompt.emit("")
	await _film("prompt_out", 6, 2, Rect2i(400, 700, 800, 110))
	if mp:
		mp.set_process(true)
	# a spend right after an income: the note must not mix the two
	Game.wallet += 30000
	Events.wallet_changed.emit(Game.wallet)
	await _ui_wait(0.4)
	Game.wallet -= 4500
	Events.wallet_changed.emit(Game.wallet)
	await _film("money_mix", 4, 6, Rect2i(0, 0, 400, 130))
	var jobs := Rect2i(1180, 0, 420, 200)
	Settings.tutorial_step = 0
	await _ui_wait(0.6)
	Settings.tutorial_step = 1
	await _film("tip_next", 8, 3, jobs)
	Settings.tutorial_step = Settings.TUTORIAL.size()
	await _film("tip_done", 8, 3, jobs)
	# walking into a store: a banner that is still up fades away
	ui.big_message("Welcome to Big Head Ranch!", "WASD: walk  ·  Mouse: look  ·  E: use")
	await _ui_wait(0.8)
	var me := get_tree().get_first_node_in_group("local_player") as Node3D
	if me:
		var was := me.global_position
		me.set_physics_process(false)
		me.global_position = StoreInteriors.room_center("general") + Vector3(0, 1, 0)
		await _film("banner_store", 8, 10, Rect2i(400, 60, 800, 180))
		print("[shot] banner inside a store: visible ", ui.big_box.visible, ", time left ", ui._big_t)
		me.global_position = was
		me.set_physics_process(true)
	print("[shot] uimotion done")
	get_tree().quit()


func _shot_walk() -> void:
	var root := Node3D.new()
	world.add_child(root)
	var c := Vector3(-200, 0, -20)
	Townsfolk.spawn_crowd(root, Rect2(c.x - 1.0, c.z - 6.0, 2.0, 12.0), 3, 4242)
	var folk := root.get_children()
	for i in folk.size():
		var f: Townsfolk = folk[i]
		f.position = c + Vector3((i - 1) * 2.5, 0, 6)
		f.target = c + Vector3((i - 1) * 2.5, 0, -40)
		f.idle_t = 0.0
		f.speed = [1.4, 3.5, 6.8][i]
	var cam := Camera3D.new()
	cam.fov = 50
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	Game.minutes = 11.0 * 60.0
	for k in 8:
		var mid := (folk[1] as Node3D).global_position
		cam.global_position = mid + Vector3(6.5, 1.6, 1.5)
		cam.look_at(mid + Vector3(0, 0.9, 0))
		await get_tree().create_timer(0.13).timeout
		_save_shot("%d" % k)
	get_tree().quit()


func _bench() -> void:
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 900
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var views := [
		["old_town_street", Vector3(110, 2.2, 2), Vector3(200, 2, 0)],
		["plaza_market", Vector3(160, 2.5, 25), Vector3(176, 3, 50)],
		["pinewood_street", Vector3(-70, 2.2, -180), Vector3(60, 2, -180)],
		["newer_city", Vector3(295, 2.2, -150), Vector3(295, 3, 0)],
		["ranch_yard", Vector3(-185, 2.2, 0), Vector3(-230, 2, -20)],
		["paddock", Vector3(-150, 3.0, 52), Vector3(-146, 1, 34)],
		["forest_drive", Vector3(-150, 2.2, -100), Vector3(-150, 2, -250)],
		["overlook", Vector3(0, 40, 140), Vector3(80, 0, -50)],
	]
	Game.minutes = 12.0 * 60.0
	for v in views:
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		await get_tree().create_timer(0.8).timeout
		var t := 0.0
		var frames := 0
		var worst := 0.0
		while t < 3.0:
			await get_tree().process_frame
			var d := get_process_delta_time()
			t += d
			frames += 1
			worst = maxf(worst, d)
		_save_shot(String(v[0]))
		print("[bench] %-16s avg=%.2fms fps=%.0f worst=%.1fms draw_calls=%d prims=%dk process=%.1fms physics=%.1fms nodes=%d" % [v[0], t / frames * 1000.0, frames / t, worst * 1000.0, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	get_tree().quit()


## --shot perfprof: which part of the world costs CPU time? Switches each top-level World child
## off in turn (process + physics) at a busy town view and prints how much process/physics time it took.
func _perf_prof() -> void:
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 900
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	Game.minutes = 12.0 * 60.0
	var views := [
		["old_town_street", Vector3(110, 2.2, 2), Vector3(200, 2, 0)],
		["plaza_market", Vector3(160, 2.5, 25), Vector3(176, 3, 50)],
		["newer_city", Vector3(295, 2.2, -150), Vector3(295, 3, 0)],
		["ranch_yard", Vector3(-185, 2.2, 0), Vector3(-230, 2, -20)],
		["overlook", Vector3(0, 40, 140), Vector3(80, 0, -50)],
	]
	cam.global_position = views[0][1]
	await get_tree().create_timer(2.0).timeout
	print("[prof] skinned characters: ", _anim_census())
	# A/B/A/B: animation LOD on vs off at each view (other programs make single samples noisy)
	for v in views:
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		await get_tree().create_timer(1.5).timeout
		var sums := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
		for rep in 4:
			for on in [true, false]:
				Townsfolk.lod_enabled = on
				Wildlife.lod_enabled = on
				AnimLod.enabled = on
				await get_tree().create_timer(0.7).timeout
				var s: Array = await _prof_sample(1.0)
				var k := 0 if on else 1
				for j in 3:
					sums[k][j] += s[j] / 4.0
		Townsfolk.lod_enabled = true
		Wildlife.lod_enabled = true
		AnimLod.enabled = true
		print("[prof] %-16s LOD on: frame=%.2fms process=%.2fms physics=%.2fms | LOD off: frame=%.2fms process=%.2fms physics=%.2fms" % [v[0], sums[0][0], sums[0][1], sums[0][2], sums[1][0], sums[1][1], sums[1][2]])
		# what the builders' budget is counted in (docs/detail_check/netperf.md, "Performance budget")
		print("[prof] %-16s draw calls=%d objects=%d triangles=%dk" % [v[0], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)])
	cam.global_position = views[0][1]
	cam.look_at(views[0][2], Vector3.UP)
	await get_tree().create_timer(1.0).timeout
	print("[prof] skinned characters with LOD: ", _anim_census())
	print("[prof] memory static=%.0fMB video=%.0fMB objects=%d nodes=%d orphans=%d" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))])
	var census := {}
	for cls: String in ["MeshInstance3D", "MultiMeshInstance3D", "CollisionShape3D", "StaticBody3D", "RigidBody3D", "Area3D", "OmniLight3D", "SpotLight3D", "AnimationPlayer", "GPUParticles3D"]:
		census[cls] = world.find_children("*", cls, true, false).size()
	print("[prof] whole world: ", census)
	print("[prof] the nodes that are in no scene right now (pools and caches are fine, a growing list is a leak):")
	Node.print_orphan_nodes()
	get_tree().quit()


func _anim_census() -> Dictionary:
	var census := {}
	for hb in world.find_children("*", "HumanBody", true, false):
		var top: Node = hb
		while top.get_parent() != world:
			top = top.get_parent()
		var key := String(top.name).get_slice("_", 0)
		var a: AnimationPlayer = (hb as HumanBody).anim
		var mode := "none" if a == null else ("full" if a.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE and (hb as Node).can_process() else ("throttled" if (hb as Node).can_process() else "frozen"))
		var k2 := "%s/%s" % [key, mode]
		census[k2] = int(census.get(k2, 0)) + 1
	return census


func _prof_sample(secs: float) -> Array:
	var t := 0.0
	var frames := 0
	var pr := 0.0
	var ph := 0.0
	while t < secs:
		await get_tree().process_frame
		t += get_process_delta_time()
		frames += 1
		pr += Performance.get_monitor(Performance.TIME_PROCESS)
		ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	return [t / frames * 1000.0, pr / frames * 1000.0, ph / frames * 1000.0]


## --shot motion (netperf): judge the cosmetic crowd IN MOTION, not in one still. For townsfolk,
## wildlife, the story people and - when started on a joined client - the other players it saves a
## film strip each (8 frames over one second, shots/motion_<name>.png) and prints how far the
## planted foot slides over the ground ("slide", 0 % = perfect) and how far the body points away
## from where it is going ("crab"). The "approach" strips look at one person from beyond the draw
## distance down to close up (pop-in, frozen or bind poses). "--shot motionnight" = same at night,
## "--shot motionremote" = the host watches a joining friend instead (start the friend with --bot).
func _shot_motion() -> void:
	var cam := Camera3D.new()
	cam.fov = 28
	cam.far = 900
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var night := Settings.cl_shot.contains("night")
	Game.minutes = (22.5 if night else 12.0) * 60.0
	var tag := "night_" if night else ""
	# "--shot motionremote" on the HOST: wait for a friend to join (start it with --bot), then watch it
	var as_host := Settings.cl_shot.contains("remote")
	if as_host:
		var waited := 0.0
		while waited < 60.0 and get_tree().get_nodes_in_group("players").size() < 2:
			await get_tree().create_timer(0.5).timeout
			waited += 0.5
		await get_tree().create_timer(4.0).timeout
	if not multiplayer.is_server() or as_host:
		# joined client: watch the other players (start the host with --bot so it walks around)
		for pl in get_tree().get_nodes_in_group("players"):
			var rp := pl as Player
			if rp == null or rp.is_local or rp.rig == null or rp.rig.human == null:
				continue
			var nm := "%sremote_%s" % [tag, rp.name]
			await _motion_wait_moving(rp, cam, 25.0)
			await _motion_strip(nm, rp, rp.rig.human, cam)
			for pass_i in 4:
				await _motion_wait_moving(rp, cam, 15.0)
				await _motion_measure("%s_%d" % [nm, pass_i], rp, rp.rig.human, cam, true)
				await _motion_net_ab("%s_%d" % [nm, pass_i], rp, cam, 18.0)
		get_tree().quit()
		return
	var folk: Array = world.find_children("*", "Townsfolk", true, false)
	var person: Townsfolk = null
	var dog: Townsfolk = null
	for f in folk:
		var tf := f as Townsfolk
		if tf.rig == null or tf.rig.human == null:
			continue
		if tf.rig.human.is_animal and dog == null:
			dog = tf
		elif not tf.rig.human.is_animal and person == null and tf.area.position.x > 100.0 and tf.area.size.x > 100.0:
			person = tf
	# walking speed: slowest and fastest stroll, then a dog
	for cfg in [["folk_slow", person, 0.9], ["folk_fast", person, 1.6], ["folk_dog", dog, 1.3]]:
		var tf2: Townsfolk = cfg[1]
		if tf2 == null:
			continue
		var start := Vector3(tf2.area.position.x + 6.0, 0.0, tf2.area.get_center().y)
		start.y = maxf(MapBuilder.height(start.x, start.z), 0.06)
		_motion_send_folk(tf2, start, start + Vector3(minf(tf2.area.size.x - 8.0, 24.0), 0, 0), float(cfg[2]))
		await _motion_follow(tf2, tf2.rig.human, cam, 1.2)
		await _motion_measure(tag + String(cfg[0]), tf2, tf2.rig.human, cam, false)
		await _motion_strip(tag + String(cfg[0]), tf2, tf2.rig.human, cam)
	# turning round: new target straight behind
	if person:
		for mode in ["old", "new"]:
			Townsfolk.smooth_turn = mode == "new"
			for rep_i in 2:
				var here := person.position
				person.rotation.y = -PI * 0.5   # facing +X, the new target is straight behind
				_motion_send_folk(person, here, here - Vector3(12.0, 0, 0), 1.3)
				if rep_i == 0:
					await _motion_measure("%sfolk_turn_%s" % [tag, mode], person, person.rig.human, cam, false, 1.5)
				else:
					await _motion_strip("%sfolk_%s_turn" % [tag, mode], person, person.rig.human, cam, 0.16)
			# a short walk straight ahead and the stop at its end
			var here2 := person.position
			person.rotation.y = -PI * 0.5
			_motion_send_folk(person, here2, here2 + Vector3(2.6, 0, 0), 1.3)
			await _motion_measure("%sfolk_stop_%s" % [tag, mode], person, person.rig.human, cam, false, 2.8)
		Townsfolk.smooth_turn = true
	# wildlife: one of each kind
	var seen := {}
	for c in world.find_children("*", "Node3D", true, false):
		var cr := c as Wildlife.Critter
		if cr == null or cr.body == null or seen.has(cr.model):
			continue
		seen[cr.model] = true
		var a := cr.area.get_center()
		var from := Vector3(a.x - minf(cr.area.size.x * 0.4, 9.0), 0.0, a.y)
		from.y = maxf(MapBuilder.height(from.x, from.z), 0.06)
		cr.position = from
		cr.target = Vector3(a.x + minf(cr.area.size.x * 0.4, 9.0), 0.0, a.y)
		cr.target.y = maxf(MapBuilder.height(cr.target.x, cr.target.z), 0.06)
		cr._from = from
		cr._len = maxf(0.1, cr.target.distance_to(from))
		cr.idle_t = 0.0
		cr._check = 0.0
		await _motion_follow(cr, cr.body, cam, 1.6)
		await _motion_measure(tag + "wild_" + cr.model, cr, cr.body, cam, false)
		await _motion_strip(tag + "wild_" + cr.model, cr, cr.body, cam)
	# coming closer from beyond the draw distance: a walking townsperson, then the story people
	var targets: Array = []
	if person:
		var s2 := Vector3(person.area.position.x + 30.0, 0.0, person.area.get_center().y)
		s2.y = maxf(MapBuilder.height(s2.x, s2.z), 0.06)
		_motion_send_folk(person, s2, s2 + Vector3(60.0, 0, 0), 1.2)
		targets.append(["folk", person, person.rig.human, Vector3(-1, 0, 0)])
	for nm2 in ["NPC_Pip", "NPC_Mayor_Mabel", "Santa"]:
		var n := world.find_child(nm2 + "*", true, false) as Node3D
		if n == null:
			continue
		var hbs := n.find_children("*", "HumanBody", true, false)
		if not hbs.is_empty():
			targets.append([nm2, n, hbs[0], n.global_transform.basis.z])
	for t in targets:
		await _motion_approach("%sapproach_%s" % [tag, t[0]], t[1], t[2], cam, t[3])
	get_tree().quit()


func _motion_send_folk(tf: Townsfolk, from: Vector3, to: Vector3, spd: float) -> void:
	tf.position = from
	tf.target = Vector3(to.x, from.y, to.z)
	tf._leg_from = from
	tf._leg_len = maxf(0.1, tf.target.distance_to(from))
	tf.idle_t = 0.0
	tf.speed = spd
	tf._spd = 0.0   # from a standing start
	tf._lod_t = 0.0


## Side-on camera that keeps the whole body in a 280 px wide column of the picture.
func _motion_aim(sub: Node3D, hb: HumanBody, cam: Camera3D, top: float = 0.0) -> void:
	var span := maxf(hb.length * 1.7, 1.25)
	var dist := 6.44 * span
	var fwd := -sub.global_transform.basis.z
	if hb.get_parent() is Wildlife.Critter:
		fwd = sub.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP).normalized()
	if top > 0.0:
		side = Vector3(0, 0, -1)   # fixed view from the street while the body turns
	var mid := sub.global_position + Vector3(0, hb.height * 0.5, 0)
	var space := world.get_world_3d().direct_space_state
	var best := side
	for sgn in [1.0, -1.0]:
		var q := PhysicsRayQueryParameters3D.create(mid, mid + side * sgn * dist + Vector3(0, 1.0, 0), 1)
		if space.intersect_ray(q).is_empty():
			best = side * sgn
			break
	cam.global_position = mid + best * dist * (1.0 - top) + Vector3(0, 1.0 + dist * top, 0)
	cam.look_at(mid, Vector3.UP)


func _motion_follow(sub: Node3D, hb: HumanBody, cam: Camera3D, secs: float) -> void:
	var t := 0.0
	while t < secs:
		_motion_aim(sub, hb, cam)
		await get_tree().process_frame
		t += get_process_delta_time()


func _motion_wait_moving(sub: Player, cam: Camera3D, max_secs: float) -> void:
	var t := 0.0
	var moving := 0.0
	var prev := sub.global_position
	while t < max_secs and moving < 0.5:
		_motion_aim(sub, sub.rig.human, cam)
		await get_tree().process_frame
		var d := get_process_delta_time()
		t += d
		var sp := sub.global_position.distance_to(prev) / maxf(d, 0.001)
		prev = sub.global_position
		moving = moving + d if (sp > 0.8 and sp < 9.0 and sub.seat_vehicle == null) else 0.0


## Foot slide: the lowest bone is the planted foot; on a good walk it does not move over the ground.
func _motion_measure(nm: String, sub: Node3D, hb: HumanBody, cam: Camera3D, remote: bool, secs: float = 2.4) -> void:
	var sk := hb.skel
	if sk == null:
		return
	var feet: Array[int] = []
	for i in sk.get_bone_count():
		var bn := sk.get_bone_name(i).to_lower()
		if sk.get_bone_children(i).is_empty() or bn.contains("foot") or bn.contains("toe") or bn.contains("hoof") or bn.contains("paw"):
			feet.append(i)
	var used := {}
	var last_i := -1
	var last_p := Vector3.ZERO
	var slide := 0.0
	var st := 0.0
	var travelled := 0.0
	var t := 0.0
	var crab := 0.0
	var speeds: Array[float] = []
	var prev := sub.global_position
	var prev_dt := 0.0
	while t < secs:
		_motion_aim(sub, hb, cam)
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		var step := Vector2(sub.global_position.x - prev.x, sub.global_position.z - prev.z)
		prev = sub.global_position
		travelled += step.length()
		# (the step just read was made in the frame before this one, with that frame's delta)
		speeds.append(step.length() / maxf(prev_dt if prev_dt > 0.0 else dt, 0.0001))
		prev_dt = dt
		if step.length() > 0.0005:
			var f := -sub.global_transform.basis.z
			if hb.get_parent() is Wildlife.Critter:
				f = sub.global_transform.basis.z
			crab += absf(Vector2(f.x, f.z).angle_to(step)) * dt
		var low := -1
		var low_y := INF
		var low_p := Vector3.ZERO
		for i in feet:
			var wp := sk.global_transform * sk.get_bone_global_pose(i).origin
			if wp.y < low_y:
				low_y = wp.y
				low = i
				low_p = wp
		used[sk.get_bone_name(low)] = true
		if low == last_i:
			slide += Vector2(low_p.x - last_p.x, low_p.z - last_p.z).length()
			st += dt
		last_i = low
		last_p = low_p
	var ground := travelled / t
	var sl := slide / maxf(st, 0.001)
	var mean := 0.0
	for v in speeds:
		mean += v / speeds.size()
	# jitter = how far each frame's speed is from the average of the frames around it (a steady
	# walk gives 0 %, also while speeding up or slowing down)
	var sd := 0.0
	var stalls := 0
	for i in speeds.size():
		var lo := maxi(0, i - 6)
		var hi := mini(speeds.size() - 1, i + 6)
		var around := 0.0
		for j in range(lo, hi + 1):
			around += speeds[j] / float(hi - lo + 1)
		sd += (speeds[i] - around) * (speeds[i] - around) / speeds.size()
		if mean > 0.5 and speeds[i] < mean * 0.25:
			stalls += 1
	var line := "[motion] %-24s ground=%.2f m/s  foot slide=%.2f m/s (%.0f%%)  crab=%.0f deg" % [nm, ground, sl, sl / maxf(ground, 0.01) * 100.0, rad_to_deg(crab / t)]
	var jump := 0.0
	for i in range(1, speeds.size()):
		jump = maxf(jump, absf(speeds[i] - speeds[i - 1]))
	line += "  speed jitter=%.0f%%  stalled frames=%d/%d  biggest speed jump in one frame=%.2f m/s" % [sqrt(sd) / maxf(mean, 0.01) * 100.0, stalls, speeds.size(), jump]
	print(line, "  feet=", ",".join(PackedStringArray(used.keys())))


## Another player's movement as it arrives over the network, the same packets and the same frames
## judged two ways: "old" = every position stamped with the moment it arrived (packets are only
## read once a frame, so those moments are bunched), "new" = the steady stamps Net.SteadyClock
## gives them. "as drawn" is what the game really showed. Only frames of steady running count.
func _motion_net_ab(nm: String, rp: Player, cam: Camera3D, secs: float) -> void:
	var raw: Array = []
	var smo: Array = []
	var seen: Array = rp._snaps[-1] if not rp._snaps.is_empty() else []
	var p_raw: Array[Vector3] = []
	var p_smo: Array[Vector3] = []
	var p_act: Array[Vector3] = []
	var times: Array[float] = []
	var ok: Array[bool] = []
	var t0 := Time.get_ticks_usec() / 1000000.0
	var now := t0
	var c_raw := rp.global_position
	var c_smo := rp.global_position
	var frame_t := 0.0
	var times_act: Array[float] = []
	var dbg_rt: Array[float] = []
	var dbg_wall: Array[float] = []
	while now - t0 < secs:
		_motion_aim(rp, rp.rig.human, cam)
		await get_tree().process_frame
		now = Time.get_ticks_usec() / 1000000.0
		var snaps: Array = rp._snaps
		var from := snaps.size()
		for i in range(snaps.size() - 1, -1, -1):
			if is_same(snaps[i], seen):
				from = i + 1
				break
			from = i
		for i in range(from, snaps.size()):
			raw.append([rp._rx_clock.heard, snaps[i][1]])
			smo.append([snaps[i][0], snaps[i][1]])
		if not snaps.is_empty():
			seen = snaps[-1]
		c_raw = _motion_interp(raw, now - Player.INTERP_DELAY, c_raw)
		c_smo = _motion_interp(smo, now - Player.INTERP_DELAY, c_smo)
		p_raw.append(c_raw)
		p_smo.append(c_smo)
		p_act.append(rp.global_position)
		# speed is judged by the frame clock: the camera and everything else on screen moves by it.
		# (this signal comes before the frame's _process calls, so the position just read was made
		# one frame ago, with the delta of that frame)
		times_act.append(frame_t)
		dbg_rt.append(rp._render_t)
		dbg_wall.append(now)
		frame_t += get_process_delta_time()
		times.append(frame_t)
		ok.append(rp.seat_vehicle == null and rp.state != "ragdoll" and now - t0 > 0.6)
	var s_raw := _motion_speeds(p_raw, times)
	var s_smo := _motion_speeds(p_smo, times)
	var s_act := _motion_speeds(p_act, times_act)
	var n := 0
	var sum := 0.0
	var e_raw := 0.0
	var e_smo := 0.0
	var e_act := 0.0
	var w_raw := 0.0
	var w_smo := 0.0
	for i in range(6, s_act.size() - 6):
		var a_act := 0.0
		var a_raw := 0.0
		var a_smo := 0.0
		var good := true
		for j in range(i - 6, i + 7):
			a_act += s_act[j] / 13.0
			a_raw += s_raw[j] / 13.0
			a_smo += s_smo[j] / 13.0
			good = good and ok[j] and s_act[j] > 0.8
		if not good or a_act < 1.5:
			continue
		n += 1
		sum += a_act
		e_act += pow(s_act[i] - a_act, 2.0)
		e_raw += pow(s_raw[i] - a_raw, 2.0)
		e_smo += pow(s_smo[i] - a_smo, 2.0)
		w_raw = maxf(w_raw, absf(s_raw[i] - a_raw) / a_raw)
		w_smo = maxf(w_smo, absf(s_smo[i] - a_smo) / a_smo)
	# debug: how evenly does the replay clock advance, against the frame clock and the wall clock
	var d1 := 0.0
	var d2 := 0.0
	var d3 := 0.0
	var dn := 0
	var jumps := 0
	for i in range(2, dbg_rt.size()):
		var drt := dbg_rt[i] - dbg_rt[i - 1]
		var dfr := times_act[i] - times_act[i - 1]
		var dwl := dbg_wall[i - 1] - dbg_wall[i - 2]
		if absf(drt - dfr) > 0.05:
			jumps += 1
			continue
		if dfr > 0.0005 and dwl > 0.0005:
			d1 += pow(drt / dfr - 1.0, 2.0)
			d2 += pow(drt / dwl - 1.0, 2.0)
			d3 += pow(dfr / dwl - 1.0, 2.0)
			dn += 1
	if dn > 0:
		print("[motion] netdbg %-17s replay clock vs frame clock=%.1f%%  vs wall clock=%.1f%%  frame clock vs wall clock=%.1f%%  clock jumps=%d  frames=%d" % [nm, sqrt(d1 / dn) * 100.0, sqrt(d2 / dn) * 100.0, sqrt(d3 / dn) * 100.0, jumps, dn])
	if n < 30:
		print("[motion] net %-20s not enough steady running to judge (%d frames)" % [nm, n])
		return
	var mean := sum / n
	print("[motion] net %-20s steady frames=%d of %d (%.0f fps)  speed=%.2f m/s  jitter old=%.1f%% (worst frame %.0f%%)  steady stamps only=%.1f%% (worst %.0f%%)  as drawn now=%.1f%%" % [
		nm, n, s_act.size(), s_act.size() / maxf(now - t0, 0.01), mean,
		sqrt(e_raw / n) / mean * 100.0, w_raw * 100.0, sqrt(e_smo / n) / mean * 100.0, w_smo * 100.0, sqrt(e_act / n) / mean * 100.0])


## The same "between two snapshots" rule as Player._remote_update, on a private copy of the buffer.
func _motion_interp(buf: Array, render_t: float, cur: Vector3) -> Vector3:
	while buf.size() > 2 and buf[1][0] <= render_t:
		buf.pop_front()
	if buf.is_empty():
		return cur
	var a: Array = buf[0]
	if buf.size() < 2:
		return cur.lerp(a[1], 0.3)
	var b: Array = buf[1]
	var span: float = maxf(b[0] - a[0], 0.001)
	return (a[1] as Vector3).lerp(b[1], clampf((render_t - a[0]) / span, 0.0, 1.2))


func _motion_speeds(pts: Array[Vector3], times: Array[float]) -> Array[float]:
	var out: Array[float] = [0.0]
	for i in range(1, pts.size()):
		var d := Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
		out.append(d / maxf(times[i] - times[i - 1], 0.001))
	return out


func _motion_strip(nm: String, sub: Node3D, hb: HumanBody, cam: Camera3D, dt: float = 0.125) -> void:
	var fw := 280
	var fh := 620
	var strip := Image.create(fw * 8, fh, false, Image.FORMAT_RGBA8)
	var top := 0.6 if nm.ends_with("turn") else 0.0
	for k in 8:
		var t := 0.0
		while t < dt:
			_motion_aim(sub, hb, cam, top)
			await get_tree().process_frame
			t += get_process_delta_time()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		var c := cam.unproject_position(sub.global_position + Vector3(0, hb.height * 0.5, 0))
		var x := clampi(int(c.x) - fw / 2, 0, img.get_width() - fw)
		var y := clampi(int(c.y) - fh / 2, 0, img.get_height() - fh)
		strip.blit_rect(img, Rect2i(x, y, fw, fh), Vector2i(k * fw, 0))
	strip.save_png("res://shots/%s_%s.png" % [Settings.cl_shot, nm])
	print("[shot] saved ", nm)


## The same body seen from 8 distances (far to near) with the zoom following, so it stays the same
## size in the picture: shows when it appears and whether it is ever frozen in a wrong pose.
func _motion_approach(nm: String, sub: Node3D, hb: HumanBody, cam: Camera3D, toward: Vector3) -> void:
	var fw := 280
	var fh := 620
	var strip := Image.create(fw * 8, fh, false, Image.FORMAT_RGBA8)
	toward.y = 0.0
	toward = toward.normalized() if toward.length() > 0.01 else Vector3.BACK
	var dists := [125.0, 100.0, 84.0, 74.0, 55.0, 34.0, 26.0, 9.0]
	var seen: Array = []
	for k in 8:
		var d: float = dists[k]
		var t := 0.0
		while t < 0.9:
			var mid := sub.global_position + Vector3(0, hb.height * 0.5, 0)
			cam.global_position = mid + toward * d * 0.94 + Vector3(0, 1.0 + d * 0.34, 0)
			cam.look_at(mid, Vector3.UP)
			cam.fov = clampf(rad_to_deg(2.0 * atan(2.0 / d)), 1.0, 40.0)
			await get_tree().process_frame
			t += get_process_delta_time()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		strip.blit_rect(img, Rect2i((img.get_width() - fw) / 2, (img.get_height() - fh) / 2, fw, fh), Vector2i(k * fw, 0))
		var a := hb.anim
		seen.append("%dm:%s" % [int(d), "none" if a == null else ("full" if a.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE and hb.can_process() else ("stepped" if hb.can_process() else "frozen"))])
	cam.fov = 28
	strip.save_png("res://shots/%s_%s.png" % [Settings.cl_shot, nm])
	print("[motion] %-24s %s" % [nm, " ".join(PackedStringArray(seen))])


func _shot_list(_p: Player, shots: Array) -> void:
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 900
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	for s in shots:
		Game.minutes = float(s[3]) * 60.0
		cam.global_position = s[1]
		cam.look_at(s[2], Vector3.UP)
		await get_tree().create_timer(1.3).timeout
		_save_shot(s[0])
	get_tree().quit()


## World art tour: ~20 key places at day, dusk and night (--shot tour). Filters:
## --shot tour_ranch (only places starting with "ranch"), add "-day" / "-dusk" / "-night" for one time.
func _shot_tour(p: Player) -> void:
	var places: Array = [
		["ranch_spawn", Vector3.ZERO, Vector3.ZERO],
		["ranch_gate", Vector3(-152, 3.2, 7), Vector3(-185, 2.0, -2)],
		["ranch_yard", Vector3(-185, 3.0, 4), Vector3(-232, 2.0, -18)],
		["ranch_house", Vector3(-224, 4.0, -16), Vector3(-246, 3.0, -32)],
		["ranch_barn", Vector3(-224, 4.0, 12), Vector3(-250, 4.0, 30)],
		["ranch_fields", Vector3(-198, 7.0, -24), Vector3(-218, 0.0, -44)],
		["ranch_pens", Vector3(-205, 6.0, 50), Vector3(-222, 0.0, 28)],
		["main_street", Vector3(110, 2.4, 2), Vector3(200, 2.0, 0)],
		["main_shops", Vector3(128, 3.0, 5), Vector3(150, 3.0, -20)],
		["plaza_tree", Vector3(160, 3.0, 22), Vector3(176, 4.0, 50)],
		["plaza_market", Vector3(192, 4.0, 30), Vector3(170, 2.0, 52)],
		["gas_station", Vector3(54, 4.0, -2), Vector3(40, 2.0, -24)],
		["dealership", Vector3(220, 4.0, 6), Vector3(232, 2.0, 36)],
		["east_avenue", Vector3(282, 4.0, -120), Vector3(300, 3.0, -60)],
		["suburb_pinewood", Vector3(-70, 8.0, -205), Vector3(40, 2.0, -210)],
		["suburb_riverside", Vector3(140, 8.0, 215), Vector3(20, 2.0, 220)],
		["frosty_pond", Vector3(4, 8.0, 32), Vector3(30, 0.0, 62)],
		["sled_hill", Vector3(-190, 12.0, 215), Vector3(-268, 20.0, 268)],
		["north_pole", Vector3(-135, 7.0, -258), Vector3(-150, 3.0, -296)],
		["campground", Vector3(185, 6.0, -270), Vector3(205, 1.0, -298)],
		["fair", Vector3.ZERO, Vector3.ZERO],
		["aerial", Vector3(0, 40, 140), Vector3(80, 0, -50)],
	]
	for poi in MapDense.pois:
		if String(poi[0]) == "Frosty Fun Fair":
			var fp: Vector2 = poi[1]
			places[20] = ["fair", Vector3(fp.x - 30, MapBuilder.height(fp.x - 30, fp.y + 22) + 6.0, fp.y + 22), Vector3(fp.x, MapBuilder.height(fp.x, fp.y) + 5.0, fp.y)]
	places.append_array(Poi.tour_places())
	var filt := Settings.cl_shot.substr(4).trim_prefix("_").get_slice("-", 0)
	# dev helper: BHR_CAMS="name:x,y,z:lx,ly,lz;..." photographs custom cameras instead of the list
	# ("name:@group:dx,dy,dz" looks at the first node of a group from an offset).
	var custom := OS.get_environment("BHR_CAMS")
	if custom != "":
		places = []
		for part in custom.split(";", false):
			var f := part.split(":")
			if f.size() == 3:
				places.append([f[0], f[1], f[2]])
	var times: Array = [["day", 11.5], ["dusk", 17.9], ["night", 21.5]]
	if Settings.cl_shot.contains("-"):
		var only := Settings.cl_shot.get_slice("-", 1)
		times = times.filter(func(t: Array) -> bool: return t[0] == only)
	# dev helper: BHR_TIMES="dawn=8.2;late=22" replaces the three times of day
	var ctimes := OS.get_environment("BHR_TIMES")
	if ctimes != "":
		times = []
		for part in ctimes.split(";", false):
			times.append([part.get_slice("=", 0), part.get_slice("=", 1).to_float()])
	var cam := Camera3D.new()
	cam.fov = 62
	cam.far = 900
	world.add_child(cam)
	_attach_fx(cam)
	for t in times:
		Game.minutes = float(t[1]) * 60.0
		await get_tree().create_timer(0.6).timeout
		for pl in places:
			var pname: String = pl[0]
			if filt != "" and not pname.begins_with(filt):
				continue
			if pl[1] is String:
				var s1 := String(pl[1])
				if s1.begins_with("@"):
					var tn := get_tree().get_first_node_in_group(s1.substr(1)) as Node3D
					if tn == null:
						continue
					cam.global_position = tn.global_position + _cam_v3(pl[2])
					cam.look_at(tn.global_position + Vector3(0, 1, 0), Vector3.UP)
				else:
					cam.global_position = _cam_v3(s1)
					cam.look_at(_cam_v3(pl[2]), Vector3.UP)
				cam.current = true
			elif pl[1] == Vector3.ZERO:
				if pname != "ranch_spawn":
					continue
				# exactly what a new player sees: their own camera at the spawn point
				p.camera.current = true
			else:
				cam.global_position = pl[1]
				cam.look_at(pl[2], Vector3.UP)
				cam.current = true
			await get_tree().create_timer(1.1).timeout
			await RenderingServer.frame_post_draw
			_save_shot("%s_%s" % [pname, t[0]])
	print("[shot] tour done")
	get_tree().quit()


func _cam_v3(s: String) -> Vector3:
	var f := s.split_floats(",")
	return Vector3(f[0], f[1], f[2]) if f.size() >= 3 else Vector3.ZERO


func _shot_group(p: Player) -> void:
	# wait for friends (bots) to join, then frame the busiest cluster of players
	var t := 0.0
	while get_tree().get_nodes_in_group("players").size() < 4 and t < 30.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 900
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	Game.minutes = 11.0 * 60.0
	for i in 6:
		await get_tree().create_timer(2.5).timeout
		var pls := get_tree().get_nodes_in_group("players")
		var best: Node3D = null
		var best_n := -1
		for a in pls:
			var n := 0
			for b in pls:
				if (a as Node3D).global_position.distance_to((b as Node3D).global_position) < 10.0:
					n += 1
			if n > best_n:
				best_n = n
				best = a
		if best == null:
			continue
		var c := (best as Node3D).global_position
		cam.global_position = c + Vector3(6.0, 3.2, 6.0)
		cam.look_at(c + Vector3(0, 0.9, 0))
		await get_tree().create_timer(0.2).timeout
		_save_shot("%d_n%d" % [i, best_n])
	get_tree().quit()


func _shot_xmas(p: Player) -> void:
	Game.wallet = 10000000
	var spots := [["light_pole", -200.0, -14.0], ["light_pole", -205.0, -14.0], ["lantern", -210.0, -14.0], ["xmas_tree_deco", -196.0, -20.0], ["snowman", -200.0, -20.0], ["reindeer", -204.0, -21.0], ["presents", -197.0, -17.0], ["candy_cane", -208.0, -18.0], ["lantern", -214.0, -14.0], ["light_pole", -219.0, -14.0]]
	for b in spots:
		Game._handle(1, "build", [b[0], b[1], b[2], 0.0])
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 900
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	Game.minutes = 17.4 * 60.0
	cam.global_position = Vector3(-192, 4.5, -4)
	cam.look_at(Vector3(-206, 1.5, -18))
	await get_tree().create_timer(1.5).timeout
	_save_shot("decorated_dusk")
	Game.minutes = 21.0 * 60.0
	await get_tree().create_timer(1.5).timeout
	_save_shot("decorated_night")
	var sp := MapBuilder.loop_point(Sprint.START_T)
	Game.minutes = 11.0 * 60.0
	cam.global_position = Vector3(sp.x - 18, 5, sp.y + 14)
	cam.look_at(Vector3(sp.x, 3, sp.y))
	await get_tree().create_timer(1.5).timeout
	_save_shot("sprint_start")
	for item in Defs.FEAST_NEEDS:
		Game.inventory[item] = 10
	Game._handle(1, "mission", ["feast", "deliver"])
	Game.minutes = 21.5 * 60.0
	cam.global_position = MapBuilder.PLAZA + Vector3(-26, 6, -24)
	cam.look_at(MapBuilder.PLAZA + Vector3(0, 12, 8))
	await get_tree().create_timer(3.0).timeout
	_save_shot("festival")
	await get_tree().create_timer(1.0).timeout
	var parts: Array = []
	for c in world.get_children():
		if c is CPUParticles3D:
			parts.append(c)
	print("[shot] particles=%d" % parts.size())
	if parts.size() > 0:
		var fp: Vector3 = (parts[-1] as Node3D).global_position
		print("[shot] fw at ", fp, " emitting=", (parts[-1] as CPUParticles3D).emitting)
		cam.global_position = fp + Vector3(0, -2, 25)
		cam.look_at(fp)
		await get_tree().create_timer(0.3).timeout
	_save_shot("festival2")
	var diner: Array = MapBuilder.SHOP_SPOTS.diner
	Game.minutes = 12.0 * 60.0
	cam.global_position = Vector3(diner[0] - 3.0, 2.2, diner[1] + 6.0)
	cam.look_at(Vector3(diner[0] - 3.0, 1.2, diner[1] + 1.5))
	await get_tree().create_timer(1.2).timeout
	_save_shot("chef")
	get_tree().quit()


## Walk into every store, photograph it; take something, pay; buy a backpack and use it.
## Store tour (--shot stores): every walk-in store from the door, from behind the counter, at the
## till, at the order board, both side walls, a shelf close-up and the middle display, by day and
## by night; then packages carried and in a pickup bed; then the take / put back / pay / shoplift
## loop with every prompt text printed to the log.
## Filters: --shot stores_general (one store), stores_carry, stores_flow; add "-day" / "-night".
func _shot_stores(p: Player) -> void:
	var mode := Settings.cl_shot
	var cam := Camera3D.new()
	cam.fov = 62
	world.add_child(cam)
	_attach_fx(cam)
	var si := world.get_node_or_null("StoreInteriors") as StoreInteriors
	var views := [
		["door", Vector3(-1.5, 2.6, 5.4), Vector3(0.5, 1.0, -2.0), 62.0],
		["counter", Vector3(-3.6, 2.4, -5.3), Vector3(1.5, 0.9, 2.5), 72.0],
		["till", Vector3(-1.3, 1.65, -1.6), Vector3(-1.0, 1.35, -4.6), 52.0],
		["board", Vector3(3.7, 1.9, -2.4), Vector3(3.7, 2.2, -6.0), 52.0],
		["left", Vector3(1.6, 2.0, 0.3), Vector3(-7.0, 1.3, 0.3), 72.0],
		["right", Vector3(-1.6, 2.0, 0.3), Vector3(7.0, 1.3, 0.3), 72.0],
		["shelf", Vector3(-4.7, 1.25, -1.4), Vector3(-7.0, 1.0, -1.4), 55.0],
		["centre", Vector3(1.7, 1.8, 4.3), Vector3(1.7, 0.6, 1.2), 52.0],
	]
	var only_shop := ""
	for shop in StoreInteriors.WALK_IN:
		if mode.contains("_" + shop):
			only_shop = shop
	var rooms := not (mode.contains("_carry") or mode.contains("_flow"))
	if mode.contains("_lots"):   # top-down pictures of the building lots: north is up, east is right
		Game.minutes = 12.0 * 60.0
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.far = 600.0
		cam.current = true
		for sid: String in StoreInteriors.LOTS:   # planned footprints, drawn as flat magenta slabs with a white door edge
			var lot: Array = StoreInteriors.LOTS[sid]
			var lx := float(lot[0])
			var lz := float(lot[1])
			var lw := float(lot[3]) if absf(float(lot[2])) < 2.0 else float(lot[4])
			var ld := float(lot[4]) if absf(float(lot[2])) < 2.0 else float(lot[3])
			if mode.contains("_lotsmark"):
				Props.box(Vector3(lw, 0.3, ld), Color("#ff2bd6"), Vector3(lx, MapBuilder.height(lx, lz) + 12.0, lz), world, 0.0)
		for v in [["oldtown", Vector3(176, 0, 28), 96.0], ["east_north", Vector3(295, 0, -85), 80.0], ["east_south", Vector3(295, 0, 85), 80.0], ["oldtown_west", Vector3(110, 0, 30), 80.0]]:
			var at: Vector3 = v[1]
			p.global_position = at + Vector3(0, MapBuilder.height(at.x, at.z) + 1.0, 0)
			cam.size = float(v[2])
			cam.global_position = at + Vector3(0, 200, 0)
			cam.rotation = Vector3(-PI * 0.5, 0, 0)
			await get_tree().create_timer(1.5).timeout
			_save_shot("lots_%s" % v[0])
		get_tree().quit()
		return
	if mode.contains("_motion"):
		await _shot_store_motion(p, cam, si)
		get_tree().quit()
		return
	var details := {   # extra close-ups (day only)
		"general": [["cat", Vector3(1.1, 1.55, -2.2), Vector3(0.36, 1.15, -3.8), 34.0], ["window", Vector3(-3.2, 1.8, 2.6), Vector3(-4.4, 2.0, 6.0), 50.0]],
		"diner": [["foodcase", Vector3(-4.2, 1.6, -1.0), Vector3(-7.0, 1.0, -1.6), 55.0]],
		"livestock": [["aframe", Vector3(-1.5, 1.3, 5.0), Vector3(-3.05, 0.6, 3.0), 45.0]],
		"market": [["fridge", Vector3(-4.7, 1.25, -1.4), Vector3(-7.0, 1.0, -1.4), 55.0], ["endcap", Vector3(-2.3, 1.6, -1.7), Vector3(-3.1, 1.3, 0.47), 50.0], ["promo", Vector3(-2.4, 1.6, 5.5), Vector3(-3.1, 1.3, 3.5), 50.0]],
		"clothes": [["fitting", Vector3(3.4, 1.7, -1.6), Vector3(6.2, 1.5, -4.8), 55.0], ["mannequins", Vector3(3.7, 1.45, -1.1), Vector3(5.8, 1.0, -1.1), 68.0]],
	}
	details["coffee"] = [["fire", Vector3(0.6, 1.8, 3.0), Vector3(6.0, 0.9, 0.0), 62.0], ["sofa", Vector3(5.9, 1.5, 2.6), Vector3(3.0, 0.8, 0.2), 60.0],
		["case", Vector3(-3.4, 1.7, 0.6), Vector3(-7.0, 1.5, -0.8), 66.0], ["tables", Vector3(0.6, 2.0, 5.3), Vector3(-3.6, 0.6, 2.6), 62.0]]
	if mode.contains("_detail"):   # only the close-ups, all on one page
		Game.minutes = 11.0 * 60.0
		var dimgs: Array = []
		for shop: String in details:
			StoreInteriors.enter(p, shop)
			var dc := StoreInteriors.room_center(shop)
			p.global_position = dc + Vector3(5.5, 0.2, 4.6)
			cam.current = true
			await get_tree().create_timer(0.5).timeout
			if si:
				si._update_visibility()
				si._update_sky()
			for v in details[shop]:
				cam.fov = float(v[3])
				cam.global_position = dc + (v[1] as Vector3)
				cam.look_at(dc + (v[2] as Vector3), Vector3.UP)
				await get_tree().create_timer(0.3).timeout
				_save_shot("%s_day_%s" % [shop, v[0]])
				dimgs.append(get_viewport().get_texture().get_image())
		_store_sheet("detail", dimgs)
		get_tree().quit()
		return
	if rooms:
		for tod in ["day", "night"]:
			if (mode.contains("-day") and tod != "day") or (mode.contains("-night") and tod != "night"):
				continue
			Game.minutes = (11.0 if tod == "day" else 22.5) * 60.0
			for shop in StoreInteriors.WALK_IN:
				if only_shop != "" and shop != only_shop:
					continue
				p.state = "walk"
				StoreInteriors.enter(p, shop)
				var c := StoreInteriors.room_center(shop)
				p.global_position = c + Vector3(-0.2, 0.2, 3.6)   # the shopper, in view from the counter
				if si:
					si.sit_first(p, shop)   # shops with seats: show somebody sitting
				cam.current = true
				cam.global_position = c + Vector3(-1.5, 2.6, 5.4)
				await get_tree().create_timer(0.5).timeout
				if si:
					si._update_visibility()
					si._update_sky()
				var imgs: Array = []
				for v in views + ((details.get(shop, []) as Array) if tod == "day" else []):
					if tod == "night" and not (String(v[0]) in ["door", "counter", "left", "right"]):
						continue
					cam.fov = float(v[3])
					cam.global_position = c + (v[1] as Vector3)
					cam.look_at(c + (v[2] as Vector3), Vector3.UP)
					await get_tree().create_timer(0.3).timeout
					_save_shot("%s_%s_%s" % [shop, tod, v[0]])
					imgs.append(get_viewport().get_texture().get_image())
				_store_sheet("%s_%s" % [shop, tod], imgs)
	if only_shop != "" and StoreInteriors.SPOTS.has(only_shop):   # the new place's front in town, day and night
		var sp: Array = StoreInteriors.SPOTS[only_shop]
		var face := float(sp[2])
		p.state = "walk"
		p.global_position = StoreInteriors.outside(only_shop) + Vector3(-1.2, 0, face * 1.5)
		for tod in ["day", "night"]:
			Game.minutes = (11.0 if tod == "day" else 22.5) * 60.0
			cam.current = true
			cam.fov = 58.0
			cam.global_position = Vector3(float(sp[0]) + 6.5, 3.0, float(sp[1]) + face * 11.5)
			cam.look_at(Vector3(float(sp[0]) + 0.5, 2.8, float(sp[1]) - face * 2.0), Vector3.UP)
			await get_tree().create_timer(1.2).timeout
			if si:
				si._update_visibility()
			_save_shot("%s_front_%s" % [only_shop, tod])
	if only_shop != "":
		get_tree().quit()
		return
	Game.minutes = 11.0 * 60.0
	if not mode.contains("_flow"):
		await _shot_store_carry(p, cam)
	if not mode.contains("_carry"):
		await _shot_store_flow(p, cam, si)
	get_tree().quit()


## The living bits, frame by frame (--shot stores_motion): the shopkeeper saying hello, turning to
## follow the shopper, ringing up a sale, and the shop cat being petted.
func _shot_store_motion(p: Player, cam: Camera3D, si: StoreInteriors) -> void:
	Game.minutes = 11.0 * 60.0
	var shop := "general"
	StoreInteriors.enter(p, shop)
	var c := StoreInteriors.room_center(shop)
	p.global_position = c + Vector3(-1.9, 0.2, -1.2)
	cam.current = true
	cam.fov = 42
	cam.global_position = c + Vector3(-1.5, 1.75, -2.1)
	cam.look_at(c + Vector3(-0.9, 1.6, -4.54), Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	if si:
		si._update_visibility()
	var imgs: Array = []
	for i in 8:   # hello: wave + a line of speech
		await get_tree().create_timer(0.3).timeout
		imgs.append(get_viewport().get_texture().get_image())
	_store_sheet("motion_hello", imgs)
	imgs = []
	cam.fov = 46
	cam.global_position = c + Vector3(0.9, 2.75, -1.4)
	cam.look_at(c + Vector3(-0.9, 1.55, -4.4), Vector3.UP)
	for i in 8:   # the shopper walks past the counter: the shopkeeper follows them
		p.global_position = c + Vector3(-3.8 + i * 0.85, 0.2, -2.3)
		await get_tree().create_timer(0.3).timeout
		imgs.append(get_viewport().get_texture().get_image())
	_store_sheet("motion_turn", imgs)
	imgs = []
	p.global_position = c + Vector3(-1.5, 0.2, -2.2)
	await get_tree().create_timer(1.0).timeout
	if si:
		si._clerk_pay_fx(shop)
	for i in 8:
		await get_tree().create_timer(0.25).timeout
		imgs.append(get_viewport().get_texture().get_image())
	_store_sheet("motion_pay", imgs)
	imgs = []
	cam.fov = 34
	cam.global_position = c + Vector3(1.1, 1.55, -2.2)
	cam.look_at(c + Vector3(0.36, 1.15, -3.8), Vector3.UP)
	await get_tree().create_timer(0.4).timeout
	imgs.append(get_viewport().get_texture().get_image())
	if si:
		si._pet_cat()
	for i in 3:
		await get_tree().create_timer(0.4).timeout
		imgs.append(get_viewport().get_texture().get_image())
	_store_sheet("motion_cat", imgs)


## Up to four screenshots on one page (half size each), so a whole store can be checked at a glance.
func _store_sheet(n: String, imgs: Array) -> void:
	var page := 0
	var i := 0
	while i < imgs.size():
		var first := imgs[i] as Image
		var w := first.get_width()
		var h := first.get_height()
		var sheet := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for k in 4:
			if i + k >= imgs.size():
				break
			var im := (imgs[i + k] as Image).duplicate() as Image
			im.convert(Image.FORMAT_RGBA8)
			im.resize(w / 2, h / 2, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(im, Rect2i(0, 0, w / 2, h / 2), Vector2i((k % 2) * (w / 2), (k / 2) * (h / 2)))
		sheet.save_png("res://shots/%s_sheet_%s_%d.png" % [Settings.cl_shot, n, page])
		page += 1
		i += 4


## What every package looks like in your arms (inside the general store), stacked in a pickup bed
## and on the delivery pallet outside.
func _shot_store_carry(p: Player, cam: Camera3D) -> void:
	StoreInteriors.enter(p, "general")
	var c := StoreInteriors.room_center("general")
	p.global_position = c + Vector3(-0.6, 0.2, 2.6)
	p.rotation.y = 0.0
	p._facing = 0.0
	cam.current = true
	cam.fov = 38
	await get_tree().create_timer(0.5).timeout
	var imgs: Array = []
	for it in ["goods:seed_carrot:5", "goods:seed_xmas_tree:5", "goods:feed:3", "goods:kit_fence:1", "goods:kit_snowman:1", "food:sandwich:3", "food:soup:3", "food:gingerbread:3"]:
		Game._set_carry(Net.my_id(), it)
		await get_tree().create_timer(0.8).timeout
		var fwd := -p.global_transform.basis.z
		var right := p.global_transform.basis.x
		cam.global_position = p.global_position + fwd * 2.2 + right * 1.3 + Vector3(0, 1.3, 0)
		cam.look_at(p.global_position + Vector3(0, 0.9, 0), Vector3.UP)
		await get_tree().create_timer(0.2).timeout
		_save_shot("carry_" + it.replace(":", "_"))
		imgs.append(get_viewport().get_texture().get_image())
	_store_sheet("carry", imgs)
	Game._set_carry(Net.my_id(), "")
	# in a vehicle: load a mixed haul into the first two cargo vehicles and look into the beds
	p.global_position = StoreInteriors.outside("general")
	cam.fov = 45
	var n := 0
	for v in Game.vehicles:
		var vname := String(v.name)
		if Game._cargo_cap(vname) < 4 or n >= 2:
			continue
		var car: Node3D = world.get_vehicle(vname)
		if car == null:
			continue
		Game.goods[vname] = ["goods:seed_carrot:5", "goods:feed:3", "goods:kit_fence:1", "goods:seed_potato:5", "goods:kit_coop:1", "goods:feed:3"].slice(0, mini(6, Game._cargo_cap(vname)))
		Game._broadcast_goods(vname)
		await get_tree().create_timer(0.6).timeout
		var back := car.global_transform.basis.z
		cam.global_position = car.global_position + back * 4.2 + car.global_transform.basis.x * 2.2 + Vector3(0, 2.6, 0)
		cam.look_at(car.global_position + back * 0.8 + Vector3(0, 0.9, 0), Vector3.UP)
		await get_tree().create_timer(0.4).timeout
		_save_shot("cargo_%s" % String(v.type))
		n += 1
	# the delivery pallet behind the general store
	var pp := Defs.pallet_pos("general")
	pp.y = MapBuilder.height(pp.x, pp.z)
	cam.global_position = pp + Vector3(2.6, 1.8, 2.8)
	cam.look_at(pp + Vector3(0, 0.6, 0), Vector3.UP)
	await get_tree().create_timer(0.8).timeout
	_save_shot("pallet")


## The in-store loop on the host: take, put back, take, pay; take and walk out (seen / not seen);
## buy out a shelf (SOLD OUT tag). Prints every prompt so the texts can be proof-read in the log.
func _shot_store_flow(p: Player, cam: Camera3D, si: StoreInteriors) -> void:
	var me := Net.my_id()
	var fails := 0
	for shop in StoreInteriors.WALK_IN:
		StoreInteriors.enter(p, shop)
		await get_tree().create_timer(0.15).timeout
		for it in get_tree().get_nodes_in_group("interactable"):
			if it is Interactable and StoreInteriors.room_of((it as Node3D).global_position) == shop:
				print("[stores] prompt %s/%s: %s" % [shop, it.name, (it as Interactable).get_prompt(p)])
		if si:
			print("[stores] board %s: %s" % [shop, si._screen_text(shop).replace("\n", " | ")])
	StoreInteriors.enter(p, "general")
	await get_tree().create_timer(0.3).timeout
	var w0 := Game.wallet
	var s0 := Game.stock_left("general", "seed_carrot")
	Game._handle(me, "shelf_take", ["general", "seed_carrot"])
	var took := String(Game.carry.get(me, ""))
	print("[stores] took: carry=%s owed=%d stock %d -> %d" % [took, Game.unpaid_total(me, "general"), s0, Game.stock_left("general", "seed_carrot")])
	if not took.begins_with("goods:seed_carrot:") or Game.unpaid_total(me, "general") <= 0:
		fails += 1
	for it in get_tree().get_nodes_in_group("interactable"):
		if String(it.name).begins_with("Shelf_general_seed_carrot") or String(it.name) in ["Till_general", "Exit_general"]:
			print("[stores] holding-unpaid prompt %s: %s" % [it.name, (it as Interactable).get_prompt(p)])
	Game._rate.clear()
	Game._handle(me, "shelf_return", ["general", "seed_carrot"])
	print("[stores] put back: carry=%s owed=%d stock=%d" % [Game.carry.get(me, ""), Game.unpaid_total(me, "general"), Game.stock_left("general", "seed_carrot")])
	if Game.carry.has(me) or Game.unpaid_total(me, "general") != 0 or Game.stock_left("general", "seed_carrot") != s0:
		fails += 1
	Game._rate.clear()
	Game._handle(me, "shelf_take", ["general", "seed_carrot"])
	var owed := Game.unpaid_total(me, "general")
	Game._rate.clear()
	Game._handle(me, "pay", ["general"])
	print("[stores] paid: wallet %d -> %d (owed was %d) owed now=%d" % [w0, Game.wallet, owed, Game.unpaid_total(me, "general")])
	if Game.wallet != w0 - owed or Game.unpaid_total(me, "general") != 0:
		fails += 1
	cam.current = false
	await get_tree().create_timer(0.6).timeout
	_save_shot("holding")
	# paid goods must not be "put back" for free, and walking out with them is fine
	for it in get_tree().get_nodes_in_group("interactable"):
		if String(it.name).begins_with("Shelf_general_seed_carrot") or String(it.name) == "Exit_general":
			print("[stores] holding-paid prompt %s: %s" % [it.name, (it as Interactable).get_prompt(p)])
	Game._rate.clear()
	var r0 := Game._leave_store(me, "general", 0.99)
	print("[stores] leave after paying: %s stars=%d" % [r0, Game.wanted_stars(me)])
	if r0 != "paid" or Game.wanted_stars(me) != 0:
		fails += 1
	Game._set_carry(me, "")
	# shoplifting: not seen, then seen
	Game._rate.clear()
	Game._handle(me, "shelf_take", ["general", "seed_potato"])
	var r1 := Game._leave_store(me, "general", 0.0)
	print("[stores] walk out unseen: %s stars=%d owed=%d" % [r1, Game.wanted_stars(me), Game.unpaid_total(me)])
	if r1 != "clean" or Game.wanted_stars(me) != 0:
		fails += 1
	Game._set_carry(me, "")
	Game._rate.clear()
	Game._handle(me, "shelf_take", ["general", "seed_potato"])
	var r2 := Game._leave_store(me, "general", 0.999)
	print("[stores] walk out seen: %s stars=%d owed=%d" % [r2, Game.wanted_stars(me), Game.unpaid_total(me)])
	if r2 != "seen" or Game.wanted_stars(me) < 1:
		fails += 1
	Game._set_carry(me, "")
	Game.wanted.clear()
	# sell a shelf out: tag must say SOLD OUT and the products must be gone
	(Game.stock["general"] as Dictionary)["seed_carrot"] = 0
	(Game.stock["general"] as Dictionary)["seed_potato"] = 5
	Game.stock_changed.emit()
	var c := StoreInteriors.room_center("general")
	p.global_position = c + Vector3(0, 0.2, 3.0)
	cam.current = true
	cam.fov = 55
	cam.global_position = c + Vector3(-4.7, 1.25, -1.4)
	cam.look_at(c + Vector3(-7.0, 1.0, -1.4), Vector3.UP)
	await get_tree().create_timer(0.5).timeout
	_save_shot("soldout")
	for it in get_tree().get_nodes_in_group("interactable"):
		if String(it.name).begins_with("Shelf_general_seed_carrot"):
			print("[stores] sold-out prompt %s: %s" % [it.name, (it as Interactable).get_prompt(p)])
			break
	Game.restock()
	# backpack
	StoreInteriors.enter(p, "clothes")
	p.global_position = StoreInteriors.room_center("clothes") + Vector3(0, 0.2, 0)
	p.rotation.y = PI * 0.5
	p._facing = p.rotation.y
	await get_tree().create_timer(0.3).timeout
	Game._set_carry(me, "goods:seed_carrot:5")
	Game._rate.clear()
	Game._handle(me, "buy_backpack", [6])
	Game._rate.clear()
	Game._handle(me, "stash", [])
	print("[stores] backpack cap=%d items=%s carry=%s" % [Game.backpack_cap(me), str(Game.backpack_items(me)), Game.carry.get(me, "")])
	if Game.backpack_cap(me) != 6 or Game.backpack_items(me).size() != 1:
		fails += 1
	await get_tree().create_timer(0.5).timeout
	cam.fov = 62
	cam.global_position = p.global_position + p.global_transform.basis.z * 2.6 + Vector3(0.8, 1.6, 0)
	cam.look_at(p.global_position + Vector3(0, 1.1, 0), Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	_save_shot("backpack")
	print("[stores] FLOW DONE fails=%d" % fails)


## The skinned caricature humans: a line-up of every build (both frames), walking, then poses.
func _shot_humans(p: Player) -> void:
	ui.visible = false
	Game.minutes = 11.0 * 60.0
	p.visible = false
	var base := p.global_position + Vector3(0, 0, -7)
	var rigs: Array = []
	var looks := [["m", 0, "tee_overalls", "spiky", "cap"], ["m", 1, "tank_jeans", "short", "none"], ["m", 2, "sweater", "long", "beanie"], ["m", 3, "tee_overalls", "mohawk", "cowboy"],
		["f", 0, "sweater", "long", "none"], ["f", 1, "tee_overalls", "bun", "santa"], ["f", 2, "tank_jeans", "curly", "none"], ["f", 3, "sweater", "spiky", "elf"]]
	var chars := ["farmer", "king", "worker", "punk", "shiba", "horse", "cow", "fox"]
	for i in looks.size():
		var a := Settings.random_appearance()
		a.frame = looks[i][0]
		a.body = looks[i][1]
		a.top = looks[i][2]
		a.hair = looks[i][3]
		a.hat = looks[i][4]
		a.char = chars[i]
		a.facial = "beard_full" if i == 3 else "none"
		var r := CharacterRig.new()
		world.add_child(r)
		r.build(a)
		r.global_position = base + Vector3(-5.25 + i * 1.5, 0, 0)
		r.rotation.y = 0.0
		rigs.append(r)
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	_attach_fx(cam)
	cam.global_position = base + Vector3(0, 1.3, 9.5)
	cam.look_at(base + Vector3(0, 0.95, 0), Vector3.UP)
	var t := 0.0
	while t < 1.2:
		for r in rigs:
			(r as CharacterRig).animate(0.016, Vector3.ZERO, true, "walk")
		await get_tree().process_frame
		t += get_process_delta_time()
	_save_shot("lineup_idle")
	t = 0.0
	while t < 1.0:
		for r in rigs:
			(r as CharacterRig).animate(0.016, Vector3(0, 0, 1.4), true, "walk")
		await get_tree().process_frame
		t += get_process_delta_time()
	_save_shot("lineup_walk")
	# close-ups: faces, then poses
	cam.fov = 30
	for k in [0, 1, 2, 5]:
		var r: Node3D = rigs[k]
		cam.global_position = r.global_position + Vector3(0.6, 1.55, 2.6)
		cam.look_at(r.global_position + Vector3(0, 1.35, 0), Vector3.UP)
		await get_tree().process_frame
		_save_shot("face_%d" % k)
	cam.fov = 40
	cam.global_position = base + Vector3(0, 1.3, 9.5)
	cam.look_at(base + Vector3(0, 0.95, 0), Vector3.UP)
	var poses := ["wave", "cheer", "eat", "", "", "", "dance", "swing"]
	for i in rigs.size():
		var r: CharacterRig = rigs[i]
		if poses[i] != "":
			r.play_emote(poses[i])
		if i == 3:
			r.carry_mode = "front"
		elif i == 4:
			r.carry_mode = "shoulder"
		elif i == 5:
			r.carry_mode = "rod"
	t = 0.0
	while t < 0.7:
		for i in rigs.size():
			(rigs[i] as CharacterRig).animate(0.016, Vector3.ZERO, true, "carry" if i in [3, 4, 5] else "walk")
		await get_tree().process_frame
		t += get_process_delta_time()
	_save_shot("poses")
	(rigs[1] as CharacterRig).start_ragdoll(Vector3.ZERO, Vector3(0, 40, 60))
	await get_tree().create_timer(1.2).timeout
	_save_shot("ragdoll")
	get_tree().quit()


## Characters in every seat of every vehicle type: outside views + the first-person seat cam.
## "--shot seats" = people, "--shot seats_animals" = animals at the wheel.
## "--shot seats_<type>" = only that vehicle (e.g. seats_comet).
func _shot_seats(p: Player) -> void:
	ui.visible = false
	p.visible = false
	Game.minutes = 11.5 * 60.0
	var animals := Settings.cl_shot.begins_with("seats_animals")
	var only := ""
	if not animals and Settings.cl_shot.length() > 6:
		only = Settings.cl_shot.substr(6)
	var cam := Camera3D.new()
	cam.fov = 50
	cam.near = 0.05
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var spot := p.global_position + Vector3(0, 0, -12)
	var who := 0
	for type in Defs.VEHICLES:
		if only != "" and type != only:
			continue
		var car := Vehicle.new()
		world.vehicles_root.add_child(car)
		var gy := MapBuilder.height(spot.x, spot.z)
		car.setup("SeatTest_" + String(type), String(type), Color.WHITE, Transform3D(Basis(Vector3.UP, 0.4), Vector3(spot.x, gy + 0.6, spot.z)), 1.0)
		var seats: int = int(Defs.VEHICLES[type].get("seats", 2))
		var holders: Array = []
		var rigs: Array = []
		for i in seats:
			var a := Settings.random_appearance()
			if animals and i == 0:
				a.char = HumanBody.ANIMALS[who % HumanBody.ANIMALS.size()]
			else:
				a.char = HumanBody.PEOPLE[who % HumanBody.PEOPLE.size()]
			who += 1
			var h := Node3D.new()
			world.add_child(h)
			var r := CharacterRig.new()
			r.rotation.y = PI
			h.add_child(r)
			r.build(a)
			r.seat_type = String(type)
			holders.append(h)
			rigs.append(r)
		var t := 0.0
		while t < 1.6:
			await get_tree().physics_frame
			var d := get_physics_process_delta_time()
			t += d
			if t > 1.2:
				car.freeze = true
			for i in seats:
				(holders[i] as Node3D).global_transform = car.seat_transform(i)
				(rigs[i] as CharacterRig).animate(d, Vector3.ZERO, true, "drive" if i == 0 else "sit")
		var cx := car.global_transform
		var look := cx * Vector3(0, 0.9, 0)
		if Settings.cl_shot.ends_with("_prof") or OS.get_cmdline_user_args().has("--seat-profile"):
			_seat_profile(car)
		var views := [["side", cx * Vector3(-4.6, 1.5, 0.3)], ["front", cx * Vector3(-2.2, 1.9, -5.2)], ["rear", cx * Vector3(2.6, 2.4, 5.5)]]
		for v in views:
			cam.global_position = v[1]
			cam.look_at(look, Vector3.UP)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			_save_shot("%s_%s" % [type, v[0]])
		# cutaway: an orthographic camera whose near plane slices the car through the driver's seat
		var st: Transform3D = car.seat_transform(0)
		var sl := cx.affine_inverse() * st.origin
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 3.2
		cam.global_position = cx * Vector3(-6.0, 1.0, sl.z)
		cam.look_at(cx * Vector3(0.0, 1.0, sl.z), cx.basis.y)
		cam.near = 6.0 - absf(sl.x) - 0.2
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		_save_shot("%s_cut" % type)
		# x-ray: orthographic side view with and without the body (composited by tools later)
		cam.size = 3.6
		cam.near = 0.05
		cam.global_position = cx * Vector3(-12.0, 1.2, -0.4)
		cam.look_at(cx * Vector3(0.0, 1.2, -0.4), cx.basis.y)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		_save_shot("%s_xa" % type)
		car.model.visible = false
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		_save_shot("%s_xb" % type)
		car.model.visible = true
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		# first-person seat cam, like player.gd does it
		(rigs[0] as CharacterRig).set_first_person(true)
		cam.global_position = (rigs[0] as CharacterRig).eye_position()
		cam.global_basis = st.basis * Basis(Vector3.RIGHT, -0.12)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		_save_shot("%s_fp" % type)
		var hb: HumanBody = (rigs[0] as CharacterRig).human
		var hip_y := 0.0
		if hb and hb.bones.has("pelvis"):
			hip_y = (hb.skel.global_transform * hb.skel.get_bone_global_pose(hb.bones["pelvis"]).origin).y - (holders[0] as Node3D).global_position.y
		print("[seats] %s seats=%d seat0=%s roof=%.2f len=%.2f halfw=%.2f wheel_r=%.2f hip_above_seat=%.2f char_h=%.2f" % [type, seats, str(cx.affine_inverse() * st.origin), car.cargo_root.position.y - 0.05, car._length, car._half_w, car.wheel_radius, hip_y, hb.height if hb else 0.0])
		for h in holders:
			(h as Node).queue_free()
		car.queue_free()
		await get_tree().process_frame
	get_tree().quit()


## The character creator (run without --host): a person, a fox and a horse with hat + glasses,
## then the main-menu diorama.
func _shot_creator() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	await get_tree().create_timer(1.5).timeout
	_save_shot("menu")
	var every := Settings.cl_shot == "creator_all"   # all 23 characters, front and turned side-on
	var who: Array = ["hoodie", "punk", "fox", "horse", "cow", "adventurer"]
	if every:
		who = HumanBody.PEOPLE + HumanBody.ANIMALS
	for c in who:
		var a := Settings.appearance.duplicate()
		a.char = c
		a.hat = "cowboy"
		a.hat_color = "#2e6fb0"
		a.glasses = true
		Settings.appearance = a
		ui.open_creator(false)
		await get_tree().create_timer(1.0).timeout
		_save_shot(c)
		if every and ui.get("_creator_spin") != null:
			ui._creator_spin.yaw = PI * 0.5
			ui._creator_spin.hold = 3.0
			await get_tree().create_timer(0.35).timeout
			_save_shot(c + "_turned")
		ui._close_panel()
		await get_tree().process_frame
	get_tree().quit()


## Shot helper: turns the local player into another character (keeps a hat + glasses on).
func _shot_set_char(p: Player, id: String) -> void:
	var a := Settings.random_appearance()
	a.char = id
	a.hat = "cowboy"
	a.hat_color = "#c0392b"
	a.glasses = true
	p.set_appearance(a)


## Head close-ups, one character at a time: 3/4 front and pure profile with a hat + glasses.
## "heads" = every hat, "heads_<hat>" = one hat. Use a small window (--window 0,0,640,480).
func _shot_heads(p: Player) -> void:
	ui.visible = false
	p.visible = false
	Game.minutes = 11.5 * 60.0
	var cam := Camera3D.new()
	cam.fov = 22
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var base := p.global_position + Vector3(0, 0, -10)
	base.y = MapBuilder.height(base.x, base.z)
	var only := Settings.cl_shot.trim_prefix("heads").trim_prefix("_")
	var hats: Array = ["cowboy", "cap", "beanie", "santa", "elf", "antlers"]
	if only != "":
		hats = [only]
	for hat in hats:
		for id in HumanBody.PEOPLE + HumanBody.ANIMALS:
			var a := Settings.random_appearance()
			a.char = id
			a.hat = hat
			a.hat_color = "#c0392b"
			a.glasses = true
			var r := CharacterRig.new()
			world.add_child(r)
			r.build(a)
			r.global_position = base
			var t := 0.0
			while t < 0.3:
				r.animate(0.016, Vector3.ZERO, true, "walk")
				await get_tree().process_frame
				t += get_process_delta_time()
			var head := base + Vector3(0, 1.6, 0)
			var tall := 1.7
			if r.human:
				tall = r.human.height
				if r.human.attach.has("Head"):
					head = (r.human.attach["Head"] as Node3D).global_position
			var animal: bool = id in HumanBody.ANIMALS
			var d := 1.9 if not animal else 1.3 + tall * 0.9
			var aim := head + Vector3(0, 0.12 if not animal else 0.05, 0.0 if not animal else tall * 0.12)
			cam.global_position = aim + Vector3(sin(0.6) * d, d * 0.06, cos(0.6) * d)
			cam.look_at(aim, Vector3.UP)
			await RenderingServer.frame_post_draw
			_save_shot("%s_%s_a" % [hat, id])
			cam.global_position = aim + Vector3(d, 0, 0)
			cam.look_at(aim, Vector3.UP)
			await RenderingServer.frame_post_draw
			_save_shot("%s_%s_b" % [hat, id])
			r.queue_free()
			await get_tree().process_frame
	get_tree().quit()


## Every hat (and glasses) on every person and animal, framed on the heads, front and 3/4.
func _shot_hats(p: Player) -> void:
	ui.visible = false
	p.visible = false
	Game.minutes = 11.5 * 60.0
	var cam := Camera3D.new()
	cam.fov = 30
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var base := p.global_position + Vector3(0, 0, -10)
	base.y = MapBuilder.height(base.x, base.z)
	var hats: Array = ["cap", "cowboy", "beanie", "santa", "elf", "antlers", "none"]
	var groups: Array = [HumanBody.PEOPLE.slice(0, 6), HumanBody.PEOPLE.slice(6), HumanBody.ANIMALS.slice(0, 6), HumanBody.ANIMALS.slice(6)]
	for hat in hats:
		for gi in groups.size():
			var ids: Array = groups[gi]
			var rigs: Array = []
			var tall := 0.0
			for i in ids.size():
				var a := Settings.random_appearance()
				a.char = ids[i]
				a.hat = hat
				a.hat_color = "#c0392b"
				a.glasses = hat == "none" or i % 2 == 1
				var r := CharacterRig.new()
				world.add_child(r)
				r.build(a)
				r.global_position = base + Vector3((i - (ids.size() - 1) * 0.5) * (0.72 if gi < 2 else 2.0), 0, 0)
				r.rotation.y = 0.35
				rigs.append(r)
				tall = maxf(tall, r.human.height if r.human else 1.7)
			var t := 0.0
			while t < 0.5:
				for r in rigs:
					(r as CharacterRig).animate(0.016, Vector3.ZERO, true, "walk")
				await get_tree().process_frame
				t += get_process_delta_time()
			var look_y := 1.5 if gi < 2 else 1.0
			var dist := 4.6 if gi < 2 else 12.0
			cam.global_position = base + Vector3(0, look_y + 0.15, dist)
			cam.look_at(base + Vector3(0, look_y, 0), Vector3.UP)
			await RenderingServer.frame_post_draw
			_save_shot("%s_%d" % [hat, gi])
			for r in rigs:
				(r as Node).queue_free()
			await get_tree().process_frame
	get_tree().quit()


## Prints the body's height profile along the car at the driver's side (roof / floor per 25 cm).
func _seat_profile(car: Vehicle) -> void:
	var inv := car.global_transform.affine_inverse()
	var top := {}
	var low := {}
	for mi in Toon._all_meshes(car.model):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree() or String(m.name).begins_with("wheel"):
			continue
		var xf := inv * m.global_transform
		for si in m.mesh.get_surface_count():
			var verts: PackedVector3Array = m.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var w := xf * v
				if absf(w.x + 0.45) > 0.3:
					continue
				var k := int(floor(w.z / 0.25))
				top[k] = maxf(float(top.get(k, -9.0)), w.y)
				low[k] = minf(float(low.get(k, 9.0)), w.y)
	var ks := top.keys()
	ks.sort()
	var line := ""
	for k in ks:
		line += " z%.2f:%.2f/%.2f" % [k * 0.25, low[k], top[k]]
	print("[profile] %s%s" % [car.vtype, line])


## Truck heist + police chase, photographed: truck, robbery, police arriving, busted.
func _shot_heist(p: Player) -> void:
	Game.minutes = 11.0 * 60.0
	var heist: Heist = get_tree().get_first_node_in_group("heist")
	var tr: CargoTruck = heist.trucks[0]
	PoliceCar.debug = true
	var cam := Camera3D.new()
	cam.fov = 55
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var follow := func(target: Vector3, off: Vector3) -> void:
		cam.global_position = target + off
		cam.look_at(target + Vector3(0, 1.0, 0), Vector3.UP)
	await get_tree().create_timer(1.5).timeout
	var side := tr.global_transform.basis.x
	follow.call(tr.global_position, side * 7.0 + tr.global_transform.basis.z * 6.0 + Vector3(0, 3.5, 0))
	await get_tree().create_timer(0.3).timeout
	_save_shot("truck")
	# block the road on foot
	var fwd := -tr.global_transform.basis.z
	var front := tr.global_position + fwd * (tr.front + 3.5)
	p.global_position = Vector3(front.x, MapBuilder.height(front.x, front.z) + 0.3, front.z)
	await get_tree().create_timer(3.0).timeout
	print("[heist] truck speed after blocking: %.2f" % tr.speed_now)
	var rp := tr.rear_pos()
	p.global_position = Vector3(rp.x, MapBuilder.height(rp.x, rp.z) + 0.3, rp.z)
	var to := tr.global_position - p.global_position
	p.rotation.y = atan2(-to.x, -to.z)
	p._facing = p.rotation.y
	follow.call(rp, tr.global_transform.basis.z * 5.0 + side * 3.0 + Vector3(0, 2.2, 0))
	await get_tree().create_timer(0.5).timeout
	_save_shot("rear")
	Game._steal_heat[Net.my_id()] = 50.0   # make sure the driver sees us, for the chase
	p.do_interact_bot()
	await get_tree().create_timer(0.8).timeout
	print("[heist] carry=%s stars=%d" % [Game.carry.get(Net.my_id(), ""), Game.wanted_stars(Net.my_id())])
	_save_shot("robbed")
	var t0 := Time.get_ticks_msec()
	var shot_police := false
	var last_log := 0
	while Time.get_ticks_msec() - t0 < 40000 and Game.wanted_stars(Net.my_id()) > 0:
		await get_tree().process_frame
		var near: PoliceCar = null
		var nd := INF
		for c in heist.police.values():
			var d: float = (c as Node3D).global_position.distance_to(p.global_position)
			if d < nd:
				nd = d
				near = c
		if Time.get_ticks_msec() - last_log > 1000:
			last_log = Time.get_ticks_msec()
			var st := ""
			for c in heist.police.values():
				var pc := c as PoliceCar
				st += " [%d d=%.0f v=%.1f stuck=%.0f]" % [pc.id, pc.global_position.distance_to(p.global_position), pc.speed, pc.stuck_total]
			print("[heist] t=%.0f police:%s" % [(Time.get_ticks_msec() - t0) / 1000.0, st])
		if near:
			follow.call(p.global_position, (near.global_position - p.global_position).normalized() * -6.0 + Vector3(0, 3.0, 0) + p.global_transform.basis.x * 2.0)
			if nd < 25.0 and not shot_police:
				shot_police = true
				_save_shot("police")
	print("[heist] chase over: stars=%d carry=%s" % [Game.wanted_stars(Net.my_id()), Game.carry.get(Net.my_id(), "")])
	await get_tree().create_timer(0.6).timeout
	_save_shot("busted")
	get_tree().quit()


func _save_shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("res://shots/%s_%s.png" % [Settings.cl_shot, n])
	print("[shot] saved ", n, " draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))


func _shot_ragdoll(p: Player) -> void:
	Game.minutes = 11.0 * 60.0
	var cam := Camera3D.new()
	cam.fov = 55
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var base := p.global_position
	cam.global_position = base + Vector3(3.2, 1.6, 2.4)
	cam.look_at(base + Vector3(0, 0.8, 0))
	p.rig.play_emote("wave")
	await get_tree().create_timer(0.6).timeout
	_save_shot("1_wave")
	p.start_ragdoll_local(Vector3(0, 0, 0), Vector3(-80, 120, -40))
	for t in [0.15, 0.35, 0.9]:
		await get_tree().create_timer(t).timeout
		cam.look_at(p.rig.ragdoll_center())
		_save_shot("2_flop_%.2f" % t)
	await get_tree().create_timer(3.0).timeout
	cam.look_at(p.global_position + Vector3(0, 0.8, 0))
	_save_shot("3_getup")
	p.rig.play_emote("dance")
	await get_tree().create_timer(0.7).timeout
	_save_shot("4_dance")
	get_tree().quit()


func _shot_drive(p: Player) -> void:
	Game.minutes = 10.5 * 60.0
	for t in [5.0, 4.0, 3.5, 3.0, 3.0]:
		await get_tree().create_timer(t).timeout
		_save_shot("drive_%d" % int(Time.get_ticks_msec() / 1000))
	# look straight down at the tire tracks
	if p.seat_vehicle:
		var cam := Camera3D.new()
		world.add_child(cam)
		cam.current = true
		var vp: Vector3 = (p.seat_vehicle as Node3D).global_position
		cam.global_position = vp + Vector3(0.5, 16.0, 6.0)
		cam.look_at(vp, Vector3.UP)
		await get_tree().create_timer(0.5).timeout
		_save_shot("tracks")
		print("[tracks] marks: ", TireTracks.inst.multimesh.visible_instance_count if TireTracks.inst else -1)
	get_tree().quit()


## Vehicle test track in the sky: kits + cargo photos of every body, then the physics course.
func _shot_vlab() -> void:
	Game.minutes = 12.0 * 60.0
	var lab := VehicleLab.new()
	lab.main = self
	world.add_child(lab)
	lab.build()
	lab.spawn_cars()
	_attach_fx(lab.cam)
	if Settings.cl_shot.begins_with("vfilm"):
		ui.visible = false
		await lab.run_film(_save_shot, Settings.cl_shot.substr(6) if Settings.cl_shot.length() > 6 else "")
		print("[vlab] film done")
		get_tree().quit()
		return
	if Settings.cl_shot.ends_with("_measure"):
		await get_tree().create_timer(1.0).timeout
		lab.measure()
		get_tree().quit()
		return
	if not Settings.cl_shot.ends_with("_phys"):
		await lab.run_lineup(_save_shot)
	if not Settings.cl_shot.ends_with("_kits"):
		await lab.run_physics()
	print("[vlab] done")
	get_tree().quit()


func _attach_fx(cam: Camera3D) -> void:
	if cam.get_child_count() == 0 and ResourceLoader.exists("res://scenes/fx/post_fx.tscn"):
		var pfx: Node = load("res://scenes/fx/post_fx.tscn").instantiate()
		cam.add_child(pfx)
		if pfx.has_method("apply_preset"):
			pfx.apply_preset(Settings.graphics_preset)


## Graphics check (--shot gfx): a short tour (same cameras as --shot tour) at day, dusk and night, plus a
## close look at the player and one shop interior. "--shot gfx-day" = one time only.
## "--shot gfxbench" = frame times (vsync off) at four views x three times, no pictures.
func _shot_gfx(p: Player) -> void:
	var places: Array = [
		["ranch_spawn", Vector3.ZERO, Vector3.ZERO],
		["ranch_house", Vector3(-224, 4.0, -16), Vector3(-246, 3.0, -32)],
		["main_street", Vector3(110, 2.4, 2), Vector3(200, 2.0, 0)],
		["plaza_tree", Vector3(160, 3.0, 22), Vector3(176, 4.0, 50)],
		["frosty_pond", Vector3(4, 8.0, 32), Vector3(30, 0.0, 62)],
		["north_pole", Vector3(-135, 7.0, -258), Vector3(-150, 3.0, -296)],
		["aerial", Vector3(0, 40, 140), Vector3(80, 0, -50)],
		["people", Vector3.ZERO, Vector3.ZERO],
	]
	var bench := Settings.cl_shot.begins_with("gfxbench")
	var water := Settings.cl_shot.begins_with("gfxwater")
	if water:
		# ice and water check: the pond from low and high, plus a test river and a test pool laid on the pond
		places = [
			["pond_low", Vector3(10, 1.7, 48), Vector3(34, 0.0, 66)],
			["pond_high", Vector3(4, 8.0, 32), Vector3(30, 0.0, 62)],
			["river_test", Vector3(41, 3.0, 40), Vector3(41, 0.0, 62)],
			["water_top", Vector3(30, 26.0, 36), Vector3(32, 0.0, 64)],
		]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var quad: Array = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
		for q: Vector2 in quad:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(q.x, q.y * 36.0))
			st.add_vertex(Vector3(36.0 + q.x * 10.0, 0.08, 44.0 + q.y * 36.0))
		var river := MeshInstance3D.new()
		river.mesh = st.commit()
		river.material_override = Toon.water_mat(10.0)
		world.add_child(river)
		var pool := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(9, 9)
		pool.mesh = pm
		pool.material_override = Toon.water_mat(0.0, Vector2(1, 0.4))
		pool.position = Vector3(20, 0.08, 72)
		world.add_child(pool)
	var times: Array = [["day", 11.5], ["dusk", 17.9], ["night", 21.5]]
	if Settings.cl_shot.contains("-"):
		var only := Settings.cl_shot.get_slice("-", 1)
		times = times.filter(func(t: Array) -> bool: return t[0] == only)
	var cam := Camera3D.new()
	cam.fov = 62
	cam.far = 900
	world.add_child(cam)
	_attach_fx(cam)
	if bench:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for t in times:
		Game.minutes = float(t[1]) * 60.0
		await get_tree().create_timer(0.6).timeout
		for pl in places:
			var pname: String = pl[0]
			if bench and pname not in ["ranch_house", "main_street", "plaza_tree", "aerial"]:
				continue
			if pname == "ranch_spawn":
				p.camera.current = true
			elif pname == "people":
				var fwd := -p.global_transform.basis.z
				cam.global_position = p.global_position + fwd * 2.6 + Vector3(0.9, 1.5, 0)
				cam.look_at(p.global_position + Vector3(0, 1.25, 0), Vector3.UP)
				cam.current = true
			else:
				cam.global_position = pl[1]
				cam.look_at(pl[2], Vector3.UP)
				cam.current = true
			await get_tree().create_timer(1.1).timeout
			if bench:
				var tt := 0.0
				var frames := 0
				while tt < 2.0:
					await get_tree().process_frame
					tt += get_process_delta_time()
					frames += 1
				print("[gfxbench] preset=%d %-12s %-5s avg=%.2fms" % [Settings.graphics_preset, pname, t[0], tt / frames * 1000.0])
			else:
				await RenderingServer.frame_post_draw
				_save_shot("%s_%s" % [pname, t[0]])
	if not bench and not water:
		# one interior (fog off inside, lamps only)
		Game.minutes = 11.5 * 60.0
		StoreInteriors.enter(p, "general")
		await get_tree().create_timer(0.6).timeout
		var c := StoreInteriors.room_center("general")
		cam.current = true
		cam.global_position = c + Vector3(-1.5, 2.6, StoreInteriors.D * 0.5 - 0.6)
		cam.look_at(c + Vector3(0.5, 1.0, -2.0), Vector3.UP)
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		_save_shot("interior_day")
	print("[shot] gfx done")
	get_tree().quit()


## Animation lab: prints, for every playable character, the ground speed its walk and run clips
## are drawn for, and how far a planted foot would slip per second at the game's three speeds.
func _shot_animlab(p: Player) -> void:
	p.visible = false
	for id in HumanBody.PEOPLE + HumanBody.ANIMALS:
		var a := Settings.random_appearance()
		a.char = id
		var r := CharacterRig.new()
		world.add_child(r)
		r.build(a)
		await get_tree().process_frame
		var h: HumanBody = r.human
		if h == null:
			continue
		var run := "Gallop" if h.is_animal else "Run"
		var line := "[animlab] %-10s walk %.2f m/s  %s %.2f m/s |" % [id, h.stride_speed("Walk"), run, h.stride_speed(run)]
		for v in [2.0, 4.2, 7.2]:
			var g: Array = h.gait(v)
			line += "  at %.1f: %s x%.2f slip %.2f" % [v, g[0], g[1], absf(v - h.stride_speed(g[0]) * float(g[1]))]
		line += " | len walk %.2f run %.2f plants %s" % [h.anim.get_animation(h._names["Walk"]).length, h.anim.get_animation(h._names[run]).length, str(HumanBody._plant_cache.get(id + "/" + run, []))]
		if h.is_animal:
			line += " air %s" % str(h._air_window())
		print(line)
		r.queue_free()
	get_tree().quit()


## Filmstrips: "film_<what>_<id+id+...>" takes 8 frames across one animation, each character
## twice (side-on, then facing us). what = idle, slow, walk, sprint, go, stop, air, land, wave,
## dance, cheer, eat, swing, shove, move (side-on only, really travelling past a fixed camera).
func _shot_film(p: Player) -> void:
	ui.visible = false
	p.visible = false
	Game.minutes = 11.5 * 60.0
	var parts := Settings.cl_shot.split("_")
	var what: String = parts[1] if parts.size() > 1 else "walk"
	var ids: PackedStringArray = (parts[2] if parts.size() > 2 else "farmer+hoodie").split("+")
	var act: String = parts[3] if parts.size() > 3 else ""      # film_move_farmer_swing: an action on the move
	if what == "jump":
		await _shot_film_jump(p, ids[0])
		return
	var cam := Camera3D.new()
	cam.fov = 12
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var base := p.global_position + Vector3(-4, 0, -12)
	var moving := what.begins_with("move")
	var rigs: Array = []
	var x := 0.0
	for id in ids:
		for view in (1 if moving else 2):
			var a := Settings.random_appearance()
			a.char = id
			a.hat = "none"
			a.glasses = false
			var r := CharacterRig.new()
			world.add_child(r)
			r.build(a)
			var w := 1.5
			if r.human and r.human.is_animal:
				w = (r.human.length + 0.7) if view == 0 else 1.5
			if moving:
				w = 7.0
			r.global_position = base + Vector3(x + w * 0.5 - (2.6 if moving else 0.0), 0, 0)
			r.global_position.y = MapBuilder.height(r.global_position.x, r.global_position.z)
			r.rotation.y = PI * 0.5 if view == 0 else 0.0
			rigs.append(r)
			x += w
	var mid := base + Vector3(x * 0.5, 0, 0)
	mid.y = MapBuilder.height(mid.x, mid.z)
	var size := get_viewport().get_visible_rect().size
	var half_h := tan(deg_to_rad(6.0))
	var dist := maxf(x * 0.5 / (half_h * size.x / size.y), 1.25 / half_h)
	if dist > 16.0:                      # stay this side of the paddock fence: widen the lens instead
		cam.fov = rad_to_deg(2.0 * atan(half_h * dist / 16.0))
		dist = 16.0
	cam.global_position = mid + Vector3(0, 1.0, dist)
	cam.look_at(mid + Vector3(0, 0.95, 0), Vector3.UP)
	var speeds := {"slow": 2.0, "walk": 4.2, "sprint": 7.2, "air": 4.2, "stop": 4.2, "move": 4.2, "moveslow": 2.0, "movesprint": 7.2}
	var spans := {"idle": 2.4, "slow": 1.0, "walk": 0.75, "sprint": 0.5, "go": 0.8, "stop": 0.8, "air": 0.9, "land": 0.6, "dance": 3.9,
		"wave": 1.8, "cheer": 1.4, "eat": 1.3, "throw": 0.4, "chop": 1.05, "pour": 1.3, "swing": 1.0, "shove": 0.8, "move": 0.9, "moveslow": 1.4, "movesprint": 0.6}
	var v: float = speeds.get(what, 0.0)
	var span: float = spans.get(what, 1.6)
	var loop := what in ["idle", "slow", "walk", "sprint"] or moving
	var floor_on := what != "air"
	var t := -0.7
	var shot := 0
	var started := false
	var eased := v if what != "go" else 0.0
	var last_clip := ""
	while shot < 8:
		var dt := minf(get_process_delta_time(), 1.0 / 45.0)      # saving a picture must not skip the action ahead
		var now_v := v
		if not loop and what != "air" and what != "stop":
			now_v = 0.0
		if what == "go" and t >= 0.0:
			now_v = 4.2
		if what == "stop" and t >= 0.0:
			now_v = 0.0
		if what == "land":
			now_v = 4.2
		if t >= 0.0 and not started:
			started = true
			for r in rigs:
				# tool actions are filmed with the tool in the hand (hoe first, then axe, then shovel)
				var doing: String = act if act != "" else what
				if doing in ["chop", "pour"] and (r as CharacterRig).wrists.size() > 1:
					var tools: Array = ["hoe", "axe", "snow_shovel"] if doing == "chop" else ["watering_can"]
					var views := 1 if moving else 2
					var tool_id: String = tools[(rigs.find(r) / views) % tools.size()]
					var held := Props.load_model("res://assets/models/items/%s.glb" % tool_id, 1.0, 0.0)
					if held:
						Player.seat_in_hand(r as CharacterRig, held, tool_id)
				if what in ["wave", "dance", "cheer", "eat", "swing", "shove", "throw", "chop", "pour"]:
					(r as CharacterRig).play_emote(what)
				elif act != "":
					(r as CharacterRig).play_emote(act)
		var on := floor_on
		if what == "air":
			on = t < 0.0
		if what == "land":
			on = t >= 0.0
		eased = lerpf(eased, now_v, 1.0 - exp(-14.0 * dt))      # the same easing the player moves with
		for r in rigs:
			(r as CharacterRig).animate(dt, Vector3(0, 0, eased), on, "walk")
			if moving:
				(r as Node3D).global_position.x += eased * dt
		var hc: HumanBody = (rigs[0] as CharacterRig).human
		if hc and hc.anim and String(hc.anim.current_animation) != last_clip:
			last_clip = hc.anim.current_animation
			print("[film] t=%.3f speed %.2f -> clip %s x%.2f" % [t, eased, last_clip, hc.anim.speed_scale])
		if t >= span * float(shot) / 8.0:
			await RenderingServer.frame_post_draw
			_save_shot("%d" % shot)
			var h0: HumanBody = (rigs[0] as CharacterRig).human
			if h0:
				print("[film] %d t=%.3f clip=%s at %.2f x%.2f squash %.3f" % [shot, t, h0.anim.current_animation, h0.anim.current_animation_position, h0.anim.speed_scale, h0._sq])
			shot += 1
		await get_tree().process_frame
		t += dt
	get_tree().quit()


## "film_jump_<id>": the real player jumps on the spot (real physics), 8 frames from the side.
func _shot_film_jump(p: Player, id: String) -> void:
	p.visible = true
	_shot_set_char(p, id)
	await get_tree().create_timer(0.6).timeout
	var cam := Camera3D.new()
	cam.fov = 16
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var side: Vector3 = p.rig.global_transform.basis.x.normalized()
	var mid := p.global_position + Vector3(0, 1.25, 0)
	cam.global_position = mid + side * 14.0
	cam.look_at(mid, Vector3.UP)
	var t := -0.08
	var shot := 0
	var jumped := false
	while shot < 8:
		if t >= 0.0 and not jumped:
			jumped = true
			p.velocity.y = Player.JUMP
		if t >= 0.95 * float(shot) / 8.0 - 0.08:
			await RenderingServer.frame_post_draw
			_save_shot("%d" % shot)
			var h: HumanBody = p.rig.human
			if h:
				print("[film] %d t=%.3f y=%.2f floor=%s clip=%s at %.2f x%.2f squash %.3f" % [shot, t, p.global_position.y, str(p.is_on_floor()), h.anim.current_animation, h.anim.current_animation_position, h.anim.speed_scale, h._sq])
			shot += 1
		await get_tree().process_frame
		t += get_process_delta_time()
	get_tree().quit()


## `--shot trafficwheels`: do the tyres of the town cars stand on the road? Measures every car that is
## out (tyre bottom against the solid road surface under it, old placement and new) and takes a
## wheel-level picture of each car type, before and after (shots/trafficwheels_<type>_before/after.png).
func _traffic_wheels(p: Player) -> void:
	Game.minutes = 12.5 * 60.0
	TrafficCar.level_override = 1.0
	p.global_position = Vector3(-230.0, MapBuilder.height(-230.0, 20.0) + 0.6, 20.0)  # out of the way, at the ranch
	await get_tree().create_timer(9.0).timeout
	var hub: Node = (TrafficCar.cars[0] as Node).get_parent().get_node_or_null("TrafficNet")
	if hub:
		hub.set_physics_process(false)  # everybody stands still for the pictures
	await get_tree().physics_frame
	var space := world.get_world_3d().direct_space_state
	for fix in [false, true]:
		TrafficCar.ground_fix = fix
		var stats: Dictionary = {}
		for x in TrafficCar.cars:
			if (x as TrafficCar).active:
				(x as TrafficCar)._show(0.0, true)
		for k in 3:
			await get_tree().physics_frame
		for x in TrafficCar.cars:
			var c: TrafficCar = x
			if not c.active:
				continue
			var sg: TrafficGraph.Seg = TrafficGraph.segs[c.seg]
			var o := c.global_position
			var worst_lo := INF
			var worst_hi := -INF
			for along in [-1.2, 1.2]:  # about where the two axles are
				var at := o + c.global_transform.basis * Vector3(0, 0, along)
				var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 3, 0), at + Vector3(0, -3, 0), 1)
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					continue
				var tyre := (c.global_transform * Vector3(0, c._low, along)).y
				worst_lo = minf(worst_lo, tyre - (hit.position as Vector3).y)
				worst_hi = maxf(worst_hi, tyre - (hit.position as Vector3).y)
			if worst_lo == INF:
				continue
			var key: String = "junction" if sg.kind == 1 else ["dirt road", "side street", "ring road" if sg.road == 1 else "main street"][sg.prio]
			var st: Array = stats.get(key, [INF, -INF, 0])
			stats[key] = [minf(st[0], worst_lo), maxf(st[1], worst_hi), int(st[2]) + 1]
		for key: String in stats:
			var st: Array = stats[key]
			print("[traffic] wheels %s: %s - %d cars, tyre bottom is %.3f to %.3f m above the road surface" % ["AFTER" if fix else "BEFORE", key, st[2], st[0], st[1]])
	for m: String in TrafficCar._lows:
		print("[traffic] wheels: model %s - lowest point of the tyres is %.3f m compared with the model's own origin" % [m, TrafficCar._lows[m]])
	var cam := Camera3D.new()
	cam.fov = 38
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var done: Dictionary = {}
	var want_road := 0
	for x in TrafficCar.cars:
		var c: TrafficCar = x
		if not c.active or done.has(c.kind):
			continue
		var sg: TrafficGraph.Seg = TrafficGraph.segs[c.seg]
		# a different kind of road for each car type, on a straight piece
		if sg.kind != 0 or c.s < 8.0 or c.s > sg.length - 8.0 or sg.prio != [2, 1, 2, 0, 1][want_road % 5]:
			continue
		done[c.kind] = true
		want_road += 1
		var o := TrafficGraph.pos(c.seg, c.s)
		var f := TrafficGraph.dir(c.seg, c.s)
		var left := Vector3(f.z, 0, -f.x)
		cam.global_position = o + left * 4.6 + f * 2.4 + Vector3(0, 0.6, 0)
		cam.look_at(o + Vector3(0, 0.45, 0), Vector3.UP)
		for fix in [false, true]:
			TrafficCar.ground_fix = fix
			c._show(0.0, true)
			for k in 4:
				await get_tree().physics_frame
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			_save_shot("%s_%s" % [c.kind, "after" if fix else "before"])
		print("[traffic] wheels: picture of %s on a %s at (%.0f, %.0f)" % [c.kind, ["dirt road", "side street", "main road"][sg.prio], o.x, o.z])
	TrafficCar.ground_fix = true
	get_tree().quit()


## `--shot trafficpark`: a player's car is left standing in a lane of the main street. Do the town cars
## stop and wait behind it (first with the player watching from the pavement, then with nobody near)?
## Prints how far the parked car got pushed and how many cars queued; one picture (shots/trafficpark_queue.png).
func _traffic_park(p: Player) -> void:
	Game.minutes = 12.5 * 60.0
	TrafficCar.level_override = 1.0
	var lane := -1
	for l in TrafficGraph.lanes:
		var g: TrafficGraph.Seg = TrafficGraph.segs[l]
		if g.road == 0 and not TrafficGraph.is_closed(l) and (lane < 0 or g.length > (TrafficGraph.segs[lane] as TrafficGraph.Seg).length):
			lane = l
	var sg: TrafficGraph.Seg = TrafficGraph.segs[lane]
	var sp := sg.length * 0.55
	var at := TrafficGraph.pos(lane, sp)
	var d := TrafficGraph.dir(lane, sp)
	var right := Vector3(-d.z, 0.0, d.x)
	if Game.vehicles.is_empty():
		print("[traffic] park: no player car to test with")
		get_tree().quit()
		return
	var vname := String(Game.vehicles[0].name)
	var car := world.get_vehicle(vname)
	world.tow_vehicle(vname, at + Vector3(0, 0.9, 0), atan2(-d.x, -d.z))
	p.global_position = at + right * 8.0 - d * 6.0 + Vector3(0, 0.6, 0)
	var cam := Camera3D.new()
	cam.fov = 50
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	cam.global_position = at - d * 17.0 + right * 6.5 + Vector3(0, 3.2, 0)
	cam.look_at(at - d * 4.0 + Vector3(0, 0.5, 0), Vector3.UP)
	await get_tree().create_timer(3.0).timeout
	for phase in ["a player watching", "nobody near"]:
		if phase == "nobody near":
			p.global_position = Vector3(-230.0, MapBuilder.height(-230.0, 20.0) + 0.6, 20.0)
		var start := car.global_position
		var closest := INF
		var queue := 0
		var fastest_hit := 0.0
		for k in 70:
			await get_tree().create_timer(0.5).timeout
			var q := 0
			for x in sg.cars:
				var c: TrafficCar = x
				if c.s < sp:
					var gap := sp - c.s - TrafficCar.HALF - car._length * 0.5
					if gap < closest:
						closest = gap
						fastest_hit = c.v
					if c.v < 0.3 and gap < 40.0:
						q += 1
			queue = maxi(queue, q)
			if phase == "a player watching" and k == 50:
				await RenderingServer.frame_post_draw
				_save_shot("queue")
		print("[traffic] park (%s): the player's car was pushed %.2f m; up to %d town cars waited behind it; the nearest bumper came to %.2f m (that car was doing %.1f m/s then)" % [
			phase, car.global_position.distance_to(start), queue, closest, fastest_hit])
	get_tree().quit()


## Traffic checks. `--shot trafficsoak[HOURS]`: drive the town traffic for that many in-game hours
## at full speed (headless is fine) and print one "[traffic] soak:" line.
## `--shot trafficlab`: rush hour at the busiest junction, a frame every half second from above
## and then from the pavement (shots/trafficlab_top_NN.png, _street_NN.png).
func _traffic_lab(p: Player) -> void:
	if Settings.cl_shot.begins_with("trafficrush_"):
		await TrafficShots.run(self, p)  # scripts/traffic_shots.gd
		return
	if Settings.cl_shot.begins_with("trafficwheels"):
		await _traffic_wheels(p)
		return
	if Settings.cl_shot.begins_with("trafficpark"):
		await _traffic_park(p)
		return
	if Settings.cl_shot.begins_with("trafficsoak"):
		var arg := Settings.cl_shot.trim_prefix("trafficsoak")
		var hours := maxf(0.5, float(arg)) if arg.is_valid_float() else 12.0
		TrafficHub.soak_begin()
		var total := int(hours * 60.0 * 30.0)
		var done := 0
		while done < total:
			var n := mini(600, total - done)
			TrafficHub.soak_run(n, float(done) / float(total))
			done += n
			await get_tree().process_frame
		print(TrafficHub.soak_report(hours))
		get_tree().quit()
		return
	Game.minutes = 16.6 * 60.0
	await get_tree().create_timer(10.0).timeout  # rush-hour cars come out (never next to a player)
	var j: TrafficGraph.Junction = TrafficGraph.nodes[TrafficGraph.busiest_junction()]
	var c := Vector3(j.pos.x, MapBuilder.height(j.pos.x, j.pos.y), j.pos.y)
	p.global_position = c + Vector3(-16.0, 0.6, 12.5)  # on the pavement: cars near a player get full attention
	var cam := Camera3D.new()
	cam.fov = 50
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	await get_tree().create_timer(6.0).timeout
	var frames := 44
	for view in ["top", "street"]:
		if view == "top":
			cam.global_position = c + Vector3(0, 46, 9)
			cam.look_at(c, Vector3.UP)
		else:
			cam.global_position = c + Vector3(-21.0, 4.6, 5.6)
			cam.look_at(c + Vector3(4, 0.4, -0.5), Vector3.UP)
		for k in frames:
			await get_tree().create_timer(0.5).timeout
			await RenderingServer.frame_post_draw
			_save_shot("%s_%02d" % [view, k])
	print("[traffic] lab: cars out %d" % TrafficCar.active_count())
	get_tree().quit()


## Livestock in motion (loops seat): side-on walk frames from a standing start, the turn-around,
## standing / eating / looking, the hungry and ready signs, petting, and the prompt a player reads.
## "--shot pens" = every species, "--shot pens_pig" = just the pig.
func _shot_pens(p: Player) -> void:
	Game.minutes = 11.0 * 60.0
	for t in Defs.ANIMALS.keys():
		var tt := String(t)
		if not Game.animals.any(func(d: Dictionary) -> bool: return String(d.type) == tt):
			Game._add_animal(tt)
	for pen_id in Game.pen_ids():
		Game.troughs[pen_id] = Game.abs_hours() + 20.0
	for d in Game.animals:
		d.ready = false
		d.grown = false
		d.next = Game.abs_hours() + 3.0
	Game.animals_changed.emit()
	await get_tree().create_timer(0.6).timeout
	p.global_position = Vector3(-200, 0.3, 58)
	var cam := Camera3D.new()
	cam.fov = 30
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	var first := {}
	for n in world.animal_nodes.values():
		var an := n as Animal
		if not first.has(an.type):
			first[an.type] = an
	var only := Settings.cl_shot.trim_prefix("pens").trim_prefix("_")
	for t in first.keys():
		if only != "" and only != String(t):
			continue
		var a: Animal = first[t]
		for n in world.animal_nodes.values():
			(n as Animal).visible = n == a
		var c := a.pen.get_center()
		var sz: Vector3 = a.get("_size")
		var len_z := maxf(sz.z, 0.4)
		var dist := 2.3 * len_z + 1.1
		var start := Vector3(c.x - 1.8, 0, c.y)
		# --- from a standing start (does it ease in, do the feet match the ground?)
		a.position = start
		a.rotation.y = -PI * 0.5
		a.target = start
		a.idle_t = 1.0
		a.set("_at_trough", false)
		a.set("_v", 0.0)
		cam.global_position = Vector3(start.x + 0.5, sz.y * 0.6, c.y + dist)
		cam.look_at(Vector3(start.x + 0.5, sz.y * 0.5, c.y))
		await get_tree().create_timer(0.8).timeout
		a.target = start + Vector3(5.0, 0, 0)
		a.idle_t = 0.0
		for i in 4:
			_save_shot("%s_start%d" % [t, i])
			await get_tree().create_timer(0.22).timeout
		# --- one full leg cycle at walking pace, 8 frames
		var top: float = float(a.get("_stroll"))
		var cyc: float = 2.0 * float(a.get("_stride")) / maxf(0.1, top)
		cam.global_position = Vector3(a.position.x + top * cyc * 0.5, sz.y * 0.6, c.y + dist)
		cam.look_at(Vector3(a.position.x + top * cyc * 0.5, sz.y * 0.5, c.y))
		for i in 8:
			_save_shot("%s_walk%d" % [t, i])
			await get_tree().create_timer(cyc / 8.0).timeout
		# --- turn around (turns on the spot first, then walks back)
		a.target = start
		cam.global_position = Vector3(a.position.x - 0.3, sz.y * 0.6, c.y + dist)
		cam.look_at(Vector3(a.position.x - 0.3, sz.y * 0.5, c.y))
		for i in 6:
			_save_shot("%s_turn%d" % [t, i])
			await get_tree().create_timer(0.3).timeout
		# --- standing: eat, look around
		a.target = a.position
		a.idle_t = 90.0
		await get_tree().create_timer(1.0).timeout
		var f := Vector3(-sin(a.rotation.y), 0, -cos(a.rotation.y))
		var right := Vector3(-f.z, 0, f.x)
		var eye := a.position + f * (len_z * 1.6 + 1.0) + right * (len_z + 0.5) + Vector3(0, sz.y * 0.95, 0)
		cam.global_position = eye
		cam.look_at(a.position + Vector3(0, sz.y * 0.5, 0))
		a.set("_act", "eat")
		a.set("_act_t", 8.0)
		await get_tree().create_timer(0.5).timeout
		for i in 4:
			_save_shot("%s_eat%d" % [t, i])
			await get_tree().create_timer(0.16).timeout
		a.set("_act", "look")
		a.set("_act_t", 8.0)
		await get_tree().create_timer(0.7).timeout
		_save_shot("%s_look0" % t)
		await get_tree().create_timer(1.3).timeout
		_save_shot("%s_look1" % t)
		a.set("_act", "stand")
		a.set("_act_t", 30.0)
		# --- the signs: hungry, then product ready / grown
		var pen_id := Game.pen_of(String(t))
		Game.troughs[pen_id] = 0.0
		Game.animals_changed.emit()
		await get_tree().create_timer(1.0).timeout
		_save_shot("%s_hungry" % t)
		Game.troughs[pen_id] = Game.abs_hours() + 20.0
		var dd: Dictionary = {}
		for d in Game.animals:
			if int(d.id) == a.animal_id:
				dd = d
		dd.ready = true
		dd.grown = true
		Game.animals_changed.emit()
		a.set("_act", "stand")
		a.set("_act_t", 30.0)
		await get_tree().create_timer(0.8).timeout
		_save_shot("%s_ready" % t)
		dd.ready = false
		dd.grown = false
		Game.animals_changed.emit()
		# --- petting: hearts and a happy hop
		a.set("_act", "stand")
		a.set("_act_t", 30.0)
		await get_tree().create_timer(1.0).timeout
		Game.request("collect", [a.animal_id])
		for i in 5:
			await get_tree().create_timer([0.12, 0.2, 0.3, 0.4, 0.5][i]).timeout
			_save_shot("%s_pet%d" % [t, i])
		# --- what the player reads when standing next to it
		p.global_position = a.position + f * (len_z * 0.5 + 1.3) + right * 0.5 + Vector3(0, 0.2, 0)
		p.set("_yaw", atan2(f.x, f.z))
		p.camera.current = true
		ui.visible = true
		await get_tree().create_timer(1.0).timeout
		_save_shot("%s_prompt" % t)
		ui.visible = false
		cam.current = true
		p.global_position = Vector3(-200, 0.3, 58)
		a.idle_t = 0.0
	get_tree().quit()


## Crops growing a stage, frame by frame (loops seat): four plots side by side, each steps one stage.
func _shot_cropgrow(p: Player) -> void:
	Game.minutes = 11.0 * 60.0
	var crops: Array = ["carrot", "potato", "cabbage", "wheat"]
	for k in crops.size():
		var pl: Dictionary = Game.plots[k]
		pl.t = true
		pl.c = crops[k]
		pl.s = 0
		pl.w = true
		Game.plot_changed.emit(k)
	await get_tree().create_timer(0.8).timeout
	var a: Vector3 = (world.plot_nodes[0] as Node3D).global_position
	var b: Vector3 = (world.plot_nodes[crops.size() - 1] as Node3D).global_position
	var mid := (a + b) * 0.5
	var along := (b - a).normalized()
	var side := Vector3(-along.z, 0, along.x)
	p.global_position = mid - side * 30.0
	var cam := Camera3D.new()
	cam.fov = 38
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	cam.global_position = mid + side * 7.5 + Vector3(0, 3.4, 0)
	cam.look_at(mid + Vector3(0, 0.5, 0))
	await get_tree().create_timer(0.4).timeout
	_save_shot("s0")
	for st in [1, 2, 3]:
		for k in crops.size():
			Game.plots[k].s = st
			Game.plot_changed.emit(k)
		for fr in 5:
			await get_tree().create_timer(0.07).timeout
			_save_shot("s%d_%d" % [st, fr])
		await get_tree().create_timer(0.6).timeout
		_save_shot("s%d_end" % st)
	get_tree().quit()


## A newborn and a half-grown baby next to a grown animal of each kind (loops seat): "--shot babies".
func _shot_babies(p: Player) -> void:
	Game.minutes = 11.0 * 60.0
	var pairs := {}
	for t in Defs.ANIMALS.keys():
		var tt := String(t)
		var have: Array = Game.animals.filter(func(d: Dictionary) -> bool: return String(d.type) == tt)
		while have.size() < 2:
			have.append(Game._add_animal(tt))
		have[1]["age"] = 0.05
		have[1]["born"] = Game.day
		have[1]["name"] = "Pepper"
		pairs[tt] = [int(have[0].id), int(have[1].id)]
	for pen_id in Game.pen_ids():
		Game.troughs[pen_id] = Game.abs_hours() + 20.0
	for d in Game.animals:
		d.ready = false
		d.grown = not Game.is_baby(d)
		d.next = Game.abs_hours() + 3.0
	Game.animals_changed.emit()
	await get_tree().create_timer(0.8).timeout
	p.global_position = Vector3(-200, 0.3, 58)
	var cam := Camera3D.new()
	cam.fov = 30
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	for t in pairs.keys():
		var a: Animal = null
		var b: Animal = null
		for n in world.animal_nodes.values():
			var an := n as Animal
			an.visible = false
			if an.animal_id == int(pairs[t][0]):
				a = an
			elif an.animal_id == int(pairs[t][1]):
				b = an
		if a == null or b == null:
			continue
		var c := a.pen.get_center()
		var sz: Vector3 = a.get("_size")
		var len_z := maxf(sz.z, 0.4)
		var spots: Array = [Vector3(c.x - len_z * 0.75, 0, c.y), Vector3(c.x + len_z * 0.8, 0, c.y + 0.25)]
		var both: Array = [a, b]
		for i in 2:
			var an: Animal = both[i]
			an.visible = true
			an.position = spots[i]
			an.rotation.y = -PI * 0.5 - 0.55
			an.target = spots[i]
			an.idle_t = 90.0
			an.set("_at_trough", false)
			an.set("_v", 0.0)
			an.set("_act", "stand")
			an.set("_act_t", 60.0)
		cam.global_position = Vector3(c.x + 0.1, sz.y * 0.75, c.y + 2.4 * len_z + 1.5)
		cam.look_at(Vector3(c.x + 0.1, sz.y * 0.42, c.y))
		await get_tree().create_timer(1.6).timeout
		_save_shot("%s_baby0" % t)
		for d in Game.animals:
			if int(d.id) == b.animal_id:
				d["age"] = 0.6
		Game.animals_changed.emit()
		for i in 2:
			(both[i] as Animal).set("_act", "stand")
			(both[i] as Animal).set("_act_t", 60.0)
		await get_tree().create_timer(1.6).timeout
		_save_shot("%s_baby1" % t)
	get_tree().quit()


## The place where you sleep (loops seat): "--shot bedspot" = the prompt at the bed, then asleep.
func _shot_bedspot(p: Player) -> void:
	Game.minutes = 16.0 * 60.0
	var bed := MapBuilder.BED_POS
	p.global_position = bed + Vector3(0.9, 0.2, 1.5)
	p.rotation.y = PI * 0.75
	var cam := Camera3D.new()
	cam.fov = 45
	world.add_child(cam)
	_attach_fx(cam)
	cam.current = true
	cam.global_position = bed + Vector3(6.5, 3.2, 6.0)
	cam.look_at(bed + Vector3(-0.5, 0.8, 0))
	await get_tree().create_timer(1.2).timeout
	_save_shot("prompt")
	p.go_to_sleep(bed + Vector3(2, 0.2, 0))
	await get_tree().create_timer(1.0).timeout
	_save_shot("asleep")
	get_tree().quit()
