#!/usr/bin/env python3
"""Генератор текстур интерфейса (задача #33, художник): пергамент и дерево.

Запуск из корня проекта:  python3 tools/gen_ui_textures.py
Пишет PNG в assets/ui/textures/. Нужны numpy и Pillow. Результат детерминирован (фиксированный seed).

Все текстуры — «девять кусков» (StyleBoxTexture) с режимом TILE: шум периодический с периодом центральной
части, поэтому центр и края повторяются без швов на панели любого размера. Поля (margin) каждой текстуры —
в словаре MARGINS ниже и в scripts/view/ui/ui_theme.gd (должны совпадать).
"""

import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui", "textures")
SEED = 33

# Палитра (docs/art-style.md, раздел «Интерфейс»).
PAPER = (234, 218, 178)  # #eadab2 пергамент
PAPER_DARK = (196, 160, 104)  # #c4a068 подпалённый край
INK = (74, 50, 30)  # #4a321e чернила
WOOD_MID = (138, 90, 59)  # #8a5a3b
WOOD_LIGHT = (163, 112, 74)  # #a3704a
WOOD_DARK = (78, 52, 35)  # #4e3423
WOOD_EDGE = (52, 34, 22)  # #342216 обводка дерева

# Размер текстуры и поле (margin) девяти кусков; центр = размер − 2·поле = период шума.
PANEL_SIZE, PANEL_MARGIN = 192, 32
WOOD_W, WOOD_H, WOOD_MARGIN = 128, 64, 16
BUTTON_W, BUTTON_H, BUTTON_MARGIN = 72, 40, 12
MARGINS = {"parchment_panel": PANEL_MARGIN, "wood_panel": WOOD_MARGIN, "wood_button": BUTTON_MARGIN}


def periodic_noise(rng, period_x, period_y, scale):
    """Гладкий шум 0..1, периодический (period_x × period_y). scale — размер пятен в пикселях."""
    white = rng.standard_normal((period_y, period_x))
    fy = np.fft.fftfreq(period_y)[:, None]
    fx = np.fft.fftfreq(period_x)[None, :]
    f = np.sqrt(fx * fx + fy * fy) * scale
    spectrum = np.fft.fft2(white) * np.exp(-(f**2) * 4.0)
    field = np.real(np.fft.ifft2(spectrum))
    field -= field.min()
    return field / max(field.max(), 1e-9)


def tile_to(field, width, height, offset_x, offset_y):
    """Повторить периодический шум на картинку так, чтобы пиксель offset попал в начало периода."""
    py, px = field.shape
    ys = (np.arange(height) - offset_y) % py
    xs = (np.arange(width) - offset_x) % px
    return field[np.ix_(ys, xs)]


def rounded_rect_sdf(width, height, inset, radius, wobble=None):
    """Расстояние до края скруглённого прямоугольника (отрицательное внутри). wobble — сдвиг края в px."""
    y, x = np.mgrid[0:height, 0:width].astype(float) + 0.5
    hw, hh = width / 2.0 - inset, height / 2.0 - inset
    qx = np.abs(x - width / 2.0) - (hw - radius)
    qy = np.abs(y - height / 2.0) - (hh - radius)
    outside = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2)
    inside = np.minimum(np.maximum(qx, qy), 0)
    d = outside + inside - radius
    if wobble is not None:
        d = d + wobble
    return d


def smoothstep(e0, e1, v):
    t = np.clip((v - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = t[..., None]
    return np.asarray(a, float) * (1 - t) + np.asarray(b, float) * t


def save(name, rgb, alpha):
    img = np.dstack([np.clip(rgb, 0, 255), np.clip(alpha * 255.0, 0, 255)]).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, name + ".png"), optimize=True)


def parchment_panel(rng):
    """Лист пергамента: пятна, волокна, подпалённый неровный край, чернильная рамка, мягкая тень."""
    size, m = PANEL_SIZE, PANEL_MARGIN
    period = size - 2 * m
    blot = tile_to(periodic_noise(rng, period, period, 22.0), size, size, m, m)
    fine = tile_to(periodic_noise(rng, period, period, 4.0), size, size, m, m)
    # Волокна: шум, растянутый по горизонтали (вытянутые светлые и тёмные штрихи).
    fib = periodic_noise(rng, period, period // 4, 1.6)
    fib = np.repeat(fib, 4, axis=0)
    fibers = tile_to(fib, size, size, m, m)
    edge_noise = tile_to(periodic_noise(rng, period, period, 6.0), size, size, m, m)

    sdf = rounded_rect_sdf(size, size, 7.0, 7.0, wobble=(edge_noise - 0.5) * 2.4)
    paper_alpha = smoothstep(0.8, -0.8, sdf)
    # Подпалина: темнее к краю листа (внутренние ~14 px), пятнами.
    burn = smoothstep(-16.0, 0.0, sdf) * (0.55 + 0.45 * blot)
    rgb = np.full((size, size, 3), PAPER, float)
    rgb *= (0.94 + 0.1 * blot)[..., None]
    rgb *= (0.97 + 0.05 * fine)[..., None]
    rgb *= (0.985 + 0.03 * fibers)[..., None]
    rgb = mix(rgb, PAPER_DARK, burn * 0.75)
    # Чернильная рамка в 11 px от края листа, чуть дрожит; тонкая вторая линия внутри.
    line_d = np.abs(sdf + 11.0 + (fine - 0.5) * 0.5)
    line = smoothstep(1.1, 0.35, line_d) * 0.55
    line2 = smoothstep(0.7, 0.2, np.abs(sdf + 14.5)) * 0.22
    rgb = mix(rgb, INK, np.clip(line + line2, 0, 1))
    # Тень листа: вправо-вниз (свет сверху-слева), холодная и мягкая.
    shadow_sdf = rounded_rect_sdf(size, size, 7.0, 7.0)
    shadow_sdf = np.roll(np.roll(shadow_sdf, 3, axis=1), 4, axis=0)
    shadow = smoothstep(6.0, -2.0, shadow_sdf) * 0.42
    alpha = paper_alpha + shadow * (1 - paper_alpha)
    shadow_rgb = np.array([20, 16, 24], float)
    rgb = mix(np.broadcast_to(shadow_rgb, rgb.shape), rgb, paper_alpha / np.maximum(alpha, 1e-6))
    save("parchment_panel", rgb, alpha)


def wood(rng, width, height, margin, light, mid, dark, inset_shadow=False):
    """Доска: волокна вдоль, сучки, светлая кромка сверху-слева, тёмная обводка, скругление."""
    period_x = width - 2 * margin
    warp = tile_to(periodic_noise(rng, period_x, height, 14.0), width, height, margin, 0)
    # Прожилки: шум, вытянутый вдоль доски в 8 раз (длинные тонкие полосы).
    streak = np.repeat(periodic_noise(rng, period_x // 8, height, 1.0), 8, axis=1)
    streak = tile_to(streak, width, height, margin, 0)
    y = np.mgrid[0:height, 0:width][0].astype(float)
    grain = 0.5 + 0.5 * np.sin((y + warp * 4.0) * 1.3)
    base = mix(mix(np.full((height, width, 3), dark, float), mid, np.full((height, width), 0.85)), light, grain * 0.35)
    base *= (0.9 + 0.18 * streak)[..., None]
    sdf = rounded_rect_sdf(width, height, 1.0, 6.0)
    alpha = smoothstep(0.7, -0.7, sdf)
    # Объём: сверху светлее, снизу темнее (или наоборот у нажатой кнопки).
    t = y / (height - 1)
    shade = (1.0 - t) if not inset_shadow else t
    base *= (0.86 + 0.24 * shade)[..., None]
    top = smoothstep(-1.5, -2.5, sdf) * smoothstep(3.0 + 2.0, 3.0, y)  # светлая кромка
    if not inset_shadow:
        base = mix(base, (226, 178, 128), top * 0.5)
    rim = smoothstep(-2.4, -1.2, sdf)  # тёмная обводка
    base = mix(base, WOOD_EDGE, rim * 0.95)
    return base, alpha


def wood_panel(rng):
    rgb, alpha = wood(rng, WOOD_W, WOOD_H, WOOD_MARGIN, WOOD_LIGHT, WOOD_MID, WOOD_DARK)
    # Гвоздики в углах (углы не тянутся, поэтому остаются круглыми).
    y, x = np.mgrid[0:WOOD_H, 0:WOOD_W].astype(float) + 0.5
    for cx, cy in ((8, 8), (WOOD_W - 8, 8), (8, WOOD_H - 8), (WOOD_W - 8, WOOD_H - 8)):
        d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
        rgb = mix(rgb, (40, 34, 30), smoothstep(2.6, 1.8, d))
        hl = np.sqrt((x - cx + 0.7) ** 2 + (y - cy + 0.7) ** 2)
        rgb = mix(rgb, (150, 140, 128), smoothstep(1.0, 0.3, hl) * 0.8)
    save("wood_panel", rgb, alpha)


def wood_buttons(rng):
    w, h, m = BUTTON_W, BUTTON_H, BUTTON_MARGIN
    normal, alpha = wood(rng, w, h, m, (176, 124, 82), WOOD_LIGHT, WOOD_MID)
    save("wood_button_normal", normal, alpha)
    save("wood_button_hover", normal * 1.12, alpha)
    pressed, alpha_p = wood(rng, w, h, m, WOOD_MID, WOOD_DARK, (60, 40, 27), inset_shadow=True)
    save("wood_button_pressed", pressed, alpha_p)
    # Недоступная: выцветшая серо-бурая доска.
    save("wood_button_disabled", mix(normal, (120, 104, 90), np.full((h, w), 0.55)) * 0.9, alpha * 0.8)


def main():
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(SEED)
    parchment_panel(rng)
    wood_panel(rng)
    wood_buttons(rng)
    print("готово:", sorted(f for f in os.listdir(OUT) if f.endswith(".png")))


if __name__ == "__main__":
    main()
