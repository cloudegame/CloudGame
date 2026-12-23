#!/usr/bin/env python3
"""Генератор спрайтов государства первых эпох (assets/sprites/state/*.svg), этап H.

Признаки столицы и государства вблизи: частокол на земляном валу (секции и ворота),
дом правителя (длинный рубленый дом с резным коньком), большой шатёр вождя (союз племён),
капище (площадка с кругом камней, резной идол, камни-менгиры), знамя и тотемный столб
с лентами цвета государства. Запуск из корня проекта:
    python3 tools/gen_state.py
Стиль — docs/art-style.md и набор early/: вид спереди-сверху, свет сверху-слева, обводка
тёмным оттенком цвета (не чёрным), холодная полупрозрачная тень вправо-вниз.
Масштаб 3x: экранный размер = размер SVG / 3. Список, размеры и точки привязки —
assets/sprites/state/README.md (те же числа — STATE_ANCHORS в scripts/view/state_showcase.gd).

Полотнища знамени (banner_cloth_*) и ленты тотема (totem_ribbons) нарисованы в сером:
цвет государства даёт modulate спрайта.

Новые файлы получают *.svg.import с mipmaps (как у остальных наборов): генератор пишет их сам,
если их ещё нет (uid постоянный — от имени файла).
"""
import hashlib
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from gen_early import (  # noqa: E402  общие кисти и палитра первых эпох
    BONE, CLAY, EARTH, HIDE, OCHRE, STONE, STRAW, TURF, WOOD,
    blob, f, path, shadow, smooth_closed, stick, stone, thick,
)

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sprites", "state")
RES_DIR = "res://assets/sprites/state/"

LOG = {"light": "#a87e56", "mid": "#8a6040", "dark": "#6b4a32", "line": "#3f2a1b", "end": "#d2aa80", "core": "#b08458"}
SOOT = "#2e2622"  # сажа: роспись идола и тотема
CHALK = "#ece4cc"  # мел, белая глина
YELLOW_OCHRE = "#c98f3a"
# Серая гамма тканей под modulate (цвет государства): светлая, средняя, тень, обводка, узор.
CLOTH = {"light": "#f2f2f2", "mid": "#d6d6d6", "dark": "#a8a8a8", "line": "#5a5a5a", "pattern": "#8c8c8c"}
STEP = 72  # шаг секции частокола в px SVG = 24 px экрана (как у плетня)


def svg(w, h, comment, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n'
            f'  <!-- {comment} Сгенерировано tools/gen_state.py. -->\n' + body + '</svg>\n')


# ---------------------------------------------------------------- частокол


def stake(x, ground, top, w, rnd, shade=0.0):
    """Заострённое бревно частокола: тело, светлый левый край, тёмный правый, срез-остриё."""
    tip = top - w * 0.9
    lean = rnd.uniform(-0.8, 0.8)
    body = (f"M{f(x - w / 2)} {f(ground)} L{f(x - w / 2 + lean * 0.3)} {f(top)} L{f(x + lean)} {f(tip)} "
            f"L{f(x + w / 2 + lean * 0.3)} {f(top)} L{f(x + w / 2)} {f(ground)} Z")
    col = [LOG["mid"], LOG["light"], LOG["dark"]][rnd.randrange(3)] if shade == 0 else LOG["dark"]
    s = path(body, col, LOG["line"], 1.3)
    # свет слева, тень справа
    s += path(f"M{f(x - w / 2 + 1.4)} {f(ground - 2)} L{f(x - w / 2 + 1.4 + lean * 0.3)} {f(top + 1)}",
              line="#c9a07a", w=1.3, extra=' opacity="0.75"')
    s += path(f"M{f(x + w / 2 - 1.2)} {f(ground - 1)} L{f(x + w / 2 - 1.2 + lean * 0.3)} {f(top + 1)}",
              line="#4e3423", w=1.6, extra=' opacity="0.55"')
    # срез острия — светлая грань слева
    s += path(f"M{f(x - w / 2 + lean * 0.3)} {f(top)} L{f(x + lean)} {f(tip)} L{f(x + lean * 0.6)} {f(top + 1.5)} Z",
              LOG["end"], extra=' opacity="0.85"')
    # сучки и трещины
    if rnd.random() < 0.5:
        y = rnd.uniform(top + 8, ground - 10)
        s += f'  <ellipse cx="{f(x + rnd.uniform(-1, 1))}" cy="{f(y)}" rx="1.3" ry="0.9" fill="{LOG["line"]}" opacity="0.6"/>\n'
    return s


def bank_h(w, ground, rnd, gap=None):
    """Земляной вал под частоколом (горизонтальная секция): насыпь с дёрном, светлый верх, тень снизу.
    gap — проход (x0, x1), где вала нет (ворота)."""
    spans = [(0, w)] if gap is None else [(0, gap[0]), (gap[1], w)]
    s = ""
    for x0, x1 in spans:
        d = (f"M{f(x0)} {f(ground + 2)} Q{f(x0)} {f(ground - 9)} {f(x0 + 4)} {f(ground - 11)} "
             f"L{f(x1 - 4)} {f(ground - 11)} Q{f(x1)} {f(ground - 9)} {f(x1)} {f(ground + 2)} Z")
        s += path(d, EARTH["mid"], EARTH["line"], 1.3)
        s += path(f"M{f(x0 + 3)} {f(ground - 10)} L{f(x1 - 3)} {f(ground - 10)}", line=TURF["mid"], w=3.0)
        s += path(f"M{f(x0 + 3)} {f(ground - 11)} L{f(x1 - 3)} {f(ground - 11)}", line=TURF["light"], w=1.2)
        for i in range(int((x1 - x0) / 7)):
            gx = x0 + 3 + i * 7 + rnd.uniform(0, 4)
            if gx > x1 - 3:
                break
            b = ground - rnd.uniform(1, 7)
            s += path(f"M{f(gx)} {f(b)} l0.6 -3 M{f(gx + 1.8)} {f(b)} l-0.4 -2.4",
                      line=[TURF["light"], TURF["dark"]][i % 2], w=0.9, extra=' opacity="0.8"')
        # комья земли и камешки на склоне
        for i in range(int((x1 - x0) / 16)):
            cx = x0 + 6 + i * 16 + rnd.uniform(0, 6)
            s += f'  <ellipse cx="{f(cx)}" cy="{f(ground - rnd.uniform(1, 4))}" rx="1.4" ry="0.9" fill="{EARTH["dark"]}" opacity="0.7"/>\n'
        s += path(f"M{f(x0 + 2)} {f(ground + 1)} L{f(x1 - 2)} {f(ground + 1)}", line="#2a2216", w=1.6, extra=' opacity="0.35"')
    return s


def palisade_h():
    """Горизонтальная секция частокола на валу. Шаг 72 px SVG = 24 px экрана."""
    rnd = random.Random(201)
    w, h = 80, 84
    ground = 78
    b = shadow(46, ground + 1, 40, 3.4, 0.28)
    b += bank_h(w, ground, rnd)
    base = ground - 9
    # задняя перевязь (видна в щелях)
    b += path(f"M2 {base - 34} L78 {base - 34}", line="#4e3423", w=2.4)
    xs = [4 + i * 9 for i in range(9)]
    for x in xs:
        b += stake(x, base, base - rnd.uniform(46, 52), 9.4, rnd)
    # передняя перевязь из лыка и жердь
    b += stick(1, base - 16, 79, base - 15, 2.6, LOG["dark"], LOG["line"])
    for x in xs:
        b += path(f"M{f(x - 2)} {f(base - 18)} l4 3", line="#c4a676", w=1.0, extra=' opacity="0.8"')
    return svg(w, h, "Частокол на земляном валу (горизонтальная секция): заострённые брёвна, перевязь, дёрн на валу. "
               "Экранный размер 27x28. Точка привязки — левый край секции на земле (4, 78); правый — (76, 78): "
               "шаг 72 px SVG = 24 px экрана.", b)


def palisade_v():
    """Вертикальная секция частокола (вид вдоль стены): брёвна заслоняют друг друга, видны острия."""
    rnd = random.Random(203)
    w, h = 36, 132
    top_post, bottom_post = 54, 126
    b = shadow(20, bottom_post + 1, 10, 3, 0.24)
    # вал: длинная насыпь вдоль стены
    d = f"M4 {top_post - 6} Q4 {top_post - 12} 18 {top_post - 12} Q32 {top_post - 12} 32 {top_post - 6} L32 {bottom_post + 2} Q18 {bottom_post + 5} 4 {bottom_post + 2} Z"
    b += path(d, EARTH["mid"], EARTH["line"], 1.3)
    b += path(f"M8 {top_post - 4} L8 {bottom_post}", line=TURF["light"], w=1.4, extra=' opacity="0.9"')
    b += path(f"M28 {top_post - 4} L28 {bottom_post}", line=EARTH["dark"], w=2.0, extra=' opacity="0.6"')
    for i in range(10):
        y = top_post + i * 7.5 + rnd.uniform(0, 3)
        b += path(f"M{f(6 + rnd.uniform(0, 2))} {f(y)} l0.5 -2.6", line=TURF["mid"], w=0.9)
    height = 48
    n = 12
    for i in range(n + 1):
        y = top_post + (bottom_post - top_post) * i / n - 3
        b += stake(18 + rnd.uniform(-0.6, 0.6), y, y - height + rnd.uniform(-2, 2), 10.5, rnd, shade=0 if i == n else 0)
    # перевязь вдоль стены — светлые витки
    for i in range(n + 1):
        y = top_post + (bottom_post - top_post) * i / n - 3 - 16
        b += path(f"M13.5 {f(y)} l9 1.6", line="#c4a676", w=1.0, extra=' opacity="0.7"')
    return svg(w, h, "Частокол на валу (вертикальная секция, вид вдоль стены). Экранный размер 12x44. "
               f"Точка привязки — верхний конец секции на земле (18, {top_post}); нижний — (18, {bottom_post}): шаг 72 px SVG.", b)


def palisade_gate():
    """Ворота в частоколе: два высоких столба, перекладина с бычьим черепом, распахнутые створки, проход в валу."""
    rnd = random.Random(207)
    w, h = 80, 104
    ground = 98
    b = shadow(46, ground + 1, 40, 3.4, 0.28)
    gap = (22, 58)
    b += bank_h(w, ground, rnd, gap)
    base = ground - 9
    # утоптанный проход
    b += path(f"M{gap[0]} {ground + 2} L{gap[0] + 2} {base} L{gap[1] - 2} {base} L{gap[1]} {ground + 2} Z", "#8a7350", extra=' opacity="0.9"')
    b += path(f"M{gap[0] + 4} {ground} L{gap[1] - 4} {ground}", line="#6e5a3e", w=1.0, extra=' opacity="0.6"')
    # тёмный проём за воротами (вид внутрь)
    b += path(f"M{gap[0] + 2} {base} L{gap[0] + 2} {base - 50} L{gap[1] - 2} {base - 50} L{gap[1] - 2} {base} Z", "#3a3022")
    # вдали за воротами — светлая земля двора
    b += path(f"M{gap[0] + 3} {base - 22} L{gap[1] - 3} {base - 22} L{gap[1] - 3} {base - 50} L{gap[0] + 3} {base - 50} Z", "#5a4a34", extra=' opacity="0.8"')
    b += path(f"M{gap[0] + 4} {base - 2} Q40 {base - 12} {gap[1] - 4} {base - 2}", "#7e6a48", extra=' opacity="0.6"')
    # стены по бокам
    for x in [4, 13]:
        b += stake(x, base, base - rnd.uniform(46, 52), 9.4, rnd)
    for x in [67, 76]:
        b += stake(x, base, base - rnd.uniform(46, 52), 9.4, rnd)
    # створки распахнуты внутрь — видны как узкие плахи
    for x0, sign in [(gap[0] + 3, 1), (gap[1] - 3, -1)]:
        leaf = f"M{x0} {base} L{x0} {base - 40} L{x0 + sign * 6} {base - 38} L{x0 + sign * 6} {base - 2} Z"
        b += path(leaf, LOG["dark"], LOG["line"], 1.2)
        b += path(f"M{x0 + sign * 3} {base - 36} L{x0 + sign * 3} {base - 4}", line=LOG["light"], w=1.0, extra=' opacity="0.7"')
    # воротные столбы — толще и выше
    for x in [gap[0], gap[1]]:
        b += stick(x, base + 1, x, base - 62, 6.2, LOG["mid"], LOG["line"])
        b += path(f"M{x - 1.6} {base - 2} L{x - 1.6} {base - 60}", line="#c9a07a", w=1.2, extra=' opacity="0.7"')
        b += f'  <ellipse cx="{x}" cy="{base - 63}" rx="3" ry="1.6" fill="{LOG["end"]}" stroke="{LOG["line"]}" stroke-width="0.9"/>\n'
    # перекладина
    b += stick(gap[0] - 6, base - 52, gap[1] + 6, base - 52, 4.6, LOG["light"], LOG["line"], LOG["end"])
    b += path(f"M{gap[0] - 3} {base - 53.6} L{gap[1] + 3} {base - 53.6}", line="#d2aa80", w=1.0, extra=' opacity="0.7"')
    # бычий череп с рогами над воротами — оберег
    cx, cy = 40, base - 54
    b += thick(f"M{cx - 4} {cy - 3} Q{cx - 12} {cy - 6} {cx - 13} {cy - 13}", 2.2, BONE["fill"], BONE["line"])
    b += thick(f"M{cx + 4} {cy - 3} Q{cx + 12} {cy - 6} {cx + 13} {cy - 13}", 2.2, BONE["fill"], BONE["line"])
    skull = f"M{cx - 5} {cy - 5} Q{cx} {cy - 8} {cx + 5} {cy - 5} L{cx + 3.6} {cy + 3} Q{cx} {cy + 7} {cx - 3.6} {cy + 3} Z"
    b += path(skull, BONE["fill"], BONE["line"], 1.1)
    b += f'  <circle cx="{cx - 2}" cy="{cy - 1.6}" r="1.1" fill="#4a3c2c"/><circle cx="{cx + 2}" cy="{cy - 1.6}" r="1.1" fill="#4a3c2c"/>\n'
    # обмотка охрой на столбах
    for x in [gap[0], gap[1]]:
        b += path(f"M{x - 3} {base - 44} l6 2 M{x - 3} {base - 41} l6 2", line=OCHRE, w=1.3)
    return svg(w, h, "Ворота в частоколе: высокие столбы, перекладина с бычьим черепом, распахнутые створки, проход в валу. "
               f"Экранный размер 27x35. Точка привязки — левый край секции на земле (4, {ground}); правый — (76, {ground}): "
               "встаёт вместо секции palisade_h.", b)


# ---------------------------------------------------------------- дом правителя и шатёр вождя


def chief_house():
    """Дом правителя ранних государств: длинный рубленый дом, высокая двускатная кровля из драни,
    резной конёк с конскими головами, крыльцо на столбах, резные причелины охрой."""
    rnd = random.Random(301)
    w, h = 204, 162
    ground = 152
    b = shadow(110, ground + 1, 96, 8, 0.32)
    b += (f'  <defs><linearGradient id="logs" x1="0" y1="0" x2="1" y2="0">'
          f'<stop offset="0" stop-color="{LOG["light"]}"/><stop offset="0.7" stop-color="{LOG["mid"]}"/>'
          f'<stop offset="1" stop-color="{LOG["dark"]}"/></linearGradient>'
          f'<linearGradient id="shingle" x1="0" y1="0" x2="1" y2="1">'
          f'<stop offset="0" stop-color="#9a8466"/><stop offset="0.55" stop-color="#7c6a52"/><stop offset="1" stop-color="#5e5040"/>'
          f'</linearGradient></defs>\n')
    # каменный цоколь
    b += path(f"M14 {ground} L14 {ground - 8} L190 {ground - 8} L190 {ground} Q102 {ground + 4} 14 {ground} Z", STONE["mid"], STONE["line"], 1.2)
    for i in range(14):
        b += stone(18 + i * 12.5 + rnd.uniform(-1, 1), ground - 4, 5.2, 3, rnd)
    # стены-срубы
    wall_top = ground - 62
    b += path(f"M16 {ground - 8} L16 {wall_top} L188 {wall_top} L188 {ground - 8} Z", "url(#logs)", LOG["line"], 1.6)
    for i in range(9):
        y = wall_top + 3 + i * 6
        b += path(f"M16 {y + 3} Q102 {y + 1.2} 188 {y + 3}", line=LOG["line"], w=1.1, extra=' opacity="0.65"')
        b += path(f"M17 {y + 0.8} Q102 {y - 1} 187 {y + 0.8}", line="#c49a70", w=0.8, extra=' opacity="0.45"')
        # торцы брёвен на углах
        for x in [14, 190]:
            b += f'  <ellipse cx="{x}" cy="{y + 1.5}" rx="3.4" ry="2.8" fill="{LOG["end"]}" stroke="{LOG["line"]}" stroke-width="0.9"/>\n'
            b += f'  <circle cx="{x}" cy="{y + 1.5}" r="0.9" fill="{LOG["core"]}"/>\n'
    # окна-волоковые с резными наличниками (ночью светятся)
    for x in [44, 160]:
        b += path(f"M{x - 8} {ground - 40} L{x + 8} {ground - 40} L{x + 8} {ground - 30} L{x - 8} {ground - 30} Z", "#2a1d14", LOG["line"], 1.3)
        b += path(f"M{x - 11} {ground - 42} L{x + 11} {ground - 42} L{x + 8} {ground - 46} L{x} {ground - 49} L{x - 8} {ground - 46} Z",
                  LOG["light"], LOG["line"], 1.1)
        b += path(f"M{x - 10} {ground - 28} L{x + 10} {ground - 28}", line=LOG["light"], w=2.4)
        b += path(f"M{x - 4} {ground - 45} l4 -2 l4 2", line=OCHRE, w=1.0)
    # крыльцо: навес на резных столбах, высокое крыльцо со ступенями
    porch_l, porch_r = 82, 122
    b += path(f"M{porch_l - 4} {ground - 8} L{porch_l - 4} {ground - 18} L{porch_r + 4} {ground - 18} L{porch_r + 4} {ground - 8} Z",
              LOG["mid"], LOG["line"], 1.3)
    for i, y in enumerate([ground - 2, ground - 6, ground - 10]):
        b += stick(porch_l - 2 + i * 2, y, porch_r + 2 - i * 2, y, 3.0, [LOG["mid"], LOG["light"], LOG["mid"]][i], LOG["line"])
    # дверь
    b += path(f"M92 {ground - 18} L92 {ground - 50} Q102 {ground - 56} 112 {ground - 50} L112 {ground - 18} Z", "#3a2818", LOG["line"], 1.4)
    for x in [96, 102, 108]:
        b += path(f"M{x} {ground - 20} L{x} {ground - 50}", line="#5a3e28", w=1.0)
    b += path(f"M94 {ground - 34} L110 {ground - 34}", line="#2a1d14", w=1.6)
    # столбы навеса с перехватами
    for x in [porch_l, porch_r]:
        b += stick(x, ground - 18, x, ground - 70, 4.2, LOG["light"], LOG["line"])
        for y in [ground - 30, ground - 48]:
            b += f'  <ellipse cx="{x}" cy="{y}" rx="3.6" ry="1.6" fill="{LOG["dark"]}" stroke="{LOG["line"]}" stroke-width="0.8"/>\n'
    # кровля дома: высокая, двускатная, вид спереди-сверху — задний скат виден как трапеция
    roof = f"M4 {wall_top + 8} L26 {wall_top - 46} L178 {wall_top - 46} L200 {wall_top + 8} Q102 {wall_top + 14} 4 {wall_top + 8} Z"
    b += path(roof, "url(#shingle)", "#3a3026", 1.8)
    b += f'  <defs><clipPath id="roofc"><path d="{roof}"/></clipPath></defs>\n'
    b += '  <g clip-path="url(#roofc)">\n'
    # ряды драни
    for r in range(8):
        y = wall_top - 44 + r * 7.2
        b += path(f"M0 {f(y + 6)} L204 {f(y + 6)}", line="#4a3e30", w=1.0, extra=' opacity="0.6"')
        off = (r % 2) * 5
        for x in range(off, 204, 10):
            b += path(f"M{x} {f(y)} L{x + rnd.uniform(-0.5, 0.5)} {f(y + 6)}", line="#5a4c3c", w=0.7, extra=' opacity="0.55"')
        b += path(f"M0 {f(y + 1)} L204 {f(y + 1)}", line="#b09a7a", w=0.7, extra=' opacity="0.35"')
    # мох и свет на кровле
    for cx, cy in [(46, wall_top - 10), (150, wall_top - 26), (112, wall_top)]:
        b += path(blob(cx, cy, 9, 3, rnd, 7, 0.3), "#6e7a46", extra=' opacity="0.45"')
    b += path(f"M150 {wall_top - 48} L204 {wall_top - 48} L204 {wall_top + 16} L178 {wall_top + 16} Z", "#1e1a14", extra=' opacity="0.16"')
    b += '  </g>\n'
    # причелины — резные доски по краю ската, охра и белая глина
    b += thick(f"M4 {wall_top + 8} L26 {wall_top - 46}", 4.6, LOG["light"], LOG["line"])
    b += thick(f"M200 {wall_top + 8} L178 {wall_top - 46}", 4.6, LOG["mid"], LOG["line"])
    for k in range(5):
        t = (k + 0.5) / 5
        for x0, x1 in [(4, 26), (200, 178)]:
            x = x0 + (x1 - x0) * t
            y = wall_top + 8 - 54 * t
            b += f'  <circle cx="{f(x)}" cy="{f(y)}" r="1.1" fill="{OCHRE}"/>\n'
    # конёк — бревно-охлупень с конскими головами на концах
    ridge_y = wall_top - 48
    b += stick(22, ridge_y, 182, ridge_y, 6.0, LOG["mid"], LOG["line"], LOG["end"])
    b += path(f"M26 {ridge_y - 2} L178 {ridge_y - 2}", line="#c9a07a", w=1.2, extra=' opacity="0.7"')
    for x, sgn in [(20, -1), (184, 1)]:
        neck = (f"M{x} {ridge_y + 2} Q{x + sgn * 4} {ridge_y - 8} {x + sgn * 3} {ridge_y - 14} "
                f"Q{x + sgn * 8} {ridge_y - 18} {x + sgn * 13} {ridge_y - 14} L{x + sgn * 12} {ridge_y - 11} "
                f"Q{x + sgn * 7} {ridge_y - 12} {x + sgn * 6} {ridge_y - 7} Q{x + sgn * 7} {ridge_y - 1} {x + sgn * 2} {ridge_y + 3} Z")
        b += path(neck, LOG["light"], LOG["line"], 1.3)
        b += path(f"M{x + sgn * 3} {ridge_y - 15} l{sgn * -2} -4", line=LOG["line"], w=1.6)  # ухо
        b += f'  <circle cx="{x + sgn * 8}" cy="{ridge_y - 14.6}" r="0.9" fill="{LOG["line"]}"/>\n'
    # навес крыльца — малая двускатная кровля
    proof = f"M{porch_l - 10} {ground - 64} L102 {ground - 84} L{porch_r + 10} {ground - 64} L{porch_r + 6} {ground - 60} L102 {ground - 78} L{porch_l - 6} {ground - 60} Z"
    b += path(proof, "#8a7458", "#3a3026", 1.4)
    b += path(f"M{porch_l - 6} {ground - 64} L102 {ground - 82}", line="#b8a080", w=1.0, extra=' opacity="0.8"')
    # резной знак над входом: солнце охрой
    b += f'  <circle cx="102" cy="{ground - 66}" r="4" fill="none" stroke="{OCHRE}" stroke-width="1.6"/>\n'
    for i in range(6):
        a = i * math.pi / 3
        b += path(f"M{f(102 + math.cos(a) * 5.4)} {f(ground - 66 + math.sin(a) * 5.4)} L{f(102 + math.cos(a) * 7.4)} {f(ground - 66 + math.sin(a) * 7.4)}",
                  line=OCHRE, w=1.2)
    # дымок-продух над кровлей
    b += path(f"M150 {ridge_y - 2} L150 {ridge_y - 10} L158 {ridge_y - 10} L158 {ridge_y - 2} Z", LOG["dark"], LOG["line"], 1.1)
    # щиты и чурбаки у стены
    b += f'  <ellipse cx="66" cy="{ground - 22}" rx="7" ry="8" fill="#8a5a3b" stroke="#3f2a1b" stroke-width="1.2"/>\n'
    b += f'  <circle cx="66" cy="{ground - 22}" r="2" fill="#9aa0a8" stroke="#4a4d55" stroke-width="0.8"/>\n'
    b += path(f"M60 {ground - 27} Q66 {ground - 31} 72 {ground - 27}", line="#b08458", w=1.0)
    b += f'  <ellipse cx="140" cy="{ground - 21}" rx="7" ry="8" fill="{OCHRE}" stroke="#4a1c14" stroke-width="1.2"/>\n'
    b += f'  <circle cx="140" cy="{ground - 21}" r="2" fill="#9aa0a8" stroke="#4a4d55" stroke-width="0.8"/>\n'
    return svg(w, h, "Дом правителя: длинный рубленый дом на каменном цоколе, высокая кровля из драни, конёк с конскими "
               f"головами, крыльцо на резных столбах, щиты у стены. Экранный размер 68x54. Основание — (102, {ground}). "
               f"Окна (свет ночью) — (44, {ground - 35}) и (160, {ground - 35}), дымник — (154, {ground - 120}).", b)


def chief_hut():
    """Большой шатёр вождя (союз племён): высокий конус из шкур с росписью охрой, оленьи рога над входом,
    шест с конским хвостом, черепа-обереги."""
    rnd = random.Random(311)
    w, h = 150, 144
    ground = 136
    b = shadow(80, ground, 64, 8, 0.3)
    top = (75, 22)
    for dx, ang in [(-12, -20), (-6, -10), (0, 0), (6, 10), (12, 20)]:
        x2 = top[0] + math.sin(math.radians(ang)) * 22
        y2 = top[1] - math.cos(math.radians(ang)) * 18
        b += stick(top[0] + dx * 0.4, top[1] + 8, x2, y2, 2.8, WOOD["mid"], WOOD["line"])
    cover = (f"M8 {ground - 4} Q20 {ground - 40} 42 {ground - 78} Q62 {ground - 104} 70 {ground - 110} L80 {ground - 110} "
             f"Q88 {ground - 104} 108 {ground - 78} Q130 {ground - 40} 142 {ground - 4} Q110 {ground + 2} 75 {ground + 1} Q40 {ground + 2} 8 {ground - 4} Z")
    b += (f'  <defs><linearGradient id="hidesc" x1="0" y1="0" x2="1" y2="0.3">'
          f'<stop offset="0" stop-color="#d2b48a"/><stop offset="0.6" stop-color="{HIDE["light"]}"/>'
          f'<stop offset="1" stop-color="{HIDE["mid"]}"/></linearGradient>'
          f'<clipPath id="conec"><path d="{cover}"/></clipPath></defs>\n')
    b += path(cover, "url(#hidesc)", HIDE["line"], 2.0)
    b += '  <g clip-path="url(#conec)">\n'
    # лоскуты шкур
    for cx, cy, rx, ry, col in [(36, ground - 30, 16, 11, "#bf9c70"), (112, ground - 28, 17, 12, "#9a7650"),
                                (60, ground - 70, 12, 10, "#c8a678"), (94, ground - 66, 12, 10, "#a07c54")]:
        d = blob(cx, cy, rx, ry, rnd, 7, 0.22)
        b += path(d, col, HIDE["line"], 1.0, ' opacity="0.85"')
        b += path(d, "none", "#e0c49a", 0.8, ' stroke-dasharray="1.6 2" opacity="0.7"')
    # пояса росписи: охра, сажа, мел — зигзаг, точки, ромбы
    for y, kind in [(ground - 22, "zig"), (ground - 52, "dots"), (ground - 84, "zig")]:
        b += path(f"M0 {y + 6} Q75 {y - 4} 150 {y + 6}", line=OCHRE, w=4.0, extra=' opacity="0.85"')
        if kind == "zig":
            d = f"M0 {y + 6}"
            for i in range(16):
                x = i * 10
                yy = y + 5 - 4.4 * math.cos((x - 75) / 150 * math.pi) ** 0
                d += f" L{x + 5} {f(yy - 3 + 9 * ((x - 75) / 150) ** 2)} L{x + 10} {f(yy + 2 + 9 * ((x - 75) / 150) ** 2)}"
            b += path(d, line=SOOT, w=1.2, extra=' opacity="0.8"')
        else:
            for i in range(14):
                x = 8 + i * 10
                yy = y + 1 + 10 * ((x - 75) / 150) ** 2
                b += f'  <circle cx="{x}" cy="{f(yy)}" r="1.4" fill="{CHALK}"/>\n'
    b += path(f"M84 18 Q104 60 146 {ground} L150 {ground} L150 0 L84 0 Z", "#3a2818", extra=' opacity="0.18"')
    b += '  </g>\n'
    # знак-солнце над входом
    b += f'  <circle cx="75" cy="{ground - 66}" r="7" fill="none" stroke="{OCHRE}" stroke-width="2.2"/>\n'
    b += f'  <circle cx="75" cy="{ground - 66}" r="2.4" fill="{OCHRE}"/>\n'
    for i in range(8):
        a = i * math.pi / 4
        b += path(f"M{f(75 + math.cos(a) * 9.4)} {f(ground - 66 + math.sin(a) * 9.4)} L{f(75 + math.cos(a) * 12.6)} {f(ground - 66 + math.sin(a) * 12.6)}",
                  line=OCHRE, w=1.8)
    # вход с откинутым пологом
    b += path(f"M62 {ground} Q63 {ground - 26} 75 {ground - 42} Q87 {ground - 26} 88 {ground} Z", "#24180f", "#160e08", 1.4)
    b += path(f"M75 {ground - 42} Q88 {ground - 36} 94 {ground - 22} Q97 {ground - 10} 96 {ground} L89 {ground} Q88 {ground - 16} 83 {ground - 28} Q79 {ground - 36} 75 {ground - 42} Z",
              "#d2b48a", HIDE["line"], 1.4)
    b += path(f"M84 {ground - 30} Q88 {ground - 20} 92 {ground - 4}", line=OCHRE, w=1.4)
    # оленьи рога над входом
    cx, cy = 75, ground - 46
    for sgn in [-1, 1]:
        b += thick(f"M{cx + sgn * 2} {cy} Q{cx + sgn * 10} {cy - 4} {cx + sgn * 16} {cy - 16}", 2.0, BONE["fill"], BONE["line"])
        b += thick(f"M{cx + sgn * 9} {cy - 3} l{sgn * 2} -7 M{cx + sgn * 13} {cy - 9} l{sgn * 4} -4", 1.4, BONE["fill"], BONE["line"])
    b += f'  <ellipse cx="{cx}" cy="{cy + 1}" rx="3.2" ry="2.4" fill="{BONE["fill"]}" stroke="{BONE["line"]}" stroke-width="1"/>\n'
    # колышки и камни, придавливающие край
    for x in [14, 32, 118, 136]:
        b += stick(x, ground - 1, x + (1 if x > 75 else -1), ground - 7, 2.0, WOOD["dark"], WOOD["line"])
    b += stone(22, ground - 1, 5, 3, rnd)
    b += stone(128, ground, 5.4, 3.2, rnd)
    # свет на левом скате
    b += path(f"M18 {ground - 12} Q32 {ground - 50} 64 {ground - 100}", line="#ecd2a4", w=1.8, extra=' opacity="0.5"')
    return svg(w, h, "Большой шатёр вождя (союз племён): конус из шкур, пояса росписи охрой, сажей и мелом, оленьи рога "
               f"над входом. Экранный размер 50x48. Основание — (75, {ground}). Дымник — (75, 4).", b)


# ---------------------------------------------------------------- капище


def shrine_ground():
    """Площадка капища (плоская, кладётся в слой дорожек): кольцевой ров с валиком, круг камней,
    две ямы для огня и утоптанная середина. Идол, камни-менгиры и огонь ставятся отдельными спрайтами."""
    rnd = random.Random(401)
    w, h = 192, 128
    cx, cy = 96, 64
    b = (f'  <defs><radialGradient id="sg" cx="0.5" cy="0.5" r="0.5">'
         f'<stop offset="0" stop-color="#a08660"/><stop offset="0.7" stop-color="#94795a"/>'
         f'<stop offset="0.9" stop-color="#8a7350" stop-opacity="0.7"/><stop offset="1" stop-color="#857048" stop-opacity="0"/>'
         f'</radialGradient></defs>\n')
    b += f'  <ellipse cx="{cx}" cy="{cy}" rx="96" ry="64" fill="url(#sg)"/>\n'
    # кольцевой ров: тёмное кольцо, светлый внешний валик
    b += f'  <ellipse cx="{cx}" cy="{cy}" rx="80" ry="52" fill="none" stroke="{EARTH["dark"]}" stroke-width="7" opacity="0.8"/>\n'
    b += f'  <ellipse cx="{cx}" cy="{cy + 1.4}" rx="80" ry="52" fill="none" stroke="#3c2f20" stroke-width="2.4" opacity="0.6"/>\n'
    b += f'  <ellipse cx="{cx}" cy="{cy - 1}" rx="86" ry="57" fill="none" stroke="{EARTH["light"]}" stroke-width="3" opacity="0.65"/>\n'
    # дёрн на валике
    for i in range(46):
        a = 2 * math.pi * i / 46
        x, y = cx + math.cos(a) * 87, cy + math.sin(a) * 58
        b += path(f"M{f(x)} {f(y)} l0.5 -2.6 M{f(x + 1.6)} {f(y)} l-0.4 -2", line=[TURF["light"], TURF["mid"]][i % 2], w=0.9)
    # проход в рву с востока на запад нет — вход с юга (к зрителю)
    b += path(f"M{cx - 9} {cy + 46} L{cx - 7} {cy + 62} L{cx + 7} {cy + 62} L{cx + 9} {cy + 46} Z", "#9a8058")
    # круг плоских камней
    for i in range(16):
        a = 2 * math.pi * i / 16 + 0.1
        x, y = cx + math.cos(a) * 64, cy + math.sin(a) * 41
        if abs(x - cx) < 10 and y > cy:
            continue
        b += stone(x, y, rnd.uniform(4.2, 5.6), rnd.uniform(2.6, 3.4), rnd)
    # ямы для огня: зола и угли (огонь — отдельный спрайт)
    for fx in [cx - 34, cx + 34]:
        b += path(blob(fx, cy + 8, 9, 5.4, rnd, 8, 0.15), "#4a4038", "#2e2822", 1.0)
        b += path(blob(fx, cy + 8, 6, 3.4, rnd, 7, 0.2), "#6e665c", extra=' opacity="0.8"')
        for k in range(5):
            b += f'  <circle cx="{f(fx + rnd.uniform(-4, 4))}" cy="{f(cy + 8 + rnd.uniform(-2, 2))}" r="0.9" fill="#c8502a" opacity="0.8"/>\n'
    # середина: камень-жертвенник у подножия идола
    b += path(blob(cx, cy + 10, 11, 5, rnd, 9, 0.12), STONE["mid"], STONE["line"], 1.2)
    b += path(f"M{cx - 8} {cy + 8} Q{cx} {cy + 5} {cx + 7} {cy + 8}", line=STONE["light"], w=1.0)
    for k in range(4):
        b += f'  <circle cx="{f(cx - 5 + k * 3.4)}" cy="{f(cy + 9.6)}" r="1.2" fill="{["#b5303a", "#d39b2a", "#8e2448", "#e8dfc8"][k]}"/>\n'
    # тропинка от входа
    b += path(f"M{cx - 3} {cy + 46} Q{cx - 1} {cy + 30} {cx} {cy + 18}", line="#a68c62", w=6, extra=' opacity="0.6"')
    return svg(w, h, "Площадка капища: кольцевой ров с валиком, круг камней, две ямы для огня, камень-жертвенник с "
               f"дарами. Плоская, класть в слой дорожек. Экранный размер 64x43. Привязка — центр ({cx}, {cy}); "
               f"идол — в ({cx}, {cy + 4}), огни — в ({cx - 34}, {cy + 8}) и ({cx + 34}, {cy + 8}).", b)


def idol():
    """Идол капища: высокий резной столб, четыре лика под общей шапкой, руки с рогом, роспись охрой и сажей."""
    rnd = random.Random(411)
    w, h = 42, 132
    ground = 126
    cx = 21
    b = shadow(26, ground, 14, 3.4, 0.3)
    top = 16
    body = (f"M{cx - 7.5} {ground} L{cx - 7} {top + 26} Q{cx - 7.6} {top + 10} {cx - 5} {top + 6} L{cx + 5} {top + 6} "
            f"Q{cx + 7.6} {top + 10} {cx + 7} {top + 26} L{cx + 7.5} {ground} Z")
    b += (f'  <defs><linearGradient id="idolw" x1="0" y1="0" x2="1" y2="0">'
          f'<stop offset="0" stop-color="#b48a62"/><stop offset="0.55" stop-color="{LOG["mid"]}"/>'
          f'<stop offset="1" stop-color="{LOG["dark"]}"/></linearGradient></defs>\n')
    b += path(body, "url(#idolw)", LOG["line"], 1.5)
    # шапка
    # круглая шапка с меховой опушкой: тёмное дерево, пояс охрой
    cap = f"M{cx - 8.5} {top + 10} Q{cx - 9} {top + 1} {cx} {top} Q{cx + 9} {top + 1} {cx + 8.5} {top + 10} Z"
    b += path(cap, LOG["dark"], LOG["line"], 1.3)
    b += path(f"M{cx - 9} {top + 9} Q{cx} {top + 11} {cx + 9} {top + 9}", line=OCHRE, w=3.0)
    b += path(f"M{cx - 5} {top + 3.6} Q{cx - 2} {top + 1.6} {cx + 1} {top + 1.8}", line="#b08458", w=1.0, extra=' opacity="0.8"')
    # лик: брови, глаза, нос, усы
    fy = top + 18
    b += path(f"M{cx - 5.4} {fy - 2} L{cx - 1} {fy - 1}  M{cx + 1} {fy - 1} L{cx + 5.4} {fy - 2}", line=LOG["line"], w=1.4)
    b += f'  <ellipse cx="{cx - 3}" cy="{fy + 1}" rx="1.4" ry="0.9" fill="{SOOT}"/><ellipse cx="{cx + 3}" cy="{fy + 1}" rx="1.4" ry="0.9" fill="{SOOT}"/>\n'
    b += path(f"M{cx} {fy} L{cx - 1} {fy + 5} L{cx + 1} {fy + 5}", line=LOG["line"], w=1.1)
    b += path(f"M{cx - 4} {fy + 8} Q{cx} {fy + 6} {cx + 4} {fy + 8}", line=LOG["line"], w=1.2)
    # соседний лик сбоку — только край (четырёхликий столб)
    b += path(f"M{cx + 6.4} {fy - 1} l0.8 2 l-0.8 2", line=LOG["line"], w=1.0, extra=' opacity="0.7"')
    b += path(f"M{cx - 6.4} {fy - 1} l-0.8 2 l0.8 2", line="#d2aa80", w=1.0, extra=' opacity="0.7"')
    # руки, держащие рог
    ay = top + 40
    b += path(f"M{cx - 7} {ay - 6} Q{cx - 3} {ay} {cx + 2} {ay - 1}", line=LOG["line"], w=1.6)
    b += path(f"M{cx + 7} {ay - 8} Q{cx + 5} {ay - 3} {cx + 2} {ay - 2}", line=LOG["line"], w=1.6)
    b += path(f"M{cx - 1} {ay - 4} Q{cx + 3} {ay - 10} {cx + 3} {ay - 16} L{cx + 5} {ay - 15} Q{cx + 5} {ay - 8} {cx + 1} {ay - 2} Z",
              BONE["fill"], BONE["line"], 1.0)
    # пояс и резные пояса-узоры охрой, сажей, мелом
    for y, col in [(top + 50, OCHRE), (top + 66, SOOT), (top + 84, OCHRE)]:
        b += path(f"M{cx - 7} {y} Q{cx} {y + 1.6} {cx + 7} {y}", line=col, w=2.4)
    zig = f"M{cx - 6.6} {top + 58}"
    for i in range(6):
        zig += f" l2.2 {'-3' if i % 2 == 0 else '3'}"
    b += path(zig, line=CHALK, w=1.0, extra=' opacity="0.9"')
    for i in range(3):
        b += f'  <circle cx="{cx - 4 + i * 4}" cy="{top + 75}" r="1.1" fill="{CHALK}"/>\n'
    # трещины, свет, тень
    b += path(f"M{cx - 5.2} {ground - 4} L{cx - 5} {top + 22}", line="#d8b48a", w=1.1, extra=' opacity="0.6"')
    b += path(f"M{cx + 4.6} {ground - 6} L{cx + 4.8} {top + 30}", line="#3f2a1b", w=1.6, extra=' opacity="0.4"')
    b += path(f"M{cx - 1} {ground - 14} l1.4 -10", line=LOG["line"], w=0.7, extra=' opacity="0.6"')
    # подножие: камни и дары (рога, ленты)
    b += stone(cx - 9, ground - 1, 5.4, 3.2, rnd)
    b += stone(cx + 10, ground, 5.0, 3.0, rnd)
    b += thick(f"M{cx - 2} {ground - 2} Q{cx + 4} {ground - 8} {cx + 8} {ground - 4}", 1.6, BONE["fill"], BONE["line"])
    return svg(w, h, "Идол капища: резной четырёхликий столб, шапка охрой, руки с рогом, пояса росписи, камни и дары у "
               f"подножия. Экранный размер 14x44. Основание — ({cx}, {ground}).", b)


def menhir():
    """Камень-менгир: стоячий камень с выбитыми знаками (солнце, змейка) — капище в степи и у гор."""
    rnd = random.Random(421)
    w, h = 36, 66
    ground = 60
    b = shadow(22, ground, 13, 3.2, 0.3)
    body = (f"M5 {ground} Q3 {ground - 22} 7 {ground - 40} Q10 {ground - 52} 18 {ground - 54} Q27 {ground - 52} 29 {ground - 38} "
            f"Q32 {ground - 20} 30 {ground} Q18 {ground + 3} 5 {ground} Z")
    b += (f'  <defs><linearGradient id="mst" x1="0" y1="0" x2="1" y2="0.4">'
          f'<stop offset="0" stop-color="#b4aca0"/><stop offset="0.55" stop-color="{STONE["mid"]}"/>'
          f'<stop offset="1" stop-color="{STONE["dark"]}"/></linearGradient></defs>\n')
    b += path(body, "url(#mst)", STONE["line"], 1.5)
    # выбитые знаки
    b += f'  <circle cx="17" cy="{ground - 38}" r="4" fill="none" stroke="#55504a" stroke-width="1.3"/>\n'
    b += f'  <circle cx="17" cy="{ground - 38}" r="1.1" fill="#55504a"/>\n'
    b += path(f"M11 {ground - 26} q3 -3 6 0 t6 0", line="#55504a", w=1.3)
    b += path(f"M12 {ground - 18} L22 {ground - 18}", line="#55504a", w=1.1, extra=' opacity="0.8"')
    # лишайник и свет
    for cx, cy in [(10, ground - 10), (24, ground - 44), (26, ground - 8)]:
        b += path(blob(cx, cy, 3.2, 2, rnd, 6, 0.3), "#a8a46a", extra=' opacity="0.6"')
    b += path(f"M8 {ground - 6} Q6 {ground - 26} 10 {ground - 42}", line="#d8d2c6", w=1.2, extra=' opacity="0.6"')
    # охра — след подношения
    b += path(f"M15 {ground - 47} l4 0", line=OCHRE, w=1.6, extra=' opacity="0.8"')
    return svg(w, h, "Камень-менгир с выбитыми знаками солнца и змейки, следы охры. "
               f"Экранный размер 12x22. Основание — (18, {ground}).", b)


# ---------------------------------------------------------------- знамя и тотем


BANNER_W, BANNER_H, BANNER_GROUND = 54, 156, 150
BANNER_POLE_X = 27
BANNER_BAR_Y = 20


def banner_pole():
    """Древко знамени: высокий шест с перекладиной, навершие — бронзово-каменный диск-солнце, у подножия камни."""
    rnd = random.Random(501)
    g = BANNER_GROUND
    x = BANNER_POLE_X
    b = shadow(x + 6, g, 12, 3, 0.3)
    b += stick(x, g, x, 10, 3.6, LOG["mid"], LOG["line"])
    b += path(f"M{x - 0.8} {g - 2} L{x - 0.8} 12", line="#c9a07a", w=0.9, extra=' opacity="0.7"')
    # перекладина
    b += stick(x - 17, BANNER_BAR_Y, x + 17, BANNER_BAR_Y, 2.4, LOG["light"], LOG["line"], LOG["end"])
    # навершие: диск-солнце
    b += f'  <circle cx="{x}" cy="7" r="5" fill="#c89a48" stroke="#5e4220" stroke-width="1.2"/>\n'
    b += f'  <circle cx="{x}" cy="7" r="2" fill="none" stroke="#5e4220" stroke-width="0.9"/>\n'
    b += path(f"M{x - 3} 4.6 Q{x - 1} 3 {x + 1} 3.4", line="#f0d48a", w=0.9)
    # обмотка и подпорные камни
    b += path(f"M{x - 2.4} {g - 30} l4.8 1.6 M{x - 2.4} {g - 27} l4.8 1.6", line=OCHRE, w=1.2)
    b += stone(x - 7, g - 1, 5, 3, rnd)
    b += stone(x + 7, g, 5.4, 3.2, rnd)
    b += stone(x, g + 1, 4, 2.4, rnd)
    return svg(BANNER_W, BANNER_H, "Древко знамени: шест с перекладиной, навершие — диск-солнце, камни у подножия. "
               f"Полотнище — banner_cloth_* поверх, той же привязкой. Экранный размер 18x52. Основание — ({x}, {g}).", b)


def banner_cloth(frame):
    """Полотнище знамени (серое: цвет государства задаёт modulate), три кадра колыхания на ветру.
    Свисает с перекладины, низ — три языка с кистями, по краю — тёмная кайма-узор."""
    x = BANNER_POLE_X
    top = BANNER_BAR_Y + 1
    lw, rw = x - 15, x + 15
    length = 46
    sway = [0.0, 1.8, -1.4][frame]
    bend = [0.0, 1.0, -0.8][frame]
    # низ — три языка
    bottom = top + length
    tongues = [(lw, rw - 20), (lw + 10, rw - 10), (lw + 20, rw)]
    d = f"M{lw} {top}"
    d += f" Q{f(lw - 1 + bend)} {f(top + length * 0.5)} {f(lw + sway)} {f(bottom - 4)}"
    for i, (a, c) in enumerate(tongues):
        mid = (a + c) / 2 + sway
        d += f" L{f(mid)} {f(bottom + 6 + (i % 2) * 2 + bend)} L{f(c + sway)} {f(bottom - 4 + (1 if i == 1 else 0))}"
    d += f" Q{f(rw + 1 + bend)} {f(top + length * 0.5)} {rw} {top} Z"
    s = (f'  <defs><linearGradient id="cl{frame}" x1="0" y1="0" x2="1" y2="0">'
         f'<stop offset="0" stop-color="{CLOTH["light"]}"/><stop offset="0.6" stop-color="{CLOTH["mid"]}"/>'
         f'<stop offset="1" stop-color="{CLOTH["dark"]}"/></linearGradient>'
         f'<clipPath id="cc{frame}"><path d="{d}"/></clipPath></defs>\n')
    s += path(d, f"url(#cl{frame})", CLOTH["line"], 1.4)
    s += f'  <g clip-path="url(#cc{frame})">\n'
    # складки
    for k, fx in enumerate([x - 7, x + 1, x + 9]):
        ph = [0, 1.4, -1.0][frame] * (1 if k % 2 == 0 else -1)
        s += path(f"M{f(fx)} {top + 2} Q{f(fx + ph)} {f(top + length * 0.5)} {f(fx + sway * 0.8)} {f(bottom + 4)}",
                  line=CLOTH["dark"], w=2.2, extra=' opacity="0.55"')
        s += path(f"M{f(fx - 2)} {top + 2} Q{f(fx - 2 + ph)} {f(top + length * 0.5)} {f(fx - 2 + sway * 0.8)} {f(bottom + 2)}",
                  line="#ffffff", w=1.0, extra=' opacity="0.45"')
    # кайма-узор вверху и знак в середине (тёмное — станет тёмным тоном цвета государства)
    s += path(f"M{lw} {top + 4} L{rw} {top + 4}", line=CLOTH["pattern"], w=2.4)
    zz = f"M{lw} {top + 9}"
    for i in range(10):
        zz += f" l3 {'-2.4' if i % 2 == 0 else '2.4'}"
    s += path(zz, line=CLOTH["pattern"], w=1.2)
    cy = top + 24 + bend
    s += f'  <circle cx="{f(x + sway * 0.4)}" cy="{f(cy)}" r="6" fill="none" stroke="{CLOTH["line"]}" stroke-width="1.8"/>\n'
    s += f'  <circle cx="{f(x + sway * 0.4)}" cy="{f(cy)}" r="2" fill="{CLOTH["line"]}"/>\n'
    for i in range(8):
        a = i * math.pi / 4
        s += path(f"M{f(x + sway * 0.4 + math.cos(a) * 8)} {f(cy + math.sin(a) * 8)} L{f(x + sway * 0.4 + math.cos(a) * 10.4)} {f(cy + math.sin(a) * 10.4)}",
                  line=CLOTH["line"], w=1.4)
    s += '  </g>\n'
    # кисти на концах языков
    for i, (a, c) in enumerate(tongues):
        tx = (a + c) / 2 + sway
        ty = bottom + 6 + (i % 2) * 2 + bend
        s += path(f"M{f(tx)} {f(ty)} l{f(sway * 0.3)} 5", line=CLOTH["line"], w=1.6)
        s += f'  <circle cx="{f(tx + sway * 0.3)}" cy="{f(ty + 5.6)}" r="1.6" fill="{CLOTH["mid"]}" stroke="{CLOTH["line"]}" stroke-width="0.8"/>\n'
    # перекладина поверх полотнища (ткань накинута)
    s += stick(x - 17, BANNER_BAR_Y, x + 17, BANNER_BAR_Y, 2.4, LOG["light"], LOG["line"], LOG["end"])
    for k in range(5):
        lx = lw + 2 + k * 6.5
        s += path(f"M{f(lx)} {BANNER_BAR_Y - 2} l0 4", line=CLOTH["line"], w=1.0, extra=' opacity="0.7"')
    return svg(BANNER_W, BANNER_H, f"Полотнище знамени, кадр {frame} (крути 0→1→2→1→0, ~0.4 с на кадр). Серое: цвет "
               f"государства — modulate. Ставь поверх banner_pole с той же привязкой ({BANNER_POLE_X}, {BANNER_GROUND}).", s)


TOTEM_W, TOTEM_H, TOTEM_GROUND = 66, 156, 150
TOTEM_X = 33


def totem():
    """Тотемный столб рода: снизу медвежья голова, выше — волчья, наверху птица с раскрытыми крыльями;
    роспись охрой, сажей и мелом. Ленты цвета государства — totem_ribbons поверх."""
    rnd = random.Random(601)
    x = TOTEM_X
    g = TOTEM_GROUND
    b = shadow(x + 8, g, 16, 3.6, 0.3)
    b += (f'  <defs><linearGradient id="tw" x1="0" y1="0" x2="1" y2="0">'
          f'<stop offset="0" stop-color="#b48a62"/><stop offset="0.55" stop-color="{LOG["mid"]}"/>'
          f'<stop offset="1" stop-color="{LOG["dark"]}"/></linearGradient></defs>\n')
    # ствол
    b += path(f"M{x - 7} {g} L{x - 6.4} 40 L{x + 6.4} 40 L{x + 7} {g} Z", "url(#tw)", LOG["line"], 1.5)
    # медведь (низ): широкая морда, уши, оскал
    by = g - 34
    bear = (f"M{x - 11} {by + 14} Q{x - 13} {by - 2} {x - 9} {by - 10} L{x - 11} {by - 15} L{x - 5} {by - 13} "
            f"Q{x} {by - 15} {x + 5} {by - 13} L{x + 11} {by - 15} L{x + 9} {by - 10} Q{x + 13} {by - 2} {x + 11} {by + 14} Z")
    b += path(bear, "#8a5a3b", LOG["line"], 1.4)
    b += f'  <ellipse cx="{x}" cy="{by + 6}" rx="5.4" ry="4" fill="#a87e56" stroke="{LOG["line"]}" stroke-width="1"/>\n'
    b += f'  <ellipse cx="{x}" cy="{by + 4}" rx="2" ry="1.3" fill="{SOOT}"/>\n'
    b += path(f"M{x - 4} {by + 9} L{x - 2} {by + 11} L{x} {by + 9} L{x + 2} {by + 11} L{x + 4} {by + 9}", line=CHALK, w=1.0)
    for sx in [-1, 1]:
        b += f'  <circle cx="{x + sx * 4.6}" cy="{by - 3}" r="1.8" fill="{CHALK}" stroke="{SOOT}" stroke-width="0.9"/>\n'
        b += f'  <circle cx="{x + sx * 4.6}" cy="{by - 3}" r="0.8" fill="{SOOT}"/>\n'
    b += path(f"M{x - 10} {by + 15} L{x + 10} {by + 15}", line=OCHRE, w=2.4)
    # волк (середина): вытянутая морда вниз, острые уши
    wy = g - 72
    wolf = (f"M{x - 9} {wy + 10} Q{x - 10} {wy - 4} {x - 7} {wy - 8} L{x - 8} {wy - 17} L{x - 2} {wy - 10} L{x + 2} {wy - 10} "
            f"L{x + 8} {wy - 17} L{x + 7} {wy - 8} Q{x + 10} {wy - 4} {x + 9} {wy + 10} Z")
    b += path(wolf, "#9a948a", "#4e4a44", 1.3)
    b += path(f"M{x - 4} {wy} L{x} {wy + 12} L{x + 4} {wy} Z", "#b8b2a6", "#4e4a44", 1.0)
    b += f'  <ellipse cx="{x}" cy="{wy + 10.6}" rx="1.6" ry="1.1" fill="{SOOT}"/>\n'
    for sx in [-1, 1]:
        b += path(f"M{x + sx * 6.4} {wy - 4} L{x + sx * 2.4} {wy - 2}", line=SOOT, w=1.6)
    b += path(f"M{x - 7} {wy - 7} L{x - 6} {wy - 13}", line=OCHRE, w=1.2)
    b += path(f"M{x + 7} {wy - 7} L{x + 6} {wy - 13}", line=OCHRE, w=1.2)
    b += path(f"M{x - 9} {wy + 12} L{x + 9} {wy + 12}", line=SOOT, w=2.0)
    # пояс-узор между ликами
    for i in range(4):
        b += f'  <circle cx="{x - 4.5 + i * 3}" cy="{g - 52}" r="1" fill="{CHALK}"/>\n'
    # птица на верхушке: раскрытые крылья, голова в профиль
    ty = 38
    for sx in [-1, 1]:
        wing = (f"M{x + sx * 3} {ty + 4} Q{x + sx * 14} {ty - 2} {x + sx * 28} {ty - 8} L{x + sx * 26} {ty - 3} "
                f"L{x + sx * 29} {ty - 1} L{x + sx * 24} {ty + 2} L{x + sx * 26} {ty + 5} Q{x + sx * 14} {ty + 8} {x + sx * 3} {ty + 9} Z")
        b += path(wing, "#8a6040" if sx < 0 else "#6b4a32", LOG["line"], 1.3)
        for k in range(3):
            b += path(f"M{x + sx * (10 + k * 5)} {ty + 1 - k} l{sx * 2} 4", line=OCHRE if k == 1 else SOOT, w=1.0)
    b += path(f"M{x - 5} {ty + 10} Q{x - 6} {ty - 4} {x} {ty - 8} Q{x + 6} {ty - 4} {x + 5} {ty + 10} Z", "#a07a56", LOG["line"], 1.3)
    b += path(f"M{x - 3} {ty - 9} Q{x} {ty - 16} {x + 4} {ty - 12} L{x + 9} {ty - 11} L{x + 4} {ty - 8} Q{x} {ty - 6} {x - 3} {ty - 9} Z",
              "#a07a56", LOG["line"], 1.2)
    b += f'  <circle cx="{x + 2}" cy="{ty - 12}" r="1" fill="{SOOT}"/>\n'
    b += path(f"M{x - 3} {ty + 2} L{x + 3} {ty + 2}", line=CHALK, w=1.0)
    # свет на стволе, трещины
    b += path(f"M{x - 4.6} {g - 4} L{x - 4.6} {g - 18}", line="#d8b48a", w=1.0, extra=' opacity="0.6"')
    b += path(f"M{x - 4.4} {g - 50} L{x - 4.4} {g - 60}", line="#d8b48a", w=1.0, extra=' opacity="0.6"')
    # камни у подножия, черепок с дарами
    b += stone(x - 9, g - 1, 5.6, 3.2, rnd)
    b += stone(x + 10, g, 5, 3, rnd)
    b += path(f"M{x + 1} {g + 1} Q{x} {g - 4} {x + 3} {g - 5} L{x + 8} {g - 5} Q{x + 10} {g - 4} {x + 8} {g + 1} Z", "#a86a44", "#5e3a22", 1.0)
    return svg(TOTEM_W, TOTEM_H, "Тотемный столб рода: медведь, волк и птица с раскрытыми крыльями, роспись охрой, сажей и мелом. "
               f"Ленты цвета государства — totem_ribbons поверх, той же привязкой. Экранный размер 22x52. Основание — ({x}, {g}).", b)


def totem_ribbons():
    """Ленты на тотеме (серые: цвет государства — modulate): повязаны под птицей, свисают и вьются."""
    x = TOTEM_X
    y = 50
    s = path(f"M{x - 7} {y} Q{x} {y + 2.4} {x + 7} {y}", line=CLOTH["line"], w=4.4)
    s += path(f"M{x - 7} {y} Q{x} {y + 2.4} {x + 7} {y}", line=CLOTH["mid"], w=2.8)
    for k, (dx, ln, curl) in enumerate([(-5, 26, -4), (-1, 34, 3), (4, 22, 5), (6, 30, -2)]):
        d = f"M{x + dx} {y + 1} Q{x + dx + curl} {y + ln * 0.5} {x + dx - curl * 0.5} {y + ln}"
        col = [CLOTH["light"], CLOTH["mid"], CLOTH["light"], CLOTH["dark"]][k]
        s += path(d, line=CLOTH["line"], w=3.6)
        s += path(d, line=col, w=2.2)
    return svg(TOTEM_W, TOTEM_H, "Ленты на тотемном столбе (серые: цвет государства — modulate). Ставь поверх totem с той же "
               f"привязкой ({TOTEM_X}, {TOTEM_GROUND}).", s)


# ---------------------------------------------------------------- импорт


UID_CHARS = "abcdefghijklmnopqrstuvwxy012345678"


def uid_for(name):
    """Постоянный uid Godot (буквы a–y и цифры 0–8) от имени файла: импорт не меняет его при каждой сборке."""
    v = int(hashlib.sha1(("state/" + name).encode()).hexdigest()[:15], 16) & ((1 << 63) - 1)
    out = ""
    while v > 0:
        out = UID_CHARS[v % 34] + out
        v //= 34
    return "uid://" + out


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"
uid="{uid}"
path="res://.godot/imported/{file}-{md5}.ctex"
metadata={{
"vram_texture": false
}}

[deps]

source_file="{res}"
dest_files=["res://.godot/imported/{file}-{md5}.ctex"]

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
svg/scale=1.0
editor/scale_with_editor_scale=false
editor/convert_colors_with_editor_theme=false
"""


def write_import(name):
    file = name + ".svg"
    target = os.path.join(OUT, file + ".import")
    if os.path.exists(target):
        return
    res = RES_DIR + file
    md5 = hashlib.md5(res.encode()).hexdigest()
    with open(target, "w", encoding="utf-8") as fh:
        fh.write(IMPORT.format(uid=uid_for(name), file=file, md5=md5, res=res))


def main():
    os.makedirs(OUT, exist_ok=True)
    files = {
        "palisade_h": palisade_h(),
        "palisade_v": palisade_v(),
        "palisade_gate": palisade_gate(),
        "chief_house": chief_house(),
        "chief_hut": chief_hut(),
        "shrine_ground": shrine_ground(),
        "idol": idol(),
        "menhir": menhir(),
        "banner_pole": banner_pole(),
        "banner_cloth_0": banner_cloth(0),
        "banner_cloth_1": banner_cloth(1),
        "banner_cloth_2": banner_cloth(2),
        "totem": totem(),
        "totem_ribbons": totem_ribbons(),
    }
    for name, text in files.items():
        with open(os.path.join(OUT, name + ".svg"), "w", encoding="utf-8") as fh:
            fh.write(text)
        write_import(name)
    print("Спрайтов государства: %d -> %s" % (len(files), os.path.normpath(OUT)))


if __name__ == "__main__":
    main()
