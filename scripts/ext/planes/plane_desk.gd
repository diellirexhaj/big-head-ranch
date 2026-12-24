class_name PlaneDesk
extends RefCounted
## The flight desk in the Northwind office: one ranch-journal card (the game's own paper card: dimmed world, Esc
## closes). Tab "planes": the three aircraft to buy or hire for the day, the Barn Swallow, Juno's lesson.
## Tab "freight": what flying is for - the strips and the air freight word. The host decides every purchase.

const PANEL := "planes_desk"
const BLURB := {
	"skylark": "Two seats, slow and kind. Lifts off in a field's length and lands on snow, ice and meadows.",
	"meadowlark": "Four seats: the whole gang looks out over the valley. Steady, roomy, a crate bay.",
	"firefly": "Small and quick. Rolls fast, climbs hard - for pilots who already love flying.",
}


static func open(tree: SceneTree, tab: String) -> void:
	var gui := tree.get_first_node_in_group("game_ui")
	if gui == null or not gui.has_method("_open"):
		return
	var v: VBoxContainer = gui._open(PANEL, Vector2(820, 0))
	v.add_theme_constant_override("separation", 10)
	v.add_child(gui._title("Northwind Airfield", 42))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	for pair: Array in [["planes", "Planes"], ["freight", "Freight & strips"]]:
		var key := String(pair[0])
		tabs.add_child(gui._tab_button(String(pair[1]), key == tab, func() -> void:
			PlaneDesk.open(tree, key)))
	v.add_child(tabs)
	v.add_child(gui._label("Ranch wallet: %s" % Defs.money(Game.wallet), 20))
	if tab == "freight":
		_freight(gui, v)
	else:
		_planes(gui, v, tree)
	v.add_child(gui._button("Close (Esc)", Callable(gui, "_close_panel")))


static func _planes(gui: Node, v: VBoxContainer, tree: SceneTree) -> void:
	if not StoryExt.open("flying") and not Game.sandbox:
		v.add_child(gui._label("Juno: \"First the Barn Swallow flies again - then I hire out planes and sell them. Hangar 3.\"", 18, true))
	for row: Array in PlanesExt.FLEET:
		var t := String(row[0])
		if not Defs.VEHICLES.has(t):
			continue
		var d: Dictionary = Defs.VEHICLES[t]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		box.add_child(gui._label("%s  -  %d seats" % [String(d.name), int(d.seats)], 24))
		box.add_child(gui._label(String(BLURB.get(t, "")), 18, true))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		var vn := PlanesExt.fleet_plane(t)
		var mine := vn != "" and int(PlanesExt.hired.get(vn, -1)) == Game.day
		if mine:
			line.add_child(gui._label("Hired until tonight - it waits on the apron.", 18))
		else:
			line.add_child(gui._button("Hire for today  %s" % Defs.money(PlanesExt.hire_price(t)), func() -> void:
				Game.request("planes_hire", [t])
				_reopen(tree, "planes")))
		line.add_child(gui._button("Buy  %s" % Defs.money(int(d.price)), func() -> void:
			Game.request("planes_buy", [t])
			_reopen(tree, "planes")))
		box.add_child(line)
		v.add_child(box)
	var sw := "The Barn Swallow (hangar 3): " + ("mended - Juno lends it free." if PlanesExt.fixed else "waiting for %d plane parts, %d planks and %s." % [PlanesExt.REPAIR_PARTS, PlanesExt.REPAIR_PLANKS, Defs.money(PlanesExt.REPAIR_COST)])
	v.add_child(gui._label(sw, 18, true))
	v.add_child(gui._label("Juno's lesson: take off, fly through the five gold rings, land on runway 09." + ("  (flown!)" if PlanesExt.lesson else ""), 18, true))


static func _freight(gui: Node, v: VBoxContainer) -> void:
	v.add_child(gui._label("Today's freight orders (Juno's pins):", 22))
	var any := false
	for j: Dictionary in PlaneFreight.jobs:
		if int(j.get("day", -1)) != Game.day:
			continue
		any = true
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.add_child(gui._label(PlaneFreight.line(j), 18))
		if not bool(j.taken):
			var jid := int(j.id)
			row.add_child(gui._button("Take it", func() -> void:
				Game.request("planes_freight", [jid])
				_reopen(gui.get_tree(), "freight")))
		v.add_child(row)
	if not any:
		v.add_child(gui._label("  -  nothing pinned up: new orders come every morning.", 18))
	if not PlanesExt.lesson:
		v.add_child(gui._label("Juno hands out freight once you have flown her lesson.", 18, true))
	v.add_child(gui._label("Strips where an aircraft may land:", 22))
	for s: String in ["Northwind runway 09/27 - 760 m of plowed asphalt", "Starfall strip - 230 m of packed snow, far in the east", "Glimmerfrost Lake - a flagged lane on the ice", "Far Meadow on the ranch - level and kept free"]:
		v.add_child(gui._label("  -  " + s, 18, true))
	v.add_child(gui._label("Crates ride in the baggage bay: carry them to the plane and load them like a pickup. Juno pins the freight orders on this board.", 18, true))


static func _reopen(tree: SceneTree, tab: String) -> void:
	# the host's answer (money, hire) arrives a moment later: show the card again then
	await tree.create_timer(0.4).timeout
	var gui := tree.get_first_node_in_group("game_ui")
	if gui and String(gui.get("open_panel")) == PANEL:
		open(tree, tab)
