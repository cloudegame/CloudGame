extends RefCounted
## Логика лаунчера без окна и сети (#194): какой релиз GitHub взять для канала, какой файл скачать,
## нужно ли обновление, есть ли лаунчер новее. Проверяется тестами launcher/tests/run_tests.gd.
## Данные — ответ GitHub API /repos/<владелец>/<репозиторий>/releases (массив словарей).

## Версия самого лаунчера. Увеличивай на 1 при каждом изменении лаунчера: сборка кладёт это число
## в файл LAUNCHER_VERSION_ASSET рядом с ThousandAgesLauncher.exe, и старые лаунчеры скажут «Есть новый лаунчер».
## 2 — игра переименована в «Thousand Ages» (#232).
const LAUNCHER_VERSION := 2

const REPO := "cloudegame/CloudGame"
const RELEASES_URL := "https://api.github.com/repos/%s/releases?per_page=30" % REPO
const COMMITS_URL := "https://api.github.com/repos/%s/commits?sha=%s&per_page=%d"
## Файлы на GitHub. Игра переименована (#232): новые релизы — с новыми именами, старые (v0.1, v0.1.1) —
## со старыми, поэтому файл ищется по списку имён, новое — первым.
const GAME_ASSET := "ThousandAges.exe"
const GAME_ASSET_OLD := "ObserverGame.exe"
const GAME_ASSETS := [GAME_ASSET, GAME_ASSET_OLD]
const LAUNCHER_ASSET := "ThousandAgesLauncher.exe"
const LAUNCHER_ASSETS := [LAUNCHER_ASSET, "ObserverLauncher.exe"]
const LAUNCHER_VERSION_ASSET := "launcher-version.txt"

const CHANNEL_STABLE := "stable"  # последний релиз с тегом v* (не предрелиз)
const CHANNEL_TEST := "test"  # предрелиз nightly — для плейтестов
const CHANNELS := [CHANNEL_STABLE, CHANNEL_TEST]
const NIGHTLY_TAG := "nightly"
const SHORT_SHA := 7  # сколько знаков коммита показывать
const COMMITS_SHOWN := 8  # сколько последних коммитов показывать в «что нового» тестовой сборки
const COMMITS_FETCHED := 40  # сколько коммитов запрашивать (служебные записи журналов отбрасываются)
## Служебные коммиты агентов (журналы) в «что нового» не показываются: игроку они ничего не говорят.
const SKIP_COMMITS := ["Журнал "]


## Номер версии из тега: "v0.1.2" → [0, 1, 2]; не версия (нет «v» и цифр) — пустой массив.
static func parse_version(tag: String) -> Array:
	if not tag.begins_with("v"):
		return []
	var out := []
	for part in tag.substr(1).split("."):
		if not part.is_valid_int():
			return []
		out.append(part.to_int())
	return out


## Сравнить версии: -1 — a старше, 0 — равны, 1 — a новее. Недостающие части — нули (v0.1 = v0.1.0).
static func compare_versions(a: Array, b: Array) -> int:
	for i in maxi(a.size(), b.size()):
		var x: int = a[i] if i < a.size() else 0
		var y: int = b[i] if i < b.size() else 0
		if x != y:
			return 1 if x > y else -1
	return 0


## Релиз для канала или пустой словарь. Стабильная — самая новая версия v* (не черновик, не предрелиз,
## с файлом игры), тестовая — nightly.
static func pick_release(releases: Array, channel: String) -> Dictionary:
	var best := {}
	var best_version := []
	for r in releases:
		if not r is Dictionary or r.get("draft", false) or game_asset(r).is_empty():
			continue
		var tag := String(r.get("tag_name", ""))
		if channel == CHANNEL_TEST:
			if tag == NIGHTLY_TAG:
				return r
			continue
		var v := parse_version(tag)
		if v.is_empty() or r.get("prerelease", false):
			continue
		if best.is_empty() or compare_versions(v, best_version) > 0:
			best = r
			best_version = v
	return best


## Файл релиза по имени: {name, url, size, updated_at} или пустой словарь.
static func asset(release: Dictionary, name: String) -> Dictionary:
	for a in release.get("assets", []):
		if a is Dictionary and a.get("name", "") == name:
			return {
				"name": name,
				"url": String(a.get("browser_download_url", "")),
				"size": int(a.get("size", 0)),
				"updated_at": String(a.get("updated_at", "")),
			}
	return {}


## Файл игры в релизе (новое имя, иначе старое) или пустой словарь.
static func game_asset(release: Dictionary) -> Dictionary:
	return first_asset(release, GAME_ASSETS)


## Файл лаунчера в релизе (новое имя, иначе старое) или пустой словарь.
static func launcher_asset(release: Dictionary) -> Dictionary:
	return first_asset(release, LAUNCHER_ASSETS)


## Первый найденный файл релиза из списка имён или пустой словарь.
static func first_asset(release: Dictionary, names: Array) -> Dictionary:
	for name in names:
		var a := asset(release, name)
		if not a.is_empty():
			return a
	return {}


## Как запомнить установленную версию. Стабильная — тег; nightly — тег, коммит и время файла
## (тег nightly один и тот же, меняется коммит, а пересборка того же коммита меняет файл).
static func version_id(release: Dictionary) -> String:
	var tag := String(release.get("tag_name", ""))
	if tag != NIGHTLY_TAG:
		return tag
	return "%s@%s@%s" % [tag, short_sha(release), game_asset(release).get("updated_at", "")]


## Название версии для окна: «v0.1» или «nightly · d1df366 · 24.12.2026».
static func version_title(release: Dictionary) -> String:
	var tag := String(release.get("tag_name", ""))
	if tag != NIGHTLY_TAG:
		return tag
	var date := String(game_asset(release).get("updated_at", release.get("published_at", "")))
	return "nightly · %s · %s" % [short_sha(release), short_date(date)]


## Коммит тестовой сборки (первые знаки) из target_commitish; для релиза с веткой — пусто.
static func short_sha(release: Dictionary) -> String:
	var sha := String(release.get("target_commitish", ""))
	if sha.length() < 40 or not sha.is_valid_hex_number():
		return ""
	return sha.substr(0, SHORT_SHA)


## «2026-12-24T15:55:28Z» → «24.12.2026».
static func short_date(iso: String) -> String:
	var d := iso.get_slice("T", 0).split("-")
	if d.size() != 3:
		return iso
	return "%s.%s.%s" % [d[2], d[1], d[0]]


## Нужно ли скачивать: есть релиз с файлом игры, а установлена другая версия или файла игры нет.
static func needs_update(release: Dictionary, installed_id: String, game_exists: bool) -> bool:
	if release.is_empty() or game_asset(release).is_empty():
		return false
	return not game_exists or installed_id != version_id(release)


## Скачанный файл цел: размер совпадает с размером в релизе (обрыв связи даёт файл короче).
static func download_complete(downloaded: int, expected: int) -> bool:
	return expected > 0 and downloaded == expected


## «Что нового» стабильной версии — описание релиза (без лишних пустых строк и \r).
static func release_notes(release: Dictionary) -> String:
	var body := String(release.get("body", "")).replace("\r\n", "\n").strip_edges()
	while body.contains("\n\n\n"):
		body = body.replace("\n\n\n", "\n\n")
	return body if not body.is_empty() else "Описания нет."


## «Что нового» тестовой сборки по ответу GitHub /commits: «• заголовок коммита» построчно,
## без служебных записей журналов, не больше COMMITS_SHOWN.
static func commits_notes(commits: Array) -> String:
	var lines := []
	for c in commits:
		if not c is Dictionary or lines.size() >= COMMITS_SHOWN:
			continue
		var msg := String(c.get("commit", {}).get("message", "")).get_slice("\n", 0).strip_edges()
		if msg.is_empty() or SKIP_COMMITS.any(func(p: String) -> bool: return msg.begins_with(p)):
			continue
		lines.append("• " + msg)
	return "\n".join(lines)


## Адрес последних коммитов тестовой сборки или пусто (нет коммита).
static func commits_url(release: Dictionary) -> String:
	var sha := String(release.get("target_commitish", ""))
	if sha.is_empty():
		return ""
	return COMMITS_URL % [REPO, sha, COMMITS_FETCHED]


## Версия лаунчера из файла launcher-version.txt; не число — 0 (не предлагать обновление).
static func parse_launcher_version(text: String) -> int:
	var t := text.strip_edges()
	return t.to_int() if t.is_valid_int() else 0


## Есть ли лаунчер новее этого.
static func launcher_outdated(remote_version: int) -> bool:
	return remote_version > LAUNCHER_VERSION
