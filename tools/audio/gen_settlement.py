"""Генератор звуков поселений и стоянок (этап K2, задача #159).

Запуск из корня проекта:
    python3 tools/audio/gen_settlement.py              # все звуки
    python3 tools/audio/gen_settlement.py fire flint   # только выбранные
Результат: assets/audio/settlements/<имя>.ogg — бесшовные циклы 30 с (стерео, 44,1 кГц, Ogg Vorbis).
Нужны numpy, scipy и ffmpeg. Проверка: python3 tools/audio/check_audio.py.

Каждый файл — один слой жизни поселения. Какие слои звучат и насколько громко (по эпохе,
занятиям, размеру поселения и часу) — решает микшер scripts/view/audio/settlement_ambience.gd.
"""

import os
import sys

import numpy as np

import voice as vc
from gen_nature import write_ogg
from synth import SR, Buf, band_noise, circ_reverb, filter_circular, finish, out_dir, poisson_times, slow_mod, spaced_times

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "audio", "settlements")
LOOP_SECONDS = 30.0

# Целевая громкость (RMS, dBFS). Сплошные слои (костёр, гул голосов) — как фоны природы,
# редкие события (лай, удары) — тише по среднему, их пики ограничивает finish().
RMS_BED = -26.0
RMS_EVENTS = -29.0


# ---------------------------------------------------------------- общие приёмы


def place_far(buf, rng, sig, t, gain, pan, lo=120, hi=5000):
    """Положить событие «чуть поодаль»: срезать края спектра (отражения — в yard())."""
    sig = filter_circular(np.concatenate([sig, np.zeros(512)]), lo, hi)
    buf.place(sig, t, gain=gain, pan=pan)


def yard(buf, rng, t60=0.9, wet=0.35, dry=0.85, lo=80, hi=7000):
    """Открытое место между жилищами: короткие отражения, края спектра чуть срезаны."""
    for ch in range(2):
        x = filter_circular(buf.data[ch], lo, hi)
        buf.data[ch] = dry * x + wet * circ_reverb(x, t60, rng)


def modes(rng, freqs, decays, amps, dur, sr=SR):
    """Удар по твёрдому телу: сумма затухающих мод (частоты, времена затухания, амплитуды)."""
    m = int(dur * sr)
    t = np.arange(m) / sr
    y = np.zeros(m)
    for f, d, a in zip(freqs, decays, amps):
        y += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 2 * np.pi)) * np.exp(-t / d)
    fade = min(m, int(0.0015 * sr))
    y[:fade] *= np.linspace(0, 1, fade)
    return y


def click(rng, dur, lo, hi, decay):
    """Щелчок: короткий шум в полосе с быстрым спадом."""
    m = max(16, int(dur * SR))
    t = np.arange(m) / SR
    y = filter_circular(rng.standard_normal(m + 256), lo, hi)[:m] * np.exp(-t / decay)
    y[:4] *= np.linspace(0, 1, 4)
    return y / (np.max(np.abs(y)) + 1e-12)


def quiet_seam(stereo, window=0.25):
    """Сдвинуть начало цикла в самое тихое место (буфер кольцевой — бесшовность не меняется).

    У редких событий (удары, лай) стык мог прийтись на середину удара: начало и конец цикла
    тогда звучат по-разному, а при первом запуске звук начинался бы с полуслова.
    """
    w = int(window * SR)
    power = np.sum(stereo**2, axis=0)
    csum = np.concatenate([[0.0], np.cumsum(np.concatenate([power, power[:w]]))])
    energy = csum[w : w + len(power)] - csum[: len(power)]
    start = int(np.argmin(energy)) + w // 2
    return np.roll(stereo, -start, axis=1)


def bouts(rng, n, every, length, gap_jitter=0.4):
    """Моменты начала «подходов» работы (бесшовно по кругу) и сколько ударов в каждом."""
    starts = spaced_times(rng, n, every, jitter=gap_jitter)
    return [(s, int(rng.integers(length[0], length[1] + 1))) for s in starts]


# ---------------------------------------------------------------- костёр


def fire(rng):
    """Костёр: глухое дыхание пламени, тихое шипение, частый треск и редкие «выстрелы» углей."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    breath = np.exp(0.6 * slow_mod(rng, n, 0.6))
    buf.add_bed(band_noise(rng, n, 50, 380) * breath, band_noise(rng, n, 50, 380) * np.roll(breath, 900), 0.55)
    hiss = 1.0 + 0.3 * slow_mod(rng, n, 1.5)
    buf.add_bed(band_noise(rng, n, 2500, 7000, tilt=-2) * hiss, band_noise(rng, n, 2500, 7000, tilt=-2) * hiss, 0.06)
    # Треск: много мелких щелчков, громкость по степенному закону (редкие громкие).
    for t in poisson_times(rng, n, 9.0):
        g = 0.08 + 0.6 * rng.random() ** 4
        sig = click(rng, rng.uniform(0.002, 0.008), 1200, 9000, rng.uniform(0.0007, 0.002))
        buf.place(sig, t, gain=g, pan=rng.uniform(-0.35, 0.35))
        if rng.random() < 0.25:  # сухая ветка трещит очередью
            for k in range(int(rng.integers(2, 6))):
                buf.place(sig, t + int(rng.uniform(0.01, 0.05) * SR) * (k + 1), gain=g * 0.6, pan=rng.uniform(-0.3, 0.3))
    # Угли «стреляют»: щелчок с коротким звонким хвостом.
    for t in poisson_times(rng, n, 0.35):
        pop = click(rng, 0.012, 600, 6000, 0.003)
        pop = pop + 0.3 * modes(rng, [rng.uniform(900, 1800)], [0.012], [1.0], 0.04)[: len(pop)]
        buf.place(pop, t, gain=rng.uniform(0.5, 0.9), pan=rng.uniform(-0.3, 0.3))
    # Изредка оседает полено: глухой шорох-удар.
    for t in spaced_times(rng, n, 14.0, jitter=0.4):
        thud = click(rng, 0.25, 80, 900, 0.07)
        buf.place(thud, t, gain=0.35, pan=rng.uniform(-0.2, 0.2))
    return finish(buf, RMS_BED)


# ---------------------------------------------------------------- голоса


def talk(buf, rng, speakers, density, near=1.0):
    """Разговоры: каждый говорящий — в своём месте и со своими паузами."""
    who_pool = ["man", "man", "woman", "woman", "woman", "man"]
    for s in range(speakers):
        who = who_pool[s % len(who_pool)]
        pan = rng.uniform(-0.85, 0.85)
        gain = rng.uniform(0.4, 1.0) * near
        pitch_mul = rng.uniform(0.9, 1.12)
        # Плотность: какую долю времени человек говорит.
        for t in spaced_times(rng, buf.n, rng.uniform(2.5, 5.0) / density, jitter=0.45):
            syl = int(rng.integers(3, 12))
            p = vc.phrase(rng, who, syl, rate=rng.uniform(3.8, 5.5), pitch_mul=pitch_mul, rise=rng.choice([0.0, 0.0, 0.25]))
            place_far(buf, rng, p, t, gain * rng.uniform(0.7, 1.0), pan, lo=150, hi=3800)
        if rng.random() < 0.6:  # кто-то смеётся раз-другой за цикл
            for t in spaced_times(rng, buf.n, rng.uniform(12, 25), jitter=0.4):
                place_far(buf, rng, vc.laugh(rng, who), t, gain * 0.7, pan, lo=150, hi=4000)


def voices_few(rng):
    """Стоянка, несколько человек: разговор у костра, слова не разобрать."""
    buf = Buf(LOOP_SECONDS)
    talk(buf, rng, 4, 0.75)
    yard(buf, rng, t60=0.7, wet=0.25, dry=0.9, lo=120, hi=4500)
    return finish(buf, RMS_BED)


def voices_crowd(rng):
    """Большое поселение: ровный гул многих голосов вдали и несколько ближних разговоров."""
    buf = Buf(LOOP_SECONDS)
    far = Buf(LOOP_SECONDS)
    talk(far, rng, 16, 1.3, near=0.8)
    yard(far, rng, t60=1.4, wet=0.7, dry=0.45, lo=150, hi=2800)
    near = Buf(LOOP_SECONDS)
    talk(near, rng, 3, 0.9)
    yard(near, rng, t60=0.8, wet=0.3, dry=0.9, lo=120, hi=4200)
    buf.data += far.data * 1.0 + near.data * 0.6
    # Оклики через всё поселение.
    for t in spaced_times(rng, buf.n, 9.0, jitter=0.45):
        who = rng.choice(["man", "woman"])
        one = Buf(LOOP_SECONDS)
        one.place(vc.call_out(rng, who), t, gain=0.5, pan=rng.uniform(-0.8, 0.8))
        yard(one, rng, t60=1.6, wet=0.6, dry=0.5, lo=200, hi=3500)
        buf.data += one.data
    return finish(buf, RMS_BED)


def children(rng):
    """Дети: оклики, смех, беготня (шаги) — то ближе, то дальше."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    for t in spaced_times(rng, n, 3.2, jitter=0.5):
        r = rng.random()
        pan = rng.uniform(-0.9, 0.9)
        g = rng.uniform(0.4, 1.0)
        if r < 0.4:
            sig = vc.laugh(rng, "child")
        elif r < 0.75:
            sig = vc.call_out(rng, "child", rng.uniform(0.25, 0.5))
        else:
            sig = vc.phrase(rng, "child", int(rng.integers(2, 6)), rate=6.0, rise=0.3)
        place_far(buf, rng, sig, t, g, pan, lo=200, hi=4500)
    # Беготня: серия быстрых мягких шагов по утоптанной земле.
    for t in spaced_times(rng, n, 6.0, jitter=0.5):
        pan = rng.uniform(-0.8, 0.8)
        step = 0.0
        for k in range(int(rng.integers(5, 12))):
            buf.place(click(rng, 0.05, 60, 1500, 0.012), t + int(step * SR), gain=0.25, pan=pan + 0.05 * k * rng.choice([-1, 1]))
            step += rng.uniform(0.13, 0.19)
    yard(buf, rng, t60=1.0, wet=0.4, dry=0.8, lo=150, hi=5000)
    return finish(buf, RMS_EVENTS)


def dogs(rng):
    """Собаки: редкий лай вдали (1–4 «гав» подряд), иногда отвечает другая."""
    buf = Buf(LOOP_SECONDS)
    for t in spaced_times(rng, buf.n, 9.0, jitter=0.45):
        pan = rng.uniform(-0.9, 0.9)
        g = rng.uniform(0.5, 1.0)
        at = t
        for k in range(int(rng.integers(1, 5))):
            buf.place(vc.bark(rng), at, gain=g, pan=pan)
            at += int(rng.uniform(0.25, 0.45) * SR)
        if rng.random() < 0.35:  # отвечает собака на другом краю
            buf.place(vc.bark(rng), at + int(rng.uniform(0.6, 1.2) * SR), gain=g * 0.5, pan=-pan)
    yard(buf, rng, t60=1.8, wet=0.7, dry=0.45, lo=200, hi=3500)
    return finish(buf, RMS_EVENTS)


# ---------------------------------------------------------------- работа


def flint(rng):
    """Обработка камня: звонкие «тик-ток» ударов отбойником по кремню, сериями; мелкая ретушь."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    for worker in range(2):
        pan = rng.uniform(-0.7, 0.7)
        base = rng.uniform(2200, 3400)
        for start, hits in bouts(rng, n, rng.uniform(6.0, 9.0), (3, 9)):
            at = start
            for _ in range(hits):
                f = base * rng.uniform(0.92, 1.08)
                tone = modes(rng, [f, f * 1.47, f * 2.03], [0.012, 0.008, 0.005], [1.0, 0.5, 0.25], 0.06)
                hit = 0.6 * tone + 0.5 * click(rng, 0.06, 1500, 8000, 0.004)[: len(tone)]
                place_far(buf, rng, hit, at, rng.uniform(0.5, 1.0), pan, lo=400, hi=7500)
                at += int(rng.uniform(0.55, 1.1) * SR)
            # Ретушь: частые тихие скребки и щелчки (отжим мелких чешуек).
            for _ in range(int(rng.integers(4, 12))):
                at += int(rng.uniform(0.12, 0.3) * SR)
                place_far(buf, rng, click(rng, 0.015, 2500, 8000, 0.002), at, 0.18, pan, lo=800, hi=8000)
    yard(buf, rng, t60=0.6, wet=0.25, dry=0.9)
    return finish(buf, RMS_EVENTS)


def chopping(rng):
    """Рубка дерева: глухой «тук» топора в древесину сериями, треск раскола, эхо от леса."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    for worker in range(2):
        pan = rng.uniform(-0.75, 0.75)
        body = rng.uniform(170, 260)
        for start, hits in bouts(rng, n, rng.uniform(9.0, 13.0), (5, 12)):
            at = start
            for k in range(hits):
                tone = modes(
                    rng,
                    [body * rng.uniform(0.95, 1.05), body * 2.7, rng.uniform(700, 1100)],
                    [0.05, 0.025, 0.012],
                    [1.0, 0.45, 0.5],
                    0.2,
                )
                knock = click(rng, 0.2, 300, 4000, 0.01)
                hit = tone + 0.8 * knock
                place_far(buf, rng, hit, at, rng.uniform(0.6, 1.0), pan, lo=90, hi=5000)
                at += int(rng.uniform(1.0, 1.5) * SR)
            # Чурбак раскололся: сухой треск.
            crack = click(rng, 0.18, 400, 5000, 0.04) * (1 + 0.5 * np.sin(np.linspace(0, 40, int(0.18 * SR))))
            place_far(buf, rng, crack, at - int(0.5 * SR), 0.5, pan, lo=200, hi=5000)
    yard(buf, rng, t60=1.6, wet=0.55, dry=0.75, lo=80, hi=6000)
    return finish(buf, RMS_EVENTS)


def pottery(rng):
    """Гончары: шлепки по мокрой глине, похлопывание лопаткой, изредка стук по сухому горшку."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    pan = rng.uniform(-0.5, 0.5)
    for start, hits in bouts(rng, n, 5.0, (6, 14)):
        at = start
        for _ in range(hits):
            slap = click(rng, 0.06, 150, 2200, 0.012)
            place_far(buf, rng, slap, at, rng.uniform(0.5, 0.9), pan, lo=100, hi=3000)
            at += int(rng.uniform(0.22, 0.32) * SR)
    # Мнут ком глины: влажные глухие «чвак».
    for t in spaced_times(rng, n, 7.0, jitter=0.5):
        squish = click(rng, 0.14, 100, 1200, 0.05)
        place_far(buf, rng, squish, t, 0.45, -pan, lo=80, hi=1500)
    # Готовый сухой горшок: глиняный звон при постукивании (проверяют, нет ли трещин).
    for t in spaced_times(rng, n, 11.0, jitter=0.4):
        f = rng.uniform(700, 1100)
        for k in range(2):
            ring = modes(rng, [f, f * 2.31, f * 3.9], [0.09, 0.05, 0.03], [1.0, 0.4, 0.2], 0.3)
            place_far(buf, rng, ring, t + int(k * 0.3 * SR), 0.3, pan * 0.5, lo=300, hi=5000)
    yard(buf, rng, t60=0.6, wet=0.2, dry=0.9)
    return finish(buf, RMS_EVENTS)


def quern(rng):
    """Зернотёрка: камень ходит взад-вперёд по камню — шершавый скрежет, ровный ритм."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    for worker in range(2):
        pan = rng.uniform(-0.6, 0.6)
        period = rng.uniform(0.9, 1.3)
        for start, strokes in bouts(rng, n, rng.uniform(10.0, 14.0), (6, 12)):
            at = start
            for _ in range(strokes):
                dur = period * rng.uniform(0.4, 0.5)
                m = int(dur * SR)
                tt = np.linspace(0, 1, m)
                grit = 1.0 + 0.8 * np.abs(filter_circular(rng.standard_normal(m), 30, 400))  # «зернистость»
                scrape = filter_circular(rng.standard_normal(m), 400, 4500, tilt=-2) * grit
                scrape *= np.sin(np.pi * tt) ** 1.5
                place_far(buf, rng, scrape / (np.max(np.abs(scrape)) + 1e-12), at, rng.uniform(0.4, 0.7), pan, lo=300, hi=5000)
                at += int(period * 0.5 * SR)
    yard(buf, rng, t60=0.5, wet=0.2, dry=0.9)
    return finish(buf, RMS_EVENTS)


def livestock(rng):
    """Скот: блеяние коз и овец, редкое мычание, деревянные колотушки на шеях."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    for t in spaced_times(rng, n, 3.0, jitter=0.5):
        kind = "goat" if rng.random() < 0.5 else "sheep"
        place_far(buf, rng, vc.bleat(rng, kind), t, rng.uniform(0.35, 0.9), rng.uniform(-0.9, 0.9), lo=200, hi=4500)
    for t in spaced_times(rng, n, 12.0, jitter=0.4):
        place_far(buf, rng, vc.moo(rng), t, 0.8, rng.uniform(-0.7, 0.7), lo=60, hi=3000)
    # Деревянные колотушки: глухие «ток-ток», когда животное идёт.
    for t in spaced_times(rng, n, 5.0, jitter=0.5):
        pan = rng.uniform(-0.8, 0.8)
        f = rng.uniform(550, 850)
        at = t
        for _ in range(int(rng.integers(2, 7))):
            tok = modes(rng, [f, f * 2.6], [0.025, 0.012], [1.0, 0.4], 0.1)
            buf.place(tok, at, gain=0.2, pan=pan)
            at += int(rng.uniform(0.3, 0.6) * SR)
    # Шорох копыт и жевание — тихий фон стада.
    herd = 1.0 + 0.5 * slow_mod(rng, n, 0.3)
    buf.add_bed(band_noise(rng, n, 300, 2500) * herd, band_noise(rng, n, 300, 2500) * herd, 0.02)
    yard(buf, rng, t60=1.2, wet=0.45, dry=0.8, lo=60, hi=5000)
    return finish(buf, RMS_EVENTS)


def copper(rng):
    """Медный век: звон молотка по меди на каменной наковальне и вздохи мехов у горна."""
    buf = Buf(LOOP_SECONDS)
    n = buf.n
    pan = rng.uniform(-0.4, 0.4)
    for start, hits in bouts(rng, n, 7.0, (4, 10)):
        at = start
        f = rng.uniform(1700, 2300)
        for _ in range(hits):
            ring = modes(rng, [f, f * 1.73, f * 2.58, f * 3.1], [0.25, 0.15, 0.08, 0.05], [1.0, 0.5, 0.3, 0.15], 0.7)
            thud = click(rng, 0.7, 100, 1500, 0.02)
            hit = 0.55 * ring + 0.6 * thud
            place_far(buf, rng, hit, at, rng.uniform(0.6, 1.0), pan, lo=150, hi=6500)
            at += int(rng.uniform(0.45, 0.7) * SR)
    # Меха: мягкое «ф-ф-ух» с гулом пламени в горне.
    for t in spaced_times(rng, n, 2.2, jitter=0.2):
        m = int(1.1 * SR)
        tt = np.linspace(0, 1, m)
        puff = filter_circular(rng.standard_normal(m), 80, 1200, tilt=-3) * np.sin(np.pi * tt) ** 2
        buf.place(puff / (np.max(np.abs(puff)) + 1e-12), t, gain=0.18, pan=-pan)
    yard(buf, rng, t60=0.9, wet=0.3, dry=0.85)
    return finish(buf, RMS_EVENTS)


SOUNDS = {
    "fire": fire,
    "voices_few": voices_few,
    "voices_crowd": voices_crowd,
    "children": children,
    "dogs": dogs,
    "flint": flint,
    "chopping": chopping,
    "pottery": pottery,
    "quern": quern,
    "livestock": livestock,
    "copper": copper,
}


def main(names):
    os.makedirs(OUT_DIR, exist_ok=True)
    for i, name in enumerate(SOUNDS):
        if names and name not in names:
            continue
        rng = np.random.default_rng(2000 + i)
        stereo = quiet_seam(SOUNDS[name](rng))
        path = os.path.join(out_dir("settlements", name), name + ".ogg")  # заменённые записями (#231) — в synth/
        write_ogg(stereo, path)
        print("%-12s %5.1f с  -> %s" % (name, stereo.shape[1] / SR, os.path.relpath(path, ROOT)))


if __name__ == "__main__":
    main(sys.argv[1:])
