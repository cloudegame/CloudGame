#!/usr/bin/env python3
"""Генератор иконок интерфейса (задача #33, художник). Запуск: python3 tools/gen_ui_icons.py

Пишет SVG в assets/ui/icons/<группа>/. Рисунок в квадрате 48×48 (viewBox), файл 96×96 px — вдвое крупнее
самого большого размера на экране (48 px), чтобы иконка была чёткой и при уменьшении до 20–32 px.

Группы и рамки (одна рамка — одна смысловая группа, отличаются с первого взгляда):
  tech/      технологии: круглый медальон, пергамент, бурая оправа;
  era/       эпохи: табличка со скруглёнными углами, охристая (золотистая) оправа;
  disaster/  катаклизмы: ромб, тёмно-красная оправа;
  stat/      значки строк карточек: только чернильный рисунок без рамки (цвет можно менять modulate);
  control/   кнопки на деревянных досках: светлый рисунок с тёмной обводкой.
Свет сверху-слева: светлый блик слева-сверху, тень справа-снизу (docs/art-style.md).
"""

import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui", "icons")

INK = "#3b2a1a"
PAPER = "#ead9b0"
PAPER_LIGHT = "#f4e8c8"
WOOD = "#6b4a32"
OCHRE = "#a8792a"
OCHRE_LIGHT = "#d9a948"
BLOOD = "#8b2e1f"
COPPER = "#c0703a"
COPPER_LIGHT = "#e79a5c"
GREEN = "#5b7f3a"
STRAW = "#d8b65a"
TERRACOTTA = "#b5583a"
SKY = "#6f98b0"
SKY_DARK = "#4f7488"  # плавники рыбы
FISH = "#8fb0bc"  # серебристо-голубая рыба
THATCH = "#b8924e"  # ветки и сухая трава на шалаше
HIDE = "#b9875a"  # выделанная шкура
HIDE_LIGHT = "#dcb486"  # мездра светлее к середине
FLEECE = "#f6efdf"  # руно овцы
# Руно овцы — облачко из кругов (x, y, r): сначала чёрные круги, поверх — светлые на 1.2 меньше, остаётся
# только внешний контур.
FLEECE_OUT = ((16.4, 25.6, 4.2), (21, 23.4, 4.6), (26, 24.4, 4.2), (29, 27.6, 3.6), (25, 30, 4), (19.6, 30, 4))
SW = 2.0  # толщина чернильной линии рисунка (в единицах viewBox 48)


def svg(body, comment):
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 48 48">\n'
        f"<!-- {comment} -->\n{body}\n</svg>\n"
    )


def stroke(color=INK, width=SW):
    return f'stroke="{color}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"'


# ------------------------------------------------------------------ рамки


def frame_tech(inner):
    return (
        '<circle cx="25" cy="25.5" r="21" fill="#000" opacity="0.25"/>'  # тень вправо-вниз
        f'<circle cx="24" cy="24" r="21" fill="{PAPER}" stroke="{WOOD}" stroke-width="3"/>'
        f'<circle cx="24" cy="24" r="17.5" fill="none" stroke="{WOOD}" stroke-width="0.8" opacity="0.6"/>'
        f'<path d="M9 18 A16 16 0 0 1 18 8.5" fill="none" stroke="{PAPER_LIGHT}" stroke-width="2" '
        'stroke-linecap="round" opacity="0.9"/>' + inner
    )


def frame_era(inner):
    return (
        '<rect x="4.5" y="5" width="41" height="41" rx="8" fill="#000" opacity="0.25"/>'
        f'<rect x="3.5" y="3.5" width="41" height="41" rx="8" fill="{PAPER}" stroke="{OCHRE}" stroke-width="3"/>'
        f'<rect x="7" y="7" width="34" height="34" rx="5" fill="none" stroke="{OCHRE}" stroke-width="0.8" opacity="0.7"/>'
        f'<path d="M7.5 16 V11 A4 4 0 0 1 11.5 7 H17" fill="none" stroke="{OCHRE_LIGHT}" stroke-width="1.6" '
        'stroke-linecap="round"/>' + inner
    )


def frame_disaster(inner):
    return (
        '<path d="M25 3.5 L46 25 L25 46.5 L4 25 Z" fill="#000" opacity="0.25"/>'
        f'<path d="M24 2.5 L45 24 L24 45.5 L3 24 Z" fill="{PAPER}" stroke="{BLOOD}" stroke-width="3" '
        'stroke-linejoin="round"/>'
        f'<path d="M24 7 L40.5 24 L24 41 L7.5 24 Z" fill="none" stroke="{BLOOD}" stroke-width="0.8" opacity="0.6"/>'
        + inner
    )


def control(inner):
    """Светлый рисунок для деревянной кнопки: под ним тёмная подложка-обводка (читается на дереве)."""
    return inner.replace("CLR", "#2a1a10").replace("SWW", "7") + inner.replace("CLR", PAPER_LIGHT).replace(
        "SWW", "3.6"
    )


# ------------------------------------------------------------------ технологии

TECH = {
    "fire": (
        "Огонь: пламя над скрещёнными поленьями",
        f'<path d="M14 35 L34 29 M14 29 L34 35" {stroke(WOOD, 4)}/>'
        f'<path d="M24 11 C27 16 32 18 31 25 C30.5 30 27 32 24 32 C20 32 17 29.5 17 25.5 C17 21 21 19.5 21 15 '
        f'C22.5 16.5 23 18 22.8 20 C24.5 18 25 14.5 24 11 Z" fill="#e0722e" {stroke(INK, 1.4)}/>'
        '<path d="M24 20 C26 23 28 25 27 28 C26.3 30 25 30.8 24 30.8 C22 30.8 20.8 29.4 20.8 27.4 '
        'C20.8 25 23 24 24 20 Z" fill="#f6c04a"/>',
    ),
    "gathering": (
        "Собирательство: плетёная корзина с ягодами и листом",
        f'<path d="M12.5 24 H35.5 L33 36 Q32.5 38 30.5 38 H17.5 Q15.5 38 15 36 Z" fill="{STRAW}" {stroke(INK, 1.6)}/>'
        f'<path d="M14 28.5 H34 M14.8 33 H33.2 M19 24 L20 38 M24 24 V38 M29 24 L28 38" {stroke("#8a6a2a", 1.1)}/>'
        f'<path d="M16 24 Q24 10 32 24" fill="none" {stroke(INK, 1.8)}/>'
        f'<path d="M26 22 C27 15 33 13 36 14 C35 19 31 22 26 22 Z" fill="{GREEN}" {stroke(INK, 1.2)}/>'
        f'<circle cx="18.5" cy="21.5" r="2.6" fill="#b8323a" {stroke(INK, 1.1)}/>'
        f'<circle cx="22.8" cy="20" r="2.6" fill="#c63e45" {stroke(INK, 1.1)}/>'
        f'<circle cx="21" cy="23.6" r="2.4" fill="#a32a33" {stroke(INK, 1.1)}/>',
    ),
    "hunting": (
        "Охота: копьё с кремнёвым наконечником и лук",
        f'<path d="M14 34 Q12 22 22 13" fill="none" {stroke(WOOD, 2.6)}/>'
        f'<path d="M14 34 L22 13" {stroke("#e9dcc0", 0.9)}/>'
        f'<path d="M13 36 L31 17" {stroke(WOOD, 2.6)}/>'
        f'<path d="M31 17 L30 12 L37 10 L35 17 Z" fill="#8f8b84" {stroke(INK, 1.3)}/>'
        f'<path d="M15 31.5 L18.5 32.5 M16.5 29.8 L20 30.8" {stroke("#b5452f", 1.6)}/>',
    ),
    "farming": (
        "Земледелие: колос над бороздами",
        f'<path d="M10 37 Q24 33 38 37 M12 32.5 Q24 29.5 36 32.5" fill="none" {stroke(WOOD, 1.8)}/>'
        f'<path d="M24 34 V14" {stroke("#8a6a2a", 1.8)}/>'
        + "".join(
            f'<ellipse cx="{24 + side * 3.2}" cy="{y}" rx="2.2" ry="3.6" transform="rotate({side * 28} '
            f'{24 + side * 3.2} {y})" fill="{STRAW}" {stroke(INK, 1.1)}/>'
            for y in (16, 21, 26)
            for side in (-1, 1)
        )
        + f'<ellipse cx="24" cy="12" rx="2" ry="3.4" fill="{STRAW}" {stroke(INK, 1.1)}/>',
    ),
    "fishing": (
        "Рыболовство: рыба выпрыгивает из волн",
        f'<path d="M10.5 33.5 Q14 31 17.5 33.5 T24.5 33.5 T31.5 33.5 T37.5 33.5" fill="none" {stroke(SKY, 1.8)}/>'
        f'<path d="M14 37.5 Q17 35.5 20 37.5 T26 37.5 T32 37.5" fill="none" {stroke(SKY, 1.3)} opacity="0.75"/>'
        '<g transform="rotate(-20 23 22)">'
        f'<path d="M20 17.4 L22.4 13.4 L26.6 16.8 Z" fill="{SKY_DARK}" {stroke(INK, 1.1)}/>'
        f'<path d="M16 22 L10 16.6 L11.8 22 L10 27.4 Z" fill="{SKY_DARK}" {stroke(INK, 1.2)}/>'
        f'<path d="M34 22 C30 16.4 20.5 16 15.5 22 C20.5 28 30 27.6 34 22 Z" fill="{FISH}" {stroke(INK, 1.4)}/>'
        f'<path d="M31 23.6 C27 26.2 20.5 26.2 17.6 23.8" fill="none" {stroke("#dde7e6", 1.3)}/>'
        f'<path d="M27 18.8 Q25.4 22 27 25.2" fill="none" {stroke(INK, 1)}/>'
        f'<circle cx="30.2" cy="20.6" r="1.15" fill="{INK}"/>'
        "</g>",
    ),
    "shelters": (
        "Шалаши: шалаш из жердей, крытый ветками",
        f'<path d="M10 36 H38" {stroke(WOOD, 1.8)}/>'
        f'<path d="M12.5 36 L24 14 L35.5 36 Z" fill="{THATCH}" {stroke(INK, 1.6)}/>'
        '<path d="M24 14 L35.5 36 H29.5 Z" fill="#000" opacity="0.14"/>'
        f'<path d="M19.8 23.6 L22.6 19.8 M17.4 28.8 L21.2 24 M15.2 34 L19.4 28.6 M28.2 23.6 L25.4 19.8 '
        f'M30.6 28.8 L26.8 24 M32.8 34 L28.6 28.6" {stroke("#8a6a2a", 1.1)}/>'
        f'<path d="M20 36 Q24 25 28 36 Z" fill="#4a3322" {stroke(INK, 1.3)}/>'
        f'<path d="M24.6 15.2 L21.4 9.2 M23.4 15.2 L26.6 9.2" {stroke(WOOD, 2.2)}/>',
    ),
    "hides": (
        "Обработка шкур: шкура, растянутая на раме из жердей",
        f'<path d="M13 12.5 V36.5 M35 12.5 V36.5 M11.5 14 H36.5 M11.5 35 H36.5" {stroke(WOOD, 2.4)}/>'
        f'<path d="M15 15.8 L13 14 M33 15.8 L35 14 M15 32.2 L13 35 M33 32.2 L35 35 M17 24 H13 M31 24 H35 '
        f'M24 34 V35" {stroke(INK, 0.9)}/>'
        '<path d="M22 16.2 L24 14.6 L26 16.2 C28 16.6 29.5 17.5 30.5 17.2 L33 15.8 L32 18.8 C30.8 20.5 30.8 22 '
        '31 24 C31.2 26 30.8 27.6 32 29.2 L33 32.2 L30.5 30.8 C29 30.4 27.5 31.4 26 31.8 L24 34 L22 31.8 '
        'C20.5 31.4 19 30.4 17.5 30.8 L15 32.2 L16 29.2 C17.2 27.6 16.8 26 17 24 C17.2 22 17.2 20.5 16 18.8 '
        f'L15 15.8 L17.5 17.2 C18.5 17.5 20 16.6 22 16.2 Z" fill="{HIDE}" {stroke(INK, 1.4)}/>'
        f'<ellipse cx="23.4" cy="23.6" rx="4.2" ry="5.6" fill="{HIDE_LIGHT}" opacity="0.85"/>'
        '<path d="M29.4 20.4 C29.8 23 29.8 25.6 29.4 28" fill="none" stroke="#000" stroke-width="1.4" '
        'stroke-linecap="round" opacity="0.15"/>',
    ),
    "herding": (
        "Скотоводство: овца и пастуший посох",
        f'<path d="M32.5 37 V16.5 C32.5 11.2 26.4 11.2 26.4 15.4" fill="none" {stroke(WOOD, 2.4)}/>'
        f'<path d="M17.5 31 V36.6 M21.5 32 V37.2 M25.5 31.5 V36.8 M28.5 30.5 V35.8" {stroke(INK, 1.8)}/>'
        + "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{INK}"/>' for x, y, r in FLEECE_OUT)
        + "".join(f'<circle cx="{x}" cy="{y}" r="{r - 1.2}" fill="{FLEECE}"/>' for x, y, r in FLEECE_OUT)
        + '<path d="M29.6 26 C30.4 28.4 28.6 31 26 31.6 C24 33 21 32.8 19.6 31.6" fill="none" stroke="#000" '
        'stroke-width="1.6" stroke-linecap="round" opacity="0.13"/>'
        f'<ellipse cx="12.8" cy="24.6" rx="3" ry="3.9" transform="rotate(-25 12.8 24.6)" fill="#4a3a2e" '
        f'{stroke(INK, 1.1)}/>'
        f'<path d="M14.6 21.6 L17.6 20.6" {stroke(INK, 1.6)}/>'
        '<circle cx="12.4" cy="23.6" r="0.7" fill="#f4e8c8"/>',
    ),
    "pottery": (
        "Гончарство: глиняный горшок с узором",
        f'<path d="M18 12 H30 L29 16 C35 19 36 25 35 30 C34 35 30 38 24 38 C18 38 14 35 13 30 '
        f'C12 25 13 19 19 16 Z" fill="{TERRACOTTA}" {stroke(INK, 1.6)}/>'
        f'<path d="M14 24.5 H34" {stroke("#e8c3a0", 1.4)}/>'
        f'<path d="M15 28.5 L17.5 26 L20 28.5 L22.5 26 L25 28.5 L27.5 26 L30 28.5 L32.5 26 L33.5 27" '
        f'fill="none" {stroke("#e8c3a0", 1.1)}/>'
        '<path d="M17 19.5 C16 22 15.6 25 16.2 27" fill="none" stroke="#e48a66" stroke-width="1.6" '
        'stroke-linecap="round"/>',
    ),
    "copper": (
        "Медь: медный топор на рукояти",
        f'<path d="M15 38 L30 15" {stroke(WOOD, 3.2)}/>'
        f'<path d="M24 14 C27 9 33 8 37 11 L33.5 15.5 C35 18 35.5 21 34.5 24 C30 23 27.5 20.5 26.5 17.5 Z" '
        f'fill="{COPPER}" {stroke(INK, 1.4)}/>'
        f'<path d="M30 11 C32.5 10.2 34.5 10.6 35.6 11.4" fill="none" {stroke(COPPER_LIGHT, 1.3)}/>'
        f'<path d="M24.5 17.5 L28 20" {stroke(INK, 1.6)}/>',
    ),
}

# ------------------------------------------------------------------ эпохи (первые эпохи 0.1, docs/vision.md §6)


def figure(cx, top, h, fill):
    """Человечек: голова и тело-трапеция (h — рост)."""
    r = h * 0.16
    return (
        f'<circle cx="{cx}" cy="{top + r}" r="{r}" fill="{fill}" {stroke(INK, 1.1)}/>'
        f'<path d="M{cx - h * 0.2} {top + h} L{cx - h * 0.12} {top + 2.3 * r} H{cx + h * 0.12} '
        f'L{cx + h * 0.2} {top + h} Z" fill="{fill}" {stroke(INK, 1.1)}/>'
    )


ERA = {
    "clan": (
        "Родовая община: род у костра",
        figure(15, 14, 20, "#c99a74") + figure(33, 14, 20, "#c99a74") + figure(24, 22, 13, "#e8c3a0")
        + f'<path d="M18 39 L30 36 M18 36 L30 39" {stroke(WOOD, 2)}/>'
        '<path d="M24 31 C26 33 26.5 35 25 36.5 H23 C21.5 35 22 33 24 31 Z" fill="#e0722e"/>',
    ),
    "tribe": (
        "Племя: тотемный столб",
        f'<path d="M20 12 H28 V40 H20 Z" fill="#8a5a3b" {stroke(INK, 1.5)}/>'
        f'<path d="M20 12 L12 10 L16 16 L20 16 M28 12 L36 10 L32 16 L28 16" fill="{OCHRE_LIGHT}" {stroke(INK, 1.3)}/>'
        f'<circle cx="22" cy="18" r="1.3" fill="{INK}"/><circle cx="26" cy="18" r="1.3" fill="{INK}"/>'
        f'<path d="M22 22 H26" {stroke(INK, 1.4)}/>'
        f'<path d="M20 26 H28 M20 33 H28" {stroke(INK, 1.2)}/>'
        f'<path d="M22 29.5 L24 27.5 L26 29.5 M22 37 L24 35 L26 37" fill="none" {stroke("#b5452f", 1.3)}/>',
    ),
    "first_farmers": (
        "Первые земледельцы: хижина под соломенной крышей и колос",
        f'<path d="M11 24 L21 12 L31 24 Z" fill="{STRAW}" {stroke(INK, 1.5)}/>'
        f'<path d="M14 21 L21 14 M17 23 L22 17 M21 24 L25 19" {stroke("#9a7a32", 1)}/>'
        f'<path d="M13.5 24 H28.5 V37 H13.5 Z" fill="#8a5a3b" {stroke(INK, 1.5)}/>'
        f'<path d="M19 37 V30 H23 V37" fill="#3a2618" {stroke(INK, 1.2)}/>'
        f'<path d="M35 38 V20" {stroke("#8a6a2a", 1.5)}/>'
        + "".join(
            f'<ellipse cx="{35 + s * 2.4}" cy="{y}" rx="1.6" ry="2.7" transform="rotate({s * 28} {35 + s * 2.4} {y})" '
            f'fill="{STRAW}" {stroke(INK, 0.9)}/>'
            for y in (21, 25.5)
            for s in (-1, 1)
        ),
    ),
    "copper_age": (
        "Медный век: тигель с расплавленной медью",
        f'<path d="M12 22 H36 L33 34 Q32 38 28 38 H20 Q16 38 15 34 Z" fill="#7d736a" {stroke(INK, 1.6)}/>'
        f'<ellipse cx="24" cy="22" rx="12" ry="3" fill="{COPPER_LIGHT}" {stroke(INK, 1.4)}/>'
        '<ellipse cx="22" cy="21.6" rx="6" ry="1.2" fill="#ffd27a"/>'
        f'<path d="M36 21 C39 20 40 17 39 13" fill="none" {stroke(COPPER, 2.6)}/>'
        f'<path d="M18 29 L30 29" {stroke("#9a918a", 1.2)}/>'
        f'<path d="M21 14 Q20 11 22 9 M27 15 Q26 12 28 10" fill="none" {stroke("#9a918a", 1.3)}/>',
    ),
}

# ------------------------------------------------------------------ катаклизмы

DISASTER = {
    "drought": (
        "Засуха: палящее солнце над растрескавшейся землёй",
        f'<circle cx="24" cy="18" r="5.5" fill="#f2b23a" {stroke(INK, 1.3)}/>'
        + "".join(
            f'<path d="M{24 + 8 * c} {18 + 8 * s} L{24 + 10.5 * c} {18 + 10.5 * s}" {stroke("#d0851e", 1.6)}/>'
            for c, s in ((1, 0), (-1, 0), (0, -1), (0.7, -0.7), (-0.7, -0.7), (0.7, 0.7), (-0.7, 0.7))
        )
        + f'<path d="M12 30 H36 L30 37 H18 Z" fill="#b88a52" {stroke(INK, 1.3)}/>'
        f'<path d="M18 30 L20 33 L18.5 36 M25 30 L24 33 L26.5 35 M31 30 L29.5 32.5 L31 34.5" fill="none" '
        f'{stroke(INK, 1)}/>',
    ),
    "cold_winter": (
        "Холодная зима: снежинка",
        "".join(
            f'<g transform="rotate({a} 24 24)"><path d="M24 11 V37" {stroke("#3f6f8f", 2.2)}/>'
            f'<path d="M20.5 13.5 L24 17 L27.5 13.5 M20.5 34.5 L24 31 L27.5 34.5" fill="none" {stroke("#3f6f8f", 1.6)}/></g>'
            for a in (0, 60, 120)
        )
        + f'<circle cx="24" cy="24" r="2.4" fill="#e8f2f8" {stroke("#3f6f8f", 1.2)}/>',
    ),
}

# ------------------------------------------------------------------ значки строк карточек (один цвет — чернила)

S = stroke(INK, 2.4)
STAT = {
    "capital": (
        "Столица: крепостная башня с флажком",
        f'<path d="M14 40 V20 H18 V16 H22 V20 H26 V16 H30 V20 H34 V40 Z" fill="none" {S}/>'
        f'<path d="M21 40 V32 Q24 28 27 32 V40" fill="none" {S}/><path d="M24 16 V7 L31 9.5 L24 12" fill="none" {S}/>',
    ),
    "leader": (
        "Лидер: голова с венцом",
        f'<circle cx="24" cy="22" r="7" fill="none" {S}/>'
        f'<path d="M12 41 C12 33 17 30 24 30 C31 30 36 33 36 41" fill="none" {S}/>'
        f'<path d="M16.5 15 L18 9 L21 13 L24 8 L27 13 L30 9 L31.5 15" fill="none" {S}/>',
    ),
    "culture": (
        "Культура: спиральный орнамент",
        f'<g transform="translate(24 24) scale(1.45) translate(-24 -24)">'
        f'<path d="M24 24 C24 21.5 27 21.5 27 24 C27 27.5 21 27.5 21 23 C21 17.5 30 17.5 30 24 '
        f'C30 31 18 31 18 23 C18 14 33 14 33.5 23 C34 33 15 34 14.5 24" fill="none" {stroke(INK, 1.7)}/></g>',
    ),
    "religion": (
        "Религия: солнечный знак в круге (знак любой веры, без отсылки к реальной)",
        f'<circle cx="24" cy="24" r="15" fill="none" {S}/><circle cx="24" cy="24" r="4.5" fill="none" {S}/>'
        + "".join(
            f'<path d="M24 {24 - 8} V{24 - 12}" transform="rotate({a} 24 24)" {S}/>'
            for a in range(0, 360, 45)
        ),
    ),
    "population": (
        "Население: двое людей",
        f'<circle cx="18" cy="17" r="5" fill="none" {S}/><path d="M9 38 C9 29 13 26 18 26 C23 26 27 29 27 38" fill="none" {S}/>'
        f'<circle cx="31" cy="19" r="4.2" fill="none" {S}/><path d="M29 27.5 C35 27 39 30 39 38 H31" fill="none" {S}/>',
    ),
    "settlement": (
        "Поселение: изба",
        f'<path d="M9 23 L24 11 L39 23" fill="none" {S}/><path d="M13 20 V38 H35 V20" fill="none" {S}/>'
        f'<path d="M20 38 V29 H28 V38" fill="none" {S}/><path d="M31 15 V9 H35 V18" fill="none" {S}/>',
    ),
    "river": (
        "Река: волны",
        "".join(
            f'<path d="M8 {y} Q12 {y - 4} 16 {y} T24 {y} T32 {y} T40 {y}" fill="none" {S}/>' for y in (16, 25, 34)
        ),
    ),
    "lake": (
        "Озеро: гладь с камышом",
        f'<ellipse cx="22" cy="30" rx="14" ry="7" fill="none" {S}/><path d="M15 30 H23 M20 33.5 H28" {stroke(INK, 1.6)}/>'
        f'<path d="M36 30 V12 M40 31 V16" {S}/><path d="M36 12 V18 M40 16 V21" {stroke(INK, 4)}/>',
    ),
    "mountain": (
        "Гора: вершины со снежной шапкой",
        f'<path d="M5 38 L19 14 L27 27 L32 20 L43 38 Z" fill="none" {S}/>'
        f'<path d="M13.5 23.5 L19 14 L24.5 23.5 L21.5 21.5 L19 24 L16.5 21.5 Z" fill="{INK}" {stroke(INK, 1.2)}/>',
    ),
    "forest": (
        "Лес: ель и лиственное дерево",
        f'<path d="M17 40 V34 M17 9 L10 21 H14 L8 31 H26 L20 21 H24 Z" fill="none" {S}/>'
        f'<circle cx="32" cy="24" r="7.5" fill="none" {S}/><path d="M32 31.5 V40 M28 40 H36" {S}/>',
    ),
    "animals": (
        "Животные: след копыта и лапы",
        f'<path d="M12 12 C9 16 10 22 14 23 C16 20 16 15 12 12 Z M20 12 C23 16 22 22 18 23 C16 20 16 15 20 12 Z" '
        f'fill="none" {stroke(INK, 2)}/>'
        f'<ellipse cx="32" cy="34" rx="5" ry="4" fill="none" {stroke(INK, 2)}/>'
        + "".join(f'<circle cx="{x}" cy="{y}" r="2" fill="none" {stroke(INK, 1.8)}/>' for x, y in ((26, 27), (30.5, 24.5), (35.5, 24.5), (40, 27))),
    ),
    "biome": (
        "Природная зона: лист",
        f'<path d="M10 38 C10 20 22 10 39 9 C39 27 28 38 10 38 Z" fill="none" {S}/>'
        f'<path d="M10 38 L30 18 M18 30 H25 M22 26 V19" fill="none" {stroke(INK, 1.8)}/>',
    ),
    "chronicle": (
        "Летопись: свиток",
        f'<path d="M13 10 H33 C36 10 36 15 33 15 V36 C33 40 29 40 29 36 V33 H11 V35 C11 39 15 39 17 38 H31" fill="none" {S}/>'
        f'<path d="M13 10 C10 10 10 15 13 15 H17 V33" fill="none" {S}/>'
        f'<path d="M21 19 H29 M21 23 H29 M21 27 H26" {stroke(INK, 1.6)}/>',
    ),
    "name_origin": (
        "Происхождение названия: перо",
        f'<path d="M12 38 C16 26 24 14 38 9 C36 22 28 31 16 34" fill="none" {S}/>'
        f'<path d="M12 38 L27 21 M20 30 L27 29 M24 25 L31 23" fill="none" {stroke(INK, 1.6)}/>',
    ),
    "founded": (
        "Основание: камень-веха",
        f'<path d="M14 40 L16 16 Q24 8 32 16 L34 40 Z" fill="none" {S}/><path d="M10 40 H38" {S}/>'
        f'<path d="M20 22 H28 M20 27 H28" {stroke(INK, 1.6)}/>',
    ),
}

# ------------------------------------------------------------------ кнопки (на дереве)

CONTROL = {
    "pause": ("Пауза", '<path d="M18 13 V35 M30 13 V35" stroke="CLR" stroke-width="SWW" stroke-linecap="round"/>' * 1),
    "speed1": (
        "Скорость 1×: один треугольник",
        '<path d="M17 12 L35 24 L17 36 Z" fill="CLR" stroke="CLR" stroke-width="SWW" stroke-linejoin="round"/>',
    ),
    "speed2": (
        "Скорость 2×: два треугольника",
        '<path d="M9 13 L24 24 L9 35 Z M24 13 L39 24 L24 35 Z" fill="CLR" stroke="CLR" stroke-width="SWW" '
        'stroke-linejoin="round"/>',
    ),
    "speed5": (
        "Скорость 5×: три треугольника",
        '<path d="M5 14 L17 24 L5 34 Z M18 14 L30 24 L18 34 Z M31 14 L43 24 L31 34 Z" fill="CLR" stroke="CLR" '
        'stroke-width="SWW" stroke-linejoin="round"/>',
    ),
    "map_nature": (
        "Карта: природа (дерево и холм)",
        '<path d="M5 38 Q16 26 26 32 Q34 27 43 38 Z" fill="CLR" stroke="CLR" stroke-width="SWW" stroke-linejoin="round"/>'
        '<path d="M18 31 V25 M18 6 L12 15 H15 L10 23 H26 L21 15 H24 Z" fill="CLR" stroke="CLR" stroke-width="SWW" '
        'stroke-linejoin="round" stroke-linecap="round"/>',
    ),
    "map_politics": (
        "Карта: политика (флаг на древке)",
        '<path d="M12 41 V7" stroke="CLR" stroke-width="SWW" stroke-linecap="round"/>'
        '<path d="M12 9 C20 5 26 13 37 9 V25 C26 29 20 21 12 25 Z" fill="CLR" stroke="CLR" stroke-width="SWW" '
        'stroke-linejoin="round"/>',
    ),
    "close": (
        "Закрыть карточку",
        '<path d="M14 14 L34 34 M34 14 L14 34" stroke="CLR" stroke-width="SWW" stroke-linecap="round"/>',
    ),
}


def write(group, name, comment, body):
    folder = os.path.join(ROOT, group)
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, name + ".svg"), "w", encoding="utf-8") as f:
        f.write(svg(body, comment))


def main():
    for name, (comment, inner) in TECH.items():
        write("tech", name, comment, frame_tech(inner))
    for name, (comment, inner) in ERA.items():
        write("era", name, comment, frame_era(inner))
    for name, (comment, inner) in DISASTER.items():
        write("disaster", name, comment, frame_disaster(inner))
    for name, (comment, inner) in STAT.items():
        write("stat", name, comment, inner)
    for name, (comment, inner) in CONTROL.items():
        # Пауза и крестик — линии: в тёмной подложке толще, поэтому тот же приём, что у заливок.
        write("control", name, comment, control(inner))
    total = len(TECH) + len(ERA) + len(DISASTER) + len(STAT) + len(CONTROL)
    print("иконок:", total)


if __name__ == "__main__":
    main()
