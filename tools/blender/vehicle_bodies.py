"""Sculpted car, SUV, van, ambulance, truck, firetruck, and police motorcycle builders (seamless flush fit)."""
import math
import bpy
from mathutils import Vector

from patrol_shell import add_patrol_shell
from mesh_builder import (
    MeshPack,
    add_sculpted_quad_patch,
    add_curved_door_panel,
    add_curved_glass_pane,
    add_headlight_cluster,
    add_taillight_cluster,
    add_lightbar,
    add_curved_decal_text,
    add_sculpted_seat,
    add_dashboard_and_steering,
    build_wheel,
    create_hinge_animation,
)


def _create_empty(name: str, loc, parent):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "PLAIN_AXES"
    e.empty_display_size = 0.2
    e.location = Vector(loc)
    bpy.context.scene.collection.objects.link(e)
    e.parent = parent
    return e


def _add_plate_panel(mp: MeshPack, y: float, z: float, normal_y_sign: float, width=0.52, height=0.115):
    hw, hh = width * 0.5, height * 0.5
    mp.add_box((width + 0.025, 0.018, height + 0.022), center=(0.0, y, z), mat_key="MAT_Frame", bevel=0.004)
    py = y + normal_y_sign * 0.011
    if normal_y_sign > 0:
        mp.add_uv_quad((hw, py, z - hh), (-hw, py, z - hh), (-hw, py, z + hh), (hw, py, z + hh), mat_key="MAT_Plate")
    else:
        mp.add_uv_quad((-hw, py, z - hh), (hw, py, z - hh), (hw, py, z + hh), (-hw, py, z + hh), mat_key="MAT_Plate")


def _add_wheelhouse_arch(mp: MeshPack, x_side: float, y_ax: float, z_ax: float, r_arch: float, half_w_fn, x_tumble_fn, depth=0.38, mat_flare="MAT_Trim", flare=0.0):
    sign = 1.0 if x_side > 0 else -1.0
    segs = 20
    in_x = sign * (half_w_fn(y_ax) - depth)
    lip_pts_outer = []
    lip_pts_inner = []
    tub_pts_inner = []
    for i in range(segs + 1):
        a = math.pi * (i / segs)
        cy = y_ax + math.cos(a) * r_arch
        cz = max(z_ax - 0.12, z_ax + math.sin(a) * r_arch)
        flare_ext = 0.022 * math.sin(a)
        base_x = half_w_fn(cy) + x_tumble_fn(cz) + flare
        lip_pts_outer.append((sign * (base_x + flare_ext), cy, cz))
        lip_pts_inner.append((sign * (base_x - 0.015), y_ax + math.cos(a) * (r_arch - 0.026), max(z_ax - 0.12, z_ax + math.sin(a) * (r_arch - 0.026))))
        tub_pts_inner.append((in_x, y_ax + math.cos(a) * (r_arch - 0.026), max(z_ax - 0.12, z_ax + math.sin(a) * (r_arch - 0.026))))

    patch_lip = [lip_pts_outer, lip_pts_inner]
    patch_tub = [lip_pts_inner, tub_pts_inner]
    if sign < 0:
        patch_lip = list(reversed(patch_lip))
        patch_tub = list(reversed(patch_tub))
    add_sculpted_quad_patch(mp, patch_lip, mat_flare)
    add_sculpted_quad_patch(mp, patch_tub, "MAT_Trim")


def _add_side_skin_with_arch(mp: MeshPack, y_start: float, y_end: float, z_bot: float, z_top: float, side_sign: float, half_w_fn, x_tumble_fn, ax_y: float, ax_z: float, r_arch: float, mat_lower: str, mat_stripe: str = None, stripe_z0=0.0, stripe_z1=0.0, ny=12, z_top_end: float = None):
    """Build smooth fender / quarter skin from wheel-arch cutout up to hood/beltline (supports sloped front hood edge `z_top_end`!)."""
    if z_top_end is None:
        z_top_end = z_top
    ys = [y_start + (y_end - y_start) * (i / (ny - 1)) for i in range(ny)]
    if ys[0] < ys[-1]:
        ys.reverse()  # sorted +Y to -Y

    def arch_z_at(y):
        dy = y - ax_y
        if abs(dy) < r_arch:
            return ax_z + math.sqrt(max(0.0, r_arch * r_arch - dy * dy))
        return z_bot

    def top_z_at(y):
        # Smooth slope along fender length (`y_start` is nose -> `z_top_end`, `y_end` is cowl -> `z_top`)
        span = abs(y_end - y_start)
        t_from_start = abs(y - y_start) / max(0.01, span)
        return z_top_end * (1.0 - t_from_start) + z_top * t_from_start

    rows = []
    fractions = (0.0, 0.35, 0.68, 1.0)
    for frac in fractions:
        row = []
        for y in ys:
            za = max(z_bot, arch_z_at(y))
            zt = max(za + 0.02, top_z_at(y))
            zv = za + (zt - za) * frac
            hw = half_w_fn(y) + x_tumble_fn(zv)
            row.append((side_sign * hw, y, zv))
        rows.append(row if side_sign > 0 else list(reversed(row)))

    for r_i in range(len(rows) - 1):
        is_str = bool(mat_stripe and r_i == 1 and (max(z_top, z_top_end) > stripe_z1 - 0.06))
        use_mat = mat_stripe if is_str else mat_lower
        add_sculpted_quad_patch(mp, [rows[r_i], rows[r_i + 1]], use_mat, normalized_uv=is_str)


def _add_trunk_equipment(root, mats: dict, trunk_center_y: float, floor_z: float):
    eq = MeshPack(mats)
    eq.add_box((1.24, 0.56, 0.03), center=(0.0, trunk_center_y, floor_z + 0.02), mat_key="MAT_Trim")
    for i in range(3):
        cz = floor_z + 0.05 + i * 0.06
        eq.add_box((0.26, 0.26, 0.025), center=(-0.44, trunk_center_y, cz), mat_key="MAT_Equip_Orange")
        eq.add_cyl(0.095, 0.34, segs=12, center=(-0.44, trunk_center_y, cz + 0.17), mat_key="MAT_Equip_Orange", r_top=0.022)
        eq.add_cyl(0.068, 0.08, segs=12, center=(-0.44, trunk_center_y, cz + 0.17), mat_key="MAT_Letter_Light", r_top=0.052)
    eq.add_cyl(0.055, 0.045, segs=14, center=(-0.18, trunk_center_y + 0.08, floor_z + 0.055), mat_key="MAT_Trim")
    eq.add_cyl(0.045, 0.055, segs=14, center=(-0.18, trunk_center_y + 0.08, floor_z + 0.10), mat_key="MAT_Indicator_R")
    eq.add_cyl(0.065, 0.36, segs=16, center=(0.06, trunk_center_y, floor_z + 0.11), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Equip_Red")
    eq.add_box((0.08, 0.045, 0.06), center=(0.26, trunk_center_y, floor_z + 0.11), mat_key="MAT_Trim")
    eq.add_box((0.36, 0.24, 0.20), center=(0.42, trunk_center_y - 0.06, floor_z + 0.13), mat_key="MAT_Equip_Red", bevel=0.025)
    eq.add_box((0.12, 0.25, 0.03), center=(0.42, trunk_center_y - 0.06, floor_z + 0.15), mat_key="MAT_Letter_Light")
    eq.add_box((0.03, 0.25, 0.12), center=(0.42, trunk_center_y - 0.06, floor_z + 0.15), mat_key="MAT_Letter_Light")
    return eq.finalize("Compartment_Equipment", parent=root, smooth_angle=35.0)


def build_car_or_suv(spec: dict, mats: dict) -> bpy.types.Object:
    """Build seamless sculpted Patrol, Seprona, Sedan, Compact, or Urban SUV."""
    if spec.get("aaa_hero", False):
        import patrol_aaa
        root_h, ctx_h = patrol_aaa.build_patrol_hero(spec, mats)
        return patrol_aaa.finish_hero(ctx_h, root_h, spec)
    root = bpy.data.objects.new("Root", None)
    bpy.context.scene.collection.objects.link(root)

    L = spec["length"]
    W = spec["width"]
    H = spec["height"]
    wr = spec["wheel_radius"]
    ww = spec["wheel_width"]
    ground_clr = spec["ground_clearance"]
    belt_z = spec["belt_z"]
    hood_y0 = spec["hood_rear_y"]
    cowl_y = hood_y0 - 0.02
    ws_top_y = spec["ws_top_y"]
    trunk_top_y = spec["trunk_top_y"]
    rear_y = -L * 0.5
    front_y = L * 0.5
    ax_f = spec["axle_f_y"]
    ax_r = spec["axle_r_y"]
    r_arch = wr + 0.072
    hw_max = W * 0.5
    track_x = hw_max - ww * 0.48
    seat_x = spec["seat_x"]
    seat_y = spec["seat_y"]
    seat_z = spec["seat_z"]
    floor_z = ground_clr + 0.025

    door_f0 = spec["door_f0"]
    door_f1 = cowl_y - 0.04
    door_r0 = spec["door_r0"]
    door_r1 = door_f0 - 0.015
    has_rear_doors = spec.get("four_door", True)
    hatchback = spec.get("hatchback", True)

    # Flush bumper seam X/Y lines shared identically by fenders AND bumpers (`Zero Gap`)
    y_bumper_f = front_y - 0.34
    y_bumper_r = rear_y + 0.28
    z_bumper_f_seam = belt_z - 0.16
    z_bumper_r_seam = belt_z - 0.18
    z_hood_nose = belt_z - 0.16
    rake_dx = spec.get("rake_dx", 0.30)

    def half_w(y):
        dy_f = front_y - y
        dy_r = y - rear_y
        # Smooth organic nose & rear-quarter plan taper (no sharp boxy corners!)
        tf = 1.0 - max(0.0, (0.72 - dy_f) / 0.72) ** 1.9 * 0.24 if dy_f < 0.72 else 1.0
        tr = 1.0 - max(0.0, (0.62 - dy_r) / 0.62) ** 1.9 * 0.18 if dy_r < 0.62 else 1.0
        return hw_max * tf * tr

    def tumble(z):
        if z <= belt_z:
            t = max(0.0, min(1.0, (z - floor_z) / max(0.1, belt_z - floor_z)))
            return -0.042 * (1.0 - t) ** 1.5 + 0.022 * math.sin(t * math.pi)
        t = max(0.0, min(1.0, (z - belt_z) / max(0.1, H - belt_z)))
        return -0.185 * (t ** 1.15)

    ch = MeshPack(mats)
    b_livery = spec.get("bicolor", False)
    fender_mat = "MAT_Body_Sec" if b_livery else "MAT_Body"
    roof_mat = "MAT_Body_Sec" if spec.get("roof_sec", False) else "MAT_Body"
    stripe_mat = "MAT_Battenberg" if spec.get("battenberg", False) else ("MAT_Stripe" if spec.get("has_stripe", False) else None)

    # Underbody floorpan & rockers
    ch.add_box((W * 0.90, L * 0.84, 0.045), center=(0.0, (front_y + rear_y) * 0.5, floor_z - 0.02), mat_key="MAT_Interior_Floor")
    ch.add_box((W * 0.82, 1.85, 0.02), center=(0.0, seat_y + 0.15, floor_z + 0.01), mat_key="MAT_Interior_Floor")
    for sx in (-1.0, 1.0):
        ch.add_box((0.12, door_f1 - (door_r0 if has_rear_doors else ax_r + r_arch) + 0.18, 0.11), center=(sx * (hw_max - 0.055), (door_f1 + (door_r0 if has_rear_doors else ax_r + r_arch)) * 0.5, ground_clr + 0.055), mat_key="MAT_Trim", bevel=0.018)

    # Firewall + Engine Bay + Aluminum Crash Impact Beam (visible if Hood opens or Bumper detaches!)
    ch.add_box((W * 0.82, 0.06, belt_z - floor_z + 0.08), center=(0.0, cowl_y - 0.03, (belt_z + floor_z) * 0.5), mat_key="MAT_Door_Trim")
    eng_y = (cowl_y + front_y) * 0.48
    ch.add_box((0.68, 0.62, 0.24), center=(0.0, eng_y, floor_z + 0.28), mat_key="MAT_Dark_Chrome", bevel=0.03)
    ch.add_box((0.46, 0.42, 0.08), center=(0.0, eng_y, floor_z + 0.43), mat_key="MAT_Trim", bevel=0.015)
    ch.add_box((W * 0.66, 0.05, 0.30), center=(0.0, front_y - 0.28, floor_z + 0.26), mat_key="MAT_Grille")
    ch.add_box((W * 0.68, 0.065, 0.10), center=(0.0, front_y - 0.18, floor_z + 0.27), mat_key="MAT_Radiator", bevel=0.012)
    ch.add_box((W * 0.66, 0.06, 0.09), center=(0.0, rear_y + 0.18, floor_z + 0.27), mat_key="MAT_Radiator", bevel=0.012)

    # Front Fenders (with inward horizontal engine-bay apron lip closing gaps cleanly!) + Rear Quarter Panels
    for sx in (-1.0, 1.0):
        # Front fender reaches all the way forward to y_bumper_f seamlessly & slopes gracefully from belt_z down to z_hood_nose
        aaa = spec.get('aaa_shell', False)
        if aaa:
            add_patrol_shell(ch, sx, dict(half_w=half_w, tumble=tumble, belt_z=belt_z, H=H, ground_clr=ground_clr, r_arch=r_arch, ax_f=ax_f, ax_r=ax_r, wr=wr, door_f1=door_f1, y_bumper_f=y_bumper_f, z_hood_nose=z_hood_nose, fender_mat=fender_mat, stripe_mat=stripe_mat, roof_mat=roof_mat, door_r0=door_r0, door_f0=door_f0, has_rear_doors=has_rear_doors, rear_y=rear_y, trunk_top_y=trunk_top_y, hatchback=hatchback, y_bumper_r=y_bumper_r))
        else:
            _add_side_skin_with_arch(ch, y_bumper_f, door_f1, ground_clr, belt_z - 0.01, sx, half_w, tumble, ax_f, wr, r_arch, fender_mat, stripe_mat, belt_z - 0.24, belt_z - 0.08, ny=14, z_top_end=z_hood_nose)
        _add_wheelhouse_arch(ch, sx * hw_max, ax_f, wr, r_arch, half_w, tumble, depth=0.39, mat_flare="MAT_Trim", flare=0.034 if aaa else 0.0)

        # Inward horizontal fender shelf apron (seals gap between outer fender wing and hood!)
        apron_patch = []
        for ri in range(8):
            ty = ri / 7.0
            wy = door_f1 + (y_bumper_f - door_f1) * ty
            wz = (belt_z - 0.01) * (1.0 - ty) + z_hood_nose * ty
            hw_o = half_w(wy) + tumble(wz)
            hw_i = half_w(wy) - 0.16
            row = [(sx * hw_o, wy, wz), (sx * hw_i, wy, wz - 0.005), (sx * hw_i, wy, wz - 0.065)]
            apron_patch.append(row if sx > 0 else list(reversed(row)))
        add_sculpted_quad_patch(ch, apron_patch, fender_mat)

        # Continuous Fender Nose Corner Cap wrapping cleanly between Bumper_F seam, Headlight recess, and Hood edge!
        fend_cap = []
        for t in (0.0, 0.5, 1.0):
            wy = y_bumper_f + 0.24 * t
            wz_top = z_hood_nose - 0.02 * t
            wz_bot = z_bumper_f_seam
            hw_o = half_w(wy) + tumble(wz_top)
            fend_cap.append([(sx * hw_o, wy, wz_bot), (sx * hw_o, wy, wz_top), (sx * (hw_o - 0.19), wy + 0.04, wz_top)])
        add_sculpted_quad_patch(ch, fend_cap if sx > 0 else list(reversed(fend_cap)), fender_mat)

        # Rear Quarter Panel extending cleanly to rear corner
        q_front_y = door_r0 if has_rear_doors else door_f0 - 0.02
        if not aaa:
            _add_side_skin_with_arch(ch, q_front_y, y_bumper_r, ground_clr, belt_z + 0.01, sx, half_w, tumble, ax_r, wr, r_arch, fender_mat, stripe_mat, belt_z - 0.24, belt_z - 0.08, ny=14)
        _add_wheelhouse_arch(ch, sx * hw_max, ax_r, wr, r_arch, half_w, tumble, depth=0.39, mat_flare="MAT_Trim", flare=0.034 if aaa else 0.0)

        if not aaa:
            # Solid Airtight Rear Sail / C-D Pillar + Rear Corner Quarter Closure (NO sky holes!)
            # For hatchback: full quarter pillar closing down to y_bumper_r; for 3-box sedan: swept fastback C-pillar + rear boot flank!
            q_end_y = trunk_top_y if hatchback else (trunk_top_y - 0.65)
            q_sail = []
            for sy_t, (yb, yt) in ((0.0, (door_r0 if has_rear_doors else door_f0, trunk_top_y + 0.24)), (0.5, (rear_y + 0.52, trunk_top_y + 0.08)), (1.0, (y_bumper_r, trunk_top_y - 0.02))):
                hw_b = half_w(yb) + tumble(belt_z)
                hw_t = half_w(yt) + tumble(H - 0.02)
                q_sail.append([(sx * hw_b, yb, belt_z), (sx * hw_t, yt, H - 0.02)])
            # Build quarter window ahead of solid D/C sail!
            qw_y1 = (door_r0 - 0.02) if has_rear_doors else (door_f0 - 0.02)
            qw_y0 = max(rear_y + 0.56, trunk_top_y + 0.10) if hatchback else (trunk_top_y - 0.18)
            if qw_y1 > qw_y0 + 0.10:
                qg = []
                for s_z in (0.0, 0.5, 1.0):
                    zv = belt_z + 0.02 + (H - 0.05 - belt_z - 0.02) * s_z
                    ya = qw_y0 + (0.16 if not hatchback else 0.08) * s_z
                    row = [(sx * (half_w(y) + tumble(zv) - 0.012), y, zv) for y in (ya, (ya + qw_y1) * 0.5, qw_y1)]
                    qg.append(row if sx > 0 else list(reversed(row)))
                add_sculpted_quad_patch(ch, qg, "MAT_Glass")
            # Solid sculpted C/D-pillar fairing closing seamlessly down to rear fascia corners!
            pillar_end_y = rear_y + 0.10 if hatchback else (trunk_top_y - 0.62)
            p_patch = []
            for s_y in (0.0, 0.5, 1.0):
                yb = qw_y0 + (pillar_end_y - qw_y0) * s_y
                # Hatch: el borde superior del faldón sigue la pendiente del portón (techo -> cintura), sin alas sobre el portón.
                zt = ((H - 0.02) + (belt_z + 0.05 - (H - 0.02)) * s_y) if hatchback else (H - 0.02 - (H - belt_z) * s_y * 0.92)
                yt = trunk_top_y + (pillar_end_y - trunk_top_y) * s_y if not hatchback else (trunk_top_y + (rear_y + 0.14 - trunk_top_y) * s_y)
                p_patch.append([
                    (sx * (half_w(yb) + tumble(belt_z)), yb, belt_z - 0.02),
                    (sx * (half_w(yt) + tumble(zt)), yt, zt),
                    (sx * (half_w(yt) * 0.72), yt, zt - 0.02),
                ])
            add_sculpted_quad_patch(ch, p_patch if sx > 0 else list(reversed(p_patch)), fender_mat)

        # Rear Corner Fascia Bridge (from y_bumper_r back to rear_y around Taillights + Bumper_R seam!)
        rc_patch = []
        for s_y in (0.0, 0.5, 1.0):
            wy = y_bumper_r + (rear_y + 0.08 - y_bumper_r) * s_y
            hw_c = half_w(wy) + tumble(belt_z)
            rc_patch.append([
                (sx * hw_c, wy, z_bumper_r_seam),
                (sx * hw_c, wy, belt_z + 0.02),
                (sx * (hw_c * 0.76), rear_y + 0.06, belt_z + 0.01),
            ])
        add_sculpted_quad_patch(ch, rc_patch if sx > 0 else list(reversed(rc_patch)), fender_mat)

        # A-pillar + B-pillar (plus C-pillar frame on 4-doors)
        ap_pillars = [
            ((door_f1, belt_z), (ws_top_y + 0.02, H - 0.03), 0.048, "MAT_Frame"),
            ((door_f0, belt_z), (door_f0 - 0.02, H - 0.03), 0.056, "MAT_Frame"),
        ]
        if has_rear_doors:
            ap_pillars.append(((door_r0, belt_z), (door_r0 - 0.03, H - 0.03), 0.056, "MAT_Frame"))
        for (ya, za), (yb, zb), pw, pm in ap_pillars:
            ym, zm = (ya + yb) * 0.5, (za + zb) * 0.5
            xm = sx * (half_w(ym) + tumble(zm) - 0.018)
            ln = math.hypot(yb - ya, zb - za) + 0.03
            ang = math.atan2(zb - za, yb - ya)
            ch.add_box((0.052, ln, pw), center=(xm, ym, zm), rot=(ang, 0.0, 0.0), mat_key=pm, bevel=0.012)

    # Crowned Roof Panel + Interior Headliner + Cantrails
    roof_ys = [trunk_top_y + (ws_top_y - trunk_top_y) * (i / 6.0) for i in range(7)]
    roof_patch, headliner_patch = [], []
    for y in roof_ys:
        rt, rb = [], []
        hw_r = half_w(y) + tumble(H) + 0.01
        for c in range(7):
            u = (c / 6.0) * 2.0 - 1.0
            crown = (1.0 - u * u) * 0.036
            rt.append((u * hw_r, y, H + crown))
            rb.append((u * (hw_r - 0.045), y, H - 0.036 + crown * 0.6))
        roof_patch.append(rt)
        headliner_patch.append(list(reversed(rb)))
    add_sculpted_quad_patch(ch, roof_patch, roof_mat)
    add_sculpted_quad_patch(ch, headliner_patch, "MAT_Headliner")
    for sx in (-1.0, 1.0):
        mid_r_y = (ws_top_y + trunk_top_y) * 0.5
        ch.add_box((0.068, ws_top_y - trunk_top_y + 0.06, 0.048), center=(sx * (hw_max + tumble(H) - 0.01), mid_r_y, H - 0.012), mat_key=roof_mat, bevel=0.015)

    ch.add_box((0.042, 0.16, 0.065), center=(0.0, trunk_top_y + 0.25, H + 0.045), rot=(0.24, 0.0, 0.0), mat_key="MAT_Trim", bevel=0.014)

    if spec.get("roof_rails", False):
        for sx in (-1.0, 1.0):
            rx = sx * (hw_max + tumble(H) - 0.08)
            ch.add_box((0.035, ws_top_y - trunk_top_y - 0.22, 0.045), center=(rx, (ws_top_y + trunk_top_y) * 0.5, H + 0.055), mat_key="MAT_Chrome", bevel=0.01)
    if spec.get("expedition_rack", False):
        rack_y = (ws_top_y + trunk_top_y) * 0.5
        rack_l = ws_top_y - trunk_top_y - 0.25
        for sx in (-1.0, 1.0):
            ch.add_box((0.04, rack_l, 0.05), center=(sx * 0.58, rack_y, H + 0.09), mat_key="MAT_Trim")
        for ry in range(5):
            yy = rack_y - rack_l * 0.45 + (rack_l * 0.9) * (ry / 4.0)
            ch.add_box((1.18, 0.035, 0.032), center=(0.0, yy, H + 0.075), mat_key="MAT_Trim")
        for ox in (-0.36, -0.12, 0.12, 0.36):
            ch.add_box((0.12, 0.06, 0.055), center=(ox, ws_top_y - 0.12, H + 0.125), mat_key="MAT_Trim", bevel=0.01)
            ch.add_box((0.095, 0.015, 0.038), center=(ox, ws_top_y - 0.085, H + 0.125), mat_key="MAT_DRL_L")

    ch.add_box((W * 0.84, 0.15, 0.05), center=(0.0, cowl_y - 0.05, belt_z - 0.025), mat_key="MAT_Trim", bevel=0.01)
    for sx in (-0.28, 0.18):
        ch.add_box((0.52, 0.025, 0.018), center=(sx, cowl_y - 0.06, belt_z + 0.02), rot=(0.0, 0.0, 0.12), mat_key="MAT_Trim")

    add_sculpted_seat(ch, seat_x, seat_y, seat_z, police_accent=spec.get("police_gear", False))
    add_sculpted_seat(ch, -seat_x, seat_y, seat_z, police_accent=spec.get("police_gear", False))
    rear_seat_y = seat_y - 0.84
    ch.add_box((W * 0.72, 0.44, 0.11), center=(0.0, rear_seat_y + 0.10, seat_z + 0.18), mat_key="MAT_Seat_Fabric", bevel=0.03)
    ch.add_box((W * 0.72, 0.11, 0.56), center=(0.0, rear_seat_y - 0.13, seat_z + 0.46), rot=(-0.18, 0.0, 0.0), mat_key="MAT_Seat_Fabric", bevel=0.03)
    for hx in (-0.42, 0.42):
        ch.add_box((0.20, 0.08, 0.14), center=(hx, rear_seat_y - 0.18, seat_z + 0.78), mat_key="MAT_Seat_Fabric", bevel=0.022)
    ch.add_box((W * 0.74, abs(rear_y - (rear_seat_y - 0.20)) * 0.78, 0.04), center=(0.0, (rear_seat_y - 0.35 + rear_y) * 0.5, floor_z + 0.30), mat_key="MAT_Interior_Floor")

    dash_y = cowl_y - 0.18
    add_dashboard_and_steering(ch, hw_max - 0.16, dash_y, floor_z, seat_x, seat_y, seat_z, police_gear=spec.get("police_gear", False))

    if spec.get("prisoner_cage", False):
        cage_y = seat_y - 0.44
        z_bot_c = floor_z + 0.05
        z_top_c = H - 0.08
        ch.add_box((W * 0.72, 0.035, 0.48), center=(0.0, cage_y, z_bot_c + 0.24), mat_key="MAT_Cage_Steel", bevel=0.008)
        ch.add_box((W * 0.70, 0.032, 0.04), center=(0.0, cage_y, z_top_c), mat_key="MAT_Cage_Steel")
        ch.add_box((W * 0.70, 0.032, 0.04), center=(0.0, cage_y, z_bot_c + 0.49), mat_key="MAT_Cage_Steel")
        for bx in range(-5, 6):
            ch.add_cyl(0.011, z_top_c - (z_bot_c + 0.48), segs=8, center=(bx * 0.11, cage_y, (z_top_c + z_bot_c + 0.48) * 0.5), mat_key="MAT_Cage_Steel")

    ch.finalize("Chassis", parent=root, smooth_angle=42.0)

    # 2. WINDSHIELD (wider to sit watertight against A-pillars with zero air gap)
    ws = MeshPack(mats)
    add_curved_glass_pane(ws, cowl_y - 0.01, belt_z, ws_top_y + 0.02, H - 0.02, hw_max + tumble(belt_z) - 0.015, hw_max + tumble(H) - 0.025, crown=0.055, mat_key="MAT_Windshield")
    ws.add_box(((hw_max + tumble(H) - 0.025) * 1.96, 0.04, 0.035), center=(0.0, ws_top_y + 0.02, H - 0.025), mat_key="MAT_Frame")
    ws.finalize("Windshield", parent=root, smooth_angle=42.0)

    # 3. SEAMLESS WRAPPED SCULPTED BUMPERS (`Bumper_F`, `Bumper_R` matched EXACTLY to `y_bumper_f` / `y_bumper_r`!)
    bf = MeshPack(mats)
    bf_patch = []
    # 5 vertical height stations curving organically backward into front fenders along `y_bumper_f`!
    z_rings = (ground_clr + 0.03, ground_clr + 0.16, ground_clr + 0.34, z_bumper_f_seam - 0.06, z_bumper_f_seam)
    for zi, zv in enumerate(z_rings):
        row = []
        hw_edge = half_w(y_bumper_f) + tumble(zv)
        for c in range(13):
            u = (c / 12.0) * 2.0 - 1.0
            xx = u * hw_edge
            chin_out = 0.03 if zi == 1 else (-0.04 if zi == 0 else (-0.06 if zi == 4 else 0.0))
            t_u = abs(u) ** 2.2
            wy = (front_y + chin_out) * (1.0 - t_u) + y_bumper_f * t_u
            # Recess upper grille pocket gently inside bumper center so grille & plate never z-fight!
            if abs(u) < 0.48 and 1 <= zi <= 3:
                wy -= 0.045
            row.append((xx, wy, zv))
        bf_patch.append(row)
    add_sculpted_quad_patch(bf, bf_patch, "MAT_Body_Sec" if b_livery else "MAT_Body")
    # 3D Sculpted Front Grille Surround + Horizontal Chrome Louvers + Brand Oval sitting flush inside pocket!
    g_z0, g_z1 = ground_clr + 0.21, z_bumper_f_seam - 0.04
    bf.add_box((0.90, 0.04, g_z1 - g_z0 + 0.03), center=(0.0, front_y - 0.03, (g_z0 + g_z1) * 0.5), mat_key="MAT_Dark_Chrome", bevel=0.014)
    bf.add_uv_quad((-0.41, front_y - 0.005, g_z0), (0.41, front_y - 0.005, g_z0), (0.39, front_y - 0.02, g_z1), (-0.39, front_y - 0.02, g_z1), mat_key="MAT_Grille")
    for gi in range(3):
        gz = g_z0 + (g_z1 - g_z0) * (0.25 + 0.25 * gi)
        bf.add_box((0.80, 0.022, 0.016), center=(0.0, front_y + 0.002, gz), mat_key="MAT_Chrome", bevel=0.004)
    bf.add_cyl(0.042, 0.025, segs=16, center=(0.0, front_y + 0.006, (g_z0 + g_z1) * 0.5 + 0.025), rot=(math.pi * 0.5, 0.0, 0.0), mat_key="MAT_Chrome")
    # Lower matte black aero splitter + side fog recesses
    bf.add_box((W * 0.80, 0.16, 0.048), center=(0.0, front_y - 0.11, ground_clr + 0.022), mat_key="MAT_Trim", bevel=0.015)
    for sx in (-1.0, 1.0):
        yaw = sx * -0.35
        bf.add_box((0.20, 0.04, 0.095), center=(sx * (hw_max * 0.64), front_y - 0.12, ground_clr + 0.16), rot=(0.0, 0.0, yaw), mat_key="MAT_Trim", bevel=0.012)
        bf.add_cyl(0.030, 0.025, segs=12, center=(sx * (hw_max * 0.64), front_y - 0.105, ground_clr + 0.16), rot=(math.pi * 0.5, 0.0, yaw), mat_key="MAT_DRL_L" if sx < 0 else "MAT_DRL_R")
    _add_plate_panel(bf, front_y + 0.010, ground_clr + 0.14, +1.0)
    if spec.get("bullbar", False):
        bf.add_box((1.05, 0.075, 0.10), center=(0.0, front_y + 0.08, ground_clr + 0.24), mat_key="MAT_Trim", bevel=0.016)
        for sx in (-0.42, 0.42):
            bf.add_cyl(0.024, 0.34, segs=10, center=(sx, front_y + 0.08, ground_clr + 0.42), mat_key="MAT_Trim")
        bf.add_cyl(0.024, 0.92, segs=10, center=(0.0, front_y + 0.08, ground_clr + 0.57), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Trim")
        bf.add_cyl(0.055, 0.22, segs=12, center=(0.0, front_y + 0.075, ground_clr + 0.32), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Dark_Chrome")
    bf.finalize("Bumper_F", parent=root, smooth_angle=42.0)

    br = MeshPack(mats)
    br_patch = []
    for zv in (ground_clr + 0.04, ground_clr + 0.22, z_bumper_r_seam):
        row = []
        hw_edge = half_w(y_bumper_r) + tumble(zv)
        for c in range(13):
            u = (c / 12.0) * 2.0 - 1.0
            xx = u * hw_edge
            t_u = abs(u) ** 2.2
            wy = rear_y * (1.0 - t_u) + y_bumper_r * t_u
            row.append((xx, wy, zv))
        br_patch.append(row)
    add_sculpted_quad_patch(br, list(reversed(br_patch)), "MAT_Body_Sec" if b_livery else "MAT_Body")
    br.add_box((W * 0.74, 0.14, 0.11), center=(0.0, rear_y + 0.08, ground_clr + 0.08), mat_key="MAT_Trim", bevel=0.015)
    for sx in (-0.52, 0.52):
        br.add_cyl(0.040, 0.16, segs=14, center=(sx, rear_y + 0.04, ground_clr + 0.07), rot=(math.pi * 0.5, 0.0, 0.0), mat_key="MAT_Chrome")
        br.add_box((0.18, 0.02, 0.030), center=(sx * 1.25, rear_y + 0.02, ground_clr + 0.19), mat_key="MAT_Taillight_L" if sx < 0 else "MAT_Taillight_R")
    _add_plate_panel(br, rear_y - 0.010, ground_clr + 0.24, -1.0)
    br.finalize("Bumper_R", parent=root, smooth_angle=42.0)

    # 4. SWEPT FLUSH HEADLIGHTS & TAILLIGHTS (`Headlight_L/R`, `Taillight_L/R`)
    hl_y = front_y - 0.14
    hl_z = z_hood_nose - 0.055
    hl_x = hw_max * 0.64
    for sx, nm in ((-1.0, "Headlight_L"), (1.0, "Headlight_R")):
        hl = MeshPack(mats)
        add_headlight_cluster(hl, sx * hl_x, hl_y, hl_z, 0.34, 0.125, 0.14, left_side=(sx < 0), sweep_yaw=0.28)
        hl.finalize(nm, parent=root, smooth_angle=35.0)

    tl_y = rear_y + 0.11
    tl_z = belt_z - 0.045
    tl_x = hw_max * 0.68
    for sx, nm in ((-1.0, "Taillight_L"), (1.0, "Taillight_R")):
        tl = MeshPack(mats)
        add_taillight_cluster(tl, sx * tl_x, tl_y, tl_z, 0.35, 0.125, left_side=(sx < 0), sweep_yaw=0.24)
        tl.finalize(nm, parent=root, smooth_angle=35.0)

    # 5. SCULPTED SLOPING HOOD meeting front Grille nose & left/right Fenders cleanly!
    hood_piv = (0.0, cowl_y, belt_z - 0.01)
    hm = MeshPack(mats)
    h_patch = []
    for ri in range(7):
        t_y = ri / 6.0
        wy = cowl_y + (front_y - 0.05 - cowl_y) * t_y
        # Smooth slope directly from `belt_z` at cowl down to `z_hood_nose`!
        wz = (belt_z - 0.005) * (1.0 - t_y ** 1.15) + z_hood_nose * (t_y ** 1.15)
        hw_h = half_w(wy) - 0.145
        row = []
        for ci in range(9):
            u = (ci / 8.0) * 2.0 - 1.0
            crown = (1.0 - u * u) * 0.042 + (0.012 if abs(abs(u) - 0.45) < 0.16 else 0.0)
            row.append((u * hw_h, wy - hood_piv[1], wz + crown - hood_piv[2]))
        h_patch.append(row)
    add_sculpted_quad_patch(hm, h_patch, "MAT_Body_Sec" if b_livery else "MAT_Hood")
    hm.add_box((hw_max * 1.05, (front_y - cowl_y) * 0.72, 0.02), center=(0.0, (front_y - cowl_y) * 0.45, -0.08), rot=(-0.12, 0.0, 0.0), mat_key="MAT_Door_Trim")
    hood_obj = hm.finalize("Hood", parent=root, loc=hood_piv, smooth_angle=42.0)
    create_hinge_animation(hood_obj, "Open_Hood", "X", 54.0, open_anim=True)
    create_hinge_animation(hood_obj, "Close_Hood", "X", 54.0, open_anim=False)
    if spec.get("hood_text"):
        add_curved_decal_text(hood_obj, spec["hood_text"], spec.get("hood_text_mat", "MAT_Letter_Light"), mats, (0.0, (front_y - cowl_y) * 0.65, -0.06), (math.radians(-9.0), 0.0, math.pi), font_size=0.14)

    # 6. HINGED DOORS
    door_specs = [
        ("Door_FL", -1.0, door_f0, door_f1, True, -66.0),
        ("Door_FR", +1.0, door_f0, door_f1, True, +66.0),
    ]
    if has_rear_doors:
        door_specs.extend([
            ("Door_RL", -1.0, door_r0, door_r1, False, -64.0),
            ("Door_RR", +1.0, door_r0, door_r1, False, +64.0),
        ])
    for dname, sx, dy0, dy1, has_mir, open_ang in door_specs:
        piv_x = sx * (half_w(dy1) + tumble(belt_z) - 0.025)
        piv_y = dy1
        piv_z = (ground_clr + belt_z) * 0.5
        dm = MeshPack(mats)
        add_curved_door_panel(
            dm, dy0, dy1, ground_clr + 0.04, belt_z, H - 0.03, half_w, tumble, sx,
            "MAT_Door", stripe_mat, belt_z - 0.24, belt_z - 0.08,
            window_frame=True, has_mirror=has_mir, pivot_world=(piv_x, piv_y, piv_z),
            rake_front_dx=rake_dx,
        )
        dobj = dm.finalize(dname, parent=root, loc=(piv_x, piv_y, piv_z), smooth_angle=42.0)
        create_hinge_animation(dobj, f"Open_{dname}", "Z", open_ang, open_anim=True)
        create_hinge_animation(dobj, f"Close_{dname}", "Z", open_ang, open_anim=False)

    if spec.get("side_text"):
        for dname, sx in (("Door_FL", -1.0), ("Door_FR", 1.0)):
            dobj = bpy.data.objects[dname]
            dx_local = sx * (half_w(door_f0) + tumble(belt_z - 0.14) + 0.015) - dobj.location.x
            dy_local = (door_f0 + 0.45) - dobj.location.y
            dz_local = (belt_z - 0.16) - dobj.location.z
            rot_z = -math.pi * 0.5 if sx < 0 else math.pi * 0.5
            add_curved_decal_text(dobj, spec["side_text"], spec.get("side_text_mat", "MAT_Letter_Side"), mats, (dx_local, dy_local, dz_local), (math.pi * 0.5, 0.0, rot_z), font_size=0.11)

    # 7. TRUNK / TAILGATE (Hatchback SUV/Compact vs 3-Box Berlina Sedan!)
    if hatchback:
        tr_piv = (0.0, trunk_top_y, H - 0.03)
        tm = MeshPack(mats)
        add_curved_glass_pane(tm, rear_y + 0.14 - tr_piv[1], belt_z + 0.02 - tr_piv[2], 0.0, 0.0, half_w(rear_y + 0.14) + tumble(belt_z) - 0.16, half_w(trunk_top_y) + tumble(H) - 0.14, crown=-0.03, mat_key="MAT_Glass")
        tr_patch = []
        for wy, wz in ((rear_y + 0.04, z_bumper_r_seam), (rear_y + 0.09, belt_z - 0.08), (rear_y + 0.14, belt_z + 0.03)):
            hw_t = half_w(wy) - 0.24
            tr_patch.append([(u * hw_t, wy - tr_piv[1], wz - tr_piv[2]) for u in (-1.0, -0.5, 0.0, 0.5, 1.0)])
        add_sculpted_quad_patch(tm, list(reversed(tr_patch)), "MAT_Body_Sec" if b_livery else "MAT_Trunk")
    else:
        # True 3-box Berlina Sedan: sloped rear glass from roof (`trunk_top_y`) to boot hinge (`trunk_top_y - 0.56`) + flat sculpted trunk deck!
        boot_hinge_y = trunk_top_y - 0.54
        tr_piv = (0.0, boot_hinge_y, belt_z + 0.01)
        tm = MeshPack(mats)
        tr_patch = []
        for wy, wz in (
            (boot_hinge_y, belt_z + 0.01),
            ((boot_hinge_y + rear_y + 0.08) * 0.5, belt_z - 0.02),
            (rear_y + 0.06, belt_z - 0.06),
            (rear_y + 0.04, z_bumper_r_seam),
        ):
            hw_t = half_w(wy) - 0.22
            tr_patch.append([(u * hw_t, wy - tr_piv[1], wz - tr_piv[2]) for u in (-1.0, -0.5, 0.0, 0.5, 1.0)])
        add_sculpted_quad_patch(tm, tr_patch, "MAT_Trunk")
        ws_r = MeshPack(mats)
        add_curved_glass_pane(ws_r, boot_hinge_y, belt_z + 0.01, trunk_top_y + 0.02, H - 0.02, half_w(boot_hinge_y) + tumble(belt_z) - 0.16, half_w(trunk_top_y) + tumble(H) - 0.14, crown=0.04, mat_key="MAT_Glass")
        ws_r.finalize("RearGlass", parent=root, smooth_angle=40.0)
    tm.add_box((0.68, 0.025, 0.032), center=(0.0, rear_y + 0.06 - tr_piv[1], belt_z - 0.11 - tr_piv[2]), mat_key="MAT_Chrome", bevel=0.006)
    trunk_obj = tm.finalize("Trunk", parent=root, loc=tr_piv, smooth_angle=42.0)
    create_hinge_animation(trunk_obj, "Open_Trunk", "X", -78.0, open_anim=True)
    create_hinge_animation(trunk_obj, "Close_Trunk", "X", -78.0, open_anim=False)

    if spec.get("rear_spare", False):
        build_wheel("Seprona_SpareWheel", wr * 0.94, ww, mats, trunk_obj, (0.0, rear_y - 0.09 - tr_piv[1], belt_z - 0.14 - tr_piv[2]), left_side=True, spokes=5, twin_spokes=False, offroad=True)
        bpy.data.objects["Seprona_SpareWheel"].rotation_euler = (0.0, 0.0, math.pi * 0.5)

    if spec.get("lightbar", False):
        lb = MeshPack(mats)
        add_lightbar(lb, H + 0.025, (ws_top_y + trunk_top_y) * 0.52, width=1.24)
        lb.finalize("Lightbar", parent=root, smooth_angle=35.0)

    if spec.get("trunk_equipment", False):
        _add_trunk_equipment(root, mats, rear_y + 0.48, floor_z + 0.32)

    offroad_w = spec.get("offroad_tires", False)
    for wname, sx, ay in (("Wheel_FL", -1.0, ax_f), ("Wheel_FR", +1.0, ax_f), ("Wheel_RL", -1.0, ax_r), ("Wheel_RR", +1.0, ax_r)):
        build_wheel(wname, wr, ww, mats, root, (sx * track_x, ay, wr), left_side=(sx < 0), spokes=5, twin_spokes=not offroad_w, offroad=offroad_w)

    _create_empty("Seat_driver", (seat_x, seat_y, seat_z), root)
    _create_empty("Seat_passenger", (-seat_x, seat_y, seat_z), root)
    _create_empty("Seat_rear_left", (seat_x, rear_seat_y, seat_z - 0.03), root)
    _create_empty("Seat_rear_right", (-seat_x, rear_seat_y, seat_z - 0.03), root)
    _create_empty("DoorAnchor_FL", (-hw_max - 0.46, seat_y + 0.08, 0.0), root)
    return root


def build_van_or_ambulance(spec: dict, mats: dict) -> bpy.types.Object:
    """Build smooth-snout Sprinter/Ducato Van, UIP Furgon, or Coachbuilt UVI Ambulance."""
    root = bpy.data.objects.new("Root", None)
    bpy.context.scene.collection.objects.link(root)

    L = spec["length"]
    W = spec["width"]
    H = spec["height"]
    wr = spec["wheel_radius"]
    ww = spec["wheel_width"]
    ground_clr = 0.24
    belt_z = 1.24
    front_y = L * 0.5
    rear_y = -L * 0.5
    ax_f = front_y - 0.88
    ax_r = rear_y + 1.08
    r_arch = wr + 0.085
    hw_max = W * 0.5
    track_x = hw_max - ww * 0.48
    floor_z = 0.44
    seat_x = -0.46
    seat_y = front_y - 1.56
    seat_z = 0.46
    cowl_y = front_y - 0.78
    ws_top_y = cowl_y - 0.54
    door_f0 = cowl_y - 1.02
    door_f1 = cowl_y - 0.06
    is_amb = spec.get("is_ambulance", False)
    is_uip = spec.get("is_uip", False)

    def half_w(y):
        dy_f = front_y - y
        tf = 1.0 - max(0.0, (0.72 - dy_f) / 0.72) ** 1.9 * 0.20 if dy_f < 0.72 else 1.0
        if is_amb and y < door_f0:
            return hw_max * 1.03
        return hw_max * tf

    def tumble(z):
        if z <= belt_z:
            return -0.025 * max(0.0, 1.0 - (z - ground_clr) / 0.5)
        t = min(1.0, (z - belt_z) / max(0.1, H - belt_z))
        return -0.085 * (t ** 1.2) if not is_amb else -0.02 * t

    ch = MeshPack(mats)
    body_mat = "MAT_Body"
    stripe_mat = "MAT_Battenberg" if is_amb else ("MAT_Stripe" if spec.get("has_stripe", False) else None)

    ch.add_box((W * 0.92, L * 0.86, 0.055), center=(0.0, 0.0, floor_z - 0.025), mat_key="MAT_Interior_Floor")
    ch.add_box((W * 0.74, 0.08, 0.12), center=(0.0, front_y - 0.20, floor_z + 0.16), mat_key="MAT_Radiator")
    ch.add_box((W * 0.74, 0.08, 0.12), center=(0.0, rear_y + 0.20, floor_z + 0.16), mat_key="MAT_Radiator")

    y_bf = front_y - 0.30
    z_nose = belt_z - 0.24
    for sx in (-1.0, 1.0):
        _add_side_skin_with_arch(ch, y_bf, door_f1, ground_clr, belt_z - 0.02, sx, half_w, tumble, ax_f, wr, r_arch, body_mat, stripe_mat, belt_z - 0.26, belt_z - 0.08, ny=10, z_top_end=z_nose)
        _add_wheelhouse_arch(ch, sx * hw_max, ax_f, wr, r_arch, half_w, tumble, depth=0.38)
        if is_uip:
            _add_side_skin_with_arch(ch, door_f0, rear_y + 0.22, ground_clr, belt_z + 0.05, sx, half_w, tumble, ax_r, wr, r_arch, body_mat, "MAT_Stripe", belt_z - 0.25, belt_z - 0.10, ny=16)
            wg_y0, wg_y1 = rear_y + 0.55, door_f0 - 0.15
            ch.add_box((0.025, wg_y1 - wg_y0, 0.58), center=(sx * (hw_max + tumble(belt_z + 0.35) - 0.02), (wg_y0 + wg_y1) * 0.5, belt_z + 0.36), mat_key="MAT_Glass")
            ch.add_box((0.045, wg_y1 - wg_y0 + 0.04, 0.04), center=(sx * (hw_max + tumble(H - 0.1) - 0.01), (wg_y0 + wg_y1) * 0.5, H - 0.08), mat_key=body_mat)
            for bar_z in (belt_z + 0.18, belt_z + 0.36, belt_z + 0.54):
                ch.add_cyl(0.010, wg_y1 - wg_y0, segs=6, center=(sx * (hw_max + tumble(bar_z) + 0.02), (wg_y0 + wg_y1) * 0.5, bar_z), rot=(math.pi * 0.5, 0.0, 0.0), mat_key="MAT_Cage_Steel")
            for k in range(6):
                by = wg_y0 + (wg_y1 - wg_y0) * (k / 5.0)
                ch.add_cyl(0.010, 0.56, segs=6, center=(sx * (hw_max + tumble(belt_z + 0.36) + 0.02), by, belt_z + 0.36), mat_key="MAT_Cage_Steel")
        elif is_amb:
            _add_side_skin_with_arch(ch, door_f0, rear_y + 0.14, ground_clr, belt_z + 0.18, sx, half_w, tumble, ax_r, wr, r_arch, body_mat, "MAT_Battenberg", belt_z - 0.28, belt_z - 0.04, ny=18)
            ch.add_box((0.04, 1.35, H - belt_z - 0.24), center=(sx * (hw_max * 1.03 - 0.03), door_f0 - 0.72, (belt_z + 0.18 + H - 0.06) * 0.5), mat_key=body_mat)
            ch.add_box((0.02, 1.05, 0.58), center=(sx * (hw_max * 1.03 - 0.02), door_f0 - 1.92, belt_z + 0.50), mat_key="MAT_Glass")
            ch.add_box((0.04, 0.85, H - belt_z - 0.24), center=(sx * (hw_max * 1.03 - 0.03), rear_y + 0.54, (belt_z + 0.18 + H - 0.06) * 0.5), mat_key=body_mat)
            ch.add_box((0.02, door_f0 - rear_y - 0.28, 0.11), center=(sx * (hw_max * 1.03 + 0.005), (door_f0 + rear_y) * 0.5, belt_z + 0.22), mat_key="MAT_Equip_Red")
        else:
            _add_side_skin_with_arch(ch, door_f0, rear_y + 0.18, ground_clr, H - 0.12, sx, half_w, tumble, ax_r, wr, r_arch, body_mat, ny=18)
        _add_wheelhouse_arch(ch, sx * (hw_max * (1.03 if is_amb else 1.0)), ax_r, wr, r_arch, half_w, tumble, depth=0.38)
        ch.add_box((0.06, 0.84, 0.065), center=(sx * (hw_max - 0.14), (cowl_y + ws_top_y) * 0.5, (belt_z + H * 0.88) * 0.5), rot=(0.82, 0.0, 0.0), mat_key="MAT_Frame", bevel=0.01)
        ch.add_box((0.12, 0.16, H - floor_z), center=(sx * (hw_max * (1.01 if is_amb else 0.96)), rear_y + 0.12, (floor_z + H) * 0.5), mat_key=body_mat, bevel=0.02)

    # Smooth Aerodynamic Flush Roof & Cab Header (zero protruding duckbill visor!)
    ch.add_box((W * (0.98 if is_amb else 0.88), (ws_top_y - rear_y) + 0.08, 0.14), center=(0.0, (ws_top_y + rear_y) * 0.5, H - 0.07), mat_key="MAT_Body", bevel=0.045, segs=2)
    ch.add_box((W * 0.86, 0.30, 0.22), center=(0.0, ws_top_y - 0.04, H - 0.14), rot=(0.25, 0.0, 0.0), mat_key="MAT_Body_Sec" if is_amb else "MAT_Body", bevel=0.05)
    ch.add_box((W * 0.84, (ws_top_y - rear_y) * 0.94, 0.03), center=(0.0, (ws_top_y + rear_y) * 0.5, H - 0.14), mat_key="MAT_Headliner")

    add_sculpted_seat(ch, seat_x, seat_y, seat_z, police_accent=(is_uip or is_amb))
    add_sculpted_seat(ch, -seat_x, seat_y, seat_z, police_accent=(is_uip or is_amb))
    add_dashboard_and_steering(ch, hw_max - 0.18, cowl_y - 0.22, floor_z, seat_x, seat_y, seat_z, police_gear=is_uip)

    if is_amb:
        part_y = door_f0 - 0.14
        ch.add_box((W * 0.88, 0.06, H - floor_z - 0.15), center=(0.0, part_y, (H + floor_z) * 0.5), mat_key="MAT_Equip_MedWhite")
        ch.add_box((0.68, 0.07, 0.45), center=(0.0, part_y, belt_z + 0.35), mat_key="MAT_Glass")
        ch.add_box((0.62, 1.88, 0.14), center=(-0.16, rear_y + 1.35, floor_z + 0.44), mat_key="MAT_Equip_Red", bevel=0.025)
        ch.add_box((0.58, 1.82, 0.04), center=(-0.16, rear_y + 1.35, floor_z + 0.34), mat_key="MAT_Chrome")
        for lx in (-0.36, 0.04):
            for ly in (rear_y + 0.65, rear_y + 1.95):
                ch.add_cyl(0.025, 0.34, segs=8, center=(lx, ly, floor_z + 0.17), mat_key="MAT_Chrome")
        ch.add_box((0.36, 2.25, 1.32), center=(-hw_max + 0.22, rear_y + 1.45, floor_z + 0.68), mat_key="MAT_Equip_MedWhite", bevel=0.015)
        ch.add_box((0.28, 0.18, 0.22), center=(-hw_max + 0.44, rear_y + 1.75, floor_z + 1.05), mat_key="MAT_Equip_BlueMed", bevel=0.01)
        ch.add_uv_quad((-hw_max + 0.585, rear_y + 1.66, floor_z + 0.98), (-hw_max + 0.585, rear_y + 1.84, floor_z + 0.98), (-hw_max + 0.585, rear_y + 1.84, floor_z + 1.13), (-hw_max + 0.585, rear_y + 1.66, floor_z + 1.13), mat_key="MAT_ECG_Screen")
        for oy in (rear_y + 1.10, rear_y + 1.26):
            ch.add_cyl(0.072, 0.62, segs=12, center=(-hw_max + 0.48, oy, floor_z + 0.45), mat_key="MAT_Reflective")
        ch.add_box((0.42, 1.55, 0.34), center=(hw_max - 0.25, rear_y + 1.45, floor_z + 0.19), mat_key="MAT_Equip_BlueMed", bevel=0.02)
        ch.add_box((W * 0.98, 0.20, 0.24), center=(0.0, rear_y + 0.12, H - 0.12), mat_key="MAT_Body", bevel=0.02)
    elif is_uip:
        for sx in (-1.0, 1.0):
            ch.add_box((0.42, 2.15, 0.10), center=(sx * (hw_max - 0.28), rear_y + 1.35, floor_z + 0.44), mat_key="MAT_Seat_Fabric", bevel=0.02)
            ch.add_box((0.08, 2.15, 0.52), center=(sx * (hw_max - 0.12), rear_y + 1.35, floor_z + 0.72), mat_key="MAT_Seat_Fabric", bevel=0.02)
            ch.add_box((0.14, L * 0.62, 0.05), center=(sx * (hw_max + 0.04), -0.1, ground_clr + 0.05), mat_key="MAT_DiamondPlate", bevel=0.008)

    ch.finalize("Chassis", parent=root, smooth_angle=42.0)

    ws = MeshPack(mats)
    add_curved_glass_pane(ws, cowl_y - 0.01, belt_z - 0.02, ws_top_y + 0.02, H - 0.20, hw_max - 0.13, hw_max - 0.15, crown=0.05, mat_key="MAT_Windshield")
    if is_uip:
        for bar_i in range(6):
            bz = belt_z + 0.06 + bar_i * 0.115
            by = cowl_y + (ws_top_y - cowl_y) * (bar_i / 6.0) + 0.05
            ws.add_cyl(0.010, W * 0.76, segs=6, center=(0.0, by, bz), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Cage_Steel")
        for vx in (-0.65, -0.32, 0.0, 0.32, 0.65):
            ws.add_cyl(0.011, 0.78, segs=6, center=(vx, (cowl_y + ws_top_y) * 0.5 + 0.045, (belt_z + H - 0.20) * 0.5), rot=(0.76, 0.0, 0.0), mat_key="MAT_Cage_Steel")
    ws.finalize("Windshield", parent=root, smooth_angle=40.0)

    bf = MeshPack(mats)
    bf_patch = []
    for zi, zv in enumerate((ground_clr + 0.04, ground_clr + 0.22, z_nose)):
        row = []
        hw_e = half_w(y_bf) + tumble(zv)
        for c in range(13):
            u = (c / 12.0) * 2.0 - 1.0
            xx = u * hw_e
            t_u = abs(u) ** 2.1
            wy = front_y * (1.0 - t_u) + y_bf * t_u
            if abs(u) < 0.52 and zi >= 1:
                wy -= 0.04
            row.append((xx, wy, zv))
        bf_patch.append(row)
    add_sculpted_quad_patch(bf, bf_patch, "MAT_Trim" if not is_uip else "MAT_Cage_Steel")
    bf.add_uv_quad((-0.48, front_y - 0.005, ground_clr + 0.22), (0.48, front_y - 0.005, ground_clr + 0.22), (0.46, front_y - 0.018, z_nose - 0.03), (-0.46, front_y - 0.018, z_nose - 0.03), mat_key="MAT_Grille")
    for gi in range(2):
        bf.add_box((0.92, 0.02, 0.016), center=(0.0, front_y + 0.004, ground_clr + 0.30 + gi * 0.14), mat_key="MAT_Chrome")
    _add_plate_panel(bf, front_y + 0.018, ground_clr + 0.14, +1.0)
    bf.finalize("Bumper_F", parent=root, smooth_angle=40.0)

    br = MeshPack(mats)
    br.add_box((W * (1.02 if is_amb else 0.96), 0.28, 0.24), center=(0.0, rear_y + 0.10, ground_clr + 0.16), mat_key="MAT_DiamondPlate" if is_amb else "MAT_Trim", bevel=0.03)
    _add_plate_panel(br, rear_y - 0.04, ground_clr + 0.16, -1.0)
    br.finalize("Bumper_R", parent=root, smooth_angle=38.0)

    for sx, nm in ((-1.0, "Headlight_L"), (1.0, "Headlight_R")):
        hl = MeshPack(mats)
        add_headlight_cluster(hl, sx * hw_max * 0.68, front_y - 0.09, z_nose - 0.08, 0.30, 0.20, 0.15, left_side=(sx < 0), sweep_yaw=0.26)
        hl.finalize(nm, parent=root, smooth_angle=35.0)
    for sx, nm in ((-1.0, "Taillight_L"), (1.0, "Taillight_R")):
        tl = MeshPack(mats)
        add_taillight_cluster(tl, sx * hw_max * (0.86 if is_amb else 0.84), rear_y + 0.04, belt_z - 0.08, 0.14, 0.44, left_side=(sx < 0))
        tl.finalize(nm, parent=root, smooth_angle=35.0)

    hood_piv = (0.0, cowl_y, belt_z - 0.02)
    hm = MeshPack(mats)
    hp = []
    for t in (0.0, 0.33, 0.66, 1.0):
        wy = cowl_y + (front_y - 0.05 - cowl_y) * t
        wz = (belt_z - 0.02) * (1.0 - t ** 1.15) + z_nose * (t ** 1.15)
        hw_h = half_w(wy) - 0.14
        hp.append([(u * hw_h, wy - hood_piv[1], wz + (1 - u * u) * 0.03 - hood_piv[2]) for u in (-1.0, -0.5, 0.0, 0.5, 1.0)])
    add_sculpted_quad_patch(hm, hp, "MAT_Hood")
    hood_obj = hm.finalize("Hood", parent=root, loc=hood_piv, smooth_angle=42.0)
    create_hinge_animation(hood_obj, "Open_Hood", "X", 50.0, open_anim=True)
    create_hinge_animation(hood_obj, "Close_Hood", "X", 50.0, open_anim=False)

    for dname, sx, open_ang in (("Door_FL", -1.0, -68.0), ("Door_FR", +1.0, +68.0)):
        piv_x = sx * (half_w(door_f1) - 0.025)
        piv_z = (ground_clr + belt_z) * 0.5
        dm = MeshPack(mats)
        add_curved_door_panel(dm, door_f0, door_f1, ground_clr + 0.06, belt_z, H - 0.18, half_w, tumble, sx, "MAT_Door", stripe_mat, belt_z - 0.25, belt_z - 0.08, window_frame=True, has_mirror=True, pivot_world=(piv_x, door_f1, piv_z), rake_front_dx=0.38)
        dobj = dm.finalize(dname, parent=root, loc=(piv_x, door_f1, piv_z), smooth_angle=42.0)
        create_hinge_animation(dobj, f"Open_{dname}", "Z", open_ang, open_anim=True)
        create_hinge_animation(dobj, f"Close_{dname}", "Z", open_ang, open_anim=False)

    tr_piv = (hw_max * 0.78, rear_y + 0.06, floor_z + 0.85)
    tm = MeshPack(mats)
    tm.add_box((W * 0.78, 0.08, H - floor_z - 0.24), center=(-tr_piv[0], 0.0, 0.0), mat_key="MAT_Trunk", bevel=0.02)
    if is_amb:
        tm.add_uv_quad((-tr_piv[0] - W * 0.36, -0.045, -0.62), (-tr_piv[0] + W * 0.36, -0.045, -0.62), (-tr_piv[0] + W * 0.36, -0.045, -0.36), (-tr_piv[0] - W * 0.36, -0.045, -0.36), mat_key="MAT_Battenberg")
        for wx in (-0.34, 0.34):
            tm.add_box((0.52, 0.09, 0.52), center=(wx - tr_piv[0], 0.0, 0.38), mat_key="MAT_Glass")
    trunk_obj = tm.finalize("Trunk", parent=root, loc=tr_piv, smooth_angle=35.0)
    create_hinge_animation(trunk_obj, "Open_Trunk", "Z", 95.0, open_anim=True)
    create_hinge_animation(trunk_obj, "Close_Trunk", "Z", 95.0, open_anim=False)

    if is_amb or is_uip:
        lb = MeshPack(mats)
        add_lightbar(lb, H + 0.01, ws_top_y - 0.20, width=1.42)
        for sx, mled in ((-1.0, "MAT_LED_Left"), (1.0, "MAT_LED_Right")):
            lb.add_box((0.22, 0.12, 0.12), center=(sx * (hw_max - 0.18), rear_y + 0.08, H - 0.05), mat_key=mled, bevel=0.015)
        lb.finalize("Lightbar", parent=root, smooth_angle=35.0)
    if spec.get("side_text"):
        for sx in (-1.0, 1.0):
            rz = -math.pi * 0.5 if sx < 0 else math.pi * 0.5
            x_side = sx * (hw_max * (1.03 if is_amb else 1.0) + 0.016)
            add_curved_decal_text(bpy.data.objects["Chassis"], spec["side_text"], spec.get("side_text_mat", "MAT_Letter_Side"), mats, (x_side, rear_y + 1.9, belt_z + 0.45), (math.pi * 0.5, 0.0, rz), font_size=0.16)
    if spec.get("front_text"):
        add_curved_decal_text(bpy.data.objects["Chassis"], spec["front_text"], spec.get("front_text_mat", "MAT_Letter_Side"), mats, (0.0, ws_top_y - 0.14, H - 0.12), (math.radians(78.0), 0.0, math.pi), font_size=0.13)

    for wname, sx, ay in (("Wheel_FL", -1.0, ax_f), ("Wheel_FR", +1.0, ax_f), ("Wheel_RL", -1.0, ax_r), ("Wheel_RR", +1.0, ax_r)):
        build_wheel(wname, wr, ww, mats, root, (sx * track_x, ay, wr), left_side=(sx < 0), spokes=6, twin_spokes=False)

    _create_empty("Seat_driver", (seat_x, seat_y, seat_z), root)
    _create_empty("Seat_passenger", (-seat_x, seat_y, seat_z), root)
    _create_empty("DoorAnchor_FL", (-hw_max - 0.48, seat_y + 0.08, 0.0), root)
    return root


def build_truck_or_firetruck(spec: dict, mats: dict) -> bpy.types.Object:
    root = bpy.data.objects.new("Root", None)
    bpy.context.scene.collection.objects.link(root)

    is_fire = spec.get("is_firetruck", False)
    L = spec["length"]
    W = spec["width"]
    H_cab = 2.75 if is_fire else 2.80
    H_box = 2.95 if is_fire else 3.10
    wr = spec["wheel_radius"]
    ww = spec["wheel_width"]
    front_y = L * 0.5
    rear_y = -L * 0.5
    ax_f = front_y - 1.25
    ax_r = rear_y + 1.55
    hw_max = W * 0.5
    track_x = hw_max - ww * 0.52
    floor_z = 0.72
    seat_x = -0.58
    cab_rear_y = front_y - (2.85 if is_fire else 2.05)
    seat_y = front_y - 0.92
    seat_z = 0.74
    belt_z = 1.62

    def half_w(_y):
        return hw_max

    def tumble(z):
        if z <= belt_z:
            return 0.0
        return -0.05 * min(1.0, (z - belt_z) / 1.1)

    ch = MeshPack(mats)
    for sx in (-0.42, 0.42):
        ch.add_box((0.12, L * 0.92, 0.22), center=(sx, 0.0, 0.60), mat_key="MAT_Cage_Steel")
    ch.add_box((W * 0.88, front_y - cab_rear_y - 0.1, 0.06), center=(0.0, (front_y + cab_rear_y) * 0.5, floor_z - 0.02), mat_key="MAT_Interior_Floor")

    ch.add_box((W * 0.98, 0.24, belt_z - 0.55), center=(0.0, front_y - 0.12, (belt_z + 0.55) * 0.5), mat_key="MAT_Body", bevel=0.05, segs=2)
    ch.add_uv_quad((-0.78, front_y + 0.005, 0.92), (0.78, front_y + 0.005, 0.92), (0.74, front_y + 0.005, belt_z - 0.10), (-0.74, front_y + 0.005, belt_z - 0.10), mat_key="MAT_Grille")
    for gi in range(3):
        ch.add_box((1.50, 0.02, 0.022), center=(0.0, front_y + 0.006, 1.04 + gi * 0.14), mat_key="MAT_Chrome")
    ch.add_box((W * 0.92, front_y - cab_rear_y, 0.14), center=(0.0, (front_y + cab_rear_y) * 0.5, H_cab - 0.05), mat_key="MAT_Body", bevel=0.045)
    ch.add_box((W * 0.94, 0.18, H_cab - floor_z), center=(0.0, cab_rear_y + 0.09, (H_cab + floor_z) * 0.5), mat_key="MAT_Body", bevel=0.02)
    for sx in (-1.0, 1.0):
        ch.add_box((0.18, 0.48, 0.18), center=(sx * (hw_max - 0.08), seat_y - 0.02, 0.48), mat_key="MAT_DiamondPlate")
        ch.add_box((0.08, 0.10, H_cab - belt_z), center=(sx * (hw_max - 0.06), front_y - 0.12, (H_cab + belt_z) * 0.5), mat_key="MAT_Frame", bevel=0.015)

    add_sculpted_seat(ch, seat_x, seat_y, seat_z, police_accent=is_fire)
    add_sculpted_seat(ch, -seat_x, seat_y, seat_z, police_accent=is_fire)
    if is_fire:
        add_sculpted_seat(ch, seat_x, seat_y - 0.95, seat_z, police_accent=True)
        add_sculpted_seat(ch, -seat_x, seat_y - 0.95, seat_z, police_accent=True)
    add_dashboard_and_steering(ch, hw_max - 0.20, front_y - 0.24, floor_z, seat_x, seat_y, seat_z, police_gear=is_fire)

    box_y0 = rear_y + 0.12
    box_y1 = cab_rear_y - 0.08
    box_len = box_y1 - box_y0
    box_mid = (box_y0 + box_y1) * 0.5
    if is_fire:
        ch.add_box((W * 0.98, box_len, H_box - 0.72), center=(0.0, box_mid, 0.72 + (H_box - 0.72) * 0.5), mat_key="MAT_Body", bevel=0.03)
        for sx in (-1.0, 1.0):
            ch.add_box((0.025, box_len - 0.1, 0.16), center=(sx * (hw_max + 0.005), box_mid, 1.15), mat_key="MAT_Reflective")
            for bi in range(3):
                by = box_y0 + 0.68 + bi * (box_len * 0.30)
                ch.add_box((0.04, box_len * 0.24, 1.32), center=(sx * (hw_max - 0.01), by, 1.72), mat_key="MAT_Rim", bevel=0.008)
                for sl in range(6):
                    ch.add_box((0.05, box_len * 0.22, 0.015), center=(sx * (hw_max - 0.002), by, 1.22 + sl * 0.20), mat_key="MAT_Dark_Chrome")
                ch.add_cyl(0.012, box_len * 0.20, segs=6, center=(sx * (hw_max + 0.015), by, 1.12), rot=(math.pi * 0.5, 0.0, 0.0), mat_key="MAT_Chrome")
        ch.add_box((W * 0.96, 0.42, 0.12), center=(0.0, rear_y + 0.20, 0.74), mat_key="MAT_DiamondPlate")
        for gx in (-0.45, -0.15, 0.15, 0.45):
            ch.add_cyl(0.065, 0.08, segs=12, center=(gx, rear_y + 0.10, 1.35), rot=(math.pi * 0.5, 0.0, 0.0), mat_key="MAT_Chrome")
            ch.add_cyl(0.045, 0.09, segs=10, center=(gx, rear_y + 0.08, 1.65), rot=(math.pi * 0.5, 0.0, 0.0), mat_key="MAT_Dash_Gauges")
        for rx in (-0.68, -0.24):
            ch.add_box((0.045, box_len + 0.6, 0.11), center=(rx, box_mid + 0.2, H_box + 0.12), mat_key="MAT_Chrome")
        for rung in range(11):
            ch.add_cyl(0.015, 0.44, segs=8, center=(-0.46, box_y0 + 0.1 + rung * 0.36, H_box + 0.12), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Chrome")
        ch.add_cyl(0.09, 0.28, segs=12, center=(0.45, rear_y + 0.85, H_box + 0.14), mat_key="MAT_Chrome")
        ch.add_cyl(0.05, 0.48, segs=12, center=(0.45, rear_y + 0.65, H_box + 0.26), rot=(math.radians(78.0), 0.0, 0.0), mat_key="MAT_Equip_Red")
    else:
        ch.add_box((W * 0.99, box_len, H_box - 0.82), center=(0.0, box_mid, 0.82 + (H_box - 0.82) * 0.5), mat_key="MAT_Equip_MedWhite", bevel=0.025)
        for sx in (-1.0, 1.0):
            ch.add_box((0.04, box_len + 0.02, 0.06), center=(sx * (hw_max * 0.99), box_mid, H_box - 0.02), mat_key="MAT_Chrome")
            ch.add_box((0.04, box_len * 0.55, 0.16), center=(sx * (hw_max - 0.08), (ax_f + ax_r) * 0.45, 0.48), mat_key="MAT_Rim")

    ch.finalize("Chassis", parent=root, smooth_angle=35.0)

    ws = MeshPack(mats)
    add_curved_glass_pane(ws, front_y - 0.06, belt_z - 0.02, front_y - 0.12, H_cab - 0.14, hw_max - 0.14, hw_max - 0.16, crown=0.035, mat_key="MAT_Windshield")
    ws.finalize("Windshield", parent=root, smooth_angle=35.0)

    bf = MeshPack(mats)
    bf.add_box((W * 0.98, 0.34, 0.38), center=(0.0, front_y - 0.06, 0.62), mat_key="MAT_DiamondPlate" if is_fire else "MAT_Trim", bevel=0.03)
    _add_plate_panel(bf, front_y + 0.12, 0.56, +1.0)
    bf.finalize("Bumper_F", parent=root, smooth_angle=35.0)

    br = MeshPack(mats)
    br.add_box((W * 0.94, 0.16, 0.18), center=(0.0, rear_y + 0.04, 0.52), mat_key="MAT_Cage_Steel", bevel=0.02)
    _add_plate_panel(br, rear_y - 0.05, 0.52, -1.0)
    br.finalize("Bumper_R", parent=root, smooth_angle=35.0)

    for sx, nm in ((-1.0, "Headlight_L"), (1.0, "Headlight_R")):
        hl = MeshPack(mats)
        add_headlight_cluster(hl, sx * (hw_max * 0.78), front_y - 0.02, 0.88, 0.34, 0.22, 0.14, left_side=(sx < 0), sweep_yaw=0.08)
        hl.finalize(nm, parent=root, smooth_angle=35.0)
    for sx, nm in ((-1.0, "Taillight_L"), (1.0, "Taillight_R")):
        tl = MeshPack(mats)
        add_taillight_cluster(tl, sx * (hw_max * 0.82), rear_y + 0.02, 0.82, 0.34, 0.12, left_side=(sx < 0), sweep_yaw=0.05)
        tl.finalize(nm, parent=root, smooth_angle=35.0)

    cab_d_specs = [("Door_FL", -1.0, seat_y - 0.45, front_y - 0.28, True, -66.0), ("Door_FR", +1.0, seat_y - 0.45, front_y - 0.28, True, +66.0)]
    if is_fire:
        cab_d_specs.extend([
            ("Door_RL", -1.0, cab_rear_y + 0.14, seat_y - 0.48, False, -62.0),
            ("Door_RR", +1.0, cab_rear_y + 0.14, seat_y - 0.48, False, +62.0),
        ])
    for dname, sx, dy0, dy1, has_mir, oang in cab_d_specs:
        piv_x = sx * (hw_max - 0.025)
        piv_z = (floor_z + belt_z) * 0.5
        dm = MeshPack(mats)
        add_curved_door_panel(dm, dy0, dy1, 0.62, belt_z, H_cab - 0.10, half_w, tumble, sx, "MAT_Door", "MAT_Reflective" if is_fire else None, belt_z - 0.26, belt_z - 0.10, window_frame=True, has_mirror=has_mir, pivot_world=(piv_x, dy1, piv_z), rake_front_dx=0.08)
        dobj = dm.finalize(dname, parent=root, loc=(piv_x, dy1, piv_z), smooth_angle=35.0)
        create_hinge_animation(dobj, f"Open_{dname}", "Z", oang, open_anim=True)
        create_hinge_animation(dobj, f"Close_{dname}", "Z", oang, open_anim=False)

    hood_piv = (0.0, front_y - 0.14, belt_z)
    hm = MeshPack(mats)
    hm.add_box((1.56, 0.08, 0.58), center=(0.0, 0.06, -0.32), mat_key="MAT_Hood", bevel=0.02)
    hobj = hm.finalize("Hood", parent=root, loc=hood_piv, smooth_angle=35.0)
    create_hinge_animation(hobj, "Open_Hood", "X", 45.0, open_anim=True)
    create_hinge_animation(hobj, "Close_Hood", "X", 45.0, open_anim=False)

    tr_piv = (0.0, rear_y + 0.10, H_box - 0.15)
    tm = MeshPack(mats)
    tm.add_box((W * 0.78, 0.07, H_box - 1.1), center=(0.0, 0.0, -(H_box - 1.1) * 0.5), mat_key="MAT_Trunk", bevel=0.02)
    tobj = tm.finalize("Trunk", parent=root, loc=tr_piv, smooth_angle=35.0)
    create_hinge_animation(tobj, "Open_Trunk", "X", -75.0, open_anim=True)
    create_hinge_animation(tobj, "Close_Trunk", "X", -75.0, open_anim=False)

    if is_fire:
        lb = MeshPack(mats)
        add_lightbar(lb, H_cab + 0.01, front_y - 0.42, width=1.64)
        for sx, mled in ((-1.0, "MAT_LED_Left"), (1.0, "MAT_LED_Right")):
            lb.add_box((0.20, 0.12, 0.12), center=(sx * (hw_max - 0.18), rear_y + 0.12, H_box - 0.10), mat_key=mled, bevel=0.015)
        lb.finalize("Lightbar", parent=root, smooth_angle=35.0)
        for sx in (-1.0, 1.0):
            rz = -math.pi * 0.5 if sx < 0 else math.pi * 0.5
            add_curved_decal_text(bpy.data.objects["Chassis"], "BOMBEROS 112", "MAT_Letter_Light", mats, (sx * (hw_max + 0.018), box_mid, 2.52), (math.pi * 0.5, 0.0, rz), font_size=0.17)

    for wname, sx, ay, wide in (("Wheel_FL", -1.0, ax_f, 1.0), ("Wheel_FR", +1.0, ax_f, 1.0), ("Wheel_RL", -1.0, ax_r, 1.25), ("Wheel_RR", +1.0, ax_r, 1.25)):
        build_wheel(wname, wr, ww * wide, mats, root, (sx * track_x, ay, wr), left_side=(sx < 0), spokes=8, twin_spokes=False)

    _create_empty("Seat_driver", (seat_x, seat_y, seat_z), root)
    _create_empty("Seat_passenger", (-seat_x, seat_y, seat_z), root)
    _create_empty("DoorAnchor_FL", (-hw_max - 0.52, seat_y, 0.0), root)
    return root


def build_motorcycle(spec: dict, mats: dict) -> bpy.types.Object:
    root = bpy.data.objects.new("Root", None)
    bpy.context.scene.collection.objects.link(root)

    wr = 0.34
    ax_f = 0.78
    ax_r = -0.78
    seat_z = 0.42
    seat_y = -0.18

    ch = MeshPack(mats)
    ch.add_box((0.22, 0.56, 0.34), center=(0.0, 0.12, 0.38), mat_key="MAT_Dark_Chrome", bevel=0.04, segs=2)
    for sx in (-1.0, 1.0):
        ch.add_box((0.18, 0.22, 0.14), center=(sx * 0.20, 0.18, 0.36), mat_key="MAT_Rim", bevel=0.03, segs=2)
        ch.add_box((0.11, 0.34, 0.025), center=(sx * 0.19, 0.26, 0.405), mat_key="MAT_Trim", bevel=0.008)
        ch.add_cyl(0.024, 0.75, segs=10, center=(sx * 0.16, -0.22, 0.28), rot=(math.radians(82.0), 0.0, 0.0), mat_key="MAT_Chrome")
        ch.add_cyl(0.048, 0.52, segs=12, center=(sx * 0.18, -0.68, 0.39), rot=(math.radians(74.0), 0.0, 0.0), mat_key="MAT_Chrome", r_top=0.038)
        ch.add_cyl(0.015, 0.26, segs=8, center=(sx * 0.24, 0.22, 0.46), rot=(0.4, 0.0, 0.0), mat_key="MAT_Chrome")

    ch.add_box((0.22, 0.46, 0.26), center=(0.0, 0.24, 0.80), rot=(-0.18, 0.0, 0.0), mat_key="MAT_Body", bevel=0.065, segs=2)
    ch.add_box((0.25, 0.46, 0.11), center=(0.0, -0.14, 0.625), rot=(0.08, 0.0, 0.0), mat_key="MAT_Seat_Fabric", bevel=0.04, segs=2)
    for sx in (-0.11, 0.11):
        ch.add_box((0.04, 0.58, 0.07), center=(sx, -0.45, 0.35), mat_key="MAT_Dark_Chrome", bevel=0.01)
        ch.add_cyl(0.025, 0.72, segs=10, center=(sx, 0.58, 0.65), rot=(math.radians(-28.0), 0.0, 0.0), mat_key="MAT_Chrome")

    # Lofted Sleek Aero Front Touring Nose Cowl!
    nose_rings = [
        [(-0.22, 0.36, 0.72), (-0.23, 0.36, 1.02), (0.0, 0.36, 1.06), (0.23, 0.36, 1.02), (0.22, 0.36, 0.72)],
        [(-0.18, 0.62, 0.74), (-0.19, 0.62, 1.00), (0.0, 0.62, 1.03), (0.19, 0.62, 1.00), (0.18, 0.62, 0.74)],
        [(-0.11, 0.86, 0.77), (-0.11, 0.86, 0.90), (0.0, 0.88, 0.92), (0.11, 0.86, 0.90), (0.11, 0.86, 0.77)],
    ]
    ch.add_loft(nose_rings, mat_key="MAT_Body", cap_start=True, cap_end=True, closed_ring=True)
    ch.add_box((0.44, 0.30, 0.09), center=(0.0, 0.56, 0.92), rot=(0.14, 0.0, 0.0), mat_key="MAT_Stripe", bevel=0.025, segs=2)
    ch.add_uv_quad((-0.12, 0.48, 1.00), (0.12, 0.48, 1.00), (0.12, 0.52, 1.12), (-0.12, 0.52, 1.12), mat_key="MAT_Dash_Gauges")
    add_curved_glass_pane(ch, 0.64, 1.02, 0.44, 1.44, 0.21, 0.18, crown=0.06, mat_key="MAT_Windshield", rows=4, cols=5)
    ch.add_cyl(0.016, 0.46, segs=10, center=(0.0, 0.42, 1.14), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Chrome")
    for sx in (-1.0, 1.0):
        ch.add_cyl(0.021, 0.13, segs=10, center=(sx * 0.20, 0.38, 1.14), rot=(0.0, math.pi * 0.5, sx * 0.35), mat_key="MAT_Trim")
        ch.add_box((0.12, 0.09, 0.07), center=(sx * 0.28, 0.60, 0.96), mat_key="MAT_Body", bevel=0.025, segs=2)
        ch.add_box((0.08, 0.02, 0.03), center=(sx * 0.28, 0.65, 0.96), mat_key="MAT_Indicator_L" if sx < 0 else "MAT_Indicator_R")

    for sx in (-1.0, 1.0):
        ch.add_box((0.16, 0.46, 0.28), center=(sx * 0.27, -0.62, 0.62), mat_key="MAT_Body", bevel=0.04, segs=2)
        ch.add_uv_quad((sx * 0.355, -0.82, 0.67), (sx * 0.355, -0.42, 0.67), (sx * 0.355, -0.42, 0.74), (sx * 0.355, -0.82, 0.74), mat_key="MAT_Battenberg")
    ch.add_box((0.32, 0.32, 0.24), center=(0.0, -0.76, 0.84), mat_key="MAT_Body", bevel=0.04, segs=2)
    ch.add_box((0.34, 0.08, 0.07), center=(0.0, -0.92, 0.82), mat_key="MAT_Taillight_L")
    _add_plate_panel(ch, -0.95, 0.62, -1.0, width=0.24, height=0.14)
    ch.finalize("Chassis", parent=root, smooth_angle=42.0)

    for sx, nm in ((-0.08, "Headlight_L"), (0.08, "Headlight_R")):
        hl = MeshPack(mats)
        add_headlight_cluster(hl, sx, 0.86, 0.84, 0.14, 0.10, 0.08, left_side=(sx < 0), sweep_yaw=0.12)
        hl.finalize(nm, parent=root, smooth_angle=35.0)

    lb = MeshPack(mats)
    lb.add_cyl(0.022, 0.56, segs=10, center=(0.0, -0.92, 1.12), mat_key="PR_LBBase")
    lb.add_cyl(0.048, 0.16, segs=14, center=(0.0, -0.92, 1.44), mat_key="MAT_LED_Center")
    lb.add_box((0.08, 0.04, 0.06), center=(-0.15, 0.84, 0.94), mat_key="MAT_LED_Left", bevel=0.01)
    lb.add_box((0.08, 0.04, 0.06), center=(0.15, 0.84, 0.94), mat_key="MAT_LED_Right", bevel=0.01)
    lb.finalize("Lightbar", parent=root, smooth_angle=35.0)

    build_wheel("Wheel_FL", wr, 0.15, mats, root, (0.0, ax_f, wr), left_side=True, spokes=6, twin_spokes=True)
    build_wheel("Wheel_RL", wr, 0.19, mats, root, (0.0, ax_r, wr), left_side=True, spokes=6, twin_spokes=True)

    _create_empty("Seat_driver", (0.0, seat_y, seat_z), root)
    _create_empty("DoorAnchor_FL", (-0.85, seat_y, 0.0), root)
    return root
