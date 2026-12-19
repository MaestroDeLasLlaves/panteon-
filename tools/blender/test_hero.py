import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import build_vehicles as bv
import patrol_aaa as pa
spec = dict(bv.VEHICLE_SPECS[0])
bpy.ops.wm.read_factory_settings(use_empty=True)
mats = bv.build_vehicle_palette(prefix="t", body_color=spec["body_color"], secondary_color=spec["secondary_color"], stripe_color=spec["stripe_color"],
    plate_img=bv.make_license_plate("TEX_Plate", "CNP 0912"), battenberg_img=None, tire_img=bv.make_tire_tread(), disc_img=bv.make_brake_disc(),
    grille_img=bv.make_grille_hex(), seat_img=bv.make_seat_fabric(), gauges_img=bv.make_dash_gauges(), mdt_img=bv.make_mdt_screen(),
    ecg_img=bv.make_ecg_screen(), diamond_img=bv.make_diamond_plate(), caliper_color=(0.78,0.08,0.08,1))
root, ctx = pa.build_patrol_hero(spec, mats)
objs = pa.finish_parts(ctx, root)
print("PARTS", {k: len(v.data.polygons) for k, v in objs.items()})
sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'; sc.display.shading.color_type = 'MATERIAL'
sc.render.resolution_x = 1000; sc.render.resolution_y = 620
out = os.environ["OUTDIR"]
for m in bpy.data.materials:
    if m.use_nodes:
        for n in m.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                m.diffuse_color = n.inputs["Base Color"].default_value
                if "Glass" in m.name or "Windshield" in m.name:
                    m.diffuse_color = (0.35,0.55,0.7,1)
views = {"fq": ((5.2,5.6,1.9) , None), "rq": ((5.4,-5.8,2.2), None), "side": ((8.0,0.0,1.0), None), "front": ((0.0,8.0,1.2), None)}
bpy.ops.object.empty_add(location=(0,0,0.9)); tgt = bpy.context.object
for name,(loc,_) in views.items():
    cam = bpy.data.objects.new("c"+name, bpy.data.cameras.new("c"+name)); sc.collection.objects.link(cam)
    cam.location = loc
    c = cam.constraints.new('TRACK_TO'); c.target = tgt; c.track_axis='TRACK_NEGATIVE_Z'; c.up_axis='UP_Y'
    sc.camera = cam
    sc.render.filepath = os.path.join(out, "hero_%s.png" % name)
    bpy.ops.render.render(write_still=True)
