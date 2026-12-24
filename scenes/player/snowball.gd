extends RigidBody3D
## Cosmetic-everywhere snowball. Each peer checks hits only against its own local player.

var thrower: int = 0
var charged: bool = false
var _life := 4.0


func _init() -> void:
	mass = 0.3
	gravity_scale = 1.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	collision_layer = 32  # layer 6
	collision_mask = 1 | 2 | 4 | 64 | 128
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.11
	cs.shape = sp
	add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = Toon.mat(Color(0.97, 0.98, 1.0), 0.0)
	add_child(mi)
	body_entered.connect(_on_hit)


func _ready() -> void:
	if charged:
		scale = Vector3.ONE * 1.4


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()


func _on_hit(other: Node) -> void:
	if other is Player:
		var p: Player = other
		if p.peer_id == thrower:
			return
		p.hit_by_snowball(linear_velocity, charged, thrower)
	_poof()


func _poof() -> void:
	var w := get_tree().get_first_node_in_group("world")
	if w and w.has_method("spawn_puff"):
		w.spawn_puff(global_position, Color(1, 1, 1), 0.6 if charged else 0.35)
		w.play_sfx("splat", global_position)
	queue_free()
