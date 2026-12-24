extends PanelContainer
## Items seat: the slots of a vehicle bed (and of its hitched trailer) on the play screen, shown while you
## stand at the vehicle with something in your hands or at its loaded back, and while you drive it loaded.
## One square per slot: the picture of what rides there and how many, or an empty square.
## Built only when what it shows changes (ItemsWorld asks five times a second while things are around).

const PAPER := Color("#f6ecda")
const INK := Color("#3b2a20")
## Kinds without a picture of their own borrow the nearest one the art seat made.
const PICS := {"bucket": "tool_feed_bucket", "hay_bale": "kit_hay_bale", "lantern": "kit_lantern", "egg_crate": "egg",
	"poultry_crate": "crate", "heavy_crate": "crate", "jerry_can": "tool_watering_can"}

var _ui: Node = null
var _sig := ""
var _box: VBoxContainer


func setup(ui: Node) -> void:
	_ui = ui
	name = "ItemsBedSlots"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = ui._hud_back(12)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 9
	add_theme_stylebox_override("panel", sb)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	visible = false
	# right edge, a little below the middle (clear of the prompt, the backpack strip and the minimap)
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.5
	anchor_bottom = 0.5
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_right = -18.0
	offset_left = -18.0
	offset_top = 40.0


## The vehicles to show for the player of this PC: [vehicle name, ...] (its bed, then its trailer), or [].
static func wanted(me: Player) -> Array:
	if me == null:
		return []
	var v: Vehicle = me.seat_vehicle as Vehicle
	var loaded_only := true
	if v == null and me.interact_target is Vehicle:
		v = me.interact_target as Vehicle
		loaded_only = not me.carrying.begins_with("item:")
	if v == null:
		return []
	var out: Array = []
	for vn: String in ItemsExt._with_trailer(String(v.name)):
		if ItemsExt.slots_of(vn) > 0:
			out.append(vn)
	if out.is_empty():
		return []
	if loaded_only:
		var any := false
		for vn: String in out:
			any = any or ItemsExt.slots_used(vn) > 0
		if not any:
			return []
	return out


## Show these vehicles' slots (or hide with []). Cheap when nothing changed.
func show_for(names: Array) -> void:
	var sig := ""
	for vn: String in names:
		sig += "%s/%d|" % [vn, ItemsExt.slots_of(vn)]
		for id: int in ItemsExt.bed_ids(vn):
			var r: Array = ItemsExt.rows[id]
			sig += "%s:%s:%d:%d," % [String(r[ItemsExt.I_WHERE]), String(r[ItemsExt.I_KIND]), int(r[ItemsExt.I_QTY]), int(r[ItemsExt.I_DATA])]
	if sig == _sig:
		return
	_sig = sig
	for c: Node in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	visible = not names.is_empty()
	if not visible:
		return
	for vn: String in names:
		_vehicle_rows(vn)
	_fit.call_deferred()


## Grow to the left from the right edge (the containers know their size one frame later).
func _fit() -> void:
	var ms := get_combined_minimum_size()
	offset_right = -18.0
	offset_left = -18.0 - ms.x
	offset_bottom = offset_top + ms.y


func _vehicle_rows(vn: String) -> void:
	var total := ItemsExt.slots_of(vn)
	var m := ItemsExt.slot_map(vn)
	var title: Label = _ui._label("%s   %d of %d slots" % [_name_of(vn), m.size(), total], 16)
	_ui._hud_ink(title, 4)
	_box.add_child(title)
	var grid := GridContainer.new()
	grid.columns = mini(total, 6)
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(grid)
	for s in total:
		grid.add_child(_slot(m, s))


func _slot(m: Dictionary, s: int) -> Control:
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(46, 46)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.set_corner_radius_all(6)
	st.set_border_width_all(2)
	var used := m.has(s)
	st.bg_color = Color(PAPER, 0.92) if used else Color(PAPER, 0.16)
	st.border_color = Color(INK, 0.85) if used else Color(PAPER, 0.45)
	cell.add_theme_stylebox_override("panel", st)
	if not used:
		return cell
	var id := int(m[s])
	var r: Array = ItemsExt.rows.get(id, [])
	if r.is_empty():
		return cell
	var kind := String(r[ItemsExt.I_KIND])
	var first := not m.has(s - 1) or int(m[s - 1]) != id
	if not first:
		st.bg_color = Color(PAPER, 0.6)   # the second slot a heavy thing takes
		var dash: Label = _ui._label("+", 18)
		dash.add_theme_color_override("font_color", INK)
		dash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(dash)
		return cell
	var pic_item := kind.substr(2) if kind.begins_with("c:") else kind
	pic_item = String(PICS.get(pic_item, pic_item))
	var ic := ItemIcon.for_item(pic_item, 34.0)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cell.add_child(ic)
	var q := int(r[ItemsExt.I_QTY])
	if q > 1 and bool(ItemsDefs.row(kind).get("counted", true)):
		var n: Label = _ui._label(str(q), 14)
		n.add_theme_color_override("font_color", INK)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		cell.add_child(n)
	cell.tooltip_text = ItemsDefs.text(kind, q, int(r[ItemsExt.I_DATA]))
	return cell


static func _name_of(vn: String) -> String:
	var v := Game._vehicle_node(vn) as Vehicle
	if v != null and v.def.has("name"):
		return String(v.def.name)
	return vn
