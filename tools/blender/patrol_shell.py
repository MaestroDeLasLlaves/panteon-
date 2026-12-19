"""Carrocería lateral continua del patrulla (guardabarros delantero, aleta trasera, ventanilla de aleta,
montante C inclinado). Un solo parche por lado con estaciones densas en los arcos de rueda, abombado
de pasos de rueda y franja de librea; compatible con los parachoques/capó existentes (mismas funciones
half_w/tumble), pensado para pocos polígonos (apto móvil)."""
import math
from mathutils import Vector


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _stations(y0, y1, step, must=(), axles=(), r_arch=0.0):
    """Estaciones en y (ascendentes): paso base + semicírculo denso en cada arco + y obligatorias."""
    lo, hi = min(y0, y1), max(y0, y1)
    ys = {round(lo, 4), round(hi, 4)}
    n = max(1, int(round((hi - lo) / step)))
    for i in range(n + 1):
        ys.add(round(lo + (hi - lo) * i / n, 4))
    for m in must:
        if lo < m < hi:
            ys.add(round(m, 4))
    for ax in axles:
        for k in range(0, 17):
            y = ax + math.cos(math.pi * k / 16.0) * r_arch
            if lo < y < hi:
                ys.add(round(y, 4))
    out = sorted(ys)
    merged = [out[0]]
    for y in out[1:]:
        if y - merged[-1] > 0.0025:
            merged.append(y)
    return merged


def _flare(y, z, ax_y, ax_z, r_arch, belt_z, amp=0.034):
    """Abombado suave alrededor del arco (solo por debajo de la cintura)."""
    d = math.hypot(y - ax_y, z - ax_z)
    s = 1.0 - _smooth((d - r_arch) / 0.17)
    return amp * s * (1.0 - _smooth((z - (belt_z - 0.22)) / 0.2))


def add_side_patch(mp, sx, ys, zb_fn, zt_fn, x_fn, mat_body, stripe_mat, stripe_z, glass_box=None, y_ref=None, part="all"):
    """Malla (y_i, nivel_k) con niveles clave; material por centroide (carrocería / librea / cristal)."""
    belt = stripe_z[2]
    s0, s1 = stripe_z[0], stripe_z[1]
    rows = []
    for y in ys:
        zb, zt = zb_fn(y), zt_fn(y)
        zt = max(zt, zb + 0.004)
        if part == "lower":
            lv = [zb, (zb + s0) * 0.5, s0, s1, belt, zt]
        elif part == "upper":
            lv = [zb, belt + 0.06, (belt + 0.06 + zt - 0.10) * 0.5, zt - 0.10, zt]
        else:
            lv = [zb, (zb + s0) * 0.5, s0, s1, belt, belt + 0.06, (belt + 0.06 + zt - 0.10) * 0.5, zt - 0.10, zt]
        zs = []
        prev = zb
        for z in lv:
            z = min(max(z, prev), zt)
            zs.append(z)
            prev = z
        rows.append([(sx * x_fn(y, z), y, z) for z in zs])
    bm = mp.bm
    vg = [[bm.verts.new(Vector(p)) for p in r] for r in rows]
    y_lo, y_hi = ys[0], ys[-1]
    for i in range(len(rows) - 1):
        for k in range(len(rows[0]) - 1):
            a, b, c, d = vg[i][k], vg[i + 1][k], vg[i + 1][k + 1], vg[i][k + 1]
            ycen = (rows[i][k][1] + rows[i + 1][k][1]) * 0.5
            zcen = (rows[i][k][2] + rows[i + 1][k + 1][2]) * 0.5
            key = mat_body
            is_stripe = False
            if stripe_mat and s0 - 1e-4 <= zcen <= s1 + 1e-4:
                key, is_stripe = stripe_mat, True
            if glass_box and glass_box[0] <= ycen <= glass_box[1] and glass_box[2] <= zcen <= glass_box[3](ycen):
                key = "MAT_Glass"
            try:
                f = bm.faces.new([a, b, c, d] if sx > 0 else [a, d, c, b])
            except ValueError:
                continue
            f.material_index = mp.mat_index(key)
            for loop in f.loops:
                co = loop.vert.co
                if is_stripe:
                    loop[mp.uv_layer].uv = ((co.y - y_lo) / max(0.01, y_hi - y_lo), (co.z - s0) / max(0.01, s1 - s0))
                else:
                    loop[mp.uv_layer].uv = (co.y * 0.55 + 0.5, co.z * 0.55 + 0.5)


def add_patrol_shell(mp, sx, g):
    """g: dict con parámetros del coche (ver llamada en vehicle_bodies)."""
    half_w, tumble = g["half_w"], g["tumble"]
    belt, H, gc = g["belt_z"], g["H"], g["ground_clr"]
    r_arch = g["r_arch"]
    ax_f, ax_r, wr = g["ax_f"], g["ax_r"], g["wr"]

    def x_fn(y, z):
        e = _flare(y, z, ax_f, wr, r_arch, belt) + _flare(y, z, ax_r, wr, r_arch, belt)
        return half_w(y) + tumble(z) + e

    def arch_z(y, ax):
        dy = y - ax
        return wr + math.sqrt(max(0.0, r_arch * r_arch - dy * dy)) if abs(dy) < r_arch else 0.0

    stripe = (belt - 0.26, belt - 0.06, belt)
    # --- Guardabarros delantero: de la puerta al morro, borde superior inclinado hasta la línea del capó
    y_a, y_b = g["door_f1"], g["y_bumper_f"]
    ys = _stations(y_a, y_b, 0.10, axles=(ax_f,), r_arch=r_arch)

    def zb_f(y):
        return max(gc + 0.03, arch_z(y, ax_f))

    def zt_f(y):
        t = (y - y_a) / (y_b - y_a)
        return (belt - 0.01) * (1.0 - t) + g["z_hood_nose"] * t

    add_side_patch(mp, sx, ys, zb_f, zt_f, x_fn, g["fender_mat"], g["stripe_mat"], stripe)

    # --- Aleta trasera + montante C: de la puerta trasera al borde del portón
    y_front = g["door_r0"] if g["has_rear_doors"] else g["door_f0"] - 0.02
    y_back = g["rear_y"] + 0.14
    qw0 = max(g["rear_y"] + 0.56, g["trunk_top_y"] + 0.10) if g["hatchback"] else g["trunk_top_y"] - 0.18
    qw1 = y_front - 0.02
    must = (g["trunk_top_y"], g["y_bumper_r"], g["y_bumper_r"] - 0.003, qw0, qw1)
    ys = _stations(y_back, y_front, 0.10, must=must, axles=(ax_r,), r_arch=r_arch)
    roof_z = H - 0.02
    t_top = g["trunk_top_y"]

    def zb_r(y):
        if y < g["y_bumper_r"]:
            return belt + 0.02
        return max(gc + 0.03, arch_z(y, ax_r))

    def zt_r(y):
        if y >= t_top:
            return roof_z
        u = (t_top - y) / max(0.01, (t_top - y_back))
        return roof_z + (belt + 0.05 - roof_z) * u

    gbox = None
    if qw1 > qw0 + 0.10:
        gbox = (qw0, qw1, belt + 0.06, lambda y: roof_z - 0.10 - 0.16 * (1.0 - _smooth((y - qw0) / max(0.05, qw1 - qw0))))
    # Parte baja (hasta la cintura, termina en el parachoques sin pared) y parte alta (cintura -> techo/montante C)
    ys_low = [y for y in ys if y >= g["y_bumper_r"] - 1e-6]
    add_side_patch(mp, sx, ys_low, lambda y: max(gc + 0.03, arch_z(y, ax_r)), lambda y: belt + 0.02, x_fn, g["fender_mat"], g["stripe_mat"], stripe, part="lower")
    add_side_patch(mp, sx, ys, lambda y: belt + 0.02, zt_r, x_fn, g["fender_mat"], g["stripe_mat"], stripe, glass_box=gbox, part="upper")

    # --- Remate interior del montante C (listón superior hacia el portón) para que no sea una chapa hueca
    cap = []
    for y in [v for v in ys if v <= t_top + 1e-6]:
        zt = zt_r(y)
        xo = x_fn(y, zt)
        cap.append([(sx * xo, y, zt), (sx * (xo - 0.13), y, zt - 0.025), (sx * (xo - 0.15), y, zt - 0.09)])
    bm = mp.bm
    vg = [[bm.verts.new(Vector(p)) for p in r] for r in cap]
    mi = mp.mat_index(g["roof_mat"])
    for i in range(len(cap) - 1):
        for k in range(2):
            a, b, c, d = vg[i][k], vg[i + 1][k], vg[i + 1][k + 1], vg[i][k + 1]
            try:
                f = bm.faces.new([a, b, c, d] if sx > 0 else [a, d, c, b])
            except ValueError:
                continue
            f.material_index = mi
            for loop in f.loops:
                co = loop.vert.co
                loop[mp.uv_layer].uv = (co.y * 0.55 + 0.5, co.z * 0.55 + 0.5)
