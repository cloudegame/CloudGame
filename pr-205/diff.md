# Скриншоты PR #205 против main

Сравнение с кадрами `main/` (коммит `28e0201`). Только для сведения, сборку не валит.
Кадр изменён, если заметно изменилось больше 0,3 % площади (пиксель отличается больше чем на 64 из 255 и не просто сдвинут на 2 пикс.) или средний цвет сдвинулся больше чем на 1,0.
На картинке-разнице: пурпурный — заметные изменения, жёлтый — мелкие отличия (часто шум анимации воды и ветра).
Если `main/` снят до последних слияний в main, часть отличий может быть не от этого PR.

**Изменились: 9**, без изменений: 134, новых: 4, пропало: 0.

## Изменившиеся кадры

| Кадр | Площадь | Сдвиг цвета | Разница |
|---|---|---|---|
| `world_river_close` | 0,50 % | 0,5 | `diff_world_river_close.png` |
| `world_terrain` | 0,33 % | 0,4 | `diff_world_terrain.png` |
| `world_coast` | 0,32 % | 0,8 | `diff_world_coast.png` |
| `world_transition` | 0,31 % | 0,2 | `diff_world_transition.png` |
| `world_close` | 0,31 % | 0,2 | `diff_world_close.png` |
| `world_long_history_disaster` | 0,31 % | 0,2 | `diff_world_long_history_disaster.png` |
| `world_4continents_labels` | 0,31 % | 0,2 | `diff_world_4continents_labels.png` |
| `world_settlements` | 0,30 % | 0,3 | `diff_world_settlements.png` |
| `world_animals_close` | 0,26 % | 1,0 | `diff_world_animals_close.png` |

## Новые кадры (в main их нет)

- `menu_keys`
- `menu_settings`
- `world_keys`
- `world_settings`

Кадры `probe3d_*` снимает отдельное задание, здесь они не сравниваются.
