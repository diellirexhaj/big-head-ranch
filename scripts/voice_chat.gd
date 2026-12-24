class_name VoiceChat
extends Node
## Proximity voice chat. The local player captures the microphone, resamples to exactly 8 kHz mono,
## IMA-ADPCM encodes 60 ms packets (4 bits/sample = 240 bytes) and sends them only to players
## within RANGE metres. Receivers play them through a 3D voice that follows the speaker's head.
## Works on any transport (Steam or ENet) because it is just small unreliable RPC packets.

const RATE := 8000
const PACKET := 480          # samples per packet (60 ms)
const RANGE := 40.0          # metres: beyond this, nobody receives your voice

const IMA_STEPS := [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
const IMA_INDEX := [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]

var player: Player
var capture: AudioEffectCapture
var mic: AudioStreamPlayer
var talking := false
var test_tone := false
var _in := PackedFloat32Array()   # mono input at the device mix rate
var _in_pos := 0.0
var _acc := PackedFloat32Array()  # resampled 8 kHz samples waiting to be packed
var _hang := 0.0
var _phase := 0.0
var _mouth_t := 0.0
var sent_packets := 0


## IMA ADPCM: 4 bits per sample. Packet = [predictor lo, hi, index, n lo, n hi] + nibbles.
static func encode(samples: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	var pred := 0
	var idx := 0
	if samples.size() > 0:
		pred = clampi(int(samples[0] * 32767.0), -32768, 32767)
		# start with a step size that matches how fast the signal moves
		var d := 0.0
		var m := mini(samples.size() - 1, 8)
		for i in m:
			d += absf(samples[i + 1] - samples[i]) * 32767.0
		d /= float(maxi(1, m))
		while idx < 88 and int(IMA_STEPS[idx]) < int(d):
			idx += 1
	out.append(pred & 0xFF)
	out.append((pred >> 8) & 0xFF)
	out.append(idx)
	out.append(samples.size() & 0xFF)
	out.append((samples.size() >> 8) & 0xFF)
	var byte := 0
	for i in samples.size():
		var target := clampi(int(samples[i] * 32767.0), -32768, 32767)
		var step: int = IMA_STEPS[idx]
		var diff := target - pred
		var code := 0
		if diff < 0:
			code = 8
			diff = -diff
		var vpdiff := step >> 3
		if diff >= step:
			code |= 4
			diff -= step
			vpdiff += step
		if diff >= step >> 1:
			code |= 2
			diff -= step >> 1
			vpdiff += step >> 1
		if diff >= step >> 2:
			code |= 1
			vpdiff += step >> 2
		pred = clampi(pred - vpdiff if (code & 8) != 0 else pred + vpdiff, -32768, 32767)
		idx = clampi(idx + int(IMA_INDEX[code]), 0, 88)
		if i % 2 == 0:
			byte = code
		else:
			out.append(byte | (code << 4))
	if samples.size() % 2 == 1:
		out.append(byte)
	return out


static func decode(data: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if data.size() < 5:
		return out
	var pred := data[0] | (data[1] << 8)
	if pred >= 32768:
		pred -= 65536
	var idx := clampi(data[2], 0, 88)
	var n := mini(data[3] | (data[4] << 8), (data.size() - 5) * 2)
	out.resize(n)
	for i in n:
		var b := data[5 + i / 2]
		var code := (b & 0x0F) if i % 2 == 0 else (b >> 4)
		var step: int = IMA_STEPS[idx]
		var vpdiff := step >> 3
		if code & 4:
			vpdiff += step
		if code & 2:
			vpdiff += step >> 1
		if code & 1:
			vpdiff += step >> 2
		pred = clampi(pred - vpdiff if (code & 8) != 0 else pred + vpdiff, -32768, 32767)
		idx = clampi(idx + int(IMA_INDEX[code]), 0, 88)
		out[i] = float(pred) / 32768.0
	return out


func _ready() -> void:
	var bus := AudioServer.get_bus_index("Mic")
	if bus == -1:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Mic")
		AudioServer.set_bus_mute(bus, true)
		AudioServer.add_bus_effect(bus, AudioEffectCapture.new())
	capture = AudioServer.get_bus_effect(bus, 0) as AudioEffectCapture
	test_tone = Settings.cl_voice_test
	Events.settings_changed.connect(_apply_mode)
	_apply_mode()


func _apply_mode() -> void:
	# Open mic starts right away; push-to-talk opens the mic only on the first press of C
	# (an always-open mic would switch Bluetooth headsets into low-quality hands-free mode).
	if Settings.voice_mode == 2:
		_open_mic()
	elif Settings.voice_mode == 0:
		_close_mic()


func _open_mic() -> void:
	if mic != null or test_tone or DisplayServer.get_name() == "headless":
		return
	mic = AudioStreamPlayer.new()
	mic.stream = AudioStreamMicrophone.new()
	mic.bus = "Mic"
	add_child(mic)
	mic.play()
	_in.clear()
	_in_pos = 0.0


func _close_mic() -> void:
	if mic != null:
		mic.queue_free()
		mic = null
	if capture:
		capture.clear_buffer()


func _process(delta: float) -> void:
	if player == null or not player.is_local:
		return
	if Settings.voice_mode == 1 and mic == null and Input.is_action_pressed("voice_ptt") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_open_mic()
	if test_tone:
		# --voice-test: a warbling tone stands in for a microphone
		var n := int(RATE * delta)
		for i in n:
			_phase += 220.0 * (1.0 + 0.3 * sin(Time.get_ticks_msec() * 0.004)) / float(RATE)
			_acc.append(sin(_phase * TAU) * 0.4)
	elif mic != null and capture:
		var avail := capture.get_frames_available()
		if avail > 0:
			var buf := capture.get_buffer(avail)
			var gain := Settings.mic_gain
			for f in buf:
				_in.append((f.x + f.y) * 0.5 * gain)
			# resample to exactly 8 kHz whatever the device rate is (44.1k, 48k, ...)
			var step := AudioServer.get_mix_rate() / float(RATE)
			while _in_pos + step <= float(_in.size()):
				var a := int(_in_pos)
				var b := int(_in_pos + step)
				var sum := 0.0
				for k in range(a, b):
					sum += _in[k]
				_acc.append(clampf(sum / float(maxi(1, b - a)), -1.0, 1.0))
				_in_pos += step
			var drop := int(_in_pos)
			if drop > 0:
				_in = _in.slice(drop)
				_in_pos -= float(drop)
	else:
		talking = false
		return
	_mouth_t -= delta
	while _acc.size() >= PACKET:
		var chunk := _acc.slice(0, PACKET)
		_acc = _acc.slice(PACKET)
		var rms := 0.0
		for s in chunk:
			rms += s * s
		rms = sqrt(rms / float(PACKET))
		var want := false
		match Settings.voice_mode:
			1:
				want = Input.is_action_pressed("voice_ptt") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			2:
				if rms > Settings.mic_threshold:
					_hang = 0.45
				want = _hang > 0.0
		if test_tone:
			want = true
		_hang -= float(PACKET) / float(RATE)
		talking = want
		if not want:
			continue
		_send(encode(chunk))
		if _mouth_t <= 0.0 and player.rig:
			player.rig.set_expression("open", 0.1)
			_mouth_t = 0.2


func _send(data: PackedByteArray) -> void:
	if not Net.is_online():
		return
	var world := player.get_tree().get_first_node_in_group("world")
	if world == null:
		return
	for id in Net.targets():
		var other := world.players_root.get_node_or_null(str(id)) as Node3D
		if other and other.global_position.distance_to(player.global_position) <= RANGE * 1.1:
			player._rpc_voice.rpc_id(id, data)
			sent_packets += 1


# ======================================================================== receiving side
## Plays someone else's voice from their head. One per remote player, created on first packet.
class VoiceOut extends AudioStreamPlayer3D:
	var playback: AudioStreamGeneratorPlayback
	var last_t := -10.0
	var received := 0

	func _init() -> void:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = float(VoiceChat.RATE)
		gen.buffer_length = 0.6
		stream = gen
		bus = "Voice"
		unit_size = 7.0
		max_distance = VoiceChat.RANGE
		attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		position = Vector3(0, 1.3, 0)

	func feed(data: PackedByteArray) -> void:
		if not playing:
			play()
			playback = get_stream_playback() as AudioStreamGeneratorPlayback
		if playback == null:
			return
		var now := Time.get_ticks_msec() / 1000.0
		# jitter buffer: after silence, start ~120 ms behind so network hiccups don't cause gaps
		if now - last_t > 0.3:
			for i in int(VoiceChat.RATE * 0.12):
				playback.push_frame(Vector2.ZERO)
		last_t = now
		received += 1
		if received % 100 == 0:
			print("[voice] %s: received %d packets" % [get_parent().name, received])
		var pcm := VoiceChat.decode(data)
		var n := mini(pcm.size(), playback.get_frames_available())
		for i in n:
			playback.push_frame(Vector2(pcm[i], pcm[i]))
