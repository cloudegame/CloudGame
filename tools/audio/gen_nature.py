"""Генератор фоновых звуков природы для звуковой лаборатории (этап K, задача #31).

Запуск из корня проекта:
    python3 tools/audio/gen_nature.py            # все звуки
    python3 tools/audio/gen_nature.py forest rain  # только выбранные
Результат: assets/audio/nature/<имя>.ogg (стерео, 44,1 кГц, Ogg Vorbis), бесшовные циклы.
Нужны numpy и ffmpeg (с libvorbis). Проверка: python3 tools/audio/check_audio.py.

Каждый звук задаётся рецептом ниже; seed фиксирован, поэтому файлы пересоздаются одинаково.
"""

import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

import creatures as cr
from synth import (
    SR,
    Buf,
    band_noise,
    bubble,
    circ_reverb,
    filter_circular,
    finish,
    out_dir,
    impulse_conv,
    noise_burst,
    poisson_times,
    slow_mod,
    spaced_times,
    svf_bandpass,
)

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "audio", "nature")
LOOP_SECONDS = 30.0
OGG_QUALITY = "3"  # качество Vorbis (0–10): ~80–110 кбит/с для стерео 44,1 кГц

# Целевая громкость (RMS, dBFS): фоны биомов громче, слои времени суток и погоды тише —
# окончательный баланс задаётся в Godot (scripts/view/audio/nature_ambience.gd).
RMS_BED = -24.0
RMS_LAYER = -27.0


# ---------------------------------------------------------------- общие слои


def wind_bed(rng, n, lo, hi, gust_rate, gust_depth, tilt=0.0):
    """Стерео-ветер: шум в полосе с порывами (каналы чуть различаются)."""
    gust = slow_mod(rng, n, gust_rate)
    env = np.exp(gust_depth * gust)
    left = band_noise(rng, n, lo, hi, tilt=tilt) * env
    right = band_noise(rng, n, lo, hi, tilt=tilt) * np.roll(env, int(0.25 * SR))
    return left, right, env


def scatter_songs(buf, rng, species, per_minute, gain=(0.3, 1.0), pan=0.9):
    """Раскидать песни птиц по циклу: species — {вид: вес}, per_minute — сколько песен в минуту."""
    names = list(species.keys())
    weights = np.array([species[k] for k in names], dtype=float)
    weights /= weights.sum()
    for t in spaced_times(rng, buf.n, 60.0 / per_minute, jitter=0.45):
        song = cr.BIRD_SONGS[rng.choice(names, p=weights)](rng)
        buf.place(song, t, gain=rng.uniform(*gain), pan=rng.uniform(-pan, pan))


def distant(rng, buf, lo=300, hi=5000, t60=1.6, wet=0.6, dry=0.5):
    """Отодвинуть слой вдаль: срезать края спектра и добавить отражения."""
    for ch in range(2):
        x = filter_circular(buf.data[ch], lo, hi)
        buf.data[ch] = dry * x + wet * circ_reverb(x, t60, rng)


def mix(dst, src, gain):
    dst.data += gain * src.data


def crickets(buf, rng, count, gain=(0.15, 0.5)):
    """Хор сверчков: у каждого своя несущая и свой ритм (целое число повторов на цикл)."""
    for _ in range(count):
        carrier = rng.uniform(4100, 4900)
        chirp = cr.cricket_chirp(rng, carrier)
        g = rng.uniform(*gain)
        p = rng.uniform(-0.9, 0.9)
        for t in spaced_times(rng, buf.n, rng.uniform(0.35, 0.8), jitter=0.06):
            buf.place(chirp, t, gain=g * rng.uniform(0.8, 1.0), pan=p)


# ---------------------------------------------------------------- биомы


def forest(rng):
    """Лес: шелест листвы порывами, мягкий ветер, далёкие птицы, изредка дятел."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    l, r, env = wind_bed(rng, n, 120, 500, 0.08, 0.5)
    buf.add_bed(l, r, 0.5)
    # Листва: высокий шорох, «зернистый» от быстрой модуляции, громче в порывах.
    flutter_l = 1.0 + 0.6 * slow_mod(rng, n, 25.0)
    flutter_r = 1.0 + 0.6 * slow_mod(rng, n, 25.0)
    leaves_env = np.exp(1.2 * slow_mod(rng, n, 0.12)) * env
    buf.add_bed(
        band_noise(rng, n, 1500, 7000, tilt=-3) * flutter_l * leaves_env,
        band_noise(rng, n, 1500, 7000, tilt=-3) * flutter_r * leaves_env,
        0.45,
    )
    birds = Buf(LOOP_SECONDS)
    scatter_songs(birds, rng, {"tit": 2, "finch": 2, "warbler": 2, "chip": 3}, 10, gain=(0.15, 0.4))
    for t in spaced_times(rng, n, 15.0, jitter=0.4):
        birds.place(cr.woodpecker_drum(rng), t, gain=0.35, pan=rng.uniform(-0.8, 0.8))
    distant(rng, birds, hi=4500, t60=1.8)
    mix(buf, birds, 2.5)
    return finish(buf, RMS_BED)


def taiga(rng):
    """Тайга: глубокий шум хвои, ветер ниже тоном, редкий дятел и позывы."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    l, r, env = wind_bed(rng, n, 70, 350, 0.05, 0.7)
    buf.add_bed(l, r, 0.8)
    # Хвоя шумит мягче и ниже листвы: широкая полоса 300–2500 Гц без «зерна».
    hush_env = env * np.exp(0.6 * slow_mod(rng, n, 0.07))
    buf.add_bed(band_noise(rng, n, 300, 2500, tilt=-2) * hush_env, band_noise(rng, n, 300, 2500, tilt=-2) * hush_env, 0.5)
    life = Buf(LOOP_SECONDS)
    scatter_songs(life, rng, {"chip": 3, "tit": 1}, 5, gain=(0.1, 0.3))
    for t in spaced_times(rng, n, 12.0, jitter=0.4):
        life.place(cr.woodpecker_drum(rng), t, gain=0.4, pan=rng.uniform(-0.8, 0.8))
    distant(rng, life, hi=4000, t60=2.4, wet=0.8, dry=0.35)
    mix(buf, life, 2.0)
    return finish(buf, RMS_BED)


def steppe(rng):
    """Степь: сухой ветер по траве и стрёкот кузнечиков."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    l, r, env = wind_bed(rng, n, 400, 3200, 0.1, 0.6, tilt=-2)
    buf.add_bed(l, r, 0.55)
    buf.add_bed(*wind_bed(rng, n, 60, 250, 0.06, 0.5)[:2], 0.4)
    bugs = Buf(LOOP_SECONDS)
    for _ in range(7):
        g = rng.uniform(0.15, 0.5)
        p = rng.uniform(-0.9, 0.9)
        for t in spaced_times(rng, n, rng.uniform(3.0, 7.0), jitter=0.35):
            bugs.place(cr.grasshopper_buzz(rng, rng.uniform(0.8, 2.5)), t, gain=g, pan=p)
    mix(buf, bugs, 1.6)
    return finish(buf, RMS_BED)


def tundra(rng):
    """Тундра и снега: холодный пустой ветер — низкий гул, протяжный свист, ледяной шорох."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    l, r, env = wind_bed(rng, n, 40, 220, 0.05, 0.8)
    buf.add_bed(l, r, 0.9)
    # Свист: узкая полоса, частота медленно гуляет вместе с силой ветра.
    for ch_gain in ((0.7, 0.4), (0.35, 0.65)):
        fc = 520 * np.exp(0.35 * slow_mod(rng, n, 0.06)) * (0.9 + 0.1 * env / env.max())
        whistle = svf_bandpass(rng.standard_normal(n), fc, 22.0)
        whistle *= env / (np.sqrt(np.mean(whistle**2)) + 1e-12)
        buf.data[0] += 0.12 * ch_gain[0] * whistle
        buf.data[1] += 0.12 * ch_gain[1] * whistle
    snow_env = np.exp(1.5 * slow_mod(rng, n, 0.1))
    buf.add_bed(band_noise(rng, n, 3000, 9000) * snow_env, band_noise(rng, n, 3000, 9000) * snow_env, 0.12)
    return finish(buf, RMS_BED)


def swamp(rng):
    """Болото: хор лягушек, бульканье, тихий фон."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    buf.add_bed(*wind_bed(rng, n, 80, 600, 0.05, 0.4)[:2], 0.06)
    frogs = Buf(LOOP_SECONDS)
    for _ in range(6):  # каждая лягушка квакает в своём ритме и месте
        g = rng.uniform(0.3, 1.0)
        p = rng.uniform(-0.9, 0.9)
        for t in spaced_times(rng, n, rng.uniform(2.0, 5.0), jitter=0.4):
            frogs.place(cr.frog_croak(rng), t, gain=g * rng.uniform(0.7, 1.0), pan=p)
    distant(rng, frogs, lo=150, hi=4000, t60=1.2, wet=0.45, dry=0.8)
    mix(buf, frogs, 1.0)
    # Бульканье: редкие низкие пузыри газа (иногда парой).
    for t in poisson_times(rng, n, 0.6):
        g = rng.uniform(0.15, 0.4)
        p = rng.uniform(-0.7, 0.7)
        for k in range(rng.integers(1, 4)):
            buf.place(bubble(rng.uniform(150, 380), rng.uniform(0.06, 0.14), rise=1.5), t + k * 2600, g, p)
    return finish(buf, RMS_BED)


def coast(rng):
    """Побережье: накат волн с шипением пены и низкий гул моря."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    rumble_env = 1.0 + 0.3 * slow_mod(rng, n, 0.08)
    buf.add_bed(band_noise(rng, n, 30, 250) * rumble_env, band_noise(rng, n, 30, 250) * rumble_env, 0.6)
    for t in spaced_times(rng, n, 7.5, jitter=0.15):
        dur = rng.uniform(5.5, 7.5)
        m = int(dur * SR)
        tt = np.arange(m) / SR
        crest = rng.uniform(1.6, 2.4)  # момент удара волны, с
        swell = np.where(tt < crest, (tt / crest) ** 2, np.exp(-(tt - crest) / rng.uniform(1.2, 1.8)))
        fizz_env = np.where(tt < crest, 0.0, np.exp(-(tt - crest) / rng.uniform(1.8, 2.6)))
        fizz_env *= 1.0 - np.exp(-(np.maximum(tt - crest, 0)) / 0.05)
        body = filter_circular(rng.standard_normal(m), 120, 1800) * swell
        fizz = filter_circular(rng.standard_normal(m), 1800, 9000, tilt=-1) * fizz_env
        crash = filter_circular(rng.standard_normal(m), 200, 4000) * np.exp(-np.abs(tt - crest) / 0.25)
        wave_sig = body + 0.8 * fizz + 0.9 * crash
        fade = int(0.2 * SR)
        wave_sig[:fade] *= np.linspace(0, 1, fade)
        wave_sig[-fade:] *= np.linspace(1, 0, fade)
        buf.place(wave_sig / (np.max(np.abs(wave_sig)) + 1e-12), t, gain=rng.uniform(0.6, 1.0), pan=rng.uniform(-0.4, 0.4))
    return finish(buf, RMS_BED)


def river(rng):
    """Река: журчание — плотный рой мелких пузырьков поверх шума потока."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    flow_mod = 1.0 + 0.15 * slow_mod(rng, n, 0.3)
    buf.add_bed(band_noise(rng, n, 200, 2500, tilt=-2) * flow_mod, band_noise(rng, n, 200, 2500, tilt=-2) * flow_mod, 0.6)
    buf.add_bed(band_noise(rng, n, 2500, 8000) * 0.5, band_noise(rng, n, 2500, 8000) * 0.5, 0.25)
    # Журчание: свои пузырьки в каждом канале, чтобы поток звучал широко.
    for ch in range(2):
        drops = np.zeros(n)
        for t in poisson_times(rng, n, 70):
            sig = bubble(rng.uniform(600, 2600), rng.uniform(0.01, 0.035), rise=rng.uniform(0.8, 2.5))
            np.add.at(drops, (t + np.arange(len(sig))) % n, rng.uniform(0.05, 0.35) * sig)
        buf.data[ch] += 0.9 * drops
    return finish(buf, RMS_BED)


def lake(rng):
    """Озеро: тихие плески у берега, лёгкий ветерок."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    buf.add_bed(*wind_bed(rng, n, 100, 900, 0.07, 0.5)[:2], 0.08)
    for t in spaced_times(rng, n, 1.6, jitter=0.45):
        p = rng.uniform(-0.6, 0.6)
        g = rng.uniform(0.25, 0.7)
        buf.place(noise_burst(rng, rng.uniform(0.15, 0.35), 250, 1400, attack=0.2), t, g, p)
        if rng.random() < 0.5:  # двойной «шлёп»
            buf.place(noise_burst(rng, rng.uniform(0.1, 0.2), 400, 2200, attack=0.15), t + int(0.18 * SR), g * 0.6, p)
    for t in poisson_times(rng, n, 0.3):  # редкий плеск рыбы
        buf.place(bubble(rng.uniform(500, 900), 0.08, rise=1.2), t, 0.25, rng.uniform(-0.8, 0.8))
    return finish(buf, RMS_BED)


# ---------------------------------------------------------------- время суток (слой поверх биома)


def morning(rng):
    """Утро: густой рассветный хор птиц."""
    buf = Buf(LOOP_SECONDS)
    near = Buf(LOOP_SECONDS)
    scatter_songs(near, rng, {"tit": 2, "finch": 3, "warbler": 3, "blackbird": 1, "chip": 2}, 28, gain=(0.35, 0.9))
    far = Buf(LOOP_SECONDS)
    scatter_songs(far, rng, {"tit": 2, "finch": 2, "warbler": 3, "chip": 2}, 40, gain=(0.2, 0.5))
    distant(rng, far, hi=4500, t60=2.0, wet=0.8, dry=0.3)
    distant(rng, near, lo=200, hi=9000, t60=1.0, wet=0.25, dry=0.9)
    mix(buf, near, 1.0)
    mix(buf, far, 0.8)
    return finish(buf, RMS_LAYER)


def day(rng):
    """День: редкие песни, кукушка вдали, пролетающий шмель."""
    buf = Buf(LOOP_SECONDS)
    birds = Buf(LOOP_SECONDS)
    scatter_songs(birds, rng, {"tit": 1, "finch": 1, "warbler": 1, "chip": 2, "lark": 1}, 7, gain=(0.25, 0.6))
    for t in spaced_times(rng, buf.n, 30.0):
        birds.place(cr.song_cuckoo(rng), t, gain=0.35, pan=rng.uniform(-0.7, 0.7))
    distant(rng, birds, hi=6000, t60=1.6, wet=0.55, dry=0.6)
    mix(buf, birds, 1.0)
    for t in spaced_times(rng, buf.n, 14.0, jitter=0.3):
        buf.place(cr.bee_flyby(rng, rng.uniform(2.5, 4.0)), t, gain=0.25, pan=rng.uniform(-0.8, 0.8))
    return finish(buf, RMS_LAYER)


def evening(rng):
    """Вечер: дрозд поёт неторопливо, начинают первые сверчки."""
    buf = Buf(LOOP_SECONDS)
    birds = Buf(LOOP_SECONDS)
    scatter_songs(birds, rng, {"blackbird": 5, "chip": 1}, 9, gain=(0.4, 0.9))
    distant(rng, birds, lo=250, hi=6000, t60=2.2, wet=0.6, dry=0.6)
    mix(buf, birds, 1.0)
    bugs = Buf(LOOP_SECONDS)
    crickets(bugs, rng, 3, gain=(0.08, 0.2))
    mix(buf, bugs, 1.0)
    return finish(buf, RMS_LAYER)


def night(rng):
    """Ночь: хор сверчков и редкое уханье совы."""
    buf = Buf(LOOP_SECONDS)
    bugs = Buf(LOOP_SECONDS)
    crickets(bugs, rng, 12, gain=(0.08, 0.35))
    distant(rng, bugs, lo=2000, hi=9000, t60=0.8, wet=0.3, dry=0.9)
    mix(buf, bugs, 1.0)
    for t in spaced_times(rng, buf.n, 15.0, jitter=0.3):
        owl = cr.owl_hoot(rng)
        owl_buf = Buf(LOOP_SECONDS)
        owl_buf.place(owl, t, gain=1.0, pan=rng.uniform(-0.7, 0.7))
        distant(rng, owl_buf, lo=200, hi=2500, t60=2.5, wet=0.6, dry=0.7)
        mix(buf, owl_buf, 0.9)
    return finish(buf, RMS_LAYER)


# ---------------------------------------------------------------- погода


def rain(rng):
    """Дождь: ровный шум и плотная россыпь капель (ближние звонче, дальние глуше)."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    intensity = 1.0 + 0.2 * slow_mod(rng, n, 0.1)
    buf.add_bed(band_noise(rng, n, 500, 9000, tilt=-3) * intensity, band_noise(rng, n, 500, 9000, tilt=-3) * intensity, 0.5)
    kt = np.arange(int(0.012 * SR)) / SR
    for ch in range(2):
        click = filter_circular(np.pad(rng.standard_normal(len(kt)), (0, 512)), 2000, 10000)[: len(kt)] * np.exp(-kt / 0.0015)
        plip_f = rng.uniform(2500, 3500)
        plip = np.sin(2 * np.pi * plip_f * kt * (1 + 8 * kt)) * np.exp(-kt / 0.003)
        times = poisson_times(rng, n, 220)
        amps = rng.uniform(0.05, 0.5, len(times)) ** 2
        drops = impulse_conv(n, times, amps, click)
        t2 = poisson_times(rng, n, 25)
        drops += impulse_conv(n, t2, rng.uniform(0.05, 0.3, len(t2)), plip)
        buf.data[ch] += 1.2 * drops * intensity
    return finish(buf, RMS_LAYER)


def wind_strong(rng):
    """Сильный ветер: мощные порывы, гул и завывание."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    gust = slow_mod(rng, n, 0.12)
    env = np.exp(1.0 * gust)
    for ch in range(2):
        fc = 350 * np.exp(0.7 * gust + 0.15 * slow_mod(rng, n, 0.5))
        body = svf_bandpass(band_noise(rng, n, 40, 4000, tilt=-3), fc, 1.4)
        howl = svf_bandpass(rng.standard_normal(n), fc * 2.2, 14.0)
        howl /= np.sqrt(np.mean(howl**2)) + 1e-12
        body /= np.sqrt(np.mean(body**2)) + 1e-12
        rumble = band_noise(rng, n, 25, 120)
        buf.data[ch] += env * (body + 0.25 * howl) + 0.5 * rumble * env
    return finish(buf, RMS_LAYER + 2.0)


# ---------------------------------------------------------------- новые биомы (#222): только база,
# живность звучит отдельными событиями (assets/audio/events/, scripts/view/audio/biome_soundscape.gd).


def jungle(rng):
    """Джунгли: влажный тёплый воздух, мягкий шелест крупной листвы, ровный звон насекомых, капель."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    l, r, env = wind_bed(rng, n, 80, 400, 0.05, 0.35)
    buf.add_bed(l, r, 0.35)
    leaves_env = np.exp(0.8 * slow_mod(rng, n, 0.09)) * env
    buf.add_bed(band_noise(rng, n, 700, 4000, tilt=-4) * leaves_env, band_noise(rng, n, 700, 4000, tilt=-4) * leaves_env, 0.3)
    # Звон насекомых: несколько «голосов» с несущей 3–7 кГц и медленным нарастанием, каждый со своей стороны.
    for _ in range(6):
        carrier = rng.uniform(3000, 7000)
        rate = rng.uniform(30, 90)
        t = np.arange(n) / SR
        pulses = 0.6 + 0.4 * np.sin(2 * np.pi * round(rate * LOOP_SECONDS) / LOOP_SECONDS * t)
        tone = filter_circular(rng.standard_normal(n), carrier * 0.95, carrier * 1.05, order=3)
        tone /= np.sqrt(np.mean(tone**2)) + 1e-12
        swell = np.exp(0.8 * slow_mod(rng, n, 0.05))
        p = rng.uniform(-0.9, 0.9)
        buf.data[0] += 0.05 * tone * pulses * swell * np.cos((p + 1) * np.pi / 4)
        buf.data[1] += 0.05 * tone * pulses * swell * np.sin((p + 1) * np.pi / 4)
    drips = Buf(LOOP_SECONDS)
    for t in poisson_times(rng, n, 1.2):
        drips.place(bubble(rng.uniform(1100, 2400), rng.uniform(0.02, 0.04), rise=2.0), t, rng.uniform(0.05, 0.2), rng.uniform(-0.9, 0.9))
    distant(rng, drips, lo=600, hi=8000, t60=1.2, wet=0.5, dry=0.7)
    mix(buf, drips, 1.0)
    return finish(buf, RMS_BED)


def savanna(rng):
    """Саванна: тёплый ветер по высокой сухой траве, далёкий ровный стрёкот, простор."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    l, r, env = wind_bed(rng, n, 300, 2400, 0.07, 0.5, tilt=-3)
    buf.add_bed(l, r, 0.5)
    buf.add_bed(*wind_bed(rng, n, 50, 200, 0.04, 0.4)[:2], 0.35)
    bugs = Buf(LOOP_SECONDS)
    for _ in range(4):
        g = rng.uniform(0.1, 0.3)
        p = rng.uniform(-0.9, 0.9)
        for t in spaced_times(rng, n, rng.uniform(4.0, 8.0), jitter=0.35):
            bugs.place(cr.grasshopper_buzz(rng, rng.uniform(1.5, 3.5)), t, gain=g, pan=p)
    distant(rng, bugs, lo=3000, hi=10000, t60=1.0, wet=0.4, dry=0.6)
    mix(buf, bugs, 1.0)
    return finish(buf, RMS_BED)


def desert(rng):
    """Пустыня: почти тишина — низкий гул ветра и шорох песка в порывах."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    l, r, env = wind_bed(rng, n, 35, 180, 0.04, 0.9)
    buf.add_bed(l, r, 0.8)
    sand_env = np.maximum(env - 0.8, 0.0) ** 1.5 + 0.05
    buf.add_bed(band_noise(rng, n, 2000, 8000, tilt=-2) * sand_env, band_noise(rng, n, 2000, 8000, tilt=-2) * np.roll(sand_env, int(0.3 * SR)), 0.35)
    return finish(buf, RMS_BED - 2.0)


def mountain(rng):
    """Горы: ветер на высоте — гулкий, с завыванием в скалах и долгим эхом."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    gust = slow_mod(rng, n, 0.06)
    env = np.exp(0.8 * gust)
    for ch in range(2):
        body = band_noise(rng, n, 50, 600, tilt=-2)
        fc = 700 * np.exp(0.4 * gust + 0.1 * slow_mod(rng, n, 0.3))
        howl = svf_bandpass(rng.standard_normal(n), fc, 18.0)
        howl /= np.sqrt(np.mean(howl**2)) + 1e-12
        buf.data[ch] += env * (0.8 * body + 0.15 * howl)
    hollow = Buf(LOOP_SECONDS)
    hollow.data[:] = buf.data
    distant(rng, hollow, lo=80, hi=2500, t60=3.0, wet=0.9, dry=0.0)
    mix(buf, hollow, 0.5)
    return finish(buf, RMS_BED)


SOUNDS = {
    # биомы
    "forest": forest,
    "taiga": taiga,
    "steppe": steppe,
    "tundra": tundra,
    "swamp": swamp,
    "coast": coast,
    "river": river,
    "lake": lake,
    # время суток
    "morning": morning,
    "day": day,
    "evening": evening,
    "night": night,
    # погода
    "rain": rain,
    "wind_strong": wind_strong,
    # новые биомы (#222) — в конце, чтобы seed прежних звуков не сдвинулся
    "jungle": jungle,
    "savanna": savanna,
    "desert": desert,
    "mountain": mountain,
}


def write_ogg(stereo, path):
    """float32 [2, n] → 16-бит WAV во временный файл → Ogg Vorbis через ffmpeg."""
    pcm = np.clip(stereo.T * 32767.0, -32768, 32767).astype("<i2")
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = os.path.join(tmp, "tmp.wav")
        with wave.open(wav_path, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        cmd = ["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis", "-q:a", OGG_QUALITY, path]
        subprocess.run(cmd, check=True)


def main(names):
    os.makedirs(OUT_DIR, exist_ok=True)
    for i, name in enumerate(SOUNDS):
        if names and name not in names:
            continue
        rng = np.random.default_rng(1000 + i)
        stereo = SOUNDS[name](rng)
        path = os.path.join(out_dir("nature", name), name + ".ogg")  # заменённые записями (#231) — в synth/
        write_ogg(stereo, path)
        print("%-12s %5.1f с  -> %s" % (name, stereo.shape[1] / SR, os.path.relpath(path, ROOT)))


if __name__ == "__main__":
    main(sys.argv[1:])
