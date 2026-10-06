#!/usr/bin/env python3
# v4.6.1 — HFV / FLAREX KING VORTEX logo → app icon set + splash icon.
# Source: /home/z/my-project/upload/IMG_20261005_093143.png (720x723, full-bleed, near-black bg)
#
# Produces:
#   1) Adaptive icon layers  (mipmap-*/ic_launcher_foreground.png, ic_launcher_background.png)
#      foreground: transparent canvas, logo centered at 45% of the 108dp canvas
#      -> logo diagonal extreme 0.666*0.45 = 0.300 < safe-zone radius 0.3056 (66dp circle)
#      background: solid dark sampled from the logo's own corners (seamless blend)
#   2) Legacy icons (mipmap-*/ic_launcher.png, ic_launcher_round.png)
#      square: dark bg + logo at 72% (fits inscribed circle: corner-rounded extreme ~0.47 < 0.5)
#      round : circular disc + logo at 72%, circular alpha mask
#   3) Cold-start splash  (drawable-nodpi/launch_image.png, 960x960, transparent)
#      neon violet/pink/blue radial glow + logo at 48%
#      -> Android 12+ windowSplashScreenAnimatedIcon circle = 66.7% radius; logo extreme
#         0.666*0.48 = 0.320 < 0.333 -> nothing clipped, legacy splash shows glow + logo.
#   4) In-app brand asset (assets/branding/hfv_logo.png) for _Logo / RzLogo widget.
import os
from PIL import Image, ImageDraw, ImageFilter

SRC = '/home/z/my-project/upload/IMG_20261005_093143.png'
RES = '/home/z/my-project/reelzo/android/app/src/main/res'
ASSETS = '/home/z/my-project/reelzo/assets/branding'

os.makedirs(ASSETS, exist_ok=True)

# ---------- 1) load + center-crop square ----------
logo = Image.open(SRC).convert('RGBA')
w, h = logo.size
side = min(w, h)
left = (w - side) // 2
top = (h - side) // 2
logo = logo.crop((left, top, left + side, top + side))
assert logo.size == (720, 720)

# ---------- 2) sample bg color from the 4 corners ONLY (edges hit neon glow) ----------
px = logo.load()
cs = [(4, 4), (715, 4), (4, 715), (715, 715)]
r = sum(px[x, y][0] for x, y in cs) // len(cs)
g = sum(px[x, y][1] for x, y in cs) // len(cs)
b = sum(px[x, y][2] for x, y in cs) // len(cs)
BG = (max(r, 2), max(g, 2), max(b, 14), 255)
print(f'bg sampled -> #{BG[0]:02X}{BG[1]:02X}{BG[2]:02X}')

# pre-scaled helpers
def scaled(frac, canvas):
    s = int(round(canvas * frac))
    return logo.resize((s, s), Image.LANCZOS)

def paste_center(base, img):
    base.alpha_composite(img, ((base.width - img.width) // 2, (base.height - img.height) // 2))
    return base

# ---------- 3) adaptive layers ----------
ADAPTIVE = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}
LEGACY = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}

for dpi, canvas in ADAPTIVE.items():
    d = f'{RES}/mipmap-{dpi}'
    os.makedirs(d, exist_ok=True)
    # background: solid sampled dark
    bg = Image.new('RGBA', (canvas, canvas), BG)
    bg.save(f'{d}/ic_launcher_background.png')
    # foreground: transparent + logo at 45%
    fg = Image.new('RGBA', (canvas, canvas), (0, 0, 0, 0))
    fg = paste_center(fg, scaled(0.45, canvas))
    fg.save(f'{d}/ic_launcher_foreground.png')
    print(f'adaptive {dpi}: {canvas}px fg+bg')

# ---------- 4) legacy icons ----------
for dpi, canvas in LEGACY.items():
    d = f'{RES}/mipmap-{dpi}'
    # square: dark bg + logo at 72%
    sq = Image.new('RGBA', (canvas, canvas), BG)
    paste_center(sq, scaled(0.72, canvas))
    sq.save(f'{d}/ic_launcher.png')
    # round: disc + logo at 72% + circular mask
    rd = Image.new('RGBA', (canvas, canvas), BG)
    paste_center(rd, scaled(0.72, canvas))
    mask = Image.new('L', (canvas * 4, canvas * 4), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, canvas * 4 - 1, canvas * 4 - 1), fill=255)
    mask = mask.resize((canvas, canvas), Image.LANCZOS)
    rd.putalpha(mask)
    rd.save(f'{d}/ic_launcher_round.png')
    print(f'legacy {dpi}: {canvas}px sq+round')

# ---------- 5) cold-start splash image (960, transparent, glow + logo) ----------
C = 960
sp = Image.new('RGBA', (C, C), (0, 0, 0, 0))
glow = Image.new('RGBA', (C, C), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
cx = cy = C // 2
for rad, col in [(int(C * 0.46), (59, 130, 246, 36)),   # outer blue
                 (int(C * 0.38), (236, 72, 153, 52)),   # pink
                 (int(C * 0.30), (139, 92, 246, 66))]:  # violet core
    gd.ellipse((cx - rad, cy - rad, cx + rad, cy + rad), fill=col)
glow = glow.filter(ImageFilter.GaussianBlur(C * 0.07))
sp.alpha_composite(glow)
paste_center(sp, scaled(0.48, C))
sp.save(f'{RES}/drawable-nodpi/launch_image.png')
print(f'splash: launch_image.png {C}px (glow + logo @48%)')

# ---------- 6) in-app brand asset ----------
logo.save(f'{ASSETS}/hfv_logo.png')
print(f'in-app asset: assets/branding/hfv_logo.png {logo.size[0]}px')
print('DONE v4.6.1 logo assets')
