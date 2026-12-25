"""Музыка с лицензией CC0 с opengameart.org (#234): поиск, проверка лицензии, скачивание.

Поиск — по разделу «Music» с фильтром лицензии CC0; перед скачиванием лицензия проверяется ещё раз по
странице работы (среди лицензий есть CC0). Скачивается аудиофайл работы (ogg, mp3 или wav).

Запуск из корня проекта (подобрать кандидатов):
    python3 tools/audio/oga.py "tribal"
Печатает: адрес работы, автор, файлы. Скачанное лежит в tools/audio/.cache/oga/ (не в git).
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
CACHE = os.path.join(ROOT, "tools", "audio", ".cache", "oga")
SITE = "https://opengameart.org"
TYPE_MUSIC = "12"  # раздел «Music»
LICENSE_CC0 = "4"
UA = "Mozilla/5.0 (X11; Linux x86_64) ThousandAges-sound-agent"
PAUSE_SEC = 1.0
AUDIO_EXT = (".ogg", ".mp3", ".wav", ".flac")


def _get(url, out=None):
    cmd = ["curl", "-sSfL", "-A", UA, url]
    if out:
        cmd += ["-o", out]
    for attempt in range(5):
        time.sleep(PAUSE_SEC * (1 + 3 * attempt))
        done = subprocess.run(cmd, capture_output=True)
        if done.returncode == 0:
            return out if out else done.stdout.decode("utf-8", "replace")
    raise RuntimeError(f"Не скачать {url}: {done.stderr.decode(errors='replace').strip()}")


def search(keys):
    """Адреса работ (slug после /content/) раздела «Music» с лицензией CC0."""
    q = urllib.parse.urlencode(
        {"keys": keys, "field_art_type_tid[]": TYPE_MUSIC, "field_art_licenses_tid[]": LICENSE_CC0, "sort_by": "count"}
    )
    text = _get(f"{SITE}/art-search-advanced?{q}")
    slugs = []
    for slug in re.findall(r'class="art-preview-title"><a href="/content/([^"]+)"', text):
        if slug not in slugs:
            slugs.append(slug)
    return slugs


def info(slug):
    """Сведения о работе: название, автор, лицензии, файлы. Кэш — .cache/oga/<slug>.json."""
    os.makedirs(CACHE, exist_ok=True)
    meta_path = os.path.join(CACHE, slug + ".json")
    if os.path.exists(meta_path):
        with open(meta_path, encoding="utf-8") as f:
            return json.load(f)
    url = f"{SITE}/content/{slug}"
    text = _get(url)
    title = re.search(r"<title>(.*?) \| OpenGameArt", text)
    author = re.search(r'Author:&nbsp;.*?<a href="/users/[^"]+">([^<]+)</a>', text, re.S)
    licenses = re.findall(r"<div class='license-name'>([^<]+)</div>", text)
    files = sorted(set(u for u in re.findall(r'href="(https://opengameart\.org/sites/default/files/[^"]+)"', text)
                       if u.lower().endswith(AUDIO_EXT)))
    meta = {
        "slug": slug,
        "url": url,
        "title": html.unescape(title.group(1)) if title else slug,
        "author": html.unescape(author.group(1)) if author else "",
        "licenses": licenses,
        "files": files,
    }
    with open(meta_path, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    return meta


def fetch(slug, file_name=None):
    """Путь к скачанному файлу работы (кэш). Только если среди лицензий работы есть CC0."""
    meta = info(slug)
    # Работа под несколькими лицензиями (например, OGA-BY 3.0 и CC0) — берём её на условиях CC0.
    if "CC0" not in meta["licenses"]:
        raise RuntimeError(f"{slug}: лицензия {meta['licenses']}, нужна CC0")
    files = [f for f in meta["files"] if file_name is None or f.endswith(file_name)]
    if not files:
        raise RuntimeError(f"{slug}: нет аудиофайла {file_name or ''}")
    url = files[0]
    path = os.path.join(CACHE, slug + "__" + urllib.parse.unquote(url.rsplit("/", 1)[1]))
    if not os.path.exists(path):
        _get(url, path)
    return path, meta


def main():
    for slug in search(sys.argv[1])[:15]:
        m = info(slug)
        names = ", ".join(urllib.parse.unquote(f.rsplit("/", 1)[1]) for f in m["files"])[:90]
        print(f"{slug:<40} {m['author']:<16} {'/'.join(m['licenses']):<8} {names}")


if __name__ == "__main__":
    main()
