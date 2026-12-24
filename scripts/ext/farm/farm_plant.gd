class_name FarmPlant
extends FarmSession
## Farm seat: planting a prepared plot by hand, kneeling at its edge. (Being built: see docs/detail_check/farm.md.)

var plot: Node3D = null
var edge := Vector3.FORWARD      # from the middle of the plot towards the kneeling player (plot space, flat)


## Which of the four edges of a plot a position is nearest to (a flat unit vector in the plot's own space).
static func edge_of(plot_node: Node3D, pos: Vector3) -> Vector3:
	var l := plot_node.to_local(pos)
	if absf(l.x) > absf(l.z):
		return Vector3(signf(l.x) if l.x != 0.0 else 1.0, 0, 0)
	return Vector3(0, 0, signf(l.z) if l.z != 0.0 else 1.0)


## A kneeling mat at the edge of the plot: what friends see beside a planting player.
static func build_props(parent: Node3D, plot_node: Node3D, at_edge: Vector3) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	var yaw := atan2(at_edge.x, at_edge.z)
	n.global_transform = Transform3D(Basis(Vector3.UP, plot_node.global_rotation.y + yaw), plot_node.global_position)
	var mat := BoxMesh.new()
	mat.size = Vector3(0.5, 0.035, 0.34)
	mesh(n, mat, Toon.mat(Color("#7a8f5a"), 0.0), Vector3(0, 0.03, 1.32))
	return n


func begin() -> void:
	kind = "plant"
	edge = edge_of(plot, player.global_position)
	var yaw := atan2(edge.x, edge.z)
	global_transform = Transform3D(Basis(Vector3.UP, plot.global_rotation.y + yaw), plot.global_position)
	super.begin()


func seat_pos() -> Vector3:
	return global_transform * Vector3(0, 0.25, 1.32)


func seat_yaw() -> float:
	var d := -global_transform.basis.z
	return atan2(-d.x, -d.z)


func cam_goal() -> Transform3D:
	var from := global_transform * Vector3(0, 0.78, 1.25)
	var to := global_transform * Vector3(0, 0.0, 0.1)
	return Transform3D(Basis.IDENTITY, from).looking_at(to, Vector3.UP)
