class_name World
extends Node3D
## Gameplay hub: builds the map, environment + day/night, spawns players/vehicles/animals,
## farm plots, shops, NPCs and mission zones. Lives at /root/Main/World on every peer.

var players_root: Node3D
var vehicles_root: Node3D
var animals_root: Node3D
var plots_root: Node3D
var env: WorldEnvironment
var sun: DirectionalLight3D
var sky_mat: Material
var plot_nodes: Array = []
var animal_nodes: Dictionary = {}
var seed_index := 0
var _animal_sync_t := 0.0
var _sfx: Dictionary = {}
var gift_markers: Array = []
var tree_drop_marker: Node3D
var _lamp_mat_cache: Array = []
var is_host_world := true
var _last_day := -1.0
var _last_sunset := -1.0
var builds_root: Node3D
var build_nodes: Dictionary = {}
var sprint: Sprint
var npc_chef: Node3D
var npc_coach: Node3D
var _fireworks_t := 0.0
var _fw_spawn_t := 0.0
var _last_fw_day := -1
var _build_lights := 0
var map_texture: Texture2D = null
var _snowfall: Node3D = null
var _indoors := false


func _ready() -> void:
	add_to_group("world")
	# --- yard --- `--yard` (Settings.cl_yard) builds a small test world: the ranch on a patch of snow, nothing
	# of the valley. Ext.lap(...) only reads the clock for the "[yard]" report of where the build time went.
	var yard := Settings.cl_yard
	Ext.lap_start()
	_build_environment()
	Ext.lap("sky and light")
	Burst.prewarm(self)   # behind the loading page (see Burst.prewarm)
	Ext.lap("burst prewarm")
	MapBuilder.build(self)
	if not yard:
		SolidGround.build(self)   # drawn slabs (car lot, ...) solid at the height you see
		Ext.lap("solid ground")
	var folk := _container("Townsfolk")
	if not yard:
		if MapPlan.on():   # --- map seat --- on the new map they stroll on the plan's sidewalks and squares
			for row: Array in MapPlan.crowds():
				Townsfolk.spawn_crowd(folk, row[0], int(row[1]), int(row[2]))
		else:
			Townsfolk.spawn_crowd(folk, Rect2(104, -11.5, 140, 3), 4, 100)
			Townsfolk.spawn_crowd(folk, Rect2(104, 8.5, 140, 3), 4, 200)
			Townsfolk.spawn_crowd(folk, Rect2(164, 36, 24, 14), 4, 300)
			Townsfolk.spawn_crowd(folk, Rect2(-50, -62, 130, 3), 2, 400)
			Townsfolk.spawn_crowd(folk, Rect2(264, 8.5, 60, 3), 2, 500)
			Townsfolk.spawn_crowd(folk, Rect2(MapBuilder.POND_C.x - 15, MapBuilder.POND_C.y - 15, 30, 30), 5, 600)
			Townsfolk.spawn_crowd(folk, Rect2(-50, -80, 130, 4), 2, 700)
			Townsfolk.spawn_crowd(folk, Rect2(160, 34, 32, 6), 3, 800)
		Ext.lap("townsfolk")
		TrafficCar.spawn_all(_container("Traffic"))
		Ext.lap("traffic")
		add_child(Wildlife.new())
		Ext.lap("scenery wildlife")
	add_child(TireTracks.new())
	if not yard:
		var heist := Heist.new()
		heist.name = "Heist"
		add_child(heist)
		Ext.lap("cargo trucks and police (heist)")
		var stores := StoreInteriors.new()
		stores.world = self
		add_child(stores)
		Ext.lap("store interiors")
	players_root = _container("Players")
	vehicles_root = _container("Vehicles")
	animals_root = _container("Animals")
	plots_root = _container("Plots")
	builds_root = _container("Builds")
	sprint = Sprint.new()
	sprint.name = "Sprint"
	add_child(sprint)
	Ext.lap("sprint arches")
	_build_plots()
	_build_ranch_interactables()
	Ext.lap("plots and ranch work spots")
	if not yard:
		_build_shops()
		Ext.lap("shop doors and pallets")
		_build_npcs()
		_build_more_npcs()
		Ext.lap("named people")
	_build_mission_markers()
	Ext.lap("job markers")
	if not yard:
		FishingSession.build_holes(_container("FishHoles"))
		Ext.lap("fishing holes")
	_load_sfx()
	Ext.lap("sounds")
	if ResourceLoader.exists("res://scenes/fx/snowfall.tscn"):
		var sf: Node = load("res://scenes/fx/snowfall.tscn").instantiate()
		add_child(sf)
		_snowfall = sf as Node3D
		if sf.has_method("apply_preset"):
			sf.apply_preset(Settings.graphics_preset)
			# a method of this world, not a loose lambda holding the snow: the link dies with the world
			# (the lambda stayed linked after leaving a session and printed "Lambda capture was freed")
			Events.settings_changed.connect(_on_snow_settings)
	Game.state_loaded.connect(_on_state_loaded)
	Game.plot_changed.connect(_refresh_plot)
	Game.animals_changed.connect(_sync_animal_nodes)
	Game.vehicles_changed.connect(_sync_vehicle_nodes)
	Game.seats_changed.connect(_on_seats_changed)
	Game.cargo_changed.connect(_on_cargo_changed)
	Game.buildings_changed.connect(_sync_buildings)
	Game.festival_started.connect(func() -> void: start_fireworks(45.0))
	Events.missions_changed.connect(_update_mission_markers)
	Net.peer_registered.connect(_on_peer_registered)
	Net.peer_left.connect(_on_peer_left)
	Events.settings_changed.connect(_apply_quality)
	_apply_quality()
	Ext.lap("snowfall and quality")
	Ext.lap_report()   # --- yard --- "[yard]" lines: where the build time went
	if DisplayServer.get_name() != "headless" and not Settings.cl_bot:
		get_tree().create_timer(2.0).timeout.connect(render_map)
	Events.toast.connect(func(t: String) -> void:
		if "COMPLETE" in t or "FEAST IS READY" in t or "rank up" in t:
			var cam := get_viewport().get_camera_3d()
			if cam:
				play_sfx("jingle", cam.global_position))


func _container(n: String) -> Node3D:
	var c := Node3D.new()
	c.name = n
	add_child(c)
	return c


# ======================================================================== environment
const DAY_FOG := Color(0.62, 0.75, 0.93)
const NIGHT_FOG := Color(0.05, 0.08, 0.20)
const DUSK_FOG := Color(1.0, 0.70, 0.44)
# where the moon hangs (also the direction of the moonlight)
const MOON_ROT := Vector3(-0.62, 0.6, 0.0)
var _fog_density := 0.0013
var _last_moon := -1.0
var _last_aurora := -1.0
var _sky_sun_parked := false


func _build_environment() -> void:
	env = WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	if ResourceLoader.exists("res://shaders/sky/winter_sky.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/sky/winter_sky.gdshader")
		sm.set_shader_parameter("day_zenith", Color(0.22, 0.46, 0.86))
		sm.set_shader_parameter("day_horizon", Color(0.74, 0.85, 0.96))
		sky.sky_material = sm
	else:
		var ps := ProceduralSkyMaterial.new()
		ps.sky_top_color = Color("#8fb6dd")
		ps.sky_horizon_color = Color("#f3e9dc")
		ps.ground_horizon_color = Color("#e8eef5")
		ps.ground_bottom_color = Color("#cfd9e6")
		sky.sky_material = ps
	sky_mat = sky.sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	# ambient light from the sky is refreshed a slice per frame, never all at once
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	if sky_mat is ShaderMaterial:
		(sky_mat as ShaderMaterial).set_shader_parameter("moon_dir", Basis.from_euler(MOON_ROT).z)
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 1.0
	e.ambient_light_energy = 1.0
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# headroom above white: sunlit snow keeps its shading and sparkle instead of clipping to one flat white
	e.tonemap_white = 3.0
	e.tonemap_exposure = 1.0
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	e.fog_light_color = DAY_FOG
	e.fog_density = 0.0010
	e.fog_sky_affect = 0.0
	e.fog_aerial_perspective = 0.35
	# glow: only real lights bloom (lamps, windows, bulbs, sun); threshold and amount follow the time of day
	e.glow_enabled = true
	e.glow_intensity = 0.25
	e.glow_strength = 1.0
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 2.0
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	e.set_glow_level(1, 0.5)
	e.set_glow_level(3, 0.5)
	e.set_glow_level(5, 0.3)
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.12
	env.environment = e
	add_child(env)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 120.0
	sun.shadow_blur = 2.0
	sun.light_energy = 1.2
	sun.light_color = Color("#fff3e0")
	add_child(sun)


## Northern lights: always on the first night, then on roughly four nights out of ten.
## Same answer on every player's screen (it only depends on the day number and the hour).
func _aurora_tonight(h: float) -> float:
	# a night belongs to the day it started on
	var night_id := Game.day if h > 12.0 else Game.day - 1
	var r := fposmod(sin(float(night_id) * 12.9898) * 43758.5453, 1.0)
	var strength := 1.0 if night_id <= 1 else smoothstep(0.45, 0.7, r)
	# rises once it is properly dark, fades before dawn
	var up := smoothstep(19.5, 21.0, h) if h > 12.0 else 1.0 - smoothstep(3.5, 5.5, h)
	return strength * up


## Sun and moon discs, northern lights and the clock that drifts the clouds and twinkles the stars.
func _update_sky_extras(sm: ShaderMaterial, h: float, day_t: float, elev: float, tw: float) -> void:
	if tw < 1.0 or not _sky_sun_parked:
		# after sunset the disc slides under the horizon while the afterglow fades
		var p := lerpf(0.08, 0.75, elev) - 0.3 * tw
		sm.set_shader_parameter("sun_dir", Basis.from_euler(Vector3(-p, lerpf(-1.2, 1.2, day_t), 0.0)).z)
		_sky_sun_parked = tw >= 1.0
	var mv := snappedf(tw, 0.05)
	if absf(mv - _last_moon) > 0.01:
		_last_moon = mv
		sm.set_shader_parameter("moon_vis", mv)
	var au := snappedf(_aurora_tonight(h), 0.05)
	if absf(au - _last_aurora) > 0.01:
		_last_aurora = au
		sm.set_shader_parameter("aurora_amount", au)


func _apply_quality() -> void:
	var q := Settings.graphics_preset
	sun.shadow_enabled = q > 0
	sun.directional_shadow_max_distance = 80.0 if q == 1 else 160.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q < 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = q >= 2
	sun.shadow_blur = 2.0 if q < 2 else 2.4
	env.environment.glow_enabled = q > 0
	env.environment.ssao_enabled = q >= 2
	_fog_density = 0.0013 if q > 0 else 0.0019
	if sky_mat is ShaderMaterial:
		# Low: plain stars and moon, no northern lights, clouds stand still
		(sky_mat as ShaderMaterial).set_shader_parameter("fancy", q > 0)


func _process(delta: float) -> void:
	# the sun, sky and fog follow the game clock, which moves a fraction of a degree a second: ten
	# updates a second look the same as one every picture (about 20 engine calls each time)
	if Settings.graphics_preset > 0 and sky_mat is ShaderMaterial:
		RenderingServer.global_shader_parameter_set("g_sky_time", Time.get_ticks_msec() * 0.001)   # clouds drift every picture
	_dn_t -= delta
	if _dn_t <= 0.0:
		_dn_t = 0.1
		_update_day_night()
		# inside a shop: no snowfall or outdoor haze
		var cam := get_viewport().get_camera_3d()
		var inside := cam != null and StoreInteriors.room_of(cam.global_position) != ""
		if inside != _indoors:
			_indoors = inside
			if _snowfall:
				_snowfall.visible = not inside
			env.environment.fog_enabled = not inside
	_update_fireworks(delta)
	if multiplayer.is_server() and Game.active:
		_animal_sync_t += delta
		for a in animal_nodes.values():
			(a as Animal).host_step(delta)
		if _animal_sync_t >= 0.2 and Net.is_online() and animal_nodes.size() > 0:
			_animal_sync_t = 0.0
			var ids := PackedInt32Array()
			var pos := PackedVector3Array()
			var yaws := PackedFloat32Array()
			for a in animal_nodes.values():
				var an := a as Animal
				ids.append(an.animal_id)
				pos.append(an.position)
				yaws.append(an.rotation.y)
			for id in Net.targets():
				_rpc_animals.rpc_id(id, ids, pos, yaws)


func _update_day_night() -> void:
	var h := Game.hour()
	# sun travels east->west between 6:30 and 18:30
	var day_t := clampf((h - 6.5) / 12.0, 0.0, 1.0)
	var elev := sin(day_t * PI)
	var is_day := h > 6.5 and h < 18.5
	# twilight: 0 at the moment of sunset / sunrise, 1 once the afterglow is gone (45 game minutes),
	# so dusk melts into night instead of switching
	var tw := 0.0
	if not is_day:
		tw = clampf(minf(fposmod(h - 18.5, 24.0), fposmod(6.5 - h, 24.0)) / 0.75, 0.0, 1.0)
	var day_amount := smoothstep(-0.05, 0.25, elev) * (1.0 - tw)
	# golden hour builds over the last two hours of sun and fades through twilight
	var sunset := (1.0 - smoothstep(0.0, 0.5, elev)) * (1.0 - tw)
	if is_day:
		sun.rotation = Vector3(-lerpf(0.08, 0.75, elev), lerpf(-1.2, 1.2, day_t), 0)
		# deep orange near the horizon -> warm white at noon; fades out as the sun reaches the horizon
		sun.light_color = Color(1.0, 0.80, 0.24).lerp(Color(1.0, 0.92, 0.80), smoothstep(0.1, 0.5, elev))
		# a low sun only grazes flat ground, so it gets a little extra strength to still paint the snow gold
		sun.light_energy = lerpf(2.1, 1.2, smoothstep(0.1, 0.5, elev)) * smoothstep(0.0, 0.07, elev)
	else:
		# moonlight fades in through twilight
		sun.rotation = MOON_ROT
		sun.light_color = Color(0.60, 0.72, 1.0)
		sun.light_energy = 0.32 * tw
	var e := env.environment
	# less sky fill at golden hour: the low sun paints the snow gold and the shadows go deep blue
	e.ambient_light_energy = lerpf(1.5, 0.85, day_amount) * (1.0 - 0.6 * sunset)
	# ... and the fill light leans to clean blue instead of the pink of the sunset sky
	e.ambient_light_color = Color(0.40, 0.60, 1.0)
	e.ambient_light_sky_contribution = 1.0 - 0.7 * sunset
	e.tonemap_exposure = lerpf(1.3, 1.05, day_amount)
	e.adjustment_saturation = 1.12 + 0.08 * sunset
	e.fog_light_color = NIGHT_FOG.lerp(DAY_FOG, day_amount).lerp(DUSK_FOG, sunset * 0.45 * maxf(day_amount, 0.3))
	e.fog_density = _fog_density * lerpf(1.0, 0.75, day_amount)
	e.glow_hdr_threshold = lerpf(0.95, 2.0, day_amount)
	e.glow_intensity = lerpf(0.6, 0.25, day_amount)
	if sky_mat is ShaderMaterial:
		# sky radiance is recomputed when these change, so update in steps
		var da := snappedf(day_amount, 0.02)
		var ss := snappedf(sunset, 0.02)
		if absf(da - _last_day) > 0.005 or absf(ss - _last_sunset) > 0.005:
			_last_day = da
			_last_sunset = ss
			(sky_mat as ShaderMaterial).set_shader_parameter("day_amount", da)
			(sky_mat as ShaderMaterial).set_shader_parameter("sunset_amount", ss)
		_update_sky_extras(sky_mat as ShaderMaterial, h, day_t, elev, tw)
	elif sky_mat is ProceduralSkyMaterial:
		var ps := sky_mat as ProceduralSkyMaterial
		ps.sky_top_color = Color("#141a33").lerp(Color("#8fb6dd"), day_amount)
		ps.sky_horizon_color = Color("#2b3157").lerp(Color("#f3e9dc"), day_amount).lerp(Color("#f6b38a"), sunset * 0.6)
		ps.ground_horizon_color = ps.sky_horizon_color
	RenderingServer.global_shader_parameter_set("g_night", clampf(1.0 - smoothstep(0.15, 0.55, day_amount), 0.0, 1.0))
	var night := Game.is_night() or day_amount < 0.3
	# lamps only switch at dusk and dawn: walk the list then, plus a slow re-check for newly built ones
	_lamp_recheck -= 1
	if night != _lamps_on or _lamp_recheck <= 0:
		_lamps_on = night
		_lamp_recheck = 10   # once a second (this runs ten times a second)
		for l in get_tree().get_nodes_in_group("night_light"):
			(l as Light3D).visible = night or l.is_in_group("always_light")


var _lamps_on := false
var _lamp_recheck := 0
var _dn_t := 0.0


# ======================================================================== state / spawning
func _on_snow_settings() -> void:
	if is_instance_valid(_snowfall) and _snowfall.has_method("apply_preset"):
		_snowfall.call("apply_preset", Settings.graphics_preset)


func _on_state_loaded() -> void:
	for i in plot_nodes.size():
		_refresh_plot(i)
	_sync_animal_nodes()
	_sync_vehicle_nodes()
	for vname in Game.seats:
		_on_seats_changed(vname)
	for vname in Game.cargo:
		_on_cargo_changed(vname)
	_update_mission_markers()
	_sync_buildings()


func _on_peer_registered(id: int) -> void:
	if not multiplayer.is_server():
		return
	var p: Dictionary = Net.players.get(id, {})
	var spawn := _spawn_point(id)
	_spawn_player(id, p.get("name", "Rancher"), p.get("appearance", {}), spawn)
	if Net.is_online() and id != 1:
		# tell everyone else about the new player, and tell the new player about everyone
		for other in Net.players:
			if other == id:
				continue
			var op: Node3D = players_root.get_node_or_null(str(other))
			var opos := op.global_position if op else _spawn_point(other)
			_rpc_spawn_player.rpc_id(id, other, Net.players[other].name, Net.players[other].appearance, opos)
		_rpc_spawn_player.rpc(id, p.get("name", "Rancher"), p.get("appearance", {}), spawn)


func _spawn_point(id: int) -> Vector3:
	var a := float(id % 10) / 10.0 * TAU
	return RanchSpots.SPAWN + Vector3(cos(a) * 3.0, 0.3, sin(a) * 3.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_spawn_player(id: int, pname: String, app: Variant, pos: Vector3) -> void:
	_spawn_player(id, pname, Settings.sanitize_appearance(app), pos)


func _spawn_player(id: int, pname: String, app: Dictionary, pos: Vector3) -> void:
	if players_root.has_node(str(id)):
		return
	var p := Player.new()
	var local := id == Net.my_id()
	players_root.add_child(p)
	p.setup(id, pname, app if not local else Settings.appearance, local)
	p.global_position = pos
	p._on_seats_changed("")
	if local:
		p.rotation.y = PI * 0.5
		p._yaw = p.rotation.y  # camera starts behind the player, looking at the ranch house + barn
		Events.local_player_spawned.emit(p)
		Net.mark_ready()
		if Settings.cl_flow:
			var ft: Node = load("res://scripts/flow_test.gd").new()
			p.add_child(ft)
	print("[world] spawned player %d (%s)%s" % [id, pname, " local" if local else ""])
	if not Net.is_online() or multiplayer.is_server():
		Game.restore_backpack(id)
	if not local:
		Events.toast.emit("%s joined the ranch!" % pname)


func _on_peer_left(id: int) -> void:
	var p := players_root.get_node_or_null(str(id))
	if p:
		Events.toast.emit("%s left." % (p as Player).display_name)
		p.queue_free()


func apply_appearance(id: int, app: Dictionary) -> void:
	var p := players_root.get_node_or_null(str(id)) as Player
	if p:
		p.set_appearance(app)


func local_player() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


# ---------------------------------------------------------------- vehicles
func _sync_vehicle_nodes() -> void:
	for v in Game.vehicles:
		if vehicles_root.has_node(String(v.name)):
			continue
		var car: Vehicle = HaulExt.new_node(String(v.type)) if HaulExt.ON and HaulDefs.is_towed(String(v.type)) else PlanesExt.make_vehicle(String(v.type))   # --- haul seat --- a trailer hangs on a car's tow ball, a wheelbarrow goes with its pusher; --- planes seat --- an aircraft row gets a Plane
		vehicles_root.add_child(car)
		var xf := Transform3D(Basis(Vector3.UP, float(v.yaw)), Vector3(float(v.x), float(v.y), float(v.z)))
		car.setup(String(v.name), String(v.type), Color(String(v.color)), xf, float(v.get("fuel", 1.0)))
		if v.get("up") is Dictionary and not (v.up as Dictionary).is_empty():
			car.apply_upgrades(v.up)


func get_vehicle(vname: String) -> Vehicle:
	if vehicles_root == null or not is_instance_valid(vehicles_root):   # asked while the world is still being built (the load in a saved pickup's bed): a release build crashed here
		return null
	return vehicles_root.get_node_or_null(vname) as Vehicle


func set_vehicle_fuel(vname: String, f: float) -> void:
	var v := get_vehicle(vname)
	if v:
		v.fuel = f
	if Net.is_online() and multiplayer.is_server():
		_rpc_fuel.rpc(vname, f)


@rpc("authority", "call_remote", "reliable")
func _rpc_fuel(vname: String, f: float) -> void:
	var v := get_vehicle(vname)
	if v:
		v.fuel = clampf(f, 0.0, 1.0)


## Render a top-down picture of the whole valley once, for the map screen (M).
func render_map() -> void:
	if not is_inside_tree():
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(2048, 2048)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = MapScreen.EXTENT * 2.0
	cam.near = 1.0
	cam.far = 800.0
	cam.cull_mask = 0xFFFFF & ~(1 << 19)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#e9eef5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.9
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.25
	env.adjustment_contrast = 1.1
	cam.environment = env
	vp.add_child(cam)
	cam.position = Vector3(0, 400, 0)
	cam.rotation = Vector3(-PI * 0.5, 0, 0)
	cam.current = true
	var hidden: Array = []
	for n in get_children():
		if n is GPUParticles3D and n.visible:
			n.visible = false
			hidden.append(n)
	# lift draw-distance limits so the whole valley shows on the map
	var ranged: Array = []
	_collect_ranged(self, ranged)
	for g in ranged:
		g[0].visibility_range_end = 0.0
	# roofs without snow read much better from above
	RenderingServer.global_shader_parameter_set("g_snow", 0.15)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	RenderingServer.global_shader_parameter_set("g_snow", 0.85)
	for g in ranged:
		if is_instance_valid(g[0]):
			g[0].visibility_range_end = g[1]
	for n in hidden:
		if is_instance_valid(n):
			n.visible = true
	var img := vp.get_texture().get_image()
	if img and not img.is_empty():
		img.generate_mipmaps()
		map_texture = ImageTexture.create_from_image(img)
		if Settings.cl_shot != "":
			img.save_png("res://shots/%s_map_render.png" % Settings.cl_shot)
	vp.queue_free()


func _collect_ranged(n: Node, out: Array) -> void:
	if n is GeometryInstance3D and (n as GeometryInstance3D).visibility_range_end > 0.0 and not (n is Label3D):
		out.append([n, (n as GeometryInstance3D).visibility_range_end])
	for c in n.get_children():
		_collect_ranged(c, out)


func tow_vehicle(vname: String, spot: Vector3, yaw: float) -> void:
	var car := get_vehicle(vname)
	if car == null:
		return
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), spot)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.upside_t = 0.0


func capture_vehicle_positions() -> void:
	for v in Game.vehicles:
		var car := get_vehicle(String(v.name))
		if car:
			v.x = car.global_position.x
			v.y = car.global_position.y + 0.3
			v.z = car.global_position.z
			v.yaw = car.global_rotation.y
			v.fuel = car.fuel


func _on_seats_changed(vname: String) -> void:
	var v := get_vehicle(vname)
	if v:
		v.on_seats_changed()
	for p in players_root.get_children():
		(p as Player)._on_seats_changed(vname)


func _on_cargo_changed(vname: String) -> void:
	var v := get_vehicle(vname)
	if v:
		v.set_cargo_visual(int(Game.cargo.get(vname, 0)), [] if ItemsExt.ON else Game.goods.get(vname, []))   # --- items seat --- crates are drawn with the other items (ItemsBed)


var _pallets: Dictionary = {}   # shop -> Node3D holding the crate visuals


func _build_pallets() -> void:
	for shop in Defs.SHOPS:
		if Defs.SHOPS[shop].get("sells", []).is_empty() or not MapBuilder.SHOP_SPOTS.has(shop):
			continue
		var pp := Defs.pallet_pos(shop)
		pp.y = MapBuilder.height(pp.x, pp.z)
		var root := Node3D.new()
		root.name = "Pallet_" + shop
		add_child(root)
		root.position = pp
		var base := Props.box(Vector3(2.0, 0.16, 1.6), Color("#a0703f"), Vector3(0, 0.08, 0), root, 0.4)
		base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var crates := Node3D.new()
		crates.name = "Crates"
		root.add_child(crates)
		_pallets[shop] = crates
	Game.stock_changed.connect(_refresh_pallets)
	_refresh_pallets()


## Crates on each pallet show roughly how much stock is left today.
func _refresh_pallets() -> void:
	for shop in _pallets:
		var crates: Node3D = _pallets[shop]
		for c in crates.get_children():
			c.queue_free()
		var left := 0
		var full := 0
		for it in (Game.stock.get(shop, {}) as Dictionary):
			left += int(Game.stock[shop][it])
			full += Defs.stock_size(it)
		var n := 0 if full == 0 else int(ceil(6.0 * float(left) / float(full)))
		var items: Array = Defs.SHOPS[shop].get("sells", [])
		for i in n:
			var cr := Props.goods_crate(String(items[i % items.size()]) if not items.is_empty() else "")
			crates.add_child(cr)
			cr.position = Vector3((float(i % 3) - 1.0) * 0.6, 0.32, (float(i / 3) - 0.5) * 0.7)
			cr.rotation.y = float(i) * 0.4


func vehicle_zone_prompt(p: Player) -> String:
	if p.seat_index != 0 or p.seat_vehicle == null:
		return ""
	if HaulExt.ON:   # --- haul seat --- backed up to a trailer's hook: E hitches it
		var haul_line := HaulExt.drive_prompt(p)
		if haul_line != "":
			return haul_line
	var pos: Vector3 = (p.seat_vehicle as Node3D).global_position
	var fuel := (p.seat_vehicle as Vehicle).fuel
	for gsp in MapBuilder.GAS_SPOTS:
		if Vector2(pos.x, pos.z).distance_to(Vector2(gsp.x, gsp.z)) < 10.0 and fuel < 0.95 and Game.wallet >= int((1.0 - fuel) * 6000.0):
			return "E: Refuel (%d%%)" % int(fuel * 100.0)
	if pos.distance_to(MapBuilder.TREE_DROP) < 12.0 and int(Game.cargo.get(String(p.seat_vehicle.name), 0)) > 0 and Game.missions.get("tree_rush", {}).get("state", "") == "active":
		return "E: Deliver trees!"
	var vname := String(p.seat_vehicle.name)
	var crates: Array = Game.goods.get(vname, [])
	# at the ranch barn: unload what you bought / pack produce for market
	if pos.distance_to(MapBuilder.STORAGE_POS) < 14.0:
		var bought := 0
		for b in crates:
			var g := Defs.parse_goods(b)
			if g[0] != "" and not (Defs.ITEMS[g[0]].kind in ["produce", "fish"]):
				bought += 1
		if bought > 0:
			return "E: Unload %d crate%s into the ranch storage" % [crates.size(), "" if crates.size() == 1 else "s"]
		if ItemsExt.ON and ItemsExt.storable_load(vname) > 0:   # --- items seat --- loose planks, stone, feed ... on the bed
			return "E: Unload %d things from the bed into the ranch storage" % ItemsExt.storable_load(vname)
		if Game.cargo_used(vname) < Game._cargo_cap(vname):
			for item in Game.inventory:
				if Defs.ITEMS.has(item) and Defs.ITEMS[item].kind in ["produce", "fish"] and item != "xmas_tree" and int(Game.inventory[item]) > 0:
					return "E: Pack produce for market (%d/%d)" % [Game.cargo_used(vname), Game._cargo_cap(vname)]
	# at a store that buys some of the crates you brought
	if not crates.is_empty():
		for shop in MapBuilder.SHOP_SPOTS:
			if not Defs.SHOPS.has(shop):
				continue
			var sp: Array = MapBuilder.SHOP_SPOTS[shop]
			if Vector2(pos.x, pos.z).distance_to(Vector2(sp[0], sp[1])) < 30.0:
				var buys: Array = Defs.SHOPS[shop].get("buys", [])
				var n := 0
				for b in crates:
					if buys.has(Defs.parse_goods(b)[0]):
						n += 1
				if n > 0:
					return "E: Sell %d crate%s to %s" % [n, "" if n == 1 else "s", Defs.SHOPS[shop].name]
	return ""


func vehicle_zone_interact(p: Player) -> bool:
	var pr := vehicle_zone_prompt(p)
	if HaulExt.ON and pr != "" and pr == HaulExt.drive_prompt(p) and HaulExt.drive_use(p):   # --- haul seat --- hitch, sell on the pad, restore at the garage
		return true
	if pr.begins_with("E: Refuel"):
		Game.request("refuel", [String(p.seat_vehicle.name)])
		return true
	if pr.begins_with("E: Deliver trees"):
		Game.request("mission", ["tree_rush", "deliver"])
		return true
	if pr.begins_with("E: Unload"):
		Game.request("unload_storage", [String(p.seat_vehicle.name)])
		play_sfx("pop", MapBuilder.STORAGE_POS)
		return true
	if pr.begins_with("E: Pack produce"):
		Game.request("load_produce", [String(p.seat_vehicle.name)])
		play_sfx("pop", MapBuilder.STORAGE_POS)
		return true
	if pr.begins_with("E: Sell"):
		var pos: Vector3 = (p.seat_vehicle as Node3D).global_position
		for shop in MapBuilder.SHOP_SPOTS:
			var sp: Array = MapBuilder.SHOP_SPOTS[shop]
			if Defs.SHOPS.has(shop) and Vector2(pos.x, pos.z).distance_to(Vector2(sp[0], sp[1])) < 30.0 and pr.ends_with(Defs.SHOPS[shop].name):
				Game.request("sell_cargo", [shop])
				play_sfx("cash", pos)
				return true
	return false


# ---------------------------------------------------------------- animals
func _pen_for(type: String) -> Rect2:
	return MapBuilder.PENS.get(Game.pen_of(type), MapBuilder.PENS.chicken)


func _sync_animal_nodes() -> void:
	var seen := {}
	for a in Game.animals:
		var id := int(a.id)
		# --- farm seat --- an animal walks in the yard of its house or in the market yard; in a crate or on
		# Bramble's truck it is not in the world at all
		var place: Dictionary = FarmExt.place_of(a)
		if place.is_empty():
			continue
		seen[id] = true
		var node: Animal = animal_nodes.get(id)
		var pen: Rect2 = place.rect
		if node == null:
			node = Animal.new()
			var start := Vector3(randf_range(pen.position.x + 1, pen.end.x - 1), 0, randf_range(pen.position.y + 1, pen.end.y - 1))
			animals_root.add_child(node)
			node.setup(id, String(a.type), pen, start)
			node.set_place(String(place.key), pen, place.eat, false)
			animal_nodes[id] = node
		elif node.place_key != String(place.key):
			# --- farm seat --- an animal on a rope walks into its new place (no jump), and off it the same way
			node.set_place(String(place.key), pen, place.eat, bool(place.get("jump", true)) and not node.place_key.begins_with("lead:"))
		node.update_state(a)
	for id in animal_nodes.keys():
		if not seen.has(id):
			(animal_nodes[id] as Node).queue_free()
			animal_nodes.erase(id)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_animals(ids: PackedInt32Array, pos: PackedVector3Array, yaws: PackedFloat32Array) -> void:
	for i in mini(ids.size(), mini(pos.size(), yaws.size())):
		var a: Animal = animal_nodes.get(ids[i])
		if a:
			a.net_target = pos[i]
			a.net_yaw = yaws[i]


# ======================================================================== farm plots
func plot_position(i: int) -> Vector3:
	return RanchSpots.plot(i)


func _build_plots() -> void:
	for i in Game.PLOT_COUNT:
		var n := Node3D.new()
		n.name = "Plot%d" % i
		plots_root.add_child(n)
		n.position = plot_position(i)
		var it := Interactable.make(n, n.position + Vector3(0, 0.3, 0), 1.5 if i < 24 else 2.2,
			func(p: Node) -> String: return _plot_prompt(i, p),
			func(p: Node) -> void: _plot_action(i, p), "Use")
		plot_nodes.append(n)
		_refresh_plot(i)


func selected_seed() -> String:
	return Defs.SEED_ORDER[seed_index % Defs.SEED_ORDER.size()]


func cycle_seed() -> void:
	seed_index = (seed_index + 1) % Defs.SEED_ORDER.size()
	var s := selected_seed()
	Events.toast.emit("Selected: %s (you have %d)" % [Defs.item_name(s), int(Game.inventory.get(s, 0))])


## The tree lot only grows pine saplings; the fields use the seed picked with Q.
func _seed_for_plot(i: int) -> String:
	return "seed_xmas_tree" if i >= Game.TREE_LOT_FIRST else selected_seed()


## What a feed trough says: which pen it feeds, and where feed comes from when there is none.
func _trough_prompt(pen_id: String, fed: bool) -> String:
	var nm := Game.pen_name(pen_id)
	if fed:
		return "The %s trough is full" % nm
	var feed := int(Game.inventory.get("feed", 0))
	if feed <= 0:
		return "The %s trough is empty - buy animal feed at Bramble Livestock & Feed" % nm
	return "E: Fill the %s trough (feed: %d)" % [nm, feed]


func _plot_prompt(i: int, p: Node) -> String:
	if i >= Game.plots.size():
		return ""
	var pl: Dictionary = Game.plots[i]
	if p.carrying != "":
		return ""
	if StartExt.overgrown(i):   # --- start seat --- the run-down ranch's field is under bramble first
		return StartExt.clear_prompt(i)
	if not pl.t:
		return "E: Till soil"
	if pl.c == "":
		var s := _seed_for_plot(i)
		if i >= Game.TREE_LOT_FIRST:
			return "E: Plant a pine sapling (%d)" % int(Game.inventory.get(s, 0))
		return "E: Plant %s (%d)   Q: hold for seeds" % [Defs.item_name(s).to_lower(), int(Game.inventory.get(s, 0))]   # --- ui2 seat ---
	var crop: Dictionary = Defs.CROPS[pl.c]
	if int(pl.s) >= 3:
		return "E: Cut down the Christmas tree" if pl.c == "xmas_tree" else "E: Harvest %s" % Defs.count_text(crop.item, int(crop.yield))
	if pl.c != "xmas_tree" and not pl.w:
		return "E: Water the %s" % String(crop.name).to_lower()
	return "%s growing... (%s)" % [crop.name, ["just sprouted", "half grown", "almost ready"][clampi(int(pl.s), 0, 2)]]


func _plot_action(i: int, p: Node) -> void:
	var pl: Dictionary = Game.plots[i]
	var tool := ""
	if StartExt.overgrown(i):   # --- start seat --- three spade presses clear a plot of bramble
		Game.request("start_clear", [i])
		tool = "hoe"
	elif not pl.t:
		Game.request("till", [i])
		Settings.tutorial_event("till")
		tool = "hoe"
	elif pl.c == "":
		Game.request("plant", [i, _seed_for_plot(i)])
		Settings.tutorial_event("plant")
		tool = "seed_pouch"
	elif int(pl.s) >= 3:
		Game.request("harvest", [i])
		tool = "axe" if pl.c == "xmas_tree" else ""
	elif not pl.w and pl.c != "xmas_tree":
		Game.request("water", [i])
		Settings.tutorial_event("water")
		spawn_puff(plot_nodes[i].global_position + Vector3(0, 0.5, 0), Color("#7fb8e6"), 0.4)
		tool = "watering_can"
	if p and p.has_method("use_tool"):
		p.use_tool(tool)
	elif p and p.rig:
		p.rig.play_emote("wave")
	play_sfx("pop", plot_nodes[i].global_position)


var _plot_look: Dictionary = {}   # plot index -> what was last drawn there ("-" bare, "carrot:1" ...)


## A crop that was just planted or has grown a stage swells up with a small bounce instead of
## being swapped in one frame. Redraws for other reasons (watering, joining a game) stay still.
func _grow_pop(i: int, m: Node3D, look: String) -> void:
	var before := String(_plot_look.get(i, ""))
	_plot_look[i] = look
	if before == "" or before == look or not is_inside_tree():
		return
	var full := m.scale
	m.scale = full * 0.6
	var tw := m.create_tween()
	tw.tween_interval(float(i % 12) * 0.012)   # a whole field grows as a little wave
	tw.tween_property(m, "scale", full * 1.14, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "scale", full, 0.12).set_trans(Tween.TRANS_SINE)


func _refresh_plot(i: int) -> void:
	if i < 0 or i >= plot_nodes.size() or i >= Game.plots.size():
		return
	var n: Node3D = plot_nodes[i]
	for c in n.get_children():
		if c.name != "Use":
			c.queue_free()
	var pl: Dictionary = Game.plots[i]
	if pl.c == "":
		_plot_look[i] = "-"
	if not pl.t:
		var patch_box := Props.box(Vector3(2.1, 0.04, 2.1), Color("#b49a80"), Vector3(0, 0.06, 0), n, 0.35)
		patch_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if pl.t:
		var soil := Props.load_model("res://assets/models/crops/soil_plot%s.glb" % ("_wet" if pl.w and pl.c != "" else ""), 2.2 if i < 24 else 2.8, 0.5)
		if soil == null:
			soil = Props.box(Vector3(2.2, 0.12, 2.2), Color("#6b4f3a") if not pl.w else Color("#4e3828"), Vector3(0, 0.06, 0), n, 0.4)
		else:
			n.add_child(soil)
	if pl.c != "":
		var stage := clampi(int(pl.s), 0, 3)
		var path := "res://assets/models/crops/%s_%d.glb" % [pl.c, stage]
		var sc := 1.4 if pl.c != "xmas_tree" else 1.6
		var m := Props.load_model(path, sc, 0.5)
		if m:
			n.add_child(m)
			m.rotation.y = float(i) * 1.3
			_grow_pop(i, m, "%s:%d" % [pl.c, stage])
		else:
			var h := 0.15 + stage * 0.2
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0 if pl.c == "xmas_tree" else 0.3
			cm.bottom_radius = 0.2 + stage * 0.15
			cm.height = h * (4.0 if pl.c == "xmas_tree" else 1.0)
			cone.mesh = cm
			cone.material_override = Toon.mat(Color("#3f8f4f"), 0.3)
			cone.position.y = cm.height * 0.5
			n.add_child(cone)
		if pl.c != "xmas_tree" and not pl.w and stage < 3:
			var drop := Label3D.new()
			drop.text = "💧"
			drop.text = "~"
			drop.font_size = 80
			drop.modulate = Color("#4aa3df")
			drop.outline_size = 10
			drop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			drop.position = Vector3(0, 1.2, 0)
			drop.pixel_size = 0.006
			n.add_child(drop)
		if stage >= 3:
			var ready := Label3D.new()
			ready.text = "!"
			ready.font_size = 90
			ready.modulate = Color("#f1c40f")
			ready.outline_size = 14
			ready.outline_modulate = Color("#5a3a10")
			ready.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			ready.position = Vector3(0, 2.6 if pl.c == "xmas_tree" else 1.3, 0)
			ready.pixel_size = 0.006
			n.add_child(ready)


# ======================================================================== ranch / shops / npcs
## A camp bed on a small deck in front of the ranch house (loops seat), so "E: Sleep" points at a bed
## and not at a bare wall. Plain boxes in the shared toon look; a real bedroom can replace it later.
func _build_porch_bed() -> void:
	var r := Node3D.new()
	r.name = "PorchBed"
	add_child(r)
	r.position = MapBuilder.BED_POS
	var wood := Color("#6b4a32")
	Props.box(Vector3(4.2, 0.1, 3.4), Color("#8a6a4a"), Vector3(0.6, 0.05, 0), r, 0.0)        # deck
	Props.box(Vector3(1.15, 0.28, 2.1), wood, Vector3(-0.7, 0.3, 0), r, 0.0)                    # frame
	Props.box(Vector3(1.05, 0.16, 2.0), Color("#efe6d6"), Vector3(-0.7, 0.52, 0), r, 0.0)      # mattress
	Props.box(Vector3(1.09, 0.1, 1.25), Color("#a8323a"), Vector3(-0.7, 0.62, 0.36), r, 0.0)   # quilt
	Props.box(Vector3(1.09, 0.1, 0.16), Color("#efe6d6"), Vector3(-0.7, 0.63, -0.3), r, 0.0)   # quilt fold
	Props.box(Vector3(0.7, 0.13, 0.4), Color("#ffffff"), Vector3(-0.7, 0.66, -0.7), r, 0.0)    # pillow
	Props.box(Vector3(1.15, 0.85, 0.1), wood, Vector3(-0.7, 0.58, -1.08), r, 0.0)               # headboard
	Props.box(Vector3(1.15, 0.45, 0.1), wood, Vector3(-0.7, 0.38, 1.08), r, 0.0)                # footboard
	Props.collider_box(Vector3(1.15, 0.6, 2.2), Transform3D(Basis(), MapBuilder.BED_POS + Vector3(-0.7, 0.3, 0)), self)


func _build_ranch_interactables() -> void:
	# bed
	_build_porch_bed()
	Interactable.make(self, MapBuilder.BED_POS + Vector3(0, 0.5, 0), 3.0,
		func(p: Node) -> String: return "E: Sleep in the camp bed (skip the night when everyone is in bed)" if p.carrying == "" else "",
		func(p: Node) -> void: (p as Player).go_to_sleep(MapBuilder.BED_POS + Vector3(2, 0.2, 0)), "Bed")
	# fridge / pantry in the ranch house
	Interactable.make(self, MapBuilder.BED_POS + Vector3(2.0, 0.5, 4.0), 2.6,
		func(p: Node) -> String: return "E: Eat a snack from the ranch storage" if p.carrying == "" else "",
		func(_p: Node) -> void: Game.request("eat_snack"), "Fridge")
	# ranch stand
	var stand := Props.load_model("res://assets/models/props/ranch_stand.glb", 1.3, 1.0)
	if stand:
		add_child(stand)
		stand.position = MapBuilder.STAND_POS
		stand.rotation.y = -PI * 0.5
	else:
		Props.box(Vector3(3, 1.0, 1.4), Color("#a0703f"), MapBuilder.STAND_POS + Vector3(0, 0.5, 0), self)
		Props.box(Vector3(3.4, 0.15, 1.8), Color("#e74c3c"), MapBuilder.STAND_POS + Vector3(0, 2.4, 0), self)
	Props.collider_box(Vector3(1.4, 1.2, 3.0), Transform3D(Basis(), MapBuilder.STAND_POS + Vector3(0, 0.6, 0)), self)
	Interactable.make(self, MapBuilder.STAND_POS + Vector3(2.0, 0.5, 0), 3.2,
		func(p: Node) -> String:
			if p.carrying == "xmas_tree":
				return "E: Sell the Christmas tree (%s, 60%% price)" % Defs.money(int(round(int(Defs.ITEMS.xmas_tree.sell) * 0.6)))
			if String(p.carrying).begins_with("goods:"):
				if not Defs.SHOPS.stand.buys.has(Defs.parse_goods(p.carrying)[0]):
					return "The stand doesn't buy %s: put them into the ranch storage" % Defs.plural_name(Defs.parse_goods(p.carrying)[0])
				return "E: Sell %s at the stand (60%% price)" % Defs.crate_text(p.carrying, "the")
			if p.carrying == "gift_sack":
				return ""
			return "E: Sell all stored produce at your Ranch Stand (60% price, stores in town pay full)",
		func(p: Node) -> void:
			if String(p.carrying).begins_with("goods:") and not Defs.SHOPS.stand.buys.has(Defs.parse_goods(p.carrying)[0]):
				return
			if p.carrying == "xmas_tree" or String(p.carrying).begins_with("goods:"):
				Game.request("sell_carried", ["stand"])
			else:
				Game.request("sell_all", ["stand"])
			Settings.tutorial_event("sell")
			play_sfx("cash", MapBuilder.STAND_POS), "Stand")
	# store delivery pallets: filled at 04:00 every morning, and very tempting...
	if not Settings.cl_yard:   # --- yard --- the test world has no stores to stand pallets beside
		_build_pallets()
	# ranch storage at the barn doors: unload bought goods here, pack produce for market
	MapBuilder._sign(self, MapBuilder.STORAGE_POS + Vector3(2.5, 0, -6.5), "RANCH STORAGE\npark here to unload / pack produce", -PI * 0.5, 1.0, 2.6)
	var pallet := Props.box(Vector3(3.2, 0.2, 3.2), Color("#a0703f"), MapBuilder.STORAGE_POS + Vector3(-1.5, 0.1, 0), self, 0.5)
	pallet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Interactable.make(self, MapBuilder.STORAGE_POS + Vector3(-1.5, 0.6, 0), 3.4,
		func(p: Node) -> String:
			var c: String = p.carrying
			if c.begins_with("goods:"):
				return "E: Put %s into the ranch storage" % Defs.crate_text(c, "the")
			if c.begins_with("item:") and ItemsExt.storable(String(ItemsCarry.parsed(c)[0])) != "":   # --- items seat --- planks, stone, feed ... carried to the barn
				return "E: Put %s into the ranch storage" % ItemsDefs.carry_text(c)
			return "",
		func(p: Node) -> void:
			if String(p.carrying).begins_with("item:"):   # --- items seat ---
				Game.request("items_store")
				play_sfx("pop", MapBuilder.STORAGE_POS)
			if String(p.carrying).begins_with("goods:"):
				Game.request("store_carry")
				play_sfx("pop", MapBuilder.STORAGE_POS), "Storage")
	# troughs
	for pen in MapBuilder.PENS:
		var rect: Rect2 = MapBuilder.PENS[pen]
		var tp := Vector3(rect.position.x + 2.0, 0, rect.position.y + 1.4)
		var tr := Props.load_model("res://assets/models/props/feed_trough.glb", 1.0, 1.0)
		if tr:
			tr.name = "PenTrough_" + String(pen)   # --- start seat --- (a run-down ranch has no pens: taken away)
			add_child(tr)
			tr.position = tp
		else:
			Props.box(Vector3(1.6, 0.5, 0.6), Color("#8b5a2b"), tp + Vector3(0, 0.25, 0), self).name = "PenTrough_" + String(pen)
		var pen_id: String = pen
		Interactable.make(self, Vector3(rect.position.x + 2.0, 0.5, rect.position.y - 0.6), 2.4,
			func(_p: Node) -> String:
				var fed: bool = Game.troughs.get(pen_id, 0.0) > Game.abs_hours() + 6.0
				return _trough_prompt(pen_id, fed),
			func(_p: Node) -> void:
				Game.request("feed", [pen_id])
				if _p and _p.has_method("use_tool"):
					_p.use_tool("feed_bucket")
				Settings.tutorial_event("feed"), "Trough_" + pen_id)
	var coop := Props.load_model("res://assets/models/props/chicken_coop.glb", 1.2, 1.0)
	if coop:
		coop.name = "OldCoopProp"   # --- start seat --- (the run-down start takes it away)
		add_child(coop)
		var cr: Rect2 = MapBuilder.PENS.chicken
		coop.position = Vector3(cr.end.x - 2.5, 0, cr.end.y - 2.5)
	for i in 5:
		var hb := Props.load_model("res://assets/models/props/hay_bale.glb", 1.2, 1.0)
		if hb:
			add_child(hb)
			hb.position = MapBuilder.BARN_POS + Vector3(8, 0, -6 + i * 1.6) if not RanchSpots.V2 else RanchSpots.HAY + Vector3((i % 3) * 1.7, 0.0, (i % 2) * 0.2 + (1.3 if i >= 3 else 0.0))
			# --- start seat --- side by side on the ground they stand on (the new map's surface), none stacked in the air
			hb.position.y = MapPlan.surface_height(hb.position.x, hb.position.z) if MapPlan.on() else MapBuilder.height(hb.position.x, hb.position.z)


func _build_shops() -> void:
	for id in ["general", "diner", "livestock", "clothes", "bank", "dealer", "hardware", "market", "clinic", "garage"]:
		var spot: Array = MapBuilder.SHOP_SPOTS[id]
		var shop_id: String = id
		var pos := Vector3(spot[0], MapBuilder.height(spot[0], spot[1]) + 0.8, spot[1])   # --- map seat --- on the ground of either map
		if shop_id in StoreInteriors.WALK_IN:
			Interactable.make(self, pos, 3.5,
				func(_p: Node) -> String: return "E: Go inside %s" % Defs.SHOPS[shop_id].name,
				func(p: Node) -> void:
					StoreInteriors.enter(p as Node3D, shop_id)
					play_sfx("jingle", pos), "Shop_" + id)
			continue
		Interactable.make(self, pos, 3.5,
			func(p: Node) -> String:
				if shop_id == "livestock" and p.carrying != "":
					return ""
				return "E: Enter %s" % Defs.SHOPS[shop_id].name,
			func(_p: Node) -> void: Events.open_shop.emit(shop_id), "Shop_" + id)


func _make_npc(npc_name: String, app: Dictionary, pos: Vector3, yaw: float) -> Node3D:
	if MapPlan.on() and pos.y == 0.0:   # --- map seat --- on the new map the town is not at height 0
		pos.y = MapBuilder.height(pos.x, pos.z)
	if not app.has("char"):
		app = app.duplicate()
		app["char"] = {"Mayor Mabel": "king", "Coach Comet": "swat", "Chef Pierre": "beach"}.get(npc_name, HumanBody.PEOPLE[absi(hash(npc_name)) % HumanBody.PEOPLE.size()])
	var root := Node3D.new()
	root.name = "NPC_" + npc_name.replace(" ", "_")
	add_child(root)
	root.position = pos
	root.rotation.y = yaw
	var rig := CharacterRig.new()
	rig.rotation.y = PI
	root.add_child(rig)
	rig.build(app)
	var lbl: Label3D = preload("res://scripts/ui/ui_kit.gd").label3d(npc_name, 0.17, 18.0)   # --- art seat --- the kit's world label
	lbl.position = Vector3(0, 1.9, 0)
	root.add_child(lbl)
	var mark := Label3D.new()
	mark.name = "Mark"
	mark.text = "!"
	mark.font_size = 120
	mark.outline_size = 20
	mark.pixel_size = 0.006
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.position = Vector3(0, 2.35, 0)
	mark.modulate = Color("#f1c40f")
	mark.outline_modulate = Color("#6b3b00")
	root.add_child(mark)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.5
	cs.shape = cap
	cs.position.y = 0.75
	sb.add_child(cs)
	root.add_child(sb)
	root.set_meta("rig", rig)
	return root


var npc_mayor: Node3D
var npc_post: Node3D


func _build_npcs() -> void:
	npc_mayor = _make_npc("Mayor Mabel", {"body": 1, "skin": "#f6c9a2", "hair": "bun", "hair_color": "#9b9b9b", "shirt": "#8e44ad", "pants": "#34495e", "shoes": "#2d3436", "hat": "santa", "hat_color": "#c0392b", "glasses": true, "scarf": true, "top": "sweater"}, MapBuilder.PLAZA + Vector3(-4, 0, -2), PI)
	Interactable.make(self, npc_mayor.position + Vector3(0, 0.8, 0), 3.0,
		func(_p: Node) -> String:
			var m: Dictionary = Game.missions.get("tree_rush", {})
			if m.get("state", "") == "active":
				return "Mayor Mabel: \"%d/%d trees so far! Hurry!\"" % [int(m.delivered), int(m.target)]
			return "E: Talk to Mayor Mabel (mission: Tree Rush)",
		func(_p: Node) -> void:
			if Game.missions.get("tree_rush", {}).get("state", "") != "active":
				Events.big_message.emit("Tree Rush", "\"Our square needs 3 Christmas trees before closing! Cut them at your ranch's tree lot, load them on a car and bring them here.\"")
				Game.request("mission", ["tree_rush", "start"]), "Talk_Mayor")
	Interactable.make(self, MapBuilder.TREE_DROP + Vector3(0, 0.8, 0), 5.0,
		func(p: Node) -> String:
			if p.carrying == "xmas_tree" and Game.missions.get("tree_rush", {}).get("state", "") == "active":
				return "E: Deliver the tree!"
			return "",
		func(_p: Node) -> void: Game.request("mission", ["tree_rush", "deliver"]), "TreeDrop")
	var post: Array = MapBuilder.SHOP_SPOTS_TODAY.post   # --- rh1 seat --- today's numbers, carried onto the pad on the new map
	var pip_at := MapPlan.from_today("post", Vector3(post[0] + 2.5, 0, post[1] + 1.5))
	npc_post = _make_npc("Postmaster Pip", {"body": 0, "skin": "#c68456", "hair": "short", "hair_color": "#2b2016", "shirt": "#2980b9", "pants": "#2c3e50", "shoes": "#2d3436", "hat": "cap", "hat_color": "#2c3e50", "facial": "mustache_handlebar", "top": "tee_overalls"}, pip_at, MapPlan.rehouse_xf("post").basis.get_euler().y)
	Interactable.make(self, npc_post.position + Vector3(0, 0.8, 0), 3.0,
		func(p: Node) -> String:
			var m: Dictionary = Game.missions.get("gift_run", {})
			if m.get("state", "") == "active":
				if p.carrying == "":
					return "E: Grab a gift sack (%d mailboxes left)" % (m.left as Array).size()
				if p.carrying == "gift_sack":
					return "Pip: \"Follow the glowing mailboxes!\""
				return "Pip: \"Put down what you're holding (X) and I'll give you a sack!\""
			return "E: Talk to Postmaster Pip (mission: Gift Run)",
		func(p: Node) -> void:
			if Game.missions.get("gift_run", {}).get("state", "") != "active":
				Events.big_message.emit("Gift Run", "\"The sleigh broke down! Take this sack and deliver presents to every glowing mailbox before the clock runs out. Split up with your friends!\"")
			Game.request("mission", ["gift_run", "start"]), "Talk_Post")


func _build_more_npcs() -> void:
	var diner: Array = MapBuilder.SHOP_SPOTS_TODAY.diner   # --- rh1 seat --- today's numbers, carried onto the pad on the new map
	var chef_at := MapPlan.from_today("diner", Vector3(diner[0] - 3.0, 0, diner[1] + 1.5))
	npc_chef = _make_npc("Chef Juniper", {"body": 1, "skin": "#9a6239", "hair": "short", "hair_color": "#2b2016", "shirt": "#ecf0f1", "pants": "#7f8c8d", "shoes": "#2d3436", "hat": "beanie", "hat_color": "#ecf0f1", "top": "tee_overalls"}, chef_at, MapPlan.rehouse_xf("diner").basis.get_euler().y)
	Interactable.make(self, npc_chef.position + Vector3(0, 0.8, 0), 3.0,
		func(_p: Node) -> String:
			if Game.missions.get("done", []).has("feast"):
				return "Chef Juniper: \"Best feast this town ever had!\""
			return "E: Talk to Chef Juniper (mission: Christmas Feast)",
		func(_p: Node) -> void:
			if Game.missions.get("done", []).has("feast"):
				return
			Events.big_message.emit("Christmas Feast", "\"For the town feast I need %s from your ranch storage. Bring them and the festival can begin!\" Still missing: %s" % [_feast_list(), Game.feast_missing_text()])
			Game.request("mission", ["feast", "deliver"]), "Talk_Chef")
	var sp := MapBuilder.loop_point(Sprint.START_T)
	var coach_at := Vector3(sp.x + 9.0, 0, sp.y + 9.0)
	if MapPlan.on():   # --- map seat --- beside the sprint's start on the ring highway, off its corridor
		sp = MapPlan.ring_point(Sprint.START_T)
		var tg := (MapPlan.ring_point(Sprint.START_T + 0.01) - MapPlan.ring_point(Sprint.START_T - 0.01)).normalized()
		var side := Vector2(-tg.y, tg.x)
		var q := sp + side * 24.0
		if MapPlan.road_dist(q.x, q.y) < 2.0:
			q = sp - side * 24.0
		coach_at = Vector3(q.x, 0, q.y)
	npc_coach = _make_npc("Coach Comet", {"body": 0, "skin": "#f6c9a2", "hair": "spiky", "hair_color": "#c94a2a", "shirt": "#e74c3c", "pants": "#2c3e50", "shoes": "#ecf0f1", "hat": "cap", "hat_color": "#e74c3c", "glasses": true, "top": "tee_overalls"}, coach_at, PI * 0.75)
	Interactable.make(self, npc_coach.position + Vector3(0, 0.8, 0), 3.0,
		func(_p: Node) -> String:
			var s: Dictionary = Game.missions.get("sprint", {})
			var rec := "no record yet" if float(s.get("record", 0.0)) <= 0.0 else "record %.2f s by %s" % [float(s.record), str(s.record_by)]
			return "E: Talk to Coach Comet (Snowy Sprint, %s)" % rec,
		func(_p: Node) -> void:
			Events.big_message.emit("Snowy Sprint", "\"Grab any car, drive through the red START arch and race around the loop through every green arch. Beat 2:20 for a prize!\""), "Talk_Coach")
	var gift_at := MapBuilder.PLAZA + Vector3(0, 0.8, 4.5)   # --- rh1 seat --- by the town tree (built round PLAZA on either map)
	Interactable.make(self, gift_at, 4.0,
		func(_p: Node) -> String:
			if not Game.missions.get("festival", false):
				return ""
			if (Game.missions.get("festival_gifts", []) as Array).has(Net.player_name(Net.my_id())):
				return "Merry Christmas!"
			return "E: Open your Christmas present!",
		func(_p: Node) -> void:
			Game.request("mission", ["festival_gift"])
			spawn_puff(gift_at + Vector3(0, 0.7, 0), Color("#ffd166"), 1.0)
			play_sfx("cash", MapBuilder.PLAZA), "OpenGift")


func _feast_list() -> String:
	var parts: Array[String] = []
	for item in Defs.FEAST_NEEDS:
		parts.append(Defs.count_text(item, int(Defs.FEAST_NEEDS[item])))
	return ", ".join(parts)


# ---------------------------------------------------------------- build mode visuals
func make_build_visual(type: String, ghost: bool = false) -> Node3D:
	var def: Dictionary = Defs.BUILDS.get(type, {})
	var root := Node3D.new()
	if type == "light_pole":
		var post := Props.box(Vector3(0.18, 2.6, 0.18), Color("#7a5236"), Vector3(0, 1.3, 0), root, 0.8)
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var top := Props.box(Vector3(1.8, 0.12, 0.12), Color("#7a5236"), Vector3(0, 2.55, 0), root, 0.8)
		top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not ghost:
			MapBuilder.string_lights(root, [[Vector3(-0.9, 2.5, 0), Vector3(0.9, 2.5, 0)], [Vector3(-0.1, 2.45, 0), Vector3(-0.1, 0.4, 0)]], 0.25, 0.32)
		else:
			Props.box(Vector3(1.8, 0.3, 0.3), Color.WHITE, Vector3(0, 2.3, 0), root)
		return root
	var m := Props.load_model(String(def.get("model", "")), float(def.get("scale", 1.0)), 1.0)
	if m:
		root.add_child(m)
	else:
		Props.box(Vector3(1, 1, 1), Color("#d9a54a"), Vector3(0, 0.5, 0), root)
	return root


func _sync_buildings() -> void:
	var seen := {}
	for b in Game.buildings:
		var id := int(b.id)
		seen[id] = true
		if build_nodes.has(id):
			continue
		var n := make_build_visual(String(b.type))
		n.name = "B%d" % id
		builds_root.add_child(n)
		n.position = Vector3(float(b.x), MapBuilder.height(float(b.x), float(b.z)), float(b.z))
		n.rotation.y = float(b.r)
		var def: Dictionary = Defs.BUILDS.get(b.type, {})
		if def.has("collide"):
			var size: Vector3 = def.collide
			var sb := StaticBody3D.new()
			sb.collision_layer = 1
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = size
			cs.shape = bs
			cs.position.y = size.y * 0.5
			sb.add_child(cs)
			n.add_child(sb)
		if def.get("light", false) and _build_lights < 10:
			_build_lights += 1
			var ol := OmniLight3D.new()
			ol.light_color = Color(1.0, 0.72, 0.42)
			ol.light_energy = 1.2
			ol.omni_range = 6.0
			ol.position = Vector3(0, 2.4, 0)
			ol.add_to_group("night_light")
			n.add_child(ol)
		build_nodes[id] = n
	for id in build_nodes.keys():
		if not seen.has(id):
			(build_nodes[id] as Node).queue_free()
			build_nodes.erase(id)


# ---------------------------------------------------------------- festival fireworks
func start_fireworks(duration: float) -> void:
	_fireworks_t = maxf(_fireworks_t, duration)
	print("[world] fireworks for %.0fs" % duration)
	Events.big_message.emit("Christmas Eve Festival!", "Fireworks over the town square. Open your present under the big tree!")


func _update_fireworks(delta: float) -> void:
	if Game.missions.get("festival", false) and Game.hour() >= 20.0 and Game.hour() < 20.2 and _last_fw_day != Game.day:
		_last_fw_day = Game.day
		_fireworks_t = maxf(_fireworks_t, 40.0)
	if _fireworks_t <= 0.0:
		return
	_fireworks_t -= delta
	_fw_spawn_t -= delta
	if _fw_spawn_t > 0.0:
		return
	_fw_spawn_t = randf_range(0.25, 0.7)
	var cols := [Color("#ff5a4f"), Color("#ffd166"), Color("#5ad18a"), Color("#6fb6ff"), Color("#ff8de1"), Color("#ffffff")]
	var c: Color = cols[randi() % cols.size()]
	var pos := MapBuilder.PLAZA + Vector3(randf_range(-18, 18), randf_range(22, 34), randf_range(-10, 22))
	Burst.spawn(self, pos, c, 70, randf_range(9.0, 13.0), 0.45, 1.8, -4.0, 4.0)
	var fl := OmniLight3D.new()
	fl.light_color = c
	fl.light_energy = 4.0
	fl.omni_range = 40.0
	add_child(fl)
	fl.global_position = pos
	var tw := fl.create_tween()
	tw.tween_property(fl, "light_energy", 0.0, 0.8)
	tw.tween_callback(fl.queue_free)
	play_sfx("firework", pos)


func _build_mission_markers() -> void:
	for i in MapBuilder.GIFT_HOUSES.size():
		var hp: Vector3 = MapBuilder.GIFT_HOUSES[i]
		var mb := Node3D.new()
		mb.name = "Mailbox%d" % i
		add_child(mb)
		mb.position = MapBuilder.gift_mailbox(i)   # --- map seat --- by the sidewalk of the gift house's lot on the new map
		var model := Props.load_model("res://assets/models/props/mailbox.glb", 1.2, 1.0)
		if model:
			mb.add_child(model)
		else:
			Props.box(Vector3(0.5, 0.4, 0.7), Color("#c0392b"), Vector3(0, 1.1, 0), mb, 0.8)
			Props.box(Vector3(0.12, 0.9, 0.12), Color("#6d4c41"), Vector3(0, 0.45, 0), mb, 0.8)
		var glow := OmniLight3D.new()
		glow.light_color = Color("#ffd27a")
		glow.light_energy = 3.0
		glow.omni_range = 7.0
		glow.position = Vector3(0, 2.0, 0)
		glow.add_to_group("always_light")
		mb.add_child(glow)
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.6
		cm.bottom_radius = 0.6
		cm.height = 30.0
		beam.mesh = cm
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(1.0, 0.85, 0.4, 0.25)
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam.material_override = bm
		beam.position.y = 15.0
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mb.add_child(beam)
		gift_markers.append(mb)
		var idx := i
		Interactable.make(mb, mb.global_position + Vector3(0, 0.8, 0), 3.5,
			func(p: Node) -> String:
				if mb.visible and p.carrying == "gift_sack":
					return "E: Deliver a present!"
				return "",
			func(_p: Node) -> void:
				Game.request("mission", ["gift_run", "deliver", idx])
				play_sfx("cash", mb.global_position), "Deliver")
	tree_drop_marker = Node3D.new()
	add_child(tree_drop_marker)
	tree_drop_marker.position = MapBuilder.TREE_DROP
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 4.0
	tm.outer_radius = 4.6
	ring.mesh = tm
	ring.material_override = Toon.mat(Color("#2ecc71"), 0.0, 1.5)
	ring.position.y = 0.15
	tree_drop_marker.add_child(ring)
	_update_mission_markers()


func _update_mission_markers() -> void:
	var gr: Dictionary = Game.missions.get("gift_run", {})
	var active: bool = gr.get("state", "") == "active"
	var left: Array = gr.get("left", [])
	for i in gift_markers.size():
		(gift_markers[i] as Node3D).visible = active and left.has(i)
	if tree_drop_marker:
		tree_drop_marker.visible = Game.missions.get("tree_rush", {}).get("state", "") == "active"
	if npc_mayor:
		npc_mayor.get_node("Mark").visible = Game.missions.get("tree_rush", {}).get("state", "") != "active"
	if npc_post:
		npc_post.get_node("Mark").visible = not active


func mission_targets() -> Array:
	## [label, position] for the HUD compass
	var out: Array = []
	var tr: Dictionary = Game.missions.get("tree_rush", {})
	if tr.get("state", "") == "active":
		out.append(["Town square", MapBuilder.TREE_DROP])
	var gr: Dictionary = Game.missions.get("gift_run", {})
	if gr.get("state", "") == "active":
		for i in gr.get("left", []):
			out.append(["Mailbox", (gift_markers[int(i)] as Node3D).global_position])
	if sprint and sprint.racing:
		out.append(["Next arch", sprint.target_pos()])
	return out


# ======================================================================== fx / sfx
func _load_sfx() -> void:
	# all world sounds (mix table, footsteps, doors, skids, ambience...) live in SoundDirector
	add_child(SoundDirector.new())


func play_sfx(id: String, pos: Vector3) -> void:
	SoundDirector.at(id, pos)


func spawn_puff(pos: Vector3, col: Color, size: float) -> void:
	Burst.spawn(self, pos, col, 12, 3.0, size * 0.35, 0.6, -6.0, 0.0)
