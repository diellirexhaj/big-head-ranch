class_name HaulBarrow
extends HaulTrailer
## Haul seat: the wheelbarrow (docs/full/GAME_DESIGN.md 12.4). One stands by Grandpa's shed. E at its handles
## and you push it (E again lets go); it holds 2 slots of things or one heavy thing, loaded like a pickup bed.
## A vehicle row of type "wheelbarrow" like a trailer; pushed, it is drawn in front of its pusher on every PC
## from that player's own synced position, so it needs no messages of its own. Let go, it rests.

const HANDLE_Z := 0.85        # the handles' ends, body space (+Z = behind the barrow)
const HOLD := 0.55            # the pusher stands this far behind the handles

var pusher: Node3D = null


func setup(vname: String, type: String, col: Color, xform: Transform3D, _fuel_level: float) -> void:
	name = vname
	vtype = type
	def = HaulDefs.barrow_def()
	_ldef = HaulDefs.BARROW_ROW
	color = col
	fuel = 1.0
	mass = 40.0
	collision_layer = 4
	collision_mask = 0
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	_coupler = Vector3(0, 0, HANDLE_Z)
	_len = HANDLE_Z
	mscale = 1.0
	model = Toon.model(HaulDefs.model_path(type))
	if model == null:
		model = Node3D.new()
		Props.box(Vector3(0.62, 0.32, 0.9), Color("#5d7a8c"), Vector3(0, 0.5, 0.05), model, 0.0)
		Props.box(Vector3(0.06, 0.06, 0.9), Color("#7a5534"), Vector3(-0.22, 0.42, -0.5), model, 0.0)
		Props.box(Vector3(0.06, 0.06, 0.9), Color("#7a5534"), Vector3(0.22, 0.42, -0.5), model, 0.0)
		Props.box(Vector3(0.08, 0.36, 0.36), Color(0.14, 0.14, 0.16), Vector3(0, 0.2, 0.62), model, 0.0)
	model.rotation.y = PI
	add_child(model)
	Toon.apply(model, 0.0)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.7, 0.55, 1.0)
	cs.shape = bs
	cs.position = Vector3(0, 0.45, -0.1)
	add_child(cs)
	_half_w = 0.35
	_length = 1.76
	wheel_radius = 0.2
	cargo_root = Node3D.new()
	cargo_root.name = "Cargo"
	model.add_child(cargo_root)
	cargo_root.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO).affine_inverse()
	var pose := HaulExt.park_pose(vname, xform)
	global_transform = pose
	add_to_group("vehicles")
	add_to_group("interactable")
	add_to_group("haul_barrows")
	set_multiplayer_authority(1)
	interact_radius = 1.9
	set_physics_process(false)
	set_process(false)
	if not HaulExt.park.has(vname):
		_settle.call_deferred()


## Every PC: this player pushes it now (null = let go: it rests where it stands).
func push_by(p: Node3D) -> void:
	if p == pusher:
		return
	if pusher != null and is_instance_valid(pusher) and pusher is PhysicsBody3D:
		remove_collision_exception_with(pusher)
	pusher = p
	if pusher == null:
		set_process(false)
		_settle()
		return
	if pusher is PhysicsBody3D:
		add_collision_exception_with(pusher)
	set_process(true)


func _process(_delta: float) -> void:
	_follow()


func _net_frame() -> void:
	_follow()


func _follow() -> void:
	var f := Engine.get_process_frames()
	if f == _f_frame:
		return
	_f_frame = f
	if pusher == null or not is_instance_valid(pusher):
		return
	var pyaw := pusher.global_rotation.y
	var b := Basis(Vector3.UP, pyaw)
	var o := pusher.global_position + b * Vector3(0, 0, -(HANDLE_Z + HOLD))
	o.y = _ground_y(Vector2(o.x, o.z), pusher.global_position.y + 1.2)
	if o.y > pusher.global_position.y + 0.8 or o.y < pusher.global_position.y - 1.6:
		o.y = pusher.global_position.y - 0.1
	global_transform = Transform3D(b * Basis(Vector3.RIGHT, -0.06), o)


func _ground_y(at: Vector2, from_y: float) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, from_y, at.y), Vector3(at.x, from_y - 4.0, at.y), 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return MapBuilder.height(at.x, at.y)
	return float((hit.position as Vector3).y)


func _settle() -> void:
	if not is_inside_tree() or pusher != null:
		return
	var o := global_position
	global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), Vector3(o.x, _ground_y(Vector2(o.x, o.z), o.y + 1.5), o.z))


func hang_on(_car: Vehicle, _hint: float) -> void:
	pass


func handles_world() -> Vector3:
	return global_transform * Vector3(0, 0.5, HANDLE_Z)


func get_prompt(p: Node) -> String:
	return HaulExt.barrow_prompt(self, p as Player)


func interact(p: Node) -> void:
	HaulExt.barrow_use(self, p as Player)


func is_idle() -> bool:
	return pusher == null


func net_velocity() -> Vector3:
	return Vector3.ZERO


func _exit_tree() -> void:
	pass
