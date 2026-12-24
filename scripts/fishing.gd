class_name FishingSession
extends Node
## Ice fishing for the local player (E at a hole on Frosty Pond):
##  1. the bobber is cast into the hole; wait for a bite (the bobber dips),
##  2. "A BITE!" -> press E within a second to hook it,
##  3. reel: tap E to pull the line tight. Keep the tension needle inside the green zone until the
##     catch bar fills. Too tight = the line snaps, too slack for too long = it gets away.
## The host decides which fish it was (Game.request("fish_catch")). Move, jump or X to stop.
##
## What you see in the world (rod in the hand, line, bobber) is drawn by RodView, which every player
## gets while fishing - so friends see your line and bobber too. The holes themselves are drawn by
## build_holes() on top of the ice.

const GREEN_LO := 0.35
const GREEN_HI := 0.8
const PLOP := "res://assets/audio/kenney/interface-sounds/drop_002.ogg"
const BITE := "res://assets/audio/kenney/interface-sounds/pluck_001.ogg"
const ROD_GLB := "res://assets/models/items/fishing_rod.glb"
## Top of the pond ice sheet (MapBuilder._build_pond). The map's fish spots follow the pond bed below it.
const ICE_Y := 0.05

var player: Player
var spot: Vector3
var phase := "wait"   # wait -> bite -> reel -> pause -> wait ...
var t := 0.0
var wait_for := 3.0
var tension := 0.5
var progress := 0.0
var strength := 1.0
var _tug_t := 0.0
var _slack_t := 0.0
var _rod: RodView
var _ui: CanvasLayer
var _label: Label
var _meter: TensionMeter
var _catch_bar: ProgressBar
var _snd: AudioStreamPlayer


## A fish spot lifted onto the ice surface (that is where the hole, the bobber and the splash belong).
static func ice_point(sp: Vector3) -> Vector3:
	if MapPlan.on():
		return sp   # --- rh2 seat --- the new map's holes sit on the lake's and rivers' own ice
	return Vector3(sp.x, maxf(sp.y, ICE_Y), sp.z)


func _ready() -> void:
	spot = ice_point(spot)
	_rod = make_rod() as RodView
	_rod.spot = spot
	_rod.has_spot = true
	player.add_child(_rod)
	_rod.cast()
	Game.fish_caught.connect(_on_caught)
	_snd = AudioStreamPlayer.new()
	_snd.bus = "SFX"
	add_child(_snd)
	_build_ui()
	_start_wait("Waiting for a bite...")
	_play(PLOP, -6.0)
	# swing the camera over the shoulder so the hole and the bobber are not hidden behind the player
	if not player.first_person:
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(player, "_yaw", player.rotation.y - 0.75, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(player, "_pitch", minf(player._pitch, -0.36), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	SoundDirector.at("splash", spot, -5.0, 1.45)   # the float lands in the hole


## The rod with its line and bobber. Add it to a fishing Player (also used for other players, who
## then fish in the hole nearest to them). Added to anything else it is just a plain wooden rod.
static func make_rod() -> Node3D:
	var rod := RodView.new()
	rod.name = "FishingRod"
	rod.position = Vector3(0.3, 1.0, -0.35)
	rod.rotation.x = -0.95
	return rod


## Visible fishing holes on top of the ice: dark water, a ring of shovelled snow, a few ice blocks and
## a little red flag so the holes can be spotted from the shore.
static func build_holes(parent: Node3D) -> void:
	var water := Toon.mat(Color("#173450"), 0.0)
	var snow := Toon.mat(Color("#f4f8fc"), 1.0)
	var ice := Toon.mat(Color("#cfe8f7"), 0.0)
	var wood := Toon.mat(Color("#8e5a3c"), 0.0)
	var red := Toon.mat(Color("#e74c3c"), 0.0, 0.25)
	var idx := 0
	for sp0 in MapDense.fish_spots():
		var n := Node3D.new()
		n.name = "FishHole%d" % idx
		parent.add_child(n)
		n.position = ice_point(sp0)
		var hole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.5
		cm.height = 0.02
		cm.radial_segments = 20
		hole.mesh = cm
		hole.material_override = water
		hole.position = Vector3(0, 0.02, 0)
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(hole)
		var rim := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.48
		tm.outer_radius = 0.74
		tm.rings = 20
		tm.ring_segments = 6
		rim.mesh = tm
		rim.material_override = snow
		rim.position = Vector3(0, 0.02, 0)
		rim.scale = Vector3(1, 0.42, 1)
		n.add_child(rim)
		# the blocks that were sawn out of the hole
		for k in 4:
			var a := float(k) * 1.37 + float(idx) * 0.9 + 2.2
			var blk := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.24 - 0.03 * k, 0.13 + 0.02 * (k % 2), 0.17)
			blk.mesh = bm
			blk.material_override = ice
			blk.position = Vector3(cos(a) * 0.92, bm.size.y * 0.5, sin(a) * 0.92)
			blk.rotation.y = a * 1.7
			n.add_child(blk)
		# tip-up flag
		var fa := float(idx) * 0.9 + 0.7
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.014
		pm.bottom_radius = 0.02
		pm.height = 0.95
		pm.radial_segments = 6
		pole.mesh = pm
		pole.material_override = wood
		pole.position = Vector3(cos(fa) * 0.86, 0.475, sin(fa) * 0.86)
		n.add_child(pole)
		var flag := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.3, 0.18, 0.014)
		flag.mesh = fm
		flag.material_override = red
		flag.position = pole.position + Vector3(0.16, 0.36, 0)
		n.add_child(flag)
		idx += 1


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 11
	add_child(_ui)
	var pc := PanelContainer.new()
	var gui := get_tree().get_first_node_in_group("game_ui")
	if gui and gui.get("theme_main"):
		pc.theme = gui.theme_main
	pc.custom_minimum_size = Vector2(460, 0)
	pc.anchor_left = 0.5
	pc.anchor_right = 0.5
	pc.anchor_top = 1.0
	pc.anchor_bottom = 1.0
	pc.offset_left = -230
	pc.offset_right = 230
	pc.offset_top = -210
	pc.offset_bottom = -90
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pc.add_child(v)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 20)
	v.add_child(_label)
	_meter = TensionMeter.new()
	_meter.custom_minimum_size = Vector2(420, 22)
	v.add_child(_meter)
	_catch_bar = ProgressBar.new()
	_catch_bar.custom_minimum_size = Vector2(420, 12)
	_catch_bar.show_percentage = false
	_catch_bar.max_value = 1.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = GameUI.GOLD
	fill.set_corner_radius_all(4)
	_catch_bar.add_theme_stylebox_override("fill", fill)
	v.add_child(_catch_bar)
	var hint := Label.new()
	hint.text = "E: hook / reel   ·   Move or X: stop fishing"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(GameUI.INK, 0.8))
	v.add_child(hint)


func _start_wait(msg: String) -> void:
	phase = "wait"
	t = 0.0
	wait_for = randf_range(2.5, 7.5)
	_label.text = msg
	_label.add_theme_color_override("font_color", GameUI.INK)
	_meter.visible = false
	_catch_bar.visible = false


func _play(path: String, vol: float, pitch: float = 1.0) -> void:
	if ResourceLoader.exists(path) and DisplayServer.get_name() != "headless":
		_snd.stream = load(SoundDirector.padded(path))   # copy whose first 10 ms survive
		_snd.volume_db = vol
		_snd.pitch_scale = pitch
		_snd.play()


## E pressed while fishing.
func press() -> void:
	match phase:
		"bite":
			phase = "reel"
			t = 0.0
			tension = 0.55
			progress = 0.12
			strength = randf_range(0.8, 1.4)
			_tug_t = 0.4
			_slack_t = 0.0
			_label.text = "Reel it in! Tap E to keep the needle in the green"
			_meter.visible = true
			_catch_bar.visible = true
		"reel":
			tension = minf(tension + 0.13, 1.2)
			SoundDirector.at("reel", player.global_position + Vector3(0, 1.0, 0))   # the reel ratchets
		"wait":
			_label.text = "Patience... wait for the bobber to dip."


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or player.state != "fish":
		_end()
		return
	t += delta
	var dip := 0.0    # how far the bobber is pulled under
	var pull := 0.0   # how hard the rod is bent
	match phase:
		"wait":
			if t >= wait_for:
				phase = "bite"
				t = 0.0
				_label.text = "A BITE! Press E!"
				_label.add_theme_color_override("font_color", GameUI.GOLD)
				_play(BITE, -4.0, 1.2)
				_splash(0.35)
		"bite":
			dip = 0.1 + sin(t * 40.0) * 0.04
			pull = 0.45
			if t > 1.15:
				_start_wait("Too slow, it got away... waiting again")
		"reel":
			dip = 0.08 + sin(t * 25.0) * 0.03 * tension
			pull = clampf(tension, 0.0, 1.0)
			tension -= 0.3 * delta * strength
			_tug_t -= delta
			if _tug_t <= 0.0:
				tension += randf_range(0.1, 0.28) * strength  # the fish pulls
				_tug_t = randf_range(0.5, 1.5)
				_splash(0.3)
			if tension >= GREEN_LO and tension <= GREEN_HI:
				progress += delta / (3.2 * strength)
			else:
				progress -= delta * 0.12
			progress = clampf(progress, 0.0, 1.0)
			_slack_t = _slack_t + delta if tension <= 0.05 else 0.0
			_meter.value = clampf(tension, 0.0, 1.0)
			_meter.queue_redraw()
			_catch_bar.value = progress
			if tension >= 1.0:
				_pause("Snap! The line broke. (Too tight!)", GameUI.DANGER)
			elif _slack_t > 1.6:
				_pause("Too slack... it swam away.", GameUI.DANGER)
			elif progress >= 1.0:
				Game.request("fish_catch")
				_play(PLOP, -2.0, 0.8)
				SoundDirector.at("splash", spot)   # the fish comes out of the water
				_pause("Landed it!", GameUI.GOOD)
				_splash(0.9)
		"pause":
			if t > 2.6:
				_start_wait("Waiting for a bite...")
				_play(PLOP, -8.0)
				if _rod and is_instance_valid(_rod):
					_rod.cast()
	if _rod and is_instance_valid(_rod):
		_rod.dip = dip
		_rod.pull = pull


## Water drops jumping out of the hole.
func _splash(size: float) -> void:
	var w := get_tree().get_first_node_in_group("world")
	if w and w.has_method("spawn_puff"):
		w.spawn_puff(spot + Vector3(0, 0.12, 0), Color(0.82, 0.93, 1.0), size)


func _pause(msg: String, col: Color) -> void:
	phase = "pause"
	t = 0.0
	_label.text = msg
	_label.add_theme_color_override("font_color", col)
	_meter.visible = false
	_catch_bar.visible = false


## The host told us what was on the hook: it jumps out of the hole, then the player holds it up.
func _on_caught(fish: String) -> void:
	if player == null or not is_instance_valid(player):
		return
	var path := "res://assets/models/items/%s.glb" % fish
	# the flying catch lives in the world (never among the players) and removes itself,
	# even when the angler puts the rod away before it has landed
	var w: Node = get_tree().get_first_node_in_group("world") if is_inside_tree() else null
	if w and ResourceLoader.exists(path):
		var m := Props.load_model(path, 1.0, 0.0)
		if m:
			w.add_child(m)
			m.global_position = spot
			m.scale = Vector3.ONE * 1.8
			var tw := m.create_tween()
			tw.set_parallel(true)
			tw.tween_property(m, "global_position", player.global_position + Vector3(0, 2.0, 0), 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(m, "rotation:x", -TAU, 0.34)
			tw.chain().tween_callback(m.queue_free)
			await get_tree().create_timer(0.34).timeout
	if is_instance_valid(self) and player and is_instance_valid(player) and player.state == "fish":
		player.use_tool(fish)  # hold it up for everyone to see (RodView puts the rod away meanwhile)


func _end() -> void:
	if player and is_instance_valid(player):
		player.hold_in_hand("")
	if _rod and is_instance_valid(_rod):
		_rod.queue_free()
	if player and is_instance_valid(player) and player.fishing == self:
		player.fishing = null
	queue_free()


## Line-tension needle with the green "sweet spot".
class TensionMeter extends Control:
	var value := 0.5

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(GameUI.INK, 0.12))
		draw_rect(Rect2(size.x * FishingSession.GREEN_LO, 0, size.x * (FishingSession.GREEN_HI - FishingSession.GREEN_LO), size.y), Color(0.53, 0.86, 0.63, 0.55))
		draw_rect(Rect2(size.x * 0.9, 0, size.x * 0.1, size.y), Color(0.94, 0.46, 0.49, 0.45))
		var x := size.x * value
		draw_rect(Rect2(x - 3, -3, 6, size.y + 6), GameUI.INK)


## The rod as everyone sees it: held in the right hand pointing out over the hole, with a line from
## the rod tip down to a red-and-white bobber floating in the hole. The local FishingSession drives
## `dip` and `pull`; for other players it just bobs gently in the hole nearest to them.
class RodView extends Node3D:
	const MODEL_TIP := Vector3(0, 1.27, -0.05)   # tip of fishing_rod.glb (art_src/scripts/items/build_items.py)

	var spot := Vector3.ZERO
	var has_spot := false
	var dip := 0.0
	var pull := 0.0
	var _tip := Vector3(0, 1.7, 0)
	var _line: MeshInstance3D
	var _bobber: Node3D
	var _t := 0.0
	var _cast_k := -1.0
	var _held_t := 0.0
	var _pull_s := 0.0
	var _trophy_len := 0.0

	func _ready() -> void:
		var pl := get_parent() as Player
		var model: Node3D = null
		if pl and ResourceLoader.exists(FishingSession.ROD_GLB):
			model = Props.load_model(FishingSession.ROD_GLB, 1.0, 0.0)
		if model:
			add_child(model)
			_tip = MODEL_TIP
		else:
			_build_plain_rod()
		if pl == null:
			set_process(false)
			return
		_line = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.014, 0.014, 1.0)
		_line.mesh = bm
		_line.material_override = Toon.mat(Color("#39424e"), 0.0)
		_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_line.top_level = true
		_line.visible = false
		add_child(_line)
		_bobber = Node3D.new()
		_bobber.top_level = true
		_bobber.visible = false
		add_child(_bobber)
		var low := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.085
		sm.height = 0.17
		low.mesh = sm
		low.material_override = Toon.mat(Color("#f5f6fa"), 0.0)
		_bobber.add_child(low)
		var top := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.09
		hm.height = 0.09
		hm.is_hemisphere = true
		top.mesh = hm
		top.material_override = Toon.mat(Color("#ff4d4d"), 0.0, 0.4)
		_bobber.add_child(top)
		var stick := MeshInstance3D.new()
		var stm := CylinderMesh.new()
		stm.top_radius = 0.012
		stm.bottom_radius = 0.012
		stm.height = 0.12
		stm.radial_segments = 6
		stick.mesh = stm
		stick.material_override = Toon.mat(Color("#ff4d4d"), 0.0, 0.4)
		stick.position = Vector3(0, 0.13, 0)
		_bobber.add_child(stick)

	func _build_plain_rod() -> void:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.012
		cm.bottom_radius = 0.028
		cm.height = 1.7
		cm.radial_segments = 6
		mi.mesh = cm
		mi.material_override = Toon.mat(Color("#8e5a3c"), 0.0)
		mi.position = Vector3(0, 0.85, 0)
		add_child(mi)
		var reel := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.06
		rm.bottom_radius = 0.06
		rm.height = 0.05
		reel.mesh = rm
		reel.material_override = Toon.mat(Color("#c0392b"), 0.0)
		reel.position = Vector3(0.05, 0.25, 0)
		reel.rotation.z = PI * 0.5
		add_child(reel)

	## Throw the bobber from the rod tip into the hole.
	func cast() -> void:
		_cast_k = 0.0

	## The catch is held up high between both hands, side-on and big enough to read from the camera.
	func _show_trophy(pl: Player) -> void:
		var item := pl._hand_item
		if pl.rig == null or pl.rig.wrists.size() < 2 or not pl.rig.wrists[0].is_inside_tree():
			return
		if _trophy_len <= 0.0:
			_trophy_len = 0.3
			for mi in item.find_children("*", "MeshInstance3D", true, false):
				_trophy_len = maxf(_trophy_len, (mi as MeshInstance3D).get_aabb().size.y)
			_trophy_len = clampf(_trophy_len, 0.15, 0.7)
		var sc := clampf(0.66 / _trophy_len, 1.15, 3.0)
		var bas := Basis(Vector3.UP, pl.global_rotation.y) * Basis(Vector3.FORWARD, PI * 0.5 + sin(_t * 13.0) * 0.1)
		var mid := (pl.rig.wrists[0].global_position + pl.rig.wrists[1].global_position) * 0.5
		var grow := minf(_held_t / 0.15, 1.0)
		item.global_transform = Transform3D(bas.scaled(Vector3.ONE * sc * grow), mid + Vector3(0, 0.14, 0) - bas.y * (_trophy_len * sc * 0.5))

	func _process(delta: float) -> void:
		var pl := get_parent() as Player
		if pl == null:
			return
		_t += delta
		# other players: fish in the hole nearest to where they stand
		if not has_spot and _t > 0.25:
			var best := 6.0
			for sp in MapDense.fish_spots():
				var d := Vector2(sp.x - pl.global_position.x, sp.z - pl.global_position.z).length()
				if d < best:
					best = d
					spot = FishingSession.ice_point(sp)
					has_spot = true
			if has_spot:
				cast()
			else:
				_t = -1.0   # look again in a moment
		# while a caught fish is held up the rod is put away; afterwards the fish goes into the bag
		var holding := pl._hand_item != null and is_instance_valid(pl._hand_item)
		if holding:
			_held_t += delta
			_show_trophy(pl)
			if _held_t > 2.5:
				pl.hold_in_hand("")
				cast()
		else:
			_held_t = 0.0
			_trophy_len = 0.0
		visible = not holding
		# the rod: grip at the right hand, pointing forward over the hole, bending when the fish pulls
		var hand := pl.global_transform * Vector3(0.22, 1.05, -0.35)
		if pl.rig and pl.rig.wrists.size() > 1 and pl.rig.wrists[1].is_inside_tree():
			hand = pl.rig.wrists[1].global_position
		_pull_s = lerpf(_pull_s, pull, minf(delta * 9.0, 1.0))
		var tilt := -1.22 + sin(_t * 1.7) * 0.03 - _pull_s * 0.3 + sin(_t * 33.0) * 0.035 * _pull_s
		global_transform = Transform3D(Basis(Vector3.UP, pl.global_rotation.y) * Basis(Vector3.RIGHT, tilt), hand)
		var show := has_spot and not holding
		_line.visible = show
		_bobber.visible = show
		if not show:
			return
		var tip := global_transform * _tip
		var rest := spot + Vector3(0, 0.075, 0)
		var bob := rest + Vector3(0, sin(_t * 3.0) * 0.012 - dip, 0)
		if _cast_k >= 0.0:
			_cast_k += delta / 0.45
			var k := minf(_cast_k, 1.0)
			bob = tip.lerp(rest, k) + Vector3(0, sin(k * PI) * 0.55, 0)
			if k >= 1.0:
				_cast_k = -1.0
				var w := get_tree().get_first_node_in_group("world")
				if w and w.has_method("spawn_puff"):
					w.spawn_puff(rest + Vector3(0, 0.05, 0), Color(0.82, 0.93, 1.0), 0.4)
		_bobber.global_transform = Transform3D(Basis(Vector3.RIGHT, sin(_t * 2.3) * 0.12), bob)
		var ll := tip.distance_to(bob)
		if ll > 0.05:
			var dir := (bob - tip) / ll
			var up := Vector3.FORWARD if absf(dir.y) > 0.98 else Vector3.UP
			_line.global_transform = Transform3D(Basis.looking_at(dir, up) * Basis.from_scale(Vector3(1, 1, ll)), (tip + bob) * 0.5)
