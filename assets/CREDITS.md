# Авторство ассетов

Все спрайты в `assets/sprites/` нарисованы для проекта вручную в SVG (агент-художник).
Все шейдеры и процедурные текстуры в `assets/shaders/` написаны для проекта (агент-художник); текстуры природы генерируются шумом прямо в шейдерах, готовых картинок не используется.
Интерфейс (`assets/ui/`, задача #33): текстуры пергамента и дерева сгенерированы кодом (`tools/gen_ui_textures.py`),
иконки нарисованы в SVG генератором `tools/gen_ui_icons.py` (агент-художник).
Все звуки в `assets/audio/` синтезированы для проекта кодом (агент-звукорежиссёр): генераторы — `tools/audio/` (`gen_nature.py` — природа, `gen_settlement.py` — поселения, `gen_ui.py` — интерфейс; проверка — `check_audio.py` и `mix_check.py`). Записей и сэмплов со стороны не используется, лицензия — как у проекта.

## Внешние ассеты
| Файл | Что | Автор | Лицензия |
|---|---|---|---|
| `assets/ui/fonts/Lora-Variable.ttf`, `Lora-Italic-Variable.ttf` | шрифт Lora 3.008 (кириллица, переменная насыщенность 400–700) | The Lora Project Authors (Cyreal), https://github.com/cyrealtype/Lora-Cyrillic | SIL Open Font License 1.1, текст — `assets/ui/fonts/OFL.txt` |
