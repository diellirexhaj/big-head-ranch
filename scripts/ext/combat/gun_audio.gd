class_name GunAudio
extends Node
## Gun sounds (combat seat): a small pool of 3D players on the SFX bus. The sounds are made by code
## (tools/gen_sfx_guns.py, no samples, no AI) and loaded once while the world is built, so the first
## shot plays at once. Loud shots carry far (a shot is heard across the valley), clicks only up close.

const DIR := "res://assets/audio/guns/"
## name -> [file, volume dB, unit size, max distance, pitch low, pitch high]
const BANK := {
	"g_pistol": ["shot_pistol", -3.0, 9.0, 160.0, 0.95, 1.06],
	"g_revolver": ["shot_revolver", -1.0, 11.0, 200.0, 0.94, 1.03],
	"g_lever": ["shot_rifle", -2.0, 12.0, 240.0, 0.95, 1.04],
	"g_double": ["shot_shotgun", 0.0, 12.0, 220.0, 0.95, 1.04],
	"g_pump": ["shot_pump", -0.5, 12.0, 220.0, 0.95, 1.04],
	"g_scoped": ["shot_sniper", 0.0, 14.0, 320.0, 0.97, 1.02],
	"g_flare": ["shot_flare", -4.0, 8.0, 120.0, 0.95, 1.05],
	"g_spud": ["shot_spud", -1.0, 9.0, 120.0, 0.9, 1.08],
	"g_rocket": ["shot_rocket", -3.0, 10.0, 180.0, 0.95, 1.05],
	"cyc_lever": ["cyc_lever", -8.0, 3.0, 30.0, 0.95, 1.05],
	"cyc_pump": ["cyc_pump", -6.0, 3.0, 30.0, 0.95, 1.05],
	"cyc_bolt": ["cyc_bolt", -8.0, 3.0, 30.0, 0.95, 1.05],
	"rl_mag": ["rl_mag", -8.0, 3.0, 25.0, 0.95, 1.05],
	"rl_shell": ["rl_shell", -9.0, 3.0, 25.0, 0.9, 1.1],
	"rl_cyl": ["rl_cyl", -8.0, 3.0, 25.0, 0.95, 1.05],
	"rl_break": ["rl_break", -8.0, 3.0, 25.0, 0.95, 1.05],
	"empty": ["empty", -6.0, 3.0, 20.0, 0.95, 1.05],
	"ping": ["ping_1", -9.0, 5.0, 60.0, 0.85, 1.15],
	"ping2": ["ping_2", -9.0, 5.0, 60.0, 0.85, 1.15],
	"ding": ["tgt_ding", -5.0, 8.0, 90.0, 0.92, 1.08],
	"thock": ["tgt_thock", -5.0, 5.0, 45.0, 0.9, 1.1],
	"bottle": ["bottle", -5.0, 6.0, 60.0, 0.9, 1.1],
	"range_start": ["range_start", -6.0, 10.0, 80.0, 1.0, 1.0],
	"range_end": ["range_end", -6.0, 10.0, 80.0, 1.0, 1.0],
}

var _streams := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _silent := false


func _ready() -> void:
	name = "GunAudio"
	_silent = Settings.cl_bot
	for k: String in BANK:
		var path := DIR + String(BANK[k][0]) + ".wav"
		if ResourceLoader.exists(path):
			_streams[k] = load(path)
	for i in 10:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.attenuation_filter_cutoff_hz = 7000.0
		p.attenuation_filter_db = -10.0
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p)
		_pool.append(p)


func play(id: String, at: Vector3, vol_add: float = 0.0) -> void:
	if _silent or not _streams.has(id) or _pool.is_empty():
		return
	var d: Array = BANK[id]
	var p := _pool[_next % _pool.size()]
	_next += 1
	p.stream = _streams[id]
	p.global_position = at
	p.volume_db = float(d[1]) + vol_add
	p.unit_size = float(d[2])
	p.max_distance = float(d[3])
	p.pitch_scale = randf_range(float(d[4]), float(d[5]))
	p.play()


func has(id: String) -> bool:
	return _streams.has(id)
