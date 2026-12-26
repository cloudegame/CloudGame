# Авторство ассетов

Все спрайты в `assets/sprites/` нарисованы для проекта вручную в SVG (агент-художник).
Все шейдеры и процедурные текстуры в `assets/shaders/` написаны для проекта (агент-художник); текстуры природы генерируются шумом прямо в шейдерах, готовых картинок не используется.
Интерфейс (`assets/ui/`, задача #33): текстуры пергамента и дерева сгенерированы кодом (`tools/gen_ui_textures.py`),
иконки нарисованы в SVG генератором `tools/gen_ui_icons.py` (агент-художник).
Звуки в `assets/audio/` синтезированы для проекта кодом (агент-звукорежиссёр), кроме живых записей из таблицы ниже: генераторы — `tools/audio/` (`gen_nature.py` — природа, `gen_settlement.py` — поселения, `gen_ui.py` — интерфейс, `gen_events.py` — наборы звуков-событий, `gen_spatial.py` — моно-источники для 3D; проверка — `check_audio.py` и `mix_check.py`). Синтезированные звуки — лицензия как у проекта; живые записи — ниже (#231).

Проба 3D (`probe3d/`, задача #184): рельеф, вода, деревья, постройки, трава и все материалы сделаны процедурно кодом и шейдерами (агент-художник), готовых моделей и текстур нет; шрифт подписи — Lora Italic (копия, см. ниже).

## Внешние ассеты
| Файл | Что | Автор | Лицензия |
|---|---|---|---|
| `assets/ui/fonts/Lora-Variable.ttf`, `Lora-Italic-Variable.ttf` | шрифт Lora 3.008 (кириллица, переменная насыщенность 400–700) | The Lora Project Authors (Cyreal), https://github.com/cyrealtype/Lora-Cyrillic | SIL Open Font License 1.1, текст — `assets/ui/fonts/OFL.txt` (копия для пробы 3D — `probe3d/fonts/`) |
| `assets/ui/fonts/CormorantGaramond-Variable.ttf` | шрифт Cormorant Garamond (кириллица, насыщенность 300–700) — название игры в меню (#225) | Christian Thalmann, The Cormorant Project Authors, https://github.com/CatharsisFonts/Cormorant | SIL Open Font License 1.1, `assets/ui/fonts/OFL-CormorantGaramond.txt` |
| `assets/ui/fonts/EBGaramond-Variable.ttf`, `EBGaramond-Italic-Variable.ttf` | шрифт EB Garamond (кириллица, насыщенность 400–800) — пункты меню и текст (#225) | Georg Duffner, Octavio Pardo, https://github.com/octaviopardo/EBGaramond12 | SIL Open Font License 1.1, `assets/ui/fonts/OFL-EBGaramond.txt` |
| `assets/ui/fonts/AlegreyaSC-Regular.ttf` | шрифт Alegreya SC (капитель, кириллица) — подписи и заголовки разделов (#225) | Juan Pablo del Peral, Huerta Tipográfica, https://github.com/huertatipografica/Alegreya | SIL Open Font License 1.1, `assets/ui/fonts/OFL-AlegreyaSC.txt` |

Фоны меню `assets/ui/textures/menu_bg_*.jpg` (#225) — кадры нашей пробы 3D (`probe3d/`, `--menu-flight`), лицензия — как у проекта; фотоматериалы в них — CC0 Poly Haven (см. `probe3d/assets/CREDITS.md`).

## Живые записи звуков (#231)
Часть звуков (звери, птицы, скот, костёр, рубка, лай, голоса, прибой, река, дождь, сильный ветер) — записи с
[freesound.org](https://freesound.org) с лицензией **CC0 1.0** (общественное достояние, указание автора не обязательно,
но мы благодарим авторов). Записи обрезаны, очищены от фона, сведены в циклы и наборы вариантов скриптом
`tools/audio/gen_live.py`; лицензия каждой записи проверена по её странице (`tools/audio/freesound.py`).
Где звучат в игре — пути внутри `assets/audio/`; прежняя синтетика этих звуков — в `assets/audio/synth/`.

| Запись freesound | Автор | Где в игре | Лицензия |
|---|---|---|---|
| [Ambience-summer rain 07-090718.wav](https://freesound.org/people/ra_gun/sounds/79272/) (#79272) | ra_gun | `nature/rain` | CC0 1.0 |
| [Cows moo at 10m in an estancia of Tierra del fuego (Argentina).](https://freesound.org/people/felix.blume/sounds/117795/) (#117795) | felix.blume | `events/herd`, `settlements/livestock` | CC0 1.0 |
| [Dogs_Barking.aif](https://freesound.org/people/ikbenraar/sounds/160366/) (#160366) | ikbenraar | `settlements/dogs` | CC0 1.0 |
| [Felix Blume - Cows Mooing 1 min](https://freesound.org/people/qubodup/sounds/181955/) (#181955) | qubodup | `events/herd`, `settlements/livestock` | CC0 1.0 |
| [Gulls on The isles of Scilly](https://freesound.org/people/plantmonkey/sounds/377107/) (#377107) | plantmonkey | `events/gull` | CC0 1.0 |
| [Sheep bleating](https://freesound.org/people/zachrau/sounds/383144/) (#383144) | zachrau | `events/herd`, `settlements/livestock` | CC0 1.0 |
| [Yellow-rumped Cacique Birds in the Amazonian Rainforest](https://freesound.org/people/felix.blume/sounds/408651/) (#408651) | felix.blume | `events/bird_tropic` | CC0 1.0 |
| [Macaws at Dawn, Fazenda in Goiás, Brazil](https://freesound.org/people/marc.om/sounds/426274/) (#426274) | marc.om | `events/bird_tropic` | CC0 1.0 |
| [wind strong winter through big maple trees with no leaves in suburbs BIG Montreal, Canada.flac](https://freesound.org/people/kyles/sounds/454373/) (#454373) | kyles | `nature/wind_strong` | CC0 1.0 |
| [Raven Squawks](https://freesound.org/people/mycompasstv/sounds/476693/) (#476693) | mycompasstv | `events/raven` | CC0 1.0 |
| [Cooper Creek 20160313_014852 solitary wolf howl very clear.wav](https://freesound.org/people/betchkal/sounds/500646/) (#500646) | betchkal | `events/wolf` | CC0 1.0 |
| [Seagulls in Kiel.wav](https://freesound.org/people/svenne2000/sounds/507380/) (#507380) | svenne2000 | `events/gull` | CC0 1.0 |
| [Seagulls_short.wav](https://freesound.org/people/Lydmakeren/sounds/510917/) (#510917) | Lydmakeren | `events/gull` | CC0 1.0 |
| [Common Raven - Yellowstone National Park](https://freesound.org/people/Nivatius/sounds/519591/) (#519591) | Nivatius | `events/raven` | CC0 1.0 |
| [Campfire Close Crackling Sticks.mp3](https://freesound.org/people/FunWithSound/sounds/588401/) (#588401) | FunWithSound | `events/fire_pop` | CC0 1.0 |
| [Ocean Waves on Beach](https://freesound.org/people/goochiano/sounds/623052/) (#623052) | goochiano | `nature/coast` | CC0 1.0 |
| [Goat farm in Barlovento, La Palma, Canary Islands](https://freesound.org/people/nomadas/sounds/623795/) (#623795) | nomadas | `events/herd`, `settlements/livestock` | CC0 1.0 |
| [geroezemoes.wav](https://freesound.org/people/gecop/sounds/640254/) (#640254) | gecop | `settlements/voices_crowd` | CC0 1.0 |
| [Wolfes howl howling Wolf Pack heulen](https://freesound.org/people/Borgory/sounds/651193/) (#651193) | Borgory | `events/wolf` | CC0 1.0 |
| [Peruvian Amazon birds](https://freesound.org/people/nonamethefish/sounds/653741/) (#653741) | nonamethefish | `events/bird_tropic` | CC0 1.0 |
| [chopping wood with axe.wav](https://freesound.org/people/21100495/sounds/655325/) (#655325) | 21100495 | `events/axe`, `settlements/chopping` | CC0 1.0 |
| [Dogs Barking in the Distance](https://freesound.org/people/FiretailHorizons/sounds/662879/) (#662879) | FiretailHorizons | `settlements/dogs` | CC0 1.0 |
| [Village indigenous ouskirts with bird, children playing football far away, cricket, waterfall hum, insect sometimes recorded in Playa Blanca in Amazon rainforest](https://freesound.org/people/felix.blume/sounds/674658/) (#674658) | felix.blume | `settlements/children` | CC0 1.0 |
| [Chopping a tree trunk with an Axe. OWI.wav](https://freesound.org/people/JesterWhoo/sounds/706978/) (#706978) | JesterWhoo | `events/axe`, `settlements/chopping` | CC0 1.0 |
| [dog barks in the distance 2](https://freesound.org/people/rozhkovkirill/sounds/724918/) (#724918) | rozhkovkirill | `settlements/dogs` | CC0 1.0 |
| [Campfire 01](https://freesound.org/people/HECKFRICKER/sounds/729395/) (#729395) | HECKFRICKER | `events/fire_pop`, `settlements/fire`, `spatial/fire` | CC0 1.0 |
| [Amazon Jungle in the Morning at Rainforest Tambopata National Reserve](https://freesound.org/people/alberto_cendra_woodman/sounds/737513/) (#737513) | alberto_cendra_woodman | `events/bird_tropic` | CC0 1.0 |
| [Axe chopping wood](https://freesound.org/people/xkeril/sounds/753925/) (#753925) | xkeril | `events/axe`, `settlements/chopping` | CC0 1.0 |
| [Redwood Ravens in Canyon with Echos, Wing Flaps, and Rushing water](https://freesound.org/people/CVLTIV8R/sounds/835857/) (#835857) | CVLTIV8R | `events/raven` | CC0 1.0 |
| [WATRFlow_Cannock Chase, Staffordshire, Morning_JW Audio](https://freesound.org/people/JW_Audio/sounds/840470/) (#840470) | JW_Audio | `nature/river`, `spatial/river` | CC0 1.0 |
| [Raven on roof of Office Supply Centre](https://freesound.org/people/SoundsLikeYukon/sounds/864903/) (#864903) | SoundsLikeYukon | `events/raven` | CC0 1.0 |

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
| `textures/sparse_grass_*` | трава вблизи (поселение вблизи, #219), дёрн землянки (#230) | https://polyhaven.com/a/sparse_grass |
| `textures/brown_mud_02_*` | утоптанная земля, тропы (поселение вблизи, #219; постройки, #230) | https://polyhaven.com/a/brown_mud_02 |
| `textures/farm_soil_*` | пашня, делянки (поселение вблизи) | https://polyhaven.com/a/farm_soil |
| `textures/thatch_roof_angled_*` | солома крыш (постройки, #230) | https://polyhaven.com/a/thatch_roof_angled |
| `textures/clay_plaster_*` | глиняные стены мазанок (#230) | https://polyhaven.com/a/clay_plaster |
| `textures/wooden_rough_planks_*` | бревна сруба (#230) | https://polyhaven.com/a/wooden_rough_planks |
| `textures/wood_planks_grey_*` | доски: двери, фронтоны (#230) | https://polyhaven.com/a/wood_planks_grey |
| `textures/rock_face_*` | камень построек (#230) | https://polyhaven.com/a/rock_face |
| `textures/castle_wall_slates_*` | сухая кладка из сланца: горные дома (модульные постройки, #246) | https://polyhaven.com/a/castle_wall_slates |
| `textures/clay_block_wall_*` | саман — сырцовый кирпич: дома пустыни (#246) | https://polyhaven.com/a/clay_block_wall |
| `textures/hessian_230_*` | грубая ткань, войлок юрт (#246) | https://polyhaven.com/a/hessian_230 |
| `textures/brown_leather_*` | кожа: шатры, шкуры, мехи кузнеца (#246) | https://polyhaven.com/a/brown_leather |
| `foliage/broadleaf_card.png` | листва (из атласа `tree_small_02`) | https://polyhaven.com/a/tree_small_02 |
| `foliage/fir_card.png` | хвоя (из атласа `fir_tree_01`) | https://polyhaven.com/a/fir_tree_01 |
| `hdri/kloofendal_48d_partly_cloudy_puresky_1k.hdr` | небо и свет | https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky |
| `hdri/qwantani_sunset_puresky_1k.hdr` | небо утром и вечером (#230) | https://polyhaven.com/a/qwantani_sunset_puresky |

Шейдеры `assets/shaders/world3d/` — из пробы 3D (написаны для проекта), бумажная карта и озёра — переделаны под весь мир.

## Музыка (#234)
Вся музыка — с лицензией **CC0 1.0** (общественное достояние): фон эпох — пьесы с [opengameart.org](https://opengameart.org),
акценты событий собраны из записей инструментов с [freesound.org](https://freesound.org). Указание авторов не обязательно,
но мы благодарим их (Alex McCulloch — автор «Tribal Hangout» — просил упомянуть его имя). Обработка (выравнивание громкости,
плавные края, сборка акцентов) — `tools/audio/gen_music.py`; лицензия каждой работы проверена по её странице
(`tools/audio/oga.py`, `tools/audio/freesound.py`).

| Музыка | Работа | Автор | Лицензия |
|---|---|---|---|
| `music/primitive/tribal` | [Tribal](https://opengameart.org/content/tribal) | Of Far Different Nature | CC0 1.0 (opengameart.org) |
| `music/primitive/tribal_hangout` | [Tribal Hangout](https://opengameart.org/content/tribal-hangout) | Pro Sensory | CC0 1.0 (opengameart.org) |
| `music/primitive/camp_ditty` | [Viking Tales](https://opengameart.org/content/viking-tales) | Eldritch Grim | CC0 1.0 (opengameart.org) |
| `music/farmers/meadow_harp` | [Meadow Thoughts](https://opengameart.org/content/meadow-thoughts) | Écrivain | CC0 1.0 (opengameart.org) |
| `music/farmers/flora` | [Yellow Flowers and Tall Mossy Trees](https://opengameart.org/content/yellow-flowers-and-tall-mossy-trees) | Écrivain | CC0 1.0 (opengameart.org) |
| `music/farmers/temple` | [Egyptian meditation music](https://opengameart.org/content/egyptian-meditation-music) | HaelDB | CC0 1.0 (opengameart.org) |

| Инструмент акцентов | Запись freesound | Автор | Лицензия |
|---|---|---|---|
| war_drums (war, disaster) | [war_drums.mp3](https://freesound.org/people/nicovize/sounds/632099/) (#632099) | nicovize | CC0 1.0 |
| horn_call (war, state_founded, ruler_death) | [Distant War Horn.wav](https://freesound.org/people/DeVern/sounds/512490/) (#512490) | DeVern | CC0 1.0 |
| horn_answer (state_founded, disaster) | [Distant War Horn.wav](https://freesound.org/people/DeVern/sounds/512490/) (#512490) | DeVern | CC0 1.0 |
| tom (state_founded, ruler_death) | [JH Big Tom 1 (C 2 sec).wav](https://freesound.org/people/Johnnie_Holiday/sounds/687925/) (#687925) | Johnnie_Holiday | CC0 1.0 |
| timpani (disaster) | [Massive Timpani 5.wav](https://freesound.org/people/Sorinious_Genious/sounds/573255/) (#573255) | Sorinious_Genious | CC0 1.0 |
| gong (state_founded, era_change) | [Temple Gong 2](https://freesound.org/people/kerozenne/sounds/803159/) (#803159) | kerozenne | CC0 1.0 |
| bowl (ruler_death, era_change) | [Singing Bowl - Soft Stick Meditative Hit](https://freesound.org/people/Rimych/sounds/616335/) (#616335) | Rimych | CC0 1.0 |
