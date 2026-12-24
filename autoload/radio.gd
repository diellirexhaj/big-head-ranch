extends Node
## Ranch Radio: one shared radio for the whole session. Anyone can tune it; the host decides
## (host-authoritative, like the rest of the world state) and everyone hears the same thing.
##  - "fm":  Holly Jolly FM - the game's own public-domain Christmas songs. Every PC plays its own
##           copy seeked to the same position, so it costs no bandwidth.
##  - "mix": Host's Mixtape - songs the host put in Music\Big Head Ranch Radio. The host plays them
##           and streams the sound live to everyone (22 kHz mono IMA-ADPCM, ~11 KB/s per friend).
##  - "yt":  YouTube listen-along - a shared YouTube link that each player opens in the real YouTube
##           player (their own browser) at the same timestamp. The game never downloads from YouTube.

const FM_TRACKS := ["jingle_bells", "deck_the_halls", "we_wish_you_a_merry_christmas", "nouvelle_noel", "adeste_fideles_waltz", "silent_night"]
const MODES := ["off", "fm", "mix", "yt"]
const MODE_NAMES := {"off": "Radio off", "fm": "Holly Jolly FM", "mix": "Host's Mixtape", "yt": "YouTube listen-along"}
const STREAM_RATE := 22050
const PACKET := 2205          # samples per packet (100 ms)
const SONG_EXTS := ["mp3", "ogg", "wav"]
const MAX_SONG_BYTES := 60 * 1024 * 1024

var mode := "off"
var track := 0
var title := ""
var by := ""
var yt_video := ""
var yt_list := ""
var sent_packets := 0
var recv_packets := 0

var _started_ms := 0          # local ticks when the current song was at position 0
var _rate: Dictionary = {}
var _heavy_t := -999999   # last song load (mixtape start / skip), shared by everyone
var _player: AudioStreamPlayer  # FM on every PC; mixtape source on the host
var _out: AudioStreamPlayer     # mixtape receiver on clients
var _gen: AudioStreamGeneratorPlayback
var _cap: AudioEffectCapture
var _in := PackedFloat32Array()
var _in_pos := 0.0
var _acc := PackedFloat32Array()
var _songs: PackedStringArray = PackedStringArray()
var _last_pkt := -10.0
var _resync_t := 0.0
var _http: HTTPRequest
var _phase := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var rb := _make_bus("Radio", "Master", false)
	AudioServer.set_bus_volume_db(rb, linear_to_db(maxf(Settings.radio_volume * 0.6, 0.0001)))
	var src := _make_bus("RadioSrc", "Radio", true)
	_cap = AudioServer.get_bus_effect(src, 0) as AudioEffectCapture
	_player = AudioStreamPlayer.new()
	_player.bus = "Radio"
	_player.finished.connect(_on_song_finished)
	add_child(_player)
	_out = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = float(STREAM_RATE)
	gen.buffer_length = 1.2
	_out.stream = gen
	_out.bus = "Radio"
	add_child(_out)
	Net.peer_ready.connect(func(id: int) -> void:
		if multiplayer.is_server() and mode != "off":
			_broadcast(id))
	Events.session_ended.connect(func(_r: String) -> void: reset())


func _make_bus(bus_name: String, send: String, capture: bool) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, send)
		if capture:
			var c := AudioEffectCapture.new()
			c.buffer_length = 0.6
			AudioServer.add_bus_effect(idx, c)
	return idx


func reset() -> void:
	mode = "off"
	title = ""
	by = ""
	yt_video = ""
	yt_list = ""
	_player.stop()
	_out.stop()
	_gen = null
	Events.radio_changed.emit()


## True while the radio makes (or stands in for) the music, so the background music steps aside.
func is_audible() -> bool:
	return mode != "off"


func position_sec() -> float:
	return maxf(0.0, (Time.get_ticks_msec() - _started_ms) / 1000.0)


func now_playing() -> String:
	if mode == "off":
		return ""
	return MODE_NAMES[mode] + (": " + title if title != "" else "")


# ======================================================================== requests (anyone)
func request(action: String, args: Array = []) -> void:
	if not Net.is_online() or multiplayer.is_server():
		_handle(Net.my_id(), action, args)
	else:
		_req.rpc_id(1, action, args)


@rpc("any_peer", "call_remote", "reliable")
func _req(action: Variant, args: Variant) -> void:   # (check) any shape may arrive: _handle sorts it out, no engine error
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not Net.players.has(id):
		return
	_handle(id, action, args)


func _handle(peer: int, action: Variant, args: Variant) -> void:
	if typeof(action) != TYPE_STRING or typeof(args) != TYPE_ARRAY or (args as Array).size() > 2:
		return
	var a := args as Array
	var now := Time.get_ticks_msec()
	if now - int(_rate.get(peer, -999999)) < 1200:
		_toast_peer(peer, "Easy on the dial! Try again in a second.")
		return
	_rate[peer] = now
	if (String(action) == "skip" or (a.size() == 1 and typeof(a[0]) == TYPE_STRING and String(a[0]) == "mix")):
		if now - _heavy_t < 3000:
			_toast_peer(peer, "The radio is still changing songs. Try again in a moment.")
			return
		_heavy_t = now
	var who := Net.player_name(peer)
	match String(action):
		"mode":
			if a.size() != 1 or typeof(a[0]) != TYPE_STRING or not (String(a[0]) in MODES) or String(a[0]) == "yt":
				return
			var m := String(a[0])
			if m == mode:
				return
			if m == "mix":
				_songs = scan_songs()
				for i in range(_songs.size() - 1, 0, -1):
					var j := randi() % (i + 1)
					var tmp: String = _songs[i]
					_songs[i] = _songs[j]
					_songs[j] = tmp
				if _songs.is_empty() and not Settings.cl_radio_test:
					_toast_peer(peer, "The host has no songs in their radio folder yet (Music > Big Head Ranch Radio).")
					return
			mode = m
			by = who
			yt_video = ""
			yt_list = ""
			track = randi() % FM_TRACKS.size() if m == "fm" else 0
			_start_song()
		"skip":
			if mode == "fm":
				track = (track + 1) % FM_TRACKS.size()
				by = who
				_start_song()
			elif mode == "mix":
				track += 1
				by = who
				_start_song()
		"yt":
			if a.size() != 1 or typeof(a[0]) != TYPE_STRING:
				return
			var p := parse_youtube(String(a[0]))
			if p.is_empty():
				_toast_peer(peer, "That doesn't look like a YouTube video or playlist link.")
				return
			mode = "yt"
			by = who
			yt_video = p.v
			yt_list = p.list
			title = "YouTube playlist" if yt_video == "" else "YouTube video"
			_player.stop()
			_started_ms = now
			_broadcast()
			_fetch_title()


func _toast_peer(peer: int, text: String) -> void:
	if peer == Net.my_id():
		Events.toast.emit(text)
	else:
		Game._toast_to(peer, text)


# ======================================================================== host: songs
func _start_song() -> void:
	_player.stop()
	_in.clear()
	_in_pos = 0.0
	_acc.clear()
	if _cap:
		_cap.clear_buffer()
	match mode:
		"fm":
			_player.bus = "Radio"
			_player.volume_db = SoundDirector.track_db(String(FM_TRACKS[track]))
			var path := "res://assets/audio/music/%s.mp3" % FM_TRACKS[track]
			title = fm_title(track)
			if ResourceLoader.exists(path) and not _quiet():
				_player.stream = load(path)
				_player.play()
		"mix":
			_player.bus = "RadioSrc"
			_player.volume_db = 0.0
			title = "Test tone" if _songs.is_empty() else ""
			var tries := 0
			while not _songs.is_empty() and tries < _songs.size():
				track = track % _songs.size()
				var f: String = _songs[track]
				var st := load_song(songs_dir().path_join(f))
				if st != null:
					title = Net.clean_text(f.get_basename().replace("_", " ")).substr(0, 70)
					if not _quiet() or Settings.cl_radio_test:
						_player.stream = st
						_player.play()
					break
				Events.toast.emit("Couldn't play %s (try MP3 or OGG)." % f)
				track += 1
				tries += 1
	_started_ms = Time.get_ticks_msec()
	_broadcast()


func _quiet() -> bool:
	return Settings.cl_bot or DisplayServer.get_name() == "headless"


func _on_song_finished() -> void:
	if not multiplayer.is_server() and Net.is_online():
		return
	if mode == "fm":
		track = (track + 1) % FM_TRACKS.size()
		_start_song()
	elif mode == "mix":
		track += 1
		_start_song()


static func fm_title(i: int) -> String:
	return String(FM_TRACKS[clampi(i, 0, FM_TRACKS.size() - 1)]).replace("_", " ").capitalize().replace(" The ", " the ").replace(" A ", " a ")


static func songs_dir() -> String:
	if Settings.cl_radio_dir != "":
		return Settings.cl_radio_dir
	var base := OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
	if base == "":
		base = OS.get_user_data_dir()
	return base.path_join("Big Head Ranch Radio")


static func scan_songs() -> PackedStringArray:
	var dir := songs_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var readme := dir.path_join("PUT YOUR SONGS HERE.txt")
	if not FileAccess.file_exists(readme):
		var fw := FileAccess.open(readme, FileAccess.WRITE)
		if fw:
			fw.store_string("Big Head Ranch radio folder\n\nCopy MP3, OGG or WAV songs into this folder.\nWhen you HOST a game and pick \"Host's Mixtape\" on the radio (press N),\nthe game plays these songs and streams them live to everyone in your ranch.\nUse music you own.\n")
			fw.close()
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d:
		for f in d.get_files():
			if f.get_extension().to_lower() in SONG_EXTS:
				out.append(f)
	out.sort()
	return out


static func open_songs_folder() -> void:
	scan_songs()
	OS.shell_show_in_file_manager(songs_dir(), true)


## Loads a song file from the host's own disk (plain audio data, never a Godot resource).
static func load_song(path: String) -> AudioStream:
	var f := FileAccess.open(path, FileAccess.READ)
	var cap := MAX_SONG_BYTES / 2 if path.get_extension().to_lower() == "wav" else MAX_SONG_BYTES
	if f == null or f.get_length() > cap or f.get_length() < 1024:
		return null
	f.close()
	match path.get_extension().to_lower():
		"mp3":
			return AudioStreamMP3.load_from_file(path)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
	return null


# ======================================================================== state sync
func _broadcast(to: int = 0, notify: bool = true) -> void:
	if notify:
		Events.radio_changed.emit()
	if not Net.is_online() or not multiplayer.is_server():
		return
	var pos := position_sec()
	if to != 0:
		_state.rpc_id(to, mode, track, title, by, pos, yt_video, yt_list)
	else:
		_state.rpc(mode, track, title, by, pos, yt_video, yt_list)


@rpc("authority", "call_remote", "reliable")
func _state(m: String, t: int, ti: String, b: String, pos: float, v: String, l: String) -> void:
	if not (m in MODES) or not is_finite(pos):
		return
	if v != "" and not _id_ok(v, 11, 11):
		v = ""
	if l != "" and not _id_ok(l, 2, 80):
		l = ""
	var changed := m != mode or t != track or ti != title or v != yt_video or l != yt_list
	var new_song := m != mode or t != track or v != yt_video or l != yt_list
	mode = m
	track = clampi(t, 0, 9999)
	title = Net.clean_text(ti).substr(0, 90)
	by = Net.clean_text(b).substr(0, 20)
	yt_video = v
	yt_list = l
	pos = clampf(pos, 0.0, 36000.0)
	_started_ms = Time.get_ticks_msec() - int(pos * 1000.0)
	match mode:
		"fm":
			_out.stop()
			_player.bus = "Radio"
			_player.volume_db = SoundDirector.track_db(String(FM_TRACKS[track % FM_TRACKS.size()]))
			var path := "res://assets/audio/music/%s.mp3" % FM_TRACKS[track % FM_TRACKS.size()]
			if _quiet() or not ResourceLoader.exists(path):
				pass
			elif changed or not _player.playing:
				_player.stream = load(path)
				var slen := _player.stream.get_length()
				_player.play(minf(pos, maxf(0.0, slen - 0.5)) if slen > 0.0 else pos)
			elif absf(_player.get_playback_position() - pos) > 0.6:
				_player.seek(pos)
		"mix":
			_player.stop()
		_:
			_player.stop()
			_out.stop()
			_gen = null
	if changed:
		Events.radio_changed.emit()
	if new_song:
		if mode == "yt":
			Events.toast.emit("%s shared a YouTube song! Press N, then 'Listen along' to hear it in sync." % by)
		elif mode != "off":
			Events.toast.emit("%s tuned the radio: %s" % [by, now_playing()])


# ======================================================================== mixtape streaming
func _process(delta: float) -> void:
	if Settings.cl_radio_test and mode == "off" and Game.active and Net.is_online() and multiplayer.is_server() and Net.targets().size() > 0:
		_resync_t += delta
		if _resync_t > 4.0:
			_resync_t = 0.0
			print("[radio] test: host tunes to the mixtape")
			_handle(1, "mode", ["mix"])
	if mode == "mix" and Net.is_online() and multiplayer.is_server():
		_host_stream(delta)
	if mode == "fm" and multiplayer.is_server() and Net.is_online():
		_resync_t += delta
		if _resync_t > 20.0:
			_resync_t = 0.0
			_broadcast(0, false)


func _host_stream(delta: float) -> void:
	if _songs.is_empty() and Settings.cl_radio_test:
		# --radio-test with no songs: a cheerful two-tone melody stands in for music
		for i in int(STREAM_RATE * delta):
			_phase += (330.0 if (Time.get_ticks_msec() / 400) % 2 == 0 else 440.0) / float(STREAM_RATE)
			_acc.append(sin(_phase * TAU) * 0.3)
	elif _cap and _player.playing:
		var avail := _cap.get_frames_available()
		if avail > 0:
			var buf := _cap.get_buffer(avail)
			for fr in buf:
				_in.append((fr.x + fr.y) * 0.5)
			var step := AudioServer.get_mix_rate() / float(STREAM_RATE)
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
	while _acc.size() >= PACKET:
		var chunk := _acc.slice(0, PACKET)
		_acc = _acc.slice(PACKET)
		var data := VoiceChat.encode(chunk)
		for id in Net.targets():
			_pcm.rpc_id(id, data)
			sent_packets += 1
			if sent_packets % 100 == 0:
				print("[radio] streamed %d packets" % sent_packets)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _pcm(data: PackedByteArray) -> void:
	if mode != "mix" or multiplayer.is_server() or data.size() > 4000:
		return
	recv_packets += 1
	if recv_packets % 50 == 0:
		print("[radio] received %d packets" % recv_packets)
	if not _out.playing:
		_out.play()
		_gen = _out.get_stream_playback() as AudioStreamGeneratorPlayback
	if _gen == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_pkt > 0.5:
		for i in int(STREAM_RATE * 0.25):
			_gen.push_frame(Vector2.ZERO)  # small cushion against network hiccups
	_last_pkt = now
	var pcm := VoiceChat.decode(data)
	var n := mini(pcm.size(), _gen.get_frames_available())
	for i in n:
		_gen.push_frame(Vector2(pcm[i], pcm[i]))


# ======================================================================== YouTube listen-along
## Accepts normal YouTube links (watch, youtu.be, shorts, music, playlist) and returns the
## video / playlist ids, or {} for anything else. The URL we open is rebuilt from these ids only.
static func parse_youtube(raw: String) -> Dictionary:
	var s := raw.strip_edges()
	if s.length() > 400 or s.length() < 8:
		return {}
	var re := RegEx.create_from_string("^(?:https?://)?(?:www\\.|m\\.|music\\.)?(youtube\\.com|youtu\\.be)(/[^\\s]*)?$")
	var m := re.search(s)
	if m == null:
		return {}
	var host := m.get_string(1)
	var rest := m.get_string(2)
	var path := rest.split("?")[0].split("#")[0]
	var query := ""
	if "?" in rest:
		query = rest.split("?", true, 1)[1].split("#")[0]
	var params := {}
	for kv in query.split("&", false):
		var p := kv.split("=", true, 1)
		if p.size() == 2:
			params[p[0]] = p[1]
	var v := ""
	if host == "youtu.be":
		v = path.trim_prefix("/").split("/")[0]
	elif path.begins_with("/watch"):
		v = String(params.get("v", ""))
	elif path.begins_with("/shorts/") or path.begins_with("/embed/") or path.begins_with("/live/"):
		var parts := path.split("/", false)
		v = parts[1] if parts.size() > 1 else ""
	var l := String(params.get("list", ""))
	if not _id_ok(v, 11, 11):
		v = ""
	if not _id_ok(l, 2, 80):
		l = ""
	if v == "" and l == "":
		return {}
	return {"v": v, "list": l}


static func _id_ok(s: String, lo: int, hi: int) -> bool:
	if s.length() < lo or s.length() > hi:
		return false
	for c in s:
		var u := c.unicode_at(0)
		var ok := (u >= 48 and u <= 57) or (u >= 65 and u <= 90) or (u >= 97 and u <= 122) or c == "-" or c == "_"
		if not ok:
			return false
	return true


func youtube_url() -> String:
	if mode != "yt" or (not _id_ok(yt_video, 11, 11) and not _id_ok(yt_list, 2, 80)):
		return ""
	var t := int(position_sec())
	if _id_ok(yt_video, 11, 11):
		var u := "https://www.youtube.com/watch?v=" + yt_video
		if _id_ok(yt_list, 2, 80):
			u += "&list=" + yt_list
		if t > 3 and (yt_list == "" or t < 480):
			u += "&t=%ds" % t
		return u
	return "https://www.youtube.com/playlist?list=" + yt_list


## Opens the shared link in this player's browser, jumped to where everyone else is.
func open_youtube() -> void:
	var u := youtube_url()
	if u != "":
		OS.shell_open(u)


func _fetch_title() -> void:
	if _quiet():
		return
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = 6.0
		add_child(_http)
		_http.request_completed.connect(_on_title)
	_http.cancel_request()
	var target := ("https://www.youtube.com/watch?v=" + yt_video) if yt_video != "" else ("https://www.youtube.com/playlist?list=" + yt_list)
	_http.request("https://www.youtube.com/oembed?format=json&url=" + target.uri_encode())


func _on_title(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or mode != "yt" or body.size() > 65536:
		return
	var d: Variant = JSON.parse_string(body.get_string_from_utf8())
	if d is Dictionary and (d as Dictionary).get("title") is String:
		title = Net.clean_text(String(d.title)).substr(0, 90)
		_broadcast()
