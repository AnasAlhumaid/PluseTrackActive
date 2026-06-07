#!/usr/bin/env python3
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H = 1284, 2778
SCREENSHOT_SCALE_H = int(H * 0.70)
SCREENSHOT_RADIUS = 75

SCREENS = [
    {
        "img": "/Users/anashamad/Library/Application Support/Cursor/User/workspaceStorage/empty-window/images/Simulator Screenshot - iPhone 17 Pro - 2026-06-02 at 07.32.16-7660203f-dc95-4a28-84c1-2d03669d05a2.png",
        "hl_white": "Know Your ",
        "hl_accent": "Body Better",
        "subtitle": "Track readiness, recovery, heart rate, sleep,\nand daily activity in one powerful dashboard."
    },
    {
        "img": "/Users/anashamad/Library/Application Support/Cursor/User/workspaceStorage/empty-window/images/Simulator Screenshot - iPhone 17 Pro - 2026-06-02 at 07.32.22-a98713fb-93e5-42da-b8d6-0630230816b3.png",
        "hl_white": "Train Smarter ",
        "hl_accent": "Every Day",
        "subtitle": "Understand when to push harder and when\nyour body needs recovery."
    },
    {
        "img": "/Users/anashamad/Library/Application Support/Cursor/User/workspaceStorage/empty-window/images/Simulator Screenshot - iPhone 17 Pro - 2026-06-02 at 07.32.26-200784db-ded7-4520-bc18-1698adaa7bfb.png",
        "hl_white": "Your Complete ",
        "hl_accent": "Health Companion",
        "subtitle": "Monitor sleep, workouts, steps, movement,\nand long-term wellness trends."
    }
]

ACCENT = (78, 242, 194) # #4EF2C2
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
    img = Image.new("RGBA", (W, H), (4, 8, 16, 255))
    draw = ImageDraw.Draw(img)
    
    # Modern gradient - deep navy, cyan, teal, emerald
    # We will use large blurry circles to create the gradient mesh
    orbs = [
        (W//2 - 800, -200, 1600, (10, 35, 60, 180)),   # Deep teal top left
        (W//2 + 200, H//2 - 400, 1200, (0, 70, 90, 100)), # Cyan middle right
        (W//2 - 600, H - 400, 1400, (15, 60, 50, 120)),   # Emerald bottom left
    ]
    
    for ox, oy, rad, color in orbs:
        glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(glow).ellipse([ox, oy, ox+rad, oy+rad], fill=color)
        glow = glow.filter(ImageFilter.GaussianBlur(150))
        img = Image.alpha_composite(img, glow)
        
    return img.convert("RGB")

def draw_text(canvas, cfg):
    draw = ImageDraw.Draw(canvas)
    f_hl = load_font(100, bold=True)
    f_sub = load_font(46)
    
    y = 200
    w_white = draw.textlength(cfg["hl_white"], font=f_hl) if hasattr(draw, 'textlength') else 400
    w_accent = draw.textlength(cfg["hl_accent"], font=f_hl) if hasattr(draw, 'textlength') else 400
    
    total_w = w_white + w_accent
    x = (W - total_w) // 2
    
    draw.text((x, y), cfg["hl_white"], fill=WHITE, font=f_hl)
    draw.text((x + w_white, y), cfg["hl_accent"], fill=ACCENT, font=f_hl)
    
    y += 140
    lines = cfg["subtitle"].split("\n")
    for line in lines:
        w_sub = draw.textlength(line, font=f_sub) if hasattr(draw, 'textlength') else 600
        draw.text(((W - w_sub) // 2, y), line, fill=SUBTITLE_COLOR, font=f_sub)
        y += 65

def paste_screenshot(canvas, path):
    try:
        shot = Image.open(path).convert("RGB")
    except:
        shot = Image.new("RGB", (1170, 2532), (20, 20, 20))
        
    sw, sh = shot.size
    new_h = SCREENSHOT_SCALE_H
    zoom = new_h / sh
    new_w = int(sw * zoom)
    
    scaled = shot.resize((new_w, new_h), Image.Resampling.LANCZOS)
    
    # Calculate position (bottom centered, leaving generous spacing)
    y_pos = H - new_h - 120
    x_pos = (W - new_w) // 2
    
    # Create mask for rounded corners
    mask = rounded_mask((new_w, new_h), SCREENSHOT_RADIUS)
    
    # Glow/Shadow behind screenshot
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    
    # Soft black shadow
    sd.rounded_rectangle(
        [x_pos - 20, y_pos - 10, x_pos + new_w + 20, y_pos + new_h + 40],
        radius=SCREENSHOT_RADIUS + 20,
        fill=(0, 0, 0, 160)
    )
    # Accent color glow
    sd.rounded_rectangle(
        [x_pos - 30, y_pos - 30, x_pos + new_w + 30, y_pos + new_h + 30],
        radius=SCREENSHOT_RADIUS + 30,
        fill=(78, 242, 194, 30)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(60))
    canvas = Image.alpha_composite(canvas.convert("RGBA"), shadow)
    
    # Paste screenshot
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    layer.paste(scaled, (x_pos, y_pos), mask)
    
    # Add subtle glass rim
    ImageDraw.Draw(layer).rounded_rectangle(
        [x_pos, y_pos, x_pos + new_w - 1, y_pos + new_h - 1],
        radius=SCREENSHOT_RADIUS,
        outline=(255, 255, 255, 40),
        width=3
    )
    
    return Image.alpha_composite(canvas, layer).convert("RGB")

out_dir = "/Users/anashamad/Desktop/iOSApps/PulseTrack/AppStoreScreenshots/Premium_AppStore"
os.makedirs(out_dir, exist_ok=True)

for i, cfg in enumerate(SCREENS, 1):
    bg = draw_background()
    draw_text(bg, cfg)
    res = paste_screenshot(bg, cfg["img"])
    
    out_path = os.path.join(out_dir, f"Premium_AppStore_{i}.png")
    res.save(out_path, "PNG")
    print(f"Saved {out_path}")
