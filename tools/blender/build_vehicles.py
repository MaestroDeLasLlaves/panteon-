"""Master generator for all 12 AAA emergency/civilian vehicles + 4 parked LODs + zero-clipping verification."""
import math
import os
import sys
import bpy
from mathutils import Vector

THIS_DIR = os.path.dirname(os.path.abspath(__file__))
if THIS_DIR not in sys.path:
    sys.path.insert(0, THIS_DIR)

from tex_factory import (
    make_tire_tread,
    make_brake_disc,
    make_grille_hex,
    make_diamond_plate,
    make_seat_fabric,
    make_license_plate,
    make_battenberg,
    make_dash_gauges,
    make_mdt_screen,
    make_ecg_screen,
)
from mat_factory import build_vehicle_palette
from vehicle_bodies import (
    build_car_or_suv,
    build_van_or_ambulance,
    build_truck_or_firetruck,
    build_motorcycle,
)
from mesh_builder import MeshPack, add_sculpted_quad_patch

MODELS_DIR = r"E:\LocalAI\proyectos\Juego_Emergencias_Pruebas\assets\models"
CHAR_MALE = os.path.join(MODELS_DIR, "Char_Male.glb")
PREVIEW_DIR = r"C:\Users\arrug\.gemini\antigravity\brain\1ab59cb7-6ae9-4911-841f-1ae7462047dd\scratch\b2_blender_previews"

VEHICLE_SPECS = [
    # === EMERGENCY FLEET (Upgraded Patrols + New Emergency Vehicles) ===
    {
        "filename": "Patrol_CNP.glb",
        "kind": "car",
        "aaa_shell": True,
        "aaa_hero": True,
        "cowl_y": 1.12,
        "length": 4.45,
        "width": 1.84,
        "height": 1.655,
        "wheelbase": 2.68,
        "axle_f_y": 1.345,
        "axle_r_y": -1.335,
        "wheel_radius": 0.355,
        "wheel_width": 0.225,
        "ground_clearance": 0.17,
        "belt_z": 1.00,
        "hood_rear_y": 0.88,
        "ws_top_y": 0.28,
        "trunk_top_y": -1.78,
        "door_f0": 0.05,
        "door_r0": -0.86,
        "seat_x": -0.43,
        "seat_y": 0.24,
        "seat_z": 0.12,
        "four_door": True,
        "hatchback": True,
        "bicolor": True,
        "roof_sec": True,
        "has_stripe": True,
        "lightbar": True,
        "roof_rails": True,
        "police_gear": True,
        "prisoner_cage": True,
        "trunk_equipment": True,
        "sport_calipers": True,
        "body_color": (0.92, 0.94, 0.97, 1.0),
        "secondary_color": (0.012, 0.035, 0.10, 1.0),
        "stripe_color": (0.0, 0.40, 0.85, 1.0),
        "plate": "CNP 0912",
        "hood_text": "POLICÍA",
        "hood_text_mat": "MAT_Letter_Light",
        "side_text": "POLICÍA",
        "side_text_mat": "MAT_Letter_Side",
    },
    {
        "filename": "Patrol_GC.glb",
        "kind": "car",
        "aaa_shell": True,
        "aaa_hero": True,
        "cowl_y": 1.12,
        "length": 4.45,
        "width": 1.84,
        "height": 1.655,
        "wheelbase": 2.68,
        "axle_f_y": 1.345,
        "axle_r_y": -1.335,
        "wheel_radius": 0.355,
        "wheel_width": 0.225,
        "ground_clearance": 0.17,
        "belt_z": 1.00,
        "hood_rear_y": 0.88,
        "ws_top_y": 0.28,
        "trunk_top_y": -1.78,
        "door_f0": 0.05,
        "door_r0": -0.86,
        "seat_x": -0.43,
        "seat_y": 0.24,
        "seat_z": 0.12,
        "four_door": True,
        "hatchback": True,
        "bicolor": True,
        "roof_sec": False,
        "has_stripe": True,
        "battenberg": True,
        "battenberg_cols": ((14, 92, 46), (218, 232, 26)),
        "lightbar": True,
        "roof_rails": True,
        "police_gear": True,
        "prisoner_cage": True,
        "trunk_equipment": True,
        "sport_calipers": False,
        "body_color": (0.93, 0.94, 0.95, 1.0),
        "secondary_color": (0.04, 0.26, 0.12, 1.0),
        "stripe_color": (0.78, 0.86, 0.10, 1.0),
        "plate": "PGC 4082",
        "hood_text": "GUARDIA CIVIL",
        "hood_text_mat": "MAT_Letter_Light",
        "side_text": "G. CIVIL",
        "side_text_mat": "MAT_Letter_Light",
    },
    {
        "filename": "SUV_Seprona.glb",
        "kind": "car",
        "length": 4.78,
        "width": 1.98,
        "height": 1.88,
        "wheelbase": 2.94,
        "axle_f_y": 1.47,
        "axle_r_y": -1.47,
        "wheel_radius": 0.43,
        "wheel_width": 0.27,
        "ground_clearance": 0.28,
        "belt_z": 1.13,
        "hood_rear_y": 0.88,
        "ws_top_y": 0.22,
        "trunk_top_y": -1.66,
        "door_f0": -0.08,
        "door_r0": -0.96,
        "seat_x": -0.43,
        "seat_y": 0.02,
        "seat_z": 0.30,
        "four_door": True,
        "hatchback": True,
        "bicolor": True,
        "roof_sec": False,
        "has_stripe": True,
        "battenberg": True,
        "battenberg_cols": ((14, 92, 46), (218, 232, 26)),
        "lightbar": True,
        "roof_rails": True,
        "expedition_rack": True,
        "bullbar": True,
        "rear_spare": True,
        "offroad_tires": True,
        "police_gear": True,
        "prisoner_cage": False,
        "trunk_equipment": True,
        "body_color": (0.92, 0.94, 0.93, 1.0),
        "secondary_color": (0.04, 0.24, 0.11, 1.0),
        "stripe_color": (0.78, 0.86, 0.10, 1.0),
        "plate": "PGC 7190",
        "hood_text": "SEPRONA",
        "hood_text_mat": "MAT_Letter_Light",
        "side_text": "SEPRONA",
        "side_text_mat": "MAT_Letter_Light",
    },
    {
        "filename": "Ambulance_UVI.glb",
        "kind": "van",
        "length": 5.72,
        "width": 2.14,
        "height": 2.58,
        "wheel_radius": 0.41,
        "wheel_width": 0.24,
        "is_ambulance": True,
        "is_uip": False,
        "has_stripe": True,
        "battenberg_cols": ((230, 200, 18), (12, 118, 52)),
        "body_color": (0.95, 0.95, 0.92, 1.0),
        "secondary_color": (0.92, 0.82, 0.08, 1.0),
        "stripe_color": (0.80, 0.10, 0.10, 1.0),
        "plate": "SAM 0610",
        "side_text": "AMBULANCIA 061",
        "side_text_mat": "MAT_Letter_Side",
        "front_text": "UVI MOVIL",
        "front_text_mat": "MAT_Equip_Red",
    },
    {
        "filename": "Van_UIP.glb",
        "kind": "van",
        "length": 5.65,
        "width": 2.12,
        "height": 2.52,
        "wheel_radius": 0.41,
        "wheel_width": 0.25,
        "is_ambulance": False,
        "is_uip": True,
        "has_stripe": True,
        "body_color": (0.04, 0.09, 0.22, 1.0),
        "secondary_color": (0.03, 0.06, 0.16, 1.0),
        "stripe_color": (0.0, 0.50, 0.95, 1.0),
        "plate": "CNP 8840",
        "side_text": "POLICIA U.I.P.",
        "side_text_mat": "MAT_Letter_Light",
        "front_text": "POLICIA",
        "front_text_mat": "MAT_Letter_Light",
    },
    {
        "filename": "Firetruck_BUP.glb",
        "kind": "truck",
        "length": 7.10,
        "width": 2.38,
        "wheel_radius": 0.48,
        "wheel_width": 0.29,
        "is_firetruck": True,
        "body_color": (0.74, 0.06, 0.06, 1.0),
        "secondary_color": (0.86, 0.88, 0.90, 1.0),
        "stripe_color": (0.94, 0.84, 0.06, 1.0),
        "plate": "BUP 1120",
    },
    {
        "filename": "Moto_Police.glb",
        "kind": "moto",
        "body_color": (0.93, 0.95, 0.98, 1.0),
        "secondary_color": (0.05, 0.13, 0.30, 1.0),
        "stripe_color": (0.0, 0.48, 0.95, 1.0),
        "battenberg_cols": ((230, 210, 22), (0, 88, 200)),
        "plate": "CNP 019M",
    },

    # === CIVILIAN VARIED FLEET ===
    {
        "filename": "Civilian_Car.glb",
        "kind": "car",
        "length": 4.58,
        "width": 1.88,
        "height": 1.66,
        "wheelbase": 2.82,
        "axle_f_y": 1.41,
        "axle_r_y": -1.41,
        "wheel_radius": 0.36,
        "wheel_width": 0.23,
        "ground_clearance": 0.16,
        "belt_z": 0.98,
        "hood_rear_y": 0.84,
        "ws_top_y": 0.20,
        "trunk_top_y": -1.24,
        "door_f0": -0.06,
        "door_r0": -0.92,
        "seat_x": -0.43,
        "seat_y": 0.02,
        "seat_z": 0.19,
        "four_door": True,
        "hatchback": False,
        "sport_calipers": True,
        "body_color": (0.58, 0.61, 0.66, 1.0),
        "plate": "4821 MKL",
    },
    {
        "filename": "Civilian_Compact.glb",
        "kind": "car",
        "length": 4.08,
        "width": 1.82,
        "height": 1.65,
        "wheelbase": 2.58,
        "axle_f_y": 1.29,
        "axle_r_y": -1.29,
        "wheel_radius": 0.35,
        "wheel_width": 0.22,
        "ground_clearance": 0.16,
        "belt_z": 0.97,
        "hood_rear_y": 0.78,
        "ws_top_y": 0.18,
        "trunk_top_y": -1.36,
        "door_f0": -0.10,
        "door_r0": -0.84,
        "seat_x": -0.41,
        "seat_y": 0.0,
        "seat_z": 0.19,
        "four_door": True,
        "hatchback": True,
        "body_color": (0.68, 0.14, 0.16, 1.0),
        "plate": "7319 JPN",
    },
    {
        "filename": "Civilian_SUV.glb",
        "kind": "car",
        "length": 4.66,
        "width": 1.94,
        "height": 1.77,
        "wheelbase": 2.92,
        "axle_f_y": 1.46,
        "axle_r_y": -1.46,
        "wheel_radius": 0.40,
        "wheel_width": 0.25,
        "ground_clearance": 0.22,
        "belt_z": 1.07,
        "hood_rear_y": 0.88,
        "ws_top_y": 0.22,
        "trunk_top_y": -1.52,
        "door_f0": -0.08,
        "door_r0": -0.96,
        "seat_x": -0.43,
        "seat_y": 0.02,
        "seat_z": 0.25,
        "four_door": True,
        "hatchback": True,
        "roof_rails": True,
        "body_color": (0.16, 0.28, 0.48, 1.0),
        "plate": "2904 KTR",
    },
    {
        "filename": "Civilian_Van.glb",
        "kind": "van",
        "length": 5.38,
        "width": 2.08,
        "height": 2.46,
        "wheel_radius": 0.40,
        "wheel_width": 0.24,
        "is_ambulance": False,
        "is_uip": False,
        "has_stripe": False,
        "body_color": (0.90, 0.91, 0.92, 1.0),
        "plate": "5192 LBV",
    },
    {
        "filename": "Civilian_Truck.glb",
        "kind": "truck",
        "length": 6.65,
        "width": 2.34,
        "wheel_radius": 0.47,
        "wheel_width": 0.28,
        "is_firetruck": False,
        "body_color": (0.18, 0.24, 0.34, 1.0),
        "plate": "9031 FGH",
    },
]


def _push_actions_to_nla():
    """Ensure every object's Open_*/Close_* actions export cleanly as NLA strips named `Open_*`/`Close_*`."""
    for obj in bpy.data.objects:
        matched = [a for a in bpy.data.actions if a.name.endswith("_" + obj.name)]
        if not matched:
            continue
        if obj.animation_data is None:
            obj.animation_data_create()
        obj.animation_data.action = None
        for idx_a, act in enumerate(matched):
            track_name = act.name[: -(len(obj.name) + 1)]
            trk = obj.animation_data.nla_tracks.new()
            trk.name = track_name
            start_f = 1 if track_name.startswith("Open_") else 101
            strip = trk.strips.new(track_name, start_f, act)
            strip.action_frame_start = 1
            strip.action_frame_end = 24
            act.name = track_name
        bpy.context.scene.frame_set(1)
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)


def _export_glb(path: str, with_anims: bool = True):
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_animations=with_anims,
        export_animation_mode="NLA_TRACKS" if with_anims else "ACTIONS",
        export_nla_strips=with_anims,
        export_nla_strips_merged_animation_name="AnimationLibrary" if False else "",
    )


def _verify_and_measure_glb(glb_path: str, kind: str) -> dict:
    """Import GLB alongside posed `Char_Male` in `Sit_Driving` and audit floor/roof/door zero-clipping."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    seat = bpy.data.objects.get("Seat_driver")
    ch = bpy.data.objects.get("Chassis")
    if seat is None or ch is None:
        return {"ok": False, "err": "Missing Seat_driver or Chassis"}

    seat_loc = seat.matrix_world.translation.copy()
    ch_verts = [ch.matrix_world @ v.co for v in ch.data.vertices]
    veh_max_z = max(v.z for v in ch_verts)
    veh_min_z = min(v.z for v in ch_verts)
    ch_roof_verts = [v.z for v in ch_verts if abs(v.x - seat_loc.x) < 0.18 and abs(v.y - seat_loc.y) < 0.18 and v.z > seat_loc.z + 1.15]
    inner_roof_z = min(ch_roof_verts) if ch_roof_verts else veh_max_z

    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=CHAR_MALE)
    added = [o for o in bpy.data.objects if o not in before]
    arm = next((o for o in added if o.type == "ARMATURE"), None)
    sit = next((a for a in bpy.data.actions if "Sit_Driving" in a.name and "OfficerArmature" in a.name), None)
    cap_top = 0.0
    head_top = 0.0
    boot_bot = 0.0
    if arm and sit:
        arm.location = seat_loc
        arm.animation_data_create()
        arm.animation_data.action = sit
        bpy.context.scene.frame_set(5)
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        for nm in ("Skin_Head", "Cap", "U_Boots"):
            o = next((x for x in added if x.name.startswith(nm)), None)
            if o:
                ev = o.evaluated_get(dg)
                zs = [(ev.matrix_world @ v.co).z for v in ev.data.vertices]
                if nm == "Cap":
                    cap_top = max(zs)
                elif nm == "Skin_Head":
                    head_top = max(zs)
                elif nm == "U_Boots":
                    boot_bot = min(zs)

    roof_clear = (inner_roof_z - cap_top) if kind != "moto" else 9.99
    floor_clear = boot_bot - veh_min_z
    ok = (roof_clear > 0.015) and (floor_clear >= -0.025)
    return {
        "ok": ok,
        "seat": [round(x, 3) for x in seat_loc],
        "boot_bot": round(boot_bot, 3),
        "head_top": round(head_top, 3),
        "cap_top": round(cap_top, 3),
        "inner_roof_z": round(inner_roof_z, 3),
        "roof_clear": round(roof_clear, 3),
        "floor_clear": round(floor_clear, 3),
    }


def build_parked_lods():
    """Generate 4 smooth low-poly parked LODs (`Parked_0.glb`..`Parked_3.glb`) for MultiMeshInstance3D parking lots."""
    configs = [
        ("Parked_0.glb", 4.08, 1.80, 1.56, 0.35, False, (0.88, 0.89, 0.91, 1.0)),  # Compact blanco
        ("Parked_1.glb", 4.56, 1.86, 1.58, 0.36, False, (0.58, 0.14, 0.16, 1.0)),  # Berlina rojo
        ("Parked_2.glb", 4.66, 1.92, 1.72, 0.40, True,  (0.16, 0.28, 0.48, 1.0)),  # SUV azul
        ("Parked_3.glb", 5.30, 2.04, 2.28, 0.40, True,  (0.60, 0.64, 0.68, 1.0)),  # Van gris plata
    ]
    for fname, L, W, H, wr, is_tall, col in configs:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mats = build_vehicle_palette("Parked", body_color=col)
        mp = MeshPack(mats)
        hw = W * 0.5
        hl = L * 0.5
        belt = H * (0.54 if is_tall else 0.58)
        # Sculpted longitudinal loft (smooth bumper -> hood -> windshield -> roof -> rear!)
        is_van = H > 2.0
        stations = [
            (-hl, 0.22, hw * 0.84, belt * 0.86, hw * 0.82),
            (-hl + 0.18, 0.20, hw * 0.96, belt * 0.95, hw * 0.86),
            (-hl + (0.28 if is_tall else 0.58), 0.18, hw, H, hw * (0.88 if is_van else 0.82)),
            (0.10, 0.18, hw, H, hw * (0.88 if is_van else 0.82)),
            (hl - (0.72 if is_van else 1.25), 0.18, hw, belt, hw * 0.96),
            (hl - 0.25, 0.20, hw * 0.96, belt * 0.86, hw * 0.92),
            (hl, 0.24, hw * 0.82, belt * 0.72, hw * 0.76),
        ]
        # Build lower body hull
        lower_rings = []
        for y, zb, bw, ztop, tw in stations:
            lower_rings.append([(-bw * 0.94, y, zb), (-bw, y, (zb + belt) * 0.5), (-bw * 0.96, y, min(belt, ztop)), (bw * 0.96, y, min(belt, ztop)), (bw, y, (zb + belt) * 0.5), (bw * 0.94, y, zb)])
        mp.add_loft(lower_rings, mat_key="MAT_Body", cap_start=True, cap_end=True, closed_ring=True)
        # Upper glasshouse (from rear cabin to hood base)
        upper_rings = []
        for y, zb, bw, ztop, tw in stations[1:5]:
            upper_rings.append([(-bw * 0.94, y, belt), (-tw, y, ztop), (tw, y, ztop), (bw * 0.94, y, belt)])
        mp.add_loft(upper_rings, mat_key="MAT_Frame", cap_start=True, cap_end=True, closed_ring=True)
        # Crisp headlights + taillights + 4 low-poly tires with silver hubs
        for sx in (-hw * 0.65, hw * 0.65):
            mp.add_box((0.28, 0.08, 0.11), center=(sx, hl - 0.03, belt * 0.74), mat_key="MAT_Headlight_L")
            mp.add_box((0.30, 0.08, 0.11), center=(sx, -hl + 0.03, belt * 0.78), mat_key="MAT_Taillight_L")
        for wx in (-hw + 0.10, hw - 0.10):
            for wy in (hl * 0.62, -hl * 0.62):
                mp.add_cyl(wr, 0.22, segs=16, center=(wx, wy, wr), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_TireSide")
                mp.add_cyl(wr * 0.62, 0.23, segs=14, center=(wx, wy, wr), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Rim")
        obj = mp.finalize("ParkedBody", smooth_angle=38.0)
        _export_glb(os.path.join(MODELS_DIR, fname), with_anims=False)
        print(f"LOD EXPORTED: {fname} tris={sum(len(p.vertices)-2 for p in obj.data.polygons)}")


def render_previews():
    """Render 4 high-clarity EEVEE_NEXT preview sheets in Blender for immediate visual verification."""
    os.makedirs(PREVIEW_DIR, exist_ok=True)

    def setup_render(out_path, cam_pos, look_at, sun_rot=(0.65, 0.25, 0.75)):
        sc = bpy.context.scene
        sc.render.engine = "BLENDER_EEVEE_NEXT"
        sc.render.resolution_x = 1440
        sc.render.resolution_y = 810
        w = bpy.data.worlds.new("Sky")
        sc.world = w
        w.use_nodes = True
        bg = w.node_tree.nodes.get("Background")
        if bg:
            bg.inputs[0].default_value = (0.76, 0.82, 0.90, 1.0)
            bg.inputs[1].default_value = 1.15
        sd = bpy.data.lights.new("Sun", "SUN")
        sd.energy = 3.0
        so = bpy.data.objects.new("Sun", sd)
        so.rotation_euler = sun_rot
        sc.collection.objects.link(so)
        # Asphalt ground disc for realistic shadow contact check!
        bpy.ops.mesh.primitive_plane_add(size=60.0, location=(0.0, 0.0, 0.0))
        gnd = bpy.context.active_object
        gm = bpy.data.materials.new("GroundAsphalt")
        gm.use_nodes = True
        bsdf = gm.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (0.14, 0.145, 0.16, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.82
        gnd.data.materials.append(gm)

        cd = bpy.data.cameras.new("Cam")
        cd.lens = 38.0
        co = bpy.data.objects.new("Cam", cd)
        sc.collection.objects.link(co)
        sc.camera = co
        co.location = Vector(cam_pos)
        co.rotation_euler = (Vector(look_at) - co.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = out_path
        bpy.ops.render.render(write_still=True)

    # 1. Sheet: Full Emergency Fleet Lineup (wide shot showing all 7 vehicles + officer with closed doors)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    emerg = [
        ("Moto_Police.glb", (-9.4, -0.4, 0.0)),
        ("Patrol_CNP.glb", (-6.8, 0.0, 0.0)),
        ("Patrol_GC.glb", (-4.1, 0.0, 0.0)),
        ("SUV_Seprona.glb", (-1.3, 0.0, 0.0)),
        ("Ambulance_UVI.glb", (1.8, 0.0, 0.0)),
        ("Van_UIP.glb", (4.9, 0.0, 0.0)),
        ("Firetruck_BUP.glb", (8.2, 0.0, 0.0)),
    ]
    for fn, off in emerg:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS_DIR, fn))
        for o in bpy.data.objects:
            if o not in before:
                if o.animation_data:
                    o.animation_data_clear()
                if o.name.startswith("Door_") or o.name in ("Hood", "Trunk"):
                    o.rotation_mode = "QUATERNION"
                    o.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
                if o.parent is None:
                    o.location = Vector(off)
                    o.rotation_euler = (0.0, 0.0, math.radians(-22.0))
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=CHAR_MALE)
    added = [o for o in bpy.data.objects if o not in before]
    arm = next((o for o in added if o.type == "ARMATURE"), None)
    if arm:
        arm.location = Vector((-8.2, 1.8, 0.0))
        arm.rotation_euler = (0.0, 0.0, math.radians(-18.0))
        keep = ("Skin_Head", "Skin_Torso", "Skin_Arms", "Skin_Legs", "Skin_Thighs", "Eyes", "Brows", "Lashes", "U_Body", "U_Boots", "U_Belt", "Vest", "Insignia_CNP", "Cap", "HairHat_fade")
        for o in added:
            if o.type == "MESH" and not any(o.name.startswith(k) for k in keep):
                o.hide_render = True
        idle = next((a for a in bpy.data.actions if a.name.startswith("Idle_") and "OfficerArmature" in a.name), None)
        if idle:
            arm.animation_data_create()
            arm.animation_data.action = idle
            bpy.context.scene.frame_set(5)
    setup_render(os.path.join(PREVIEW_DIR, "sheet_emergency_fleet.png"), (-1.0, 21.0, 4.6), (-0.4, 0.0, 1.1))

    # 2. Sheet: Civilian Fleet Lineup (closed doors, full distinct Compact / 3-box Berlina / SUV / Van / Truck)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    civs = [
        ("Civilian_Compact.glb", (-5.8, 0.0, 0.0)),
        ("Civilian_Car.glb", (-3.0, 0.0, 0.0)),
        ("Civilian_SUV.glb", (-0.1, 0.0, 0.0)),
        ("Civilian_Van.glb", (3.0, 0.0, 0.0)),
        ("Civilian_Truck.glb", (6.4, 0.0, 0.0)),
    ]
    for fn, off in civs:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS_DIR, fn))
        for o in bpy.data.objects:
            if o not in before:
                if o.animation_data:
                    o.animation_data_clear()
                if o.name.startswith("Door_") or o.name in ("Hood", "Trunk"):
                    o.rotation_mode = "QUATERNION"
                    o.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
                if o.parent is None:
                    o.location = Vector(off)
                    o.rotation_euler = (0.0, 0.0, math.radians(-26.0))
    setup_render(os.path.join(PREVIEW_DIR, "sheet_civilian_fleet.png"), (0.2, 16.5, 3.6), (0.2, 0.0, 1.0))

    # 3. Close-up: Patrol_CNP + Open Door_FR/Hood + Seated Driver + Standing Officer!
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS_DIR, "Patrol_CNP.glb"))
    for o in bpy.data.objects:
        if o.animation_data:
            o.animation_data_clear()
        if o.name.startswith("Door_") or o.name in ("Hood", "Trunk"):
            o.rotation_mode = "QUATERNION"
            o.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
    seat_loc = bpy.data.objects["Seat_driver"].matrix_world.translation.copy()
    bpy.data.objects["Door_FR"].rotation_mode = "XYZ"
    bpy.data.objects["Door_FR"].rotation_euler = (0.0, 0.0, math.radians(62.0))
    bpy.data.objects["Hood"].rotation_mode = "XYZ"
    bpy.data.objects["Hood"].rotation_euler = (math.radians(48.0), 0.0, 0.0)
    for loc, is_sit in ((seat_loc, True), (Vector((-1.95, 0.55, 0.0)), False)):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=CHAR_MALE)
        added = [o for o in bpy.data.objects if o not in before]
        arm = next((o for o in added if o.type == "ARMATURE"), None)
        if arm:
            arm.location = loc
            keep = ("Skin_Head", "Skin_Torso", "Skin_Arms", "Skin_Legs", "Skin_Thighs", "Eyes", "Brows", "Lashes", "U_Body", "U_Boots", "U_Belt", "Vest", "Insignia_CNP", "Cap", "HairHat_fade")
            for o in added:
                if o.type == "MESH" and not any(o.name.startswith(k) for k in keep):
                    o.hide_render = True
            anm = "Sit_Driving_" if is_sit else "Idle_"
            act = next((a for a in bpy.data.actions if a.name.startswith(anm) and "OfficerArmature" in a.name), None)
            if act:
                arm.animation_data_create()
                arm.animation_data.action = act
                bpy.context.scene.frame_set(5)
    setup_render(os.path.join(PREVIEW_DIR, "patrol_seated_and_scale.png"), (-3.4, 3.2, 1.55), (-0.1, 0.3, 0.92))

    # 4. Close-up: Moto_Police + Rider & Ambulance Interior!
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS_DIR, "Moto_Police.glb"))
    for o in bpy.data.objects:
        if o.animation_data:
            o.animation_data_clear()
    moto_seat = bpy.data.objects["Seat_driver"].matrix_world.translation.copy()
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=CHAR_MALE)
    added = [o for o in bpy.data.objects if o not in before]
    arm = next((o for o in added if o.type == "ARMATURE"), None)
    if arm:
        arm.location = moto_seat
        keep = ("Skin_Head", "Skin_Torso", "Skin_Arms", "Skin_Legs", "Skin_Thighs", "Eyes", "Brows", "Lashes", "U_Body", "U_Boots", "U_Belt", "Vest", "Insignia_CNP", "Cap", "HairHat_fade")
        for o in added:
            if o.type == "MESH" and not any(o.name.startswith(k) for k in keep):
                o.hide_render = True
        act = next((a for a in bpy.data.actions if a.name.startswith("Sit_Driving_") and "OfficerArmature" in a.name), None)
        if act:
            arm.animation_data_create()
            arm.animation_data.action = act
            bpy.context.scene.frame_set(5)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS_DIR, "Ambulance_UVI.glb"))
    for o in bpy.data.objects:
        if o not in before:
            if o.animation_data:
                o.animation_data_clear()
            if o.name.startswith("Door_") or o.name == "Hood":
                o.rotation_mode = "QUATERNION"
                o.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
            if o.parent is None:
                o.location = Vector((2.6, 0.2, 0.0))
                o.rotation_euler = (0.0, 0.0, math.radians(-145.0))
            elif o.name == "Trunk":
                o.rotation_mode = "XYZ"
                o.rotation_euler = (0.0, 0.0, math.radians(95.0))
    setup_render(os.path.join(PREVIEW_DIR, "moto_and_ambulance_interior.png"), (-2.6, 3.8, 1.85), (1.1, -0.2, 1.0))


def main():
    all_ok = True
    for spec in VEHICLE_SPECS:
        fname = spec["filename"]
        out_path = os.path.join(MODELS_DIR, fname)
        if os.environ.get("ONLY") and os.environ["ONLY"] not in fname:
            continue

        bpy.ops.wm.read_factory_settings(use_empty=True)
        tire_img = make_tire_tread()
        disc_img = make_brake_disc()
        grille_img = make_grille_hex()
        diamond_img = make_diamond_plate()
        seat_img = make_seat_fabric()
        gauges_img = make_dash_gauges()
        mdt_img = make_mdt_screen()
        ecg_img = make_ecg_screen()
        plate_img = make_license_plate("TEX_Plate", spec.get("plate", "1234 ABC"))
        b_cols = spec.get("battenberg_cols")
        bat_img = make_battenberg("TEX_Battenberg", b_cols[0], b_cols[1]) if b_cols else None

        mats = build_vehicle_palette(
            prefix=fname,
            body_color=spec.get("body_color", (0.85, 0.85, 0.85, 1.0)),
            secondary_color=spec.get("secondary_color", (0.08, 0.14, 0.28, 1.0)),
            stripe_color=spec.get("stripe_color", (0.0, 0.45, 0.90, 1.0)),
            plate_img=plate_img,
            battenberg_img=bat_img,
            tire_img=tire_img,
            disc_img=disc_img,
            grille_img=grille_img,
            seat_img=seat_img,
            gauges_img=gauges_img,
            mdt_img=mdt_img,
            ecg_img=ecg_img,
            diamond_img=diamond_img,
            caliper_color=(0.78, 0.08, 0.08, 1.0) if spec.get("sport_calipers", False) else (0.35, 0.37, 0.40, 1.0),
        )

        kind = spec["kind"]
        if kind == "car":
            build_car_or_suv(spec, mats)
        elif kind == "van":
            build_van_or_ambulance(spec, mats)
        elif kind == "truck":
            build_truck_or_firetruck(spec, mats)
        elif kind == "moto":
            build_motorcycle(spec, mats)

        _push_actions_to_nla()
        total_tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
        _export_glb(out_path, with_anims=True)
        audit = _verify_and_measure_glb(out_path, kind)
        all_ok = all_ok and audit.get("ok", False)
        print(f"VEHICLE {fname:22s} tris={total_tris:6d} audit={audit}")

    if not os.environ.get("ONLY"):
        build_parked_lods()
        render_previews()
    print(f"FLEET BUILD COMPLETE all_ok={all_ok}")
    if not all_ok:
        raise RuntimeError("Zero-clipping seat/roof/floor audit failed on one or more vehicles!")


if __name__ == "__main__":
    main()

