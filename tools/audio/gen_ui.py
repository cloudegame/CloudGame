"""Генератор звуков интерфейса (этап K2, задача #159).

Запуск из корня проекта:
    python3 tools/audio/gen_ui.py               # все звуки
    python3 tools/audio/gen_ui.py click pause   # только выбранные
Результат: assets/audio/ui/<имя>.ogg — короткие звуки (не циклы), стерео, 44,1 кГц, Ogg Vorbis.
Нужны numpy, scipy и ffmpeg. Проверка: python3 tools/audio/check_audio.py.

Характер: мир древний и спокойный, поэтому интерфейс звучит деревом, пергаментом и мягкими
деревянными «ксилофонными» нотами — без электронных писков. Все звуки короткие и тихие:
громкость в игре задаёт scripts/view/audio/ui_sounds.gd (шина UI).
"""

import os
import sys

import numpy as np

from gen_nature import write_ogg
from synth import SR, filter_circular

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "audio", "ui")
PEAK_DB = -6.0  # пик каждого звука; запас под сведение
TAIL_SECONDS = 0.05  # тишина в конце, чтобы хвост не обрывался
LEAD_SECONDS = 0.004  # тишина в начале: кодек Vorbis «размазывает» резкую атаку чуть назад
EDGE_FADE = 0.004  # с: плавное начало (sin²) — без щелчка, удар остаётся чётким

# Ноты деревянных брусков (Гц): пентатоника вокруг ре — мягко и без диссонансов.
D4, E4, G4, A4, B4, D5, E5 = 293.7, 329.6, 392.0, 440.0, 493.9, 587.3, 659.3


def _len(dur):
    return int(dur * SR)


def noise(rng, dur, lo, hi, tilt=0.0):
    m = _len(dur)
    return filter_circular(rng.standard_normal(m + 512), lo, hi, tilt=tilt)[:m]


def wood_bar(rng, f, dur=0.45, bright=1.0):
    """Деревянный брусок (как маримба): основной тон, обертон ×4 и ×9.2 быстро гаснут; мягкий удар колотушки."""
    m = _len(dur)
    t = np.arange(m) / SR
    y = np.sin(2 * np.pi * f * t) * np.exp(-t / (0.16 * dur / 0.45))
    y += 0.25 * bright * np.sin(2 * np.pi * 3.93 * f * t) * np.exp(-t / 0.035)
    y += 0.08 * bright * np.sin(2 * np.pi * 9.2 * f * t) * np.exp(-t / 0.012)
    mallet = noise(rng, dur, 200, 2500) * np.exp(-t / 0.004)
    y += 0.15 * mallet / (np.max(np.abs(mallet)) + 1e-12)
    return y


def tap(rng, dur=0.05, body=700.0, lo=1200, hi=5000):
    """Щелчок по дереву: сухой короткий шум и низкий «тук» корпуса."""
    m = _len(dur)
    t = np.arange(m) / SR
    y = noise(rng, dur, lo, hi) * np.exp(-t / 0.003)
    y /= np.max(np.abs(y)) + 1e-12
    y += 0.6 * np.sin(2 * np.pi * body * t) * np.exp(-t / 0.008)
    return y


def rustle(rng, dur, rising=True, lo=1500, hi=7000):
    """Шорох пергамента: шум с «зерном» (мелкие хрусты), нарастает или спадает."""
    m = _len(dur)
    tt = np.linspace(0, 1, m)
    shape = np.sin(np.pi * (tt**0.6 if rising else 1 - (1 - tt) ** 0.6)) ** 1.5
    grain = 1.0 + 1.5 * np.abs(filter_circular(rng.standard_normal(m), 40, 600))
    y = noise(rng, dur, lo, hi, tilt=-2) * grain * shape
    return y / (np.max(np.abs(y)) + 1e-12)


def seq(parts, length=None):
    """Смешать части [(сигнал, время начала в секундах, громкость)]."""
    end = max(_len(at) + len(sig) for sig, at, _ in parts)
    out = np.zeros(max(end, length or 0))
    for sig, at, gain in parts:
        s = _len(at)
        out[s : s + len(sig)] += gain * sig
    return out


# ---------------------------------------------------------------- звуки


def click(rng):
    """Клик кнопки: сухой лёгкий щелчок по дереву."""
    return tap(rng, 0.05, body=rng.uniform(650, 750))


def card_open(rng):
    """Открыть карточку: шорох разворачиваемого пергамента и мягкий «тук»."""
    return seq([(rustle(rng, 0.28, rising=True), 0.0, 0.5), (tap(rng, 0.06, body=420, lo=600, hi=3000), 0.22, 0.45)])


def card_close(rng):
    """Закрыть карточку: короткий спадающий шорох и глухой «тук» ниже тоном."""
    return seq([(rustle(rng, 0.2, rising=False, lo=1200, hi=6000), 0.0, 0.45), (tap(rng, 0.06, body=330, lo=400, hi=2200), 0.12, 0.5)])


def pause(rng):
    """Пауза: две деревянные ноты вниз (соль → ре) — мир замер."""
    return seq([(wood_bar(rng, G4), 0.0, 0.8), (wood_bar(rng, D4, 0.6), 0.12, 0.9)])


def resume(rng):
    """Снять с паузы: две ноты вверх (ре → соль) — мир снова идёт."""
    return seq([(wood_bar(rng, D4), 0.0, 0.8), (wood_bar(rng, G4, 0.6), 0.1, 0.85)])


def speed_up(rng):
    """Быстрее: три коротких восходящих ноты."""
    return seq([(wood_bar(rng, f, 0.3), i * 0.065, 0.7 + 0.1 * i) for i, f in enumerate((D5 / 2, A4, D5))])


def speed_down(rng):
    """Медленнее: три коротких нисходящих ноты."""
    return seq([(wood_bar(rng, f, 0.3), i * 0.08, 0.85 - 0.05 * i) for i, f in enumerate((D5, A4, D4))])


def map_mode(rng):
    """Сменить режим карты (природа ↔ политика): перелистнуть лист — шорох туда-обратно и шлепок."""
    m = _len(0.32)
    tt = np.linspace(0, 1, m)
    sweep = noise(rng, 0.32, 600, 6000, tilt=-1)
    sweep *= np.sin(np.pi * tt) ** 2 * (0.6 + 0.4 * np.sin(2 * np.pi * 1.5 * tt))
    sweep /= np.max(np.abs(sweep)) + 1e-12
    flap = noise(rng, 0.05, 300, 2500) * np.exp(-np.arange(_len(0.05)) / SR / 0.01)
    flap /= np.max(np.abs(flap)) + 1e-12
    return seq([(sweep, 0.0, 0.5), (flap, 0.27, 0.4)])


def chronicle(rng):
    """Событие летописи: тихий двойной звон глиняной чаши (ми и си) — заметно, но не тревожно."""
    def bowl(f, dur):
        m = _len(dur)
        t = np.arange(m) / SR
        partials = [(1.0, 1.0, 0.7), (2.71, 0.35, 0.35), (5.1, 0.12, 0.15)]  # (кратность, амплитуда, затухание с)
        y = sum(a * np.sin(2 * np.pi * f * k * t) * np.exp(-t / d) for k, a, d in partials)
        y *= 1 - np.exp(-t / 0.006)  # мягкая атака (войлочная колотушка)
        return y

    return seq([(bowl(E5, 1.1), 0.0, 0.7), (bowl(B4, 1.3), 0.16, 0.6)])


def hover(rng):
    """Наведение на пункт меню (#226): еле слышное касание пергамента — короткий мягкий шорох без удара."""
    m = _len(0.09)
    tt = np.linspace(0, 1, m)
    y = noise(rng, 0.09, 2500, 7000, tilt=-1)
    y *= np.sin(np.pi * tt) ** 3
    y /= np.max(np.abs(y)) + 1e-12
    return y * 0.6


SOUNDS = {
    "click": click,
    "card_open": card_open,
    "card_close": card_close,
    "pause": pause,
    "resume": resume,
    "speed_up": speed_up,
    "speed_down": speed_down,
    "map_mode": map_mode,
    "chronicle": chronicle,
    "hover": hover,
}


def finish_one_shot(y):
    """Пик PEAK_DB, плавные края, тишина до и после; стерео (одинаковые каналы — звук по центру)."""
    y = np.concatenate([y, np.zeros(_len(TAIL_SECONDS))])
    f = _len(EDGE_FADE)
    y[:f] *= np.sin(0.5 * np.pi * np.arange(f) / f) ** 2
    tail = _len(TAIL_SECONDS + 0.02)
    y[-tail:] *= np.linspace(1, 0, tail) ** 2
    y *= 10 ** (PEAK_DB / 20) / (np.max(np.abs(y)) + 1e-12)
    y = np.concatenate([np.zeros(_len(LEAD_SECONDS)), y])
    return np.stack([y, y]).astype(np.float32)


def main(names):
    os.makedirs(OUT_DIR, exist_ok=True)
    for i, name in enumerate(SOUNDS):
        if names and name not in names:
            continue
        rng = np.random.default_rng(3000 + i)
        stereo = finish_one_shot(SOUNDS[name](rng))
        path = os.path.join(OUT_DIR, name + ".ogg")
        write_ogg(stereo, path)
        print("%-12s %5.2f с  -> %s" % (name, stereo.shape[1] / SR, os.path.relpath(path, ROOT)))


if __name__ == "__main__":
    main(sys.argv[1:])
