class_name Ext
extends RefCounted
## Plug-in board for the feature seats (scripts/ext/<seat>_ext.gd). The shared files - map_builder.gd,
## game.gd, map_screen.gd, main.gd - call ONLY this board, so each feature lives in its own files,
## merges without conflicts, and can be switched off with one line (const ON := false in its file).

const SEATS := ["city", "homes", "rivers", "winter", "racing", "arcade", "combat", "tuning", "nav", "money", "life", "cinema", "farm", "casino", "cave", "build", "land", "items", "start", "story", "hunt", "haul", "cozy", "orders", "social", "places", "admin", "planes"]   # --- admin seat --- "admin" carries only the host's "bring to me" moves

static var _flat: Array = []
static var _flat_done := false
static var _roads: Array = []
static var _roads_done := false


static func flat_rects() -> Array:
	if not _flat_done:
		_flat_done = true
		if CityExt.ON:
			_flat.append_array(CityExt.flat_rects())
		if HomesExt.ON:
			_flat.append_array(HomesExt.flat_rects())
		if RiversExt.ON:
			_flat.append_array(RiversExt.flat_rects())
		if WinterExt.ON:
			_flat.append_array(WinterExt.flat_rects())
		if RacingExt.ON:
			_flat.append_array(RacingExt.flat_rects())
		if ArcadeExt.ON:
			_flat.append_array(ArcadeExt.flat_rects())
		if CombatExt.ON:
			_flat.append_array(CombatExt.flat_rects())
		if TuningExt.ON:
			_flat.append_array(TuningExt.flat_rects())
		if NavExt.ON:
			_flat.append_array(NavExt.flat_rects())
		if MoneyExt.ON:
			_flat.append_array(MoneyExt.flat_rects())
		if LifeExt.ON:
			_flat.append_array(LifeExt.flat_rects())
		if CinemaExt.ON:
			_flat.append_array(CinemaExt.flat_rects())
		if FarmExt.ON:
			_flat.append_array(FarmExt.flat_rects())
		if CasinoExt.ON:
			_flat.append_array(CasinoExt.flat_rects())
		if CaveExt.ON:
			_flat.append_array(CaveExt.flat_rects())
		if BuildExt.ON:
			_flat.append_array(BuildExt.flat_rects())
		if LandExt.ON:
			_flat.append_array(LandExt.flat_rects())
		if ItemsExt.ON:   # --- full version, step 0 ---
			_flat.append_array(ItemsExt.flat_rects())
		if StartExt.ON:   # --- full version, step 0 ---
			_flat.append_array(StartExt.flat_rects())
		if StoryExt.ON:   # --- full version, step 0 ---
			_flat.append_array(StoryExt.flat_rects())
		if HuntExt.ON:   # --- full version, step 0 ---
			_flat.append_array(HuntExt.flat_rects())
		if HaulExt.ON:   # --- full version, step 0 ---
			_flat.append_array(HaulExt.flat_rects())
		if CozyExt.ON:   # --- full version, step 0 ---
			_flat.append_array(CozyExt.flat_rects())
		if OrdersExt.ON:   # --- full version, step 0 ---
			_flat.append_array(OrdersExt.flat_rects())
		if SocialExt.ON:   # --- full version, step 0 ---
			_flat.append_array(SocialExt.flat_rects())
		if PlacesExt.ON:   # --- places seat ---
			_flat.append_array(PlacesExt.flat_rects())
	return _flat


static func roads() -> Array:
	if not _roads_done:
		_roads_done = true
		if CityExt.ON:
			_roads.append_array(CityExt.roads())
		if HomesExt.ON:
			_roads.append_array(HomesExt.roads())
		if RiversExt.ON:
			_roads.append_array(RiversExt.roads())
		if WinterExt.ON:
			_roads.append_array(WinterExt.roads())
		if RacingExt.ON:
			_roads.append_array(RacingExt.roads())
		if ArcadeExt.ON:
			_roads.append_array(ArcadeExt.roads())
		if CombatExt.ON:
			_roads.append_array(CombatExt.roads())
		if TuningExt.ON:
			_roads.append_array(TuningExt.roads())
		if NavExt.ON:
			_roads.append_array(NavExt.roads())
		if MoneyExt.ON:
			_roads.append_array(MoneyExt.roads())
		if LifeExt.ON:
			_roads.append_array(LifeExt.roads())
		if CinemaExt.ON:
			_roads.append_array(CinemaExt.roads())
		if FarmExt.ON:
			_roads.append_array(FarmExt.roads())
		if CasinoExt.ON:
			_roads.append_array(CasinoExt.roads())
		if CaveExt.ON:
			_roads.append_array(CaveExt.roads())
		if BuildExt.ON:
			_roads.append_array(BuildExt.roads())
		if LandExt.ON:
			_roads.append_array(LandExt.roads())
		if ItemsExt.ON:   # --- full version, step 0 ---
			_roads.append_array(ItemsExt.roads())
		if StartExt.ON:   # --- full version, step 0 ---
			_roads.append_array(StartExt.roads())
		if StoryExt.ON:   # --- full version, step 0 ---
			_roads.append_array(StoryExt.roads())
		if HuntExt.ON:   # --- full version, step 0 ---
			_roads.append_array(HuntExt.roads())
		if HaulExt.ON:   # --- full version, step 0 ---
			_roads.append_array(HaulExt.roads())
		if CozyExt.ON:   # --- full version, step 0 ---
			_roads.append_array(CozyExt.roads())
		if OrdersExt.ON:   # --- full version, step 0 ---
			_roads.append_array(OrdersExt.roads())
		if SocialExt.ON:   # --- full version, step 0 ---
			_roads.append_array(SocialExt.roads())
		if PlacesExt.ON:   # --- places seat ---
			_roads.append_array(PlacesExt.roads())
	return _roads


static func places() -> Array:
	var out: Array = []
	if CityExt.ON:
		out.append_array(CityExt.places())
	if HomesExt.ON:
		out.append_array(HomesExt.places())
	if RiversExt.ON:
		out.append_array(RiversExt.places())
	if WinterExt.ON:
		out.append_array(WinterExt.places())
	if RacingExt.ON:
		out.append_array(RacingExt.places())
	if ArcadeExt.ON:
		out.append_array(ArcadeExt.places())
	if CombatExt.ON:
		out.append_array(CombatExt.places())
	if TuningExt.ON:
		out.append_array(TuningExt.places())
	if NavExt.ON:
		out.append_array(NavExt.places())
	if MoneyExt.ON:
		out.append_array(MoneyExt.places())
	if LifeExt.ON:
		out.append_array(LifeExt.places())
	if CinemaExt.ON:
		out.append_array(CinemaExt.places())
	if FarmExt.ON:
		out.append_array(FarmExt.places())
	if CasinoExt.ON:
		out.append_array(CasinoExt.places())
	if CaveExt.ON:
		out.append_array(CaveExt.places())
	if BuildExt.ON:
		out.append_array(BuildExt.places())
	if LandExt.ON:
		out.append_array(LandExt.places())
	if ItemsExt.ON:   # --- full version, step 0 ---
		out.append_array(ItemsExt.places())
	if StartExt.ON:   # --- full version, step 0 ---
		out.append_array(StartExt.places())
	if StoryExt.ON:   # --- full version, step 0 ---
		out.append_array(StoryExt.places())
	if HuntExt.ON:   # --- full version, step 0 ---
		out.append_array(HuntExt.places())
	if HaulExt.ON:   # --- full version, step 0 ---
		out.append_array(HaulExt.places())
	if CozyExt.ON:   # --- full version, step 0 ---
		out.append_array(CozyExt.places())
	if OrdersExt.ON:   # --- full version, step 0 ---
		out.append_array(OrdersExt.places())
	if SocialExt.ON:   # --- full version, step 0 ---
		out.append_array(SocialExt.places())
	if PlacesExt.ON:   # --- places seat ---
		out.append_array(PlacesExt.places())
	return out


static func height_offset(x: float, z: float) -> float:
	var h := 0.0
	if CityExt.ON:
		h += CityExt.height_offset(x, z)
	if HomesExt.ON:
		h += HomesExt.height_offset(x, z)
	if RiversExt.ON:
		h += RiversExt.height_offset(x, z)
	if WinterExt.ON:
		h += WinterExt.height_offset(x, z)
	if RacingExt.ON:
		h += RacingExt.height_offset(x, z)
	if ArcadeExt.ON:
		h += ArcadeExt.height_offset(x, z)
	if CombatExt.ON:
		h += CombatExt.height_offset(x, z)
	if TuningExt.ON:
		h += TuningExt.height_offset(x, z)
	if NavExt.ON:
		h += NavExt.height_offset(x, z)
	if MoneyExt.ON:
		h += MoneyExt.height_offset(x, z)
	if LifeExt.ON:
		h += LifeExt.height_offset(x, z)
	if CinemaExt.ON:
		h += CinemaExt.height_offset(x, z)
	if FarmExt.ON:
		h += FarmExt.height_offset(x, z)
	if CasinoExt.ON:
		h += CasinoExt.height_offset(x, z)
	if CaveExt.ON:
		h += CaveExt.height_offset(x, z)
	if BuildExt.ON:
		h += BuildExt.height_offset(x, z)
	if LandExt.ON:
		h += LandExt.height_offset(x, z)
	if ItemsExt.ON:   # --- full version, step 0 ---
		h += ItemsExt.height_offset(x, z)
	if StartExt.ON:   # --- full version, step 0 ---
		h += StartExt.height_offset(x, z)
	if StoryExt.ON:   # --- full version, step 0 ---
		h += StoryExt.height_offset(x, z)
	if HuntExt.ON:   # --- full version, step 0 ---
		h += HuntExt.height_offset(x, z)
	if HaulExt.ON:   # --- full version, step 0 ---
		h += HaulExt.height_offset(x, z)
	if CozyExt.ON:   # --- full version, step 0 ---
		h += CozyExt.height_offset(x, z)
	if OrdersExt.ON:   # --- full version, step 0 ---
		h += OrdersExt.height_offset(x, z)
	if SocialExt.ON:   # --- full version, step 0 ---
		h += SocialExt.height_offset(x, z)
	if PlacesExt.ON:   # --- places seat ---
		h += PlacesExt.height_offset(x, z)
	return h


# --- yard --- the test world (`--yard`, see Settings.cl_yard) and the build clock
## Seats that are only a PLACE in the valley: with --yard their build() is not called (their requests, state
## and self-tests stay). "land" (the wild forest round the ranch) is built only with --yard-land.
## A new seat that is only a place adds its name here; a seat with game logic checks Settings.cl_yard itself.
const YARD_SKIP := ["city", "homes", "rivers", "winter", "racing", "arcade", "tuning", "money", "cinema", "casino", "cave", "outfits"]

## --- map seat --- seats whose whole place the new map replaces (`MapPlan.on()`): New Evergreen's blocks (the lots
## builder's downtown), the homes seat's neighbourhoods (the lots builder's houses), the rivers (the ground builder's
## water). Their requests, state and self-tests stay. Windmill Green (homes) waits for its re-housing.
const NEWMAP_SKIP := ["city", "homes", "rivers"]

static var _lap_t := 0
static var _laps: Array = []   # [what, ms] in build order


## True when this seat's build() runs in the world being made (always true without --yard).
static func yard_builds(seat: String) -> bool:
	if MapPlan.on() and NEWMAP_SKIP.has(seat):
		return false   # --- map seat --- the new map builds these itself (docs/full/MAP_PLAN.md section 6)
	if not Settings.cl_yard:
		return true
	if seat == "land":
		return Settings.cl_yard_land
	return not YARD_SKIP.has(seat)


## The build clock: lap_start() once, then lap("what was just built") after each part of the world.
static func lap_start() -> void:
	_lap_t = Time.get_ticks_msec()
	_laps.clear()


static func lap(what: String) -> void:
	var now := Time.get_ticks_msec()
	_laps.append([what, now - _lap_t])
	_lap_t = now


## Prints where the build time went: one "[yard]" line per part that took 15 ms or more, slowest first,
## then the sum. Printed for the full world too, so the slow parts of any map can be seen.
static func lap_report() -> void:
	var total := 0
	var rows: Array = _laps.duplicate()
	for r: Array in rows:
		total += int(r[1])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	for r: Array in rows:
		if int(r[1]) >= 15:
			print("[yard] %6d ms  %s" % [int(r[1]), String(r[0])])
	print("[yard] world built in %d ms (%s), %d ms since the game started" % [total,
		("yard" + (" + wild land" if Settings.cl_yard_land else "")) if Settings.cl_yard else "full world", Time.get_ticks_msec()])


static func build(root: Node3D) -> void:
	if CityExt.ON and yard_builds("city"):
		CityExt.build(root)
		lap("seat city")
	if HomesExt.ON and yard_builds("homes"):
		HomesExt.build(root)
		lap("seat homes")
	if RiversExt.ON and yard_builds("rivers"):
		RiversExt.build(root)
		lap("seat rivers")
	if WinterExt.ON and yard_builds("winter"):
		WinterExt.build(root)
		lap("seat winter")
	if RacingExt.ON and yard_builds("racing"):
		RacingExt.build(root)
		lap("seat racing")
	if ArcadeExt.ON and yard_builds("arcade"):
		ArcadeExt.build(root)
		lap("seat arcade")
	if CombatExt.ON:
		CombatExt.build(root)
		lap("seat combat")
	if TuningExt.ON and yard_builds("tuning"):
		TuningExt.build(root)
		lap("seat tuning")
	if NavExt.ON:
		NavExt.build(root)
		lap("seat nav")
	if MoneyExt.ON and yard_builds("money"):
		MoneyExt.build(root)
		lap("seat money")
	if LifeExt.ON:
		LifeExt.build(root)
		lap("seat life")
	if CinemaExt.ON and yard_builds("cinema"):
		CinemaExt.build(root)
		lap("seat cinema")
	if FarmExt.ON:
		FarmExt.build(root)
		lap("seat farm")
	if CasinoExt.ON and yard_builds("casino"):
		CasinoExt.build(root)
		lap("seat casino")
	if CaveExt.ON and yard_builds("cave"):
		CaveExt.build(root)
		lap("seat cave")
	if BuildExt.ON:
		BuildExt.build(root)
		lap("seat build")
	if LandExt.ON and yard_builds("land"):
		LandExt.build(root)
		lap("seat land")
	if ItemsExt.ON:   # --- full version, step 0 ---
		ItemsExt.build(root)
		lap("seat items")
	if StartExt.ON:   # --- full version, step 0 ---
		StartExt.build(root)
		lap("seat start")
	if PlacesExt.ON:   # --- places seat --- before the story: it puts the exact spots of its places (Spots.put) the story's people stand at
		PlacesExt.build(root)
		lap("seat places")
	if StoryExt.ON:   # --- full version, step 0 ---
		StoryExt.build(root)
		lap("seat story")
	if HuntExt.ON:   # --- full version, step 0 ---
		HuntExt.build(root)
		lap("seat hunt")
	if HaulExt.ON:   # --- full version, step 0 ---
		HaulExt.build(root)
		lap("seat haul")
	if CozyExt.ON:   # --- full version, step 0 ---
		CozyExt.build(root)
		lap("seat cozy")
	if OrdersExt.ON:   # --- full version, step 0 ---
		OrdersExt.build(root)
		lap("seat orders")
	if SocialExt.ON:   # --- full version, step 0 ---
		SocialExt.build(root)
		lap("seat social")
	if OutfitsExt.ON and yard_builds("outfits"):   # the clothes shop's front; the character picker is the game UI's
		OutfitsExt.build(root)
		lap("seat outfits")
	if PlanesExt.ON:   # --- planes seat ---
		PlanesExt.build(root)
		lap("seat planes")
	if AdminExt.ON:   # --- admin seat --- adds the owner's panel node only on the admin host's PC
		AdminExt.build(root)
		lap("seat admin")


## Host only: true when a feature seat handled the request (action names start with "<seat>_").
static func handle(peer: int, action: String, args: Array) -> bool:
	if FarmExt.ON and FarmExt.guard(peer, action, args):   # --- farm seat --- a crate with birds in it is never thrown away
		return true
	if CityExt.ON and action.begins_with("city_"):
		return CityExt.handle(peer, action, args)
	if HomesExt.ON and action.begins_with("homes_"):
		return HomesExt.handle(peer, action, args)
	if RiversExt.ON and action.begins_with("rivers_"):
		return RiversExt.handle(peer, action, args)
	if WinterExt.ON and action.begins_with("winter_"):
		return WinterExt.handle(peer, action, args)
	if RacingExt.ON and action.begins_with("racing_"):
		return RacingExt.handle(peer, action, args)
	if ArcadeExt.ON and action.begins_with("arcade_"):
		return ArcadeExt.handle(peer, action, args)
	if CombatExt.ON and action.begins_with("combat_"):
		return CombatExt.handle(peer, action, args)
	if TuningExt.ON and action.begins_with("tuning_"):
		return TuningExt.handle(peer, action, args)
	if NavExt.ON and action.begins_with("nav_"):
		return NavExt.handle(peer, action, args)
	if MoneyExt.ON and action.begins_with("money_"):
		return MoneyExt.handle(peer, action, args)
	if LifeExt.ON and action.begins_with("life_"):
		return LifeExt.handle(peer, action, args)
	if CinemaExt.ON and action.begins_with("cinema_"):
		return CinemaExt.handle(peer, action, args)
	if FarmExt.ON and action.begins_with("farm_"):
		return FarmExt.handle(peer, action, args)
	if CasinoExt.ON and action.begins_with("casino_"):
		return CasinoExt.handle(peer, action, args)
	if CaveExt.ON and action.begins_with("cave_"):
		return CaveExt.handle(peer, action, args)
	if BuildExt.ON and action.begins_with("build_"):
		return BuildExt.handle(peer, action, args)
	if LandExt.ON and action.begins_with("land_"):
		return LandExt.handle(peer, action, args)
	if ItemsExt.ON and action.begins_with("items_"):   # --- full version, step 0 ---
		return ItemsExt.handle(peer, action, args)
	if StartExt.ON and action.begins_with("start_"):   # --- full version, step 0 ---
		return StartExt.handle(peer, action, args)
	if StoryExt.ON and action.begins_with("story_"):   # --- full version, step 0 ---
		return StoryExt.handle(peer, action, args)
	if HuntExt.ON and action.begins_with("hunt_"):   # --- full version, step 0 ---
		return HuntExt.handle(peer, action, args)
	if HaulExt.ON and action.begins_with("haul_"):   # --- full version, step 0 ---
		return HaulExt.handle(peer, action, args)
	if CozyExt.ON and action.begins_with("cozy_"):   # --- full version, step 0 ---
		return CozyExt.handle(peer, action, args)
	if OrdersExt.ON and action.begins_with("orders_"):   # --- full version, step 0 ---
		return OrdersExt.handle(peer, action, args)
	if SocialExt.ON and action.begins_with("social_"):   # --- full version, step 0 ---
		return SocialExt.handle(peer, action, args)
	if PlanesExt.ON and action.begins_with("planes_"):   # --- planes seat ---
		return PlanesExt.handle(peer, action, args)
	if PlacesExt.ON and action.begins_with("places_"):   # --- places seat ---
		return PlacesExt.handle(peer, action, args)
	return false


static func state() -> Dictionary:
	var d := {}
	if CityExt.ON:
		d["city"] = CityExt.state()
	if HomesExt.ON:
		d["homes"] = HomesExt.state()
	if RiversExt.ON:
		d["rivers"] = RiversExt.state()
	if WinterExt.ON:
		d["winter"] = WinterExt.state()
	if RacingExt.ON:
		d["racing"] = RacingExt.state()
	if ArcadeExt.ON:
		d["arcade"] = ArcadeExt.state()
	if CombatExt.ON:
		d["combat"] = CombatExt.state()
	if TuningExt.ON:
		d["tuning"] = TuningExt.state()
	if NavExt.ON:
		d["nav"] = NavExt.state()
	if MoneyExt.ON:
		d["money"] = MoneyExt.state()
	if LifeExt.ON:
		d["life"] = LifeExt.state()
	if CinemaExt.ON:
		d["cinema"] = CinemaExt.state()
	if FarmExt.ON:
		d["farm"] = FarmExt.state()
	if CasinoExt.ON:
		d["casino"] = CasinoExt.state()
	if CaveExt.ON:
		d["cave"] = CaveExt.state()
	if BuildExt.ON:
		d["build"] = BuildExt.state()
	if LandExt.ON:
		d["land"] = LandExt.state()
	if ItemsExt.ON:   # --- full version, step 0 ---
		d["items"] = ItemsExt.state()
	if StartExt.ON:   # --- full version, step 0 ---
		d["start"] = StartExt.state()
	if StoryExt.ON:   # --- full version, step 0 ---
		d["story"] = StoryExt.state()
	if HuntExt.ON:   # --- full version, step 0 ---
		d["hunt"] = HuntExt.state()
	if HaulExt.ON:   # --- full version, step 0 ---
		d["haul"] = HaulExt.state()
	if CozyExt.ON:   # --- full version, step 0 ---
		d["cozy"] = CozyExt.state()
	if OrdersExt.ON:   # --- full version, step 0 ---
		d["orders"] = OrdersExt.state()
	if SocialExt.ON:   # --- full version, step 0 ---
		d["social"] = SocialExt.state()
	if PlanesExt.ON:   # --- planes seat ---
		d["planes"] = PlanesExt.state()
	if PlacesExt.ON:   # --- places seat ---
		d["places"] = PlacesExt.state()
	return d


static func seat_state(seat: String) -> Dictionary:
	match seat:
		"city":
			return CityExt.state() if CityExt.ON else {}
		"homes":
			return HomesExt.state() if HomesExt.ON else {}
		"rivers":
			return RiversExt.state() if RiversExt.ON else {}
		"winter":
			return WinterExt.state() if WinterExt.ON else {}
		"racing":
			return RacingExt.state() if RacingExt.ON else {}
		"arcade":
			return ArcadeExt.state() if ArcadeExt.ON else {}
		"combat":
			return CombatExt.state() if CombatExt.ON else {}
		"tuning":
			return TuningExt.state() if TuningExt.ON else {}
		"nav":
			return NavExt.state() if NavExt.ON else {}
		"money":
			return MoneyExt.state() if MoneyExt.ON else {}
		"life":
			return LifeExt.state() if LifeExt.ON else {}
		"cinema":
			return CinemaExt.state() if CinemaExt.ON else {}
		"farm":
			return FarmExt.state() if FarmExt.ON else {}
		"casino":
			return CasinoExt.state() if CasinoExt.ON else {}
		"cave":
			return CaveExt.state() if CaveExt.ON else {}
		"build":
			return BuildExt.state() if BuildExt.ON else {}
		"land":
			return LandExt.state() if LandExt.ON else {}
		"items":   # --- full version, step 0 ---
			return ItemsExt.state() if ItemsExt.ON else {}
		"start":   # --- full version, step 0 ---
			return StartExt.state() if StartExt.ON else {}
		"story":   # --- full version, step 0 ---
			return StoryExt.state() if StoryExt.ON else {}
		"hunt":   # --- full version, step 0 ---
			return HuntExt.state() if HuntExt.ON else {}
		"haul":   # --- full version, step 0 ---
			return HaulExt.state() if HaulExt.ON else {}
		"cozy":   # --- full version, step 0 ---
			return CozyExt.state() if CozyExt.ON else {}
		"orders":   # --- full version, step 0 ---
			return OrdersExt.state() if OrdersExt.ON else {}
		"social":   # --- full version, step 0 ---
			return SocialExt.state() if SocialExt.ON else {}
		"places":   # --- places seat ---
			return PlacesExt.state() if PlacesExt.ON else {}
		"admin":   # --- admin seat --- not in state(): never saved, never sent to late joiners
			return AdminExt.state() if AdminExt.ON else {}
		"planes":   # --- planes seat ---
			return PlanesExt.state() if PlanesExt.ON else {}
	return {}


static func apply_state(d: Dictionary) -> void:
	for s: String in SEATS:
		apply_seat(s, d.get(s))


static func apply_seat(seat: String, v: Variant) -> void:
	var d: Dictionary = v if v is Dictionary else {}
	match seat:
		"city":
			if CityExt.ON:
				CityExt.apply_state(d)
		"homes":
			if HomesExt.ON:
				HomesExt.apply_state(d)
		"rivers":
			if RiversExt.ON:
				RiversExt.apply_state(d)
		"winter":
			if WinterExt.ON:
				WinterExt.apply_state(d)
		"racing":
			if RacingExt.ON:
				RacingExt.apply_state(d)
		"arcade":
			if ArcadeExt.ON:
				ArcadeExt.apply_state(d)
		"combat":
			if CombatExt.ON:
				CombatExt.apply_state(d)
		"tuning":
			if TuningExt.ON:
				TuningExt.apply_state(d)
		"nav":
			if NavExt.ON:
				NavExt.apply_state(d)
		"money":
			if MoneyExt.ON:
				MoneyExt.apply_state(d)
		"life":
			if LifeExt.ON:
				LifeExt.apply_state(d)
		"cinema":
			if CinemaExt.ON:
				CinemaExt.apply_state(d)
		"farm":
			if FarmExt.ON:
				FarmExt.apply_state(d)
		"casino":
			if CasinoExt.ON:
				CasinoExt.apply_state(d)
		"cave":
			if CaveExt.ON:
				CaveExt.apply_state(d)
		"build":
			if BuildExt.ON:
				BuildExt.apply_state(d)
		"land":
			if LandExt.ON:
				LandExt.apply_state(d)
		"items":   # --- full version, step 0 ---
			if ItemsExt.ON:
				ItemsExt.apply_state(d)
		"start":   # --- full version, step 0 ---
			if StartExt.ON:
				StartExt.apply_state(d)
		"story":   # --- full version, step 0 ---
			if StoryExt.ON:
				StoryExt.apply_state(d)
		"hunt":   # --- full version, step 0 ---
			if HuntExt.ON:
				HuntExt.apply_state(d)
		"haul":   # --- full version, step 0 ---
			if HaulExt.ON:
				HaulExt.apply_state(d)
		"cozy":   # --- full version, step 0 ---
			if CozyExt.ON:
				CozyExt.apply_state(d)
		"orders":   # --- full version, step 0 ---
			if OrdersExt.ON:
				OrdersExt.apply_state(d)
		"social":   # --- full version, step 0 ---
			if SocialExt.ON:
				SocialExt.apply_state(d)
		"places":   # --- places seat ---
			if PlacesExt.ON:
				PlacesExt.apply_state(d)
		"admin":   # --- admin seat ---
			if AdminExt.ON:
				AdminExt.apply_state(d)
		"planes":   # --- planes seat ---
			if PlanesExt.ON:
				PlanesExt.apply_state(d)


## `--shot ext_<seat>...`: mode is the text after "ext_".
static func shot(mode: String, main: Node, player: Node3D) -> void:
	if CityExt.ON and mode.begins_with("city"):
		await CityExt.shot(mode, main, player)
		return
	if HomesExt.ON and mode.begins_with("homes"):
		await HomesExt.shot(mode, main, player)
		return
	if RiversExt.ON and mode.begins_with("rivers"):
		await RiversExt.shot(mode, main, player)
		return
	if WinterExt.ON and mode.begins_with("winter"):
		await WinterExt.shot(mode, main, player)
		return
	if RacingExt.ON and mode.begins_with("racing"):
		await RacingExt.shot(mode, main, player)
		return
	if ArcadeExt.ON and mode.begins_with("arcade"):
		await ArcadeExt.shot(mode, main, player)
		return
	if CombatExt.ON and mode.begins_with("combat"):
		await CombatExt.shot(mode, main, player)
		return
	if CarintExt.ON and mode.begins_with("carint"):   # --- carint seat --- car cabins and the view from the seat
		await CarintExt.shot(mode, main, player)
		return
	if mode.begins_with("cars"):   # cars seat: close-ups of every vehicle (scripts/ext/cars/car_look.gd)
		await CarLook.shot(mode, main, player)
		return
	if TuningExt.ON and mode.begins_with("tuning"):
		await TuningExt.shot(mode, main, player)
		return
	if NavExt.ON and mode.begins_with("nav"):
		await NavExt.shot(mode, main, player)
		return
	if MoneyExt.ON and mode.begins_with("money"):
		await MoneyExt.shot(mode, main, player)
		return
	if LifeExt.ON and mode.begins_with("life"):
		await LifeExt.shot(mode, main, player)
		return
	if CinemaExt.ON and mode.begins_with("cinema"):
		await CinemaExt.shot(mode, main, player)
		return
	if FarmExt.ON and mode.begins_with("farm"):
		await FarmExt.shot(mode, main, player)
		return
	if CasinoExt.ON and mode.begins_with("casino"):
		await CasinoExt.shot(mode, main, player)
		return
	if CaveExt.ON and mode.begins_with("cave"):
		await CaveExt.shot(mode, main, player)
		return
	if BuildExt.ON and mode.begins_with("build"):
		await BuildExt.shot(mode, main, player)
		return   # was missing: a build tour ran on into the next branches
	if LandExt.ON and mode.begins_with("land"):
		await LandExt.shot(mode, main, player)
		return
	if ItemsExt.ON and mode.begins_with("items"):   # --- full version, step 0 ---
		await ItemsExt.shot(mode, main, player)
		return
	if StartExt.ON and mode.begins_with("start"):   # --- full version, step 0 ---
		await StartExt.shot(mode, main, player)
		return
	if StoryExt.ON and mode.begins_with("story"):   # --- full version, step 0 ---
		await StoryExt.shot(mode, main, player)
		return
	if HuntExt.ON and mode.begins_with("hunt"):   # --- full version, step 0 ---
		await HuntExt.shot(mode, main, player)
		return
	if HaulExt.ON and mode.begins_with("haul"):   # --- full version, step 0 ---
		await HaulExt.shot(mode, main, player)
		return
	if CozyExt.ON and mode.begins_with("cozy"):   # --- full version, step 0 ---
		await CozyExt.shot(mode, main, player)
		return
	if OrdersExt.ON and mode.begins_with("orders"):   # --- full version, step 0 ---
		await OrdersExt.shot(mode, main, player)
		return
	if SocialExt.ON and mode.begins_with("social"):   # --- full version, step 0 ---
		await SocialExt.shot(mode, main, player)
		return
	if PlacesExt.ON and mode.begins_with("places"):   # --- places seat ---
		await PlacesExt.shot(mode, main, player)
		return
	if AdminExt.ON and mode.begins_with("admin"):   # --- admin seat ---
		await AdminExt.shot(mode, main, player)
		return
	if OutfitsExt.ON and mode.begins_with("outfits"):
		await OutfitsExt.shot(mode, main, player)
		return
	if mode.begins_with("art2"):   # --- art2 seat --- game, predators, fish, butchering pieces (loaded by path)
		await (load("res://scripts/ext/art2/wild_shots.gd") as GDScript).call("run", mode, main, player)
		return
	if PlanesExt.ON and mode.begins_with("planes"):   # --- planes seat ---
		await PlanesExt.shot(mode, main, player)
		return
	if mode.begins_with("art"):   # --- art seat --- audit tours and the goat tour (loaded by path: a fault there cannot stop this file)
		await (load("res://scripts/ext/art_ext.gd") as GDScript).call("shot", mode, main, player)
		return
	await main.get_tree().process_frame
	print("[shot] no feature seat is switched on for: ", mode)
	main.get_tree().quit()
