"""Живые записи CC0 вместо синтетики (#231): звери, птицы, скот, поселение, вода и ветер.

Запуск из корня проекта (нужны numpy, scipy, ffmpeg и сеть до freesound.org):
    python3 tools/audio/gen_live.py                 # всё по списку ниже
    python3 tools/audio/gen_live.py wolf coast      # только выбранные
    python3 tools/audio/gen_live.py --sheet DIR     # ещё и спектрограммы каждого результата (проверка «глазами»)

Источники — записи с лицензией CC0 (номер на freesound.org и автор). Скачивание и проверка лицензии —
tools/audio/freesound.py (кэш в tools/audio/.cache/, не в git); авторы — в assets/CREDITS.md.

Что делается с записью:
- наборы событий (events/<набор>/<набор>_N.ogg, как в #222): в записях находятся отдельные звуки
  (крик, вой, удар, мычание) — участки громче фона записи; лучшие по отношению «звук/фон» вырезаются,
  фон под ними приглушается (спектральное вычитание), полоса частот — по набору, громкость — та же,
  что была у синтетики (SET_RMS из gen_events.py), моно, 44,1 кГц;
- фоны (nature/, settlements/, spatial/ — бесшовные циклы 30 с): берётся кусок записи, конец
  плавно сводится с началом (кроссфейд равной мощности), громкость — как у прежнего синтетического
  файла, чтобы сведение (#200, mix_check.py) не поменялось;
- слои поселения из отдельных звуков (скот, рубка, лай, кремень): живые звуки раскладываются по кругу
  30 с поверх тихой подложки — конец цикла сам переходит в начало.
Прежние синтетические файлы лежат в assets/audio/synth/ (тот же путь внутри) — для витрины «было/стало»
в звуковой лаборатории; генераторы gen_*.py пишут заменённые звуки туда же.
"""

import os
import shutil
import subprocess
import sys

import numpy as np
from scipy.ndimage import minimum_filter1d, uniform_filter1d
from scipy.signal import butter, istft, sosfiltfilt, stft

import freesound
from gen_events import SET_RMS, finish_event, write_mono_ogg
from synth import LIVE_REPLACED

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
AUDIO = os.path.join(ROOT, "assets", "audio")
SYNTH = os.path.join(AUDIO, "synth")
SR = 44100
LOOP_SECONDS = 30.0
LOOP_XFADE = 3.0  # с: стык цикла сводится кроссфейдом такой длины
LOOP_OGG_QUALITY = "3"  # как у синтетических фонов
MONO_OGG_QUALITY = "4"
LOOP_PEAK_DB = -2.0
LOOP_MAX_LIMIT_DB = 12.0  # на столько максимум ограничитель прижимает пики цикла
LOWPASS_HZ = 15000.0  # как у синтетики: выше — «звон» кодека
ENV_WIN = 0.02  # с: окно огибающей для поиска звуков
NOISE_PERCENTILE = 15  # «фон записи» — такой процентиль огибающей
DENOISE_DB = 12.0  # на сколько максимум приглушать фон под звуком
SEED = 231
PEAK_DB_EVENT = -4.0  # ограничитель пиков звука-события (ниже PEAK_DB gen_events.py)

# ---------------------------------------------------------------- наборы событий
# Набор → источники [(номер, автор)], полоса (hp, lp, Гц), сколько вариантов, длина звука (мин, макс, с),
# склейка соседних всплесков (gap, с), порог над фоном (dB), окна [(номер, начало, конец)] — где искать
# (None — по всей записи).
EVENTS = {
    "wolf": {
        # Одинокий вой (запись betchkal — четыре чистых воя по ~8 с) и хор стаи (Borgory).
        "cuts": [
            (500646, "betchkal", 1.3, 9.0), (500646, "betchkal", 11.3, 19.0), (500646, "betchkal", 29.2, 36.9),
            (500646, "betchkal", 40.5, 48.2), (651193, "Borgory", 43.3, 45.6), (651193, "Borgory", 47.9, 51.1),
        ],
        "hp": 180.0, "lp": 9000.0, "count": 6, "fade_out": 1.0,
    },
    "gull": {
        "sources": [(507380, "svenne2000", None), (377107, "plantmonkey", None), (510917, "Lydmakeren", None)],
        "hp": 500.0, "lp": 12000.0, "count": 6, "length": (0.4, 4.0), "gap": 0.25, "above": 12.0,
    },
    "raven": {
        "sources": [(519591, "Nivatius", None), (864903, "SoundsLikeYukon", None), (835857, "CVLTIV8R", None), (476693, "mycompasstv", None)],
        "hp": 250.0, "lp": 9000.0, "count": 5, "length": (0.3, 3.5), "gap": 0.35, "above": 12.0,
    },
    "bird_tropic": {
        "sources": [(653741, "nonamethefish", None), (426274, "marc.om", None), (737513, "alberto_cendra_woodman", None), (408651, "felix.blume", None)],
        "hp": 700.0, "lp": 12000.0, "count": 8, "length": (0.4, 4.0), "gap": 0.25, "above": 12.0,
    },
    "herd": {
        "sources": [(181955, "qubodup", None), (117795, "felix.blume", None), (383144, "zachrau", None), (623795, "nomadas", None)],
        "hp": 90.0, "lp": 8000.0, "count": 6, "length": (0.6, 4.0), "gap": 0.3, "above": 12.0,
    },
    "axe": {
        "sources": [(753925, "xkeril", None), (655325, "21100495", None), (706978, "JesterWhoo", None)],
        "hp": 70.0, "lp": 12000.0, "count": 6, "length": (0.12, 1.2), "gap": 0.05, "above": 18.0,
    },
    "fire_pop": {
        "sources": [(588401, "FunWithSound", [(0, 90)]), (729395, "HECKFRICKER", None)],
        "hp": 300.0, "lp": 14000.0, "count": 8, "length": (0.04, 0.6), "gap": 0.03, "above": 14.0,
    },
    "dog": {
        # Только для слоя settlements/dogs (лай вдали), отдельного набора событий нет.
        "only_scatter": True,
        "sources": [(724918, "rozhkovkirill", None), (662879, "FiretailHorizons", None), (160366, "ikbenraar", None)],
        "hp": 200.0, "lp": 8000.0, "count": 8, "length": (0.15, 1.5), "gap": 0.12, "above": 12.0,
    },
}

# ---------------------------------------------------------------- фоны (циклы)
# Путь (без .ogg) → источник, откуда брать кусок (start, с), полоса, моно или стерео.
LOOPS = {
    "nature/coast": {"source": (623052, "goochiano"), "start": 20.0, "hp": 40.0},
    "nature/river": {"source": (840470, "JW_Audio"), "start": 10.0, "hp": 60.0},
    "nature/rain": {"source": (79272, "ra_gun"), "start": 20.0, "hp": 80.0},
    "nature/wind_strong": {"source": (454373, "kyles"), "start": 60.0, "hp": 40.0},
    "settlements/fire": {"source": (729395, "HECKFRICKER"), "start": 60.0, "hp": 60.0, "max_limit": 22.0},
    "settlements/children": {"source": (674658, "felix.blume"), "start": 58.0, "hp": 150.0, "lp": 9000.0},
    # Гул голосов издалека: верх срезан, слов не разобрать.
    "settlements/voices_crowd": {"source": (640254, "gecop"), "start": 30.0, "hp": 150.0, "lp": 3500.0},
    "spatial/fire": {"source": (729395, "HECKFRICKER"), "start": 60.0, "hp": 60.0, "mono": True, "max_limit": 22.0},
    "spatial/river": {"source": (840470, "JW_Audio"), "start": 25.0, "hp": 60.0, "mono": True},
}

# ---------------------------------------------------------------- слои из отдельных звуков
SCATTER = {
    # Живые звуки по кругу 30 с: hits — сколько, distance — доля «дальности» (тише и глуше).
    "settlements/livestock": {"sets": ["herd"], "hits": 9, "distance": (0.2, 0.8)},
    "settlements/chopping": {"sets": ["axe"], "hits": 4, "burst": (3, 6, 1.1), "distance": (0.3, 0.7)},
    "settlements/dogs": {"sets": ["dog"], "hits": 4, "burst": (1, 3, 0.45), "distance": (0.5, 0.95)},
}


def sec(t):
    return int(round(t * SR))


def db(x):
    return 20 * np.log10(max(float(x), 1e-12))


def decode(path, channels=2):
    cmd = ["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", str(channels), "-ar", str(SR), "-"]
    raw = subprocess.run(cmd, check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype="<f4").reshape(-1, channels).T.astype(np.float64)


def band(y, hp, lp):
    """Полоса частот без сдвига фазы; y — (каналы, отсчёты) или моно."""
    lp = min(lp, LOWPASS_HZ)
    sos = butter(4, [hp, lp], btype="band", fs=SR, output="sos")
    return sosfiltfilt(sos, y, axis=-1)


def envelope(mono):
    w = sec(ENV_WIN)
    n = len(mono) // w
    frames = mono[: n * w].reshape(n, w)
    return 20 * np.log10(np.sqrt(np.mean(frames**2, axis=1)) + 1e-9)


def denoise(mono, noise_ref, max_db=DENOISE_DB):
    """Спектральное вычитание: полосы не громче фона записи (noise_ref) приглушаются до max_db."""
    nper = 2048
    _, _, ref = stft(noise_ref, fs=SR, nperseg=nper)
    noise = np.median(np.abs(ref), axis=1, keepdims=True)
    _, _, spec = stft(mono, fs=SR, nperseg=nper)
    mag = np.abs(spec) + 1e-12
    floor = 10 ** (-max_db / 20)
    gain = np.clip(1.0 - 1.5 * noise / mag, floor, 1.0)
    # Сглаживание усиления по времени — без «булькающих» артефактов.
    k = 5
    pad = np.pad(gain, ((0, 0), (k // 2, k // 2)), mode="edge")
    gain = np.mean([pad[:, i : i + gain.shape[1]] for i in range(k)], axis=0)
    _, out = istft(spec * gain, fs=SR, nperseg=nper)
    return out[: len(mono)]


def quiet_part(mono, env, length=1.0):
    """Самый тихий кусок записи (фон без звуков) — образец шума для denoise."""
    w = sec(ENV_WIN)
    span = max(1, int(length / ENV_WIN))
    if len(env) <= span:
        return mono
    smooth = np.convolve(env, np.ones(span) / span, mode="valid")
    i = int(np.argmin(smooth))
    return mono[i * w : (i + span) * w]


def find_events(mono, spec, windows):
    """Отдельные звуки записи: [(начало, конец, запас над фоном dB)], отсчёты."""
    env = envelope(mono)
    w = sec(ENV_WIN)
    floor = np.percentile(env, NOISE_PERCENTILE)
    loud = env > floor + spec.get("above", 10.0)
    if windows is not None:
        allowed = np.zeros_like(loud)
        for a, b in windows:
            allowed[int(a / ENV_WIN) : int(b / ENV_WIN)] = True
        loud &= allowed
    gap = int(spec.get("gap", 0.3) / ENV_WIN)
    regions = []
    i = 0
    n = len(loud)
    while i < n:
        if not loud[i]:
            i += 1
            continue
        j = i
        quiet = 0
        k = i
        while k < n and quiet <= gap:
            if loud[k]:
                j = k
                quiet = 0
            else:
                quiet += 1
            k += 1
        regions.append((i, j + 1))
        i = k
    found = []
    lo, hi = spec.get("length", (0.3, 6.0))
    pre = int(0.06 / ENV_WIN)
    for a, b in regions:
        # Хвост: пока огибающая выше фона на 4 дБ, но не дольше 0,8 с.
        tail = b
        while tail < n and tail - b < int(0.8 / ENV_WIN) and env[tail] > floor + 4.0:
            tail += 1
        a2 = max(0, a - pre)
        dur = (tail - a2) * ENV_WIN
        if dur < lo or dur > hi:
            continue
        found.append((a2 * w, tail * w, float(np.max(env[a:b]) - floor)))
    return found


def limit(y, target_db, ceiling_db=PEAK_DB_EVENT):
    """Громкость звучащей части target_db; редкие острые пики (щелчок клюва, удар) мягко прижимаются
    ограничителем, а не тянут весь звук тише — варианты набора остаются ровными по громкости."""
    peak = np.max(np.abs(y)) + 1e-12
    active = y[np.abs(y) > peak * 10 ** (-30 / 20)]
    y = y * (10 ** (target_db / 20) / (np.sqrt(np.mean(active**2)) + 1e-12))
    ceiling = 10 ** (ceiling_db / 20)
    need = np.minimum(1.0, ceiling / (np.abs(y) + 1e-12))
    w = sec(0.005)
    # Огибающая усиления: минимум в окне 10 мс (с запасом до пика) и сглаживание 5 мс — без искажений.
    env = uniform_filter1d(minimum_filter1d(need, size=2 * w), size=w)
    return y * np.minimum(env, 1.0)


def _rms(name):
    """Громкость звучащей части варианта: как у синтетики (gen_events.SET_RMS) или своя из списка."""
    return SET_RMS.get(name, EVENTS[name].get("rms", -21.0))


def cut_events(spec):
    """Заданные вручную куски [(номер, автор, начало, конец)] — для длинных звуков (вой волка)."""
    out = []
    fade = sec(spec.get("fade_out", 0.6))
    for sid, user, a, b in spec["cuts"]:
        path, _ = freesound.fetch(sid, user)
        mono = band(decode(path, 1)[0], spec["hp"], spec["lp"])
        env = envelope(mono)
        part = denoise(mono[sec(a) : sec(b)], quiet_part(mono, env), spec.get("denoise", DENOISE_DB))
        part[-fade:] *= np.cos(0.5 * np.pi * np.arange(fade) / fade) ** 2
        out.append((sid, a, b, 0.0, part))
    return out


def build_event_set(name, spec):
    """Варианты набора из записей: лучшие звуки по запасу над фоном, по кругу из разных записей."""
    if "cuts" in spec:
        return [(sid, a, b, m, finish_event(limit(y, _rms(name)), _rms(name))) for sid, a, b, m, y in cut_events(spec)]
    per_source = []
    for sid, user, windows in spec["sources"]:
        path, meta = freesound.fetch(sid, user)
        mono = decode(path, 1)[0]
        mono = band(mono, spec["hp"], spec["lp"])
        events = sorted(find_events(mono, spec, windows), key=lambda e: -e[2])
        per_source.append((sid, mono, events))
    picked = []
    rank = 0
    while len(picked) < spec["count"] and any(rank < len(ev) for _, _, ev in per_source):
        for sid, mono, events in per_source:
            if rank < len(events) and len(picked) < spec["count"]:
                picked.append((sid, mono, events[rank]))
        rank += 1
    if len(picked) < spec["count"]:
        raise RuntimeError(f"{name}: найдено {len(picked)} звуков из {spec['count']}")
    out = []
    for sid, mono, (a, b, margin) in picked:
        env = envelope(mono)
        clean = denoise(mono[a:b], quiet_part(mono, env), spec.get("denoise", DENOISE_DB))
        out.append((sid, a / SR, b / SR, margin, finish_event(limit(clean, _rms(name)), _rms(name))))
    return out


def rms_of(path):
    x = decode(path, 2)
    return db(np.sqrt(np.mean(x**2)))


def seamless(seg, length, xfade):
    """Бесшовный цикл длины length из куска seg (длиннее на xfade): хвост сводится с началом."""
    n, f = sec(length), sec(xfade)
    out = seg[..., :n].copy()
    t = np.arange(f) / f
    fade_in, fade_out = np.sin(0.5 * np.pi * t), np.cos(0.5 * np.pi * t)
    out[..., :f] = seg[..., :f] * fade_in + seg[..., n : n + f] * fade_out
    return out


def to_stereo(x, haas_ms=11.0, mix=0.35):
    """Моно → мягкое стерео: в правый канал примешан чуть задержанный сигнал (без «дыры» в середине)."""
    mono = x[0] if x.ndim == 2 else x
    d = sec(haas_ms / 1000)
    late = np.roll(mono, d)
    return np.stack([mono, (1 - mix) * mono + mix * late])


def write_ogg(x, path, quality):
    """x — (каналы, отсчёты) float; пишем через ffmpeg в Ogg Vorbis 44,1 кГц."""
    ch = x.shape[0]
    pcm = np.clip(x.T * 32767.0, -32768, 32767).astype("<i2")
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", str(ch), "-i", "-"]
    cmd += ["-c:a", "libvorbis", "-q:a", quality, "-cutoff", str(int(LOWPASS_HZ)), path]
    subprocess.run(cmd, input=pcm.tobytes(), check=True)


def match_level(x, target_db, peak_db=LOOP_PEAK_DB, max_limit_db=None):
    """Громкость цикла как у прежнего файла. Острые пики (щелчок углей в костре) прижимает ограничитель,
    но не больше чем на LOOP_MAX_LIMIT_DB: иначе весь цикл делается тише, чтобы треск не «сплющился»."""
    rms = np.sqrt(np.mean(x**2)) + 1e-12
    peak = np.max(np.abs(x)) + 1e-12
    gain = 10 ** (target_db / 20) / rms
    # Костёр записан вплотную: угли щёлкают на 45 дБ громче фона; у огня в нескольких шагах щелчки
    # не настолько выделяются, поэтому такому циклу разрешено прижимать пики сильнее (max_limit).
    gain = min(gain, 10 ** ((peak_db + (max_limit_db or LOOP_MAX_LIMIT_DB)) / 20) / peak)
    y = x * gain
    ceiling = 10 ** (peak_db / 20)
    need = np.minimum(1.0, ceiling / (np.abs(y).max(axis=0) + 1e-12))
    w = sec(0.005)
    # Огибающая с «заглядыванием вперёд» на запись по кругу (wrap): стык цикла остаётся бесшовным.
    env = uniform_filter1d(minimum_filter1d(need, size=2 * w, mode="wrap"), size=w, mode="wrap")
    return y * np.minimum(env, 1.0)


def backup_synth(rel):
    """Прежний синтетический файл → assets/audio/synth/<rel> (один раз), для «было/стало»."""
    src = os.path.join(AUDIO, rel)
    dst = os.path.join(SYNTH, rel)
    if os.path.exists(src) and not os.path.exists(dst):
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst)
    return dst


def build_loop(rel, spec):
    sid, user = spec["source"]
    path, _ = freesound.fetch(sid, user)
    channels = 1 if spec.get("mono") else 2
    x = decode(path, channels)
    a = sec(spec.get("start", 0.0))
    need = sec(LOOP_SECONDS + LOOP_XFADE)
    seg = x[:, a : a + need]
    if seg.shape[1] < need:
        raise RuntimeError(f"{rel}: запись {sid} короче нужного куска")
    seg = band(seg, spec.get("hp", 30.0), spec.get("lp", LOWPASS_HZ))
    if not spec.get("mono") and spec.get("widen"):
        seg = to_stereo(seg[:1])
    loop = seamless(seg, LOOP_SECONDS, LOOP_XFADE)
    return loop


def place(bed, y, pos, gain):
    """Звук y по кругу в цикл bed с позиции pos (отсчёты): что вышло за конец — в начало."""
    n = bed.shape[-1]
    idx = (pos + np.arange(y.shape[-1])) % n
    bed[..., idx] += gain * y  # звук короче цикла: номера отсчётов не повторяются


def _place_hit(loop, y, t, far, rng):
    """Один звук в слой: дальше (far 0–1) — тише и глуше; позиция в стерео — случайная."""
    y2 = band(y, 60.0, 15000.0 - 9000.0 * far)
    pan = rng.uniform(-0.6, 0.6)
    stereo = np.stack([y2 * np.sqrt(0.5 * (1 - pan)), y2 * np.sqrt(0.5 * (1 + pan))])
    place(loop, stereo, sec(t % LOOP_SECONDS), 10 ** (-12 * far / 20))


def build_scatter(rel, spec, rng):
    """Слой из отдельных живых звуков по кругу 30 с (+ тихая подложка из записи, если задана)."""
    n = sec(LOOP_SECONDS)
    loop = np.zeros((2, n))
    sounds = []
    for name in spec["sets"]:
        sounds += [v[-1] for v in build_event_set(name, EVENTS[name])]
    for t0 in np.sort(rng.uniform(0, LOOP_SECONDS, spec["hits"])):
        # Серия (burst): рубка — несколько ударов подряд одним человеком, потом пауза.
        lo, hi, step = spec.get("burst", (1, 1, 0.0))
        far = rng.uniform(*spec.get("distance", (0.0, 0.6)))
        for k in range(int(rng.integers(lo, hi + 1))):
            t = t0 + k * step * rng.uniform(0.9, 1.1)
            _place_hit(loop, sounds[rng.integers(len(sounds))], t, far, rng)
    if spec.get("bed"):
        bed = build_loop(rel + "#bed", spec["bed"])
        loop += bed * (10 ** (spec["bed"]["level_db"] / 20) / (np.sqrt(np.mean(bed**2)) + 1e-12))
    return loop


def spectrogram_sheet(items, out_png, title):
    """Спектрограммы вариантов на одной картинке: проверка глазами, что вырезан нужный звук."""
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    cols = min(4, len(items))
    rows = (len(items) + cols - 1) // cols
    fig, axes = plt.subplots(rows, cols, figsize=(4 * cols, 2.6 * rows), squeeze=False)
    for ax, (label, y) in zip(axes.flat, items):
        ax.specgram(y + 1e-9, NFFT=1024, Fs=SR, noverlap=768, cmap="magma", vmin=-130)
        ax.set_ylim(0, 12000)
        ax.set_title(label, fontsize=8)
        ax.tick_params(labelsize=6)
    for ax in list(axes.flat)[len(items) :]:
        ax.axis("off")
    fig.suptitle(title)
    fig.tight_layout()
    fig.savefig(out_png, dpi=70)
    plt.close(fig)


def check_lists():
    """Списки звуков-записей согласованы: synth.LIVE_REPLACED (куда пишут генераторы синтетики) — те же."""
    mine = {f"events/{n}" for n, sp in EVENTS.items() if not sp.get("only_scatter")} | set(LOOPS) | set(SCATTER)
    if mine != set(LIVE_REPLACED):
        raise RuntimeError(f"Списки расходятся: {sorted(mine ^ set(LIVE_REPLACED))}")


def main(args):
    check_lists()
    sheet_dir = None
    if "--sheet" in args:
        i = args.index("--sheet")
        sheet_dir = args[i + 1]
        args = args[:i] + args[i + 2 :]
        os.makedirs(sheet_dir, exist_ok=True)
    names = set(args)
    rng = np.random.default_rng(SEED)
    used = {}
    for name, spec in EVENTS.items():
        if spec.get("only_scatter") or (names and name not in names):
            continue
        folder = os.path.join(AUDIO, "events", name)
        for old in sorted(os.listdir(folder)):
            if old.endswith(".ogg"):
                backup_synth(os.path.join("events", name, old))
        variants = build_event_set(name, spec)
        for old in os.listdir(folder):  # лишние старые варианты (если стало меньше)
            if old.endswith(".ogg") and int(old.rsplit("_", 1)[1].split(".")[0]) > spec["count"]:
                for extra in (old, old + ".import"):
                    if os.path.exists(os.path.join(folder, extra)):
                        os.remove(os.path.join(folder, extra))
        for k, (sid, a, b, margin, y) in enumerate(variants):
            write_mono_ogg(y, os.path.join(folder, f"{name}_{k + 1}.ogg"))
            used.setdefault(sid, set()).add(f"events/{name}")
            print(f"{name}_{k + 1}: запись {sid} {a:6.2f}–{b:6.2f} с, над фоном {margin:4.1f} дБ, {len(y) / SR:.2f} с")
        if sheet_dir:
            items = [(f"{name}_{k + 1} ← {v[0]} @{v[1]:.1f}s", v[-1]) for k, v in enumerate(variants)]
            spectrogram_sheet(items, os.path.join(sheet_dir, f"events_{name}.png"), name)
    for rel, spec in list(LOOPS.items()) + list(SCATTER.items()):
        if names and rel.split("/")[-1] not in names and rel not in names:
            continue
        target = rel + ".ogg"
        old = backup_synth(target)
        level = rms_of(old) if os.path.exists(old) else -24.0
        if rel in LOOPS:
            x = build_loop(rel, spec)
            sources = [spec["source"][0]]
        else:
            x = build_scatter(rel, spec, rng)
            sources = [s[0] for n in spec["sets"] for s in EVENTS[n].get("sources", []) + EVENTS[n].get("cuts", [])]
            if spec.get("bed"):
                sources.append(spec["bed"]["source"][0])
        x = match_level(x, level, max_limit_db=spec.get("max_limit"))
        write_ogg(x, os.path.join(AUDIO, target), MONO_OGG_QUALITY if x.shape[0] == 1 else LOOP_OGG_QUALITY)
        for sid in sources:
            used.setdefault(sid, set()).add(rel)
        print(f"{rel}: {x.shape[0]} кан., {db(np.sqrt(np.mean(x**2))):.1f} dBFS (было {level:.1f})")
        if sheet_dir:
            spectrogram_sheet([(rel, x.mean(axis=0)[: sec(12)])], os.path.join(sheet_dir, rel.replace("/", "_") + ".png"), rel)
    print_credits(used)


def all_sources():
    """Все записи из списков: {номер: (автор, где используется)} — для CREDITS.md и тестов."""
    out = {}
    for name, spec in EVENTS.items():
        if spec.get("only_scatter"):
            continue
        for sid, user, *_ in spec.get("sources", []) + spec.get("cuts", []):
            out.setdefault(sid, (user, set()))[1].add(f"events/{name}")
    for rel, spec in LOOPS.items():
        out.setdefault(spec["source"][0], (spec["source"][1], set()))[1].add(rel)
    for rel, spec in SCATTER.items():
        for name in spec["sets"]:
            for sid, user, *_ in EVENTS[name].get("sources", []) + EVENTS[name].get("cuts", []):
                out.setdefault(sid, (user, set()))[1].add(rel)
        if spec.get("bed"):
            out.setdefault(spec["bed"]["source"][0], (spec["bed"]["source"][1], set()))[1].add(rel)
    return out


def print_credits(_used):
    """Строки таблицы для assets/CREDITS.md (по всем записям списков, не только пересобранным)."""
    print("\n| Запись freesound | Автор | Где в игре | Лицензия |\n|---|---|---|---|")
    for sid, (user, where) in sorted(all_sources().items()):
        meta = freesound.info(sid, user)
        title = meta["title"].replace("|", "/")
        uses = ", ".join(f"`{w}`" for w in sorted(where))
        print(f"| [{title}]({meta['url']}) (#{sid}) | {meta['author']} | {uses} | CC0 1.0 |")


if __name__ == "__main__":
    main(sys.argv[1:])
