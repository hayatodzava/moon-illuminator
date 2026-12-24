"""Рисует ночную иконку «Луна» для Android без внешних ассетов.

Запуск из каталога moon_app:
    python tool/generate_icon.py
Нужны Pillow и numpy. Исходник 1024x1024 уменьшается LANCZOS.
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "android" / "app" / "src" / "main" / "res"
DENSITIES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}


def lerp(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def rounded_mask(size: int, radius: int) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size - 1, size - 1), radius=radius, fill=255)
    return mask


def build_icon() -> Image.Image:
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    t = yy / (SIZE - 1)
    top = np.array([20, 34, 64], dtype=np.float32)
    bottom = np.array([6, 10, 21], dtype=np.float32)
    bg_arr = top[None, None, :] * (1 - t[..., None]) + bottom[None, None, :] * t[..., None]
    bg = Image.fromarray(np.clip(bg_arr, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # Тёплое гало вокруг луны.
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((112, 112, 912, 912), fill=(255, 163, 80, 92))
    gd.ellipse((248, 248, 776, 776), fill=(255, 207, 132, 80))
    glow = glow.filter(ImageFilter.GaussianBlur(92))
    bg = Image.alpha_composite(bg, glow)

    cx, cy, moon_r = 512.0, 500.0, 218.0

    # Кольцо из светодиодов вокруг диска.
    dots = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    glow_dots = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(dots)
    gdots = ImageDraw.Draw(glow_dots)
    ring_r = 280.0
    count = 30
    stops = [(255, 163, 61), (255, 207, 122), (255, 243, 209)]
    for i in range(count):
        angle = -math.pi / 2 + 2 * math.pi * i / count
        x = cx + math.cos(angle) * ring_r
        y = cy + math.sin(angle) * ring_r
        q = (i / count) * (len(stops) - 1)
        k = min(int(q), len(stops) - 2)
        color = lerp(stops[k], stops[k + 1], q - k)
        gdots.ellipse((x - 13, y - 13, x + 13, y + 13), fill=color + (175,))
        d.ellipse((x - 5.2, y - 5.2, x + 5.2, y + 5.2), fill=lerp(color, (255, 255, 255), 0.18) + (255,))
    glow_dots = glow_dots.filter(ImageFilter.GaussianBlur(13))
    bg = Image.alpha_composite(bg, glow_dots)
    bg = Image.alpha_composite(bg, dots)

    # Освещённый диск: радиальный градиент с бликом сверху-слева.
    nx = (xx - (cx - 56)) / (moon_r * 1.72)
    ny = (yy - (cy - 60)) / (moon_r * 1.72)
    radial = np.clip(np.sqrt(nx * nx + ny * ny), 0, 1)
    center = np.array([255, 250, 227], dtype=np.float32)
    middle = np.array([249, 225, 171], dtype=np.float32)
    edge = np.array([211, 166, 99], dtype=np.float32)
    disc_arr = np.zeros((SIZE, SIZE, 3), dtype=np.float32)
    for c in range(3):
        low = center[c] * (1 - radial) + middle[c] * radial
        disc_arr[..., c] = np.where(radial < 0.58, low, middle[c] + (edge[c] - middle[c]) * (radial - 0.58) / 0.42)
    dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    alpha = np.clip((moon_r + 1.5 - dist) / 2.5, 0, 1)
    disc = Image.fromarray(np.clip(disc_arr, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    disc.putalpha(Image.fromarray((alpha * 255).astype(np.uint8), "L"))
    bg = Image.alpha_composite(bg, disc)

    # Кратеры и мягкая тень у нижнего края.
    craters = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    cd = ImageDraw.Draw(craters)
    crater_list = [
        (-0.43, -0.27, 0.16), (-0.15, -0.49, 0.085), (0.20, -0.36, 0.12),
        (0.46, 0.02, 0.095), (0.17, 0.29, 0.19), (-0.28, 0.33, 0.12),
        (-0.56, 0.20, 0.065), (-0.04, -0.08, 0.07), (-0.05, 0.61, 0.055),
        (0.55, -0.33, 0.05), (0.37, 0.56, 0.052), (-0.64, -0.02, 0.04),
    ]
    for dx, dy, rr in crater_list:
        px = cx + dx * moon_r
        py = cy + dy * moon_r
        pr = rr * moon_r
        cd.ellipse((px - pr, py - pr, px + pr, py + pr), fill=(144, 105, 55, 58))
        cd.ellipse((px - pr * 0.93, py - pr * 0.93, px + pr * 0.76, py + pr * 0.76), outline=(255, 250, 229, 45), width=3)
    craters = craters.filter(ImageFilter.GaussianBlur(1.4))
    crater_mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(crater_mask).ellipse((cx - moon_r + 3, cy - moon_r + 3, cx + moon_r - 3, cy + moon_r - 3), fill=255)
    craters.putalpha(Image.composite(craters.getchannel("A"), Image.new("L", (SIZE, SIZE), 0), crater_mask))
    bg = Image.alpha_composite(bg, craters)

    shade = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    sd.ellipse((cx - moon_r, cy - moon_r, cx + moon_r, cy + moon_r), fill=(4, 8, 18, 42))
    # Тёмная маска только у нижнего правого края.
    shade_mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(shade_mask).ellipse((cx - moon_r * 1.25, cy - moon_r * 1.25, cx + moon_r * 0.75, cy + moon_r * 0.75), fill=255)
    inner = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(inner).ellipse((cx - moon_r + 4, cy - moon_r + 4, cx + moon_r - 4, cy + moon_r - 4), fill=255)
    mask_arr = np.asarray(inner, dtype=np.float32) / 255.0 * (1 - np.asarray(shade_mask, dtype=np.float32) / 255.0)
    rgba = np.asarray(shade).copy()
    rgba[..., 3] = (rgba[..., 3].astype(np.float32) * mask_arr).astype(np.uint8)
    shade = Image.fromarray(rgba, "RGBA").filter(ImageFilter.GaussianBlur(18))
    bg = Image.alpha_composite(bg, shade)

    # Тонкий блик по верхней кромке.
    accents = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ad = ImageDraw.Draw(accents)
    ad.arc((cx - moon_r + 4, cy - moon_r + 4, cx + moon_r - 4, cy + moon_r - 4), 186, 300, fill=(255, 255, 243, 170), width=5)
    bg = Image.alpha_composite(bg, accents)

    mask = rounded_mask(SIZE, 230)
    final = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    final.paste(bg, (0, 0), mask)
    return final


def main() -> None:
    icon = build_icon()
    for density, px in DENSITIES.items():
        out_dir = RES / f"mipmap-{density}"
        out_dir.mkdir(parents=True, exist_ok=True)
        icon.resize((px, px), Image.Resampling.LANCZOS).save(out_dir / "ic_launcher.png")
    docs = ROOT.parent / "docs" / "screenshots"
    docs.mkdir(parents=True, exist_ok=True)
    icon.resize((512, 512), Image.Resampling.LANCZOS).save(docs / "app_icon.png")
    print("Launcher icons generated for", ", ".join(DENSITIES))


if __name__ == "__main__":
    main()
