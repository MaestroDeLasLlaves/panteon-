"""Procedural NumPy texture generator for Blender 4.3 vehicles (packed into GLB)."""
import bpy
import numpy as np

# Minimal 5x7 crisp bitmap font for plates, signage, and gauge labels
_FONT_5X7 = {
    '0': ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    '1': ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    '2': ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
    '3': ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    '4': ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    '5': ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    '6': ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
    '7': ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    '8': ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    '9': ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
    'A': ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    'B': ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    'C': ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
    'D': ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    'E': ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    'F': ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    'G': ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
    'H': ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    'I': ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
    'J': ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
    'K': ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    'L': ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    'M': ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    'N': ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    'O': ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    'P': ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    'Q': ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
    'R': ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    'S': ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    'T': ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    'U': ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    'V': ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    'W': ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
    'X': ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    'Y': ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    'Z': ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
    '-': ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    '.': ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
    '/': ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
    ' ': ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
}


def _to_blender_image(name: str, rgba: np.ndarray, colorspace: str = "sRGB") -> bpy.types.Image:
    """Upload uint8 HxWx4 array, save real PNG to temp disk, reload & pack into Blender/GLB."""
    import os, tempfile
    existing = bpy.data.images.get(name)
    if existing is not None:
        bpy.data.images.remove(existing)
    h, w, _ = rgba.shape
    img = bpy.data.images.new(name=name, width=w, height=h, alpha=True, float_buffer=False)
    flipped = np.flipud(rgba).astype(np.float32) / 255.0
    img.pixels.foreach_set(flipped.ravel())
    img.colorspace_settings.name = colorspace
    tmp_path = os.path.join(tempfile.gettempdir(), f"vp_tex_{name}.png")
    img.filepath_raw = tmp_path
    img.file_format = "PNG"
    img.save()
    img.pack()
    try:
        os.remove(tmp_path)
    except OSError:
        pass
    return img


def _draw_text(rgba: np.ndarray, text: str, x0: int, y0: int, scale: int, color, bold: bool = True) -> None:
    """Rasterize crisp scaled text on RGBA uint8 buffer."""
    h, w, _ = rgba.shape
    col = np.array(color, dtype=np.uint8)
    cx = x0
    for ch in text.upper():
        pat = _FONT_5X7.get(ch, _FONT_5X7[' '])
        for r_idx, row in enumerate(pat):
            for c_idx, val in enumerate(row):
                if val == '1':
                    px0 = max(0, cx + c_idx * scale)
                    px1 = min(w, px0 + scale + (1 if bold and scale >= 3 else 0))
                    py0 = max(0, y0 + r_idx * scale)
                    py1 = min(h, py0 + scale)
                    if px1 > px0 and py1 > py0:
                        rgba[py0:py1, px0:px1] = col
        cx += 6 * scale


def make_tire_tread(name: str = "TEX_TireTread", size: int = 256) -> bpy.types.Image:
    """High-contrast tread rubber texture with deep directional chevron blocks."""
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[:, :, :3] = 28
    rgba[:, :, 3] = 255
    u = np.linspace(-1.0, 1.0, size)[None, :]
    v = np.linspace(0.0, 8.0, size)[:, None]
    # 3 main rain channels + angled tread blocks
    channels = (np.abs(u) < 0.06) | (np.abs(np.abs(u) - 0.38) < 0.045)
    chevron = np.sin((v * np.pi * 2.0) - np.abs(u) * 6.5) > 0.68
    grooves = channels | (chevron & (np.abs(u) > 0.08))
    rgba[grooves, :3] = 10
    # Slight shoulder micro-texture noise
    rng = np.random.default_rng(42)
    grain = rng.integers(-3, 4, size=(size, size, 1))
    rgba[:, :, :3] = np.clip(rgba[:, :, :3].astype(np.int16) + grain, 8, 45).astype(np.uint8)
    return _to_blender_image(name, rgba, "sRGB")


def make_brake_disc(name: str = "TEX_BrakeDisc", size: int = 256) -> bpy.types.Image:
    """Brushed concentric steel rotor with cross-drilled ventilation holes."""
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[:, :, :3] = 175
    rgba[:, :, 3] = 255
    yy, xx = np.mgrid[0:size, 0:size]
    cx = (xx - size * 0.5) / (size * 0.5)
    cy = (yy - size * 0.5) / (size * 0.5)
    r = np.sqrt(cx * cx + cy * cy)
    ang = np.arctan2(cy, cx)
    # Brushed radial lathe rings
    rings = (np.sin(r * 160.0) * 14).astype(np.int16)
    base = np.clip(175 + rings, 120, 215).astype(np.uint8)
    rgba[:, :, 0] = base
    rgba[:, :, 1] = base
    rgba[:, :, 2] = np.clip(base.astype(np.int16) + 5, 0, 255).astype(np.uint8)
    # Dark inner bell
    bell = r < 0.42
    rgba[bell, :3] = 52
    # Drilled cooling holes
    for ring_idx, rr in enumerate((0.56, 0.69, 0.82)):
        for k in range(12):
            th = (k / 12.0) * 2.0 * np.pi + ring_idx * 0.16
            hx, hy = rr * np.cos(th), rr * np.sin(th)
            d = np.sqrt((cx - hx) ** 2 + (cy - hy) ** 2)
            rgba[d < 0.025, :3] = 24
    return _to_blender_image(name, rgba, "sRGB")


def make_grille_hex(name: str = "TEX_GrilleHex", size: int = 128) -> bpy.types.Image:
    """Dark hexagonal honeycomb intake grille texture."""
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[:, :, :3] = 10
    rgba[:, :, 3] = 255
    yy, xx = np.mgrid[0:size, 0:size]
    u = xx / 16.0
    v = yy / 14.0
    # Hex grid approximation via staggered bars
    cell = (np.abs(np.sin(u * np.pi)) < 0.22) | (np.abs(np.sin((v + 0.5 * (u.astype(int) & 1)) * np.pi)) < 0.22)
    rgba[cell, :3] = 122
    return _to_blender_image(name, rgba, "sRGB")


def make_diamond_plate(name: str = "TEX_DiamondPlate", size: int = 128) -> bpy.types.Image:
    """Aluminum anti-slip diamond treadplate for firetrucks & steps."""
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[:, :, :3] = 158
    rgba[:, :, 3] = 255
    yy, xx = np.mgrid[0:size, 0:size]
    p1 = (np.abs((xx % 16) - 8) + np.abs((yy % 16) - 8)) < 3
    p2 = (np.abs(((xx + 8) % 16) - 8) + np.abs(((yy + 8) % 16) - 8)) < 3
    rgba[p1 | p2, :3] = 218
    return _to_blender_image(name, rgba, "sRGB")


def make_seat_fabric(name: str = "TEX_SeatFabric", base_rgb=(44, 48, 56), size: int = 128) -> bpy.types.Image:
    """Micro-woven automotive upholstery fabric."""
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[:, :, 0] = base_rgb[0]
    rgba[:, :, 1] = base_rgb[1]
    rgba[:, :, 2] = base_rgb[2]
    rgba[:, :, 3] = 255
    yy, xx = np.mgrid[0:size, 0:size]
    weave = ((xx // 2 + yy // 2) % 2) * 8 - 4
    # Vertical stitch ribs
    seam = (xx % 32) == 0
    for c in range(3):
        ch = np.clip(rgba[:, :, c].astype(np.int16) + weave, 10, 235)
        ch[seam] = np.clip(base_rgb[c] - 18, 8, 220)
        rgba[:, :, c] = ch.astype(np.uint8)
    return _to_blender_image(name, rgba, "sRGB")


def make_license_plate(name: str, plate_text: str, corp_badge: str = "E") -> bpy.types.Image:
    """Spanish EU aluminum license plate 512x128."""
    w, h = 512, 128
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = 238
    rgba[:, :, 3] = 255
    # Crisp thin dark aluminum rim
    rgba[:5, :, :3] = 26
    rgba[-5:, :, :3] = 26
    rgba[:, :5, :3] = 26
    rgba[:, -5:, :3] = 26
    # Blue EU band on left
    rgba[5:-5, 5:62, :3] = (14, 58, 158)
    # Yellow EU stars ring & white country code
    cy, cx = 36, 33
    yy, xx = np.mgrid[0:h, 0:w]
    for i in range(10):
        a = i * 2.0 * np.pi / 10.0
        sy, sx = cy + 16 * np.sin(a), cx + 16 * np.cos(a)
        rgba[((yy - sy) ** 2 + (xx - sx) ** 2) < 4.5, :3] = (245, 210, 30)
    _draw_text(rgba, corp_badge[:2], 19, 72, 4, (242, 245, 250, 255))
    # Main plate code
    txt = plate_text[:9]
    scale = 7 if len(txt) <= 8 else 6
    text_w = len(txt) * 6 * scale
    x_start = 68 + max(6, (w - 74 - text_w) // 2)
    _draw_text(rgba, txt, x_start, (h - 7 * scale) // 2, scale, (18, 20, 24, 255))
    return _to_blender_image(name, rgba, "sRGB")


def make_battenberg(name: str, col_a, col_b, rows: int = 2, cols: int = 12) -> bpy.types.Image:
    """High-vis Spanish emergency Battenberg reflective checkerboard band."""
    w, h = 512, 128
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, 3] = 255
    cw = w // cols
    rh = h // rows
    for r in range(rows):
        for c in range(cols):
            use_a = (r + c) % 2 == 0
            col = col_a if use_a else col_b
            rgba[r * rh:(r + 1) * rh, c * cw:(c + 1) * cw, :3] = col
    return _to_blender_image(name, rgba, "sRGB")


def make_dash_gauges(name: str = "TEX_DashGauges") -> bpy.types.Image:
    """Illuminated automotive instrument cluster + central multimedia/GPS screen."""
    w, h = 512, 192
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = (12, 15, 22)
    rgba[:, :, 3] = 255
    yy, xx = np.mgrid[0:h, 0:w]
    # Dual glowing dials (speedometer + tachometer)
    for cx, needle_ang in ((110, -0.8), (398, -1.7)):
        cy = 96
        r = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
        ring = (r > 66) & (r < 76)
        inner = r <= 66
        rgba[inner, :3] = (18, 24, 34)
        rgba[ring, :3] = (50, 155, 255)
        for t in range(13):
            a = np.deg2rad(-215 + t * 20.8)
            tx, ty = cx + 56 * np.cos(a), cy + 56 * np.sin(a)
            rgba[((xx - tx) ** 2 + (yy - ty) ** 2) < 6, :3] = (220, 235, 255) if t < 10 else (255, 70, 50)
        # Glowing red needle
        dx, dy = np.cos(needle_ang), np.sin(needle_ang)
        proj = (xx - cx) * dx + (yy - cy) * dy
        perp = np.abs((xx - cx) * (-dy) + (yy - cy) * dx)
        needle = (proj >= -8) & (proj <= 54) & (perp < 2.2)
        rgba[needle, :3] = (255, 55, 45)
        rgba[r < 9, :3] = (195, 200, 210)
    # Center LCD gear/time readout
    rgba[28:164, 198:310, :3] = (18, 36, 58)
    _draw_text(rgba, "0 KM/H", 206, 48, 3, (110, 215, 255, 255))
    _draw_text(rgba, "P  091", 214, 108, 3, (235, 245, 255, 255))
    return _to_blender_image(name, rgba, "sRGB")


def make_mdt_screen(name: str = "TEX_MDTScreen") -> bpy.types.Image:
    """MDT police tablet display with radar sector & dispatch readout."""
    w, h = 256, 192
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = (12, 24, 42)
    rgba[:, :, 3] = 255
    # Top header bar
    rgba[:26, :, :3] = (18, 65, 138)
    _draw_text(rgba, "MDT 091 ACTIVO", 10, 6, 2, (235, 245, 255, 255))
    # Map grid lines
    for k in range(36, 180, 24):
        rgba[k:k+1, 8:148, :3] = (28, 56, 90)
    for k in range(16, 148, 24):
        rgba[32:182, k:k+1, :3] = (28, 56, 90)
    # Road route & unit ping
    rgba[98:103, 18:140, :3] = (55, 145, 245)
    rgba[48:164, 72:77, :3] = (55, 145, 245)
    yy, xx = np.mgrid[0:h, 0:w]
    ping = ((xx - 74) ** 2 + (yy - 100) ** 2) < 36
    rgba[ping, :3] = (80, 230, 140)
    # Status side panel
    rgba[34:182, 156:248, :3] = (18, 34, 58)
    _draw_text(rgba, "ZONA: SUR", 162, 46, 2, (165, 210, 255, 255))
    _draw_text(rgba, "ELS: MODO", 162, 74, 2, (255, 195, 70, 255))
    _draw_text(rgba, "UNIDAD OK", 162, 102, 2, (95, 240, 135, 255))
    return _to_blender_image(name, rgba, "sRGB")


def make_ecg_screen(name: str = "TEX_ECGMonitor") -> bpy.types.Image:
    """Medical defibrillator / ECG telemetry monitor for UVI Ambulance."""
    w, h = 256, 160
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = (10, 16, 22)
    rgba[:, :, 3] = 255
    _draw_text(rgba, "ECG 74 BPM", 12, 12, 2, (60, 245, 110, 255))
    _draw_text(rgba, "SPO2 98%", 12, 36, 2, (70, 210, 255, 255))
    # Green ECG QRS waveform
    xs = np.arange(12, 244)
    ys = np.full_like(xs, 110)
    for px in (45, 115, 185):
        for dx, dy in ((-6, -8), (-3, 4), (0, -34), (3, 14), (6, -5)):
            m = np.abs(xs - (px + dx)) <= 1
            ys[m] = 110 + dy
    for x, y in zip(xs, ys):
        rgba[y - 2:y + 2, x:x + 2, :3] = (65, 250, 120)
    return _to_blender_image(name, rgba, "sRGB")
