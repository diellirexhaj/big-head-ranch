class_name TireTracks
extends MultiMeshInstance3D
## Tire tracks for every vehicle: soft blue-grey grooves pressed into snow, white scratches on
## the frozen pond, black rubber on asphalt when tires skid or burn out. One MultiMesh for the
## whole world; the oldest marks are recycled once MAX is reached.

enum Kind { SNOW, ICE, RUBBER, DIRT }
const MAX := 6000
const COLORS := [Color(0.42, 0.5, 0.66, 0.85), Color(0.97, 0.99, 1.0, 0.65), Color(0.06, 0.06, 0.07, 0.7), Color(0.33, 0.24, 0.18, 0.7)]

static var inst: TireTracks
var _next := 0


func _ready() -> void:
	inst = self
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
varying vec4 col;
void vertex() { col = COLOR; }
void fragment() {
	float tread = 0.72 + 0.28 * step(0.5, fract(UV.y * 4.0));
	float edge = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float ends = smoothstep(0.0, 0.12, UV.y) * smoothstep(1.0, 0.88, UV.y);
	ALBEDO = col.rgb * (0.92 + 0.08 * tread);
	ALPHA = col.a * edge * mix(0.75, 1.0, ends) * tread;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	pm.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pm
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-600, -50, -600), Vector3(1200, 200, 1200))


func _exit_tree() -> void:
	if inst == self:
		inst = null


## One mark: `p` on the ground, `dir` = travel direction, `width` in metres.
func mark(p: Vector3, dir: Vector3, width: float, kind: int, length: float = 0.55) -> void:
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	var z := dir.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var xf := Transform3D(Basis(x * width, Vector3.UP, z * length), p + Vector3(0, 0.04, 0))
	multimesh.set_instance_transform(_next, xf)
	var c: Color = COLORS[clampi(kind, 0, COLORS.size() - 1)]
	c.a *= randf_range(0.85, 1.0)
	multimesh.set_instance_color(_next, c)
	_next = (_next + 1) % MAX
	if multimesh.visible_instance_count < MAX:
		multimesh.visible_instance_count = mini(multimesh.visible_instance_count + 1, MAX)


## What a tire leaves behind at this spot (when we don't know the collider's surface).
static func kind_at(p: Vector3) -> int:
	var q := Vector2(p.x, p.z)
	if MapPlan.on():   # --- map seat --- the plan knows what lies where
		var s := MapPlan.surface_at(p.x, p.z)
		return Kind.ICE if s == "ice" else (Kind.RUBBER if s == "asphalt" or s == "gravel" else Kind.SNOW)
	if q.distance_to(MapBuilder.POND_C) < MapBuilder.POND_R - 1.0:
		return Kind.ICE
	if MapDense._road_dist(q) < 4.2:
		return Kind.RUBBER
	return Kind.SNOW
