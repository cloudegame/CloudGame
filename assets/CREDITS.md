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
