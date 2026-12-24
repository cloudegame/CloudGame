#!/usr/bin/env python3
"""Карточки листвы для деревьев пробы 3D (задача #198).

Берёт фото-атласы листьев и хвои Poly Haven (CC0) и собирает из них карточки с прозрачностью:
  assets/foliage/broadleaf_card.png — плотный «клок» листвы (много листьев, повёрнутых по-разному);
  assets/foliage/fir_card.png       — еловая лапа (веточки вдоль ветки, к концу мельче).
Запуск: python3 probe3d/tools/make_foliage_cards.py  (нужны Pillow, numpy, scipy, доступ к dl.polyhaven.org)
"""
import io
import math
import os
import random
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "foliage")
BASE = "https://dl.polyhaven.org/file/ph-assets/Models/png/1k"

# Листья: модель tree_small_02; хвоя: модель fir_tree_01. Рамки (x0, y0, x1, y1) — отдельные листья и веточки атласа.
LEAF_BOXES = [(533, 272, 699, 409), (579, 408, 718, 534), (716, 174, 848, 296), (593, 33, 806, 181), (727, 232, 880, 445)]
FIR_BOXES = [(313, 409, 660, 794), (649, 463, 981, 850), (668, 41, 960, 378), (193, 47, 439, 319)]

CARD = 512  # сторона карточки листвы
LEAVES_PER_CARD = 90
FIR_W, FIR_H = 1024, 512


def fetch(model, name):
    url = f"{BASE}/{model}/{model}_{name}_1k.png"
    data = urllib.request.urlopen(url, timeout=120).read()
    a = np.array(Image.open(io.BytesIO(data))).astype(np.float64)
    if a.max() > 255:
        a /= 257.0  # 16-бит → 8-бит
    return np.clip(a, 0, 255).astype(np.uint8)


def atlas(model, prefix):
    d = fetch(model, prefix + "_diff")[..., :3]
    a = fetch(model, prefix + "_alpha")
    if a.ndim == 3:
        a = a[..., 0]
    return Image.fromarray(np.dstack([d, a]), "RGBA")


def largest_part(s):
    """Оставляет в вырезке только самый большой кусок (без обрывков соседних веточек атласа)."""
    a = np.array(s.getchannel("A"))
    lab, n = ndimage.label(a > 40)
    if n > 1:
        sizes = ndimage.sum(np.ones_like(a), lab, range(1, n + 1))
        keep = ndimage.binary_dilation(lab == (int(np.argmax(sizes)) + 1), iterations=2)
        s.putalpha(Image.fromarray((a * keep).astype(np.uint8)))
    return s


def sprite(img, box, rnd, scale, angle, shade):
    s = largest_part(img.crop(box))
    s = s.resize((max(2, int(s.width * scale)), max(2, int(s.height * scale))), Image.LANCZOS)
    rgb = ImageEnhance.Brightness(s.convert("RGB")).enhance(shade)
    rgb.putalpha(s.getchannel("A"))
    return rgb.rotate(angle, resample=Image.BICUBIC, expand=True)


def broadleaf_card(img):
    rnd = random.Random(7)
    card = Image.new("RGBA", (CARD, CARD), (0, 0, 0, 0))
    draw = ImageDraw.Draw(card)
    # тонкие веточки от низа к краям клока
    for i in range(9):
        a = rnd.uniform(-2.4, -0.7)
        x1 = CARD / 2 + math.cos(a) * CARD * 0.42
        y1 = CARD * 0.55 + math.sin(a) * CARD * 0.42
        draw.line([(CARD / 2, CARD * 0.98), (x1, y1)], fill=(70, 56, 40, 255), width=4)
    # листья: в середине темнее (тень внутри кроны), к краю светлее и мельче
    for i in range(LEAVES_PER_CARD):
        r = math.sqrt(rnd.random()) * 0.40
        a = rnd.uniform(0, math.tau)
        cx = CARD / 2 + math.cos(a) * r * CARD
        cy = CARD * 0.47 + math.sin(a) * r * CARD * 0.9
        scale = rnd.uniform(0.55, 0.85) * (1.0 - r * 0.6)
        shade = rnd.uniform(0.75, 1.05) * (0.8 + r * 0.6)
        sp = sprite(img, rnd.choice(LEAF_BOXES), rnd, scale, rnd.uniform(0, 360), shade)
        card.alpha_composite(sp, (int(cx - sp.width / 2), int(cy - sp.height / 2)))
    return card


def fir_card(img):
    rnd = random.Random(11)
    card = Image.new("RGBA", (FIR_W, FIR_H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(card)
    # ветка: от левого края (у ствола) вправо, слегка провисает к концу
    pts = [(x, FIR_H * 0.45 + (x / FIR_W) ** 2 * FIR_H * 0.12) for x in range(0, FIR_W, 16)]
    draw.line(pts, fill=(78, 60, 42, 255), width=7)
    # веточки вдоль ветки, к концу мельче; ориентированы вперёд (вправо)
    n = 34
    for i in range(n):
        t = (i + rnd.random()) / n
        x = t * FIR_W * 0.92 + 20
        y = FIR_H * 0.45 + t * t * FIR_H * 0.12 + rnd.uniform(-FIR_H * 0.17, FIR_H * 0.17) * (1.0 - t * 0.5)
        scale = rnd.uniform(0.75, 1.0) * (1.05 - t * 0.55)
        shade = rnd.uniform(0.8, 1.05)
        sp = sprite(img, rnd.choice(FIR_BOXES), rnd, scale, -90 + rnd.uniform(-35, 35), shade)
        card.alpha_composite(sp, (int(x - sp.width / 2), int(y - sp.height / 2)))
    return card


def save(card, name):
    path = os.path.join(OUT, name)
    card.save(path, optimize=True)
    print(path, os.path.getsize(path) // 1024, "КБ")


def main():
    os.makedirs(OUT, exist_ok=True)
    save(broadleaf_card(atlas("tree_small_02", "leaves")), "broadleaf_card.png")
    save(fir_card(atlas("fir_tree_01", "twig")), "fir_card.png")


if __name__ == "__main__":
    main()
