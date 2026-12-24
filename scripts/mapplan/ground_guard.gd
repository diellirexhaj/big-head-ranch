extends Node
## On the new map the ground is solid only where the ground builder has made its exact tiles (round players and the
## vehicles they drive, built on worker threads; a teleport or a spawn asks for the tile under it first). Between a
## teleport and that tile this guard holds the local player, and any vehicle this PC drives, on the plan's surface:
## no falling through, no fall speed (so no fall damage or ragdoll), until something solid is under them.
## Teleports in real play: joining at the spawn, waking in a bed, leaving a room, respawning, R to reset a car, admin
## moves, story moves. Added by plan_world.gd when the new map is on (not in the yard: its ground is one mesh).
## Cost: one short ray per guarded body per physics frame.

const PROBE_UP := 1.0
const PROBE_DOWN := 2.5
const PLAYER_LIFT := 0.05     # feet this far over the surface while held
const VEHICLE_LIFT := 0.9     # a vehicle's middle this far over the surface while held

static var held_frames := 0   # tests and logs: physics frames a body was held so far
static var held_bodies := 0


func _physics_process(_delta: float) -> void:
	var space := get_viewport().world_3d.direct_space_state if get_viewport() != null else null
	if space == null:
		return
	for p: Node in get_tree().get_nodes_in_group("players"):
		var body := p as CharacterBody3D
		if body == null or not body.is_multiplayer_authority() or not body.is_inside_tree():
			continue
		if body.get("seat_vehicle") != null:
			continue   # the vehicle carries it
		_hold(space, body, PLAYER_LIFT)
	for v: Node in get_tree().get_nodes_in_group("vehicles"):
		var rb := v as RigidBody3D
		if rb == null or not rb.is_inside_tree() or not rb.is_multiplayer_authority():
			continue
		if rb.freeze or rb.sleeping:
			continue   # parked and asleep: not moving, nothing to hold
		_hold(space, rb, VEHICLE_LIFT)


func _hold(space: PhysicsDirectSpaceState3D, body: Node3D, lift: float) -> void:
	var pos := body.global_position
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, PROBE_UP, 0), pos - Vector3(0, PROBE_DOWN, 0))
	q.exclude = [(body as CollisionObject3D).get_rid()]
	q.collide_with_areas = false
	if not space.intersect_ray(q).is_empty():
		return   # solid ground (or a floor, a deck) under it: nothing to do
	var s := MapPlan.surface_height(pos.x, pos.z)
	if pos.y > s + lift + 0.6:
		return   # in the air above the surface (a jump, a bridge, a roof): the ground is not what is missing
	held_frames += 1
	if body is CharacterBody3D:
		var cb := body as CharacterBody3D
		cb.global_position = Vector3(pos.x, s + lift, pos.z)
		if cb.velocity.y < 0.0:
			cb.velocity.y = 0.0
		if cb.get("_fall_speed") != null:
			cb.set("_fall_speed", 0.0)
	elif body is RigidBody3D:
		var rb := body as RigidBody3D
		rb.global_position = Vector3(pos.x, maxf(pos.y, s + lift), pos.z)
		if rb.linear_velocity.y < 0.0:
			rb.linear_velocity = Vector3(rb.linear_velocity.x, 0.0, rb.linear_velocity.z)
