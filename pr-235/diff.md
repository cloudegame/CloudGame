# Скриншоты PR #235 против main

Сравнение с кадрами `main/` (коммит `4322511`). Только для сведения, сборку не валит.
Кадр изменён, если заметно изменилось больше 0,3 % площади (пиксель отличается больше чем на 64 из 255 и не просто сдвинут на 2 пикс.) или средний цвет сдвинулся больше чем на 1,0.
На картинке-разнице: пурпурный — заметные изменения, жёлтый — мелкие отличия (часто шум анимации воды и ветра).
Если `main/` снят до последних слияний в main, часть отличий может быть не от этого PR.

**Изменились: 10**, без изменений: 152, новых: 0, пропало: 0.

## Изменившиеся кадры

| Кадр | Площадь | Сдвиг цвета | Разница |
|---|---|---|---|
| `menu_new_world` | 3,76 % | 0,1 | `diff_menu_new_world.png` |
| `menu_settings` | 3,15 % | 0,1 | `diff_menu_settings.png` |
| `menu_keys` | 2,21 % | 0,1 | `diff_menu_keys.png` |
| `menu_load` | 1,77 % | 0,1 | `diff_menu_load.png` |
| `menu` | 1,66 % | 0,1 | `diff_menu.png` |
| `launcher_offline` | 0,35 % | 0,0 | `diff_launcher_offline.png` |
| `world_animals_close` | 0,05 % | 1,1 | `diff_world_animals_close.png` |
| `world_camp_closer` | 0,00 % | 2,2 | `diff_world_camp_closer.png` |
| `world_camp_close` | 0,00 % | 1,8 | `diff_world_camp_close.png` |
| `art_lab_animals_close` | 0,00 % | 1,2 | `diff_art_lab_animals_close.png` |

Кадры `probe3d_*` снимает отдельное задание, здесь они не сравниваются.
