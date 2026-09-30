#!/usr/bin/env python3
"""Reelzo v1.6.0 — NEW premium launcher icon.

Design: deep-space violet squircle + bold 'R' filled with the brand
tri-gradient (violet→pink→orange) + soft glow + play badge bottom-right.
Supersampled 4x for crisp anti-aliasing, then downscaled.
"""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os

RES = '/home/z/my-project/reelzo/android/app/src/main/res'
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
S = 1024          # master size
SS = 4            # supersample factor
W = S * SS

# Brand colors
VIOLET = (139, 92, 246)
PINK = (236, 72, 153)
ORANGE = (249, 115, 22)
BG_TOP = (26, 11, 46)      # deep violet-black
BG_MID = (43, 20, 74)
BG_BOT = (12, 6, 22)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def tri_gradient(t):
    """violet → pink → orange."""
    if t < 0.5:
        return lerp(VIOLET, PINK, t * 2)
    return lerp(PINK, ORANGE, (t - 0.5) * 2)


def make_bg_gradient(size):
    """Diagonal deep-space gradient background (square, full bleed)."""
    img = Image.new('RGB', (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x / size * 0.55 + y / size * 0.45)
            if t < 0.5:
                c = lerp(BG_TOP, BG_MID, t * 2)
            else:
                c = lerp(BG_MID, BG_BOT, (t - 0.5) * 2)
            px[x, y] = c
    # subtle top-left radial glow
    glow = Image.new('L', (size, size), 0)
    gd = ImageDraw.Draw(glow)
    cx, cy = int(size * 0.28), int(size * 0.18)
    r = int(size * 0.75)
    gd.ellipse([cx - r, cy - r, cx + r, cy + r], fill=46)
    glow = glow.filter(ImageFilter.GaussianBlur(size // 8))
    violet_layer = Image.new('RGB', (size, size), (94, 58, 176))
    img = Image.composite(violet_layer, img, glow)
    return img


def build_foreground_mark(size):
    """Transparent canvas + glow 'R' + gradient 'R' + play badge."""
    W = size * SS
    canvas = Image.new('RGBA', (W, W), (0, 0, 0, 0))

    # ── 'R' glyph, supersampled ──
    font = ImageFont.truetype(FONT, int(W * 0.64))
    bbox = font.getbbox('R')
    gw, gh = bbox[2] - bbox[0], bbox[3] - bbox[1]
    gx = (W - gw) // 2 - int(bbox[0])
    gy = (W - gh) // 2 - int(bbox[1]) - int(W * 0.01)

    # glyph mask
    mask = Image.new('L', (W, W), 0)
    md = ImageDraw.Draw(mask)
    md.text((gx, gy), 'R', font=font, fill=255)

    # gradient fill mapped across the glyph's own bbox → full tri-range visible
    grad = Image.new('RGBA', (W, W))
    gpx = grad.load()
    for y in range(gy, gy + gh):
        for x in range(gx, gx + gw):
            t = ((x - gx) * 0.42 + (y - gy) * 0.58) / (gw * 0.42 + gh * 0.58)
            c = tri_gradient(min(1.0, max(0.0, t)))
            gpx[x, y] = (c[0], c[1], c[2], 255)
    glyph = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    glyph.paste(grad, (0, 0), mask)

    # glow behind glyph (violet, blurred)
    glow_layer = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    glow_mask = mask.filter(ImageFilter.GaussianBlur(W // 40))
    glow_solid = Image.new('RGBA', (W, W), (VIOLET[0], VIOLET[1], VIOLET[2], 165))
    glow_layer.paste(glow_solid, (0, 0), glow_mask)
    canvas = Image.alpha_composite(canvas, glow_layer)
    canvas = Image.alpha_composite(canvas, glyph)

    # ── play badge bottom-right ──
    d = ImageDraw.Draw(canvas)
    badge_r = int(W * 0.155)
    bcx, bcy = int(W * 0.735), int(W * 0.755)
    # badge ring (bg-colored gap ring for separation)
    d.ellipse([bcx - badge_r - W // 90, bcy - badge_r - W // 90,
               bcx + badge_r + W // 90, bcy + badge_r + W // 90],
              fill=(12, 6, 22, 255))
    # badge gradient fill (approximate by horizontal slices)
    bd_r = badge_r
    badge = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    bdraw = ImageDraw.Draw(badge)
    for dy in range(-bd_r, bd_r + 1):
        half = int((bd_r * bd_r - dy * dy) ** 0.5)
        t = (dy + bd_r) / (2 * bd_r)
        c = tri_gradient(t * 0.9 + 0.05)
        bdraw.line([bcx - half, bcy + dy, bcx + half, bcy + dy],
                   fill=(c[0], c[1], c[2], 255))
    canvas = Image.alpha_composite(canvas, badge)
    # white play triangle
    tri_r = int(badge_r * 0.52)
    d2 = ImageDraw.Draw(canvas)
    d2.polygon([
        (bcx - tri_r * 0.55, bcy - tri_r),
        (bcx - tri_r * 0.55, bcy + tri_r),
        (bcx + tri_r * 1.05, bcy),
    ], fill=(255, 255, 255, 255))

    return canvas.resize((size, size), Image.LANCZOS)


def rounded_mask(size, radius_ratio=0.225):
    m = Image.new('L', (size * SS, size * SS), 0)
    d = ImageDraw.Draw(m)
    r = int(size * SS * radius_ratio)
    d.rounded_rectangle([0, 0, size * SS - 1, size * SS - 1], radius=r, fill=255)
    return m.resize((size, size), Image.LANCZOS)


def main():
    bg = make_bg_gradient(W).resize((S, S), Image.LANCZOS)
    mark = build_foreground_mark(S)

    # Legacy full icon: bg + mark, rounded corners
    full = Image.alpha_composite(bg.convert('RGBA'), mark)
    legacy = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    legacy.paste(full, (0, 0), rounded_mask(S))
    legacy = legacy.convert('RGB')  # opaque launcher icon

    densities = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
    for name, px in densities.items():
        folder = f'{RES}/mipmap-{name}'
        os.makedirs(folder, exist_ok=True)
        # legacy full icon
        legacy.resize((px, px), Image.LANCZOS).save(f'{folder}/ic_launcher.png')
        legacy.resize((px, px), Image.LANCZOS).save(f'{folder}/ic_launcher_round.png')
        # adaptive foreground: mark scaled into 66% safe zone (of 108dp canvas)
        fg = Image.new('RGBA', (px, px), (0, 0, 0, 0))
        inner = int(px * 0.62)
        m2 = mark.resize((inner, inner), Image.LANCZOS)
        off = (px - inner) // 2
        fg.paste(m2, (off, off), m2)
        fg.save(f'{folder}/ic_launcher_foreground.png')
        # adaptive background
        bg.resize((px, px), Image.LANCZOS).save(f'{folder}/ic_launcher_background.png')
        print(f'{name}: {px}px ✓')

    print('DONE — icon set generated')


if __name__ == '__main__':
    main()
