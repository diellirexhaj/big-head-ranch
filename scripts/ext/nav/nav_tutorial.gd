class_name NavTutorial
extends Node
## The guided start. ONE guide: the game's own "Getting started" list (Settings.TUTORIAL, words bottom-left).
## This node only adds the way there: the gold arrow, the turn signs and the minimap line lead to the place
## where the current step happens. Local to each player; nothing is synced; progress is Settings.tutorial_step.

## Short words for the line under the minimap. "" = the step has no place (press a key, throw a snowball).
const SHORT := {
	"till": "Till the field", "plant": "Plant seeds", "water": "Water the seeds", "feed": "Feed the animals",
	"map": "", "drive": "Drive to Old Town", "snowball": "", "sell": "Sell at the Ranch Stand",
}

var hud: NavHud
var _t := 0.0
var _mine := ""              ## the guidance we started ("" = none)
var _reached := false        ## the player walked up to our goal (as opposed to pressing "Stop guiding")
var _quiet_step := -1        ## the player pressed "Stop guiding" during this step: stay quiet until the next one
var _rest := Vector2.INF     ## goal just reached: do not point at it again until the player has walked away


func _ready() -> void:
	hud.arrived.connect(_on_arrived)


## Where a step happens on the map (x, z). Vector2.INF = nowhere in particular.
static func spot(id: String) -> Vector2:
	match id:
		"till", "plant", "water":
			return Vector2(MapBuilder.FIELD_ORIGIN.x, MapBuilder.FIELD_ORIGIN.z) + Vector2(8, 8)
		"feed":
			return RanchSpots.FEED_HINT
		"drive":
			return Vector2(MapBuilder.PLAZA.x, MapBuilder.PLAZA.z)
		"sell":
			return Vector2(MapBuilder.STAND_POS.x, MapBuilder.STAND_POS.z)
	return Vector2.INF


func _on_arrived(id: String, _title: String, at: Vector2) -> void:
	if id.begins_with("tut_"):
		_reached = true
		_rest = at


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	var p := get_tree().get_first_node_in_group("local_player") as Player
	var step := Settings.tutorial_step
	var ours := hud.dest_id.begins_with("tut_")
	if p == null or not Game.active or Settings.cl_bot or step >= Settings.TUTORIAL.size():
		if ours:
			hud.stop()
		_mine = ""
		return
	if hud.tracking() and not ours:
		_mine = ""
		return                       # the player picked something else: their choice wins
	if _mine != "" and not hud.tracking() and not _reached:
		_quiet_step = step           # "Stop guiding" was pressed
	_reached = false
	if not hud.tracking():
		_mine = ""
	var id := String(Settings.TUTORIAL[step][0])
	var at := spot(id)
	if id == "drive" and p.seat_vehicle == null:
		var car := _nearest_car(p)
		if car != Vector2.INF:
			at = car
	if at == Vector2.INF or step == _quiet_step or String(SHORT.get(id, "")) == "":
		if ours:
			hud.stop()
			_mine = ""
		return
	if _rest != Vector2.INF:
		if _rest.distance_to(at) < 4.0 and hud.pos.distance_to(_rest) < 30.0:
			return
		_rest = Vector2.INF
	var tid := "tut_" + id
	if hud.dest_id != tid or hud.dest.distance_to(at) > 6.0:
		var title := String(SHORT[id])
		if id == "drive" and p.seat_vehicle == null:
			title = "Hop in a car"
		hud.track(tid, title, at)
	_mine = tid


func _nearest_car(p: Player) -> Vector2:
	var w := get_tree().get_first_node_in_group("world")
	if w == null or not ("vehicles_root" in w) or w.vehicles_root == null:
		return Vector2.INF
	var best := Vector2.INF
	var bd := 400.0
	for v: Node in w.vehicles_root.get_children():
		if v is Vehicle and String(v.vtype) != "sled":
			var d := p.global_position.distance_to(v.global_position)
			if d < bd:
				bd = d
				best = Vector2(v.global_position.x, v.global_position.z)
	return best
