"""Музыка (#234): тихий фон по эпохам и короткие акценты на событиях. Только лицензия CC0.

Запуск из корня проекта (нужны numpy, scipy, ffmpeg и сеть до opengameart.org и freesound.org):
    python3 tools/audio/gen_music.py            # всё
    python3 tools/audio/gen_music.py --sheet DIR # ещё и спектрограммы акцентов (проверка «глазами»)

Фон (assets/audio/music/<эпоха>/<трек>.ogg) — готовые пьесы CC0 с opengameart.org (tools/audio/oga.py):
громкость выровнена (одинаковая громкость звучащей части), края — плавные (3 с), 44,1 кГц, стерео, Ogg Vorbis.
Треки не зациклены: после трека — пауза тишины (её выдерживает scripts/view/audio/music_director.gd).

Акценты (assets/audio/music/accents/<событие>.ogg, 6–16 с) собраны из живых записей инструментов CC0
с freesound.org (tools/audio/freesound.py): барабаны, рога, гонг, поющая чаша — «древние» инструменты,
без оркестра и электроники. Авторы и ссылки — assets/CREDITS.md (таблицу печатает этот скрипт).
"""

import os
import subprocess
import sys

import numpy as np
from scipy.signal import butter, resample_poly, sosfiltfilt

import freesound
import oga

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "music")
SR = 44100
TRACK_RMS_DB = -20.0  # громкость звучащей части фона (тихо: дальше её опускает шина Music)
ACCENT_RMS_DB = -20.0
PEAK_DB = -1.5
TRACK_FADE = 3.0  # с: плавное начало и конец трека
OGG_QUALITY = "3"  # ~110 кбит/с стерео: музыка тихая и фоновая, место в сборке важнее
LOWPASS_HZ = 16000.0

# Эпоха (папка) → треки: (имя файла, работа на opengameart, файл работы[, срез верха, Гц]).
# Эпохи игры → папки — scripts/view/audio/music_director.gd (ERA_FOLDER).
TRACKS = {
    "primitive": [  # родовая община и племя: барабаны, ударные, «костровые» мелодии
        ("tribal", "tribal", ".mp3"),
        ("tribal_hangout", "tribal-hangout", None),
        ("camp_ditty", "viking-tales", "ditty_at_the_camp.wav"),
    ],
    "farmers": [  # первые земледельцы и медный век: арфа, простые струнные, медленная «храмовая» музыка
        ("meadow_harp", "meadow-thoughts", None),
        ("flora", "yellow-flowers-and-tall-mossy-trees", None),
        # Дрон с узкими высокими обертонами (9–11 кГц слышны тонким писком, check_audio.py); пьеса низкая, верх срезаем.
        ("temple", "egyptian-meditation-music", None, 7000.0),
    ],
}

# Инструменты для акцентов: имя → (номер на freesound, автор, начало, конец куска, с).
INSTRUMENTS = {
    "war_drums": (632099, "nicovize", 0.0, 12.0),  # редкие тяжёлые удары (дальше в записи — сплошная дробь)
    "horn_call": (512490, "DeVern", 0.0, 8.0),  # рог вдали, первый зов
    "horn_answer": (512490, "DeVern", 9.4, 16.5),  # второй зов той же записи
    "tom": (687925, "Johnnie_Holiday", 0.0, 2.0),
    "timpani": (573255, "Sorinious_Genious", 0.0, 7.0),
    "gong": (803159, "kerozenne", 31.7, 40.0),  # один удар с долгим затуханием
    "bowl": (616335, "Rimych", 0.0, 12.0),
}

# Акцент → слои: (инструмент, время начала, с; громкость, дБ; высота — множитель; срез верха, Гц).
# Длина акцента — по последнему слою (не больше ACCENT_MAX_SEC); ночью игра играет их тише.
ACCENT_MAX_SEC = 16.0
ACCENTS = {
    # Начало войны: тревожный рог вдали и тяжёлые боевые барабаны.
    "war": [("horn_call", 0.0, 0.0, 1.0, 9000), ("war_drums", 1.5, -6.0, 1.0, 6000)],
    # Основание государства: зов рога и ответ, три торжественных удара, гонг в конце.
    "state_founded": [
        ("horn_call", 0.0, 0.0, 1.0, 9000),
        ("horn_answer", 3.5, -2.0, 1.0, 9000),
        ("tom", 0.4, -6.0, 1.0, 4000),
        ("tom", 1.4, -6.0, 1.0, 4000),
        ("tom", 2.4, -5.0, 1.0, 4000),
        ("gong", 7.5, -4.0, 1.0, 8000),
    ],
    # Смерть правителя: три медленных глухих удара, низкий рог, тихая чаша.
    "ruler_death": [
        ("tom", 0.0, 0.0, 0.8, 3000),
        ("tom", 2.6, -1.0, 0.8, 3000),
        ("tom", 5.2, -2.0, 0.8, 3000),
        ("horn_call", 1.0, -8.0, 0.75, 3000),
        ("bowl", 7.0, -8.0, 1.0, 8000),
    ],
    # Смена эпохи: поющая чаша, вторая — на квинту выше, мягкий гонг.
    "era_change": [("bowl", 0.0, 0.0, 1.0, 12000), ("bowl", 2.2, -3.0, 1.5, 12000), ("gong", 0.5, -12.0, 1.0, 6000)],
    # Катастрофа: глухой раскат литавр, низкие барабаны, низкий рог.
    "disaster": [
        ("timpani", 0.0, 0.0, 0.9, 5000),
        ("war_drums", 2.0, -10.0, 0.8, 3000),
        ("horn_answer", 1.0, -6.0, 0.8, 4000),
    ],
}


def sec(t):
    return int(round(t * SR))


def db(x):
    return 20 * np.log10(max(float(x), 1e-12))


def decode(path, channels=2):
    cmd = ["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", str(channels), "-ar", str(SR), "-"]
    raw = subprocess.run(cmd, check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype="<f4").reshape(-1, channels).T.astype(np.float64)


def lowpass(x, hz):
    return sosfiltfilt(butter(4, min(hz, LOWPASS_HZ), btype="low", fs=SR, output="sos"), x, axis=-1)


def highpass(x, hz):
    return sosfiltfilt(butter(2, hz, btype="high", fs=SR, output="sos"), x, axis=-1)


def active_rms(x):
    mono = np.abs(x).max(axis=0)
    act = mono[mono > mono.max() * 10 ** (-30 / 20)]
    return np.sqrt(np.mean(act**2)) + 1e-12


def level(x, rms_db, peak_db=PEAK_DB):
    """Громкость звучащей части rms_db, пик не выше peak_db (что раньше — то и ограничивает)."""
    gain = min(10 ** (rms_db / 20) / active_rms(x), 10 ** (peak_db / 20) / (np.max(np.abs(x)) + 1e-12))
    return x * gain


def fades(x, fade_in, fade_out):
    a, b = sec(fade_in), sec(fade_out)
    x = x.copy()
    x[:, :a] *= np.sin(0.5 * np.pi * np.arange(a) / a) ** 2
    x[:, -b:] *= np.cos(0.5 * np.pi * np.arange(b) / b) ** 2
    return x


def write_ogg(x, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pcm = np.clip(x.T * 32767.0, -32768, 32767).astype("<i2")
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-"]
    cmd += ["-c:a", "libvorbis", "-q:a", OGG_QUALITY, "-cutoff", str(int(LOWPASS_HZ)), path]
    subprocess.run(cmd, input=pcm.tobytes(), check=True)


def build_track(slug, file_name, cutoff=None):
    path, meta = oga.fetch(slug, file_name)
    x = decode(path, 2)
    # Тишина в начале и конце записи не нужна: пауза между треками — дело музыкального директора.
    mono = np.abs(x).max(axis=0)
    loud = np.where(mono > mono.max() * 10 ** (-50 / 20))[0]
    x = x[:, loud[0] : loud[-1] + 1]
    x = highpass(x, 30.0)
    if cutoff:
        x = lowpass(x, cutoff)
    return fades(level(x, TRACK_RMS_DB), TRACK_FADE, TRACK_FADE), meta


def pitch(y, factor):
    """Высота × factor (вместе с длиной, как у живого инструмента другого размера)."""
    if abs(factor - 1.0) < 1e-3:
        return y
    up, down = int(round(1000 / factor)), 1000
    return resample_poly(y, up, down, axis=-1)


def instrument(name):
    sid, user, a, b = INSTRUMENTS[name]
    path, _ = freesound.fetch(sid, user)
    y = decode(path, 2)[:, sec(a) : sec(b)]
    y = highpass(y, 40.0)
    return fades(level(y, -20.0, -1.0), 0.005, min(1.0, y.shape[1] / SR / 4))


def build_accent(layers):
    parts = []
    for name, start, gain_db, factor, lp in layers:
        y = lowpass(pitch(instrument(name), factor), lp) * 10 ** (gain_db / 20)
        parts.append((sec(start), y))
    n = min(sec(ACCENT_MAX_SEC), max(p + y.shape[1] for p, y in parts))
    out = np.zeros((2, n))
    for p, y in parts:
        m = min(y.shape[1], n - p)
        out[:, p : p + m] += y[:, :m]
    return fades(level(out, ACCENT_RMS_DB), 0.005, 1.5)


def spectrogram_sheet(items, out_png):
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    fig, axes = plt.subplots(len(items), 1, figsize=(12, 2.2 * len(items)), squeeze=False)
    for ax, (label, y) in zip(axes[:, 0], items):
        ax.specgram(y.mean(axis=0) + 1e-9, NFFT=2048, Fs=SR, noverlap=1536, cmap="magma", vmin=-130)
        ax.set_ylim(0, 8000)
        ax.set_title(label, fontsize=9)
    fig.tight_layout()
    fig.savefig(out_png, dpi=60)
    plt.close(fig)


def main(args):
    sheet_dir = args[args.index("--sheet") + 1] if "--sheet" in args else None
    credits = []
    for folder, tracks in TRACKS.items():
        for name, slug, file_name, *cutoff in tracks:
            x, meta = build_track(slug, file_name, *cutoff)
            write_ogg(x, os.path.join(OUT, folder, name + ".ogg"))
            credits.append((f"music/{folder}/{name}", meta["title"], meta["url"], meta["author"]))
            print(f"{folder}/{name}: {x.shape[1] / SR:6.1f} с  ← {meta['url']}")
    items = []
    for name, layers in ACCENTS.items():
        y = build_accent(layers)
        write_ogg(y, os.path.join(OUT, "accents", name + ".ogg"))
        items.append((name, y))
        print(f"accents/{name}: {y.shape[1] / SR:5.1f} с, пик {db(np.max(np.abs(y))):5.1f} dBFS")
    if sheet_dir:
        os.makedirs(sheet_dir, exist_ok=True)
        spectrogram_sheet(items, os.path.join(sheet_dir, "accents.png"))
    print("\n| Музыка | Работа | Автор | Лицензия |\n|---|---|---|---|")
    for rel, title, url, author in credits:
        print(f"| `{rel}` | [{title}]({url}) | {author} | CC0 1.0 (opengameart.org) |")
    print("\n| Инструмент акцентов | Запись freesound | Автор | Лицензия |\n|---|---|---|---|")
    for name, (sid, user, _a, _b) in INSTRUMENTS.items():
        meta = freesound.info(sid, user)
        uses = ", ".join(a for a, layers in ACCENTS.items() if any(layer[0] == name for layer in layers))
        print(f"| {name} ({uses}) | [{meta['title']}]({meta['url']}) (#{sid}) | {meta['author']} | CC0 1.0 |")


if __name__ == "__main__":
    main(sys.argv[1:])
