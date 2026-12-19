"""Calcas a ras de chapa para el patrulla hero.

Proyecta formas 2D sobre la carroceria real: u = recorrido del contorno en planta (cola -> costado -> morro),
v = altura. Recorta cada cara de la chapa contra la forma (Sutherland-Hodgman) y la desplaza unos mm
por su normal. Asi faros, pilotos, rejillas y tomas siguen la curva exacta sin piezas pegadas ni huecos.
"""
import math
from mathutils import Vector


class Outline:
    def __init__(self, B, ys):
        L2 = B.L2
        pts = [(0.0, -L2), (B.width(-L2), -L2)]
        pts += [(B.width(y), y) for y in ys[1:-1]]
        pts += [(B.width(L2), L2), (0.0, L2)]
        self.pts = pts
        S = [0.0]
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            S.append(S[-1] + math.hypot(x1 - x0, y1 - y0))
        self.S = S
        self.U_end = S[-1]
        self._cache = {}

    def u(self, x, y):
        key = (round(abs(x), 5), round(y, 5))
        if key in self._cache:
            return self._cache[key]
        ax = abs(x)
        best_d, best_u = 1e9, 0.0
        P = self.pts
        for k in range(len(P) - 1):
            (x0, y0), (x1, y1) = P[k], P[k + 1]
            dx, dy = x1 - x0, y1 - y0
            L = dx * dx + dy * dy
            t = 0.0 if L < 1e-12 else max(0.0, min(1.0, ((ax - x0) * dx + (y - y0) * dy) / L))
            px, py = x0 + dx * t, y0 + dy * t
            d = (ax - px) ** 2 + (y - py) ** 2
            if d < best_d:
                best_d, best_u = d, self.S[k] + t * math.sqrt(L)
        self._cache[key] = best_u
        return best_u


def _newell(P):
    n = Vector((0.0, 0.0, 0.0))
    for a, b in zip(P, P[1:] + P[:1]):
        n.x += (a.y - b.y) * (a.z + b.z)
        n.y += (a.z - b.z) * (a.x + b.x)
        n.z += (a.x - b.x) * (a.y + b.y)
    return n


def collect_faces(ctx, parts=("Chassis", "Bumper_F", "Bumper_R")):
    """Caras de chapa (posiciones de mundo) con normal hacia fuera y lado (+1/-1)."""
    B, V = ctx["B"], ctx["V"]
    L2 = B.L2
    out = []
    polys = [[V[a][b] for a, b in cl["quad"]] for cl in ctx["cells"] if cl["part"] in parts]
    polys += [P for part, P in ctx["cap_faces"] if part in parts]
    for P in polys:
        c = sum(P, Vector()) / len(P)
        n = _newell(P)
        if n.length < 1e-9:
            continue
        n.normalize()
        hint = Vector((c.x, 0.0, c.z - 0.55))
        if abs(c.y) > L2 - 0.45:
            hint.y = math.copysign(1.0, c.y) * (abs(c.y) - (L2 - 0.45)) * 4.0
        if n.dot(hint) < 0:
            n = -n
        if math.hypot(n.x, n.y) < 0.30:   # techo/capo/bajos: fuera
            continue
        side = 1.0 if c.x >= 0 else -1.0
        out.append((P, n, side))
    return out


def _clip(poly, cpoly):
    """poly: lista de (u, v, P). cpoly: convexo CCW en (u, v)."""
    out = poly
    m = len(cpoly)
    for k in range(m):
        if not out:
            break
        (ax, ay), (bx, by) = cpoly[k], cpoly[(k + 1) % m]
        ex, ey = bx - ax, by - ay

        def inside(p):
            return ex * (p[1] - ay) - ey * (p[0] - ax) >= -1e-9

        def inter(p, q):
            d1 = ex * (p[1] - ay) - ey * (p[0] - ax)
            d2 = ex * (q[1] - ay) - ey * (q[0] - ax)
            t = d1 / (d1 - d2) if abs(d1 - d2) > 1e-12 else 0.0
            return (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t, p[2].lerp(q[2], t))

        inp, out = out, []
        for i in range(len(inp)):
            cur, prv = inp[i], inp[i - 1]
            ci, pi_ = inside(cur), inside(prv)
            if ci:
                if not pi_:
                    out.append(inter(prv, cur))
                out.append(cur)
            elif pi_:
                out.append(inter(prv, cur))
    return out


def _ccw(poly):
    a = 0.0
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        a += x0 * y1 - x1 * y0
    return poly if a > 0 else poly[::-1]


class Decaler:
    def __init__(self, ctx):
        self.O = Outline(ctx["B"], ctx["ys"])
        self.faces = collect_faces(ctx)
        self.U_end = self.O.U_end
        self.fuv = []
        for P, n, side in self.faces:
            uv = [(self.O.u(p.x, p.y), p.z) for p in P]
            us = [q[0] for q in uv]
            vs = [q[1] for q in uv]
            self.fuv.append((uv, (min(us), max(us), min(vs), max(vs))))

    def paint(self, pk, shape, side, mat, off=0.003):
        """Pinta la forma convexa `shape` [(u, v), ...] en el lado `side` dentro del pack pk (coords de mundo)."""
        cp = _ccw(list(shape))
        cu0, cu1 = min(p[0] for p in cp), max(p[0] for p in cp)
        cv0, cv1 = min(p[1] for p in cp), max(p[1] for p in cp)
        mi = pk.mat_index(mat)
        n_made = 0
        for (P, n, fside), (uv, (u0, u1, v0, v1)) in zip(self.faces, self.fuv):
            if fside != side or u1 < cu0 or u0 > cu1 or v1 < cv0 or v0 > cv1:
                continue
            poly = [(uv[k][0], uv[k][1], P[k]) for k in range(len(P))]
            res = _clip(poly, cp)
            if len(res) < 3:
                continue
            pts = [q[2] + n * off for q in res]
            nn = _newell(pts)
            if nn.length < 1e-10:
                continue
            if nn.dot(n) < 0:
                pts = pts[::-1]
            try:
                f = pk.bm.faces.new([pk.bm.verts.new(p) for p in pts])
                f.material_index = mi
                for lp in f.loops:
                    lp[pk.uv_layer].uv = (lp.vert.co.y * 2.0, lp.vert.co.z * 2.0)
                n_made += 1
            except ValueError:
                pass
        return n_made

    def at(self, u, v, side):
        """Punto y normal de la chapa en (u, v)."""
        best = None
        for (P, n, fside), (uv, (u0, u1, v0, v1)) in zip(self.faces, self.fuv):
            if fside != side or not (u0 - 1e-6 <= u <= u1 + 1e-6 and v0 - 1e-6 <= v <= v1 + 1e-6):
                continue
            for k in range(1, len(P) - 1):
                a, b, c = uv[0], uv[k], uv[k + 1]
                d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
                if abs(d) < 1e-12:
                    continue
                l1 = ((b[1] - c[1]) * (u - c[0]) + (c[0] - b[0]) * (v - c[1])) / d
                l2 = ((c[1] - a[1]) * (u - c[0]) + (a[0] - c[0]) * (v - c[1])) / d
                l3 = 1.0 - l1 - l2
                if min(l1, l2, l3) >= -1e-6:
                    return P[0] * l1 + P[k] * l2 + P[k + 1] * l3, n
        return best


def ngon(cu, cv, ru, rv, n=12, rot=0.0):
    return [(cu + ru * math.cos(rot + 2 * math.pi * k / n), cv + rv * math.sin(rot + 2 * math.pi * k / n)) for k in range(n)]


def quad(u0, u1, v0b, v0t, v1b, v1t):
    """Trapecio: en u0 va de v0b a v0t, en u1 de v1b a v1t."""
    return [(u0, v0b), (u1, v1b), (u1, v1t), (u0, v0t)]
