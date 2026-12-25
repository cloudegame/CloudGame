"""Генератор моно-циклов для источников звука в пространстве (#222, 3D): костёр, река, водопад, стадо, поселение.

Запуск из корня проекта:
    python3 tools/audio/gen_spatial.py [имя ...]
Результат: assets/audio/spatial/<имя>.ogg — моно, 44,1 кГц, бесшовные циклы 30 с.
Моно нужно AudioStreamPlayer3D: стерео-позицию и затухание по расстоянию даёт движок
(пресеты — scripts/view/audio/spatial_sound.gd). Рецепты костра, стада, голосов и реки — те же,
что у стерео-фонов (gen_settlement.py, gen_nature.py): каналы сводятся в один (бесшовность сохраняется,
буфер кольцевой). Водопад — свой рецепт.
"""

import os
import sys

import numpy as np

import gen_nature as gn
import gen_settlement as gs
from gen_events import write_mono_ogg
from synth import SR, Buf, band_noise, bubble, finish, out_dir, poisson_times, slow_mod

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "audio", "spatial")
RMS_SOURCE = -22.0  # громкость источника вблизи (dBFS); дальше её уменьшает движок по расстоянию


def waterfall(rng):
    """Водопад: мощный ровный рёв падающей воды, низкий гул удара и брызги."""
    buf = Buf(gn.LOOP_SECONDS)
    n = buf.n
    roar_mod = 1.0 + 0.08 * slow_mod(rng, n, 0.4)
    roar = band_noise(rng, n, 150, 6000, tilt=-3) * roar_mod
    thud = band_noise(rng, n, 30, 160) * (1.0 + 0.2 * slow_mod(rng, n, 0.8))
    spray = band_noise(rng, n, 3000, 10000) * (1.0 + 0.3 * slow_mod(rng, n, 2.0))
    mono = 0.8 * roar + 0.6 * thud + 0.25 * spray
    drops = np.zeros(n)
    for t in poisson_times(rng, n, 40):
        sig = bubble(rng.uniform(400, 1600), rng.uniform(0.01, 0.03), rise=1.5)
        np.add.at(drops, (t + np.arange(len(sig))) % n, rng.uniform(0.05, 0.25) * sig)
    buf.add_bed(mono + 0.6 * drops)
    return finish(buf, gn.RMS_BED)


SOURCES = {
    "fire": gs.fire,
    "river": gn.river,
    "waterfall": waterfall,
    "herd": gs.livestock,
    "settlement": gs.voices_crowd,
}


def to_mono(stereo):
    """Свести стерео в моно и выровнять громкость (RMS_SOURCE, пик не выше -3 dBFS)."""
    mono = stereo.mean(axis=0).astype(float)
    buf = Buf(gn.LOOP_SECONDS)
    buf.data = np.stack([mono, mono])
    return finish(buf, RMS_SOURCE)[0]


def main(names):
    os.makedirs(OUT_DIR, exist_ok=True)
    for i, name in enumerate(SOURCES):
        if names and name not in names:
            continue
        rng = np.random.default_rng(7000 + i)
        mono = to_mono(SOURCES[name](rng))
        path = os.path.join(out_dir("spatial", name), name + ".ogg")  # заменённые записями (#231) — в synth/
        write_mono_ogg(mono, path)
        print("%-11s %5.1f с  -> %s" % (name, len(mono) / SR, os.path.relpath(path, ROOT)))


if __name__ == "__main__":
    main(sys.argv[1:])
