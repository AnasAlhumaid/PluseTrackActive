#!/usr/bin/env python3
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H = 2048, 2732
SCREENSHOT_SCALE_H = int(H * 0.70)
SCREENSHOT_RADIUS = 30 # Less radius for iPad compared to iPhone

SCREENS = [
    {
        "img": "/Users/anashamad/Library/Application Support/Cursor/User/workspaceStorage/empty-window/images/Simulator Screenshot - iPad Air 13-inch (M4) - 2026-06-02 at 08.13.09-df035e6b-58ee-49a4-834e-9afb1d26753e.png",
        "hl_white": "Your Health, ",
        "hl_accent": "One Dashboard",
        "subtitle": "Track readiness, recovery, sleep, heart rate, activity\nand trends from a single view."
    },
    {
        "img": "/Users/anashamad/Library/Application Support/Cursor/User/workspaceStorage/empty-window/images/Simulator Screenshot - iPad Air 13-inch (M4) - 2026-06-02 at 08.13.30-8d0ba1b8-34d3-4585-a708-58e4431ee9b6.png",
        "hl_white": "Train Based on ",
        "hl_accent": "Recovery",
        "subtitle": "Understand how your body responds to workouts\nand make smarter training decisions."
    },
    {
        "img": "/Users/anashamad/Library/Application Support/Cursor/User/workspaceStorage/empty-window/images/Simulator Screenshot - iPad Air 13-inch (M4) - 2026-06-02 at 08.13.09-df035e6b-58ee-49a4-834e-9afb1d26753e.png", # Using same screenshot for 3rd as only 2 were uploaded
        "hl_white": "See the ",
        "hl_accent": "Bigger Picture",
        "subtitle": "Visualize sleep, activity, exercise, calories, steps\nand long-term health insights."
    }
]

ACCENT = (78, 242, 194) # Cyan/Teal #4EF2C2 style
WHITE = (255, 255, 255)
SUBTITLE_COLOR = (200, 210, 225)

def load_font(size, bold=False):
    candidates = [
        "/System/Library/Fonts/SFCompact.ttf",
        "/System/Library/Fonts/SFNS.ttf",
        "/Library/Fonts/SF-Pro-Display-Bold.otf",
        "/System/Library/Fonts/Helvetica.ttc",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except:
                pass
    return ImageFont.load_default()

def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0]-1, size[1]-1], radius=radius, fill=255)
    return mask

def draw_background():
    # Deep navy, black, teal and cyan gradient background
    img = Image.new("RGBA", (W, H), (4, 8, 16, 255))
    draw = ImageDraw.Draw(img)
    
    orbs = [
        (W//2 - 1200, -400, 2400, (10, 40, 70, 180)),   # Deep teal top left
        (W//2 + 400, H//2 - 600, 1800, (0, 80, 110, 100)), # Cyan middle right
        (W//2 - 800, H - 600, 2000, (15, 70, 60, 120)),   # Emerald bottom left
    ]
    
    for ox, oy, rad, color in orbs:
        glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(glow).ellipse([ox, oy, ox+rad, oy+rad], fill=color)
        glow = glow.filter(ImageFilter.GaussianBlur(250))
        img = Image.alpha_composite(img, glow)
        
    return img.convert("RGB")

def draw_text(canvas, cfg):
    draw = ImageDraw.Draw(canvas)
    f_hl = load_font(130, bold=True)
    f_sub = load_font(60)
    
    y = 250
    w_white = draw.textlength(cfg["hl_white"], font=f_hl) if hasattr(draw, 'textlength') else 600
    w_accent = draw.textlength(cfg["hl_accent"], font=f_hl) if hasattr(draw, 'textlength') else 600
    
    total_w = w_white + w_accent
    x = (W - total_w) // 2
    
    draw.text((x, y), cfg["hl_white"], fill=WHITE, font=f_hl)
    draw.text((x + w_white, y), cfg["hl_accent"], fill=ACCENT, font=f_hl)
    
    y += 180
    lines = cfg["subtitle"].split("\n")
    for line in lines:
        w_sub = draw.textlength(line, font=f_sub) if hasattr(draw, 'textlength') else 800
        draw.text(((W - w_sub) // 2, y), line, fill=SUBTITLE_COLOR, font=f_sub)
        y += 85

def paste_screenshot(canvas, path):
    try:
        shot = Image.open(path).convert("RGB")
    except:
        shot = Image.new("RGB", (2048, 2732), (20, 20, 20))
        
    sw, sh = shot.size
    new_h = SCREENSHOT_SCALE_H
    zoom = new_h / sh
    new_w = int(sw * zoom)
    
    scaled = shot.resize((new_w, new_h), Image.Resampling.LANCZOS)
    
    y_pos = H - new_h - 150
    x_pos = (W - new_w) // 2
    
    mask = rounded_mask((new_w, new_h), SCREENSHOT_RADIUS)
    
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    
    sd.rounded_rectangle(
        [x_pos - 30, y_pos - 20, x_pos + new_w + 30, y_pos + new_h + 50],
        radius=SCREENSHOT_RADIUS + 20,
        fill=(0, 0, 0, 180)
    )
    sd.rounded_rectangle(
        [x_pos - 40, y_pos - 40, x_pos + new_w + 40, y_pos + new_h + 40],
        radius=SCREENSHOT_RADIUS + 30,
        fill=(78, 242, 194, 25)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(80))
    canvas = Image.alpha_composite(canvas.convert("RGBA"), shadow)
    
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    layer.paste(scaled, (x_pos, y_pos), mask)
    
    ImageDraw.Draw(layer).rounded_rectangle(
        [x_pos, y_pos, x_pos + new_w - 1, y_pos + new_h - 1],
        radius=SCREENSHOT_RADIUS,
        outline=(255, 255, 255, 50),
        width=4
    )
    
    return Image.alpha_composite(canvas, layer).convert("RGB")

out_dir = "/Users/anashamad/Desktop/iOSApps/PulseTrack/AppStoreScreenshots/iPad_Premium_AppStore"
os.makedirs(out_dir, exist_ok=True)

for i, cfg in enumerate(SCREENS, 1):
    bg = draw_background()
    draw_text(bg, cfg)
    res = paste_screenshot(bg, cfg["img"])
    
    out_path = os.path.join(out_dir, f"iPad_Premium_AppStore_{i}.png")
    res.save(out_path, "PNG")
    print(f"Saved {out_path}")
