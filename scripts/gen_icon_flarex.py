#!/usr/bin/env python3
"""FLAREX v1.7.0 — launcher icon.

Design: deep-space violet squircle + bold 'F' filled with a flare
gradient (violet→pink→orange) + diagonal flare streak across the glyph
+ soft glow. Supersampled 4x, all densities + adaptive fg/bg.
"""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os

RES = '/home/z/my-project/reelzo/android/app/src/main/res'
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
S = 1024
SS = 4
W = S * SS

VIOLET = (139, 92, 246)
PINK = (236, 72, 153)
ORANGE = (249, 115, 22)
BG_TOP = (22, 10, 42)
BG_MID = (40, 18, 70)
BG_BOT = (10, 5, 20)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def tri_gradient(t):
    if t < 0.5:
        return lerp(VIOLET, PINK, t * 2)
    return lerp(PINK, ORANGE, (t - 0.5) * 2)


def make_bg_gradient(size):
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
    glow = Image.new('L', (size, size), 0)
    gd = ImageDraw.Draw(glow)
    cx, cy = int(size * 0.30), int(size * 0.16)
    r = int(size * 0.78)
    gd.ellipse([cx - r, cy - r, cx + r, cy + r], fill=48)
    glow = glow.filter(ImageFilter.GaussianBlur(size // 8))
    violet_layer = Image.new('RGB', (size, size), (96, 56, 180))
    return Image.composite(violet_layer, img, glow)


def build_foreground_mark(size):
    """Transparent canvas + glow 'F' + flare-gradient 'F' + spark streak."""
    Wc = size * SS
    canvas = Image.new('RGBA', (Wc, Wc), (0, 0, 0, 0))

    # ── 'F' glyph ──
    font = ImageFont.truetype(FONT, int(Wc * 0.68))
    bbox = font.getbbox('F')
    gw, gh = bbox[2] - bbox[0], bbox[3] - bbox[1]
    gx = (Wc - gw) // 2 - int(bbox[0]) - int(Wc * 0.015)
    gy = (Wc - gh) // 2 - int(bbox[1]) - int(Wc * 0.005)

    mask = Image.new('L', (Wc, Wc), 0)
    md = ImageDraw.Draw(mask)
    md.text((gx, gy), 'F', font=font, fill=255)

    # diagonal flare gradient across the glyph bbox
    grad = Image.new('RGBA', (Wc, Wc))
    gpx = grad.load()
    denom = gw * 0.38 + gh * 0.62
    for y in range(gy, gy + gh):
        for x in range(gx, gx + gw):
            t = ((x - gx) * 0.38 + (y - gy) * 0.62) / denom
            c = tri_gradient(min(1.0, max(0.0, t)))
            gpx[x, y] = (c[0], c[1], c[2], 255)
    glyph = Image.new('RGBA', (Wc, Wc), (0, 0, 0, 0))
    glyph.paste(grad, (0, 0), mask)

    # glow behind glyph
    glow_layer = Image.new('RGBA', (Wc, Wc), (0, 0, 0, 0))
    glow_mask = mask.filter(ImageFilter.GaussianBlur(Wc // 38))
    glow_solid = Image.new('RGBA', (Wc, Wc),
                           (VIOLET[0], VIOLET[1], VIOLET[2], 170))
    glow_layer.paste(glow_solid, (0, 0), glow_mask)
    canvas = Image.alpha_composite(canvas, glow_layer)
    canvas = Image.alpha_composite(canvas, glyph)

    # ── flare spark: diagonal streak from top-right of the F ──
    d = ImageDraw.Draw(canvas)
    streak = Image.new('RGBA', (Wc, Wc), (0, 0, 0, 0))
    sd = ImageDraw.Draw(streak)
    x0, y0 = gx + int(gw * 0.92), gy + int(gh * 0.10)
    for i in range(7):
        t = i / 6.0
        rr = int(Wc * (0.052 - 0.038 * t))
        if rr <= 1:
            break
        c = tri_gradient(0.55 + 0.45 * t)
        cx = x0 + int(t * Wc * 0.16)
        cy = y0 - int(t * Wc * 0.13)
        sd.ellipse([cx - rr, cy - rr, cx + rr, cy + rr],
                   fill=(c[0], c[1], c[2], 235 if i else 255))
    streak = streak.filter(ImageFilter.GaussianBlur(Wc // 300))
    canvas = Image.alpha_composite(canvas, streak)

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

    full = Image.alpha_composite(bg.convert('RGBA'), mark)
    legacy = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    legacy.paste(full, (0, 0), rounded_mask(S))
    legacy = legacy.convert('RGB')

    densities = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96,
                 'xxhdpi': 144, 'xxxhdpi': 192}
    for name, px in densities.items():
        folder = f'{RES}/mipmap-{name}'
        os.makedirs(folder, exist_ok=True)
        legacy.resize((px, px), Image.LANCZOS).save(
            f'{folder}/ic_launcher.png')
        legacy.resize((px, px), Image.LANCZOS).save(
            f'{folder}/ic_launcher_round.png')
        fg = Image.new('RGBA', (px, px), (0, 0, 0, 0))
        inner = int(px * 0.62)
        m2 = mark.resize((inner, inner), Image.LANCZOS)
        off = (px - inner) // 2
        fg.paste(m2, (off, off), m2)
        fg.save(f'{folder}/ic_launcher_foreground.png')
        bg.resize((px, px), Image.LANCZOS).save(
            f'{folder}/ic_launcher_background.png')
        print(f'{name}: {px}px ✓')

    print('DONE — FLAREX icon set generated')


if __name__ == '__main__':
    main()
