"""Compose the launcher icons from the Godot render of Sheru (tests/icon.tscn ->
/tmp/sheru_icon_raw.png): deep maroon-to-black backdrop, gold ring, Sheru's
head-and-shoulders. Writes art/icon/{icon_192,fg_432,bg_432,icon_512}.png."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "icon")
raw = Image.open("/tmp/sheru_icon_raw.png").convert("RGBA")
bbox = raw.getchannel("A").point(lambda a: 255 if a > 20 else 0).getbbox()
# square crop around the head + chains (top 62% of the figure)
x0, y0, x1, y1 = bbox
w = int((x1 - x0) * 0.78)
cx = (x0 + x1) // 2
crop = raw.crop((cx - w // 2, y0 - int(w * 0.04), cx + w // 2, y0 + int(w * 0.96)))


def background(n):
    yy, xx = np.mgrid[0:n, 0:n] / (n - 1) - 0.5
    r = np.sqrt(xx ** 2 + (yy + 0.08) ** 2) / 0.72
    inner, outer = np.array([120, 22, 30]), np.array([14, 6, 8])
    t = np.clip(r, 0, 1)[..., None] ** 1.3
    img = (inner * (1 - t) + outer * t).astype(np.uint8)
    return Image.fromarray(img, "RGB").convert("RGBA")


def gold_ring(img, frac, width):
    n = img.size[0]
    d = ImageDraw.Draw(img)
    m = int(n * (1 - frac) / 2)
    d.ellipse([m, m, n - m, n - m], outline=(212, 168, 60, 255), width=width)
    return img


def figure(n, scale):
    f = crop.resize((int(n * scale), int(n * scale)), Image.LANCZOS)
    layer = Image.new("RGBA", (n, n))
    layer.alpha_composite(f, ((n - f.size[0]) // 2, n - f.size[1] + int(n * 0.04)))
    glow = layer.getchannel("A").filter(ImageFilter.GaussianBlur(n * 0.02))
    halo = Image.new("RGBA", (n, n), (255, 200, 90, 0))
    halo.putalpha(glow.point(lambda a: int(a * 0.45)))
    out = Image.new("RGBA", (n, n))
    out.alpha_composite(halo)
    out.alpha_composite(layer)
    return out


os.makedirs(OUT, exist_ok=True)
for n, name in ((512, "icon_512"), (192, "icon_192")):
    img = gold_ring(background(n), 0.94, max(2, n // 64))
    img.alpha_composite(figure(n, 0.86))
    mask = Image.new("L", (n, n))
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, n - 1, n - 1], radius=n // 5, fill=255)
    img.putalpha(mask)
    img.save(os.path.join(OUT, name + ".png"))
# Android adaptive icon: 432 canvas, the system shows the central ~66%
bg = gold_ring(background(432), 0.64, 5)
bg.convert("RGB").save(os.path.join(OUT, "bg_432.png"))
fg = Image.new("RGBA", (432, 432))
fig = figure(288, 0.92)
fg.alpha_composite(fig, (72, 72))
fg.save(os.path.join(OUT, "fg_432.png"))
print("icons written to", OUT)
