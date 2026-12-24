# Ассеты пробы 3D — источники и лицензии

Все файлы ниже — **CC0** (общественное достояние) с [Poly Haven](https://polyhaven.com/license): можно использовать
в игре и менять без указания автора; список ведём для порядка. Разрешение 1K, JPG (цвет — качество 88, нормали
OpenGL — 82, пересжаты из оригиналов). Папка скрыта от импорта Godot (`.gdignore`): файлы читаются кодом
(`scripts/photo.gd`), mip-уровни строятся при загрузке.

## Материалы (`textures/`, `<имя>_diff_1k.jpg` и `<имя>_nor_gl_1k.jpg`)

| Материал | Где в пробе | Источник |
|---|---|---|
| `rocky_terrain_02` | трава сверху (рельеф среднего масштаба) | https://polyhaven.com/a/rocky_terrain_02 |
| `sparse_grass` | трава вблизи, дёрн землянки | https://polyhaven.com/a/sparse_grass |
| `forest_leaves_04` | лесная подстилка | https://polyhaven.com/a/forest_leaves_04 |
| `aerial_grass_rock` | альпийские луга | https://polyhaven.com/a/aerial_grass_rock |
| `brown_mud_02` | утоптанная земля, тропы | https://polyhaven.com/a/brown_mud_02 |
| `mud_forest` | грязь у стен мазанок | https://polyhaven.com/a/mud_forest |
| `rock_face_03` | скалы гор (трипланарно) | https://polyhaven.com/a/rock_face_03 |
| `rock_face` | камень, осыпи | https://polyhaven.com/a/rock_face |
| `snow_02` | снег | https://polyhaven.com/a/snow_02 |
| `coast_sand_01` | песок, морское дно | https://polyhaven.com/a/coast_sand_01 |
| `farm_soil` | пашня, грядки | https://polyhaven.com/a/farm_soil |
| `pine_bark` | кора елей | https://polyhaven.com/a/pine_bark |
| `bark_brown_02` | кора лиственных | https://polyhaven.com/a/bark_brown_02 |
| `thatch_roof_angled` | солома крыш | https://polyhaven.com/a/thatch_roof_angled |
| `clay_plaster` | глиняные стены мазанок | https://polyhaven.com/a/clay_plaster |
| `wooden_rough_planks` | бревна сруба (зелень мха убрана тоном) | https://polyhaven.com/a/wooden_rough_planks |
| `wood_planks_grey` | доски: двери, фронтоны | https://polyhaven.com/a/wood_planks_grey |

## Небо (`hdri/`, 1K .hdr)

| Файл | Где | Источник |
|---|---|---|
| `kloofendal_48d_partly_cloudy_puresky_1k.hdr` | день (средний масштаб) | https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky |
| `qwantani_sunset_puresky_1k.hdr` | вечер (поселение) | https://polyhaven.com/a/qwantani_sunset_puresky |

## Листва (`foliage/`)

Карточки собраны скриптом `tools/make_foliage_cards.py` из фото-атласов моделей Poly Haven (CC0):

| Файл | Из чего | Источник |
|---|---|---|
| `broadleaf_card.png` | листья атласа `tree_small_02_leaves` (90 листьев в «клоке») | https://polyhaven.com/a/tree_small_02 |
| `fir_card.png` | веточки атласа `fir_tree_01_twig` (еловая лапа) | https://polyhaven.com/a/fir_tree_01 |

Не получилось скачать: ambientCG (файлы отдаются с `acg-download.struffelproductions.com` — домен закрыт),
Quaternius (наборы лежат на Google Drive; к тому же стиль — низкополигональный мультяшный, не подходит).
