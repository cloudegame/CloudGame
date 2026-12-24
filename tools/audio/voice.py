"""Синтез человеческих голосов и звуков скота (формантный синтез, numpy + scipy).

Речь здесь нарочно неразборчива: случайные слоги из гласных и согласных, как гул разговора
у соседнего костра. Источник — импульсы голосовых связок с меняющейся высотой тона,
фильтр — три форманты гласной (резонаторы), между слогами — шумы согласных.
"""

import math

import numpy as np
from scipy.signal import lfilter

from synth import SR, filter_circular

# Форманты гласных (F1, F2, F3), Гц — для взрослого мужского голоса.
VOWELS = {
    "a": (750, 1200, 2500),
    "o": (500, 900, 2400),
    "u": (340, 800, 2300),
    "e": (500, 1800, 2500),
    "i": (300, 2200, 2900),
    "y": (380, 1500, 2400),
}
# Сдвиг формант: у женщин и детей голосовой тракт короче — форманты выше.
FORMANT_SCALE = {"man": 1.0, "woman": 1.15, "child": 1.3}
# Средняя высота голоса, Гц.
PITCH = {"man": 115.0, "woman": 205.0, "child": 290.0}
FORMANT_BW = (90.0, 110.0, 160.0)  # ширина формант, Гц
FORMANT_GAIN = (1.0, 0.6, 0.3)


def glottal(f0, sr=SR, jitter_rng=None, open_q=0.6):
    """Импульсы голосовых связок по кривой высоты f0 (массив Гц на каждый отсчёт).

    Импульс — гладкий горб sin² в открытой фазе, затем производная (излучение губ):
    спектр спадает сам, поэтому наложения частот почти нет.
    """
    f = np.asarray(f0, dtype=float)
    if jitter_rng is not None:  # «живой» голос: высота чуть дрожит от периода к периоду
        f = f * (1.0 + 0.012 * filter_circular(jitter_rng.standard_normal(len(f)), 0, 40) * 3.0)
    phase = np.cumsum(f) / sr
    frac = phase - np.floor(phase)
    pulse = np.where(frac < open_q, np.sin(np.pi * frac / open_q) ** 2, 0.0)
    return np.diff(pulse, prepend=pulse[0]) * sr / np.maximum(f, 1.0) * 0.15


def resonator(x, fc, bw, sr=SR):
    """Резонатор второго порядка (одна форманта) с единичным усилением на частоте fc."""
    r = math.exp(-math.pi * bw / sr)
    theta = 2 * math.pi * fc / sr
    a = [1.0, -2 * r * math.cos(theta), r * r]
    gain = (1 - r) * math.sqrt(1 - 2 * r * math.cos(2 * theta) + r * r)
    return lfilter([gain], a, x)


def formant_filter(src, vowel, scale=1.0):
    f = VOWELS[vowel]
    out = np.zeros_like(src)
    for k in range(3):
        out += FORMANT_GAIN[k] * resonator(src, min(f[k] * scale, SR * 0.45), FORMANT_BW[k] * scale)
    return out


def _env(m, attack, release):
    env = np.ones(m)
    a = max(2, min(m // 2, int(attack * SR)))
    r = max(2, min(m - a, int(release * SR)))
    env[:a] = np.sin(0.5 * np.pi * np.arange(a) / a) ** 2
    env[m - r :] = np.cos(0.5 * np.pi * np.arange(r) / r) ** 2
    return env


def consonant(rng, kind, scale=1.0):
    """Короткий шум согласной: s, sh — шипящие, t/k — взрыв, h — придыхание."""
    if kind == "s":
        dur, lo, hi = rng.uniform(0.06, 0.11), 4500, 8500
    elif kind == "sh":
        dur, lo, hi = rng.uniform(0.06, 0.1), 2000 * scale, 5000 * scale
    elif kind == "t":
        dur, lo, hi = rng.uniform(0.015, 0.03), 1500, 6000
    elif kind == "k":
        dur, lo, hi = rng.uniform(0.02, 0.035), 1000, 3500
    else:  # h
        dur, lo, hi = rng.uniform(0.04, 0.08), 500, 3000
    m = int(dur * SR)
    y = filter_circular(rng.standard_normal(m + 256), lo, hi)[:m]
    y *= _env(m, 0.004 if kind in ("t", "k") else dur * 0.4, dur * 0.5)
    return y / (np.max(np.abs(y)) + 1e-12)


CONSONANTS = ["", "", "", "s", "sh", "t", "k", "h", "t", "k"]  # пусто — слог без согласной (или сонорный)


def phrase(rng, who, syllables, rate=4.5, pitch_mul=1.0, rise=0.0, loud=1.0):
    """Фраза из syllables случайных слогов голосом who ("man", "woman", "child").

    rate — слогов в секунду; rise — подъём высоты к концу (вопрос, оклик), доля;
    высота в целом падает к концу фразы (обычная интонация повествования).
    """
    scale = FORMANT_SCALE[who]
    base = PITCH[who] * pitch_mul * rng.uniform(0.9, 1.1)
    parts = []
    for s in range(syllables):
        cons = CONSONANTS[rng.integers(len(CONSONANTS))]
        if cons:
            c = consonant(rng, cons, scale)
            parts.append((c * 0.25 * loud, False))
        dur = rng.uniform(0.6, 1.4) / rate
        m = int(dur * SR)
        t = s / max(syllables - 1, 1)
        # Интонация: плавное снижение по фразе, ударные слоги выше, в конце — подъём (если задан).
        level = 1.0 + 0.12 * (0.5 - t) + (rise * t**3) + rng.uniform(-0.06, 0.08)
        f0 = base * level * (1.0 + rng.uniform(-0.05, 0.05) * np.linspace(-1, 1, m))
        src = glottal(f0, jitter_rng=rng) + 0.02 * rng.standard_normal(m)
        vowel = list(VOWELS)[rng.integers(len(VOWELS))]
        v = formant_filter(src, vowel, scale)
        v *= _env(m, min(0.03, dur * 0.3), min(0.06, dur * 0.4))
        stress = rng.uniform(0.65, 1.0)
        parts.append((v / (np.max(np.abs(v)) + 1e-12) * stress * loud, True))
    out = np.concatenate([p for p, _ in parts]) if parts else np.zeros(1)
    return out


def laugh(rng, who, count=None):
    """Смех: серия придыхательных «ха», каждая чуть ниже и тише."""
    scale = FORMANT_SCALE[who]
    base = PITCH[who] * rng.uniform(1.2, 1.5)
    count = count or int(rng.integers(3, 8))
    period = rng.uniform(0.17, 0.24)
    parts = []
    for k in range(count):
        m = int(period * SR)
        on = int(m * rng.uniform(0.45, 0.6))
        f0 = base * (1.0 - 0.04 * k) * np.linspace(1.05, 0.95, on)
        src = glottal(f0, jitter_rng=rng) * 0.7 + 0.25 * rng.standard_normal(on)  # с придыханием
        v = formant_filter(src, "a" if rng.random() < 0.7 else "e", scale)
        v *= _env(on, 0.012, on / SR * 0.5)
        v /= np.max(np.abs(v)) + 1e-12
        parts.append(v * (1.0 - 0.08 * k))
        parts.append(np.zeros(m - on))
    return np.concatenate(parts)


def call_out(rng, who, dur=None):
    """Оклик издалека: протяжный слог с подъёмом и спадом высоты («эй!», «а-а!»)."""
    scale = FORMANT_SCALE[who]
    dur = dur or rng.uniform(0.35, 0.7)
    m = int(dur * SR)
    t = np.linspace(0, 1, m)
    base = PITCH[who] * rng.uniform(1.3, 1.6)
    f0 = base * (1.0 + 0.25 * np.sin(np.pi * np.minimum(t * 1.3, 1.0)) - 0.15 * t)
    src = glottal(f0, jitter_rng=rng) + 0.03 * rng.standard_normal(m)
    v = formant_filter(src, ["a", "e", "o"][rng.integers(3)], scale)
    v *= _env(m, 0.04, dur * 0.4)
    return v / (np.max(np.abs(v)) + 1e-12)


# ---------------------------------------------------------------- скот и собаки


def bleat(rng, kind="goat"):
    """Блеяние козы или овцы: «ме-е-е» с частым дрожанием (тремоло) голоса."""
    dur = rng.uniform(0.5, 1.1)
    m = int(dur * SR)
    t = np.arange(m) / SR
    base = rng.uniform(380, 520) if kind == "goat" else rng.uniform(260, 360)
    trem_rate = rng.uniform(7.0, 10.0) if kind == "goat" else rng.uniform(5.0, 7.0)
    trem = np.sin(2 * np.pi * trem_rate * t)
    f0 = base * (1.0 + 0.04 * trem) * np.linspace(1.03, 0.93, m)
    src = glottal(f0, jitter_rng=rng, open_q=0.45) + 0.08 * rng.standard_normal(m)
    v = formant_filter(src, "e", 1.25) * 0.8 + formant_filter(src, "a", 1.2) * 0.4
    v *= (0.75 + 0.25 * trem) * _env(m, 0.03, dur * 0.35)
    return v / (np.max(np.abs(v)) + 1e-12)


def moo(rng):
    """Мычание коровы: низкий тон, «м-м» с закрытым ртом переходит в «у-о-а» и затихает."""
    dur = rng.uniform(1.4, 2.4)
    m = int(dur * SR)
    t = np.linspace(0, 1, m)
    base = rng.uniform(95, 130)
    f0 = base * (1.0 + 0.35 * np.sin(np.pi * np.minimum(t * 1.4, 1.0)) - 0.1 * t)
    src = glottal(f0, jitter_rng=rng, open_q=0.7) + 0.02 * rng.standard_normal(m)
    closed = filter_circular(np.concatenate([src, np.zeros(256)]), 0, 450)[:m]  # «м-м»: только низы
    opened = formant_filter(src, "o", 0.8) * (1 - t) + formant_filter(src, "a", 0.75) * t
    mouth = np.clip((t - 0.15) / 0.3, 0, 1)
    v = closed * (1 - mouth) * 2.0 + opened * mouth
    v *= _env(m, 0.15, dur * 0.35)
    return v / (np.max(np.abs(v)) + 1e-12)


def bark(rng):
    """Гав: короткий хриплый всплеск голоса с падающей высотой."""
    dur = rng.uniform(0.1, 0.17)
    m = int(dur * SR)
    t = np.linspace(0, 1, m)
    f0 = rng.uniform(380, 560) * (1.15 - 0.35 * t)
    src = glottal(f0, jitter_rng=rng, open_q=0.4) + 0.35 * rng.standard_normal(m)
    v = formant_filter(src, "a", 1.1) + 0.4 * formant_filter(src, "o", 1.2)
    v *= _env(m, 0.006, dur * 0.6)
    return v / (np.max(np.abs(v)) + 1e-12)
