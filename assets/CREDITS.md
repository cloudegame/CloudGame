# Авторство ассетов

Все спрайты в `assets/sprites/` нарисованы для проекта вручную в SVG (агент-художник).
Все шейдеры и процедурные текстуры в `assets/shaders/` написаны для проекта (агент-художник); текстуры природы генерируются шумом прямо в шейдерах, готовых картинок не используется.
Интерфейс (`assets/ui/`, задача #33): текстуры пергамента и дерева сгенерированы кодом (`tools/gen_ui_textures.py`),
иконки нарисованы в SVG генератором `tools/gen_ui_icons.py` (агент-художник).
Все звуки в `assets/audio/` синтезированы для проекта кодом (агент-звукорежиссёр): генераторы — `tools/audio/` (`gen_nature.py` — природа, `gen_settlement.py` — поселения, `gen_ui.py` — интерфейс, `gen_events.py` — наборы звуков-событий, `gen_spatial.py` — моно-источники для 3D; проверка — `check_audio.py` и `mix_check.py`). Записей и сэмплов со стороны не используется, лицензия — как у проекта.

Проба 3D (`probe3d/`, задача #184): рельеф, вода, деревья, постройки, трава и все материалы сделаны процедурно кодом и шейдерами (агент-художник), готовых моделей и текстур нет; шрифт подписи — Lora Italic (копия, см. ниже).

## Внешние ассеты
| Файл | Что | Автор | Лицензия |
|---|---|---|---|
| `assets/ui/fonts/Lora-Variable.ttf`, `Lora-Italic-Variable.ttf` | шрифт Lora 3.008 (кириллица, переменная насыщенность 400–700) | The Lora Project Authors (Cyreal), https://github.com/cyrealtype/Lora-Cyrillic | SIL Open Font License 1.1, текст — `assets/ui/fonts/OFL.txt` (копия для пробы 3D — `probe3d/fonts/`) |
| `assets/ui/fonts/CormorantGaramond-Variable.ttf` | шрифт Cormorant Garamond (кириллица, насыщенность 300–700) — название игры в меню (#225) | Christian Thalmann, The Cormorant Project Authors, https://github.com/CatharsisFonts/Cormorant | SIL Open Font License 1.1, `assets/ui/fonts/OFL-CormorantGaramond.txt` |
| `assets/ui/fonts/EBGaramond-Variable.ttf`, `EBGaramond-Italic-Variable.ttf` | шрифт EB Garamond (кириллица, насыщенность 400–800) — пункты меню и текст (#225) | Georg Duffner, Octavio Pardo, https://github.com/octaviopardo/EBGaramond12 | SIL Open Font License 1.1, `assets/ui/fonts/OFL-EBGaramond.txt` |
| `assets/ui/fonts/AlegreyaSC-Regular.ttf` | шрифт Alegreya SC (капитель, кириллица) — подписи и заголовки разделов (#225) | Juan Pablo del Peral, Huerta Tipográfica, https://github.com/huertatipografica/Alegreya | SIL Open Font License 1.1, `assets/ui/fonts/OFL-AlegreyaSC.txt` |

Фоны меню `assets/ui/textures/menu_bg_*.jpg` (#225) — кадры нашей пробы 3D (`probe3d/`, `--menu-flight`), лицензия — как у проекта; фотоматериалы в них — CC0 Poly Haven (см. `probe3d/assets/CREDITS.md`).

## 3D-карта мира (`assets/world3d/`, задача #217)
Файлы перенесены из пробы 3D (`probe3d/assets/`, полный список источников — `probe3d/assets/CREDITS.md`). Все — **CC0**
(общественное достояние) с [Poly Haven](https://polyhaven.com/license). JPG и PNG экспортируются в игру как есть
(импорт «keep», читает `scripts/view/world3d/photo.gd`), небо импортируется как текстура.

| Файл | Где на 3D-карте | Источник |
|---|---|---|
| `textures/rocky_terrain_02_*` | трава сверху | https://polyhaven.com/a/rocky_terrain_02 |
| `textures/forest_leaves_04_*` | лесная подстилка | https://polyhaven.com/a/forest_leaves_04 |
| `textures/aerial_grass_rock_*` | альпийские луга, тундра | https://polyhaven.com/a/aerial_grass_rock |
| `textures/rock_face_03_*` | скалы гор | https://polyhaven.com/a/rock_face_03 |
| `textures/snow_02_*` | снег | https://polyhaven.com/a/snow_02 |
| `textures/coast_sand_01_*` | песок, дно, пустыня | https://polyhaven.com/a/coast_sand_01 |
| `textures/pine_bark_*` | кора елей | https://polyhaven.com/a/pine_bark |
| `textures/bark_brown_02_*` | кора лиственных | https://polyhaven.com/a/bark_brown_02 |
| `textures/mud_forest_*` | болото | https://polyhaven.com/a/mud_forest |
| `foliage/broadleaf_card.png` | листва (из атласа `tree_small_02`) | https://polyhaven.com/a/tree_small_02 |
| `foliage/fir_card.png` | хвоя (из атласа `fir_tree_01`) | https://polyhaven.com/a/fir_tree_01 |
| `hdri/kloofendal_48d_partly_cloudy_puresky_1k.hdr` | небо и свет | https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky |

Шейдеры `assets/shaders/world3d/` — из пробы 3D (написаны для проекта), бумажная карта и озёра — переделаны под весь мир.
