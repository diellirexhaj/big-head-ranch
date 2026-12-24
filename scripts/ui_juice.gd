class_name UIJuice
extends Node
## Small, smooth UI motion: buttons lift slightly on hover and dip when pressed, panels fade
## and settle in, soft click sounds.
## Attaches itself automatically to every BaseButton that appears under `root`.

const CLICKS := ["res://assets/audio/kenney/interface-sounds/click_002.ogg", "res://assets/audio/kenney/interface-sounds/click_003.ogg"]
const HOVER := "res://assets/audio/kenney/ui-audio/rollover2.ogg"
const OPEN := "res://assets/audio/kenney/interface-sounds/open_001.ogg"
const CLOSE := "res://assets/audio/kenney/interface-sounds/close_001.ogg"
## Calm menu sounds: a soft tick on a click, a hover you only just notice.
const CLICK_DB := -5.0
const HOVER_DB := -12.0
const OPEN_DB := -12.0
const CLOSE_DB := -14.0

static var inst: UIJuice
var root: Control
var _snd: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _hover_t := 0


func _ready() -> void:
	inst = self
	for p in CLICKS + [HOVER, OPEN, CLOSE]:
		if ResourceLoader.exists(p):
			_snd[p] = load(SoundDirector.padded(p))   # copies whose first 10 ms survive (see there)
	for i in 5:
		var a := AudioStreamPlayer.new()
		a.bus = "UI"
		add_child(a)
		_pool.append(a)
	get_tree().node_added.connect(_on_node_added)


func watch(r: Control) -> void:
	root = r


func _on_node_added(n: Node) -> void:
	if n is BaseButton and root != null and root.is_ancestor_of(n):
		_attach(n as BaseButton)


func _attach(b: BaseButton) -> void:
	if b.has_meta("juice"):
		return
	b.set_meta("juice", true)
	b.mouse_entered.connect(_hover.bind(b, true))
	b.mouse_exited.connect(_hover.bind(b, false))
	b.focus_entered.connect(_hover.bind(b, true, false))
	b.focus_exited.connect(_hover.bind(b, false, false))
	b.button_down.connect(_down.bind(b))
	b.button_up.connect(_up.bind(b))
	b.pressed.connect(func() -> void: play_click())


## Plays one of the bloop sounds with a random pitch so repeated clicks feel alive.
func play(path: String, vol_db: float = -6.0, pitch: float = 1.0) -> void:
	if not _snd.has(path) or Settings.cl_bot or DisplayServer.get_name() == "headless":
		return
	var a := _pool[_next]
	_next = (_next + 1) % _pool.size()
	a.stream = _snd[path]
	a.volume_db = vol_db
	a.pitch_scale = pitch
	a.play()


func play_click() -> void:
	play(CLICKS[randi() % CLICKS.size()], CLICK_DB, randf_range(0.96, 1.06))


static func sfx_open() -> void:
	if inst:
		inst.play(OPEN, OPEN_DB, 1.0)


static func sfx_close() -> void:
	if inst:
		inst.play(CLOSE, CLOSE_DB, 1.0)


static func _tween_scale(c: Control, sc: Vector2, rot: float, t: float, trans: int) -> void:
	if c.has_meta("jtw"):
		var old: Variant = c.get_meta("jtw")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween().set_parallel()
	tw.tween_property(c, "scale", sc, t).set_trans(trans as Tween.TransitionType).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "rotation", rot, t).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	c.set_meta("jtw", tw)


func _hover(b: BaseButton, on: bool, sound: bool = true) -> void:
	if b.disabled or not b.is_visible_in_tree():
		return
	var big := 1.02 if b.size.x > 60.0 else 1.08
	_tween_scale(b, Vector2.ONE * (big if on else 1.0), 0.0, 0.18, Tween.TRANS_CUBIC)
	var now := Time.get_ticks_msec()
	if on and sound and now - _hover_t > 60:
		_hover_t = now
		play(HOVER, HOVER_DB, 1.0)


func _down(b: BaseButton) -> void:
	_tween_scale(b, Vector2(0.98, 0.96), 0.0, 0.06, Tween.TRANS_QUAD)


func _up(b: BaseButton) -> void:
	# settles back without overshooting: calm, never bouncy
	var big := 1.02 if b.size.x > 60.0 else 1.08
	_tween_scale(b, Vector2.ONE * (big if b.is_hovered() else 1.0), 0.0, 0.16, Tween.TRANS_CUBIC)


## Soft arrival: fades in while settling from a touch smaller to full size (no wobble).
## Safe inside containers (waits one frame so the container has finished laying the control out).
static func pop_in(c: Control, delay: float = 0.0, strength: float = 1.0) -> void:
	if c == null:
		return
	c.modulate.a = 0.0
	await c.get_tree().process_frame
	if not is_instance_valid(c):
		return
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2.ONE * lerpf(1.0, 0.96, strength)
	var tw := c.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(c, "modulate:a", 1.0, 0.2)
	tw.parallel().tween_property(c, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Fades every child of a container in, one shortly after the other.
static func pop_children(box: Control, step: float = 0.035, start: float = 0.05) -> void:
	var i := 0
	for ch in box.get_children():
		if ch is Control and (ch as Control).visible:
			pop_in(ch as Control, start + i * step, 0.7)
			i += 1


## One small, quick swell and back (for a refreshed panel or a changed number).
static func wiggle(c: Control, amount: float = 0.06) -> void:
	if c == null or not c.is_inside_tree():
		return
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * (1.0 + amount), 0.08)
	tw.tween_property(c, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Round "candy" texture for slider grabbers and check boxes (drawn in code, no image files).
static func blob_texture(px: int, fill: Color, outline: Color, mark: int = 0, gloss: bool = true) -> ImageTexture:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(px, px) * 0.5
	var r := px * 0.5 - 1.0
	var ow := maxf(2.0, px * 0.11)
	for y in px:
		for x in px:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(c)
			if d > r + 0.5:
				continue
			var col := outline if d > r - ow else fill
			# glossy highlight up-left
			if gloss and d <= r - ow and p.distance_to(c + Vector2(-r * 0.32, -r * 0.34)) < r * 0.22:
				col = col.lerp(Color.WHITE, 0.55)
			col.a = clampf(r + 0.5 - d, 0.0, 1.0)
			img.set_pixel(x, y, col)
	if mark == 1:
		# a fat white tick
		var pts := [Vector2(0.28, 0.52), Vector2(0.44, 0.68), Vector2(0.73, 0.34)]
		for seg in 2:
			var a: Vector2 = pts[seg] * px
			var b: Vector2 = pts[seg + 1] * px
			for k in 24:
				var q := a.lerp(b, k / 23.0)
				_dot(img, q, px * 0.075, Color("#1d1606"))
	return ImageTexture.create_from_image(img)


static func _dot(img: Image, at: Vector2, rad: float, col: Color) -> void:
	for y in range(int(at.y - rad - 1), int(at.y + rad + 2)):
		for x in range(int(at.x - rad - 1), int(at.x + rad + 2)):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			if Vector2(x + 0.5, y + 0.5).distance_to(at) <= rad:
				img.set_pixel(x, y, col)
