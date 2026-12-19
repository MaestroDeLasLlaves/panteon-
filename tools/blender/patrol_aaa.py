"""Patrulla "hero" (crossover policial de diseño propio) - carrocería, interior y partes móviles.

Idea: UNA sola superficie paramétrica (anillos de sección a lo largo del eje Y) de la que se recortan las piezas
(puertas, capó, portón, parachoques, parabrisas). Así todas las piezas encajan al milímetro y el coche
no tiene parches sueltos. Presupuesto bajo (apto móvil): ~6 k triángulos de carrocería + interior simple.

Ejes Blender: X derecha, Y delantera, Z arriba. Origen en el suelo, centrado.
"""
import math
import bpy
import bmesh
from mathutils import Vector

from mesh_builder import (
    MeshPack,
    add_headlight_cluster,
    add_taillight_cluster,
    add_lightbar,
    add_curved_decal_text,
    add_sculpted_seat,
    add_dashboard_and_steering,
    build_wheel,
    create_hinge_animation,
)

SIDE_N = 12
NSEG = 19
I_BELT = 2 + SIDE_N - 1
SG_STEP, SG_G1, SG_G2, SG_EDGE, SG_R1, SG_R2 = I_BELT, I_BELT + 1, I_BELT + 2, I_BELT + 3, I_BELT + 4, I_BELT + 5
NRING = 2 * NSEG     # celdas alrededor del anillo


def _sm(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _tab(x, tb):
    if x <= tb[0][0]:
        return tb[0][1]
    for (x0, y0), (x1, y1) in zip(tb, tb[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * _sm((x - x0) / max(1e-6, x1 - x0))
    return tb[-1][1]


def _empty(name, loc, parent):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "PLAIN_AXES"
    e.empty_display_size = 0.2
    e.location = Vector(loc)
    bpy.context.scene.collection.objects.link(e)
    e.parent = parent
    return e


class Body:
    """Superficie del coche. ring(y) -> 16 puntos (x>=0, z) del lado derecho, de la quilla al centro del techo."""

    def __init__(self, s):
        self.L2 = s["length"] * 0.5
        self.hw0 = s["width"] * 0.5
        self.H = s["height"]
        self.belt = s["belt_z"]
        self.gc = s["ground_clearance"]
        self.wr = s["wheel_radius"]
        self.ax_f = s["axle_f_y"]
        self.ax_r = s["axle_r_y"]
        self.r_arch = self.wr + 0.052
        self.R = 0.30  # radio de esquina en planta
        self.cowl_y = s["cowl_y"]
        self.ws_top_y = s["ws_top_y"]
        self.trunk_top_y = s["trunk_top_y"]
        h, b = self.H, self.belt
        self.keys = [
            (-self.L2, b + 0.02), (-self.L2 + 0.12, b + 0.07), (self.trunk_top_y, h - 0.045),
            (self.trunk_top_y + 0.95, h - 0.005), (self.ws_top_y, h - 0.02),
            (self.cowl_y, b + 0.005), (self.L2 - 0.40, b - 0.035), (self.L2, b - 0.10),
        ]

    # --- perfiles ---------------------------------------------------------------------------------------
    def _zu_raw(self, y):
        k = self.keys
        if y <= k[0][0]:
            return k[0][1]
        for (y0, z0), (y1, z1) in zip(k, k[1:]):
            if y <= y1:
                return z0 + (z1 - z0) * (y - y0) / max(1e-6, y1 - y0)
        return k[-1][1]

    def zu(self, y):
        # suavizado gaussiano barato (cambios de pendiente redondeados)
        taps = ((-0.20, 0.07), (-0.12, 0.17), (-0.05, 0.22), (0.0, 0.28), (0.05, 0.22) , (0.12, 0.17), (0.20, 0.07))
        tw = sum(w for _, w in taps)
        z = sum(self._zu_raw(max(-self.L2, min(self.L2, y + d))) * w for d, w in taps) / tw
        # techo con ligera combadura
        if self.trunk_top_y < y < self.ws_top_y:
            t = (y - self.trunk_top_y) / (self.ws_top_y - self.trunk_top_y)
            z += 0.012 * math.sin(math.pi * t)
        return z

    def zb(self, y):
        # cintura ascendente hacia atras (cuña), como en los SUV reales
        rise = 0.055 * _sm((self.cowl_y - y) / max(0.5, self.cowl_y - self.trunk_top_y))
        zb = min(self.belt + rise, self.zu(y) - 0.02)
        if y > self.cowl_y:
            zb -= 0.06 * _sm((y - self.cowl_y) / 0.70)
        return zb

    def zlo(self, y):
        return self.gc + 0.17 * _sm((abs(y) - (self.L2 - 0.50)) / 0.50)

    def width(self, y):
        a = abs(y)
        w = self.hw0 * (1.0 - 0.035 * _sm((a - 0.9) / 1.3))
        d = a - (self.L2 - self.R)
        if d > 0:
            w = (w - self.R) + math.sqrt(max(0.0, self.R * self.R - min(d, self.R) ** 2))
        return w

    def ring(self, y):
        w = self.width(y)
        zlo, zu, zb = self.zlo(y), self.zu(y), self.zb(y)
        g = max(0.02, zu - zb)
        f = min(1.0, g / 0.42)
        a = abs(y)
        # recorte de altura en los extremos (esquinas superiores/inferiores redondeadas)
        d = a - (self.L2 - 0.14)
        if d > 0:
            sh = 0.14 - math.sqrt(max(0.0, 0.14 * 0.14 - min(d, 0.14) ** 2))
            zu -= sh
            zlo += sh * 0.9
            zb = min(zb, zu - 0.02)
            g = max(0.02, zu - zb)
        pts = [(0.0, zlo), (w * 0.78, zlo + 0.002)]
        z0, z1 = zlo + 0.065, zb - 0.035
        for k in range(SIDE_N):
            t = k / float(SIDE_N - 1)
            z_lin = z0 + (z1 - z0) * t
            z_c = (self.gc + 0.065) + (self.belt - 0.035 - (self.gc + 0.065)) * t
            # monotono: max/min de funciones crecientes (sin pliegues en morro y cola)
            z = min(max(z_c, z_lin), z1 - (SIDE_N - 1 - k) * 0.006)
            # costado convexo: rodapié recogido, hombro marcado, cintura ligeramente recogida
            bulge_old = 0.962 + 0.040 * math.sin(math.pi * min(1.0, t * 0.9 + 0.1)) - 0.010 * (t ** 3)
            # seccion real de costado (entre morro y cola): estribo recogido, puerta con concavidad inferior,
            # nervio marcado bajo la cintura y hombro que se recoge hacia el cristal
            zn = (z - zlo) / max(0.1, zb - zlo)
            bulge_new = _tab(zn, ((0.0, 0.930), (0.10, 0.952), (0.22, 0.982), (0.36, 0.972), (0.52, 0.989),
                                  (0.64, 1.000), (0.70, 1.010), (0.76, 0.997), (0.88, 0.982), (1.0, 0.955)))
            mid = _sm((min(abs(y - self.ax_f), abs(y - self.ax_r)) * 0 + (min(self.ax_f - y, y - self.ax_r) + 0.45)) / 0.35)
            bulge = bulge_old + (bulge_new - bulge_old) * mid
            # aletas con volumen propio sobre cada rueda (hombro de SUV), se funden con el costado
            fl = 0.0
            for ax in (self.ax_f, self.ax_r):
                fl = max(fl, _sm(1.0 - (abs(y - ax) - self.r_arch * 0.55) / 0.40))
            bulge += 0.024 * fl * _sm((0.92 - t) / 0.35) * _sm(t / 0.25)
            pts.append((w * bulge, z))
        xs = w * 0.985
        x_edge = w * (0.985 - 0.255 * max(f, 0.30))
        x_last = pts[-1][0]
        x_st = min(w * (0.988 - 0.055 * f), x_last + 0.003 * w)   # sin socavon entre costado y hombro
        pts.append((x_st, zb + g * 0.14))
        pts.append((min(w * (0.985 - 0.125 * f), x_st - 0.002 * w), zb + g * 0.58))
        pts.append((x_edge, max(zu - 0.035 * min(1.0, 0.35 + f), zb + g * 0.58 + 0.006)))
        crown = 0.016 + 0.026 * (1.0 - f)
        pts.append((x_edge * 0.80, zu - 0.002 + crown * 0.55))
        pts.append((x_edge * 0.42, zu + crown * 0.92))
        pts.append((0.0, zu + crown))
        return pts

    def side_x(self, y, z):
        pts = self.ring(y)
        for k in range(2, I_BELT):
            (x0, z0), (x1, z1) = pts[k], pts[k + 1]
            if z0 <= z <= z1 and z1 > z0:
                return x0 + (x1 - x0) * (z - z0) / (z1 - z0)
        return pts[2][0] if z < pts[2][1] else pts[I_BELT][0]

    def stations(self):
        L2, R = self.L2, self.R
        ys = set()
        n = int(round(2 * L2 / 0.10))
        for i in range(n + 1):
            ys.add(round(-L2 + 2 * L2 * i / n, 4))
        for sgn in (-1, 1):
            for k in range(1, 9):
                th = (math.pi * 0.5) * k / 8.0
                ys.add(round(sgn * (L2 - R + R * math.sin(th)), 4))
        for ax in (self.ax_f, self.ax_r):
            for k in range(0, 21):
                ys.add(round(ax + math.cos(math.pi * k / 20.0) * self.r_arch, 4))
        for m in self.must:
            ys.add(round(m, 4))
        out = sorted(v for v in ys if abs(v) <= L2 + 1e-6)
        res = [out[0]]
        for v in out[1:]:
            if v - res[-1] > 0.004:
                res.append(v)
        return res

    must = []


def _vlerp(a, b, t):
    return a + (b - a) * t


def build_patrol_hero(spec: dict, mats: dict):
    root = bpy.data.objects.new("Root", None)
    bpy.context.scene.collection.objects.link(root)

    B = Body(spec)
    L2, H, belt, gc, wr = B.L2, B.H, B.belt, B.gc, B.wr
    hw0 = B.hw0
    ww = spec["wheel_width"]
    floor_z = gc + 0.0
    front_y, rear_y = L2, -L2
    cowl_y, ws_top_y, trunk_top_y = B.cowl_y, B.ws_top_y, B.trunk_top_y
    door_f0, door_f1 = spec["door_f0"], cowl_y - 0.12
    door_r0, door_r1 = spec["door_r0"], door_f0 - 0.012
    qw0, qw1 = trunk_top_y + 0.06, door_r0 - 0.03
    y_bf = front_y - 0.34
    y_br = rear_y + 0.34
    z_seam_f = 0.66
    z_seam_r = 0.72
    stripe_mat = "MAT_Battenberg" if spec.get("battenberg") else "MAT_Stripe"
    _c0 = gc + 0.065
    _rz = lambda k: _c0 + (belt - 0.035 - _c0) * k / (SIDE_N - 1)
    s0, s1 = _rz(7) + 0.012, _rz(10) - 0.006

    B.must = [door_f0, door_f1, door_r0, door_r1, qw0, qw1, ws_top_y, ws_top_y + 0.02, cowl_y, cowl_y + 0.03, cowl_y - 0.03,
              trunk_top_y, trunk_top_y - 0.04, rear_y + 0.34, front_y - 0.34, front_y - 0.15, rear_y + 0.22, door_f0 + 0.06, door_f1 - 0.06,
              door_r0 + 0.06, door_r1 - 0.06]
    ys = B.stations()
    rings = [B.ring(y) for y in ys]
    ni = len(ys)

    # ---- posiciones de vértices (con huecos de rueda como rebaje) -------------------------------------------
    def vpos(i, j):
        idx, sgn = (j, 1.0) if j <= NSEG else (NRING - j, -1.0)
        x, z = rings[i][idx]
        y = ys[i]
        if 1 <= idx <= I_BELT:
            for ax in (B.ax_f, B.ax_r):
                d = math.hypot(y - ax, z - wr)
                if d < B.r_arch:  # ajusta al c?rculo del arco: borde del hueco limpio y redondo
                    if z >= wr - 0.02:
                        k = B.r_arch / max(d, 1e-4)
                        y, z = ax + (y - ax) * k, wr + (z - wr) * k
                    else:  # por debajo del eje: solo en Y (hueco abierto hacia abajo)
                        dy = math.sqrt(max(0.0, B.r_arch ** 2 - (z - wr) ** 2))
                        y = ax + (dy if y >= ax else -dy)
        return Vector((sgn * x, y, z))

    V = [[vpos(i, j) for j in range(NRING)] for i in range(ni)]

    def raw_arch(i, a, b_):
        """True si el centro de la celda (en coordenadas sin ajustar) cae dentro de un hueco de rueda."""
        yc = (ys[i] + ys[i + 1]) * 0.5
        zs = []
        for ii, jj in ((i, a), (i + 1, a), (i + 1, b_), (i, b_)):
            idx = jj if jj <= NSEG else NRING - jj
            zs.append((idx, rings[ii][idx][1]))
        if not all(0 <= t[0] <= I_BELT for t in zs):
            return False
        zc_ = sum(t[1] for t in zs) / 4.0
        return any(math.hypot(yc - ax, zc_ - wr) < B.r_arch for ax in (B.ax_f, B.ax_r))

    # ---- celdas ---------------------------------------------------------------------------------------------------
    cells = []
    for i in range(ni - 1):
        for j in range(NRING):
            j2 = (j + 1) % NRING
            quad = [(i, j), (i + 1, j), (i + 1, j2), (i, j2)]
            if j < NSEG:
                side, seg = 1.0, j
            else:
                side, seg = -1.0, NRING - 1 - j
            p = [V[a][b] for a, b in quad]
            c = (p[0] + p[1] + p[2] + p[3]) * 0.25
            if raw_arch(i, j, j2):
                continue
            cells.append(dict(quad=quad, side=side, seg=seg, c=c, i=i, j=j, arch=False))

    def zc(cell):
        return cell["c"].z

    # ---- clasificación en piezas ----------------------------------------------------------------------------
    def classify(cl):
        y, z, x = cl["c"].y, cl["c"].z, cl["c"].x
        seg, side = cl["seg"], cl["side"]
        # parachoques
        if y > y_bf and z < z_seam_f:
            return "Bumper_F"
        if y < y_br and z < z_seam_r:
            return "Bumper_R"
        inner = seg in (SG_R1, SG_R2)
        if inner and cowl_y + 0.03 <= y <= front_y - 0.15:
            return "Hood"
        if inner and ws_top_y + 0.02 <= y <= cowl_y - 0.03:
            return "Windshield"
        if y <= trunk_top_y - 0.03 and inner:
            return "Trunk"
        if 2 <= seg < SG_EDGE:
            if door_f0 <= y <= door_f1:
                return "Door_FL" if side < 0 else "Door_FR"
            if door_r0 <= y <= door_r1:
                return "Door_RL" if side < 0 else "Door_RR"
        return "Chassis"

    def material_of(cl, part):
        y, z, seg = cl["c"].y, cl["c"].z, cl["seg"]
        z = z - 0.055 * _sm((cowl_y - y) / max(0.5, cowl_y - trunk_top_y)) * (1.0 if seg >= 7 else 0.0) * _sm((seg - 6) / 3.0)
        if cl["arch"]:
            return "MAT_Trim"
        if seg <= 3 and part != "Windshield":  # moldura inferior de plastico (tipo SUV) que une arcos y bajos
            return "MAT_Trim"
        if part == "Windshield":
            return "MAT_Windshield"
        if part.startswith("Door"):
            if seg in (SG_G1, SG_G2):
                y0, y1 = (door_f0, door_f1) if "F" in part[5:6] else (door_r0, door_r1)
                if y0 + 0.06 <= y <= y1 - 0.06:
                    return "MAT_Glass"
                return "MAT_Frame"
            if s0 <= z <= s1:
                return stripe_mat
            return "MAT_Door"
        if part == "Trunk":
            if seg in (SG_R1, SG_R2) and y > rear_y + 0.24 and y < trunk_top_y - 0.05:
                return "MAT_Glass"
            if s0 <= z <= s1 and seg <= I_BELT - 1:
                return stripe_mat
            return "MAT_Body_Sec"
        if part == "Hood":
            return "MAT_Body_Sec"
        if part == "Chassis":
            if seg in (SG_G1, SG_G2):
                if qw0 <= y <= qw1:
                    return "MAT_Glass"
                if trunk_top_y <= y <= cowl_y:
                    return "MAT_Frame"
                return "MAT_Body_Sec"
            if seg == SG_STEP and y >= trunk_top_y and y <= cowl_y and False:
                return "MAT_Frame"
            if s0 <= z <= s1 and seg <= I_BELT - 1 and rear_y + 0.36 <= y <= front_y - 0.42:
                return stripe_mat
            return "MAT_Body_Sec"
        return "MAT_Body_Sec"

    for cl in cells:
        cl["part"] = classify(cl)
        cl["mat"] = material_of(cl, cl["part"])

    # ---- exportación de piezas -----------------------------------------------------------------------------
    pivots = {}
    for nm, sx in (("Door_FL", -1.0), ("Door_FR", 1.0)):
        pivots[nm] = Vector((sx * B.width(door_f1) * 0.985, door_f1, 0.62))
    for nm, sx in (("Door_RL", -1.0), ("Door_RR", 1.0)):
        pivots[nm] = Vector((sx * B.width(door_r1) * 0.985, door_r1, 0.62))
    pivots["Hood"] = Vector((0.0, cowl_y + 0.03, B.zu(cowl_y + 0.03) + 0.02))
    pivots["Trunk"] = Vector((0.0, trunk_top_y, B.zu(trunk_top_y)))
    pivots["Bumper_F"] = Vector((0, 0, 0))
    pivots["Bumper_R"] = Vector((0, 0, 0))
    pivots["Windshield"] = Vector((0, 0, 0))
    pivots["Chassis"] = Vector((0, 0, 0))

    packs = {nm: MeshPack(mats) for nm in pivots}
    vcache = {nm: {} for nm in pivots}
    GAP = {"Door_FL": (1, 1, 0), "Door_FR": (1, 1, 0), "Door_RL": (1, 1, 0), "Door_RR": (1, 1, 0), "Hood": (1, 1, 0), "Trunk": (1, 1, 1)}
    bounds = {}
    for nm in GAP:
        pts = [V[a][b] for cl in cells if cl["part"] == nm for a, b in cl["quad"]]
        if pts:
            lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
            hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
            bounds[nm] = (lo, hi)

    def xform(nm, p):
        p = p.copy()
        if nm in bounds:
            lo, hi = bounds[nm]
            ctr, size = (lo + hi) * 0.5, hi - lo
            for ax in range(3):
                if GAP[nm][ax] and size[ax] > 0.05:
                    p[ax] = ctr[ax] + (p[ax] - ctr[ax]) * (1.0 - (0.006 if nm == 'Trunk' else (0.004 if nm == 'Hood' else 0.004)) / size[ax])
        return p - pivots[nm]

    def part_vert(nm, a, b):
        key = (a, b)
        if key in vcache[nm]:
            return vcache[nm][key]
        p = V[a][b].copy()
        if nm in bounds:
            lo, hi = bounds[nm]
            ctr, size = (lo + hi) * 0.5, hi - lo
            m = GAP[nm]
            for ax in range(3):
                if m[ax] and size[ax] > 0.05:
                    p[ax] = ctr[ax] + (p[ax] - ctr[ax]) * (1.0 - (0.006 if nm == 'Trunk' else (0.004 if nm == 'Hood' else 0.004)) / size[ax])
        v = packs[nm].bm.verts.new(p - pivots[nm])
        vcache[nm][key] = v
        return v

    def emit(nm, quad, mat, flip=False, offset=None):
        pk = packs[nm]
        vs = [part_vert(nm, a, b) for a, b in quad]
        if offset is not None:
            vs = [pk.bm.verts.new(v.co + off) for v, off in zip(vs, offset)]
        if flip:
            vs = vs[::-1]
        try:
            f = pk.bm.faces.new(vs)
        except ValueError:
            return None
        f.material_index = pk.mat_index(mat)
        return f

    def outward(cl):
        c = cl["c"]
        ctr = Vector((0.0, c.y, (B.zlo(c.y) + B.zu(c.y)) * 0.5))
        return c - ctr

    for cl in cells:
        n = (V[cl["quad"][1][0]][cl["quad"][1][1]] - V[cl["quad"][0][0]][cl["quad"][0][1]]).cross(
            V[cl["quad"][3][0]][cl["quad"][3][1]] - V[cl["quad"][0][0]][cl["quad"][0][1]])
        flip = n.dot(outward(cl)) < 0.0
        if cl["part"] == "Trunk" and cl["seg"] in (SG_R1, SG_R2, NRING - 1 - SG_R1, NRING - 1 - SG_R2) and rear_y + 0.16 <= cl["c"].y <= trunk_top_y - 0.01:
            continue  # luneta trasera: se rehace en finish_hero con serigrafia negra y contorno redondeado
        if cl["seg"] in (SG_G1, SG_G2) and (cl["part"].startswith("Door") or (cl["part"] == "Chassis" and trunk_top_y <= cl["c"].y <= cowl_y)):
            continue  # la zona acristalada lateral se rehace en finish_hero (marcos + lunas con contorno real)
        f = emit(cl["part"], cl["quad"], cl["mat"], flip=flip)
        if f is not None:
            for lp in f.loops:
                co = lp.vert.co + pivots[cl["part"]]
                if cl["mat"] in ("MAT_Stripe", "MAT_Battenberg"):
                    lp[packs[cl["part"]].uv_layer].uv = ((co.y + L2) / (2 * L2), (co.z - s0) / (s1 - s0))
                else:
                    lp[packs[cl["part"]].uv_layer].uv = (co.y * 0.55 + 0.5, co.z * 0.55 + 0.5)

    # ---- pasos de rueda: pozo negro (tubo + fondo) y moldura de plastico alrededor del borde ----------------
    from mesh_builder import add_sculpted_quad_patch
    pk = packs["Chassis"]
    r_a = B.r_arch
    for ax in (B.ax_f, B.ax_r):
        for sg in (-1.0, 1.0):
            th0 = math.asin(max(-1.0, min(1.0, (B.zlo(ax) + 0.06 - wr) / r_a)))
            ths = [th0 + (math.pi - 2 * th0) * k / 28.0 for k in range(29)]
            ths = [th for th in ths if wr + r_a * math.sin(th) >= B.zlo(ax + r_a * math.cos(th)) + 0.055] or ths
            out_r, in_r, lip_r, lip_o = [], [], [], []
            for kk, th in enumerate(ths):
                tp = min(1.0, math.sin(math.pi * kk / 28.0) * 2.2) ** 1.5
                yy, zz = ax + r_a * math.cos(th), wr + r_a * math.sin(th)
                xo = B.side_x(yy, zz) - 0.004
                out_r.append((sg * xo, yy, zz))
                in_r.append((sg * (xo - 0.30), yy, zz))
                yl, zl = ax + (r_a + 0.036 * tp) * math.cos(th), wr + (r_a + 0.036 * tp) * math.sin(th)
                xl = min(B.side_x(yl, zl), B.side_x(yy, zz) + 0.006)
                lip_r.append((sg * (B.side_x(yy, zz) + 0.002 + 0.007 * tp), yy, zz))
                lip_o.append((sg * (xl + 0.002 + 0.004 * tp), yl, zl))
            tube = [out_r, in_r] if sg > 0 else [in_r, out_r]
            add_sculpted_quad_patch(pk, tube, "MAT_Trim")
            band = [lip_r, lip_o] if sg > 0 else [lip_o, lip_r]
            add_sculpted_quad_patch(pk, band, "MAT_Trim")
            ctr = pk.bm.verts.new(Vector((sg * (B.width(ax) * 0.972 - 0.30), ax, wr + 0.05)))
            ring_vs = [pk.bm.verts.new(Vector(p)) for p in in_r]
            for a_, b_ in zip(ring_vs, ring_vs[1:]):
                try:
                    f = pk.bm.faces.new([a_, b_, ctr] if sg > 0 else [b_, a_, ctr])
                    f.material_index = pk.mat_index("MAT_Trim")
                except ValueError:
                    pass

    # ---- tapas de extremos: rejilla plana (filas = anillo, columnas fijas) -> juntas rectas y limpias --------
    cap_faces = []
    for end, y_i in ((0, 0), (1, ni - 1)):
        front = end == 1
        yy = ys[y_i]
        zs = z_seam_f if front else z_seam_r
        seam_x = abs(V[y_i][SG_R1].x) if not front else 0.30
        rows = list(range(1, NSEG))
        ncache = {}

        def gvert(part, k, c, P, j=None):
            if j is not None:
                return part_vert(part, y_i, j)
            key = (part, k, c)
            if key not in ncache:
                ncache[key] = packs[part].bm.verts.new(xform(part, P))
            return ncache[key]

        grid = []
        for k, idx in enumerate(rows):
            xr, zr = abs(V[y_i][idx].x), V[y_i][idx].z
            cb = min(seam_x, xr * 0.999)
            ca = min(cb * 0.5, xr * 0.998)
            row = [(-xr, NRING - idx), (-cb, None), (-ca, None), (0.0, 0 if idx == 1 else None), (ca, None), (cb, None), (xr, idx)]
            grid.append([(Vector((x, yy, zr)), j) for x, j in row])
        apex = V[y_i][NSEG]

        def emit_cap(cells_pts):
            # cells_pts: lista de (P, j, k, c)
            P = [q[0] for q in cells_pts]
            c = sum(P, Vector()) / len(P)
            if c.z < zs:
                part = "Bumper_F" if front else "Bumper_R"
            elif (not front) and abs(c.x) < seam_x:
                part = "Trunk"
            else:
                part = "Chassis"
            vs = [gvert(part, q[2], q[3], q[0], q[1]) for q in cells_pts]
            if len(set(vs)) < 3:
                return
            n = (P[1] - P[0]).cross(P[2] - P[0]) if len(P) == 3 else (P[2] - P[0]).cross(P[3] - P[1])
            if n.length < 1e-10:
                return
            want = 1.0 if front else -1.0
            if n.y * want < 0:
                vs, P = vs[::-1], P[::-1]
            try:
                f = packs[part].bm.faces.new(vs)
            except ValueError:
                return
            f.material_index = packs[part].mat_index("MAT_Body_Sec")
            for lp in f.loops:
                lp[packs[part].uv_layer].uv = (lp.vert.co.x * 0.55 + 0.5, lp.vert.co.z * 0.55 + 0.5)
            cap_faces.append((part, P))

        for k in range(len(grid) - 1):
            r0, r1 = grid[k], grid[k + 1]
            for c in range(6):
                emit_cap([(r0[c][0], r0[c][1], k, c), (r0[c + 1][0], r0[c + 1][1], k, c + 1),
                          (r1[c + 1][0], r1[c + 1][1], k + 1, c + 1), (r1[c][0], r1[c][1], k + 1, c)])
        top = grid[-1]
        kt = len(grid) - 1
        for c in range(6):
            emit_cap([(top[c][0], top[c][1], kt, c), (top[c + 1][0], top[c + 1][1], kt, c + 1), (apex, NSEG, -1, -1)])

    return root, dict(B=B, packs=packs, pivots=pivots, ys=ys, V=V, cells=cells, mats=mats,
                      y_bf=y_bf, y_br=y_br, z_seam_f=z_seam_f, z_seam_r=z_seam_r, door=(door_f0, door_f1, door_r0, door_r1),
                      floor_z=floor_z, s0=s0, s1=s1, cap_faces=cap_faces)


def finish_parts(ctx, root, skip=()):
    """Crea los objetos de cada pieza (sin recalcular normales: orientación ya calculada)."""
    out = {}
    for nm, pk in ctx["packs"].items():
        if nm in skip or len(pk.bm.faces) == 0:
            continue
        out[nm] = pk.finalize(nm, parent=root, loc=tuple(ctx["pivots"][nm]), smooth_angle=48.0, recalc=False)
    return out


def _lightbar(mp, z0, y0, w, rail_x=0.60):
    """Barra LED de perfil bajo tipo real: perfil de aluminio negro, modulos LED azules con reflector cromado
    bajo lente transparente de policarbonato, focos blancos de intervencion y anclajes a las barras de techo."""
    d = 0.29
    zb = z0 + 0.040            # cara superior de la base
    # pies/abrazaderas sobre las barras de techo
    for sx in (-1.0, 1.0):
        mp.add_box((0.05, 0.11, 0.040), center=(sx * rail_x, y0, z0 + 0.020), mat_key="PR_LBBase", bevel=0.008)
        mp.add_box((0.07, 0.13, 0.012), center=(sx * rail_x, y0, zb - 0.004), mat_key="MAT_Dark_Chrome", bevel=0.004)
    # perfil base
    mp.add_box((w, d, 0.022), center=(0.0, y0, zb + 0.011), mat_key="PR_LBBase", bevel=0.009, segs=2)
    zm = zb + 0.032
    # modulos: 5 por lado y cara (delante/detras), reflector cromado + LED
    for sx, key in ((-1.0, "MAT_LED_Left"), (1.0, "MAT_LED_Right")):
        for k in range(5):
            xx = sx * (w * 0.135 + k * w * 0.072)
            for sy in (-1.0, 1.0):
                mp.add_box((w * 0.062, 0.020, 0.030), center=(xx, y0 + sy * (d * 0.5 - 0.035), zm), mat_key="MAT_Chrome")
                mp.add_box((w * 0.050, 0.006, 0.018), center=(xx, y0 + sy * (d * 0.5 - 0.023), zm), mat_key=key)
    for sy in (-1.0, 1.0):
        mp.add_box((w * 0.16, 0.020, 0.030), center=(0.0, y0 + sy * (d * 0.5 - 0.035), zm), mat_key="MAT_Chrome")
        mp.add_box((w * 0.07, 0.006, 0.020), center=(0.0, y0 + sy * (d * 0.5 - 0.023), zm), mat_key="MAT_LED_Center")
        for sx in (-1.0, 1.0):
            mp.add_box((0.045, 0.006, 0.020), center=(sx * 0.075, y0 + sy * (d * 0.5 - 0.023), zm), mat_key="MAT_Letter_Light")
    # espina central con electronica
    mp.add_box((w * 0.96, d * 0.45, 0.034), center=(0.0, y0, zm), mat_key="PR_LBBase")
    # focos laterales (callejeros)
    for sx in (-1.0, 1.0):
        mp.add_box((0.006, 0.08, 0.020), center=(sx * (w * 0.5 - 0.035), y0, zm), mat_key="MAT_Letter_Light")
    # lente de policarbonato transparente
    mp.add_box((w * 0.985, d * 0.96, 0.050), center=(0.0, y0, zb + 0.030), mat_key="MAT_Glass_Lamp", bevel=0.020, segs=2)
    # tapas de extremo
    for sx in (-1.0, 1.0):
        mp.add_box((0.030, d, 0.060), center=(sx * (w * 0.5 + 0.004), y0, zb + 0.028), mat_key="PR_LBBase", bevel=0.012, segs=2)


def _seat_loft(mp, sx, sy, sz, w=0.50, bol=1.35, mat="MAT_Seat_Fabric", head=True, back_h=0.62, recline=0.30, accent=True):
    """Asiento moldeado: banqueta y respaldo como lofts con laterales envolventes (perfil en W), sin cajas."""
    ct = sz + 0.232
    hw = w * 0.5
    def prof_c(k):  # perfil de banqueta (x, z) cerrado; k en [0,1] de atras a delante
        nose = 1.0 - 0.55 * max(0.0, (k - 0.75) / 0.25) ** 1.5
        b_ = 0.075 * bol * nose
        top = [(-hw, b_ * 0.80), (-hw * 0.78, b_), (-hw * 0.56, 0.022), (-hw * 0.28, 0.004), (hw * 0.28, 0.004),
               (hw * 0.56, 0.022), (hw * 0.78, b_), (hw, b_ * 0.80)]
        bot = [(hw * 1.02, -0.045), (hw * 0.90, -0.095 * nose), (-hw * 0.90, -0.095 * nose), (-hw * 1.02, -0.045)]
        return top + bot
    rings = []
    n = 7
    for i in range(n):
        k = i / (n - 1)
        y = sy - 0.11 + k * 0.44
        z0 = ct - 0.03 + 0.035 * k
        sc = 1.0 - 0.06 * k
        rings.append([(sx + x * sc, y, z0 + z) for x, z in prof_c(k)])
    mp.add_loft(rings, mat_key=mat, closed_ring=True, cap_start=True, cap_end=True)
    rings_c = rings
    # respaldo
    by, bz = sy - 0.13, ct - 0.03
    dy, dz = -math.sin(recline), math.cos(recline)
    rings = []
    m = 8
    for i in range(m):
        k = i / (m - 1)
        cy, cz = by + dy * back_h * k, bz + dz * back_h * k
        hwk = hw * (1.0 - 0.18 * k)
        bk = (0.085 * bol) * (1.0 - 0.65 * k) * (1.0 if k > 0.04 else 0.7)
        lum = 0.025 * math.sin(math.pi * min(1.0, k / 0.55))  # apoyo lumbar
        prof = [(-hwk, bk * 0.8), (-hwk * 0.78, bk), (-hwk * 0.54, 0.012 + lum), (-hwk * 0.25, lum), (hwk * 0.25, lum),
                (hwk * 0.54, 0.012 + lum), (hwk * 0.78, bk), (hwk, bk * 0.8),
                (hwk * 1.01, -0.035), (hwk * 0.92, -0.075), (-hwk * 0.92, -0.075), (-hwk * 1.01, -0.035)]
        # el perfil "d" es hacia delante (+Y) perpendicular al eje inclinado
        rings.append([(sx + x, cy + d * dz, cz - d * dy) for x, d in prof])
    mp.add_loft(rings, mat_key=mat, closed_ring=True, cap_start=True, cap_end=True)
    if accent:  # vivos azules sobre la cresta de los laterales (respaldo y banqueta)
        for jj in (1, 6):
            for rg in (rings, rings_c):
                pts = [Vector(r[jj]) for r in rg]
                tub = []
                for q in pts:
                    tub.append([tuple(q + Vector((0.006 * math.cos(2 * math.pi * k / 5), 0.0, 0.006 * math.sin(2 * math.pi * k / 5))) + Vector((0, 0.002, 0.004))) for k in range(5)])
                mp.add_loft(tub, mat_key="MAT_Seat_Accent", closed_ring=True)
    if head:
        ty, tz = by + dy * (back_h + 0.10), bz + dz * (back_h + 0.10)
        for px in (-0.065, 0.065):
            mp.add_cyl(0.008, 0.12, segs=8, center=(sx + px, by + dy * (back_h + 0.03) - 0.01, bz + dz * (back_h + 0.03)), rot=(-recline, 0.0, 0.0), mat_key="MAT_Chrome")
        rings = []
        for i in range(6):
            k = i / 5.0
            hh = 0.075 * math.sin(math.pi * (0.08 + 0.84 * k))
            xx = -0.13 + 0.26 * k
            rings.append([(sx + xx, ty + 0.04 * math.cos(a) * (0.6 + 0.4 * math.sin(math.pi * k)), tz + hh * math.sin(a) + 0.0)
                          for a in [2 * math.pi * j / 10 for j in range(10)]])
        mp.add_loft(rings, mat_key=mat, closed_ring=True, cap_start=True, cap_end=True)
    # guias del asiento
    for px in (-hw * 0.70, hw * 0.70):
        mp.add_box((0.03, 0.44, 0.05), center=(sx + px, sy + 0.08, ct - 0.13), mat_key="MAT_Cage_Steel")


def finish_hero(ctx, root, spec):
    """Detalles (interior, faros, parrilla, manetas, retrovisores, techo), objetos finales, ruedas y animaciones."""
    from vehicle_bodies import _add_plate_panel, _add_trunk_equipment
    B, packs, mats, piv = ctx["B"], ctx["packs"], ctx["mats"], ctx["pivots"]
    L2, H, belt, gc, wr, hw0 = B.L2, B.H, B.belt, B.gc, B.wr, B.hw0
    floor_z = ctx["floor_z"]
    front_y, rear_y = L2, -L2
    cowl_y, ws_top_y, trunk_top_y = B.cowl_y, B.ws_top_y, B.trunk_top_y
    door_f0, door_f1, door_r0, door_r1 = ctx["door"]
    seat_x, seat_y, seat_z = spec["seat_x"], spec["seat_y"], spec["seat_z"]
    ww = spec["wheel_width"]
    ch = packs["Chassis"]
    V = ctx["V"]
    ys_ = ctx["ys"]

    def local(nm, p):
        return Vector(p) - piv[nm]

    # ---------- interior fijo (chasis) ----------
    fw_ = 2.0 * (B.width(0.0) * 0.97 - 0.32)
    ch.add_box((fw_, 3.00, 0.045), center=(0.0, 0.0, floor_z + 0.035), mat_key="MAT_Interior_Floor")
    lm_ = (B.ax_f - B.ax_r) - 2.0 * B.r_arch - 0.06
    ch.add_box((hw0 * 1.70, lm_, 0.045), center=(0.0, (B.ax_f + B.ax_r) * 0.5, floor_z + 0.035), mat_key="MAT_Interior_Floor")
    ch.add_box((hw0 * 1.55, 2.2, 0.02), center=(0.0, seat_y - 0.1, floor_z + 0.012), mat_key="MAT_Interior_Floor")
    ch.add_box((hw0 * 1.55, 0.06, belt - floor_z + 0.05), center=(0.0, cowl_y - 0.03, (belt + floor_z) * 0.5), mat_key="MAT_Door_Trim")
    eng_y = (cowl_y + front_y) * 0.52
    ch.add_box((0.74, 0.70, 0.26), center=(0.0, eng_y, floor_z + 0.30), mat_key="MAT_Dark_Chrome", bevel=0.03)
    ch.add_box((0.50, 0.46, 0.09), center=(0.0, eng_y, floor_z + 0.47), mat_key="MAT_Trim", bevel=0.015)
    ch.add_box((hw0 * 1.30, 0.05, 0.30), center=(0.0, front_y - 0.30, floor_z + 0.28), mat_key="MAT_Grille")
    ch.add_box((hw0 * 1.30, 0.07, 0.11), center=(0.0, front_y - 0.20, floor_z + 0.28), mat_key="MAT_Radiator", bevel=0.012)
    for sxx in (-1.0, 1.0):  # chasis inferior y largueros
        pass  # largueros eliminados: asomaban tras la rueda delantera
    _seat_loft(ch, seat_x, seat_y, seat_z)
    _seat_loft(ch, -seat_x, seat_y, seat_z)
    rear_seat_y = seat_y - 0.84
    _seat_loft(ch, 0.0, rear_seat_y + 0.02, seat_z - 0.04, w=hw0 * 1.52, bol=0.35, mat="MAT_Trim", head=False, back_h=0.58, recline=0.26, accent=False)
    for hx in (-0.42, 0.42):
        ch.add_box((0.22, 0.07, 0.13), center=(hx, rear_seat_y - 0.265, seat_z + 0.80), rot=(-0.26, 0.0, 0.0), mat_key="MAT_Trim", bevel=0.03, segs=2)
    ch.add_box((hw0 * 1.55, abs(rear_y - (rear_seat_y - 0.20)) * 0.74, 0.04), center=(0.0, (rear_seat_y - 0.35 + rear_y) * 0.5, floor_z + 0.30), mat_key="MAT_Interior_Floor")
    dash_y = min(cowl_y - 0.18, seat_y + 0.70)
    add_dashboard_and_steering(ch, hw0 - 0.16, dash_y, floor_z, seat_x, seat_y, seat_z, police_gear=True, hero=True)
    # consola central
    # mampara de seguridad: marco, panel inferior con ventanilla, barras y malla
    cage_y = seat_y - 0.44
    z_bot_c, z_top_c = floor_z + 0.05, H - 0.10
    cw = hw0 * 1.50
    z_pan = z_bot_c + 0.50
    ch.add_box((cw, 0.04, 0.50), center=(0.0, cage_y, z_bot_c + 0.25), mat_key="MAT_Cage_Steel", bevel=0.01)
    ch.add_box((0.46, 0.012, 0.22), center=(0.0, cage_y + 0.022, z_bot_c + 0.30), mat_key="MAT_Dark_Chrome")
    ch.add_box((0.50, 0.02, 0.026), center=(0.0, cage_y + 0.026, z_bot_c + 0.42), mat_key="MAT_Chrome")
    for zz in (z_pan, z_top_c, (z_pan + z_top_c) * 0.5):
        ch.add_box((cw, 0.034, 0.034), center=(0.0, cage_y, zz), mat_key="MAT_Cage_Steel", bevel=0.006)
    for sx2 in (-1.0, 1.0):
        ch.add_box((0.045, 0.045, z_top_c - z_bot_c), center=(sx2 * cw * 0.5, cage_y, (z_top_c + z_bot_c) * 0.5), mat_key="MAT_Cage_Steel", bevel=0.008)
    for bx in range(-7, 8):
        ch.add_cyl(0.008, z_top_c - z_pan, segs=5, center=(bx * 0.088, cage_y, (z_top_c + z_pan) * 0.5), mat_key="MAT_Cage_Steel")
    for zz in (0.12, 0.26):
        ch.add_box((cw, 0.006, 0.006), center=(0.0, cage_y - 0.012, z_pan + zz), mat_key="MAT_Cage_Steel")
    # cinturones delanteros
    for sx2 in (-1.0, 1.0):
        xs = sx2 * abs(seat_x)
        ang = -0.60 * (1.0 if sx2 < 0 else -1.0)
        pa = Vector((sx2 * (B.width(seat_y - 0.30) * 0.80), seat_y - 0.30, B.zb(seat_y - 0.30) + 0.30))
        pb = Vector((xs - sx2 * 0.20, seat_y - 0.12, seat_z + 0.36))
        pts_b = [pa.lerp(pb, k / 6) + Vector((0, 0.06 * math.sin(math.pi * k / 6), 0)) for k in range(7)]
        ch.add_loft([[tuple(p_ + Vector((0.024, 0, 0))), tuple(p_ - Vector((0.024, 0, 0)))] for p_ in pts_b], mat_key="MAT_Frame")
        ch.add_box((0.05, 0.03, 0.06), center=tuple(pa + Vector((0, 0, 0.03))), mat_key="MAT_Interior_Trim", bevel=0.01)
        ch.add_box((0.05, 0.05, 0.07), center=(xs + (-sx2) * 0.20, seat_y - 0.10, seat_z + 0.34), mat_key="MAT_Chrome", bevel=0.01)
    # banqueta trasera de plastico moldeado (zona de detenidos)
    ch.add_box((hw0 * 1.50, 0.40, 0.012), center=(0.0, rear_seat_y + 0.10, seat_z + 0.242), mat_key="MAT_Interior_Trim")
    for rx in (-0.55, -0.18, 0.18, 0.55):
        ch.add_box((0.025, 0.30, 0.010), center=(rx, rear_seat_y + 0.10, seat_z + 0.252), mat_key="MAT_Dash_Soft")
    # radio / consola de emisora, retrovisor interior
    # emisora policial bajo la consola central (frontal con display y botones)
    ch.add_box((0.18, 0.12, 0.055), center=(0.0, dash_y - 0.16, floor_z + 0.43), mat_key="MAT_Frame", bevel=0.008)
    ch.add_box((0.09, 0.004, 0.022), center=(-0.03, dash_y - 0.222, floor_z + 0.435), mat_key="MAT_MDT_Screen")
    for k in range(3):
        ch.add_cyl(0.007, 0.01, segs=8, center=(0.04 + k * 0.022, dash_y - 0.224, floor_z + 0.435), rot=(math.pi * 0.5, 0.0, 0.0), mat_key="MAT_Chrome")
    # parasoles, retrovisor interior y asideros
    zr_ = B.zu(ws_top_y - 0.08) - 0.05
    for sx2 in (-1.0, 1.0):
        ch.add_box((0.40, 0.16, 0.022), center=(sx2 * 0.33, ws_top_y - 0.14, zr_ - 0.012), rot=(-0.12, 0.0, 0.0), mat_key="MAT_Headliner", bevel=0.01, segs=2)
        ch.add_box((0.10, 0.06, 0.003), center=(sx2 * 0.33, ws_top_y - 0.14, zr_ - 0.025), rot=(-0.12, 0.0, 0.0), mat_key="MAT_Glass")
        ch.add_box((0.16, 0.025, 0.02), center=(sx2 * (B.width(seat_y) * 0.80), seat_y - 0.05, B.zu(seat_y) - 0.11), mat_key="MAT_Interior_Trim", bevel=0.008)
    ch.add_cyl(0.008, 0.05, segs=8, center=(0.0, ws_top_y - 0.10, zr_ - 0.03), mat_key="MAT_Frame")
    ch.add_box((0.25, 0.022, 0.07), center=(0.0, ws_top_y - 0.11, zr_ - 0.08), rot=(0.1, 0.0, 0.0), mat_key="MAT_Frame", bevel=0.012)
    ch.add_box((0.23, 0.004, 0.055), center=(0.0, ws_top_y - 0.123, zr_ - 0.08), rot=(0.1, 0.0, 0.0), mat_key="MAT_Chrome")

    # ---------- techo interior (cielo) ----------
    for cl in ctx["cells"]:
        if cl["part"] == "Chassis" and cl["seg"] >= SG_EDGE and trunk_top_y <= cl["c"].y <= ws_top_y:
            vs = [ch.bm.verts.new(V[a][b] - Vector((0, 0, 0.04))) for a, b in cl["quad"]]
            try:
                f = ch.bm.faces.new(vs[::-1] if cl["side"] > 0 else vs)
                f.material_index = ch.mat_index("MAT_Headliner")
            except ValueError:
                pass

    # ---------- puertas: tarjetas interiores, manetas, retrovisores ----------
    outwardx = lambda sx, y: sx * B.width(y) * 0.985
    for nm, sx, ymid in (("Door_FL", -1.0, door_f0 + 0.12), ("Door_FR", 1.0, door_f0 + 0.12), ("Door_RL", -1.0, door_r0 + 0.12), ("Door_RR", 1.0, door_r0 + 0.12)):
        pk = packs[nm]
        for cl in ctx["cells"]:
            if cl["part"] == nm and cl["seg"] <= I_BELT - 1:
                vs = [pk.bm.verts.new(V[a][b] - piv[nm] + Vector((-sx * 0.075, 0, 0))) for a, b in cl["quad"]]
                try:
                    f = pk.bm.faces.new(vs if cl["side"] > 0 else vs[::-1])
                    f.material_index = pk.mat_index("MAT_Door_Trim")
                except ValueError:
                    pass
        pk.add_box((0.075, 0.22, 0.035), center=local(nm, (outwardx(sx, ymid) + sx * 0.008, ymid, belt - 0.11)), mat_key="MAT_Chrome", bevel=0.01)
        if nm in ("Door_FL", "Door_FR"):
            my = door_f1 - 0.13
            pk.add_box((0.17, 0.12, 0.12), center=local(nm, (sx * (B.width(my) + 0.05), my, belt + 0.055)), mat_key="MAT_Body_Sec", bevel=0.035)
            pk.add_box((0.018, 0.105, 0.095), center=local(nm, (sx * (B.width(my) + 0.05), my - 0.006, belt + 0.055)), rot=(0.0, 0.0, 0.0), mat_key="MAT_Chrome")

    # pilar B: panel negro continuo detras de las juntas (no se ve el interior entre marcos)
    for sx in (-1.0, 1.0):
        yb_ = door_f0 - 0.006
        zb_, zu_ = B.zb(yb_), B.zu(yb_)
        ztop = zb_ + (zu_ - zb_) * 0.52
        xg = B.width(yb_) * 0.835
        ch.add_box((0.03, 0.13, ztop - belt + 0.04), center=(sx * xg, yb_, (ztop + belt - 0.04) * 0.5), mat_key="MAT_Frame")
    # ================= INTERIOR (de cero, proporciones de un SUV compacto real) =================
    zdt = max(seat_z + 0.72, floor_z + 0.66)          # borde superior del salpicadero junto al conductor
    xi = B.width(dash_y) * 0.86                        # semiancho interior a la altura del salpicadero
    zc_ = B.zu(cowl_y - 0.03) - 0.025                  # base del parabrisas
    def _dash_prof(x):
        bow = 0.035 * (1.0 - (x / xi) ** 2)            # el frontal se curva hacia el ocupante en el centro
        return [(cowl_y - 0.03, zc_), (cowl_y - 0.22, zc_ + 0.012), ((dash_y + cowl_y) * 0.5 - 0.06, zdt + 0.055),
                (dash_y + 0.02 - bow, zdt + 0.035), (dash_y - 0.035 - bow, zdt - 0.015), (dash_y - 0.05 - bow, zdt - 0.10)]
    def _dash_face(x):
        bow = 0.035 * (1.0 - (x / xi) ** 2)
        return [(dash_y - 0.05 - bow, zdt - 0.10), (dash_y - 0.02 - bow, zdt - 0.22), (dash_y + 0.06, zdt - 0.34), (dash_y + 0.16, floor_z + 0.24)]
    xs_ = [-xi + 2 * xi * k / 16 for k in range(17)]
    ch.add_loft([[(x, y, z) for y, z in _dash_prof(x)] for x in xs_], mat_key="MAT_Dash_Soft")
    ch.add_loft([[(x, y, z) for y, z in _dash_face(x)] for x in xs_], mat_key="MAT_Interior_Trim")
    # moldura decorativa que recorre el salpicadero
    ch.add_loft([[(x, dash_y - 0.052 - 0.035 * (1 - (x / xi) ** 2) + 0.003 * math.cos(a), zdt - 0.10 + 0.006 * math.sin(a)) for a in (0, 2.1, 4.2)] for x in xs_[1:-1]],
                mat_key="MAT_Dark_Chrome", closed_ring=True)
    # visera del cuadro de instrumentos y cuadro digital
    hood = []
    for k in range(9):
        a = math.pi * k / 8
        hood.append([(seat_x + 0.20 * math.cos(a) * sc, dash_y + 0.02 + dy, zdt + 0.035 + 0.075 * math.sin(a) * sc) for sc, dy in ((1.0, -0.04), (1.0, 0.10), (0.92, 0.12))])
    ch.add_loft(list(zip(*hood)), mat_key="MAT_Dash_Soft")
    ch.add_uv_quad((seat_x - 0.165, dash_y + 0.01, zdt + 0.035), (seat_x + 0.165, dash_y + 0.01, zdt + 0.035),
                   (seat_x + 0.165, dash_y + 0.05, zdt + 0.095), (seat_x - 0.165, dash_y + 0.05, zdt + 0.095), mat_key="MAT_Dash_Gauges")
    # pantalla central flotante y mandos de clima
    ch.add_box((0.27, 0.022, 0.165), center=(0.0, dash_y - 0.03, zdt + 0.06), rot=(-0.18, 0.0, 0.0), mat_key="MAT_Frame", bevel=0.008, segs=2)
    _cs, _sn = math.cos(-0.18), math.sin(-0.18)
    def _scr(dx, dz):
        return (dx, dash_y - 0.047 - dz * _sn, zdt + 0.062 + dz * _cs)
    ch.add_uv_quad(_scr(-0.122, -0.07), _scr(0.122, -0.07), _scr(0.122, 0.07), _scr(-0.122, 0.07), mat_key="MAT_Dash_Gauges")
    for k in range(5):
        ch.add_cyl(0.011, 0.012, segs=10, center=(-0.10 + k * 0.05, dash_y - 0.065, zdt - 0.165), rot=(math.pi * 0.5 + 0.35, 0.0, 0.0), mat_key="MAT_Chrome")
    ch.add_box((0.30, 0.012, 0.05), center=(0.0, dash_y - 0.055, zdt - 0.165), rot=(0.35, 0.0, 0.0), mat_key="MAT_Frame", bevel=0.005)
    # aireadores: centrales verticales y laterales redondos
    for vx in (-0.075, 0.075):
        ch.add_box((0.055, 0.014, 0.085), center=(vx, dash_y - 0.068, zdt - 0.055), mat_key="MAT_Grille", bevel=0.004)
        ch.add_box((0.063, 0.008, 0.093), center=(vx, dash_y - 0.062, zdt - 0.055), mat_key="MAT_Dark_Chrome", bevel=0.004)
    for vx in (-xi + 0.10, xi - 0.10):
        ch.add_cyl(0.042, 0.02, segs=16, center=(vx, dash_y - 0.04, zdt - 0.03), rot=(math.pi * 0.5, 0.0, 0.0), mat_key="MAT_Dark_Chrome")
        ch.add_cyl(0.034, 0.022, segs=16, center=(vx, dash_y - 0.042, zdt - 0.03), rot=(math.pi * 0.5, 0.0, 0.0), mat_key="MAT_Grille")
    # guantera (linea de corte) y tirador
    ch.add_box((0.42, 0.004, 0.004), center=(-seat_x, dash_y - 0.035, zdt - 0.12), mat_key="MAT_Frame")
    ch.add_box((0.42, 0.004, 0.004), center=(-seat_x, dash_y + 0.03, zdt - 0.29), mat_key="MAT_Frame")
    ch.add_box((0.08, 0.012, 0.014), center=(-seat_x + 0.12, dash_y - 0.03, zdt - 0.15), mat_key="MAT_Dark_Chrome", bevel=0.004)
    # consola central: tunel alto con selector, posavasos y reposabrazos con cofre
    cy0, cy1 = dash_y - 0.04, seat_y - 0.30
    def _cons(y):
        k = (y - cy1) / max(0.1, cy0 - cy1)
        h = floor_z + 0.30 + 0.20 * _sm((k - 0.55) / 0.45)
        w = 0.105 + 0.025 * _sm((k - 0.6) / 0.4)
        return [(-w, y, floor_z + 0.02), (-w, y, h - 0.02), (-w + 0.02, y, h), (w - 0.02, y, h), (w, y, h - 0.02), (w, y, floor_z + 0.02)]
    ch.add_loft([_cons(cy1 + (cy0 - cy1) * k / 10) for k in range(11)], mat_key="MAT_Interior_Trim", cap_start=True, cap_end=True)
    yg_ = seat_y + 0.24
    hg_ = floor_z + 0.30 + 0.20 * _sm(((yg_ - cy1) / (cy0 - cy1) - 0.55) / 0.45)
    ch.add_box((0.16, 0.20, 0.006), center=(0.0, yg_, hg_ + 0.003), mat_key="MAT_Dark_Chrome", bevel=0.002)
    ch.add_cyl(0.010, 0.075, segs=8, center=(0.0, yg_, hg_ + 0.04), mat_key="MAT_Frame")
    ch.add_cyl(0.022, 0.04, segs=12, center=(0.0, yg_ - 0.005, hg_ + 0.085), rot=(0.3, 0.0, 0.0), mat_key="MAT_Frame")
    for cx in (-0.045, 0.045):
        ch.add_cyl(0.034, 0.008, segs=14, center=(cx, seat_y + 0.04, floor_z + 0.305), mat_key="MAT_Frame")
    ch.add_box((0.20, 0.30, 0.07), center=(0.0, seat_y - 0.16, floor_z + 0.335), mat_key="MAT_Seat_Fabric", bevel=0.03, segs=2)
    # pedales y reposapies
    for px, w_ in ((seat_x + 0.10, 0.05), (seat_x - 0.02, 0.09)):
        ch.add_box((w_, 0.02, 0.10), center=(px, dash_y + 0.10, floor_z + 0.11), rot=(-0.45, 0.0, 0.0), mat_key="MAT_Frame", bevel=0.004)
    ch.add_box((0.08, 0.18, 0.02), center=(seat_x - 0.20, dash_y + 0.06, floor_z + 0.06), rot=(-0.5, 0.0, 0.0), mat_key="MAT_Dark_Chrome")
    # tapizado de puertas (va en cada puerta: se abre con ella)
    for nm, sx, y0d, y1d in (("Door_FL", -1.0, door_f0, door_f1), ("Door_FR", 1.0, door_f0, door_f1), ("Door_RL", -1.0, door_r0, door_r1), ("Door_RR", 1.0, door_r0, door_r1)):
        pk = packs[nm]
        ya_d, yb_d = y0d + 0.05, min(y1d, cowl_y - 0.12) - 0.05
        zs_ = [floor_z + 0.14, floor_z + 0.40, belt - 0.12, belt - 0.03, belt + 0.005]
        insets = [0.075, 0.070, 0.055, 0.060, 0.045]
        rows = []
        for z_, ins in zip(zs_, insets):
            rows.append([local(nm, (sx * (B.side_x(y_, min(z_, belt - 0.04)) - ins), y_, z_)) for y_ in [ya_d + (yb_d - ya_d) * k / 8 for k in range(9)]])
        pk.add_loft(rows, mat_key="MAT_Dash_Soft")
        ym_ = (ya_d + yb_d) * 0.5
        xin = lambda y_, z_, e: sx * (B.side_x(y_, z_) - e)
        pk.add_box((0.07, (yb_d - ya_d) * 0.62, 0.045), center=local(nm, (xin(ym_, belt - 0.2, 0.10), ym_ - 0.03, belt - 0.20)), mat_key="MAT_Seat_Fabric", bevel=0.018)
        pk.add_box((0.025, 0.12, 0.022), center=local(nm, (xin(ym_ + 0.12, belt - 0.12, 0.075), ym_ + 0.18, belt - 0.11)), mat_key="MAT_Chrome", bevel=0.006)
        pk.add_box((0.05, 0.14, 0.012), center=local(nm, (xin(ym_ - 0.1, belt - 0.17, 0.11), ym_ - 0.12, belt - 0.165)), mat_key="MAT_Frame", bevel=0.004)
        pk.add_cyl(0.065, 0.01, segs=18, center=local(nm, (xin(ym_ + 0.05, floor_z + 0.27, 0.078), ym_ + 0.05, floor_z + 0.27)), rot=(0.0, math.pi * 0.5, 0.0), mat_key="MAT_Grille")
        pk.add_box((0.02, (yb_d - ya_d) * 0.80, 0.07), center=local(nm, (xin(ym_, floor_z + 0.40, 0.08), ym_, floor_z + 0.40)), mat_key="MAT_Seat_Accent", bevel=0.008)

    # ---- zona acristalada lateral (de cero): marcos de chapa que siguen la carroceria, junta negra y lunas
    #      con contorno redondeado y metidas hacia dentro. Se construye en coordenadas metricas (y, h) sobre
    #      la superficie real entre la cintura (G1) y el borde del techo (EDGE). ----
    import bmesh as _bm
    qw0, qw1 = trunk_top_y + 0.06, door_r0 - 0.03

    def _col(y):
        r = B.ring(y)
        return [r[SG_G1], r[SG_G2], r[SG_EDGE]]

    def _g(y):
        c = _col(y)
        return max(0.0, c[2][1] - c[0][1])

    def _P(y, h, sx, off=0.0):
        c = _col(y)
        z = c[0][1] + max(0.0, min(h, c[2][1] - c[0][1]))
        if z <= c[1][1]:
            k = (z - c[0][1]) / max(1e-6, c[1][1] - c[0][1]); x = c[0][0] + (c[1][0] - c[0][0]) * k
        else:
            k = (z - c[1][1]) / max(1e-6, c[2][1] - c[1][1]); x = c[1][0] + (c[2][0] - c[1][0]) * k
        return Vector((sx * (x + off), y, z))

    def _clip(poly, a, b, keep_left=True):
        out = []
        def side(p):
            v = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
            return v if keep_left else -v
        n = len(poly)
        for i in range(n):
            p, q = poly[i], poly[(i + 1) % n]
            sp, sq = side(p), side(q)
            if sp >= 0: out.append(p)
            if (sp >= 0) != (sq >= 0):
                tt = sp / (sp - sq)
                out.append((p[0] + (q[0] - p[0]) * tt, p[1] + (q[1] - p[1]) * tt))
        return out

    def _area(poly):
        return 0.5 * sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))

    def _split(q, conv):
        """parte q en (dentro de conv, [trozos fuera])"""
        rem, outs = q, []
        for i in range(len(conv)):
            a, b = conv[i], conv[(i + 1) % len(conv)]
            o = _clip(rem, a, b, keep_left=False)
            if len(o) >= 3 and abs(_area(o)) > 1e-9: outs.append(o)
            rem = _clip(rem, a, b, keep_left=True)
            if len(rem) < 3: return [], outs
        return (rem if abs(_area(rem)) > 1e-9 else []), outs

    def _offset(poly, d):
        n = len(poly); lines = []
        for i in range(n):
            a, b = poly[i], poly[(i + 1) % n]
            ex, ey = b[0] - a[0], b[1] - a[1]; L = math.hypot(ex, ey) or 1.0
            nx, ny = ey / L, -ex / L  # normal exterior (poligono antihorario)
            lines.append(((a[0] + nx * d, a[1] + ny * d), (ex, ey)))
        out = []
        for i in range(n):
            (p1, d1), (p2, d2) = lines[i - 1], lines[i]
            den = d1[0] * d2[1] - d1[1] * d2[0]
            if abs(den) < 1e-9: out.append(p2); continue
            tt = ((p2[0] - p1[0]) * d2[1] - (p2[1] - p1[1]) * d2[0]) / den
            out.append((p1[0] + d1[0] * tt, p1[1] + d1[1] * tt))
        return out

    def _round(poly, r=0.045, n=4):
        out = []
        m = len(poly)
        for i in range(m):
            p0, p1, p2 = poly[i - 1], poly[i], poly[(i + 1) % m]
            l0, l1 = math.hypot(p1[0] - p0[0], p1[1] - p0[1]), math.hypot(p2[0] - p1[0], p2[1] - p1[1])
            rr = min(r, l0 * 0.45, l1 * 0.45)
            a = (p1[0] + (p0[0] - p1[0]) * rr / l0, p1[1] + (p0[1] - p1[1]) * rr / l0)
            b = (p1[0] + (p2[0] - p1[0]) * rr / l1, p1[1] + (p2[1] - p1[1]) * rr / l1)
            for k in range(n + 1):
                tt = k / n
                out.append(((1 - tt) ** 2 * a[0] + 2 * (1 - tt) * tt * p1[0] + tt * tt * b[0],
                            (1 - tt) ** 2 * a[1] + 2 * (1 - tt) * tt * p1[1] + tt * tt * b[1]))
        return out

    def _win(y0, y1, top_rear_in=0.0, top_front_in=0.0, bot=0.022, mtop=0.038, ns=6):
        """luna antihoraria en (y,h): y crece hacia delante; borde superior sigue el techo"""
        pts = [(y1, bot)]
        ya, yb = y0 + top_rear_in, y1 - top_front_in
        for k in range(ns + 1):
            yy = yb + (ya - yb) * k / ns
            pts.append((yy, max(bot + 0.03, _g(yy) - mtop)))
        pts.append((y0, bot))
        # antihorario visto con y a la derecha y h arriba
        if _area(pts) < 0: pts.reverse()
        return pts

    def _yg(target, y_from, y_to):
        y = y_from; st = 0.01 if y_to > y_from else -0.01
        while (y < y_to) if st > 0 else (y > y_to):
            if _g(y) <= target: return y
            y += st
        return y_to

    def _skin(pk, nm, sx, ylo, yhi, wins, frame_mat):
        loc = (lambda v: v - piv[nm]) if nm != "Chassis" else (lambda v: v)
        segs = [ylo + (yhi - ylo) * i / max(1, int((yhi - ylo) / 0.05)) for i in range(max(1, int((yhi - ylo) / 0.05)) + 1)]
        if nm == "Chassis":
            base_ = [ylo] + [y for y in ys_ if ylo + 0.005 < y < yhi - 0.005] + [yhi]
            segs = []
            for a_, b_ in zip(base_, base_[1:]):
                n_ = max(1, int(round((b_ - a_) / 0.05)))
                segs += [a_ + (b_ - a_) * j / n_ for j in range(n_)]
            segs.append(yhi)
        nh = 6
        seals = [(_round(w, 0.045), _round(_offset(w, 0.013), 0.055)) for w in wins]
        new_vs = []
        def put(poly, mat, off):
            vs = [pk.bm.verts.new(loc(_P(p[0], p[1], sx, off))) for p in poly]
            new_vs.extend(vs)
            try:
                f = pk.bm.faces.new(vs if sx > 0 else list(reversed(vs)))
                f.material_index = pk.mat_index(mat)
                f.smooth = True
                for lp in f.loops:
                    lp[pk.uv_layer].uv = (lp.vert.co.y * 0.55 + 0.5, lp.vert.co.z * 0.55 + 0.5)
            except ValueError:
                pass
        for i in range(len(segs) - 1):
            ya, yb = segs[i], segs[i + 1]
            ga, gb = _g(ya), _g(yb)
            for k in range(nh):
                q = [(ya, ga * k / nh), (yb, gb * k / nh), (yb, gb * (k + 1) / nh), (ya, ga * (k + 1) / nh)]
                if _area(q) < 0: q.reverse()
                rest = [q]
                for gl, sl in seals:
                    nxt = []
                    for pc in rest:
                        ins, outs = _split(pc, sl)
                        nxt.extend(outs)
                        if ins:
                            gi, go = _split(ins, gl)
                            if gi: put(gi, "MAT_Glass", -0.007)
                            for o in go: put(o, "MAT_Frame", 0.0)
                    rest = nxt
                for pc in rest:
                    if len(pc) >= 3: put(pc, frame_mat(pc), 0.0)
        if False:
            near = [v for v in pk.bm.verts if ylo - 0.01 <= v.co.y <= yhi + 0.01 and abs(v.co.x) > 0.3 and v.co.z > belt - 0.15 and v.co.z < belt + 0.02]
            _bm.ops.remove_doubles(pk.bm, verts=list(set(near) | set(new_vs)), dist=6e-4)
        else:
            _bm.ops.remove_doubles(pk.bm, verts=new_vs, dist=2e-5)

    body_or_black = lambda yb0, yb1: (lambda pc: "MAT_Frame" if (yb0 <= sum(p[0] for p in pc) / len(pc) <= yb1) else "MAT_Body_Sec")
    yA = _yg(0.11, door_f0, cowl_y)
    for sx, sfx in ((-1.0, "L"), (1.0, "R")):
        G = 0.002
        # puerta delantera: luna hasta casi el pilar A, marco de chapa alrededor; pilar B negro brillante
        wf = _win(door_f0 + 0.065, min(door_f1, yA) - 0.03, top_front_in=0.03)
        _skin(packs["Door_F" + sfx], "Door_F" + sfx, sx, door_f0 + G, door_f1 - G, [wf], lambda pc: "MAT_Frame" if (sum(p[0] for p in pc) / len(pc) < door_f0 + 0.05 or sum(p[0] for p in pc) / len(pc) > min(door_f1, yA) - 0.045) else "MAT_Body_Sec")
        # puerta trasera: quiebro ascendente en la esquina trasera superior
        wr_ = _win(door_r0 + 0.075, door_r1 - 0.065, top_rear_in=0.07)
        _skin(packs["Door_R" + sfx], "Door_R" + sfx, sx, door_r0 + G, door_r1 - G, [wr_], body_or_black(door_r1 - 0.05, door_r1))
        # custodia trasera trapezoidal en el pilar C y raiz del pilar A (solo chapa)
        wq = _win(qw0 + 0.13, qw1 - 0.07, top_rear_in=0.14, mtop=0.065, bot=0.045)
        _skin(ch, "Chassis", sx, trunk_top_y, door_r0, [wq], lambda pc: "MAT_Body_Sec")
        _skin(ch, "Chassis", sx, door_f1, cowl_y, [], lambda pc: "MAT_Frame")
        # marcos de puerta (jambas) del color de carroceria tras cada junta: la rendija nunca deja ver el interior
        for yj in (door_f1, door_f0, door_r0, door_r1):
            r_ = B.ring(yj)
            prof = [r_[i] for i in range(0, SG_EDGE + 1) if r_[i][1] > B.zlo(yj) + 0.16]
            ch.add_loft([[(sx * (x - 0.016), yj + dy, z) for x, z in prof] for dy in (-0.022, 0.022)], mat_key="MAT_Body_Sec")

    # ---- luneta trasera: superficie del porton con luna redondeada, serigrafia negra y chapa alrededor ----
    tp_ = piv["Trunk"]
    yl0, yl1 = rear_y + 0.16, trunk_top_y - 0.01
    def _top(y):
        r = B.ring(y)
        return [r[NSEG], r[SG_R2], r[SG_R1]]  # centro -> borde interior del techo
    def _PT(y, x, off=0.0):
        c = _top(y)
        xa = abs(x)
        for (x0, z0), (x1, z1) in ((c[0], c[1]), (c[1], c[2])):
            if x0 <= xa <= x1 + 1e-9 or (x1, z1) == c[2]:
                k = (xa - x0) / max(1e-6, x1 - x0); k = max(0.0, min(1.0, k))
                return Vector((x, y, z0 + (z1 - z0) * k + off)) - tp_
        return Vector((x, y, c[2][1] + off)) - tp_
    xw = lambda y: _top(y)[2][0]
    # longitud de arco a lo largo del porton (la luneta esta muy inclinada: se trabaja en metros reales)
    _ys = [yl0 + (yl1 - yl0) * i / 60 for i in range(61)]
    _ss = [0.0]
    for a_, b_ in zip(_ys, _ys[1:]):
        _ss.append(_ss[-1] + math.hypot(b_ - a_, _top(b_)[0][1] - _top(a_)[0][1]))
    S1 = _ss[-1]
    def y_of(s):
        for i in range(60):
            if s <= _ss[i + 1]:
                return _ys[i] + (_ys[i + 1] - _ys[i]) * (s - _ss[i]) / max(1e-6, _ss[i + 1] - _ss[i])
        return yl1
    _PT0 = _PT
    _PT = lambda s, x, off=0.0: _PT0(y_of(s), x, off)
    _xw0 = xw
    xs = lambda s: _xw0(y_of(s))
    base = [(0.07, -xs(0.07) + 0.06), (0.07, xs(0.07) - 0.06), (S1 - 0.06, xs(S1 - 0.06) - 0.09), (S1 - 0.06, -xs(S1 - 0.06) + 0.09)]
    if _area(base) < 0: base.reverse()
    gl = _round(base, 0.07)
    fr = _round(_offset(base, 0.04), 0.10)
    xw = xs
    yl0, yl1 = 0.0, S1
    tk = packs["Trunk"]; tv = []
    def putT(poly, mat, off):
        vs = [tk.bm.verts.new(_PT(p[0], p[1], off)) for p in poly]
        tv.extend(vs)
        try:
            f = tk.bm.faces.new(vs); f.material_index = tk.mat_index(mat)
            for lp in f.loops: lp[tk.uv_layer].uv = (lp.vert.co.x * 0.55 + 0.5, lp.vert.co.y * 0.55 + 0.5)
        except ValueError:
            pass
    ny_ = max(4, int((yl1 - yl0) / 0.05)); nx_ = 10
    for i in range(ny_):
        ya, yb = yl0 + (yl1 - yl0) * i / ny_, yl0 + (yl1 - yl0) * (i + 1) / ny_
        wa, wb = xw(ya) - 0.004, xw(yb) - 0.004
        for k in range(nx_):
            q = [(ya, -wa + 2 * wa * k / nx_), (ya, -wa + 2 * wa * (k + 1) / nx_), (yb, -wb + 2 * wb * (k + 1) / nx_), (yb, -wb + 2 * wb * k / nx_)]
            if _area(q) < 0: q.reverse()
            ins, outs = _split(q, fr)
            for o in outs: putT(o, "MAT_Body_Sec", 0.0)
            if ins:
                gi, go = _split(ins, gl)
                if gi: putT(gi, "MAT_Glass", -0.006)
                for o in go: putT(o, "MAT_Frame", 0.0)
    _bm.ops.remove_doubles(tk.bm, verts=tv, dist=2e-5)

    # molduras negras de cintura (base del cristal) en cada puerta
    for nm, sx, y0d, y1d in (("Door_FL", -1.0, door_f0, door_f1), ("Door_FR", 1.0, door_f0, door_f1), ("Door_RL", -1.0, door_r0, door_r1), ("Door_RR", 1.0, door_r0, door_r1)):
        ym = (y0d + y1d) * 0.5
        line = []
        y_end = (min(y1d, cowl_y - 0.12) - 0.02) if "F" in nm[5:6] else y1d - 0.02
        for k in range(9):
            y_ = y0d + 0.02 + (y_end - y0d - 0.02) * k / 8
            xg_, zg_ = B.ring(y_)[SG_G1]
            line.append((xg_ + 0.004, y_, zg_ + 0.008))
        tube = [[local(nm, (sx * (x_ + 0.005 * (1 + math.cos(2 * math.pi * j / 6)) * 0.5), y_, z_ + 0.007 * math.sin(2 * math.pi * j / 6))) for j in range(6)] for x_, y_, z_ in line]
        packs[nm].add_loft(tube, mat_key="MAT_Frame", closed_ring=True)

    # ---------- capó: refuerzo inferior ----------
    rows_h = []
    for k in range(13):
        y_ = cowl_y + 0.01 + (front_y - 0.36 - cowl_y - 0.01) * k / 12
        r_ = B.ring(y_)
        pts_ = [r_[i] for i in (SG_STEP, SG_G1, SG_G2, SG_EDGE, SG_R1, SG_R2, NSEG)]
        row = [(-x, y_, z - 0.014) for x, z in pts_] + [(x, y_, z - 0.014) for x, z in reversed(pts_[:-1])]
        rows_h.append(row[::-1] if False else row)
    ch.add_loft(rows_h, mat_key="MAT_Body_Sec")
    hd = packs["Hood"]
    pass

    # ---------- parachoque delantero y frontal ----------
    bf = packs["Bumper_F"]
    _add_plate_panel(bf, front_y + 0.012, 0.62, +1.0)
    def _hood_rib(pk, piv_, x, y0, y1, w, key, lift=0.010, n=5):
        for k in range(n):
            ya = y0 + (y1 - y0) * k / n
            yb = y0 + (y1 - y0) * (k + 1) / n
            za, zb = B.zu(ya), B.zu(yb)
            ym = (ya + yb) * 0.5
            ln = math.hypot(yb - ya, zb - za) + 0.004
            th = math.atan2(zb - za, yb - ya)
            pk.add_box((w, ln, 0.014), center=(x - piv_.x, ym - piv_.y, (za + zb) * 0.5 + lift - piv_.z), rot=(th, 0.0, 0.0), mat_key=key, bevel=0.005)
    hp = piv["Hood"]
    for sxx in (-1.0, 1.0):
        _hood_rib(hd, hp, sxx * 0.27, cowl_y + 0.16, front_y - 0.42, 0.075, "MAT_Body_Sec")
        for k in range(4):
            yv = front_y - 0.62 - k * 0.045
            _hood_rib(hd, hp, sxx * 0.50, yv, yv + 0.028, 0.20, "MAT_Dark_Chrome", lift=0.004, n=1)
    # cowl negro, limpiaparabrisas y salpicadero exterior
    ch.add_box((hw0 * 1.50, 0.085, 0.012), center=(0.0, cowl_y + 0.015, B.zu(cowl_y) - 0.004), mat_key="MAT_Trim", bevel=0.004)
    for wx, wl, wa in ((-0.52, 0.52, 0.10), (0.08, 0.46, 0.06)):
        yw = cowl_y - 0.075
        ch.add_box((wl, 0.014, 0.010), center=(wx, yw, B.zu(yw) + 0.012), rot=(math.atan2(B.zu(yw - 0.1) - B.zu(yw), -0.1) * 0.0, 0.0, wa), mat_key="MAT_Trim")
    # ---------- luces, rejillas y tomas: calcas a ras de chapa (siguen la curva exacta) ----------
    import patrol_decals as PD
    DC = PD.Decaler(ctx)
    Ou = DC.O.u
    UE = DC.U_end
    ufx = lambda x: UE - x                      # morro: |x| sobre la tapa delantera
    urx = lambda x: x                           # cola: |x| sobre la tapa trasera
    us = lambda y: Ou(B.width(y), y)            # costado a la altura y

    for sd, nm in ((-1.0, "Headlight_L"), (1.0, "Headlight_R")):
        hl = MeshPack(mats)
        u_in, u_t = ufx(0.33), us(front_y - 0.40)
        shape = PD.quad(u_in, u_t, 0.726, 0.828, 0.792, 0.840)
        DC.paint(hl, shape, sd, "MAT_Dark_Chrome", off=0.002)
        DC.paint(hl, PD.quad(u_in + 0.012, u_t - 0.03, 0.810, 0.819, 0.822, 0.830), sd, "MAT_DRL_L" if sd < 0 else "MAT_DRL_R", off=0.004)
        for k, du in enumerate((0.075, 0.175)):
            DC.paint(hl, PD.ngon(u_in - du, 0.768, 0.036, 0.034), sd, "MAT_Chrome", off=0.0035)
            DC.paint(hl, PD.ngon(u_in - du, 0.768, 0.025, 0.024), sd, "MAT_Headlight_L" if sd < 0 else "MAT_Headlight_R", off=0.005)
        DC.paint(hl, PD.quad(u_t + 0.10, u_t + 0.02, 0.798, 0.816, 0.806, 0.824), sd, "MAT_Indicator_L" if sd < 0 else "MAT_Indicator_R", off=0.004)
        DC.paint(hl, shape, sd, "MAT_Glass_Lamp", off=0.008)
        hl.finalize(nm, parent=root, smooth_angle=35.0, recalc=False)

    for sd in (-1.0, 1.0):
        # rejilla superior con perfil cromado y firma LED azul
        DC.paint(bf, PD.quad(ufx(0.30), UE, 0.734, 0.826, 0.734, 0.826), sd, "MAT_Grille", off=0.002)
        DC.paint(bf, PD.quad(ufx(0.30), UE, 0.826, 0.836, 0.826, 0.836), sd, "MAT_Chrome", off=0.003)
        DC.paint(bf, PD.quad(ufx(0.29), ufx(0.04), 0.750, 0.758, 0.750, 0.758), sd, "MAT_LED_Left" if sd < 0 else "MAT_LED_Right", off=0.0035)
        # toma inferior y antinieblas
        DC.paint(bf, PD.quad(ufx(0.46), UE, 0.400, 0.530, 0.400, 0.530), sd, "MAT_Grille", off=0.002)
        DC.paint(bf, PD.quad(ufx(0.47), UE, 0.530, 0.540, 0.530, 0.540), sd, "MAT_Trim", off=0.003)
        uf = us(front_y - 0.10)
        DC.paint(bf, PD.ngon(uf, 0.455, 0.060, 0.042, 14), sd, "MAT_Trim", off=0.002)
        DC.paint(bf, PD.ngon(uf, 0.455, 0.036, 0.026, 14), sd, "MAT_DRL_L" if sd < 0 else "MAT_DRL_R", off=0.0045)
    bc = ch
    em = PD.ngon(UE, 0.782, 0.030, 0.022, 14)
    for sd in (-1.0, 1.0):
        DC.paint(bf, [p for p in em if (p[0] <= UE + 1e-9)] + [(UE, 0.760), (UE, 0.804)], sd, "MAT_Chrome", off=0.0045)

    # ---------- parachoques trasero ----------
    br = packs["Bumper_R"]
    _add_plate_panel(br, rear_y - 0.012, 0.60, -1.0)
    for sd in (-1.0, 1.0):
        DC.paint(br, PD.quad(0.0, us(rear_y + 0.55), 0.385, 0.470, 0.385, 0.470), sd, "MAT_Trim", off=0.002)
        DC.paint(br, PD.quad(0.43, 0.585, 0.502, 0.524, 0.502, 0.524), sd, "MAT_Taillight_L" if sd < 0 else "MAT_Taillight_R", off=0.003)

    # ---------- pilotos traseros envolventes (en la aleta, el porton queda libre) ----------
    for sd, nm in ((-1.0, "Taillight_L"), (1.0, "Taillight_R")):
        tl = MeshPack(mats)
        u_in, u_t = urx(0.475), us(rear_y + 0.36)
        shape = PD.quad(u_in, u_t, 0.775, 0.885, 0.805, 0.862)
        mt = "MAT_Taillight_L" if sd < 0 else "MAT_Taillight_R"
        DC.paint(tl, shape, sd, mt, off=0.002)
        DC.paint(tl, PD.quad(u_in + 0.01, u_t - 0.02, 0.858, 0.870, 0.842, 0.852), sd, "MAT_Dark_Chrome", off=0.0035)
        DC.paint(tl, PD.quad(u_in + 0.01, u_in + 0.10, 0.786, 0.812, 0.788, 0.814), sd, "MAT_Letter_Light", off=0.0035)
        DC.paint(tl, PD.quad(u_in + 0.12, u_t - 0.04, 0.792, 0.806, 0.812, 0.824), sd, "MAT_Indicator_L" if sd < 0 else "MAT_Indicator_R", off=0.0035)
        DC.paint(tl, shape, sd, "MAT_Glass_Lamp", off=0.007)
        tl.finalize(nm, parent=root, smooth_angle=35.0, recalc=False)

    # ---------- techo: barras, aleta de tiburon, baliza ----------
    ycen = (ws_top_y + trunk_top_y) * 0.5
    zroof = B.zu(ycen)
    ch.add_box((0.045, 0.20, 0.05), center=(0.0, trunk_top_y + 0.35, B.zu(trunk_top_y + 0.35) + 0.035), rot=(0.18, 0.0, 0.0), mat_key="MAT_Trim", bevel=0.015)
    lb = MeshPack(mats)
    z_lb = B.zu(-0.55) + 0.010
    _lightbar(lb, z_lb, -0.55, 1.30)
    rr_ = B.ring(-0.55)
    xe, ze = rr_[SG_EDGE]
    for sxx in (-1.0, 1.0):
        lb.add_box((0.09, 0.13, 0.008), center=(sxx * 0.60, -0.55, z_lb - 0.002), mat_key="MAT_Trim", bevel=0.003)  # taco de goma
        # gancho/soporte de acero que baja del pie hasta el canal del marco de puerta
        x0, z0 = 0.62, z_lb + 0.012
        x1, z1 = xe + 0.004, ze - 0.012
        L = math.hypot(x1 - x0, z1 - z0)
        lb.add_box((L, 0.035, 0.005), center=(sxx * (x0 + x1) * 0.5, -0.55, (z0 + z1) * 0.5), rot=(0.0, -sxx * math.atan2(z1 - z0, x1 - x0), 0.0), mat_key="MAT_Dark_Chrome")
        lb.add_box((0.006, 0.035, 0.03), center=(sxx * (x1 + 0.002), -0.55, z1 - 0.012), mat_key="MAT_Dark_Chrome")
    lb.finalize("Lightbar", parent=root, smooth_angle=35.0)

    # ---------- detalles exteriores realistas ----------
    for sxx in (-1.0, 1.0):
        pass
    ch.add_cyl(0.006, 0.34, segs=5, center=(0.30, trunk_top_y + 0.60, B.zu(trunk_top_y + 0.60) + 0.17), rot=(-0.12, 0.10, 0.0), mat_key="MAT_Trim")
    ch.add_cyl(0.006, 0.30, segs=5, center=(-0.62, ycen - 0.50, zroof + 0.17), rot=(0.0, 0.0, 0.0), mat_key="MAT_Trim")

    ch.add_box((hw0 * 1.20, 0.03, 0.07), center=(0.0, rear_y + 0.10, 0.715), mat_key="MAT_Trim")
    ch.add_box((hw0 * 1.20, 0.30, 0.03), center=(0.0, rear_y + 0.20, 0.69), mat_key="MAT_Trim")

    # alerón de techo con tercera luz de freno
    ys_sp = trunk_top_y + 0.02
    th_sp = math.atan2(B.zu(ys_sp + 0.1) - B.zu(ys_sp - 0.1), 0.2)
    ch.add_box((hw0 * 1.30, 0.15, 0.028), center=(0.0, ys_sp - 0.05, B.zu(ys_sp - 0.05) + 0.010), rot=(th_sp, 0.0, 0.0), mat_key="MAT_Body_Sec", bevel=0.012, segs=2)
    yl3 = ys_sp - 0.118; zl3 = B.zu(ys_sp - 0.05) - 0.004
    ch.add_box((0.50, 0.035, 0.030), center=(0.0, yl3 + 0.010, zl3), rot=(th_sp, 0.0, 0.0), mat_key="MAT_Frame", bevel=0.008, segs=2)
    for k in range(12):
        ch.add_box((0.030, 0.006, 0.012), center=(-0.209 + k * 0.038, yl3 - 0.006, zl3), rot=(th_sp, 0.0, 0.0), mat_key="MAT_Taillight_R")
    ch.add_box((0.49, 0.008, 0.026), center=(0.0, yl3 - 0.011, zl3), rot=(th_sp, 0.0, 0.0), mat_key="MAT_Glass_Lamp", bevel=0.004)

    # ---------- equipamiento del maletero ----------
    _add_trunk_equipment(root, mats, rear_y + 0.52, floor_z + 0.32)

    # ---------- objetos finales ----------
    objs = {}
    for nm, pk in packs.items():
        if len(pk.bm.faces) == 0:
            continue
        objs[nm] = pk.finalize(nm, parent=root, loc=tuple(piv[nm]), smooth_angle=46.0, recalc=False)

    # animaciones de partes moviles
    for nm, ang in (("Door_FL", -66.0), ("Door_FR", 66.0), ("Door_RL", -64.0), ("Door_RR", 64.0)):
        create_hinge_animation(objs[nm], "Open_" + nm, "Z", ang, open_anim=True)
        create_hinge_animation(objs[nm], "Close_" + nm, "Z", ang, open_anim=False)
    create_hinge_animation(objs["Hood"], "Open_Hood", "X", 54.0, open_anim=True)
    create_hinge_animation(objs["Hood"], "Close_Hood", "X", 54.0, open_anim=False)
    create_hinge_animation(objs["Trunk"], "Open_Trunk", "X", -78.0, open_anim=True)
    create_hinge_animation(objs["Trunk"], "Close_Trunk", "X", -78.0, open_anim=False)

    # rotulos
    if spec.get("hood_text"):
        hy = (front_y + cowl_y) * 0.5 + 0.1
        ang = math.atan2(B.zu(hy + 0.1) - B.zu(hy - 0.1), 0.2)
        add_curved_decal_text(objs["Hood"], spec["hood_text"], spec.get("hood_text_mat", "MAT_Letter_Light"), mats,
                              (0.0, hy - piv["Hood"].y, B.zu(hy) + 0.026 - piv["Hood"].z), (math.radians(180) + ang * 0 - ang, 0.0, math.pi), font_size=0.14)
    if spec.get("side_text") and "Trunk" in objs:
        tp = piv["Trunk"]
        add_curved_decal_text(objs["Trunk"], spec["side_text"], spec.get("side_text_mat", "MAT_Letter_Side"), mats,
                              (0.0 - tp.x, rear_y - 0.010 - tp.y, 0.800 - tp.z), (math.pi * 0.5, 0.0, 0.0), font_size=0.075)
    if spec.get("side_text"):
        for nm, sxx in (("Door_FL", -1.0), ("Door_FR", 1.0)):
            ty = door_f0 + 0.46
            d = objs[nm]
            add_curved_decal_text(d, spec["side_text"], spec.get("side_text_mat", "MAT_Letter_Side"), mats,
                                  (sxx * (B.width(ty) * 1.0 + 0.014) - d.location.x, ty - d.location.y, belt - 0.40 - d.location.z),
                                  (math.pi * 0.5, 0.0, -math.pi * 0.5 if sxx < 0 else math.pi * 0.5), font_size=0.11)

    # ruedas
    track_x = hw0 - ww * 0.60
    for wname, sxx, ay in (("Wheel_FL", -1.0, B.ax_f), ("Wheel_FR", 1.0, B.ax_f), ("Wheel_RL", -1.0, B.ax_r), ("Wheel_RR", 1.0, B.ax_r)):
        build_wheel(wname, wr, ww, mats, root, (sxx * track_x, ay, wr - 0.09), left_side=(sxx < 0), spokes=5, twin_spokes=True, offroad=False, tire_segs=spec.get("tire_segs", 24))

    _empty("Seat_driver", (seat_x, seat_y, seat_z), root)
    _empty("Seat_passenger", (-seat_x, seat_y, seat_z), root)
    _empty("Seat_rear_left", (seat_x, rear_seat_y, seat_z - 0.03), root)
    _empty("Seat_rear_right", (-seat_x, rear_seat_y, seat_z - 0.03), root)
    _empty("DoorAnchor_FL", (-hw0 - 0.46, seat_y + 0.08, 0.0), root)
    return root


