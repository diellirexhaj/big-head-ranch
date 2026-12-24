extends RefCounted
## Builds the world of the new map (docs/full/MAP_PLAN.md) in place of MapBuilder's old ground, roads, town and
## dressing. Called by MapBuilder.build() when MapPlan.on() is true (start the game with `-- --newmap`).
## Each part lives in its own file owned by one builder; a part that does not exist yet is simply skipped, so
## every builder can see its own work in the game from its first hour.
##   B  plan_ground.gd  plan_water.gd  plan_forest.gd      build(root: Node3D) -> void
##   C  plan_roads.gd   plan_junctions.gd  plan_signs.gd   build(root: Node3D) -> void
##   D  plan_lots.gd    (plan_houses.gd, plan_fences.gd are its helpers)
##   E  plan_traffic.gd                                     build(root: Node3D) -> void (lane graph: TrafficGraph)
## No class_name here or in the parts (a new class name needs an editor import on every seat): parts are loaded
## by path. Rule for every part: its nodes go under ONE parent it gets from MapPlan.part_root(root, "<Name>"),
## and per district under MapPlan.district_root(part, district_id), so the audit and the draw census can tell who
## made what and far districts can be put to sleep by node.

const PARTS: Array[String] = [
	"res://scripts/mapplan/plan_ground.gd",
	"res://scripts/mapplan/plan_water.gd",
	"res://scripts/mapplan/plan_roads.gd",
	"res://scripts/mapplan/plan_junctions.gd",
	"res://scripts/mapplan/plan_lots.gd",
	"res://scripts/mapplan/plan_signs.gd",
	"res://scripts/mapplan/plan_forest.gd",
	"res://scripts/mapplan/plan_traffic.gd",
]


## Will: build every part of the new map that exists, in the order above. Same on every PC.
static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	MapPlan.feed_spots()
	if MapPlan.yard():
		# `-- --newmap --yard`: only the ranch corner, in a second or two (scripts/mapplan/plan_yard.gd)
		(load("res://scripts/mapplan/plan_yard.gd") as GDScript).call("build", root)
		return
	var built: Array = []
	var has_ground := ResourceLoader.exists("res://scripts/mapplan/plan_ground.gd")
	var has_roads := ResourceLoader.exists("res://scripts/mapplan/plan_roads.gd")
	if not has_ground or not has_roads:
		(load("res://scripts/mapplan/plan_yard.gd") as GDScript).call("build_region", root, not has_ground, not has_roads)
	for path: String in PARTS:
		if not ResourceLoader.exists(path):
			continue
		var scr := load(path) as GDScript
		if scr == null or not scr.can_instantiate():
			push_error("PlanWorld: cannot load " + path + " (a parse error in that part): the other parts are still built")
			continue
		var t1 := Time.get_ticks_msec()
		_loading_step(path.get_file().get_basename())   # --- art seat --- the loading card's progress
		scr.call("build", root)
		built.append("%s %d ms" % [path.get_file().get_basename(), Time.get_ticks_msec() - t1])
	_loading_step("place_signs")   # --- art seat --- the loading card's progress
	(load("res://scripts/fronts/place_signs.gd") as GDScript).call("build", root)   # --- art seat --- the named places' signs
	print("[planworld] built %d parts in %d ms: %s" % [built.size(), Time.get_ticks_msec() - t0, ", ".join(built)])
	# hold the local player and the vehicles this PC drives on the surface until the ground under them is solid
	var guard := (load("res://scripts/mapplan/ground_guard.gd") as GDScript).new() as Node
	guard.name = "PlanGroundGuard"
	root.add_child(guard)


# --- art seat --- the build holds the main loop for half a minute: between parts the loading card (game_ui.gd
# loading_step, group "loading_ui") shows the step and draws one frame by hand. Nothing happens without that card.
static func _loading_step(key: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.call_group("loading_ui", "loading_step", key)
# --- end art seat ---
