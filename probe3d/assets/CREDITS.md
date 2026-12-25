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
| `castle_wall_slates` | сухая кладка из сланца: горные дома (#236) | https://polyhaven.com/a/castle_wall_slates |
| `clay_block_wall` | саман — сырцовый кирпич под обмазкой: пустыня (#236) | https://polyhaven.com/a/clay_block_wall |
| `hessian_230` | грубая ткань: войлок юрт (тон и пятна — в шейдере, #236) | https://polyhaven.com/a/hessian_230 |
| `brown_leather` | кожа: шатры, растянутые шкуры, мехи кузнеца (#236) | https://polyhaven.com/a/brown_leather |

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

## Звери и люди с анимациями (`../models/`, #223)

Все модели — **CC0** с [OpenGameArt](https://opengameart.org). Импорт — FBX встроенным импортёром Godot (ufbx);
свет и камеры из сцен Blender убираются при создании фигуры (`scripts/life.gd`), цвета задаются кодом
(вершинные цвета этих FBX в Godot не приходят).

| Файл | Что | Анимации | Автор, источник |
|---|---|---|---|
| `man_fur.fbx`, `woman_fur.fbx` | люди в мехах (эпоха шкур) | Idle, Walk, Walk_Carry, PickUp, Punch, SitDown, Victory… | Quaternius, Ultimate Animated Character Pack (Viking_Male/Female), https://opengameart.org/content/animated-characters-pack |
| `man_worker.fbx`, `woman_worker.fbx` | люди в домотканой одежде | те же | Quaternius, тот же набор (Worker_Male/Female) |
| `wolf.fbx` | волк | Idle, Walking | Quaternius, Animal Pack Vol.2, https://opengameart.org/content/animated-animales-low-poly |
| `fox.fbx`, `bird.fbx` | лиса, птица | бег, взмахи крыльев | Quaternius, Animals Pack, https://opengameart.org/content/5-low-poly-animals |
| `eagle.fbx` | орёл | Flying, Idle | Quaternius, Animal Pack Vol.2 |
| `sheep.fbx` | овца | Idle, Jump | Quaternius, Farm Animals, https://opengameart.org/content/lowpoly-animated-farm-animal-pack |
| `deer/` | олениха (текстуры `doe-*.png`) | Idle (пастьба), Run | Čestmír Dammer (cdmir), https://opengameart.org/content/deer-female |
| `rabbit/` | заяц (текстуры) | Jump, Running, Sitting… | Čestmír Dammer (cdmir), https://opengameart.org/content/rabbit-0 |
