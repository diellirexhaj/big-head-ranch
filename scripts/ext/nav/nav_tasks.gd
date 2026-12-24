class_name NavTasks
extends RefCounted
## The list for the task picker: everything a player could do right now, read from the real game state.
## Rows: {id, group, title, desc, reward, pos (Vector2 x,z)}. Nothing here is synced: each player
## chooses their own task.

const GROUPS := ["Ranch chores", "Jobs for money", "Festival", "Fun places", "Shops"]
const SHOP_NAMES := {
	"general": "General store", "diner": "Diner", "bank": "Bank", "livestock": "Livestock dealer",
	"clothes": "Clothes shop", "dealer": "Sleighway Motors", "hardware": "Hardware store",
	"market": "FreshMart", "clinic": "Doc Hazel's Clinic", "garage": "Wrench & Wreath Auto Parts",
}
const SHOP_DESC := {
	"general": "Seeds, feed and everyday things", "diner": "A warm meal when you are hungry",
	"bank": "Loans and savings", "livestock": "Buy and sell animals", "clothes": "New outfits",
	"dealer": "Cars and trucks", "hardware": "Tools and building parts", "market": "Groceries",
	"clinic": "Patch yourself up", "garage": "Repairs for your car",
}


static func _v2(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


static func _row(id: String, group: String, title: String, desc: String, reward: String, pos: Vector2) -> Dictionary:
	return {"id": id, "group": group, "title": title, "desc": desc, "reward": reward, "pos": pos}


static func list(world: Node) -> Array:
	var out: Array = []
	var g := "Ranch chores"
	out.append(_row("barn", g, "Look after the animals", "Fill the troughs at the pens by the barn", "", RanchSpots.FEED_HINT))
	out.append(_row("field", g, "Work the field", "Plant seeds, water and harvest", "", _v2(MapBuilder.FIELD_ORIGIN) + Vector2(8, 8)))
	out.append(_row("stand", g, "Sell at the Ranch Stand", "Turn your harvest into money", "", _v2(MapBuilder.STAND_POS)))
	out.append(_row("storage", g, "Ranch storage", "Drop off or fetch your goods", "", _v2(MapBuilder.STORAGE_POS)))
	out.append(_row("bed", g, "Go to bed", "Sleep to start a fresh day", "", _v2(MapBuilder.BED_POS)))
	out.append_array(BuildExt.task_rows(g))   # --- build seat --- the first building job: a workshop shed
	if LandExt.ON:   # --- land seat --- clear the wild land round the ranch (guides to the nearest parcel to work)
		var lt := LandExt.task(_me())
		if not lt.is_empty():
			out.append(_row("land", g, String(lt.title), String(lt.desc), String(lt.reward), lt.pos))
	g = "Jobs for money"
	var done: Array = Game.missions.get("done", [])
	var tr: Dictionary = Game.missions.get("tree_rush", {})
	if tr.get("state", "") == "active":
		out.append(_row("tree_rush", g, "Tree Rush", "Bring Christmas trees to the town square (%d/%d)" % [int(tr.get("delivered", 0)), int(tr.get("target", 3))], "", _v2(MapBuilder.TREE_DROP)))
	else:
		out.append(_row("tree_rush", g, "Tree Rush", "Talk to Mayor Mabel in the town square", "done once" if done.has("tree_rush") else "", _v2(MapBuilder.PLAZA) + Vector2(-4, -2)))
	var gr: Dictionary = Game.missions.get("gift_run", {})
	var post: Array = MapBuilder.SHOP_SPOTS["post"]
	var gift_pos := Vector2(float(post[0]) + 2.5, float(post[1]) + 1.5)
	var gift_desc := "Talk to Postmaster Pip at the post office"
	if gr.get("state", "") == "active" and world and "gift_markers" in world:
		var left: Array = gr.get("left", [])
		var me := _me()
		var best := INF
		for i in left:
			var idx := int(i)
			if idx >= 0 and idx < (world.gift_markers as Array).size():
				var mp := _v2((world.gift_markers[idx] as Node3D).global_position)
				if mp.distance_to(me) < best:
					best = mp.distance_to(me)
					gift_pos = mp
		gift_desc = "Deliver to the nearest glowing mailbox (%d to go)" % left.size()
	out.append(_row("gift_run", g, "Gift Run", gift_desc, "done once" if done.has("gift_run") else "", gift_pos))
	out.append(_row("sprint", g, "Snowy Sprint", "Race one lap of the ring road under 2:20", "done once" if done.has("sprint") else "", Vector2(40, 128)))
	g = "Festival"
	var diner: Array = MapBuilder.SHOP_SPOTS["diner"]
	if done.has("feast"):
		out.append(_row("feast", g, "Christmas Feast", "The festival is on every night at 20:00", "", _v2(MapBuilder.PLAZA)))
	else:
		out.append(_row("feast", g, "Christmas Feast", "Chef Juniper needs food for the feast", "", Vector2(float(diner[0]) - 3.0, float(diner[1]) + 1.5)))
	out.append(_row("market_x", g, "Christmas Market", "Stalls and lights by the big tree", "", Vector2(176, 62)))
	var np := MapPlan.from_today("northpole", Vector3(-150, 0, -296))   # --- rh2 seat --- its pad on the new map
	out.append(_row("santa", g, "North Pole Lodge", "Visit Santa far in the north-west", "", Vector2(np.x, np.z)))
	g = "Fun places"
	var sh := MapBuilder.sled_top() + (Vector2(40, -20) if not MapPlan.rehoused("sledhill") else Vector2.ZERO)   # --- rh2 seat ---
	out.append(_row("sled", g, "Sled Hill", "Slide down the big hill with friends", "", sh if MapPlan.rehoused("sledhill") else _v2(Vector3(sh.x, 0, sh.y))))
	out.append(_row("pond", g, "Frosty Pond", "Fishing and a quiet bench", "", MapBuilder.POND_C + Vector2(0, -MapBuilder.POND_R - 4.0)))
	for pl: Array in MapDense.pois + Ext.places():
		if String(pl[2]) in ["fun", "poi", "xmas"] and out.size() < 40:
			out.append(_row("place_" + String(pl[0]), g, String(pl[0]), "", "", pl[1]))
	g = "Shops"
	for id: String in SHOP_NAMES:
		if MapBuilder.SHOP_SPOTS.has(id):
			var sp: Array = MapBuilder.SHOP_SPOTS[id]
			out.append(_row("shop_" + id, g, SHOP_NAMES[id], SHOP_DESC.get(id, ""), "", Vector2(float(sp[0]), float(sp[1]) + float(sp[2]) * 5.0)))
	return out


static func find(world: Node, id: String) -> Dictionary:
	for t: Dictionary in list(world):
		if t.id == id:
			return t
	return {}


static func _me() -> Vector2:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return Vector2.ZERO
	var p := tree.get_first_node_in_group("local_player") as Node3D
	return _v2(p.global_position) if p else Vector2.ZERO
