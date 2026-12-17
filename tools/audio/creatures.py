"""Голоса живности: птицы, сверчки, кузнечики, лягушки, сова, дятел, шмель.

Все функции возвращают моно-сигнал (numpy) одного события; раскладку по циклу делает gen_nature.py.
"""

import math

import numpy as np

from synth import SR, concat, filter_circular, silence, tone_sweep

# ---------------------------------------------------------------- птицы


def song_tit(rng):
    """Синица: повторяющееся двухнотное «ти-тю» 3–6 раз."""
    hi = rng.uniform(5200, 6200)
    lo = hi * rng.uniform(0.62, 0.72)
    parts = []
    for _ in range(rng.integers(3, 7)):
        parts += [tone_sweep(0.07, hi * 1.03, hi * 0.97), silence(0.05)]
        parts += [tone_sweep(0.12, lo * 1.05, lo * 0.95, harm=0.08), silence(0.09)]
    return concat(parts)


def song_finch(rng):
    """Зяблик: ускоряющаяся нисходящая трель и росчерк в конце."""
    f = rng.uniform(4800, 5600)
    parts = []
    count = rng.integers(8, 13)
    for i in range(count):
        dur = 0.075 - 0.035 * i / count
        parts += [tone_sweep(dur, f * 1.15, f * 0.8), silence(dur * 0.5)]
        f *= 0.965
    parts += [tone_sweep(0.12, f * 0.9, f * 1.6, vib_rate=40, vib_depth=150), silence(0.05)]
    parts += [tone_sweep(0.16, f * 1.5, f * 0.75)]
    return concat(parts)


def song_warbler(rng):
    """Пеночка/славка: быстрые разнообразные слоги."""
    parts = []
    for _ in range(rng.integers(6, 14)):
        f0 = rng.uniform(2800, 6500)
        f1 = f0 * rng.uniform(0.6, 1.5)
        dur = rng.uniform(0.04, 0.12)
        parts += [tone_sweep(dur, f0, f1, harm=0.15), silence(rng.uniform(0.02, 0.06))]
    return concat(parts)


def song_blackbird(rng):
    """Дрозд: неторопливые мелодичные свисты с переливами (ниже тоном)."""
    parts = []
    for _ in range(rng.integers(3, 6)):
        f0 = rng.uniform(1500, 2800)
        f1 = f0 * rng.uniform(0.75, 1.35)
        dur = rng.uniform(0.15, 0.35)
        parts += [tone_sweep(dur, f0, f1, harm=0.2, vib_rate=rng.uniform(5, 12), vib_depth=rng.uniform(20, 80))]
        parts += [silence(rng.uniform(0.04, 0.12))]
    # Тихий щебет в конце фразы.
    for _ in range(rng.integers(2, 5)):
        f0 = rng.uniform(4000, 6500)
        parts += [0.4 * tone_sweep(0.05, f0, f0 * 0.8), silence(0.03)]
    return concat(parts)


def song_cuckoo(rng):
    """Кукушка: «ку-ку» 2–5 раз."""
    hi = rng.uniform(680, 760)
    lo = hi * 0.8
    parts = []
    for _ in range(rng.integers(2, 6)):
        parts += [tone_sweep(0.16, hi * 1.02, hi * 0.98, harm=0.05, attack=0.3), silence(0.08)]
        parts += [tone_sweep(0.3, lo * 1.01, lo * 0.97, harm=0.05, attack=0.2), silence(0.55)]
    return concat(parts)


def song_lark(rng):
    """Жаворонок (степь, день): длинная непрерывная высокая трель."""
    parts = []
    for _ in range(rng.integers(25, 40)):
        f0 = rng.uniform(3500, 7000)
        parts += [tone_sweep(rng.uniform(0.03, 0.08), f0, f0 * rng.uniform(0.7, 1.4), harm=0.1)]
        parts += [silence(rng.uniform(0.005, 0.03))]
    return concat(parts)


def call_chip(rng):
    """Короткий позыв «цик» (поползень, зарянка)."""
    f0 = rng.uniform(5000, 7500)
    parts = []
    for _ in range(rng.integers(1, 4)):
        parts += [tone_sweep(0.03, f0, f0 * 0.75, harm=0.05), silence(rng.uniform(0.15, 0.4))]
    return concat(parts)


BIRD_SONGS = {
    "tit": song_tit,
    "finch": song_finch,
    "warbler": song_warbler,
    "blackbird": song_blackbird,
    "cuckoo": song_cuckoo,
    "lark": song_lark,
    "chip": call_chip,
}


def owl_hoot(rng):
    """Неясыть: «у-у… у-у-у-у» — мягкий низкий тон с дрожанием."""
    f = rng.uniform(380, 450)
    parts = [tone_sweep(0.55, f * 1.04, f * 0.96, harm=0.1, attack=0.35), silence(rng.uniform(1.6, 2.4))]
    parts += [tone_sweep(0.12, f * 0.98, f, harm=0.1, attack=0.4), silence(0.1)]
    parts += [tone_sweep(0.7, f * 1.05, f * 0.94, harm=0.1, vib_rate=9, vib_depth=f * 0.06, attack=0.2)]
    y = concat(parts)
    return filter_circular(np.pad(y, (0, 4000)), 200, 2000)


# ---------------------------------------------------------------- насекомые


def cricket_chirp(rng, carrier):
    """Один «цвирк» сверчка: 3–4 импульса несущей ~4–5 кГц."""
    parts = []
    for _ in range(rng.integers(3, 5)):
        m = int(0.016 * SR)
        t = np.arange(m) / SR
        pulse = np.sin(2 * np.pi * carrier * t) * np.sin(np.pi * t / t[-1]) ** 2
        parts += [pulse, silence(0.014)]
    return concat(parts)


def grasshopper_buzz(rng, dur):
    """Стрёкот кузнечика: высокий шум, рубленный частыми импульсами."""
    m = int(dur * SR)
    noise = filter_circular(rng.standard_normal(m), 5500, 11000, order=3)
    rate = rng.uniform(40, 70)
    t = np.arange(m) / SR
    pulses = np.maximum(0.0, np.sin(2 * np.pi * rate * t)) ** 6
    env = np.abs(np.sin(np.pi * t / t[-1])) ** 0.5
    y = noise * pulses * env
    return y / (np.max(np.abs(y)) + 1e-12)


def bee_flyby(rng, dur):
    """Пролёт шмеля: жужжание с доплеровским сдвигом и нарастанием-спадом."""
    m = int(dur * SR)
    t = np.arange(m) / SR
    x = (t / dur) * 2.0 - 1.0
    f = rng.uniform(170, 230) * (1.0 - 0.06 * np.tanh(3 * x))
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.zeros(m)
    for h in range(1, 12):
        y += np.sin(h * ph) / h**1.1
    y = filter_circular(y, 150, 2500)
    env = 1.0 / (1.0 + (3.0 * x) ** 2)
    return y * env / (np.max(np.abs(y * env)) + 1e-12)


# ---------------------------------------------------------------- болото и лес


def frog_croak(rng):
    """Кваканье лягушки: серия частых импульсов через «горловые» резонансы."""
    pulses = rng.integers(6, 14)
    rate = rng.uniform(14, 26)
    base = rng.uniform(350, 550)
    m = int((pulses / rate + 0.08) * SR)
    y = np.zeros(m)
    kt = np.arange(int(0.05 * SR)) / SR
    kernel = (
        np.sin(2 * np.pi * base * kt) * np.exp(-kt / 0.012)
        + 0.6 * np.sin(2 * np.pi * base * 2.7 * kt) * np.exp(-kt / 0.006)
        + 0.25 * np.sin(2 * np.pi * base * 4.3 * kt) * np.exp(-kt / 0.004)
    )
    for i in range(pulses):
        start = int(i * SR / rate)
        amp = math.sin(math.pi * (i + 0.5) / pulses) ** 0.7
        seg = kernel[: m - start]
        y[start : start + len(seg)] += amp * seg
    return y / (np.max(np.abs(y)) + 1e-12)


def woodpecker_drum(rng):
    """Барабанная дробь дятла: 12–20 ударов, чуть ускоряясь и затихая."""
    knocks = rng.integers(12, 21)
    gap = rng.uniform(0.045, 0.06)
    f = rng.uniform(900, 1300)
    kt = np.arange(int(0.03 * SR)) / SR
    knock = np.sin(2 * np.pi * f * kt) * np.exp(-kt / 0.005)
    knock += 0.5 * filter_circular(rng.standard_normal(len(kt)), 1500, 5000) * np.exp(-kt / 0.002)
    total = int((knocks * gap + 0.05) * SR)
    y = np.zeros(total)
    pos = 0.0
    for i in range(knocks):
        start = int(pos * SR)
        seg = knock[: total - start]
        y[start : start + len(seg)] += (1.0 - 0.5 * i / knocks) * seg
        pos += gap * (1.0 - 0.2 * i / knocks)
    return y / (np.max(np.abs(y)) + 1e-12)
