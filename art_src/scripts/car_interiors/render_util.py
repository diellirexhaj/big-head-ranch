"""Check pictures for the car interiors (Workbench renderer: fast, flat studio light, no setup)."""
import bpy, math, os
from mathutils import Vector, Matrix


def setup(res=(1100, 800)):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.render.resolution_x = res[0]
    sc.render.resolution_y = res[1]
    sc.render.film_transparent = False
    sh = sc.display.shading
    sh.light = 'FLAT'
    sh.color_type = 'TEXTURE'
    sh.show_backface_culling = False
    sh.show_shadows = False
    sh.show_cavity = True
    sh.cavity_type = 'BOTH'
    sh.show_object_outline = False
    sc.display.render_aa = '8'
    if sc.world is None:
        sc.world = bpy.data.worlds.new('W')
    sc.world.color = (0.75, 0.8, 0.86)
    sc.view_settings.view_transform = 'Standard'


def _cam():
    cam = bpy.data.objects.get('ShotCam')
    if cam is None:
        cam = bpy.data.objects.new('ShotCam', bpy.data.cameras.new('ShotCam'))
        bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def look(cam, pos, target, up=Vector((0, 0, 1))):
    pos = Vector(pos)
    f = (Vector(target) - pos).normalized()
    r = f.cross(up).normalized()
    u = r.cross(f)
    m = Matrix((r, u, -f)).transposed().to_4x4()
    m.translation = pos
    cam.matrix_world = m


def color_mode(mode):
    """'TEXTURE' (bodies with their palette), 'VERTEX' (interiors), 'MATERIAL'"""
    bpy.context.scene.display.shading.color_type = mode


def ortho(path, pos, target, scale, clip_start=0.01, clip_end=50.0, up=(0, 0, 1)):
    cam = _cam()
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = scale
    cam.data.clip_start = clip_start
    cam.data.clip_end = clip_end
    look(cam, pos, target, Vector(up))
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def persp(path, pos, target, fov_deg=60.0, clip_start=0.03, clip_end=80.0):
    cam = _cam()
    cam.data.type = 'PERSP'
    cam.data.sensor_fit = 'HORIZONTAL'
    cam.data.angle = math.radians(fov_deg)
    cam.data.clip_start = clip_start
    cam.data.clip_end = clip_end
    look(cam, pos, target)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
