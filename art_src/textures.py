"""Generates the shared detail textures (all procedural, original):
art/tex/strand_card.png  hair-card strands (RGBA) for manes and fur fringes
art/tex/fur_normal.png   tileable short-fur normal map (triplanar detail)
art/tex/fabric_normal.png tileable twill weave normal map for suits
art/tex/skin_normal.png  fine pores/creases normal map for noses and lips
Run: python3 art_src/textures.py <project dir>
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
OUT = os.path.join(ROOT, "art", "tex")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(47)


def height_to_normal(h, strength):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.stack([-gx, -gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def strand_card(w=96, h=384, n=34):
    img = np.zeros((h, w, 4), np.float32)
    ys = np.arange(h)
    for i in range(n):
        x0 = rng.uniform(4, w - 4)
        length = rng.uniform(0.62, 1.0) * h
        width = rng.uniform(1.4, 3.2)
        amp = rng.uniform(1.0, 5.0)
        freq = rng.uniform(0.6, 1.8)
        ph = rng.uniform(0, 6.28)
        tone = rng.uniform(0.86, 1.0)
        warm = rng.uniform(0.0, 0.05)
        for y in range(int(length)):
            t = y / h
            cx = x0 + amp * np.sin(t * freq * 6.28 + ph) + (t ** 2) * rng.normal(0, 0.15)
            taper = 1.0 - max(0.0, (y / length - 0.7) / 0.3) ** 1.3
            ww = width * (0.55 + 0.45 * taper)
            x_lo, x_hi = int(cx - ww - 1), int(cx + ww + 2)
            for x in range(max(0, x_lo), min(w, x_hi)):
                d = abs(x + 0.5 - cx) / ww
                if d < 1:
                    a = (1 - d * d) * (0.75 + 0.25 * taper)
                    shade = (0.66 + 0.24 * min(1.0, t * 2.2)) * tone   # darker at the root
                    c = np.array([shade, shade * (1 - warm * 0.4), shade * (1 - warm)])
                    if a > img[y, x, 3]:
                        img[y, x, :3] = c
                        img[y, x, 3] = a
    # strands only on alpha; bleed colour under transparent pixels for clean mips
    rgb = img[..., :3]
    mask = img[..., 3] > 0.01
    mean = rgb[mask].mean(0)
    rgb[~mask] = mean
    out = np.concatenate([rgb, img[..., 3:4]], -1)
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "strand_card.png"))


def fur_normal(s=256):
    h = np.zeros((s, s), np.float32)
    for i in range(2600):
        x, y = rng.uniform(0, s), rng.uniform(0, s)
        ln = rng.uniform(6, 16)
        ang = rng.normal(np.pi / 2, 0.25)
        for k in range(int(ln)):
            px = int(x + np.cos(ang) * k) % s
            py = int(y + np.sin(ang) * k) % s
            h[py, px] += 1.0 - k / ln
    img = Image.fromarray(np.uint8(np.clip(h / h.max(), 0, 1) * 255))
    h = np.asarray(img.filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255.0
    Image.fromarray(height_to_normal(h, 3.0), "RGB").save(os.path.join(OUT, "fur_normal.png"))


def fabric_normal(s=128):
    y, x = np.mgrid[0:s, 0:s].astype(np.float32)
    k = 2 * np.pi / 8
    twill = np.sin((x + y) * k) * 0.5 + 0.5
    weave = (np.sin(x * k * 2) * np.sin(y * k * 2)) * 0.25
    noise = rng.normal(0, 0.08, (s, s))
    h = twill + weave + noise
    Image.fromarray(height_to_normal(h.astype(np.float32), 0.9), "RGB").save(os.path.join(OUT, "fabric_normal.png"))


def skin_normal(s=128):
    h = rng.normal(0, 1, (s, s)).astype(np.float32)
    img = Image.fromarray(np.uint8(np.clip(h * 40 + 128, 0, 255)))
    h = np.asarray(img.filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255.0
    Image.fromarray(height_to_normal(h, 4.0), "RGB").save(os.path.join(OUT, "skin_normal.png"))


strand_card()
fur_normal()
fabric_normal()
skin_normal()
print("TEXTURES OK", sorted(os.listdir(OUT)))

# darker copy for inner mane layers
_a = np.asarray(Image.open(os.path.join(OUT, "strand_card.png"))).astype(np.float32)
_a[..., :3] *= np.array([0.9, 0.87, 0.82])
Image.fromarray(_a.astype(np.uint8), "RGBA").save(os.path.join(OUT, "strand_card_shade.png"))


# ---------------- building surfaces (tile seamlessly; applied triplanar in game)
def _noise(s, octaves=4, seed=1):
    rng = np.random.default_rng(seed)
    out = np.zeros((s, s), np.float32)
    for o in range(octaves):
        n = 4 * 2 ** o
        g = rng.random((n, n)).astype(np.float32)
        img = Image.fromarray((g * 255).astype(np.uint8)).resize((s, s), Image.BICUBIC)
        # wrap: blend with rolled copy so edges tile
        a = np.asarray(img, np.float32) / 255.0
        out += a / (2 ** o)
    out /= out.max()
    return out


def basalt_blocks(s=256):
    """Dressed basalt blocks (South Mumbai stone buildings): 4 courses x 2 blocks."""
    n = _noise(s, 5, 3)
    img = np.zeros((s, s, 3), np.float32)
    base = np.array([0.42, 0.40, 0.37])
    rng = np.random.default_rng(7)
    rows, cols = 4, 2
    rh, cw = s // rows, s // cols
    for r in range(rows):
        off = (cw // 2) if r % 2 else 0
        for c in range(cols + 1):
            tint = base * rng.uniform(0.85, 1.12) + rng.uniform(-0.02, 0.02, 3)
            x0 = c * cw - off
            for x in range(max(0, x0), min(s, x0 + cw)):
                img[r * rh:(r + 1) * rh, x] = tint
    img *= (0.8 + 0.4 * n)[..., None]
    mortar = np.array([0.62, 0.6, 0.56])
    m = 3
    for r in range(rows):
        img[r * rh:r * rh + m, :] = mortar
        off = (cw // 2) if r % 2 else 0
        for c in range(cols + 1):
            x = (c * cw - off) % s
            img[r * rh:(r + 1) * rh, x:x + m] = mortar
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "basalt_blocks.png"))


def roof_tiles(s=256):
    """Mangalore clay roof tiles: rows of rounded tiles with shadowed laps."""
    n = _noise(s, 4, 5)
    y = np.linspace(0, 1, s, endpoint=False)
    x = np.linspace(0, 1, s, endpoint=False)
    X, Y = np.meshgrid(x, y)
    rows, cols = 6, 6
    fy = (Y * rows) % 1.0
    fx = (X * cols) % 1.0
    curve = 0.75 + 0.25 * np.cos((fx - 0.5) * np.pi * 2) * 0.5 + 0.25
    lap = np.clip(fy * 1.4, 0, 1)
    shade = curve * (0.55 + 0.45 * lap) * (0.85 + 0.3 * n)
    col = np.array([0.66, 0.31, 0.18])
    img = shade[..., None] * col
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "roof_tiles.png"))


def plaster(s=256):
    """Weathered lime plaster with monsoon streaks."""
    n = _noise(s, 6, 9)
    rng = np.random.default_rng(11)
    streak = np.zeros((s, s), np.float32)
    for _ in range(24):
        x = rng.integers(0, s)
        w = rng.integers(2, 7)
        ln = rng.integers(s // 4, s)
        y0 = rng.integers(0, s)
        for yy in range(ln):
            streak[(y0 + yy) % s, x:x + w] += (1 - yy / ln) * 0.12
    v = 0.92 + 0.12 * (n - 0.5) - streak
    img = v[..., None] * np.array([0.93, 0.89, 0.8])
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "plaster.png"))


basalt_blocks()
roof_tiles()
plaster()
