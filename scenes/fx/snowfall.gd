class_name Snowfall
extends GPUParticles3D
## Gentle falling snow in a box (40 x 20 x 40 m by default) that follows the active camera.
##
## Particles live in world space (local_coords = false) so they never slide with the camera.
## The custom particle shader wraps every flake back into the box around the emitter each
## frame, so the box stays full even when driving fast (no "empty area ahead" problem) and
## flakes never respawn/pop. Flakes are lit (sun + string lights) soft round billboards.
##
## Presets: 0 = off, 1 = 1500 flakes, 2 = 4000 flakes.

const PRESET_AMOUNTS: Array[int] = [0, 1500, 4000]

## Follow get_viewport().get_camera_3d() every frame (ignored if `target` is set).
@export var follow_active_camera: bool = true
## Optional explicit node to follow instead of the active camera.
@export var target: Node3D
## Box centre is pushed this far ahead of the camera (horizontal look direction).
@export var forward_offset: float = 6.0
## Box centre height above the camera.
@export var height_offset: float = 2.0
@export_range(0, 2) var initial_preset: int = 2

var _level: int = -1


func _ready() -> void:
	top_level = true
	apply_preset(initial_preset)
	_follow()


func _process(_delta: float) -> void:
	_follow()


## 0 = off, 1 = medium (1500), 2 = high (4000).
func apply_preset(level: int) -> void:
	var lvl: int = clampi(level, 0, PRESET_AMOUNTS.size() - 1)
	_level = lvl
	var n: int = PRESET_AMOUNTS[lvl]
	if n <= 0:
		emitting = false
		visible = false
		set_process(false)
		return
	set_process(true)
	visible = true
	if amount != n:
		amount = n  # re-allocates + restarts the system
	emitting = true


func get_level() -> int:
	return _level


## Uniform access for weather changes, e.g. set_snow_param("fall_speed", 2.0).
## Process shader: box_extents, fall_speed, fall_speed_random, flutter, flutter_freq, wind,
## flake_size, flake_size_random. Draw shader: flake_color, opacity, near_fade, far_fade.
func set_snow_param(param: StringName, value: Variant) -> void:
	var pm: ShaderMaterial = process_material as ShaderMaterial
	if pm != null and pm.shader != null and _shader_has(pm.shader, param):
		pm.set_shader_parameter(param, value)
		return
	if draw_pass_1 != null:
		var dm: ShaderMaterial = draw_pass_1.surface_get_material(0) as ShaderMaterial
		if dm != null:
			dm.set_shader_parameter(param, value)


func _shader_has(shader: Shader, param: StringName) -> bool:
	for u: Dictionary in shader.get_shader_uniform_list():
		if StringName(u.get("name", "")) == param:
			return true
	return false


func _follow() -> void:
	var t: Node3D = target
	if t == null and follow_active_camera:
		var vp: Viewport = get_viewport()
		if vp != null:
			t = vp.get_camera_3d()
	if t == null:
		return
	var fwd: Vector3 = -t.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.0001:
		fwd = fwd.normalized() * forward_offset
	else:
		fwd = Vector3.ZERO
	global_position = t.global_position + fwd + Vector3(0.0, height_offset, 0.0)
