"""InnerLands glass figure: turntable frames and region maps (Blender).

Renders one figure (woman or man) from Blender's CC0 Human Base Meshes as a
tinted glass body turning a full circle, plus, for each frame, a map of a body
region (a slice of the torso, arms excluded) seen from that angle. The app
draws animated smoke through the map, behind the semi-transparent glass, so
the smoke sits inside the body as it turns.

Run (Blender 5.x, the bundle from blender.org/download/demo-files):
  Blender -b --factory-startup --disable-autoexec --python tool/blender/render_glass_figure.py -- \
      <human_base_meshes_bundle.blend> <out_dir> <woman|man> [frames=48] [first=0] [last=frames-1] [what=glass,mask]

what: any of glass, mask (region maps), path (Quick Scan route maps,
path_###.png, on the CPU), mesh (body.json, the light body + camera for the
Transformation sphere; `mesh` alone exits after writing it).

Writes <out_dir>/glass_###.png (RGBA) and <out_dir>/heart_###.png (the region's
silhouette; tool/convert_figure_frames.py trims it to the body outline).
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index('--') + 1:]
BUNDLE, OUT, WHO = argv[0], argv[1], argv[2]
FRAMES = int(argv[3]) if len(argv) > 3 else 48
FIRST = int(argv[4]) if len(argv) > 4 else 0
LAST = int(argv[5]) if len(argv) > 5 else FRAMES - 1
WHAT = (argv[6] if len(argv) > 6 else 'glass,mask').split(',')
os.makedirs(OUT, exist_ok=True)

NAME = {'woman': 'GEO-body_female_realistic', 'man': 'GEO-body_male_realistic'}[WHO]
TINT = {'woman': (0.55, 0.85, 1.0), 'man': (0.70, 0.62, 1.0)}[WHO]

# Body regions: rounded volumes inside the body, as (centre height as a
# fraction of the figure's height, half-width m, half-depth m, half-height as
# a fraction of height). The map is the body's surface inside the volume,
# seen through the glass from each angle: a rounded, organic region.
REGIONS = {'heart': (0.715, 0.13, 0.12, 0.065)}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
with bpy.data.libraries.load(BUNDLE, link=False) as (src, dst):
    dst.objects = [NAME, NAME + '.eye.L', NAME + '.eye.R']
body = next(o for o in dst.objects if o.name == NAME)
eyes = [o for o in dst.objects if o is not body]
for o in dst.objects:
    scene.collection.objects.link(o)
bpy.context.view_layer.objects.active = body


def to_mannequin(o):
    """Bake the sculpt into a real mesh; smooth the chest points and groin
    (a display mannequin), keeping the face."""
    mr = next((m for m in o.modifiers if m.type == 'MULTIRES'), None)
    if mr:
        mr.levels = mr.render_levels = min(2, mr.total_levels)
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)
    join_eyes()
    remove_hidden_head_surfaces(o)
    me = o.data
    zs = [v.co.z for v in me.vertices]
    bottom, h = min(zs), max(zs) - min(zs)
    front = min(v.co.y for v in me.vertices)
    g = o.vertex_groups.new(name='smooth')

    def soft(d, r):
        return max(0.0, min(1.0, 2 - d / r))

    for v in me.vertices:
        x, y, z = v.co.x, v.co.y, (v.co.z - bottom) / h
        w = 0.0
        for sx in (-1, 1):
            d = ((x - sx * 0.095) ** 2 + ((z - 0.725) * h) ** 2) ** 0.5
            if y < front + 0.12:
                w = max(w, soft(d, 0.035))
        d = ((x * 1.4) ** 2 + ((z - 0.49) * h) ** 2) ** 0.5
        if y < front + 0.18:
            w = max(w, soft(d, 0.06))
        if w > 0:
            g.add([v.index], w, 'REPLACE')
    sm = o.modifiers.new('mannequin', 'SMOOTH')
    sm.factor, sm.iterations, sm.vertex_group = 1.0, 60, 'smooth'
    bpy.ops.object.modifier_apply(modifier=sm.name)
    gentle = o.modifiers.new('gentle', 'SMOOTH')
    gentle.factor, gentle.iterations = 0.5, 4
    bpy.ops.object.modifier_apply(modifier=gentle.name)
    # turn about the body's own vertical axis, standing on z = 0
    cx = sum(v.co.x for v in me.vertices) / len(me.vertices)
    cy = sum(v.co.y for v in me.vertices) / len(me.vertices)
    for v in me.vertices:
        v.co -= Vector((cx, cy, bottom))
    sub = o.modifiers.new('subd', 'SUBSURF')
    sub.levels = sub.render_levels = 1
    for p in me.polygons:
        p.use_smooth = True
    return h


# the eyeballs close the eye sockets (open holes read as glowing rings in
# see-through glass); bake their transforms, then join them to the body
def remove_hidden_head_surfaces(o):
    """Delete the head's inner surfaces (mouth interior, inner eyelids, the
    backs of the eyeballs): in see-through glass their stacked layers read
    as a bright muzzle and glowing eye rings. A vertex is inner if a ray
    out along its normal hits the mesh again."""
    import bmesh
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    zs = [v.co.z for v in bm.verts]
    bottom, h = min(zs), max(zs) - min(zs)
    inner = []
    for v in bm.verts:
        if (v.co.z - bottom) / h < 0.84 or v.normal.length == 0:
            continue
        hit = tree.ray_cast(v.co + v.normal * 1e-4, v.normal, 0.25)
        if hit[0] is not None:
            inner.append(v)
    print('removing', len(inner), 'inner head vertices')
    bmesh.ops.delete(bm, geom=inner, context='VERTS')
    bm.to_mesh(o.data)
    bm.free()


def join_eyes():
    for o in [body] + eyes:  # unparent, keeping where each one is
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    bpy.ops.object.select_all(action='DESELECT')
    for e in eyes:
        e.select_set(True)
        bpy.context.view_layer.objects.active = e
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()

HEIGHT = to_mannequin(body)
body.location = (0, 0, 0)   # the asset library places it elsewhere
body.rotation_euler = (0, 0, 0)
body.scale = (1, 1, 1)


def glass_material():
    m = bpy.data.materials.new('glass')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    bsdf = nt.nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = (*TINT, 1)
    bsdf.inputs['Transmission Weight'].default_value = 1.0
    # lightly frosted, low refraction: clear glass showed sharp lines wherever
    # the number of layers seen through changed (armpits, under the bust, top
    # of the legs: like clothing edges); this keeps the mist just as clear
    bsdf.inputs['Roughness'].default_value = 0.4
    bsdf.inputs['IOR'].default_value = 1.3
    lw = nt.nodes.new('ShaderNodeLayerWeight')
    lw.inputs['Blend'].default_value = 0.45
    pw = nt.nodes.new('ShaderNodeMath')
    pw.operation, pw.inputs[1].default_value = 'POWER', 3.5
    nt.links.new(lw.outputs['Facing'], pw.inputs[0])
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Color'].default_value = (*TINT, 1)
    em.inputs['Strength'].default_value = 3.0
    # a much softer glow on the head: the face's creases (eyes, mouth) caught
    # the edge glow and stared out; the body keeps its glowing outline
    coord = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    nt.links.new(coord.outputs['Object'], sep.inputs[0])
    head = nt.nodes.new('ShaderNodeMapRange')
    head.clamp = True
    head.inputs['From Min'].default_value = 0.78 * HEIGHT
    head.inputs['From Max'].default_value = 0.85 * HEIGHT
    head.inputs['To Min'].default_value = 1.0
    head.inputs['To Max'].default_value = 0.12
    nt.links.new(sep.outputs['Z'], head.inputs['Value'])
    glow = nt.nodes.new('ShaderNodeMath')
    glow.operation = 'MULTIPLY'
    nt.links.new(pw.outputs[0], glow.inputs[0])
    nt.links.new(head.outputs['Result'], glow.inputs[1])
    # ...and much less shine on the head: the face's curves (eyelids,
    # cheeks, lips) reflected the front light like a spoon
    shine = nt.nodes.new('ShaderNodeMath')
    shine.operation = 'MULTIPLY'
    shine.inputs[1].default_value = 0.5   # the body's normal specular level
    nt.links.new(head.outputs['Result'], shine.inputs[0])
    nt.links.new(shine.outputs[0], bsdf.inputs['Specular IOR Level'])
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(glow.outputs[0], mix.inputs['Fac'])
    nt.links.new(bsdf.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs['Surface'])
    return m


def region_object(name, cz, rx, ry, rz):
    """The region as a smooth ellipsoid inside the body, turning with it.
    Its silhouette is the map (the converter trims it to the body outline)."""
    me = body.data
    band = [v.co for v in me.vertices if abs(v.co.z - cz * HEIGHT) < rz * HEIGHT and abs(v.co.x) < rx]
    cy = (max(c.y for c in band) + min(c.y for c in band)) / 2 if band else 0.0
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=1.0)
    o = bpy.context.active_object
    o.name = 'region_' + name
    o.scale = (rx, ry, rz * HEIGHT)
    o.location = (0, cy, cz * HEIGHT)
    o.parent = body
    for p in o.data.polygons:
        p.use_smooth = True
    m = bpy.data.materials.new('region')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Color'].default_value = (1, 1, 1, 1)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    nt.links.new(em.outputs[0], out.inputs['Surface'])
    o.data.materials.append(m)
    o.hide_render = True
    return o


# lights: large and soft (gentle reflections), cyan and magenta rims
def light(loc, rot, energy, col, size):
    d = bpy.data.lights.new('l%d' % len(bpy.data.lights), 'AREA')
    d.energy, d.color, d.size = energy, col, size
    o = bpy.data.objects.new(d.name, d)
    o.location, o.rotation_euler = loc, rot
    scene.collection.objects.link(o)
    return o


lights = [
    light((0, -5, 4.5), (math.radians(50), 0, 0), 350, (1, 1, 1), 7),
    light((-4.5, 1.0, 1.4), (math.radians(90), 0, math.radians(-105)), 300, (0.36, 0.91, 0.97), 5),
    light((4.5, 1.0, 1.4), (math.radians(90), 0, math.radians(105)), 300, (1.0, 0.31, 0.85), 5),
]
world = bpy.data.worlds.new('space')
world.use_nodes = True
wn = world.node_tree
grad, coordw, mp = wn.nodes.new('ShaderNodeTexGradient'), wn.nodes.new('ShaderNodeTexCoord'), wn.nodes.new('ShaderNodeMapping')
mp.inputs['Rotation'].default_value = (0, math.radians(90), 0)
wn.links.new(coordw.outputs['Generated'], mp.inputs[0])
wn.links.new(mp.outputs[0], grad.inputs[0])
cr = wn.nodes.new('ShaderNodeValToRGB')
cr.color_ramp.elements[0].color = (0.02, 0.10, 0.14, 1)
cr.color_ramp.elements[1].color = (0.10, 0.05, 0.20, 1)
wn.links.new(grad.outputs[0], cr.inputs[0])
wn.links.new(cr.outputs[0], wn.nodes['Background'].inputs['Color'])
scene.world = world

cam_d = bpy.data.cameras.new('cam')
cam_d.lens = 150
cam = bpy.data.objects.new('cam', cam_d)
cam.location = (0, -9.5, HEIGHT * 0.5)
cam.rotation_euler = (math.radians(90), 0, 0)
scene.collection.objects.link(cam)
scene.camera = cam

scene.render.engine = 'CYCLES'
try:
    prefs = bpy.context.preferences.addons['cycles'].preferences
    prefs.compute_device_type = 'METAL'
    # no background kernel re-optimisation: it crashed Metal's compiler (Blender 5.3.1)
    if hasattr(prefs, 'kernel_optimization_level'):
        prefs.kernel_optimization_level = 'OFF'
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = 'GPU'
except Exception as e:
    print('GPU not available:', e)
scene.render.film_transparent = True
scene.cycles.film_transparent_glass = True
scene.cycles.film_transparent_roughness = 0.4
scene.render.resolution_x, scene.render.resolution_y = 600, 1100
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGBA'



def path_values():
    """Each vertex's place on Quick Scan's route through the body, 0..1:
    feet up the legs and torso to the shoulders (0..0.55), then down both
    arms to the fingertips (0.55..0.8), then the neck up to the crown
    (0.8..1). Stored as the colour attribute 'pathv'."""
    me = body.data
    H = HEIGHT
    # the gap between torso and arms, from slices between hips and armpits
    torso_max, arm_min = 0.0, 9.0
    for f in [0.58 + 0.02 * k for k in range(8)]:
        xs = sorted(abs(v.co.x) for v in me.vertices if abs(v.co.z / H - f) < 0.006)
        best = max(((xs[i + 1] - xs[i], i) for i in range(len(xs) - 1) if xs[i] > 0.06), default=None)
        if best and best[0] > 0.03:
            torso_max = max(torso_max, xs[best[1]])
            arm_min = min(arm_min, xs[best[1] + 1])
    cut = (torso_max + arm_min) / 2
    neck = 0.835
    joint = Vector((cut, 0.0, 0.80 * H))
    # the arms: the parts beyond the cut joined to each side's fingertips
    out = [abs(v.co.x) > cut and v.co.z / H < neck for v in me.vertices]
    nbr = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        if out[a] and out[b]:
            nbr[a].append(b); nbr[b].append(a)
    arm = [False] * len(out)
    # (the man's mesh has a stray loose vertex out at x = 2.3 m: ignore it)
    real = [v for v in me.vertices if abs(v.co.x) < 0.8 and v.co.z > 0.2 * H]
    for tip in (max(real, key=lambda v: v.co.x), min(real, key=lambda v: v.co.x)):
        stack = [tip.index]
        arm[tip.index] = True
        while stack:
            for n in nbr[stack.pop()]:
                if not arm[n]:
                    arm[n] = True; stack.append(n)
    tip = max(real, key=lambda v: v.co.x)
    reach = (Vector((abs(tip.co.x), tip.co.y, tip.co.z)) - joint).length
    vals = []
    for v, a in zip(me.vertices, arm):
        z = v.co.z / H
        if a:
            d = (Vector((abs(v.co.x), v.co.y, v.co.z)) - joint).length / reach
            vals.append(0.55 + 0.25 * min(1.0, d))
        elif z < neck:
            vals.append(0.55 * max(0.0, z) / neck)
        else:
            vals.append(0.8 + 0.2 * min(1.0, (z - neck) / (1 - neck)))
    print('path: torso/arm cut', round(cut, 3), 'arm reach', round(reach, 3))
    attr = me.color_attributes.new('pathv', 'FLOAT_COLOR', 'POINT')
    for i, val in enumerate(vals):
        attr.data[i].color = (val, val, val, 1.0)
    m = bpy.data.materials.new('path')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    at = nt.nodes.new('ShaderNodeAttribute')
    at.attribute_name = 'pathv'
    em = nt.nodes.new('ShaderNodeEmission')
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    nt.links.new(at.outputs['Color'], em.inputs['Color'])
    nt.links.new(em.outputs[0], out.inputs['Surface'])
    return m


def export_mesh():
    """A light copy of the body (about 1000 triangles) for the app's ray
    test, with the camera, so the app can project body points onto frames.
    Body space: metres, z up from the soles, turning about the z axis."""
    import bmesh, json
    from bpy_extras.object_utils import world_to_camera_view
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    tmp = bpy.data.meshes.new('lo')
    bm.to_mesh(tmp)
    bm.free()
    lo = bpy.data.objects.new('lo', tmp)
    scene.collection.objects.link(lo)
    dec = lo.modifiers.new('dec', 'DECIMATE')
    dec.ratio = 1000 / max(1, len(tmp.polygons))
    lo_eval = lo.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = lo_eval.to_mesh()
    me.calc_loop_triangles()
    keep = [abs(v.co.x) < 0.8 for v in me.vertices]  # no stray vertices
    index = {}
    verts = []
    for v, k in zip(me.vertices, keep):
        if k:
            index[v.index] = len(verts)
            verts.append([round(c, 4) for c in v.co])
    tris = [[index[i] for i in t.vertices] for t in me.loop_triangles if all(keep[i] for i in t.vertices)]
    W, Hp = scene.render.resolution_x, scene.render.resolution_y
    cd = cam.data
    sensor = cd.sensor_width  # AUTO fit: the sensor spans the larger side
    f = cd.lens / sensor * max(W, Hp)
    data = {'width': W, 'height': Hp, 'focal': f,
            'camera': list(cam.location), 'frames': FRAMES,
            'height_m': HEIGHT, 'vertices': verts, 'triangles': tris}
    # check the app's projection against Blender's own, at a turned frame
    body.rotation_euler = (0, 0, 2 * math.pi * 37 / FRAMES)
    bpy.context.view_layer.update()
    worst = 0.0
    for v in list(body.data.vertices)[::997]:
        w = body.matrix_world @ v.co
        c = world_to_camera_view(scene, cam, w)
        bx, by = c.x * W, (1 - c.y) * Hp
        th = 2 * math.pi * 37 / FRAMES
        x = v.co.x * math.cos(th) - v.co.y * math.sin(th)
        y = v.co.x * math.sin(th) + v.co.y * math.cos(th)
        d = y - cam.location.y
        ax = W / 2 + f * (x - cam.location.x) / d
        ay = Hp / 2 - f * (v.co.z - cam.location.z) / d
        worst = max(worst, abs(ax - bx), abs(ay - by))
    print('mesh: %d verts %d tris, projection check worst %.3f px' % (len(verts), len(tris), worst))
    body.rotation_euler = (0, 0, 0)
    with open(os.path.join(OUT, 'body.json'), 'w') as fh:
        json.dump(data, fh, separators=(',', ':'))
    lo_eval.to_mesh_clear()
    bpy.data.objects.remove(lo)

glass = glass_material()
masks = {name: region_object(name, *v) for name, v in REGIONS.items()}
pathm = path_values() if 'path' in WHAT else None
if 'mesh' in WHAT:
    export_mesh()
if WHAT == ['mesh']:
    sys.exit(0)
if WHAT == ['path']:
    # light work: the CPU, leaving the GPU to any glass render
    scene.cycles.device = 'CPU'

for i in range(FIRST, LAST + 1):
    body.rotation_euler = (0, 0, 2 * math.pi * i / FRAMES)
    if 'glass' in WHAT:
        body.data.materials.clear(); body.data.materials.append(glass)
        for l in lights:
            l.hide_render = False
        scene.cycles.samples, scene.cycles.use_denoising = 128, True
        scene.render.filepath = os.path.join(OUT, 'glass_%03d.png' % i)
        bpy.ops.render.render(write_still=True)
    if 'mask' in WHAT:
        body.hide_render = True
        for name, obj in masks.items():
            for other in masks.values():
                other.hide_render = other is not obj
            for l in lights:
                l.hide_render = True
            scene.cycles.samples, scene.cycles.use_denoising = 8, False
            scene.render.filepath = os.path.join(OUT, '%s_%03d.png' % (name, i))
            bpy.ops.render.render(write_still=True)
        for obj in masks.values():
            obj.hide_render = True
        body.hide_render = False
    if 'path' in WHAT:
        body.data.materials.clear(); body.data.materials.append(pathm)
        for l in lights:
            l.hide_render = True
        scene.view_settings.view_transform = 'Raw'
        scene.render.dither_intensity = 0
        scene.render.image_settings.color_depth = '16'
        scene.cycles.samples, scene.cycles.use_denoising = 16, False
        scene.render.filepath = os.path.join(OUT, 'path_%03d.png' % i)
        bpy.ops.render.render(write_still=True)
        scene.render.image_settings.color_depth = '8'
        scene.view_settings.view_transform = 'AgX'
    print('FRAME', i)
print('DONE')
