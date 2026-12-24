class_name NavWorld
extends Node3D
## The guidance you see in the world (local only, nothing is synced):
##  - a gold arrow floating just ahead of you (above the bonnet when you drive) that points along the next
##    stretch of the route and turns smoothly before a corner,
##  - soft gold chevrons lying on the road right after the next turns,
##  - at the goal a tall gentle beam of light, a gold ring on the ground and the distance ("240 m"),
##    fading away as you arrive, with a small chime and a puff of gold sparks.
## It reads everything from the NavHud (route, goal): there is ONE source of guidance.

const GOLD := Color("#e0a030")
const INK := Color("#3b2a20")
const CHEVRONS := 12
const BEAM_H := 46.0

var hud: NavHud
var pulse := 0.0   # --- story seat --- 1.0 = the arrow swells once and settles (set by the story's guide)

var _arrow: Node3D
var _arrow_show := 0.0
var _arrow_dir := Vector2(0, -1)
var _arrow_pos := Vector3.ZERO
var _arrow_size := 0.6
var _arrow_ready := false
var _chev: MultiMeshInstance3D
var _chev_n := 0
var _chev_sig := Vector2.INF
var _goal: Node3D
var _beam_mat: ShaderMaterial
var _ring: MeshInstance3D
var _dist: Label3D
var _goal_show := 0.0
var _goal_at := Vector2.INF
var _t := 0.0
var _t_slow := 0.0


func _ready() -> void:
	name = "NavWorld"
	_build_arrow()
	_build_chevrons()
	_build_goal()
	if hud:
		hud.arrived.connect(_on_arrived)


# ---------------------------------------------------------------------------------- meshes
## A folded paper dart: flat underneath, a ridge along the middle, nose towards -Z, 1.75 long.
static func dart_mesh() -> ArrayMesh:
	var n := Vector3(0, 0, -1.0)
	var l := Vector3(-0.62, 0, 0.75)
	var r := Vector3(0.62, 0, 0.75)
	var k := Vector3(0, 0, 0.38)
	var t := Vector3(0, 0.34, 0.30)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri: Array in [[n, t, l], [n, r, t], [l, t, k], [k, t, r], [n, k, r], [n, l, k]]:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var nrm := (c - a).cross(b - a).normalized()
		for v: Vector3 in [a, b, c]:
			st.set_normal(nrm)
			st.add_vertex(v)
	return st.commit()


## A ">" standing upright like the chevron boards on a sharp bend: point towards -Z, 1.7 m tall.
static func chevron_mesh() -> ArrayMesh:
	var p := [Vector2(0, -0.85), Vector2(1.0, 0.35), Vector2(1.0, 0.95), Vector2(0, -0.25), Vector2(-1.0, 0.95), Vector2(-1.0, 0.35)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri: Array in [[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 5]]:
		for i: int in tri:
			var q: Vector2 = p[i]
			st.set_normal(Vector3.RIGHT)
			st.set_color(Color.WHITE)
			st.add_vertex(Vector3(0, q.x, q.y))
	return st.commit()


## --- ui1 seat --- the guide (lead's look fix): a slim, softly glowing gold chevron floating about 4 m ahead at
## chest height, partly see-through, gently bobbing; it fades near the goal and when the camera comes very close.
## Two bands of the same ">": a wide soft gold glow under a gold core (the spec's GOLD).
const GUIDE_SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color = vec4(0.851, 0.588, 0.169, 1.0);
uniform float strength = 1.0;
uniform float edge = 0.55;
uniform float peak = 0.8;
void fragment() {
	float x = abs(UV.y * 2.0 - 1.0);
	ALBEDO = col.rgb;
	ALPHA = strength * peak * (1.0 - smoothstep(edge, 1.0, x));
}
"""
var _guide_core: ShaderMaterial
var _guide_halo: ShaderMaterial


## A ">" band lying flat, nose towards -Z, `w` wide and `thick` thick; UV.y runs across the band.
static func guide_mesh(w: float, depth: float, thick: float) -> ArrayMesh:
	var nose := Vector3(0, 0, -depth * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for arm: Array in [[Vector3(-w * 0.5, 0, depth * 0.5), nose], [Vector3(w * 0.5, 0, depth * 0.5), nose]]:
		var a: Vector3 = arm[0]
		var d: Vector3 = ((arm[1] as Vector3) - a).normalized()
		var b: Vector3 = (arm[1] as Vector3) + d * thick * 0.45   # the two arms overlap a little at the nose
		var n := Vector3(-d.z, 0, d.x) * thick * 0.5
		var q := [[a - n, 0.0], [b - n, 0.0], [b + n, 1.0], [a - n, 0.0], [b + n, 1.0], [a + n, 1.0]]
		for v: Array in q:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.0, float(v[1])))
			st.add_vertex(v[0])
	return st.commit()


func _guide_mat(col: Color, edge: float, peak: float, prio: int) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = GUIDE_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("edge", edge)
	m.set_shader_parameter("peak", peak)
	m.render_priority = prio
	return m


func _build_arrow() -> void:
	_arrow = Node3D.new()
	_arrow.visible = false
	add_child(_arrow)
	_guide_halo = _guide_mat(Color("#e6ad48"), 0.0, 0.38, 0)
	_guide_core = _guide_mat(Color("#d9962b"), 0.45, 0.92, 1)
	for row: Array in [[guide_mesh(1.06, 0.56, 0.42), _guide_halo], [guide_mesh(0.94, 0.5, 0.13), _guide_core]]:
		var mi := MeshInstance3D.new()
		mi.mesh = row[0]
		mi.material_override = row[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arrow.add_child(mi)


func _build_chevrons() -> void:
	_chev = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = chevron_mesh()
	mm.instance_count = CHEVRONS
	mm.visible_instance_count = 0
	_chev.multimesh = mm
	# light, not a painted surface: plain see-through gold (the same way the mailbox beams are made)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = GOLD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	_chev.material_override = m
	_chev.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chev.custom_aabb = AABB(Vector3(-900, -60, -900), Vector3(1800, 240, 1800))
	add_child(_chev)


func _build_goal() -> void:
	_goal = Node3D.new()
	_goal.visible = false
	add_child(_goal)
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.6
	cm.height = BEAM_H
	cm.radial_segments = 20
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	var sh := Shader.new()
	sh.code = "shader_type spatial;\n" \
		+ "render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;\n" \
		+ "uniform vec4 col : source_color = vec4(0.94, 0.70, 0.24, 1.0);\n" \
		+ "uniform float strength = 0.4;\n" \
		+ "uniform float top = 46.0;\n" \
		+ "varying float h;\n" \
		+ "void vertex() { h = VERTEX.y + top * 0.5; }\n" \
		+ "void fragment() {\n" \
		+ "	float side = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.4);\n" \
		+ "	float up = 1.0 - smoothstep(0.0, top, h);\n" \
		+ "	ALBEDO = col.rgb;\n" \
		+ "	ALPHA = strength * side * up * up;\n" \
		+ "}\n"
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = sh
	_beam_mat.set_shader_parameter("top", BEAM_H)
	beam.material_override = _beam_mat
	beam.position.y = BEAM_H * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_goal.add_child(beam)
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.75
	tm.outer_radius = 2.05
	tm.rings = 40
	tm.ring_segments = 6
	_ring.mesh = tm
	_ring.scale = Vector3(1, 0.35, 1)
	_ring.position.y = 0.12
	_ring.material_override = Toon.mat(GOLD, 0.0, 0.9)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_goal.add_child(_ring)
	_dist = Label3D.new()
	_dist.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_dist.fixed_size = true
	_dist.no_depth_test = true
	_dist.pixel_size = 0.0011
	_dist.font_size = 40
	_dist.outline_size = 12
	_dist.modulate = Color("#fff3d6")
	_dist.outline_modulate = INK
	_dist.position.y = 4.4
	_dist.render_priority = 2
	var f := "res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf"
	if ResourceLoader.exists(f):
		_dist.font = load(f) as Font
	_goal.add_child(_dist)


# ---------------------------------------------------------------------------------- every frame
func _process(delta: float) -> void:
	if hud == null or not is_instance_valid(hud):
		return
	_t += delta
	var p := get_tree().get_first_node_in_group("local_player") as Player
	var on := p != null and Game.active and hud.tracking() and hud.route.size() >= 2
	if Settings.cl_shot != "" and not Settings.cl_shot.begins_with("ext_nav") and not Settings.cl_shot.begins_with("ext_story"):   # --- story seat --- its tour shows the arrow
		on = false
	var k := minf(1.0, delta * 7.0)
	# ---- the goal: beam, ring, distance
	var d_goal := hud.pos.distance_to(hud.dest) if on else 0.0
	_goal_show = lerpf(_goal_show, clampf((d_goal - NavHud.ARRIVE) / 9.0, 0.0, 1.0) if on else 0.0, k)
	if on and _goal_at.distance_to(hud.dest) > 0.3:
		_goal_at = hud.dest
		_goal.position = Vector3(_goal_at.x, MapBuilder.height(_goal_at.x, _goal_at.y), _goal_at.y)
	_goal.visible = _goal_show > 0.02
	if _goal.visible:
		_beam_mat.set_shader_parameter("strength", 0.6 * _goal_show)
		var pulse := (1.0 + 0.07 * sin(_t * 2.4)) * maxf(_goal_show, 0.05)
		_ring.scale = Vector3(pulse, 0.35, pulse)
		_dist.modulate.a = _goal_show
		_dist.outline_modulate.a = _goal_show
	# ---- slow things, four times a second: the distance text and the chevrons
	_t_slow -= delta
	if _t_slow <= 0.0:
		_t_slow = 0.25
		if on:
			_dist.text = NavHud.dist_text(NavGraph.length(NavGraph.ahead(hud.route, hud.pos)))
			_place_chevrons()
		elif _chev_n > 0:
			_chev_n = 0
			_chev.multimesh.visible_instance_count = 0
			_chev_sig = Vector2.INF
	for i in _chev_n:
		var wave := 0.5 + 0.5 * sin(_t * 3.6 - float(i % 3) * 1.0)
		_chev.multimesh.set_instance_color(i, Color(1, 1, 1, 0.42 + 0.38 * wave))
	# ---- the guide chevron (--- ui1 seat ---: slim, glowing, about 4 m ahead at chest height)
	var arrow_on := on and not hud.indoors and d_goal > NavHud.ARRIVE + 1.0 and p.state != "sleep"
	_arrow_show = lerpf(_arrow_show, 1.0 if arrow_on else 0.0, k)
	if _arrow_show <= 0.03:
		_arrow.visible = false
		_arrow_ready = false
		return
	if arrow_on:
		var driving := p.seat_vehicle is Node3D
		var body: Node3D = p.seat_vehicle if driving else p
		var here := Vector2(body.global_position.x, body.global_position.z)
		var speed := 0.0
		if driving and body is RigidBody3D:
			speed = (body as RigidBody3D).linear_velocity.length()
		var want := aim_point(hud.route, here, (16.0 + speed * 0.9) if driving else 14.0) - here
		if want.length() > 0.5:
			want = want.normalized()
			if not _arrow_ready:
				_arrow_dir = want
			else:
				var a := lerp_angle(_arrow_dir.angle(), want.angle(), minf(1.0, delta * (5.0 if driving else 7.0)))
				_arrow_dir = Vector2.from_angle(a)
		var ahead := 6.5 if driving else 4.0
		# it floats in front of you where the camera sees it: when the way goes sideways or back it stays in view
		# (at most 65 degrees off the view) and points the way to turn
		var place := _arrow_dir
		var cam0 := get_viewport().get_camera_3d()
		if cam0:
			var f3 := -cam0.global_transform.basis.z
			var f := Vector2(f3.x, f3.z)
			if f.length() > 0.1:
				f = f.normalized()
				place = f.rotated(clampf(f.angle_to(_arrow_dir), -deg_to_rad(65.0), deg_to_rad(65.0)))
		var at := here + place * ahead
		var floor_y := maxf(body.global_position.y, MapBuilder.height(at.x, at.y))
		var target := Vector3(at.x, floor_y + (1.7 if driving else 1.3), at.y)
		_arrow_pos = target if not _arrow_ready else _arrow_pos.lerp(target, minf(1.0, delta * 8.0))
		_arrow_size = 1.8 if driving else 1.25
		_arrow_ready = true
	# tipped a little towards the camera so the ">" reads from behind and above; it fades out within 15 m of
	# the goal and when the camera is very close to it
	var b := Basis(Vector3.UP, -_arrow_dir.angle() - PI * 0.5)
	var cam := get_viewport().get_camera_3d()
	var near_fade := 1.0
	if cam:
		var cr := cam.global_transform.basis.x
		cr.y = 0.0
		if cr.length() > 0.1:
			b = Basis(cr.normalized(), deg_to_rad(50.0)) * b
		near_fade = smoothstep(1.6, 3.6, cam.global_position.distance_to(_arrow_pos))
	var goal_fade := smoothstep(NavHud.ARRIVE + 1.0, 15.0, d_goal)
	var strength := _arrow_show * goal_fade * near_fade
	_arrow.visible = strength > 0.02
	if not _arrow.visible:
		return
	_guide_core.set_shader_parameter("strength", strength)
	_guide_halo.set_shader_parameter("strength", strength)
	var bob := Vector3(0, 0.06 * sin(_t * 2.2), 0)
	# --- story seat --- one gentle pulse when the story asks for it (a step that has not moved for a while)
	if pulse > 0.0:
		pulse = maxf(0.0, pulse - delta * 0.9)
	_arrow.global_transform = Transform3D(b.scaled(Vector3.ONE * _arrow_size * (1.0 + 0.45 * sin(pulse * PI))), _arrow_pos + bob)


## The point on the route `lead` metres ahead of where you are (the arrow looks at it).
static func aim_point(route: PackedVector2Array, here: Vector2, lead: float) -> Vector2:
	var ah := NavGraph.ahead(route, here)
	if ah.size() < 2:
		return route[route.size() - 1] if route.size() > 0 else here
	# the few steps from where you stand to the middle of the road do not count: on the pavement the arrow
	# points along the street, not across it
	if ah.size() >= 3 and route.size() >= 3 and ah[1] == route[1] and route[0].distance_to(route[1]) < 12.0:
		ah.remove_at(0)
	var left := lead
	for i in range(1, ah.size()):
		var seg := ah[i - 1].distance_to(ah[i])
		if seg >= left and seg > 0.001:
			return ah[i - 1].lerp(ah[i], left / seg)
		left -= seg
	return ah[ah.size() - 1]


## The corners of a route worth marking: rows [corner, direction after it]. A bend of the ring road is not one.
static func turns(route: PackedVector2Array, min_deg: float = 32.0) -> Array:
	var out: Array = []
	for i in range(1, route.size() - 1):
		var a := route[i] - route[i - 1]
		var b := route[i + 1] - route[i]
		# a few steps from the kerb onto the road are not a turn
		if a.length() < (12.0 if i == 1 else 2.0) or b.length() < 6.0:
			continue
		if absf(rad_to_deg(a.angle_to(b))) >= min_deg:
			out.append([route[i], b.normalized()])
	return out


func _place_chevrons() -> void:
	var tl := turns(NavGraph.ahead(hud.route, hud.pos))
	var sig := Vector2(float(tl.size()), 0.0)
	if tl.size() > 0:
		sig += tl[0][0] as Vector2
	if sig == _chev_sig:
		return
	_chev_sig = sig
	var n := 0
	for row: Array in tl:
		var c: Vector2 = row[0]
		var dir: Vector2 = row[1]
		if c.distance_to(hud.pos) > 260.0 or n + 3 > CHEVRONS:
			break
		for j in 3:
			var q := c + dir * (3.0 + 2.6 * float(j))
			var xf := Transform3D(Basis(Vector3.UP, -dir.angle() - PI * 0.5), Vector3(q.x, MapBuilder.height(q.x, q.y) + 1.7, q.y))
			_chev.multimesh.set_instance_transform(n, xf)
			_chev.multimesh.set_instance_color(n, Color(1, 1, 1, 0.5))
			n += 1
	_chev_n = n
	_chev.multimesh.visible_instance_count = n


func _on_arrived(_id: String, _title: String, at: Vector2) -> void:
	SoundDirector.ui("mission_tick")
	Burst.spawn(self, Vector3(at.x, MapBuilder.height(at.x, at.y) + 1.2, at.y), GOLD, 26, 4.5, 0.16, 0.9, -5.0, 2.0)
