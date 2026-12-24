class_name CinemaScreen
extends Node3D
## The big screen of the Snow Globe Picture House. A VideoStreamPlayer draws into a SubViewport, the viewport
## is the picture on the screen quad. Every PC runs its own copy of the film from its own movies folder and
## follows the host's film clock (CinemaSync): when the picture drifts more than CinemaSync.DRIFT seconds it
## jumps to the host's second. A friend without the file sees a calm card "Ask the host for <name>".
## The film is only decoded while somebody on this PC is near the cinema.

const VW := 960
const VH := 540
const NEAR := 95.0       # metres: closer than this the film runs on this PC

var hall: CinemaHall
var _sv: SubViewport
var _vp: VideoStreamPlayer
var _card: PanelContainer
var _card_box: CenterContainer
var _card_title: Label
var _card_film: Label
var _card_text: Label
var _loaded := "-"        # film name the player holds ("-" = nothing tried yet)
var _missing := false
var _seek_cool := 0.0
var _sync_t := 0.0
var _log_t := 0.0
var _vol := -80.0
var _was_near := false


func _ready() -> void:
	_sv = SubViewport.new()
	_sv.size = Vector2i(VW, VH)
	_sv.disable_3d = true
	_sv.transparent_bg = false
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_sv)
	var bg := ColorRect.new()
	bg.color = Color("#0b0a0f")
	bg.size = Vector2(VW, VH)
	_sv.add_child(bg)
	_vp = VideoStreamPlayer.new()
	_vp.expand = true
	_vp.size = Vector2(VW, VH)
	_vp.bus = &"SFX" if AudioServer.get_bus_index("SFX") >= 0 else &"Master"
	_vp.volume_db = -80.0
	_vp.finished.connect(_on_finished)
	_sv.add_child(_vp)
	_build_card()
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(CinemaHall.SCREEN_W, CinemaHall.SCREEN_H)
	q.mesh = qm
	# The picture is a light source (like the arcade CRTs), so it is unshaded instead of toon-lit.
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _sv.get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	q.material_override = m
	q.visibility_range_end = 140.0
	add_child(q)
	_show_card("idle")


func _build_card() -> void:
	_card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#efe4cc")
	sb.border_color = Color("#d9a441")
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 26
	sb.content_margin_bottom = 30
	_card.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_card.add_child(vb)
	_card_title = Label.new()
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_title.add_theme_color_override("font_color", Color("#3b2a20"))
	_card_title.add_theme_font_size_override("font_size", 92)
	if ResourceLoader.exists(CinemaHall.FONT_XMAS):
		_card_title.add_theme_font_override("font", load(CinemaHall.FONT_XMAS))
	vb.add_child(_card_title)
	_card_film = Label.new()
	_card_film.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_film.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_film.custom_minimum_size = Vector2(800, 0)
	_card_film.add_theme_color_override("font_color", Color("#8f2a32"))
	_card_film.add_theme_font_size_override("font_size", 64)
	if ResourceLoader.exists(CinemaHall.FONT):
		_card_film.add_theme_font_override("font", load(CinemaHall.FONT))
	vb.add_child(_card_film)
	_card_text = Label.new()
	_card_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_text.custom_minimum_size = Vector2(800, 0)
	_card_text.add_theme_color_override("font_color", Color("#5a4636"))
	_card_text.add_theme_font_size_override("font_size", 44)
	if ResourceLoader.exists(CinemaHall.FONT_HAND):
		_card_text.add_theme_font_override("font", load(CinemaHall.FONT_HAND))
	vb.add_child(_card_text)
	# the card always sits in the middle of the screen, whatever its size
	_card_box = CenterContainer.new()
	_card_box.position = Vector2.ZERO
	_card_box.size = Vector2(VW, VH)
	_card_box.add_child(_card)
	_sv.add_child(_card_box)


func _show_card(kind: String) -> void:
	match kind:
		"idle":
			_card_title.text = "Snow Globe Pictures"
			_card_film.text = "The projector is resting"
			_card_text.text = "The host starts a film at the projector."
		"missing":
			_card_title.text = "Ask the host for"
			_card_film.text = CinemaSync.title(CinemaSync.film)
			_card_text.text = "Put the same file in your movies folder."
		_:
			_card_box.visible = false
			return
	_card_box.visible = true


func is_missing() -> bool:
	return _missing


func video_pos() -> float:
	return _vp.stream_position if _vp.stream != null and _vp.is_playing() else -1.0


func _process(delta: float) -> void:
	_seek_cool = maxf(_seek_cool - delta, 0.0)
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam else global_position
	var near := cp.distance_to(global_position) < NEAR
	if near != _was_near:
		_was_near = near
		_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS if near else SubViewport.UPDATE_DISABLED
	_follow(near)
	# sound: full in the hall, soft in the lobby, a murmur on the pavement, nothing further away
	var want := -80.0
	if hall and hall.in_hall(cp):
		want = -1.0
	elif hall and hall.contains(cp):
		want = -16.0
	elif cp.distance_to(hall.to_global(hall.center) if hall else global_position) < 30.0:   # --- map seat --- world point of the hall
		want = -34.0
	_vol = move_toward(_vol, want, delta * 40.0)
	_vp.volume_db = _vol
	# host: keep friends' clocks fresh while a film runs
	if multiplayer.is_server() and CinemaSync.playing and CinemaSync.film != "":
		_sync_t += delta
		if _sync_t >= CinemaSync.RESYNC:
			_sync_t = 0.0
			Game.ext_sync("cinema")
		if CinemaSync.length > 0.0 and CinemaSync.now_pos() >= CinemaSync.length - 0.05:
			CinemaExt.host_end()
	_log_t += delta
	if _log_t >= 2.0 and CinemaSync.film != "" and OS.get_cmdline_user_args().has("--cinema-log"):
		_log_t = 0.0
		print("[cinema] t=%.2f film=%s clock=%.2f video=%.2f playing=%s missing=%s" % [Time.get_unix_time_from_system(), CinemaSync.film, CinemaSync.now_pos(), video_pos(), CinemaSync.playing, _missing])


## Keep the local player on the host's film and second.
func _follow(near: bool) -> void:
	var f := CinemaSync.film
	if f != _loaded:
		_loaded = f
		_vp.stop()
		_vp.stream = null
		_missing = false
		if f == "":
			_show_card("idle")
			return
		var st := CinemaSync.open_stream(f)
		if st == null:
			_missing = true
			_show_card("missing")
			print("[cinema] film not on this PC: ", f)
			return
		_vp.stream = st
		_show_card("film")
	if _vp.stream == null:
		return
	if not near:
		if _vp.is_playing():
			_vp.stop()
		return
	var want := CinemaSync.now_pos()
	if not _vp.is_playing():
		_vp.play()
		_vp.paused = false
		if multiplayer.is_server():
			CinemaSync.length = _vp.get_stream_length()
		if want > 0.05:
			_vp.stream_position = want
		_seek_cool = 0.5
	if CinemaSync.playing:
		if _vp.paused:
			_vp.paused = false
			_vp.stream_position = want
			_seek_cool = 0.5
		elif _seek_cool <= 0.0 and CinemaSync.needs_seek(_vp.stream_position, want):
			print("[cinema] picture drifted %.2f s - jumping to %.2f" % [_vp.stream_position - want, want])
			_vp.stream_position = want
			_vp.speed_scale = 1.0
			_seek_cool = 1.0
		else:
			_vp.speed_scale = CinemaSync.nudge(_vp.stream_position - want)
	else:
		_vp.speed_scale = 1.0
		if not _vp.paused:
			_vp.paused = true
		if _seek_cool <= 0.0 and CinemaSync.needs_seek(_vp.stream_position, want, 0.25):
			_vp.stream_position = want
			_seek_cool = 0.4


func _on_finished() -> void:
	if multiplayer.is_server():
		CinemaExt.host_end()
