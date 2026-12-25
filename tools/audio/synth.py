"""Общие кирпичики синтеза звуков природы (numpy).

Главный приём для бесшовных циклов: весь звук строится в «кольцевом» буфере длиной в цикл.
- Шумы фильтруются через FFT — это круговая свёртка, поэтому конец цикла сам переходит в начало.
- Медленные модуляции (порывы ветра, волны) — тоже отфильтрованный по кругу шум.
- События (птицы, капли, лягушки) кладутся с переносом через конец буфера в начало.
- Рекурсивный фильтр с меняющейся частотой прогоняется по циклу дважды, берётся второй проход:
  состояние фильтра на стыке совпадает.
"""

import math
import os

import numpy as np

SR = 44100  # частота дискретизации, Гц (44,1 кГц — стандарт качества, #222)


class Buf:
    """Стерео-буфер цикла."""

    def __init__(self, seconds, sr=SR):
        self.sr = sr
        self.n = int(round(seconds * sr))
        self.data = np.zeros((2, self.n))

    def add_bed(self, left, right=None, gain=1.0):
        """Добавить фон на всю длину (левый и правый каналы)."""
        if right is None:
            right = left
        self.data[0] += gain * left
        self.data[1] += gain * right

    def place(self, sig, start, gain=1.0, pan=0.0):
        """Положить событие с переносом через стык. pan: -1 левее, +1 правее (равная мощность)."""
        idx = (int(start) + np.arange(len(sig))) % self.n
        angle = (pan + 1.0) * math.pi / 4.0
        np.add.at(self.data[0], idx, gain * math.cos(angle) * sig)
        np.add.at(self.data[1], idx, gain * math.sin(angle) * sig)


# ---------------------------------------------------------------- шумы и модуляции


def band_shape(freqs, lo, hi, order=2, tilt=0.0):
    """Плавная полоса (как фильтр Баттерворта по модулю) с наклоном tilt дБ/октаву."""
    f = np.maximum(freqs, 1.0)
    shape = np.ones_like(f)
    if lo > 0:
        shape /= np.sqrt(1.0 + (lo / f) ** (2 * order))
    if hi > 0:
        shape /= np.sqrt(1.0 + (f / hi) ** (2 * order))
    if tilt:
        shape *= (f / 1000.0) ** (tilt / 6.02)
    shape[0] = 0.0
    return shape


def band_noise(rng, n, lo, hi, order=2, tilt=0.0, sr=SR):
    """Кольцевой шум в полосе lo..hi Гц, RMS = 1."""
    spec = np.fft.rfft(rng.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1.0 / sr)
    y = np.fft.irfft(spec * band_shape(freqs, lo, hi, order, tilt), n)
    return y / (np.sqrt(np.mean(y**2)) + 1e-12)


def filter_circular(x, lo, hi, order=2, tilt=0.0, sr=SR):
    """Круговая фильтрация готового сигнала."""
    n = len(x)
    freqs = np.fft.rfftfreq(n, 1.0 / sr)
    return np.fft.irfft(np.fft.rfft(x) * band_shape(freqs, lo, hi, order, tilt), n)


def slow_mod(rng, n, rate_hz, sr=SR):
    """Медленная случайная кривая (кольцевая) примерно в диапазоне -1..1."""
    spec = np.fft.rfft(rng.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1.0 / sr)
    spec *= np.exp(-((freqs / rate_hz) ** 2))
    spec[0] = 0.0
    y = np.fft.irfft(spec, n)
    return y / (np.max(np.abs(y)) + 1e-12)


def circ_reverb(x, t60, rng, sr=SR, pre_ms=12.0):
    """Простая «даль»: круговая свёртка с затухающим шумом (хвост тоже уходит через стык)."""
    n = len(x)
    m = int(t60 * sr)
    t = np.arange(m) / sr
    ir = rng.standard_normal(m) * np.exp(-6.9 * t / t60)
    ir[: int(pre_ms * sr / 1000)] = 0.0
    ir = filter_circular(np.pad(ir, (0, n - m)), 150, 5000)[:m]
    ir /= np.sqrt(np.sum(ir**2)) + 1e-12
    kernel = np.zeros(n)
    kernel[:m] = ir
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(kernel), n)


def impulse_conv(n, times, amps, kernel):
    """Сумма копий короткого ядра в моменты times (с переносом через стык), через FFT."""
    train = np.zeros(n)
    np.add.at(train, np.asarray(times, dtype=int) % n, amps)
    k = np.zeros(n)
    k[: len(kernel)] = kernel
    return np.fft.irfft(np.fft.rfft(train) * np.fft.rfft(k), n)


def svf_bandpass(x, fc, q):
    """Полосовой фильтр с меняющейся частотой fc (массив), дважды по кругу — без скачка на стыке."""
    n = len(x)
    g = np.tan(np.pi * np.clip(fc, 20, SR * 0.45) / SR)
    k = 1.0 / q
    a = 1.0 / (1.0 + g * (g + k))
    out = np.zeros(n)
    ic1 = 0.0
    ic2 = 0.0
    xs = x.tolist()
    gs = g.tolist()
    as_ = a.tolist()
    for p in range(2):
        for i in range(n):
            gi = gs[i]
            v1 = (ic1 + gi * (xs[i] - ic2)) * as_[i]
            v2 = ic2 + gi * v1
            ic1 = 2.0 * v1 - ic1
            ic2 = 2.0 * v2 - ic2
            if p == 1:
                out[i] = v1
    return out * k  # единичное усиление в полосе


def spaced_times(rng, n, mean_gap, jitter=0.3, sr=SR):
    """Моменты событий, равномерно по кругу: целое число интервалов на цикл, с разбросом."""
    count = max(1, int(round(n / (mean_gap * sr))))
    step = n / count
    offset = rng.uniform(0, step)
    return [int(offset + i * step + rng.uniform(-jitter, jitter) * step) % n for i in range(count)]


def poisson_times(rng, n, rate, sr=SR):
    """Случайные моменты со средней частотой rate событий в секунду."""
    count = rng.poisson(rate * n / sr)
    return np.sort(rng.integers(0, n, count))


# ---------------------------------------------------------------- события


def env_sin2(m):
    """Огибающая sin² длиной m отсчётов."""
    return np.sin(np.pi * np.arange(m) / max(m - 1, 1)) ** 2


def tone_sweep(dur, f0, f1, harm=0.12, vib_rate=0.0, vib_depth=0.0, attack=0.25, sr=SR, curve="exp"):
    """Свист со скольжением частоты f0 → f1 (основа птичьих слогов)."""
    m = max(8, int(dur * sr))
    t = np.arange(m) / sr
    if curve == "exp":
        f = f0 * (f1 / f0) ** (t / dur)
    else:
        f = f0 + (f1 - f0) * (t / dur)
    if vib_depth:
        f = f + vib_depth * np.sin(2 * np.pi * vib_rate * t)
    ph = 2 * np.pi * np.cumsum(f) / sr
    y = np.sin(ph) + harm * np.sin(2 * ph)
    # Несимметричная огибающая: быстрая атака, мягкий спад.
    a = max(2, int(m * attack))
    env = np.ones(m)
    env[:a] = np.sin(0.5 * np.pi * np.arange(a) / a) ** 2
    env[a:] = np.cos(0.5 * np.pi * np.arange(m - a) / (m - a)) ** 1.5
    return y * env


def silence(dur, sr=SR):
    return np.zeros(int(dur * sr))


def concat(parts):
    return np.concatenate(parts) if parts else np.zeros(1)


def bubble(f0, dur, rise=2.5, sr=SR):
    """Пузырёк: затухающий тон с поднимающейся частотой."""
    m = int(dur * sr)
    t = np.arange(m) / sr
    f = f0 * (1.0 + rise * t / dur)
    y = np.sin(2 * np.pi * np.cumsum(f) / sr) * np.exp(-5.0 * t / dur)
    fade = min(m, int(0.002 * sr))
    y[:fade] *= np.linspace(0, 1, fade)
    return y


def noise_burst(rng, dur, lo, hi, attack=0.1, sr=SR):
    """Короткий всплеск шума в полосе (плеск, шорох)."""
    m = max(16, int(dur * sr))
    y = filter_circular(rng.standard_normal(m), lo, hi)
    a = max(2, int(m * attack))
    env = np.ones(m)
    env[:a] = np.linspace(0, 1, a) ** 2
    env[a:] = np.exp(-4.0 * np.arange(m - a) / (m - a))
    env[-a // 2 :] *= np.linspace(1, 0, len(env[-a // 2 :]))
    y = y * env
    return y / (np.max(np.abs(y)) + 1e-12)


# ---------------------------------------------------------------- итог


def finish(buf, rms_db, peak_db=-3.0, fade_ms=0.0):
    """Привести к целевой громкости (RMS) и не выше пика peak_db; вернуть стерео float32."""
    x = buf.data - buf.data.mean(axis=1, keepdims=True)
    rms = np.sqrt(np.mean(x**2)) + 1e-12
    gain = 10 ** (rms_db / 20) / rms
    peak = np.max(np.abs(x)) * gain
    limit = 10 ** (peak_db / 20)
    if peak > limit:
        gain *= limit / peak
    return (x * gain).astype(np.float32)


# Звуки, которые в игре заменены живыми записями CC0 (#231, tools/audio/gen_live.py): генераторы
# синтетики пишут их не в игру, а в assets/audio/synth/ — для витрины «было/стало» в лаборатории.
# Тот же список — в scripts/view/audio/live_sounds.gd (REPLACED).
LIVE_REPLACED = {
    "events/wolf", "events/gull", "events/raven", "events/bird_tropic", "events/herd", "events/axe", "events/fire_pop",
    "settlements/fire", "settlements/livestock", "settlements/chopping", "settlements/dogs", "settlements/children",
    "settlements/voices_crowd", "nature/coast", "nature/river", "nature/rain", "nature/wind_strong",
    "spatial/fire", "spatial/river",
}


def out_dir(category, name):
    """Папка для синтетического звука category/name (events/wolf, nature/coast): в игру или в synth/."""
    root = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio"))
    if f"{category}/{name}" in LIVE_REPLACED:
        root = os.path.join(root, "synth")
    path = os.path.join(root, category, name) if category == "events" else os.path.join(root, category)
    os.makedirs(path, exist_ok=True)
    return path
