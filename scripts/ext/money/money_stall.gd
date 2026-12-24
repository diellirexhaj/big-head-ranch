class_name MoneyStall
extends Node3D
## The Ranch Goods Stall: a small wooden market stall with a striped canvas roof next to Snowcap Savings.
## The crates on the counter show what the ranch has on sale right now (redrawn when the host's list changes).

const WOOD := Color("#8a5c35")
const WOOD_DARK := Color("#6b4a32")
const CANVAS_A := Color("#f3ead6")
const CANVAS_B := Color("#a8463a")
const COUNTER_TOP := 1.05

var _crates: Node3D
var _shown := ""


func _ready() -> void:
	var gy := MapBuilder.height(MoneyMarket.SPOT.x, MoneyMarket.SPOT.y)
	position = Vector3(MoneyMarket.SPOT.x, gy, MoneyMarket.SPOT.y)
	rotation.y = MoneyExt.FACE_YAW
	if MapPlan.on():   # --- rh1 seat --- beside the town square on the plan's Old Town Plaza
		position = MoneyMarket.stall_world()
	_build()
	_crates = Node3D.new()
	_crates.name = "Crates"
	add_child(_crates)
	_redraw()
	Game.ext_changed.connect(_on_ext_changed)
	var front := global_position + MoneyMarket.stall_out() * 1.9   # --- rh1 seat --- the stall's own facing
	Interactable.make(get_parent(), front + Vector3(0, 1.0, 0), 3.0, _prompt, _use, "GoodsStallFront")


func _prompt(_p: Node) -> String:
	return "E: %s  (sell your goods in town)" % MoneyMarket.NAME


func _use(_p: Node) -> void:
	MoneyDesk.open_stall(get_tree())


func _on_ext_changed(seat: String) -> void:
	if seat == "money":
		_redraw()


func _build() -> void:
	var st := Props.vc_begin()
	var I := Basis()
	var w := 4.4
	# counter (front) and a low back shelf
	Props.vc_box(st, Vector3(w, COUNTER_TOP, 0.9), Transform3D(I, Vector3(0, COUNTER_TOP * 0.5, 0.55)), WOOD)
	Props.vc_box(st, Vector3(w + 0.2, 0.08, 1.05), Transform3D(I, Vector3(0, COUNTER_TOP + 0.02, 0.55)), WOOD_DARK)
	for i in 5:
		Props.vc_box(st, Vector3(0.05, COUNTER_TOP - 0.15, 0.04), Transform3D(I, Vector3(-w * 0.5 + 0.4 + i * (w - 0.8) / 4.0, COUNTER_TOP * 0.5, 1.01)), WOOD_DARK)
	Props.vc_box(st, Vector3(w, 0.8, 0.5), Transform3D(I, Vector3(0, 0.4, -1.1)), WOOD)
	# four posts
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var h := 2.9 if sz > 0 else 2.5
			Props.vc_box(st, Vector3(0.16, h, 0.16), Transform3D(I, Vector3(sx * (w * 0.5 - 0.05), h * 0.5, 1.0 if sz > 0 else -1.3)), WOOD_DARK)
	# striped canvas roof, sloping to the back, with a scalloped valance at the front
	var stripes := 8
	var tilt := Basis(Vector3.RIGHT, -0.17)
	var cv := Props.vc_begin()   # the canopy gets only a dusting of snow so its stripes stay readable
	for i in stripes:
		var sx := -w * 0.5 - 0.15 + (w + 0.3) * (float(i) + 0.5) / stripes
		Props.vc_box(cv, Vector3((w + 0.3) / stripes, 0.06, 2.8), Transform3D(tilt, Vector3(sx, 2.78, -0.15)), CANVAS_A if i % 2 == 0 else CANVAS_B)
		Props.vc_box(cv, Vector3((w + 0.3) / stripes * 0.8, 0.22, 0.04), Transform3D(I, Vector3(sx, 2.86, 1.24)), CANVAS_A if i % 2 == 0 else CANVAS_B)
	Props.vc_commit(cv, self, 0.15, 260.0)
	# paving under the stall and a step of stone towards the plaza
	Props.vc_box(st, Vector3(w + 2.6, 0.06, 5.2), Transform3D(I, Vector3(0, 0.03, 0.6)), Color("#9a8b76"))
	for i in 7:
		Props.vc_box(st, Vector3(0.04, 0.065, 5.2), Transform3D(I, Vector3(-w * 0.5 - 1.3 + (w + 2.6) * float(i) / 6.0, 0.035, 0.6)), Color("#857762"))
	# a painted front panel on the counter (green with a cream edge)
	Props.vc_box(st, Vector3(w - 0.3, 0.5, 0.04), Transform3D(I, Vector3(0, 0.62, 1.03)), Color("#2f5446"))
	Props.vc_box(st, Vector3(w - 0.2, 0.05, 0.05), Transform3D(I, Vector3(0, 0.9, 1.03)), Color("#efe4cc"))
	# beam across the front posts (the lantern and the scale hang from it)
	Props.vc_box(st, Vector3(w + 0.1, 0.14, 0.14), Transform3D(I, Vector3(0, 2.72, 1.0)), WOOD_DARK)
	# hanging scale: a chain, a brass beam and two dishes
	Props.vc_beam(st, Vector3(1.1, 2.65, 1.0), Vector3(1.1, 2.05, 1.0), 0.03, Color("#3a3a3a"))
	Props.vc_box(st, Vector3(0.62, 0.04, 0.04), Transform3D(I, Vector3(1.1, 2.04, 1.0)), Color("#c9973a"))
	for sx in [-0.3, 0.3]:
		Props.vc_beam(st, Vector3(1.1 + sx, 2.03, 1.0), Vector3(1.1 + sx, 1.72, 1.0), 0.015, Color("#3a3a3a"))
		Props.vc_box(st, Vector3(0.26, 0.04, 0.26), Transform3D(I, Vector3(1.1 + sx, 1.7, 1.0)), Color("#c9973a"))
	# hanging lantern on the left: chain, cap, frame (the glass glows below)
	Props.vc_beam(st, Vector3(-1.5, 2.65, 1.0), Vector3(-1.5, 2.3, 1.0), 0.03, Color("#3a3a3a"))
	Props.vc_box(st, Vector3(0.3, 0.06, 0.3), Transform3D(I, Vector3(-1.5, 2.28, 1.0)), Color("#2a2420"))
	Props.vc_box(st, Vector3(0.26, 0.05, 0.26), Transform3D(I, Vector3(-1.5, 1.92, 1.0)), Color("#2a2420"))
	# chalk A-board in front: two slate panels in a wooden frame
	for side in [-1.0, 1.0]:
		var ab := Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, side * 0.22)
		var at := Vector3(-1.9, 0.5, 2.55) + Basis(Vector3.UP, 0.5) * Vector3(0, 0, side * 0.11)
		Props.vc_box(st, Vector3(0.74, 1.0, 0.04), Transform3D(ab, at), WOOD_DARK)
		Props.vc_box(st, Vector3(0.62, 0.86, 0.05), Transform3D(ab, at), Color("#2c3330"))
	# crates of produce stacked on the paving beside the stall (decoration, always full)
	Props.vc_commit(st, self, 0.7, 260.0)
	for cr: Array in [["carrot", Vector3(2.75, 0.2, 1.3), 0.2], ["potato", Vector3(2.75, 0.2, 0.75), -0.1], ["cabbage", Vector3(2.75, 0.55, 1.0), 0.35], ["egg", Vector3(-2.8, 0.2, 1.4), 0.1]]:
		var c := Props.goods_crate(String(cr[0]))
		if c:
			add_child(c)
			c.position = cr[1]
			c.rotation.y = float(cr[2])
	# lantern glass (glows) and a warm light under the canopy at night
	var lg := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.2, 0.3, 0.2)
	lg.mesh = bm
	lg.material_override = Toon.mat(Color("#ffd28a"), 0.0, 2.0)
	lg.position = Vector3(-1.5, 2.1, 1.0)
	lg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lg)
	MapBuilder._night_light(self, Vector3(-1.2, 2.0, 1.6), Color("#ffc98a"), 2.2, 7.0)
	# hand-painted name board above the canopy: dark green with cream lettering
	var nb := Props.vc_begin()
	Props.vc_box(nb, Vector3(3.9, 0.66, 0.08), Transform3D(I, Vector3(0, 3.28, 1.26)), Color("#2f5446"))
	Props.vc_box(nb, Vector3(4.02, 0.08, 0.1), Transform3D(I, Vector3(0, 3.63, 1.26)), Color("#efe4cc"))
	Props.vc_box(nb, Vector3(4.02, 0.08, 0.1), Transform3D(I, Vector3(0, 2.93, 1.26)), Color("#efe4cc"))
	for sx in [-1.0, 1.0]:
		Props.vc_box(nb, Vector3(0.08, 0.5, 0.08), Transform3D(I, Vector3(sx * 1.6, 3.0, 1.2)), WOOD_DARK)
	Props.vc_commit(nb, self, 0.0, 260.0)
	var font: Font = load(MapBuilder.SIGN_FONT) if ResourceLoader.exists(MapBuilder.SIGN_FONT) else null
	var nl := Label3D.new()
	nl.text = MoneyMarket.NAME
	if font:
		nl.font = font
	nl.font_size = 72
	nl.pixel_size = 0.0068
	nl.modulate = Color("#f6ecd2")
	nl.outline_size = 0
	nl.shaded = false
	nl.double_sided = false
	nl.position = Vector3(0, 3.28, 1.31)
	nl.visibility_range_end = 150.0
	add_child(nl)
	var chalk := Label3D.new()
	chalk.text = "Fresh\nfrom the\nranch!"
	if font:
		chalk.font = font
	chalk.font_size = 34
	chalk.pixel_size = 0.0042
	chalk.modulate = Color("#ece8dc")
	chalk.outline_size = 0
	chalk.shaded = true
	# written on the front slate: same lean as the panel, just in front of its face
	var face := Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, 0.22)
	chalk.basis = face
	chalk.position = Vector3(-1.9, 0.5, 2.55) + Basis(Vector3.UP, 0.5) * Vector3(0, 0, 0.11) + face * Vector3(0, 0.02, 0.045)
	chalk.visibility_range_end = 40.0
	add_child(chalk)
	# solid parts: the counter and the back shelf (the canvas is above head height)
	Props.collider_box(Vector3(w, COUNTER_TOP, 0.9), Transform3D(global_basis, global_position + global_basis * Vector3(0, COUNTER_TOP * 0.5, 0.55)), get_parent() as Node3D)
	Props.collider_box(Vector3(w, 0.8, 0.5), Transform3D(global_basis, global_position + global_basis * Vector3(0, 0.4, -1.1)), get_parent() as Node3D)


## The crates on the counter: one per row on the stall, a second one when there are many.
func _redraw() -> void:
	var sig := str(MoneyMarket.rows.map(func(r: Array) -> String: return "%s:%d" % [r[0], mini(int(r[1]), 6)]))
	if sig == _shown:
		return
	_shown = sig
	for c in _crates.get_children():
		c.queue_free()
	var n := MoneyMarket.rows.size()
	for i in n:
		var r: Array = MoneyMarket.rows[i]
		var x := -1.7 + 3.4 * (float(i) + 0.5) / float(maxi(n, 1)) if n > 1 else 0.0
		var stack := 2 if int(r[1]) > 5 else 1
		for k in stack:
			var c := Props.goods_crate(String(r[0]))
			if c == null:
				continue
			_crates.add_child(c)
			c.position = Vector3(x + (k * 0.12 - 0.06) * float(stack - 1), COUNTER_TOP + 0.2 + 0.34 * k, 0.55 - 0.08 * k)
			c.rotation.y = 0.15 * float((i + k) % 3 - 1)
	if n == 0:
		# an empty stall still looks cared for: a chalk board "Ranch goods - ask inside"
		var b := Props.box(Vector3(0.7, 0.5, 0.05), Color("#2f3a33"), Vector3(0, COUNTER_TOP + 0.3, 0.55), _crates, 0.0)
		b.rotation.x = -0.25
