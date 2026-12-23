#!/usr/bin/env python3
"""Erzeugt die eigenen Looks (D2) als 3D-LUTs im .cube-Format und eine Vorschau-Tafel.

Alle Looks sind hier als Formeln beschrieben und damit eigenes Werk (keine fremden LUTs).
Aufruf aus dem Repo-Wurzelordner:  python3 tools/looks/make_looks.py
Benötigt numpy und Pillow (nur zum Erzeugen, nicht in der App).
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
LUT_DIR = ROOT / "Packages/PhotoEditing/Resources/Looks"
BOARD = ROOT / "docs/looks/vorschau.png"
SIZE = 33

# --- Bausteine (Werte im sRGB-Gammaraum, 0…1) -----------------------------------------


def luma(c):
    return 0.2126 * c[..., 0:1] + 0.7152 * c[..., 1:2] + 0.0722 * c[..., 2:3]


def saturate(c, amount):
    y = luma(c)
    return y + (c - y) * amount


def contrast(c, k):
    """S-Kurve um 0,5; für |k| < 1 streng monoton."""
    return c + k * c * (1 - c) * (2 * c - 1)


def fade(c, black, white=0.0):
    return black + c * (1 - black - white)


def tone(c, shadow_tint, highlight_tint):
    y = np.clip(luma(c), 0, 1)
    shadows = (1 - y) ** 2
    highlights = y**2
    return c + shadows * np.array(shadow_tint) + highlights * np.array(highlight_tint)


def channel_gain(c, gains):
    return c * np.array(gains)


# --- Die sieben Looks --------------------------------------------------------------------


def lift(c, amount):
    """Hellt Schatten und Mitten auf; Schwarz und Weiß bleiben."""
    return c + amount * 4 * c * (1 - c) ** 2


def vibrance(c, amount):
    """Hebt blasse Farben stärker an als kräftige."""
    spread = c.max(-1, keepdims=True) - c.min(-1, keepdims=True)
    return saturate(c, 1 + amount * (1 - spread))


def sky(c, shift):
    """Verschiebt nur Töne, in denen Blau überwiegt (Himmel, Wasser)."""
    blue = np.clip((c[..., 2:3] - np.maximum(c[..., 0:1], c[..., 1:2])) * 3, 0, 1)
    return c + blue * np.array(shift)


def dusty(c, sat, shift=(0.0, 0.0, 0.0)):
    """Dämpft Himmel und Wasser zu einem ruhigen, edlen Blau."""
    blue = np.clip((c[..., 2:3] - np.maximum(c[..., 0:1], c[..., 1:2] * 0.92)) * 4, 0, 1)
    return c + blue * ((sat - 1) * (c - luma(c)) + np.array(shift))


def olive(c, amount):
    """Zieht grelles Grün Richtung Olive."""
    green = np.clip((c[..., 1:2] - np.maximum(c[..., 0:1], c[..., 2:3])) * 4, 0, 1)
    return c + amount * green * (np.array([0.10, -0.03, -0.03]) - 0.35 * (c - luma(c)))


def warmth(c, amount):
    """Lässt warme Farben leuchten."""
    warm = np.clip((c[..., 0:1] - c[..., 2:3]) * 2.5, 0, 1)
    return c + amount * warm * (c - luma(c))


def glow(c, tint):
    """Tönt die Mitten (Sand, Holz, Haut); Himmel und Wasser bleiben ausgenommen."""
    y = np.clip(luma(c), 0, 1)
    blue = np.clip((c[..., 2:3] - c[..., 0:1]) * 6, 0, 1)
    return c + 4 * y * (1 - y) * (1 - blue) * np.array(tint)


def sommer(c):  # Pfirsichlicht, warmer Sand, ruhiger Himmel
    c = lift(c, 0.20)
    c = dusty(c, 0.74, (0.03, 0.015, -0.035))
    c = olive(c, 0.50)
    c = glow(c, (0.070, 0.008, -0.030))
    c = warmth(c, 0.10)
    c = contrast(c, 0.62)
    c = tone(c, (0.012, -0.004, -0.004), (0.055, 0.008, -0.028))
    return fade(c, 0.012, 0.008)


def winter(c):  # Filmlook für Schnee: sonnenwarme Lichter, petrolblauer Himmel, leuchtende Jacken
    y = luma(c)
    spread = c.max(-1, keepdims=True) - c.min(-1, keepdims=True)
    pale = np.clip(1 - spread / 0.42, 0, 1)
    bluish = np.clip((c[..., 2:3] - c[..., 0:1]) * 12, 0, 1)
    snow = pale**2 * (3 - 2 * pale) * bluish * np.clip(y * 1.6 - 0.2, 0, 1)
    c = c + 0.75 * snow * (y - c)  # Blaustich nur aus hellem, blassem Schnee nehmen
    c = lift(c, 0.06)
    c = sky(c, (-0.05, 0.01, -0.09))
    blue = np.clip((c[..., 2:3] - np.maximum(c[..., 0:1], c[..., 1:2])) * 3, 0, 1)
    c = c - 0.15 * blue * (c - luma(c))  # Blau edler statt greller
    warm = np.clip((c[..., 0:1] - c[..., 2:3]) * 2.5, 0, 1)
    c = c + 0.12 * warm * (c - luma(c))  # Jacken, Holz und Abendlicht tragen das Bild
    c = contrast(c, 0.70)
    c = c - 0.66 * c**4 * (1 - c)  # Töne knapp unter Weiß tiefer: mehr Zeichnung im Schnee
    c = vibrance(c, 0.25)
    c = tone(c, (-0.03, 0.005, 0.03), (0.028, 0.011, -0.018))
    return fade(c, 0.03, 0.015)


def frisch(c):  # klar und lebendig, sauberes Himmelblau
    c = lift(c, 0.18)
    c = dusty(c, 0.90, (-0.03, 0.015, -0.03))
    c = olive(c, 0.35)
    c = glow(c, (0.020, 0.005, -0.012))
    c = warmth(c, 0.08)
    c = contrast(c, 0.74)
    c = vibrance(c, 0.16)
    c = tone(c, (-0.005, 0.0, 0.008), (0.012, 0.006, -0.004))
    return fade(c, 0.004, 0.004)


def matt(c):  # weich, angehobene Schwärzen, zarter Roséton
    c = lift(c, 0.26)
    c = dusty(c, 0.74, (0.012, 0.008, -0.01))
    c = olive(c, 0.70)
    c = glow(c, (0.045, 0.008, -0.012))
    c = saturate(c, 0.86)
    c = contrast(c, 0.25)
    c = tone(c, (0.008, 0.006, 0.022), (0.035, 0.006, -0.008))
    return fade(c, 0.06, 0.02)


def kuehl(c):  # stahlblau, türkise Schatten, kühle Lichter
    c = lift(c, 0.10)
    c = dusty(c, 0.72, (-0.05, 0.012, -0.02))
    c = olive(c, 0.60)
    c = glow(c, (-0.020, 0.004, 0.018))
    c = saturate(c, 0.86)
    c = contrast(c, 0.70)
    c = tone(c, (-0.03, 0.01, 0.04), (-0.012, 0.004, 0.012))
    return fade(c, 0.018, 0.012)


def analog(c):  # Film: honigfarbene Lichter, olivgrünes Laub, weiche Schwärzen
    c = lift(c, 0.18)
    c = dusty(c, 0.66, (0.005, 0.022, -0.035))
    c = olive(c, 0.80)
    c = glow(c, (0.055, 0.020, -0.038))
    c = saturate(c, 0.90)
    c = contrast(c, 0.60)
    c = tone(c, (0.004, 0.014, 0.008), (0.050, 0.014, -0.042))
    return fade(c, 0.045, 0.025)


def grafit(c):  # Schwarzweiß mit starkem Kontrast, dunkler Himmel
    y = 0.52 * c[..., 0:1] + 0.50 * c[..., 1:2] - 0.02 * c[..., 2:3]
    y = lift(y, 0.07)
    y = contrast(y, 0.88)
    y = fade(y, 0.028, 0.012)
    return np.repeat(y, 3, axis=-1)


LOOKS = [
    ("sommer", sommer),
    ("winter", winter),
    ("frisch", frisch),
    ("matt", matt),
    ("kuehl", kuehl),
    ("analog", analog),
    ("grafit", grafit),
]

# --- LUT schreiben ----------------------------------------------------------------------


def grid(size):
    axis = np.linspace(0, 1, size)
    b, g, r = np.meshgrid(axis, axis, axis, indexing="ij")  # Rot läuft am schnellsten
    return np.stack([r, g, b], axis=-1).reshape(-1, 3)


def write_cube(name, fn):
    values = np.clip(fn(grid(SIZE)), 0, 1)
    lines = [
        f'TITLE "{name}"',
        "# Eigener Look, erzeugt mit tools/looks/make_looks.py",
        f"LUT_3D_SIZE {SIZE}",
        "DOMAIN_MIN 0.0 0.0 0.0",
        "DOMAIN_MAX 1.0 1.0 1.0",
    ]
    lines += [f"{r:.5f} {g:.5f} {b:.5f}" for r, g, b in values]
    (LUT_DIR / f"{name}.cube").write_text("\n".join(lines) + "\n")
    return values.reshape(SIZE, SIZE, SIZE, 3)  # [b][g][r]


def apply_lut(img, table):
    """Trilineare Abtastung wie Core Image."""
    x = img * (SIZE - 1)
    i0 = np.clip(np.floor(x).astype(int), 0, SIZE - 2)
    f = x - i0
    out = np.zeros_like(img)
    for dr in (0, 1):
        for dg in (0, 1):
            for db in (0, 1):
                w = (
                    (f[..., 0] if dr else 1 - f[..., 0])
                    * (f[..., 1] if dg else 1 - f[..., 1])
                    * (f[..., 2] if db else 1 - f[..., 2])
                )
                out += w[..., None] * table[i0[..., 2] + db, i0[..., 1] + dg, i0[..., 0] + dr]
    return out


# --- Testbilder (selbst gezeichnet, damit keine fremden Fotos nötig sind) --------------

W, H = 150, 200


def vertical(top, bottom, h=H):
    t = np.linspace(0, 1, h)[:, None, None]
    return np.array(top) * (1 - t) + np.array(bottom) * t


def scene_sunset():
    img = np.broadcast_to(vertical((0.20, 0.18, 0.45), (0.98, 0.62, 0.30), int(H * 0.62)), (int(H * 0.62), W, 3))
    sea = np.broadcast_to(vertical((0.55, 0.35, 0.30), (0.08, 0.10, 0.18), H - img.shape[0]), (H - img.shape[0], W, 3))
    pil = Image.fromarray((np.concatenate([img, sea]) * 255).astype(np.uint8))
    d = ImageDraw.Draw(pil)
    d.ellipse((60, 95, 90, 125), fill=(255, 214, 140))
    d.line((30, 200, 40, 60), fill=(20, 16, 22), width=5)
    for a in range(-60, 61, 30):
        d.line((40, 60, 40 + a, 60 + abs(a) // 2 + 10), fill=(20, 16, 22), width=4)
    return pil


def scene_portrait():
    pil = Image.new("RGB", (W, H), (70, 90, 110))
    d = ImageDraw.Draw(pil)
    d.ellipse((25, 120, 125, 260), fill=(40, 50, 70))
    d.ellipse((45, 35, 105, 115), fill=(224, 172, 140))
    d.ellipse((50, 30, 100, 60), fill=(60, 40, 30))
    for x, col in enumerate([(255, 219, 172), (241, 194, 125), (224, 172, 105), (198, 134, 66), (141, 85, 36)]):
        d.rectangle((5 + x * 28, 175, 30 + x * 28, 195), fill=col)
    return pil.filter(ImageFilter.GaussianBlur(1.5))


def scene_foliage():
    rng = np.random.default_rng(7)
    pil = Image.new("RGB", (W, H), (30, 60, 25))
    d = ImageDraw.Draw(pil)
    for _ in range(260):
        x, y, r = rng.integers(0, W), rng.integers(0, H), rng.integers(4, 14)
        g = rng.integers(70, 200)
        d.ellipse((x - r, y - r, x + r, y + r), fill=(int(g * 0.45), int(g), int(g * 0.3)))
    d.ellipse((90, 20, 140, 70), fill=(250, 245, 230))
    return pil.filter(ImageFilter.GaussianBlur(1.0))


def scene_city():
    sky = np.broadcast_to(vertical((0.05, 0.08, 0.22), (0.35, 0.40, 0.65)), (H, W, 3))
    pil = Image.fromarray((sky * 255).astype(np.uint8))
    d = ImageDraw.Draw(pil)
    rng = np.random.default_rng(3)
    x = 0
    while x < W:
        w, h = int(rng.integers(18, 34)), int(rng.integers(60, 150))
        d.rectangle((x, H - h, x + w, H), fill=(28, 30, 40))
        for wy in range(H - h + 6, H - 6, 12):
            for wx in range(x + 4, x + w - 4, 8):
                if rng.random() < 0.4:
                    d.rectangle((wx, wy, wx + 3, wy + 5), fill=(255, 200, 110))
        x += w + 2
    return pil


def scene_snow():
    snow, shade = (226, 232, 243), (150, 172, 212)
    sky_part = np.broadcast_to(vertical((0.23, 0.41, 0.69), (0.59, 0.73, 0.89)), (H, W, 3))
    pil = Image.fromarray((sky_part * 255).astype(np.uint8))
    d = ImageDraw.Draw(pil)
    d.polygon([(0, 85), (35, 35), (60, 70), (95, 25), (150, 90), (150, 200), (0, 200)], fill=shade)
    d.polygon([(95, 25), (150, 90), (105, 100), (90, 60)], fill=snow)
    d.polygon([(0, 108), (150, 90), (150, 200), (0, 200)], fill=snow)
    for i in range(8):
        d.polygon([(4 + i * 7, 112), (8 + i * 7, 92), (12 + i * 7, 112)], fill=(34, 52, 44))
    d.polygon([(72, 165), (128, 172), (92, 176)], fill=shade)
    d.rectangle((64, 142, 78, 168), fill=(36, 40, 58))
    d.rectangle((61, 112, 81, 145), fill=(196, 44, 38))
    d.ellipse((63, 94, 79, 113), fill=(222, 170, 142))
    d.pieslice((62, 90, 80, 111), 180, 360, fill=(240, 190, 40))
    return pil.filter(ImageFilter.GaussianBlur(0.7))


def scene_chart():
    pil = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(pil)
    colors = [
        (115, 82, 68), (194, 150, 130), (98, 122, 157), (87, 108, 67),
        (133, 128, 177), (103, 189, 170), (214, 126, 44), (80, 91, 166),
        (193, 90, 99), (94, 60, 108), (157, 188, 64), (224, 163, 46),
        (56, 61, 150), (70, 148, 73), (175, 54, 60), (231, 199, 31),
    ]
    for i, col in enumerate(colors):
        cx, cy = i % 4, i // 4
        d.rectangle((6 + cx * 35, 6 + cy * 35, 36 + cx * 35, 36 + cy * 35), fill=col)
    for i in range(6):
        v = int(255 * i / 5)
        d.rectangle((6 + i * 23, 150, 27 + i * 23, 194), fill=(v, v, v))
    return pil


def board():
    scenes = [scene_sunset(), scene_portrait(), scene_foliage(), scene_city(), scene_snow(), scene_chart()]
    arrays = [np.asarray(s, dtype=np.float64) / 255 for s in scenes]
    tables = [("original", None)] + [(n, t) for n, t in TABLES]
    pad, label = 6, 18
    out = Image.new("RGB", (pad + len(tables) * (W + pad), label + len(scenes) * (H + pad) + pad), (20, 20, 22))
    d = ImageDraw.Draw(out)
    for col, (name, table) in enumerate(tables):
        x = pad + col * (W + pad)
        d.text((x, 4), name.upper(), fill=(230, 230, 230))
        for row, arr in enumerate(arrays):
            res = arr if table is None else apply_lut(arr, table)
            out.paste(Image.fromarray((np.clip(res, 0, 1) * 255 + 0.5).astype(np.uint8)), (x, label + row * (H + pad)))
    BOARD.parent.mkdir(parents=True, exist_ok=True)
    out.save(BOARD, optimize=True)


if __name__ == "__main__":
    LUT_DIR.mkdir(parents=True, exist_ok=True)
    TABLES = [(name, write_cube(name, fn)) for name, fn in LOOKS]
    board()
    print("geschrieben:", ", ".join(n for n, _ in LOOKS), "und", BOARD.relative_to(ROOT))
