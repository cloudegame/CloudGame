#!/usr/bin/env python3
"""Генератор спрайтов первых эпох (assets/sprites/early/*.svg): родовая община.

Жилища (шалаш, хижина из жердей и шкур, полуземлянка), костёр-очаг с кадрами огня,
навес для сушки, люди в шкурах (собиратель, охотник, сидящий, спящий), следы
деятельности (корзины, шкура на распорке, кости, хворост) и первые земледельцы
(делянка, низкий плетень, мазанка). Запуск из корня проекта:
    python3 tools/gen_early.py
Стиль — docs/art-style.md и спрайты settlement/: вид спереди-сверху, свет сверху-слева,
обводка тёмным оттенком цвета (не чёрным), холодная полупрозрачная тень вправо-вниз.
Масштаб 3x: экранный размер = размер SVG / 3. Список, размеры и точки привязки —
assets/sprites/early/README.md (те же числа — ANCHORS в scripts/view/early_showcase.gd).

После генерации НОВЫХ файлов выполни `godot --headless --import` и закоммить
появившиеся *.svg.import вместе со строкой uid="uid://…" (см. tools/gen_animals.py).
"""
import math
import os
import random

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sprites", "early")

SHADOW = "#1d2840"
# Шкуры и кожа одежды: светлая, средняя, тёмная, обводка.
HIDE = {"light": "#b8946a", "mid": "#96724c", "dark": "#74553a", "line": "#4a3624"}
HIDE_GATHERER = {"light": "#c4a47a", "mid": "#a8865e", "dark": "#86684a", "line": "#5a4430"}
FUR = {"fill": "#d9c7a4", "line": "#8a7454"}  # светлый мех оторочки
FUR_GREY = {"fill": "#9a948a", "line": "#4e4a44"}  # волчий мех накидки охотника
SKIN = {"fill": "#e3b994", "shade": "#c99a74", "line": "#9a6a46"}
HAIR = {"fill": "#4e3423", "line": "#2e1e14", "hi": "#6e4c34"}
WOOD = {"light": "#a07a56", "mid": "#8a5a3b", "dark": "#6b4a32", "line": "#3f2a1b", "end": "#c9a07a"}
BARK = {"light": "#8a7a62", "mid": "#6e604c", "dark": "#544838", "line": "#342b20"}
LEAF = {"light": "#6e9446", "mid": "#4f7434", "dark": "#3d6334", "line": "#22391f"}
NEEDLE = {"light": "#4c7a44", "mid": "#3d6334", "dark": "#2f4f2a", "line": "#1a2c18"}
STONE = {"light": "#a39a8e", "mid": "#857d72", "dark": "#665f56", "line": "#3e3933"}
EARTH = {"light": "#9c8156", "mid": "#7e6544", "dark": "#5e4a32", "line": "#3c2f20"}
TURF = {"light": "#7fa34c", "mid": "#5b7f3a", "dark": "#4a6b2f", "line": "#2c4220"}
STRAW = {"light": "#e0c16a", "mid": "#c9a646", "dark": "#a3832f", "line": "#6e5620"}
CLAY = {"light": "#e2d3ae", "mid": "#cdb98e", "dark": "#a8936a", "line": "#6e5e42"}
OCHRE = "#b5452f"  # красная охра: узоры на шкурах, повязка
BERRY = ["#b5303a", "#8e2448", "#c8463a", "#3c3a6e"]
BONE = {"fill": "#ece2cc", "shade": "#cbbd9e", "line": "#8a7c62"}
SPEAR_LEN = 43.0  # длина древка копья (px SVG): наконечник не должен вылезать за край
STRIDE = 30.0  # размах шага: наклон бедра в градусах
FIRE = {"outer": "#e0582a", "mid": "#f39a34", "inner": "#ffd76a", "core": "#fff4c2"}


def f(v):
    return ("%.1f" % v).rstrip("0").rstrip(".")


def svg(w, h, comment, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n'
            f'  <!-- {comment} Сгенерировано tools/gen_early.py. -->\n' + body + '</svg>\n')


def shadow(cx, cy, rx, ry=4.0, op=0.3):
    return f'  <ellipse cx="{f(cx)}" cy="{f(cy)}" rx="{f(rx)}" ry="{f(ry)}" fill="{SHADOW}" opacity="{op}"/>\n'


def path(d, fill="none", line=None, w=1.5, extra=""):
    s = f'  <path d="{d}" fill="{fill}"'
    if line:
        s += f' stroke="{line}" stroke-width="{f(w)}" stroke-linejoin="round" stroke-linecap="round"'
    return s + extra + '/>\n'


def stick(x1, y1, x2, y2, w, fill, line, ends=None):
    """Палка/жердь: толстая линия с обводкой; ends — цвет светлого среза на концах."""
    d = f"M{f(x1)} {f(y1)} L{f(x2)} {f(y2)}"
    s = (f'  <path d="{d}" stroke="{line}" stroke-width="{f(w + 1.6)}" stroke-linecap="round"/>\n'
         f'  <path d="{d}" stroke="{fill}" stroke-width="{f(w)}" stroke-linecap="round"/>\n')
    if ends:
        s += f'  <circle cx="{f(x2)}" cy="{f(y2)}" r="{f(w * 0.32)}" fill="{ends}"/>\n'
    return s


def thick(d, w, fill, line):
    return (f'  <path d="{d}" stroke="{line}" stroke-width="{f(w + 1.8)}" fill="none" stroke-linecap="round" stroke-linejoin="round"/>\n'
            f'  <path d="{d}" stroke="{fill}" stroke-width="{f(w)}" fill="none" stroke-linecap="round" stroke-linejoin="round"/>\n')


def blob(cx, cy, rx, ry, rnd, n=10, jitter=0.18):
    """Неровный замкнутый контур (камень, куст, пятно) — гладкая кривая через точки."""
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        k = 1.0 + rnd.uniform(-jitter, jitter)
        pts.append((cx + math.cos(a) * rx * k, cy + math.sin(a) * ry * k))
    return smooth_closed(pts)


def smooth_closed(pts):
    """Замкнутая гладкая кривая через точки (квадратичные кривые через середины)."""
    n = len(pts)
    mids = [((pts[i][0] + pts[(i + 1) % n][0]) / 2, (pts[i][1] + pts[(i + 1) % n][1]) / 2) for i in range(n)]
    d = f"M{f(mids[-1][0])} {f(mids[-1][1])}"
    for i in range(n):
        d += f" Q{f(pts[i][0])} {f(pts[i][1])} {f(mids[i][0])} {f(mids[i][1])}"
    return d + " Z"


def stone(cx, cy, rx, ry, rnd, pal=STONE):
    s = path(blob(cx, cy, rx, ry, rnd, 8, 0.15), pal["mid"], pal["line"], 1.2)
    s += path(f"M{f(cx - rx * 0.6)} {f(cy - ry * 0.25)} Q{f(cx - rx * 0.1)} {f(cy - ry * 0.85)} {f(cx + rx * 0.45)} {f(cy - ry * 0.5)}",
              line=pal["light"], w=1.1)
    return s


def zzz(x, y):
    return (f'  <text x="{f(x)}" y="{f(y)}" font-family="sans-serif" font-weight="bold" font-size="10" fill="#f4f0ff" '
            f'stroke="#3a4064" stroke-width="0.8" paint-order="stroke">z</text>\n'
            f'  <text x="{f(x + 6)}" y="{f(y - 6)}" font-family="sans-serif" font-weight="bold" font-size="7" fill="#f4f0ff" '
            f'stroke="#3a4064" stroke-width="0.7" paint-order="stroke">z</text>\n')


# ---------------------------------------------------------------- люди


def rot(x, y, deg):
    a = math.radians(deg)
    return x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)


def limb(x, y, swing, bend, length, w, fill, line, foot=None):
    """Нога из двух отрезков от бедра (x, y): swing — наклон бедра (+ вперёд, то есть вправо),
    bend — дополнительный поворот голени. Возвращает svg и точку стопы."""
    ux, uy = rot(0, length * 0.5, -swing)
    kx, ky = x + ux, y + uy
    lx, ly = rot(0, length * 0.5, -(swing + bend))
    fx, fy = kx + lx, ky + ly
    d = f"M{f(x)} {f(y)} L{f(kx)} {f(ky)} L{f(fx)} {f(fy)}"
    s = thick(d, w, fill, line)
    # обмотка из кожи на голени
    wx, wy = kx + lx * 0.55, ky + ly * 0.55
    s += f'  <path d="M{f(kx + lx * 0.25)} {f(ky + ly * 0.25)} L{f(wx)} {f(wy)}" stroke="{HIDE["dark"]}" stroke-width="{f(w + 0.6)}" stroke-linecap="round"/>\n'
    if foot:
        # мокасин носком вперёд
        s += path(f"M{f(fx - 2.2)} {f(fy - 1.2)} Q{f(fx - 2.4)} {f(fy + 1.4)} {f(fx)} {f(fy + 1.4)} L{f(fx + 3.4)} {f(fy + 1.4)} "
                  f"Q{f(fx + 4.4)} {f(fy + 0.2)} {f(fx + 2.6)} {f(fy - 1)} Z", foot, HIDE["line"], 1.1)
    return s, (fx, fy)


def person(kind, phase=None):
    """Человек в шкурах, вид спереди-сверху, повёрнут вправо (влево — отражай по x).
    kind: gatherer (собирательница с корзиной) или hunter (охотник с копьём).
    phase: None — стоит; 0..1 — фаза шага (три кадра: 0, 1/3, 2/3)."""
    hide = HIDE_GATHERER if kind == "gatherer" else HIDE
    b = ""
    walking = phase is not None
    sw = math.sin(phase * 2 * math.pi) if walking else 0.0
    cw = math.cos(phase * 2 * math.pi) if walking else 0.0
    bob = -abs(cw) * 0.8 if walking else 0.0  # на шаге тело чуть приподнимается в момент переката
    b += shadow(26.5, 55.2, 12.5 + abs(sw) * 2.5, 3.5, 0.32)
    # Копьё охотника (позади руки): древко, каменный наконечник, обмотка.
    spear = ""
    if kind == "hunter":
        tilt = 8 if walking else 4
        bx, by = 38.5, 53.0 + bob
        tx, ty = bx + math.sin(math.radians(tilt)) * SPEAR_LEN, by - math.cos(math.radians(tilt)) * SPEAR_LEN
        spear += stick(bx, by, tx, ty, 1.8, WOOD["light"], WOOD["line"])
        ang = math.degrees(math.atan2(ty - by, tx - bx))
        spear += (f'  <g transform="translate({f(tx)} {f(ty)}) rotate({f(ang + 90)})">\n'
                  f'    <path d="M0 -7.5 Q2.6 -3 1.8 1 L-1.8 1 Q-2.6 -3 0 -7.5 Z" fill="#8e8a84" stroke="#3e3933" stroke-width="1"/>\n'
                  f'    <path d="M0 -6 L0.6 -1.5" stroke="#c4beb4" stroke-width="0.8" stroke-linecap="round"/>\n'
                  f'    <path d="M-1.6 2 L1.6 2.6 M-1.6 3.6 L1.6 4.2" stroke="#6b4a32" stroke-width="1"/>\n'
                  f'  </g>\n')
    # Ноги: дальняя темнее.
    far_leg, _ = limb(21, 41 + bob, -sw * 24, (max(0, -sw) * 20) if walking else 0, 13.5, 3.6,
                      SKIN["shade"], SKIN["line"], hide["dark"])
    near_leg, _ = limb(26.5, 41 + bob, sw * 24, (max(0, sw) * -0 + max(0, -sw) * 20) if walking else 0, 13.5, 3.8,
                       SKIN["fill"], SKIN["line"], hide["mid"])
    if walking:
        # нога, которая идёт вперёд, сгибается в колене (голень отстаёт)
        far_leg, _ = limb(21, 41 + bob, -sw * STRIDE, -26 * max(0.0, -cw), 13.5, 3.6,
                          SKIN["shade"], SKIN["line"], hide["dark"])
        near_leg, _ = limb(26.5, 41 + bob, sw * STRIDE, -26 * max(0.0, cw), 13.5, 3.8,
                           SKIN["fill"], SKIN["line"], hide["mid"])
    # Дальняя рука (за телом).
    arm_sw = -sw * 22
    far_arm = ""
    hx, hy = 16.5, 30 + bob
    ex, ey = rot(0, 12, -(-arm_sw))
    if kind == "gatherer":
        # дальней рукой придерживает корзину у бедра — рука согнута вперёд
        far_arm = thick(f"M{f(hx)} {f(hy)} Q{f(13)} {f(37 + bob)} {f(17)} {f(41 + bob)}", 4.2, hide["dark"], hide["line"])
    else:
        far_arm = thick(f"M{f(hx)} {f(hy)} L{f(hx + ex)} {f(hy + ey)}", 4.2, hide["dark"], hide["line"])
        far_arm += f'  <circle cx="{f(hx + ex)}" cy="{f(hy + ey + 1)}" r="2.2" fill="{SKIN["shade"]}" stroke="{SKIN["line"]}" stroke-width="1"/>\n'
    b += far_arm
    b += far_leg + near_leg
    # Длинная коса (за спиной) у собирательницы.
    if kind == "gatherer":
        b += thick(f"M17 18 Q13 26 15.5 33 Q16.5 35 15 37", 3.4, HAIR["fill"], HAIR["line"])
        b += f'  <circle cx="15" cy="37.5" r="1.3" fill="{OCHRE}"/>\n'
    # Рубаха-туника из шкуры: подол неровный, с бахромой.
    top = 26 + bob
    hem = 44 + bob
    tunic = (f"M15 {f(top + 4)} Q15.5 {f(top)} 20 {f(top - 0.5)} L28 {f(top - 0.5)} Q32.5 {f(top)} 33 {f(top + 4)} "
             f"L34.5 {f(hem - 1)} L32 {f(hem + 0.8)} L29.5 {f(hem - 0.6)} L27 {f(hem + 1)} L24.5 {f(hem - 0.4)} "
             f"L22 {f(hem + 1)} L19.5 {f(hem - 0.5)} L17 {f(hem + 0.8)} L14 {f(hem - 1)} Z")
    b += (f'  <defs><linearGradient id="tunic" x1="0" y1="0" x2="1" y2="1">'
          f'<stop offset="0" stop-color="{hide["light"]}"/><stop offset="1" stop-color="{hide["dark"]}"/></linearGradient></defs>\n')
    b += path(tunic, "url(#tunic)", hide["line"], 1.5)
    # швы жилами и шерстинки
    b += path(f"M18 {f(top + 3)} Q17.5 {f(top + 10)} 18.5 {f(hem - 2)}", line=hide["dark"], w=0.9, extra=' stroke-dasharray="1.4 1.6"')
    b += path(f"M30.5 {f(top + 3)} Q31 {f(top + 10)} 30.5 {f(hem - 2)}", line=hide["dark"], w=0.9, extra=' stroke-dasharray="1.4 1.6"')
    b += path(f"M20 {f(top + 2)} Q22 {f(top + 1)} 24 {f(top + 2)}", line=hide["light"], w=1.0)
    # пояс-верёвка
    b += path(f"M14.6 {f(top + 11)} Q24 {f(top + 13.5)} 33.8 {f(top + 11)}", line=hide["line"], w=2.4)
    b += path(f"M14.6 {f(top + 11)} Q24 {f(top + 13.5)} 33.8 {f(top + 11)}", line="#c2a77a", w=1.2)
    b += path(f"M22.5 {f(top + 12.6)} l-0.8 4 M24.2 {f(top + 12.8)} l0.6 3.8", line="#c2a77a", w=1.1)
    if kind == "gatherer":
        # узор охрой на подоле
        b += path(f"M17 {f(hem - 3.5)} L20 {f(hem - 5.5)} L23 {f(hem - 3.5)} L26 {f(hem - 5.5)} L29 {f(hem - 3.5)} L32 {f(hem - 5.5)}",
                  line=OCHRE, w=1.1)
        b += f'  <circle cx="26" cy="{f(top + 7)}" r="1.1" fill="{OCHRE}"/>\n'
        # мешочек на поясе
        b += path(f"M30 {f(top + 13)} Q33.5 {f(top + 14)} 32.5 {f(top + 18)} Q30 {f(top + 19.5)} 28.6 {f(top + 17)} Q28.6 {f(top + 14)} 30 {f(top + 13)} Z",
                  HIDE["mid"], HIDE["line"], 1.0)
    else:
        # нож из кремня на поясе
        b += path(f"M29.5 {f(top + 12.5)} L31.8 {f(top + 19)} L30.2 {f(top + 19.4)} Z", "#7c7872", "#3e3933", 0.9)
        b += path(f"M28.8 {f(top + 11)} L29.8 {f(top + 13.6)}", line=WOOD["dark"], w=2.0)
    # Накидка-воротник из меха.
    fur = FUR_GREY if kind == "hunter" else FUR
    collar = (f"M14.5 {f(top + 2.5)} Q15 {f(top - 2)} 20 {f(top - 2.5)} L28 {f(top - 2.5)} Q33 {f(top - 2)} 33.5 {f(top + 2.5)} "
              f"Q32 {f(top + 5.5)} 30 {f(top + 4)} Q28.5 {f(top + 6.5)} 26 {f(top + 4.8)} Q24 {f(top + 7)} 22 {f(top + 4.8)} "
              f"Q19.5 {f(top + 6.5)} 18 {f(top + 4)} Q16 {f(top + 5.5)} 14.5 {f(top + 2.5)} Z")
    b += path(collar, fur["fill"], fur["line"], 1.3)
    b += path(f"M17 {f(top - 0.5)} Q20 {f(top - 1.6)} 23 {f(top - 1.2)}", line="#f0e6d0" if kind != "hunter" else "#c4beb4", w=1.0)
    # Ближняя рука и что в ней.
    nx, ny = 32, 30 + bob
    if kind == "gatherer":
        # корзина на ближней руке, рука опущена
        ex2, ey2 = rot(0, 11, -(arm_sw * 0.5))
        hx2, hy2 = nx + ex2 + 0.5, ny + ey2
        b += thick(f"M{f(nx)} {f(ny)} L{f(hx2)} {f(hy2)}", 4.4, hide["mid"], hide["line"])
        b += basket(hx2 + 3, hy2 + 7, 0.8)
        b += f'  <circle cx="{f(hx2)}" cy="{f(hy2)}" r="2.3" fill="{SKIN["fill"]}" stroke="{SKIN["line"]}" stroke-width="1"/>\n'
    else:
        # рука держит копьё
        hx2, hy2 = 38.5 + math.sin(math.radians(8 if walking else 4)) * 14, 53 + bob - 14
        b += spear
        b += thick(f"M{f(nx)} {f(ny)} Q{f(nx + 4)} {f(ny + 4)} {f(hx2)} {f(hy2)}", 4.4, hide["mid"], hide["line"])
        b += f'  <circle cx="{f(hx2)}" cy="{f(hy2)}" r="2.4" fill="{SKIN["fill"]}" stroke="{SKIN["line"]}" stroke-width="1"/>\n'
    b += head(kind, 24.5, 17.5 + bob)
    return b


def head(kind, cx, cy, sleeping=False):
    """Голова в три четверти вправо: лохматые волосы, у охотника борода, у собирательницы повязка."""
    b = (f'  <defs><radialGradient id="skin_{kind}" cx="0.4" cy="0.35" r="0.7">'
         f'<stop offset="0" stop-color="#f0cca8"/><stop offset="1" stop-color="{SKIN["shade"]}"/></radialGradient></defs>\n')
    # волосы сзади
    b += path(f"M{f(cx - 9)} {f(cy + 1)} Q{f(cx - 10.5)} {f(cy - 9)} {f(cx)} {f(cy - 9.5)} Q{f(cx + 8)} {f(cy - 9.5)} {f(cx + 8.5)} {f(cy - 2)} "
              f"L{f(cx + 6)} {f(cy + 3)} L{f(cx - 5)} {f(cy + 8)} Q{f(cx - 9)} {f(cy + 6)} {f(cx - 9)} {f(cy + 1)} Z", HAIR["fill"], HAIR["line"], 1.3)
    b += f'  <circle cx="{f(cx + 0.5)}" cy="{f(cy + 0.5)}" r="7.8" fill="url(#skin_{kind})" stroke="{SKIN["line"]}" stroke-width="1.4"/>\n'
    # нос — вправо
    b += path(f"M{f(cx + 7.4)} {f(cy - 0.5)} Q{f(cx + 9.6)} {f(cy + 2)} {f(cx + 7.6)} {f(cy + 2.6)}", SKIN["fill"], SKIN["line"], 1.0)
    if sleeping:
        b += path(f"M{f(cx + 1.6)} {f(cy + 0.4)} Q{f(cx + 2.8)} {f(cy + 1.4)} {f(cx + 4)} {f(cy + 0.4)}", line=HAIR["line"], w=0.9)
        b += path(f"M{f(cx - 3.6)} {f(cy + 0.4)} Q{f(cx - 2.4)} {f(cy + 1.4)} {f(cx - 1.2)} {f(cy + 0.4)}", line=HAIR["line"], w=0.9)
    else:
        b += f'  <circle cx="{f(cx + 3.2)}" cy="{f(cy + 0.2)}" r="1.05" fill="#3a2618"/>\n'
        b += f'  <circle cx="{f(cx - 2.2)}" cy="{f(cy + 0.2)}" r="1.0" fill="#3a2618"/>\n'
    b += f'  <ellipse cx="{f(cx - 3.6)}" cy="{f(cy + 3.2)}" rx="1.5" ry="0.9" fill="#d98a72" opacity="0.5"/>\n'
    if kind == "hunter":
        # борода
        b += path(f"M{f(cx - 4.5)} {f(cy + 3)} Q{f(cx - 3)} {f(cy + 10.5)} {f(cx + 2)} {f(cy + 10)} Q{f(cx + 6.5)} {f(cy + 8.5)} {f(cx + 7)} {f(cy + 4)} "
                  f"Q{f(cx + 3)} {f(cy + 6)} {f(cx + 1)} {f(cy + 5)} Q{f(cx - 2)} {f(cy + 6)} {f(cx - 4.5)} {f(cy + 3)} Z", HAIR["fill"], HAIR["line"], 1.1)
        # полосы охрой на щеке
        b += path(f"M{f(cx + 4.4)} {f(cy + 2.4)} l1.6 -0.4 M{f(cx + 4.2)} {f(cy + 3.8)} l1.6 -0.4", line=OCHRE, w=0.9)
    # чёлка и пряди сверху
    b += path(f"M{f(cx - 7.6)} {f(cy - 1)} Q{f(cx - 7)} {f(cy - 8.6)} {f(cx + 0.5)} {f(cy - 8.4)} Q{f(cx + 7.6)} {f(cy - 8)} {f(cx + 8)} {f(cy - 1.6)} "
              f"L{f(cx + 5.6)} {f(cy - 4.2)} L{f(cx + 3.6)} {f(cy - 2.6)} L{f(cx + 1.6)} {f(cy - 4.8)} L{f(cx - 1)} {f(cy - 3)} "
              f"L{f(cx - 3.4)} {f(cy - 5)} L{f(cx - 5.4)} {f(cy - 2.4)} Z", HAIR["fill"], HAIR["line"], 1.2)
    b += path(f"M{f(cx - 4)} {f(cy - 7)} Q{f(cx - 1)} {f(cy - 8.4)} {f(cx + 2)} {f(cy - 7.6)}", line=HAIR["hi"], w=1.0)
    if kind == "gatherer":
        # повязка охрой
        b += path(f"M{f(cx - 7.8)} {f(cy - 3.4)} Q{f(cx)} {f(cy - 6.8)} {f(cx + 8)} {f(cy - 3.8)}", line="#7e2e1f", w=2.6)
        b += path(f"M{f(cx - 7.8)} {f(cy - 3.4)} Q{f(cx)} {f(cy - 6.8)} {f(cx + 8)} {f(cy - 3.8)}", line=OCHRE, w=1.6)
        b += f'  <circle cx="{f(cx - 8.2)}" cy="{f(cy - 2.4)}" r="1.3" fill="#e6dcc4" stroke="#8a7c62" stroke-width="0.7"/>\n'
    return b


def basket(cx, by, k=1.0, berries=True):
    """Плетёная корзина: дно в точке (cx, by), k — масштаб."""
    w, h = 13 * k, 10 * k
    b = ""
    if berries:
        rnd = random.Random(int(cx * 10 + by))
        for i in range(int(9 * k + 3)):
            x = cx + rnd.uniform(-w * 0.42, w * 0.42)
            y = by - h - rnd.uniform(-0.6, 2.4) * k
            r = rnd.uniform(1.2, 1.7) * k
            col = BERRY[rnd.randrange(len(BERRY))]
            b += f'  <circle cx="{f(x)}" cy="{f(y)}" r="{f(r)}" fill="{col}" stroke="#4a1420" stroke-width="{f(0.5 * k + 0.2)}"/>\n'
            b += f'  <circle cx="{f(x - r * 0.35)}" cy="{f(y - r * 0.35)}" r="{f(r * 0.3)}" fill="#ffd6d0" opacity="0.7"/>\n'
        b += path(f"M{f(cx - w * 0.3)} {f(by - h - 1.5 * k)} q{f(2 * k)} {f(-2.5 * k)} {f(4 * k)} {f(-0.8 * k)}", LEAF["light"], LEAF["line"], 0.6)
    body = (f"M{f(cx - w * 0.5)} {f(by - h)} L{f(cx + w * 0.5)} {f(by - h)} L{f(cx + w * 0.38)} {f(by - 1 * k)} "
            f"Q{f(cx)} {f(by + 1.2 * k)} {f(cx - w * 0.38)} {f(by - 1 * k)} Z")
    b += path(body, "#b8904e", "#5e4626", 1.1 * k + 0.2)
    # плетение: волнистые ряды и стойки
    for i in range(1, 4):
        y = by - h + i * h / 4
        b += path(f"M{f(cx - w * 0.47 + i * 0.4 * k)} {f(y)} Q{f(cx)} {f(y + 1.4 * k)} {f(cx + w * 0.47 - i * 0.4 * k)} {f(y)}",
                  line="#8a6a36", w=0.8 * k + 0.2)
    for i in range(-2, 3):
        b += path(f"M{f(cx + i * w * 0.17)} {f(by - h + 0.5)} L{f(cx + i * w * 0.14)} {f(by - 0.6 * k)}", line="#d8b674", w=0.6 * k + 0.1)
    b += path(f"M{f(cx - w * 0.52)} {f(by - h)} Q{f(cx)} {f(by - h + 1.6 * k)} {f(cx + w * 0.52)} {f(by - h)}", line="#5e4626", w=1.6 * k + 0.3)
    b += path(f"M{f(cx - w * 0.52)} {f(by - h)} Q{f(cx)} {f(by - h + 1.6 * k)} {f(cx + w * 0.52)} {f(by - h)}", line="#d8b674", w=0.8 * k)
    return b


def sitter():
    """Сидит на бревне у костра лицом вправо (к огню), руки протянуты к теплу."""
    hide = HIDE
    b = shadow(26, 55, 16, 3.6, 0.32)
    b += (f'  <defs><linearGradient id="tunic" x1="0" y1="0" x2="1" y2="1">'
          f'<stop offset="0" stop-color="{hide["light"]}"/><stop offset="1" stop-color="{hide["dark"]}"/></linearGradient></defs>\n')
    # бревно-сиденье (торцом к зрителю слева)
    b += path("M5 47 Q5 43 9 43 L28 43 Q31 43 31 47 Q31 51.5 28 51.5 L9 51.5 Q5 51.5 5 47 Z", WOOD["mid"], WOOD["line"], 1.4)
    b += f'  <ellipse cx="8.4" cy="47.2" rx="3" ry="4" fill="{WOOD["end"]}" stroke="{WOOD["line"]}" stroke-width="1"/>\n'
    b += f'  <ellipse cx="8.4" cy="47.2" rx="1.3" ry="1.8" fill="none" stroke="{WOOD["mid"]}" stroke-width="0.7"/>\n'
    b += path("M12 44.6 L28 44.6", line=WOOD["light"], w=1.0)
    # голени: дальняя и ближняя, от колен вниз к земле
    b += thick("M32 42 L32.6 52.4", 3.4, SKIN["shade"], SKIN["line"])
    b += f'  <path d="M32.2 45 L32.5 49" stroke="{hide["dark"]}" stroke-width="4" stroke-linecap="round"/>\n'
    b += path("M30.6 54.4 Q30.2 52.4 32.4 52 L35.6 52 Q37.4 52.6 36.6 54.4 Z", hide["dark"], hide["line"], 1.0)
    # туника: спина, сиденье и колени (подол лежит на бёдрах)
    tunic = ("M14 30 Q14.5 25.5 19 25.5 L25 25.5 Q29 26 29.5 30 L30 36 Q33 36.5 36.5 37.5 Q38.5 39.5 37 42.5 "
             "L35 44 L33 42.6 L30.5 44.4 L28 42.8 L25 44.6 L22 43 L19 44.6 L16.5 43 L13.5 44 Z")
    b += path(tunic, "url(#tunic)", hide["line"], 1.5)
    b += path("M18 37.5 Q26 38.6 35 38.4", line=hide["light"], w=1.0, extra=' opacity="0.8"')
    b += path("M14 35 Q21 36.8 29.6 35", line=hide["line"], w=2.2)
    b += path("M14 35 Q21 36.8 29.6 35", line="#c2a77a", w=1.1)
    b += thick("M35.4 42.6 L36 52", 3.6, SKIN["fill"], SKIN["line"])
    b += f'  <path d="M35.6 45.2 L35.9 49" stroke="{hide["dark"]}" stroke-width="4.2" stroke-linecap="round"/>\n'
    b += path("M34 54.2 Q33.4 52.2 35.6 51.8 L38.8 51.8 Q40.6 52.4 39.8 54.2 Z", hide["mid"], hide["line"], 1.0)
    # мех на плечах
    b += path("M13.5 28.5 Q14 23.5 19 23.5 L25 23.5 Q30 24 30 28.5 Q28.5 31 26.5 29.6 Q24 31.8 21.5 30 Q19 31.8 17 29.6 Q15 31 13.5 28.5 Z",
              FUR["fill"], FUR["line"], 1.3)
    # руки протянуты к огню, ладони раскрыты
    b += thick("M17 29 Q23 35 33 32.6", 4.0, hide["dark"], hide["line"])
    b += f'  <ellipse cx="35" cy="31.8" rx="2.6" ry="2" fill="{SKIN["shade"]}" stroke="{SKIN["line"]}" stroke-width="1"/>\n'
    b += thick("M27 29 Q30 34.5 37 34.2", 4.2, hide["mid"], hide["line"])
    b += f'  <ellipse cx="39.4" cy="33.6" rx="2.7" ry="2.1" fill="{SKIN["fill"]}" stroke="{SKIN["line"]}" stroke-width="1"/>\n'
    # тёплый отсвет огня справа
    b += f'  <ellipse cx="38" cy="38" rx="5" ry="10" fill="#ffb060" opacity="0.16"/>\n'
    b += head("sitter", 22, 16.5)
    return b


def sleeper():
    """Спит у костра на подстилке из шкуры, укрыт меховым одеялом; приглушённые цвета, «z»."""
    b = shadow(35, 33, 29, 4.2, 0.3)
    # подстилка-шкура с неровным краем и лапами
    mat = ("M6 24 Q4 19 8 17 L12 14.5 L16 16 Q36 13 56 15.5 L61 13.5 L63.5 18 Q66 24 63 28.5 L64 32 L58.5 31.5 "
           "Q36 34 12 32 L7 33.5 L7.5 29 Q4.5 27 6 24 Z")
    b += path(mat, "#8a7458", "#4e4032", 1.4)
    b += path("M10 18.5 Q36 15.5 60 18", line="#a48c6c", w=1.1)
    b += path("M12 29.5 Q36 31 58 28.5", line="#6e5c46", w=1.0, extra=' stroke-dasharray="2 2"')
    # голова на свёрнутой шкуре
    b += path("M7.5 20 Q7 15 13 15 L19 15.5 Q22 17 21 21 Q19 24 13 24 Q8 24 7.5 20 Z", "#7a6650", "#4e4032", 1.2)
    b += head("sleeper", 15, 17.5, sleeping=True)
    # одеяло из меха (приглушённое)
    blanket = ("M21 16.5 Q24 12.5 30 13 L52 13.5 Q58 14 59 19 L59.5 25 Q59 29.5 53 30 L28 30.5 Q22 30 21 25 Z")
    b += (f'  <defs><linearGradient id="blanket" x1="0" y1="0" x2="0" y2="1">'
          f'<stop offset="0" stop-color="#a47c54"/><stop offset="1" stop-color="#7a5a3e"/></linearGradient></defs>\n')
    b += path(blanket, "url(#blanket)", "#4e4032", 1.4)
    # пятна меха и бахрома
    rnd = random.Random(5)
    for i in range(7):
        x, y = rnd.uniform(26, 55), rnd.uniform(16, 27)
        b += f'  <ellipse cx="{f(x)}" cy="{f(y)}" rx="{f(rnd.uniform(1.6, 2.8))}" ry="{f(rnd.uniform(0.9, 1.4))}" fill="#5a4634" opacity="0.5"/>\n'
    b += path("M23 16 Q38 12.5 56 14.6", line="#d8c4a0", w=1.6)
    b += path("M23 29.6 l-0.8 2.2 M27 30.2 l-0.4 2.4 M31 30.4 l0 2.4 M35 30.4 l0.3 2.4 M39 30.3 l0.4 2.4 M43 30.2 l0.5 2.3 M47 30 l0.6 2.2 M51 29.8 l0.7 2.2",
              line="#5e4e3c", w=1.0)
    # изгиб тела под одеялом
    b += path("M30 17 Q38 15 44 18 Q50 21 56 19", line="#8a7658", w=1.2)
    b += zzz(17, 9)
    return b


# ---------------------------------------------------------------- жилища и огонь


def shelter_branch():
    """Шалаш: жерди, сходящиеся к верху, укрыты лапником и ветками; тёмный вход внизу."""
    rnd = random.Random(11)
    w, h = 90, 84
    b = shadow(50, 77, 40, 6, 0.3)
    apex = (45, 11)
    # задние жерди (торчат над верхом)
    for bx in [12, 22, 34, 56, 68, 78]:
        b += stick(bx, 76, apex[0] + (bx - 45) * -0.08, apex[1] - 6 - rnd.uniform(0, 3), 2.4, WOOD["dark"], WOOD["line"])
    # силуэт покрова
    cover = "M6 76 Q14 54 30 32 Q40 18 45 14 Q51 18 61 32 Q76 54 84 76 Q45 80 6 76 Z"
    b += (f'  <defs><linearGradient id="bough" x1="0" y1="0" x2="1" y2="1">'
          f'<stop offset="0" stop-color="{NEEDLE["light"]}"/><stop offset="0.55" stop-color="{NEEDLE["mid"]}"/>'
          f'<stop offset="1" stop-color="{NEEDLE["dark"]}"/></linearGradient></defs>\n')
    b += path(cover, "url(#bough)", NEEDLE["line"], 1.8)
    # лапник: «ёлочки» — ветви сверху вниз, ряды внахлёст
    for row in range(7):
        y = 22 + row * 8.2
        half = (y - 14) * 0.62
        n = 2 + row
        for i in range(n):
            t = (i + 0.5) / n
            x = 45 - half + t * half * 2 + rnd.uniform(-2, 2)
            ln = 9 + rnd.uniform(-1.5, 2)
            ang = (x - 45) * 0.9 + rnd.uniform(-8, 8)
            dx, dy = rot(0, ln, -ang * 0.5)
            col = [NEEDLE["light"], LEAF["mid"], NEEDLE["mid"]][rnd.randrange(3)]
            if x < 45:
                col = [NEEDLE["light"], LEAF["light"], LEAF["mid"]][rnd.randrange(3)]
            sx, sy = x, y
            ex, ey = x + dx, y + dy
            b += path(f"M{f(sx)} {f(sy)} L{f(ex)} {f(ey)}", line=NEEDLE["line"], w=1.0)
            for k in range(4):
                px = sx + (ex - sx) * (k + 1) / 5
                py = sy + (ey - sy) * (k + 1) / 5
                b += path(f"M{f(px)} {f(py)} l-3 1.6 M{f(px)} {f(py)} l3 1.6", line=col, w=1.3)
    # жерди поверх лапника
    for bx, top in [(10, 2), (26, -1), (64, 1), (81, 3)]:
        b += stick(bx, 76, apex[0] + (bx - 45) * 0.05, apex[1] + top, 2.6, WOOD["mid"], WOOD["line"])
    # прижимная жердь поперёк
    b += stick(17, 58, 73, 58, 2.2, WOOD["light"], WOOD["line"], WOOD["end"])
    # вход: треугольная тьма, шкура-полог откинута
    b += path("M33 77 Q38 56 45 46 Q52 56 57 77 Z", "#2a1d14", "#1a120c", 1.4)
    b += path("M36 75 Q41 60 45 52", line="#3c2a1e", w=1.4)
    b += path("M45 46 Q51 50 55 60 Q58 70 57.5 77 L53 77 Q53 66 50 58 Q48 52 45 46 Z", HIDE["mid"], HIDE["line"], 1.2)
    b += path("M48 52 Q52 60 54 74", line=HIDE["light"], w=1.0)
    # свет на левом скате
    b += path("M14 70 Q24 48 41 22", line="#8fb868", w=1.4, extra=' opacity="0.55"')
    return svg(w, h, "Шалаш из жердей и лапника: вход тёмный, сбоку откинута шкура. Экранный размер 30x28. Основание — (45, 77).", b)


def hut_hide():
    """Хижина-чум из жердей, покрытых сшитыми шкурами; вход с откинутым пологом, жерди торчат дымником."""
    rnd = random.Random(21)
    w, h = 108, 108
    b = shadow(60, 99, 46, 7, 0.3)
    top = (54, 16)
    # жерди над дымником
    for dx, ang in [(-10, -18), (-5, -8), (0, 2), (5, 10), (10, 20)]:
        x2, y2 = top[0] + math.sin(math.radians(ang)) * 16, top[1] - math.cos(math.radians(ang)) * 14
        b += stick(top[0] + dx * 0.4, top[1] + 6, x2, y2, 2.2, WOOD["mid"], WOOD["line"])
    # покрышка из шкур: конус с неровным низом
    cover = "M8 96 Q16 70 32 44 Q44 26 50 20 L58 20 Q64 26 76 44 Q92 70 100 96 Q78 101 54 100 Q30 101 8 96 Z"
    b += (f'  <defs><linearGradient id="hides" x1="0" y1="0" x2="1" y2="0.3">'
          f'<stop offset="0" stop-color="{HIDE["light"]}"/><stop offset="0.6" stop-color="{HIDE["mid"]}"/>'
          f'<stop offset="1" stop-color="{HIDE["dark"]}"/></linearGradient>'
          f'<clipPath id="cone"><path d="{cover}"/></clipPath></defs>\n')
    b += path(cover, "url(#hides)", HIDE["line"], 2.0)
    # лоскуты шкур разных оттенков (внутри конуса)
    b += '  <g clip-path="url(#cone)">\n'
    patches = [(30, 76, 14, 10, "#a8845a"), (76, 80, 15, 11, "#866444"), (44, 52, 10, 9, "#c09a6e"),
               (68, 54, 10, 9, "#8c6a48"), (20, 92, 10, 6, "#9a7650"), (90, 92, 10, 7, "#6e5036")]
    for cx, cy, rx, ry, col in patches:
        d = blob(cx, cy, rx, ry, rnd, 7, 0.22)
        b += path(d, col, HIDE["line"], 1.0, ' opacity="0.9"')
        b += path(d, "none", HIDE["light"], 0.8, ' stroke-dasharray="1.6 2" opacity="0.7"')
    # швы-полосы по кругу
    for y in [38, 60, 82]:
        b += path(f"M0 {y + 4} Q54 {y - 4} 108 {y + 4}", line=HIDE["line"], w=1.2, extra=' opacity="0.6"')
        b += path(f"M0 {y + 5.4} Q54 {y - 2.6} 108 {y + 5.4}", line="#d8bc8e", w=0.9, extra=' stroke-dasharray="1.4 2.2" opacity="0.7"')
    # тень справа (свет сверху-слева)
    b += path("M60 18 Q76 44 104 98 L108 98 L108 0 L60 0 Z", "#3a2818", extra=' opacity="0.18"')
    b += '  </g>\n'
    # знак охрой: солнце-круг с лучами
    b += f'  <circle cx="38" cy="64" r="5" fill="none" stroke="{OCHRE}" stroke-width="1.8"/>\n'
    b += f'  <circle cx="38" cy="64" r="1.6" fill="{OCHRE}"/>\n'
    for i in range(8):
        a = i * math.pi / 4
        b += path(f"M{f(38 + math.cos(a) * 7)} {f(64 + math.sin(a) * 7)} L{f(38 + math.cos(a) * 9.5)} {f(64 + math.sin(a) * 9.5)}",
                  line=OCHRE, w=1.4)
    b += path("M66 70 l4 -4 l4 4 l4 -4 l4 4", line=OCHRE, w=1.5, extra=' opacity="0.85"')
    # вход: тёмный проём, полог откинут вправо и подвязан
    b += path("M46 98 Q47 80 55 68 Q63 80 64 98 Z", "#24180f", "#160e08", 1.4)
    b += path("M55 68 Q64 72 69 82 Q72 90 71 98 L65 98 Q64 86 60 78 Q58 72 55 68 Z", HIDE["light"], HIDE["line"], 1.4)
    b += path("M58 72 Q64 80 67 94", line="#d8bc8e", w=1.0)
    b += path("M63.5 79 Q67 77 69.5 80", line="#c2a77a", w=1.4)
    # колышки внизу
    for x in [12, 26, 82, 96]:
        b += stick(x, 99, x + (1 if x > 54 else -1), 94, 1.8, WOOD["dark"], WOOD["line"])
    # свет на левом скате
    b += path("M16 90 Q28 62 48 28", line="#e0c49a", w=1.6, extra=' opacity="0.55"')
    # дымок
    b += path("M54 4 Q50 0 54 -4", line="#d8d4cc", w=2.0, extra=' opacity="0.0"')
    return svg(w, h, "Хижина-чум из жердей и сшитых шкур, знак солнца охрой, вход с откинутым пологом. Экранный размер 36x36. Основание — (54, 99). Дымник — (54, 12).", b)


def pit_house():
    """Полуземлянка: яма с низкой двускатной кровлей из жердей, засыпанной землёй и дёрном; вход со ступенями."""
    rnd = random.Random(31)
    w, h = 132, 96
    b = shadow(70, 87, 60, 7, 0.3)
    # насыпь земли вокруг ямы
    b += path("M4 86 Q4 70 18 66 L114 66 Q128 70 128 86 Q66 92 4 86 Z", EARTH["mid"], EARTH["line"], 1.6)
    b += path("M10 76 Q60 70 122 76", line=EARTH["light"], w=1.2)
    # кровля: два ската, задний виден как трапеция, передний фронтон — треугольник с жердями
    roof = "M10 72 Q12 60 26 40 L54 18 L78 18 L106 40 Q120 60 122 72 Q66 78 10 72 Z"
    b += (f'  <defs><linearGradient id="turf" x1="0" y1="0" x2="1" y2="1">'
          f'<stop offset="0" stop-color="{TURF["light"]}"/><stop offset="1" stop-color="{TURF["dark"]}"/></linearGradient>'
          f'<clipPath id="roof"><path d="{roof}"/></clipPath></defs>\n')
    b += path(roof, "url(#turf)", TURF["line"], 1.8)
    b += '  <g clip-path="url(#roof)">\n'
    # проплешины земли и пучки травы на дёрне
    for cx, cy, rx, ry in [(36, 58, 9, 4), (92, 52, 8, 3.5), (66, 30, 7, 3), (100, 66, 7, 3)]:
        b += path(blob(cx, cy, rx, ry, rnd, 7, 0.25), EARTH["mid"], EARTH["dark"], 0.8, ' opacity="0.85"')
    for i in range(26):
        x, y = rnd.uniform(16, 116), rnd.uniform(24, 70)
        col = [TURF["light"], "#8fb558", TURF["dark"]][rnd.randrange(3)]
        b += path(f"M{f(x - 2)} {f(y)} l1 -3.5 M{f(x)} {f(y)} l0.2 -4.2 M{f(x + 2)} {f(y)} l-0.6 -3.4", line=col, w=1.1)
    b += path("M70 10 L118 74 L132 74 L132 0 Z", "#1e2a14", extra=' opacity="0.2"')
    b += '  </g>\n'
    # конёк — бревно
    b += stick(52, 19, 80, 19, 3.6, WOOD["mid"], WOOD["line"], WOOD["end"])
    # фронтон из колотых жердей (передний торец кровли)
    gable = "M42 74 L66 30 L90 74 Z"
    b += path(gable, WOOD["dark"], WOOD["line"], 1.6)
    for i, x in enumerate(range(46, 88, 5)):
        ytop = 30 + abs(x + 2.5 - 66) * (44 / 24)
        b += path(f"M{f(x + 2.5)} {f(max(ytop, 32))} L{f(x + 2.5)} 73", line=[WOOD["mid"], WOOD["light"]][i % 2], w=3.6)
        b += path(f"M{f(x + 0.4)} {f(max(ytop, 32) + 1)} L{f(x + 0.4)} 73", line=WOOD["line"], w=0.6, extra=' opacity="0.7"')
    # скаты-слеги по краям фронтона
    b += stick(40, 76, 67, 27, 3.4, WOOD["light"], WOOD["line"], WOOD["end"])
    b += stick(92, 76, 65, 27, 3.4, WOOD["mid"], WOOD["line"], WOOD["end"])
    # вход: низкий лаз со ступенями вниз, шкура-занавес
    b += path("M57 74 Q57 56 66 54 Q75 56 75 74 Z", "#1c130c", "#120c07", 1.3)
    b += path("M58 74 Q58 58 66 55.6 Q64 62 63 74 Z", HIDE["mid"], HIDE["line"], 1.1)
    b += path("M60 70 Q60.5 62 64 57", line=HIDE["light"], w=0.9)
    for i, y in enumerate([76.5, 80.5, 84.5]):
        b += stick(55 - i * 2, y, 77 + i * 2, y, 2.6, [WOOD["mid"], WOOD["light"], WOOD["mid"]][i], WOOD["line"])
    # дымоход-дыра у конька с лёгким дымком
    b += path("M80 26 Q84 22 88 26 Q84 29 80 26 Z", "#2a1f15", "#14100a", 1.0)
    # камни у входа
    b += stone(44, 84, 4.5, 3, rnd)
    b += stone(90, 85, 5, 3.2, rnd)
    return svg(w, h, "Полуземлянка: кровля из жердей под дёрном, фронтон из колотых жердей, лаз со ступенями. Экранный размер 44x32. Основание — (66, 86). Дымоход — (84, 24).", b)


def hearth_base(rnd, lit=True):
    b = shadow(26, 45, 18, 4.5, 0.28)
    # пепел
    b += f'  <ellipse cx="24" cy="40" rx="15" ry="6.4" fill="{"#4a4038" if lit else "#6a625a"}"/>\n'
    b += f'  <ellipse cx="24" cy="40" rx="10" ry="4" fill="{"#2e2520" if lit else "#8a8278"}" opacity="0.8"/>\n'
    # задние камни кольца
    for i in range(5):
        a = math.pi + i * math.pi / 4
        b += stone(24 + math.cos(a) * 15.5, 40 + math.sin(a) * 6.8, 4.2, 3, rnd)
    # поленья крест-накрест (обугленные концы)
    ch = "#2a1d14"
    b += stick(13, 42, 33, 35, 3.4, WOOD["mid"], WOOD["line"])
    b += stick(34, 42, 15, 35, 3.4, WOOD["dark"], WOOD["line"])
    b += f'  <path d="M28 36.6 L33 35" stroke="{ch}" stroke-width="3" stroke-linecap="round"/>\n'
    b += f'  <path d="M19.5 36.4 L15 35" stroke="{ch}" stroke-width="3" stroke-linecap="round"/>\n'
    if lit:
        # раскалённые угли
        for x, y in [(20, 40), (24, 41.5), (28, 40), (22.5, 38.6), (26, 38.8)]:
            b += f'  <ellipse cx="{x}" cy="{y}" rx="2.2" ry="1.3" fill="#e2582a"/>\n'
            b += f'  <ellipse cx="{x - 0.3}" cy="{y - 0.3}" rx="1" ry="0.6" fill="#ffc45a"/>\n'
    else:
        for x, y in [(21, 40.5), (26, 41), (24, 38.6)]:
            b += f'  <ellipse cx="{x}" cy="{y}" rx="2" ry="1.1" fill="#2a2420"/>\n'
    return b


def hearth_front(rnd):
    b = ""
    for i in range(5):
        a = i * math.pi / 4
        b += stone(24 + math.cos(a) * 15.5, 40.5 + math.sin(a) * 6.8, 4.4, 3.1, rnd)
    return b


def flame(cx, by, hgt, wid, lean, wobble):
    """Язык пламени: основание шириной wid в (cx, by), высота hgt, кончик сдвинут на lean."""
    tx, ty = cx + lean, by - hgt
    return (f"M{f(cx - wid)} {f(by)} Q{f(cx - wid * 1.1 + wobble)} {f(by - hgt * 0.45)} {f(tx - wid * 0.15)} {f(ty + hgt * 0.2)} "
            f"Q{f(tx)} {f(ty + hgt * 0.05)} {f(tx)} {f(ty)} Q{f(tx + wid * 0.5)} {f(by - hgt * 0.4)} {f(cx + wid)} {f(by)} Z")


def hearth(frame):
    """Костёр-очаг: кольцо камней, поленья, огонь. frame 0..2 — кадры пламени (крути 0→1→2→0)."""
    rnd = random.Random(41)
    b = hearth_base(rnd)
    # три слоя пламени, в каждом кадре своя высота и наклон
    leans = [(-2.5, 3, -1.5), (2, -2.5, 1.5), (0.5, 1.5, -2.5)][frame]
    hts = [(26, 20, 13), (22, 24, 12), (28, 18, 14)][frame]
    wob = [1.5, -1.5, 0.8][frame]
    b += path(flame(24, 40, hts[0], 9, leans[0], wob), FIRE["outer"], "#9a3418", 1.1, ' opacity="0.95"')
    b += path(flame(20.5, 40, hts[1] * 0.75, 5, leans[1] - 1, -wob), FIRE["outer"], extra=' opacity="0.9"')
    b += path(flame(27.5, 40, hts[1] * 0.8, 5, leans[1] + 1, wob), FIRE["outer"], extra=' opacity="0.9"')
    b += path(flame(24, 40, hts[0] * 0.72, 6.5, leans[1], wob * 0.6), FIRE["mid"])
    b += path(flame(24, 40, hts[2], 4, leans[2], -wob * 0.5), FIRE["inner"])
    b += path(flame(24, 40, hts[2] * 0.5, 2.2, leans[2] * 0.5, 0), FIRE["core"])
    # искры
    sparks = [[(16, 12), (31, 8), (27, 4)], [(30, 14), (19, 6), (25, 10)], [(22, 9), (33, 13), (14, 5)]][frame]
    for x, y in sparks:
        b += f'  <circle cx="{x}" cy="{y}" r="0.9" fill="{FIRE["inner"]}"/>\n'
    b += hearth_front(random.Random(42))
    return svg(48, 54, f"Костёр-очаг, кадр огня {frame} (крути 0→1→2→0 по ~0.12 с). Экранный размер 16x18. "
               "Основание — (24, 46). Свет ночью — (24, 30).", b)


def hearth_cold():
    rnd = random.Random(41)
    b = hearth_base(rnd, lit=False)
    # тонкая струйка дыма от углей
    b += path("M24 37 Q21 31 25 26 Q28 21 24 15", line="#c8c4bc", w=2.0, extra=' opacity="0.45"')
    b += hearth_front(random.Random(42))
    return svg(48, 54, "Кострище без огня: остывшие угли и пепел в кольце камней. Экранный размер 16x18. Основание — (24, 46).", b)


def drying_rack():
    """Навес для сушки: рогатины, перекладины, кровля из коры; под ней полоски мяса и шкура."""
    w, h = 108, 84
    b = shadow(58, 78, 50, 5, 0.28)
    # задние стойки
    for x in [14, 94]:
        b += stick(x, 76, x, 24, 3.2, WOOD["dark"], WOOD["line"])
    # кровля из пластин коры (односкатная)
    roof = "M4 20 Q54 8 104 20 L102 30 Q54 20 6 30 Z"
    b += path(roof, BARK["mid"], BARK["line"], 1.6)
    for x in range(10, 100, 9):
        b += path(f"M{x} {f(14 + abs(x - 54) * 0.11)} L{x + 1} {f(28 - abs(x - 54) * 0.09)}", line=BARK["dark"], w=1.0)
    b += path("M10 19 Q54 9 98 19", line=BARK["light"], w=1.2)
    # перекладина для сушки
    b += stick(10, 36, 98, 36, 2.6, WOOD["light"], WOOD["line"], WOOD["end"])
    # полоски мяса
    rnd = random.Random(51)
    for x in [20, 27, 34, 41]:
        ln = rnd.uniform(14, 19)
        b += path(f"M{x - 2} 36 Q{x - 2.6} {f(36 + ln * 0.5)} {x - 0.8} {f(36 + ln)} L{x + 1.6} {f(36 + ln - 1)} Q{x + 2} {f(36 + ln * 0.5)} {x + 2} 36 Z",
                  "#8e3a2c", "#4a1c14", 1.0)
        b += path(f"M{x - 0.6} 38 L{x - 0.2} {f(34 + ln)}", line="#c8786a", w=0.7)
    # шкура, переброшенная через перекладину
    hide = ("M52 34 Q60 31 72 33 Q82 34 88 36 L90 52 L86 56 L88 62 L80 60 L72 64 L66 58 L58 62 L54 54 L50 50 Z")
    b += path(hide, HIDE["light"], HIDE["line"], 1.4)
    b += path("M54 38 Q70 35 86 39", line="#d8bc8e", w=1.0)
    b += path("M58 44 Q70 48 82 44 M60 52 Q70 55 80 51", line=HIDE["mid"], w=1.2)
    # вязанка трав/рыба на шнуре
    b += path("M46 36 L46 46", line="#5e4a32", w=0.9)
    b += path("M43.5 46 Q46 44 48.5 46 L47.5 56 Q46 58 44.5 56 Z", "#8a9a5a", "#3c4a24", 1.0)
    # передние стойки-рогатины
    for x in [8, 100]:
        b += stick(x, 78, x, 22, 3.6, WOOD["mid"], WOOD["line"])
        b += stick(x, 26, x - 3, 18, 2.0, WOOD["mid"], WOOD["line"])
        b += stick(x, 26, x + 3, 18, 2.0, WOOD["mid"], WOOD["line"])
    # жилы-обвязка
    for x in [8, 100]:
        b += path(f"M{x - 2.5} 34.5 l5 2 M{x - 2.5} 37 l5 -2", line="#d8c6a2", w=1.0)
    return svg(w, h, "Навес для сушки мяса и шкур: рогатины, кровля из коры, полоски мяса, шкура, пучок трав. Экранный размер 36x28. Основание — (54, 77).", b)


# ---------------------------------------------------------------- стоянка и следы


def camp_patch():
    """Вытоптанная площадка стоянки: мягкий край, пятна, щепа и мелкие камешки. Растягивается."""
    rnd = random.Random(61)
    w, h = 180, 120
    b = (f'  <defs><radialGradient id="cp" cx="0.5" cy="0.5" r="0.5">'
         f'<stop offset="0" stop-color="#9a8058" stop-opacity="1"/><stop offset="0.62" stop-color="#937a52" stop-opacity="0.95"/>'
         f'<stop offset="0.85" stop-color="#8a734e" stop-opacity="0.55"/><stop offset="1" stop-color="#857048" stop-opacity="0"/></radialGradient></defs>\n')
    b += f'  <ellipse cx="90" cy="60" rx="90" ry="60" fill="url(#cp)"/>\n'
    for i in range(14):
        cx, cy = 90 + rnd.uniform(-60, 60), 60 + rnd.uniform(-36, 36)
        col = ["#a68c62", "#86704a", "#7e6a46"][rnd.randrange(3)]
        b += path(blob(cx, cy, rnd.uniform(6, 14), rnd.uniform(3, 7), rnd, 7, 0.3), col, extra=' opacity="0.45"')
    for i in range(22):
        cx, cy = 90 + rnd.uniform(-66, 66), 60 + rnd.uniform(-40, 40)
        if ((cx - 90) / 70) ** 2 + ((cy - 60) / 44) ** 2 > 1:
            continue
        if rnd.random() < 0.5:
            b += f'  <ellipse cx="{f(cx)}" cy="{f(cy)}" rx="{f(rnd.uniform(1, 2))}" ry="{f(rnd.uniform(0.7, 1.3))}" fill="#6e665c" opacity="0.8"/>\n'
        else:
            a = rnd.uniform(0, 180)
            dx, dy = math.cos(math.radians(a)) * 2.4, math.sin(math.radians(a)) * 1.2
            b += path(f"M{f(cx - dx)} {f(cy - dy)} L{f(cx + dx)} {f(cy + dy)}", line="#c9a87a", w=1.0, extra=' opacity="0.8"')
    return svg(w, h, "Вытоптанная площадка стоянки: мягкий край, щепа, камешки. Можно растягивать. Экранный размер 60x40. Точка привязки — центр (90, 60).", b)


def basket_item():
    b = shadow(20, 27, 12, 2.8, 0.28)
    b += basket(18, 27, 1.55)
    return svg(36, 32, "Корзина с ягодами (брусника, малина, черника). Экранный размер 12x11. Основание — (18, 27).", b)


def basket_empty():
    b = shadow(20, 27, 12, 2.8, 0.28)
    b += basket(18, 27, 1.55, berries=False)
    b += f'  <ellipse cx="18" cy="11.6" rx="8.5" ry="1.8" fill="#4a3620"/>\n'
    return svg(36, 32, "Пустая плетёная корзина. Экранный размер 12x11. Основание — (18, 27).", b)


def hide_frame():
    """Шкура, растянутая жилами на раме из жердей (сушится и скоблится)."""
    w, h = 66, 72
    b = shadow(37, 68, 24, 3.6, 0.28)
    # задняя опора
    b += stick(40, 66, 52, 20, 2.0, WOOD["dark"], WOOD["line"])
    # рама
    b += stick(10, 68, 14, 8, 2.8, WOOD["mid"], WOOD["line"], WOOD["end"])
    b += stick(56, 68, 52, 8, 2.8, WOOD["mid"], WOOD["line"], WOOD["end"])
    b += stick(8, 14, 58, 14, 2.6, WOOD["light"], WOOD["line"], WOOD["end"])
    b += stick(10, 58, 56, 58, 2.6, WOOD["mid"], WOOD["line"], WOOD["end"])
    # шкура: изнанка светлая (мездра), по краю мех
    skin = "M20 21 Q24 18 33 19 Q42 18 46 21 L48 30 L46 38 L49 46 L44 52 Q33 54 22 52 L17 46 L20 38 L18 30 Z"
    b += path(skin, "#8a6a48", HIDE["line"], 1.4)
    inner = "M22.5 23.5 Q33 21.5 43.5 23.5 L45 31 L43.5 38 L45.5 45 L41.5 49.5 Q33 51 24.5 49.5 L20.5 45 L22.5 38 L21 31 Z"
    b += (f'  <defs><linearGradient id="flesh" x1="0" y1="0" x2="1" y2="1">'
          f'<stop offset="0" stop-color="#ead5b0"/><stop offset="1" stop-color="#c9ad84"/></linearGradient></defs>\n')
    b += path(inner, "url(#flesh)", "#a08460", 0.9)
    b += path("M27 30 Q33 33 39 29 M26 40 Q33 43 40 39", line="#b8996e", w=0.9, extra=' opacity="0.8"')
    # жилы к раме
    for (x1, y1, x2, y2) in [(22, 21, 16, 14), (33, 19, 33, 14), (44, 21, 50, 14), (18, 30, 13, 30), (19, 41, 12, 42),
                             (48, 30, 53, 30), (48, 44, 54, 44), (24, 52, 18, 58), (33, 53, 33, 58), (43, 52, 48, 58)]:
        b += path(f"M{x1} {y1} L{x2} {y2}", line="#e8dcc0", w=0.9)
    # скребок из кремня, прислонённый к раме
    b += path("M56 66 Q60 60 63 62 Q64 66 58 68 Z", "#8e8a84", "#3e3933", 0.9)
    return svg(w, h, "Шкура на распорке: рама из жердей, шкура натянута жилами мездрой наружу, скребок. Экранный размер 22x24. Основание — (33, 67).", b)


def bones():
    """Кости у стоянки: череп оленя с рогом, рёбра, трубчатые кости."""
    w, h = 48, 27
    b = shadow(25, 23, 20, 3, 0.25)

    def bone(x1, y1, x2, y2, wd=2.4):
        s = stick(x1, y1, x2, y2, wd, BONE["fill"], BONE["line"])
        for x, y in [(x1, y1), (x2, y2)]:
            s += f'  <circle cx="{f(x - 0.9)}" cy="{f(y)}" r="{f(wd * 0.62)}" fill="{BONE["fill"]}" stroke="{BONE["line"]}" stroke-width="0.8"/>\n'
            s += f'  <circle cx="{f(x + 0.9)}" cy="{f(y + 0.4)}" r="{f(wd * 0.62)}" fill="{BONE["fill"]}" stroke="{BONE["line"]}" stroke-width="0.8"/>\n'
        return s

    # рёбра дугами
    for i in range(4):
        b += path(f"M{28 + i * 3.4} 20 Q{30 + i * 3.4} 11 {36 + i * 3.2} 9", line=BONE["line"], w=2.4)
        b += path(f"M{28 + i * 3.4} 20 Q{30 + i * 3.4} 11 {36 + i * 3.2} 9", line=BONE["fill"], w=1.3)
    b += bone(5, 21, 22, 17)
    b += bone(26, 23, 44, 22, 2.2)
    # череп оленя с обломком рога
    b += path("M8 12 Q8 6 14 6 Q19 6 20 10 L24 13 Q24.5 15.5 22 16 L16 16.5 Q9 16 8 12 Z", BONE["fill"], BONE["line"], 1.0)
    b += f'  <circle cx="14" cy="10.5" r="1.6" fill="#5a5040"/>\n'
    b += path("M20.5 14.4 L22.6 14.2", line="#7a6c52", w=0.8)
    b += path("M11 7 Q8.4 3.4 9.6 1.4 M9.6 4 L6.8 3 M12.5 7 Q14 3.6 16.6 2.4", line=BONE["line"], w=2.0)
    b += path("M11 7 Q8.4 3.4 9.6 1.4 M9.6 4 L6.8 3 M12.5 7 Q14 3.6 16.6 2.4", line="#d8c8a6", w=1.0)
    return svg(w, h, "Кости у стоянки: череп оленя, рёбра, трубчатые кости. Экранный размер 16x9. Основание — (24, 23).", b)


def brushwood():
    """Вязанка хвороста: пучок веток, перетянутый двумя лыковыми жгутами, лежит на земле."""
    rnd = random.Random(71)
    w, h = 60, 30
    b = shadow(32, 25, 25, 3.4, 0.28)
    for i in range(11):
        y1 = 12 + rnd.uniform(-4.5, 4.5)
        y2 = 19 + rnd.uniform(-4.5, 4.5)
        x1, x2 = rnd.uniform(3, 9), rnd.uniform(50, 57)
        col = [WOOD["mid"], WOOD["dark"], BARK["mid"], "#9a7a58"][rnd.randrange(4)]
        b += stick(x1, y1, x2, y2, rnd.uniform(1.4, 2.4), col, WOOD["line"])
        if rnd.random() < 0.5:
            bx = rnd.uniform(15, 45)
            by = y1 + (y2 - y1) * (bx - x1) / (x2 - x1)
            b += path(f"M{f(bx)} {f(by)} l{f(rnd.uniform(3, 6))} {f(rnd.uniform(-4, -2))}", line=col, w=1.0)
    # срезы веток на торце
    for i in range(5):
        b += f'  <circle cx="{f(55 + rnd.uniform(-1.5, 1.5))}" cy="{f(14 + i * 2.2)}" r="0.9" fill="{WOOD["end"]}"/>\n'
    # жгуты из лыка
    for x in [19, 39]:
        b += path(f"M{x - 1} 7 Q{x + 2} 15.5 {x - 1} 24", line="#4e3a20", w=3.2)
        b += path(f"M{x - 1} 7 Q{x + 2} 15.5 {x - 1} 24", line="#c4a46a", w=1.8)
    return svg(w, h, "Вязанка хвороста, перетянутая лыком. Экранный размер 20x10. Основание — (30, 25).", b)


# ---------------------------------------------------------------- первые земледельцы


def plot(state):
    """Маленькая делянка на подсеке: неровный клочок рыхлой земли с пнями по краю.
    state: sown — всходы, ripe — спелые колосья (полба, просо)."""
    rnd = random.Random(81)
    w, h = 132, 96
    b = ""
    shape = [(14, 40), (34, 22), (70, 18), (104, 24), (122, 46), (116, 72), (86, 86), (48, 84), (18, 70)]
    soil = smooth_closed(shape)
    b += (f'  <defs><clipPath id="plot"><path d="{soil}"/></clipPath>'
          f'<linearGradient id="soil" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#7a5e40"/>'
          f'<stop offset="1" stop-color="#5a4430"/></linearGradient></defs>\n')
    b += path(soil, "url(#soil)", "#3e2e1e", 1.6)
    b += '  <g clip-path="url(#plot)">\n'
    # кривые борозды от мотыги
    for i in range(9):
        y = 22 + i * 7.6
        b += path(f"M0 {f(y + rnd.uniform(-1, 1))} Q40 {f(y - 3 + rnd.uniform(-1.5, 1.5))} 70 {f(y + rnd.uniform(-1, 1))} T132 {f(y - 1)}",
                  line="#4a3624", w=2.0, extra=' opacity="0.75"')
        b += path(f"M0 {f(y - 2.4)} Q40 {f(y - 5.4)} 70 {f(y - 2.4)} T132 {f(y - 3.4)}", line="#94744e", w=1.0, extra=' opacity="0.6"')
    # зола от пала (подсека)
    for i in range(6):
        b += path(blob(rnd.uniform(25, 110), rnd.uniform(30, 78), rnd.uniform(5, 9), rnd.uniform(2, 4), rnd, 6, 0.3),
                  "#3a3430", extra=' opacity="0.35"')
    if state == "sown":
        for i in range(9):
            y = 22 + i * 7.6 - 1.5
            for x in range(10, 128, 7):
                xx = x + rnd.uniform(-1.5, 1.5)
                b += path(f"M{f(xx)} {f(y)} l-1.4 -3 M{f(xx)} {f(y)} l0.2 -3.6 M{f(xx)} {f(y)} l1.5 -2.8",
                          line=["#8fb558", "#7fa34c", "#a4c868"][rnd.randrange(3)], w=1.1)
    else:
        for i in range(10):
            y = 22 + i * 7.2
            for x in range(8, 128, 5):
                xx = x + rnd.uniform(-1.5, 1.5)
                lean = rnd.uniform(1, 3.5)
                ht = rnd.uniform(9, 12)
                b += path(f"M{f(xx)} {f(y)} L{f(xx + lean)} {f(y - ht)}", line="#a3832f", w=1.0)
                b += f'  <ellipse cx="{f(xx + lean + 0.3)}" cy="{f(y - ht - 1.6)}" rx="1.3" ry="2.6" fill="{STRAW["light"]}" stroke="{STRAW["dark"]}" stroke-width="0.6" transform="rotate({f(lean * 6)} {f(xx + lean)} {f(y - ht)})"/>\n'
    b += '  </g>\n'
    # пни после подсеки по краю
    for cx, cy in [(22, 34), (112, 34), (100, 84), (30, 78)]:
        b += shadow(cx + 3, cy + 3, 6, 2.2, 0.25)
        b += path(f"M{cx - 5} {cy} L{cx - 4.5} {cy - 6} L{cx + 4.5} {cy - 6} L{cx + 5} {cy} Q{cx} {cy + 2} {cx - 5} {cy} Z",
                  WOOD["mid"], WOOD["line"], 1.2)
        b += f'  <ellipse cx="{cx}" cy="{cy - 6}" rx="4.6" ry="2" fill="{WOOD["end"]}" stroke="{WOOD["line"]}" stroke-width="1"/>\n'
        b += f'  <ellipse cx="{cx}" cy="{cy - 6}" rx="2" ry="0.8" fill="none" stroke="{WOOD["mid"]}" stroke-width="0.6"/>\n'
    # палка-копалка, воткнутая в землю
    b += stick(86, 50, 92, 26, 2.0, WOOD["light"], WOOD["line"])
    name = "всходы" if state == "sown" else "спелые колосья полбы"
    return svg(w, h, f"Делянка на подсеке ({name}): рыхлая земля, борозды мотыги, зола, пни по краю, палка-копалка. "
               "Экранный размер 44x32. Основание — (66, 86).", b)


def wattle_low(vertical):
    """Низкий кривой плетень первых земледельцев (секция). Шаг 72 px SVG = 24 px экрана, как у settlement."""
    rnd = random.Random(91 + vertical)
    if not vertical:
        w, h = 80, 36
        b = shadow(42, 31, 36, 2.6, 0.25)
        posts = [(4, 31), (40, 31.5), (76, 31)]
        for x, y in posts:
            b += stick(x, y, x + rnd.uniform(-1, 1), 8 + rnd.uniform(0, 3), 2.6, WOOD["mid"], WOOD["line"], WOOD["end"])
        for row in range(4):
            y = 14 + row * 4.2
            d = f"M2 {f(y)}"
            for i, (x, _) in enumerate(posts[1:]):
                off = 1.6 if (i + row) % 2 == 0 else -1.6
                d += f" Q{f(x - 18)} {f(y + off)} {f(x)} {f(y)}"
            b += path(d, line="#4e3a24", w=3.0)
            b += path(d, line=["#9a7a50", "#8a6a44", "#a8885a", "#7e6040"][row], w=1.9)
        b += path("M6 13 Q40 11 74 13", line="#c4a676", w=0.8, extra=' opacity="0.7"')
        return svg(w, h, "Низкий плетень первых земледельцев (горизонтальная секция). Экранный размер 27x12. "
                   "Точка привязки — основание левого кола (4, 31); правый кол в (76, 31): шаг 72 px SVG = 24 px экрана.", b)
    w, h = 24, 100
    b = shadow(14, 96, 6, 2.6, 0.22)
    posts = [(12, 22), (12, 58), (12, 94)]
    for x, y in posts:
        b += stick(x, y, x + rnd.uniform(-0.6, 0.6), y - 14, 2.6, WOOD["mid"], WOOD["line"], WOOD["end"])
    # прутья — вид вдоль забора: короткие перекрёстные штрихи между кольями
    for j in range(2):
        y0, y1 = posts[j][1] - 8, posts[j + 1][1] - 8
        b += path(f"M12 {y0} L12 {y1}", line="#4e3a24", w=6.4)
        b += path(f"M12 {y0} L12 {y1}", line="#8a6a44", w=4.6)
        for k in range(1, 9):
            y = y0 + (y1 - y0) * k / 9
            b += path(f"M9.6 {f(y)} Q12 {f(y - 1.6)} 14.4 {f(y)}", line="#a8885a", w=1.0)
    for x, y in posts:
        b += f'  <ellipse cx="{x}" cy="{y - 14}" rx="1.9" ry="1.2" fill="{WOOD["end"]}" stroke="{WOOD["line"]}" stroke-width="0.8"/>\n'
    return svg(w, h, "Низкий плетень (вертикальная секция, вид вдоль забора). Экранный размер 8x33. "
               "Точка привязки — основание верхнего кола (12, 22); нижний кол в (12, 94): шаг 72 px SVG.", b)


def mazanka():
    """Простая мазанка: стены из плетня, обмазанные глиной, кровля из соломы, вход с пологом."""
    rnd = random.Random(101)
    w, h = 108, 102
    b = shadow(58, 95, 48, 6, 0.3)
    # стены
    b += (f'  <defs><linearGradient id="clay" x1="0" y1="0" x2="1" y2="0">'
          f'<stop offset="0" stop-color="{CLAY["light"]}"/><stop offset="1" stop-color="{CLAY["dark"]}"/></linearGradient>'
          f'<linearGradient id="thatch" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{STRAW["light"]}"/>'
          f'<stop offset="1" stop-color="{STRAW["dark"]}"/></linearGradient></defs>\n')
    wall = "M14 54 L94 54 Q96 74 95 92 Q54 96 13 92 Q12 74 14 54 Z"
    b += path(wall, "url(#clay)", CLAY["line"], 1.6)
    # облупившаяся глина: проглядывает плетень
    for cx, cy in [(26, 80), (84, 70)]:
        patch = blob(cx, cy, 7, 4.5, rnd, 7, 0.25)
        b += path(patch, "#8a6a44", CLAY["line"], 0.9)
        for k in range(3):
            b += path(f"M{cx - 6} {f(cy - 2 + k * 2)} Q{cx} {f(cy - 3 + k * 2)} {cx + 6} {f(cy - 2 + k * 2)}", line="#a8885a", w=1.0)
    # следы ладоней и мазки
    for i in range(8):
        x, y = rnd.uniform(18, 90), rnd.uniform(58, 88)
        b += path(f"M{f(x)} {f(y)} q3 -1.2 6 0", line=CLAY["dark"], w=1.0, extra=' opacity="0.5"')
    b += path("M14 92 Q54 96 95 92", line="#8a7a58", w=3, extra=' opacity="0.5"')
    # вход с пологом из шкуры
    b += path("M46 93 L46 70 Q54 63 62 70 L62 93 Z", "#2a1d14", "#160e08", 1.4)
    b += path("M46.5 70 Q54 64 61.5 70 L60 86 Q56 84 53 88 Q50 85 47 87 Z", HIDE["mid"], HIDE["line"], 1.2)
    b += path("M49 72 Q54 69 59 72", line=HIDE["light"], w=1.0)
    # оконце-продух
    b += path("M76 66 L86 66 L86 74 L76 74 Z", "#2a1d14", CLAY["line"], 1.4)
    b += path("M81 66 L81 74", line=WOOD["mid"], w=1.2)
    # кровля из соломы: шатёр с низкими свесами
    roof = "M4 60 Q8 44 26 26 Q44 10 54 8 Q64 10 82 26 Q100 44 104 60 Q80 66 54 64 Q28 66 4 60 Z"
    b += path(roof, "url(#thatch)", STRAW["line"], 1.8)
    b += f'  <defs><clipPath id="roofc"><path d="{roof}"/></clipPath></defs>\n'
    b += '  <g clip-path="url(#roofc)">\n'
    for i in range(46):
        x = rnd.uniform(2, 106)
        y0 = rnd.uniform(14, 56)
        col = [STRAW["light"], STRAW["mid"], STRAW["dark"], "#d8b85a"][rnd.randrange(4)]
        lean = (x - 54) * 0.12
        b += path(f"M{f(x)} {f(y0)} l{f(lean)} {f(rnd.uniform(6, 10))}", line=col, w=1.2)
    for y in [30, 44, 56]:
        b += path(f"M0 {y + 6} Q54 {y - 4} 108 {y + 6}", line=STRAW["dark"], w=1.4, extra=' opacity="0.6"')
    b += path("M60 6 Q80 26 108 58 L108 0 Z", "#5a4010", extra=' opacity="0.2"')
    b += '  </g>\n'
    # свисающая бахрома соломы по краю
    for x in range(8, 102, 4):
        y = 60 + 3.5 * math.sin((x - 54) / 54 * math.pi / 2) ** 2 + (2 if 30 < x < 80 else 0)
        b += path(f"M{x} {f(y)} l{f(rnd.uniform(-0.6, 0.6))} {f(rnd.uniform(2.4, 4))}", line=STRAW["dark"], w=1.2)
    # конёк: пучок перевязанной соломы, дымник
    b += path("M48 10 Q54 2 60 10 Q54 13 48 10 Z", STRAW["mid"], STRAW["line"], 1.2)
    b += path("M50 9 L58 9", line="#7e2e1f", w=1.4)
    b += path("M22 34 Q36 20 50 12", line="#f6e3a8", w=1.4, extra=' opacity="0.7"')
    # подпорки свесов
    for x in [16, 92]:
        b += stick(x, 92, x - (2 if x < 54 else -2), 60, 2.4, WOOD["dark"], WOOD["line"])
    # горшок у входа
    b += path("M66 93 Q64 86 67 84 L73 84 Q76 86 74 93 Z", "#a86a44", "#5e3a22", 1.1)
    b += path("M66.6 84 L73.4 84", line="#c88a5e", w=1.6)
    return svg(w, h, "Мазанка первых земледельцев: плетень, обмазанный глиной, соломенная кровля, вход с пологом, горшок. "
               "Экранный размер 36x34. Основание — (54, 94). Окно (свет ночью) — (81, 70), дымник — (54, 6).", b)


def main():
    os.makedirs(OUT, exist_ok=True)
    files = {
        "shelter_branch": shelter_branch(),
        "hut_hide": hut_hide(),
        "pit_house": pit_house(),
        "hearth_0": hearth(0),
        "hearth_1": hearth(1),
        "hearth_2": hearth(2),
        "hearth_cold": hearth_cold(),
        "drying_rack": drying_rack(),
        "camp_patch": camp_patch(),
        "basket_berries": basket_item(),
        "basket_empty": basket_empty(),
        "hide_frame": hide_frame(),
        "bones": bones(),
        "brushwood": brushwood(),
        "plot_sown": plot("sown"),
        "plot_ripe": plot("ripe"),
        "wattle_low_h": wattle_low(False),
        "wattle_low_v": wattle_low(True),
        "mazanka": mazanka(),
        "sitter": svg(48, 60, "Человек сидит на бревне у костра лицом вправо (к огню), руки к теплу. Экранный размер 16x20. Основание — (24, 55).", sitter()),
        "sleeper": svg(70, 38, "Человек спит на шкуре под меховым одеялом, голова слева; над головой «z». Экранный размер 23x13. Основание — (35, 33).", sleeper()),
    }
    for kind, label in [("gatherer", "Собирательница с корзиной ягод"), ("hunter", "Охотник с копьём")]:
        files[kind + "_stand"] = svg(48, 60, f"{label}: стоит, повёрнута вправо. Экранный размер 16x20. Основание — (24, 55).", person(kind))
        for i in range(3):
            files[f"{kind}_walk_{i}"] = svg(48, 60, f"{label}: шаг, кадр {i} (крути 0→1→2→0, ~6 кадров/с). Экранный размер 16x20. "
                                            "Основание — (24, 55).", person(kind, i / 3.0))
    for name, text in files.items():
        with open(os.path.join(OUT, name + ".svg"), "w", encoding="utf-8") as fh:
            fh.write(text)
    print("Спрайтов первых эпох: %d -> %s" % (len(files), os.path.normpath(OUT)))


if __name__ == "__main__":
    main()
