"""v0.7 boot banner (Hiri: "banner image when game starts... ultra realistic
art like GTA 6 banners", our own design). Grades the in-engine city plate and
the cast render into a key-art poster and writes art/ui/boot_banner.png.

  xvfb-run ... godot --path . --resolution 1920x1080 res://tests/key_art.tscn   -> /tmp/key_cast.png
  CITY_ONLY=key_plate CITY_DIR=/tmp/keyplate ... res://tests/city_tour.tscn       -> /tmp/keyplate/key_plate.png
  python3 art_src/key_art.py
"""
import random, sys
from PIL import Image, ImageFilter, ImageDraw, ImageFont, ImageChops, ImageEnhance

W, H = 1920, 1080
FONT = "/usr/share/fonts/opentype/inter/InterDisplay-Black.otf"
FONT2 = "/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf"
plate_p = sys.argv[1] if len(sys.argv) > 1 else "/tmp/keyplate/key_plate.png"
cast_p = sys.argv[2] if len(sys.argv) > 2 else "/tmp/key_cast.png"
out_p = sys.argv[3] if len(sys.argv) > 3 else "art/ui/boot_banner.png"


def grade(img, shadows=(14, 34, 52), highs=(255, 170, 90), amount=0.35):
    """Teal shadows / amber highlights split-tone."""
    g = img.convert("L")
    sh = Image.new("RGB", img.size, shadows)
    hi = Image.new("RGB", img.size, highs)
    tone = Image.composite(hi, sh, g)
    return Image.blend(img, ImageChops.overlay(img, tone), amount)


plate = Image.open(plate_p).convert("RGB").resize((W, H), Image.LANCZOS)
plate = grade(plate, amount=0.45)
plate = ImageEnhance.Contrast(plate).enhance(1.15)
# depth of field: the city falls soft behind the cast
plate = plate.filter(ImageFilter.GaussianBlur(3.2))
# bloom on the lit windows and the necklace lamps
bright = plate.point(lambda v: max(0, v - 150) * 2)
plate = ImageChops.add(plate, bright.filter(ImageFilter.GaussianBlur(18)))
plate = ImageEnhance.Brightness(plate).enhance(0.78)
plate_rgba = plate.convert("RGBA")
# vignette + bottom fade for the title
vig = Image.new("L", (W, H), 0)
d = ImageDraw.Draw(vig)
for i in range(60):
    t = i / 60.0
    d.rectangle((int(W * 0.5 * t * 0.5), int(H * 0.5 * t * 0.5), W - int(W * 0.5 * t * 0.5), H - int(H * 0.5 * t * 0.5)), fill=int(255 * t))
vig = vig.filter(ImageFilter.GaussianBlur(120))
plate_rgba = Image.composite(plate_rgba, Image.new("RGBA", (W, H), (0, 0, 0, 255)), vig.point(lambda v: int(80 + v * 175 / 255)))
fade = Image.new("L", (W, H), 0)
d = ImageDraw.Draw(fade)
for y in range(H):
    if y > H * 0.55:
        d.line((0, y, W, y), fill=int(min(235, (y - H * 0.55) / (H * 0.45) * 235)))
plate_rgba = Image.composite(Image.new("RGBA", (W, H), (6, 5, 8, 255)), plate_rgba, fade.point(lambda v: int(v * 0.85)))


plate = plate_rgba.convert("RGB")

cast = Image.open(cast_p).convert("RGBA")
# drop the faint haze the clear background leaves around the figures
cast.putalpha(cast.split()[3].point(lambda v: 0 if v < 150 else min(255, int((v - 150) * 255 / 80))))
bbox = cast.getbbox()
cast = cast.crop(bbox)
scale = (H * 0.9) / cast.height
cast = cast.resize((int(cast.width * scale), int(cast.height * scale)), Image.LANCZOS)
rgb = grade(cast.convert("RGB"), shadows=(20, 30, 46), highs=(255, 214, 160), amount=0.12)
rgb = ImageEnhance.Contrast(rgb).enhance(1.06)
cast = Image.merge("RGBA", (*rgb.split(), cast.split()[3]))
cx = int(W * 0.60) - cast.width // 2
cy = H - cast.height + int(H * 0.02)
# warm rim glow behind the cast so they pop off the night city
glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
full_a = Image.new("L", (W, H), 0)
full_a.paste(cast.split()[3], (cx, cy))   # blur on the full canvas: no box edges
a = full_a.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(28))
glow = Image.new("RGBA", (W, H), (255, 150, 60, 0))
glow.putalpha(a.point(lambda v: int(v * 0.28)))
img = plate.convert("RGBA")
img.alpha_composite(glow)
# ground shadow
sh = Image.new("L", (W, H), 0)
ImageDraw.Draw(sh).ellipse((cx + 40, H - 70, cx + cast.width - 40, H + 40), fill=170)
img = Image.composite(Image.new("RGBA", (W, H), (0, 0, 0, 255)), img, sh.filter(ImageFilter.GaussianBlur(30)))
img.alpha_composite(cast, (cx, cy))

def gold_text(base, xy, text, size, font_p, tracking=0):
    font = ImageFont.truetype(font_p, size)
    mask = Image.new("L", (W, H), 0)
    md = ImageDraw.Draw(mask)
    x, y = xy
    for ch in text:
        md.text((x, y), ch, font=font, fill=255)
        x += md.textlength(ch, font=font) + tracking
    # gold gradient body
    grad = Image.new("RGBA", (W, H))
    gd = ImageDraw.Draw(grad)
    top, bot = y, y + size * 1.1
    for yy in range(H):
        t = min(1.0, max(0.0, (yy - top) / max(1.0, bot - top)))
        c1, c2, c3 = (255, 241, 196), (232, 176, 64), (150, 96, 28)
        c = [int(c1[k] + (c2[k] - c1[k]) * min(1, t * 2)) if t < 0.5 else int(c2[k] + (c3[k] - c2[k]) * (t - 0.5) * 2) for k in range(3)]
        gd.line((0, yy, W, yy), fill=(*c, 255))
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shadow.putalpha(mask.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(10)).point(lambda v: int(v * 0.9)))
    base.alpha_composite(shadow, (6, 10))
    edge = Image.new("RGBA", (W, H), (40, 22, 8, 255))
    edge.putalpha(mask.filter(ImageFilter.MaxFilter(5)))
    base.alpha_composite(edge)
    grad.putalpha(mask)
    base.alpha_composite(grad)
    return x


shade = Image.new("L", (W, H), 0)
ImageDraw.Draw(shade).rectangle((0, int(H * 0.62), int(W * 0.5), H), fill=150)
img = Image.composite(Image.new("RGBA", (W, H), (6, 5, 8, 255)), img, shade.filter(ImageFilter.GaussianBlur(90)))
title_y = int(H * 0.70)
gold_text(img, (110, title_y), "SHERU", 190, FONT, tracking=6)
gold_text(img, (118, title_y + 188), "BHAI", 120, FONT, tracking=14)
d = ImageDraw.Draw(img)
sub = ImageFont.truetype(FONT2, 34)
d.text((470, title_y + 228), "MUMBAI ORIGINS", font=sub, fill=(236, 226, 205, 255))
tag = ImageFont.truetype(FONT2, 30)
d.text((112, 70), "Shuruaat sirf ₹47 se hui thi.", font=tag, fill=(240, 232, 214, 230))
d.line((112, 116, 420, 116), fill=(232, 176, 64, 255), width=3)

# film grain
random.seed(47)
noise = Image.effect_noise((W, H), 22).convert("RGBA")
noise.putalpha(14)
img.alpha_composite(noise)
img.convert("RGB").save(out_p, optimize=True)
print("wrote", out_p, img.size)
