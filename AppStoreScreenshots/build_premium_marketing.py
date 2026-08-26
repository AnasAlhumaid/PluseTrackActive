#!/usr/bin/env python3
"""
Premium App Store frames (1290×2796) — real PulseTrack UI inside a marketing layout
similar to professional fitness app store creatives.
"""

from PIL import Image, ImageDraw, ImageFont, ImageFilter
import math
import os
import sys

W, H = 1290, 2796
NEON = (46, 255, 158)
NEON_SOFT = (46, 255, 158, 60)
WHITE = (255, 255, 255)
MUTED = (160, 170, 190)
BG_TOP = (8, 14, 28)
BG_BOTTOM = (4, 8, 16)

PHONE_W = 920
PHONE_H = 1880
PHONE_X = (W - PHONE_W) // 2
PHONE_Y = 720
PHONE_RADIUS = 88

SCREENS = [
    {
        "line1": "Your Daily",
        "line1_color": WHITE,
        "line2": "Readiness",
        "line2_color": NEON,
        "subtitle": "Steps, sleep, and weekly load on your iPhone.",
        "scroll": 0.0,
    },
    {
        "line1": "Seven-Day",
        "line1_color": WHITE,
        "line2": "Activity Trends",
        "line2_color": NEON,
        "subtitle": "Charts from Apple Health — private and on device.",
        "scroll": 0.30,
    },
    {
        "line1": "Readiness on Your",
        "line1_color": WHITE,
        "line2": "Home Screen",
        "line2_color": NEON,
        "subtitle": "Home Screen and Lock Screen widgets. No account.",
        "scroll": 0.52,
    },
]


def load_font(size, bold=False):
    candidates = [
        "/System/Library/Fonts/SFCompact.ttf",
        "/System/Library/Fonts/SFNSText.ttf",
        "/Library/Fonts/SF-Pro-Display-Bold.otf",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                continue
    return ImageFont.load_default()


def draw_background():
    img = Image.new("RGB", (W, H), BG_TOP)
    draw = ImageDraw.Draw(img)
    for y in range(H):
        t = y / H
        r = int(BG_TOP[0] * (1 - t) + BG_BOTTOM[0] * t)
        g = int(BG_TOP[1] * (1 - t) + BG_BOTTOM[1] * t)
        b = int(BG_TOP[2] * (1 - t) + BG_BOTTOM[2] * t)
        draw.line([(0, y), (W, y)], fill=(r, g, b))

    # Diagonal light streaks
    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)
    for i in range(5):
        x0 = -200 + i * 180
        od.polygon(
            [(x0, 400), (x0 + 120, 400), (x0 + 500, H), (x0 + 380, H)],
            fill=(30, 80, 70, 18),
        )
    img = Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB")

    # Top glow
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([W // 2 - 500, 80, W // 2 + 500, 700], fill=(46, 255, 158, 28))
    img = Image.alpha_composite(img.convert("RGBA"), glow).convert("RGB")

    # Dot mesh (bottom)
    dots = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dd = ImageDraw.Draw(dots)
    for y in range(1700, H, 14):
        for x in range(0, W, 14):
            dd.ellipse([x, y, x + 2, y + 2], fill=(80, 120, 110, 40))
    img = Image.alpha_composite(img.convert("RGBA"), dots).convert("RGB")
    return img


def draw_runner(base: Image.Image):
    """Stylized runner silhouette on the left."""
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    ox, oy = 40, 1100
    fill = (12, 22, 35, 220)
    # Body
    d.ellipse([ox + 70, oy - 180, ox + 150, oy - 100], fill=fill)
    d.polygon(
        [
            (ox + 110, oy - 90),
            (ox + 200, oy + 40),
            (ox + 160, oy + 60),
            (ox + 90, oy - 20),
        ],
        fill=fill,
    )
    # Legs
    d.polygon([(ox + 120, oy + 50), (ox + 220, oy + 280), (ox + 180, oy + 300), (ox + 100, oy + 120)], fill=fill)
    d.polygon([(ox + 100, oy + 50), (ox + 60, oy + 260), (ox + 100, oy + 280), (ox + 130, oy + 100)], fill=fill)
    # Arm
    d.polygon([(ox + 130, oy - 70), (ox + 240, oy - 20), (ox + 220, oy + 10), (ox + 120, oy - 40)], fill=fill)
    return Image.alpha_composite(base.convert("RGBA"), layer).convert("RGB")


def draw_pulse_icon(draw, cx, cy):
    pts = []
    for i, x in enumerate(range(cx, cx + 56, 4)):
        if i < 4:
            y = cy
        elif i < 7:
            y = cy - 14
        elif i < 10:
            y = cy + 16
        elif i < 13:
            y = cy - 8
        else:
            y = cy
        pts.append((x, y))
    draw.line(pts, fill=NEON, width=4)


def draw_headline(base: Image.Image, cfg: dict) -> Image.Image:
    draw = ImageDraw.Draw(base)
    f1 = load_font(92)
    f2 = load_font(92)
    fsub = load_font(38)

    y = 200
    t1 = cfg["line1"]
    t2 = cfg["line2"]
    w1 = draw.textlength(t1, font=f1)
    draw.text((int((W - w1) // 2), y), t1, fill=cfg["line1_color"], font=f1)
    y += 100
    w2 = draw.textlength(t2, font=f2)
    draw.text((int((W - w2) // 2), y), t2, fill=cfg["line2_color"], font=f2)

    sub = cfg["subtitle"]
    y += 110
    # pulse + subtitle row
    sw = draw.textlength(sub, font=fsub)
    total = 56 + 16 + sw
    sx = int((W - total) // 2)
    draw_pulse_icon(draw, sx, y + 22)
    draw.text((sx + 72, y), sub, fill=MUTED, font=fsub)
    return base


def phone_mask(size, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return m


def paste_phone(canvas: Image.Image, app_shot: Image.Image, scroll: float) -> Image.Image:
    sw, sh = app_shot.size
    zoom = max(PHONE_W / sw, PHONE_H / sh) * 1.02
    scaled = app_shot.resize((int(sw * zoom), int(sh * zoom)), Image.Resampling.LANCZOS)
    sw2, sh2 = scaled.size
    y_off = int(max(0, sh2 - PHONE_H) * scroll)
    crop = scaled.crop((0, y_off, sw2, min(y_off + PHONE_H, sh2)))
    if crop.width > PHONE_W:
        x0 = (crop.width - PHONE_W) // 2
        crop = crop.crop((x0, 0, x0 + PHONE_W, crop.height))
    screen = Image.new("RGB", (PHONE_W, PHONE_H), (10, 14, 20))
    screen.paste(crop, ((PHONE_W - crop.width) // 2, 0))

    # Shadow behind phone
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle(
        [PHONE_X + 24, PHONE_Y + 24, PHONE_X + PHONE_W + 24, PHONE_Y + PHONE_H + 24],
        radius=PHONE_RADIUS,
        fill=(0, 0, 0, 100),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(28))
    out = Image.alpha_composite(canvas.convert("RGBA"), shadow)

    # Bezel
    bezel = screen.copy()
    ImageDraw.Draw(bezel).rounded_rectangle(
        [0, 0, PHONE_W - 1, PHONE_H - 1], radius=PHONE_RADIUS, outline=(42, 50, 64), width=10
    )

    mask = phone_mask((PHONE_W, PHONE_H), PHONE_RADIUS)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    layer.paste(bezel, (PHONE_X, PHONE_Y), mask)
    return Image.alpha_composite(out, layer).convert("RGB")


def main():
    script_dir = os.path.dirname(os.path.abspath(__file__))
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(script_dir, "app-capture.png")
    if not os.path.exists(src):
        src = os.path.join(script_dir, "source-screenshot.png")
    if not os.path.exists(src):
        print("Missing app-capture.png — run PulseTrack Screenshots scheme, Cmd+S, save as app-capture.png")
        sys.exit(1)

    app = Image.open(src).convert("RGB")
    print("Using UI capture:", src, app.size)

    for i, cfg in enumerate(SCREENS, 1):
        canvas = draw_background()
        canvas = draw_runner(canvas)
        canvas = draw_headline(canvas, cfg)
        canvas = paste_phone(canvas, app, cfg["scroll"])
        out = os.path.join(script_dir, f"PulseTrack_AppStore_{i}.jpg")
        canvas.save(out, "JPEG", quality=93, optimize=True)
        print("Wrote", out)


if __name__ == "__main__":
    main()
