class_name ArcadePlay
extends CanvasLayer
## The full-screen view while you play on a cabinet, in the arcade's own look: a lit marquee with the game's
## name in pixel letters, the machine's screen big behind curved glass in a dark cabinet bezel with a soft
## glow, the high-score table on a pixel grid beside it, and a control deck with the keys and the wallet.
## It takes the keys while it is open (so the ranch hand stands still) and gives them back on Esc.

const CANVAS_SHADER := "res://scripts/ext/arcade/crt_canvas.gdshader"
const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
## The arcade's own palette: cabinet black, warm cream letters and ONE muted accent (a soft screen glow).
const CAB := Color("#12141d")
const CAB_EDGE := Color("#1d2132")
const CREAM := Color("#efe6d2")
const DIM := Color("#8a8fa6")
const ACC := Color("#76c2c9")

var cab: ArcadeCabinet
var game: ArcadeGame
var _screen: ColorRect
var _bezel: Panel
var _marquee: Panel
var _mq_art: Control
var _table: Panel
var _table_art: Control
var _deck: PanelContainer
var _keys: HBoxContainer
var _wallet: Label
var _font: Font
var _snd: AudioStreamPlayer
var _age := 0.0
var _closed := false


static func open(c: ArcadeCabinet) -> ArcadePlay:
	if c.playing or c.get_tree().root.has_node("ArcadePlay"):
		return null
	var o := ArcadePlay.new()
	o.name = "ArcadePlay"
	o.cab = c
	o.game = c.game
	c.get_tree().root.add_child(o)
	return o


static func _glow_box(bg: Color, radius: int, border: int, border_col: Color, glow: float, glow_size: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_col
	s.shadow_color = Color(ACC.r, ACC.g, ACC.b, glow)
	s.shadow_size = glow_size
	s.anti_aliasing = true
	return s


## Pixel letters (the cabinets' own 3 x 5 font), drawn into any CanvasItem.
static func pix_text(ci: CanvasItem, pos: Vector2, s: String, col: Color, sc: float) -> void:
	var x := pos.x
	for ch in s:
		var g: String = ArcadeGame.GLYPHS.get(ch, "")
		if g != "":
			for r in 5:
				for k in 3:
					if g[r * 3 + k] == "1":
						ci.draw_rect(Rect2(x + k * sc, pos.y + r * sc, sc, sc), col)
		x += 4.0 * sc


static func pix_w(s: String, sc: float) -> float:
	return s.length() * 4.0 * sc - sc


func _ready() -> void:
	layer = 80
	cab.playing = true
	cab._check()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_font = load(FONT) if ResourceLoader.exists(FONT) else null
	var back := ColorRect.new()
	back.color = Color(0.03, 0.03, 0.06, 0.94)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(back)
	# marquee: the game's name in lit pixel letters, a joystick emblem at each end
	_marquee = Panel.new()
	_marquee.add_theme_stylebox_override("panel", _glow_box(Color("#171a28"), 12, 2, ACC.darkened(0.35), 0.22, 16))
	_marquee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_marquee)
	_mq_art = Control.new()
	_mq_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mq_art.draw.connect(_draw_marquee)
	_marquee.add_child(_mq_art)
	# the cabinet bezel round the screen
	_bezel = Panel.new()
	var bs := _glow_box(CAB, 28, 10, CAB_EDGE, 0.28, 26)
	_bezel.add_theme_stylebox_override("panel", bs)
	_bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bezel)
	_screen = ColorRect.new()
	var sm := ShaderMaterial.new()
	sm.shader = load(CANVAS_SHADER)
	sm.set_shader_parameter("screen", cab.vp.get_texture())
	_screen.material = sm
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	# high scores on a pixel grid
	_table = Panel.new()
	_table.add_theme_stylebox_override("panel", _glow_box(Color("#10121b"), 14, 2, CAB_EDGE, 0.12, 12))
	_table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_table)
	_table_art = Control.new()
	_table_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_art.draw.connect(_draw_table)
	_table.add_child(_table_art)
	# control deck: key caps and the wallet (the token counter)
	_deck = PanelContainer.new()
	var ds := _glow_box(Color("#171a28"), 12, 2, CAB_EDGE, 0.0, 0)
	ds.content_margin_left = 16
	ds.content_margin_right = 16
	ds.content_margin_top = 7
	ds.content_margin_bottom = 7
	_deck.add_theme_stylebox_override("panel", ds)
	_deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_deck)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	_deck.add_child(row)
	_keys = HBoxContainer.new()
	_keys.add_theme_constant_override("separation", 18)
	row.add_child(_keys)
	_wallet = _text("", 16, ACC)
	row.add_child(_wallet)
	_snd = AudioStreamPlayer.new()
	_snd.volume_db = -12.0
	if AudioServer.get_bus_index("SFX") >= 0:
		_snd.bus = "SFX"
	add_child(_snd)
	game.finished.connect(_on_finished)
	game.sound.connect(_on_sound)
	Game.ext_changed.connect(_on_ext)
	get_viewport().size_changed.connect(_layout)
	_refresh_hint()
	_layout()


func _text(s: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", sz)
	if _font:
		l.add_theme_font_override("font", _font)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## One key cap with what it does next to it.
func _key(cap: String, what: String) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	var kc := PanelContainer.new()
	var ks := StyleBoxFlat.new()
	ks.bg_color = Color("#262a3d")
	ks.set_corner_radius_all(5)
	ks.border_width_bottom = 3
	ks.border_color = Color("#0b0c12")
	ks.content_margin_left = 8
	ks.content_margin_right = 8
	ks.content_margin_top = 1
	ks.content_margin_bottom = 2
	kc.add_theme_stylebox_override("panel", ks)
	kc.add_child(_text(cap, 14, CREAM))
	box.add_child(kc)
	box.add_child(_text(what, 16, DIM.lightened(0.25)))
	return box


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	var sh := floorf(vs.y * 0.64)
	var sw := floorf(sh * 4.0 / 3.0)
	var tw := clampf(floorf(vs.x * 0.2), 220.0, 330.0)
	var group := sw + 44.0 + 22.0 + tw
	var left := floorf((vs.x - group) * 0.5)
	var mq_h := floorf(clampf(vs.y * 0.09, 56.0, 92.0))
	var top := floorf(vs.y * 0.035)
	_marquee.position = Vector2(left, top)
	_marquee.size = Vector2(group, mq_h)
	_mq_art.size = _marquee.size
	var by := top + mq_h + 16.0
	_bezel.position = Vector2(left, by)
	_bezel.size = Vector2(sw + 44, sh + 44)
	_screen.position = Vector2(left + 22, by + 22)
	_screen.size = Vector2(sw, sh)
	_table.position = Vector2(left + sw + 44 + 22, by)
	_table.size = Vector2(tw, sh + 44)
	_table_art.size = _table.size
	_deck.reset_size()
	_deck.position = Vector2(floorf(left + (group - _deck.size.x) * 0.5), by + sh + 44 + 14)
	_mq_art.queue_redraw()
	_table_art.queue_redraw()


func _draw_marquee() -> void:
	var sz := _mq_art.size
	var t := game.title
	var sc := floorf(clampf(sz.y * 0.09, 4.0, 8.0))
	var tw := pix_w(t, sc)
	while tw > sz.x - 180.0 and sc > 2.0:
		sc -= 1.0
		tw = pix_w(t, sc)
	var p := Vector2(floorf((sz.x - tw) * 0.5), floorf((sz.y - 5.0 * sc) * 0.5))
	pix_text(_mq_art, p + Vector2(sc * 0.5, sc * 0.5), t, Color(ACC.r, ACC.g, ACC.b, 0.35), sc)
	pix_text(_mq_art, p, t, CREAM, sc)
	# thin glowing rules under and over the letters
	_mq_art.draw_rect(Rect2(24, 8, sz.x - 48, 2), Color(ACC.r, ACC.g, ACC.b, 0.45))
	_mq_art.draw_rect(Rect2(24, sz.y - 10, sz.x - 48, 2), Color(ACC.r, ACC.g, ACC.b, 0.45))
	# joystick emblems
	for ex: float in [40.0, sz.x - 40.0]:
		var cy := sz.y * 0.5
		var u := floorf(sz.y / 16.0)
		_mq_art.draw_rect(Rect2(ex - 4 * u, cy + 2 * u, 8 * u, 2 * u), DIM.darkened(0.2))
		_mq_art.draw_rect(Rect2(ex - u * 0.5, cy - 2 * u, u, 4 * u), DIM)
		_mq_art.draw_circle(Vector2(ex, cy - 3 * u), 2.2 * u, ACC)
		_mq_art.draw_circle(Vector2(ex - 0.7 * u, cy - 3.7 * u), 0.7 * u, ACC.lightened(0.5))


func _draw_table() -> void:
	var sz := _table_art.size
	# faint pixel grid
	var g := 12.0
	var gc := Color(ACC.r, ACC.g, ACC.b, 0.05)
	var x := 10.0
	while x < sz.x - 8:
		_table_art.draw_rect(Rect2(x, 10, 1, sz.y - 20), gc)
		x += g
	var y := 10.0
	while y < sz.y - 8:
		_table_art.draw_rect(Rect2(10, y, sz.x - 20, 1), gc)
		y += g
	var sc := floorf(clampf(sz.x / 80.0, 2.0, 4.0))
	var head := "HIGH SCORES"
	pix_text(_table_art, Vector2(floorf((sz.x - pix_w(head, sc)) * 0.5), 26), head, ACC, sc)
	var sub := game.title
	var sc2 := maxf(1.0, sc - 1.0)
	while pix_w(sub, sc2) > sz.x - 24 and sc2 > 1.0:
		sc2 -= 1.0
	pix_text(_table_art, Vector2(floorf((sz.x - pix_w(sub, sc2)) * 0.5), 26 + 9 * sc), sub, DIM, sc2)
	_table_art.draw_rect(Rect2(18, 26 + 16 * sc, sz.x - 36, 2), Color(ACC.r, ACC.g, ACC.b, 0.4))
	var rows: Array = ArcadeExt.scores.get(game.game_id, [])
	var me := ArcadeExt.initials(Settings.player_name)
	var ry := 26 + 22 * sc
	var step := floorf((sz.y - ry - 24) / ArcadeExt.TABLE_ROWS)
	for i in ArcadeExt.TABLE_ROWS:
		var has := i < rows.size()
		var nm := String(rows[i][0]) if has else "---"
		var num := "%05d" % int(rows[i][1]) if has else "-----"
		var col := CREAM if has else DIM.darkened(0.3)
		if has and nm == me:
			col = ACC.lightened(0.3)
			_table_art.draw_rect(Rect2(14, ry + i * step - sc, sz.x - 28, 7 * sc), Color(ACC.r, ACC.g, ACC.b, 0.1))
		var yy := ry + i * step
		pix_text(_table_art, Vector2(20, yy), "%d" % (i + 1), DIM, sc)
		pix_text(_table_art, Vector2(20 + 7 * sc, yy), nm, col, sc)
		# numbers right-aligned on the grid
		pix_text(_table_art, Vector2(sz.x - 20 - pix_w(num, sc), yy), num, col, sc)


func _refresh_hint() -> void:
	for c in _keys.get_children():
		_keys.remove_child(c)
		c.queue_free()
	if game.mode == ArcadeGame.PLAY:
		for part in game.controls.split("      "):
			var bits := part.split(": ", true, 1)
			if bits.size() == 2:
				_keys.add_child(_key(bits[0].to_upper(), bits[1]))
		_keys.add_child(_key("ESC", "Leave"))
	else:
		_keys.add_child(_key("SPACE", "Put in a coin (%s)" % ArcadeExt.COIN_TEXT))
		_keys.add_child(_key("ESC", "Leave"))
	_wallet.text = "WALLET  %s" % Defs.money(Game.wallet)
	if is_inside_tree():
		_layout()


func _on_ext(seat: String) -> void:
	if seat == "arcade" and is_instance_valid(_table_art):
		_table_art.queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	if not is_instance_valid(cab) or not cab.is_inside_tree():
		_shut(false)
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if game.mode == ArcadeGame.PLAY:
		game.in_x = int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
		game.in_y = int(Input.is_action_pressed("move_back")) - int(Input.is_action_pressed("move_forward"))
		game.in_a = Input.is_action_pressed("jump")


func _input(event: InputEvent) -> void:
	if _closed or event is InputEventMouseMotion:
		return
	if event.is_action_pressed("pause"):
		_shut(true)
	elif game.mode == ArcadeGame.PLAY:
		if event.is_action_pressed("move_left"):
			game.taps.append(Vector2i(-1, 0))
		elif event.is_action_pressed("move_right"):
			game.taps.append(Vector2i(1, 0))
		elif event.is_action_pressed("move_forward"):
			game.taps.append(Vector2i(0, -1))
		elif event.is_action_pressed("move_back"):
			game.taps.append(Vector2i(0, 1))
		elif event.is_action_pressed("jump") or event.is_action_pressed("interact"):
			game.a_tap = true
	elif _age > 0.25 and (event.is_action_pressed("jump") or event.is_action_pressed("interact")):
		coin()
	get_viewport().set_input_as_handled()


## Put a coin in and start. The host takes the money; the game starts right away.
func coin() -> void:
	if game.mode == ArcadeGame.PLAY or (game.mode == ArcadeGame.OVER and game.clock < 0.8):
		return
	if Game.wallet < ArcadeExt.COIN:
		Events.toast.emit("A coin costs %s - there is not enough money in the wallet." % ArcadeExt.COIN_TEXT)
		return
	Game.request("arcade_coin", [game.game_id])
	game.start()
	_refresh_hint()


func _on_finished(final_score: int) -> void:
	if final_score > 0:
		Game.request("arcade_score", [game.game_id, final_score, ArcadeExt.initials(Settings.player_name)])
	_refresh_hint()


func _on_sound(kind: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_snd.stream = ArcadeSfx.stream(kind)
	_snd.play()


func _shut(by_player: bool) -> void:
	if _closed:
		return
	_closed = true
	if Game.ext_changed.is_connected(_on_ext):
		Game.ext_changed.disconnect(_on_ext)
	if is_instance_valid(cab):
		if is_instance_valid(game):
			if game.finished.is_connected(_on_finished):
				game.finished.disconnect(_on_finished)
			if game.sound.is_connected(_on_sound):
				game.sound.disconnect(_on_sound)
			# walking away in the middle of a run still counts what you scored
			if by_player and game.mode == ArcadeGame.PLAY and game.score > 0:
				Game.request("arcade_score", [game.game_id, mini(game.score, game.max_score), ArcadeExt.initials(Settings.player_name)])
			game.to_attract()
		cab.playing = false
	if not Settings.cl_bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if by_player:
		get_viewport().set_input_as_handled()
	queue_free()
