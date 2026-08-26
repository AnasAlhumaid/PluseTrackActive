#!/usr/bin/env python3
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os
import random

W, H = 1242, 2688
PHONE_W = 1000
PHONE_H = 2160
PHONE_X = (W - PHONE_W) // 2
PHONE_Y = 600
PHONE_RADIUS = 110

SCREENS = [
    {
        "line1": "Your Daily",
        "line2": "Readiness",
        "subtitle": "Steps, sleep, and weekly load on your iPhone.",
        "scroll": 0.0,
    },
    {
        "line1": "Seven-Day",
        "line2": "Activity Trends",
        "subtitle": "Charts from Apple Health — private and on device.",
        "scroll": 0.35,
    },
    {
        "line1": "Readiness on Your",
        "line2": "Home Screen",
        "subtitle": "Home Screen and Lock Screen widgets. No account.",
        "scroll": 0.55,
    },
]

def load_font(size):
    candidates = [
        "/System/Library/Fonts/SFCompact.ttf",
        "/System/Library/Fonts/SFNS.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
        "/Library/Fonts/Arial Bold.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except:
                continue
    return ImageFont.load_default()

def draw_stars(draw):
    for _ in range(300):
        x = random.randint(0, W)
        y = random.randint(0, H)
        s = random.randint(1, 4)
        alpha = random.randint(50, 200)
        draw.ellipse([x, y, x+s, y+s], fill=(255, 255, 255, alpha))

def draw_background():
    img = Image.new("RGBA", (W, H), (10, 12, 20, 255))
    draw = ImageDraw.Draw(img)
    
    # Draw starry background
    draw_stars(draw)
    
    # Draw some glowing orbs in the background to mimic the neon icons glow
    orbs = [
        (-200, 400, 600, (46, 255, 158, 40)),  # Greenish
        (W - 400, 800, 700, (0, 150, 255, 40)), # Blueish
        (-100, 1800, 800, (255, 100, 0, 30)),   # Orange
        (W - 200, 2200, 500, (150, 0, 255, 40)) # Purple
    ]
    
    for ox, oy, rad, color in orbs:
        glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        gd.ellipse([ox, oy, ox+rad, oy+rad], fill=color)
        glow = glow.filter(ImageFilter.GaussianBlur(120))
        img = Image.alpha_composite(img, glow)
        
    return img

def draw_headline(base: Image.Image, cfg: dict):
    draw = ImageDraw.Draw(base)
    f1 = load_font(110)
    f2 = load_font(110)
    fsub = load_font(42)

    t1 = cfg["line1"]
    t2 = cfg["line2"]
    sub = cfg["subtitle"]

    y = 180
    w1 = draw.textlength(t1, font=f1) if hasattr(draw, 'textlength') else 600
    draw.text((int((W - w1) // 2), y), t1, fill=(255, 255, 255), font=f1)
    
    y += 120
    w2 = draw.textlength(t2, font=f2) if hasattr(draw, 'textlength') else 600
    draw.text((int((W - w2) // 2), y), t2, fill=(46, 255, 158), font=f2)
    
    y += 140
    wsub = draw.textlength(sub, font=fsub) if hasattr(draw, 'textlength') else 800
    draw.text((int((W - wsub) // 2), y), sub, fill=(200, 200, 210), font=fsub)

    return base

def draw_dynamic_island(draw, px, py, pw):
    di_w = 340
    di_h = 100
    di_x = px + (pw - di_w) // 2
    di_y = py + 30
    draw.rounded_rectangle([di_x, di_y, di_x + di_w, di_y + di_h], radius=50, fill=(0, 0, 0))

def phone_mask(size, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return m

def paste_phone(canvas: Image.Image, app_shot: Image.Image, scroll: float):
    sw, sh = app_shot.size
    zoom = max(PHONE_W / sw, PHONE_H / sh) * 1.01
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
        [PHONE_X - 10, PHONE_Y - 10, PHONE_X + PHONE_W + 10, PHONE_Y + PHONE_H + 10],
        radius=PHONE_RADIUS,
        fill=(0, 0, 0, 180),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(50))
    out = Image.alpha_composite(canvas, shadow)

    # Bezel
    bezel = screen.copy()
    bd = ImageDraw.Draw(bezel)
    bd.rounded_rectangle(
        [0, 0, PHONE_W - 1, PHONE_H - 1], radius=PHONE_RADIUS, outline=(30, 30, 30), width=18
    )
    bd.rounded_rectangle(
        [18, 18, PHONE_W - 19, PHONE_H - 19], radius=PHONE_RADIUS-18, outline=(0, 0, 0), width=6
    )
    
    # Draw dynamic island
    draw_dynamic_island(bd, 0, 0, PHONE_W)

    mask = phone_mask((PHONE_W, PHONE_H), PHONE_RADIUS)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    layer.paste(bezel, (PHONE_X, PHONE_Y), mask)
    
    return Image.alpha_composite(out, layer).convert("RGB")

def main():
    src = "/Users/anashamad/Desktop/iOSApps/PulseTrack/AppStoreScreenshots/source-screenshot.png"
    out_dir = "/Users/anashamad/Desktop/iOSApps/PulseTrack/AppStoreScreenshots/6.5_inch_Starry"
    os.makedirs(out_dir, exist_ok=True)
    
    app = Image.open(src).convert("RGB")

    for i, cfg in enumerate(SCREENS, 1):
        canvas = draw_background()
        canvas = draw_headline(canvas, cfg)
        canvas = paste_phone(canvas, app, cfg["scroll"])
        out = os.path.join(out_dir, f"StarryStyle_{i}.jpg")
        canvas.save(out, "JPEG", quality=95, optimize=True)
        print(f"Wrote {out}")

if __name__ == "__main__":
    main()