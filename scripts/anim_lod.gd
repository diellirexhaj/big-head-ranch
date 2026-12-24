class_name AnimLod
extends Node
## Animation LOD for the skinned people/animals that nobody animates every frame (NPCs, Santa, shop
## clerks, mannequins...): their AnimationPlayer just loops an idle clip at full rate forever, even
## miles away or behind walls. Here: near + in front of the camera = every frame, further away (or
## near but behind the camera) = 10 times a second, out of range / far behind the camera / hidden =
## frozen in its idle pose (no animation, no skeleton update). Characters driven by a script every frame (players, townsfolk, wildlife, farm animals)
## are left alone: HumanBody / their own scripts already do LOD for those.
## Created by Wildlife next to itself in the World.

const NEAR := 28.0
const MID := 90.0
const MID_RATE := 0.1
static var enabled := true   # --shot perfprof switches this off to measure the difference

var _list: Array = []        # entries: {hb, tier, t, acc}
var _was_enabled := true


func _ready() -> void:
	name = "AnimLod"
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree():
		return
	_scan()
	get_tree().node_added.connect(_on_node_added)
	await get_tree().create_timer(6.0).timeout
	if is_inside_tree():
		_scan()   # shops and NPCs built a little later


func _scan() -> void:
	var world := get_parent()
	if world == null:
		return
	for hb in world.find_children("*", "HumanBody", true, false):
		_add(hb)


func _on_node_added(n: Node) -> void:
	if n is HumanBody:
		_add.call_deferred(n)   # build() runs right after add_child


func _add(hb: Node) -> void:
	if not is_instance_valid(hb) or not hb.is_inside_tree() or hb.has_meta("anim_lod") or _driven(hb):
		return
	if not get_parent().is_ancestor_of(hb):
		return
	hb.set_meta("anim_lod", true)
	_list.append({"hb": hb, "tier": -1, "t": randf() * 0.4, "acc": 0.0, "lt": (hb as HumanBody)._lod_t})


## Somebody calls animate() on this body every frame (HumanBody does its own LOD then).
func _driven(hb: Node) -> bool:
	var p := hb.get_parent()
	while p != null and p != get_parent():
		if p is Player or p is Townsfolk or p is Animal or p is Wildlife.Critter:
			return true
		p = p.get_parent()
	return false


func _set_tier(e: Dictionary, hb: HumanBody, tier: int) -> void:
	var a := hb.anim
	if a == null or not is_instance_valid(a):
		return
	if int(e.tier) == -1 and tier > 0:
		# never animated yet: put it into its idle pose first (nobody is ever frozen in the bind
		# pose), at a random point of the loop so a crowd does not breathe in step
		a.advance(randf() * 2.0)
	e.tier = tier
	hb.set_stepped(tier != 0)
	var pm := Node.PROCESS_MODE_DISABLED if tier == 2 else Node.PROCESS_MODE_INHERIT
	if hb.process_mode != pm:
		hb.process_mode = pm


## Give a body back to whoever started calling animate() on it (cutscene, screenshot tour, a new
## script): HumanBody does its own LOD then, and two LODs on one AnimationPlayer would fight.
func _release(e: Dictionary, hb: HumanBody) -> void:
	e.tier = 3
	if hb.process_mode != Node.PROCESS_MODE_INHERIT:
		hb.process_mode = Node.PROCESS_MODE_INHERIT
	if hb.anim != null and is_instance_valid(hb.anim):
		hb.set_stepped(hb._lod != 0)


func _process(delta: float) -> void:
	if not enabled:
		if _was_enabled:
			_was_enabled = false
			_stepping.clear()
			for e in _list:
				if is_instance_valid(e.hb) and int(e.tier) != 3:
					_set_tier(e, e.hb, 0)
		return
	if not _was_enabled:
		_was_enabled = true
		for e in _list:
			if int(e.tier) != 3:
				e.tier = -2
		_check_t = 0.0
	# everybody is looked at together four times a second; in between only the stepped ones do anything
	# (before, every body counted down its own timer every picture)
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.25
		_check_all()
	for e in _stepping:
		var hb: HumanBody = e.hb as HumanBody if is_instance_valid(e.hb) else null
		if hb == null or hb.anim == null or int(e.tier) != 1:
			continue
		e.acc = float(e.acc) + delta
		if float(e.acc) >= MID_RATE:
			hb.step(float(e.acc))
			e.acc = 0.0


var _check_t := 0.0
var _stepping: Array = []   # the entries in tier 1 (advanced 10 times a second)


func _check_all() -> void:
	var cam := get_viewport().get_camera_3d()
	var mid := MID * Settings.view_scale()
	_stepping.clear()
	var i := 0
	while i < _list.size():
		var e: Dictionary = _list[i]
		var hb: HumanBody = e.hb as HumanBody if is_instance_valid(e.hb) else null
		if hb == null or not hb.is_inside_tree():
			_list.remove_at(i)
			continue
		i += 1
		# HumanBody._lod_t only moves while somebody calls animate() on the body
		var lt := hb._lod_t
		var driven := lt != float(e.lt)
		e.lt = lt
		if driven:
			if int(e.tier) != 3:
				_release(e, hb)
			continue
		var tier := 2
		if cam != null and hb.is_visible_in_tree():
			var pos := hb.global_position
			var d := cam.global_position.distance_to(pos)
			if d < NEAR:
				# close by: never frozen, so a quick look over the shoulder finds everybody alive
				tier = 1 if (cam.is_position_behind(pos) and d > 3.0) else 0
			elif d < mid and not cam.is_position_behind(pos):
				tier = 1
		if tier != int(e.tier):
			_set_tier(e, hb, tier)
		if tier == 1:
			_stepping.append(e)
