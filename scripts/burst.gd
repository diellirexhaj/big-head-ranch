class_name Burst
extends MultiMeshInstance3D
## Tiny dependency-free particle burst (fireworks, puffs): N spheres flung outward with gravity.

var vel: PackedVector3Array
var life := 1.6
var t := 0.0
var gravity := -4.0
var drag := 1.5
var size := 0.3

# Every puff used to build its own sphere mesh and material (a mug's steam, a footstep, a snow
# splat: several a second): all bursts now share one sphere, and one material per colour + glow.
static var _sphere: SphereMesh
static var _mats: Dictionary = {}


static func _material(color: Color, glow: float) -> StandardMaterial3D:
	var key := "%s|%s" % [color.to_html(), glow]
	var m: StandardMaterial3D = _mats.get(key)
	if m != null:
		return m
	if _mats.size() > 96:   # fireworks pick random colours: never let the cache grow without end
		_mats.clear()
	m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	_mats[key] = m
	return m


## The first puff of each kind (plain / glowing) made the engine write and compile that material's shader
## on the spot: 14 ms in the call plus 8 ms after it (the gold puff when you reach a task). One tiny puff of
## each kind out of sight while the world is built does that behind the loading page instead.
static func prewarm(parent: Node) -> void:
	for glow: float in [0.0, 2.0]:
		var b := spawn(parent, Vector3(0, -500, 0), Color.WHITE, 1, 0.0, 0.01, 0.05, 0.0, glow)
		b.visibility_range_end = 0.001


static func spawn(parent: Node, pos: Vector3, color: Color, count: int = 60, speed: float = 11.0, sz: float = 0.3, lifetime: float = 1.6, grav: float = -4.0, glow: float = 4.0) -> Burst:
	var b := Burst.new()
	b.life = lifetime
	b.gravity = grav
	b.size = sz
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 0.5
		_sphere.height = 1.0
		_sphere.radial_segments = 6
		_sphere.rings = 3
	mm.mesh = _sphere
	mm.instance_count = count
	b.multimesh = mm
	b.material_override = _material(color, glow)
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.vel = PackedVector3Array()
	for i in count:
		var d := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
		if d.length() < 0.01:
			d = Vector3.UP
		b.vel.append(d.normalized() * speed * randf_range(0.6, 1.0))
	b.top_level = true
	parent.add_child(b)
	b.global_position = pos
	b.custom_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	b._update()
	return b


func _process(delta: float) -> void:
	t += delta
	if t >= life:
		queue_free()
		return
	_update()


func _update() -> void:
	var k := 1.0 - t / life
	var s := size * (0.4 + 0.6 * k)
	var damp := exp(-drag * t)
	for i in multimesh.instance_count:
		var v := vel[i]
		var p := v * (1.0 - damp) / drag + Vector3(0, 0.5 * gravity * t * t, 0)
		multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), p))
