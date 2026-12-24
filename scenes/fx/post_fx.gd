class_name PostFX
extends MeshInstance3D
## Watercolor post-process quad. Add post_fx.tscn as a child of the ACTIVE Camera3D.
##
## The quad's vertex shader writes clip-space directly, so its transform is irrelevant;
## extra_cull_margin keeps it from being frustum-culled. It sits on visual layer 20 only:
## any OTHER camera / ReflectionProbe / SubViewport camera in the same World3D must exclude
## layer 20 from its cull_mask, or it will also get the effect (or a garbage quad).
##
## Presets: 0 = Low (hidden, zero cost), 1 = Medium (the full painted look),
##          2 = High (the same, a touch stronger, + small Kuwahara brush dabs).
## The painted look = brush-pen ink lines, hand-shaken edges, layered washes with wet edges, brush streaks,
## paper tooth, soft far distance, wet-in-wet bleed, indigo darks, pooled pigment in the corners,
## an unpainted ragged paper edge (Settings.fx_paper_edge) and ink speed lines while driving fast (set_speed).
##
## ---------------------------------------------------------------------------------
## RECOMMENDED ENVIRONMENT (replicate in code; values used for the lab screenshots)
## ---------------------------------------------------------------------------------
##   var env := Environment.new()
##   env.background_mode = Environment.BG_SKY
##   var sky := Sky.new()
##   var sky_mat := ShaderMaterial.new()
##   sky_mat.shader = preload("res://shaders/sky/winter_sky.gdshader")
##   sky.sky_material = sky_mat
##   sky.radiance_size = Sky.RADIANCE_SIZE_128
##   env.sky = sky
##   env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
##   env.ambient_light_sky_contribution = 1.0
##   env.ambient_light_energy = 1.0          # night: 1.6 (sky is dark)
##   env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
##   env.tonemap_mode = Environment.TONE_MAPPER_FILMIC   # AgX also works, a bit greyer
##   env.tonemap_exposure = 1.0             # night: 1.25
##   env.glow_enabled = true
##   env.glow_intensity = 0.3
##   env.glow_strength = 0.9
##   env.glow_bloom = 0.0
##   env.glow_hdr_threshold = 1.1
##   env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
##   env.fog_enabled = true                 # distance fog, pale blue
##   env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
##   env.fog_light_color = Color(0.80, 0.86, 0.94)   # night: Color(0.10, 0.11, 0.22)
##   env.fog_density = 0.006
##   env.fog_aerial_perspective = 0.35
##   env.fog_sky_affect = 0.0
##   env.ssao_enabled = false               # expensive; leave off
##   env.ssr_enabled = false
##   env.sdfgi_enabled = false
##   env.volumetric_fog_enabled = false
##
##   Sun (DirectionalLight3D): low angle (~20 deg), light_color Color(1.0, 0.9, 0.78),
##   light_energy 1.35, shadow_enabled = true, shadow_blur = 1.5,
##   directional_shadow_max_distance = 120.
##   Sky uniforms: day_amount 1 / sunset_amount 0.1 (day); 0.45 / 0.9 (dusk); 0 / 0 (night).
##   String lights: OmniLight3D Color(1.0, 0.72, 0.42), energy 1.2, range 4.5, shadows off;
##   bulbs = toon material with emission_color warm + emission_strength 6.
##   Project setting: rendering/anti_aliasing/quality/msaa_3d = 2, screen_space_aa = 2 (SMAA)
##   (SMAA runs after this pass and smooths the 1 px ink lines).
## ---------------------------------------------------------------------------------

const LEVEL_LOW: int = 0
const LEVEL_MEDIUM: int = 1
const LEVEL_HIGH: int = 2

## Preset applied in _ready().
@export_range(0, 2) var initial_preset: int = LEVEL_MEDIUM

var _level: int = LEVEL_MEDIUM
var _strength: float = 1.0
var _speed_lines: float = 0.0


## How strong the speed lines are right now, 0..1 (for the drive test log).
func speed_lines() -> float:
	return _speed_lines
var _mat: ShaderMaterial


func _ready() -> void:
	_mat = material_override as ShaderMaterial
	apply_preset(initial_preset)


## 0 = Low (off/hidden), 1 = Medium, 2 = High.
func apply_preset(level: int) -> void:
	if _mat == null:
		_mat = material_override as ShaderMaterial
	_level = clampi(level, LEVEL_LOW, LEVEL_HIGH)
	match _level:
		LEVEL_LOW:
			_set_params(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
		LEVEL_MEDIUM:
			# the full painted look, without the costly brush-dab filter
			_set_params(0.92, 1.0, 1.0, 1.0, 0.85, 1.0, 0.0)
		LEVEL_HIGH:
			# everything
			_set_params(0.95, 1.0, 1.0, 1.0, 1.0, 1.0, 0.65)
	_update_visibility()


## Global multiplier for every effect (0 = passthrough/hidden, 1 = full).
func set_strength(s: float) -> void:
	_strength = clampf(s, 0.0, 1.0)
	if _mat != null:
		_mat.set_shader_parameter("effect_strength", _strength)
	_update_visibility()


func get_level() -> int:
	return _level


## Cartoon speed lines while driving fast (speed in metres per second): none below 22 (about 80 km/h), full from 38.
func set_speed(mps: float) -> void:
	var a := clampf((mps - 22.0) / 16.0, 0.0, 1.0)
	if is_equal_approx(a, _speed_lines):
		return
	_speed_lines = a
	if _mat != null:
		_mat.set_shader_parameter("speed_lines", a)


## Direct access for tuning, e.g. set_param("outline_fade_end", 120.0).
## Note: apply_preset() overwrites the *_strength uniforms.
func set_param(param: StringName, value: Variant) -> void:
	if _mat != null:
		_mat.set_shader_parameter(param, value)


func _set_params(outline: float, paper: float, wash: float, grade: float, wobble: float, pooling: float, kuwahara: float) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("effect_strength", _strength)
	_mat.set_shader_parameter("speed_lines", _speed_lines)
	_mat.set_shader_parameter("outline_strength", minf(outline * 1.15, 1.0))
	# bolder cartoon ink that carries further, drawn with a brush pen (swells and thins)
	_mat.set_shader_parameter("outline_width", 2.0)
	_mat.set_shader_parameter("line_weight_var", 0.55)
	_mat.set_shader_parameter("ink_tint", Vector3(0.32, 0.30, 0.44))
	_mat.set_shader_parameter("outline_fade_start", 35.0)
	_mat.set_shader_parameter("outline_fade_end", 120.0)
	_mat.set_shader_parameter("paper_strength", paper)
	# a gentle paper tooth: visible on a still picture, never strong enough to read as noise
	_mat.set_shader_parameter("paper_contrast", 0.13)
	# the wash stays in the distance; sky and near ground (< ~5 m) keep only a hint so they read clean
	_mat.set_shader_parameter("wash_amount", 0.26)
	_mat.set_shader_parameter("wash_near_keep", 0.15)
	# the sky is a wash too; a third of the wash is long brush streaks
	_mat.set_shader_parameter("wash_sky", 0.55)
	_mat.set_shader_parameter("brush_amount", 0.35)
	_mat.set_shader_parameter("bleed_amount", 0.38)
	_mat.set_shader_parameter("pooling_radius_px", 2.2)
	# hand-shaken edges (pixels at 900p)
	_mat.set_shader_parameter("wobble_px", 1.8)
	_mat.set_shader_parameter("wobble_fine", 0.3)
	# far things are painted wet; a wide soft copy of the picture bleeds darks into lights
	var on: float = 1.0 if _level > LEVEL_LOW else 0.0
	var more: float = 1.0 if _level >= LEVEL_HIGH else 0.0
	_mat.set_shader_parameter("soft_far_strength", (0.55 + 0.1 * more) * on)
	_mat.set_shader_parameter("soft_far_lod", 1.4)
	_mat.set_shader_parameter("diffuse_dark", 0.14 * on)
	_mat.set_shader_parameter("diffuse_light", 0.10 * on)
	# tones settle into layers of wash with a darker wet edge
	_mat.set_shader_parameter("glaze_strength", (0.6 + 0.1 * more) * on)
	_mat.set_shader_parameter("glaze_bands", 9.0)
	_mat.set_shader_parameter("glaze_edge", 0.16)
	# the wash stops short of the sheet edge (Settings -> "Paper edge")
	_mat.set_shader_parameter("paper_edge", on if Settings.fx_paper_edge else 0.0)
	_mat.set_shader_parameter("paper_edge_width", 0.024)
	# colour: a little richer, warm paper lights, blue-violet shadows, indigo instead of black,
	# pigment pooled in the corners
	_mat.set_shader_parameter("saturation", 0.18)
	_mat.set_shader_parameter("highlight_tint", Vector3(1.045, 1.0, 0.92))
	_mat.set_shader_parameter("shadow_tint", Vector3(0.92, 0.955, 1.09))
	_mat.set_shader_parameter("ink_floor", Vector3(0.006, 0.007, 0.018))
	_mat.set_shader_parameter("vignette", 0.30)
	_mat.set_shader_parameter("vignette_tint", Vector3(0.30, 0.30, 0.48))
	_mat.set_shader_parameter("wash_strength", wash)
	_mat.set_shader_parameter("grade_strength", grade)
	_mat.set_shader_parameter("wobble_strength", wobble)
	_mat.set_shader_parameter("pooling_strength", pooling)
	_mat.set_shader_parameter("kuwahara_strength", kuwahara)


func _update_visibility() -> void:
	# Hidden quad = no screen copy, no normal-roughness buffer, zero cost.
	visible = _level > LEVEL_LOW and _strength > 0.001
