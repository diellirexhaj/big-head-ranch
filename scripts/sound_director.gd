class_name SoundDirector
extends Node
## All the small world sounds in one place, so every action has soft, fitting feedback:
## footsteps by surface (snow / road / wood floors / ice), jump + land, car doors + engine
## start, tyre skids, crash thuds, cargo clunks, store door bells + shoplifting alarm, money
## and mission jingles, farm tools, animal calls now and then, fireworks, traffic hum, and the
## winter wind (with far-off sleigh bells at night and the chapel bell at noon and 6 pm).
## One pooled set of 3D players, a mix table (volume, distance, pitch spread, anti-spam gap,
## voice limit) and buses: SFX, UI (sends to SFX), Ambience (sends to SFX), Music, Voice, Radio.
## Created by World. Everything is local playback only (no network traffic of its own): it
## listens to state that is already synced (seats, cargo, wallet, missions, wanted stars...).

static var inst: SoundDirector

## Every sound that really starts (after distance, anti-spam and voice checks): for tests and
## the sound lab (tools/sound_lab.gd). `--sound-log` on the command line prints each one.
signal played(id: String, pos: Vector3, db: float)

const IMP := "res://assets/audio/kenney/impact-sounds/"
const UIS := "res://assets/audio/kenney/interface-sounds/"
const JIN := "res://assets/audio/kenney/music-jingles/"
const SFX := "res://assets/audio/sfx/"
const CHAPEL_BELL := Vector3(-95, 9.0, -22.5)
const DOORLESS: Array[String] = ["sled", "gizmo", "tumbleweed"]
const PADDED := "res://assets/audio/padded/"
const PLC := "res://assets/audio/places/"
const LOOP_VOICES := 6               # looping place sounds heard at once (the nearest win)

## Per-song gain so a quiet waltz and a loud pop tune play at about the same level. Measured
## with tools/audio_levels.py (BS.1770 loudness): every song lands at -17 LUFS over its whole
## length, except that its loudest passage may not go above -9.5 LUFS (Silent Night is mostly
## soft with a few big swells: it is levelled by the swells, not by the average). With the
## sliders where a new player finds them that is about -28 LUFS in the game (recorded mix).
##                         whole song / loudest 0.4 s (file)  ->  gain
const TRACK_GAIN := {
	"jingle_bells": 2.7,                    # -19.7 / -13.0
	"deck_the_halls": -2.5,                 # -14.5 / -10.5
	"we_wish_you_a_merry_christmas": -1.4,  # -15.6 / -10.5
	"nouvelle_noel": -3.6,                  # -13.4 / -9.0
	"adeste_fideles_waltz": 9.9,            # -26.9 / -21.4
	"silent_night": 2.0,                    # -23.3 / -11.4
}

## Where in the walk / run clips a foot touches the ground (share of the clip, measured from the
## models with tools/dev/step_phase.gd): step sounds are fired exactly there, so what you hear
## is what the feet do, at any walking speed.
const STEP_MARKS := {"Walk": [0.04, 0.52], "Run": [0.42, 0.94]}
## Four-legged skins: all four feet. Dogs, foxes and wolves share one walk and gallop, the
## hoofed animals (horse, donkey, deer, cow, alpaca ...) another ("Run" = their Gallop clip).
const STEP_MARKS_PAWS := {"Walk": [0.0, 0.33, 0.54, 0.92], "Run": [0.0, 0.17, 0.45, 0.56]}
const STEP_MARKS_HOOVES := {"Walk": [0.24, 0.43, 0.75, 0.98], "Run": [0.37, 0.55, 0.84, 0.99]}
const PAW_MODELS: Array[String] = ["shiba", "husky", "fox", "wolf"]

## id -> {f: files, db, unit, max, p0, p1, gap (s), voices, bus}
var bank: Dictionary = {}
var _streams: Dictionary = {}       # path -> AudioStream
var _pool: Array[AudioStreamPlayer3D] = []
var _pool_id: Array[String] = []
var _pool_t: Array[float] = []
var _ui: Array[AudioStreamPlayer] = []
var _ui_next := 0
var _last: Dictionary = {}          # id -> last play time (s)
var _silent := false
var _trace := false
var stats: Dictionary = {}          # id -> times played (printed when the world closes)

var _players: Dictionary = {}       # instance id -> {node, air, prev_vy, room, room_t}
var _vehicles: Dictionary = {}      # instance id -> {node, prev_v, crash_t, skid, skid_kind}
var _animals: Array[Node3D] = []
var _seats_prev: Dictionary = {}
var _wallet_prev := -1
var _missions_prev: Dictionary = {}
var _rank_prev := -1
var _wanted_prev: Dictionary = {}
var _quiet_until := 0.0             # no event sounds while the world is still loading
var _animal_t := 6.0
var _bells_t := 50.0
var _last_bell_hour := -1
var _wind: AudioStreamPlayer
var _hum: Array[AudioStreamPlayer3D] = []
var _hum_car: Array = [null, null, null]
var _hum_t := 0.0
var _scan_t := 0.0
var _builds_prev: Dictionary = {}   # building id -> where it stands
var _carry_prev: Dictionary = {}    # peer id -> what that player carries
var _fire_snd: AudioStreamPlayer3D  # the crackle of the nearest campfire
var _fire_t := 3.0
var _owl_t := 30.0
var _wolf_t := 90.0
var _wolves: Array[Node3D] = []
var loops: Dictionary = {}          # loop id -> {f, db, unit, max, bus, night}
var _loop_snd: Dictionary = {}      # "node id:loop id" -> AudioStreamPlayer3D
var _loop_t := 0.5
static var _loop_req: Dictionary = {}   # "node id:loop id" -> {node, id, vol}


static func track_db(track: String) -> float:
	return float(TRACK_GAIN.get(track, 0.0))


## Godot fades every sound in over its first 10 ms. That swallows the hit of short knocks,
## steps and clicks (a road footstep IS its first 5 ms). tools/pad_attack.py writes copies of
## those files with a little silence in front; this gives the copy when there is one
## (assets/audio/padded/<folder>_<file>.wav), else the file itself.
static func padded(path: String) -> String:
	var twin := PADDED + path.get_base_dir().get_file() + "_" + path.get_file().get_basename() + ".wav"
	return twin if ResourceLoader.exists(twin) else path


## Fire-and-forget 3D sound by id (safe to call when no world / no director exists).
static func at(id: String, pos: Vector3, vol_add: float = 0.0, pitch_mul: float = 1.0) -> void:
	if inst:
		inst.play_at(id, pos, vol_add, pitch_mul)


## Non-positional sound on the UI bus (jingles, coins).
static func ui(id: String, vol_add: float = 0.0) -> void:
	if inst:
		inst.play_ui(id, vol_add)


## A looping sound that lives on a node: the band in a bar, a piece of river, a fireplace,
## a slot machine while it spins. Call it once when the node exists (also fine before the
## world's sounds are ready). It plays only while the player is near, follows the node and
## stops by itself when the node is freed. `on = false` stops it earlier.
##     SoundDirector.loop(stage, "jazz")        SoundDirector.loop(machine, "slot_spin", false)
## Unknown names are ignored. Loop names are listed in _build_bank() (`_defloop`).
static func loop(node: Node3D, id: String, on: bool = true, vol_add: float = 0.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	var key := "%d:%s" % [node.get_instance_id(), id]
	if on:
		_loop_req[key] = {"node": node, "id": id, "vol": clampf(vol_add, -40.0, 6.0)}
	else:
		_loop_req.erase(key)


## Farm tool / chore sounds (called from Player._show_tool on every peer).
static func tool(t: String, pos: Vector3) -> void:
	if inst == null or t == "":
		return
	match t:
		"hoe":
			inst.play_at("hoe", pos)
		"seed_pouch":
			inst.play_at("seed", pos)
		"watering_can":
			inst.play_at("water", pos)
		"axe":
			inst.play_at("chop", pos)
		"feed_bucket":
			inst.play_at("bucket", pos)
		"snow_shovel":
			inst.play_at("shovel", pos)


## Emote sounds (called from Player on every peer).
static func emote(e: String, pos: Vector3) -> void:
	if inst == null:
		return
	match e:
		"cheer":
			inst.play_at("cheer", pos + Vector3(0, 1.4, 0))
		"dance":
			inst.play_at("dance", pos + Vector3(0, 1.4, 0))


func _ready() -> void:
	name = "SoundDirector"
	inst = self
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_silent = Settings.cl_bot   # bot windows in stress tests stay quiet
	_trace = "--sound-log" in OS.get_cmdline_user_args()
	_build_bank()
	if not _silent and not Settings.cl_yard:   # --- yard --- the test world loads each sound when it is first played
		_warm_sounds()
	for i in 24:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.attenuation_filter_cutoff_hz = 9000.0
		p.attenuation_filter_db = -12.0
		add_child(p)
		_pool.append(p)
		_pool_id.append("")
		_pool_t.append(-99.0)
	for i in 4:
		var a := AudioStreamPlayer.new()
		a.bus = "UI"
		add_child(a)
		_ui.append(a)
	for i in 3:
		var h := AudioStreamPlayer3D.new()
		h.bus = "SFX"
		h.unit_size = 6.0
		h.max_distance = 45.0
		h.stream = _loop(SFX + "engine_loop_idle.wav")
		add_child(h)
		_hum.append(h)
	_wind = AudioStreamPlayer.new()
	_wind.bus = "Ambience"
	_wind.stream = _loop(SFX + "wind_loop.wav")
	_wind.volume_db = -40.0
	add_child(_wind)
	_quiet_until = _now() + 4.0
	get_tree().node_added.connect(_on_node_added)
	for n in get_tree().get_nodes_in_group("players"):
		_on_node_added(n)
	for n in get_tree().get_nodes_in_group("vehicles"):
		_on_node_added(n)
	for root_name in ["Wildlife", "Animals"]:
		var r := get_parent().get_node_or_null(root_name) if get_parent() else null
		if r:
			for c in r.get_children():
				_on_node_added(c)
	Game.seats_changed.connect(_on_seats_changed)
	Game.cargo_changed.connect(_on_cargo_changed)
	Game.wanted_changed.connect(_on_wanted_changed)
	Game.buildings_changed.connect(_on_buildings)
	Game.carry_changed_for.connect(_on_carry)
	Game.fish_caught.connect(func(_f: String) -> void: play_ui("catch"))
	Game.festival_started.connect(func() -> void: play_ui("festival"))
	Events.wallet_changed.connect(_on_wallet)
	Events.missions_changed.connect(_on_missions)
	Events.xp_changed.connect(_on_xp)
	_snapshot()
	if not _silent and _wind.stream:
		_wind.play(randf() * 10.0)


func _exit_tree() -> void:
	if inst == self:
		inst = null
	if not stats.is_empty():
		print("[sound] played: ", stats)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# ------------------------------------------------------------------------------ the mix table
func _seq(pattern: String, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(pattern % i)
	return out


func _def(id: String, files: Array, db: float, unit: float, maxd: float, p0: float, p1: float, gap: float = 0.0, voices: int = 4, bus: String = "SFX") -> void:
	bank[id] = {"f": files, "db": db, "unit": unit, "max": maxd, "p0": p0, "p1": p1, "gap": gap, "voices": voices, "bus": bus}


func _defloop(id: String, file: String, db: float, unit: float, maxd: float, bus: String = "Ambience", night_only: bool = false) -> void:
	loops[id] = {"f": file, "db": db, "unit": unit, "max": maxd, "bus": bus, "night": night_only}


func _build_bank() -> void:
	# levels: file RMS + db ~ -32 for footsteps, -24..-20 for actions, -18 for big events
	_def("step_snow", _seq(IMP + "footstep_snow_%03d.ogg", 5), -12.0, 3.0, 28.0, 0.88, 1.08, 0.05, 8)
	_def("step_road", _seq(IMP + "footstep_concrete_%03d.ogg", 5), -5.0, 3.0, 28.0, 0.9, 1.08, 0.05, 8)
	_def("step_wood", _seq(IMP + "footstep_wood_%03d.ogg", 5), -10.0, 3.0, 24.0, 0.92, 1.08, 0.05, 8)
	_def("step_ice", _seq(IMP + "footstep_concrete_%03d.ogg", 5), -3.0, 3.0, 24.0, 1.2, 1.35, 0.05, 6)
	_def("jump", _seq(IMP + "footstep_snow_%03d.ogg", 5), -9.0, 3.0, 26.0, 0.72, 0.82, 0.2, 4)
	_def("land", _seq(IMP + "impactSoft_medium_%03d.ogg", 5), -8.0, 3.0, 28.0, 0.8, 0.95, 0.15, 4)
	_def("throw", [SFX + "whoosh.wav"], -12.0, 4.0, 30.0, 0.9, 1.15, 0.08, 4)
	_def("thud", _seq(IMP + "impactSoft_heavy_%03d.ogg", 5), -9.0, 5.0, 40.0, 0.85, 1.05, 0.1, 4)
	_def("pop", [UIS + "drop_001.ogg", UIS + "drop_003.ogg"], -6.0, 5.0, 35.0, 0.92, 1.1, 0.06, 4)
	_def("remove", [UIS + "drop_002.ogg", UIS + "drop_004.ogg"], -8.0, 5.0, 35.0, 0.75, 0.85, 0.06, 4)
	_def("splat", [SFX + "snow_splat_1.ogg", SFX + "snow_splat_2.ogg", SFX + "snow_splat_3.ogg"], -6.0, 5.0, 40.0, 0.9, 1.15, 0.03, 6)
	_def("cash", [SFX + "cash_register_kaching.wav"], -9.0, 6.0, 40.0, 0.97, 1.03, 0.25, 2)
	_def("coins", [SFX + "coins_jingle.wav"], -3.0, 6.0, 40.0, 0.95, 1.08, 0.25, 2)
	_def("jingle", [SFX + "jingle_bells_shake_short.wav"], -5.0, 6.0, 40.0, 0.95, 1.05, 0.3, 2)
	# farm chores
	_def("hoe", _seq(IMP + "footstep_grass_%03d.ogg", 5), -1.0, 4.0, 30.0, 0.7, 0.82, 0.1, 3)
	_def("seed", _seq(IMP + "footstep_carpet_%03d.ogg", 5), 0.0, 4.0, 25.0, 1.35, 1.6, 0.1, 3)
	_def("water", [SFX + "water_pour.wav"], -12.0, 4.0, 28.0, 0.92, 1.08, 0.3, 2)
	_def("chop", _seq(IMP + "impactWood_heavy_%03d.ogg", 5), -7.0, 6.0, 45.0, 0.9, 1.05, 0.1, 3)
	_def("bucket", _seq(IMP + "impactTin_medium_%03d.ogg", 5), -3.0, 4.0, 28.0, 0.9, 1.05, 0.1, 3)
	_def("shovel", _seq(IMP + "footstep_snow_%03d.ogg", 5), -6.0, 4.0, 28.0, 0.6, 0.7, 0.1, 3)
	_def("cheer", [SFX + "jingle_bells_shake_short.wav"], -6.0, 5.0, 35.0, 1.0, 1.12, 1.0, 2)
	_def("dance", [JIN + "pizzicato-jingles/jingles_PIZZI14.ogg"], -14.0, 5.0, 30.0, 1.0, 1.0, 2.5, 1)
	# animals (pets / chores, plus the occasional ambient call at -6 dB)
	_def("chicken", [SFX + "chicken_cluck.mp3", SFX + "chick_peeps.ogg"], -14.0, 5.0, 40.0, 0.92, 1.12, 0.8, 2)
	_def("turkey", [SFX + "chicken_cluck.mp3"], -15.0, 5.0, 40.0, 0.66, 0.74, 0.8, 2)
	_def("cow", [SFX + "cow_moo.ogg"], -13.0, 7.0, 55.0, 0.9, 1.05, 1.2, 2)
	_def("goat", [SFX + "goat_bleat.ogg"], -7.0, 6.0, 45.0, 0.9, 1.1, 1.0, 2)
	_def("sheep", [SFX + "goat_bleat.ogg"], -9.0, 6.0, 45.0, 0.7, 0.8, 1.0, 2)   # the goat's bleat, lower and slower, until a real baa is recorded
	_def("duck", [SFX + "chicken_cluck.mp3"], -13.0, 5.0, 40.0, 0.78, 0.86, 0.8, 2)   # the hen's cluck, lower, until a real quack is recorded
	_def("pig", [SFX + "pig_oink_2.mp3"], 2.0, 5.0, 40.0, 0.9, 1.1, 0.8, 2)
	_def("dog", [SFX + "dog_bark.ogg"], -11.0, 6.0, 55.0, 0.85, 1.0, 2.5, 1)
	_def("horse", [SFX + "horse_whinny.ogg"], -13.0, 7.0, 55.0, 0.85, 1.0, 3.0, 1)
	_def("donkey", [SFX + "horse_whinny.ogg"], -11.5, 6.0, 50.0, 0.65, 0.72, 3.0, 1)
	# vehicles
	_def("door_open", [SFX + "car_door_open.ogg"], -4.0, 5.0, 35.0, 0.95, 1.05, 0.2, 3)
	_def("door_close", [SFX + "car_door_close.ogg"], -11.0, 5.0, 40.0, 0.92, 1.05, 0.2, 3)
	_def("seat", _seq(IMP + "impactSoft_medium_%03d.ogg", 5), -8.0, 4.0, 25.0, 0.8, 0.9, 0.2, 2)
	_def("engine_start", [SFX + "engine_start.wav"], -3.0, 6.0, 50.0, 0.95, 1.05, 1.0, 2)
	_def("crash", _seq(IMP + "impactMetal_heavy_%03d.ogg", 5), -2.0, 8.0, 70.0, 0.8, 1.0, 0.35, 3)
	_def("crash_body", _seq(IMP + "impactPunch_heavy_%03d.ogg", 5), -8.0, 8.0, 70.0, 0.7, 0.85, 0.35, 3)
	_def("cargo", _seq(IMP + "impactWood_medium_%03d.ogg", 5), -6.0, 5.0, 35.0, 0.85, 1.0, 0.2, 3)
	_def("trunk", [SFX + "car_trunk.ogg"], -8.0, 5.0, 30.0, 0.95, 1.05, 0.4, 2)
	# town
	_def("shop_bell", [SFX + "shop_bell.ogg"], -11.0, 6.0, 30.0, 0.97, 1.03, 0.6, 2)
	_def("alarm", [SFX + "shop_alarm.wav"], -20.0, 8.0, 60.0, 1.0, 1.0, 2.0, 1)
	_def("firework", [SFX + "firework_1.wav", SFX + "firework_2.wav"], -6.0, 40.0, 420.0, 0.85, 1.15, 0.15, 4)
	_def("church_bell", _seq(IMP + "impactBell_heavy_%03d.ogg", 5), 2.0, 40.0, 500.0, 0.48, 0.5, 1.2, 2)
	_def("sleigh", [SFX + "jingle_bells_shake.wav"], -2.0, 40.0, 200.0, 0.92, 1.05, 20.0, 1)
	# hands: taking something off a shelf / picking a crate up, and putting it back down
	_def("pickup", _seq(IMP + "impactGeneric_light_%03d.ogg", 5), -3.0, 4.0, 22.0, 0.95, 1.1, 0.1, 3)
	_def("putdown", _seq(IMP + "impactWood_light_%03d.ogg", 5), -5.0, 4.0, 22.0, 0.85, 1.0, 0.1, 3)
	# ice fishing
	_def("splash", [SFX + "splash.wav"], -10.0, 5.0, 40.0, 0.92, 1.08, 0.15, 2)
	_def("reel", [SFX + "reel_click.wav"], -3.0, 4.0, 20.0, 0.94, 1.06, 0.06, 2)
	# the night: an owl in the trees, a wolf far away in the hills
	_def("owl", [SFX + "owl_hoot.wav"], -12.0, 25.0, 160.0, 0.92, 1.06, 20.0, 1, "Ambience")
	_def("wolf", [SFX + "wolf_howl.wav"], -4.0, 60.0, 420.0, 0.9, 1.05, 60.0, 1, "Ambience")
	_build_places()
	# UI-bus jingles (non-positional)
	_def("ui_coins", [SFX + "coins_jingle.wav"], -10.0, 0, 0, 1.0, 1.08, 0.6, 1, "UI")
	_def("ui_spend", [SFX + "coin_drop.ogg"], -16.0, 0, 0, 1.05, 1.15, 0.6, 1, "UI")
	_def("mission_start", [JIN + "pizzicato-jingles/jingles_PIZZI03.ogg"], -9.0, 0, 0, 1.0, 1.0, 1.0, 1, "UI")
	_def("mission_tick", [UIS + "confirmation_001.ogg"], -14.0, 0, 0, 1.0, 1.0, 0.4, 1, "UI")
	_def("mission_done", [JIN + "pizzicato-jingles/jingles_PIZZI07.ogg"], -7.0, 0, 0, 1.0, 1.0, 1.5, 1, "UI")
	_def("rank_up", [JIN + "pizzicato-jingles/jingles_PIZZI12.ogg"], -8.0, 0, 0, 1.0, 1.0, 1.5, 1, "UI")
	_def("catch", [JIN + "pizzicato-jingles/jingles_PIZZI10.ogg"], -9.0, 0, 0, 1.0, 1.0, 1.0, 1, "UI")
	_def("festival", [SFX + "jingle_bells_shake.wav"], -6.0, 0, 0, 1.0, 1.0, 5.0, 1, "UI")


## Sounds for the newer places (arcade, casino, ice rink, races, fights, garage, guide arrow,
## young animals). Other parts of the game play them by name:
##     SoundDirector.at("arc_coin", machine.global_position)     heard by everyone standing near
##     SoundDirector.ui("nav_arrived")                           only for this player, no position
##     SoundDirector.loop(node, "river")                         looping, see loop() at the top
## Levels are worked out from the measured loudness of each file (tools/audio_levels.py).
func _build_places() -> void:
	# arcade machines (old game bleeps)
	_def("arc_coin", [PLC + "arc_coin.wav"], -11.0, 3.0, 18.0, 1.0, 1.0, 0.08, 3)
	_def("arc_jump", [PLC + "arc_jump.wav"], -11.0, 3.0, 18.0, 0.97, 1.05, 0.06, 3)
	_def("arc_hit", [PLC + "arc_hit.wav"], -6.0, 3.0, 18.0, 0.95, 1.06, 0.06, 3)
	_def("arc_over", [PLC + "arc_over.wav"], -13.0, 3.0, 18.0, 1.0, 1.0, 0.5, 2)
	_def("arc_high", [PLC + "arc_high.wav"], -12.0, 3.0, 22.0, 1.0, 1.0, 0.5, 2)
	_def("arc_blip", [PLC + "arc_blip.wav"], -11.0, 3.0, 14.0, 1.0, 1.0, 0.04, 3)
	# casino (pretend money)
	_def("slot_stop", [PLC + "slot_stop.wav"], -6.0, 3.0, 18.0, 0.94, 1.06, 0.08, 3)
	_def("slot_win", [PLC + "slot_win.wav"], -6.0, 4.0, 26.0, 1.0, 1.0, 0.5, 2)
	_def("wheel_tick", [PLC + "wheel_tick.wav"], -2.0, 3.0, 18.0, 0.94, 1.06, 0.03, 4)
	_def("card_flip", [PLC + "card_flip.wav"], 0.0, 3.0, 14.0, 0.92, 1.08, 0.05, 3)
	_def("card_shuffle", [PLC + "card_shuffle.wav"], -4.0, 3.0, 16.0, 0.96, 1.04, 0.4, 2)
	_def("chip", [PLC + "chip.wav"], -2.0, 3.0, 14.0, 0.92, 1.1, 0.05, 3)
	# ice rink and cabins
	_def("skate", [PLC + "skate.wav"], -10.0, 4.0, 30.0, 0.88, 1.12, 0.12, 6)
	_def("skate_stop", [PLC + "skate_stop.wav"], -7.0, 4.0, 34.0, 0.92, 1.08, 0.2, 3)
	_def("mug_clink", [PLC + "mug_clink.wav"], -10.0, 3.0, 16.0, 0.94, 1.08, 0.2, 2)
	# races
	_def("race_beep", [PLC + "race_beep.wav"], -8.0, 12.0, 120.0, 1.0, 1.0, 0.2, 2)
	_def("race_go", [PLC + "race_go.wav"], -7.0, 12.0, 120.0, 1.0, 1.0, 0.5, 2)
	_def("crowd_cheer", [PLC + "crowd_cheer.wav"], -8.0, 15.0, 150.0, 0.94, 1.06, 1.0, 2)
	# play fights and the bear
	_def("punch", _seq(IMP + "impactPunch_medium_%03d.ogg", 5), -8.0, 4.0, 28.0, 0.92, 1.08, 0.08, 4)
	_def("punch_big", _seq(IMP + "impactPunch_heavy_%03d.ogg", 5), -6.0, 4.0, 32.0, 0.9, 1.05, 0.1, 3)
	_def("tumble", [PLC + "tumble.wav"], -8.0, 4.0, 30.0, 0.92, 1.08, 0.3, 3)
	_def("bear_growl", [PLC + "bear_growl.wav"], -5.0, 8.0, 60.0, 0.9, 1.06, 1.0, 2)
	_def("bear_roar", [PLC + "bear_roar.wav"], -5.0, 14.0, 140.0, 0.92, 1.04, 2.0, 2)
	# tuning garage
	_def("air_wrench", [PLC + "air_wrench.wav"], -3.0, 5.0, 40.0, 0.94, 1.06, 0.3, 2)
	_def("spray", [PLC + "spray.wav"], -8.0, 4.0, 24.0, 0.95, 1.05, 0.2, 2)
	_def("spray_shake", [PLC + "spray_shake.wav"], -4.0, 4.0, 20.0, 0.95, 1.05, 0.3, 2)
	# guide arrow (only for the player who follows it)
	_def("nav_arrived", [PLC + "nav_arrived.wav"], -14.0, 0, 0, 1.0, 1.0, 1.0, 1, "UI")
	_def("nav_set", [PLC + "nav_set.wav"], -12.0, 0, 0, 1.0, 1.0, 0.3, 1, "UI")
	# young animals: the grown-up call, higher and a little softer (chicks have their own peeps)
	_def("baby_chicken", [SFX + "chick_peeps.ogg"], -12.0, 4.0, 30.0, 0.95, 1.1, 1.0, 2)
	_def("baby_duck", [SFX + "chick_peeps.ogg"], -12.0, 4.0, 30.0, 0.8, 0.9, 1.0, 2)
	_def("baby_turkey", [SFX + "chick_peeps.ogg"], -12.0, 4.0, 30.0, 0.7, 0.78, 1.0, 2)
	_def("baby_cow", [SFX + "cow_moo.ogg"], -15.0, 5.0, 40.0, 1.4, 1.55, 1.0, 2)
	_def("baby_goat", [SFX + "goat_bleat.ogg"], -9.0, 5.0, 40.0, 1.35, 1.5, 1.0, 2)
	_def("baby_sheep", [SFX + "goat_bleat.ogg"], -11.0, 5.0, 40.0, 1.12, 1.25, 1.0, 2)
	_def("baby_pig", [SFX + "pig_oink_2.mp3"], 0.0, 4.0, 36.0, 1.4, 1.6, 1.0, 2)
	_def("baby_horse", [SFX + "horse_whinny.ogg"], -15.0, 6.0, 50.0, 1.3, 1.42, 1.0, 2)
	_def("baby_donkey", [SFX + "horse_whinny.ogg"], -14.0, 6.0, 50.0, 1.05, 1.15, 1.0, 2)
	_def("baby_dog", [SFX + "dog_bark.ogg"], -13.0, 5.0, 40.0, 1.5, 1.7, 1.0, 2)
	# looping place sounds, see loop()
	_defloop("jazz", PLC + "jazz_loop.wav", -7.0, 5.0, 45.0, "Music")
	_defloop("murmur", PLC + "murmur_loop.wav", -13.0, 6.0, 30.0)
	_defloop("river", PLC + "river_loop.wav", -10.0, 6.0, 40.0)
	_defloop("city_night", PLC + "city_night_loop.wav", -13.0, 30.0, 120.0, "Ambience", true)
	_defloop("fire", SFX + "fire_crackle_loop.wav", -1.0, 4.0, 32.0)
	_defloop("slot_spin", PLC + "slot_spin_loop.wav", -4.0, 3.0, 18.0, "SFX")
	_defloop("tyre_squeal", SFX + "tire_squeal_loop.wav", -12.0, 8.0, 80.0, "SFX")


## Starts, moves and stops the looping place sounds asked for through loop().
func _loops_tick(delta: float) -> void:
	for key: String in _loop_snd.keys():
		var r: Dictionary = _loop_req.get(key, {})
		var snd: AudioStreamPlayer3D = _loop_snd[key]
		if not r.is_empty() and is_instance_valid(r.node) and (r.node as Node3D).is_inside_tree():
			snd.global_position = (r.node as Node3D).global_position
	_loop_t -= delta
	if _loop_t > 0.0:
		return
	_loop_t = 0.4
	var lis := _listener()
	var night := Game.is_night()
	var near: Array = []
	for key: String in _loop_req.keys():
		var r: Dictionary = _loop_req[key]
		if not is_instance_valid(r.node) or not (r.node as Node3D).is_inside_tree():
			_loop_req.erase(key)
			continue
		var d: Dictionary = loops.get(String(r.id), {})
		if d.is_empty() or _silent or (bool(d.night) and not night):
			continue
		var dist := (r.node as Node3D).global_position.distance_to(lis)
		if dist <= float(d.max) + (6.0 if _loop_snd.has(key) else 0.0):
			near.append([dist / float(d.max), key])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var keep: Dictionary = {}
	for i in mini(near.size(), LOOP_VOICES):
		keep[String(near[i][1])] = true
	for key: String in _loop_snd.keys():
		if not keep.has(key):
			(_loop_snd[key] as AudioStreamPlayer3D).queue_free()
			_loop_snd.erase(key)
	for key: String in keep.keys():
		if _loop_snd.has(key):
			continue
		var r: Dictionary = _loop_req[key]
		var d: Dictionary = loops[String(r.id)]
		var st := _loop(String(d.f))
		if st == null:
			continue
		var snd := AudioStreamPlayer3D.new()
		snd.bus = String(d.bus)
		snd.stream = st
		snd.volume_db = float(d.db) + float(r.vol)
		snd.unit_size = float(d.unit)
		snd.max_distance = float(d.max)
		add_child(snd)
		snd.global_position = (r.node as Node3D).global_position
		snd.play(randf() * st.get_length())
		_loop_snd[key] = snd
		stats["loop:" + String(r.id)] = int(stats.get("loop:" + String(r.id), 0)) + 1
		if _trace:
			print("[snd] %.2f loop:%s d=%.1f db=%.1f" % [_now(), String(r.id), snd.global_position.distance_to(lis), snd.volume_db])


## Every sound of the mix table starts loading in the background (worker threads) as the world
## opens: loading one on first use stopped the game for 20-30 ms (the first step on wood, the
## first shop bell...). _stream() collects each one when it is first played.
var _warm: Dictionary = {}          # path -> file still being loaded in the background


func _warm_sounds() -> void:
	var paths: Array = []
	for id: String in bank:
		paths.append_array(bank[id].f)
	for id: String in loops:
		paths.append(loops[id].f)
	for path: String in paths:
		if _streams.has(path) or _warm.has(path):
			continue
		var file := padded(path)
		if ResourceLoader.exists(file) and ResourceLoader.load_threaded_request(file) == OK:
			_warm[path] = file


func _stream(path: String) -> AudioStream:
	if _streams.has(path):
		return _streams[path]
	if _warm.has(path):
		# normally long finished; if not, this waits only for the rest of that one file
		var ws := ResourceLoader.load_threaded_get(String(_warm[path])) as AudioStream
		_warm.erase(path)
		_streams[path] = ws
		return ws
	var s: AudioStream = null
	var file := padded(path)
	if ResourceLoader.exists(file):
		s = load(file)
	_streams[path] = s
	return s


## A looping copy of a WAV/OGG (the shared resource is left untouched).
func _loop(path: String) -> AudioStream:
	var s := _stream(path)
	if s == null:
		return null
	s = s.duplicate()
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	elif s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	return s


func _pick(d: Dictionary) -> AudioStream:
	var files: Array = d.f
	if files.is_empty():
		return null
	return _stream(String(files[randi() % files.size()]))


func _listener() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam else Vector3.ZERO


func _gap_ok(id: String, gap: float) -> bool:
	var now := _now()
	if now - float(_last.get(id, -99.0)) < gap:
		return false
	_last[id] = now
	return true


func play_at(id: String, pos: Vector3, vol_add: float = 0.0, pitch_mul: float = 1.0) -> void:
	var d: Dictionary = bank.get(id, {})
	if d.is_empty() or _silent or not pos.is_finite():
		return
	if float(d.unit) <= 0.0:       # a jingle without a place: plays for this player only
		play_ui(id, vol_add)
		return
	if pos.distance_to(_listener()) > float(d.max) + 2.0:
		return
	if not _gap_ok(id, float(d.gap)):
		return
	var st := _pick(d)
	if st == null:
		return
	# voice limit per id, then a free player, else steal the oldest
	var now := _now()
	var same := 0
	var free := -1
	var oldest := 0
	for i in _pool.size():
		var busy := _pool[i].playing
		if busy and _pool_id[i] == id:
			same += 1
		if not busy and free < 0:
			free = i
		if _pool_t[i] < _pool_t[oldest]:
			oldest = i
	if same >= int(d.voices):
		return
	var k := free if free >= 0 else oldest
	var p := _pool[k]
	p.stop()
	p.stream = st
	p.bus = String(d.bus)
	p.volume_db = float(d.db) + vol_add
	p.unit_size = float(d.unit)
	p.max_distance = float(d.max)
	p.pitch_scale = randf_range(float(d.p0), float(d.p1)) * pitch_mul
	p.global_position = pos
	_pool_id[k] = id
	_pool_t[k] = now
	p.play()
	stats[id] = int(stats.get(id, 0)) + 1
	played.emit(id, pos, p.volume_db)
	if _trace:
		print("[snd] %.2f %s d=%.1f db=%.1f pitch=%.2f" % [now, id, pos.distance_to(_listener()), p.volume_db, p.pitch_scale])


func play_ui(id: String, vol_add: float = 0.0) -> void:
	var d: Dictionary = bank.get(id, {})
	if d.is_empty() or _silent or _now() < _quiet_until:
		return
	if not _gap_ok(id, float(d.gap)):
		return
	var st := _pick(d)
	if st == null:
		return
	var a := _ui[_ui_next]
	_ui_next = (_ui_next + 1) % _ui.size()
	a.stream = st
	a.volume_db = float(d.db) + vol_add
	a.pitch_scale = randf_range(float(d.p0), float(d.p1))
	a.play()
	stats[id] = int(stats.get(id, 0)) + 1
	played.emit(id, Vector3.INF, a.volume_db)
	if _trace:
		print("[snd] %.2f %s ui db=%.1f" % [_now(), id, a.volume_db])


# ------------------------------------------------------------------------------ who to listen to
func _on_node_added(n: Node) -> void:
	if n is Player:
		get_tree().create_timer(0.2).timeout.connect(_hook_player.bind(n, 0))
	elif n is Vehicle:
		_vehicles[n.get_instance_id()] = {"node": n, "prev_v": Vector3.ZERO, "crash_t": 0.0, "skid": null, "kind": ""}
	elif n is Animal:
		_animals.append(n as Node3D)
	elif n is Wildlife.Critter:
		var m := String((n as Wildlife.Critter).model)
		if m in ["horse", "whitehorse", "donkey", "shiba", "husky"]:
			_animals.append(n as Node3D)
		elif m == "wolf":
			_wolves.append(n as Node3D)


func _hook_player(p: Variant, tries: int) -> void:
	if not is_instance_valid(p) or not (p as Node).is_inside_tree():
		return
	var pl := p as Player
	if pl.rig == null:
		if tries < 20:
			get_tree().create_timer(0.25).timeout.connect(_hook_player.bind(p, tries + 1))
		return
	var key := pl.get_instance_id()
	if _players.has(key):
		return
	_players[key] = {"node": pl, "air": false, "prev_vy": 0.0, "room": StoreInteriors.room_of(pl.global_position), "room_t": 0.0, "step_clip": "", "step_ph": 0.0}
	pl.rig.footfall.connect(_on_footfall.bind(pl))


static func surface_at(pos: Vector3) -> String:
	if StoreInteriors.room_of(pos) != "":
		return "wood"
	if pos.y - MapBuilder.height(pos.x, pos.z) > 0.45:
		return "wood"   # porches, decks, barn and house floors
	match TireTracks.kind_at(pos):
		TireTracks.Kind.RUBBER:
			return "road"
		TireTracks.Kind.ICE:
			return "ice"
	return "snow"


func _vy(p: Player) -> float:
	return p.velocity.y if p.is_local else p._net_vel.y


## Old path: the rig's own step timer. Only used by the simple fallback body (no walk clips);
## the animated people and animals get their steps from the clip itself in _step_tick().
func _on_footfall(running: bool, p: Player) -> void:
	if not is_instance_valid(p) or (p.rig and p.rig.human and p.rig.human.anim):
		return
	_footstep(p, 2.0 if running else -1.0)


func _footstep(p: Player, vol: float) -> void:
	if p.seat_vehicle or not (p.state in ["walk", "carry"]):
		return
	if absf(_vy(p)) > 2.5 or (p.is_local and not p.is_on_floor()):
		return
	var pos := p.global_position
	if p.carrying != "":
		vol += 1.0   # heavier steps with a crate
	play_at("step_" + surface_at(pos), _own(p, pos + Vector3(0, 0.05, 0)), vol)


## Your own steps, jumps and landings sound the same however far the camera hangs back: they
## are placed on the line from the camera to you, at most 3 m away. Other players' sounds stay
## where those players are.
func _own(p: Player, pos: Vector3, reach: float = 3.0) -> Vector3:
	if not p.is_local:
		return pos
	var lis := _listener()
	var off := pos - lis
	return pos if off.length() <= reach else lis + off.normalized() * reach


## One step sound each time a foot of the walk / run clip touches the ground.
func _step_tick(p: Player, st: Dictionary) -> void:
	var hb: HumanBody = p.rig.human if p.rig else null
	if hb == null or hb.anim == null:
		return
	var cur := String(hb.anim.current_animation)
	var clip := ""
	if cur != "":
		if cur == String(hb._names.get("Walk", "-")):
			clip = "Walk"
		elif cur == String(hb._names.get("Run", "-")) or cur == String(hb._names.get("Gallop", "-")):
			clip = "Run"
	var length := hb.anim.current_animation_length if clip != "" else 0.0
	if length <= 0.0:
		st.step_clip = ""
		return
	var ph := fposmod(hb.anim.current_animation_position / length, 1.0)
	var prev: float = st.step_ph
	st.step_ph = ph
	if String(st.step_clip) != cur:
		st.step_clip = cur   # clip just changed: start counting from here
		return
	if is_equal_approx(ph, prev):
		return
	var marks: Array = STEP_MARKS[clip]
	if hb.is_animal:
		marks = STEP_MARKS_PAWS[clip] if hb.model_id in PAW_MODELS else STEP_MARKS_HOOVES[clip]
	for m: float in marks:
		var crossed := (prev < m and ph >= m) if ph >= prev else (prev < m or ph >= m)
		if crossed:
			var vel: Vector3 = p.velocity if p.is_local else p._net_vel
			var spd := Vector2(vel.x, vel.z).length()
			if spd > 0.35:
				# four feet share the loudness of two; soft paws are quieter than hooves
				var soft := 0.0 if not hb.is_animal else (6.0 if hb.model_id in PAW_MODELS else 3.0)
				_footstep(p, lerpf(-2.0, 2.0, clampf((spd - 2.5) / 4.5, 0.0, 1.0)) - soft)
			return


# ------------------------------------------------------------------------------ per frame
func _physics_process(delta: float) -> void:
	if _silent:
		return
	var lis := _listener()
	for key in _players.keys():
		var st: Dictionary = _players[key]
		if not is_instance_valid(st.node):
			_players.erase(key)
			continue
		var p: Player = st.node
		_player_tick(p, st, delta)
	for key in _vehicles.keys():
		var vs: Dictionary = _vehicles[key]
		if not is_instance_valid(vs.node):
			_vehicles.erase(key)
			continue
		var v: Vehicle = vs.node
		if v.is_idle() and float(vs.crash_t) <= 0.0 and (vs.skid == null or not (vs.skid as AudioStreamPlayer3D).playing):
			continue   # parked, resting and silent: nothing to listen for until it is back at work
		_vehicle_tick(v, vs, lis, delta)


func _player_tick(p: Player, st: Dictionary, delta: float) -> void:
	_step_tick(p, st)
	var vy := _vy(p)
	var prev: float = st.prev_vy
	st.prev_vy = vy
	if p.seat_vehicle or not (p.state in ["walk", "carry"]):
		st.air = false
	elif not bool(st.air) and vy > 3.5 and prev < 2.0:
		st.air = true
		play_at("jump", _own(p, p.global_position))
	elif vy < -3.0:
		st.air = true
	elif bool(st.air) and prev < -2.0 and absf(vy) < 0.8 and (not p.is_local or p.is_on_floor()):
		st.air = false
		play_at("land", _own(p, p.global_position), clampf((-prev - 6.0) * 0.6, -3.0, 4.0))
		play_at("step_" + surface_at(p.global_position), _own(p, p.global_position), 1.0, 0.85)
	elif p.is_local and p.is_on_floor() and absf(vy) < 0.8:
		st.air = false
	# store door bell: walking into / out of a walk-in store
	st.room_t = float(st.room_t) - delta
	if float(st.room_t) <= 0.0:
		st.room_t = 0.25
		var room := StoreInteriors.room_of(p.global_position)
		if room != String(st.room):
			if room != "":
				# your own bell always reaches you, also while the camera is still catching up
				play_at("shop_bell", _own(p, StoreInteriors.entrance(room) + Vector3(0, 2.2, 0), 6.0))
			else:
				play_at("shop_bell", _own(p, p.global_position + Vector3(0, 2.0, 0), 6.0), -4.0)
			st.room = room


func _vehicle_tick(v: Vehicle, vs: Dictionary, lis: Vector3, delta: float) -> void:
	var far := v.global_position.distance_to(lis) > 90.0
	var mine := v.is_multiplayer_authority() or not Net.is_online()
	var vel: Vector3 = v.linear_velocity if mine else v.net_velocity()
	var prev: Vector3 = vs.prev_v
	vs.prev_v = vel
	vs.crash_t = maxf(0.0, float(vs.crash_t) - delta)
	if far or v.vtype == "sled":
		_skid(v, vs, 0.0, "")
		return
	# crash: a sudden change of velocity (only counts while moving)
	var dv := (vel - prev).length()
	# (not for 1.5 s after somebody got in or out, and not for speeds no car can reach)
	if dv > 7.0 and prev.length() > 5.0 and prev.length() < 90.0 and float(vs.crash_t) <= 0.0 and _now() > _quiet_until:
		vs.crash_t = 0.6
		var loud := clampf((dv - 7.0) / 12.0, 0.0, 1.0)
		if _trace:
			print("[snd] crash %s dv=%.1f before=%.1f after=%.1f m/s mine=%s frozen=%s" % [v.vtype, dv, prev.length(), vel.length(), mine, v.freeze])
		play_at("crash", v.global_position, lerpf(-8.0, 0.0, loud))
		play_at("crash_body", v.global_position, lerpf(-6.0, 0.0, loud))
	# skids / burnouts
	var amt := 0.0
	var kind := ""
	var speed := Vector2(vel.x, vel.z).length()
	if Game.driver_of(String(v.name)) != 0:
		if mine:
			for w in v.wheels:
				if bool(w.get("grounded", false)):
					var s := float(w.get("slip", 0.0))
					if s > amt:
						amt = s
						kind = String(w.get("surface", "snow"))
			amt = clampf((amt - 0.3) / 0.5, 0.0, 1.0) * clampf(speed / 6.0, 0.0, 1.0)
		else:
			amt = clampf((absf(v.drift_amount) - 0.15) / 0.5, 0.0, 1.0) * clampf(speed / 6.0, 0.0, 1.0)
			kind = "asphalt" if TireTracks.kind_at(v.global_position) == TireTracks.Kind.RUBBER else "snow"
		if v.is_burnout:
			amt = maxf(amt, 0.85)
			if kind == "":
				kind = "asphalt" if TireTracks.kind_at(v.global_position) == TireTracks.Kind.RUBBER else "snow"
	_skid(v, vs, amt, kind)


func _skid(v: Vehicle, vs: Dictionary, amt: float, kind: String) -> void:
	var p: AudioStreamPlayer3D = vs.skid
	if amt <= 0.02:
		if p and p.playing:
			p.volume_db = move_toward(p.volume_db, -50.0, 3.0)
			if p.volume_db <= -49.0:
				p.stop()
		return
	var want := "squeal" if kind in ["asphalt", ""] else "snow"
	if p == null:
		p = AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 7.0
		p.max_distance = 70.0
		p.volume_db = -50.0
		v.add_child(p)
		vs.skid = p
	if String(vs.kind) != want or p.stream == null:
		vs.kind = want
		p.stream = _loop(SFX + ("tire_squeal_loop.wav" if want == "squeal" else "snow_skid_loop.wav"))
	if not p.playing:
		p.play(randf() * 1.5)
	var target := lerpf(-30.0, -15.0, amt) if want == "squeal" else lerpf(-24.0, -10.0, amt)
	if kind == "ice":
		target -= 8.0
	p.volume_db = move_toward(p.volume_db, target, 2.5)
	p.pitch_scale = lerpf(0.9, 1.08, amt) if want == "squeal" else lerpf(0.85, 1.15, amt)


func _process(delta: float) -> void:
	if _silent:
		return
	var cam := get_viewport().get_camera_3d()
	if cam and cam.doppler_tracking == Camera3D.DOPPLER_TRACKING_DISABLED:
		cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP   # police sirens swoosh by
	_ambience(delta)
	_animal_calls(delta)
	_traffic_hum(delta)
	_campfire(delta)
	_loops_tick(delta)


# ------------------------------------------------------------------------------ ambience
func _local_player() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


func _ambience(delta: float) -> void:
	if _wind == null or _wind.stream == null or not Game.active:
		return
	var lp := _local_player()
	var night := Game.is_night()
	var target := -12.0 if night else -16.0
	if lp:
		if StoreInteriors.room_of(lp.global_position) != "":
			target -= 16.0
		elif lp.seat_vehicle:
			# rushing air: quiet at town speed, clearly there flat out on the highway
			var fast := clampf(((lp.seat_vehicle as Vehicle).net_velocity().length() * 3.6 - 60.0) / 190.0, 0.0, 1.0)
			target += lerpf(-7.0, 5.0, fast)
			_wind.pitch_scale = lerpf(_wind.pitch_scale, 1.0 + fast * 0.35, minf(delta * 2.0, 1.0))
		elif lp.global_position.y > MapBuilder.height(lp.global_position.x, lp.global_position.z) + 6.0:
			target += 3.0   # up high (roofs, hills): more wind
	if lp == null or not lp.seat_vehicle:
		_wind.pitch_scale = move_toward(_wind.pitch_scale, 1.0, delta)
	_wind.volume_db = move_toward(_wind.volume_db, target, delta * 6.0)
	if not _wind.playing:
		_wind.play()
	# far-off sleigh bells now and then at night
	_bells_t -= delta
	if night and _bells_t <= 0.0 and lp:
		_bells_t = randf_range(45.0, 100.0)
		var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		play_at("sleigh", _listener() + dir * 70.0 + Vector3(0, 5, 0))
	# an owl in the trees now and then at night, and - rarely - a wolf far away in the hills
	if night and lp and StoreInteriors.room_of(lp.global_position) == "":
		_owl_t -= delta
		_wolf_t -= delta
		if _owl_t <= 0.0:
			_owl_t = randf_range(50.0, 110.0)
			var od := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
			play_at("owl", _listener() + od * randf_range(40.0, 60.0) + Vector3(0, 8, 0))
		if _wolf_t <= 0.0:
			_wolf_t = randf_range(150.0, 280.0)
			play_at("wolf", _wolf_spot())
	# the chapel bell rings at noon and at six in the evening
	var h := int(Game.hour())
	if (h == 12 or h == 18) and _last_bell_hour != h and Game.hour() - h < 0.1:
		_last_bell_hour = h
		for i in 3:
			get_tree().create_timer(i * 1.6).timeout.connect(func() -> void: play_at("church_bell", CHAPEL_BELL))
	elif h != 12 and h != 18:
		_last_bell_hour = -1


## Where tonight's howl comes from: the real wolves on the map when they are in earshot (never
## closer than 120 m, a howl is a far-away sound), else somewhere out in the hills.
func _wolf_spot() -> Vector3:
	var lis := _listener()
	var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(140.0, 200.0)
	for i in range(_wolves.size() - 1, -1, -1):
		var wv: Variant = _wolves[i]
		if not is_instance_valid(wv):
			_wolves.remove_at(i)
			continue
		var to := (wv as Node3D).global_position - lis
		if to.length() < 300.0 and to.length() > 1.0:
			off = to.normalized() * maxf(to.length(), 120.0)
	return lis + off + Vector3(0, 2, 0)


## The campfires crackle (the warming hut at Frosty Pond, the campground): one looping 3D
## voice that sits on the nearest fire. A fire is a campfire model with its light, or any node
## in the group "campfire" (so new places can have one too).
func _campfire(delta: float) -> void:
	_fire_t -= delta
	if _fire_t > 0.0:
		return
	_fire_t = 1.5
	var lis := _listener()
	var fires: Array = get_tree().get_nodes_in_group("campfire")
	for l in get_tree().get_nodes_in_group("always_light"):
		var par := l.get_parent()
		if par and "campfire" in par.scene_file_path:
			fires.append(par)
	var best: Node3D = null
	var best_d := 45.0
	for n: Variant in fires:
		var f := n as Node3D
		if f and f.is_inside_tree() and f.is_visible_in_tree():
			var dist := f.global_position.distance_to(lis)
			if dist < best_d:
				best_d = dist
				best = f
	if best == null:
		if _fire_snd and _fire_snd.playing:
			_fire_snd.stop()
		return
	if _fire_snd == null:
		_fire_snd = AudioStreamPlayer3D.new()
		_fire_snd.bus = "Ambience"
		_fire_snd.stream = _loop(SFX + "fire_crackle_loop.wav")
		_fire_snd.volume_db = -1.0
		_fire_snd.unit_size = 4.0
		_fire_snd.max_distance = 32.0
		add_child(_fire_snd)
	_fire_snd.global_position = best.global_position + Vector3(0, 0.4, 0)
	if not _fire_snd.playing and _fire_snd.stream:
		_fire_snd.play(randf() * 5.0)


func _animal_calls(delta: float) -> void:
	_animal_t -= delta
	if _animal_t > 0.0 or _animals.is_empty():
		return
	_animal_t = randf_range(11.0, 24.0)
	var lis := _listener()
	var near: Array[Node3D] = []
	for i in range(_animals.size() - 1, -1, -1):
		var av: Variant = _animals[i]
		if not is_instance_valid(av):
			_animals.remove_at(i)
			continue
		var a: Node3D = av
		if a.global_position.distance_to(lis) < 40.0:
			near.append(a)
	if near.is_empty():
		return
	var a: Node3D = near[randi() % near.size()]
	var id := ""
	if a is Animal:
		id = String((a as Animal).type)
		if Game.is_night() and id in ["chicken", "turkey", "duck"]:
			return   # the birds are asleep
	elif a is Wildlife.Critter:
		var m := String((a as Wildlife.Critter).model)
		id = "dog" if m in ["shiba", "husky"] else ("donkey" if m == "donkey" else "horse")
	play_at(id, a.global_position + Vector3(0, 0.8, 0), -6.0)


## A soft engine hum on the three nearest traffic / freight / police cars.
func _traffic_hum(delta: float) -> void:
	_hum_t -= delta
	if _hum_t <= 0.0:
		_hum_t = 0.5
		var lis := _listener()
		var cars: Array = []
		for g in ["traffic", "npc_cars"]:
			for c in get_tree().get_nodes_in_group(g):
				var n := c as Node3D
				if n and n.is_visible_in_tree():
					var d := n.global_position.distance_to(lis)
					if d < 40.0:
						cars.append([d, n])
		cars.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		for i in _hum.size():
			var h := _hum[i]
			if i < cars.size():
				_hum_car[i] = cars[i][1]
				if not h.playing and h.stream:
					h.play(randf() * 0.5)
			else:
				_hum_car[i] = null
				if h.playing:
					h.stop()
	for i in _hum.size():
		var h := _hum[i]
		var car: Variant = _hum_car[i]
		if not is_instance_valid(car) or not h.playing:
			continue
		var n := car as Node3D
		h.global_position = n.global_position
		var spd := 0.0
		if n.has_method("net_velocity"):
			spd = (n.call("net_velocity") as Vector3).length()
		var heavy := n is CargoTruck
		h.pitch_scale = (0.6 if heavy else 0.75) + clampf(spd / 20.0, 0.0, 1.0) * 0.5
		h.volume_db = lerpf(-28.0, -21.0, clampf(spd / 15.0, 0.0, 1.0)) + (2.0 if heavy else 0.0)


# ------------------------------------------------------------------------------ synced events
func _snapshot() -> void:
	_seats_prev = {}
	for vn in Game.seats:
		_seats_prev[vn] = (Game.seats[vn] as Array).duplicate()
	_wallet_prev = Game.wallet
	_missions_prev = _mission_marks()
	_wanted_prev = Game.wanted.duplicate()
	_builds_prev = _build_spots()
	_carry_prev = Game.carry.duplicate()


func _build_spots() -> Dictionary:
	var out: Dictionary = {}
	for b: Variant in Game.buildings:
		if b is Dictionary:
			var x := float((b as Dictionary).get("x", 0.0))
			var z := float((b as Dictionary).get("z", 0.0))
			out[int((b as Dictionary).get("id", 0))] = Vector3(x, MapBuilder.height(x, z) + 0.6, z)
	return out


## Something was built or taken down on the ranch (by anyone): a soft pop where it now
## stands, a lower "un-pop" where it stood.
func _on_buildings() -> void:
	var now := _build_spots()
	var before := _builds_prev
	_builds_prev = now
	if _now() < _quiet_until:
		return
	var added: Array = []
	var gone: Array = []
	for id: Variant in now:
		if not before.has(id):
			added.append(now[id])
	for id: Variant in before:
		if not now.has(id):
			gone.append(before[id])
	if added.size() + gone.size() > 3:
		return   # a whole save arriving at once, not somebody building
	for pos: Vector3 in gone:
		play_at("remove", pos)
	for pos: Vector3 in added:
		if _now() - float(_last.get("pop", -99.0)) > 0.5:   # the builder's own pop already played
			play_at("pop", pos)


## Hands: taking something off a shelf or picking a crate up, and putting it back down. A
## small soft knock at that player, for everyone nearby. Eating the last bite stays silent.
func _on_carry(peer: int, item: String) -> void:
	var before := String(_carry_prev.get(peer, ""))
	_carry_prev[peer] = item
	if _now() < _quiet_until or (before == "") == (item == ""):
		return
	for n in get_tree().get_nodes_in_group("players"):
		var p := n as Player
		if p == null or p.peer_id != peer:
			continue
		if p.seat_vehicle:
			return
		var pos := p.global_position + Vector3(0, 1.0, 0)
		if item != "":
			play_at("pickup", pos)
		elif not (before.begins_with("food:") and StoreInteriors.room_of(p.global_position) == ""):
			play_at("putdown", pos)
		return


func _on_seats_changed(vname: String) -> void:
	var now: Array = (Game.seats.get(vname, []) as Array).duplicate()
	var before: Array = _seats_prev.get(vname, [])
	_seats_prev[vname] = now
	if _now() < _quiet_until:
		return
	var v := _vehicle_by_name(vname)
	if v == null:
		return
	# getting in or out is never a crash, whatever the car body does in that moment
	(_vehicles[v.get_instance_id()] as Dictionary).crash_t = 1.5
	var changed := 0
	var got_in := false
	for i in maxi(now.size(), before.size()):
		var a := int(before[i]) if i < before.size() else 0
		var b := int(now[i]) if i < now.size() else 0
		if a != b:
			changed += 1
			got_in = got_in or b != 0
	if changed == 0:
		return
	var pos := v.global_position + Vector3(0, 1.0, 0)
	var vid := v.get_instance_id()
	if v.vtype in DOORLESS:
		play_at("seat", pos)
	else:
		play_at("door_open", pos)
		# the timers remember the car by number, not the car itself: a car that is gone when the
		# timer rings (session ended, car sold) must not print "Lambda capture ... was freed"
		get_tree().create_timer(0.45).timeout.connect(func() -> void:
			var vv := instance_from_id(vid) as Vehicle
			if vv:
				play_at("door_close", vv.global_position + Vector3(0, 1.0, 0)))
	var a0 := int(before[0]) if before.size() > 0 else 0
	var b0 := int(now[0]) if now.size() > 0 else 0
	if got_in and a0 == 0 and b0 != 0 and v.vtype != "sled":
		get_tree().create_timer(0.7).timeout.connect(func() -> void:
			var vv := instance_from_id(vid) as Vehicle
			if vv:
				play_at("engine_start", vv.global_position))


func _vehicle_by_name(vname: String) -> Vehicle:
	for key in _vehicles:
		var vv: Variant = _vehicles[key].node
		if is_instance_valid(vv) and String((vv as Vehicle).name) == vname:
			return vv
	return null


func _on_cargo_changed(vname: String) -> void:
	if _now() < _quiet_until:
		return
	var v := _vehicle_by_name(vname)
	if v:
		play_at("cargo", v.global_position + Vector3(0, 1.0, 0))
		play_at("trunk", v.global_position + Vector3(0, 1.0, 0), -2.0)


func _on_wanted_changed() -> void:
	for peer in Game.wanted:
		var s := int(Game.wanted[peer])
		if s > int(_wanted_prev.get(peer, 0)):
			for p in get_tree().get_nodes_in_group("players"):
				if p is Player and (p as Player).peer_id == int(peer):
					play_at("alarm", (p as Player).global_position + Vector3(0, 2.0, 0))
	_wanted_prev = Game.wanted.duplicate()


## Money in the shared wallet: a soft coin jingle when it goes up, a small coin drop when it
## goes down. Skipped when a till / stand ka-ching already played right there.
func _on_wallet(cents: int) -> void:
	var delta := cents - _wallet_prev
	_wallet_prev = cents
	if _now() < _quiet_until or absi(delta) < 50:
		return
	if _now() - float(_last.get("cash", -99.0)) < 1.2:
		return
	if delta > 0:
		play_ui("ui_coins")
	else:
		play_ui("ui_spend")


func _mission_marks() -> Dictionary:
	var m: Dictionary = {}
	for id in ["tree_rush", "gift_run"]:
		var d: Variant = Game.missions.get(id, {})
		if d is Dictionary:
			m[id] = String((d as Dictionary).get("state", ""))
			m[id + "_n"] = int((d as Dictionary).get("delivered", 0)) + 100 - ((d as Dictionary).get("left", []) as Array).size()
	var done: Variant = Game.missions.get("done", [])
	m["done"] = (done as Array).size() if done is Array else 0
	return m


func _on_missions() -> void:
	var now := _mission_marks()
	var before := _missions_prev
	_missions_prev = now
	if before.is_empty():
		return
	if int(now.get("done", 0)) > int(before.get("done", 0)):
		play_ui("mission_done")
		return
	for id in ["tree_rush", "gift_run"]:
		if String(now.get(id, "")) == "active" and String(before.get(id, "")) != "active":
			play_ui("mission_start")
			return
		if String(now.get(id, "")) == "active" and int(now.get(id + "_n", 0)) > int(before.get(id + "_n", 0)):
			play_ui("mission_tick")
			return


func _on_xp(_xp: int, rank: int) -> void:
	if _rank_prev >= 0 and rank > _rank_prev:
		play_ui("rank_up")
	_rank_prev = rank
