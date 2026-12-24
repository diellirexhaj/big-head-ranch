class_name CitySeat
extends Node3D
## New Evergreen (city seat): one place to sit down (a bench half or a cafe chair).
## Walk up, press E and you sit; press E again, jump or walk and you stand up.
## Runs only for the player on this computer; friends see the sit pose through the normal player state,
## so there is no new network message. While seated the player is held on the seat and does not collide.

const GROUP := "city_seat"

var interact_radius := 1.5
var face_yaw := 0.0
var _sitter: CharacterBody3D = null
var _saved_mask := 0
var _grace := 0.0


static func add(city: Node3D, pos: Vector3, yaw: float) -> void:
	var s := CitySeat.new()
	s.position = pos
	s.face_yaw = yaw
	s.add_to_group("interactable")
	s.add_to_group(GROUP)
	city.add_child(s)


static func nearest(tree: SceneTree, p: Vector3) -> CitySeat:
	var best: CitySeat = null
	var best_d := 1e9
	for n in tree.get_nodes_in_group(GROUP):
		var s := n as CitySeat
		if s == null:
			continue
		var d := s.global_position.distance_to(p)
		if d < best_d:
			best_d = d
			best = s
	return best


func _ready() -> void:
	process_physics_priority = 20
	set_physics_process(false)


func get_prompt(player: Node) -> String:
	if _sitter != null or player.get("state") != "walk" or _taken(player):
		return ""
	return "E: Sit down"


func interact(player: Node) -> void:
	var p := player as CharacterBody3D
	if p == null:
		return
	if _sitter == p:
		_release(true)
		return
	if _sitter != null or p.get("state") != "walk" or _taken(p):
		return
	_sitter = p
	_saved_mask = p.collision_mask
	p.collision_mask = 0
	p.velocity = Vector3.ZERO
	p.global_position = global_position
	p.set("state", "sit")
	# the player faces -z, the seat faces +z
	p.set("_facing", face_yaw + PI)
	p.set("_yaw", face_yaw + PI)
	_grace = 0.4
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _sitter == null or not is_instance_valid(_sitter) or _sitter.get("state") != "sit" or _sitter.get("seat_vehicle") != null:
		_release(false)
		return
	_grace -= delta
	if _grace <= 0.0 and not bool(_sitter.call("ui_blocked")):
		var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.2
		if move or Input.is_action_just_pressed("jump"):
			_release(true)
			return
	_sitter.velocity = Vector3.ZERO
	_sitter.global_position = global_position


func _exit_tree() -> void:
	_release(true)


## Somebody else already sits here (seen through their synced pose and position).
func _taken(me: Node) -> bool:
	for o in get_tree().get_nodes_in_group("players"):
		var o3 := o as Node3D
		if o3 == null or o == me or o3.get("state") != "sit":
			continue
		if o3.global_position.distance_to(global_position) < 0.45:
			return true
	return false


func _release(stand: bool) -> void:
	if _sitter != null and is_instance_valid(_sitter):
		_sitter.collision_mask = _saved_mask
		if stand and _sitter.get("state") == "sit":
			_sitter.set("state", "walk")
	_sitter = null
	set_physics_process(false)


## Test only: sit the player down on a seat, check the hold, stand up again.
static func selftest(player: Node3D) -> Array[String]:
	var fails: Array[String] = []
	var p := player as CharacterBody3D
	if p == null:
		return fails
	var tree := p.get_tree()
	var n := tree.get_nodes_in_group(GROUP).size()
	if n < 30:
		fails.append("too few seats: %d" % n)
		return fails
	var s := nearest(tree, Vector3(281.5, 0.6, 339.75))
	var mask := p.collision_mask
	p.set("state", "walk")
	p.global_position = s.global_position + Vector3(0.7, 0.2, 0.0)
	if s.get_prompt(p) == "":
		fails.append("seat shows no prompt")
	s.interact(p)
	for i in 20:
		await tree.physics_frame
	if p.get("state") != "sit" or p.global_position.distance_to(s.global_position) > 0.05:
		fails.append("player is not held on the seat")
	if s.get_prompt(p) != "":
		fails.append("a taken seat still shows a prompt")
	s.interact(p)
	for i in 3:
		await tree.physics_frame
	if p.get("state") != "walk" or p.collision_mask != mask:
		fails.append("player did not stand up cleanly")
	return fails
