class_name PlaneSound
extends Node3D
## The sounds of one aircraft, made by code (no sound files): engine drone by throttle and speed, wind by
## speed, wheel rumble on the ground, the stall buzz. The four short loops are worked out once and shared by
## every plane. A sound that would be silent is not playing; a resting plane plays nothing.

const RATE := 22050
static var _loops: Dictionary = {}

var _eng: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _roll: AudioStreamPlayer3D
var _buzz: AudioStreamPlayer3D


static func loop(kind: String) -> AudioStreamWAV:
	if _loops.has(kind):
		return _loops[kind]
	var secs := 1.0
	var n := int(RATE * secs)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var lp := 0.0
	var lp2 := 0.0
	# noise that loops without a click: the first samples are blended into the last
	var noise := PackedFloat32Array()
	noise.resize(n)
	for i in n:
		noise[i] = rng.randf_range(-1.0, 1.0)
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		match kind:
			"engine":
				# a small flat engine at 55 firings a second and the two-blade propeller beating with it
				var f := 55.0
				for h in range(1, 9):
					s += sin(TAU * f * h * t + h * 0.7) * (1.0 / h) * (1.3 if h % 2 == 0 else 1.0)
				var puls := pow(maxf(sin(TAU * f * t), 0.0), 3.0)
				lp = lerpf(lp, noise[i], 0.25)
				s = s * 0.3 + puls * 0.5 + lp * 0.12 * (0.6 + 0.4 * sin(TAU * 11.0 * t))
				s *= 0.55
			"wind":
				lp = lerpf(lp, noise[i], 0.18)
				lp2 = lerpf(lp2, lp, 0.3)
				s = lp2 * 1.6 * (0.8 + 0.2 * sin(TAU * 2.0 * t))
			"roll":
				lp = lerpf(lp, noise[i], 0.05)
				s = lp * 3.0 * (0.75 + 0.25 * sin(TAU * 9.0 * t))
			"buzz":
				var gate := 1.0 if fmod(t * 6.0, 1.0) < 0.6 else 0.0
				s = (signf(sin(TAU * 440.0 * t)) * 0.25 + sin(TAU * 880.0 * t) * 0.15) * gate
		# fade the seam of the noise loops
		if kind != "engine" and kind != "buzz":
			var edge := minf(float(i), float(n - 1 - i)) / (RATE * 0.03)
			s *= clampf(edge, 0.0, 1.0) * 0.5 + 0.5
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = n
	st.data = data
	_loops[kind] = st
	return st


func _player(kind: String, unit: float, far: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.bus = "SFX"
	a.stream = loop(kind)
	a.unit_size = unit
	a.max_distance = far
	a.volume_db = -30.0
	add_child(a)
	return a


func build(p: Aircraft) -> void:
	position = Vector3(0, 1.2, -1.5)
	if DisplayServer.get_name() == "headless":
		return
	_eng = _player("engine", 10.0, 260.0)
	_wind = _player("wind", 5.0, 40.0)
	_roll = _player("roll", 5.0, 50.0)
	_buzz = _player("buzz", 4.0, 12.0)
	set_meta("plane", p.name)


func _play(a: AudioStreamPlayer3D, on: bool, db: float, pitch_s: float) -> void:
	if a == null:
		return
	if not on:
		if a.playing:
			a.stop()
		return
	a.volume_db = db
	a.pitch_scale = clampf(pitch_s, 0.3, 3.0)
	if not a.playing:
		a.play()


func update(p: Aircraft, _dt: float) -> void:
	if _eng == null:
		return
	var rpm := p._prop_spd
	var v := p.net_velocity().length()
	var flying := p.is_flying()
	_play(_eng, rpm > 0.03, lerpf(-20.0, -7.0, clampf(rpm, 0.0, 1.0)), 0.6 + rpm * 0.7 + clampf(v / 80.0, 0.0, 0.25))
	var wind := clampf((v - 9.0) / 45.0, 0.0, 1.0)
	_play(_wind, wind > 0.02, lerpf(-30.0, -11.0, wind), 0.7 + wind * 0.7)
	var roll := 0.0 if flying else clampf((v - 1.5) / 18.0, 0.0, 1.0)
	_play(_roll, roll > 0.02, lerpf(-28.0, -12.0, roll), 0.45 + roll * 0.5)
	_play(_buzz, p.stall_warn > 0.55, -16.0, 1.0)


func silence() -> void:
	for a: AudioStreamPlayer3D in [_eng, _wind, _roll, _buzz]:
		if a and a.playing:
			a.stop()
