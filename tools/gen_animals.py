#!/usr/bin/env python3
"""Генератор спрайтов диких животных (assets/sprites/animals/*.svg).

Спрайты рисуются кодом, чтобы кадры одного животного были согласованы: одно тело,
одна голова, меняются только позы ног, шеи и головы. Запуск из корня проекта:
    python3 tools/gen_animals.py
Стиль — docs/art-style.md: вид сбоку-сверху, свет сверху-слева, обводка тёмным
оттенком цвета (не чёрным), холодная полупрозрачная тень вправо-вниз.
Масштаб 3x: экранный размер = размер SVG / 3.

После генерации НОВЫХ файлов выполни `godot --headless --import` и закоммить
появившиеся *.svg.import вместе со строкой uid="uid://…": uid выдаётся случайно,
и без него каждый клон получает свой uid и «грязную» рабочую копию.
Перегенерация существующих SVG .import не меняет — uid сохраняется.
"""
import math
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sprites", "animals")

SHADOW = "#1d2840"


def rot(x, y, deg):
    a = math.radians(deg)
    return x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)


def f(v):
    return ("%.1f" % v).rstrip("0").rstrip(".")


def svg(w, h, comment, body, pad=(0, 0), k=1.0):
    if pad != (0, 0) or k != 1.0:
        body = f'  <g transform="scale({k:.4f}) translate({f(pad[0])} {f(pad[1])})">\n' + body + '  </g>\n'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n'
            f'  <!-- {comment} -->\n' + body + '</svg>\n')


def shadow(cx, cy, rx, ry=4.0, op=0.3):
    return f'  <ellipse cx="{f(cx)}" cy="{f(cy)}" rx="{f(rx)}" ry="{f(ry)}" fill="{SHADOW}" opacity="{op}"/>\n'


def leg(hip, swing, bend, length, width, fill, line, hoof=None, hoof_len=2.2, paw=False):
    """Нога из двух отрезков. swing — наклон бедра (градусы, + вперёд, то есть вправо),
    bend — дополнительный поворот голени (− — копыто уходит назад, + — вперёд)."""
    hx, hy = hip
    ux, uy = rot(0, length * 0.5, -swing)
    kx, ky = hx + ux, hy + uy
    lx, ly = rot(0, length * 0.5, -(swing + bend))
    fx, fy = kx + lx, ky + ly
    d = f"M{f(hx)} {f(hy)} L{f(kx)} {f(ky)} L{f(fx)} {f(fy)}"
    s = (f'  <path d="{d}" stroke="{line}" stroke-width="{f(width + 1.6)}" fill="none" stroke-linecap="round" stroke-linejoin="round"/>\n'
         f'  <path d="{d}" stroke="{fill}" stroke-width="{f(width)}" fill="none" stroke-linecap="round" stroke-linejoin="round"/>\n')
    if hoof:
        # копыто: последний кусочек ноги тёмный
        n = math.hypot(lx, ly)
        hx2, hy2 = fx - lx / n * hoof_len, fy - ly / n * hoof_len
        s += f'  <path d="M{f(hx2)} {f(hy2)} L{f(fx)} {f(fy)}" stroke="{hoof}" stroke-width="{f(width)}" stroke-linecap="round"/>\n'
    if paw:
        s += f'  <ellipse cx="{f(fx + 0.8)}" cy="{f(fy)}" rx="{f(width * 0.75)}" ry="{f(width * 0.45)}" fill="{fill}" stroke="{line}" stroke-width="0.9"/>\n'
    return s


def thick(d, w, fill, line):
    """Толстая линия с обводкой (шея, хвост)."""
    return (f'  <path d="{d}" stroke="{line}" stroke-width="{f(w + 2.2)}" fill="none" stroke-linecap="round"/>\n'
            f'  <path d="{d}" stroke="{fill}" stroke-width="{f(w)}" fill="none" stroke-linecap="round"/>\n')


def neck_under(d, w, line):
    """Обводка шеи — рисуется ДО туловища, чтобы стык шеи и тела был без шва."""
    return f'  <path d="{d}" stroke="{line}" stroke-width="{f(w + 2.2)}" fill="none" stroke-linecap="round"/>\n'


def neck_over(d, w, fill):
    """Заливка шеи — рисуется ПОСЛЕ туловища и закрывает его контур в месте стыка."""
    return f'  <path d="{d}" stroke="{fill}" stroke-width="{f(w)}" fill="none" stroke-linecap="round"/>\n'


def grass(x, y, color="#5b7f3a"):
    return (f'  <g stroke="{color}" stroke-width="1.3" stroke-linecap="round">'
            f'<path d="M{f(x)} {f(y)} L{f(x - 1)} {f(y - 5)}"/><path d="M{f(x + 2)} {f(y)} L{f(x + 3)} {f(y - 4)}"/></g>\n')


# ---------------------------------------------------------------- олень
DEER = dict(body="#9a6a3e", dark="#6e4627", belly="#d1ab7c", line="#45291a", hl="#c8966030",
            hoof="#2a1a10", antler="#e0cda6", antler_line="#5a4430", rump="#efe6d6")
DEER_W, DEER_H, DEER_G = 84, 78, 58     # размер SVG, линия земли


def deer_head(x, y, angle, sleeping=False):
    c = DEER
    s = f'  <g transform="translate({f(x)} {f(y)}) rotate({f(angle)})">\n'
    # дальний рог (темнее), потом голова, ближний рог
    antler = "M-1 -4 Q-3 -12 -9 -18 M-3 -10 Q1 -14 2 -17 M-6 -15 Q-4 -19 -3 -22 M-8 -17 Q-12 -19 -15 -19"
    s += f'    <path d="{antler}" transform="translate(2.5 0.5)" stroke="{c["antler_line"]}" stroke-width="3" fill="none" stroke-linecap="round"/>\n'
    s += f'    <path d="{antler}" transform="translate(2.5 0.5)" stroke="#b8a27c" stroke-width="1.6" fill="none" stroke-linecap="round"/>\n'
    s += f'    <path d="M-2 -1 L-7 -6 L-4 1 Z" fill="{c["dark"]}" stroke="{c["line"]}" stroke-width="0.9" stroke-linejoin="round"/>\n'
    s += (f'    <path d="M-4 -3 Q1 -6.5 7 -3.5 Q11.5 -1 11 1.6 Q8 4 1 3.6 Q-4 3 -5 0 Z" fill="{c["body"]}" '
          f'stroke="{c["line"]}" stroke-width="1.6" stroke-linejoin="round"/>\n')
    s += f'    <path d="M4 2.6 Q8 3.4 10.5 1.6" stroke="{c["belly"]}" stroke-width="1.4" fill="none" stroke-linecap="round"/>\n'
    s += f'    <circle cx="10.6" cy="0.4" r="1.3" fill="#1e140c"/>\n'
    if sleeping:
        s += f'    <path d="M1 -1.6 Q2.6 -0.6 4 -1.6" stroke="#1e140c" stroke-width="0.9" fill="none" stroke-linecap="round"/>\n'
    else:
        s += f'    <circle cx="2.6" cy="-1.4" r="1.15" fill="#1e140c"/><circle cx="2.9" cy="-1.8" r="0.4" fill="#f4ecd8"/>\n'
    s += f'    <path d="M-3 -3 L-9 -8 L-5 0 Z" fill="{c["body"]}" stroke="{c["line"]}" stroke-width="0.9" stroke-linejoin="round"/>\n'
    s += f'    <path d="{antler}" stroke="{c["antler_line"]}" stroke-width="3.2" fill="none" stroke-linecap="round"/>\n'
    s += f'    <path d="{antler}" stroke="{c["antler"]}" stroke-width="1.8" fill="none" stroke-linecap="round"/>\n'
    s += '  </g>\n'
    return s


def deer_body(dy=0.0):
    c = DEER
    y = lambda v: f(v + dy)
    # спина с лёгким прогибом, грудь глубже, брюхо подтянуто к паху
    s = (f'  <path d="M19 {y(29)} Q18.5 {y(21)} 27 {y(21)} Q37 {y(23)} 47 {y(20.5)} Q57.5 {y(19.5)} 58 {y(30)} Q58 {y(41)} 49 {y(42)} '
         f'Q38 {y(38.5)} 27 {y(39.5)} Q19 {y(38.5)} 19 {y(29)} Z" fill="{c["body"]}" stroke="{c["line"]}" stroke-width="2" stroke-linejoin="round"/>\n')
    s += f'  <path d="M28 {y(38.2)} Q38 {y(37.2)} 50 {y(40.4)}" stroke="{c["belly"]}" stroke-width="2.4" fill="none" stroke-linecap="round"/>\n'
    s += f'  <path d="M24 {y(22.6)} Q36 {y(23.2)} 50 {y(21.8)}" stroke="#c8965f" stroke-width="1.6" fill="none" stroke-linecap="round"/>\n'
    s += f'  <ellipse cx="21.5" cy="{y(29)}" rx="3.4" ry="5.2" fill="{c["rump"]}"/>\n'
    s += f'  <path d="M19.5 {y(23.5)} Q16.5 {y(25)} 17 {y(28)}" stroke="{c["line"]}" stroke-width="2.6" fill="none" stroke-linecap="round"/>\n'
    s += f'  <path d="M19.5 {y(23.5)} Q16.5 {y(25)} 17 {y(28)}" stroke="{c["dark"]}" stroke-width="1.4" fill="none" stroke-linecap="round"/>\n'
    return s


# позы ног: (дальняя передняя, дальняя задняя, ближняя передняя, ближняя задняя), каждая (swing, bend)
DEER_POSES = {
    "stand": [(2, 0), (-3, 0), (-2, 0), (3, 0)],
    "walk_0": [(-12, 0), (16, -6), (18, -4), (-14, 6)],
    "walk_1": [(4, -38), (-2, 22), (-4, 0), (2, 0)],
    "walk_2": [(18, -4), (-14, 6), (-12, 0), (16, -6)],
    "eat": [(6, 0), (-4, 0), (10, 0), (0, 0)],
}


def deer(frame):
    c = DEER
    out = shadow(40, DEER_G - 1, 25)
    if frame == "sleep":
        dy = 12.0
        out = shadow(40, DEER_G - 1, 26, 4.5)
        # подогнутые ноги торчат из-под туловища
        out += f'  <path d="M46 {f(51.5)} Q54 {f(53)} 59 {f(55.5)}" stroke="{c["line"]}" stroke-width="4.8" fill="none" stroke-linecap="round"/>\n'
        out += f'  <path d="M46 {f(51.5)} Q54 {f(53)} 59 {f(55.5)}" stroke="{c["dark"]}" stroke-width="3.2" fill="none" stroke-linecap="round"/>\n'
        out += f'  <circle cx="59.5" cy="55.6" r="1.4" fill="{c["hoof"]}"/>\n'
        neck = f"M50 {f(36 + dy * 0.4)} Q55 {f(31)} 57 {f(28)}"
        out += neck_under(neck, 7.5, c["line"])
        out += deer_body(dy)
        out += neck_over(neck, 7.5, c["body"])
        out += f'  <path d="M28 {f(50.5)} Q33 {f(54.5)} 41 {f(54.5)}" stroke="{c["line"]}" stroke-width="4.6" fill="none" stroke-linecap="round"/>\n'
        out += f'  <path d="M28 {f(50.5)} Q33 {f(54.5)} 41 {f(54.5)}" stroke="{c["body"]}" stroke-width="3" fill="none" stroke-linecap="round"/>\n'
        out += f'  <circle cx="42" cy="54.4" r="1.4" fill="{c["hoof"]}"/>\n'
        out += deer_head(58.5, 26, 8, sleeping=True)
        return out
    legs = DEER_POSES[frame]
    hips_far = [(52.5, 36), (24.5, 35)]
    hips_near = [(48.5, 37), (27.5, 36)]
    for (sw, bd), hip in zip(legs[:2], hips_far):
        out += leg(hip, sw, bd, DEER_G - hip[1] - 1, 3.0, c["dark"], c["line"], c["hoof"])
    neck = "M51 31 Q58 37 60 45" if frame == "eat" else "M50 30 Q55 22 59 15"
    out += neck_under(neck, 8, c["line"])
    out += deer_body()
    out += neck_over(neck, 8, c["body"])
    if frame == "eat":
        out += deer_head(61, 48, 76)
    else:
        out += f'  <path d="M56 26 Q59 21 61 17" stroke="{c["belly"]}" stroke-width="2" fill="none" stroke-linecap="round"/>\n'
        out += deer_head(60, 13, 0 if frame != "walk_1" else 3)
    for (sw, bd), hip in zip(legs[2:], hips_near):
        out += leg(hip, sw, bd, DEER_G - hip[1], 3.4, c["body"], c["line"], c["hoof"])
    if frame == "eat":
        out += grass(70, DEER_G - 1)
    return out


# ---------------------------------------------------------------- заяц
HARE = dict(body="#8c7656", dark="#66543a", belly="#ddd0b2", line="#3e3020", ear_tip="#2a2018")
HARE_W, HARE_H, HARE_G = 48, 45, 27
HARE_K = 4.0 / 3.0      # заяц нарисован мельче и увеличен: иначе издалека его не разглядеть


def hare_head(x, y, angle, ears="up", sleeping=False):
    c = HARE
    s = f'  <g transform="translate({f(x)} {f(y)}) rotate({f(angle)})">\n'
    ear = {"up": "M-1 -2 Q-3 -10 -1.5 -13 Q1 -11 1 -2", "back": "M-1 -2 Q-7 -5 -11 -4 Q-8 -1 0 0",
           "flat": "M-1 -1.5 Q-7 -2 -11 0.5 Q-6 1.5 0 0.5"}[ears]
    s += f'    <path d="{ear}" transform="translate(-1.6 0.4)" fill="{c["dark"]}" stroke="{c["line"]}" stroke-width="0.9"/>\n'
    s += (f'    <path d="M-3.5 -1 Q-2 -4.5 2.5 -3.8 Q6 -3 6 0.2 Q5.4 2.8 1.5 3 Q-3 3 -3.5 -1 Z" fill="{c["body"]}" '
          f'stroke="{c["line"]}" stroke-width="1.2" stroke-linejoin="round"/>\n')
    s += f'    <path d="{ear}" fill="{c["body"]}" stroke="{c["line"]}" stroke-width="1"/>\n'
    if ears == "up":
        s += f'    <path d="M-1.5 -11.5 Q-0.5 -13 0.6 -11" stroke="{c["ear_tip"]}" stroke-width="1.3" fill="none" stroke-linecap="round"/>\n'
    s += f'    <circle cx="5.8" cy="0.4" r="0.8" fill="#2a1c14"/>\n'
    s += f'    <path d="M2 1.8 Q4.5 2.6 5.6 1.6" stroke="{c["belly"]}" stroke-width="1" fill="none" stroke-linecap="round"/>\n'
    if sleeping:
        s += f'    <path d="M1.2 -1.2 Q2.4 -0.4 3.4 -1.2" stroke="#2a1c14" stroke-width="0.8" fill="none" stroke-linecap="round"/>\n'
    else:
        s += f'    <circle cx="2.4" cy="-1" r="0.95" fill="#2a1c14"/><circle cx="2.6" cy="-1.3" r="0.32" fill="#f4ecd8"/>\n'
    s += '  </g>\n'
    return s


def hare_body(cx, cy, rx, ry, angle=0.0):
    c = HARE
    s = f'  <g transform="translate({f(cx)} {f(cy)}) rotate({f(angle)})">\n'
    s += f'    <ellipse cx="0" cy="0" rx="{f(rx)}" ry="{f(ry)}" fill="{c["body"]}" stroke="{c["line"]}" stroke-width="1.6"/>\n'
    s += f'    <path d="M{f(-rx * 0.5)} {f(ry * 0.75)} Q0 {f(ry * 1.05)} {f(rx * 0.6)} {f(ry * 0.6)}" stroke="{c["belly"]}" stroke-width="1.8" fill="none" stroke-linecap="round"/>\n'
    s += f'    <path d="M{f(-rx * 0.6)} {f(-ry * 0.55)} Q0 {f(-ry * 1.0)} {f(rx * 0.5)} {f(-ry * 0.7)}" stroke="#b39c78" stroke-width="1.2" fill="none" stroke-linecap="round"/>\n'
    s += f'    <circle cx="{f(-rx + 0.2)}" cy="{f(-ry * 0.25)}" r="2" fill="#f2ecdc" stroke="{c["line"]}" stroke-width="0.8"/>\n'
    s += '  </g>\n'
    return s


def hare_hind(x, y, angle=0):
    """Большая задняя лапа (бедро + стопа), x,y — пятка на земле."""
    c = HARE
    return (f'  <g transform="translate({f(x)} {f(y)}) rotate({f(angle)})">'
            f'<path d="M-2 -7 Q2 -9 3 -4 L6 -0.5 Q6 1 4 1 L-2 1 Q-4 -3 -2 -7 Z" fill="{c["body"]}" stroke="{c["line"]}" stroke-width="1.1" stroke-linejoin="round"/>'
            f'<path d="M0 0 L4.5 0" stroke="{c["belly"]}" stroke-width="0.9" stroke-linecap="round"/></g>\n')


def hare(frame):
    c = HARE
    g = HARE_G
    out = ""
    if frame == "stand":       # сидит столбиком, уши торчком
        out += shadow(19, g - 0.5, 10, 2.6)
        out += leg((20, 20), 0, 0, 6, 1.6, c["dark"], c["line"], paw=True)
        out += hare_body(15.5, 19, 7.5, 6, -30)
        out += hare_hind(12, g - 1)
        out += leg((19, 21), -4, 0, 5.4, 1.7, c["body"], c["line"], paw=True)
        out += hare_head(21, 11.5, -8, "up")
    elif frame == "walk_0":    # прыжок: собрался, передние лапы впереди
        out += shadow(18, g - 0.5, 11, 2.6)
        out += leg((22, 21), 20, -10, 6, 1.6, c["dark"], c["line"], paw=True)
        out += hare_body(15, 20.5, 8.5, 5.5, -8)
        out += hare_hind(11, g - 1)
        out += leg((21, 22), 28, -16, 5.6, 1.7, c["body"], c["line"], paw=True)
        out += hare_head(24, 15, 6, "back")
    elif frame == "walk_1":    # прыжок: вытянулся в воздухе, тень отстала
        out += shadow(19, g - 0.5, 9, 2.2, 0.22)
        out += hare_body(17, 15.5, 10, 4.8, -6)
        out += f'  <path d="M8.5 17.5 Q4.5 19.5 2.5 21.5" stroke="{c["line"]}" stroke-width="4.2" fill="none" stroke-linecap="round"/>\n'
        out += f'  <path d="M8.5 17.5 Q4.5 19.5 2.5 21.5" stroke="{c["body"]}" stroke-width="2.6" fill="none" stroke-linecap="round"/>\n'
        out += leg((24, 17), 70, 10, 7, 1.7, c["body"], c["line"], paw=True)
        out += hare_head(28, 11.5, 10, "back")
    elif frame == "eat":       # щиплет траву, голова к земле
        out += shadow(18, g - 0.5, 11, 2.6)
        out += leg((22, 21), 6, 0, 5.4, 1.6, c["dark"], c["line"], paw=True)
        out += hare_body(15, 19.5, 8, 6, 8)
        out += hare_hind(11, g - 1)
        out += leg((21, 22), 2, 0, 5, 1.7, c["body"], c["line"], paw=True)
        out += hare_head(25, 22, 30, "back")
        out += grass(30, g - 0.5)
    elif frame == "sleep":     # клубком, уши прижаты
        out += shadow(18, g - 0.5, 11, 2.8)
        out += hare_body(16.5, 21.5, 9, 5.5, 0)
        out += hare_head(23, 20, 4, "flat", sleeping=True)
    return out


# ---------------------------------------------------------------- волк
WOLF = dict(body="#85817a", dark="#5a5752", back="#55524d", belly="#d3ccbd", line="#2e2c2a", hl="#b4afa4")
WOLF_W, WOLF_H, WOLF_G = 72, 54, 45


def wolf_head(x, y, angle, mouth=False, sleeping=False, ears_back=False):
    c = WOLF
    s = f'  <g transform="translate({f(x)} {f(y)}) rotate({f(angle)})">\n'
    ear = "M-3 -3 L-3.5 -10 L1 -4.5 Z" if not ears_back else "M-3 -3 L-9 -7.5 L-1 -4.5 Z"
    s += f'    <path d="{ear}" transform="translate(-2.2 0.5)" fill="{c["back"]}" stroke="{c["line"]}" stroke-width="1" stroke-linejoin="round"/>\n'
    s += (f'    <path d="M-6 -1 Q-5 -6 1 -5.5 Q5 -5 8 -2.5 L12.5 -1 Q13.5 1 12 2 L5 3 Q0 5 -4 3.5 Q-6.5 2 -6 -1 Z" '
          f'fill="{c["body"]}" stroke="{c["line"]}" stroke-width="1.5" stroke-linejoin="round"/>\n')
    s += f'    <path d="M2 2.6 Q6 3 11.5 1.6" stroke="{c["belly"]}" stroke-width="1.5" fill="none" stroke-linecap="round"/>\n'
    s += f'    <path d="M-4 2 Q-1 4.2 3 3.4" stroke="{c["belly"]}" stroke-width="1.6" fill="none" stroke-linecap="round"/>\n'
    if mouth:
        s += f'    <path d="M5.5 2.4 L12 4.6 L6 6 Z" fill="#7a2a24" stroke="{c["line"]}" stroke-width="1" stroke-linejoin="round"/>\n'
        s += f'    <path d="M10.6 2 L10.9 3.6 M8.6 2.4 L8.9 3.8" stroke="#f4ecd8" stroke-width="0.7"/>\n'
    s += f'    <ellipse cx="12.6" cy="0.3" rx="1.3" ry="1.1" fill="#161210"/>\n'
    if sleeping:
        s += f'    <path d="M2 -2.6 Q3.6 -1.8 5 -2.8" stroke="#161210" stroke-width="0.9" fill="none" stroke-linecap="round"/>\n'
    else:
        s += f'    <path d="M2.2 -2.8 Q3.8 -3.8 5.2 -2.6 Q3.8 -1.8 2.2 -2.8 Z" fill="#e0b040" stroke="#161210" stroke-width="0.7"/>\n'
        s += f'    <circle cx="3.8" cy="-2.75" r="0.55" fill="#161210"/>\n'
    s += f'    <path d="{ear}" fill="{c["body"]}" stroke="{c["line"]}" stroke-width="1" stroke-linejoin="round"/>\n'
    s += f'    <path d="{ear}" transform="translate(0.6 0.6) scale(0.6)" fill="#d8b8a0" opacity="0.6"/>\n' if not ears_back else ""
    s += '  </g>\n'
    return s


def wolf_body(dy=0.0, stretch=0.0, crouch=False):
    c = WOLF
    y = lambda v: f(v + dy)
    x0, x1 = 15 - stretch, 47 + stretch
    top = 17.5 if not crouch else 19
    s = (f'  <path d="M{f(x0)} {y(24)} Q{f(x0)} {y(top)} {f(x0 + 7)} {y(top)} L{f(x1 - 8)} {y(top - 1.5)} Q{f(x1 + 1)} {y(top - 1.5)} {f(x1 + 1)} {y(25)} '
         f'Q{f(x1)} {y(31)} {f(x1 - 6)} {y(31.5)} Q{f((x0 + x1) / 2)} {y(29.5)} {f(x0 + 4)} {y(30)} Q{f(x0)} {y(29)} {f(x0)} {y(24)} Z" '
         f'fill="{c["body"]}" stroke="{c["line"]}" stroke-width="1.8" stroke-linejoin="round"/>\n')
    # тёмный «чепрак» на спине и светлое брюхо
    s += f'  <path d="M{f(x0 + 3)} {y(top + 1.5)} Q{f((x0 + x1) / 2)} {y(top - 1)} {f(x1 - 4)} {y(top + 0.5)} Q{f((x0 + x1) / 2)} {y(top + 5)} {f(x0 + 3)} {y(top + 1.5)} Z" fill="{c["back"]}" opacity="0.85"/>\n'
    s += f'  <path d="M{f(x0 + 6)} {y(29.2)} Q{f((x0 + x1) / 2)} {y(28)} {f(x1 - 5)} {y(30)}" stroke="{c["belly"]}" stroke-width="2" fill="none" stroke-linecap="round"/>\n'
    s += f'  <path d="M{f(x0 + 5)} {y(top + 0.6)} Q{f((x0 + x1) / 2)} {y(top - 1.8)} {f(x1 - 6)} {y(top - 0.2)}" stroke="{c["hl"]}" stroke-width="1.2" fill="none" stroke-linecap="round"/>\n'
    return s


def wolf_tail(d):
    c = WOLF
    return (f'  <path d="{d}" stroke="{c["line"]}" stroke-width="6.6" fill="none" stroke-linecap="round"/>\n'
            f'  <path d="{d}" stroke="{c["body"]}" stroke-width="4.6" fill="none" stroke-linecap="round"/>\n')


WOLF_POSES = {
    "stand": [(2, 0), (-3, 4), (-2, 0), (3, 4)],
    "walk_0": [(-14, 4), (18, -2), (18, -6), (-16, 10)],
    "walk_1": [(4, -40), (-2, 26), (-4, 0), (2, 4)],
    "walk_2": [(18, -6), (-16, 10), (-14, 4), (18, -2)],
}


def wolf(frame):
    c = WOLF
    g = WOLF_G
    out = ""
    if frame == "sleep":       # клубком, хвост укрывает нос
        out += shadow(33, 41, 19, 3.6)
        out += (f'  <path d="M14 34 Q14 24 26 23 Q40 22 46 28 Q51 33 47 38 Q40 41 28 41 Q14 41 14 34 Z" '
                f'fill="{c["body"]}" stroke="{c["line"]}" stroke-width="1.8" stroke-linejoin="round"/>\n')
        out += f'  <path d="M18 29 Q28 23.5 42 26" stroke="{c["back"]}" stroke-width="4" fill="none" stroke-linecap="round" opacity="0.85"/>\n'
        out += f'  <path d="M20 27 Q30 23 40 24.6" stroke="{c["hl"]}" stroke-width="1.2" fill="none" stroke-linecap="round"/>\n'
        out += wolf_head(39, 35, 6, sleeping=True, ears_back=True)
        out += wolf_tail("M16 37 Q22 42.5 36 41 Q44 40 50 37.5")
        out += f'  <path d="M44 38 Q48 37.6 50.5 37" stroke="{c["belly"]}" stroke-width="2.4" fill="none" stroke-linecap="round"/>\n'
        # клубок нарисован для земли y=42, опускаем на настоящую землю
        return f'  <g transform="translate(0 {f(g - 42)})">\n' + out + '  </g>\n'
    if frame == "hunt":        # прыжок-рывок: вытянулся, пасть открыта, уши прижаты
        out += shadow(33, g - 1, 22, 3.2, 0.24)
        out += leg((47, 24), 75, -20, 13, 2.6, c["dark"], c["line"], paw=True)
        out += leg((19, 24), -70, 10, 13, 2.6, c["dark"], c["line"], paw=True)
        out += wolf_tail("M15 21.5 Q8 20 3 21")
        out += neck_under("M44 22 Q50 20 53 19.5", 7, c["line"])
        out += wolf_body(dy=0, stretch=1.5)
        out += neck_over("M44 22 Q50 20 53 19.5", 7, c["body"])
        out += wolf_head(54, 20, 4, mouth=True, ears_back=True)
        out += leg((44, 26), 62, -30, 13, 2.9, c["body"], c["line"], paw=True)
        out += leg((21, 26), -58, 20, 13, 2.9, c["body"], c["line"], paw=True)
        return out
    legs = WOLF_POSES[frame]
    hips_far = [(45, 27), (19.5, 26)]
    hips_near = [(42, 28), (22.5, 27)]
    out += shadow(33, g - 1, 20, 3.4)
    for (sw, bd), hip in zip(legs[:2], hips_far):
        out += leg(hip, sw, bd, g - hip[1] - 1.5, 2.6, c["dark"], c["line"], paw=True)
    out += wolf_tail("M15.5 21 Q10 25 9.5 33" if frame == "stand" else "M15.5 21 Q9 23 7.5 30")
    out += neck_under("M43 23 Q49 18 51 14", 7.5, c["line"])
    out += wolf_body()
    out += neck_over("M43 23 Q49 18 51 14", 7.5, c["body"])
    out += wolf_head(52, 12.5, 6 if frame == "stand" else 14)
    for (sw, bd), hip in zip(legs[2:], hips_near):
        out += leg(hip, sw, bd, g - hip[1] - 1.5, 2.9, c["body"], c["line"], paw=True)
    return out


# ---------------------------------------------------------------- медведь
BEAR = dict(body="#6e4a2c", dark="#4c311c", belly="#8e6640", line="#2a180c", hl="#ab7f52", muzzle="#a88058")
BEAR_W, BEAR_H, BEAR_G = 84, 66, 56


def bear_head(x, y, angle, roar=False, sleeping=False):
    c = BEAR
    s = f'  <g transform="translate({f(x)} {f(y)}) rotate({f(angle)}) scale(1.2)">\n'
    s += f'    <circle cx="-3.5" cy="-6" r="2.6" fill="{c["dark"]}" stroke="{c["line"]}" stroke-width="1"/>\n'
    s += (f'    <path d="M-7 0 Q-7 -7 0 -7 Q6 -7 8 -3 L13 -1.5 Q15 0.5 13.5 3 L7 4.5 Q1 7 -4 5 Q-7 3.5 -7 0 Z" '
          f'fill="{c["body"]}" stroke="{c["line"]}" stroke-width="1.7" stroke-linejoin="round"/>\n')
    s += f'    <path d="M7 -2.6 L12.6 -1.2 Q14.4 0.6 13 2.6 L7 3.8 Z" fill="{c["muzzle"]}"/>\n'
    if roar:
        s += f'    <path d="M7 3 L13.5 4.2 L8.5 8 Z" fill="#7a2a24" stroke="{c["line"]}" stroke-width="1" stroke-linejoin="round"/>\n'
        s += f'    <path d="M12.2 3.8 L12.4 5.2" stroke="#f4ecd8" stroke-width="0.8"/>\n'
    s += f'    <ellipse cx="13.6" cy="-0.6" rx="1.4" ry="1.2" fill="#140c08"/>\n'
    if sleeping:
        s += f'    <path d="M2.4 -3.2 Q3.8 -2.4 5 -3.4" stroke="#140c08" stroke-width="0.9" fill="none" stroke-linecap="round"/>\n'
    else:
        s += f'    <circle cx="4" cy="-3.2" r="1" fill="#140c08"/><circle cx="4.2" cy="-3.5" r="0.35" fill="#f4ecd8"/>\n'
    s += f'    <circle cx="-1" cy="-6.6" r="2.6" fill="{c["body"]}" stroke="{c["line"]}" stroke-width="1"/>\n'
    s += f'    <circle cx="-1" cy="-6.6" r="1.1" fill="{c["dark"]}"/>\n'
    s += '  </g>\n'
    return s


def bear_body(dy=0.0):
    c = BEAR
    y = lambda v: f(v + dy)
    s = (f'  <path d="M16 {y(32)} Q14 {y(20)} 26 {y(18)} Q36 {y(14)} 46 {y(15)} Q56 {y(13)} 62 {y(22)} Q66 {y(30)} 62 {y(38)} '
         f'Q56 {y(43)} 44 {y(42)} L28 {y(42)} Q17 {y(42)} 16 {y(32)} Z" fill="{c["body"]}" stroke="{c["line"]}" stroke-width="2" stroke-linejoin="round"/>\n')
    # мех: светлая кромка холки и спины, тёмные пряди
    s += f'  <path d="M22 {y(21)} Q34 {y(15.5)} 47 {y(16.5)} Q55 {y(15)} 59 {y(20)}" stroke="{c["hl"]}" stroke-width="2" fill="none" stroke-linecap="round"/>\n'
    s += f'  <path d="M26 {y(40)} Q40 {y(43)} 54 {y(40.5)}" stroke="{c["dark"]}" stroke-width="2.4" fill="none" stroke-linecap="round"/>\n'
    s += (f'  <g stroke="{c["dark"]}" stroke-width="1.1" fill="none" stroke-linecap="round" opacity="0.8">'
          f'<path d="M30 {y(24)} q2 3 1 6"/><path d="M40 {y(22)} q2 3 1 6"/><path d="M50 {y(23)} q2 3 1 6"/><path d="M24 {y(30)} q2 3 1 5"/></g>\n')
    return s


BEAR_POSES = {
    "stand": [(2, 0), (-2, 0), (-1, 0), (2, 0)],
    "walk_0": [(-12, 4), (14, -4), (14, -4), (-12, 6)],
    "walk_1": [(4, -34), (-2, 20), (-3, 0), (2, 0)],
    "walk_2": [(14, -4), (-12, 6), (-12, 4), (14, -4)],
}


def bear(frame):
    c = BEAR
    g = BEAR_G
    out = ""
    if frame == "sleep":       # лежит на боку калачиком, морда на лапах
        out += shadow(42, g - 1, 27, 4.2)
        out += (f'  <path d="M14 46 Q12 32 28 30 Q44 27 56 33 Q64 38 62 46 Q58 54 42 54 Q16 55 14 46 Z" '
                f'fill="{c["body"]}" stroke="{c["line"]}" stroke-width="2" stroke-linejoin="round"/>\n')
        out += f'  <path d="M20 37 Q34 29.5 52 32" stroke="{c["hl"]}" stroke-width="2" fill="none" stroke-linecap="round"/>\n'
        out += (f'  <g stroke="{c["dark"]}" stroke-width="1.1" fill="none" stroke-linecap="round" opacity="0.8">'
                f'<path d="M30 36 q2 3 1 6"/><path d="M40 34 q2 3 1 6"/><path d="M22 42 q2 3 1 5"/></g>\n')
        out += f'  <path d="M50 51 Q58 52.5 66 51" stroke="{c["line"]}" stroke-width="6.6" fill="none" stroke-linecap="round"/>\n'
        out += f'  <path d="M50 51 Q58 52.5 66 51" stroke="{c["dark"]}" stroke-width="4.6" fill="none" stroke-linecap="round"/>\n'
        out += bear_head(58, 45.5, 6, sleeping=True)
        return out
    if frame == "hunt":        # встал на задние лапы и ревёт, передние лапы выставил вперёд
        out += shadow(42, g - 1, 18, 3.6)
        out += leg((38, 44), 10, -8, 12.5, 5.2, c["dark"], c["line"], paw=True)
        out += leg((51, 18), 88, -48, 17, 4.8, c["dark"], c["line"], paw=True)
        out += (f'  <path d="M30 46 Q24 34 30 21 Q36 9 46 9 Q55 10 55 22 Q55 36 49 46 Q40 51 30 46 Z" '
                f'fill="{c["body"]}" stroke="{c["line"]}" stroke-width="2" stroke-linejoin="round"/>\n')
        out += f'  <path d="M31 24 Q37 11 47 10.5" stroke="{c["hl"]}" stroke-width="2" fill="none" stroke-linecap="round"/>\n'
        out += f'  <path d="M47 20 Q53 29 49 42" stroke="{c["belly"]}" stroke-width="4" fill="none" stroke-linecap="round" opacity="0.8"/>\n'
        out += (f'  <g stroke="{c["dark"]}" stroke-width="1.1" fill="none" stroke-linecap="round" opacity="0.8">'
                f'<path d="M34 26 q2 3 1 6"/><path d="M38 36 q2 3 1 6"/></g>\n')
        out += bear_head(52, 6, -16, roar=True)
        out += leg((49, 22), 80, -45, 17, 5.2, c["body"], c["line"], paw=True)
        out += leg((33, 45), -8, 8, 11.5, 5.6, c["body"], c["line"], paw=True)
        return out
    legs = BEAR_POSES[frame]
    hips_far = [(57, 36), (24, 36)]
    hips_near = [(53, 37), (28, 37)]
    out += shadow(42, g - 1, 27, 4.2)
    for (sw, bd), hip in zip(legs[:2], hips_far):
        out += leg(hip, sw, bd, g - hip[1] - 2, 5.2, c["dark"], c["line"], paw=True)
    out += bear_body()
    out += bear_head(66, 29 if frame == "stand" else 31, 10 if frame == "stand" else 16)
    for (sw, bd), hip in zip(legs[2:], hips_near):
        out += leg(hip, sw, bd, g - hip[1] - 2, 5.8, c["body"], c["line"], paw=True)
    return out


# ---------------------------------------------------------------- значки для карты
def icon(kind):
    """Круглый пергаментный значок 72x72 (24x24 на экране). herd — стадо, pack — стая."""
    ring = {"herd": "#4f6e33", "pack": "#8a3424"}[kind]
    ink = "#3a2a1a"
    s = f'  <circle cx="37.5" cy="38.5" r="31" fill="{SHADOW}" opacity="0.35"/>\n'
    s += f'  <circle cx="36" cy="36" r="31" fill="#2e2418"/>\n'
    s += f'  <circle cx="36" cy="36" r="29" fill="{ring}"/>\n'
    s += f'  <circle cx="36" cy="36" r="24.5" fill="#f1e4c2" stroke="#2e2418" stroke-width="1.2"/>\n'
    s += f'  <path d="M15 30 Q24 16 40 13.5" stroke="#fff8e4" stroke-width="2.4" fill="none" stroke-linecap="round" opacity="0.8"/>\n'
    if kind == "herd":
        figs = [(32.5, 56, 1.08, ink)]
        draw = _deer_silhouette
    else:
        figs = [(36.5, 51, 1.2, ink)]
        draw = _wolf_silhouette
    for (x, y, k, col) in figs:
        s += f'  <g transform="translate({f(x)} {f(y)}) scale({f(k)})">{draw(col)}</g>\n'
    return s


def _deer_silhouette(col):
    # олень в профиль из простых фигур, точка (0,0) — земля под серединой
    return (f'<g fill="{col}" stroke="{col}" stroke-linecap="round">'
            f'<ellipse cx="0" cy="-14" rx="11" ry="5" stroke="none"/>'
            f'<path d="M-8 -12 L-9 0 M-5 -12 L-5 0 M6 -12 L6.5 0 M9 -12 L9.5 0" stroke-width="2.1" fill="none"/>'
            f'<path d="M7.5 -15 L12 -25" stroke-width="4.6" fill="none"/>'
            f'<ellipse cx="15" cy="-25.5" rx="4.2" ry="2.4" transform="rotate(18 15 -25.5)" stroke="none"/>'
            f'<path d="M11.6 -27 L9 -30 L12.6 -28.4 Z" stroke-width="1"/>'
            f'<path d="M12.5 -27.5 Q10.5 -34 5.5 -37 M10.6 -32 L13.6 -36 M8.2 -35.2 L8.8 -39.5" stroke-width="1.6" fill="none"/>'
            f'<path d="M-10.5 -16.5 L-12.5 -14" stroke-width="2" fill="none"/></g>')


def _wolf_silhouette(col):
    return (f'<g fill="{col}" stroke="{col}" stroke-linecap="round" stroke-linejoin="round">'
            f'<ellipse cx="0" cy="-12" rx="11" ry="4.4" stroke="none"/>'
            f'<path d="M-8 -10 L-9 0 M-5 -10 L-4.5 0 M6 -10 L6 0 M9 -10 L9.8 0" stroke-width="2.1" fill="none"/>'
            f'<path d="M7 -13 L11 -18.5" stroke-width="5.4" fill="none"/>'
            f'<path d="M8.5 -21 L18.5 -18.2 L17.5 -16.2 L10 -15.5 Z" stroke-width="1.2"/>'
            f'<path d="M9.4 -19.5 L10 -25 L12.8 -20.2 Z" stroke-width="1"/>'
            f'<path d="M-10 -13.5 Q-16.5 -12.5 -18.5 -5.5" stroke-width="3.4" fill="none"/></g>')


# ---------------------------------------------------------------- сборка
# имя, функция, размер SVG, сдвиг рисунка, x точки привязки (до сдвига), земля (до сдвига), увеличение, название, кадры
SPECS = [
    ("deer", deer, DEER_W, DEER_H, (0, 14), 39, DEER_G, 1.0, "Благородный олень", ["stand", "walk_0", "walk_1", "walk_2", "eat", "sleep"]),
    ("hare", hare, HARE_W, HARE_H, (0, 3), 18, HARE_G, HARE_K, "Заяц-русак", ["stand", "walk_0", "walk_1", "eat", "sleep"]),
    ("wolf", wolf, WOLF_W, WOLF_H, (0, 5), 33, WOLF_G, 1.0, "Волк", ["stand", "walk_0", "walk_1", "walk_2", "hunt", "sleep"]),
    ("bear", bear, BEAR_W, BEAR_H, (0, 7), 42, BEAR_G, 1.0, "Бурый медведь", ["stand", "walk_0", "walk_1", "walk_2", "hunt", "sleep"]),
]

FRAME_NAMES = {"stand": "стоит", "walk_0": "идёт, кадр 0", "walk_1": "идёт, кадр 1", "walk_2": "идёт, кадр 2",
               "eat": "ест траву", "hunt": "охотится", "sleep": "лежит, спит"}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn, w, h, pad, ax, g, k, title, frames in SPECS:
        anchor = f"({f((ax + pad[0]) * k)}, {f((g + pad[1]) * k)})"
        print(f"{name}: SVG {w}x{h}, экран {w / 3:.0f}x{h / 3:.0f}, привязка {anchor}")
        for fr in frames:
            comment = (f"{title}: {FRAME_NAMES[fr]}. Смотрит вправо (влево — отражай по x). "
                       f"Экранный размер {w // 3}x{h // 3}. Основание — {anchor}. Сгенерировано tools/gen_animals.py.")
            with open(os.path.join(OUT, f"{name}_{fr}.svg"), "w") as fh:
                fh.write(svg(w, h, comment, fn(fr), pad, k))
    for kind, title in [("herd", "Значок карты: стадо травоядных"), ("pack", "Значок карты: стая хищников")]:
        with open(os.path.join(OUT, f"map_{kind}.svg"), "w") as fh:
            fh.write(svg(72, 72, f"{title}. Экранный размер 24x24, точка привязки — центр (36, 36). Сгенерировано tools/gen_animals.py.", icon(kind)))
    print("Новые SVG? Выполни `godot --headless --import` и закоммить *.svg.import вместе с uid.")


if __name__ == "__main__":
    main()
