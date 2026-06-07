#!/usr/bin/env python3
"""
Generate PulseTrack App Store marketing screenshots at required iPhone sizes:

  • 1284 × 2778  (6.7" portrait)
  • 1242 × 2688  (6.5" portrait)
  • 2778 × 1284  (6.7" landscape)
  • 2688 × 1242  (6.5" landscape)

Usage:
  python3 generate_all_appstore_sizes.py [path/to/app-capture.png]
"""

from __future__ import annotations

import os
import sys
from dataclasses import dataclass

from PIL import Image, ImageDraw, ImageFont, ImageFilter

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))

SIZES = {
    "6.7_portrait": (1284, 2778),
    "6.5_portrait": (1242, 2688),
    "6.7_landscape": (2778, 1284),
    "6.5_landscape": (2688, 1242),
}

ACCENT = (78, 242, 194)
WHITE = (255, 255, 255)
SUBTITLE = (200, 210, 225)


@dataclass
class ScreenCopy:
    hl_white: str
    hl_accent: str
    subtitle: str
    scroll: float = 0.0


SCREENS_AR = [
    ScreenCopy(
        "اعرف جسمك ",
        "بشكل أفضل",
        "تتبع الجاهزية، التعافي، معدل ضربات القلب،\nالنوم، والنشاط اليومي في لوحة تحكم واحدة قوية.",
        0.0,
    ),
    ScreenCopy(
        "تمرّن ",
        "بذكاء",
        "افهم متى تزيد الجهد ومتى يحتاج\nجسمك إلى التعافي.",
        0.28,
    ),
    ScreenCopy(
        "لوحة ",
        "صحتك",
        "النوم، التمارين، الخطوات، والاتجاهات\nعلى مدار 7 أيام — على iPhone.",
        0.52,
    ),
]

SCREENS_EN = [
    ScreenCopy(
        "Know Your ",
        "Body Better",
        "Track readiness, recovery, heart rate, sleep,\nand daily activity in one powerful dashboard.",
        0.0,
    ),
    ScreenCopy(
        "Train ",
        "Smarter",
        "Understand when to push harder and when\nyour body needs recovery.",
        0.28,
    ),
    ScreenCopy(
        "Your Complete ",
        "Health Hub",
        "Sleep, workouts, steps, and 7-day trends\n— built for iPhone.",
        0.52,
    ),
]


def load_font(size: int, arabic: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = []
    if arabic:
        candidates.extend(
            [
                "/System/Library/Fonts/SFArabic.ttf",
                "/System/Library/Fonts/SFArabicRounded.ttf",
                "/System/Library/Fonts/GeezaPro.ttc",
                "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",
            ]
        )
    candidates.extend(
        [
            "/System/Library/Fonts/SFCompact.ttf",
            "/System/Library/Fonts/SFNSText.ttf",
            "/Library/Fonts/SF-Pro-Display-Bold.otf",
            "/System/Library/Fonts/Helvetica.ttc",
        ]
    )
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                continue
    return ImageFont.load_default()


def text_width(draw: ImageDraw.ImageDraw, text: str, font) -> float:
    if hasattr(draw, "textlength"):
        return draw.textlength(text, font=font)
    return draw.textbbox((0, 0), text, font=font)[2]


def draw_background(w: int, h: int) -> Image.Image:
    img = Image.new("RGBA", (w, h), (4, 8, 16, 255))
    orbs = [
        (w // 2 - int(w * 0.62), -int(h * 0.07), int(w * 1.25), (10, 35, 60, 180)),
        (w // 2 + int(w * 0.15), h // 2 - int(h * 0.14), int(w * 0.94), (0, 70, 90, 100)),
        (w // 2 - int(w * 0.47), h - int(h * 0.14), int(w * 1.09), (15, 60, 50, 120)),
    ]
    for ox, oy, rad, color in orbs:
        glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(glow).ellipse([ox, oy, ox + rad, oy + rad], fill=color)
        img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(max(w, h) // 18)))
    return img.convert("RGB")


def draw_headline_portrait(canvas: Image.Image, copy: ScreenCopy, arabic: bool) -> None:
    w, h = canvas.size
    draw = ImageDraw.Draw(canvas)
    scale = w / 1284
    f_hl = load_font(int(100 * scale), arabic=arabic)
    f_sub = load_font(int(46 * scale), arabic=arabic)

    y = int(200 * scale)
    w_white = text_width(draw, copy.hl_white, f_hl)
    w_accent = text_width(draw, copy.hl_accent, f_hl)
    total = w_white + w_accent
    x = (w - total) // 2

    draw.text((x, y), copy.hl_white, fill=WHITE, font=f_hl)
    draw.text((x + w_white, y), copy.hl_accent, fill=ACCENT, font=f_hl)

    y += int(140 * scale)
    for line in copy.subtitle.split("\n"):
        w_sub = text_width(draw, line, f_sub)
        draw.text(((w - w_sub) // 2, y), line, fill=SUBTITLE, font=f_sub)
        y += int(65 * scale)


def draw_headline_landscape(canvas: Image.Image, copy: ScreenCopy, arabic: bool) -> None:
    w, h = canvas.size
    draw = ImageDraw.Draw(canvas)
    scale = h / 1284
    f_hl = load_font(int(88 * scale), arabic=arabic)
    f_sub = load_font(int(40 * scale), arabic=arabic)

    text_area_w = int(w * 0.42)
    x = int(w * 0.06)
    y = int(h * 0.22)

    w_white = text_width(draw, copy.hl_white, f_hl)
    w_accent = text_width(draw, copy.hl_accent, f_hl)
    if w_white + w_accent <= text_area_w:
        draw.text((x, y), copy.hl_white, fill=WHITE, font=f_hl)
        draw.text((x + w_white, y), copy.hl_accent, fill=ACCENT, font=f_hl)
    else:
        draw.text((x, y), copy.hl_white.strip(), fill=WHITE, font=f_hl)
        y += int(95 * scale)
        draw.text((x, y), copy.hl_accent.strip(), fill=ACCENT, font=f_hl)

    y += int(120 * scale)
    for line in copy.subtitle.split("\n"):
        draw.text((x, y), line, fill=SUBTITLE, font=f_sub)
        y += int(58 * scale)


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return mask


def paste_screenshot(
    canvas: Image.Image,
    shot: Image.Image,
    scroll: float,
    *,
    portrait: bool,
) -> Image.Image:
    w, h = canvas.size
    scale_base = w / 1284 if portrait else h / 1284

    if portrait:
        target_h = int(h * 0.70)
        radius = int(75 * scale_base)
        y_pos = h - target_h - int(120 * scale_base)
        x_center = w // 2
    else:
        target_h = int(h * 0.82)
        radius = int(65 * scale_base)
        y_pos = (h - target_h) // 2
        x_center = int(w * 0.72)

    sw, sh = shot.size
    zoom = target_h / sh
    new_w, new_h = int(sw * zoom), int(sh * zoom)
    scaled = shot.resize((new_w, new_h), Image.Resampling.LANCZOS)

    y_off = int(max(0, new_h - target_h) * scroll)
    crop = scaled.crop((0, y_off, new_w, min(y_off + target_h, new_h)))
    if crop.width > int(w * (0.92 if portrait else 0.54)):
        max_w = int(w * (0.92 if portrait else 0.54))
        if crop.width > max_w:
            x0 = (crop.width - max_w) // 2
            crop = crop.crop((x0, 0, x0 + max_w, crop.height))

    cw, ch = crop.size
    x_pos = x_center - cw // 2

    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle(
        [x_pos - 20, y_pos - 10, x_pos + cw + 20, y_pos + ch + 40],
        radius=radius + 20,
        fill=(0, 0, 0, 160),
    )
    sd.rounded_rectangle(
        [x_pos - 30, y_pos - 30, x_pos + cw + 30, y_pos + ch + 30],
        radius=radius + 30,
        fill=(78, 242, 194, 30),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(int(60 * scale_base)))
    canvas = Image.alpha_composite(canvas.convert("RGBA"), shadow)

    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    mask = rounded_mask((cw, ch), radius)
    layer.paste(crop, (x_pos, y_pos), mask)
    ImageDraw.Draw(layer).rounded_rectangle(
        [x_pos, y_pos, x_pos + cw - 1, y_pos + ch - 1],
        radius=radius,
        outline=(255, 255, 255, 40),
        width=3,
    )
    return Image.alpha_composite(canvas, layer).convert("RGB")


def render_set(
    shot: Image.Image,
    screens: list[ScreenCopy],
    lang: str,
    out_root: str,
    arabic: bool,
) -> None:
    for size_name, (w, h) in SIZES.items():
        out_dir = os.path.join(out_root, lang, size_name)
        os.makedirs(out_dir, exist_ok=True)
        portrait = h > w
        for index, copy in enumerate(screens, 1):
            canvas = draw_background(w, h)
            if portrait:
                draw_headline_portrait(canvas, copy, arabic)
            else:
                draw_headline_landscape(canvas, copy, arabic)
            frame = paste_screenshot(canvas, shot, copy.scroll, portrait=portrait)
            out_path = os.path.join(out_dir, f"PulseTrack_{index}.png")
            frame.save(out_path, "PNG", optimize=True)
            print(f"Wrote {out_path} ({w}×{h})")


def find_source() -> str:
    if len(sys.argv) > 1 and os.path.exists(sys.argv[1]):
        return sys.argv[1]
    for name in ("app-capture.png", "source-screenshot.png"):
        path = os.path.join(SCRIPT_DIR, name)
        if os.path.exists(path):
            return path
    premium = os.path.join(SCRIPT_DIR, "Premium_AppStore", "Premium_AppStore_1.png")
    if os.path.exists(premium):
        return premium
    raise SystemExit("No capture found. Pass path/to/app-capture.png or add source-screenshot.png")


def main() -> None:
    src = find_source()
    shot = Image.open(src).convert("RGB")
    print(f"Using capture: {src} ({shot.size[0]}×{shot.size[1]})")

    out_root = os.path.join(SCRIPT_DIR, "All_Sizes")
    render_set(shot, SCREENS_AR, "ar", out_root, arabic=True)
    render_set(shot, SCREENS_EN, "en", out_root, arabic=False)
    print(f"\nDone. Upload PNGs from: {out_root}")


if __name__ == "__main__":
    main()
