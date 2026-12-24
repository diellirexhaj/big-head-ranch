class_name ArcadeSfx
extends RefCounted
## Bleeps for the cabinets, made in code (square waves) - no sound files.

static var _cache: Dictionary = {}


static func stream(kind: String) -> AudioStreamWAV:
	if _cache.has(kind):
		return _cache[kind]
	var notes: Array = [[660.0, 0.05]]
	match kind:
		"coin":
			notes = [[988.0, 0.07], [1319.0, 0.16]]
		"pick":
			notes = [[880.0, 0.04], [1175.0, 0.06]]
		"bonus":
			notes = [[784.0, 0.06], [988.0, 0.06], [1175.0, 0.06], [1568.0, 0.12]]
		"crash":
			notes = [[220.0, 0.08], [165.0, 0.08], [110.0, 0.22]]
		"jump":
			notes = [[523.0, 0.03], [784.0, 0.06]]
	var rate := 22050
	var data := PackedByteArray()
	var phase := 0.0
	for n: Array in notes:
		var freq: float = n[0]
		var cnt := int(float(n[1]) * rate)
		for i in cnt:
			phase += freq / rate
			var env := 1.0 - float(i) / float(cnt) * 0.6
			var v := (1.0 if fmod(phase, 1.0) < 0.5 else -1.0) * 34.0 * env
			data.append(int(v) & 0xFF)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_8_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_cache[kind] = w
	return w
