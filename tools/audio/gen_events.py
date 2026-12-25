"""Генератор наборов коротких звуков-событий (#222): у каждого повторяющегося звука 4–8 вариантов.

Запуск из корня проекта:
    python3 tools/audio/gen_events.py               # все наборы
    python3 tools/audio/gen_events.py wolf axe      # только выбранные
Результат: assets/audio/events/<набор>/<набор>_<N>.ogg — моно, 44,1 кГц, Ogg Vorbis, не циклы.
Моно — чтобы звук можно было поставить источником в пространстве (AudioStreamPlayer3D):
стерео-позицию даёт движок по месту источника и камере.

Варианты одного набора выровнены по громкости (RMS звучащей части одинаковый, пик не выше PEAK_DB),
края плавные (без щелчков), в конце — короткий естественный хвост отражений.
Какие наборы звучат в каком биоме и как часто — scripts/view/audio/biome_soundscape.gd,
случайный выбор варианта и разброс высоты и громкости — scripts/view/audio/sound_bank.gd.
Нужны numpy, scipy и ffmpeg. Проверка: python3 tools/audio/check_audio.py.
"""

import os
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy.signal import fftconvolve

import creatures as cr
import voice as vc
from synth import SR, bubble, filter_circular, out_dir, silence, tone_sweep
from gen_settlement import click, modes

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "audio", "events")
OGG_QUALITY = "4"  # качество Vorbis (0–10): ~64–80 кбит/с для моно 44,1 кГц — короткие звуки, места мало
PEAK_DB = -3.0  # пик любого варианта не выше этого
EDGE_FADE = 0.003  # с: плавное начало (без щелчка)
TAIL_FADE = 0.04  # с: плавный конец
ACTIVE_BELOW_DB = 30.0  # «звучащая часть» — отсчёты не тише пика больше чем на столько (для RMS)
MAX_SECONDS = 8.0  # длиннее варианты не бывают (проверяет check_audio.py)
LEAD_SECONDS = 0.012  # тишина в начале: кодек Vorbis «размазывает» резкий удар чуть назад (пред-эхо)
LOWPASS_HZ = 15000.0  # выше этого срез: в природе там почти ничего, а у кодека — «звон» (писк в проверке)

# Громкость звучащей части каждого набора (RMS, dBFS). Окончательный баланс — в Godot (sound_bank.gd).
SET_RMS = {
    "footstep": -20.0,
    "axe": -18.0,
    "fire_pop": -20.0,
    "branch_crack": -20.0,
    "bird_song": -22.0,
    "bird_tropic": -21.0,
    "raven": -20.0,
    "eagle": -21.0,
    "gull": -20.0,
    "wolf": -21.0,
    "owl": -21.0,
    "frog": -20.0,
    "fish_splash": -20.0,
    "voice": -20.0,
    "insect": -23.0,
    "pebbles": -21.0,
    "sand_gust": -23.0,
    "thunder": -20.0,
    "herd": -20.0,
    "water_drip": -22.0,
}


# ---------------------------------------------------------------- общие приёмы


def sec(m):
    return int(m * SR)


def tail_reverb(rng, y, t60, wet, lo=150, hi=6000, pre_ms=10.0):
    """Хвост отражений (не кольцевой): лес, горы, открытое место. Сигнал удлиняется на t60."""
    m = sec(t60)
    t = np.arange(m) / SR
    ir = rng.standard_normal(m) * np.exp(-6.9 * t / t60)
    ir[: sec(pre_ms / 1000)] = 0.0
    ir = filter_circular(ir, lo, hi)
    ir /= np.sqrt(np.sum(ir**2)) + 1e-12
    dry = np.concatenate([y, np.zeros(m)])
    wet_sig = np.zeros(len(dry))
    conv = fftconvolve(y, ir)[: len(dry)]
    wet_sig[: len(conv)] = conv
    return dry + wet * wet_sig


def echo(y, delay, gain, count=2, lo=200, hi=3000):
    """Эхо от далёкого склона: несколько глухих повторов (горы)."""
    d = sec(delay)
    out = np.concatenate([y, np.zeros(d * count)])
    rep = y
    for k in range(1, count + 1):
        rep = filter_circular(np.concatenate([rep, np.zeros(256)]), lo, hi)[: len(y)]
        out[k * d : k * d + len(y)] += gain**k * rep
    return out


def wood_hit(rng, body, dur=0.2):
    """Удар по дереву: моды древесины и сухой щелчок."""
    tone = modes(rng, [body * rng.uniform(0.95, 1.05), body * 2.7, rng.uniform(700, 1100)], [0.05, 0.025, 0.012], [1.0, 0.45, 0.5], dur)
    return tone + 0.8 * click(rng, dur, 300, 4000, 0.01)


def crackle(rng, dur, lo, hi, decay):
    """Сухой треск: щелчок с «зерном»."""
    y = click(rng, dur, lo, hi, decay)
    return y * (1 + 0.5 * np.sin(np.linspace(0, rng.uniform(25, 50), len(y))))


def harmonic_sweep(dur, f0, f1, harmonics, vib_rate=0.0, vib_depth=0.0, attack=0.2, curve="exp"):
    """Тон со скольжением и набором гармоник (амплитуды harmonics) — крики крупных птиц, вой."""
    m = max(8, sec(dur))
    t = np.arange(m) / SR
    if curve == "exp":
        f = f0 * (f1 / f0) ** (t / dur)
    else:
        f = f0 + (f1 - f0) * (t / dur)
    if vib_depth:
        f = f + vib_depth * np.sin(2 * np.pi * vib_rate * t)
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.zeros(m)
    for k, a in enumerate(harmonics, start=1):
        y += a * np.sin(k * ph) * (f * k < SR * 0.45)
    a_len = max(2, int(m * attack))
    env = np.ones(m)
    env[:a_len] = np.sin(0.5 * np.pi * np.arange(a_len) / a_len) ** 2
    env[a_len:] = np.cos(0.5 * np.pi * np.arange(m - a_len) / (m - a_len)) ** 1.5
    return y * env


def rough(rng, y, amount, lo=300, hi=3000):
    """Хрипота: шум той же огибающей (вороны, чайки)."""
    env = np.abs(y)
    env = np.convolve(env, np.ones(200) / 200, mode="same")
    return y + amount * filter_circular(rng.standard_normal(len(y)), lo, hi) * env


def join(parts):
    return np.concatenate(parts) if parts else np.zeros(16)


# ---------------------------------------------------------------- люди и работа


def footstep(rng):
    """Шаг по земле и траве: глухой толчок пятки и шорох травы."""
    dur = rng.uniform(0.18, 0.3)
    m = sec(dur)
    t = np.arange(m) / SR
    thump = filter_circular(rng.standard_normal(m), 60, rng.uniform(300, 450)) * np.exp(-t / rng.uniform(0.02, 0.035))
    grains = np.zeros(m)
    for at in rng.integers(sec(0.01), sec(dur * 0.8), int(rng.integers(30, 70))):
        g = click(rng, 0.004, 1500, 7000, 0.0008)
        grains[at : at + len(g)] += rng.uniform(0.05, 0.25) * g[: m - at]
    grains *= np.exp(-t / rng.uniform(0.06, 0.1))
    roll = filter_circular(rng.standard_normal(m), 800, 4000) * np.exp(-np.abs(t - dur * 0.35) / 0.04)
    return thump * 1.2 + grains + 0.15 * roll


def axe(rng):
    """Удар топора по дереву; иногда со щепой или вторым коротким «доколом»."""
    body = rng.uniform(160, 270)
    y = wood_hit(rng, body, rng.uniform(0.18, 0.26))
    if rng.random() < 0.5:  # щепа отлетела
        y = join([y, 0.35 * crackle(rng, 0.08, 1200, 6000, 0.015)])
    if rng.random() < 0.3:  # второй короткий удар
        y = join([y, silence(rng.uniform(0.05, 0.12)), 0.5 * wood_hit(rng, body * 1.1, 0.15)])
    return tail_reverb(rng, y, 1.2, 0.25, lo=100, hi=4500)


def fire_pop(rng):
    """Треск костра: щелчок сучка, иногда очередь мелких, шипение смолы."""
    y = click(rng, 0.02, 700, 7000, rng.uniform(0.002, 0.005))
    y = y + 0.3 * modes(rng, [rng.uniform(900, 1900)], [0.012], [1.0], 0.02)[: len(y)]
    parts = [y]
    for _ in range(int(rng.integers(0, 5))):
        parts += [silence(rng.uniform(0.01, 0.08)), rng.uniform(0.2, 0.6) * click(rng, 0.012, 1500, 8000, 0.002)]
    if rng.random() < 0.4:  # шипение смолы
        m = sec(rng.uniform(0.3, 0.6))
        hiss = filter_circular(rng.standard_normal(m), 2500, 8000) * np.sin(np.pi * np.arange(m) / m) ** 2
        parts += [0.12 * hiss]
    return join(parts)


def branch_crack(rng):
    """Треск ветки в чаще (под зверем): 2–5 сухих щелчков и шорох."""
    parts = []
    for _ in range(int(rng.integers(2, 6))):
        f = rng.uniform(500, 1400)
        hit = crackle(rng, 0.06, 600, 5000, rng.uniform(0.006, 0.015))
        hit = hit + 0.4 * modes(rng, [f, f * 2.3], [0.01, 0.006], [1.0, 0.4], 0.06)[: len(hit)]
        parts += [rng.uniform(0.5, 1.0) * hit, silence(rng.uniform(0.02, 0.15))]
    m = sec(rng.uniform(0.3, 0.6))
    rustle = filter_circular(rng.standard_normal(m), 1200, 6000) * np.sin(np.pi * np.arange(m) / m) ** 2
    parts += [0.15 * rustle]
    return tail_reverb(rng, join(parts), 1.4, 0.35, hi=5000)


def voice(rng):
    """Короткая реплика вдалеке (слов не разобрать): фраза, оклик или смех."""
    who = ["man", "woman", "man", "child", "woman"][int(rng.integers(5))]
    kind = rng.random()
    if kind < 0.55:
        y = vc.phrase(rng, who, int(rng.integers(3, 8)), rise=rng.uniform(0.0, 0.25))
    elif kind < 0.8:
        y = vc.call_out(rng, who)
    else:
        y = vc.laugh(rng, who)
    y = filter_circular(np.concatenate([y, np.zeros(512)]), 120, 5000)
    return tail_reverb(rng, y, 0.8, 0.25, lo=120, hi=5000)


def herd(rng):
    """Стадо: блеяние козы или овцы, мычание коровы."""
    r = rng.random()
    if r < 0.4:
        y = vc.bleat(rng, "goat")
    elif r < 0.75:
        y = vc.bleat(rng, "sheep")
    else:
        y = vc.moo(rng)
    return tail_reverb(rng, y, 1.0, 0.25, lo=80, hi=5000)


# ---------------------------------------------------------------- птицы


SONGBIRDS = ["tit", "finch", "warbler", "blackbird", "chip", "tit", "finch", "blackbird"]


def bird_song(rng, k):
    """Певчая птица лесов умеренных широт (синица, зяблик, пеночка, дрозд, позыв)."""
    y = cr.BIRD_SONGS[SONGBIRDS[k % len(SONGBIRDS)]](rng)
    return tail_reverb(rng, y, 1.3, 0.3, lo=1000, hi=9000)


def bird_tropic(rng, k):
    """Птицы джунглей и саванны: «уу-уп», хриплое карканье тукана, нисходящая трель, колокольчик."""
    kind = k % 4
    if kind == 0:  # «уу-уп» с подъёмом, 2–4 раза
        f = rng.uniform(600, 900)
        parts = []
        for _ in range(int(rng.integers(2, 5))):
            parts += [harmonic_sweep(0.32, f, f * 1.9, [1.0, 0.25, 0.1], attack=0.5), silence(rng.uniform(0.15, 0.3))]
        y = join(parts)
    elif kind == 1:  # тукан: хриплые «кррэк»
        parts = []
        for _ in range(int(rng.integers(3, 7))):
            base = rng.uniform(380, 520)
            call = harmonic_sweep(0.12, base * 1.1, base * 0.9, [1.0, 0.8, 0.6, 0.5, 0.3, 0.2], attack=0.1)
            parts += [rough(rng, call, 0.6, 600, 3500), silence(rng.uniform(0.08, 0.2))]
        y = join(parts)
    elif kind == 2:  # нисходящая трель с ускорением
        f = rng.uniform(2800, 3800)
        parts = []
        count = int(rng.integers(10, 18))
        for i in range(count):
            d = 0.07 - 0.03 * i / count
            parts += [tone_sweep(d, f * 1.08, f * 0.92, harm=0.2), silence(d * 0.4)]
            f *= 0.955
        y = join(parts)
    else:  # колокольчик: два чистых тона с долгим звоном
        f = rng.uniform(1400, 2200)
        parts = []
        for _ in range(int(rng.integers(2, 4))):
            parts += [tone_sweep(0.25, f, f * 1.01, harm=0.05, attack=0.08), silence(0.08)]
            parts += [tone_sweep(0.35, f * 1.26, f * 1.25, harm=0.05, attack=0.08), silence(rng.uniform(0.3, 0.6))]
        y = join(parts)
    return tail_reverb(rng, y, 1.8, 0.45, lo=300, hi=8000)


def raven(rng):
    """Ворон: низкое хриплое «крук» 1–4 раза (тайга, горы)."""
    parts = []
    for _ in range(int(rng.integers(1, 5))):
        base = rng.uniform(280, 420)
        call = harmonic_sweep(rng.uniform(0.18, 0.3), base * 1.05, base * 0.85, [1.0, 0.9, 0.8, 0.6, 0.5, 0.35, 0.25], attack=0.15)
        call = rough(rng, call, 0.8, 500, 3000)
        parts += [call, silence(rng.uniform(0.25, 0.6))]
    return tail_reverb(rng, join(parts), 2.0, 0.4, lo=200, hi=4000)


def eagle(rng):
    """Хищная птица в вышине: протяжный нисходящий крик «киии-ир», с эхом от склонов."""
    f = rng.uniform(2200, 2900)
    parts = []
    for _ in range(int(rng.integers(1, 3))):
        parts += [harmonic_sweep(rng.uniform(0.5, 0.9), f, f * 0.7, [1.0, 0.35, 0.15], vib_rate=28, vib_depth=f * 0.03, attack=0.1)]
        parts += [silence(rng.uniform(0.3, 0.7))]
    y = join(parts)
    y = echo(y, rng.uniform(0.35, 0.6), 0.35, count=2, lo=400, hi=3500)
    return tail_reverb(rng, y, 2.0, 0.3, lo=400, hi=6000)


def gull(rng):
    """Чайка: серия резких «кья-кья» с переливом вниз."""
    parts = []
    for i in range(int(rng.integers(2, 6))):
        f = rng.uniform(1100, 1500) * (1.0 - 0.04 * i)
        call = harmonic_sweep(rng.uniform(0.18, 0.32), f * 1.4, f * 0.8, [1.0, 0.7, 0.45, 0.3, 0.15], attack=0.3, curve="lin")
        parts += [rough(rng, call, 0.3, 1000, 5000), silence(rng.uniform(0.06, 0.2))]
    return tail_reverb(rng, join(parts), 1.0, 0.25, lo=300, hi=7000)


def owl(rng):
    """Сова: уханье с паузой (ночь)."""
    return tail_reverb(rng, cr.owl_hoot(rng), 2.2, 0.4, lo=150, hi=2500)


# ---------------------------------------------------------------- звери


def wolf(rng):
    """Вой волка: подъём, долгая нота с дрожанием, спад; издалека, с эхом по лесу."""
    f = rng.uniform(360, 480)
    dur = rng.uniform(2.6, 4.2)
    m = sec(dur)
    t = np.linspace(0, 1, m)
    shape = 0.7 + 0.45 * np.sin(np.pi * np.minimum(t * 1.6, 1.0)) - 0.35 * np.clip((t - 0.7) / 0.3, 0, 1)
    f0 = f * shape * (1 + 0.008 * np.sin(2 * np.pi * rng.uniform(4, 6) * t * dur))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    y = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    env = np.sin(np.pi * np.clip(t / 0.15, 0, 1) * 0.5) ** 2 * np.cos(0.5 * np.pi * np.clip((t - 0.75) / 0.25, 0, 1))
    y = y * env + 0.03 * filter_circular(rng.standard_normal(m), 300, 2500) * env
    if rng.random() < 0.5:  # второй волк подхватывает выше
        f2 = f * rng.uniform(1.15, 1.3)
        m2 = sec(dur * 0.7)
        t2 = np.linspace(0, 1, m2)
        f02 = f2 * (0.8 + 0.3 * np.sin(np.pi * t2))
        y2 = np.sin(2 * np.pi * np.cumsum(f02) / SR) * np.sin(np.pi * t2) ** 2
        start = sec(dur * 0.35)
        y = np.concatenate([y, np.zeros(max(0, start + m2 - m))])
        y[start : start + m2] += 0.5 * y2
    return tail_reverb(rng, y, 3.0, 0.7, lo=200, hi=3000, pre_ms=40)


def frog(rng):
    """Лягушка: одно кваканье или короткая перекличка двух."""
    y = cr.frog_croak(rng)
    if rng.random() < 0.5:
        y = join([y, silence(rng.uniform(0.15, 0.4)), rng.uniform(0.4, 0.8) * cr.frog_croak(rng)])
    return tail_reverb(rng, y, 0.9, 0.3, lo=150, hi=4000)


def insect(rng):
    """Цикада или кузнечик в зное: стрёкот нарастает и стихает (джунгли, саванна)."""
    dur = rng.uniform(2.0, 4.0)
    m = sec(dur)
    t = np.arange(m) / SR
    carrier = rng.uniform(3800, 6000)
    rate = rng.uniform(60, 140)
    pulses = np.maximum(0.0, np.sin(2 * np.pi * rate * t)) ** 4
    tone = np.sin(2 * np.pi * carrier * t) + 0.5 * filter_circular(rng.standard_normal(m), carrier * 0.8, carrier * 1.3)
    swell = np.sin(np.pi * t / dur) ** 1.5 * (1 + 0.3 * np.sin(2 * np.pi * rng.uniform(0.5, 1.5) * t))
    return tone * pulses * swell


# ---------------------------------------------------------------- вода, камень, песок, гроза


def fish_splash(rng):
    """Плеск рыбы: шлепок о воду и пузырьки."""
    y = filter_circular(rng.standard_normal(sec(0.2)), 300, 3000) * np.exp(-np.arange(sec(0.2)) / (SR * rng.uniform(0.03, 0.06)))
    y[:16] *= np.linspace(0, 1, 16)
    parts = [y]
    for _ in range(int(rng.integers(2, 6))):
        parts += [silence(rng.uniform(0.01, 0.06)), rng.uniform(0.2, 0.5) * bubble(rng.uniform(500, 1400), rng.uniform(0.03, 0.08), rise=1.5)]
    if rng.random() < 0.4:  # плюхнулась обратно
        parts += [silence(rng.uniform(0.15, 0.3)), 0.5 * filter_circular(rng.standard_normal(sec(0.12)), 400, 2500) * np.exp(-np.arange(sec(0.12)) / (SR * 0.03))]
    return tail_reverb(rng, join(parts), 0.8, 0.2, lo=200, hi=6000)


def water_drip(rng):
    """Капля с листа или в пещере: звонкий «плюп» (джунгли после дождя)."""
    parts = []
    for _ in range(int(rng.integers(1, 4))):
        parts += [bubble(rng.uniform(900, 2200), rng.uniform(0.03, 0.06), rise=rng.uniform(1.5, 3.0)), silence(rng.uniform(0.2, 0.7))]
    return tail_reverb(rng, join(parts), 1.2, 0.4, lo=400, hi=8000)


def pebbles(rng):
    """Осыпь камней на склоне: щелчки редеют и затихают, с эхом."""
    dur = rng.uniform(1.0, 2.2)
    m = sec(dur)
    y = np.zeros(m + sec(0.1))
    at = 0.0
    k = 0
    while at < dur:
        f = rng.uniform(1500, 4500)
        hit = modes(rng, [f, f * 1.6, f * 2.4], [0.008, 0.005, 0.003], [1.0, 0.5, 0.3], 0.03) + 0.5 * click(rng, 0.03, 2000, 8000, 0.002)
        i = sec(at)
        y[i : i + len(hit)] += rng.uniform(0.3, 1.0) * (1 - at / dur) ** 0.7 * hit[: len(y) - i]
        at += rng.uniform(0.01, 0.06) * (1 + 3 * at / dur)
        k += 1
    y = echo(y, rng.uniform(0.3, 0.5), 0.3, count=2, lo=500, hi=4000)
    return tail_reverb(rng, y, 1.6, 0.3, lo=300, hi=6000)


def sand_gust(rng):
    """Порыв ветра с песком: шорох песчинок нарастает и стихает (пустыня)."""
    dur = rng.uniform(2.5, 4.5)
    m = sec(dur)
    t = np.arange(m) / SR
    swell = np.sin(np.pi * t / dur) ** 2 * (1 + 0.25 * np.sin(2 * np.pi * rng.uniform(0.7, 1.6) * t))
    hiss = filter_circular(rng.standard_normal(m), 1500, 8000, tilt=-2)
    grains = filter_circular(rng.standard_normal(m) * (rng.random(m) < 0.02), 3000, 9000)
    body = filter_circular(rng.standard_normal(m), 150, 900)
    return (hiss + 1.5 * grains + 0.5 * body) * swell


def thunder(rng):
    """Далёкий гром: мягкий раскат и долгое ворчание (на будущее: грозы сезонов 0.2)."""
    dur = rng.uniform(4.0, 6.5)
    m = sec(dur)
    t = np.arange(m) / SR
    onset = rng.uniform(0.05, 0.25)
    env = np.clip(t / onset, 0, 1) ** 2 * np.exp(-np.maximum(t - onset, 0) / rng.uniform(1.2, 2.0))
    env *= 1 + 0.5 * np.abs(filter_circular(rng.standard_normal(m), 0, 6))  # перекаты
    rumble = filter_circular(rng.standard_normal(m), 25, rng.uniform(140, 220), order=3)
    crack = filter_circular(rng.standard_normal(m), 300, 1800) * np.exp(-np.abs(t - onset) / 0.25)
    y = rumble * env + 0.25 * crack * env
    return y


# ---------------------------------------------------------------- наборы

# Набор → (функция, число вариантов, передаётся ли номер варианта).
SETS = {
    "footstep": (footstep, 6, False),
    "axe": (axe, 6, False),
    "fire_pop": (fire_pop, 8, False),
    "branch_crack": (branch_crack, 6, False),
    "voice": (voice, 8, False),
    "herd": (herd, 6, False),
    "bird_song": (bird_song, 8, True),
    "bird_tropic": (bird_tropic, 8, True),
    "raven": (raven, 5, False),
    "eagle": (eagle, 5, False),
    "gull": (gull, 6, False),
    "owl": (owl, 5, False),
    "wolf": (wolf, 6, False),
    "frog": (frog, 6, False),
    "insect": (insect, 5, False),
    "fish_splash": (fish_splash, 6, False),
    "water_drip": (water_drip, 5, False),
    "pebbles": (pebbles, 5, False),
    "sand_gust": (sand_gust, 5, False),
    "thunder": (thunder, 4, False),
}


def finish_event(y, rms_db):
    """Убрать постоянную составляющую, плавные края, громкость звучащей части rms_db, пик не выше PEAK_DB."""
    y = np.asarray(y, dtype=float)
    y = filter_circular(np.concatenate([y, np.zeros(sec(0.05))]), 0, LOWPASS_HZ, order=4)
    y = y - y.mean()
    # Хвост тише -60 дБ от пика не нужен: обрезаем.
    peak = np.max(np.abs(y)) + 1e-12
    loud = np.where(np.abs(y) > peak * 10 ** (-60 / 20))[0]
    y = y[: min(len(y), loud[-1] + sec(0.05))] if len(loud) else y
    y = y[: sec(MAX_SECONDS)]
    f = sec(EDGE_FADE)
    y[:f] *= np.sin(0.5 * np.pi * np.arange(f) / f) ** 2
    tf = min(len(y), sec(TAIL_FADE))
    y[-tf:] *= np.cos(0.5 * np.pi * np.arange(tf) / tf) ** 2
    peak = np.max(np.abs(y)) + 1e-12
    active = y[np.abs(y) > peak * 10 ** (-ACTIVE_BELOW_DB / 20)]
    rms = np.sqrt(np.mean(active**2)) + 1e-12
    gain = 10 ** (rms_db / 20) / rms
    gain = min(gain, 10 ** (PEAK_DB / 20) / peak)
    return np.concatenate([np.zeros(sec(LEAD_SECONDS)), y * gain]).astype(np.float32)


def write_mono_ogg(mono, path):
    pcm = np.clip(mono * 32767.0, -32768, 32767).astype("<i2")
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = os.path.join(tmp, "tmp.wav")
        with wave.open(wav_path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        cmd = ["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis", "-q:a", OGG_QUALITY, "-cutoff", str(int(LOWPASS_HZ)), path]
        subprocess.run(cmd, check=True)


def main(names):
    for si, name in enumerate(SETS):
        if names and name not in names:
            continue
        fn, count, by_index = SETS[name]
        folder = out_dir("events", name)  # заменённые живыми записями (#231) — в synth/
        os.makedirs(folder, exist_ok=True)
        for old in os.listdir(folder):  # лишние старые варианты (если их стало меньше)
            if old.endswith(".ogg") and int(old.rsplit("_", 1)[1].split(".")[0]) > count:
                os.remove(os.path.join(folder, old))
                if os.path.exists(os.path.join(folder, old + ".import")):
                    os.remove(os.path.join(folder, old + ".import"))
        lengths = []
        for k in range(count):
            rng = np.random.default_rng(5000 + si * 100 + k)
            y = fn(rng, k) if by_index else fn(rng)
            y = finish_event(y, SET_RMS[name])
            write_mono_ogg(y, os.path.join(folder, "%s_%d.ogg" % (name, k + 1)))
            lengths.append(len(y) / SR)
        print("%-13s %d вар.  %.2f–%.2f с" % (name, count, min(lengths), max(lengths)))


if __name__ == "__main__":
    main(sys.argv[1:])
