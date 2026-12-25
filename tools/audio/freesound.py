"""Записи CC0 с freesound.org (#231): поиск, проверка лицензии, скачивание.

Без ключа API: читаем обычные страницы сайта. Поиск — с фильтром «Creative Commons 0», а лицензию
каждой записи перед скачиванием проверяем ещё раз по её собственной странице (ссылка на
creativecommons.org/publicdomain/zero). Скачиваем предпрослушку высокого качества (Ogg Vorbis
192 кбит/с, 44,1 кГц) — для звуков игры её хватает, а оригиналы сайт отдаёт только после входа.

Запуск из корня проекта (подобрать кандидатов):
    python3 tools/audio/freesound.py "wolf howl" [страниц]
Печатает: номер, длительность, автор, название. Скачанное лежит в tools/audio/.cache/ (не в git).
"""

import html
import json
import os
import re
import subprocess
import sys
import time
import urllib.parse

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
CACHE = os.path.join(ROOT, "tools", "audio", ".cache")
SITE = "https://freesound.org"
CC0_FILTER = 'license:"Creative Commons 0"'
CC0_MARK = "publicdomain/zero/1.0"
UA = "Mozilla/5.0 (X11; Linux x86_64) ThousandAges-sound-agent"
PAUSE_SEC = 1.5  # пауза перед запросом; при отказе — дольше
ATTEMPTS = 6
LIST_LIMIT = 12  # сколько кандидатов печатать на запрос


def _get(url, out=None):
    """Страница (текст) или файл (out — путь) через curl: так работает прокси облака.
    Сайт отвечает 403, если спрашивать часто: ждём и повторяем, между запросами — пауза."""
    cmd = ["curl", "-sSfL", "-A", UA, url]
    if out:
        cmd += ["-o", out]
    for attempt in range(ATTEMPTS):
        time.sleep(PAUSE_SEC * (1 + 3 * attempt))
        done = subprocess.run(cmd, capture_output=True)
        if done.returncode == 0:
            return out if out else done.stdout.decode("utf-8", "replace")
    raise RuntimeError(f"Не скачать {url}: {done.stderr.decode(errors='replace').strip()}")


def search(query, pages=1):
    """Номера звуков CC0 по запросу: [(sound_id, user)], без повторов, в порядке выдачи."""
    found = []
    for page in range(1, pages + 1):
        q = urllib.parse.urlencode({"q": query, "f": CC0_FILTER, "page": page})
        text = _get(f"{SITE}/search/?{q}")
        for user, sid in re.findall(r"/people/([^/\"]+)/sounds/(\d+)/", text):
            if (int(sid), user) not in found:
                found.append((int(sid), user))
    return found


def info(sound_id, user):
    """Сведения о записи с её страницы; лицензия проверяется здесь же. Кэшируется в .cache/<id>.json."""
    os.makedirs(CACHE, exist_ok=True)
    meta_path = os.path.join(CACHE, f"{sound_id}.json")
    if os.path.exists(meta_path):
        with open(meta_path, encoding="utf-8") as f:
            return json.load(f)
    url = f"{SITE}/people/{user}/sounds/{sound_id}/"
    text = _get(url)
    title = re.search(r"<title>Freesound - (.*?) by ([^<]+)</title>", text, re.S)
    duration = re.search(r'data-duration="([\d.]+)"', text)
    previews = re.findall(r"https://cdn\.freesound\.org/previews/[^\"']+-hq\.mp3", text)
    meta = {
        "id": sound_id,
        "user": user,
        "url": url,
        "title": html.unescape(title.group(1).strip()) if title else str(sound_id),
        "author": html.unescape(title.group(2).strip()) if title else user,
        "duration": float(duration.group(1)) if duration else 0.0,
        "cc0": CC0_MARK in text,
        "preview": previews[0].replace("-hq.mp3", "-hq.ogg") if previews else "",
    }
    with open(meta_path, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    return meta


def fetch(sound_id, user):
    """Путь к скачанной записи (кэш). Падает, если запись не CC0: такие в игру не берём."""
    meta = info(sound_id, user)
    if not meta["cc0"]:
        raise RuntimeError(f"Запись {sound_id} не CC0: {meta['url']}")
    path = os.path.join(CACHE, f"{sound_id}.ogg")
    if not os.path.exists(path):
        _get(meta["preview"], path)
    return path, meta


def main():
    query = sys.argv[1]
    pages = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    for sid, user in search(query, pages)[:LIST_LIMIT]:
        m = info(sid, user)
        mark = "" if m["cc0"] else "  [НЕ CC0]"
        print(f"{sid:>7} {m['duration']:6.1f}s {user:<22} {m['title'][:60]}{mark}")


if __name__ == "__main__":
    main()
