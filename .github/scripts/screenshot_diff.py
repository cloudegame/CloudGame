#!/usr/bin/env python3
"""Сравнение скриншотов PR с кадрами основной ветки (задача #46).

Запуск: python3 screenshot_diff.py <папка кадров main> <папка кадров PR> <куда писать> [--pr=N] [--skip-prefix=P]

--skip-prefix: кадры с этим началом имени не сравниваются и не считаются пропавшими (их снимает
другое задание, например probe3d_* — отдельное задание пробы 3D).

Для каждого кадра PR ищет одноимённый кадр main. Если кадр заметно изменился, пишет
картинку-разницу diff_<кадр>.png и строку в сводку diff.md. Новые кадры (нет в main)
и пропавшие (нет в PR) — отдельными списками. Сравнение только информационное:
код выхода 0 при любом результате.

Кадры снимаются с программной отрисовкой, и вода, трава и деревья анимированы по реальному
времени, поэтому два запуска одного и того же кода дают немного разные кадры. Пороги ниже
подобраны по парам кадров main, снятым для коммитов, менявших только журналы:
шум — до 0,2 % площади и до 0,4 сдвига среднего цвета.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

# Пиксель изменён, если хоть один канал отличается больше чем на столько (из 255).
PIXEL_TOLERANCE = 64
# Сдвиг до стольких пикселей не считаем изменением: деревья и трава качаются от ветра,
# спрайты смещаются на пиксель. Пиксель изменён, только если похожего нет рядом в другом кадре.
SHIFT_TOLERANCE = 2
# Одиночные изменённые пиксели (без изменённых соседей) не считаем: это сглаживание краёв.
IGNORE_ISOLATED = True
# Кадр изменён, если изменилось больше этой доли площади (0.003 = 0,3 %)...
FRAME_CHANGED_SHARE = 0.003
# ...или средний цвет кадра сдвинулся больше чем на столько (из 255) хоть в одном канале:
# так видна смена оттенков, где каждый пиксель поменялся меньше PIXEL_TOLERANCE.
FRAME_MEAN_SHIFT = 1.0
# Мягкий порог для подсветки мелких отличий на картинке-разнице (без учёта сдвига).
SOFT_TOLERANCE = 24
# Насколько приглушить кадр PR на картинке-разнице (0 — чёрный, 1 — как есть).
DIFF_BACKGROUND_DIM = 0.35
# Цвета на картинке-разнице: заметные изменения и мелкие отличия (могут быть шумом).
DIFF_COLOR = (255, 0, 200)
SOFT_COLOR = (200, 170, 40)
SUMMARY_NAME = "diff.md"
DIFF_PREFIX = "diff_"


def load_rgb(path: Path) -> np.ndarray:
    with Image.open(path) as img:
        return np.asarray(img.convert("RGB"), dtype=np.int16)


def unmatched(src: np.ndarray, other: np.ndarray) -> np.ndarray:
    """Пиксели src, для которых в other нет похожего пикселя в пределах SHIFT_TOLERANCE."""
    r = SHIFT_TOLERANCE
    h, w = src.shape[:2]
    padded = np.pad(other, ((r, r), (r, r), (0, 0)), mode="edge")
    best = np.full((h, w), 255, dtype=np.int16)
    for dy in range(2 * r + 1):
        for dx in range(2 * r + 1):
            diff = np.abs(src - padded[dy : dy + h, dx : dx + w]).max(axis=2)
            np.minimum(best, diff, out=best)
    return best > PIXEL_TOLERANCE


def drop_isolated(mask: np.ndarray) -> np.ndarray:
    """Убирает пиксели без изменённых соседей (любой из 8 вокруг)."""
    padded = np.pad(mask, 1)
    neighbours = np.zeros(mask.shape, dtype=np.int8)
    h, w = mask.shape
    for dy in (0, 1, 2):
        for dx in (0, 1, 2):
            if dy != 1 or dx != 1:
                neighbours += padded[dy : dy + h, dx : dx + w]
    return mask & (neighbours > 0)


def changed_mask(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """Маска заметно изменённых пикселей двух кадров одного размера."""
    mask = np.abs(a - b).max(axis=2) > PIXEL_TOLERANCE
    if SHIFT_TOLERANCE > 0 and mask.any():
        # Проверяем в обе стороны: появилось в PR или пропало из main.
        mask &= unmatched(b, a) | unmatched(a, b)
    if IGNORE_ISOLATED and mask.any():
        mask = drop_isolated(mask)
    return mask


def mean_shift(a: np.ndarray, b: np.ndarray) -> float:
    """Насколько сдвинулся средний цвет кадра (наибольший по каналам)."""
    return float(np.abs(a.mean(axis=(0, 1)) - b.mean(axis=(0, 1))).max())


def write_diff_image(main_img: np.ndarray, pr_img: np.ndarray, mask: np.ndarray, out: Path) -> None:
    """Кадр PR приглушённо-серым, мелкие отличия — жёлтым, заметные изменения — пурпурным."""
    base = pr_img.astype(np.float32).mean(axis=2, keepdims=True) * DIFF_BACKGROUND_DIM
    rgb = np.repeat(base, 3, axis=2).astype(np.uint8)
    rgb[np.abs(main_img - pr_img).max(axis=2) > SOFT_TOLERANCE] = SOFT_COLOR
    rgb[mask] = DIFF_COLOR
    Image.fromarray(rgb).save(out, optimize=True)


def frame_names(folder: Path, skip: str = "") -> set:
    return {
        p.stem
        for p in folder.glob("*.png")
        if not p.stem.startswith(DIFF_PREFIX) and not (skip and p.stem.startswith(skip))
    }


def compare(main_dir: Path, pr_dir: Path, out_dir: Path, skip: str = ""):
    """Сравнивает кадры и пишет картинки-разницы.

    Возвращает (изменённые [(имя, доля площади, сдвиг цвета, файл разницы или примечание)],
    новые, пропавшие, число кадров без изменений).
    """
    main_names, pr_names = frame_names(main_dir, skip), frame_names(pr_dir, skip)
    changed, unchanged = [], 0
    for name in sorted(pr_names & main_names):
        a = load_rgb(main_dir / f"{name}.png")
        b = load_rgb(pr_dir / f"{name}.png")
        if a.shape != b.shape:
            note = f"размер {a.shape[1]}×{a.shape[0]} → {b.shape[1]}×{b.shape[0]}"
            changed.append((name, 1.0, 0.0, note))
            continue
        mask = changed_mask(a, b)
        share = float(mask.mean())
        shift = mean_shift(a, b)
        if share > FRAME_CHANGED_SHARE or shift > FRAME_MEAN_SHIFT:
            diff_name = f"{DIFF_PREFIX}{name}.png"
            write_diff_image(a, b, mask, out_dir / diff_name)
            changed.append((name, share, shift, f"`{diff_name}`"))
        else:
            unchanged += 1
    changed.sort(key=lambda item: (-item[1], -item[2]))
    return changed, sorted(pr_names - main_names), sorted(main_names - pr_names), unchanged


def number(value: float, digits: int = 2) -> str:
    return f"{value:.{digits}f}".replace(".", ",")


def summary(pr: str, main_commit: str, changed, new, removed, unchanged) -> list:
    lines = [f"# Скриншоты PR #{pr} против main" if pr else "# Скриншоты против main", ""]
    lines += [
        f"Сравнение с кадрами `main/` (коммит `{main_commit or '?'}`). Только для сведения, сборку не валит.",
        f"Кадр изменён, если заметно изменилось больше {number(FRAME_CHANGED_SHARE * 100, 1)} % площади "
        f"(пиксель отличается больше чем на {PIXEL_TOLERANCE} из 255 и не просто сдвинут на "
        f"{SHIFT_TOLERANCE} пикс.) или средний цвет сдвинулся больше чем на {number(FRAME_MEAN_SHIFT, 1)}.",
        "На картинке-разнице: пурпурный — заметные изменения, жёлтый — мелкие отличия "
        "(часто шум анимации воды и ветра).",
        "Если `main/` снят до последних слияний в main, часть отличий может быть не от этого PR.",
        "",
        f"**Изменились: {len(changed)}**, без изменений: {unchanged}, новых: {len(new)}, пропало: {len(removed)}.",
        "",
    ]
    if changed:
        lines += ["## Изменившиеся кадры", "", "| Кадр | Площадь | Сдвиг цвета | Разница |", "|---|---|---|---|"]
        for name, share, shift, link in changed:
            lines.append(f"| `{name}` | {number(share * 100)} % | {number(shift, 1)} | {link} |")
        lines.append("")
    if new:
        lines += ["## Новые кадры (в main их нет)", ""] + [f"- `{n}`" for n in new] + [""]
    if removed:
        lines += ["## Пропавшие кадры (есть в main, нет в PR)", ""] + [f"- `{n}`" for n in removed] + [""]
    return lines


def main(argv) -> int:
    args = [a for a in argv if not a.startswith("--")]
    opts = dict(a[2:].split("=", 1) for a in argv if a.startswith("--") and "=" in a)
    if len(args) != 3:
        print(__doc__)
        return 2
    main_dir, pr_dir, out_dir = (Path(a) for a in args)
    out_dir.mkdir(parents=True, exist_ok=True)
    # Старые разницы этого PR удаляем: кадр мог перестать отличаться.
    for old in list(out_dir.glob(f"{DIFF_PREFIX}*.png")) + [out_dir / SUMMARY_NAME]:
        old.unlink(missing_ok=True)

    if not main_dir.is_dir() or not any(main_dir.glob("*.png")):
        lines = ["# Скриншоты против main", "", "Кадров `main/` нет — сравнивать не с чем."]
    else:
        commit_file = main_dir / "commit.txt"
        main_commit = commit_file.read_text().split("\n", 1)[0].strip()[:7] if commit_file.exists() else ""
        skip = opts.get("skip-prefix", "")
        changed, new, removed, unchanged = compare(main_dir, pr_dir, out_dir, skip)
        lines = summary(opts.get("pr", ""), main_commit, changed, new, removed, unchanged)
        if skip:
            lines.append(f"Кадры `{skip}*` снимает отдельное задание, здесь они не сравниваются.")
    (out_dir / SUMMARY_NAME).write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
