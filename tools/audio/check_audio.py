"""Проверка звуков «без ушей»: длина, пик, громкость, стык цикла, резкие писки.

Запуск из корня проекта:
    python3 tools/audio/check_audio.py [папка]   # по умолчанию assets/audio
Код выхода 0 — всё в норме, 1 — есть замечания (они напечатаны).

Что проверяется у каждого .ogg/.wav (декодируется через ffmpeg, как его услышит игра):
- длина 20–60 с (бесшовный фон);
- пик ниже -1 dBFS (нет перегрузки), NaN/тишины нет;
- стык цикла: скачок между последним и первым отсчётом не больше обычного соседнего шага,
  «щелчок» (энергия перепада в 3 мс вокруг стыка) не выше 99-го процентиля по файлу,
  громкость последних и первых 0,1 с (у плотных фонов) отличается не больше чем на 4 дБ;
- музыка (папка music/, #234) — не циклы: треки 25–400 с, акценты 5–20 с; пик, тихие края, писки;
- короткие звуки интерфейса (папка ui/) — не циклы: длина 0,03–2,5 с, пик, начало и конец
  без щелчка (первые и последние 3 отсчёта тише -40 dBFS), писки; стык не проверяется;
- писки: узкий тональный пик выше 9 кГц не выделяется над соседними частотами больше чем на 25 дБ
  (если он вообще слышен: не тише -70 дБ от громкого места спектра).
"""

import os
import subprocess
import sys

import numpy as np

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
SR = 44100  # декодируем на частоте файлов (#222)
MIN_SEC = 20.0
MAX_SEC = 60.0
PEAK_LIMIT_DB = -1.0
SEAM_RMS_DIFF_DB = 4.0
SPARSE_BELOW_DB = 10.0  # окно тише средней громкости файла на столько — это пауза, не фон
SEAM_WINDOW = 0.1  # с: окно громкости у конца и начала цикла
CLICK_PERCENTILE = 99.0
UI_DIR = "ui"  # папка коротких звуков интерфейса
UI_MIN_SEC = 0.03
UI_MAX_SEC = 2.5
EVENTS_DIR = "events"  # наборы звуков-событий (#222): assets/audio/events/<набор>/<набор>_N.ogg
EVENT_MIN_SEC = 0.05
EVENT_MAX_SEC = 8.0
EVENT_MIN_VARIANTS = 4  # у каждого набора 4–8 вариантов
EVENT_MAX_VARIANTS = 8
SET_RMS_SPREAD_DB = 3.0  # варианты одного набора по громкости звучащей части различаются не больше
UI_EDGE_SEC = 0.0001  # первые и последние 3 отсчёта: звук начинается и кончается с нуля
UI_EDGE_DB = -40.0
SQUEAL_FREQ = 9000.0
SQUEAL_PROMINENCE_DB = 25.0
# Пик тише самого громкого места спектра больше чем на столько — не слышен (это «пол» кодека Vorbis
# над срезанными частотами), писком не считается.
SQUEAL_AUDIBLE_DB = -70.0


def decode(path):
    cmd = ["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"]
    raw = subprocess.run(cmd, check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype="<f4").reshape(-1, 2).T.astype(np.float64)


def db(x):
    return 20 * np.log10(max(x, 1e-12))


MUSIC_DIR = "music"  # музыка (#234): music/<эпоха>/<трек>.ogg — не циклы, music/accents/ — акценты событий
MUSIC_TRACK_SEC = (25.0, 400.0)
MUSIC_ACCENT_SEC = (5.0, 20.0)


def is_music(path):
    return MUSIC_DIR in os.path.normpath(path).split(os.sep)


def one_shot_range(path):
    """Допустимая длина короткого звука (не цикла), с."""
    if is_music(path):
        return MUSIC_ACCENT_SEC if os.path.basename(os.path.dirname(path)) == "accents" else MUSIC_TRACK_SEC
    return (EVENT_MIN_SEC, EVENT_MAX_SEC) if is_event(path) else (UI_MIN_SEC, UI_MAX_SEC)


def is_event(path):
    return os.path.basename(os.path.dirname(os.path.dirname(path))) == EVENTS_DIR


def active_rms(x):
    """Громкость звучащей части (отсчёты не тише пика больше чем на 30 дБ), dBFS."""
    mono = np.abs(x).max(axis=0)
    act = mono[mono > mono.max() * 10 ** (-30 / 20)]
    return db(np.sqrt(np.mean(act**2)))


def check_one_shot(path):
    """Короткий звук (интерфейс, событие): длина, пик, тихие края, писки."""
    x = decode(path)
    problems = []
    n = x.shape[1]
    sec = n / SR
    if not np.all(np.isfinite(x)):
        problems.append("есть NaN/inf")
    peak = db(np.max(np.abs(x)))
    lo, hi = one_shot_range(path)
    if not lo <= sec <= hi:
        problems.append("длина %.2f с вне %.2f–%.1f с" % (sec, lo, hi))
    if peak > PEAK_LIMIT_DB:
        problems.append("пик %.1f dBFS выше %.0f" % (peak, PEAK_LIMIT_DB))
    edge = int(UI_EDGE_SEC * SR)
    head = db(np.max(np.abs(x[:, :edge])))
    tail = db(np.max(np.abs(x[:, -edge:])))
    if head > UI_EDGE_DB or tail > UI_EDGE_DB:
        problems.append("щелчок на краю: начало %.1f, конец %.1f dBFS" % (head, tail))
    squeal = squeal_problem(x)
    if squeal:
        problems.append(squeal)
    info = "%d отсч.  %5.2f с  пик %6.1f dBFS  края %5.1f/%5.1f" % (n, sec, peak, head, tail)
    return info, problems


def squeal_problem(x):
    """Писк: спектр средней мощности, пик против медианы в окне ±500 Гц; пусто, если писка нет."""
    n = x.shape[1]
    seg = 4096 if n >= 4096 else 1024
    mono = x.mean(axis=0)
    if n < seg:
        mono = np.pad(mono, (0, seg - n))
        n = seg
    frames_m = mono[: (n // seg) * seg].reshape(-1, seg) * np.hanning(seg)
    psd = np.mean(np.abs(np.fft.rfft(frames_m, axis=1)) ** 2, axis=0)
    freqs = np.fft.rfftfreq(seg, 1.0 / SR)
    worst = 0.0
    worst_f = 0.0
    half = int(500 / (SR / seg))
    audible = psd.max() * 10 ** (SQUEAL_AUDIBLE_DB / 10)
    for i in np.where((freqs > SQUEAL_FREQ) & (psd > audible))[0]:
        lo, hi = max(0, i - half), min(len(psd), i + half)
        prom = 10 * np.log10(psd[i] / (np.median(psd[lo:hi]) + 1e-20) + 1e-20)
        if prom > worst:
            worst, worst_f = prom, freqs[i]
    if worst > SQUEAL_PROMINENCE_DB:
        return "писк %.0f Гц (+%.0f дБ над соседями)" % (worst_f, worst)
    return ""


def check(path):
    if os.path.basename(os.path.dirname(path)) == UI_DIR or is_event(path) or is_music(path):
        return check_one_shot(path)
    x = decode(path)
    problems = []
    n = x.shape[1]
    sec = n / SR
    if not np.all(np.isfinite(x)):
        problems.append("есть NaN/inf")
    peak = db(np.max(np.abs(x)))
    rms = db(np.sqrt(np.mean(x**2)))
    if not MIN_SEC <= sec <= MAX_SEC:
        problems.append("длина %.1f с вне %d–%d с" % (sec, MIN_SEC, MAX_SEC))
    if peak > PEAK_LIMIT_DB:
        problems.append("пик %.1f dBFS выше %.0f" % (peak, PEAK_LIMIT_DB))
    if rms < -60:
        problems.append("почти тишина (RMS %.1f dBFS)" % rms)

    # Стык: шаг через стык против обычных шагов.
    steps = np.abs(np.diff(x, axis=1))
    seam_step = np.max(np.abs(x[:, 0] - x[:, -1]))
    step_p999 = np.percentile(steps, 99.9)
    if seam_step > step_p999:
        problems.append("скачок на стыке %.4f больше 99.9%% шагов (%.4f)" % (seam_step, step_p999))
    # Щелчок: энергия второй разности в окне 3 мс вокруг стыка против таких же окон по файлу.
    w = int(0.003 * SR)
    looped = np.concatenate([x[:, -w:], x[:, :w]], axis=1)
    hp = np.sum(np.diff(looped, n=2, axis=1) ** 2)
    d2 = np.sum(np.diff(x, n=2, axis=1) ** 2, axis=0)
    frames = d2[: (len(d2) // (2 * w)) * 2 * w].reshape(-1, 2 * w).sum(axis=1)
    click_rank = 100.0 * np.mean(frames < hp)
    if click_rank > CLICK_PERCENTILE:
        problems.append("щелчок на стыке: перепад выше %.1f%% окон файла" % click_rank)
    edge = int(SEAM_WINDOW * SR)
    head = db(np.sqrt(np.mean(x[:, :edge] ** 2)))
    tail = db(np.sqrt(np.mean(x[:, -edge:] ** 2)))
    # Для редких слоёв (птицы, сова) у стыка может быть пауза между событиями — сравниваем только плотный звук.
    dense = min(head, tail) > rms - SPARSE_BELOW_DB
    if dense and abs(head - tail) > SEAM_RMS_DIFF_DB:
        problems.append("громкость конца %.1f и начала %.1f dBFS различается" % (tail, head))

    squeal = squeal_problem(x)
    if squeal:
        problems.append(squeal)
    info = "%d отсч.  %5.1f с  пик %6.1f  RMS %6.1f dBFS  стык: шаг %.4f/%.4f, перепад %4.1f%%, начало/конец %5.1f/%5.1f" % (
        n,
        sec,
        peak,
        rms,
        seam_step,
        step_p999,
        click_rank,
        head,
        tail,
    )
    return info, problems


def main():
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets", "audio")
    bad = 0
    for dirpath, _, files in sorted(os.walk(folder)):
        for name in sorted(files):
            if not name.endswith((".ogg", ".wav")):
                continue
            path = os.path.join(dirpath, name)
            info, problems = check(path)
            mark = "OK " if not problems else "!! "
            print("%s%-18s %s" % (mark, name, info))
            for p in problems:
                print("     - " + p)
            bad += bool(problems)
    bad += check_event_sets(folder)
    print("Файлов с замечаниями: %d" % bad)
    sys.exit(1 if bad else 0)


def check_event_sets(folder):
    """Наборы событий: 4–8 вариантов, громкость вариантов ровная. Возвращает число наборов с замечаниями."""
    root = folder if os.path.basename(folder) == EVENTS_DIR else os.path.join(folder, EVENTS_DIR)
    if not os.path.isdir(root):
        return 0
    bad = 0
    for set_name in sorted(os.listdir(root)):
        d = os.path.join(root, set_name)
        files = sorted(f for f in os.listdir(d) if f.endswith(".ogg"))
        levels = [active_rms(decode(os.path.join(d, f))) for f in files]
        spread = max(levels) - min(levels) if levels else 0.0
        problems = []
        if not EVENT_MIN_VARIANTS <= len(files) <= EVENT_MAX_VARIANTS:
            problems.append("вариантов %d, нужно %d–%d" % (len(files), EVENT_MIN_VARIANTS, EVENT_MAX_VARIANTS))
        if spread > SET_RMS_SPREAD_DB:
            problems.append("громкость вариантов различается на %.1f дБ" % spread)
        print("%sнабор %-13s %d вар.  громкость %.1f…%.1f dBFS" % ("!! " if problems else "OK ", set_name, len(files), min(levels), max(levels)))
        for p in problems:
            print("     - " + p)
        bad += bool(problems)
    return bad


if __name__ == "__main__":
    main()
