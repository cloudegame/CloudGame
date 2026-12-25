"""Проверка сведения «без ушей» (этап K2, #159): поселение и интерфейс не перекрикивают природу.

Запуск из корня проекта:
    python3 tools/audio/mix_check.py
Код выхода 0 — сведение в норме, 1 — есть замечания.

Громкости слоёв берутся из SOUND_DB микшеров (scripts/view/audio/*.gd), RMS — из самих файлов.
- Природа: средняя громкость биомов (биом + слой времени суток «день»).
- Поселение: худший случай — все слои сразу на полном уровне (на деле их всегда меньше),
  природа под ним притихает на NATURE_DUCK_DB. Сумма не должна быть громче природы больше чем на 3 дБ,
  а самый громкий слой — громче природы вовсе.
- Интерфейс: пик каждого звука с громкостью из EVENTS тише типичного пика фона природы.
"""

import os
import re
import sys

import numpy as np

from check_audio import db, decode

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
AUDIO = os.path.join(ROOT, "assets", "audio")
VIEW = os.path.join(ROOT, "scripts", "view", "audio")
SETTLEMENT_OVER_NATURE_DB = 3.0  # все слои поселения вместе — не громче природы больше чем на столько
NATURE_BIOMES = ["forest", "taiga", "steppe", "tundra", "swamp", "coast", "river", "lake", "jungle", "savanna", "desert", "mountain"]


def gd_dict(path, name, pattern=r'"(\w+)": (-?[\d.]+)'):
    """Словарь «имя: число» из константы name GDScript-файла."""
    text = open(path, encoding="utf-8").read()
    m = re.search(r"const %s := \{(.*?)\n\}" % name, text, re.S)
    return {k: float(v) for k, v in re.findall(pattern, m.group(1))}


def gd_const(path, name):
    text = open(path, encoding="utf-8").read()
    return float(re.search(r"const %s := (-?[\d.]+)" % name, text).group(1))


def file_stats(path):
    x = decode(path)
    return db(np.sqrt(np.mean(x**2))), db(np.percentile(np.abs(x), 99.9))


def power(dbs):
    return 10 * np.log10(sum(10 ** (d / 10) for d in dbs))


def main():
    problems = []
    nature_db = gd_dict(os.path.join(VIEW, "nature_ambience.gd"), "SOUND_DB")
    beds = []
    peaks = []
    for b in NATURE_BIOMES:
        rms, peak = file_stats(os.path.join(AUDIO, "nature", b + ".ogg"))
        day_rms, _ = file_stats(os.path.join(AUDIO, "nature", "day.ogg"))
        beds.append(power([rms + nature_db[b], day_rms + nature_db["day"]]))
        peaks.append(peak + nature_db[b])
    nature = float(np.mean(beds))
    nature_peak = float(np.median(peaks))
    print("Природа: средняя громкость %.1f dBFS (по биомам %.1f…%.1f), типичный пик %.1f" % (nature, min(beds), max(beds), nature_peak))

    sa = os.path.join(VIEW, "settlement_ambience.gd")
    settle_db = gd_dict(sa, "SOUND_DB")
    duck = gd_const(sa, "NATURE_DUCK_DB")
    layers = []
    for layer, gain in sorted(settle_db.items()):
        rms, _ = file_stats(os.path.join(AUDIO, "settlements", layer + ".ogg"))
        layers.append(rms + gain)
        print("  поселение %-13s %6.1f dBFS" % (layer, rms + gain))
        if rms + gain > nature:
            problems.append("слой %s (%.1f) громче природы (%.1f)" % (layer, rms + gain, nature))
    total = power(layers)
    print("Поселение, все слои сразу: %.1f dBFS; природа под ним: %.1f" % (total, nature + duck))
    if total > nature + SETTLEMENT_OVER_NATURE_DB:
        problems.append("поселение (%.1f) громче природы (%.1f) больше чем на %.0f дБ" % (total, nature, SETTLEMENT_OVER_NATURE_DB))

    ui_db = gd_dict(os.path.join(VIEW, "ui_sounds.gd"), "EVENTS", r'"(\w+)": \{"db": (-?[\d.]+)')
    for event, gain in sorted(ui_db.items()):
        x = decode(os.path.join(AUDIO, "ui", event + ".ogg"))
        peak = db(np.max(np.abs(x))) + gain
        print("  интерфейс %-12s пик %6.1f dBFS" % (event, peak))
        if peak > nature_peak:
            problems.append("звук интерфейса %s (пик %.1f) громче пиков природы (%.1f)" % (event, peak, nature_peak))
    for p in problems:
        print("!! " + p)
    print("Замечаний: %d" % len(problems))
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
