"""Sculpted automotive mesh & hierarchy generator for Blender 4.3 -> Godot 4 GLB."""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler


def set_smooth_weighted(obj: bpy.types.Object, angle_deg: float = 42.0) -> None:
    """Apply clean polygon smooth + angle edge split normals without shading artifacts."""
    me = obj.data
    for p in me.polygons:
        p.use_smooth = True
    bm = bmesh.new()
    bm.from_mesh(me)
    thresh = math.radians(angle_deg)
    for e in bm.edges:
        if not e.is_manifold:
            e.smooth = False
        elif len(e.link_faces) == 2:
            ang = e.link_faces[0].normal.angle(e.link_faces[1].normal, 0.0)
            e.smooth = ang < thresh
        else:
            e.smooth = True
    bm.to_mesh(me)
    bm.free()
    mod = obj.modifiers.new(name="EdgeSplit", type="EDGE_SPLIT")
    mod.use_edge_angle = False
    mod.use_edge_sharp = True


def create_mesh_obj(name: str, bm: bmesh.types.BMesh, mats: list, parent=None, loc=(0.0, 0.0, 0.0), smooth_angle=42.0, recalc=True) -> bpy.types.Object:
    me = bpy.data.meshes.new(name + "_Mesh")
    if recalc:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for mat in mats:
        me.materials.append(mat)
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = Vector(loc)
    if parent is not None:
        obj.parent = parent
    set_smooth_weighted(obj, smooth_angle)
    return obj


class MeshPack:
    """Helper collecting labeled faces onto a single BMesh with clean material indices."""

    def __init__(self, mats_dict: dict):
        self.bm = bmesh.new()
        self.uv_layer = self.bm.loops.layers.uv.new("UVMap")
        self.mats_dict = mats_dict
        self.mat_list = []
        self._mat_idx = {}

    def mat_index(self, mat_key: str) -> int:
        if mat_key not in self._mat_idx:
            mat = self.mats_dict[mat_key]
            idx = len(self.mat_list)
            self.mat_list.append(mat)
            self._mat_idx[mat_key] = idx
        return self._mat_idx[mat_key]

    def finalize(self, name: str, parent=None, loc=(0.0, 0.0, 0.0), smooth_angle=42.0, recalc=True) -> bpy.types.Object:
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=0.0004)
        if recalc:
            bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        return create_mesh_obj(name, self.bm, self.mat_list, parent=parent, loc=loc, smooth_angle=smooth_angle, recalc=recalc)

    def add_box(self, size, center=(0, 0, 0), rot=(0, 0, 0), mat_key="MAT_Trim", bevel=0.0, segs=1, uvs_box=True):
        sx, sy, sz = size
        bm_tmp = bmesh.new()
        bmesh.ops.create_cube(bm_tmp, size=1.0)
        for v in bm_tmp.verts:
            v.co.x *= sx
            v.co.y *= sy
            v.co.z *= sz
        if bevel > 0.0:
            bmesh.ops.bevel(
                bm_tmp,
                geom=list(bm_tmp.edges),
                offset=min(bevel, min(sx, sy, sz) * 0.42),
                segments=segs,
                affect="EDGES",
                clamp_overlap=True,
            )
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(bm_tmp, matrix=xf, verts=bm_tmp.verts)
        m_idx = self.mat_index(mat_key)
        self._merge_tmp(bm_tmp, m_idx, uvs_box=uvs_box)
        bm_tmp.free()

    def add_cyl(self, radius, length, segs=20, center=(0, 0, 0), rot=(0, 0, 0), mat_key="MAT_Chrome", r_top=None, cap_ends=True):
        r1 = radius
        r2 = r1 if r_top is None else r_top
        bm_tmp = bmesh.new()
        bmesh.ops.create_cone(
            bm_tmp,
            cap_ends=cap_ends,
            cap_tris=False,
            segments=segs,
            radius1=r1,
            radius2=r2,
            depth=length,
        )
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(bm_tmp, matrix=xf, verts=bm_tmp.verts)
        m_idx = self.mat_index(mat_key)
        self._merge_tmp(bm_tmp, m_idx)
        bm_tmp.free()

    def add_uv_quad(self, p0, p1, p2, p3, mat_key="MAT_Plate", uv0=(0, 0), uv1=(1, 0), uv2=(1, 1), uv3=(0, 1)):
        verts = [self.bm.verts.new(Vector(p)) for p in (p0, p1, p2, p3)]
        try:
            f = self.bm.faces.new(verts)
        except ValueError:
            return
        f.material_index = self.mat_index(mat_key)
        for loop, uv in zip(f.loops, (uv0, uv1, uv2, uv3)):
            loop[self.uv_layer].uv = uv

    def add_loft(self, rings: list, mat_key="MAT_Body", cap_start=False, cap_end=False, closed_ring=False, flip=False, uv_scale=(0.5, 0.5)):
        if len(rings) < 2:
            return
        n = len(rings[0])
        m_idx = self.mat_index(mat_key)
        bm_rings = [[self.bm.verts.new(Vector(p)) for p in ring] for ring in rings]
        for i in range(len(bm_rings) - 1):
            r0 = bm_rings[i]
            r1 = bm_rings[i + 1]
            cnt = n if closed_ring else n - 1
            for j in range(cnt):
                jn = (j + 1) % n
                v0, v1, v2, v3 = r0[j], r0[jn], r1[jn], r1[j]
                quad = [v0, v3, v2, v1] if flip else [v0, v1, v2, v3]
                try:
                    f = self.bm.faces.new(quad)
                    f.material_index = m_idx
                    for loop in f.loops:
                        co = loop.vert.co
                        loop[self.uv_layer].uv = (co.y * uv_scale[0], co.z * uv_scale[1])
                except ValueError:
                    pass
        if cap_start and len(bm_rings[0]) >= 3:
            try:
                f = self.bm.faces.new(list(reversed(bm_rings[0])) if not flip else bm_rings[0])
                f.material_index = m_idx
            except ValueError:
                pass
        if cap_end and len(bm_rings[-1]) >= 3:
            try:
                f = self.bm.faces.new(bm_rings[-1] if not flip else list(reversed(bm_rings[-1])))
                f.material_index = m_idx
            except ValueError:
                pass

    def _merge_tmp(self, bm_tmp, m_idx, uvs_box=True):
        vmap = {}
        for v in bm_tmp.verts:
            vmap[v] = self.bm.verts.new(v.co)
        for f in bm_tmp.faces:
            try:
                nf = self.bm.faces.new([vmap[v] for v in f.verts])
                nf.material_index = m_idx
                if uvs_box:
                    n = f.normal
                    an = (abs(n.x), abs(n.y), abs(n.z))
                    for loop in nf.loops:
                        c = loop.vert.co
                        if an[2] >= an[0] and an[2] >= an[1]:
                            loop[self.uv_layer].uv = (c.x * 0.5 + 0.5, c.y * 0.5 + 0.5)
                        elif an[0] >= an[1]:
                            loop[self.uv_layer].uv = (c.y * 0.5 + 0.5, c.z * 0.5 + 0.5)
                        else:
                            loop[self.uv_layer].uv = (c.x * 0.5 + 0.5, c.z * 0.5 + 0.5)
            except ValueError:
                pass


def add_sculpted_quad_patch(mp: MeshPack, grid_pts: list, mat_key: str, normalized_uv: bool = False):
    """Add an MxN structured quad grid patch (`grid_pts[row][col] = (x,y,z)`)."""
    rows = len(grid_pts)
    cols = len(grid_pts[0])
    m_i = mp.mat_index(mat_key)
    vgrid = [[mp.bm.verts.new(Vector(grid_pts[r][c])) for c in range(cols)] for r in range(rows)]
    for r in range(rows - 1):
        for c in range(cols - 1):
            try:
                f = mp.bm.faces.new([vgrid[r][c], vgrid[r][c + 1], vgrid[r + 1][c + 1], vgrid[r + 1][c]])
                f.material_index = m_i
                if normalized_uv:
                    uvs = (
                        (c / max(1, cols - 1), r / max(1, rows - 1)),
                        ((c + 1) / max(1, cols - 1), r / max(1, rows - 1)),
                        ((c + 1) / max(1, cols - 1), (r + 1) / max(1, rows - 1)),
                        (c / max(1, cols - 1), (r + 1) / max(1, rows - 1)),
                    )
                    for loop, uv in zip(f.loops, uvs):
                        loop[mp.uv_layer].uv = uv
                else:
                    for loop in f.loops:
                        co = loop.vert.co
                        loop[mp.uv_layer].uv = (co.y * 0.55 + 0.5, co.z * 0.55 + 0.5)
            except ValueError:
                pass


def build_wheel(name: str, wheel_radius: float, tire_width: float, mats: dict, parent, loc, left_side: bool, spokes: int = 5, twin_spokes: bool = True, offroad: bool = False, brake_caliper_pos_angle: float = 0.35, tire_segs: int = 44) -> bpy.types.Object:
    """Build sculpted AAA tire + clean alloy multi-spoke rim + drilled rotor + caliper."""
    mp = MeshPack(mats)
    segs = tire_segs
    r_out = wheel_radius
    r_rim = r_out * (0.58 if offroad else 0.68)
    hw = tire_width * 0.5
    sign = -1.0 if left_side else 1.0

    r_shoulder = r_out - (0.028 if offroad else 0.018)
    hw_tread = hw * (0.88 if offroad else 0.86)
    hw_bulge = hw * (1.03 if offroad else 1.00)
    r_mid = (r_out + r_rim) * 0.5

    prof = [
        (-sign * hw * 0.78, r_rim * 0.98, "MAT_TireSide"),
        (-sign * hw_bulge, r_mid, "MAT_TireSide"),
        (-sign * hw_tread, r_shoulder, "MAT_Tire"),
        (-sign * hw_tread * 0.45, r_out, "MAT_Tire"),
        (sign * hw_tread * 0.45, r_out, "MAT_Tire"),
        (sign * hw_tread, r_shoulder, "MAT_Tire"),
        (sign * hw_bulge, r_mid, "MAT_TireSide"),
        (sign * hw * 0.78, r_rim * 0.98, "MAT_TireSide"),
    ]
    for p_idx in range(len(prof) - 1):
        x0, r0, m0 = prof[p_idx]
        x1, r1, m1 = prof[p_idx + 1]
        use_mat = "MAT_Tire" if (m0 == "MAT_Tire" and m1 == "MAT_Tire") else "MAT_TireSide"
        m_i = mp.mat_index(use_mat)
        ring_verts = []
        for s in range(segs):
            th = (s / segs) * 2.0 * math.pi
            cy, cz = math.cos(th), math.sin(th)
            v0 = mp.bm.verts.new(Vector((x0, cy * r0, cz * r0)))
            v1 = mp.bm.verts.new(Vector((x1, cy * r1, cz * r1)))
            ring_verts.append((v0, v1))
        for s in range(segs):
            sn = (s + 1) % segs
            a0, a1 = ring_verts[s]
            b0, b1 = ring_verts[sn]
            quad = [a0, a1, b1, b0] if left_side else [a0, b0, b1, a1]
            f = mp.bm.faces.new(quad)
            f.material_index = m_i
            for loop in f.loops:
                uu = (loop.vert.co.x / max(hw, 0.05)) * 0.5 + 0.5
                ang = math.atan2(loop.vert.co.z, loop.vert.co.y)
                vv = (ang / (2.0 * math.pi)) * 4.0
                loop[mp.uv_layer].uv = (uu, vv)

    if offroad:
        for s in range(22):
            th = (s / 22.0) * 2.0 * math.pi
            cy, cz = math.cos(th), math.sin(th)
            mp.add_box(
                (tire_width * 0.86, 0.036, 0.018),
                center=(0.0, cy * (r_out + 0.004), cz * (r_out + 0.004)),
                rot=(th + math.pi * 0.5, 0.0, 0.0),
                mat_key="MAT_TireSide",
            )

    for x0, r0, x1, r1, mk in [
        (-sign * hw * 0.72, r_rim * 0.86, sign * hw * 0.72, r_rim * 0.86, "MAT_Dark_Chrome"),
        (sign * hw * 0.72, r_rim * 0.86, sign * hw * 0.76, r_rim * 0.99, "MAT_Rim"),
        (sign * hw * 0.76, r_rim * 0.99, sign * hw * 0.68, r_rim * 0.99, "MAT_Rim"),
        (sign * hw * 0.68, r_rim * 0.99, sign * hw * 0.55, r_rim * 0.91, "MAT_Rim"),
    ]:
        m_i = mp.mat_index(mk)
        rv = []
        for s in range(segs):
            th = (s / segs) * 2.0 * math.pi
            cy, cz = math.cos(th), math.sin(th)
            rv.append((mp.bm.verts.new(Vector((x0, cy * r0, cz * r0))), mp.bm.verts.new(Vector((x1, cy * r1, cz * r1)))))
        for s in range(segs):
            sn = (s + 1) % segs
            a0, a1 = rv[s]
            b0, b1 = rv[sn]
            f = mp.bm.faces.new([a0, a1, b1, b0] if not left_side else [a0, b0, b1, a1])
            f.material_index = m_i

    hub_x = sign * hw * 0.58
    mp.add_cyl(r_rim * 0.25, tire_width * 0.22, segs=12, center=(hub_x * 0.88, 0.0, 0.0), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Rim")
    mp.add_cyl(r_rim * 0.12, 0.025, segs=10, center=(hub_x + sign * 0.015, 0.0, 0.0), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Dark_Chrome")
    spoke_len = r_rim * 0.72
    spoke_w = 0.023 if twin_spokes else 0.036
    for s in range(spokes):
        base_a = (s / spokes) * 2.0 * math.pi
        offsets = (-0.09, 0.09) if twin_spokes else (0.0,)
        for da in offsets:
            th = base_a + da
            mid_r = r_rim * 0.56
            cy, cz = math.cos(th), math.sin(th)
            tilt = sign * 0.09
            mp.add_box(
                (0.022, spoke_len, spoke_w),
                center=(hub_x + sign * 0.008, cy * mid_r, cz * mid_r),
                rot=(th, tilt * (-cz), 0.0),
                mat_key="MAT_Rim",
                bevel=0.0,
            )
    for k in range(5):
        la = (k / 5.0) * 2.0 * math.pi
        mp.add_cyl(0.009, 0.024, segs=6, center=(hub_x + sign * 0.012, math.cos(la) * r_rim * 0.18, math.sin(la) * r_rim * 0.18), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Chrome")

    disc_x = sign * hw * 0.14
    r_disc = r_rim * 0.73
    m_disc = mp.mat_index("MAT_Brake_Disc")
    for s_side in (-0.011, 0.011):
        cx_verts = [mp.bm.verts.new(Vector((disc_x + s_side, math.cos((i / 28.0) * 2.0 * math.pi) * r_disc, math.sin((i / 28.0) * 2.0 * math.pi) * r_disc))) for i in range(28)]
        f = mp.bm.faces.new(cx_verts if (s_side > 0) else list(reversed(cx_verts)))
        f.material_index = m_disc
        for loop in f.loops:
            c = loop.vert.co
            loop[mp.uv_layer].uv = (c.y / (2.0 * r_disc) + 0.5, c.z / (2.0 * r_disc) + 0.5)
    cal_r = r_disc * 0.88
    mp.add_box(
        (0.068, 0.085, 0.135),
        center=(disc_x + sign * 0.005, math.cos(brake_caliper_pos_angle) * cal_r, math.sin(brake_caliper_pos_angle) * cal_r),
        rot=(brake_caliper_pos_angle, 0.0, 0.0),
        mat_key="MAT_Brake_Caliper",
        bevel=0.012,
    )
    return mp.finalize(name, parent=parent, loc=loc, smooth_angle=34.0)


def add_curved_door_panel(mp: MeshPack, y0: float, y1: float, z_bot: float, z_belt: float, z_roof: float, half_w_fn, x_tumble_fn, side_sign: float, mat_lower: str, mat_stripe: str = None, stripe_z0=0.0, stripe_z1=0.0, window_frame=True, has_mirror=False, mat_frame="MAT_Frame", mat_glass="MAT_Glass", pivot_world=(0, 0, 0), rake_front_dx: float = 0.28):
    px, py, pz = pivot_world
    n_y = 7
    ys = [y0 + (y1 - y0) * (i / (n_y - 1)) for i in range(n_y)]

    z_stops = [z_bot, z_bot + 0.11]
    if mat_stripe and stripe_z0 > z_bot + 0.12 and stripe_z1 < z_belt - 0.03:
        z_stops.extend([stripe_z0, stripe_z1])
    z_stops.extend([(z_bot + z_belt) * 0.56 if len(z_stops) == 2 else (stripe_z1 + z_belt) * 0.5, z_belt])
    z_clean = []
    for zv in z_stops:
        if not z_clean or zv - z_clean[-1] > 0.025:
            z_clean.append(zv)

    def pt_at(y, z, x_off=0.0):
        hw = half_w_fn(y) + x_tumble_fn(z) + x_off
        return (side_sign * hw - px, y - py, z - pz)

    for zi in range(len(z_clean) - 1):
        za, zb = z_clean[zi], z_clean[zi + 1]
        is_str = bool(mat_stripe and abs((za + zb) * 0.5 - (stripe_z0 + stripe_z1) * 0.5) < (stripe_z1 - stripe_z0) * 0.45)
        use_mat = mat_stripe if is_str else mat_lower
        patch = []
        for zv in (za, zb):
            row = [pt_at(y, zv, 0.0) for y in ys]
            patch.append(row if side_sign > 0 else list(reversed(row)))
        add_sculpted_quad_patch(mp, patch, use_mat, normalized_uv=is_str)

    # Bottom black rocker molding on lower doors & shut seals
    in_thick = -0.055
    for y_edge, flip_edge in ((y0, True), (y1, False)):
        ring = [[pt_at(y_edge, z, 0.0), pt_at(y_edge, z, in_thick)] for z in z_clean]
        if side_sign < 0:
            ring = [list(reversed(r)) for r in ring]
        if flip_edge:
            ring = list(reversed(ring))
        add_sculpted_quad_patch(mp, ring, "MAT_Door_Trim")

    card = [[pt_at(y, z, in_thick + 0.01) for y in ys] for z in (z_bot + 0.05, (z_bot + z_belt) * 0.55, z_belt - 0.02)]
    if side_sign > 0:
        card = [list(reversed(r)) for r in card]
    add_sculpted_quad_patch(mp, card, "MAT_Interior_Trim")

    y_mid = (y0 + y1) * 0.5
    z_arm = z_bot + (z_belt - z_bot) * 0.58
    arm_x = side_sign * (half_w_fn(y_mid) + x_tumble_fn(z_arm) + in_thick - 0.025) - px
    mp.add_box((0.06, abs(y1 - y0) * 0.48, 0.05), center=(arm_x, y_mid - py, z_arm - pz), mat_key="MAT_Interior_Trim", bevel=0.012)

    y_handle = y0 + (y1 - y0) * 0.22
    z_handle = z_belt - 0.095
    hx = side_sign * (half_w_fn(y_handle) + x_tumble_fn(z_handle) + 0.012) - px
    mp.add_box((0.022, 0.16, 0.036), center=(hx, y_handle - py, z_handle - pz), mat_key="MAT_Chrome", bevel=0.008)

    if window_frame and z_roof > z_belt + 0.14:
        y_top_f = y1 - rake_front_dx if has_mirror else y1 - 0.03
        y_top_r = y0 + 0.03
        gl_patch = []
        for s_z in (0.0, 0.5, 1.0):
            zv = z_belt + (z_roof - z_belt) * s_z
            ya = (y0 + 0.03) + (y_top_r - (y0 + 0.03)) * s_z
            yb = (y1 - 0.02) + (y_top_f - (y1 - 0.02)) * s_z
            row = [pt_at(ya + (yb - ya) * s_y, zv, -0.012) for s_y in (0.0, 0.5, 1.0)]
            gl_patch.append(row if side_sign > 0 else list(reversed(row)))
        add_sculpted_quad_patch(mp, gl_patch, mat_glass)

        posts = [
            ((y1 - 0.01, z_belt), (y_top_f, z_roof)),
            ((y_top_f, z_roof), (y_top_r, z_roof)),
            ((y_top_r, z_roof), (y0 + 0.01, z_belt)),
            ((y0 + 0.01, z_belt), (y1 - 0.01, z_belt)),
        ]
        for (ya, za), (yb, zb) in posts:
            ym, zm = (ya + yb) * 0.5, (za + zb) * 0.5
            xm = side_sign * (half_w_fn(ym) + x_tumble_fn(zm) - 0.008) - px
            length = math.hypot(yb - ya, zb - za) + 0.025
            ang_x = math.atan2(zb - za, yb - ya)
            mp.add_box((0.032, length, 0.038), center=(xm, ym - py, zm - pz), rot=(ang_x, 0.0, 0.0), mat_key=mat_frame, bevel=0.006)

    if has_mirror:
        ym = y1 - 0.14
        zm = z_belt + 0.05
        xm_base = side_sign * (half_w_fn(ym) + x_tumble_fn(zm)) - px
        mp.add_box((0.085, 0.045, 0.030), center=(xm_base + side_sign * 0.038, ym - py, zm - pz), rot=(0.0, side_sign * -0.18, 0.0), mat_key="MAT_Frame", bevel=0.006)
        mh_x = xm_base + side_sign * 0.105
        mh_y = ym - 0.028 - py
        mh_z = zm + 0.024 - pz
        mp.add_box((0.145, 0.082, 0.088), center=(mh_x, mh_y, mh_z), rot=(0.0, 0.0, side_sign * -0.16), mat_key=mat_lower, bevel=0.022, segs=2)
        mp.add_box((0.12, 0.010, 0.068), center=(mh_x, mh_y - 0.040, mh_z), rot=(0.0, 0.0, side_sign * -0.16), mat_key="MAT_Chrome")
        mp.add_box((0.105, 0.014, 0.013), center=(mh_x + side_sign * 0.01, mh_y + 0.038, mh_z), mat_key="MAT_Indicator_L" if side_sign < 0 else "MAT_Indicator_R")


def add_curved_glass_pane(mp: MeshPack, y_bot: float, z_bot: float, y_top: float, z_top: float, half_w_bot: float, half_w_top: float, crown: float = 0.05, mat_key: str = "MAT_Windshield", rows=5, cols=7):
    patch = []
    for r in range(rows):
        t_z = r / (rows - 1)
        yy = y_bot + (y_top - y_bot) * t_z
        zz = z_bot + (z_top - z_bot) * t_z
        hw = half_w_bot + (half_w_top - half_w_bot) * t_z
        row = []
        for c in range(cols):
            u = (c / (cols - 1)) * 2.0 - 1.0
            xx = u * hw
            bow = (1.0 - u * u) * crown * math.sin(max(0.15, math.pi * (0.2 + 0.6 * t_z)))
            dy_bow = bow * (1.0 if y_bot > y_top else -1.0)
            row.append((xx, yy + dy_bow, zz + bow * 0.22))
        patch.append(row if y_bot > y_top else list(reversed(row)))
    add_sculpted_quad_patch(mp, patch, mat_key)


def add_headlight_cluster(mp: MeshPack, cx: float, cy: float, cz: float, width: float, height: float, depth: float, left_side: bool, sweep_yaw: float = 0.24):
    """Flush swept automotive Bi-LED headlight cluster angled organically along fender nose corner."""
    sign = -1.0 if left_side else 1.0
    m_main = "MAT_Headlight_L" if left_side else "MAT_Headlight_R"
    m_drl = "MAT_DRL_L" if left_side else "MAT_DRL_R"
    m_ind = "MAT_Indicator_L" if left_side else "MAT_Indicator_R"
    yaw = sign * -sweep_yaw

    mp.add_box((width, depth, height), center=(cx, cy - depth * 0.38, cz), rot=(0.0, 0.0, yaw), mat_key="MAT_Dark_Chrome", bevel=0.015, segs=2)
    for ox in (-width * 0.22, width * 0.22):
        # Rotated projector offset along cluster yaw
        ox_w = ox * math.cos(yaw)
        oy_w = ox * math.sin(yaw)
        mp.add_cyl(height * 0.29, depth * 0.32, segs=10, center=(cx + ox_w, cy + oy_w - 0.01, cz + 0.005), rot=(math.pi * 0.5, 0.0, yaw), mat_key="MAT_Chrome")
        mp.add_cyl(height * 0.20, 0.022, segs=10, center=(cx + ox_w, cy + oy_w + 0.004, cz + 0.005), rot=(math.pi * 0.5, 0.0, yaw), mat_key=m_main)
    mp.add_box((width * 0.88, 0.022, 0.018), center=(cx, cy + 0.012, cz - height * 0.36), rot=(0.0, 0.0, yaw), mat_key=m_drl, bevel=0.004)
    mp.add_box((width * 0.36, 0.02, 0.018), center=(cx + sign * width * 0.24, cy - 0.01, cz + height * 0.34), rot=(0.0, 0.0, yaw), mat_key=m_ind)
    mp.add_box((width * 0.99, 0.018, height * 0.96), center=(cx, cy + 0.016, cz), rot=(0.0, 0.0, yaw), mat_key="MAT_Glass_Lamp", bevel=0.008)


def add_taillight_cluster(mp: MeshPack, cx: float, cy: float, cz: float, width: float, height: float, left_side: bool, sweep_yaw: float = 0.20):
    sign = -1.0 if left_side else 1.0
    m_tail = "MAT_Taillight_L" if left_side else "MAT_Taillight_R"
    m_ind = "MAT_Indicator_L" if left_side else "MAT_Indicator_R"
    yaw = sign * sweep_yaw
    mp.add_box((width, 0.07, height), center=(cx, cy + 0.022, cz), rot=(0.0, 0.0, yaw), mat_key="MAT_Dark_Chrome", bevel=0.012)
    mp.add_box((width * 0.86, 0.024, height * 0.44), center=(cx, cy - 0.004, cz + height * 0.14), rot=(0.0, 0.0, yaw), mat_key=m_tail, bevel=0.005)
    mp.add_box((width * 0.52, 0.022, 0.022), center=(cx, cy - 0.005, cz - height * 0.22), rot=(0.0, 0.0, yaw), mat_key=m_ind, bevel=0.003)
    mp.add_box((width * 0.26, 0.022, 0.022), center=(cx - sign * width * 0.24, cy - 0.005, cz - height * 0.22), rot=(0.0, 0.0, yaw), mat_key="MAT_Letter_Light", bevel=0.003)
    mp.add_box((width * 0.98, 0.015, height * 0.96), center=(cx, cy - 0.012, cz), rot=(0.0, 0.0, yaw), mat_key="MAT_Glass_Lamp", bevel=0.006)


def add_lightbar(mp: MeshPack, roof_z: float, roof_y: float, width: float = 1.24):
    bz = roof_z + 0.048
    for sx in (-1.0, 1.0):
        mp.add_box((0.08, 0.15, 0.045), center=(sx * width * 0.38, roof_y, roof_z + 0.018), mat_key="PR_LBBase", bevel=0.008)
    mp.add_box((width * 0.22, 0.26, 0.062), center=(0.0, roof_y, bz), mat_key="PR_LBBase", bevel=0.012)
    wing_w = width * 0.38
    mp.add_box((wing_w, 0.27, 0.056), center=(-width * 0.31, roof_y, bz), mat_key="MAT_LED_Left", bevel=0.018, segs=2)
    mp.add_box((wing_w, 0.27, 0.056), center=(width * 0.31, roof_y, bz), mat_key="MAT_LED_Right", bevel=0.018, segs=2)
    mp.add_box((width * 0.18, 0.275, 0.050), center=(0.0, roof_y, bz), mat_key="MAT_LED_Center", bevel=0.010)
    for sx in (-1.0, 1.0):
        mp.add_box((0.04, 0.25, 0.058), center=(sx * width * 0.505, roof_y, bz), mat_key="MAT_Trim", bevel=0.012)


def add_curved_decal_text(parent_obj, text: str, mat_key: str, mats: dict, loc, rot, font_size: float = 0.12, extrude: float = 0.0, align_x="CENTER"):
    bpy.ops.object.text_add(location=loc, rotation=rot)
    txt_obj = bpy.context.active_object
    txt_obj.data.body = text
    txt_obj.data.size = font_size
    txt_obj.data.align_x = align_x
    txt_obj.data.align_y = "CENTER"
    txt_obj.data.extrude = extrude
    txt_obj.data.resolution_u = 2
    for fpath in (r"C:\Windows\Fonts\arialbd.ttf", r"C:\Windows\Fonts\seguisb.ttf"):
        try:
            fnt = bpy.data.fonts.load(fpath)
            txt_obj.data.font = fnt
            break
        except Exception:
            pass
    bpy.context.view_layer.objects.active = txt_obj
    bpy.ops.object.convert(target="MESH")
    txt_obj.data.materials.append(mats[mat_key])
    txt_obj.parent = parent_obj
    txt_obj.name = f"Decal_{text[:10]}"
    return txt_obj


def create_hinge_animation(obj: bpy.types.Object, action_name: str, axis: str, angle_deg: float, open_anim: bool = True):
    act = bpy.data.actions.new(name=f"{action_name}_{obj.name}")
    obj.animation_data_create()
    obj.animation_data.action = act
    obj.rotation_mode = "QUATERNION"

    fcs = [act.fcurves.new(data_path="rotation_quaternion", index=i) for i in range(4)]
    ax_vec = Vector((1, 0, 0)) if axis == "X" else (Vector((0, 1, 0)) if axis == "Y" else Vector((0, 0, 1)))
    target_rad = math.radians(angle_deg)

    for fr in range(1, 25):
        t = (fr - 1) / 23.0
        eased = t * t * (3.0 - 2.0 * t)
        frac = eased if open_anim else (1.0 - eased)
        q = Matrix.Rotation(target_rad * frac, 4, ax_vec).to_quaternion()
        for idx_q in range(4):
            kp = fcs[idx_q].keyframe_points.insert(fr, q[idx_q], options={"FAST"})
            kp.interpolation = "LINEAR"
    obj.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
    return act


def add_sculpted_seat(mp: MeshPack, seat_x: float, seat_y: float, seat_z: float, police_accent: bool = False):
    cushion_top = seat_z + 0.232
    for sx in (-0.16, 0.16):
        mp.add_box((0.03, 0.42, 0.055), center=(seat_x + sx, seat_y + 0.08, cushion_top - 0.08), mat_key="MAT_Cage_Steel")
    mp.add_box((0.44, 0.42, 0.085), center=(seat_x, seat_y + 0.11, cushion_top - 0.045), rot=(0.06, 0.0, 0.0), mat_key="MAT_Seat_Fabric", bevel=0.025, segs=2)
    for sx in (-0.21, 0.21):
        mp.add_box((0.08, 0.39, 0.095), center=(seat_x + sx, seat_y + 0.11, cushion_top - 0.025), rot=(0.06, 0.0, 0.0), mat_key="MAT_Seat_Fabric", bevel=0.020)
    back_y = seat_y - 0.145
    mp.add_box((0.42, 0.09, 0.56), center=(seat_x, back_y, cushion_top + 0.26), rot=(-0.18, 0.0, 0.0), mat_key="MAT_Seat_Fabric", bevel=0.028, segs=2)
    for sx in (-0.20, 0.20):
        mp.add_box((0.085, 0.115, 0.52), center=(seat_x + sx, back_y + 0.015, cushion_top + 0.25), rot=(-0.18, 0.0, 0.0), mat_key="MAT_Seat_Accent" if police_accent else "MAT_Seat_Fabric", bevel=0.024)
    for sx in (-0.06, 0.06):
        mp.add_cyl(0.010, 0.12, segs=8, center=(seat_x + sx, back_y - 0.04, cushion_top + 0.58), rot=(-0.15, 0.0, 0.0), mat_key="MAT_Chrome")
    mp.add_box((0.20, 0.085, 0.16), center=(seat_x, back_y - 0.05, cushion_top + 0.68), rot=(-0.12, 0.0, 0.0), mat_key="MAT_Seat_Fabric", bevel=0.025, segs=2)


def _steering_only(mp, dash_y, seat_x, seat_y, seat_z):
    sw_y = seat_y + 0.56
    sw_z = seat_z + 0.76
    sw_r = 0.165
    mp.add_cyl(0.038, 0.26, segs=12, center=(seat_x, (sw_y + dash_y) * 0.5, sw_z + 0.02), rot=(math.radians(66.0), 0.0, 0.0), mat_key="MAT_Interior_Trim")
    tilt = math.radians(-24.0)
    tilt_m = Matrix.Rotation(tilt, 4, (1, 0, 0))
    # aro: toro continuo (forro de cuero en los laterales)
    nu, nv, rim_r_tube = 32, 8, 0.016
    u_ax, w_ax, n_ax = Vector((1, 0, 0)), tilt_m @ Vector((0, 0, 1)), tilt_m @ Vector((0, 1, 0))
    ctr = Vector((seat_x, sw_y, sw_z))
    rings = []
    for i in range(nu + 1):
        t = 2.0 * math.pi * i / nu
        rad = math.cos(t) * u_ax + math.sin(t) * w_ax
        rr = rim_r_tube * (1.0 + 0.18 * abs(math.cos(t)))
        rings.append([tuple(ctr + (sw_r + rr * math.cos(2 * math.pi * j / nv)) * rad + rr * 1.15 * math.sin(2 * math.pi * j / nv) * n_ax) for j in range(nv)])
    mp.add_loft(rings, mat_key="MAT_Interior_Trim", closed_ring=True)
    # buje del airbag: almohadilla redondeada
    pad = []
    for k in range(13):
        t = 2 * math.pi * k / 12
        rx, rz = 0.072 * math.cos(t), 0.055 * math.sin(t)
        pad.append([tuple(ctr + u_ax * rx * sc + w_ax * rz * sc + n_ax * dn) for sc, dn in ((1.0, 0.02), (0.92, -0.012), (0.70, -0.030))])
    mp.add_loft(pad, mat_key="MAT_Interior_Trim")
    mp.add_cyl(0.05, 0.004, segs=12, center=tuple(ctr + n_ax * -0.031), rot=(math.radians(90.0) + tilt, 0.0, 0.0), mat_key="MAT_Interior_Trim")
    # 3 radios planos que nacen del buje y mueren en el aro (con mandos en los laterales)
    for sp_a, w_ in ((0.0, 0.030), (math.pi, 0.030), (math.pi * 1.5, 0.042)):
        d = math.cos(sp_a) * u_ax + math.sin(sp_a) * w_ax
        side = d.cross(n_ax).normalized()
        rows = []
        for r_ in (0.055, sw_r * 0.6, sw_r - 0.004):
            c_ = ctr + d * r_ + n_ax * 0.004
            ww = w_ * (1.25 if r_ < 0.06 else 1.0)
            rows.append([tuple(c_ + side * ww + n_ax * 0.009), tuple(c_ - side * ww + n_ax * 0.009), tuple(c_ - side * ww - n_ax * 0.009), tuple(c_ + side * ww - n_ax * 0.009)])
        mp.add_loft(rows, mat_key="MAT_Dark_Chrome", closed_ring=True)
        if sp_a != math.pi * 1.5:
            mc = ctr + d * (sw_r * 0.62) - n_ax * 0.012
            mp.add_box((0.028, 0.006, 0.026), center=tuple(mc), rot=(tilt, 0.0, 0.0), mat_key="MAT_Frame", bevel=0.003)
    # palancas de intermitente/limpia tras el volante
    for sgn in (-1.0, 1.0):
        mp.add_box((0.10, 0.014, 0.014), center=(seat_x + sgn * 0.09, sw_y + 0.07, sw_z - 0.01), rot=(0.0, 0.0, sgn * 0.15), mat_key="MAT_Frame", bevel=0.005)
    return None


def add_dashboard_and_steering(mp: MeshPack, half_in_w: float, dash_y: float, floor_z: float, seat_x: float, seat_y: float, seat_z: float, police_gear: bool = False, hero=False):
    z_dash_top = max(seat_z + 0.72, floor_z + 0.66)
    if hero:
        return _steering_only(mp, dash_y, seat_x, seat_y, seat_z)
    mp.add_box((half_in_w * 1.96, 0.38, 0.24), center=(0.0, dash_y + 0.14, z_dash_top - 0.08), mat_key="MAT_Dash_Soft", bevel=0.035, segs=2)
    mp.add_box((0.36, 0.22, 0.14), center=(seat_x, dash_y + 0.04, z_dash_top + 0.06), mat_key="MAT_Dash_Soft", bevel=0.024)
    mp.add_uv_quad(
        (seat_x - 0.155, dash_y - 0.065, z_dash_top - 0.005),
        (seat_x + 0.155, dash_y - 0.065, z_dash_top - 0.005),
        (seat_x + 0.155, dash_y - 0.045, z_dash_top + 0.11),
        (seat_x - 0.155, dash_y - 0.045, z_dash_top + 0.11),
        mat_key="MAT_Dash_Gauges",
    )
    sw_y = seat_y + 0.56
    sw_z = seat_z + 0.76
    sw_r = 0.165
    mp.add_cyl(0.038, 0.26, segs=12, center=(seat_x, (sw_y + dash_y) * 0.5, sw_z + 0.02), rot=(math.radians(66.0), 0.0, 0.0), mat_key="MAT_Interior_Trim")
    tilt = math.radians(-24.0)
    tilt_m = Matrix.Rotation(tilt, 4, (1, 0, 0))
    # aro: toro continuo (forro de cuero en los laterales)
    nu, nv, rim_r_tube = 32, 8, 0.016
    u_ax, w_ax, n_ax = Vector((1, 0, 0)), tilt_m @ Vector((0, 0, 1)), tilt_m @ Vector((0, 1, 0))
    ctr = Vector((seat_x, sw_y, sw_z))
    rings = []
    for i in range(nu + 1):
        t = 2.0 * math.pi * i / nu
        rad = math.cos(t) * u_ax + math.sin(t) * w_ax
        rr = rim_r_tube * (1.0 + 0.18 * abs(math.cos(t)))
        rings.append([tuple(ctr + (sw_r + rr * math.cos(2 * math.pi * j / nv)) * rad + rr * 1.15 * math.sin(2 * math.pi * j / nv) * n_ax) for j in range(nv)])
    mp.add_loft(rings, mat_key="MAT_Interior_Trim", closed_ring=True)
    mp.add_cyl(0.056, 0.036, segs=16, center=(seat_x, sw_y, sw_z), rot=(math.radians(90.0) + tilt, 0.0, 0.0), mat_key="MAT_Interior_Trim")
    for sp_a in (0.0, math.pi, math.pi * 1.5):
        p_s = tilt_m @ Vector((math.cos(sp_a) * sw_r * 0.5, 0.0, math.sin(sp_a) * sw_r * 0.5))
        mp.add_box((0.025, 0.02, sw_r * 0.9), center=(seat_x + p_s.x, sw_y + p_s.y, sw_z + p_s.z), rot=(tilt, sp_a - math.pi * 0.5, 0.0), mat_key="MAT_Dark_Chrome")

    mp.add_box((0.23, 0.78, 0.34), center=(0.0, (seat_y + dash_y) * 0.5, floor_z + 0.17), mat_key="MAT_Interior_Trim", bevel=0.024)
    mp.add_cyl(0.012, 0.13, segs=8, center=(0.0, dash_y - 0.18, floor_z + 0.39), rot=(-0.15, 0.0, 0.0), mat_key="MAT_Chrome")
    mp.add_cyl(0.026, 0.035, segs=12, center=(0.0, dash_y - 0.17, floor_z + 0.46), rot=(-0.15, 0.0, 0.0), mat_key="MAT_Dash_Soft")
    mp.add_box((0.055, 0.02, 0.09), center=(seat_x + 0.09, dash_y + 0.10, floor_z + 0.08), rot=(-0.45, 0.0, 0.0), mat_key="MAT_Chrome")
    mp.add_box((0.085, 0.02, 0.065), center=(seat_x - 0.01, dash_y + 0.09, floor_z + 0.09), rot=(-0.45, 0.0, 0.0), mat_key="MAT_Trim")

    if police_gear:
        mp.add_cyl(0.016, 0.24, segs=10, center=(0.08, dash_y - 0.08, z_dash_top - 0.08), rot=(0.2, 0.0, -0.1), mat_key="MAT_Cage_Steel")
        mp.add_box((0.27, 0.028, 0.20), center=(0.04, dash_y - 0.11, z_dash_top + 0.06), rot=(0.15, 0.0, -0.25), mat_key="MAT_Trim", bevel=0.008)
        ang = -0.25
        ca, sa = math.cos(ang), math.sin(ang)
        sx0, sy0 = 0.04, dash_y - 0.128
        hw_m, hh_m = 0.115, 0.082
        mp.add_uv_quad(
            (sx0 - hw_m * ca, sy0 - hw_m * sa, z_dash_top + 0.06 - hh_m),
            (sx0 + hw_m * ca, sy0 + hw_m * sa, z_dash_top + 0.06 - hh_m),
            (sx0 + hw_m * ca, sy0 + hw_m * sa, z_dash_top + 0.06 + hh_m),
            (sx0 - hw_m * ca, sy0 - hw_m * sa, z_dash_top + 0.06 + hh_m),
            mat_key="MAT_MDT_Screen",
        )
    else:
        mp.add_box((0.26, 0.025, 0.15), center=(0.0, dash_y - 0.03, z_dash_top + 0.08), rot=(0.15, 0.0, 0.0), mat_key="MAT_Trim", bevel=0.008)
        mp.add_uv_quad(
            (-0.11, dash_y - 0.045, z_dash_top + 0.015),
            (0.11, dash_y - 0.045, z_dash_top + 0.015),
            (0.11, dash_y - 0.025, z_dash_top + 0.145),
            (-0.11, dash_y - 0.025, z_dash_top + 0.145),
            mat_key="MAT_Dash_Gauges",
        )
    mp.add_box((0.18, 0.03, 0.048), center=(0.0, dash_y - 0.25, seat_z + 1.32), mat_key="MAT_Frame", bevel=0.008)
