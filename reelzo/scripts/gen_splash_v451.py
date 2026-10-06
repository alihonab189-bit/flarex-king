#!/usr/bin/env python3
"""v4.5.1 — branded launch splash art for FLAREX KING.

Generates drawable-nodpi/launch_image.png from the real app icon:
  - 640x640 RGBA canvas, transparent margins (50% safe zone so the
    Android 12+ circular splash mask never clips the art)
  - app icon scaled to 340px, rounded-corner mask, soft violet glow
"""
from PIL import Image, ImageDraw, ImageFilter

SRC = "/home/z/my-project/reelzo/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png"
OUT = "/home/z/my-project/reelzo/android/app/src/main/res/drawable-nodpi/launch_image.png"

CANVAS = 640
ICON = 340          # icon side inside the canvas (53% -> safe for circle mask)
RADIUS = int(ICON * 0.22)

icon = Image.open(SRC).convert("RGBA").resize((ICON, ICON), Image.LANCZOS)

# Rounded-corner mask for the icon tile
mask = Image.new("L", (ICON, ICON), 0)
d = ImageDraw.Draw(mask)
d.rounded_rectangle([0, 0, ICON - 1, ICON - 1], radius=RADIUS, fill=255)

canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
off = (CANVAS - ICON) // 2

# Soft brand glow behind the icon (violet #8B5CF6 / pink #EC4899)
glow = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.ellipse([off - 30, off - 30, off + ICON + 30, off + ICON + 30],
           fill=(139, 92, 246, 70))
gd.ellipse([off + 40, off + 60, off + ICON + 10, off + ICON + 30],
           fill=(236, 72, 153, 60))
glow = glow.filter(ImageFilter.GaussianBlur(38))
canvas.alpha_composite(glow)

# Icon tile with rounded corners + 1px rim
tile = Image.new("RGBA", (ICON, ICON), (0, 0, 0, 0))
tile.paste(icon, (0, 0), mask)
td = ImageDraw.Draw(tile)
td.rounded_rectangle([0, 0, ICON - 1, ICON - 1], radius=RADIUS,
                     outline=(245, 245, 250, 40), width=2)
canvas.alpha_composite(tile, (off, off))

canvas.save(OUT, "PNG")
print("wrote", OUT, canvas.size)
