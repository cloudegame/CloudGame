# Thousand Ages — правила проекта для Claude Code

Игра называется **Thousand Ages** (до 25.12.2026 — Observer Game; репозиторий пока прежний).

## Об игре
Симуляция живого мира, где игрок — наблюдатель. Государства, экономика и поселения развиваются сами, без участия игрока.
Игрок может вселиться в любого персонажа, но только пока тот спит. Подробности — в `docs/design.md`.

Сейчас в репозитории **прототип** (одна деревня, рынок, сон, вселение), а в работе — **версия 0.1 «скелет игры»**: генерация мира с континентами, живая природа, животные, поселения и мирные государства. План по этапам — `docs/roadmap.md`. Вселение отложено до конца первой большой стадии игры.

## Владелец проекта
- Общаемся по-русски.
- Владелец давно не программировал: объясняй коротко и простыми словами, без лишнего жаргона.
- Перед крупными решениями по геймдизайну (новая механика, изменение правил вселения, смена архитектуры) — спроси. Мелкие технические решения принимай сам.
- Ты отвечаешь за код, тесты, сборки, а также за простой визуал и звук, которые можно сделать кодом.

## Технологии
- Godot **4.4.1**, GDScript, рендерер **Forward+** (Vulkan; #216, версия 0.2 в 3D). Если видеокарта не тянет Vulkan, Godot сам переходит на OpenGL (`rendering/rendering_device/fallback_to_opengl3`). Качество графики (тени, дальность, сглаживание) — в настройках игрока: `scripts/view/settings.gd`, `QUALITY`; 3D-камера берёт множитель дальности из `view_distance()`. Лаунчер (`launcher/`) остаётся на Compatibility. Версия Godot в CI (`.github/workflows/build.yml`) должна совпадать с локальной. Если локально стоит другая версия, обнови `GODOT_VERSION` и образ `barichello/godot-ci:<версия>` в workflow и `config/features` в `project.godot`.
- Сборка: GitHub Actions → `.exe` для Windows.

## Структура
```
scripts/sim/    ядро симуляции (мир, часы, рынок, жители); без узлов Godot, только RefCounted
scripts/view/   отрисовка и ввод
scenes/         сцены
tests/          тесты (headless)
docs/           дизайн-документ
.claude/agents/ субагенты по направлениям
```

## Правила кода
1. **Симуляция отдельно от отображения.** `scripts/sim` не трогает узлы, сцены, ввод и отрисовку. Отображение только читает мир и вызывает его публичные методы (`tick`, `possess`, `release`, `player_action`). Так ядро тестируется без окна и проще переносится на другой движок.
2. **Детерминированность.** Вся случайность в симуляции идёт через `world.rng`. Никаких `randf()` и `randi()` без rng и никакого времени системы внутри `scripts/sim`.
3. Ссылки между скриптами через `preload` (как сейчас), а не через `class_name`: так тесты работают без кэша редактора.
4. Новые механики симуляции покрываются тестами в `tests/run_tests.gd` (или в новых файлах тестов, подключённых туда же). Каждый тест в конце (и перед ранним `return`) вызывает `_done()`: тест, который до него не дошёл (ошибка выполнения), считается проваленным. Сборка «Build» также падает, если в выводе тестов есть `SCRIPT ERROR`.
5. Комментарии в коде по-русски, имена переменных и функций по-английски.
6. Числа баланса держи константами вверху файла, а не магическими числами в коде.
7. **Сохранения (#188).** Мир сохраняется целиком сам: `scripts/sim/save_codec.gd` обходит все переменные объектов мира. Поэтому у классов симуляции `_init` должен работать без аргументов (все аргументы — со значением по умолчанию, пустой объект ничего не считает); Callable в переменных мира не храни (подписки планировщика — в `GameWorld.rewire()`, лишнее — в константу класса `SAVE_SKIP`). Если старые сохранения после изменения уже не подходят, увеличь `FORMAT_VERSION` в `save_codec.gd`. Тест `test_save` сверяет мир после загрузки с миром без сохранения.

## Команды
```
godot --headless --import                      # один раз после клонирования / новых ресурсов
godot --headless -s res://tests/run_tests.gd   # тесты, код выхода 0 = всё ок
godot --headless -s res://tests/name_samples.gd   # примеры названий по языковым семьям (-- --count=10 --seed=1)
godot --headless -s res://tests/animal_balance.gd # численность животных по годам (-- --years=100 --seeds=1,2,3)
godot --headless -s res://tests/history_run.gd   # ночной прогон истории: 5 миров × 200 лет, отчёт и тревоги (-- --years=20 --out=/tmp/h)
godot --headless -s res://tests/long_run_probe.gd # долгий замер скорости и памяти: шаги по десятилетиям, «рывки» по системам (-- --seed=4 --years=200)
godot --headless -s res://tests/export_region_3d.gd # кусок мира для пробы 3D (#181): окно клеток у поселения → probe3d/data (-- --seed=5 --days=72000)
godot --path .                                 # запустить игру
godot --headless --path launcher -s res://tests/run_tests.gd   # тесты лаунчера (#194; перед первым — godot --headless --path launcher --import)
godot --path launcher -- --screenshot=/abs/launcher.png [--channel=test | --offline]  # кадр лаунчера без сети
```
Лаунчер — отдельный проект `launcher/` (`ThousandAgesLauncher.exe`; игра — `ThousandAges.exe`, старые релизы — `ObserverGame.exe`, лаунчер понимает оба имени): скачивает и обновляет игру из GitHub Releases (каналы «Стабильная» — `v*`, «Тестовая» — `nightly`). Меняешь лаунчер — увеличь `LAUNCHER_VERSION` в `launcher/scripts/release_logic.gd`: старые лаунчеры покажут «Есть новый лаунчер».

## Скорость и память (бенчмарк)
`tests/benchmark.gd` меряет генерацию мира 512×256, средний шаг дня / первого дня месяца / первого дня года через планировщик (seed 1–3, по 3 года) и память (один мир, пик процесса):
```
godot --headless -s res://tests/benchmark.gd -- --out=/tmp/bench.json            # замер (3 повтора, медиана)
godot --headless -s res://tests/benchmark.gd -- --compare --base=/tmp/main.json --head=/tmp/bench.json   # сравнение
```
Workflow «Bench» на каждый PR меряет main и ветку PR на одной машине (по очереди 3 раза, медиана) и красный, если что-то медленнее больше чем на 20% (и больше шума замера). Таблица «было → стало» — в Summary запуска; цифры — в ветке `screenshots`: `pr-<номер>/bench.md`, `pr-<номер>/bench.json` (`main/…` для main):
```
git fetch --depth 1 origin screenshots && git show FETCH_HEAD:pr-6/bench.md
```
Пороги, шум и список замеров — константы `MEASURES` вверху `tests/benchmark.gd`. Новая система мира (животные, люди) добавляется строкой в `SYSTEMS` — получит свой замер. Если PR добавляет систему в планировщик, шаги дня/месяца/года с main не сравниваются (другой состав систем) — смотри замер самой системы.

## Стиль кода
Код GDScript проверяют линтер `gdlint` и форматировщик `gdformat` (пакет `gdtoolkit` 4.x). В CI это workflow «Lint» на каждый push в `main` и pull request: если он красный, код не прошёл проверку стиля.
```
pip install "gdtoolkit==4.*"                    # один раз
gdformat --line-length=120 scripts tests        # отформатировать код
gdformat --check --line-length=120 scripts tests  # только проверить (как в CI)
gdlint scripts tests                            # линтер, правила в gdlintrc
```
Перед коммитом выполни `gdformat` и `gdlint`. Правило, которое мешает, ослабляй в `gdlintrc` с комментарием, почему.

## Режим скриншотов
Игра умеет сама прокрутить мир, сохранить кадр и закрыться:
```
godot --path . -- --screenshot=res://shots/world.png --seed=1 --days=40                    # карта мира целиком
godot --path . -- --screenshot=res://shots/world4.png --seed=3 --continents=4              # мир с четырьмя континентами
godot --path . -- --screenshot=res://shots/world_close.png --seed=1 --zoom=2 [--center=X,Y] # приближение
godot --path . -- --screenshot=res://shots/river.png --seed=1 --zoom=8 --focus=river [--measure]   # местность у реки (mountain — у гор); --measure — замер кадров и памяти в лог
godot --path . -- --screenshot=res://shots/animals.png --seed=1 --days=150 --zoom=3 --focus=animals  # звери вблизи (стая волков там, где больше всего хищников)
godot --path . -- --screenshot=res://shots/people.png --seed=1 --days=3600 --zoom=1.2 --focus=people  # родовые общины, карточка самой большой
godot --path . -- --screenshot=res://shots/jungle.png --seed=1 --zoom=4 --focus=jungle   # тропики вблизи (savanna, hot_desert — саванна, жаркая пустыня)
godot --path . -- --screenshot=res://shots/salt.png --seed=2 --zoom=1.5 --focus=salt_lake  # самое большое солёное озеро и солончак
godot --path . -- --screenshot=res://shots/settlement.png --seed=1 --days=72000 --zoom=1.5 --focus=settlement  # самое большое поселение земледельцев и карточка общины (занятия, культура, вера, обмен, летопись)
godot --path . -- --screenshot=res://shots/nomads.png --seed=1 --days=3960 --zoom=2 --focus=nomads  # последнее кочевье: пунктир от старой стоянки
godot --path . -- --screenshot=res://shots/disaster.png --seed=1 --days=3600 --zoom=0.9 --focus=disaster  # засуха / холодная зима этого года
godot --path . -- --screenshot=res://shots/camp.png --seed=1 --days=3600 --zoom=8 --focus=people [--night | --hour=20.5]  # стоянка вблизи; день и ночь сменяются сами (~10 мин), --night / --hour=Ч — час для кадра, клавиша N — к ночи/ко дню
godot --path . -- --screenshot=res://shots/settlement_close.png --seed=1 --days=72000 --zoom=8 --focus=settlement [--night]  # поселение вблизи: мазанки, делянки, плетень
godot --path . -- --screenshot=res://shots/political.png --seed=4 --days=72000 --political [--zoom=1.5 --focus=state]  # политическая карта: государства, границы, столицы (клавиша M — природа/политика)
godot --path . -- --screenshot=res://shots/state_card.png --seed=4 --days=72000 --zoom=1.5 --focus=state --political --card=state  # карточка самого населённого государства (клик по его землям)
godot --path . -- --screenshot=res://shots/legend.png --seed=1 --days=72000 --political --legend  # легенда карты (клавиша L; без --political — природная)
godot --path . -- --screenshot=res://shots/capital.png --seed=4 --days=72000 --zoom=8 --focus=capital [--night]  # столица вблизи (--focus=chiefdom — ставка вождя союза племён)
godot --path . -- --menu --screenshot=res://shots/menu.png [--view=new|load]               # главное меню (--view=new — «Новый мир», load — список сохранений)
godot --path . -- --screenshot=res://shots/saves.png --seed=1 --days=3600 --saves              # сохранения в игре: быстрое и новое, список поверх карты
godot --path . -- --screenshot=res://shots/charts.png --seed=4 --days=72000 --overlay=charts  # графики истории (клавиша G; --overlay=charts_states|charts_famine|charts_eras — другие вкладки)
godot --path . -- --prototype --screenshot=res://shots/day.png --ticks=60 --seed=1         # прототип деревни, день
godot --path . -- --prototype --screenshot=res://shots/night.png --ticks=120 --seed=1      # прототип, ночь
godot --path . -- --prototype --screenshot=res://shots/possess.png --ticks=120 --seed=1 --possess
godot --path . -- --prototype --screenshot=res://shots/village.png --ticks=60 --seed=1 --biome=steppe [--water] [--zoom=2.5 --center=640,380]  # планировка деревни (#13): биом meadow|forest|taiga|steppe, река у южного края, приближение
godot --path . -- --state-showcase --screenshot=res://shots/state.png [--view=capital|chiefdom|close|shrine|catalog] [--night]  # государство вблизи: частокол, дом правителя, капище, знамя
godot --path . -- --art-lab --screenshot=res://shots/art_lab.png [--view=water]            # лаборатория природы художника
godot --path . -- --ui-lab --screenshot=res://shots/ui_overview.png [--view=state]          # лаборатория интерфейса
godot --path . -- --screenshot=res://shots/settings.png --seed=1 --overlay=settings|keys      # настройки / окно клавиш поверх карты (в меню: --menu --view=settings|keys)
godot --path . -- --screenshot=res://shots/lists.png --seed=4 --days=72000 --overlay=lists [--lists=states|settlements|peoples]  # окно «Списки» (#190; клавиша O); лента событий справа — на всех кадрах карты (E — свернуть)
godot --path . -- --screenshot=res://shots/ff.png --seed=1 --fast-forward=state [--tab=states|peoples|faiths|techs|economy|nature|population]  # перемотка до цели (tribe, farmers, copper, state, early_state) и сводка; --overlay=fast_forward — выбор цели
godot --path . -- --screenshot=res://shots/w3d.png --seed=1 --view3d --scale=map|far|region [--focus=river] [--measure] [--width=256 --height=128]  # 3D-карта мира (#217): бумажная карта целиком, рельеф издалека, регион под углом; --measure — кадр, треугольники, вызовы отрисовки, видеопамять, постройка кусков
godot --path . -- --screenshot=res://shots/w3d_night.png --seed=1 --view3d --scale=region --focus=mountain|river [--hour=6 | --night] [--pitch=6 --yaw=22]  # 3D: горы с эрозией, утро (туман в низинах), ночь (луна, звёзды); --pitch/--yaw — наклон и поворот камеры кадра (#230)
godot --path . -- --screenshot=res://shots/w3d_set.png --seed=1 --days=72000 --view3d --scale=region|close --focus=settlement [--measure]  # 3D: поселение — домики-макеты по эпохе, поля, дымки, плашка цвета государства, карточка (#218)
godot --path . -- --screenshot=res://shots/w3d_kit.png --seed=1 --days=72000 --view3d --scale=close --focus=settlement|settlement_other  # 3D: модульные дома вблизи (#246) — по природе, культуре, занятиям, вере, богатству и возрасту; settlement_other — поселение другой природы/культуры
godot --path . -- --screenshot=res://shots/w3d_dist.png --seed=1 --days=72000 --view3d --scale=close --focus=settlement|settlement_oldest --distance=34 --pitch=55  # 3D: районы поселения сверху (#237, `district_plan.gd`): центр, роды, ремёсла по ветру, амбар, загон, кладбище, причал, дороги; --distance= — расстояние камеры кадра
godot --path . -- --screenshot=res://shots/w3d_pol.png --seed=1 --days=72000 --view3d --scale=far --political --focus=border  # 3D, политический режим: заливка государств, светящиеся границы, значки столиц (--focus=border — граница двух самых населённых соседей)
godot --path . -- --screenshot=res://shots/w3d_in.png --seed=1 --days=72000 --view3d --scale=inside --focus=settlement [--night] [--measure]  # 3D: поселение вблизи (#219) — сцена из данных общины, люди и звери-заглушки, звук в пространстве (--focus=people — стоянка)
godot --path . -- --screenshot=res://shots/perf.png --seed=1 --days=72000 --perf-test[=кадров] [--quality=low|medium|high]  # проверка производительности (#233): пролёт по 3D и окно итога; без --screenshot — настоящий 60-секундный пролёт в окне; --quality= — качество для этого запуска (и для любого кадра)
```
Проверка производительности (#233) — кнопка «Проверить производительность» в настройках (в меню — на мире seed 1 после 200 лет истории): 60 с пролёта по 3D (дальний, средний, ближний масштаб, поселение), отчёт — `user://perf/perf_<дата>.txt` и окно итога (`scripts/view/perf_test.gd`). Минимальная цель — Intel Iris Xe, 30+ к/с в 1080p на «Низком»; при первом запуске качество выбирается по видеокарте (`Settings.auto_quality`: встроенная — «Низкое»).
Настройки игрока — `user://settings.cfg`, отчёты об ошибке — `user://reports` (#189); `user://` игры на Windows — `%APPDATA%\ThousandAges` (до #232 — `ObserverGame`: при первом запуске сохранения и настройки копируются оттуда, `scripts/view/user_dir_migration.gd`).
3D-карта мира (#217, `scripts/view/world3d/`): клавиша V или «3D-карта» в настройках (по умолчанию 2D); Q/R и средняя кнопка мыши — поворот; клик левой кнопкой по поселению (или по государству в политическом режиме, M) — та же карточка, что в 2D (#218). Колесо к себе на самом крупном масштабе над поселением — через облака к поселению вблизи (#219, `scripts/view/world3d/settlement_close.gd`); колесо от себя на дальнем виде или Esc — обратно к карте. Время, панели, лента событий и сохранения — те же, что у 2D-карты.
Игра без аргументов открывается главным меню («Новый мир» → карта мира); с любыми аргументами мира (`--seed`, `--screenshot`, …) — сразу на карте мира, как раньше. Прототип деревни (вселение) запускается только с `--prototype`.
Локально нужно окно (видеокарта). Без видеокарты — программный Vulkan Mesa: `VK_ICD_FILENAMES=<путь к lvp_icd*.json> xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --resolution 1280x720 -- --screenshot=…` (пакет `mesa-vulkan-drivers`). **В облаке скриншоты снимает GitHub**: workflow «Screenshots» (`.github/workflows/screenshots.yml`) на каждый pull request и push в `main` запускает игру с программной отрисовкой (Vulkan lavapipe; кадр, снятый не на Forward+, считается не снятым) и кладёт PNG в ветку `screenshots`: папка `pr-<номер PR>/` или `main/`. Посмотреть (картинку можно открыть инструментом чтения файлов):
```
git fetch --depth 1 origin screenshots
git show FETCH_HEAD:pr-6/day.png > /tmp/day.png       # подставь номер своего PR
git show FETCH_HEAD:pr-6/commit.txt                     # для какого коммита сняты кадры (1-я строка — коммит ветки PR)
```
Для PR кадры сравниваются с `main/` (`.github/scripts/screenshot_diff.py`, пороги шума — константы в нём): сводка `pr-<номер>/diff.md` (изменившиеся кадры и процент площади, новые и пропавшие кадры) и картинки-разницы `diff_<кадр>.png` (пурпурный — заметные изменения, жёлтый — мелкие отличия, часто анимация воды и ветра). Сравнение только для сведения и сборку не валит; та же сводка — на странице запуска (Summary).
```
git show FETCH_HEAD:pr-6/diff.md                        # что изменилось на кадрах относительно main
```
Workflow «Screenshots» красный, если хоть один кадр не снят: игра упала или зависла, PNG нет или в логе есть `SCRIPT ERROR` / `Parse Error`. Логи игры по каждому кадру — артефакт `screenshot-logs` запуска.
Новые кадры (другие масштабы, ракурсы, режимы) добавляются строками `shoot ...` в workflow и аргументами в `scripts/view/world_view.gd` (карта мира) или `scripts/view/prototype_view.gd` (прототип).

## Агенты
В `.claude/agents/` четыре постоянных субагента. Поручай им задачи по их направлению, а сам координируй работу и общайся с владельцем:
- `programmer` — весь код: симуляция, механики, интерфейс, подключение ассетов;
- `tester` — автотесты, баланс на долгих прогонах, плейтест по скриншотам, производительность;
- `artist` — арт-стиль (`docs/art-style.md`), спрайты в SVG, шейдеры, проверка картинки скриншотами;
- `sound` — звук: фоновые звуки, звуки поселений и интерфейса, сведение (`.claude/agents/sound.md`).

Типичный цикл: `programmer` делает механику → `tester` проверяет и сообщает о багах → `artist` делает графику → `programmer` подключает → скриншоты → коммит.

## Работа по задачам в облаке
Задачи на GitHub выполняют четыре облачных агента — программист, художник, тестировщик, звукорежиссёр (`docs/executor.md`), проверяет и принимает — облачный директор (`docs/director.md`).
Если тебя запустили из задачи на GitHub (исполнителем или комментарием `@claude`):
1. Прочитай описание задачи и файл своей роли в `.claude/agents/`. Делай только то, что в задаче.
2. Работай в отдельной ветке `agent/<номер задачи>-<коротко>`; в `main` напрямую не коммить.
3. Перед завершением: `godot --headless --import`, затем `godot --headless -s res://tests/run_tests.gd`. Тесты должны пройти.
4. Открой pull request с `Closes #<номер>` и отчётом: что сделано, какие файлы изменены, как проверено, что не получилось.
5. Визуальную работу проверяй по скриншотам из ветки `screenshots` (см. «Режим скриншотов»): дождись workflow «Screenshots» для своего PR, посмотри кадры, исправь, если плохо. В отчёте укажи, какие кадры смотрел.
6. Если задача непонятна или требует решения по геймдизайну — не угадывай: задай вопрос комментарием в задаче и остановись.
Работу проверяет облачный директор (`docs/director.md`).

## Работа с git и релизами
- Перед каждым коммитом прогоняй тесты. Не коммить с упавшими тестами.
- Коммиты небольшие, сообщения по-русски: что и зачем.
- Каждый push в `main` собирает `.exe` (вкладка Actions → артефакт, хранится 7 дней). В pull request'ах `.exe` только собирается для проверки и не выкладывается. Если выгрузка артефакта не удалась (кончилась квота), «Build» остаётся зелёным с предупреждением на странице запуска.
- Релиз: владелец создаёт релиз с тегом `v0.X` на GitHub, через несколько минут `.exe` появляется во вкладке Releases.
- После push проверь, что сборка в Actions прошла (`gh run list`, `gh run view`). Если упала — почини.

## Версии
- `0.1` — первая версия «скелет игры» (этапы в `docs/roadmap.md`). Улучшения и исправления после неё — `0.1.1`, `0.1.2` и т.д.
- Теги и релизы выпускает только владелец. Агенты и директор теги не создают. Исключение — автоматический предрелиз `nightly` из workflow «Build».
