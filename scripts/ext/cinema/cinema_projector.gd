class_name CinemaProjector
extends Node3D
## The projector stand at the back of the hall. The host walks up, presses E and the projector panel opens
## (CinemaPanel). Friends see who runs it; only the host decides what plays.
## kind "counter": the same E-spot on the popcorn counter, opens the concessions menu for everybody.

var hall: CinemaHall
var kind := "projector"
var interact_radius := 1.9
var panel: CinemaPanel


func _ready() -> void:
	add_to_group("interactable")
	if kind != "projector":
		return
	# a brass pedestal with an old two-reel projector on top
	var body := Toon.mat(Color("#2e2b30"), 0.0)
	var brass := Toon.mat(Color("#d9a441"), 0.0, 0.2)
	_box(Vector3(0.7, 1.0, 0.7), Vector3(0, 0.5, 0), Toon.mat(Color("#5a3826"), 0.0))
	_box(Vector3(0.8, 0.08, 0.8), Vector3(0, 1.02, 0), brass)
	_box(Vector3(0.5, 0.42, 0.8), Vector3(0, 1.27, 0), body)
	_box(Vector3(0.22, 0.22, 0.3), Vector3(0, 1.3, -0.5), body)
	_box(Vector3(0.16, 0.16, 0.04), Vector3(0, 1.3, -0.66), Toon.mat(Color("#fff3d0"), 0.0, 1.8))
	for z: float in [-0.22, 0.3]:
		var reel := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.3
		cm.bottom_radius = 0.3
		cm.height = 0.06
		cm.radial_segments = 18
		reel.mesh = cm
		reel.rotation.z = PI * 0.5
		reel.position = Vector3(0, 1.78, z)
		reel.material_override = Toon.mat(Color("#8a8f99"), 0.0)
		add_child(reel)
	var l := Label3D.new()
	l.text = "PROJECTOR"
	l.font_size = 40
	l.pixel_size = 0.004
	l.outline_size = 0
	l.modulate = Color("#ffd86b")
	l.position = Vector3(0.36, 0.7, 0)
	l.rotation.y = PI * 0.5
	add_child(l)


func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


func get_prompt(_player: Node) -> String:
	if panel != null:
		return ""
	if kind == "counter":
		return "E: Concessions"
	return "E: Projector - choose a film" if multiplayer.is_server() else "The host runs the projector"


func interact(_player: Node) -> void:
	if panel != null or (kind == "projector" and not multiplayer.is_server()):
		return
	open()


func open() -> void:
	panel = CinemaPanel.new()
	panel.projector = self
	panel.mode = kind
	get_tree().root.add_child(panel)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if panel == null:
		return
	panel.queue_free()
	panel = null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	if panel != null:
		panel.queue_free()
		panel = null
