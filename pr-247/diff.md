# Скриншоты PR #247 против main

Сравнение с кадрами `main/` (коммит `6bc730f`). Только для сведения, сборку не валит.
Кадр изменён, если заметно изменилось больше 0,3 % площади (пиксель отличается больше чем на 64 из 255 и не просто сдвинут на 2 пикс.) или средний цвет сдвинулся больше чем на 1,0.
На картинке-разнице: пурпурный — заметные изменения, жёлтый — мелкие отличия (часто шум анимации воды и ветра).
Если `main/` снят до последних слияний в main, часть отличий может быть не от этого PR.

**Изменились: 9**, без изменений: 167, новых: 4, пропало: 0.

## Изменившиеся кадры

| Кадр | Площадь | Сдвиг цвета | Разница |
|---|---|---|---|
| `world_settings` | 0,82 % | 1,0 | `diff_world_settings.png` |
| `menu_settings` | 0,82 % | 1,0 | `diff_menu_settings.png` |
| `possess` | 0,43 % | 0,0 | `diff_possess.png` |
| `world3d_night` | 0,36 % | 0,7 | `diff_world3d_night.png` |
| `world3d_political` | 0,31 % | 0,3 | `diff_world3d_political.png` |
| `world_animals_close` | 0,05 % | 1,2 | `diff_world_animals_close.png` |
| `world_camp_close` | 0,00 % | 1,9 | `diff_world_camp_close.png` |
| `world_camp_closer` | 0,00 % | 2,1 | `diff_world_camp_closer.png` |
| `art_lab_animals_close` | 0,00 % | 1,2 | `diff_art_lab_animals_close.png` |

## Новые кадры (в main их нет)

- `world3d_camp`
- `world3d_settlement`
- `world3d_settlement_night`
- `world_perf_test`

Кадры `probe3d_*` снимает отдельное задание, здесь они не сравниваются.
