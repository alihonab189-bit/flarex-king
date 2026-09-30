#!/usr/bin/env python3
"""Generate Reelzo demo assets: avatars, post art, reel covers, live covers,
highlight covers. Premium mesh-gradient art so the app is fully offline."""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = "/home/z/my-project/reelzo/assets/demo"
PALETTES = [
    [(139, 92, 246), (236, 72, 153), (30, 10, 60)],      # violet-pink
    [(236, 72, 153), (245, 158, 11), (50, 15, 40)],      # pink-amber
    [(59, 130, 246), (139, 92, 246), (8, 15, 45)],       # blue-violet
    [(16, 185, 129), (59, 130, 246), (5, 30, 40)],       # teal-blue
    [(245, 158, 11), (239, 68, 68), (40, 15, 10)],       # amber-red
    [(99, 102, 241), (14, 165, 233), (12, 12, 40)],      # indigo-sky
    [(244, 114, 182), (167, 139, 250), (35, 10, 45)],    # soft pink-violet
    [(20, 184, 166), (132, 204, 22), (10, 30, 25)],      # mint-lime
    [(251, 113, 133), (253, 224, 71), (45, 15, 30)],     # rose-yellow
    [(168, 85, 247), (39, 189, 216), (18, 8, 50)],       # purple-cyan
]


def mesh_gradient(w, h, palette, rng, blobs=6, grain=True):
    """Render a soft mesh gradient: random radial blobs blurred heavily."""
    base = palette[2]
    img = Image.new("RGB", (w, h), base)
    draw = ImageDraw.Draw(img)
    # subtle vertical shade
    for y in range(h):
        t = y / h
        c = tuple(int(base[i] * (0.75 + 0.5 * t)) for i in range(3))
        draw.line([(0, y), (w, y)], fill=c)
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d2 = ImageDraw.Draw(layer)
    for i in range(blobs):
        col = palette[i % 2]
        cx, cy = rng.randint(0, w), rng.randint(0, h)
        r = rng.randint(min(w, h) // 3, min(w, h))
        for rr in range(r, 0, -max(2, r // 26)):
            a = int(120 * (1 - rr / r) ** 2)
            shade = 1 - 0.25 * (rr / r)
            c = tuple(int(min(255, col[j] * shade)) for j in range(3)) + (a,)
            d2.ellipse([cx - rr, cy - rr * 0.92, cx + rr, cy + rr * 0.92], fill=c)
    layer = layer.filter(ImageFilter.GaussianBlur(min(w, h) // 9))
    img = Image.alpha_composite(img.convert("RGBA"), layer).convert("RGB")
    if grain:
        noise = rng.randint(2, 5)
        px = img.load()
        for _ in range(w * h // 40):
            x, y = rng.randrange(w), rng.randrange(h)
            r0, g0, b0 = px[x, y]
            px[x, y] = (
                max(0, min(255, r0 + rng.randint(-noise, noise))),
                max(0, min(255, g0 + rng.randint(-noise, noise))),
                max(0, min(255, b0 + rng.randint(-noise, noise))),
            )
    return img


def main():
    rng = random.Random(1337)
    os.makedirs(f"{OUT}/avatars", exist_ok=True)
    os.makedirs(f"{OUT}/posts", exist_ok=True)
    os.makedirs(f"{OUT}/reels", exist_ok=True)
    os.makedirs(f"{OUT}/live", exist_ok=True)
    os.makedirs(f"{OUT}/highlights", exist_ok=True)

    # Avatars: 24
    for i in range(1, 25):
        pal = PALETTES[i % len(PALETTES)]
        img = mesh_gradient(256, 256, pal, rng, blobs=4, grain=False)
        # highlight ring blob top-left for depth
        img.save(f"{OUT}/avatars/user_{i:02d}.png", quality=88, optimize=True)

    # Posts: 24 @ 720x880 (portrait 4:5) + 4 landscape 720x540
    idx = 1
    for i in range(1, 25):
        pal = PALETTES[(i * 3 + 1) % len(PALETTES)]
        img = mesh_gradient(720, 880, pal, rng, blobs=7)
        img.save(f"{OUT}/posts/post_{idx:02d}.png", quality=82, optimize=True)
        idx += 1
    for i in range(1, 5):
        pal = PALETTES[(i * 5) % len(PALETTES)]
        img = mesh_gradient(720, 540, pal, rng, blobs=6)
        img.save(f"{OUT}/posts/post_{idx:02d}.png", quality=82, optimize=True)
        idx += 1

    # Reel covers: 10 @ 720x1280
    for i in range(1, 11):
        pal = PALETTES[(i * 7 + 2) % len(PALETTES)]
        img = mesh_gradient(720, 1280, pal, rng, blobs=8)
        img.save(f"{OUT}/reels/reel_{i:02d}.png", quality=80, optimize=True)

    # Live covers: 8 @ 720x405
    for i in range(1, 9):
        pal = PALETTES[(i * 2 + 5) % len(PALETTES)]
        img = mesh_gradient(720, 405, pal, rng, blobs=6)
        img.save(f"{OUT}/live/live_{i:02d}.png", quality=80, optimize=True)

    # Highlight covers: 8 @ 200x200
    for i in range(1, 9):
        pal = PALETTES[(i * 4) % len(PALETTES)]
        img = mesh_gradient(200, 200, pal, rng, blobs=3, grain=False)
        img.save(f"{OUT}/highlights/hl_{i:02d}.png", quality=85, optimize=True)

    total = 0
    for root, _, files in os.walk(OUT):
        for f in files:
            total += os.path.getsize(os.path.join(root, f))
    print(f"Generated demo assets — total {total/1024/1024:.1f} MB")


if __name__ == "__main__":
    main()
