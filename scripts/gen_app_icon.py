#!/usr/bin/env python3
"""Generate Reelzo launcher icon (gradient rounded square + R + play)."""
from PIL import Image, ImageDraw, ImageFilter

SIZES = {
    "mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192,
}
BASE = "/home/z/my-project/reelzo/android/app/src/main/res"


def make_icon(size: int) -> Image.Image:
    s = size * 4  # supersample
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # rounded-square gradient background (violet -> pink -> amber diag)
    radius = int(s * 0.24)
    grad = Image.new("RGBA", (s, s))
    gd = ImageDraw.Draw(grad)
    for y in range(s):
        for_x = y / s
        # interpolate violet(139,92,246) -> pink(236,72,153) -> amber(245,158,11)
        if for_x < 0.5:
            t = for_x / 0.5
            c = tuple(int(139 + (236 - 139) * t) for _ in range(0))  # placeholder
            c = tuple(int(139 + (236 - 139) * t) if i == 0 else
                      int(92 + (72 - 92) * t) if i == 1 else
                      int(246 + (153 - 246) * t)
                      for i in range(3))
        else:
            t = (for_x - 0.5) / 0.5
            c = tuple(int(236 + (245 - 236) * t) if i == 0 else
                      int(72 + (158 - 72) * t) if i == 1 else
                      int(153 + (11 - 153) * t)
                      for i in range(3))
        gd.line([(0, y), (s, y)], fill=c + (255,))

    mask = Image.new("L", (s, s), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([0, 0, s - 1, s - 1], radius=radius, fill=255)
    img.paste(grad, (0, 0), mask)

    # letter R (bold, white) using simple strokes
    white = (255, 255, 255, 255)
    lw = int(s * 0.085)
    x0, y0 = int(s * 0.28), int(s * 0.24)
    x1, y1 = int(s * 0.30 + s * 0.0), int(s * 0.24 + s * 0.52)
    # vertical stem
    d.rounded_rectangle([x0, y0, x0 + lw, y1], radius=lw // 2, fill=white)
    # bowl
    d.arc([x0 + int(lw * 0.1), y0, x0 + int(s * 0.34), y0 + int(s * 0.34)],
          start=-90, end=90, fill=white, width=lw)
    # leg
    d.line([x0 + int(s * 0.22), y0 + int(s * 0.30),
            x0 + int(s * 0.40), y1], fill=white, width=lw)

    # play triangle bottom-right
    tx, ty = int(s * 0.66), int(s * 0.64)
    tr = int(s * 0.13)
    d.polygon([(tx, ty - tr), (tx + tr * 1.5, ty), (tx, ty + tr)], fill=white)

    img = img.resize((size, size), Image.LANCZOS)
    return img


for density, px in SIZES.items():
    icon = make_icon(px)
    icon.save(f"{BASE}/mipmap-{density}/ic_launcher.png")
    icon.save(f"{BASE}/mipmap-{density}/ic_launcher_foreground.png")

print("Launcher icons written")
