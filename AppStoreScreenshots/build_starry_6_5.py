#!/usr/bin/env python3
"""Build 3× 1242×2688 App Store images from real simulator PNGs (starry style)."""

from PIL import Image, ImageDraw, ImageFont, ImageFilter
import sys
import os
import random

W, H = 1242, 2688
PHONE_W = 1000
PHONE_H = 2160
PHONE_X = (W - PHONE_W) // 2
PHONE_Y = 600
PHONE_RADIUS = 110

HEADLINES = [
    ("Train Smarter", "Every Day.", "Readiness, steps, and trends in one view."),
    ("Know Your", "Recovery.", "Sleep, load, and streaks — on your iPhone."),
    ("Track Every", "Trend.", "Steps, exercise, HR and HRV — 7 days."),
]


def load_font(size):
    for path in (
        "/System/Library/Fonts/SFCompact.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
    ):
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                pass
    return ImageFont.load_default()


def draw_background():
    random.seed(42)
    img = Image.new("RGBA", (W, H), (10, 12, 20, 255))
    draw = ImageDraw.Draw(img)
    for _ in range(280):
        x, y = random.randint(0, W), random.randint(0, H)
        s = random.randint(1, 3)
        a = random.randint(40, 180)
        draw.ellipse([x, y, x + s, y + s], fill=(255, 255, 255, a))
    for ox, oy, rad, color in [
        (-200, 400, 600, (46, 255, 158, 40)),
        (W - 400, 800, 700, (0, 150, 255, 40)),
        (-100, 1800, 800, (255, 100, 0, 30)),
    ]:
        glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(glow).ellipse([ox, oy, ox + rad, oy + rad], fill=color)
        img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(100)))
    return img


def draw_headline(base, line1, line2, sub):
    draw = ImageDraw.Draw(base)
    f1, f2, fs = load_font(100), load_font(100), load_font(38)
    y = 170
    w1 = draw.textlength(line1, font=f1)
    draw.text((int((W - w1) // 2), y), line1, fill=(255, 255, 255), font=f1)
    y += 110
    w2 = draw.textlength(line2, font=f2)
    draw.text((int((W - w2) // 2), y), line2, fill=(46, 255, 158), font=f2)
    y += 120
    ws = draw.textlength(sub, font=fs)
    draw.text((int((W - ws) // 2), y), sub, fill=(200, 200, 210), font=fs)


def paste_phone(canvas, shot_path):
    app = Image.open(shot_path).convert("RGB")
    sw, sh = app.size
    zoom = max(PHONE_W / sw, PHONE_H / sh) * 1.02
    scaled = app.resize((int(sw * zoom), int(sh * zoom)), Image.Resampling.LANCZOS)
    sw2, sh2 = scaled.size
    y_off = max(0, (sh2 - PHONE_H) // 2)
    crop = scaled.crop((0, y_off, sw2, min(y_off + PHONE_H, sh2)))
    if crop.width > PHONE_W:
        x0 = (crop.width - PHONE_W) // 2
        crop = crop.crop((x0, 0, x0 + PHONE_W, crop.height))
    screen = Image.new("RGB", (PHONE_W, PHONE_H), (10, 14, 20))
    screen.paste(crop, ((PHONE_W - crop.width) // 2, 0))

    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        [PHONE_X - 8, PHONE_Y - 8, PHONE_X + PHONE_W + 8, PHONE_Y + PHONE_H + 8],
        radius=PHONE_RADIUS,
        fill=(0, 0, 0, 160),
    )
    out = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(45)))

    mask = Image.new("L", (PHONE_W, PHONE_H), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, PHONE_W - 1, PHONE_H - 1], radius=PHONE_RADIUS, fill=255
    )
    bd = ImageDraw.Draw(screen)
    bd.rounded_rectangle([0, 0, PHONE_W - 1, PHONE_H - 1], radius=PHONE_RADIUS, outline=(30, 30, 30), width=14)
    di_w, di_h = 320, 90
    di_x = (PHONE_W - di_w) // 2
    bd.rounded_rectangle([di_x, 28, di_x + di_w, 28 + di_h], radius=45, fill=(0, 0, 0))

    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    layer.paste(screen, (PHONE_X, PHONE_Y), mask)
    return Image.alpha_composite(out, layer).convert("RGB")


def main():
    if len(sys.argv) < 4:
        print("Usage: build_starry_6_5.py top.png mid.png bottom.png")
        sys.exit(1)
    shots = sys.argv[1:4]
    out_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "6.5_inch_Starry")
    os.makedirs(out_dir, exist_ok=True)
    for i, (path, (l1, l2, sub)) in enumerate(zip(shots, HEADLINES), 1):
        canvas = draw_background()
        draw_headline(canvas, l1, l2, sub)
        canvas = paste_phone(canvas, path)
        out = os.path.join(out_dir, f"StarryStyle_{i}.jpg")
        canvas.save(out, "JPEG", quality=93)
        print(out)


if __name__ == "__main__":
    main()
