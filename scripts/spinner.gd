extends Node3D
## Spins around its local Z axis (windmill blades, signs).

var speed := 0.6


func _process(delta: float) -> void:
	rotate_object_local(Vector3.FORWARD, speed * delta)
