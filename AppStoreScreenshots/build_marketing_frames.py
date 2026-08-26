#!/usr/bin/env python3
"""Wrap a real PulseTrack simulator screenshot into 3 App Store 1290x2796 marketing JPGs."""

from PIL import Image, ImageDraw, ImageFont
import sys
import os

W, H = 1290, 2796
FRAME_W, FRAME_H = 1000, 2100
FRAME_X, FRAME_Y = (W - FRAME_W) // 2, 520
RADIUS = 90

CONFIGS = [
    ("YOUR DAILY READINESS", "Steps, sleep, and weekly load", 0.0),
    ("SEVEN-DAY TRENDS", "Activity charts from Apple Health", 0.32),
    ("PRIVATE AND ON DEVICE", "Home Screen and Lock Screen widgets", 0.55),
]


def font(size):
    for path in ("/System/Library/Fonts/SFCompact.ttf", "/System/Library/Fonts/Helvetica.ttc"):
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                pass
    return ImageFont.load_default()


def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return mask


def canvas_with_header(title, subtitle):
    canvas = Image.new("RGB", (W, H), "#0a0e14")
    draw = ImageDraw.Draw(canvas)
    for y in range(H):
        t = y / H
        draw.line([(0, y), (W, y)], fill=(int(20 + 8 * (1 - t)), int(28 + 12 * (1 - t)), int(40 + 18 * (1 - t))))
    ft, fs = font(72), font(40)
    draw.text(((W - draw.textlength(title, font=ft)) // 2, 200), title, fill="#ffffff", font=ft)
    draw.text(((W - draw.textlength(subtitle, font=fs)) // 2, 300), subtitle, fill="#8e95a3", font=fs)
    return canvas


def main():
    script_dir = os.path.dirname(os.path.abspath(__file__))
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(script_dir, "app-capture.png")
    out_dir = script_dir
    img = Image.open(src).convert("RGB")
    sw, sh = img.size
    zoom = max(FRAME_W / sw, FRAME_H / sh) * 1.04
    scaled = img.resize((int(sw * zoom), int(sh * zoom)), Image.Resampling.LANCZOS)
    sw2, sh2 = scaled.size

    for i, (title, subtitle, frac) in enumerate(CONFIGS, 1):
        canvas = canvas_with_header(title, subtitle)
        y_off = int(max(0, sh2 - FRAME_H) * frac)
        crop = scaled.crop((0, y_off, sw2, min(y_off + FRAME_H, sh2)))
        if crop.width > FRAME_W:
            x0 = (crop.width - FRAME_W) // 2
            crop = crop.crop((x0, 0, x0 + FRAME_W, crop.height))
        frame = Image.new("RGB", (FRAME_W, FRAME_H), "#0a0e14")
        frame.paste(crop, ((FRAME_W - crop.width) // 2, 0))
        ImageDraw.Draw(frame).rounded_rectangle(
            [2, 2, FRAME_W - 3, FRAME_H - 3], radius=RADIUS, outline="#2a303c", width=8
        )
        canvas.paste(frame, (FRAME_X, FRAME_Y), rounded_mask((FRAME_W, FRAME_H), RADIUS))
        out = os.path.join(out_dir, f"PulseTrack_AppStore_{i}.jpg")
        canvas.save(out, "JPEG", quality=92)
        print(out)


if __name__ == "__main__":
    main()
