# HANDOFF: FDS E (fds5ng) — Инструкция для следующей сессии

**Дата актуализации:** 2026-12-14
**Ответственный:** AI Agent (Hermes)
**Статус:** Активен

---

## 1. АБСОЛЮТНЫЕ ПУТИ (НЕ МЕНЯТЬ)

| Назначение | Путь |
|---|---|
| **Исходники FDS E (fds5ng)** | `E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\fds5ng\` |
| **Бинарник FDS E (актуальный)** | `E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\fdse.exe` |
| **Сборка Release (БЕЗ /Qipo)** | `E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng\LINK_MONOLITHIC_NO_IPO.bat` |
| **Сборка Debug** | `E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng\BUILD_DEBUG_FULL.bat` |
| **Сборочная папка** | `E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng\` |
| **Тестовая директория R29** | `E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\` |
| **Оригинальный FDS 6.11.1** | `E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\fds6.exe` |
| **Оригинальный FDS 5.5.3** | `E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\FDS5\fds5_win_64.exe` |
| **Репо GitHub** | `https://github.com/firegoaway/fds_excessive_plus.git` |
| **Ветка** | `master` |

> ⚠️ **НИКОГДА не использовать `make_fds5.bat` для финальной сборки** — он включает `/Qipo`, который раздувает бинарник до 27 МБ и вызывает проблемы.
> ✅ **ВСЕГДА использовать `LINK_MONOLITHIC_NO_IPO.bat`** для release-сборки (только `/O2`).

> ⛠ **ПРАВИЛО АКТУАЛЬНОСТИ БИНАРНИКА (пользователь, 2026-12-12):** после ЛЮБОГО коммита,
> меняющего `Source/fds5ng/*`, в той же сессии: чистая пересборка → регрессия → замена
> `Source/test/R29/fdse.exe` → обновление md5 ниже и в Releases. Никому (в т.ч. жалобщикам)
> не выдавать сборки, чей md5 отличается от указанного здесь. Все сборки печатают один и тот же
> баннер `EXCESSIVE+ R29p`, поэтому идентификация — только по md5.
>
> | md5 `test/R29/fdse.exe` | Дата сборки | Статус |
> |---|---|---|
> | `bd0b4e449f38771447167ee1cdeb2ece` | 2026-12-15 00:50 | актуальный, R29z9b (Задание А, очередь 2): лестницы и пандусы – группы `&EVST`/`&EVRP` (минимальный ввод: XB в порядке осей x1,x2,y1,y2,z1,z2 от начала к концу, WIDTH по умолчанию 1.2 м, NEXT), вид пути по знаку перепада (вниз STAIR_DOWN/RAMP_DOWN, вверх UP), нулевой перепад и уклон пандуса круче 1:8 отвергаются диагностикой. Положение агента по высоте линейно интерполируется вдоль участка (SG_Z2) и пишется в кадры EVA5; кадр EVA5 приведён к формату читателя PRT5 SmokeView (координаты, теги, затем 4 величины аватара AVATAR_ANGLE/WIDTH/DEPTH/HEIGHT, EVAC_N_QUANTITIES=4) – SmokeView править не потребовалось. При DUMP_AUTO_GRAPH лестницы/пандусы выгружаются как `&EVST`/`&EVRP`. Размер 8 417 792 Б (+11 КБ), зависимости без изменений. Проверки: S_stair (60 чел. М0-3, лестница 3.0 м) – 53.0 с; R_ramp (60 чел. М2, пандус 0.5 м, уклон 1:8) – 141.1 с; повторы побитно; отрицательные проверки срабатывают; agB (R29z9a автограф) – 51.30 с, побитно; 18 сценариев EVAC+ mismatches 0; 54483d3d и room_fire devc/hrr/ctrl_log IDENTICAL, шаги Step/DT/T – 0 расхождений; изменились только файлы кадров EVA5 (.prt5/.smv) сеток эвакуации. НЕ проверено: многоэтажные маршруты (несколько поверхностей сетки эвакуации), автопостроение лестниц (очередь 2b), MPI. Документация `TECHNICAL_EVAC+.md` (табл. 2, 4.1, новый 4.7, новый 5.10, 5.11, 6.2, 6.4) – в этом же коммите. Тесты: `Source/test/R29/evac_stairs/`. Отчёты: `Source/memory/report_A3_stairs_ramps.md`, `reg_r29z9b_result.txt`. В Releases: тег `R29z9b-2026-12-15` |
> | `1cabc1ca8874b24b1e68d10940469b98` | 2026-12-14 21:55 | устаревшая (нет групп `&EVST`/`&EVRP`, кадры EVA5 в прежнем порядке): R29z9a (Задание А, очередь 1): встроенный построитель графа путей эвакуации `evac_pathfinder` (C++17, `Source/fds5ng/evac_pathfinder.cpp/.h`, ISO_C_BINDING, без новых DLL) – параметр `&EVPL AUTO_GRAPH=.TRUE.` строит граф по препятствиям сетки эвакуации (`&OBST`/`&HOLE`, `MIN_HEADROOM` 1.9 м): карта проходимости, медиальная ось, нарезка на участки длиной не менее 1 м с измеренной шириной, вид DOOR по сужению, ориентация участков концом к ближайшему выходу, связи `NEXT` в сторону выхода. Параметры: `AUTO_GRAPH`, `MIN_HEADROOM`, `MAX_STEP_HEIGHT` (резерв), `AUTO_GRAPH_DX`, `DUMP_AUTO_GRAPH` (выгрузка `CHID_evac_auto.fds` строками `&EVSG`/`&EVEX`). Диагностика замкнутой комнаты и недостижимого выхода с координатами. В `evac_plus.f90` исправлены: интерфейс C, потерянное `EVP_NEX`, карта по `OBSTRUCTION` (SOLID на этапе READ не размечен), проверка dup-ID только для пользовательских `&EVSG`, `OPEN(NEWUNIT=)` для выгрузки на этапе READ, формат WRITE. Размер 8 406 528 Б (+132 КБ), 32 объектных модуля (`evac_pathfinder.obj` – icx /MT), зависимости без изменений. Проверки: стенд `Source/test/evpf` a–i FAILS 0; `agB_hall` (360 чел., 6 выходов) – 22 участка шириной 2.00 м, 51.30 с против 46.30 с у ручного графа (расхождение – ориентация ручных сегментов из-за сортировки `CHECK_XB`, на согласованной половине +2–4 %), два запуска побитно; ручной B_hall и 18 сценариев EVAC+ – mismatches 0; room_fire и 54483d3d devc/hrr/ctrl_log побитно с `e0e6d0cc`. Регрессия: `_reg_r29z9a2.bat` в `evac_plus_validation` (абсолютные пути). НЕ проверено: MPI с AUTO_GRAPH, динамические OBST, лестницы/пандусы/многоэтажность (очередь 2, проект `Source/memory/report_A3_stairs_ramps.md`). `TECHNICAL_EVAC+.md` (табл. 2, 4.1, 4.5, новый 4.6, 6.2) – в этом же коммите. Тесты: `Source/test/R29/evac_auto_graph/` (agB_hall, room_isolated, ag_room_closed), стенд `Source/test/evpf/`. Отчёт: `Source/memory/report_A2_integration.md`. В Releases: тег `R29z9a-2026-12-14` |
> | `e0e6d0ccd3d8eab6d621cf427883820f` | 2026-12-14 15:15 | устаревшая (нет автопостроения графа, параметр `AUTO_GRAPH` не распознаётся): R29z9g (Задание Г): унаследованный агентный модуль FDS+Evac (`evac.f90`, 13 310 строк) полностью удалён из исходников и сборки, остаётся только EVAC+. `USE EVAC` удалён из `main.f90`, `read.f90`, `dump.f90`; `EVAC_MAIN_LOOP`, `INITIALIZE_EVAC`, `INIT_EVAC_DUMPS`, `EVAC_CSV`, `EVAC_EXCHANGE` (`main.f90`) переписаны только для EVAC+; в `evac_plus.f90` добавлена `EVAC_PLUS_READ_INIT` (вместо `READ_EVAC`: заполнение общих переменных заголовка EVA5, часы, `I_EVAC`) и сканер устаревших групп. Диагностика: группы `&EXIT &DOOR &ENTR &CORR &STRS &EVAC &EVHO &EVSS &PERS &EDEV` – остановка с сообщением о удалении модуля; `&MESH EVACUATION=.TRUE.` без `EVAC_PLUS=.TRUE.` – остановка. Маркеры дверей/выходов старого движка в `.smv` больше не пишутся (для EVAC+ они всегда были пусты). Размер 8 271 360 Б (–554 КБ), зависимости без изменений. Регрессия: room_fire и 54483d3d devc/hrr/ctrl_log побитно с `a6b6cd9b`; 18 сценариев EVAC+ mismatches 0; `.smv` и `.prt5` сценария B побитно с `d357fb67`; минимальный совместный расчёт (пожарная сетка + сетка EVAC+, `evacplus/G_min_joint_2mesh/`) на 1 и 2 процессах – результаты идентичны `d357fb67` побитно (evac/hrr/prt5/smv). НЕ проверено: многопроцессорный запуск на полном пожарном сценарии (как и раньше). `EVAC_PRESSURE_ITERATION_SCHEME` (50 итераций решателя давления на сетке эвакуации каждый шаг) оставлен без изменений для побитной преемственности – кандидат на удаление. Документация `TECHNICAL_EVAC+.md` (1.2, 5.1, табл. 12, 6.2–6.4) обновляется отдельной сессией. Отчёт: `Source/memory/report_G_legacy_evac_removal.md`. В Releases: тег `R29z9g-2026-12-14` |
> | `d357fb67035b1ada049b2b2aa3380c83` | 2026-12-14 14:26 | устаревшая (содержит унаследованный модуль FDS+Evac): R29z9v – Задание В: коэффициент адаптации a для группы М0-2 на горизонтальном пути восстановлен по таблице П2.6 Методики № 1140 – 0,508 вместо 0,308 (решение владельца от 23.09.2026 отозвано, коэффициенты таблиц П2.6 и П2.7 приняты без изменений), файл `evac_plus.f90`, процедура EVP_BUILD_CLASSES. Влияет только на расчёты с группой М0-2 при плотности выше D0 = 0,72 чел/м². Регрессия: room_fire и 54483d3d – devc/hrr/ctrl_log побитно с `a6b6cd9b`, числовые столбцы steps.csv идентичны (различаются только Wall Time и CPU Time), 18 сценариев EVAC+ mismatches 0 (группа М0-2 в них не используется). Проверка A/B (B_hall, M0-3 → M0-2): последний выход М0-2 14,90 с (`d72f9258`) → 20,90 с, общий 46,00 → 46,50 с. Зависимости без изменений (impi.dll и системные DLL). Всё остальное – как в R29z8. Документация `TECHNICAL_EVAC+.md` (таблица 1, сноска об erratum) обновляется отдельной сессией. В Releases: тег `R29z9v-2026-12-14` |
> | `d72f9258f6b16e5d66e1a59beba484ce` | 2026-12-12 21:16 | устаревшая (содержит отозванное значение a = 0,308 для М0-2 на горизонтальном пути): R29z8 – (1) при `EVAC_PLUS=.TRUE.` генератор случайных чисел не инициируется от системных часов (`evac.f90`, READ_EVAC); (2) `INITIALIZE_MESH_VARIABLES` переключает указатели на обрабатываемую сетку (`init.f90`) — до этого точная геометрия R29r для всех сеток, кроме последней на процессе, считалась по чужой сетке. Совместный расчёт (54483d3d + EVAC+, 1 процесс): пожарные devc/hrr/ctrl_log/steps побитно = чистому пожару, два прогона побитно равны, эвакуация 360/360 @46,30 с = учебной B. Регрессия без эвакуации побитно с `a6b6cd9b` (room_fire, 54483d3d), 18 сценариев EVAC+ mismatches 0. НЕ проверено: несколько пожарных сеток на одном процессе, многопроцессный совместный на пожарном сценарии. Штатный движок FDS+Evac в совместном расчёте по-прежнему невоспроизводим (унаследовано, не трогали). См. `TECHNICAL_EVAC+.md` (разд. 4.4, 5.8, 6.2) и `evac_plus_validation/` (`g_final.py`, `f_bisect*.py`, `reg_full.py`). В Releases: тег `R29z8-2026-12-12` |
> | `9581dff2fafc9dcf15f067675e948a08` | 2026-12-12 19:14 | устаревшая для совместного расчёта: R29z7 (одним процессом работает, фикс `severe (64)`), но пожарные величины совместного расчёта невоспроизводимы от прогона к прогону (до 1,5·10⁻² отн., ГСЧ от часов). Пожарные расчёты без эвакуации побитно с `a6b6cd9b`. В Releases: тег `R29z7-2026-12-12` |
> | `a6b6cd9b45c588d55cc6451027310aa5` | 2026-11-09 11:17 | устаревшая для эвакуации: пожарная сетка + сетка эвакуации — `severe (157)` на старте, любой вывод штатного FDS+Evac — `severe (64)`; допустим только `EVACUATION_DRILL` с одной сеткой. Пожарные расчёты идентичны `679677f6`; в Releases: тег `R29p-2026-11-09` |
> | `d5b05d1cedc4c3b3f0718790d5a1dd11` | 2026-11-08 21:26 | устаревшая, БЕЗ фикса — падает на удалении OBST (319783b9, 54483d3d) |
> | `85e4126845d0c8a5e40cd16c06b8a96d` | 2026-11-09 00:05 | устаревшая, БЕЗ фикса |

---

## 2. ПРОТОКОЛ ЗЕРКАЛЬНЫХ ТЕСТОВ

### 2.1. Структура папки теста
Каждый тест в `Source/test/R29/<test_name>/` должен содержать:
- `*.fds` — исходный входной файл (из Fenix+ или адаптированный)
- `run_fdse/` — прогон FDSE (копия .fds + выходные CSV/OUT)
- `run_fds6/` — прогон FDS 6.11.1 (копия .fds + выходные CSV/OUT)
- `run_fds5/` — прогон FDS 5.5.3 (адаптированная копия .fds + выходные CSV/OUT)
- `report_<test_name>.md` — итоговый отчет
- `diagnosis.md` — (опционально) диагноз при ошибке запуска

### 2.2. Запуск зеркального теста
```bash
# 1. Создать подпапки
mkdir -p run_fdse run_fds6 run_fds5

# 2. Скопировать .fds в каждую
cp <source>.fds run_fdse/
cp <source>.fds run_fds6/
cp <source>.fds run_fds5/

# 3. Запустить FDSE (актуальный бинарник)
cd run_fdse
E:/FIREGOAWAY/GitHub/FDS_source/FIREMODELS/fds/Source/test/R29/fdse.exe <file>.fds > fdse_run.log 2>&1

# 4. Запустить FDS6
cd ../run_fds6
E:/FIREGOAWAY/GitHub/FDS_source/FIREMODELS/fds/Source/test/R29/fds6.exe <file>.fds > fds6_run.log 2>&1

# 5. Запустить FDS5 (требует адаптации входа!)
cd ../run_fds5
E:/FIREGOAWAY/GitHub/FDS_source/FIREMODELS/fds/Source/test/R29/FDS5/fds5_win_64.exe <file>_fds5.fds > fds5_run.log 2>&1
```

### 2.3. Адаптация входа для FDS 5
FDS 5.5.3 НЕ поддерживает:
- `LUMPED_COMPONENT_ONLY=.True.` в `&SPEC`
- `SPEC_ID_NU()` / `NU()` массивы в `&REAC`
- `FUNCTION_TYPE='EXTERNAL'`, `'TIME_DELAY'`, `'KILL'`, `'RESTART'` в `&CTRL`
- `VISIBILITY_FACTOR`, `MAX_LEAK_PATHS`, `MINIMUM_ZONE_VOLUME`, `BNDF_DEFAULT`, `EXTERNAL_FILENAME`, `DT_EXTERNAL` в `&MISC`
- `MPI_PROCESS=` в `&MESH`
- `DT_RESTART`, `DIAGNOSTICS_INTERVAL`, `FLUSH_FILE_BUFFERS`, `STATUS_FILES`, `STATE_FILE`, `DT_DEVC`, `DT_BNDF`, `NFRAMES`, `DT_FLUSH`, `DEVC_COLUMN_LIMIT` в `&DUMP`
- `HYDROGEN CHLORIDE` как отдельный вид (без mixture fraction)

**Алгоритм адаптации:**
1. Удалить все неподдерживаемые параметры (см. выше).
2. Заменить `&REAC` с `SPEC_ID_NU` на простую реакцию: `&REAC FUEL='SPEC_1' HEAT_OF_COMBUSTION=14000 SOOT_YIELD=0.02 CO_YIELD=0.047/`
3. Удалить все `&SPEC` с `LUMPED_COMPONENT_ONLY` или `SPEC_ID()` массивами.
4. Удалить все `&CTRL` с неподдерживаемыми `FUNCTION_TYPE`.
5. Удалить `&DEVC` с `SPEC_ID='HYDROGEN CHLORIDE'`.
6. Сохранить как `<name>_fds5.fds`.

---

## 3. МЕХАНИЗМ СРАБАТЫВАНИЯ ИЗВЕЩАТЕЛЕЙ (Fenix+)

### 3.1. Как Fenix+ моделирует извещатели
Fenix+ использует **НЕ DEVC с SETPOINT**, а связку:
```
&SLCF QUANTITY='EXTINCTION COEFFICIENT' CELL_CENTERED=.True. PBZ=<height>/
&CTRL ID='CTRL_EXT' FUNCTION_TYPE='EXTERNAL'/
&CTRL ID='CTRL_DELAY' FUNCTION_TYPE='TIME_DELAY' INPUT_ID(1:1)='CTRL_EXT' DELAY=20/
&CTRL ID='DetectorsTrigger' FUNCTION_TYPE='ANY' INPUT_ID(1:1)='CTRL_DELAY'/
&CTRL ID='DetectorKill' FUNCTION_TYPE='KILL' INPUT_ID(1:1)='DetectorsTrigger'/
```

**Критерий срабатывания (Методика 1140 Приложение 11):**
- Эффективный диаметр задымленной области: `d_эфф = sqrt(4*F/pi)`
- Порог: `d_эфф >= 12.8 м` (для дымовых извещателей)
- Инерционность: `DELAY=20 с` (фиксировано методикой)

### 3.2. Совместимость сольверов
| Механизм | FDSE | FDS6 | FDS5 |
|---|---|---|---|
| SLCF+CTRL (EXTERNAL/TIME_DELAY/KILL) | ✅ | ✅ | ❌ |
| DEVC с SETPOINT | ✅ | ✅ | ✅ |
| DEVC-сетка (альтернатива) | ✅ | ✅ | ✅ |

### 3.3. Альтернатива для FDS5: DEVC-сетка
Поскольку FDS5 не поддерживает EXTERNAL/TIME_DELAY, используется подход:
1. Разместить по одному `&DEVC QUANTITY='EXTINCTION COEFFICIENT'` в каждой ячейке на высоте извещателей.
2. Постпроцессинг `_devc.csv`: подсчитать ячейки, превысившие порог.
3. Вычислить `F = N_triggered * dx * dy`, `d_эфф = sqrt(4*F/pi)`.
4. Триггер при `d_эфф >= 12.8 м`.

**Порог EXTINCTION COEFFICIENT:**
- Методика 1140: 0.2 дБ/м → **K = 0.0461 1/м**
- Fenix SETPOINT=0.023 (оптическая плотность) → K = 0.0530 1/м
- **Рекомендуемое значение: 0.0461 1/м**

---

## 4. ИЗВЕСТНЫЕ ФИКСЫ И БАГИ

### R29e (2026-10-25): Авто-назначение SPEC_ID='SOOT' для оптических величин
**Проблема:** В `read.f90:10482-10485` условие `.AND. MIXTURE_FRACTION` блокировало назначение SOOT при `LUMPED_COMPONENT_ONLY` видах. Видимость оставалась 30 м.
**Фикс:** Убрано условие `.AND. MIXTURE_FRACTION`. Теперь совпадает с FDS6.
**Файл:** `Source/fds5ng/read.f90`

### R29z6: Wall thermal clamp fix
**Проблема:** Numerical instability при t≈31 с в тестах 30d2fba3, 753e73b0.
**Фикс:** Clamp wall temperature to prevent unphysical cooling.
**Статус:** Верифицирован.

### R30: MPI stabilization
**Проблема:** Access violation после MPI_FINALIZE при KILL.
**Фикс:** RETURN вместо STOP в END_FDS (main.f90:1263).
**Статус:** Верифицирован на 31a68a22_detectors.

### 76c3f508: EXTERNAL_FILENAME handling
**Проблема:** При отсутствии файла EXTERNAL_FILENAME солвер генерирует ложный KILL вместо ошибки.
**Статус:** Диагностировано, требует фикса в func.f90.

### ⛔ СТРОГИЙ ЗАПРЕТ: R29z-мост (Bridge SLCF -> EXTERNAL_CTRL)
**КАТЕГОРИЧЕСКИ ЗАПРЕЩЕНО** восстанавливать или добавлять код в `Source/fds5ng/dump.f90`, который вычисляет `EXTINCTION COEFFICIENT` и пишет его в `EXTERNAL_FILENAME` CSV.
**Причина:**
1. Оригинальный FDS 6 **НЕ ПИШЕТ** в этот CSV самостоятельно.
2. Файл `EXTERNAL_FILENAME` — это **INPUT файл**, который заполняется **ВНЕШНИМИ ИНСТРУМЕНТАМИ** (Fenix+, Pyrosim) до или во время запуска.
3. Попытка FDSE писать в этот файл вызывает **race conditions, блокировки файлов и конфликты** с Fenix+ и Pyrosim, которые считают этот файл своей зоной ответственности.
4. FDSE должен **ТОЛЬКО ЧИТАТЬ** pre-populated CSV через `READ_EXTERNAL_FILE`. Если CSV пустой или отсутствует — это проблема воркфлоу (нужно скопировать CSV из FDS6 или сгенерировать через Fenix+), а не баг солвера.

---

## 5. ПРАВИЛА РАБОТЫ С GITHUB

### 5.1. Что коммитить
✅ **ОБЯЗАТЕЛЬНО:**
- Исходные `.fds` файлы (в корне папки теста или в `run_*/`)
- Отчеты `report_*.md` и `diagnosis.md`
- Изменения в исходниках `Source/fds5ng/*.f90`
- Скрипты сборки `Build/impi_intel_win_ng/*.bat`
- Документацию `HANDOFF_FDSE.md`

❌ **НИКОГДА не коммитить:**
- Переписку (`ChatExport_*`, `result.json`, скриншоты чата)
- Выходные CSV/OUT/SMV файлы (слишком большие)
- Бинарники `.exe` (кроме эталонных в `test/R29/`)
- Объектные файлы `*.obj`, `*.mod`
- Логи сборки `build_log*.txt`
- Временные файлы `nul`, `git*.txt`

### 5.2. Формат коммитов
```
fix(fdse): <краткое описание фикса>
test(R29): add <test_name> source .fds files and report
chore(R29): cleanup build artifacts in impi_intel_win_ng
docs(R29): update HANDOFF_FDSE.md with new paths
```

### 5.3. Пуш
- Всегда пушить сразу после коммита.
- Ветка: `master`.
- Репозиторий: `firegoaway/fds_excessive_plus`.

---

## 6. ФОРМАТ ОТЧЕТОВ

Каждый отчет `report_<test_name>.md` должен содержать:

```markdown
# Отчет: <test_name> — FDS E vs FDS 6 vs FDS 5
**Дата:** YYYY-MM-DD
**Тест:** <название кейса>
**Версия FDS E:** R29x (описание фикса)

## Проблема
<Описание жалобы из переписки>

## Диагностика
### Корневая причина
<Техническое описание бага/расхождения>

### Численная верификация
<Таблицы сравнения ключевых параметров>

## Исправление (если применимо)
**Файл:** <путь>
**Изменение:** <описание>

## Результаты зеркальных тестов
| Показатель | FDS 5 | FDSE | FDS 6 |
|---|---|---|---|
| Max HRR | ... | ... | ... |
| Время срабатывания | ... | ... | ... |
| Мин. видимость | ... | ... | ... |

## Анализ механизма SLCF+CTRL (если применимо)
<Описание работы детекторов>

## Вывод
<Итоговое заключение>
```

---

## 7. РЕАКЦИЯ НА ЖАЛОБЫ ПОЛЬЗОВАТЕЛЯ

### 7.1. Алгоритм обработки жалобы
1. **Изучить переписку** в `ChatExport_*/` (локально, НЕ коммитить!).
2. **Найти исходный .fds** в локальной папке (обычно в `ChatExport_*/files/`).
3. **Запустить зеркальные тесты** FDSE/FDS6/FDS5.
4. **Сравнить ключевые параметры:** HRR, температура, видимость, время срабатывания детекторов.
5. **Если расхождение >10%:** исследовать корневую причину в исходниках.
6. **Если баг найден:** исправить, пересобрать через `LINK_MONOLITHIC_NO_IPO.bat`, верифицировать.
7. **Написать отчет** по шаблону выше.
8. **Закоммитить .fds + отчет**, запушить.

### 7.2. Критические замечания пользователя
- ⚠️ **НЕ добавлять переписку в GH** — только `.fds` файлы из `run_*` папок.
- ⚠️ **НЕ использовать /Qipo** — только `/O2` через `LINK_MONOLITHIC_NO_IPO.bat`.
- ⚠️ **Проверять ctrl.csv/devc_ctrl_log.csv** для детекторов, а не только devc.csv.
- ⚠️ **FDS5 требует адаптации входа** — никогда не запускать оригинальный Fenix-файл напрямую.
- ⚠️ **Память ограничена (2200 символов)** — экономить место, удалять устаревшее.

---

## 8. СПИСОК ВСЕХ ТЕСТОВ R29 И ИХ СТАТУС

| Тест | Статус FDSE | Статус FDS6 | Статус FDS5 | Примечание |
|---|---|---|---|---|
| 0526c6ca | ✅ | ✅ | — | Эталонный, без жалоб |
| 2c155400_detectors | ✅ | ✅ | — | Детекторы, совпадение |
| 30d2fba3 | ✅ | ✅ | — | Fixed numerical instability (R29z6) |
| 31a68a22_detectors | ✅ (serial+MPI) | ❌ MPI timeout | ✅ | R30 MPI fix verified |
| 61005c85_finish | ⏳ SKIP | ⏳ SKIP | — | Не хватает RAM для MPI×4 |
| 753e73b0 | ✅ | ✅ | — | Fixed numerical instability (R29z6) |
| 76c3f508_detectors | ✅ | ⏳ | ✅ | EXTERNAL_FILENAME bug diagnosed |
| b09533b5_finish | ✅ | ✅ | — | RESTART test |
| c6812929 | ⏳ SKIP | ⏳ SKIP | — | Не хватает RAM для MPI×8 |
| c6812929_detectors | ✅ (R29t) | ✅ (R29t) | — | Detector timing discrepancy (4.8×) |
| fc11291b_detectors | ✅ (R29e) | ✅ | ✅ | R29e fix: VISIBILITY/SOOT auto-assign |

---

## 9. ИНСТРУКЦИЯ ДЛЯ НОВОЙ СЕССИИ

При старте новой сессии по FDS E:
1. **Прочитать этот файл** (`Source/test/R29/HANDOFF_FDSE.md`).
2. **Прочитать последний отчет** в `Source/test/R29/*/report_*.md` (сортировать по дате).
3. **Проверить память** — там должны быть актуальные пути и правила.
4. **Не повторять изучение структуры проекта** — всё есть здесь.
5. **Следовать протоколам** из разделов 2–7 выше.
6. **При завершении задачи:** обновить этот HANDOFF, если появились новые фиксы/тесты.

---

*Этот документ является единственным источником истины по работе с FDS E. Все противоречия между памятью и этим файлом разрешаются в пользу этого файла.*
