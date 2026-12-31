! R29b EVAC+: индивидуально-поточная модель эвакуации по Методике МЧС 1140
! (приложения N 2, 6, 7, 8). Проектная документация: fds5/evac+_docs/.
! Движок не зависит от FDS+Evac (evac.f90 не модифицируется); используются
! только обвязка EVA5 (dump.f90) и часы T_EVAC (main.f90, EVAC_MAIN_LOOP).
! Namelist-группы: &EVPL (управление), &EVHR (источники), &EVSG (участки),
! &EVEX (выходы), &EVCP (параметры классов). Включение: &MISC EVAC_PLUS=T.
! Этап 2 (R29b): блуждающий шаг с дисперсией скоростей (13); локальная
! плотность (8) для неоднородных потоков; слияния с долями участия П8.8;
! очереди и скопления с q_Dmax; диагностика t_з (15), t_ск (16); контроль
! кумулятивной ошибки плотностей (разд. 9 мат. модели).
! Этап 3 (R29c): расчётный протокол движка (&EVPL PROTOCOL_DT ->
! CHID_evac_prot.csv: фактические подстановки N, D, V, q, ширина по участкам
! и границам на контрольные моменты времени — исходные данные модуля вывода
! аналитических решений); балансные счётчики входа/выхода по участкам;
! итоговая статистика по классам мобильности.
! R29d: режим разуплотнения (П6, абзац после П6.13): агенты, покидающие
! скопление или очередь, движутся с ограничением V <= V_qmax = a*V0 (вид пути
! текущего участка); ограничение снимается при локальной плотности ниже D0 и
! расстоянии до ближайшего впереди идущего более RELAX_LEN (&EVPL, м).
! R30: этап 4 — OpenMP по агентам в фазе скоростей/перемещений: плотности
! читаются из снимка позиций AG_SOLD на начало шага (синхронное обновление
! состояния, разд. 8 мат. модели); постановки в очереди границ — отдельная
! последовательная фаза в порядке слотов (детерминизм при любом числе
! потоков); блуждающий режим исполняется в один поток (детерминизм
! генератора RANDOM_NUMBER). СКО скоростей свободного движения в
! стохастическом режиме без явного SIGMA_V0 — коэффициент вариации
! Cv = 0.15 (М0) / 0.20 (М1-М4), sigma = Cv*V0 (разд. 10 п. 7 модели),
! с кинематическим усечением +-3 сигма и пределом ходьбы 150 м/мин
! (разд. 10 п. 8). Время шага (SYSTEM_CLOCK) и момент последнего выхода по
! классам — в CHID_evac.out.
! R31: решения 22-25 от 24.09.2026. NLOCAL по умолчанию 8 (решение 22).
! Именованные классы подкатегорий П2.7: M1D (дошкольники), M1C (дети с
! ограниченными возможностями), M1G (глухие/слабослышащие), M1B (беременные),
! M2S (слепые с тростью); пользовательские классы — &EVCP DEFINE=.TRUE.
! (решение 23; имена классов источников разрешаются после чтения &EVCP).
! Ускорение этапа 4 (решение 24): списки движущихся агентов звеньев — CSR,
! упорядочены по положению, поиск NLOCAL ближайших вперёд идущих завершается
! досрочно; счётные фазы параллельны: целочисленные счётчики — атомарные
! (порядок сложения целых не влияет на результат), LK_FA — суммы,
! сгруппированные по классам в фиксированном порядке, суммы фазы 6 —
! фиксированные отрезки слотов (число отрезков не зависит от числа потоков);
! детерминизм при любом числе потоков сохранён.
! R32: этап 6 — пакетный стохастический режим (решение 15, разд. 8 модели,
! приложение N 8 Методики, заключительный абзац): при MODE=WANDER расчётное
! время эвакуации — квантиль P=0.999 (&EVPL PROB) эмпирического распределения
! по серии RUNS независимых прогонов (&EVPL RUNS; по умолчанию 100 в WANDER,
! 1 в FIXED; RUNS>1 при FIXED — ошибка ввода). Оркестрация — серия внутри
! одного процесса: по завершении текущего прогона состояние модуля
! сбрасывается (EVP_RESET_FOR_RUN, без выделений памяти в шаге), зерно
! генератора = SEED+(номер прогона-1), остальные прогоны выполняются внутри
! одного вызова шага по локальным часам от T_BEGIN; побочные выводы по шагам
! (EVA5/CSV/протокол) покрывают прогон 1. Квантиль — k-я порядковая
! статистика, k = ceil(P*N) (стандартная эмпирическая обратная F_N; при
! N=100, P=0.999 — максимум выборки). Вывод: CHID_evac_dist.csv (полная
! выборка + блок Summary) и блок сводки в CHID_evac.out; протокольное число —
! только квантиль, медиана и P=0.95 — справочно. RUNS=1 в WANDER —
! предупреждение (одиночный прогон не является оценкой по П8).
MODULE EVACPLUS
   USE PRECISION_PARAMETERS
   USE GLOBAL_CONSTANTS
   USE MESH_VARIABLES
   USE TYPES
   USE COMP_FUNCTIONS, ONLY: CHECKREAD, SHUTDOWN, GET_FILE_NUMBER, SECOND, CHECK_XB
   USE MEMORY_FUNCTIONS, ONLY: CHKMEMERR
   USE, INTRINSIC :: ISO_C_BINDING, ONLY: C_INT, C_DOUBLE, C_SIGNED_CHAR
!$ USE OMP_LIB   ! активен только при сборке с OpenMP (этап 4)
   IMPLICIT NONE
   PRIVATE
   PUBLIC :: EVAC_PLUS_READ_INIT, READ_EVAC_PLUS, EVAC_PLUS_INITIALIZE, EVAC_PLUS_STEP, EVAC_PLUS_DUMP, &
             EVAC_PLUS_INIT_DUMPS, EVAC_PLUS_DUMP_CSV, EVAC_PLUS_FINAL_STATS, GET_REV_EVACP
   ! Построитель графа evac_pathfinder (C++17, R29z9a): память выделяет Фортран,
   ! через границу — только скаляры по значению и переданные буферы
   INTERFACE
      SUBROUTINE evpf_build_graph(nx, ny, x0, y0, dx, dy, z_floor, pass, n_src, src_rect, n_exit, exit_xy, &
                                  door_max_width, door_max_len, min_seg_len, width_quantum, &
                                  path_min_width, width_tolerance, max_seg, n_seg, &
                                  seg, next1, next2, src_entry, diag_code, diag_index, diag_xy) &
                                  BIND(C, NAME='evpf_build_graph')
         IMPORT :: C_INT, C_DOUBLE, C_SIGNED_CHAR
         INTEGER(C_INT), VALUE :: nx, ny
         REAL(C_DOUBLE), VALUE :: x0, y0, dx, dy, z_floor
         INTEGER(C_SIGNED_CHAR), INTENT(IN) :: pass(*)
         INTEGER(C_INT), VALUE :: n_src
         REAL(C_DOUBLE), INTENT(IN) :: src_rect(*)
         INTEGER(C_INT), VALUE :: n_exit
         REAL(C_DOUBLE), INTENT(IN) :: exit_xy(*)
         REAL(C_DOUBLE), VALUE :: door_max_width, door_max_len, min_seg_len, width_quantum, path_min_width, width_tolerance
         INTEGER(C_INT), VALUE :: max_seg
         INTEGER(C_INT), INTENT(OUT) :: n_seg
         REAL(C_DOUBLE), INTENT(OUT) :: seg(*)
         INTEGER(C_INT), INTENT(OUT) :: next1(*), next2(*), src_entry(*)
         INTEGER(C_INT), INTENT(OUT) :: diag_code, diag_index
         REAL(C_DOUBLE), INTENT(OUT) :: diag_xy(*)
      END SUBROUTINE evpf_build_graph
   END INTERFACE

   ! Параметры автопостроения графа (&EVPL AUTO_GRAPH)
   LOGICAL :: EVP_AUTOGRAPH = .FALSE., EVP_DUMPAUTO = .FALSE.
   REAL(EB) :: EVP_MINHEAD = 1.9_EB      ! минимальная высота свободного пространства, м
   REAL(EB) :: EVP_MAXSTEP = 0.25_EB     ! допустимый перепад ступени, м (очередь 2)
   REAL(EB), PARAMETER :: EVP_AG_DOORW = 2.4_EB   ! ширина сужения для вида пути DOOR, м
   REAL(EB), PARAMETER :: EVP_AG_DOORL = 1.0_EB   ! длина сужения для вида пути DOOR, м
   REAL(EB), PARAMETER :: EVP_AG_SEGLEN = 1.0_EB  ! минимальная длина горизонтального отрезка, м
   REAL(EB), PARAMETER :: EVP_AG_WQ = 0.05_EB     ! квант округления ширины вверх, м
   REAL(EB), PARAMETER :: EVP_AG_MINB = 0.7_EB    ! минимальная допустимая ширина участка, м
   REAL(EB), PARAMETER :: EVP_AG_WTOL = 0.25_EB   ! допуск приведения схлопнутого сеткой проёма к нормативной ширине, м
   REAL(EB) :: EVP_AG_DX = 0._EB                  ! шаг сетки построителя (&EVPL AUTO_GRAPH_DX; 0 — шаг сетки эвакуации)
   INTEGER :: EVP_NAUTO = 0                     ! число построенных участков
   INTEGER :: EVP_AG_NX = 0, EVP_AG_NY = 0      ! размер растра проходимости
   REAL(EB) :: EVP_AG_ZF = 0._EB                ! отметка поверхности
   INTEGER(C_SIGNED_CHAR), ALLOCATABLE, TARGET :: EVP_AG_PASS(:)
   REAL(C_DOUBLE), ALLOCATABLE, TARGET :: EVP_AG_SEG(:,:), EVP_AG_SRCXY(:), EVP_AG_EXXY(:)
   INTEGER(C_INT), ALLOCATABLE, TARGET :: EVP_AG_N1(:), EVP_AG_N2(:), EVP_AG_SRC(:)
   CHARACTER(60), ALLOCATABLE :: EVP_AG_SRCID(:)

   INTEGER, PARAMETER :: EVP_NCLASS = 18    ! 1..7 = М0-1..М0-7; 8=М1; 9=М2; 10=М3; 11=М4;
                                            ! 12=M1D; 13=M1C; 14=M1G; 15=M1B; 16=M2S (подкатегории П2.7)
                                            ! 17=STAFF (персонал без носилок), 18=STRETCHER (пара с носилками), R32
   INTEGER, PARAMETER :: EVP_NCLASS_H = 16  ! классы людей; случайная составляющая Cv к 17/18 не применяется
   INTEGER, PARAMETER :: EVP_NCLASS_MAX = 32 ! ёмкость таблицы классов (встроенные + пользовательские)
   INTEGER :: EVP_NCLSUSED = 0              ! число определённых классов (>= EVP_NCLASS после BUILD)
   INTEGER, PARAMETER :: EVP_NKIND = 6      ! 1 горизонт; 2 проём; 3 лестн. вниз; 4 лестн. вверх; 5 пандус вниз; 6 пандус вверх
   INTEGER, PARAMETER :: EVP_KIND_EXIT = 7  ! внутренний тип сегмента-выхода
   INTEGER, PARAMETER :: EVP_KIND_ESCD = 8  ! эскалатор вниз (&EVES, R32)
   INTEGER, PARAMETER :: EVP_KIND_ESCU = 9  ! эскалатор вверх
   INTEGER, PARAMETER :: EVP_NKIND_ALL = 9  ! размер таблиц предельных интенсивностей
   INTEGER, PARAMETER :: EVP_MAXPRE = 16    ! максимум предшественников у сегмента
    REAL(EB), PARAMETER :: EVP_PI = 4._EB*ATAN(1._EB)
    REAL(EB), PARAMETER :: EVP_DMAX_M2 = 0.9_EB   ! максимальная плотность потока, м2/м2
    REAL(EB), PARAMETER :: EVP_ROOM_EPS = 0.92_EB ! допуск заполнения звена при входе
    REAL(EB), PARAMETER :: EVP_LINK_LEN = 1.0_EB  ! длина элементарного звена, м
    REAL(EB), PARAMETER :: EVP_WANDER_XI = 0.5_EB ! размах равномерного смещения интервала обновления (разд. 8 модели)
     REAL(EB), PARAMETER :: EVP_EPS_BAL = 0.05_EB  ! порог контроля кумулятивной ошибки плотностей (разд. 9 модели)
     REAL(EB), PARAMETER :: EVP_VMAX = 150.0_EB    ! физический предел скорости ходьбы, м/мин (разд. 10 п. 8 модели)
      INTEGER, PARAMETER :: EVP_NPPS = 30000          ! лимит агентов в кадре EVA5
      INTEGER, PARAMETER :: EVP_NCHUNK = 8            ! фиксированное число отрезков слотов фазы 6 (R31)

   ! Параметры классов мобильности: таблицы П2.6/П2.7 (V0 м/мин; a; D0 чел./м2; f м2/чел.)
   TYPE EVP_CLASS_TYPE
      REAL(EB) :: V0(EVP_NKIND) = 0._EB
      REAL(EB) :: AV(EVP_NKIND) = 0._EB
      REAL(EB) :: D0(EVP_NKIND) = 0._EB
      REAL(EB) :: SIG(EVP_NKIND) = 0._EB
      REAL(EB) :: F = 0._EB
      LOGICAL :: DEF(EVP_NKIND) = .FALSE.
      CHARACTER(10) :: NAME = ''
   END TYPE EVP_CLASS_TYPE
   TYPE(EVP_CLASS_TYPE) :: CLS(EVP_NCLASS_MAX)

   ! Таблица П2.8: предельные интенсивности, м/мин (для проёма q_Dmax зависит от ширины)
   REAL(EB) :: EVP_QMAX(EVP_NKIND_ALL) = (/16.5_EB,19.6_EB,16.0_EB,11.0_EB,16.0_EB,11.0_EB,0._EB,0._EB,0._EB/)
   REAL(EB) :: EVP_QDMAXF(EVP_NKIND_ALL) = (/13.5_EB,8.5_EB,7.2_EB,9.9_EB,7.2_EB,9.9_EB,0._EB,0._EB,0._EB/)

    ! Состояние модуля
    LOGICAL :: EVP_ON = .FALSE., EVP_READY = .FALSE., EVP_DUMPS_OPEN = .FALSE.
    INTEGER :: EVP_MODE = 0               ! 0 — постоянный шаг; 1 — блуждающий (разд. 8 модели)
   REAL(EB) :: EVP_DT = 0.1_EB
   REAL(EB) :: EVP_SIGMA_V0 = 0._EB
   INTEGER :: EVP_SEED = 42
    INTEGER :: EVP_NLOCAL = 8             ! n ближайших вперёд идущих для локальной плотности (8); 0 — счётная; 8 по умолчанию (решение 22)

    INTEGER :: EVP_NSG = 0, EVP_NSGTOT = 0, EVP_NEX = 0, EVP_NHR = 0, EVP_NLK = 0, EVP_NUSER = 0
    INTEGER :: EVP_NAGMAX = 0, EVP_NAG = 0, EVP_NALIVE = 0, EVP_NEVAC = 0, EVP_ILABEL = 0
    INTEGER :: EVP_FREE = 0
    REAL(EB) :: EVP_TLAST = -1._EB, EVP_TSTEP = 0._EB
    INTEGER :: LU_EVPCSV = 0, LU_EVPOUT = 0

    ! Контроль кумулятивной ошибки плотностей (разд. 9 модели)
     INTEGER :: EVP_NRESYNC = 0, EVP_ECNT = 0
     REAL(EB) :: EVP_ESUM = 0._EB
     REAL(EB) :: EVP_RELAX = 5.0_EB   ! порог разуплотнения: дистанция до впереди идущего, м (R29d)

     ! Расчётный протокол движка (этап 3): интервал, момент, файловый номер
     REAL(EB) :: EVP_PROTDT = 0._EB
     REAL(EB) :: EVP_TPROT = 0._EB
     INTEGER :: LU_EVPROT = 0

      ! Статистика по классам: порождено/эвакуировано/последний выход
       INTEGER :: EVP_CLSGEN(EVP_NCLASS_MAX) = 0
       INTEGER :: EVP_CLSEVAC(EVP_NCLASS_MAX) = 0
       REAL(EB) :: EVP_CLSTLAST(EVP_NCLASS_MAX) = -1._EB

       ! Время работы движка (этап 4): суммарное стеновое время шагов, число шагов
       REAL(EB) :: EVP_TWALL = 0._EB
       INTEGER :: EVP_NSTEPS = 0
       INTEGER(8) :: EVP_CLKRATE = 0
       REAL(EB) :: EVP_TPH(8) = 0._EB   ! время фаз шага (R31): 1 фазы 0-2 счёт/плотн./списки;
                                        ! 2 фаза 3а движение; 3 фаза 3б; 4 фаза 4; 5 фаза 5;
                                        ! 6 фазы 6+7 контроль/протокол; 7-8 резерв

      ! Пакетный стохастический режим (этап 6, решение 15): серия независимых
      ! прогонов внутри одного процесса; зерно прогона r = SEED+(r-1)
       INTEGER, PARAMETER :: EVP_RUNSMAX = 100000     ! предел &EVPL RUNS
       REAL(EB), PARAMETER :: EVP_BATCH_TMAX = 86400._EB ! предохранитель внутреннего прогона, с
       INTEGER :: EVP_RUNS = 1            ! число прогонов пакета (&EVPL RUNS)
       REAL(EB) :: EVP_PROB = 0.999_EB    ! квантиль распределения (&EVPL PROB)
       INTEGER :: EVP_BATCHRUN = 1        ! текущий прогон (1 — визуализируемый)
       INTEGER :: EVP_RUNSDONE = 0        ! число завершённых прогонов
       LOGICAL :: EVP_BATCHDONE = .FALSE., EVP_DISTWRIT = .FALSE.
       LOGICAL :: EVP_OUTRUN = .TRUE.     ! вывод разрешён (только прогон 1)
       LOGICAL :: EVP_PROTFIN = .FALSE.   ! финальный блок протокола записан
       INTEGER :: LU_EVPDIST = 0          ! файловый номер CHID_evac_dist.csv
       REAL(EB), ALLOCATABLE :: EVP_TSAMP(:), EVP_TSORT(:)  ! выборка и сортированная копия
       ! Сводка пакета (для evac.out): квантиль, границы, среднее, СКО, справочные квантили
       REAL(EB) :: EVP_SQ = -1._EB, EVP_SMIN = 0._EB, EVP_SMAX = 0._EB
       REAL(EB) :: EVP_SMEAN = 0._EB, EVP_SSIG = 0._EB, EVP_SMED = -1._EB, EVP_SQ95 = -1._EB
       INTEGER :: EVP_QK = 0

     ! Упорядоченные по положению списки движущихся агентов звеньев (CSR, R31):
     ! AG_ORDER — слоты агентов по звеньям по возрастанию AG_S (при равенстве
     ! AG_S — по убыванию слота); AG_POS — номер агента в списке своего звена;
     ! LK_MOV — число движущихся (состояние 0) на звене; LK_OFF — начало среза
     ! звена; поиск NLOCAL ближайших вперёд идущих завершается досрочно
      INTEGER, ALLOCATABLE :: AG_ORDER(:), AG_POS(:)
      INTEGER, ALLOCATABLE :: LK_MOV(:), LK_OFF(:), LK_CUR(:)
      INTEGER, ALLOCATABLE :: LK_MC(:,:)   ! счётчики (звено, класс) для LK_FA (R31)
      REAL(EB), ALLOCATABLE :: EVP_WSV(:,:), EVP_WSFV(:,:) ! суммы фазы 6 по отрезкам слотов (R31)

    ! Контроль баланса (разд. 9 модели): накопленная площадь проекций на звене,
    ! максимум расхождения плотностей, флаг ресинхронизации скорости
    REAL(EB), ALLOCATABLE :: LK_FA(:), EVP_RFA(:)
    REAL(EB), ALLOCATABLE :: LK_DERR(:)
    LOGICAL, ALLOCATABLE :: LK_SYNC(:)
    REAL(EB), ALLOCATABLE :: LK_SV(:), LK_SFV(:)  ! рабочие суммы скоростей фазы 6
    INTEGER, ALLOCATABLE :: EVP_XCNT(:)           ! ушедшие через выходы за шаг, по звеньям (R31)

    ! Сегменты (пользовательские 1..EVP_NSG; выходы EVP_NSG+1..EVP_NSGTOT)
    CHARACTER(60), ALLOCATABLE :: SG_ID(:)
    REAL(EB), ALLOCATABLE :: SG_X1(:), SG_Y1(:), SG_X2(:), SG_Y2(:), SG_Z(:), SG_Z2(:), SG_B(:), SG_LEN(:)
    INTEGER, ALLOCATABLE :: SG_KIND(:), SG_NXT(:,:), SG_LSTART(:), SG_NLINK(:), SG_NPRE(:), SG_PRE(:,:)
    INTEGER, ALLOCATABLE :: SG_NIN(:), SG_NOUT(:), SG_NPLACE(:)  ! баланс по участкам (этап 3)
    INTEGER, ALLOCATABLE :: SG_NEXIT(:)                          ! эвакуировано с участка (этап 3)
    INTEGER, ALLOCATABLE :: SG_NGONE(:)                          ! передано на следующий участок (этап 3)

   ! Текстовые ссылки NEXT до разрешения в индексы
   CHARACTER(60), ALLOCATABLE :: EVP_NEXTTXT(:,:)

    ! Выходы
    CHARACTER(60), ALLOCATABLE :: EX_ID(:)
    INTEGER, ALLOCATABLE :: EX_SG(:), EX_CNT(:)
    REAL(EB), ALLOCATABLE :: EX_TLAST(:)
    LOGICAL, ALLOCATABLE :: EX_IONLY(:)

   ! Элементарные звенья (базовая длина 1 м)
   INTEGER, ALLOCATABLE :: LK_SEG(:), LK_NEXT(:), LK_KIND(:), LK_CNT(:)
   REAL(EB), ALLOCATABLE :: LK_X0(:), LK_Y0(:), LK_UX(:), LK_UY(:), LK_LEN(:), LK_B(:), LK_D(:)
   LOGICAL, ALLOCATABLE :: LK_LAST(:)

    ! Границы (очереди): индекс границы равен индексу сегмента, в который она ведёт
    INTEGER, ALLOCATABLE :: BND_QHEAD(:), BND_QTAIL(:), BND_QLEN(:)
    LOGICAL, ALLOCATABLE :: BND_LEFT(:), BND_CROWD(:)
    REAL(EB), ALLOCATABLE :: BND_RESID(:)   ! переносимый остаток лимита (6), м2
    REAL(EB), ALLOCATABLE :: BND_CR(:,:)    ! кредиты взвешенного round-robin (П8.8)

    ! Диагностика границ: t_з (15), t_ск (16)
    INTEGER, ALLOCATABLE :: BND_NPASS(:), BND_QMAX(:), BND_NEP(:)
    REAL(EB), ALLOCATABLE :: BND_TWSUM(:), BND_TMAXW(:)  ! сумма и максимум ожидания, с
    REAL(EB), ALLOCATABLE :: BND_ACROWD(:)  ! площадь проекций, пропущенная за эпизоды скопления, м2
    REAL(EB), ALLOCATABLE :: BND_TSK_SIM(:) ! суммарное время существования скопления (измеренное), с
    REAL(EB), ALLOCATABLE :: BND_TSK_EST(:) ! суммарная оценка t_ск по формуле (16), с
    REAL(EB), ALLOCATABLE :: BND_TCR0(:)    ! момент образования текущего скопления, с
    REAL(EB), ALLOCATABLE :: BND_QD(:)      ! интенсивность q_Dmax текущего эпизода скопления, м/мин

     ! Агенты (SoA); AG_QNEXT — цепочка очереди либо свободного списка
     REAL(EB), ALLOCATABLE :: AG_X(:), AG_Y(:), AG_V(:), AG_S(:), AG_LAT(:), AG_TOUT(:)
     REAL(EB), ALLOCATABLE :: AG_TNEXT(:), AG_TW(:)  ! момент следующего обновления; накопленное ожидание, с
     INTEGER, ALLOCATABLE :: AG_LINK(:), AG_CLASS(:), AG_XIT(:), AG_STATE(:), AG_ID(:), AG_QNEXT(:)
     INTEGER, ALLOCATABLE :: AG_DIS(:)  ! признак режима разуплотнения (R29d): 1 — ограничение V <= V_qmax
     REAL(EB), ALLOCATABLE :: AG_SOLD(:)  ! снимок позиций на начало шага (синхронность, разд. 8 модели)
     INTEGER, ALLOCATABLE :: AG_PEND(:)   ! отложенная постановка в очередь границы (фаза 3а): 1 — достиг конца
     REAL(EB), ALLOCATABLE :: AG_POVER(:) ! переносимый остаток пути (9) отложенной постановки
     INTEGER, ALLOCATABLE :: AG_PNSG(:)   ! сегмент-адресат отложенной постановки

   ! Источники (&EVHR)
   CHARACTER(60), ALLOCATABLE :: HR_ID(:), HR_CLS(:), HR_EXITID(:)
   REAL(EB), ALLOCATABLE :: HR_X1(:), HR_X2(:), HR_Y1(:), HR_Y2(:), HR_Z1(:), HR_Z2(:), HR_TPRE(:)
   INTEGER, ALLOCATABLE :: HR_N(:), HR_IC(:), HR_IX(:), HR_ISTATE(:)

   ! Маршрутизация: расстояние до выхода (м) и следующая вершина по номеру выхода
   REAL(EB), ALLOCATABLE :: EVP_DEXIT(:,:)
   INTEGER, ALLOCATABLE :: EVP_NH(:,:)

      ! R32: модуль спасения немобильных людей на носилках (SPEC_EVAC_PLUS_RESCUE.md)
      INTEGER, PARAMETER :: EVP_IC_STAFF = 17, EVP_IC_STRETCHER = 18
      INTEGER, PARAMETER :: EVP_RS_IDLE = 0, EVP_RS_GO = 1, EVP_RS_LOAD = 2, EVP_RS_UNLOAD = 3, EVP_RS_CARRY = 4
      INTEGER, PARAMETER :: EVP_NDK = 9          ! счётчики длин по видам пути (1-6, 8/9 эскалатор)
      INTEGER, PARAMETER :: EVP_NFLOOR = 40     ! предел этажей для лимита рейсов
      INTEGER :: EVP_TRIPLIM(EVP_NFLOOR) = 1    ! таблица П2.10 (индекс — этаж)
      LOGICAL :: EVP_RESCUE = .FALSE., EVP_RTRIP = .TRUE.
      INTEGER :: EVP_RORDER = 0                  ! 0 — NEAREST, 1 — RANDOM (приоритет по перестановке)
      REAL(EB) :: EVP_RTLOAD = 0.15_EB           ! укладывание/перекладывание, мин
      REAL(EB) :: EVP_RFLOORH = 3.0_EB           ! высота этажа для вывода FLOOR, м
      REAL(EB), PARAMETER :: EVP_ESC_STEP = 0.4_EB ! глубина ступени эскалатора, м
      REAL(EB), PARAMETER :: EVP_STR_W = 0.55_EB, EVP_STR_L = 1.9_EB ! носилки (П2.5: 1,05 м2)
      ! Эскалаторы
      REAL(EB), ALLOCATABLE :: SG_VBELT(:), SG_WFRAC(:), SG_OCC(:)
      INTEGER, ALLOCATABLE :: SG_EDIR(:)        ! +1 полотно по ходу участка, -1 против
      ! Немобильные люди
      INTEGER :: EVP_NIMM = 0, EVP_NDELIV = 0, EVP_NASSIGN = 0
      CHARACTER(60), ALLOCATABLE :: IMM_ID(:), IMM_EXID(:)
      INTEGER, ALLOCATABLE :: IMM_FLOOR(:), IMM_IX(:), IMM_AGT(:), IMM_PAIR(:), IMM_PRT(:), IMM_NG(:), IMM_GRP(:), IMM_IC(:)
      INTEGER, ALLOCATABLE :: IMM_EXIT(:), IMM_NDOOR(:)
      REAL(EB), ALLOCATABLE :: IMM_X1(:), IMM_X2(:), IMM_Y1(:), IMM_Y2(:)
      REAL(EB), ALLOCATABLE :: IMM_T0(:), IMM_TARR(:), IMM_TLOAD(:), IMM_TDEL(:), IMM_TEXIT(:)
      REAL(EB), ALLOCATABLE :: IMM_CAD(:,:)     ! длины переноски по видам пути (9, немобильная)
      ! Пары персонала
      INTEGER :: EVP_NPAIR = 0
      CHARACTER(60), ALLOCATABLE :: PR_ID(:)
      INTEGER, ALLOCATABLE :: PR_AGT(:), PR_NPATH(:), PR_IPATH(:), PR_NTRIP(:), PR_NG(:), PR_GRP(:), PR_IC(:), PR_GODOOR(:)
      INTEGER, ALLOCATABLE :: PR_TRIPS(:,:)
      REAL(EB), ALLOCATABLE :: PR_TREADY(:), PR_X1(:), PR_X2(:), PR_Y1(:), PR_Y2(:)
      INTEGER, ALLOCATABLE :: PR_PATH(:,:)      ! список узлов маршрута (2*NSGTOT+1, пара)
      REAL(EB), ALLOCATABLE :: PR_GOD(:,:)      ! длины пути за немобильной по видам (9, пара)
      INTEGER, ALLOCATABLE :: AG_ROLE(:), AG_RST(:), AG_TRG(:), AG_WALK(:), AG_IMM(:)
      REAL(EB), ALLOCATABLE :: AG_TBUD(:), AG_TEV(:)
      ! Сводка
      REAL(EB) :: EVP_RSPRUN = -1._EB, EVP_RSP1 = -1._EB   ! t_рсп текущего прогона и прогона 1, с
      REAL(EB), ALLOCATABLE :: EVP_TSAMPR(:)
      REAL(EB) :: EVP_RSQ = -1._EB, EVP_RSMIN = 0._EB, EVP_RSMAX = 0._EB, EVP_RSMEAN = 0._EB
      INTEGER :: EVP_RSND = 0
      INTEGER :: LU_EVPRSC = 0, LU_EVPSTF = 0, LU_EVPRD = 0
       CHARACTER(255) :: MESSAGE
        INTEGER, PARAMETER :: EVP_REVNUM = 298
        CHARACTER(255), PARAMETER :: EVP_REVDATE = '(27.12.2026)'

     ! R33: сетевая гидравлическая модель эвакуации (MODE='FLOW')
     LOGICAL :: EVP_FLOW = .FALSE., EVP_DUMPLINKS = .FALSE.
     INTEGER :: LU_EVPLNK = 0
     REAL(EB) :: FLW_CAP = 0.2_EB                  ! CAP_AREA, м2/чел (вместимость и дистанция f/W)
     REAL(EB) :: FLW_DMIN = 0.15_EB                ! DMIN_SPEED, доля V_TYPE(0)
     REAL(EB) :: FLW_QLO = 1.9_EB, FLW_QHI = 3.55_EB ! зажим D_eff на границе, чел/м2
     INTEGER, PARAMETER :: FLW_NPT = 100           ! предел точек таблицы &EVFLOW
     REAL(EB) :: FLW_DT(4,FLW_NPT) = 0._EB         ! плотность, чел/м2 (1 горизонталь, 2 проём, 3 вниз, 4 вверх)
     REAL(EB) :: FLW_VT(4,FLW_NPT) = 0._EB         ! скорость, м/мин
     REAL(EB) :: FLW_QT(4,FLW_NPT) = 0._EB         ! интенсивность, м/мин
     INTEGER :: FLW_NT(4) = 0                      ! число точек
     LOGICAL :: FLW_USER(4) = .FALSE.              ! таблица задана во вводе
     REAL(EB) :: FLW_VMIN(4) = 0._EB               ! полка скорости DMIN_SPEED*V(0), м/мин
     REAL(EB), ALLOCATABLE :: FLW_NMAX(:)          ! вместимость участка, чел
     INTEGER, ALLOCATABLE :: FLW_NSEG(:)           ! численность участка (счётная)
     REAL(EB), ALLOCATABLE :: FLW_DS(:)            ! плотность участка, чел/м2
     INTEGER, ALLOCATABLE :: FLW_RR(:)             ! указатель round-robin слияний
     INTEGER, ALLOCATABLE :: FLW_REQ(:,:), FLW_ALW(:,:)  ! заявка и допуск (граница, предшественник)
     REAL(EB), ALLOCATABLE :: AG_PS(:), AG_PSO(:), AG_SF(:) ! позиция вдоль участка, снимок, множитель скорости
     INTEGER, ALLOCATABLE :: FLW_ORD(:)            ! порядок людей участка (голова -> хвост)
     REAL(EB), ALLOCATABLE :: HR_SPD(:)            ! &EVHR SPEED_FACTOR


CONTAINS

! ---------------------------------------------------------------------------
! Чтение входных данных; вызывается из read.f90 после EVAC_PLUS_READ_INIT
! ---------------------------------------------------------------------------

SUBROUTINE READ_EVAC_PLUS
    INTEGER :: IOS, N, NSG, NST, NRP, NEX, NHR, NSOURCE, NTOT, SEED, NLOCAL, RUNS
    REAL(EB) :: DT, SIGMA_V0, PROTOCOL_DT, RELAX_LEN, CV, PROB
    CHARACTER(30) :: MODE
    LOGICAL :: OLD_ENGINE, AUTO_GRAPH, DUMP_AUTO_GRAPH, DUMP_LINKS
    LOGICAL :: RESCUE, RESCUE_TRIP_LIMIT
    CHARACTER(30) :: RESCUE_ORDER
    REAL(EB) :: RESCUE_T_LOAD, RESCUE_FLOOR_H
    INTEGER :: NES, NIM, NPR
    REAL(EB) :: MIN_HEADROOM, MAX_STEP_HEIGHT
    REAL(EB) :: AUTO_GRAPH_DX
    NAMELIST /EVPL/ DT, MODE, SEED, SIGMA_V0, NLOCAL, PROTOCOL_DT, RELAX_LEN, RUNS, PROB, &
                     AUTO_GRAPH, MIN_HEADROOM, MAX_STEP_HEIGHT, DUMP_AUTO_GRAPH, AUTO_GRAPH_DX, &
                     RESCUE, RESCUE_ORDER, RESCUE_TRIP_LIMIT, RESCUE_T_LOAD, RESCUE_FLOOR_H, DUMP_LINKS

   IF (.NOT. EVAC_PLUS) THEN
      ! Группы EVAC+ без включения — явная диагностика (молчаливый пропуск недопустим)
      CALL EVP_SCAN_GROUP('EVPL', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVPL group requires &MISC EVAC_PLUS=.TRUE.')
      CALL EVP_SCAN_GROUP('EVHR', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVHR group requires &MISC EVAC_PLUS=.TRUE.')
      CALL EVP_SCAN_GROUP('EVSG', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVSG group requires &MISC EVAC_PLUS=.TRUE.')
      CALL EVP_SCAN_GROUP('EVST', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVST group requires &MISC EVAC_PLUS=.TRUE.')
      CALL EVP_SCAN_GROUP('EVRP', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVRP group requires &MISC EVAC_PLUS=.TRUE.')
      CALL EVP_SCAN_GROUP('EVEX', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVEX group requires &MISC EVAC_PLUS=.TRUE.')
      CALL EVP_SCAN_GROUP('EVCP', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVCP group requires &MISC EVAC_PLUS=.TRUE.')
      CALL EVP_SCAN_GROUP('EVIM', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVIM group requires &MISC EVAC_PLUS=.TRUE.')
      CALL EVP_SCAN_GROUP('EVPS', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVPS group requires &MISC EVAC_PLUS=.TRUE.')
      CALL EVP_SCAN_GROUP('EVES', NSOURCE)
      IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVES group requires &MISC EVAC_PLUS=.TRUE.')
       CALL EVP_SCAN_GROUP('EVFLOW', NSOURCE)
       IF (NSOURCE > 0) CALL SHUTDOWN('ERROR: &EVFLOW group requires &MISC EVAC_PLUS=.TRUE.')
      RETURN
   ENDIF

   EVP_ON = .TRUE.

   ! Проверки режима
   IF (.NOT. ANY(EVACUATION_GRID)) CALL SHUTDOWN('ERROR: EVAC_PLUS requires an evacuation mesh (&MESH EVAC_HUMANS=.TRUE.)')
   IF (COUNT(EVACUATION_GRID) > 1) CALL SHUTDOWN('ERROR: EVAC+ first version supports one evacuation mesh only')
   IF (RESTART) CALL SHUTDOWN('ERROR: EVAC_PLUS does not support RESTART')
   IF (NO_EVACUATION) CALL SHUTDOWN('ERROR: EVAC_PLUS is incompatible with NO_EVACUATION')

   ! Совместное использование двух движков запрещено
   OLD_ENGINE = .FALSE.
   CALL EVP_SCAN_GROUP('PERS', N); IF (N > 0) OLD_ENGINE = .TRUE.
   CALL EVP_SCAN_GROUP('EVAC', N); IF (N > 0) OLD_ENGINE = .TRUE.
   CALL EVP_SCAN_GROUP('EXIT', N); IF (N > 0) OLD_ENGINE = .TRUE.
   CALL EVP_SCAN_GROUP('DOOR', N); IF (N > 0) OLD_ENGINE = .TRUE.
   CALL EVP_SCAN_GROUP('ENTR', N); IF (N > 0) OLD_ENGINE = .TRUE.
   CALL EVP_SCAN_GROUP('CORR', N); IF (N > 0) OLD_ENGINE = .TRUE.
   CALL EVP_SCAN_GROUP('STRS', N); IF (N > 0) OLD_ENGINE = .TRUE.
   CALL EVP_SCAN_GROUP('EVHO', N); IF (N > 0) OLD_ENGINE = .TRUE.
   CALL EVP_SCAN_GROUP('EVSS', N); IF (N > 0) OLD_ENGINE = .TRUE.
   CALL EVP_SCAN_GROUP('EDEV', N); IF (N > 0) OLD_ENGINE = .TRUE.
   IF (OLD_ENGINE) CALL SHUTDOWN('ERROR: EVAC_PLUS cannot be combined with FDS+Evac groups (&PERS,&EVAC,&EXIT,&DOOR,...)')

      ! &EVPL — параметры движка
      DT = 0.1_EB
      MODE = 'FIXED'
      SEED = 42
      SIGMA_V0 = 0._EB
      NLOCAL = 8
      PROTOCOL_DT = 0._EB
      RELAX_LEN = 5.0_EB
      RUNS = -1                 ! признак «не задано» — по умолчанию зависит от режима
      PROB = 0.999_EB
      AUTO_GRAPH = .FALSE.       ! R29z9a: автопостроение графа из геометрии сетки
      MIN_HEADROOM = 1.9_EB
      MAX_STEP_HEIGHT = 0.25_EB
      DUMP_AUTO_GRAPH = .FALSE.  ! выгрузка построенного графа в CHID_evac_auto.fds
      AUTO_GRAPH_DX = 0._EB     ! шаг сетки построителя графа; 0 — шаг сетки эвакуации
      RESCUE = .FALSE.
      RESCUE_ORDER = 'NEAREST'
      RESCUE_TRIP_LIMIT = .TRUE.
      RESCUE_T_LOAD = 0.15_EB
      RESCUE_FLOOR_H = 3.0_EB
       DUMP_LINKS = .FALSE.       ! R33: файл CHID_evac_links.csv (MODE=FLOW)
   REWIND(LU_INPUT)
   CALL CHECKREAD('EVPL', LU_INPUT, IOS)
   IF (IOS == 0) THEN
      READ(LU_INPUT, EVPL, END=10, ERR=11, IOSTAT=IOS)
      11 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVPL line')
   ENDIF
   10 REWIND(LU_INPUT)
    IF (DT < 0.05_EB .OR. DT > 0.25_EB) CALL SHUTDOWN('ERROR: EVPL DT must be within [0.05,0.25] s')
    IF (NLOCAL < 0 .OR. NLOCAL > 32) CALL SHUTDOWN('ERROR: EVPL NLOCAL must be within [0,32]')
    IF (PROTOCOL_DT < 0._EB .OR. (PROTOCOL_DT > 0._EB .AND. PROTOCOL_DT < DT)) &
       CALL SHUTDOWN('ERROR: EVPL PROTOCOL_DT must be 0 or at least DT')
    IF (RELAX_LEN < 0._EB .OR. RELAX_LEN > 100._EB) &
       CALL SHUTDOWN('ERROR: EVPL RELAX_LEN must be within [0,100] m')
    EVP_PROTDT = PROTOCOL_DT
    EVP_RELAX = RELAX_LEN
    IF (MIN_HEADROOM <= 0._EB .OR. MIN_HEADROOM > 10._EB) CALL SHUTDOWN('ERROR: EVPL MIN_HEADROOM must be within (0,10] m')
    IF (MAX_STEP_HEIGHT < 0._EB .OR. MAX_STEP_HEIGHT > 1._EB) CALL SHUTDOWN('ERROR: EVPL MAX_STEP_HEIGHT must be within [0,1] m')
    IF (AUTO_GRAPH_DX < 0._EB .OR. (AUTO_GRAPH_DX > 0._EB .AND. (AUTO_GRAPH_DX < 0.05_EB .OR. AUTO_GRAPH_DX > 2._EB))) &
       CALL SHUTDOWN('ERROR: EVPL AUTO_GRAPH_DX must be 0 (evacuation mesh step) or within [0.05,2] m')
    EVP_AUTOGRAPH = AUTO_GRAPH
    EVP_DUMPAUTO = DUMP_AUTO_GRAPH
    EVP_MINHEAD = MIN_HEADROOM
    EVP_MAXSTEP = MAX_STEP_HEIGHT
    EVP_AG_DX = AUTO_GRAPH_DX
   IF (TRIM(RESCUE_ORDER) /= 'NEAREST' .AND. TRIM(RESCUE_ORDER) /= 'RANDOM') &
      CALL SHUTDOWN('ERROR: EVPL RESCUE_ORDER must be NEAREST or RANDOM')
   IF (RESCUE_T_LOAD < 0._EB .OR. RESCUE_T_LOAD > 60._EB) CALL SHUTDOWN('ERROR: EVPL RESCUE_T_LOAD must be within [0,60] min')
   IF (RESCUE_FLOOR_H <= 0._EB .OR. RESCUE_FLOOR_H > 20._EB) CALL SHUTDOWN('ERROR: EVPL RESCUE_FLOOR_H must be within (0,20] m')
   EVP_RESCUE = RESCUE
   EVP_RTRIP = RESCUE_TRIP_LIMIT
   EVP_RTLOAD = RESCUE_T_LOAD
   EVP_RFLOORH = RESCUE_FLOOR_H
    EVP_DUMPLINKS = DUMP_LINKS
   IF (TRIM(RESCUE_ORDER) == 'RANDOM') EVP_RORDER = 1
   ! Таблица П2.10: этаж 1..15 -> 20,11,8,5,5,3,3,2,2,2,2,2,1,1,1; выше 15 — 1
   EVP_TRIPLIM = 1
   EVP_TRIPLIM(1:15) = (/ 20, 11, 8, 5, 5, 3, 3, 2, 2, 2, 2, 2, 1, 1, 1 /)
   EVP_SEED = SEED
   EVP_SIGMA_V0 = SIGMA_V0
   EVP_NLOCAL = NLOCAL
     SELECT CASE (TRIM(MODE))
     CASE ('FIXED')
        EVP_MODE = 0
     CASE ('WANDER')
        EVP_MODE = 1
      CASE ('FLOW')
         EVP_MODE = 2
         EVP_FLOW = .TRUE.
     CASE DEFAULT
        CALL SHUTDOWN('ERROR: EVPL MODE must be FIXED, WANDER or FLOW')
     END SELECT
     ! Пакетный стохастический режим (этап 6, решение 15): в WANDER по
     ! умолчанию нормативная серия 100 прогонов (П8); в FIXED серия
     ! невозможна — детерминированный одиночный прогон оценке по квантилю
     ! не подлежит
     IF (RUNS < 0) THEN
        IF (EVP_MODE == 1) THEN
           RUNS = 100
        ELSE
           RUNS = 1
        ENDIF
     ENDIF
     IF (RUNS < 1 .OR. RUNS > EVP_RUNSMAX) CALL SHUTDOWN('ERROR: EVPL RUNS must be within [1,100000]')
     IF (PROB <= 0._EB .OR. PROB > 1._EB) CALL SHUTDOWN('ERROR: EVPL PROB must be within (0,1]')
     IF (RUNS > 1 .AND. EVP_MODE == 0) &
        CALL SHUTDOWN('ERROR: EVPL RUNS>1 requires MODE=WANDER (single deterministic run is not subject to quantile estimate)')
     EVP_RUNS = RUNS
     EVP_PROB = PROB
    IF (EVP_FLOW) THEN
       IF (RUNS > 1) CALL SHUTDOWN('ERROR: EVPL MODE=FLOW is deterministic, RUNS must be 1')
       IF (RESCUE) CALL SHUTDOWN('ERROR: EVPL MODE=FLOW does not support RESCUE')
    ENDIF
   ALLOCATE(EVP_TSAMP(EVP_RUNS)); ALLOCATE(EVP_TSORT(EVP_RUNS))
   ALLOCATE(EVP_TSAMPR(EVP_RUNS)); EVP_TSAMPR = -1._EB
     EVP_TSAMP = -1._EB
    EVP_DT = DT
   ! Часы эвакуации: единый постоянный шаг; предфаза старого движка отключена
   EVAC_DT_FLOWFIELD = EVP_DT
   EVAC_DT_STEADY_STATE = EVP_DT
   EVAC_TIME_ITERATIONS = 0

   ! Подсчёт групп
   CALL EVP_SCAN_GROUP('EVSG', NSG)
   CALL EVP_SCAN_GROUP('EVST', NST)
   CALL EVP_SCAN_GROUP('EVRP', NRP)
   CALL EVP_SCAN_GROUP('EVEX', NEX)
   CALL EVP_SCAN_GROUP('EVHR', NHR)
   CALL EVP_SCAN_GROUP('EVES', NES)
   CALL EVP_SCAN_GROUP('EVIM', NIM)
   CALL EVP_SCAN_GROUP('EVPS', NPR)
   EVP_NUSER = NSG + NST + NRP + NES
    IF (EVP_FLOW .AND. NES > 0) CALL SHUTDOWN('ERROR: EVPL MODE=FLOW does not support &EVES escalators')
   IF (EVP_NUSER < 1 .AND. .NOT. EVP_AUTOGRAPH) &
      CALL SHUTDOWN('ERROR: EVAC+ requires at least one &EVSG, &EVST, &EVRP or &EVES segment (or &EVPL AUTO_GRAPH=.TRUE.)')
   IF (NEX < 1) CALL SHUTDOWN('ERROR: EVAC+ requires at least one &EVEX exit')
   EVP_NHR = NHR
   IF ((NIM > 0 .OR. NPR > 0) .AND. .NOT. EVP_RESCUE) &
      CALL SHUTDOWN('ERROR: &EVIM/&EVPS groups require &EVPL RESCUE=.TRUE.')
   IF (EVP_RESCUE .AND. NIM == 0 .AND. NPR == 0) &
      WRITE(LU_ERR,'(A)') 'WARNING: &EVPL RESCUE=.TRUE. without &EVIM/&EVPS groups - no rescue is modelled'
   IF (NIM > 0 .AND. NPR == 0) &
      CALL SHUTDOWN('ERROR: EVAC+ RESCUE: immobile people (&EVIM) present but no staff pairs (&EVPS)')
   IF (NES > 0) THEN
      ALLOCATE(SG_VBELT(EVP_NSGTOT)); ALLOCATE(SG_WFRAC(EVP_NSGTOT)); ALLOCATE(SG_OCC(EVP_NSGTOT)); ALLOCATE(SG_EDIR(EVP_NSGTOT))
   ENDIF
   ! Автопостроение графа (R29z9a): карта проходимости из воксельной геометрии
   ! сетки эвакуации и построитель evac_pathfinder; ручные &EVSG сохраняются
   EVP_NAUTO = 0
   IF (EVP_AUTOGRAPH) CALL EVP_AUTO_BUILD(NEX, NHR, EVP_NAUTO)
   EVP_NSG = EVP_NUSER + EVP_NAUTO
   EVP_NEX = NEX
   EVP_NSGTOT = EVP_NSG + NEX

   ALLOCATE(SG_ID(EVP_NSGTOT))
   ALLOCATE(SG_X1(EVP_NSGTOT)); ALLOCATE(SG_Y1(EVP_NSGTOT))
   ALLOCATE(SG_X2(EVP_NSGTOT)); ALLOCATE(SG_Y2(EVP_NSGTOT))
   ALLOCATE(SG_Z(EVP_NSGTOT)); ALLOCATE(SG_Z2(EVP_NSGTOT)); ALLOCATE(SG_B(EVP_NSGTOT)); ALLOCATE(SG_LEN(EVP_NSGTOT))
   ALLOCATE(SG_KIND(EVP_NSGTOT)); ALLOCATE(SG_NXT(EVP_NSGTOT,2))
   ALLOCATE(SG_LSTART(EVP_NSGTOT)); ALLOCATE(SG_NLINK(EVP_NSGTOT))
   ALLOCATE(SG_NPRE(EVP_NSGTOT)); ALLOCATE(SG_PRE(EVP_NSGTOT,EVP_MAXPRE))
   ALLOCATE(EVP_NEXTTXT(2,EVP_NSGTOT))
    ALLOCATE(EX_ID(EVP_NEX)); ALLOCATE(EX_SG(EVP_NEX)); ALLOCATE(EX_CNT(EVP_NEX)); ALLOCATE(EX_TLAST(EVP_NEX))
    ALLOCATE(EX_IONLY(EVP_NEX))
   IF (EVP_NHR > 0) THEN
      ALLOCATE(HR_ID(EVP_NHR)); ALLOCATE(HR_CLS(EVP_NHR)); ALLOCATE(HR_EXITID(EVP_NHR))
      ALLOCATE(HR_X1(EVP_NHR)); ALLOCATE(HR_X2(EVP_NHR)); ALLOCATE(HR_Y1(EVP_NHR)); ALLOCATE(HR_Y2(EVP_NHR))
   ALLOCATE(HR_Z1(EVP_NHR)); ALLOCATE(HR_Z2(EVP_NHR))
      ALLOCATE(HR_TPRE(EVP_NHR)); ALLOCATE(HR_N(EVP_NHR)); ALLOCATE(HR_IC(EVP_NHR))
      ALLOCATE(HR_IX(EVP_NHR)); ALLOCATE(HR_ISTATE(EVP_NHR))
       ALLOCATE(HR_SPD(EVP_NHR))
   ENDIF
    SG_ID = 'null'; SG_KIND = 0; SG_NXT = 0; SG_LSTART = 0; SG_NLINK = 0; SG_NPRE = 0
    EVP_NEXTTXT = 'null'; EX_CNT = 0; EX_TLAST = -1._EB; EX_IONLY = .FALSE.

    CALL EVP_BUILD_CLASSES
    CALL EVP_READ_EVSG
    CALL EVP_READ_EVST
    CALL EVP_READ_EVES
    CALL EVP_READ_EVEX
    CALL EVP_READ_EVHR
    CALL EVP_READ_EVCP
    CALL EVP_READ_EVFLOW   ! R33: кривые MODE=FLOW (читается только при MODE=FLOW)
    CALL EVP_READ_EVIM
    CALL EVP_READ_EVPS
    CALL EVP_RESOLVE_CLASSES
     ! СКО скоростей свободного движения (П8.3): нормативные значения в Методике
     ! отсутствуют. &EVPL/&EVCP SIGMA_V0 — абсолютное значение, м/мин. В
     ! стохастическом режиме (MODE=WANDER) без явного задания SIGMA_V0
     ! применяется коэффициент вариации Cv = sigma(V0)/V0 (разд. 10 п. 7
     ! модели): 0.15 для групп М0, 0.20 для МГН (М1-М4)
      IF (EVP_SIGMA_V0 > 0._EB) THEN
         DO N = 1, EVP_NCLSUSED
            WHERE (CLS(N)%SIG == 0._EB .AND. N <= EVP_NCLASS_H) CLS(N)%SIG = EVP_SIGMA_V0
         ENDDO
      ELSEIF (EVP_MODE == 1) THEN
         DO N = 1, EVP_NCLSUSED
            CV = 0.15_EB
            IF (N >= 8) CV = 0.20_EB
            WHERE (CLS(N)%SIG == 0._EB .AND. CLS(N)%V0 > 0._EB .AND. N <= EVP_NCLASS_H) CLS(N)%SIG = CV*CLS(N)%V0
         ENDDO
      ENDIF
    IF (EVP_AUTOGRAPH) CALL EVP_AUTO_FILL(EVP_NUSER, NEX, NHR)
    CALL EVP_RESOLVE_NEXT
    REWIND(LU_INPUT)

   ! Ёмкость агентов: суммарная численность источников + запас
   NTOT = 0
   DO N = 1, EVP_NHR
      NTOT = NTOT + HR_N(N)
   ENDDO
   EVP_NAGMAX = NTOT + 2*EVP_NPAIR + EVP_NIMM + 16

END SUBROUTINE READ_EVAC_PLUS


! ---------------------------------------------------------------------------
! Проверка входного файла и инициализация общих переменных эвакуации.
! Вызывается из read.f90 на месте READ_EVAC унаследованного модуля FDS+Evac,
! удалённого из сборки (R29z9): устаревшие группы ввода (&EXIT, &DOOR, &ENTR,
! &CORR, &STRS, &EVAC, &EVHO, &EVSS, &PERS, &EDEV) отвергаются с диагностикой,
! сетка EVACUATION=.TRUE. без EVAC_PLUS=.TRUE. отвергается, для EVAC+
! заполняются общие переменные заголовка EVA5 (N_EVAC, EVAC_CLASS_NAME,
! EVAC_CLASS_RGB, EVAC_N_QUANTITIES, EVAC_AVATAR_*), часы EVAC_DT, EVAC_CLOCK
! и признак I_EVAC по логике READ_EVAC (биты 0..4, бит 2 «читать EFF» всегда 0)
! ---------------------------------------------------------------------------
SUBROUTINE EVAC_PLUS_READ_INIT
   INTEGER :: N, NCOUNT
   CHARACTER(4), PARAMETER, DIMENSION(10) :: LEGACY = &
      (/ 'EXIT','DOOR','ENTR','CORR','STRS','EVAC','EVHO','EVSS','PERS','EDEV' /)

   ! Устаревшие группы FDS+Evac не поддерживаются ни в каком режиме
   DO N = 1, SIZE(LEGACY)
      CALL EVP_SCAN_LEGACY(LEGACY(N), NCOUNT)
      IF (NCOUNT > 0) THEN
         WRITE(LU_ERR,'(A,A,A)') 'ERROR: group &',TRIM(LEGACY(N)),' is not supported.'
         WRITE(LU_ERR,'(A)') '       The legacy FDS+Evac module is removed from FDS EXCESSIVE+.'
         WRITE(LU_ERR,'(A)') '       Use EVAC+ groups &EVPL, &EVHR, &EVSG, &EVEX, &EVCP with &MISC EVAC_PLUS=.TRUE.'
         CALL SHUTDOWN('ERROR: legacy FDS+Evac input group found, the module is removed')
      ENDIF
   ENDDO

   ! Сетка эвакуации без EVAC+ не поддерживается
   IF (ANY(EVACUATION_ONLY) .AND. .NOT. EVAC_PLUS) THEN
      WRITE(LU_ERR,'(A)') 'ERROR: &MESH EVACUATION=.TRUE. requires &MISC EVAC_PLUS=.TRUE.'
      WRITE(LU_ERR,'(A)') '       The legacy FDS+Evac module is removed from FDS EXCESSIVE+.'
      CALL SHUTDOWN('ERROR: evacuation mesh without EVAC_PLUS=.TRUE.')
   ENDIF

   IF (.NOT. ANY(EVACUATION_GRID)) THEN
      N_EVAC = 0
      IF (MYID==MAX(0,EVAC_PROCESS)) THEN
         IF (ANY(EVACUATION_ONLY)) CALL SHUTDOWN('ERROR: No main evacuation meshes defined.')
      END IF
      RETURN
   END IF

   ! Часы эвакуации (общие переменные cons.f90)
   EVAC_DT = EVAC_DT_FLOWFIELD
   EVAC_CLOCK = T_BEGIN
   ! R29z9b: величины аватара передаются в EVA5 штатным механизмом quantities
   EVAC_N_QUANTITIES = 4

   ! Признак I_EVAC по логике READ_EVAC: бит 4 – сохранять сажу, бит 3 – читать FED,
   ! бит 2 – читать EFF, бит 1 – сохранять FED, бит 0 – сохранять EFF (для EVAC+
   ! файлы EFF/FED не используются, бит 2 никогда не устанавливается)
   IF (.NOT. ALL(EVACUATION_ONLY) ) THEN
      ! Есть пожарные сетки
      I_EVAC = 16*1 + 8*0 + 4*0 + 2*1 + 1*1
      IF (N_REACTIONS == 0) I_EVAC = 16*1 + 8*0 + 4*0 + 2*0 + 1*1
   ELSE
      ! Пожарных сеток нет
      IF (EVACUATION_MC_MODE) THEN
         IF (EVACUATION_DRILL) THEN
            I_EVAC = 16*0 + 8*0 + 4*1 + 2*0 + 1*0
         ELSE
            I_EVAC = 16*0 + 8*1 + 4*1 + 2*0 + 1*0
         END IF
      ELSE
         IF (EVACUATION_DRILL) THEN
            I_EVAC = 16*0 + 8*0 + 4*0 + 2*0 + 1*1
         ELSE
            I_EVAC = 16*0 + 8*1 + 4*0 + 2*0 + 1*1
         END IF
      END IF
   END IF

   ! Заголовок EVA5 (записывается в dump.f90): один класс людей, величин нет
   N_EVAC = 1
   ALLOCATE(EVAC_CLASS_NAME(N_EVAC))
   ALLOCATE(EVAC_CLASS_RGB(3,N_EVAC))
   EVAC_CLASS_NAME(1) = 'Human'
   EVAC_CLASS_RGB(1:3,1) = (/ 39, 64,139/)  ! ROYAL BLUE 4
   EVAC_AVATAR_NCOLOR = 1
   ALLOCATE(EVAC_AVATAR_RGB(3,EVAC_AVATAR_NCOLOR))
   EVAC_AVATAR_RGB = 0
   EVAC_AVATAR_RGB(1:3,1) = (/ 39, 64,139/)

END SUBROUTINE EVAC_PLUS_READ_INIT


! Подсчёт вхождений устаревшей группы NAME4 (точное имя группы) в файле ввода
SUBROUTINE EVP_SCAN_LEGACY(NAME4, NCOUNT)
   CHARACTER(4), INTENT(IN) :: NAME4
   INTEGER, INTENT(OUT) :: NCOUNT
   CHARACTER(4) :: TOK
   CHARACTER(1) :: C
   CHARACTER(1000) :: TEXT
   INTEGER :: IOS, IP, IQ, L
   NCOUNT = 0
   REWIND(LU_INPUT)
   DO
      READ(LU_INPUT,'(A)',END=10) TEXT
      IP = INDEX(TEXT,'&')
      IF (IP > 0) THEN
         IF (INDEX(TEXT(1:IP-1),'!') == 0) THEN   ! не строка-комментарий
            L = 0
            DO IQ = IP+1, LEN_TRIM(TEXT)
               C = TEXT(IQ:IQ)
               IF ((C >= 'A' .AND. C <= 'Z') .OR. (C >= 'a' .AND. C <= 'z') .OR. &
                   (C >= '0' .AND. C <= '9') .OR. C == '_') THEN
                  L = L + 1
                  IF (L <= 4) THEN
                     IF (C >= 'a' .AND. C <= 'z') THEN
                        TOK(L:L) = CHAR(ICHAR(C)-32)
                     ELSE
                        TOK(L:L) = C
                     END IF
                  END IF
               ELSE
                  EXIT
               END IF
            END DO
            IF (L == 4) THEN
               IF (TOK == NAME4) NCOUNT = NCOUNT + 1
            END IF
         END IF
      END IF
   END DO
10 REWIND(LU_INPUT)
END SUBROUTINE EVP_SCAN_LEGACY

! Подсчёт вхождений группы NAME4 в файле ввода
SUBROUTINE EVP_SCAN_GROUP(NAME4, NCOUNT)
   CHARACTER(4), INTENT(IN) :: NAME4
   INTEGER, INTENT(OUT) :: NCOUNT
   INTEGER :: IOS
   NCOUNT = 0
   REWIND(LU_INPUT)
   DO
      CALL CHECKREAD(NAME4, LU_INPUT, IOS)
      IF (IOS == 1) EXIT
      NCOUNT = NCOUNT + 1
      READ(LU_INPUT, *, END=10)
   ENDDO
10 REWIND(LU_INPUT)
END SUBROUTINE EVP_SCAN_GROUP


! ---------------------------------------------------------------------------
! Автопостроение графа эвакуации (AUTO_GRAPH, очередь 1: одна горизонтальная
! поверхность — отметка z0 сетки эвакуации). Карта проходимости строится по списку
! препятствий OBSTRUCTION (заполнен в READ_OBST; разметка SOLID сеток выполняется
! позже, при инициализации): столбец проходим, если ни одно препятствие не занимает
! точку пола и свободный напор над полом не менее MIN_HEADROOM. Построитель
! evac_pathfinder (C++17) вызывается дважды: запрос ёмкости и заполнение. Результат
! хранится до EVP_AUTO_FILL.
! ---------------------------------------------------------------------------
SUBROUTINE EVP_AUTO_PRESCAN(NEX, NHR)
   ! Геометрия выходов (&EVEX) и источников (&EVHR) до распределения массивов
   INTEGER, INTENT(IN) :: NEX, NHR
   REAL(EB) :: XB(6), WIDTH, T_PRE, SPEED_FACTOR
   CHARACTER(60) :: ID, EXIT_ID
   CHARACTER(30) :: CLASS
   LOGICAL :: COUNT_ONLY
   INTEGER :: IOS, K, N
   NAMELIST /EVEX/ ID, XB, WIDTH, COUNT_ONLY
   NAMELIST /EVHR/ ID, XB, N, CLASS, T_PRE, EXIT_ID, SPEED_FACTOR

   ALLOCATE(EVP_AG_EXXY(2*MAX(NEX,1)))
   REWIND(LU_INPUT)
   K = 0
   DO
      CALL CHECKREAD('EVEX', LU_INPUT, IOS)
      IF (IOS == 1) EXIT
      ID = 'null'; XB = 0._EB; WIDTH = 1.0_EB; COUNT_ONLY = .FALSE.
      READ(LU_INPUT, EVEX, END=10, ERR=21, IOSTAT=IOS)
      21 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVEX line')
      K = K + 1
      CALL CHECK_XB(XB)
      EVP_AG_EXXY(2*K-1) = REAL(0.5_EB*(XB(1)+XB(2)),C_DOUBLE)
      EVP_AG_EXXY(2*K)   = REAL(0.5_EB*(XB(3)+XB(4)),C_DOUBLE)
   ENDDO
10 CONTINUE
   REWIND(LU_INPUT)
   ALLOCATE(EVP_AG_SRCXY(4*MAX(NHR,1)))
   ALLOCATE(EVP_AG_SRCID(MAX(NHR,1)))
   K = 0
   DO
      CALL CHECKREAD('EVHR', LU_INPUT, IOS)
      IF (IOS == 1) EXIT
      ID = 'null'; XB = 0._EB; N = 0; CLASS = 'M0-3'; T_PRE = 0._EB; EXIT_ID = 'null'; SPEED_FACTOR = 1.0_EB
      READ(LU_INPUT, EVHR, END=20, ERR=22, IOSTAT=IOS)
      22 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVHR line')
      K = K + 1
      CALL CHECK_XB(XB)
      EVP_AG_SRCXY(4*K-3) = REAL(XB(1),C_DOUBLE); EVP_AG_SRCXY(4*K-2) = REAL(XB(2),C_DOUBLE)
      EVP_AG_SRCXY(4*K-1) = REAL(XB(3),C_DOUBLE); EVP_AG_SRCXY(4*K)   = REAL(XB(4),C_DOUBLE)
      EVP_AG_SRCID(K) = TRIM(ID)
   ENDDO
20 CONTINUE
   REWIND(LU_INPUT)
END SUBROUTINE EVP_AUTO_PRESCAN


SUBROUTINE EVP_AUTO_BUILD(NEX, NHR, NAUTO)
   ! Карта проходимости из геометрии препятствий и вызов построителя
   INTEGER, INTENT(IN) :: NEX, NHR
   INTEGER, INTENT(OUT) :: NAUTO
   TYPE (MESH_TYPE), POINTER :: M => NULL()
   TYPE (OBSTRUCTION_TYPE), POINTER :: OB => NULL()
   INTEGER :: NM, I, J, K, IO, NFREE, NX, NY, I1, I2, J1, J2
   REAL(EB) :: DDX, DDY, GX0, GY0, WX, WY, ZF, SX, SY
   REAL(EB) :: OX1, OX2, OY1, OY2, OZ1, OZ2
   REAL(EB), ALLOCATABLE :: HEADM(:,:)
   INTEGER(C_INT) :: C_NSEG, C_CODE, C_IDX, C_MAX
   REAL(C_DOUBLE), TARGET :: C_DSEG(8), C_DXY(2)
   INTEGER(C_INT), TARGET :: C_DN1(2), C_DN2(2)
   REAL(C_DOUBLE) :: C_XY(2)
   REAL(EB), PARAMETER :: EPSG = 1.E-6_EB

   NAUTO = 0
   NM = 0
   DO K = 1, NMESHES
      IF (EVACUATION_ONLY(K) .AND. EVACUATION_GRID(K)) THEN
         NM = K; EXIT
      ENDIF
   ENDDO
   IF (NM == 0) CALL SHUTDOWN('ERROR: AUTO_GRAPH: no evacuation mesh (EVACUATION=.TRUE., EVAC_HUMANS=.TRUE.)')
   M => MESHES(NM)
   IF (.NOT. ASSOCIATED(M%OBSTRUCTION)) CALL SHUTDOWN('ERROR: AUTO_GRAPH: obstruction list of the evacuation mesh is not available')
   IF (M%IBAR < 2 .OR. M%JBAR < 2) CALL SHUTDOWN('ERROR: AUTO_GRAPH: evacuation mesh must have at least 2 cells in x and y')

   ! Сетка построителя: по умолчанию — сетка эвакуации (её шаг задаёт пользователь,
   ! по умолчанию рекомендован шаг пожарной сетки); AUTO_GRAPH_DX > 0 — свой шаг
   GX0 = MIN(M%X(0),M%X(M%IBAR)); WX = ABS(M%X(M%IBAR) - M%X(0))
   GY0 = MIN(M%Y(0),M%Y(M%JBAR)); WY = ABS(M%Y(M%JBAR) - M%Y(0))
   IF (EVP_AG_DX > 0._EB) THEN
      NX = MAX(2,NINT(WX/EVP_AG_DX)); NY = MAX(2,NINT(WY/EVP_AG_DX))
      DDX = WX/REAL(NX,EB); DDY = WY/REAL(NY,EB)
   ELSE
      DDX = M%X(1) - M%X(0)
      DDY = M%Y(1) - M%Y(0)
      IF (ANY(ABS((M%X(1:M%IBAR) - M%X(0:M%IBAR-1)) - DDX) > EPSG) .OR. &
          ANY(ABS((M%Y(1:M%JBAR) - M%Y(0:M%JBAR-1)) - DDY) > EPSG)) &
         CALL SHUTDOWN('ERROR: AUTO_GRAPH: evacuation mesh must be uniform in x and y (or set AUTO_GRAPH_DX)')
      NX = M%IBAR; NY = M%JBAR
   ENDIF
   ZF = M%Z(0)   ! отметка пола (одна поверхность, очередь 1)

   CALL EVP_AUTO_PRESCAN(NEX, NHR)

   ! Карта проходимости: HEADM(i,j) — свободный напор над полом в столбце (меньше нуля,
   ! если препятствие занимает точку пола). Препятствие ниже пола или с напором не ниже
   ! MIN_HEADROOM над полом не учитывается. Тонкое (тоньше шага) препятствие занимает
   ! клетку с его центром (как FDS размещает тонкие OBST), иначе — все перекрываемые клетки.
   ! Список препятствий — сетки эвакуации (READ_OBST обрезал их по её XB и применил HOLE);
   ! поэтому сетка эвакуации должна охватывать по высоте весь этаж (например, z = 0..3 м),
   ! иначе препятствия выше неё в проверке напора не участвуют.
   ALLOCATE(HEADM(NX,NY))
   HEADM = HUGE(1._EB)
   DO IO = 1, M%N_OBST
      OB => M%OBSTRUCTION(IO)
      OX1 = MIN(OB%X1,OB%X2); OX2 = MAX(OB%X1,OB%X2)
      OY1 = MIN(OB%Y1,OB%Y2); OY2 = MAX(OB%Y1,OB%Y2)
      OZ1 = MIN(OB%Z1,OB%Z2); OZ2 = MAX(OB%Z1,OB%Z2)
      IF (OZ2 <= ZF + EPSG) CYCLE                              ! целиком ниже пола
      IF (OZ1 - ZF >= EVP_MINHEAD - EPSG) CYCLE                ! напор под препятствием достаточен
      ! R32b: широкая стена блокирует клетки, чьи центры попадают внутрь стены
      ! (проём между стенами не может закрыться затронутыми по краю клетками),
      ! тонкая стена (уже шага) - клетку своей середины, как и раньше
      SX = OX2 - OX1
      I1 = FLOOR((0.5_EB*(OX1+OX2) - GX0)/DDX); I2 = I1
      IF (SX >= DDX - EPSG) THEN
         I1 = CEILING((OX1 - GX0)/DDX + 0.5_EB - EPSG); I2 = FLOOR((OX2 - GX0)/DDX + 0.5_EB + EPSG)
         IF (I2 < I1) THEN
            I1 = FLOOR((0.5_EB*(OX1+OX2) - GX0)/DDX); I2 = I1
         ENDIF
      ENDIF
      SY = OY2 - OY1
      J1 = FLOOR((0.5_EB*(OY1+OY2) - GY0)/DDY); J2 = J1
      IF (SY >= DDY - EPSG) THEN
         J1 = CEILING((OY1 - GY0)/DDY + 0.5_EB - EPSG); J2 = FLOOR((OY2 - GY0)/DDY + 0.5_EB + EPSG)
         IF (J2 < J1) THEN
            J1 = FLOOR((0.5_EB*(OY1+OY2) - GY0)/DDY); J2 = J1
         ENDIF
      ENDIF
      I1 = MAX(0,MIN(NX-1,I1)); I2 = MAX(0,MIN(NX-1,I2))
      J1 = MAX(0,MIN(NY-1,J1)); J2 = MAX(0,MIN(NY-1,J2))
      DO J = J1, J2
         DO I = I1, I2
            HEADM(I+1,J+1) = MIN(HEADM(I+1,J+1), OZ1 - ZF)
         ENDDO
      ENDDO
   ENDDO
   EVP_AG_NX = NX; EVP_AG_NY = NY
   ALLOCATE(EVP_AG_PASS(NX*NY))
   EVP_AG_PASS = 0_C_SIGNED_CHAR
   NFREE = 0
   DO J = 1, NY
      DO I = 1, NX
         IF (HEADM(I,J) >= EVP_MINHEAD - EPSG) THEN
            EVP_AG_PASS(I + (J-1)*NX) = 1_C_SIGNED_CHAR
            NFREE = NFREE + 1
         ENDIF
      ENDDO
   ENDDO
   DEALLOCATE(HEADM)
   IF (NFREE == 0) THEN
      WRITE(MESSAGE,'(A)') 'ERROR: AUTO_GRAPH: no walkable cells: no column has MIN_HEADROOM of free space above the floor'
      CALL SHUTDOWN(MESSAGE)
   ENDIF
   EVP_AG_ZF = ZF
   IF (MYID == 0) WRITE(LU_OUTPUT,'(A,I6,A,I5,A,I5,A,F7.3,A,F7.3,A,F6.2,A)') &
      ' EVAC+ AUTO_GRAPH: walkable cells ',NFREE,' on a ',NX,' x ',NY,' grid, step ',DDX,' x ',DDY, &
      ' m, floor z = ',EVP_AG_ZF,' m (queue 1: one walkable surface)'

   ! Первый вызов: запрос ёмкости
   C_MAX = 0_C_INT
   ALLOCATE(EVP_AG_SRC(MAX(NHR,1)))
   CALL evpf_build_graph(INT(NX,C_INT), INT(NY,C_INT), REAL(GX0,C_DOUBLE), REAL(GY0,C_DOUBLE), &
        REAL(DDX,C_DOUBLE), REAL(DDY,C_DOUBLE), REAL(EVP_AG_ZF,C_DOUBLE), EVP_AG_PASS, &
        INT(NHR,C_INT), EVP_AG_SRCXY, INT(NEX,C_INT), EVP_AG_EXXY, &
        REAL(EVP_AG_DOORW,C_DOUBLE), REAL(EVP_AG_DOORL,C_DOUBLE), REAL(EVP_AG_SEGLEN,C_DOUBLE), REAL(EVP_AG_WQ,C_DOUBLE), &
        REAL(EVP_AG_MINB,C_DOUBLE), REAL(EVP_AG_WTOL,C_DOUBLE), &
        C_MAX, C_NSEG, C_DSEG, C_DN1, C_DN2, EVP_AG_SRC, C_CODE, C_IDX, C_DXY)
   IF (C_CODE == 6_C_INT) THEN
      ALLOCATE(EVP_AG_SEG(8,C_NSEG)); ALLOCATE(EVP_AG_N1(C_NSEG)); ALLOCATE(EVP_AG_N2(C_NSEG))
      CALL evpf_build_graph(INT(NX,C_INT), INT(NY,C_INT), REAL(GX0,C_DOUBLE), REAL(GY0,C_DOUBLE), &
           REAL(DDX,C_DOUBLE), REAL(DDY,C_DOUBLE), REAL(EVP_AG_ZF,C_DOUBLE), EVP_AG_PASS, &
           INT(NHR,C_INT), EVP_AG_SRCXY, INT(NEX,C_INT), EVP_AG_EXXY, &
           REAL(EVP_AG_DOORW,C_DOUBLE), REAL(EVP_AG_DOORL,C_DOUBLE), REAL(EVP_AG_SEGLEN,C_DOUBLE), REAL(EVP_AG_WQ,C_DOUBLE), &
           REAL(EVP_AG_MINB,C_DOUBLE), REAL(EVP_AG_WTOL,C_DOUBLE), &
           C_NSEG, C_NSEG, EVP_AG_SEG, EVP_AG_N1, EVP_AG_N2, EVP_AG_SRC, C_CODE, C_IDX, C_XY)
      C_DXY = C_XY   ! diagnostics of the second call (the first call filled C_DXY already)
   ELSEIF (C_CODE == 0_C_INT) THEN
      WRITE(MESSAGE,'(A,I6,A,I5,A,I5,A)') 'ERROR: AUTO_GRAPH: builder returned no segments: walkable cells ',NFREE,', grid ',NX,' x ',NY,' (diagnostics: MIN_HEADROOM, thin walls, closed rooms)'
      CALL SHUTDOWN(MESSAGE)
   ENDIF
   IF (C_CODE /= 0_C_INT) THEN
      SELECT CASE (C_CODE)
      CASE (3_C_INT, 5_C_INT)
         WRITE(MESSAGE,'(A,A,A,I0,A,F9.2,A,F9.2)') 'ERROR: AUTO_GRAPH: source ',TRIM(EVP_AG_SRCID(MAX(1,C_IDX))), &
            ' (#',C_IDX,') has no walkable route to any exit, point x=',REAL(C_DXY(1),EB),' m, y=',REAL(C_DXY(2),EB)
      CASE (4_C_INT)
         WRITE(MESSAGE,'(A,I0,A,F9.2,A,F9.2)') 'ERROR: AUTO_GRAPH: exit #',C_IDX, &
            ' is unreachable (no walkable route from any source), point x=',REAL(C_DXY(1),EB),' m, y=',REAL(C_DXY(2),EB)
      CASE (2_C_INT)
         WRITE(MESSAGE,'(A)') 'ERROR: AUTO_GRAPH: no walkable cells'
      CASE (7_C_INT)
         WRITE(MESSAGE,'(A)') 'ERROR: AUTO_GRAPH: internal builder error'
      CASE DEFAULT
         WRITE(MESSAGE,'(A,I0)') 'ERROR: AUTO_GRAPH: builder error code ',C_CODE
      END SELECT
      CALL SHUTDOWN(MESSAGE)
   ENDIF
   NAUTO = C_NSEG
   IF (MYID == 0) WRITE(LU_OUTPUT,'(A,I6,A,I6,A,I6,A,I6)') ' EVAC+ AUTO_GRAPH: segments built ',NAUTO, &
      ' from ',NFREE,' walkable cells; exits ',NEX,', sources ',NHR
   DEALLOCATE(EVP_AG_PASS)
END SUBROUTINE EVP_AUTO_BUILD


SUBROUTINE EVP_AUTO_FILL(NSG, NEX, NHR)
   ! Перенос построенных участков в штатные структуры (сегменты NSG+1..NSG+NAUTO)
   ! и при DUMP_AUTO_GRAPH выгрузка графа в CHID_evac_auto.fds
   INTEGER, INTENT(IN) :: NSG, NEX, NHR
   INTEGER :: S, A, K, T, KD, NDX, LU, IOS
   REAL(EB) :: X1, X2, Y1, Y2, W, ZZ, LN
   CHARACTER(30) :: KNAME, N1T, N2T
   CHARACTER(4) :: GNAME
   CHARACTER(80) :: FNAME

   IF (EVP_NAUTO <= 0) RETURN
   DO A = 1, EVP_NAUTO
      S = NSG + A
      WRITE(SG_ID(S),'(A,I4.4)') 'AG_',A
      DO T = 1, NSG
         IF (TRIM(SG_ID(T)) == TRIM(SG_ID(S))) THEN
            WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVSG duplicate ID: ',TRIM(SG_ID(S)),' (AUTO_GRAPH)'
            CALL SHUTDOWN(MESSAGE)
         ENDIF
      ENDDO
      SG_X1(S) = REAL(EVP_AG_SEG(1,A),EB); SG_Y1(S) = REAL(EVP_AG_SEG(2,A),EB)
      SG_X2(S) = REAL(EVP_AG_SEG(3,A),EB); SG_Y2(S) = REAL(EVP_AG_SEG(4,A),EB)
      SG_Z(S)  = REAL(EVP_AG_SEG(5,A),EB)
      SG_Z2(S) = REAL(EVP_AG_SEG(5,A),EB)
      SG_B(S)  = REAL(EVP_AG_SEG(6,A),EB)
      KD = NINT(EVP_AG_SEG(7,A))
      IF (KD < 1 .OR. KD > 6) CALL SHUTDOWN('ERROR: AUTO_GRAPH: builder returned unknown path kind')
      SG_KIND(S) = KD
      SG_LEN(S) = REAL(EVP_AG_SEG(8,A),EB)
      IF (SG_B(S) < EVP_AG_MINB) THEN
         WRITE(MESSAGE,'(A,A,A,F6.2,A,F8.2,A,F8.2)') 'ERROR: AUTO_GRAPH segment ',TRIM(SG_ID(S)), &
            ': measured width below 0.7 m: ',SG_B(S),' m at x=',SG_X1(S),' m, y=',SG_Y1(S)
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      IF (KD /= 2 .AND. SG_LEN(S) < 0.05_EB) THEN
         WRITE(MESSAGE,'(A,A,A,F6.3)') 'ERROR: AUTO_GRAPH segment ',TRIM(SG_ID(S)), &
            ': non-DOOR segment shorter than 0.05 m: ',SG_LEN(S)
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      T = EVP_AG_N1(A)
      IF (T > 0) THEN
         WRITE(N1T,'(A,I4.4)') 'AG_',T
      ELSEIF (T < 0) THEN
         N1T = TRIM(EX_ID(-T))
      ELSE
         N1T = 'null'
      ENDIF
      T = EVP_AG_N2(A)
      IF (T > 0) THEN
         WRITE(N2T,'(A,I4.4)') 'AG_',T
      ELSEIF (T < 0) THEN
         N2T = TRIM(EX_ID(-T))
      ELSE
         N2T = 'null'
      ENDIF
      IF (N1T == 'null') THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: AUTO_GRAPH segment ',TRIM(SG_ID(S)),': dead end (no NEXT)'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      EVP_NEXTTXT(1,S) = TRIM(N1T)
      EVP_NEXTTXT(2,S) = TRIM(N2T)
   ENDDO

   IF (.NOT. EVP_DUMPAUTO) RETURN
   IF (MYID /= 0) RETURN
   ! на этапе ввода FILE_COUNTER ещё не выделен (INITIALIZE_GLOBAL_DUMPS), поэтому NEWUNIT
   OPEN(NEWUNIT=LU, FILE=TRIM(CHID)//'_evac_auto.fds', FORM='FORMATTED', STATUS='REPLACE', IOSTAT=IOS)
   IF (IOS /= 0) RETURN
   WRITE(LU,'(A)') "! EVAC+ AUTO_GRAPH dump: graph built from the mesh geometry (R29z9a)."
   WRITE(LU,'(A)') "! Manual &EVSG segments are followed by the generated ones (ID 'AG_nnnn')."
   DO S = 1, NSG + EVP_NAUTO
      CALL EVP_KIND_NAME(SG_KIND(S), KNAME)
      IF (SG_KIND(S) >= 3 .AND. SG_KIND(S) <= 6) THEN
         ! лестница/пандус (R29z9b) выгружаются как &EVST/&EVRP: XB в порядке осей,
         ! направление движения x1 -> x2 сохраняется (без сортировки)
         IF (SG_KIND(S) <= 4) THEN
            GNAME = 'EVST'
         ELSE
            GNAME = 'EVRP'
         ENDIF
         IF (TRIM(EVP_NEXTTXT(2,S)) == 'null') THEN
            ! R32b: координаты выгружаются с точностью 1 мкм, чтобы выгруженный граф, прочитанный
      ! как ручной, воспроизводил расчёт автопостроенного графа
      WRITE(LU,'(A,A,A,F12.6,A,F12.6,A,F12.6,A,F12.6,A,F12.6,A,F12.6,A,F6.2,A,A,A)') &
               "&",GNAME," ID='",TRIM(SG_ID(S)),"', XB=",SG_X1(S),",",SG_X2(S),",",SG_Y1(S),",",SG_Y2(S),",",SG_Z(S),",",SG_Z2(S), &
               ", WIDTH=",SG_B(S),", NEXT='",TRIM(EVP_NEXTTXT(1,S)),"' /"
         ELSE
            WRITE(LU,'(A,A,A,F12.6,A,F12.6,A,F12.6,A,F12.6,A,F12.6,A,F12.6,A,F6.2,A,A,A,A,A)') &
               "&",GNAME," ID='",TRIM(SG_ID(S)),"', XB=",SG_X1(S),",",SG_X2(S),",",SG_Y1(S),",",SG_Y2(S),",",SG_Z(S),",",SG_Z2(S), &
               ", WIDTH=",SG_B(S),", NEXT='",TRIM(EVP_NEXTTXT(1,S)),"','",TRIM(EVP_NEXTTXT(2,S)),"' /"
         ENDIF
         CYCLE
      ENDIF
      X1 = SG_X1(S); X2 = SG_X2(S)   ! R32b: направление x1 -> x2 сохраняется в выгрузке
      Y1 = SG_Y1(S); Y2 = SG_Y2(S)
      IF (TRIM(EVP_NEXTTXT(2,S)) == 'null') THEN
         WRITE(LU,'(A,A,A,F12.6,A,F12.6,A,F12.6,A,F12.6,A,F6.3,A,F6.2,A,A,A,A,A)') &
            "&EVSG ID='",TRIM(SG_ID(S)),"', XB=",X1,",",X2,",",Y1,",",Y2,",",SG_Z(S), &
            ", WIDTH=",SG_B(S),", KIND='",TRIM(KNAME),"', NEXT='",TRIM(EVP_NEXTTXT(1,S)),"' /"
      ELSE
         WRITE(LU,'(A,A,A,F12.6,A,F12.6,A,F12.6,A,F12.6,A,F6.3,A,F6.2,A,A,A,A,A,A,A,A)') &
            "&EVSG ID='",TRIM(SG_ID(S)),"', XB=",X1,",",X2,",",Y1,",",Y2,",",SG_Z(S), &
            ", WIDTH=",SG_B(S),", KIND='",TRIM(KNAME),"', NEXT='",TRIM(EVP_NEXTTXT(1,S)), &
            "','",TRIM(EVP_NEXTTXT(2,S)),"' /"
      ENDIF
   ENDDO
   DO K = 1, NEX
      S = NSG + EVP_NAUTO + K
      X1 = MIN(SG_X1(S),SG_X2(S)); X2 = MAX(SG_X1(S),SG_X2(S))
      Y1 = MIN(SG_Y1(S),SG_Y2(S)); Y2 = MAX(SG_Y1(S),SG_Y2(S))
      IF (ABS(X2-X1) < 1.E-9_EB) X2 = X1
      IF (ABS(Y2-Y1) < 1.E-9_EB) Y2 = Y1
      WRITE(LU,'(A,A,A,F12.6,A,F12.6,A,F12.6,A,F12.6,A,F6.3,A,F6.2,A)') &
         "&EVEX ID='",TRIM(EX_ID(K)),"', XB=",X1,",",X2,",",Y1,",",Y2,",",SG_Z(S),", WIDTH=",SG_B(S), &
         MERGE(", COUNT_ONLY=.TRUE.", "                   ", EX_IONLY(K))," /"
   ENDDO
   CLOSE(LU)
   WRITE(LU_OUTPUT,'(A,A,A)') ' EVAC+ AUTO_GRAPH: graph dumped to ',TRIM(CHID),'_evac_auto.fds'
END SUBROUTINE EVP_AUTO_FILL


SUBROUTINE EVP_KIND_NAME(KD, KNAME)
   INTEGER, INTENT(IN) :: KD
   CHARACTER(30), INTENT(OUT) :: KNAME
   SELECT CASE (KD)
   CASE (1); KNAME = 'HORIZONTAL'
   CASE (2); KNAME = 'DOOR'
   CASE (3); KNAME = 'STAIR_DOWN'
   CASE (4); KNAME = 'STAIR_UP'
   CASE (5); KNAME = 'RAMP_DOWN'
   CASE (6); KNAME = 'RAMP_UP'
    CASE (8); KNAME = 'ESCALATOR_DOWN'
    CASE (9); KNAME = 'ESCALATOR_UP'
   CASE DEFAULT; KNAME = 'HORIZONTAL'
   END SELECT
END SUBROUTINE EVP_KIND_NAME


SUBROUTINE EVP_READ_EVSG
   REAL(EB) :: XB(6), WIDTH
   CHARACTER(60) :: ID, NEXT(2)
    CHARACTER(30) :: KIND, TYPE
   INTEGER :: IOS, N
    NAMELIST /EVSG/ ID, XB, WIDTH, KIND, TYPE, NEXT

   N = 0
   REWIND(LU_INPUT)
   EVP_SG_LOOP: DO
      CALL CHECKREAD('EVSG', LU_INPUT, IOS)
      IF (IOS == 1) EXIT EVP_SG_LOOP
      ID = 'null'; XB = 0._EB; WIDTH = 1.0_EB; KIND = 'HORIZONTAL'; NEXT = 'null'; TYPE = 'null'
      READ(LU_INPUT, EVSG, END=20, ERR=21, IOSTAT=IOS)
      21 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVSG line')
      N = N + 1
      CALL EVP_CHECK_XB_NS(XB, ID)   ! R32b: направление x1 -> x2 сохраняется (без сортировки)
      SG_ID(N) = TRIM(ID)
      SG_X1(N) = XB(1); SG_Y1(N) = XB(3); SG_X2(N) = XB(2); SG_Y2(N) = XB(4); SG_Z(N) = XB(5); SG_Z2(N) = XB(5)
      SG_B(N) = WIDTH
      SG_KIND(N) = EVP_KIND_INDEX(KIND)
       IF (TRIM(TYPE) /= 'null') THEN   ! R33: TYPE='CORR'|'DOOR'|'STAIR_UP'|'STAIR_DOWN' как синоним KIND
          IF (KIND /= 'HORIZONTAL') CALL SHUTDOWN('ERROR: EVSG: KIND and TYPE must not both be set')
          SG_KIND(N) = EVP_KIND_INDEX(TYPE)
       ENDIF
      IF (SG_KIND(N) >= EVP_KIND_ESCD) CALL SHUTDOWN('ERROR: EVSG: escalator kind must be defined by an &EVES group')
      SG_LEN(N) = SQRT((SG_X2(N)-SG_X1(N))**2 + (SG_Y2(N)-SG_Y1(N))**2)
      IF (WIDTH < 0.7_EB) THEN
         WRITE(MESSAGE,'(A,A,A,F6.2)') 'ERROR: EVSG ',TRIM(ID),': WIDTH below 0.7 m: ',WIDTH
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      IF (SG_KIND(N) /= 2 .AND. SG_LEN(N) < 0.05_EB) THEN
         WRITE(MESSAGE,'(A,A,A,F6.2)') 'ERROR: EVSG ',TRIM(ID),': zero length allowed for DOOR only, length = ',SG_LEN(N)
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      EVP_NEXTTXT(1,N) = TRIM(NEXT(1))
      EVP_NEXTTXT(2,N) = TRIM(NEXT(2))
   ENDDO EVP_SG_LOOP
20 CONTINUE

   ! уникальность ID пользовательских участков (&EVSG/&EVST/&EVRP) проверяется
   ! в EVP_READ_EVST; построенные AG_nnnn проверяются в EVP_AUTO_FILL
   REWIND(LU_INPUT)
END SUBROUTINE EVP_READ_EVSG


! R32b: проверка координат &EVSG без перестановки пар (конечность чисел); направление
! движения x1 -> x2 сохраняется как записано, что позволяет вести участок к выходу,
! расположенному западнее или южнее начала участка
SUBROUTINE EVP_CHECK_XB_NS(XB, ID)
   REAL(EB), INTENT(IN) :: XB(6)
   CHARACTER(60), INTENT(IN) :: ID
   INTEGER :: I
   REAL(EB) :: HUGE_V
   HUGE_V = HUGE(1._EB)
   DO I = 1, 6
      IF (.NOT. (XB(I) <= HUGE_V .AND. XB(I) >= -HUGE_V)) THEN
         WRITE(MESSAGE,'(A,A,A,I2)') 'ERROR: EVSG ',TRIM(ID),': coordinate is not a finite number, pair element ',I
         CALL SHUTDOWN(MESSAGE)
      ENDIF
   ENDDO
END SUBROUTINE EVP_CHECK_XB_NS


SUBROUTINE EVP_READ_EVST
   ! Лестницы (&EVST) и пандусы (&EVRP), очередь 2 (R29z9b): минимальный ввод –
   ! отрезок XB=(x1,y1,z1,x2,y2,z2), направление движения людей – от x1 к x2,
   ! вид пути выводится из знака z2-z1 (вниз – STAIR_DOWN/RAMP_DOWN, вверх – UP).
   REAL(EB) :: XB(6), WIDTH, DZ
   CHARACTER(60) :: ID, NEXT(2)
   CHARACTER(4) :: GRP
   INTEGER :: IOS, N, BASE, IDX, NN, K, J
   NAMELIST /EVST/ ID, XB, WIDTH, NEXT
   NAMELIST /EVRP/ ID, XB, WIDTH, NEXT

   CALL EVP_SCAN_GROUP('EVSG', BASE)   ! лестницы/пандусы нумеруются после &EVSG
   DO NN = 1, 2
      IF (NN == 1) THEN
         GRP = 'EVST'
      ELSE
         GRP = 'EVRP'
      ENDIF
      N = 0
      REWIND(LU_INPUT)
      EVP_ST_LOOP: DO
         CALL CHECKREAD(GRP, LU_INPUT, IOS)
         IF (IOS == 1) EXIT EVP_ST_LOOP
         ID = 'null'; XB = 0._EB; WIDTH = 1.2_EB; NEXT = 'null'
         IF (NN == 1) THEN
            READ(LU_INPUT, EVST, END=20, ERR=21, IOSTAT=IOS)
         ELSE
            READ(LU_INPUT, EVRP, END=20, ERR=21, IOSTAT=IOS)
         ENDIF
         21 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with '//GRP//' line')
         N = N + 1
         IDX = BASE + N
         DZ = XB(6) - XB(5)
         IF (ABS(DZ) < 0.01_EB) THEN
            WRITE(MESSAGE,'(A,A,A)') 'ERROR: '//GRP//' ',TRIM(ID),': zero rise; use &EVSG for horizontal segments'
            CALL SHUTDOWN(MESSAGE)
         ENDIF
         IF (WIDTH < 0.7_EB) THEN
            WRITE(MESSAGE,'(A,A,A,F6.2)') 'ERROR: '//GRP//' ',TRIM(ID),': WIDTH below 0.7 m: ',WIDTH
            CALL SHUTDOWN(MESSAGE)
         ENDIF
         SG_ID(IDX) = TRIM(ID)
         SG_X1(IDX) = XB(1); SG_Y1(IDX) = XB(3); SG_Z(IDX) = XB(5)
         SG_X2(IDX) = XB(2); SG_Y2(IDX) = XB(4); SG_Z2(IDX) = XB(6)
         SG_B(IDX) = WIDTH
         SG_LEN(IDX) = SQRT((SG_X2(IDX)-SG_X1(IDX))**2 + (SG_Y2(IDX)-SG_Y1(IDX))**2)
         IF (SG_LEN(IDX) < 0.05_EB) THEN
            WRITE(MESSAGE,'(A,A,A,F6.2)') 'ERROR: '//GRP//' ',TRIM(ID),': near-zero plan length: ',SG_LEN(IDX)
            CALL SHUTDOWN(MESSAGE)
         ENDIF
         IF (NN == 2 .AND. SG_LEN(IDX) < 8._EB*ABS(DZ)) THEN
            ! уклон пандуса по Методике не круче 1:8 (подъём : проекция длины)
            WRITE(MESSAGE,'(A,A,A,F6.2,A,F6.2)') 'ERROR: EVRP ',TRIM(ID),': slope steeper than 1:8, run ', &
               SG_LEN(IDX),' < 8*rise ',8._EB*ABS(DZ)
            CALL SHUTDOWN(MESSAGE)
         ENDIF
         IF (NN == 1) THEN
            IF (DZ < 0._EB) THEN
               SG_KIND(IDX) = 3
            ELSE
               SG_KIND(IDX) = 4
            ENDIF
         ELSE
            IF (DZ < 0._EB) THEN
               SG_KIND(IDX) = 5
            ELSE
               SG_KIND(IDX) = 6
            ENDIF
         ENDIF
         EVP_NEXTTXT(1,IDX) = TRIM(NEXT(1))
         EVP_NEXTTXT(2,IDX) = TRIM(NEXT(2))
      ENDDO EVP_ST_LOOP
20    CONTINUE
      BASE = BASE + N
   ENDDO
   REWIND(LU_INPUT)

   ! уникальность ID пользовательских участков (&EVSG/&EVST/&EVRP); построенные
   ! AG_nnnn проверяются в EVP_AUTO_FILL
   DO K = 1, EVP_NSG - EVP_NAUTO
      DO J = K+1, EVP_NSG - EVP_NAUTO
         IF (TRIM(SG_ID(J)) /= 'null' .AND. TRIM(SG_ID(K)) == TRIM(SG_ID(J))) THEN
            WRITE(MESSAGE,'(A,A)') 'ERROR: EVSG duplicate ID: ',TRIM(SG_ID(K))
            CALL SHUTDOWN(MESSAGE)
         ENDIF
      ENDDO
   ENDDO
   REWIND(LU_INPUT)
END SUBROUTINE EVP_READ_EVST


! Эскалаторы (&EVES, R32): участок с движущимся полотном; нумеруются после &EVSG, &EVST, &EVRP.
! XB = (x1,y1,z1,x2,y2,z2), направление движения людей — от x1 к x2, вид пути — по знаку z2-z1
SUBROUTINE EVP_READ_EVES
   REAL(EB) :: XB(6), WIDTH, V_BELT, WALK_FRACTION, OCCUPANCY, DZ
   CHARACTER(60) :: ID, NEXT(2)
   CHARACTER(10) :: DIRECTION
   INTEGER :: IOS, N, BASE, IDX, K, J
   NAMELIST /EVES/ ID, XB, WIDTH, V_BELT, DIRECTION, WALK_FRACTION, OCCUPANCY, NEXT

   CALL EVP_SCAN_GROUP('EVSG', BASE)
   CALL EVP_SCAN_GROUP('EVST', N)
   BASE = BASE + N
   CALL EVP_SCAN_GROUP('EVRP', N)
   BASE = BASE + N
   N = 0
   REWIND(LU_INPUT)
   EVP_ES_LOOP: DO
      CALL CHECKREAD('EVES', LU_INPUT, IOS)
      IF (IOS == 1) EXIT EVP_ES_LOOP
      ID = 'null'; XB = 0._EB; WIDTH = 1.0_EB; V_BELT = 0.5_EB; DIRECTION = 'WITH'
      WALK_FRACTION = 0._EB; OCCUPANCY = 1.0_EB; NEXT = 'null'
      READ(LU_INPUT, EVES, END=10, ERR=21, IOSTAT=IOS)
      21 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVES line')
      N = N + 1
      IDX = BASE + N
      CALL CHECK_XB(XB)
      DZ = XB(6) - XB(5)
      IF (ABS(DZ) < 0.01_EB) CALL SHUTDOWN('ERROR: EVES: zero rise; an escalator must connect levels')
      IF (WIDTH < 0.7_EB) CALL SHUTDOWN('ERROR: EVES: WIDTH below 0.7 m')
      IF (V_BELT < 0.1_EB .OR. V_BELT > 1.5_EB) CALL SHUTDOWN('ERROR: EVES V_BELT must be within [0.1,1.5] m/s')
      IF (WALK_FRACTION < 0._EB .OR. WALK_FRACTION > 1._EB) CALL SHUTDOWN('ERROR: EVES WALK_FRACTION must be within [0,1]')
      IF (OCCUPANCY < 0.1_EB .OR. OCCUPANCY > 2.5_EB) CALL SHUTDOWN('ERROR: EVES OCCUPANCY must be within [0.1,2.5] persons per step')
      SG_ID(IDX) = TRIM(ID)
      SG_X1(IDX) = XB(1); SG_Y1(IDX) = XB(3); SG_Z(IDX) = XB(5)
      SG_X2(IDX) = XB(2); SG_Y2(IDX) = XB(4); SG_Z2(IDX) = XB(6)
      SG_B(IDX) = WIDTH
      SG_LEN(IDX) = SQRT((SG_X2(IDX)-SG_X1(IDX))**2 + (SG_Y2(IDX)-SG_Y1(IDX))**2)
      IF (SG_LEN(IDX) < 0.05_EB) CALL SHUTDOWN('ERROR: EVES: near-zero plan length')
      IF (DZ < 0._EB) THEN
         SG_KIND(IDX) = EVP_KIND_ESCD
      ELSE
         SG_KIND(IDX) = EVP_KIND_ESCU
      ENDIF
      SG_VBELT(IDX) = V_BELT; SG_WFRAC(IDX) = WALK_FRACTION; SG_OCC(IDX) = OCCUPANCY
      SELECT CASE (TRIM(DIRECTION))
      CASE ('WITH')
         SG_EDIR(IDX) = 1
      CASE ('AGAINST')
         IF (WALK_FRACTION < 1._EB) CALL SHUTDOWN('ERROR: EVES DIRECTION=AGAINST requires WALK_FRACTION=1 (standing against the belt is impossible)')
         SG_EDIR(IDX) = -1
      CASE DEFAULT
         CALL SHUTDOWN('ERROR: EVES DIRECTION must be WITH or AGAINST')
      END SELECT
      EVP_NEXTTXT(1,IDX) = TRIM(NEXT(1))
      EVP_NEXTTXT(2,IDX) = TRIM(NEXT(2))
   ENDDO EVP_ES_LOOP
10 CONTINUE
   REWIND(LU_INPUT)
   IF (N == 0) RETURN
   ! уникальность ID эскалаторов против всех ранее прочитанных пользовательских участков
   DO K = BASE+1, BASE+N
      DO J = 1, K-1
         IF (TRIM(SG_ID(J)) /= 'null' .AND. TRIM(SG_ID(J)) == TRIM(SG_ID(K))) &
            CALL SHUTDOWN('ERROR: EVES duplicate ID: '//TRIM(SG_ID(K)))
      ENDDO
   ENDDO
   REWIND(LU_INPUT)
END SUBROUTINE EVP_READ_EVES


! Немобильные люди (&EVIM, R32): сырые данные (два прохода: счёт, размещение массивов,
! чтение); размещение на графе — EVP_RESCUE_PLACE. XB — точка (N=1) или прямоугольник
SUBROUTINE EVP_READ_EVIM
   REAL(EB) :: XB(6)
   CHARACTER(60) :: ID, EXIT_ID
   CHARACTER(30) :: CLASS
   INTEGER :: N, FLOOR, IOS, J, K, NTOT, IC
   NAMELIST /EVIM/ ID, XB, N, FLOOR, EXIT_ID, CLASS

   NTOT = 0
   REWIND(LU_INPUT)
   EVP_IM_LOOP: DO
      CALL CHECKREAD('EVIM', LU_INPUT, IOS)
      IF (IOS == 1) EXIT EVP_IM_LOOP
      ID = 'null'; XB = 0._EB; N = 1; FLOOR = 0; EXIT_ID = 'null'; CLASS = 'M2'
      READ(LU_INPUT, EVIM, END=10, ERR=21, IOSTAT=IOS)
      21 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVIM line')
      IF (N < 1) CALL SHUTDOWN('ERROR: EVIM N must be positive')
      NTOT = NTOT + N
   ENDDO EVP_IM_LOOP
10 CONTINUE
   EVP_NIMM = NTOT
   REWIND(LU_INPUT)
   IF (NTOT == 0) RETURN
   ALLOCATE(IMM_ID(NTOT)); ALLOCATE(IMM_EXID(NTOT)); ALLOCATE(IMM_FLOOR(NTOT)); ALLOCATE(IMM_IX(NTOT))
   ALLOCATE(IMM_AGT(NTOT)); ALLOCATE(IMM_PAIR(NTOT)); ALLOCATE(IMM_PRT(NTOT)); ALLOCATE(IMM_NG(NTOT)); ALLOCATE(IMM_GRP(NTOT))
   ALLOCATE(IMM_IC(NTOT)); ALLOCATE(IMM_EXIT(NTOT)); ALLOCATE(IMM_NDOOR(NTOT))
   ALLOCATE(IMM_X1(NTOT)); ALLOCATE(IMM_X2(NTOT)); ALLOCATE(IMM_Y1(NTOT)); ALLOCATE(IMM_Y2(NTOT))
   ALLOCATE(IMM_T0(NTOT)); ALLOCATE(IMM_TARR(NTOT)); ALLOCATE(IMM_TLOAD(NTOT)); ALLOCATE(IMM_TDEL(NTOT)); ALLOCATE(IMM_TEXIT(NTOT))
   ALLOCATE(IMM_CAD(EVP_NDK,NTOT))
   J = 0
   REWIND(LU_INPUT)
   EVP_IM_LOOP2: DO
      CALL CHECKREAD('EVIM', LU_INPUT, IOS)
      IF (IOS == 1) EXIT EVP_IM_LOOP2
      ID = 'null'; XB = 0._EB; N = 1; FLOOR = 0; EXIT_ID = 'null'; CLASS = 'M2'
      READ(LU_INPUT, EVIM, END=20, ERR=22, IOSTAT=IOS)
      22 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVIM line')
      CALL CHECK_XB(XB)
      IF (N > 1 .AND. (XB(2)-XB(1) < 0.01_EB .OR. XB(4)-XB(3) < 0.01_EB)) &
         CALL SHUTDOWN('ERROR: EVIM with N>1 requires a placement rectangle XB')
      IF (FLOOR < 0 .OR. FLOOR > EVP_NFLOOR) CALL SHUTDOWN('ERROR: EVIM FLOOR must be within [0,40]')
      IC = EVP_CLASS_INDEX(TRIM(CLASS))
      DO K = 1, N
         J = J + 1
         IF (N == 1) THEN
            WRITE(IMM_ID(J),'(A)') TRIM(ID)
         ELSE
            WRITE(IMM_ID(J),'(A,I0)') TRIM(ID)//'_', K
         ENDIF
         IMM_X1(J) = XB(1); IMM_X2(J) = XB(2); IMM_Y1(J) = XB(3); IMM_Y2(J) = XB(4)
         IMM_FLOOR(J) = FLOOR; IMM_EXID(J) = TRIM(EXIT_ID); IMM_IC(J) = IC
         IMM_NG(J) = N; IMM_GRP(J) = IOS
         IMM_PRT(J) = J
      ENDDO
   ENDDO EVP_IM_LOOP2
20 CONTINUE
   REWIND(LU_INPUT)
   DO K = 1, NTOT
      DO J = K+1, NTOT
         IF (TRIM(IMM_ID(K)) == TRIM(IMM_ID(J))) CALL SHUTDOWN('ERROR: EVIM duplicate ID: '//TRIM(IMM_ID(K)))
      ENDDO
   ENDDO
END SUBROUTINE EVP_READ_EVIM


! Персонал (&EVPS, R32): работает парами, N округляется вниз до чётного с предупреждением.
! Два прохода: счёт пар, размещение массивов, чтение
SUBROUTINE EVP_READ_EVPS
   REAL(EB) :: XB(6), T_READY
   CHARACTER(60) :: ID
   CHARACTER(30) :: CLASS
   INTEGER :: N, IOS, J, K, NTOT, NP, IC, IG
   NAMELIST /EVPS/ ID, XB, N, T_READY, CLASS

   NTOT = 0
   REWIND(LU_INPUT)
   EVP_PS_LOOP: DO
      CALL CHECKREAD('EVPS', LU_INPUT, IOS)
      IF (IOS == 1) EXIT EVP_PS_LOOP
      ID = 'null'; XB = 0._EB; N = 2; T_READY = 0._EB; CLASS = 'STAFF'
      READ(LU_INPUT, EVPS, END=10, ERR=21, IOSTAT=IOS)
      21 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVPS line')
      IF (N < 2) CALL SHUTDOWN('ERROR: EVPS N must be at least 2 (staff work in pairs)')
      NTOT = NTOT + N/2
   ENDDO EVP_PS_LOOP
10 CONTINUE
   EVP_NPAIR = NTOT
   REWIND(LU_INPUT)
   IF (NTOT == 0) RETURN
   ALLOCATE(PR_ID(NTOT)); ALLOCATE(PR_AGT(NTOT)); ALLOCATE(PR_NPATH(NTOT)); ALLOCATE(PR_IPATH(NTOT))
   ALLOCATE(PR_TRIPS(NTOT,EVP_NFLOOR)); ALLOCATE(PR_NTRIP(NTOT)); ALLOCATE(PR_TREADY(NTOT)); ALLOCATE(PR_GODOOR(NTOT))
   ALLOCATE(PR_GOD(EVP_NDK,NTOT)); ALLOCATE(PR_X1(NTOT)); ALLOCATE(PR_X2(NTOT)); ALLOCATE(PR_Y1(NTOT)); ALLOCATE(PR_Y2(NTOT))
   ALLOCATE(PR_NG(NTOT)); ALLOCATE(PR_GRP(NTOT)); ALLOCATE(PR_IC(NTOT))
   J = 0; IG = 0
   REWIND(LU_INPUT)
   EVP_PS_LOOP2: DO
      CALL CHECKREAD('EVPS', LU_INPUT, IOS)
      IF (IOS == 1) EXIT EVP_PS_LOOP2
      ID = 'null'; XB = 0._EB; N = 2; T_READY = 0._EB; CLASS = 'STAFF'
      READ(LU_INPUT, EVPS, END=20, ERR=22, IOSTAT=IOS)
      22 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVPS line')
      CALL CHECK_XB(XB)
      IG = IG + 1
      IF (MOD(N,2) /= 0) THEN
         WRITE(LU_ERR,'(A,A,A,I0,A,I0)') 'WARNING: EVPS ',TRIM(ID),': odd staff number ',N,' rounded down to ',N-1
      ENDIF
      IF (T_READY < 0._EB) CALL SHUTDOWN('ERROR: EVPS T_READY must be non-negative')
      IC = EVP_CLASS_LOOKUP(TRIM(CLASS))
      IF (IC <= 0) CALL SHUTDOWN('ERROR: unknown EVPS CLASS (STAFF or a class defined by &EVCP)')
      NP = N/2
      DO K = 1, NP
         J = J + 1
         IF (NP == 1) THEN
            WRITE(PR_ID(J),'(A)') TRIM(ID)
         ELSE
            WRITE(PR_ID(J),'(A,I0)') TRIM(ID)//'_', K
         ENDIF
         PR_X1(J) = XB(1); PR_X2(J) = XB(2); PR_Y1(J) = XB(3); PR_Y2(J) = XB(4)
         PR_TREADY(J) = T_READY; PR_IC(J) = IC; PR_NG(J) = NP; PR_GRP(J) = IG
      ENDDO
   ENDDO EVP_PS_LOOP2
20 CONTINUE
   REWIND(LU_INPUT)
   DO K = 1, NTOT
      DO J = K+1, NTOT
         IF (TRIM(PR_ID(K)) == TRIM(PR_ID(J))) CALL SHUTDOWN('ERROR: EVPS duplicate ID: '//TRIM(PR_ID(K)))
      ENDDO
   ENDDO
END SUBROUTINE EVP_READ_EVPS


SUBROUTINE EVP_READ_EVEX
   REAL(EB) :: XB(6), WIDTH
   CHARACTER(60) :: ID
   LOGICAL :: COUNT_ONLY
   INTEGER :: IOS, N, K, J, SGN
   NAMELIST /EVEX/ ID, XB, WIDTH, COUNT_ONLY

   N = 0
   REWIND(LU_INPUT)
   EVP_EX_LOOP: DO
      CALL CHECKREAD('EVEX', LU_INPUT, IOS)
      IF (IOS == 1) EXIT EVP_EX_LOOP
      ID = 'null'; XB = 0._EB; WIDTH = 1.0_EB; COUNT_ONLY = .FALSE.
      READ(LU_INPUT, EVEX, END=20, ERR=21, IOSTAT=IOS)
      21 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVEX line')
      N = N + 1
      CALL CHECK_XB(XB)
      SGN = EVP_NSG + N
      SG_ID(SGN) = TRIM(ID)
      SG_X1(SGN) = XB(1); SG_Y1(SGN) = XB(3); SG_X2(SGN) = XB(2); SG_Y2(SGN) = XB(4); SG_Z(SGN) = XB(5); SG_Z2(SGN) = XB(5)
      SG_B(SGN) = WIDTH
      SG_KIND(SGN) = EVP_KIND_EXIT
      SG_LEN(SGN) = 0._EB
      IF (WIDTH < 0.7_EB) THEN
         WRITE(MESSAGE,'(A,A,A,F6.2)') 'ERROR: EVEX ',TRIM(ID),': WIDTH below 0.7 m: ',WIDTH
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      EX_ID(N) = TRIM(ID)
      EX_SG(N) = SGN
      EX_IONLY(N) = COUNT_ONLY   ! выход без ограничения пропускной способности (только счёт)
   ENDDO EVP_EX_LOOP
20 CONTINUE

   DO K = 1, EVP_NEX
      DO J = K+1, EVP_NEX
         IF (TRIM(EX_ID(K)) == TRIM(EX_ID(J))) THEN
            WRITE(MESSAGE,'(A,A)') 'ERROR: EVEX duplicate ID: ',TRIM(EX_ID(K))
            CALL SHUTDOWN(MESSAGE)
         ENDIF
      ENDDO
   ENDDO
   REWIND(LU_INPUT)
END SUBROUTINE EVP_READ_EVEX


SUBROUTINE EVP_READ_EVHR
   REAL(EB) :: XB(6), T_PRE, SPEED_FACTOR
   CHARACTER(60) :: ID, EXIT_ID
   CHARACTER(30) :: CLASS
   INTEGER :: IOS, J, N
   NAMELIST /EVHR/ ID, XB, N, CLASS, T_PRE, EXIT_ID, SPEED_FACTOR

   J = 0
   REWIND(LU_INPUT)
   EVP_HR_LOOP: DO
      CALL CHECKREAD('EVHR', LU_INPUT, IOS)
      IF (IOS == 1) EXIT EVP_HR_LOOP
      ID = 'null'; XB = 0._EB; N = 0; CLASS = 'M0-3'; T_PRE = 0._EB; EXIT_ID = 'null'; SPEED_FACTOR = 1.0_EB
      READ(LU_INPUT, EVHR, END=20, ERR=21, IOSTAT=IOS)
      21 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVHR line')
      J = J + 1
      IF (N < 1) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVHR ',TRIM(ID),': N must be positive'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      CALL CHECK_XB(XB)
      IF (XB(2)-XB(1) < 0.01_EB .OR. XB(4)-XB(3) < 0.01_EB) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVHR ',TRIM(ID),': degenerate placement rectangle'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      HR_ID(J) = TRIM(ID)
      HR_X1(J) = XB(1); HR_X2(J) = XB(2); HR_Y1(J) = XB(3); HR_Y2(J) = XB(4)
      HR_Z1(J) = MIN(XB(5),XB(6)); HR_Z2(J) = MAX(XB(5),XB(6))   ! R33b: вертикальный интервал источника
      HR_N(J) = N
      HR_CLS(J) = TRIM(CLASS)
      HR_EXITID(J) = TRIM(EXIT_ID)
      HR_TPRE(J) = T_PRE
       IF (SPEED_FACTOR <= 0._EB .OR. SPEED_FACTOR > 3._EB) &
          CALL SHUTDOWN('ERROR: EVHR SPEED_FACTOR must be within (0,3]')
       HR_SPD(J) = SPEED_FACTOR   ! R33: множитель свободной скорости (MODE=FLOW)
      ! HR_IC — отложенное разрешение имени класса (EVP_RESOLVE_CLASSES):
      ! пользовательские классы регистрируются строками &EVCP ниже по файлу
      HR_IX(J) = 0
      HR_ISTATE(J) = 0
   ENDDO EVP_HR_LOOP
20 CONTINUE
   REWIND(LU_INPUT)
END SUBROUTINE EVP_READ_EVHR


SUBROUTINE EVP_READ_EVCP
   REAL(EB) :: V0, A, D0, F, SIGMA_V0
   CHARACTER(30) :: CLASS, KIND
   LOGICAL :: DEFINE
   INTEGER :: IOS, IC, IK, IPASS
   NAMELIST /EVCP/ CLASS, KIND, V0, A, D0, F, SIGMA_V0, DEFINE

   ! Два прохода (R31): проход 1 регистрирует пользовательские классы
   ! (DEFINE=.TRUE.), проход 2 применяет параметры — порядок строк &EVCP
   ! (в том числе относительно &EVHR) не влияет на результат
   DO IPASS = 1, 2
      REWIND(LU_INPUT)
      EVP_CP_LOOP: DO
         CALL CHECKREAD('EVCP', LU_INPUT, IOS)
         IF (IOS == 1) EXIT EVP_CP_LOOP
         CLASS = 'M0-3'; KIND = 'HORIZONTAL'; V0 = -1._EB; A = -1._EB; D0 = -1._EB
         F = -1._EB; SIGMA_V0 = 0._EB; DEFINE = .FALSE.
         READ(LU_INPUT, EVCP, END=20, ERR=21, IOSTAT=IOS)
         21 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVCP line')
         IF (IPASS == 1) THEN
            IF (DEFINE) CALL EVP_REGISTER_CLASS(TRIM(CLASS))
            CYCLE
         ENDIF
         IC = EVP_CLASS_INDEX(TRIM(CLASS))
         IK = EVP_KIND_INDEX(TRIM(KIND))
         IF (V0 <= 0._EB .OR. A <= 0._EB .OR. D0 <= 0._EB) THEN
            WRITE(MESSAGE,'(A,A,A,A)') 'ERROR: EVCP ',TRIM(CLASS),' ',TRIM(KIND),': V0, A, D0 must be positive'
            CALL SHUTDOWN(MESSAGE)
         ENDIF
         CLS(IC)%V0(IK) = V0
         CLS(IC)%AV(IK) = A
         CLS(IC)%D0(IK) = D0
         CLS(IC)%SIG(IK) = SIGMA_V0
         CLS(IC)%DEF(IK) = .TRUE.
         IF (F > 0._EB) CLS(IC)%F = F
      ENDDO EVP_CP_LOOP
   ENDDO
 20 CONTINUE
   REWIND(LU_INPUT)
END SUBROUTINE EVP_READ_EVCP


! Регистрация пользовательского класса мобильности (&EVCP DEFINE=.TRUE.):
! имя 1-10 символов (латиница, цифры, дефис, подчёркивание), без совпадений
! со встроенными и уже определёнными; повторная регистрация — без действия;
! параметры задаются строками &EVCP (в том числе со строки DEFINE)
SUBROUTINE EVP_REGISTER_CLASS(CLSSTR)
   CHARACTER(*), INTENT(IN) :: CLSSTR
   INTEGER :: N, C

   IF (LEN_TRIM(CLSSTR) == 0 .OR. LEN_TRIM(CLSSTR) > 10) THEN
      WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVCP ',TRIM(CLSSTR),': custom class name must be 1-10 characters'
      CALL SHUTDOWN(MESSAGE)
   ENDIF
   DO N = 1, LEN_TRIM(CLSSTR)
      C = IACHAR(CLSSTR(N:N))
      IF (.NOT. ((C >= 65 .AND. C <= 90) .OR. (C >= 97 .AND. C <= 122) .OR. &
                 (C >= 48 .AND. C <= 57) .OR. C == 45 .OR. C == 95)) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVCP ',TRIM(CLSSTR),': custom class name allows A-Z, a-z, 0-9, - and _ only'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
   ENDDO
   IF (EVP_CLASS_LOOKUP(CLSSTR) > 0) RETURN
   IF (EVP_NCLSUSED >= EVP_NCLASS_MAX) THEN
      WRITE(MESSAGE,'(A,I0,A)') 'ERROR: EVCP too many custom classes (max ',EVP_NCLASS_MAX-EVP_NCLASS,')'
      CALL SHUTDOWN(MESSAGE)
   ENDIF
   EVP_NCLSUSED = EVP_NCLSUSED + 1
   CLS(EVP_NCLSUSED)%V0 = 0._EB
   CLS(EVP_NCLSUSED)%AV = 0._EB
   CLS(EVP_NCLSUSED)%D0 = 0._EB
   CLS(EVP_NCLSUSED)%SIG = 0._EB
   CLS(EVP_NCLSUSED)%F = 0._EB
   CLS(EVP_NCLSUSED)%DEF = .FALSE.
   CLS(EVP_NCLSUSED)%NAME = TRIM(CLSSTR)
END SUBROUTINE EVP_REGISTER_CLASS


! Отложенное разрешение имён классов источников (после &EVCP) и контроль F:
! каждому &EVHR классу требуется положительная площадь проекции f
SUBROUTINE EVP_RESOLVE_CLASSES
   INTEGER :: N

   DO N = 1, EVP_NHR
      HR_IC(N) = EVP_CLASS_INDEX(TRIM(HR_CLS(N)))
      IF (CLS(HR_IC(N))%F <= 0._EB) THEN
         WRITE(MESSAGE,'(A,A,A,A,A)') 'ERROR: EVHR ',TRIM(HR_ID(N)),': class ',TRIM(HR_CLS(N)), &
            ' has no F (set &EVCP F=...)'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
   ENDDO
END SUBROUTINE EVP_RESOLVE_CLASSES


! Разбор текстовых ссылок NEXT в индексы сегментов/выходов; построение предшественников
SUBROUTINE EVP_RESOLVE_NEXT
   INTEGER :: S, J, T, N
   LOGICAL :: FOUND

   DO S = 1, EVP_NSG
      DO J = 1, 2
         IF (TRIM(EVP_NEXTTXT(J,S)) == 'null') THEN
            SG_NXT(S,J) = 0
            CYCLE
         ENDIF
         FOUND = .FALSE.
         DO T = 1, EVP_NSGTOT
            IF (TRIM(EVP_NEXTTXT(J,S)) == TRIM(SG_ID(T))) THEN
               SG_NXT(S,J) = T
               FOUND = .TRUE.
               EXIT
            ENDIF
         ENDDO
         IF (.NOT. FOUND) THEN
            WRITE(MESSAGE,'(A,A,A,A)') 'ERROR: EVSG ',TRIM(SG_ID(S)),': unknown NEXT ID ',TRIM(EVP_NEXTTXT(J,S))
            CALL SHUTDOWN(MESSAGE)
         ENDIF
      ENDDO
   ENDDO

   ! NEXT(1) обязателен для каждого пользовательского сегмента (кроме выходов)
   DO S = 1, EVP_NSG
      IF (SG_NXT(S,1) == 0) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVSG ',TRIM(SG_ID(S)),': dead end (NEXT(1) is not set)'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      IF (SG_NXT(S,1) == SG_NXT(S,2)) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVSG ',TRIM(SG_ID(S)),': NEXT(1) equals NEXT(2)'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      IF (SG_NXT(S,1) == S .OR. SG_NXT(S,2) == S) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVSG ',TRIM(SG_ID(S)),': NEXT refers to the segment itself'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
   ENDDO

   ! Предшественники (для слияний)
   DO S = 1, EVP_NSGTOT
      DO J = 1, 2
         T = SG_NXT(S,J)
         IF (T == 0) CYCLE
         IF (SG_NPRE(T) >= EVP_MAXPRE) THEN
            WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVSG ',TRIM(SG_ID(T)),': too many predecessors'
            CALL SHUTDOWN(MESSAGE)
         ENDIF
         SG_NPRE(T) = SG_NPRE(T) + 1
         SG_PRE(T,SG_NPRE(T)) = S
      ENDDO
   ENDDO

   ! Явное указание выхода источником: HR_EXITID -> индекс выхода
   DO N = 1, EVP_NHR
      IF (TRIM(HR_EXITID(N)) == 'null') CYCLE
      FOUND = .FALSE.
      DO S = 1, EVP_NEX
         IF (TRIM(HR_EXITID(N)) == TRIM(EX_ID(S))) THEN
            HR_IX(N) = S
            FOUND = .TRUE.
            EXIT
         ENDIF
      ENDDO
      IF (.NOT. FOUND) THEN
         WRITE(MESSAGE,'(A,A,A,A)') 'ERROR: EVHR ',TRIM(HR_ID(N)),': unknown EXIT_ID ',TRIM(HR_EXITID(N))
         CALL SHUTDOWN(MESSAGE)
      ENDIF
   ENDDO

END SUBROUTINE EVP_RESOLVE_NEXT


! Классы мобильности по таблицам П2.6/П2.7 (01_MATH_MODEL.md, разд. 3)
SUBROUTINE EVP_BUILD_CLASSES
   INTEGER :: I

   DO I = 1, EVP_NCLASS
      CLS(I)%V0 = 0._EB; CLS(I)%AV = 0._EB; CLS(I)%D0 = 0._EB; CLS(I)%SIG = 0._EB
      CLS(I)%F = 0._EB; CLS(I)%DEF = .FALSE.
   ENDDO
    CLS(1:EVP_NCLASS)%NAME = (/ 'M0-1','M0-2','M0-3','M0-4','M0-5','M0-6','M0-7', &
                                'M1  ','M2  ','M3  ','M4  ', &
                                'M1D ','M1C ','M1G ','M1B ','M2S ', &
                                'STAFF','STRETCHER' /)

   ! М0-1
   CLS(1)%V0(1:4) = (/ 92.6_EB, 92.6_EB, 92.4_EB, 65.9_EB/)
   CLS(1)%AV(1:4) = (/0.284_EB,0.350_EB,0.338_EB,0.289_EB/)
   CLS(1)%D0(1:4) = (/ 0.75_EB, 1.20_EB, 0.94_EB, 0.84_EB/)
   CLS(1)%DEF(1:4) = .TRUE.
   CLS(1)%F = 0.06_EB
    ! М0-2
   CLS(2)%V0(1:4) = (/120.0_EB,120.0_EB,129.0_EB, 76.8_EB/)
   CLS(2)%AV(1:4) = (/0.508_EB,0.308_EB,0.353_EB,0.305_EB/)
   CLS(2)%D0(1:4) = (/ 0.72_EB, 0.53_EB, 0.58_EB, 0.67_EB/)
   CLS(2)%DEF(1:4) = .TRUE.
   CLS(2)%F = 0.09_EB
   ! М0-3
   CLS(3)%V0(1:4) = (/100.0_EB,100.0_EB,100.0_EB, 60.0_EB/)
   CLS(3)%AV(1:4) = (/0.295_EB,0.295_EB,0.400_EB,0.305_EB/)
   CLS(3)%D0(1:4) = (/ 0.51_EB, 0.65_EB, 0.89_EB, 0.67_EB/)
   CLS(3)%DEF(1:4) = .TRUE.
   CLS(3)%F = 0.10_EB
   ! М0-4
   CLS(4)%V0(1:4) = (/ 93.8_EB, 93.8_EB, 93.8_EB, 57.5_EB/)
   CLS(4)%AV(1:4) = (/0.353_EB,0.371_EB,0.394_EB,0.375_EB/)
   CLS(4)%D0(1:4) = (/ 0.56_EB, 0.64_EB, 0.75_EB, 0.66_EB/)
   CLS(4)%DEF(1:4) = .TRUE.
   CLS(4)%F = 0.09_EB
   ! М0-5
   CLS(5)%V0(1:4) = (/ 91.4_EB, 91.8_EB, 90.0_EB, 56.1_EB/)
   CLS(5)%AV(1:4) = (/0.357_EB,0.366_EB,0.410_EB,0.379_EB/)
   CLS(5)%D0(1:4) = (/ 0.58_EB, 0.62_EB, 0.83_EB, 0.68_EB/)
   CLS(5)%DEF(1:4) = .TRUE.
   CLS(5)%F = 0.121_EB
   ! М0-6
   CLS(6)%V0(1:4) = (/ 69.6_EB, 72.1_EB, 61.7_EB, 43.5_EB/)
   CLS(6)%AV(1:4) = (/0.385_EB,0.318_EB,0.394_EB,0.400_EB/)
   CLS(6)%D0(1:4) = (/ 0.71_EB, 0.41_EB, 0.75_EB, 0.78_EB/)
   CLS(6)%DEF(1:4) = .TRUE.
   CLS(6)%F = 0.127_EB
   ! М0-7
   CLS(7)%V0(1:4) = (/ 45.02_EB, 50.0_EB, 30.0_EB, 30.0_EB/)
   CLS(7)%AV(1:4) = (/0.425_EB,0.253_EB,0.367_EB,0.414_EB/)
   CLS(7)%D0(1:4) = (/ 0.86_EB, 0.18_EB, 0.62_EB, 0.88_EB/)
   CLS(7)%DEF(1:4) = .TRUE.
   CLS(7)%F = 0.121_EB
    ! М1 (пожилые): все виды пути (полная П2.7)
    CLS(8)%V0(1) = 80.0_EB;  CLS(8)%AV(1) = 0.295_EB; CLS(8)%D0(1) = 0.51_EB
    CLS(8)%V0(2) = 80.0_EB;  CLS(8)%AV(2) = 0.295_EB; CLS(8)%D0(2) = 0.65_EB
    CLS(8)%V0(3) = 70.0_EB;  CLS(8)%AV(3) = 0.400_EB; CLS(8)%D0(3) = 0.89_EB
    CLS(8)%V0(4) = 60.0_EB;  CLS(8)%AV(4) = 0.305_EB; CLS(8)%D0(4) = 0.67_EB
    CLS(8)%DEF(1:4) = .TRUE.
    CLS(8)%F = 0.125_EB
    ! М2 (пожилые немощные): все шесть видов пути (полная П2.7)
    CLS(9)%V0(1) = 25.0_EB;  CLS(9)%AV(1) = 0.428_EB; CLS(9)%D0(1) = 0.96_EB
    CLS(9)%V0(2) = 20.0_EB;  CLS(9)%AV(2) = 0.456_EB; CLS(9)%D0(2) = 1.02_EB
    CLS(9)%V0(3) = 20.0_EB;  CLS(9)%AV(3) = 0.505_EB; CLS(9)%D0(3) = 1.26_EB
    CLS(9)%V0(4) = 20.0_EB;  CLS(9)%AV(4) = 0.338_EB; CLS(9)%D0(4) = 0.56_EB
    CLS(9)%V0(5) = 25.0_EB;  CLS(9)%AV(5) = 0.353_EB; CLS(9)%D0(5) = 0.58_EB
    CLS(9)%V0(6) = 15.0_EB;  CLS(9)%AV(6) = 0.368_EB; CLS(9)%D0(6) = 0.72_EB
    CLS(9)%DEF(1:6) = .TRUE.
    CLS(9)%F = 0.200_EB
    ! М3 (поражение опорно-двигательного аппарата): все виды пути (полная П2.7);
    ! f = 0,200 (одна опора), две опоры — &EVCP F=0.300
    CLS(10)%V0(1) = 44.0_EB; CLS(10)%AV(1) = 0.414_EB; CLS(10)%D0(1) = 0.77_EB
    CLS(10)%V0(2) = 38.0_EB; CLS(10)%AV(2) = 0.345_EB; CLS(10)%D0(2) = 0.57_EB
    CLS(10)%V0(3) = 24.0_EB; CLS(10)%AV(3) = 0.422_EB; CLS(10)%D0(3) = 0.96_EB
    CLS(10)%V0(4) = 14.0_EB; CLS(10)%AV(4) = 0.313_EB; CLS(10)%D0(4) = 0.74_EB
    CLS(10)%DEF(1:4) = .TRUE.
    CLS(10)%F = 0.200_EB
    ! М4 (кресло-коляска): П2.7 нормирует только горизонтальный путь и пандусы;
    ! проём и лестницы для М4 в первоисточнике отсутствуют
    CLS(11)%V0(1) = 60.0_EB; CLS(11)%AV(1) = 0.400_EB; CLS(11)%D0(1) = 0.141_EB
   CLS(11)%V0(5) = 60.0_EB; CLS(11)%AV(5) = 0.400_EB; CLS(11)%D0(5) = 0.141_EB
   CLS(11)%V0(6) = 40.0_EB; CLS(11)%AV(6) = 0.420_EB; CLS(11)%D0(6) = 0.156_EB
   CLS(11)%DEF(1) = .TRUE.; CLS(11)%DEF(5) = .TRUE.; CLS(11)%DEF(6) = .TRUE.
   CLS(11)%F = 0.96_EB
    ! Подкатегории П2.7 (решение 23): 4 вида пути; пандусы не нормированы
    ! (абзац после П2.7) — DEF(5:6) = .FALSE., при необходимости — &EVCP
    ! M1D — дошкольники (дети 3-7 лет); f = 0,03 (п. 10 П2)
    CLS(12)%V0(1:4) = (/ 60.0_EB, 60.0_EB, 47.0_EB, 47.0_EB/)
    CLS(12)%AV(1:4) = (/0.275_EB,0.350_EB,0.190_EB,0.275_EB/)
    CLS(12)%D0(1:4) = (/ 0.78_EB, 1.20_EB, 0.64_EB, 0.76_EB/)
    CLS(12)%DEF(1:4) = .TRUE.
    CLS(12)%F = 0.03_EB
    ! M1C — дети с ограниченными возможностями; f = 0,15
    CLS(13)%V0(1:4) = (/ 51.0_EB, 47.0_EB, 23.0_EB, 20.0_EB/)
    CLS(13)%AV(1:4) = (/0.290_EB,0.300_EB,0.210_EB,0.300_EB/)
    CLS(13)%D0(1:4) = (/ 0.60_EB, 0.67_EB, 0.63_EB, 0.69_EB/)
    CLS(13)%DEF(1:4) = .TRUE.
    CLS(13)%F = 0.15_EB
    ! M1G — глухие и слабослышащие молодого и среднего возраста; f = 0,125
    ! (пожилые немощные, в том числе глухие и слабослышащие, f = 0,200 — &EVCP F)
    CLS(14)%V0(1:4) = (/ 82.0_EB, 82.0_EB, 82.0_EB, 54.0_EB/)
    CLS(14)%AV(1:4) = (/0.301_EB,0.328_EB,0.380_EB,0.344_EB/)
    CLS(14)%D0(1:4) = (/ 0.58_EB, 0.73_EB, 0.91_EB, 0.72_EB/)
    CLS(14)%DEF(1:4) = .TRUE.
    CLS(14)%F = 0.125_EB
    ! M1B — беременные женщины; f = 0,15
    CLS(15)%V0(1:4) = (/56.42_EB,49.47_EB,42.35_EB,31.25_EB/)
    CLS(15)%AV(1:4) = (/0.404_EB,0.427_EB,0.336_EB,0.411_EB/)
    CLS(15)%D0(1:4) = (/0.991_EB,1.033_EB,0.786_EB,1.312_EB/)
    CLS(15)%DEF(1:4) = .TRUE.
    CLS(15)%F = 0.15_EB
    ! M2S — слепые и слабовидящие с тростью (М2 по П2.2); f = 0,4
    CLS(16)%V0(1:4) = (/ 26.0_EB, 17.0_EB, 21.0_EB, 18.0_EB/)
    CLS(16)%AV(1:4) = (/0.371_EB,0.271_EB,0.519_EB,0.387_EB/)
    CLS(16)%D0(1:4) = (/ 0.73_EB, 0.77_EB, 0.97_EB, 0.82_EB/)
    CLS(16)%DEF(1:4) = .TRUE.
    CLS(16)%F = 0.4_EB
    ! STAFF — персонал без носилок (табл. П2.9 «без человека»: 100/80/60 м/мин);
    ! пандусы приравнены к горизонтальному пути (SPEC, A1); a и D0 — М0-3
    CLS(17)%V0(1) = 100.0_EB; CLS(17)%AV(1) = 0.295_EB; CLS(17)%D0(1) = 0.51_EB
    CLS(17)%V0(2) = 100.0_EB; CLS(17)%AV(2) = 0.295_EB; CLS(17)%D0(2) = 0.65_EB
    CLS(17)%V0(3) =  80.0_EB; CLS(17)%AV(3) = 0.400_EB; CLS(17)%D0(3) = 0.89_EB
    CLS(17)%V0(4) =  60.0_EB; CLS(17)%AV(4) = 0.305_EB; CLS(17)%D0(4) = 0.67_EB
    CLS(17)%V0(5) = 100.0_EB; CLS(17)%AV(5) = 0.295_EB; CLS(17)%D0(5) = 0.51_EB
    CLS(17)%V0(6) = 100.0_EB; CLS(17)%AV(6) = 0.295_EB; CLS(17)%D0(6) = 0.51_EB
    CLS(17)%DEF(1:6) = .TRUE.
    CLS(17)%F = 0.2_EB
    ! STRETCHER — пара с носилками (табл. П2.9 «с человеком»: 70/30/20 м/мин);
    ! f = 1,05 (носилки, П2.5) + 0,20 (двое персонала); R32
    CLS(18)%V0(1) =  70.0_EB; CLS(18)%AV(1) = 0.295_EB; CLS(18)%D0(1) = 0.51_EB
    CLS(18)%V0(2) =  70.0_EB; CLS(18)%AV(2) = 0.295_EB; CLS(18)%D0(2) = 0.65_EB
    CLS(18)%V0(3) =  30.0_EB; CLS(18)%AV(3) = 0.400_EB; CLS(18)%D0(3) = 0.89_EB
    CLS(18)%V0(4) =  20.0_EB; CLS(18)%AV(4) = 0.305_EB; CLS(18)%D0(4) = 0.67_EB
    CLS(18)%V0(5) =  70.0_EB; CLS(18)%AV(5) = 0.295_EB; CLS(18)%D0(5) = 0.51_EB
    CLS(18)%V0(6) =  70.0_EB; CLS(18)%AV(6) = 0.295_EB; CLS(18)%D0(6) = 0.51_EB
    CLS(18)%DEF(1:6) = .TRUE.
    CLS(18)%F = 1.25_EB
    EVP_NCLSUSED = EVP_NCLASS

END SUBROUTINE EVP_BUILD_CLASSES


! ---------------------------------------------------------------------------
! Инициализация: звенья, маршруты, границы, агенты; вызывается из main.f90
! ---------------------------------------------------------------------------

SUBROUTINE EVAC_PLUS_INITIALIZE(NM)
   INTEGER, INTENT(IN) :: NM
   INTEGER :: S, K, N, NSD, KLOC, NL, QS(1)
   INTEGER, ALLOCATABLE :: VIS(:), BFSQ(:)
   INTEGER, ALLOCATABLE :: SEED_ARR(:)
   REAL(EB) :: UX, UY, XX, YY, LCOV

   IF (EVP_READY) RETURN
   IF (.NOT. EVP_ON) RETURN
   IF (.NOT. (EVACUATION_ONLY(NM) .AND. EVACUATION_GRID(NM))) RETURN
   IF (USE_MPI .AND. MYID /= PROCESS(NM)) RETURN

   ! Воспроизводимость: фиксированное зерно генератора
   CALL RANDOM_SEED(SIZE=NSD)
   ALLOCATE(SEED_ARR(NSD))
   SEED_ARR = EVP_SEED + (/ (K-1, K=1,NSD) /)
   CALL RANDOM_SEED(PUT=SEED_ARR)
   DEALLOCATE(SEED_ARR)

   ! Звенья: разбиение сегментов на отрезки базовой длины 1 м
   EVP_NLK = 0
   DO S = 1, EVP_NSG
      IF (SG_LEN(S) >= 0.05_EB) EVP_NLK = EVP_NLK + MAX(1, NINT(SG_LEN(S)/EVP_LINK_LEN))
   ENDDO
   ALLOCATE(LK_SEG(EVP_NLK)); ALLOCATE(LK_NEXT(EVP_NLK)); ALLOCATE(LK_KIND(EVP_NLK))
   ALLOCATE(LK_X0(EVP_NLK)); ALLOCATE(LK_Y0(EVP_NLK))
   ALLOCATE(LK_UX(EVP_NLK)); ALLOCATE(LK_UY(EVP_NLK))
    ALLOCATE(LK_LEN(EVP_NLK)); ALLOCATE(LK_B(EVP_NLK)); ALLOCATE(LK_D(EVP_NLK))
     ALLOCATE(LK_CNT(EVP_NLK)); ALLOCATE(LK_LAST(EVP_NLK))
     ALLOCATE(LK_MOV(EVP_NLK)); ALLOCATE(LK_OFF(EVP_NLK)); ALLOCATE(LK_CUR(EVP_NLK))
     ALLOCATE(LK_MC(EVP_NLK,EVP_NCLASS_MAX))
     ALLOCATE(EVP_WSV(EVP_NCHUNK,EVP_NLK)); ALLOCATE(EVP_WSFV(EVP_NCHUNK,EVP_NLK))
     ALLOCATE(LK_FA(EVP_NLK)); ALLOCATE(EVP_RFA(EVP_NLK)); ALLOCATE(LK_DERR(EVP_NLK)); ALLOCATE(LK_SYNC(EVP_NLK))
     ALLOCATE(LK_SV(EVP_NLK)); ALLOCATE(LK_SFV(EVP_NLK)); ALLOCATE(EVP_XCNT(EVP_NLK))
     LK_CNT = 0; LK_D = 0._EB; LK_MOV = 0; LK_OFF = 0; LK_MC = 0
     LK_FA = 0._EB; LK_DERR = 0._EB; LK_SYNC = .FALSE.

   KLOC = 0
   DO S = 1, EVP_NSG
      IF (SG_LEN(S) < 0.05_EB) THEN
         SG_LSTART(S) = 0; SG_NLINK(S) = 0
         CYCLE
      ENDIF
      NL = MAX(1, NINT(SG_LEN(S)/EVP_LINK_LEN))
      SG_LSTART(S) = KLOC + 1
      SG_NLINK(S) = NL
      UX = 0._EB; UY = 0._EB
      IF (SG_LEN(S) > 0._EB) THEN
         UX = (SG_X2(S)-SG_X1(S))/SG_LEN(S)
         UY = (SG_Y2(S)-SG_Y1(S))/SG_LEN(S)
      ENDIF
      DO N = 1, NL
         KLOC = KLOC + 1
         XX = SG_X1(S) + UX*SG_LEN(S)*REAL(N-1,EB)/REAL(NL,EB)
         YY = SG_Y1(S) + UY*SG_LEN(S)*REAL(N-1,EB)/REAL(NL,EB)
         LK_SEG(KLOC) = S
         LK_KIND(KLOC) = SG_KIND(S)
         LK_X0(KLOC) = XX; LK_Y0(KLOC) = YY
         LK_UX(KLOC) = UX; LK_UY(KLOC) = UY
         LK_LEN(KLOC) = SG_LEN(S)/REAL(NL,EB)
         LK_B(KLOC) = SG_B(S)
         LK_NEXT(KLOC) = KLOC + 1
         LK_LAST(KLOC) = (N == NL)
      ENDDO
      LK_NEXT(KLOC) = 0
   ENDDO

   ! Маршруты: расстояние до каждого выхода и следующая вершина (Беллман-Форд)
   ALLOCATE(EVP_DEXIT(EVP_NSGTOT,EVP_NEX))
   ALLOCATE(EVP_NH(EVP_NSGTOT,EVP_NEX))
   EVP_DEXIT = HUGE(1._EB)
   EVP_NH = 0
   DO N = 1, EVP_NEX
      EVP_DEXIT(EX_SG(N),N) = 0._EB
   ENDDO
   CALL EVP_BUILD_ROUTES
   DO S = 1, EVP_NSG
      QS = MINLOC(EVP_DEXIT(S,1:EVP_NEX))
      IF (EVP_DEXIT(S,QS(1)) >= HUGE(1._EB)) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVSG ',TRIM(SG_ID(S)),': no route to any exit'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
   ENDDO

   ! Проверка (класс, вид пути) по всем достижимым сегментам каждого источника
   ALLOCATE(VIS(EVP_NSGTOT)); ALLOCATE(BFSQ(EVP_NSGTOT))
   DO N = 1, EVP_NHR
      CALL EVP_SOURCE_SEGMENT(N, S)
      IF (S == 0) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVHR ',TRIM(HR_ID(N)),': rectangle covers no segment (check AUTO_GRAPH or &EVSG geometry'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      VIS = 0
      CALL EVP_BFS(S, VIS, BFSQ)
      DO S = 1, EVP_NSGTOT
         IF (VIS(S) == 0) CYCLE
         IF (SG_LEN(S) < 0.05_EB .OR. SG_KIND(S) == EVP_KIND_EXIT) CYCLE
        IF (SG_KIND(S) >= EVP_KIND_ESCD) CYCLE   ! R32: эскалатор использует горизонтальные параметры класса
         IF (.NOT. CLS(HR_IC(N))%DEF(SG_KIND(S))) THEN
            WRITE(MESSAGE,'(A,A,A,A,A,A)') 'ERROR: EVHR ',TRIM(HR_ID(N)),': class ',TRIM(CLS(HR_IC(N))%NAME), &
               ' has no parameters for path kind of segment ',TRIM(SG_ID(S))
            CALL SHUTDOWN(MESSAGE)
         ENDIF
      ENDDO
   ENDDO
   DEALLOCATE(VIS); DEALLOCATE(BFSQ)

   ! Покрытие источников звеньями (сухой прогон размещения)
   DO N = 1, EVP_NHR
      CALL EVP_SOURCE_COVERAGE(N, LCOV)
      IF (LCOV < 0.01_EB) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVHR ',TRIM(HR_ID(N)),': rectangle covers no segment links'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
   ENDDO

    ! Границы и агенты
    ALLOCATE(BND_QHEAD(EVP_NSGTOT)); ALLOCATE(BND_QTAIL(EVP_NSGTOT)); ALLOCATE(BND_QLEN(EVP_NSGTOT))
    ALLOCATE(BND_LEFT(EVP_NSGTOT)); ALLOCATE(BND_CROWD(EVP_NSGTOT))
    ALLOCATE(BND_RESID(EVP_NSGTOT)); ALLOCATE(BND_CR(EVP_NSGTOT,EVP_MAXPRE))
    ALLOCATE(BND_NPASS(EVP_NSGTOT)); ALLOCATE(BND_QMAX(EVP_NSGTOT)); ALLOCATE(BND_NEP(EVP_NSGTOT))
    ALLOCATE(BND_TWSUM(EVP_NSGTOT)); ALLOCATE(BND_TMAXW(EVP_NSGTOT)); ALLOCATE(BND_ACROWD(EVP_NSGTOT))
     ALLOCATE(BND_TSK_SIM(EVP_NSGTOT)); ALLOCATE(BND_TSK_EST(EVP_NSGTOT)); ALLOCATE(BND_TCR0(EVP_NSGTOT))
     ALLOCATE(BND_QD(EVP_NSGTOT))
     ALLOCATE(SG_NIN(EVP_NSGTOT)); ALLOCATE(SG_NOUT(EVP_NSGTOT)); ALLOCATE(SG_NPLACE(EVP_NSGTOT))
     ALLOCATE(SG_NEXIT(EVP_NSGTOT)); ALLOCATE(SG_NGONE(EVP_NSGTOT))
     SG_NIN = 0; SG_NOUT = 0; SG_NPLACE = 0; SG_NEXIT = 0; SG_NGONE = 0
     EVP_CLSGEN = 0; EVP_CLSEVAC = 0
    BND_QHEAD = 0; BND_QTAIL = 0; BND_QLEN = 0; BND_LEFT = .FALSE.; BND_CROWD = .FALSE.
    BND_RESID = 0._EB; BND_CR = 0._EB
    BND_NPASS = 0; BND_QMAX = 0; BND_NEP = 0
    BND_TWSUM = 0._EB; BND_TMAXW = 0._EB; BND_ACROWD = 0._EB
    BND_TSK_SIM = 0._EB; BND_TSK_EST = 0._EB; BND_TCR0 = 0._EB; BND_QD = 0._EB
    ALLOCATE(AG_X(EVP_NAGMAX)); ALLOCATE(AG_Y(EVP_NAGMAX)); ALLOCATE(AG_V(EVP_NAGMAX))
    ALLOCATE(AG_S(EVP_NAGMAX)); ALLOCATE(AG_LAT(EVP_NAGMAX)); ALLOCATE(AG_TOUT(EVP_NAGMAX))
    ALLOCATE(AG_TNEXT(EVP_NAGMAX)); ALLOCATE(AG_TW(EVP_NAGMAX))
     ALLOCATE(AG_LINK(EVP_NAGMAX)); ALLOCATE(AG_CLASS(EVP_NAGMAX)); ALLOCATE(AG_XIT(EVP_NAGMAX))
     ALLOCATE(AG_STATE(EVP_NAGMAX)); ALLOCATE(AG_ID(EVP_NAGMAX)); ALLOCATE(AG_QNEXT(EVP_NAGMAX))
     ALLOCATE(AG_ORDER(EVP_NAGMAX)); ALLOCATE(AG_POS(EVP_NAGMAX))
     ALLOCATE(AG_DIS(EVP_NAGMAX))
     ALLOCATE(AG_SOLD(EVP_NAGMAX)); ALLOCATE(AG_PEND(EVP_NAGMAX))
     ALLOCATE(AG_POVER(EVP_NAGMAX)); ALLOCATE(AG_PNSG(EVP_NAGMAX))
    ALLOCATE(AG_ROLE(EVP_NAGMAX)); ALLOCATE(AG_RST(EVP_NAGMAX)); ALLOCATE(AG_TRG(EVP_NAGMAX)); ALLOCATE(AG_WALK(EVP_NAGMAX)); ALLOCATE(AG_IMM(EVP_NAGMAX))
    ALLOCATE(AG_TBUD(EVP_NAGMAX)); ALLOCATE(AG_TEV(EVP_NAGMAX))
   AG_ROLE = 0; AG_RST = 0; AG_TRG = 0; AG_WALK = 0; AG_IMM = 0; AG_TBUD = 0._EB; AG_TEV = 0._EB
     AG_STATE = 2; AG_TNEXT = 0._EB; AG_TW = 0._EB; AG_DIS = 0; AG_PEND = 0
   EVP_NAG = EVP_NAGMAX
   EVP_FREE = 0
   DO K = EVP_NAGMAX, 1, -1
      AG_QNEXT(K) = EVP_FREE
      EVP_FREE = K
   ENDDO
   EVP_NALIVE = 0; EVP_NEVAC = 0; EVP_ILABEL = 0; EVP_TLAST = -1._EB
    IF (EVP_FLOW) CALL EVP_FLOW_INIT

   ! Источники с T_PRE <= T_BEGIN размещаются сразу, остальные активируются в своём шаге (R33a:
   ! условие T_PRE восстановлено в обеих моделях, в R33 источники размещались все сразу)
   DO N = 1, EVP_NHR
      IF (EVP_FLOW .AND. HR_TPRE(N) > T_END + 1.E-10_EB) THEN
         WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVHR ',TRIM(HR_ID(N)),': T_PRE exceeds T_END'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
      IF (HR_ISTATE(N) == 0 .AND. HR_TPRE(N) <= T_BEGIN + 1.E-10_EB) THEN
         IF (EVP_FLOW) THEN
            CALL EVP_FLOW_PLACE(N, T_BEGIN)
         ELSE
            CALL EVP_PLACE_SOURCE(N, T_BEGIN)
         END IF
      ENDIF
   ENDDO

   IF (EVP_RESCUE) THEN
      ALLOCATE(PR_PATH(2*EVP_NSGTOT+1, MAX(EVP_NPAIR,1)))
      CALL EVP_RESCUE_PLACE
   ENDIF
   EVP_READY = .TRUE.

END SUBROUTINE EVAC_PLUS_INITIALIZE


SUBROUTINE EVP_BUILD_ROUTES
   INTEGER :: IT, S, J, T, N
   REAL(EB) :: BEST, CAND
   LOGICAL :: CHANGED

   DO N = 1, EVP_NEX
      DO IT = 1, EVP_NSGTOT
         CHANGED = .FALSE.
         DO S = 1, EVP_NSG
            BEST = EVP_DEXIT(S,N)
            CAND = HUGE(1._EB)
            DO J = 1, 2
               T = SG_NXT(S,J)
               IF (T == 0) CYCLE
               IF (EVP_DEXIT(T,N) < HUGE(1._EB)) THEN
                  IF (SG_LEN(S) + EVP_DEXIT(T,N) < CAND) THEN
                     CAND = SG_LEN(S) + EVP_DEXIT(T,N)
                  ENDIF
               ENDIF
            ENDDO
            IF (CAND < BEST) THEN
               EVP_DEXIT(S,N) = CAND
               CHANGED = .TRUE.
               ! следующая вершина — аргмин
               DO J = 1, 2
                  T = SG_NXT(S,J)
                  IF (T == 0) CYCLE
                  IF (EVP_DEXIT(T,N) < HUGE(1._EB)) THEN
                     IF (ABS(SG_LEN(S) + EVP_DEXIT(T,N) - CAND) < 1.E-9_EB) EVP_NH(S,N) = T
                  ENDIF
               ENDDO
            ENDIF
         ENDDO
         IF (.NOT. CHANGED) EXIT
      ENDDO
   ENDDO
END SUBROUTINE EVP_BUILD_ROUTES


! Обход вперёд от сегмента S по ссылкам NEXT
SUBROUTINE EVP_BFS(S, VIS, BFSQ)
   INTEGER, INTENT(IN) :: S
   INTEGER, INTENT(INOUT) :: VIS(:), BFSQ(:)
   INTEGER :: IH, IT, J, T

   VIS = 0
   IH = 1; IT = 1
   VIS(S) = 1; BFSQ(1) = S
   DO WHILE (IH <= IT)
      T = BFSQ(IH)
      IH = IH + 1
      DO J = 1, 2
         IF (SG_NXT(T,J) == 0) CYCLE
         IF (VIS(SG_NXT(T,J)) == 0) THEN
            IT = IT + 1
            BFSQ(IT) = SG_NXT(T,J)
            VIS(SG_NXT(T,J)) = 1
         ENDIF
      ENDDO
   ENDDO
END SUBROUTINE EVP_BFS


! Сегмент размещения источника: первый сегмент, звенья которого покрыты прямоугольником
! R33b: допускается ли звено K для источника с вертикальным интервалом [Z1,Z2]:
! интервал звена [MIN(SG_Z,SG_Z2), MAX(SG_Z,SG_Z2)] должен пересекаться с [Z1,Z2] с допуском
! EPS_Z (плоские звенья SG_Z2=SG_Z на отметке источника проходят, чужой этаж - нет)
LOGICAL FUNCTION EVP_Z_OVERLAP(K, Z1, Z2)
   INTEGER, INTENT(IN) :: K
   REAL(EB), INTENT(IN) :: Z1, Z2
   REAL(EB) :: ZL1, ZL2
   REAL(EB), PARAMETER :: EPS_Z = 0.1_EB
   INTEGER :: S
   S = LK_SEG(K)
   ZL1 = MIN(SG_Z(S), SG_Z2(S)) - EPS_Z
   ZL2 = MAX(SG_Z(S), SG_Z2(S)) + EPS_Z
   EVP_Z_OVERLAP = (ZL2 >= Z1 .AND. ZL1 <= Z2)
END FUNCTION EVP_Z_OVERLAP



SUBROUTINE EVP_SOURCE_SEGMENT(N, S)
   INTEGER, INTENT(IN) :: N
   INTEGER, INTENT(OUT) :: S
   INTEGER :: K
   REAL(EB) :: T0, T1

   S = 0
   DO K = 1, EVP_NLK
      IF (.NOT. EVP_Z_OVERLAP(K, HR_Z1(N), HR_Z2(N))) CYCLE   ! R33b: только свой уровень
      CALL EVP_CLIP_LINK(K, HR_X1(N), HR_X2(N), HR_Y1(N), HR_Y2(N), T0, T1)
      IF (T1 > T0) THEN
         S = LK_SEG(K)
         RETURN
      ENDIF
   ENDDO
END SUBROUTINE EVP_SOURCE_SEGMENT


! Суммарная длина покрытия прямоугольника звеньями
SUBROUTINE EVP_SOURCE_COVERAGE(N, LCOV)
   INTEGER, INTENT(IN) :: N
   REAL(EB), INTENT(OUT) :: LCOV
   INTEGER :: K
   REAL(EB) :: T0, T1

   LCOV = 0._EB
   DO K = 1, EVP_NLK
      IF (.NOT. EVP_Z_OVERLAP(K, HR_Z1(N), HR_Z2(N))) CYCLE   ! R33b: только свой уровень
      CALL EVP_CLIP_LINK(K, HR_X1(N), HR_X2(N), HR_Y1(N), HR_Y2(N), T0, T1)
      IF (T1 > T0) LCOV = LCOV + (T1-T0)*LK_LEN(K)
   ENDDO
END SUBROUTINE EVP_SOURCE_COVERAGE


! Отсечение параметрического интервала звена прямоугольником (алгоритм Лянга-Барски)
SUBROUTINE EVP_CLIP_LINK(K, RX1, RX2, RY1, RY2, T0, T1)
   INTEGER, INTENT(IN) :: K
   REAL(EB), INTENT(IN) :: RX1, RX2, RY1, RY2
   REAL(EB), INTENT(OUT) :: T0, T1
   REAL(EB) :: P, Q, DX, DY

   T0 = 0._EB; T1 = 1._EB
   DX = LK_UX(K)*LK_LEN(K)
   DY = LK_UY(K)*LK_LEN(K)

   P = -DX; Q = -(RX1 - LK_X0(K))
   IF (EVP_CLIP_EDGE(P, Q, T0, T1)) THEN; T0 = 1._EB; T1 = 0._EB; RETURN; ENDIF
   P = DX; Q = RX2 - LK_X0(K)
   IF (EVP_CLIP_EDGE(P, Q, T0, T1)) THEN; T0 = 1._EB; T1 = 0._EB; RETURN; ENDIF
   P = -DY; Q = -(RY1 - LK_Y0(K))
   IF (EVP_CLIP_EDGE(P, Q, T0, T1)) THEN; T0 = 1._EB; T1 = 0._EB; RETURN; ENDIF
   P = DY; Q = RY2 - LK_Y0(K)
   IF (EVP_CLIP_EDGE(P, Q, T0, T1)) THEN; T0 = 1._EB; T1 = 0._EB; RETURN; ENDIF

   T0 = MAX(T0, 0._EB)
   T1 = MIN(T1, 1._EB)
   IF (T0 > T1) THEN
      T0 = 1._EB; T1 = 0._EB
   ENDIF
END SUBROUTINE EVP_CLIP_LINK


! Вспомогательная проверка ребра отсечения; TRUE — интервал пуст
LOGICAL FUNCTION EVP_CLIP_EDGE(P, Q, T0, T1)
   REAL(EB), INTENT(IN) :: P, Q
   REAL(EB), INTENT(INOUT) :: T0, T1
   REAL(EB) :: R

   EVP_CLIP_EDGE = .FALSE.
   IF (ABS(P) < 1.E-12_EB) THEN
      IF (Q < 0._EB) EVP_CLIP_EDGE = .TRUE.
      RETURN
   ENDIF
   R = Q/P
   IF (P < 0._EB) THEN
      T0 = MAX(T0, R)
   ELSE
      T1 = MIN(T1, R)
   ENDIF
END FUNCTION EVP_CLIP_EDGE


! Размещение источника: равномерно вдоль покрытия прямоугольника
SUBROUTINE EVP_PLACE_SOURCE(N, T)
    INTEGER, INTENT(IN) :: N
    REAL(EB), INTENT(IN) :: T
    INTEGER :: K, IEX(1), IPL
    REAL(EB) :: LCOV, DSPACE, ALOC, BLOC, SPAN, ACC, TG, SLOC, RR, WLAT

    CALL EVP_SOURCE_COVERAGE(N, LCOV)
    IF (LCOV < 0.01_EB) THEN
       WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVHR ',TRIM(HR_ID(N)),': rectangle covers no segment links'
       CALL SHUTDOWN(MESSAGE)
    ENDIF
    DSPACE = LCOV/REAL(HR_N(N),EB)
    IPL = 1
    ACC = 0._EB
    DO K = 1, EVP_NLK
       IF (.NOT. EVP_Z_OVERLAP(K, HR_Z1(N), HR_Z2(N))) CYCLE   ! R33b: только свой уровень
       CALL EVP_CLIP_LINK(K, HR_X1(N), HR_X2(N), HR_Y1(N), HR_Y2(N), ALOC, BLOC)
       IF (BLOC <= ALOC) CYCLE
       ALOC = ALOC*LK_LEN(K); BLOC = BLOC*LK_LEN(K)
       SPAN = BLOC - ALOC
       DO WHILE (IPL <= HR_N(N))
          TG = (REAL(IPL,EB)-0.5_EB)*DSPACE - ACC
          IF (TG >= SPAN - 1.E-9_EB) EXIT
          SLOC = ALOC + MAX(TG, 0._EB)
          IF (HR_IX(N) > 0) THEN
             IEX(1) = HR_IX(N)
          ELSE
             IEX = MINLOC(EVP_DEXIT(LK_SEG(K),1:EVP_NEX))
          ENDIF
          WLAT = MAX(0._EB, LK_B(K)*0.5_EB - 0.2_EB)
          CALL RANDOM_NUMBER(RR)
          CALL EVP_ADD_AGENT(K, SLOC, (2._EB*RR-1._EB)*WLAT, HR_IC(N), IEX(1), T)
          IPL = IPL + 1
       ENDDO
       ACC = ACC + SPAN
       IF (IPL > HR_N(N)) EXIT
    ENDDO
    HR_ISTATE(N) = 1
 END SUBROUTINE EVP_PLACE_SOURCE


! Добавление агента в свободный слот
SUBROUTINE EVP_ADD_AGENT(K, SLOC, LAT, IC, IEX, T)
    INTEGER, INTENT(IN) :: K, IC, IEX
    REAL(EB), INTENT(IN) :: SLOC, LAT, T
    INTEGER :: ISLOT
    REAL(EB) :: RPH

    IF (EVP_FREE == 0) CALL SHUTDOWN('ERROR: EVAC+ agent capacity exceeded')
    ISLOT = EVP_FREE
    EVP_FREE = AG_QNEXT(ISLOT)
    AG_LINK(ISLOT) = K
    AG_S(ISLOT) = MIN(SLOC, LK_LEN(K))
    AG_LAT(ISLOT) = LAT
    AG_CLASS(ISLOT) = IC
    AG_XIT(ISLOT) = IEX
    AG_STATE(ISLOT) = 0
    AG_V(ISLOT) = 0._EB
    AG_TOUT(ISLOT) = -1._EB
    AG_TW(ISLOT) = 0._EB
    AG_DIS(ISLOT) = 0
    AG_QNEXT(ISLOT) = 0
    SG_NPLACE(LK_SEG(K)) = SG_NPLACE(LK_SEG(K)) + 1
    EVP_CLSGEN(IC) = EVP_CLSGEN(IC) + 1
    IF (EVP_MODE == 1) THEN
       ! Блуждающий шаг: случайная фаза первого обновления; до него агент
       ! движется со скоростью свободного движения
       CALL RANDOM_NUMBER(RPH)
       AG_TNEXT(ISLOT) = T + RPH*EVP_DT
       AG_V(ISLOT) = EVP_SPEED(IC, LK_KIND(K), 0._EB, LK_B(K))
    ELSE
       AG_TNEXT(ISLOT) = T
    ENDIF
    EVP_ILABEL = EVP_ILABEL + 1
    AG_ID(ISLOT) = EVP_ILABEL
    EVP_NALIVE = EVP_NALIVE + 1
 END SUBROUTINE EVP_ADD_AGENT


! ---------------------------------------------------------------------------
! Шаг движка (постоянный либо блуждающий режим); вызывается из main.f90.
! Этап 6: обёртка пакетного режима — по завершении прогона (все источники
! размещены, живых агентов нет) фиксируется время последнего выхода,
! выполняются оставшиеся прогоны серии внутри одного вызова (сброс состояния,
! зерно SEED+(№-1), локальные часы от T_BEGIN), затем сводка и файл
! распределения. Ядро шага — EVP_STEP_CORE.
! ---------------------------------------------------------------------------

SUBROUTINE EVAC_PLUS_STEP(T)
   REAL(EB), INTENT(IN) :: T
   REAL(EB) :: TAU
   INTEGER :: N, R
   LOGICAL :: LPEND

   IF (.NOT. EVP_READY) RETURN
   CALL EVP_STEP_CORE(T)
   IF (EVP_BATCHDONE) RETURN
   IF (EVP_NALIVE > 0) RETURN
   ! Прогон завершён, только если все источники размещены и был хотя бы
   ! один выход (иначе — ожидание источников с T_PRE в будущем)
   LPEND = .FALSE.
   DO N = 1, EVP_NHR
      IF (HR_ISTATE(N) == 0) LPEND = .TRUE.
   ENDDO
   IF (LPEND) RETURN
   IF (EVP_TLAST < 0._EB .AND. .NOT. (EVP_RESCUE .AND. EVP_NDELIV > 0)) RETURN
   IF (EVP_RESCUE) THEN
      EVP_TSAMPR(EVP_BATCHRUN) = EVP_RSPRUN
      IF (EVP_BATCHRUN == 1) EVP_RSP1 = EVP_RSPRUN
   ENDIF
   EVP_TSAMP(EVP_BATCHRUN) = EVP_TLAST
   EVP_RUNSDONE = EVP_RUNSDONE + 1
   IF (EVP_RUNS <= 1) THEN
      EVP_BATCHDONE = .TRUE.
      ! R33c: MODE=FLOW, одиночный прогон, все люди эвакуированы и все источники размещены -
      ! расчёт завершается в этот момент штатным путём FDS: T_END сокращается до текущего
      ! времени, главный цикл выходит по условию T>=T_END со статусом NO_STOP (строка
      ! 'STOP: FDS completed successfully', обычный набор файлов). Только при отсутствии
      ! пожарных сеток и в однопроцессном запуске (NUMPROCS=1); при оставшихся людях, в WANDER (RUNS>1)
      ! и в агентной модели не действует - там расчёт идёт до T_END как раньше.
      IF (EVP_FLOW .AND. ALL(EVACUATION_ONLY) .AND. NUMPROCS == 1) THEN
         T_END = MIN(T_END, T)
         WRITE(LU_EVPOUT,'(A,F10.2,A)') '   Evacuation completed at, s: ',T,' (all agents evacuated)'
         IF (MYID == 0) THEN
            WRITE(MESSAGE,'(A,F10.2,A)') 'EVACUATION COMPLETED AT T = ',T,' s (all agents evacuated)'
            WRITE(LU_OUTPUT,'(A)') TRIM(MESSAGE)
         ENDIF
      ENDIF
      RETURN
   ENDIF
   ! Финальный блок расчётного протокола прогона 1 — до сброса состояния
   IF (EVP_PROTDT > 0._EB .AND. LU_EVPROT > 0 .AND. .NOT. EVP_PROTFIN) THEN
      CALL EVP_REFRESH_LINK_COUNTS
      CALL EVP_PROTOCOL_WRITE(MAX(EVP_TSTEP, 0._EB))
      EVP_PROTFIN = .TRUE.
   ENDIF
   ! Внутренние прогоны 2..EVP_RUNS: вывод по шагам отключён (EVP_OUTRUN)
   DO R = EVP_BATCHRUN+1, EVP_RUNS
      EVP_BATCHRUN = R
      CALL EVP_RESET_FOR_RUN(EVP_SEED + R - 1)
      IF (EVP_RESCUE) CALL EVP_RESCUE_PLACE
      TAU = T_BEGIN
      DO N = 1, EVP_NHR
         IF (HR_TPRE(N) <= T_BEGIN + 1.E-10_EB) CALL EVP_PLACE_SOURCE(N, T_BEGIN)
      ENDDO
      DO
         LPEND = .FALSE.
         DO N = 1, EVP_NHR
            IF (HR_ISTATE(N) == 0) LPEND = .TRUE.
         ENDDO
         IF (EVP_NALIVE == 0 .AND. .NOT. LPEND) EXIT
         TAU = TAU + EVP_DT
         IF (TAU - T_BEGIN > EVP_BATCH_TMAX) &
            CALL SHUTDOWN('ERROR: EVAC+ batch run did not finish within 86400 s (routing failure?)')
         CALL EVP_STEP_CORE(TAU)
      ENDDO
      EVP_TSAMP(R) = EVP_TLAST
      IF (EVP_RESCUE) EVP_TSAMPR(R) = EVP_RSPRUN
      EVP_RUNSDONE = EVP_RUNSDONE + 1
   ENDDO
   EVP_BATCHDONE = .TRUE.
   CALL EVP_BATCH_FINALIZE
END SUBROUTINE EVAC_PLUS_STEP


! Ядро шага: фазы 0-7 в фиксированном порядке (решение 24)
SUBROUTINE EVP_STEP_CORE(T)
   REAL(EB), INTENT(IN) :: T
   INTEGER :: I, K, NSG, N, ITER, IC, JP, J, JJ, IP, KT, CH, CLEN, I0, I1, OFF, IKC
   INTEGER(8) :: CLK0, CLK1, CLKS
   LOGICAL :: HANDOFF
   REAL(EB) :: S, V, OVER, DD, DBAL, DKIN, EPSD, RXI, VC

   IF (.NOT. EVP_READY) RETURN
   IF (EVP_OUTRUN) EVP_TSTEP = T
   IF (EVP_CLKRATE == 0) CALL SYSTEM_CLOCK(COUNT_RATE=EVP_CLKRATE)
    IF (EVP_FLOW) THEN
       CALL EVP_FLOW_STEP(T)
       RETURN
    ENDIF
   CALL SYSTEM_CLOCK(COUNT=CLKS)
   CLK0 = CLKS

   ! Размещение источников по времени начала движения
   DO N = 1, EVP_NHR
      IF (HR_ISTATE(N) == 0 .AND. T >= HR_TPRE(N) - 1.E-10_EB) CALL EVP_PLACE_SOURCE(N, T)
   ENDDO
   IF (EVP_NALIVE == 0) RETURN

    ! Снимок позиций на начало шага (синхронность, разд. 8 модели)
    AG_SOLD(1:EVP_NAG) = AG_S(1:EVP_NAG)
    CLEN = (EVP_NAG + EVP_NCHUNK - 1)/EVP_NCHUNK

    ! Фаза 0+1а: ожидание в очередях (t_з (15)) и целочисленные счётчики
    ! звеньев — один последовательный проход. Счётчики LK_CNT/основы LK_FA
    ! учитывают всех живых агентов (включая очередь — баланс звена); LK_MOV
    ! — только движущихся (состояние 0): плотность (8) по П7.2 определяется
    ! по вперёд идущим, стоящие в очереди не сгущают «хвост» до клампа 0.95
    ! (фиксация отладки R29d)
    LK_CNT = 0
    LK_MOV = 0
    LK_MC = 0; EVP_RFA = 0._EB
    EVP_XCNT = 0
    DO I = 1, EVP_NAG
       IF (AG_STATE(I) == 2 .OR. AG_STATE(I) == 5) CYCLE
       K = AG_LINK(I)
       IC = AG_CLASS(I)
       LK_CNT(K) = LK_CNT(K) + 1
       LK_MC(K,IC) = LK_MC(K,IC) + 1
       IF (AG_ROLE(I) == 1 .OR. AG_IMM(I) > 0) EVP_RFA(K) = EVP_RFA(K) + CLS(IC)%F   ! R32
       IF (AG_STATE(I) == 1) THEN
          AG_TW(I) = AG_TW(I) + EVP_DT
       ELSE
          LK_MOV(K) = LK_MOV(K) + 1
       ENDIF
    ENDDO

    ! Фаза 1б+2: LK_FA — класс-группированные суммы в фиксированном порядке
    ! классов (детерминизм при любом числе потоков); плотности звеньев;
    ! смещения срезов CSR-списков
    OFF = 0
    DO K = 1, EVP_NLK
       LK_FA(K) = 0._EB
       DO IC = 1, EVP_NCLASS_MAX
          IF (LK_MC(K,IC) > 0) LK_FA(K) = LK_FA(K) + REAL(LK_MC(K,IC),EB)*CLS(IC)%F
       ENDDO
       IF (LK_LEN(K) > 0._EB) THEN
          LK_D(K) = REAL(LK_CNT(K),EB)/(LK_B(K)*LK_LEN(K))
       ELSE
          LK_D(K) = 0._EB
       ENDIF
       LK_OFF(K) = OFF
       OFF = OFF + LK_MOV(K)
       LK_CUR(K) = LK_OFF(K)
    ENDDO

    ! Фаза 1в+1г: размещение движущихся агентов по звеньям и сортировка
    ! срезов по AG_S (равные AG_S — по убыванию слота) с обратным индексом
    ! AG_POS — детерминированный итоговый порядок; поиск NLOCAL ближайших
    ! вперёд идущих завершается досрочно (R31)
    DO I = 1, EVP_NAG
       IF (AG_STATE(I) /= 0 .AND. AG_STATE(I) /= 3 .AND. AG_STATE(I) /= 4) CYCLE   ! R32
       K = AG_LINK(I)
       LK_CUR(K) = LK_CUR(K) + 1
       AG_ORDER(LK_CUR(K)) = I
    ENDDO
    DO K = 1, EVP_NLK
       DO J = LK_OFF(K)+2, LK_OFF(K)+LK_MOV(K)
          JJ = AG_ORDER(J)
          IP = J - 1
          DO WHILE (IP >= LK_OFF(K)+1)
             KT = AG_ORDER(IP)
             IF (AG_S(KT) < AG_S(JJ)) EXIT
             IF (AG_S(KT) == AG_S(JJ) .AND. KT > JJ) EXIT
             AG_ORDER(IP+1) = KT
             IP = IP - 1
          ENDDO
          AG_ORDER(IP+1) = JJ
       ENDDO
       DO J = LK_OFF(K)+1, LK_OFF(K)+LK_MOV(K)
          AG_POS(AG_ORDER(J)) = J - LK_OFF(K)
       ENDDO
    ENDDO
    CALL SYSTEM_CLOCK(COUNT=CLK1)
    EVP_TPH(1) = EVP_TPH(1) + REAL(CLK1-CLK0,EB)/REAL(EVP_CLKRATE,EB)
    CLK0 = CLK1

    ! Фаза 3а: скорость и перемещение — единственная параллельная область
    ! шага (R31: стоимость барьеров области на каждом из тысяч шагов
    ! превышает работу счётных фаз; распараллеливается только проход
    ! наибольшей работы). Обход — по фиксированным отрезкам слотов: строки
    ! EVP_WSV/EVP_WSFV заполняются своим отрезком, свёртка фазы 6 в
    ! фиксированном порядке отрезков даёт результат, не зависящий от числа
    ! потоков, и устраняет полный проход по агентам в фазе 6; в блуждающем
    ! режиме область неактивна (один поток, последовательный вызов
    ! RANDOM_NUMBER). Плотности читаются из снимка позиций AG_SOLD на
    ! начало шага — синхронное обновление состояния всех агентов (разд. 8
    ! мат. модели); достигшие границы помечаются AG_PEND и ставятся в
    ! очереди фазой 3б. Скорость — от локальной плотности (8) при
    ! NLOCAL>0, иначе от счётной плотности звена; при активной
    ! ресинхронизации (разд. 9 модели) — от балансной плотности звена.
    ! Режим разуплотнения (R29d, разд. 7 модели): агент, выходящий из
    ! скопления или очереди, ограничен V <= V_qmax = a*V0 вида пути
    ! текущего участка до плотности ниже D0 и свободного пути впереди.
    ! Поиск ближайших вперёд идущих — по упорядоченному срезу звена с
    ! ранним завершением (R31)
!$OMP PARALLEL IF (EVP_MODE == 0) &
!$OMP& PRIVATE(I,K,IC,KT,CH,I0,I1,S,V,DD,VC,RXI,OVER,NSG,IKC)
!$OMP DO SCHEDULE(STATIC)
    DO CH = 1, EVP_NCHUNK
      I0 = (CH-1)*CLEN + 1
      I1 = MIN(CH*CLEN, EVP_NAG)
      EVP_WSV(CH,1:EVP_NLK) = 0._EB
      EVP_WSFV(CH,1:EVP_NLK) = 0._EB
      DO I = I0, I1
         IF (AG_STATE(I) /= 0) CYCLE
         K = AG_LINK(I)
         DD = EVP_DENSITY_OF(I, K)
         IF (EVP_MODE == 1) THEN
            IF (T >= AG_TNEXT(I) - 0.5_EB*EVP_DT) THEN
            AG_V(I) = EVP_AGENT_SPEED(I, K, DD)
               CALL RANDOM_NUMBER(RXI)
               ! кумулятивное расписание: разобщение моментов обновления без
               ! систематического смещения среднего интервала
               AG_TNEXT(I) = MAX(AG_TNEXT(I) + EVP_DT*(1._EB + (2._EB*RXI-1._EB)*EVP_WANDER_XI), T)
            ENDIF
            V = AG_V(I)
         ELSE
            V = EVP_AGENT_SPEED(I, K, DD)
            AG_V(I) = V
         ENDIF
         IKC = LK_KIND(K)
         IF (IKC >= EVP_KIND_ESCD) IKC = 1
         IF (AG_DIS(I) == 1) THEN
            IF (DD < CLS(AG_CLASS(I))%D0(IKC) .AND. EVP_AHEAD_GAP(I, K) > EVP_RELAX) THEN
               AG_DIS(I) = 0
            ELSE
               VC = CLS(AG_CLASS(I))%AV(IKC)*CLS(AG_CLASS(I))%V0(IKC)/60._EB
               IF (V > VC) THEN
                  V = VC
                  AG_V(I) = VC
               ENDIF
            ENDIF
         ENDIF
         ! клеймо скопления: балансная плотность звена выше D_max (реальный
         ! затор, а не подход к короткой очереди — локальная плотность через
         ! очередь агрегатов переноса завышается и непригодна как триггер)
         IF (LK_LEN(K) > 0._EB) THEN
            IF (LK_FA(K)/(LK_B(K)*LK_LEN(K)) > EVP_DMAX_M2) AG_DIS(I) = 1
         ENDIF
        S = AG_SOLD(I) + V*(EVP_DT + AG_TBUD(I))
        AG_TBUD(I) = 0._EB   ! R32: перенос остатка времени шага после события спасения
        DO
           IF (S < LK_LEN(K)) EXIT
            IF (LK_LAST(K)) THEN
               ! достиг границы участка: отложенная постановка в очередь (фаза 3б)
               OVER = S - LK_LEN(K)
               NSG = EVP_NH(LK_SEG(K), AG_XIT(I))
               IF (NSG <= 0) CALL SHUTDOWN('ERROR: EVAC+ routing failure at segment end')
               AG_PEND(I) = 1
               AG_POVER(I) = OVER
               AG_PNSG(I) = NSG
               EXIT
            ENDIF
           S = S - LK_LEN(K)
           K = LK_NEXT(K)
        ENDDO
        IF (AG_PEND(I) == 0) THEN
           AG_LINK(I) = K
           AG_S(I) = S
        ENDIF
        ! вклад агента в суммы фазы 6 (финальное звено; ожидающему
        ! постановки AG_PEND звено не менялось)
        KT = K
        IF (AG_PEND(I) == 1) KT = AG_LINK(I)
        EVP_WSV(CH,KT) = EVP_WSV(CH,KT) + AG_V(I)
        EVP_WSFV(CH,KT) = EVP_WSFV(CH,KT) + CLS(AG_CLASS(I))%F*AG_V(I)
      ENDDO
    ENDDO
!$OMP END DO
!$OMP END PARALLEL
    CALL SYSTEM_CLOCK(COUNT=CLK1)
    EVP_TPH(2) = EVP_TPH(2) + REAL(CLK1-CLK0,EB)/REAL(EVP_CLKRATE,EB)
    CLK0 = CLK1

    ! Фаза 3б: постановка достигших границы в очереди — последовательный
    ! проход в порядке слотов; порядок очередей не зависит от числа потоков
    DO I = 1, EVP_NAG
       IF (AG_PEND(I) == 1) THEN
          AG_PEND(I) = 0
          CALL EVP_QUEUE_APPEND(AG_PNSG(I), I, AG_POVER(I), .TRUE.)
       ENDIF
    ENDDO
    CALL SYSTEM_CLOCK(COUNT=CLK1)
    EVP_TPH(3) = EVP_TPH(3) + REAL(CLK1-CLK0,EB)/REAL(EVP_CLKRATE,EB)
    CLK0 = CLK1

    ! Фаза 3с (R32): рейсовый движок спасения — таймеры, назначения, движение персонала
    IF (EVP_RESCUE) CALL EVP_RESCUE_STEP(T)

    ! Фаза 4: пересчёт счётчиков после перемещений (для контроля места на
    ! границах) — один последовательный проход; LK_FA — класс-группированные
    ! суммы в фиксированном порядке классов (R31)
    LK_CNT = 0
    LK_MC = 0; EVP_RFA = 0._EB
    DO I = 1, EVP_NAG
       IF (AG_STATE(I) == 2 .OR. AG_STATE(I) == 5) CYCLE
       K = AG_LINK(I)
       IC = AG_CLASS(I)
       LK_CNT(K) = LK_CNT(K) + 1
       LK_MC(K,IC) = LK_MC(K,IC) + 1
       IF (AG_ROLE(I) == 1 .OR. AG_IMM(I) > 0) EVP_RFA(K) = EVP_RFA(K) + CLS(IC)%F   ! R32
    ENDDO
    DO K = 1, EVP_NLK
       LK_FA(K) = 0._EB
       DO IC = 1, EVP_NCLASS_MAX
          IF (LK_MC(K,IC) > 0) LK_FA(K) = LK_FA(K) + REAL(LK_MC(K,IC),EB)*CLS(IC)%F
       ENDDO
    ENDDO
    CALL SYSTEM_CLOCK(COUNT=CLK1)
    EVP_TPH(4) = EVP_TPH(4) + REAL(CLK1-CLK0,EB)/REAL(EVP_CLKRATE,EB)
    CLK0 = CLK1

    ! Фаза 5: границы — пропуск из очередей в пределах лимитов (формула (6) модели)
    DO ITER = 1, EVP_NSGTOT
       HANDOFF = .FALSE.
       CALL EVP_BOUNDARY_SWEEP(T, HANDOFF, ITER)
       IF (.NOT. HANDOFF) EXIT
    ENDDO
    CALL SYSTEM_CLOCK(COUNT=CLK1)
    EVP_TPH(5) = EVP_TPH(5) + REAL(CLK1-CLK0,EB)/REAL(EVP_CLKRATE,EB)
    CLK0 = CLK1

    ! Фаза 6: контроль кумулятивной ошибки плотностей (разд. 9 модели).
    ! Dбал — по суммарной площади проекций; Dкин — по фактическим скоростям.
    ! Ресинхронизация применяется только в блуждающем режиме (имитационно-
    ! плотностная спецификация П8); в постоянном режиме диагностика только
    ! накапливается, численная схема неизменна (условие воспроизводимости
    ! В1). Число живых на звене — LK_CNT минус ушедшие через выходы в этом
    ! шаге (EVP_XCNT); суммы скоростей — свёртка строк отрезков фазы 3а
    ! в фиксированном порядке отрезков
    DO K = 1, EVP_NLK
       LK_SV(K) = 0._EB
       LK_SFV(K) = 0._EB
       DO CH = 1, EVP_NCHUNK
          LK_SV(K) = LK_SV(K) + EVP_WSV(CH,K)
          LK_SFV(K) = LK_SFV(K) + EVP_WSFV(CH,K)
       ENDDO
    ENDDO
    DO K = 1, EVP_NLK
       IF (LK_LEN(K) <= 0._EB .OR. LK_CNT(K) - EVP_XCNT(K) < 1) THEN
          LK_SYNC(K) = .FALSE.
          CYCLE
       ENDIF
       DBAL = LK_FA(K)/(LK_B(K)*LK_LEN(K))
       IF (DBAL < 1.E-12_EB .OR. LK_SV(K) <= 1.E-12_EB) THEN
          LK_SYNC(K) = .FALSE.
          CYCLE
       ENDIF
       DKIN = LK_SFV(K)*REAL(LK_CNT(K) - EVP_XCNT(K),EB)/(LK_B(K)*LK_LEN(K)*LK_SV(K))
       EPSD = ABS(DBAL-DKIN)/DBAL
       EVP_ESUM = EVP_ESUM + EPSD
       EVP_ECNT = EVP_ECNT + 1
       IF (EPSD > LK_DERR(K)) LK_DERR(K) = EPSD
        IF (EPSD > EVP_EPS_BAL .AND. EVP_MODE == 1) THEN
           LK_SYNC(K) = .TRUE.
           EVP_NRESYNC = EVP_NRESYNC + 1
        ELSE
           LK_SYNC(K) = .FALSE.
        ENDIF
      ENDDO

       ! Расчётный протокол движка на контрольные моменты времени (этап 3);
       ! строки подписываются фактическим моментом T. В пакетном режиме
       ! протокол ведётся только для прогона 1 (EVP_OUTRUN)
       IF (EVP_OUTRUN .AND. EVP_PROTDT > 0._EB) THEN
          IF (T >= EVP_TPROT - 1.E-10_EB) THEN
             CALL EVP_PROTOCOL_WRITE(T)
             EVP_TPROT = (FLOOR(T/EVP_PROTDT)+1._EB)*EVP_PROTDT
          ENDIF
       ENDIF
      CALL SYSTEM_CLOCK(COUNT=CLK1)
      EVP_TPH(6) = EVP_TPH(6) + REAL(CLK1-CLK0,EB)/REAL(EVP_CLKRATE,EB)
      CLK0 = CLK1

     ! Стеновое время шага (этап 4): метрика масштабирования OpenMP;
     ! в пакетном режиме накапливается по всем прогонам серии
     EVP_TWALL = EVP_TWALL + REAL(CLK0-CLKS,EB)/REAL(EVP_CLKRATE,EB)
     EVP_NSTEPS = EVP_NSTEPS + 1

  END SUBROUTINE EVP_STEP_CORE


! Сброс состояния между прогонами пакета (этап 6, решение 15): возврат
! счётчиков звеньев/границ/участков, очередей, агентов и источников к
! состоянию после инициализации; новые выделения памяти не выполняются.
! Зерно генератора — SEED+(номер прогона-1)
SUBROUTINE EVP_RESET_FOR_RUN(SEEDRUN)
   INTEGER, INTENT(IN) :: SEEDRUN
   INTEGER :: K, NSD
   INTEGER, ALLOCATABLE :: SEED_ARR(:)

   CALL RANDOM_SEED(SIZE=NSD)
   ALLOCATE(SEED_ARR(NSD))
   SEED_ARR = SEEDRUN + (/ (K-1, K=1,NSD) /)
   CALL RANDOM_SEED(PUT=SEED_ARR)
   DEALLOCATE(SEED_ARR)

   LK_CNT = 0; LK_D = 0._EB; LK_MOV = 0; LK_MC = 0; EVP_XCNT = 0
   LK_FA = 0._EB; LK_DERR = 0._EB; LK_SYNC = .FALSE.
   BND_QHEAD = 0; BND_QTAIL = 0; BND_QLEN = 0
   BND_LEFT = .FALSE.; BND_CROWD = .FALSE.
   BND_RESID = 0._EB; BND_CR = 0._EB
   BND_NPASS = 0; BND_QMAX = 0; BND_NEP = 0
   BND_TWSUM = 0._EB; BND_TMAXW = 0._EB; BND_ACROWD = 0._EB
   BND_TSK_SIM = 0._EB; BND_TSK_EST = 0._EB; BND_TCR0 = 0._EB; BND_QD = 0._EB
   SG_NIN = 0; SG_NOUT = 0; SG_NPLACE = 0; SG_NEXIT = 0; SG_NGONE = 0
   EVP_CLSGEN = 0; EVP_CLSEVAC = 0; EVP_CLSTLAST = -1._EB
   EX_CNT = 0; EX_TLAST = -1._EB
   EVP_NALIVE = 0; EVP_NEVAC = 0; EVP_ILABEL = 0; EVP_TLAST = -1._EB
   EVP_NRESYNC = 0; EVP_ESUM = 0._EB; EVP_ECNT = 0
   AG_STATE = 2; AG_PEND = 0; AG_DIS = 0
   EVP_FREE = 0
   DO K = EVP_NAGMAX, 1, -1
      AG_QNEXT(K) = EVP_FREE
      EVP_FREE = K
   ENDDO
   IF (EVP_NHR > 0) HR_ISTATE = 0
   AG_ROLE = 0; AG_WALK = 0; AG_IMM = 0; AG_TBUD = 0._EB
   EVP_OUTRUN = .FALSE.
END SUBROUTINE EVP_RESET_FOR_RUN


! Сводка пакета (этап 6): сортировка выборки, квантиль — k-я порядковая
! статистика, k = ceil(P*ND) (стандартная эмпирическая обратная функции
! распределения; допуск против ошибок представления P), статистика выборки.
! Файл CHID_evac_dist.csv: полная выборка (первичные данные экспертизы и
! будущего модуля аналитического вывода) + блок Summary. Протокольное число
! — только квантиль; медиана и P=0.95 вычисляются справочно для evac.out
SUBROUTINE EVP_BATCH_FINALIZE
   INTEGER :: N, J, ND, K95
   REAL(EB) :: TV, SS

   ND = MIN(EVP_RUNSDONE, EVP_RUNS)
   IF (ND < 1) RETURN
   EVP_TSORT(1:ND) = EVP_TSAMP(1:ND)
   DO J = 2, ND
      TV = EVP_TSORT(J)
      N = J - 1
      DO WHILE (N >= 1)
         IF (EVP_TSORT(N) <= TV) EXIT
         EVP_TSORT(N+1) = EVP_TSORT(N)
         N = N - 1
      ENDDO
      EVP_TSORT(N+1) = TV
   ENDDO
   EVP_QK = ND - INT((1._EB-EVP_PROB)*REAL(ND,EB) + 1.E-9_EB)
   EVP_QK = MIN(MAX(EVP_QK,1),ND)
   EVP_SQ = EVP_TSORT(EVP_QK)
   EVP_SMIN = EVP_TSORT(1)
   EVP_SMAX = EVP_TSORT(ND)
   EVP_SMEAN = SUM(EVP_TSORT(1:ND))/REAL(ND,EB)
   EVP_SSIG = 0._EB
   IF (ND >= 2) THEN
      SS = 0._EB
      DO N = 1, ND
         SS = SS + (EVP_TSORT(N)-EVP_SMEAN)**2
      ENDDO
      EVP_SSIG = SQRT(SS/REAL(ND-1,EB))
   ENDIF
   IF (MOD(ND,2) == 1) THEN
      EVP_SMED = EVP_TSORT((ND+1)/2)
   ELSE
      EVP_SMED = 0.5_EB*(EVP_TSORT(ND/2)+EVP_TSORT(ND/2+1))
   ENDIF
   K95 = ND - INT(0.05_EB*REAL(ND,EB) + 1.E-9_EB)
   K95 = MIN(MAX(K95,1),ND)
   EVP_SQ95 = EVP_TSORT(K95)

   IF (EVP_RESCUE) CALL EVP_RESCUE_BATCH
   LU_EVPDIST = GET_FILE_NUMBER()
   OPEN(LU_EVPDIST, FILE=TRIM(CHID)//'_evac_dist.csv', FORM='FORMATTED', STATUS='REPLACE')
   WRITE(LU_EVPDIST,'(A)') 'Run,Seed,T_evac_s'
   DO N = 1, ND
      WRITE(LU_EVPDIST,'(I0,A,I0,A,F10.2)') N,',',EVP_SEED+N-1,',',EVP_TSAMP(N)
   ENDDO
   WRITE(LU_EVPDIST,'(A)') ' '
   WRITE(LU_EVPDIST,'(A,I0)')    'Summary,N_runs,',ND
   WRITE(LU_EVPDIST,'(A,F8.4)')  'Summary,P,',EVP_PROB
   WRITE(LU_EVPDIST,'(A,I0)')    'Summary,k_index,',EVP_QK
   WRITE(LU_EVPDIST,'(A,F10.2)') 'Summary,T_quantile_s,',EVP_SQ
   WRITE(LU_EVPDIST,'(A,F10.2)') 'Summary,T_min_s,',EVP_SMIN
   WRITE(LU_EVPDIST,'(A,F10.2)') 'Summary,T_max_s,',EVP_SMAX
   WRITE(LU_EVPDIST,'(A,F10.2)') 'Summary,T_mean_s,',EVP_SMEAN
   IF (ND >= 2) WRITE(LU_EVPDIST,'(A,F10.2)') 'Summary,T_sigma_s,',EVP_SSIG
   IF (EVP_MODE == 1) THEN
      WRITE(LU_EVPDIST,'(A)') 'Summary,Mode,WANDER'
   ELSE
      WRITE(LU_EVPDIST,'(A)') 'Summary,Mode,FIXED'
   ENDIF
   WRITE(LU_EVPDIST,'(A,I0)')    'Summary,Seed_base,',EVP_SEED
   CLOSE(LU_EVPDIST)
   LU_EVPDIST = 0
   EVP_DISTWRIT = .TRUE.
END SUBROUTINE EVP_BATCH_FINALIZE


! Плотность для скорости агента I, чел./м2 (своего класса): локальная (8),
! счётная звена либо балансная при активной ресинхронизации (разд. 9 модели)
FUNCTION EVP_DENSITY_OF(I, K) RESULT(DD)
   INTEGER, INTENT(IN) :: I, K
   REAL(EB) :: DD

   IF (LK_SYNC(K)) THEN
      DD = (LK_FA(K)/(LK_B(K)*LK_LEN(K)))/CLS(AG_CLASS(I))%F
   ELSEIF (EVP_NLOCAL > 0) THEN
      DD = EVP_LOCAL_D(I, K)/CLS(AG_CLASS(I))%F
   ELSE
      DD = LK_D(K)
   ENDIF
END FUNCTION EVP_DENSITY_OF


! Расстояние вдоль пути от агента I до ближайшего впереди идущего, м (R29d:
! условие снятия ограничения разуплотнения); при отсутствии — HUGE.
! Позиции — из снимка на начало шага (AG_SOLD, синхронность разд. 8 модели).
! R31: список звена упорядочен по AG_S — первый подходящий впереди идущий
! и есть ближайший, полный обход цепочек не требуется
REAL(EB) FUNCTION EVP_AHEAD_GAP(I, K0)
    INTEGER, INTENT(IN) :: I, K0
    INTEGER :: K, J, JJ
    REAL(EB) :: BASE, DTMP

    EVP_AHEAD_GAP = HUGE(1._EB)
    BASE = -AG_SOLD(I)
    K = K0
    J = LK_OFF(K) + AG_POS(I) + 1
    DO WHILE (K /= 0 .AND. EVP_AHEAD_GAP >= HUGE(1._EB))
       DO WHILE (J <= LK_OFF(K) + LK_MOV(K))
          JJ = AG_ORDER(J)
          DTMP = BASE + AG_SOLD(JJ)
          IF (DTMP > 1.E-6_EB) THEN
             EVP_AHEAD_GAP = DTMP
             EXIT
          ENDIF
          J = J + 1
       ENDDO
       IF (EVP_AHEAD_GAP < HUGE(1._EB)) EXIT
       IF (LK_LAST(K)) EXIT
       BASE = BASE + LK_LEN(K)
       K = LK_NEXT(K)
       IF (K == 0) EXIT
       J = LK_OFF(K) + 1
    ENDDO
END FUNCTION EVP_AHEAD_GAP


! Локальная плотность (8): (n-1)*f/(b*dL) по n ближайшим вперёд идущим агентам
! в пределах текущего сегмента; для неоднородных потоков суммируются площади
! проекции f_j конкретных агентов группы; возврат в м2/м2 (0 — впереди свободно).
! Позиции — из снимка на начало шага (AG_SOLD, синхронность разд. 8 модели).
! R31: обход упорядоченного по AG_S среза звена от преемника агента I —
! первые n подряд идущих и есть ближайшие; выход при наборе n (раннее
! завершение, эквивалентно усечению отсортированного массива R30)
REAL(EB) FUNCTION EVP_LOCAL_D(I, K0)
    INTEGER, INTENT(IN) :: I, K0
    INTEGER :: K, J, JJ, NA, M
    REAL(EB) :: DTMP, BASE, DARR(32), DN, D1, FI, FSUM
    REAL(EB) :: FARR(32)
    LOGICAL :: FHOM

    NA = 0
    BASE = -AG_SOLD(I)
    K = K0
    J = LK_OFF(K) + AG_POS(I) + 1
    SCAN_LINKS: DO WHILE (K /= 0 .AND. NA < EVP_NLOCAL)
       DO WHILE (J <= LK_OFF(K) + LK_MOV(K))
          IF (NA >= 32) EXIT
          JJ = AG_ORDER(J)
          DTMP = BASE + AG_SOLD(JJ)
          IF (DTMP > 1.E-6_EB) THEN
             NA = NA + 1
             DARR(NA) = DTMP
             FARR(NA) = CLS(AG_CLASS(JJ))%F
          ENDIF
          J = J + 1
       ENDDO
       IF (LK_LAST(K)) EXIT SCAN_LINKS
       BASE = BASE + LK_LEN(K)
       K = LK_NEXT(K)
       IF (K == 0) EXIT SCAN_LINKS
       J = LK_OFF(K) + 1
    ENDDO SCAN_LINKS

   EVP_LOCAL_D = 0._EB
   IF (NA >= 2 .AND. EVP_NLOCAL >= 2) THEN
      IF (NA > EVP_NLOCAL) NA = EVP_NLOCAL
      DN = DARR(NA)
      D1 = DARR(1)
      FI = CLS(AG_CLASS(I))%F
      ! Однородная группа: точное воспроизведение (n-1)*f (воспроизводимость В1)
      FHOM = .TRUE.
      DO M = 1, NA-1
         IF (FARR(M) /= FI) THEN
            FHOM = .FALSE.
            EXIT
         ENDIF
      ENDDO
      IF (FHOM) THEN
         FSUM = REAL(NA-1,EB)*FI
      ELSE
         FSUM = SUM(FARR(1:NA-1))
      ENDIF
      IF (DN - D1 > 1.E-6_EB) THEN
         EVP_LOCAL_D = MIN(0.95_EB, FSUM/(LK_B(K0)*(DN-D1)))
      ELSE
         EVP_LOCAL_D = 0.95_EB
      ENDIF
   ENDIF
END FUNCTION EVP_LOCAL_D


! Один проход по границам; HANDOFF — были ли передачи в следующие очереди;
! ITER — номер прохода в шаге (кредиты П8.8 пополняются один раз за шаг)
SUBROUTINE EVP_BOUNDARY_SWEEP(T, HANDOFF, ITER)
   REAL(EB), INTENT(IN) :: T
   LOGICAL, INTENT(INOUT) :: HANDOFF
   INTEGER, INTENT(IN) :: ITER
   INTEGER :: B, P, NSG2, K1, IK, IK2, IEX, J, JJ, S2, KL, P2, PPRE, PB, PP, JBEST, OLDSG
   REAL(EB) :: Q, Q2, FI, DUP, FUP, CAP, CRBEST, DD2, JSUM
   REAL(EB) :: JARR(EVP_MAXPRE)
   LOGICAL :: CROWD, IONLY, PRESENT(EVP_MAXPRE), ESCB
   REAL(EB) :: FC, FIQ, FIR

   DO B = 1, EVP_NSGTOT
      P = BND_QHEAD(B)
      IF (P == 0) THEN
         BND_RESID(B) = 0._EB      ! без очереди накопленный остаток не сохраняется
         IF (BND_CROWD(B)) CALL EVP_CROWD_EVENT(B, T, .TRUE.)
         CYCLE
      ENDIF
      IF (SG_KIND(B) == EVP_KIND_EXIT) THEN
         IK = 2                                ! выход — проём (П2.8)
         IONLY = EX_IONLY(B-EVP_NSG)           ! выход только со счётом: без лимита (6)
      ELSE
         IK = SG_KIND(B)
         IF (IK >= EVP_KIND_ESCD) IK = 1
         IONLY = .FALSE.
         ESCB = SG_KIND(B) >= EVP_KIND_ESCD   ! R32: граница входа на эскалатор
      ENDIF

      FC = CLS(AG_CLASS(P))%F
      IF (AG_ROLE(P) == 1) FC = CLS(EVP_IC_STAFF)%F   ! R32: пара — двое людей
      CROWD = .FALSE.
      IF (ESCB) THEN
         ! R32: лимит входа на эскалатор — N_ent = OCCUPANCY*(V_BELT/0.4)*(WIDTH/1.0) чел/с,
         ! накопление в человеках; режим скопления не применяется
         IF (ITER == 1) BND_RESID(B) = BND_RESID(B) + SG_OCC(B)*SG_VBELT(B)/EVP_ESC_STEP*SG_B(B)*EVP_DT
      ELSE
      IF (.NOT. IONLY) THEN
         ! Режим границы (П6.5-П6.6, П8.8): скопление образуется, когда суммарная
         ! транспортная способность питающих потоков D*V*b превышает пропускную
         ! способность границы q_max*c/f; тогда плотность у границы достигает
         ! 0.9 м2/м2 и пропуск ведётся с интенсивностью q_Dmax (П2.8)
         IF (SG_NPRE(B) <= 1) THEN
            S2 = SG_PRE(B,1)
            IF (S2 > 0 .AND. SG_LSTART(S2) == 0 .AND. BND_QLEN(S2) > 0) THEN
               ! Питающий поток пришёл через сквозной проём с очередью:
               ! фактическая подача ограничена разрядом очереди проёма,
               ! а не транспортной способностью звена выше по потоку
               ! (сужение ROOM1->DOOR1->ROOM2 иначе даёт ложные
               ! прерывистые скопления на входе ROOM2)
               IF (SG_KIND(S2) == EVP_KIND_EXIT) THEN
                  IK2 = 2
               ELSE
                  IK2 = SG_KIND(S2)
               ENDIF
               IF (BND_CROWD(S2)) THEN
                  Q2 = EVP_QDMAX_OF(IK2, SG_B(S2))
               ELSE
                  Q2 = EVP_QMAX(IK2)
               ENDIF
                  FUP = Q2*SG_B(S2)/(60._EB*FC)                           ! чел/с
            ELSE
               K1 = AG_LINK(P)
               DUP = REAL(LK_CNT(K1),EB)/(LK_B(K1)*LK_LEN(K1))
               FUP = DUP*EVP_AGENT_SPEED(P, K1, DUP)*LK_B(K1)  ! чел/с
            ENDIF
         ELSE
            ! слияние: сумма транспортных способностей питающих потоков (П8.8)
            FUP = 0._EB
            DO J = 1, SG_NPRE(B)
               JARR(J) = 0._EB
               PRESENT(J) = .FALSE.
               S2 = SG_PRE(B,J)
               P2 = P
               DO WHILE (P2 /= 0)
                  IF (LK_SEG(AG_LINK(P2)) == S2) THEN
                     PRESENT(J) = .TRUE.
                     EXIT
                  ENDIF
                  P2 = AG_QNEXT(P2)
               ENDDO
               IF (.NOT. PRESENT(J)) CYCLE
               KL = SG_LSTART(S2) + SG_NLINK(S2) - 1
               DD2 = REAL(LK_CNT(KL),EB)/(LK_B(KL)*LK_LEN(KL))
               JARR(J) = DD2*EVP_AGENT_SPEED(P2, KL, DD2)*LK_B(KL)
               FUP = FUP + JARR(J)
            ENDDO
         ENDIF
         CAP = EVP_QMAX(IK)*SG_B(B)/(60._EB*FC)                      ! чел/с
         IF (FUP > CAP + 1.E-9_EB) THEN
            Q = EVP_QDMAX_OF(IK, SG_B(B))
            CROWD = .TRUE.
         ELSE
            Q = EVP_QMAX(IK)
         ENDIF
         ! Лимит площади за шаг с переносом дробного остатка (формула (6));
         ! начисляется один раз за шаг (ITER=1): повторные проходы фазы 5 —
         ! каскадные передачи в пределах того же интервала dT
         IF (ITER == 1) BND_RESID(B) = BND_RESID(B) + Q*SG_B(B)*EVP_DT/60._EB
         IF (CROWD .NEQV. BND_CROWD(B)) THEN
            IF (BND_CROWD(B)) CALL EVP_CROWD_EVENT(B, T, .TRUE.)
            IF (CROWD) CALL EVP_CROWD_EVENT(B, T, .FALSE.)
         ENDIF
         ! Кредиты долей участия питающих потоков (П8.8), один раз за шаг
         IF (SG_NPRE(B) > 1 .AND. ITER == 1) THEN
            JSUM = FUP
            IF (JSUM <= 1.E-12_EB) THEN
               JSUM = 1._EB
               JARR = 1._EB
            ENDIF
            DO J = 1, SG_NPRE(B)
               IF (PRESENT(J)) THEN
                  BND_CR(B,J) = BND_CR(B,J) + JARR(J)/JSUM
               ELSE
                  BND_CR(B,J) = 0._EB
               ENDIF
            ENDDO
         ENDIF
         ENDIF
      ENDIF

      ! Выпуск из очереди в пределах лимита (6)
      DO
         P = BND_QHEAD(B)
         IF (P == 0) EXIT
         PP = 0
         PB = P
         JBEST = 0
         IF (SG_NPRE(B) > 1) THEN
            ! агент питающего потока с максимальным кредитом (П8.8);
            ! при равенстве кредитов — раньше вставший в очередь
            CRBEST = -1.E30_EB
            P2 = P
            PPRE = 0
            DO WHILE (P2 /= 0)
               S2 = LK_SEG(AG_LINK(P2))
               JJ = 0
               DO J = 1, SG_NPRE(B)
                  IF (SG_PRE(B,J) == S2) THEN
                     JJ = J
                     EXIT
                  ENDIF
               ENDDO
               IF (JJ > 0) THEN
                  IF (BND_CR(B,JJ) > CRBEST) THEN
                     CRBEST = BND_CR(B,JJ)
                     PB = P2
                     PP = PPRE
                     JBEST = JJ
                  ENDIF
               ENDIF
               PPRE = P2
               P2 = AG_QNEXT(P2)
            ENDDO
            IF (PB == 0) EXIT
         ENDIF
         P = PB
         FI = CLS(AG_CLASS(P))%F
         FIQ = FI
         FIR = FI
         IF (ESCB) FIQ = 1._EB                            ! лимит входа на эскалатор — в человеках
         IF (AG_ROLE(P) == 1) FIR = CLS(EVP_IC_STAFF)%F  ! R32: носилки вдоль пути, контроль места по двоим
         IF (.NOT. IONLY .AND. AG_ROLE(P) /= 1 .AND. BND_RESID(B) < FIQ - 1.E-9_EB) EXIT
         ! Исключение агента из очереди
         IF (PP == 0) THEN
            BND_QHEAD(B) = AG_QNEXT(P)
         ELSE
            AG_QNEXT(PP) = AG_QNEXT(P)
         ENDIF
          IF (BND_QTAIL(B) == P) BND_QTAIL(B) = PP
          BND_QLEN(B) = BND_QLEN(B) - 1
          IF (SG_NPRE(B) > 1) BND_CR(B,JBEST) = BND_CR(B,JBEST) - 1._EB
          ! R29d: выпуск из очереди границы в режиме скопления — режим
          ! разуплотнения (ограничение V <= V_qmax до разгрузки потока)
          IF (BND_CROWD(B)) AG_DIS(P) = 1
         ! Диагностика пропуска: накопление t_з (15)
         BND_NPASS(B) = BND_NPASS(B) + 1
         BND_TWSUM(B) = BND_TWSUM(B) + AG_TW(P)
         IF (AG_TW(P) > BND_TMAXW(B)) BND_TMAXW(B) = AG_TW(P)
         AG_TW(P) = 0._EB
         IF (BND_CROWD(B)) BND_ACROWD(B) = BND_ACROWD(B) + FI
         IF (EVP_MODE == 1) AG_TNEXT(P) = T + 0.5_EB*EVP_DT
           IF (SG_KIND(B) == EVP_KIND_EXIT) THEN
              ! выход наружу
              IF (AG_ROLE(P) == 1) THEN
                 ! R32: пара с носилками достигла безопасного места — без лимита (A9)
                 CALL EVP_RESCUE_DELIVER(P, T)
                 CYCLE
              ENDIF
              AG_STATE(P) = 2
              AG_TOUT(P) = T
              EVP_XCNT(AG_LINK(P)) = EVP_XCNT(AG_LINK(P)) + 1
              EVP_NEVAC = EVP_NEVAC + 1
             EVP_NALIVE = EVP_NALIVE - 1
              EVP_CLSEVAC(AG_CLASS(P)) = EVP_CLSEVAC(AG_CLASS(P)) + 1
              EVP_CLSTLAST(AG_CLASS(P)) = T
             SG_NEXIT(LK_SEG(AG_LINK(P))) = SG_NEXIT(LK_SEG(AG_LINK(P))) + 1
             EX_CNT(B-EVP_NSG) = EX_CNT(B-EVP_NSG) + 1
            EX_TLAST(B-EVP_NSG) = T
            EVP_TLAST = T
            AG_QNEXT(P) = EVP_FREE
            EVP_FREE = P
            IF (.NOT. IONLY) BND_RESID(B) = BND_RESID(B) - FIQ
          ELSEIF (SG_LSTART(B) == 0) THEN
             ! сквозной сегмент (проём нулевой длины): передача в следующую границу
             IEX = AG_XIT(P)
             NSG2 = EVP_NH(B, IEX)
             IF (NSG2 <= 0) CALL SHUTDOWN('ERROR: EVAC+ routing failure at pass-through segment')
             CALL EVP_QUEUE_APPEND(NSG2, P, AG_S(P), .FALSE.)
             HANDOFF = .TRUE.
             BND_RESID(B) = BND_RESID(B) - FIQ
         ELSE
            ! вход на первый сегмент участка: контроль свободного места
            K1 = SG_LSTART(B)
            IF (REAL(LK_CNT(K1)+1,EB)*FIR > EVP_ROOM_EPS*LK_B(K1)*LK_LEN(K1)) THEN
               ! места нет: агент возвращается в голову очереди
               AG_QNEXT(P) = BND_QHEAD(B)
               IF (BND_QHEAD(B) == 0) BND_QTAIL(B) = P
               BND_QHEAD(B) = P
               BND_QLEN(B) = BND_QLEN(B) + 1
               EXIT
            ENDIF
              AG_STATE(P) = 0
              IF (SG_KIND(B) >= EVP_KIND_ESCD) CALL EVP_ESC_SET_WALK(P, B)   ! R32
              IF (AG_ROLE(P) == 1 .AND. AG_V(P) > 0._EB) THEN
                 ! R32: остаток пути за границей переводится в остаток времени (скорость пары за границей иная)
                 AG_TBUD(P) = AG_S(P)/AG_V(P)
                 AG_S(P) = 0._EB
              ENDIF
              OLDSG = LK_SEG(AG_LINK(P))
              AG_LINK(P) = K1
              AG_V(P) = 0._EB
              LK_CNT(K1) = LK_CNT(K1) + 1
              LK_FA(K1) = LK_FA(K1) + FI
              SG_NGONE(OLDSG) = SG_NGONE(OLDSG) + 1
              SG_NIN(B) = SG_NIN(B) + 1
              BND_RESID(B) = BND_RESID(B) - FIQ
         ENDIF
      ENDDO
      IF (BND_QHEAD(B) == 0) THEN
         BND_QTAIL(B) = 0
         BND_LEFT(B) = .FALSE.
         IF (BND_CROWD(B)) CALL EVP_CROWD_EVENT(B, T, .TRUE.)
      ELSE
         BND_LEFT(B) = .TRUE.
      ENDIF
   ENDDO
END SUBROUTINE EVP_BOUNDARY_SWEEP


! Событие скопления на границе: образование/растворение; измеренное время
! существования и оценка по формуле (16) — диагностика t_ск (П6.13)
SUBROUTINE EVP_CROWD_EVENT(B, T, DISSOLVE)
   INTEGER, INTENT(IN) :: B
   REAL(EB), INTENT(IN) :: T
   LOGICAL, INTENT(IN) :: DISSOLVE
   INTEGER :: IK
   REAL(EB) :: DUR

   IF (DISSOLVE) THEN
      DUR = T - BND_TCR0(B)
      BND_TSK_SIM(B) = BND_TSK_SIM(B) + DUR
       IF (BND_QD(B) > 0._EB .AND. BND_ACROWD(B) > 0._EB) THEN
          BND_TSK_EST(B) = BND_TSK_EST(B) + BND_ACROWD(B)*60._EB/(BND_QD(B)*SG_B(B))
       ENDIF
       IF (EVP_DUMPS_OPEN .AND. EVP_OUTRUN) THEN
          WRITE(LU_EVPOUT,'(A,A,A,F9.2,A,F9.2,A,F9.2,A,F9.2,A)') &
            ' Crowd dissolved at boundary ',TRIM(SG_ID(B)),' t=',T,' s; duration=',DUR, &
            ' s; max wait=',BND_TMAXW(B),' s; area passed=',BND_ACROWD(B),' m2'
      ENDIF
      BND_CROWD(B) = .FALSE.
      BND_ACROWD(B) = 0._EB
   ELSE
      BND_TCR0(B) = T
      BND_CROWD(B) = .TRUE.
      BND_NEP(B) = BND_NEP(B) + 1
      IF (SG_KIND(B) == EVP_KIND_EXIT) THEN
         IK = 2
      ELSE
         IK = SG_KIND(B)
         IF (IK >= EVP_KIND_ESCD) IK = 1
      ENDIF
       BND_QD(B) = EVP_QDMAX_OF(IK, SG_B(B))
       IF (EVP_DUMPS_OPEN .AND. EVP_OUTRUN) THEN
          WRITE(LU_EVPOUT,'(A,A,A,F9.2,A,F7.2)') ' Crowd formed at boundary ',TRIM(SG_ID(B)), &
            ' t=',T,' s; q_Dmax=',BND_QD(B),' m/min'
      ENDIF
   ENDIF
END SUBROUTINE EVP_CROWD_EVENT


! Добавление агента в очередь границы сегмента NSG (остаток переноса OVER, формула (9)).
! COUNT_OUT=.TRUE. — уход с участка (ссылка AG_LINK ещё на звене исходного участка):
! приём только для переходов из фазы перемещения; каскадные передачи между
! очередями сквозных сегментов уходом не считаются
SUBROUTINE EVP_QUEUE_APPEND(NSG, I, OVER, COUNT_OUT)
    INTEGER, INTENT(IN) :: NSG, I
    REAL(EB), INTENT(IN) :: OVER
    LOGICAL, INTENT(IN) :: COUNT_OUT

    IF (COUNT_OUT) SG_NOUT(LK_SEG(AG_LINK(I))) = SG_NOUT(LK_SEG(AG_LINK(I))) + 1
    AG_STATE(I) = 1
    IF (AG_ROLE(I) /= 1) AG_V(I) = 0._EB   ! R32: паре нужна скорость для точного момента прибытия
   AG_QNEXT(I) = 0
   IF (SG_LSTART(NSG) > 0) THEN
      AG_S(I) = MIN(OVER, LK_LEN(SG_LSTART(NSG)))
   ELSE
      AG_S(I) = OVER
   ENDIF
   IF (BND_QTAIL(NSG) == 0) THEN
      BND_QHEAD(NSG) = I
   ELSE
      AG_QNEXT(BND_QTAIL(NSG)) = I
   ENDIF
   BND_QTAIL(NSG) = I
   BND_QLEN(NSG) = BND_QLEN(NSG) + 1
   IF (BND_QLEN(NSG) > BND_QMAX(NSG)) BND_QMAX(NSG) = BND_QLEN(NSG)
END SUBROUTINE EVP_QUEUE_APPEND


! Скорость по плотности: формулы (3)-(5) модели; возврат в м/с.
! DISP=.TRUE. — случайная составляющая скорости (13): sigma(V_D) = sigma(V0)*F1,
! нормально распределённая, с кинематическим усечением +-3 сигма и пределом
! ходьбы EVP_VMAX (разд. 10 пп. 7-8 модели; sigma(V0) — SIGMA_V0 либо Cv*V0)
FUNCTION EVP_SPEED(IC, IK, D, BW, DISP) RESULT(V)
   INTEGER, INTENT(IN) :: IC, IK
   REAL(EB), INTENT(IN) :: D, BW
   LOGICAL, INTENT(IN), OPTIONAL :: DISP
   REAL(EB) :: V, VMIN, DM2, FF, F1, SIG, VS, U1, U2, ZN

   FF = CLS(IC)%F
   DM2 = D*FF
   IF (D <= CLS(IC)%D0(IK) .OR. D < 1.E-10_EB) THEN
      F1 = 1._EB
      VMIN = CLS(IC)%V0(IK)
   ELSE
      F1 = 1._EB - CLS(IC)%AV(IK)*LOG(D/CLS(IC)%D0(IK))
      VMIN = CLS(IC)%V0(IK)*F1
   ENDIF
   SIG = 0._EB
   IF (PRESENT(DISP)) THEN
      IF (DISP) SIG = CLS(IC)%SIG(IK)
   ENDIF
    IF (SIG > 0._EB) THEN
       CALL RANDOM_NUMBER(U1)
       CALL RANDOM_NUMBER(U2)
       U1 = MAX(U1, 1.E-12_EB)
       ZN = SQRT(-2._EB*LOG(U1))*COS(2._EB*EVP_PI*U2)
       VS = CLS(IC)%V0(IK)*F1 + ZN*SIG*F1
       ! Кинематическое усечение (разд. 10 п. 8 модели): правило трёх сигм
       ! вокруг среднего V0*F1 и физический предел скорости ходьбы EVP_VMAX
       ! сверху; предотвращаются отрицательные скорости и скорости бега
       VS = MIN(VS, CLS(IC)%V0(IK)*F1 + 3._EB*SIG*F1)
       VS = MAX(VS, CLS(IC)%V0(IK)*F1 - 3._EB*SIG*F1)
       VMIN = MIN(MAX(VS, 0._EB), EVP_VMAX)
    ENDIF
   ! Коэффициент влияния проёма (формула (4))
   IF (IK == 2 .AND. DM2 >= 0.5_EB) VMIN = VMIN*(1.25_EB - 0.05_EB*DM2)
   ! Ограничение предельной интенсивности q_max (П2.8)
   IF (D > 1.E-10_EB) VMIN = MIN(VMIN, EVP_QMAX(IK)/(D*FF))
   ! Режим скопления: движение с интенсивностью q_Dmax (П2.8)
   IF (DM2 > EVP_DMAX_M2 .AND. D > 1.E-10_EB) VMIN = EVP_QDMAX_OF(IK, BW)/(D*FF)
   V = MAX(VMIN, 0._EB)/60._EB
END FUNCTION EVP_SPEED


! q_Dmax по виду пути; для проёма — функция ширины (П2.8)
FUNCTION EVP_QDMAX_OF(IK, BW) RESULT(Q)
   INTEGER, INTENT(IN) :: IK
   REAL(EB), INTENT(IN) :: BW
   REAL(EB) :: Q

   IF (IK == 2 .AND. BW < 1.6_EB) THEN
      Q = 2.5_EB + 3.75_EB*BW
   ELSE
      Q = EVP_QDMAXF(IK)
   ENDIF
END FUNCTION EVP_QDMAX_OF


! ---------------------------------------------------------------------------
! Вывод: EVA5 (Smokeview), CSV, итоговая статистика
! ---------------------------------------------------------------------------

! Кадр EVA5 в файл LU_PART(NM); формат идентичен DUMP_EVAC (evac.f90)
SUBROUTINE EVAC_PLUS_DUMP(T, NM)
   REAL(EB), INTENT(IN) :: T
   INTEGER, INTENT(IN) :: NM
   INTEGER :: I, N, NPLIM, IZERO, K, ISG
   REAL(EB) :: ZAG, RR, XE, YE, TT, AW, AD, AH
   REAL(FB), ALLOCATABLE, DIMENSION(:) :: XP, YP, ZP
   REAL(FB), ALLOCATABLE, DIMENSION(:,:) :: AP
   INTEGER, ALLOCATABLE, DIMENSION(:) :: TA
   TYPE (MESH_TYPE), POINTER :: M => NULL()

   IF (.NOT. EVP_READY) RETURN
   IF (.NOT. (EVACUATION_ONLY(NM) .AND. EVACUATION_GRID(NM))) RETURN
   IF (USE_MPI .AND. MYID /= PROCESS(NM)) RETURN
   M => MESHES(NM)

   NPLIM = 0
   DO I = 1, EVP_NAG
      IF (AG_STATE(I) /= 2) NPLIM = NPLIM + 1
   ENDDO
   NPLIM = MIN(NPLIM, EVP_NPPS)

   ALLOCATE(TA(NPLIM), STAT=IZERO); CALL ChkMemErr('EVAC_PLUS_DUMP','TA',IZERO)
   ALLOCATE(XP(NPLIM), STAT=IZERO); CALL ChkMemErr('EVAC_PLUS_DUMP','XP',IZERO)
   ALLOCATE(YP(NPLIM), STAT=IZERO); CALL ChkMemErr('EVAC_PLUS_DUMP','YP',IZERO)
   ALLOCATE(ZP(NPLIM), STAT=IZERO); CALL ChkMemErr('EVAC_PLUS_DUMP','ZP',IZERO)
   ALLOCATE(AP(NPLIM,4), STAT=IZERO); CALL ChkMemErr('EVAC_PLUS_DUMP','AP',IZERO)

   N = 0
   DO I = 1, EVP_NAG
      IF (AG_STATE(I) == 2) CYCLE
      N = N + 1
      IF (N > NPLIM) EXIT
      K = AG_LINK(I)
      XP(N) = REAL(LK_X0(K) + LK_UX(K)*AG_S(I) - LK_UY(K)*AG_LAT(I), FB)
      YP(N) = REAL(LK_Y0(K) + LK_UY(K)*AG_S(I) + LK_UX(K)*AG_LAT(I), FB)
      ISG = LK_SEG(K)
      IF (SG_KIND(ISG) >= 3 .AND. SG_KIND(ISG) <= EVP_KIND_ESCU .AND. SG_KIND(ISG) /= EVP_KIND_EXIT .AND. SG_LEN(ISG) > 0._EB) THEN
         ! Лестницы/пандусы (R29z9b): высота интерполируется по пути вдоль участка
         XE = LK_X0(K) + LK_UX(K)*AG_S(I) - LK_UY(K)*AG_LAT(I)
         YE = LK_Y0(K) + LK_UY(K)*AG_S(I) + LK_UX(K)*AG_LAT(I)
         TT = ((XE-SG_X1(ISG))*(SG_X2(ISG)-SG_X1(ISG)) + (YE-SG_Y1(ISG))*(SG_Y2(ISG)-SG_Y1(ISG))) / SG_LEN(ISG)**2
         TT = MIN(1._EB, MAX(0._EB, TT))
         ZAG = SG_Z(ISG) + (SG_Z2(ISG)-SG_Z(ISG))*TT
      ELSE
         ZAG = MIN(MAX(SG_Z(ISG), M%ZS), M%ZF)
      ENDIF
      ZP(N) = REAL(ZAG, FB)
      ! Угол ориентации аватара: направление звена, [0,360)
      AP(N,1) = REAL(MOD(ATAN2(LK_UY(K),LK_UX(K))*180._EB/EVP_PI + 360._EB, 360._EB), FB)
      RR = MAX(0.18_EB, SQRT(CLS(AG_CLASS(I))%F/EVP_PI))
      AW = 2._EB*RR; AD = 2._EB*0.55_EB*RR; AH = 1.75_EB
      ! R32: типы различаются геометрией аватара (SPEC, разд. 5)
      IF (AG_ROLE(I) == 2) THEN
         AW = EVP_STR_W; AD = EVP_STR_L; AH = 0.3_EB          ! немобильной человек лежит
      ELSEIF (AG_ROLE(I) == 1) THEN
         IF (AG_RST(I) == EVP_RS_CARRY .OR. AG_RST(I) == EVP_RS_UNLOAD .OR. AG_RST(I) == EVP_RS_LOAD) THEN
            AW = 0.6_EB; AD = EVP_STR_L; AH = 1.2_EB         ! пара с носилками
         ELSE
            AW = 0.8_EB; AD = 0.5_EB                          ! пара без носилок
         ENDIF
      ENDIF
      AP(N,2) = REAL(AW, FB)
      AP(N,3) = REAL(AD, FB)
      AP(N,4) = REAL(AH, FB)
      TA(N) = AG_ID(I)
   ENDDO

   WRITE(LU_PART(NM)) REAL(T, FB)
   WRITE(LU_PART(NM)) NPLIM
   ! R29z9b: порядок кадра приведён к формату читателя PRT5 в SmokeView –
   ! координаты, теги агентов, затем EVAC_N_QUANTITIES величин аватара
   WRITE(LU_PART(NM)) (XP(I),I=1,NPLIM),(YP(I),I=1,NPLIM),(ZP(I),I=1,NPLIM)
   WRITE(LU_PART(NM)) (TA(I),I=1,NPLIM)
   WRITE(LU_PART(NM)) (AP(I,1),I=1,NPLIM),(AP(I,2),I=1,NPLIM),(AP(I,3),I=1,NPLIM),(AP(I,4),I=1,NPLIM)

    IF (EVP_DUMPLINKS .AND. LU_EVPLNK > 0) THEN
       N = 0
       DO I = 1, EVP_NAG
          IF (AG_STATE(I) == 2) CYCLE
          N = N + 1
          IF (N > NPLIM) EXIT
          WRITE(LU_EVPLNK,'(F10.3,A,I8,A,A)') T, ',', AG_ID(I), ',', TRIM(SG_ID(LK_SEG(AG_LINK(I))))
       ENDDO
    ENDIF
   DEALLOCATE(AP); DEALLOCATE(ZP); DEALLOCATE(YP); DEALLOCATE(XP); DEALLOCATE(TA)
END SUBROUTINE EVAC_PLUS_DUMP


! Открытие файлов вывода CHID_evac.out и CHID_evac.csv
SUBROUTINE EVAC_PLUS_INIT_DUMPS(TIN)
    REAL(EB), INTENT(IN) :: TIN
    INTEGER :: N, EVP_NTH
    CHARACTER(10000) :: HDR

   IF (.NOT. EVP_ON) RETURN
   LU_EVPOUT = GET_FILE_NUMBER()
   OPEN(LU_EVPOUT, FILE=TRIM(CHID)//'_evac.out', FORM='FORMATTED', STATUS='REPLACE')
   LU_EVPCSV = GET_FILE_NUMBER()
   OPEN(LU_EVPCSV, FILE=TRIM(CHID)//'_evac.csv', FORM='FORMATTED', STATUS='REPLACE')

     WRITE(LU_EVPOUT,'(/A)')     ' EVAC+ Evacuation Module (Order MCHS No. 1140)'
     WRITE(LU_EVPOUT,'(A,A)')    ' Revision               : ',TRIM(EVP_REVDATE)
     EVP_NTH = 1
!$   EVP_NTH = OMP_GET_MAX_THREADS()
     WRITE(LU_EVPOUT,'(A,I6)')   ' OpenMP threads         : ',EVP_NTH
     WRITE(LU_EVPOUT,'(A,F6.3)') ' Time step DT, s        : ',EVP_DT
    IF (.NOT. EVP_FLOW) WRITE(LU_EVPOUT,'(A,I6)')   ' NLOCAL (local density) : ',EVP_NLOCAL
     IF (EVP_FLOW) THEN
         WRITE(LU_EVPOUT,'(A)')   ' Step mode              : FLOW (network hydraulic model)'
      ELSEIF (EVP_MODE == 0) THEN
        WRITE(LU_EVPOUT,'(A)')   ' Step mode              : FIXED'
     ELSE
        WRITE(LU_EVPOUT,'(A)')   ' Step mode              : WANDER'
        WRITE(LU_EVPOUT,'(A,I8)')   ' Batch runs (RUNS)      : ',EVP_RUNS
        WRITE(LU_EVPOUT,'(A,F8.4)') ' Quantile probability   : ',EVP_PROB
        IF (EVP_RUNS == 1) WRITE(LU_EVPOUT,'(A)') &
           ' WARNING: RUNS=1 in WANDER: single run is not a P=0.999 estimate (app. 8)'
     ENDIF
    WRITE(LU_EVPOUT,'(A,I8)')   ' Random seed            : ',EVP_SEED
    WRITE(LU_EVPOUT,'(A,I6)')   ' Segments               : ',EVP_NSG
    WRITE(LU_EVPOUT,'(A,I6)')   ' Exits                  : ',EVP_NEX
    WRITE(LU_EVPOUT,'(A,I6)')   ' Sources                : ',EVP_NHR
    WRITE(LU_EVPOUT,'(A,I8)')   ' Agents planned         : ',EVP_NAGMAX-16
    WRITE(LU_EVPOUT,'(A,F10.2)') ' Initialization time, s : ',TIN

    HDR = 'Time_s,N_inside,N_evac_total'
    DO N = 1, EVP_NEX
       HDR = TRIM(HDR)//',Exit_'//TRIM(EX_ID(N))
    ENDDO
    ! Диагностика границ: длина очереди и признак скопления (q_Dmax)
    DO N = 1, EVP_NSGTOT
        HDR = TRIM(HDR)//',Q_'//TRIM(SG_ID(N))//',C_'//TRIM(SG_ID(N))
     ENDDO
     WRITE(LU_EVPCSV,'(A)') TRIM(HDR)
     IF (EVP_PROTDT > 0._EB) THEN
        LU_EVPROT = GET_FILE_NUMBER()
        OPEN(LU_EVPROT, FILE=TRIM(CHID)//'_evac_prot.csv', FORM='FORMATTED', STATUS='REPLACE')
        ! Расчётный протокол: фактические подстановки формул Методики по
        ! участкам (N, D м2/м2, V м/мин, q=D*V, ширина) и границам (режим q,
        ! ширина, очередь, скопление, пропущено) на контрольные моменты
        WRITE(LU_EVPROT,'(A)') 'Time_s,Item,ID,N,D_m2m2,V_m_min,q_m_min,Width_m,Queue,Crowd,Passed_cum'
        EVP_TPROT = TIN
     ENDIF
     IF (EVP_RESCUE) THEN
        WRITE(LU_EVPOUT,'(/A)') ' Rescue module (order 1140, app. 2, cl. 12; R32)'
        WRITE(LU_EVPOUT,'(A,I6,A,I6)') '   Immobile people / staff pairs: ',EVP_NIMM,' /',EVP_NPAIR
        WRITE(LU_EVPOUT,'(A,F6.3)') '   T_load (cl. 12), min    : ',EVP_RTLOAD
        IF (EVP_RTRIP) THEN
           WRITE(LU_EVPOUT,'(A)') '   Trip limit (table P2.10): on'
        ELSE
           WRITE(LU_EVPOUT,'(A)') '   Trip limit (table P2.10): off'
        ENDIF
        IF (EVP_RORDER == 0) THEN
           WRITE(LU_EVPOUT,'(A)') '   Assignment order       : NEAREST'
        ELSE
           WRITE(LU_EVPOUT,'(A)') '   Assignment order       : RANDOM (seeded)'
        ENDIF
        LU_EVPRSC = GET_FILE_NUMBER()
        OPEN(LU_EVPRSC, FILE=TRIM(CHID)//'_evac_rescue.csv', FORM='FORMATTED', STATUS='REPLACE')
        WRITE(LU_EVPRSC,'(A)') 'Name,Floor,Exit,IsDestination,Pair,T_start_to_immobile_s,T_arrive_immobile_s,T_loaded_s,T_delivered_s,'// &
           'DistanceHorizontal,DistanceStairwayDown,DistanceStairwayUp,DistanceRampDown,DistanceRampUp,DistanceDoorway,'// &
           'DistanceEscalatorDown,DistanceEscalatorUp,DoorwayCount'
        LU_EVPSTF = GET_FILE_NUMBER()
        OPEN(LU_EVPSTF, FILE=TRIM(CHID)//'_evac_staff.csv', FORM='FORMATTED', STATUS='REPLACE')
        WRITE(LU_EVPSTF,'(A)') 'Staff,Immobile,Floor,Exit,T_depart_s,T_arrive_s,T_loaded_s,T_exit_reached_s,T_delivered_s,'// &
           'GoDistanceHorizontal,GoDistanceStairwayDown,GoDistanceStairwayUp,GoDistanceRampDown,GoDistanceRampUp,GoDistanceDoorway,'// &
           'GoDistanceEscalatorDown,GoDistanceEscalatorUp,CarryDistanceHorizontal,CarryDistanceStairwayDown,CarryDistanceStairwayUp,'// &
           'CarryDistanceRampDown,CarryDistanceRampUp,CarryDistanceDoorway,CarryDistanceEscalatorDown,CarryDistanceEscalatorUp'
     ENDIF
      IF (EVP_FLOW .AND. EVP_DUMPLINKS) THEN
         LU_EVPLNK = GET_FILE_NUMBER()
         OPEN(LU_EVPLNK, FILE=TRIM(CHID)//'_evac_links.csv', FORM='FORMATTED', STATUS='REPLACE')
         WRITE(LU_EVPLNK,'(A)') 'Time_s,Agent_id,Segment_id'
      ENDIF
     EVP_DUMPS_OPEN = .TRUE.
  END SUBROUTINE EVAC_PLUS_INIT_DUMPS


! Строка CSV: время, численность внутри, эвакуировано, по выходам,
! длины очередей и признаки скопления по границам
SUBROUTINE EVAC_PLUS_DUMP_CSV(T)
    REAL(EB), INTENT(IN) :: T
    INTEGER :: N
    CHARACTER(60) :: TCF

    IF (.NOT. EVP_DUMPS_OPEN) RETURN
    WRITE(TCF,'(A,I0,A)') '(ES13.6,', EVP_NEX+2+2*EVP_NSGTOT, '(",",I8))'
    WRITE(LU_EVPCSV,TCF) T, EVP_NALIVE, EVP_NEVAC, (EX_CNT(N), N=1,EVP_NEX), &
         ((BND_QLEN(N), MERGE(1,0,BND_CROWD(N))), N=1,EVP_NSGTOT)
END SUBROUTINE EVAC_PLUS_DUMP_CSV


! Запись блока расчётного протокола на момент T: по одному блоку SEG на
! каждый участок со звеньями и BND на каждую действующую границу. D —
! балансная плотность участка (N*f/(l*b), м2/м2); V — средняя фактическая
! скорость агентов участка, м/мин; q = D*V (2). Состояния массивов — на
! момент вызова (после фазы 6 шага)
SUBROUTINE EVP_PROTOCOL_WRITE(T)
    REAL(EB), INTENT(IN) :: T
    INTEGER :: S, B, K, I, KL, NS
    REAL(EB) :: FA, VSUM, D2, VMM, QQ
    REAL(EB), ALLOCATABLE :: VSM(:)
    CHARACTER(80) :: FMT

    IF (.NOT. EVP_DUMPS_OPEN .OR. LU_EVPROT <= 0) RETURN
    ! Средние скорости участков (R31): один проход по агентам вместо обхода
    ! всех агентов на каждый участок (порядок слотов сохранён — результат
    ! идентичен R30)
    ALLOCATE(VSM(EVP_NSG))
    VSM = 0._EB
    DO I = 1, EVP_NAG
       IF (AG_STATE(I) /= 0) CYCLE
       S = LK_SEG(AG_LINK(I))
       VSM(S) = VSM(S) + AG_V(I)
    ENDDO
    FMT = '(ES13.6,A,A,A,I0,A,ES13.6,A,ES13.6,A,ES13.6,A,ES13.6,A,I0,A,I0,A,I0)'
    DO S = 1, EVP_NSG
       IF (SG_NLINK(S) == 0) CYCLE
       NS = 0; FA = 0._EB; VSUM = 0._EB
       DO KL = 1, SG_NLINK(S)
          K = SG_LSTART(S) + KL - 1
          NS = NS + LK_CNT(K)
          FA = FA + LK_FA(K)
       ENDDO
       VSUM = VSM(S)
       D2 = 0._EB; VMM = 0._EB
       IF (SG_LEN(S) > 0._EB) D2 = FA/(SG_B(S)*SG_LEN(S))
       IF (NS > 0) VMM = VSUM/REAL(NS,EB)*60._EB
       QQ = D2*VMM
       WRITE(LU_EVPROT,FMT) T,',SEG,',TRIM(SG_ID(S)),',',NS,',',D2,',',VMM,',',QQ,',',SG_B(S),',',0,',',0,',',0
    ENDDO
    DEALLOCATE(VSM)

    DO B = 1, EVP_NSGTOT
       IF (SG_NPRE(B) == 0) CYCLE
       IF (SG_KIND(B) == EVP_KIND_EXIT) THEN
          K = 2
       ELSE
          K = SG_KIND(B)
         IF (K >= EVP_KIND_ESCD) K = 1
       ENDIF
       IF (BND_CROWD(B)) THEN
          QQ = EVP_QDMAX_OF(K, SG_B(B))
       ELSE
          QQ = EVP_QMAX(K)
       ENDIF
       WRITE(LU_EVPROT,FMT) T,',BND,',TRIM(SG_ID(B)),',',BND_QLEN(B),',',0._EB,',',0._EB,',',QQ,',',SG_B(B), &
          ',',BND_QLEN(B),',',MERGE(1,0,BND_CROWD(B)),',',BND_NPASS(B)
    ENDDO
END SUBROUTINE EVP_PROTOCOL_WRITE


! Итоговая статистика прогона
SUBROUTINE EVAC_PLUS_FINAL_STATS
    INTEGER :: N, B, I, NB, NLIVE(EVP_NSGTOT)
    REAL(EB) :: DMAXL, TFIN

     IF (.NOT. EVP_DUMPS_OPEN) RETURN
     ! Незакрытые эпизоды скоплений
     DO B = 1, EVP_NSGTOT
        IF (BND_CROWD(B)) CALL EVP_CROWD_EVENT(B, EVP_TSTEP, .TRUE.)
     ENDDO
     ! Точный пересчёт счётчиков звеньев и финальный блок протокола
     ! (в пакетном режиме финальный блок прогона 1 записан при его завершении)
     IF (.NOT. EVP_PROTFIN) CALL EVP_REFRESH_LINK_COUNTS
     IF (EVP_PROTDT > 0._EB .AND. LU_EVPROT > 0 .AND. .NOT. EVP_PROTFIN) THEN
        TFIN = MAX(EVP_TSTEP, 0._EB)
        CALL EVP_PROTOCOL_WRITE(TFIN)
     ENDIF
    IF (EVP_FLOW) THEN
       WRITE(LU_EVPOUT,'(/A)') ' Flow model parameters (R33)'
       WRITE(LU_EVPOUT,'(A,F8.4)') '   CAP_AREA, m2/person   : ',FLW_CAP
       WRITE(LU_EVPOUT,'(A,F8.4)') '   DMIN_SPEED (fraction) : ',FLW_DMIN
       WRITE(LU_EVPOUT,'(A,F8.3,A,F8.3)') '   Density clamp, p/m2   : ',FLW_QLO,' ..',FLW_QHI
       WRITE(LU_EVPOUT,'(A,I2,A,I2,A,I2,A,I2)') '   Table points corr/door/sdn/sup: ',FLW_NT(1),' /',FLW_NT(2),' /',FLW_NT(3),' /',FLW_NT(4)
    ENDIF
    WRITE(LU_EVPOUT,'(A,I8,A,I8)') '   Path kinds in use (corr/door/sdn/sup, user tables): ',COUNT(FLW_USER),' of 4'
    WRITE(LU_EVPOUT,'(/A)') ' Evacuation summary'
   WRITE(LU_EVPOUT,'(A,I8)')  '   Elementary links   : ',EVP_NLK
   WRITE(LU_EVPOUT,'(A,I8)')  '   Agents generated : ',EVP_ILABEL
   WRITE(LU_EVPOUT,'(A,I8)')  '   Agents evacuated : ',EVP_NEVAC
   WRITE(LU_EVPOUT,'(A,I8)')  '   Agents remaining : ',EVP_NALIVE
   WRITE(LU_EVPOUT,'(A,I10)') '   Steps executed   : ',EVP_NSTEPS
   WRITE(LU_EVPOUT,'(A,F10.3)') '   Engine wall time, s: ',EVP_TWALL
    WRITE(LU_EVPOUT,'(A)')   '   Phase time, s: [0-2 counts/densities/lists] [3a move(OpenMP)] [3b queues] [4 recount] [5 sweep] [6+7 control/protocol]'
    WRITE(LU_EVPOUT,'(6F12.3)') EVP_TPH(1:6)

    ! Сводка пакета (этап 6): протокольное число — квантиль P; медиана и
    ! P=0.95 — справочно. Усечённый случай (T_END раньше завершения серии) —
    ! предупреждение без квантиля
    IF (EVP_RUNS > 1) THEN
       IF (.NOT. EVP_DISTWRIT) CALL EVP_BATCH_FINALIZE
       WRITE(LU_EVPOUT,'(/A)') ' Stochastic batch summary (model sec. 8; order 1140, app. 8, closing paragraph)'
       WRITE(LU_EVPOUT,'(A,I8,A,I8)') '   Runs done / requested : ',EVP_RUNSDONE,' /',EVP_RUNS
       IF (EVP_DISTWRIT) THEN
          WRITE(LU_EVPOUT,'(A,F8.4)') '   Quantile probability  : ',EVP_PROB
          WRITE(LU_EVPOUT,'(A,I8)')   '   Order statistic k     : ',EVP_QK
          WRITE(LU_EVPOUT,'(A,F10.2)') '   T_quantile, s         : ',EVP_SQ
          WRITE(LU_EVPOUT,'(A,F10.2)') '   Reference median, s   : ',EVP_SMED
          WRITE(LU_EVPOUT,'(A,F10.2)') '   Reference P=0.95, s   : ',EVP_SQ95
          WRITE(LU_EVPOUT,'(A,F10.2,A,F10.2)') '   Sample min / max, s   : ',EVP_SMIN,' /',EVP_SMAX
          WRITE(LU_EVPOUT,'(A,F10.2)') '   Sample mean, s        : ',EVP_SMEAN
          WRITE(LU_EVPOUT,'(A,F10.2)') '   Sample sigma, s       : ',EVP_SSIG
          WRITE(LU_EVPOUT,'(A,A,A)')   '   Distribution file     : ',TRIM(CHID),'_evac_dist.csv'
          WRITE(LU_EVPOUT,'(A)')       '   Protocol number: quantile; per-step outputs (EVA5/csv/protocol) cover run 1'
       ELSE
          WRITE(LU_EVPOUT,'(A)') '   Batch incomplete: quantile not estimated'
       ENDIF
       WRITE(LU_EVPOUT,'(A,I8)') '   Single-run counters below refer to realization # ',EVP_BATCHRUN
      IF (EVP_RESCUE .AND. EVP_RSND > 0) WRITE(LU_EVPOUT,'(A,F10.2,A,F10.2,A,F10.2)') &
         '   t_rsp quantile / mean / max, s: ',EVP_RSQ,' /',EVP_RSMEAN,' /',EVP_RSMAX
    ENDIF
    IF (EVP_TLAST >= 0._EB) THEN
      WRITE(LU_EVPOUT,'(A,F10.2)') '   Last exit time, s: ',EVP_TLAST
   ELSE
      WRITE(LU_EVPOUT,'(A)') '   Last exit time, s: none'
   ENDIF
   DO N = 1, EVP_NEX
      WRITE(LU_EVPOUT,'(A,A,A,I8)') '   Exit ',TRIM(EX_ID(N)),' passed: ',EX_CNT(N)
      IF (EX_TLAST(N) >= 0._EB) WRITE(LU_EVPOUT,'(A,A,A,F10.2)') '   Exit ',TRIM(EX_ID(N)),' last at, s: ',EX_TLAST(N)
   ENDDO

   ! Диагностика границ: t_з (15), t_ск (16), максимумы очередей
   WRITE(LU_EVPOUT,'(/A)') ' Boundary diagnostics (t_d = mean/max queue delay (15); t_cr = crowd duration vs estimate (16))'
   DO B = 1, EVP_NSGTOT
      IF (BND_NPASS(B) == 0 .AND. BND_QMAX(B) == 0) CYCLE
      WRITE(LU_EVPOUT,'(A,A)')    '   Boundary              : ',TRIM(SG_ID(B))
      WRITE(LU_EVPOUT,'(A,I8)')   '     Passed, agents      : ',BND_NPASS(B)
      IF (BND_NPASS(B) > 0) THEN
         WRITE(LU_EVPOUT,'(A,F10.2)') '     Mean t_d, s         : ',BND_TWSUM(B)/REAL(BND_NPASS(B),EB)
      ENDIF
      WRITE(LU_EVPOUT,'(A,F10.2)') '     Max  t_d, s         : ',BND_TMAXW(B)
      WRITE(LU_EVPOUT,'(A,I8)')   '     Max queue, agents   : ',BND_QMAX(B)
      WRITE(LU_EVPOUT,'(A,I8)')   '     Crowd episodes      : ',BND_NEP(B)
      WRITE(LU_EVPOUT,'(A,F10.2)') '     Sum t_cr (meas.), s : ',BND_TSK_SIM(B)
      WRITE(LU_EVPOUT,'(A,F10.2)') '     Sum t_cr (16), s    : ',BND_TSK_EST(B)
   ENDDO

    ! Контроль кумулятивной ошибки плотностей (разд. 9 модели)
    WRITE(LU_EVPOUT,'(/A)') ' Density balance control (model sec. 9)'
    IF (EVP_ECNT > 0) THEN
       DMAXL = 0._EB
       DO B = 1, EVP_NLK
          IF (LK_DERR(B) > DMAXL) DMAXL = LK_DERR(B)
       ENDDO
       WRITE(LU_EVPOUT,'(A,I10)')  '     Comparisons          : ',EVP_ECNT
       WRITE(LU_EVPOUT,'(A,F10.5)')'     Mean epsilon         : ',EVP_ESUM/REAL(EVP_ECNT,EB)
       WRITE(LU_EVPOUT,'(A,F10.5)')'     Max  epsilon (link)  : ',DMAXL
       WRITE(LU_EVPOUT,'(A,I10)')  '     Resynchronizations   : ',EVP_NRESYNC
    ELSE
       WRITE(LU_EVPOUT,'(A)') '     No comparisons (empty links)'
    ENDIF

    ! Статистика по классам мобильности (этап 3); момент последнего выхода
    ! класса — контроль замыкающей группы смешанного потока (В5)
     WRITE(LU_EVPOUT,'(/A)')     ' Mobility class statistics'
     DO N = 1, EVP_NCLSUSED
       IF (EVP_CLSGEN(N) == 0) CYCLE
       IF (EVP_CLSTLAST(N) >= 0._EB) THEN
          WRITE(LU_EVPOUT,'(A,A,A,I8,A,I8,A,I8,A,F10.2)') '   Class ',TRIM(CLS(N)%NAME), &
             ': generated ',EVP_CLSGEN(N),'; evacuated ',EVP_CLSEVAC(N), &
             '; remaining ',EVP_CLSGEN(N)-EVP_CLSEVAC(N),'; last exit at, s: ',EVP_CLSTLAST(N)
       ELSE
          WRITE(LU_EVPOUT,'(A,A,A,I8,A,I8,A,I8)') '   Class ',TRIM(CLS(N)%NAME), &
             ': generated ',EVP_CLSGEN(N),'; evacuated ',EVP_CLSEVAC(N), &
             '; remaining ',EVP_CLSGEN(N)-EVP_CLSEVAC(N)
       ENDIF
    ENDDO

    ! Баланс численности по участкам: размещено + вошло − передано далее = на участке + эвакуировано
    NLIVE = 0
    DO I = 1, EVP_NAG
       IF (AG_STATE(I) == 2 .OR. AG_STATE(I) == 5) CYCLE
       NLIVE(LK_SEG(AG_LINK(I))) = NLIVE(LK_SEG(AG_LINK(I))) + 1
    ENDDO
    WRITE(LU_EVPOUT,'(/A)') ' Segment balance (placed+entered-handed-over must equal on-segment+exited)'
    DO B = 1, EVP_NSG
       IF (SG_NLINK(B) == 0) CYCLE
       NB = SG_NPLACE(B) + SG_NIN(B) - SG_NGONE(B) - NLIVE(B) - SG_NEXIT(B)
       WRITE(LU_EVPOUT,'(A,A,A,I8,A,I8,A,I8,A,I8,A,I8,A,I7)') '   ',TRIM(SG_ID(B)), &
          ': placed ',SG_NPLACE(B),'; entered ',SG_NIN(B),'; queued-out ',SG_NOUT(B), &
          '; handed-over ',SG_NGONE(B),'; on-segment ',NLIVE(B),'; balance ',NB
    ENDDO

    IF (LU_EVPROT > 0) THEN
       CLOSE(LU_EVPROT)
       LU_EVPROT = 0
    ENDIF
    IF (EVP_RESCUE) THEN
       WRITE(LU_EVPOUT,'(/A)') ' Rescue summary (order 1140, app. 2, cl. 12)'
       IF (EVP_RUNS > 1) WRITE(LU_EVPOUT,'(A)') '   Counters below refer to the last realization of the batch'
       WRITE(LU_EVPOUT,'(A,I8,A,I8,A,I8,A,I8)') '   Immobile people / delivered / trips / staff pairs: ', &
          EVP_NIMM,' /',EVP_NDELIV,' /',EVP_NASSIGN,' /',EVP_NPAIR
       IF (EVP_RSP1 >= 0._EB) THEN
          WRITE(LU_EVPOUT,'(A,F10.2,A,F8.3)') '   t_rsp (run 1), s / min    : ',EVP_RSP1,' /',EVP_RSP1/60._EB
       ELSE
          WRITE(LU_EVPOUT,'(A)') '   t_rsp (run 1), s / min    : not completed'
       ENDIF
       DO I = 1, EVP_NPAIR
          WRITE(LU_EVPOUT,'(A,A,A,I8)') '   Pair ',TRIM(PR_ID(I)),': trips ',PR_NTRIP(I)
          DO N = 1, EVP_NFLOOR
             IF (PR_TRIPS(I,N) > 0) THEN
                IF (EVP_RTRIP) THEN
                   WRITE(LU_EVPOUT,'(A,I3,A,I6,A,I6)') '     floor ',N,': trips ',PR_TRIPS(I,N),'; limit ',EVP_TRIPLIM(N)
                ELSE
                   WRITE(LU_EVPOUT,'(A,I3,A,I6)') '     floor ',N,': trips ',PR_TRIPS(I,N)
                ENDIF
             ENDIF
          ENDDO
       ENDDO
       IF (LU_EVPRSC > 0) CLOSE(LU_EVPRSC)
       IF (LU_EVPSTF > 0) CLOSE(LU_EVPSTF)
       LU_EVPRSC = 0; LU_EVPSTF = 0
    ENDIF
    IF (LU_EVPLNK > 0) THEN
       CLOSE(LU_EVPLNK)
       LU_EVPLNK = 0
    ENDIF
    CLOSE(LU_EVPCSV)
    CLOSE(LU_EVPOUT)
    EVP_DUMPS_OPEN = .FALSE.
END SUBROUTINE EVAC_PLUS_FINAL_STATS


! Пересчёт счётчиков звеньев по фактическому состоянию агентов (этап 3):
! устраняет устаревшие счётчики после выпусков фазы 5 последнего шага
SUBROUTINE EVP_REFRESH_LINK_COUNTS
    INTEGER :: I, K

    LK_CNT = 0
    LK_FA = 0._EB
    DO I = 1, EVP_NAG
       IF (AG_STATE(I) == 2 .OR. AG_STATE(I) == 5) CYCLE
       K = AG_LINK(I)
       LK_CNT(K) = LK_CNT(K) + 1
       LK_FA(K) = LK_FA(K) + CLS(AG_CLASS(I))%F
    ENDDO
END SUBROUTINE EVP_REFRESH_LINK_COUNTS


! ---------------------------------------------------------------------------
! Служебные функции
! ---------------------------------------------------------------------------

! Индекс вида пути по строке KIND
FUNCTION EVP_KIND_INDEX(KINDSTR) RESULT(IK)
   CHARACTER(*), INTENT(IN) :: KINDSTR
   INTEGER :: IK
   SELECT CASE (TRIM(KINDSTR))
   CASE ('HORIZONTAL'); IK = 1
    CASE ('CORR');       IK = 1
   CASE ('DOOR');       IK = 2
   CASE ('STAIR_DOWN'); IK = 3
   CASE ('STAIR_UP');   IK = 4
   CASE ('RAMP_DOWN');  IK = 5
   CASE ('RAMP_UP');    IK = 6
    CASE ('ESCALATOR_DOWN'); IK = 8
    CASE ('ESCALATOR_UP');   IK = 9
   CASE DEFAULT
      WRITE(MESSAGE,'(A,A)') 'ERROR: unknown EVSG/EVCP KIND: ',TRIM(KINDSTR)
      CALL SHUTDOWN(MESSAGE)
      IK = 0
   END SELECT
END FUNCTION EVP_KIND_INDEX


! Поиск класса мобильности по строке CLASS; 0 — не найдено (без диагностики)
FUNCTION EVP_CLASS_LOOKUP(CLSSTR) RESULT(IC)
   CHARACTER(*), INTENT(IN) :: CLSSTR
   INTEGER :: IC, N
   SELECT CASE (TRIM(CLSSTR))
   CASE ('M0-1'); IC = 1
   CASE ('M0-2'); IC = 2
   CASE ('M0-3'); IC = 3
   CASE ('M0-4'); IC = 4
   CASE ('M0-5'); IC = 5
   CASE ('M0-6'); IC = 6
   CASE ('M0-7'); IC = 7
   CASE ('M1');   IC = 8
   CASE ('M2');   IC = 9
   CASE ('M3');   IC = 10
   CASE ('M4');   IC = 11
   CASE ('M1D');  IC = 12
   CASE ('M1C');  IC = 13
   CASE ('M1G');  IC = 14
   CASE ('M1B');  IC = 15
   CASE ('M2S');  IC = 16
    CASE ('STAFF');    IC = 17
    CASE ('STRETCHER'); IC = 18
   CASE DEFAULT
      ! пользовательские классы (&EVCP DEFINE=.TRUE., R31)
      IC = 0
      DO N = EVP_NCLASS+1, EVP_NCLSUSED
         IF (TRIM(CLSSTR) == TRIM(CLS(N)%NAME)) THEN
            IC = N
            EXIT
         ENDIF
      ENDDO
   END SELECT
END FUNCTION EVP_CLASS_LOOKUP


! Индекс класса мобильности по строке CLASS; неизвестный класс — ошибка
FUNCTION EVP_CLASS_INDEX(CLSSTR) RESULT(IC)
   CHARACTER(*), INTENT(IN) :: CLSSTR
   INTEGER :: IC
   IC = EVP_CLASS_LOOKUP(CLSSTR)
   IF (IC == 0) THEN
      WRITE(MESSAGE,'(A,A)') 'ERROR: unknown EVHR/EVCP CLASS: ',TRIM(CLSSTR)
      CALL SHUTDOWN(MESSAGE)
   ENDIF
END FUNCTION EVP_CLASS_INDEX


! ---------------------------------------------------------------------------
! R32: модуль спасения немобильных людей на носилках (SPEC_EVAC_PLUS_RESCUE.md)
! ---------------------------------------------------------------------------

! Счётчик длины по виду пути: 1-6 и 8/9 напрямую, прочее (выход 7) — в 7 (не используется)
FUNCTION EVP_DKIND(IK) RESULT(IDK)
   INTEGER, INTENT(IN) :: IK
   INTEGER :: IDK
   IDK = MIN(MAX(IK, 1), EVP_NDK)
END FUNCTION EVP_DKIND


! Скорость агента I на звене K при плотности DD (м/с). Виды пути 1-6 и проём —
! штатная EVP_SPEED (в WANDER со случайной составляющей), эскалатор (8/9) —
! движущееся полотно: стоящий — V_BELT, идущий — V_ходьбы + V_BELT (WITH) или
! V_ходьбы - V_BELT (AGAINST, не менее 0); скорости приведены к горизонтальной
! проекции множителем L_план/L_наклон (SPEC, 4.4, A4)
FUNCTION EVP_AGENT_SPEED(I, K, DD) RESULT(V)
   INTEGER, INTENT(IN) :: I, K
   REAL(EB), INTENT(IN) :: DD
   REAL(EB) :: V, VB, KS, VW
   INTEGER :: S
   IF (LK_KIND(K) < EVP_KIND_ESCD) THEN
      IF (EVP_MODE == 1) THEN
         V = EVP_SPEED(AG_CLASS(I), LK_KIND(K), DD, LK_B(K), DISP=.TRUE.)
      ELSE
         V = EVP_SPEED(AG_CLASS(I), LK_KIND(K), DD, LK_B(K))
      ENDIF
      RETURN
   ENDIF
   S = LK_SEG(K)
   KS = 1._EB
   IF (SG_LEN(S) > 0._EB) KS = SG_LEN(S)/SQRT(SG_LEN(S)**2 + (SG_Z2(S)-SG_Z(S))**2)
   VB = SG_VBELT(S)*KS
   IF (AG_WALK(I) == 0) THEN
      V = VB
   ELSE
      VW = EVP_SPEED(AG_CLASS(I), 1, DD, LK_B(K))*KS
      IF (SG_EDIR(S) > 0) THEN
         V = VW + VB
      ELSE
         V = MAX(VW - VB, 0._EB)
      ENDIF
   ENDIF
END FUNCTION EVP_AGENT_SPEED


! Признак идущего по эскалатору B для агента P: FIXED — детерминированно по метке,
! WANDER — случайно; при WALK_FRACTION = 0 генератор не используется
SUBROUTINE EVP_ESC_SET_WALK(P, B)
   INTEGER, INTENT(IN) :: P, B
   REAL(EB) :: RR
   AG_WALK(P) = 0
   IF (SG_WFRAC(B) >= 1._EB) THEN
      AG_WALK(P) = 1
      RETURN
   ENDIF
   IF (SG_WFRAC(B) <= 0._EB) RETURN
   IF (EVP_MODE == 1) THEN
      CALL RANDOM_NUMBER(RR)
      IF (RR < SG_WFRAC(B)) AG_WALK(P) = 1
   ELSE
      IF (MOD(AG_ID(P)*7919 + 104729, 1000) < NINT(SG_WFRAC(B)*1000._EB)) AG_WALK(P) = 1
   ENDIF
END SUBROUTINE EVP_ESC_SET_WALK


! Скорость персонала (рейсовый движок) на звене K: класс STAFF, плотность —
! балансная звена (A2), без случайной составляющей; эскалатор — горизонтальная
! скорость шага плюс полотно (пустые носилки несут шагом)
! Вид пути с учётом направления движения персонала: назад по лестнице/пандусу/
! эскалатору «вниз» — это движение вверх (коды меняются местами)
FUNCTION EVP_KDIR(IK, REV) RESULT(KD)
   INTEGER, INTENT(IN) :: IK
   LOGICAL, INTENT(IN) :: REV
   INTEGER :: KD
   KD = IK
   IF (REV) THEN
      SELECT CASE (IK)
      CASE (3); KD = 4
      CASE (4); KD = 3
      CASE (5); KD = 6
      CASE (6); KD = 5
      CASE (8); KD = 9
      CASE (9); KD = 8
      END SELECT
   ENDIF
END FUNCTION EVP_KDIR


! Скорость персонала (рейсовый движок) на звене K в направлении DIRN (+1 — по ходу
! участка, -1 — против): класс STAFF, плотность — балансная звена (A2), без случайной
! составляющей; эскалатор — горизонтальная скорость шага плюс полотно (пустые носилки
! несут шагом), вид пути — по фактическому направлению
FUNCTION EVP_RESCUE_SPEED(I, K, DIRN) RESULT(V)
   INTEGER, INTENT(IN) :: I, K, DIRN
   REAL(EB) :: V, DD, VB, KS, VW
   INTEGER :: IK, S, IKD
   IK = LK_KIND(K)
   IKD = EVP_KDIR(IK, DIRN < 0)
   DD = 0._EB
   ! плотность звена для пары — без площади самих пар и их немобильных (EVP_RFA, фаза 4)
   IF (LK_LEN(K) > 0._EB) DD = MAX(LK_FA(K) - EVP_RFA(K), 0._EB)/(LK_B(K)*LK_LEN(K))/CLS(AG_CLASS(I))%F
   IF (IK < EVP_KIND_ESCD) THEN
      V = EVP_SPEED(AG_CLASS(I), IKD, DD, LK_B(K))
      RETURN
   ENDIF
   S = LK_SEG(K)
   KS = 1._EB
   IF (SG_LEN(S) > 0._EB) KS = SG_LEN(S)/SQRT(SG_LEN(S)**2 + (SG_Z2(S)-SG_Z(S))**2)
   VW = EVP_SPEED(AG_CLASS(I), 1, DD, LK_B(K))*KS
   VB = SG_VBELT(S)*KS
   IF ((SG_EDIR(S) > 0) .EQV. (DIRN > 0)) THEN
      V = VW + VB
   ELSE
      V = MAX(VW - VB, 0._EB)
   ENDIF
END FUNCTION EVP_RESCUE_SPEED


! Позиция на графе путей по XB (точка или прямоугольник): прямоугольник —
! точка на доле FRAC покрытия звеньев, точка — ближайшая точка звена (проекция).
! KOUT = 0 — покрытие пусто
SUBROUTINE EVP_RESCUE_LOCATE(X1, X2, Y1, Y2, FRAC, KOUT, SOUT)
   REAL(EB), INTENT(IN) :: X1, X2, Y1, Y2, FRAC
   INTEGER, INTENT(OUT) :: KOUT
   REAL(EB), INTENT(OUT) :: SOUT
   INTEGER :: K
   REAL(EB) :: T0, T1, LCOV, ACC, TG, DX, DY, PX, PY, D2, D2MIN, TT
   LOGICAL :: POINT
   POINT = (X2-X1 < 0.01_EB .AND. Y2-Y1 < 0.01_EB)
   KOUT = 0; SOUT = 0._EB
   IF (.NOT. POINT) THEN
      LCOV = 0._EB
      DO K = 1, EVP_NLK
         CALL EVP_CLIP_LINK(K, X1, X2, Y1, Y2, T0, T1)
         IF (T1 > T0) LCOV = LCOV + (T1-T0)*LK_LEN(K)
      ENDDO
      IF (LCOV < 0.01_EB) RETURN
      ACC = 0._EB
      TG = FRAC*LCOV
      DO K = 1, EVP_NLK
         CALL EVP_CLIP_LINK(K, X1, X2, Y1, Y2, T0, T1)
         IF (T1 <= T0) CYCLE
         IF (ACC + (T1-T0)*LK_LEN(K) >= TG) THEN
            KOUT = K; SOUT = T0*LK_LEN(K) + (TG-ACC)
            RETURN
         ENDIF
         ACC = ACC + (T1-T0)*LK_LEN(K)
      ENDDO
      RETURN
   ENDIF
   PX = X1; PY = Y1
   D2MIN = HUGE(1._EB)
   DO K = 1, EVP_NLK
      DX = LK_UX(K)*LK_LEN(K); DY = LK_UY(K)*LK_LEN(K)
      TT = 0._EB
      IF (LK_LEN(K) > 0._EB) TT = ((PX-LK_X0(K))*DX + (PY-LK_Y0(K))*DY)/LK_LEN(K)**2
      TT = MIN(1._EB, MAX(0._EB, TT))
      D2 = (LK_X0(K)+TT*DX-PX)**2 + (LK_Y0(K)+TT*DY-PY)**2
      IF (D2 < D2MIN) THEN
         D2MIN = D2; KOUT = K; SOUT = TT*LK_LEN(K)
      ENDIF
   ENDDO
END SUBROUTINE EVP_RESCUE_LOCATE


! Слот агента модуля спасения: ROLE 1 — пара персонала (состояние 3, IDLE),
! ROLE 2 — немобильной человек (состояние 5); генератор не используется
SUBROUTINE EVP_ADD_RESCUE_AGENT(K, SLOC, IC, ROLE, T, ISLOT)
   INTEGER, INTENT(IN) :: K, IC, ROLE
   REAL(EB), INTENT(IN) :: SLOC, T
   INTEGER, INTENT(OUT) :: ISLOT
   IF (EVP_FREE == 0) CALL SHUTDOWN('ERROR: EVAC+ agent capacity exceeded')
   ISLOT = EVP_FREE
   EVP_FREE = AG_QNEXT(ISLOT)
   AG_LINK(ISLOT) = K
   AG_S(ISLOT) = MIN(MAX(SLOC, 0._EB), LK_LEN(K))
   AG_LAT(ISLOT) = 0._EB
   AG_CLASS(ISLOT) = IC
   AG_XIT(ISLOT) = 1
   AG_STATE(ISLOT) = 3
   AG_ROLE(ISLOT) = ROLE
   AG_RST(ISLOT) = EVP_RS_IDLE
   AG_TRG(ISLOT) = 0
   AG_WALK(ISLOT) = 0
   AG_V(ISLOT) = 0._EB
   AG_TOUT(ISLOT) = -1._EB
   AG_TW(ISLOT) = 0._EB
   AG_DIS(ISLOT) = 0
   AG_QNEXT(ISLOT) = 0
   AG_PEND(ISLOT) = 0
   AG_TBUD(ISLOT) = 0._EB
   AG_TEV(ISLOT) = T
   IF (ROLE == 2) AG_STATE(ISLOT) = 5
   IF (ROLE == 1) SG_NPLACE(LK_SEG(K)) = SG_NPLACE(LK_SEG(K)) + 1
   EVP_ILABEL = EVP_ILABEL + 1
   AG_ID(ISLOT) = EVP_ILABEL
   EVP_NALIVE = EVP_NALIVE + 1
END SUBROUTINE EVP_ADD_RESCUE_AGENT


! Случайный порядок немобильных (приоритет перестановки IMM_PRT, R32)
SUBROUTINE EVP_RESCUE_PERM
   INTEGER :: M, J, T
   REAL(EB) :: RR
   DO M = EVP_NIMM, 2, -1
      CALL RANDOM_NUMBER(RR)
      J = 1 + INT(RR*REAL(M,EB))
      IF (J > M) J = M
      T = IMM_PRT(M); IMM_PRT(M) = IMM_PRT(J); IMM_PRT(J) = T
   ENDDO
END SUBROUTINE EVP_RESCUE_PERM


! Размещение немобильных людей и пар персонала на начало прогона
SUBROUTINE EVP_RESCUE_PLACE
   INTEGER :: M, IP, K, S, ISLOT, NN, IG
   REAL(EB) :: SLOC, ZG, FRAC, DSEG
   IF (.NOT. EVP_RESCUE) RETURN
   EVP_NDELIV = 0; EVP_NASSIGN = 0; EVP_RSPRUN = -1._EB
   IF (EVP_NIMM > 0) THEN
      IMM_AGT = 0; IMM_PAIR = 0; IMM_T0 = -1._EB; IMM_TARR = -1._EB; IMM_TLOAD = -1._EB; IMM_TDEL = -1._EB; IMM_TEXIT = -1._EB
      IMM_CAD = 0._EB; IMM_NDOOR = 0; IMM_EXIT = 0
      DO M = 1, EVP_NIMM
         IMM_IX(M) = 0
         IF (TRIM(IMM_EXID(M)) /= 'null') THEN
            DO K = 1, EVP_NEX
               IF (TRIM(IMM_EXID(M)) == TRIM(EX_ID(K))) IMM_IX(M) = K
            ENDDO
            IF (IMM_IX(M) == 0) CALL SHUTDOWN('ERROR: EVIM: unknown EXIT_ID '//TRIM(IMM_EXID(M)))
         ENDIF
      ENDDO
   ENDIF
   IF (EVP_NPAIR > 0) THEN
      PR_AGT = 0; PR_NPATH = 0; PR_IPATH = 0; PR_TRIPS = 0; PR_NTRIP = 0; PR_GOD = 0._EB; PR_GODOOR = 0
   ENDIF
   IF (EVP_RORDER == 1 .AND. EVP_NIMM > 1) CALL EVP_RESCUE_PERM
   DO M = 1, EVP_NIMM
      NN = 1
      DO K = 1, M-1
         IF (IMM_GRP(K) == IMM_GRP(M)) NN = NN + 1
      ENDDO
      FRAC = 0.5_EB
      IF (IMM_NG(M) > 1) FRAC = (REAL(NN,EB)-0.5_EB)/REAL(IMM_NG(M),EB)
      CALL EVP_RESCUE_LOCATE(IMM_X1(M), IMM_X2(M), IMM_Y1(M), IMM_Y2(M), FRAC, K, SLOC)
      IF (K == 0) CALL SHUTDOWN('ERROR: EVIM '//TRIM(IMM_ID(M))//': XB covers no segment link')
      S = LK_SEG(K)
      IF (SG_KIND(S) == EVP_KIND_EXIT) CALL SHUTDOWN('ERROR: EVIM: an immobile person cannot be placed on an exit')
      IF (IMM_FLOOR(M) <= 0) THEN
         DSEG = REAL(K - SG_LSTART(S),EB)*LK_LEN(K) + SLOC
         ZG = SG_Z(S)
         IF (SG_LEN(S) > 0._EB) ZG = SG_Z(S) + (SG_Z2(S)-SG_Z(S))*DSEG/SG_LEN(S)
         IMM_FLOOR(M) = MAX(1, INT(ZG/EVP_RFLOORH) + 1)
         WRITE(LU_ERR,'(A,A,A,I0)') 'WARNING: EVIM ',TRIM(IMM_ID(M)),': FLOOR not set, derived from z: floor ',IMM_FLOOR(M)
      ENDIF
      CALL EVP_ADD_RESCUE_AGENT(K, SLOC, IMM_IC(M), 2, T_BEGIN, ISLOT)
      IMM_AGT(M) = ISLOT
      AG_IMM(IMM_AGT(M)) = M
   ENDDO
   DO IP = 1, EVP_NPAIR
      NN = 1
      DO K = 1, IP-1
         IF (PR_GRP(K) == PR_GRP(IP)) NN = NN + 1
      ENDDO
      FRAC = 0.5_EB
      IF (PR_NG(IP) > 1) FRAC = (REAL(NN,EB)-0.5_EB)/REAL(PR_NG(IP),EB)
      CALL EVP_RESCUE_LOCATE(PR_X1(IP), PR_X2(IP), PR_Y1(IP), PR_Y2(IP), FRAC, K, SLOC)
      IF (K == 0) CALL SHUTDOWN('ERROR: EVPS '//TRIM(PR_ID(IP))//': XB covers no segment link')
      CALL EVP_ADD_RESCUE_AGENT(K, SLOC, PR_IC(IP), 1, PR_TREADY(IP), ISLOT)
      PR_AGT(IP) = ISLOT
      IG = 0
   ENDDO
END SUBROUTINE EVP_RESCUE_PLACE


! Длины маршрута пары IP по видам пути от её позиции до немобильной (по списку узлов)
! Длины маршрута пары IP по видам пути от её позиции до немобильной (по списку
! узлов); вид пути — по фактическому направлению движения (назад по «лестнице вниз» —
! лестница вверх)
SUBROUTINE EVP_RESCUE_PATHLEN(IP, DK9, NDOOR)
   INTEGER, INTENT(IN) :: IP
   REAL(EB), INTENT(INOUT) :: DK9(EVP_NDK)
   INTEGER, INTENT(OUT) :: NDOOR
   INTEGER :: I, KH, S, SP, U, M, KD, KI
   REAL(EB) :: P, L, PIMM
   LOGICAL :: REV
   I = PR_AGT(IP)
   M = AG_TRG(I)
   SP = LK_SEG(AG_LINK(I))
   P = REAL(AG_LINK(I) - SG_LSTART(SP),EB)*LK_LEN(AG_LINK(I)) + AG_S(I)
   KI = AG_LINK(IMM_AGT(M))
   PIMM = REAL(KI - SG_LSTART(LK_SEG(KI)),EB)*LK_LEN(KI) + AG_S(IMM_AGT(M))
   NDOOR = 0
   IF (PR_NPATH(IP) == 1) THEN
      KD = EVP_KDIR(SG_KIND(SP), PIMM < P)
      DK9(KD) = DK9(KD) + ABS(PIMM - P)
      RETURN
   ENDIF
   DO KH = 1, PR_NPATH(IP)
      U = PR_PATH(KH,IP)
      S = (U+1)/2
      IF (S /= SP) THEN
         IF (SG_KIND(S) == 2) NDOOR = NDOOR + 1
         SP = S
         P = 0._EB
         IF (MOD(U,2) == 0) P = SG_LEN(S)
      ELSE
         REV = (MOD(U,2) == 1)
         L = SG_LEN(S) - P
         IF (REV) L = P
         KD = EVP_KDIR(SG_KIND(S), REV)
         DK9(KD) = DK9(KD) + L
         P = SG_LEN(S)
         IF (REV) P = 0._EB
      ENDIF
   ENDDO
   ! последний участок: от узла P к цели
   REV = (P > PIMM)
   KD = EVP_KDIR(SG_KIND(SP), REV)
   DK9(KD) = DK9(KD) + ABS(PIMM - P)
END SUBROUTINE EVP_RESCUE_PATHLEN


! Длины переноски от немобильной M до выхода IEX по видам пути (маршрут EVP_NH)
SUBROUTINE EVP_RESCUE_CARRYLEN(M, IEX, NDOOR)
   INTEGER, INTENT(IN) :: M, IEX
   INTEGER, INTENT(OUT) :: NDOOR
   INTEGER :: S, KH, KD, KI
   REAL(EB) :: P
   KI = AG_LINK(IMM_AGT(M))
   S = LK_SEG(KI)
   P = REAL(KI - SG_LSTART(S),EB)*LK_LEN(KI) + AG_S(IMM_AGT(M))
   NDOOR = 0
   KD = EVP_DKIND(SG_KIND(S))
   IMM_CAD(KD,M) = IMM_CAD(KD,M) + SG_LEN(S) - P
   DO KH = 1, EVP_NSGTOT + 1
      IF (SG_KIND(S) == EVP_KIND_EXIT) RETURN
      S = EVP_NH(S, IEX)
      IF (S <= 0) CALL SHUTDOWN('ERROR: EVAC+ RESCUE: routing failure on the carry route')
      IF (SG_KIND(S) == 2) NDOOR = NDOOR + 1
      KD = EVP_DKIND(SG_KIND(S))
      IMM_CAD(KD,M) = IMM_CAD(KD,M) + SG_LEN(S)
   ENDDO
   CALL SHUTDOWN('ERROR: EVAC+ RESCUE: carry route loop')
END SUBROUTINE EVP_RESCUE_CARRYLEN


! Назначение рейса свободной паре IP: кратчайшие пути (Дейкстра) от позиции пары
! по неориентированному графу (узлы 2S-1 — начало участка, 2S — конец), выбор
! немобильной (NEAREST — ближайшая, RANDOM — первая по приоритету перестановки),
! проверка лимита табл. П2.10, список узлов маршрута и длины по видам пути
SUBROUTINE EVP_RESCUE_ASSIGN(IP, OK)
   INTEGER, INTENT(IN) :: IP
   LOGICAL, INTENT(OUT) :: OK
   INTEGER :: I, M, MBEST, S, U, V, J, T, NPATH, NN, KH, KI, NSP
   REAL(EB) :: DU, ALT, SPOS, DBEST, DISTM, PIMM
   REAL(EB), ALLOCATABLE :: DIST(:)
   INTEGER, ALLOCATABLE :: PREV(:), PATH(:)
   LOGICAL, ALLOCATABLE :: DONEN(:)
   OK = .FALSE.
   MBEST = 0
   DO M = 1, EVP_NIMM
      IF (IMM_PAIR(M) == 0) THEN
         MBEST = M
         EXIT
      ENDIF
   ENDDO
   IF (MBEST == 0) RETURN
   I = PR_AGT(IP)
   NN = 2*EVP_NSGTOT
   ALLOCATE(DIST(NN), PREV(NN), DONEN(NN), PATH(NN+1))
   DIST = HUGE(1._EB); PREV = 0; DONEN = .FALSE.
   NSP = LK_SEG(AG_LINK(I)); SPOS = AG_S(I)
   DIST(2*NSP-1) = SPOS
   DIST(2*NSP) = SG_LEN(NSP) - SPOS
   DO U = 1, NN
      V = 0; DU = HUGE(1._EB)
      DO J = 1, NN
         IF (.NOT. DONEN(J) .AND. DIST(J) < DU) THEN
            DU = DIST(J); V = J
         ENDIF
      ENDDO
      IF (V == 0) EXIT
      DONEN(V) = .TRUE.
      S = (V+1)/2
      IF (MOD(V,2) == 1) THEN
         ! начало участка S: конец того же участка и концы предшественников
         ALT = DU + SG_LEN(S)
         IF (ALT < DIST(2*S)) THEN
            DIST(2*S) = ALT; PREV(2*S) = V
         ENDIF
         DO J = 1, SG_NPRE(S)
            T = SG_PRE(S,J)
            IF (DU < DIST(2*T)) THEN
               DIST(2*T) = DU; PREV(2*T) = V
            ENDIF
         ENDDO
      ELSE
         ! конец участка S: начало того же участка и начала последователей
         ALT = DU + SG_LEN(S)
         IF (ALT < DIST(2*S-1)) THEN
            DIST(2*S-1) = ALT; PREV(2*S-1) = V
         ENDIF
         DO J = 1, 2
            T = SG_NXT(S,J)
            IF (T == 0) CYCLE
            IF (DU < DIST(2*T-1)) THEN
               DIST(2*T-1) = DU; PREV(2*T-1) = V
            ENDIF
         ENDDO
      ENDIF
   ENDDO
   ! выбор немобильной
   DBEST = HUGE(1._EB); MBEST = 0
   DO M = 1, EVP_NIMM
      IF (IMM_PAIR(M) /= 0) CYCLE
      KI = AG_LINK(IMM_AGT(M)); S = LK_SEG(KI)
      SPOS = AG_S(IMM_AGT(M))
      DISTM = MIN(DIST(2*S-1) + SPOS, DIST(2*S) + SG_LEN(S) - SPOS)
      IF (S == NSP) DISTM = ABS(SPOS - AG_S(I))
      IF (EVP_RORDER == 1) DISTM = REAL(IMM_PRT(M),EB) + 0.001_EB*DISTM
      IF (DISTM < DBEST) THEN
         DBEST = DISTM; MBEST = M
      ENDIF
   ENDDO
   IF (MBEST == 0) THEN
      DEALLOCATE(DIST, PREV, DONEN, PATH)
      RETURN
   ENDIF
   M = MBEST
   KI = AG_LINK(IMM_AGT(M)); S = LK_SEG(KI)
   PIMM = REAL(KI - SG_LSTART(S),EB)*LK_LEN(KI) + AG_S(IMM_AGT(M))
   ! восстановление пути от немобильной к паре
   NPATH = 0
   IF (S == NSP) THEN
      NPATH = 1
      IF (PIMM >= AG_S(I) + REAL(AG_LINK(I) - SG_LSTART(NSP),EB)*LK_LEN(AG_LINK(I))) THEN
         PATH(1) = 2*S
      ELSE
         PATH(1) = 2*S-1
      ENDIF
   ELSE
      U = 2*S-1; DU = DIST(2*S-1) + PIMM
      IF (DIST(2*S) + SG_LEN(S) - PIMM < DU) THEN
         U = 2*S; DU = DIST(2*S) + SG_LEN(S) - PIMM
      ENDIF
      IF (DU >= HUGE(1._EB)) CALL SHUTDOWN('ERROR: EVAC+ RESCUE: no route from a staff pair to an immobile person')
      V = U
      DO WHILE (V /= 0 .AND. NPATH <= NN)
         NPATH = NPATH + 1
         PATH(NPATH) = V
         V = PREV(V)
      ENDDO
      DO KH = 1, NPATH/2
         T = PATH(KH); PATH(KH) = PATH(NPATH+1-KH); PATH(NPATH+1-KH) = T
      ENDDO
   ENDIF
   ! лимит рейсов (табл. П2.10)
   KH = IMM_FLOOR(M)
   IF (EVP_RTRIP) THEN
      IF (PR_TRIPS(IP,KH) + 1 > EVP_TRIPLIM(KH)) THEN
         WRITE(MESSAGE,'(A,A,A,I0,A)') 'ERROR: EVAC+ RESCUE: pair ',TRIM(PR_ID(IP)),' exceeds trip limit (floor ',KH,', table P2.10)'
         CALL SHUTDOWN(MESSAGE)
      ENDIF
   ENDIF
   PR_TRIPS(IP,KH) = PR_TRIPS(IP,KH) + 1
   PR_NTRIP(IP) = PR_NTRIP(IP) + 1
   IMM_PAIR(M) = IP
   EVP_NASSIGN = EVP_NASSIGN + 1
   AG_TRG(I) = M
   PR_NPATH(IP) = NPATH; PR_IPATH(IP) = 1
   PR_PATH(1:NPATH,IP) = PATH(1:NPATH)
   PR_GOD(:,IP) = 0._EB
   CALL EVP_RESCUE_PATHLEN(IP, PR_GOD(1,IP), PR_GODOOR(IP))
   DEALLOCATE(DIST, PREV, DONEN, PATH)
   OK = .TRUE.
END SUBROUTINE EVP_RESCUE_ASSIGN


! Движение пары IP по маршруту за время TAU (с): скорость по звеньям с учётом
! плотности звена, точные моменты пересечения звеньев, узлов и цели; ARRIV —
! пара достигла немобильной, TAU — остаток времени после прибытия
! Движение пары IP по маршруту за время TAU (с): скорость по звеньям с учётом
! плотности звена и направления, точные моменты пересечения звеньев, узлов и цели;
! ARRIV — пара достигла немобильной, TAU — остаток времени после прибытия
SUBROUTINE EVP_RESCUE_MOVE(IP, T, TAU, ARRIV)
   INTEGER, INTENT(IN) :: IP
   REAL(EB), INTENT(IN) :: T
   REAL(EB), INTENT(INOUT) :: TAU
   LOGICAL, INTENT(OUT) :: ARRIV
   INTEGER :: I, M, K, S, U, UN, KHOP, KFROM, KL, SGNEW, KI, SI, DIRN
   REAL(EB) :: SPOS, V, DTLEG, DSEG, DIMM
   I = PR_AGT(IP); M = AG_TRG(I)
   ARRIV = .FALSE.
   IF (TAU <= 0._EB) RETURN
   K = AG_LINK(I); SPOS = AG_S(I)
   KI = AG_LINK(IMM_AGT(M)); SI = LK_SEG(KI)
   DIMM = REAL(KI - SG_LSTART(SI),EB)*LK_LEN(KI) + AG_S(IMM_AGT(M))
   S = LK_SEG(K); KFROM = SG_LSTART(S)
   DSEG = REAL(K - KFROM,EB)*LK_LEN(K) + SPOS
   DO KHOP = 1, 8*EVP_NSGTOT + 8
      S = LK_SEG(K); KFROM = SG_LSTART(S)
      IF (S == SI) THEN
         ! цель в текущем участке: направление — к цели
         DIRN = 1
         IF (DIMM < DSEG) DIRN = -1
         V = EVP_RESCUE_SPEED(I, K, DIRN)
         AG_V(I) = V
         IF (V <= 0._EB) EXIT
         DTLEG = ABS(DIMM - DSEG)/V
         IF (DTLEG <= TAU + 1.E-12_EB) THEN
            TAU = TAU - DTLEG
            DSEG = DIMM
            ARRIV = .TRUE.
            EXIT
         ENDIF
         DSEG = DSEG + DIRN*V*TAU
         TAU = 0._EB
         EXIT
      ENDIF
      ! узел маршрута: конец участка (чётный, вперёд) или начало (нечётный, назад)
      IF (PR_IPATH(IP) > PR_NPATH(IP)) CALL SHUTDOWN('ERROR: EVAC+ RESCUE: path exhausted before the target')
      U = PR_PATH(PR_IPATH(IP),IP)
      IF (MOD(U,2) == 0) THEN
         DIRN = 1
      ELSE
         DIRN = -1
      ENDIF
      V = EVP_RESCUE_SPEED(I, K, DIRN)
      AG_V(I) = V
      IF (V <= 0._EB) EXIT
      SPOS = DSEG - REAL(K - KFROM,EB)*LK_LEN(K)
      IF (DIRN > 0) THEN
         DTLEG = (LK_LEN(K) - SPOS)/V
      ELSE
         DTLEG = SPOS/V
      ENDIF
      IF (DTLEG > TAU) THEN
         DSEG = DSEG + DIRN*V*TAU
         TAU = 0._EB
         EXIT
      ENDIF
      TAU = TAU - DTLEG
      IF (DIRN > 0) THEN
         DSEG = DSEG + (LK_LEN(K) - SPOS)
         IF (.NOT. LK_LAST(K)) THEN
            K = K + 1
            CYCLE
         ENDIF
      ELSE
         DSEG = DSEG - SPOS
         IF (K > KFROM) THEN
            K = K - 1
            CYCLE
         ENDIF
      ENDIF
      ! узел U достигнут: переход к следующему узлу (через звенья нулевой длины — проёмы)
      PR_IPATH(IP) = PR_IPATH(IP) + 1
      IF (PR_IPATH(IP) > PR_NPATH(IP)) CALL SHUTDOWN('ERROR: EVAC+ RESCUE: path exhausted at a node')
      UN = PR_PATH(PR_IPATH(IP),IP)
      SGNEW = (UN+1)/2
      IF (SGNEW /= S .AND. SG_LSTART(S) > 0 .AND. SG_LSTART(SGNEW) > 0) THEN
         SG_NGONE(S) = SG_NGONE(S) + 1
         SG_NIN(SGNEW) = SG_NIN(SGNEW) + 1
      ENDIF
      IF (SG_LSTART(SGNEW) == 0) THEN
         ! проём: следующий узел — другой конец проёма, затем участок за ним
         PR_IPATH(IP) = PR_IPATH(IP) + 1
         IF (PR_IPATH(IP) > PR_NPATH(IP)) CALL SHUTDOWN('ERROR: EVAC+ RESCUE: path exhausted in a doorway')
         UN = PR_PATH(PR_IPATH(IP),IP)
         SGNEW = (UN+1)/2
         IF (SG_LSTART(SGNEW) == 0) CALL SHUTDOWN('ERROR: EVAC+ RESCUE: consecutive zero-length segments on a staff route')
         PR_IPATH(IP) = PR_IPATH(IP) + 1
         IF (PR_IPATH(IP) > PR_NPATH(IP)) CALL SHUTDOWN('ERROR: EVAC+ RESCUE: path ends in a doorway')
         UN = PR_PATH(PR_IPATH(IP),IP)
         SGNEW = (UN+1)/2
         IF (SG_LSTART(SGNEW) == 0) CALL SHUTDOWN('ERROR: EVAC+ RESCUE: consecutive zero-length segments on a staff route')
         SG_NIN(SGNEW) = SG_NIN(SGNEW) + 1
      ENDIF
      ! позиция в новом участке — у достигнутого узла; следующий шаг — к следующему узлу
      PR_IPATH(IP) = PR_IPATH(IP) + 1
      IF (MOD(UN,2) == 0) THEN
         K = SG_LSTART(SGNEW) + SG_NLINK(SGNEW) - 1
         DSEG = SG_LEN(SGNEW)
      ELSE
         K = SG_LSTART(SGNEW)
         DSEG = 0._EB
      ENDIF
   ENDDO
   ! запись позиции
   S = LK_SEG(K); KFROM = SG_LSTART(S)
   KL = KFROM + MIN(INT(DSEG/LK_LEN(K)), SG_NLINK(S)-1)
   KL = MAX(KL, KFROM)
   SPOS = DSEG - REAL(KL - KFROM,EB)*LK_LEN(KL)
   SPOS = MIN(MAX(SPOS, 0._EB), LK_LEN(KL))
   AG_LINK(I) = KL
   AG_S(I) = SPOS
   EVP_WSV(1,KL) = EVP_WSV(1,KL) + AG_V(I)
   EVP_WSFV(1,KL) = EVP_WSFV(1,KL) + CLS(AG_CLASS(I))%F*AG_V(I)
END SUBROUTINE EVP_RESCUE_MOVE


! Пара с носилками достигла выхода (граница проходится без лимита, A9):
! перекладывание T_LOAD от точного момента прибытия T - OVER/V
SUBROUTINE EVP_RESCUE_DELIVER(P, T)
   INTEGER, INTENT(IN) :: P
   REAL(EB), INTENT(IN) :: T
   INTEGER :: M, K
   REAL(EB) :: TREA
   M = AG_TRG(P)
   TREA = T
   IF (AG_V(P) > 0._EB) TREA = T - AG_S(P)/AG_V(P)
   K = AG_LINK(P)
   AG_STATE(P) = 3
   AG_RST(P) = EVP_RS_UNLOAD
   AG_TEV(P) = TREA + EVP_RTLOAD*60._EB
   AG_S(P) = LK_LEN(K)
   AG_V(P) = 0._EB
   IMM_TEXIT(M) = TREA
   IMM_EXIT(M) = AG_XIT(P)
END SUBROUTINE EVP_RESCUE_DELIVER


! Фаза 3с шага: таймеры пар (готовность, укладывание, перекладывание), назначения
! рейсов, движение за немобильной; времена событий — точные внутри шага (SPEC, 4.2)
SUBROUTINE EVP_RESCUE_STEP(T)
   REAL(EB), INTENT(IN) :: T
   INTEGER :: IP, I, M, S
   REAL(EB) :: TAU, TARR, LATI
   LOGICAL :: OK, ARRIV
   DO IP = 1, EVP_NPAIR
      I = PR_AGT(IP)
      IF (AG_STATE(I) == 2) CYCLE
      M = AG_TRG(I)
      SELECT CASE (AG_RST(I))
      CASE (EVP_RS_IDLE)
         IF (T + 1.E-9_EB < AG_TEV(I)) CYCLE
         TAU = MAX(T - AG_TEV(I), 0._EB)
         CALL EVP_RESCUE_ASSIGN(IP, OK)
         IF (.NOT. OK) THEN
            IF (EVP_NDELIV >= EVP_NIMM) THEN
               ! все немобильные спасены — возврата нет (п. 12)
               AG_STATE(I) = 2
               EVP_NALIVE = EVP_NALIVE - 1
               SG_NGONE(LK_SEG(AG_LINK(I))) = SG_NGONE(LK_SEG(AG_LINK(I))) + 1
            ELSE
               AG_TEV(I) = T
            ENDIF
            CYCLE
         ENDIF
         IF (EVP_OUTRUN) IMM_T0(AG_TRG(I)) = T - TAU
         AG_RST(I) = EVP_RS_GO
         AG_STATE(I) = 4
         AG_TBUD(I) = TAU
      CASE (EVP_RS_GO)
         AG_TBUD(I) = EVP_DT
      CASE (EVP_RS_LOAD)
         IF (T + 1.E-9_EB < AG_TEV(I)) CYCLE
         TAU = MAX(T - AG_TEV(I), 0._EB)
         ! переноска: штатный механизм, класс STRETCHER, ближайший выход немобильной
         AG_CLASS(I) = EVP_IC_STRETCHER
         AG_XIT(I) = IMM_IX(M)
         IF (AG_XIT(I) <= 0) AG_XIT(I) = MINLOC(EVP_DEXIT(LK_SEG(AG_LINK(I)),1:EVP_NEX), 1)
         AG_RST(I) = EVP_RS_CARRY
         AG_STATE(I) = 0
         AG_DIS(I) = 0
         AG_PEND(I) = 0
         AG_TBUD(I) = TAU
         AG_V(I) = EVP_RESCUE_SPEED(I, AG_LINK(I), 1)
         IMM_CAD(:,M) = 0._EB
         CALL EVP_RESCUE_CARRYLEN(M, AG_XIT(I), IMM_NDOOR(M))
         IMM_TLOAD(M) = AG_TEV(I)
      CASE (EVP_RS_UNLOAD)
         IF (T + 1.E-9_EB < AG_TEV(I)) CYCLE
         TAU = MAX(T - AG_TEV(I), 0._EB)
         ! перекладывание закончено: немобильная доставлена
         IMM_TDEL(M) = AG_TEV(I)
         EVP_RSPRUN = MAX(EVP_RSPRUN, AG_TEV(I))
         EVP_NDELIV = EVP_NDELIV + 1
         IF (EVP_OUTRUN) CALL EVP_RESCUE_CSV(IP, M)
         AG_STATE(IMM_AGT(M)) = 2
         EVP_NALIVE = EVP_NALIVE - 1
         AG_CLASS(I) = PR_IC(IP)
         AG_RST(I) = EVP_RS_IDLE
         AG_TEV(I) = AG_TEV(I)
         CALL EVP_RESCUE_ASSIGN(IP, OK)
         IF (.NOT. OK) THEN
            AG_STATE(I) = 2
            EVP_NALIVE = EVP_NALIVE - 1
            SG_NGONE(LK_SEG(AG_LINK(I))) = SG_NGONE(LK_SEG(AG_LINK(I))) + 1
            CYCLE
         ENDIF
         IF (EVP_OUTRUN) IMM_T0(AG_TRG(I)) = AG_TEV(I)
         M = AG_TRG(I)
         AG_RST(I) = EVP_RS_GO
         AG_STATE(I) = 4
         AG_TBUD(I) = TAU
      CASE DEFAULT
         CYCLE
      END SELECT
   ENDDO
   ! движение по маршрутам
   DO IP = 1, EVP_NPAIR
      I = PR_AGT(IP)
      IF (AG_STATE(I) /= 4 .OR. AG_RST(I) /= EVP_RS_GO) CYCLE
      TAU = AG_TBUD(I)
      CALL EVP_RESCUE_MOVE(IP, T, TAU, ARRIV)
      AG_TBUD(I) = 0._EB
      IF (ARRIV) THEN
         M = AG_TRG(I)
         TARR = T - TAU
         AG_RST(I) = EVP_RS_LOAD
         AG_STATE(I) = 3
         AG_TEV(I) = TARR + EVP_RTLOAD*60._EB
         IMM_TARR(M) = TARR
      ENDIF
   ENDDO
   ! немобильная следует за парой (укладывание, переноска, перекладывание)
   DO IP = 1, EVP_NPAIR
      I = PR_AGT(IP)
      IF (AG_STATE(I) == 2 .OR. AG_STATE(I) == 5) CYCLE
      IF (AG_ROLE(I) /= 1) CYCLE
      IF (AG_RST(I) == EVP_RS_CARRY .OR. AG_RST(I) == EVP_RS_LOAD .OR. AG_RST(I) == EVP_RS_UNLOAD) THEN
         M = AG_TRG(I)
         LATI = MIN(0.35_EB, MAX(LK_B(AG_LINK(I))*0.5_EB - 0.1_EB, 0._EB))
         AG_LINK(IMM_AGT(M)) = AG_LINK(I)
         AG_S(IMM_AGT(M)) = AG_S(I)
         AG_LAT(IMM_AGT(M)) = LATI
      ENDIF
   ENDDO
END SUBROUTINE EVP_RESCUE_STEP


! Строка CHID_evac_rescue.csv (немобильная) и CHID_evac_staff.csv (рейс пары)
SUBROUTINE EVP_RESCUE_CSV(P, M)
   INTEGER, INTENT(IN) :: P, M
   INTEGER :: IP, J, IE
   IP = 1
   DO J = 1, EVP_NPAIR
      IF (PR_AGT(J) == P) IP = J
   ENDDO
   IE = IMM_EXIT(M)
   IF (IE <= 0 .OR. IE > EVP_NEX) IE = 1
   WRITE(LU_EVPRSC,'(A,A,I0,A,A,A)',ADVANCE='NO') TRIM(IMM_ID(M)), ',', IMM_FLOOR(M), ',', TRIM(EX_ID(IE)), ','
   WRITE(LU_EVPRSC,'(A,A,A,A)',ADVANCE='NO') '1,', TRIM(PR_ID(IP)), ',', ' '
   WRITE(LU_EVPRSC,'(4(F10.3,A))',ADVANCE='NO') IMM_T0(M), ',', IMM_TARR(M), ',', IMM_TLOAD(M), ',', IMM_TDEL(M), ','
   WRITE(LU_EVPRSC,'(8(F10.3,A))',ADVANCE='NO') IMM_CAD(1,M), ',', IMM_CAD(3,M), ',', IMM_CAD(4,M), ',', IMM_CAD(5,M), ',', &
        IMM_CAD(6,M), ',', IMM_CAD(2,M), ',', IMM_CAD(8,M), ',', IMM_CAD(9,M), ','
   WRITE(LU_EVPRSC,'(I0)') IMM_NDOOR(M)
   WRITE(LU_EVPSTF,'(A,A,A,A,I0,A,A,A)',ADVANCE='NO') TRIM(PR_ID(IP)), ',', TRIM(IMM_ID(M)), ',', IMM_FLOOR(M), ',', TRIM(EX_ID(IE)), ','
   WRITE(LU_EVPSTF,'(5(F10.3,A))',ADVANCE='NO') IMM_T0(M), ',', IMM_TARR(M), ',', IMM_TLOAD(M), ',', IMM_TEXIT(M), ',', IMM_TDEL(M), ','
   WRITE(LU_EVPSTF,'(8(F10.3,A))',ADVANCE='NO') PR_GOD(1,IP), ',', PR_GOD(3,IP), ',', PR_GOD(4,IP), ',', PR_GOD(5,IP), ',', &
        PR_GOD(6,IP), ',', PR_GOD(2,IP), ',', PR_GOD(8,IP), ',', PR_GOD(9,IP), ','
   WRITE(LU_EVPSTF,'(7(F10.3,A),F10.3)') IMM_CAD(1,M), ',', IMM_CAD(3,M), ',', IMM_CAD(4,M), ',', IMM_CAD(5,M), ',', &
        IMM_CAD(6,M), ',', IMM_CAD(2,M), ',', IMM_CAD(8,M), ',', IMM_CAD(9,M)
END SUBROUTINE EVP_RESCUE_CSV


! Сводка пакета по t_рсп: выборка, квантиль (та же порядковая статистика, что и для
! времени эвакуации), файл CHID_evac_rescue_dist.csv (SPEC, разд. 5)
SUBROUTINE EVP_RESCUE_BATCH
   INTEGER :: N, J, ND, K95
   REAL(EB) :: TV, SS
   REAL(EB), ALLOCATABLE :: TS(:)
   ND = MIN(EVP_RUNSDONE, EVP_RUNS)
   IF (ND < 1) RETURN
   ALLOCATE(TS(ND))
   TS(1:ND) = EVP_TSAMPR(1:ND)
   DO J = 2, ND
      TV = TS(J)
      N = J - 1
      DO WHILE (N >= 1)
         IF (TS(N) <= TV) EXIT
         TS(N+1) = TS(N)
         N = N - 1
      ENDDO
      TS(N+1) = TV
   ENDDO
   N = ND - INT((1._EB-EVP_PROB)*REAL(ND,EB) + 1.E-9_EB)
   N = MIN(MAX(N,1),ND)
   EVP_RSQ = TS(N)
   EVP_RSMIN = TS(1)
   EVP_RSMAX = TS(ND)
   EVP_RSMEAN = SUM(TS(1:ND))/REAL(ND,EB)
   EVP_RSND = ND
   LU_EVPRD = GET_FILE_NUMBER()
   OPEN(LU_EVPRD, FILE=TRIM(CHID)//'_evac_rescue_dist.csv', FORM='FORMATTED', STATUS='REPLACE')
   WRITE(LU_EVPRD,'(A)') 'Run,Seed,T_rsp_s'
   DO N = 1, ND
      WRITE(LU_EVPRD,'(I0,A,I0,A,F10.2)') N, ',', EVP_SEED+N-1, ',', EVP_TSAMPR(N)
   ENDDO
   WRITE(LU_EVPRD,'(A)') ' '
   WRITE(LU_EVPRD,'(A,I0)')    'Summary,N_runs,',ND
   WRITE(LU_EVPRD,'(A,F8.4)')  'Summary,P,',EVP_PROB
   WRITE(LU_EVPRD,'(A,F10.2)') 'Summary,T_rsp_quantile_s,',EVP_RSQ
   WRITE(LU_EVPRD,'(A,F10.2)') 'Summary,T_rsp_min_s,',EVP_RSMIN
   WRITE(LU_EVPRD,'(A,F10.2)') 'Summary,T_rsp_max_s,',EVP_RSMAX
   WRITE(LU_EVPRD,'(A,F10.2)') 'Summary,T_rsp_mean_s,',EVP_RSMEAN
   CLOSE(LU_EVPRD)
   LU_EVPRD = 0
   DEALLOCATE(TS)
END SUBROUTINE EVP_RESCUE_BATCH


SUBROUTINE GET_REV_EVACP(REV_NUMBER, REV_DATE)
   INTEGER, INTENT(INOUT) :: REV_NUMBER
   CHARACTER(255), INTENT(INOUT) :: REV_DATE
   IF (EVP_REVNUM > REV_NUMBER) THEN
      REV_NUMBER = EVP_REVNUM
      WRITE(REV_DATE,'(A)') EVP_REVDATE
   ENDIF
END SUBROUTINE GET_REV_EVACP

! ---------------------------------------------------------------------------
! R33: сетевая гидравлическая модель эвакуации (MODE='FLOW'). Второй движок
! EVAC+: граф участков (&EVSG/&EVST/&EVRP либо AUTO_GRAPH), источники (&EVHR),
! маршруты и очереди границ общие с агентной моделью; заменяются закон
! движения и пропуск границ. Плотность участка D = N/(L*W), чел/м2; скорость
! V_TYPE(D) по таблицам &EVFLOW (линейная интерполяция, экстраполяция
! запрещена - плато), полка v >= DMIN_SPEED*V(0); очередь вдоль оси с
! дистанцией f/W между людьми, обгон не моделируется; граница - накопитель
! кредита credit += q_TYPE(D_eff)*W_eff*dT/(60*f), D_eff = max(D_i, D_j) зажат
! [QCLAMP_LO, QCLAMP_HI]; конфликт слияний - round-robin по входящим границам.
! Обновление синхронное: позиции считаются от снимка на начало шага.
! ---------------------------------------------------------------------------

! Индекс таблицы FLOW по виду пути участка (пандусы - как горизонтальный путь)
FUNCTION EVP_FLOW_IT(IK) RESULT(IT)
   INTEGER, INTENT(IN) :: IK
   INTEGER :: IT
   SELECT CASE (IK)
   CASE (2);      IT = 2
   CASE (3);      IT = 3
   CASE (4);      IT = 4
   CASE DEFAULT;  IT = 1
   END SELECT
END FUNCTION EVP_FLOW_IT

! Скорость V_TYPE(D), м/мин: линейная интерполяция, за пределами таблицы - плато
FUNCTION EVP_FLOW_VTAB(IT, D) RESULT(V)
   INTEGER, INTENT(IN) :: IT
   REAL(EB), INTENT(IN) :: D
   REAL(EB) :: V
   INTEGER :: N, K
   N = FLW_NT(IT)
   IF (N <= 1) THEN
      V = FLW_VT(IT,1)
   ELSEIF (D <= FLW_DT(IT,1)) THEN
      V = FLW_VT(IT,1)
   ELSEIF (D >= FLW_DT(IT,N)) THEN
      V = FLW_VT(IT,N)
   ELSE
      V = FLW_VT(IT,N)
      DO K = 2, N
         IF (D <= FLW_DT(IT,K)) THEN
            V = FLW_VT(IT,K-1) + (FLW_VT(IT,K)-FLW_VT(IT,K-1))*(D-FLW_DT(IT,K-1))/(FLW_DT(IT,K)-FLW_DT(IT,K-1))
            EXIT
         ENDIF
      ENDDO
   ENDIF
END FUNCTION EVP_FLOW_VTAB

! Интенсивность q_TYPE(D), м/мин (П2.2: q = D*f*V, ограничена q_max П2.8);
! при плотности перед границей выше 0.9 м2/м2 - режим скопления, q <= q_Dmax
! по эффективной ширине границы (П2.8)
FUNCTION EVP_FLOW_QTAB(IT, D, WEFF) RESULT(Q)
   INTEGER, INTENT(IN) :: IT
   REAL(EB), INTENT(IN) :: D, WEFF
   REAL(EB) :: Q
   INTEGER :: N, K
   N = FLW_NT(IT)
   IF (N <= 1) THEN
      Q = FLW_QT(IT,1)
   ELSEIF (D <= FLW_DT(IT,1)) THEN
      Q = FLW_QT(IT,1)
   ELSEIF (D >= FLW_DT(IT,N)) THEN
      Q = FLW_QT(IT,N)
   ELSE
      Q = FLW_QT(IT,N)
      DO K = 2, N
         IF (D <= FLW_DT(IT,K)) THEN
            Q = FLW_QT(IT,K-1) + (FLW_QT(IT,K)-FLW_QT(IT,K-1))*(D-FLW_DT(IT,K-1))/(FLW_DT(IT,K)-FLW_DT(IT,K-1))
            EXIT
         ENDIF
      ENDDO
   ENDIF
   IF (D*FLW_CAP > 0.9_EB) Q = MIN(Q, EVP_QDMAX_OF(IT, WEFF))
END FUNCTION EVP_FLOW_QTAB

! Таблицы по умолчанию: формула (П2.1) с параметрами группы М0-3 таблицы П2.6,
! коэффициент влияния проёма m (П2.1), пределы q_max/q_Dmax (П2.8); сетка
! плотности 0..9 чел/м2 с шагом 0.1. Таблица задаётся во вводе - default не строится
SUBROUTINE EVP_FLOW_DEFAULTS
   INTEGER :: IT, K
   REAL(EB) :: V0, A, D0, D, DM, V, Q
   DO IT = 1, 4
      IF (FLW_USER(IT)) CYCLE
      V0 = CLS(3)%V0(IT)
      A  = CLS(3)%AV(IT)
      D0 = CLS(3)%D0(IT)
      FLW_NT(IT) = 91
      DO K = 0, 90
         D = 0.1_EB*REAL(K,EB)
         DM = D*FLW_CAP
         IF (D <= D0 .OR. D < 1.E-10_EB) THEN
            V = V0
         ELSE
            V = V0*(1._EB - A*LOG(D/D0))
         ENDIF
         IF (IT == 2 .AND. DM >= 0.5_EB) V = V*(1.25_EB - 0.05_EB*DM)
         IF (D > 1.E-10_EB) V = MIN(V, EVP_QMAX(IT)/(D*FLW_CAP))
         IF (DM > 0.9_EB .AND. D > 1.E-10_EB .AND. IT /= 2) V = MIN(V, EVP_QDMAXF(IT)/(D*FLW_CAP))
         V = MAX(V, 0._EB)
         FLW_DT(IT,K+1) = D
         FLW_VT(IT,K+1) = V
         Q = MIN(D*FLW_CAP*V, EVP_QMAX(IT))
         FLW_QT(IT,K+1) = Q
      ENDDO
   ENDDO
END SUBROUTINE EVP_FLOW_DEFAULTS

! Запоминание таблицы из &EVFLOW (плотности строго возрастают, 2..FLW_NPT точек)
SUBROUTINE EVP_FLOW_SET_TAB(IT, N, D, V, Q)
   INTEGER, INTENT(IN) :: IT, N
   REAL(EB), INTENT(IN) :: D(FLW_NPT), V(FLW_NPT), Q(FLW_NPT)
   INTEGER :: K
   IF (N == 0) RETURN
   IF (N < 2 .OR. N > FLW_NPT) CALL SHUTDOWN('ERROR: EVFLOW: a table needs 2..100 points')
   DO K = 1, N
      IF (D(K) < 0._EB .OR. V(K) < 0._EB .OR. Q(K) < 0._EB) CALL SHUTDOWN('ERROR: EVFLOW: negative table point')
      IF (K > 1 .AND. D(K) <= D(K-1)) CALL SHUTDOWN('ERROR: EVFLOW: table densities must increase')
      FLW_DT(IT,K) = D(K)
      FLW_VT(IT,K) = V(K)
      FLW_QT(IT,K) = Q(K)
   ENDDO
   FLW_NT(IT) = N
   FLW_USER(IT) = .TRUE.
END SUBROUTINE EVP_FLOW_SET_TAB

! Агент на участке SAG относится к питающему потоку границы ISEG с учётом
! сквозных участков нулевой длины (проём передаёт людей дальше, не меняя звена)
RECURSIVE FUNCTION EVP_FLOW_UPSTREAM(ISEG, SAG, DEPTH) RESULT(RES)
   INTEGER, INTENT(IN) :: ISEG, SAG, DEPTH
   LOGICAL :: RES
   INTEGER :: K
   IF (SAG == ISEG) THEN
      RES = .TRUE.
   ELSEIF (SG_LSTART(ISEG) > 0 .OR. SG_NPRE(ISEG) == 0 .OR. DEPTH > 32) THEN
      RES = .FALSE.      ! глубина ограничена: встречные связи сквозных проёмов не зацикливают обход
   ELSE
      RES = .FALSE.
      DO K = 1, SG_NPRE(ISEG)
         IF (EVP_FLOW_UPSTREAM(SG_PRE(ISEG,K), SAG, DEPTH+1)) THEN
            RES = .TRUE.
            RETURN
         ENDIF
      ENDDO
   ENDIF
END FUNCTION EVP_FLOW_UPSTREAM

! Плотность питающего потока границы: для сквозного участка нулевой длины (проёма)
! берется наибольшая из плотностей его предшественников, чтобы проём не терял
! плотность примыкающего потока при передаче людей следующей границе
RECURSIVE FUNCTION EVP_FLOW_DUP(ISEG, DEPTH) RESULT(DUP)
   INTEGER, INTENT(IN) :: ISEG, DEPTH
   REAL(EB) :: DUP
   INTEGER :: K
   DUP = FLW_DS(ISEG)
   IF (SG_LSTART(ISEG) > 0 .OR. SG_NPRE(ISEG) == 0 .OR. DEPTH > 32) RETURN
   DUP = 0._EB
   DO K = 1, SG_NPRE(ISEG)
      DUP = MAX(DUP, EVP_FLOW_DUP(SG_PRE(ISEG,K), DEPTH+1))
   ENDDO
END FUNCTION EVP_FLOW_DUP

! Группа &EVFLOW: кривые скорость/интенсивность как данные (R33, MODE=FLOW)
SUBROUTINE EVP_READ_EVFLOW
   REAL(EB) :: CAP_AREA, DMIN_SPEED, QCLAMP_LO, QCLAMP_HI
   REAL(EB) :: D_CORR(FLW_NPT), V_CORR(FLW_NPT), Q_CORR(FLW_NPT)
   REAL(EB) :: D_DOOR(FLW_NPT), V_DOOR(FLW_NPT), Q_DOOR(FLW_NPT)
   REAL(EB) :: D_SUP(FLW_NPT), V_SUP(FLW_NPT), Q_SUP(FLW_NPT)
   REAL(EB) :: D_SDN(FLW_NPT), V_SDN(FLW_NPT), Q_SDN(FLW_NPT)
   INTEGER :: N_CORR, N_DOOR, N_SUP, N_SDN
   INTEGER :: IOS
   NAMELIST /EVFLOW/ CAP_AREA, DMIN_SPEED, QCLAMP_LO, QCLAMP_HI, &
                      N_CORR, D_CORR, V_CORR, Q_CORR, N_DOOR, D_DOOR, V_DOOR, Q_DOOR, &
                      N_SUP, D_SUP, V_SUP, Q_SUP, N_SDN, D_SDN, V_SDN, Q_SDN
   IF (.NOT. EVP_FLOW) RETURN
   CAP_AREA = 0.2_EB
   DMIN_SPEED = 0.15_EB
   QCLAMP_LO = 1.9_EB
   QCLAMP_HI = 3.55_EB
   N_CORR = 0; N_DOOR = 0; N_SUP = 0; N_SDN = 0
   D_CORR = 0._EB; V_CORR = 0._EB; Q_CORR = 0._EB
   D_DOOR = 0._EB; V_DOOR = 0._EB; Q_DOOR = 0._EB
   D_SUP = 0._EB; V_SUP = 0._EB; Q_SUP = 0._EB
   D_SDN = 0._EB; V_SDN = 0._EB; Q_SDN = 0._EB
   REWIND(LU_INPUT)
   CALL CHECKREAD('EVFLOW', LU_INPUT, IOS)
   IF (IOS == 0) THEN
      READ(LU_INPUT, EVFLOW, END=10, ERR=11, IOSTAT=IOS)
      11 IF (IOS > 0) CALL SHUTDOWN('ERROR: Problem with EVFLOW line')
   ENDIF
   10 CONTINUE
   REWIND(LU_INPUT)
   IF (CAP_AREA < 0.02_EB .OR. CAP_AREA > 1._EB) CALL SHUTDOWN('ERROR: EVFLOW CAP_AREA must be within [0.02,1] m2')
   IF (DMIN_SPEED < 0._EB .OR. DMIN_SPEED >= 1._EB) CALL SHUTDOWN('ERROR: EVFLOW DMIN_SPEED must be within [0,1)')
   IF (QCLAMP_LO <= 0._EB .OR. QCLAMP_HI <= QCLAMP_LO .OR. QCLAMP_HI > 20._EB) &
      CALL SHUTDOWN('ERROR: EVFLOW QCLAMP_LO/QCLAMP_HI must satisfy 0 < LO < HI <= 20')
   FLW_CAP = CAP_AREA
   FLW_DMIN = DMIN_SPEED
   FLW_QLO = QCLAMP_LO
   FLW_QHI = QCLAMP_HI
   CALL EVP_FLOW_SET_TAB(1, N_CORR, D_CORR, V_CORR, Q_CORR)
   CALL EVP_FLOW_SET_TAB(2, N_DOOR, D_DOOR, V_DOOR, Q_DOOR)
   CALL EVP_FLOW_SET_TAB(3, N_SDN, D_SDN, V_SDN, Q_SDN)
   CALL EVP_FLOW_SET_TAB(4, N_SUP, D_SUP, V_SUP, Q_SUP)
END SUBROUTINE EVP_READ_EVFLOW

! Инициализация FLOW: вместимости участков, таблицы, полка скорости
SUBROUTINE EVP_FLOW_INIT
   INTEGER :: S, IT
   ALLOCATE(FLW_NMAX(EVP_NSGTOT))
   ALLOCATE(FLW_NSEG(EVP_NSGTOT))
   ALLOCATE(FLW_DS(EVP_NSGTOT))
   ALLOCATE(FLW_RR(EVP_NSGTOT))
   ALLOCATE(FLW_REQ(EVP_NSGTOT,EVP_MAXPRE))
   ALLOCATE(FLW_ALW(EVP_NSGTOT,EVP_MAXPRE))
   ALLOCATE(AG_PS(EVP_NAGMAX))
   ALLOCATE(AG_PSO(EVP_NAGMAX))
   ALLOCATE(AG_SF(EVP_NAGMAX))
   ALLOCATE(FLW_ORD(EVP_NAGMAX))
   AG_PS = 0._EB
   AG_PSO = 0._EB
   AG_SF = 1._EB
   FLW_NSEG = 0
   FLW_DS = 0._EB
   FLW_RR = 1
   FLW_REQ = 0
   FLW_ALW = 0
   DO S = 1, EVP_NSGTOT
      IF (SG_LSTART(S) > 0) THEN
         FLW_NMAX(S) = REAL(FLOOR(SG_LEN(S)*SG_B(S)/FLW_CAP),EB)
      ELSE
         FLW_NMAX(S) = HUGE(1._EB)   ! сквозной участок нулевой длины и выход
      ENDIF
   ENDDO
   CALL EVP_FLOW_DEFAULTS
   DO S = 1, EVP_NSGTOT
      IF (SG_KIND(S) == EVP_KIND_EXIT) THEN
         IT = 2
      ELSE
         IT = EVP_FLOW_IT(SG_KIND(S))
      ENDIF
      IF (FLW_NT(IT) < 1) CALL SHUTDOWN('ERROR: EVFLOW: no speed table for a path kind in use')
   ENDDO
   DO IT = 1, 4
      IF (FLW_NT(IT) >= 1) FLW_VMIN(IT) = FLW_DMIN*FLW_VT(IT,1)
   ENDDO
END SUBROUTINE EVP_FLOW_INIT

! Размещение источника: равномерно вдоль покрытия прямоугольника, боковое
! смещение детерминированное (пять рядов)
SUBROUTINE EVP_FLOW_PLACE(N, T)
   INTEGER, INTENT(IN) :: N
   REAL(EB), INTENT(IN) :: T
   INTEGER :: K, IEX(1), IPL, S
   REAL(EB) :: LCOV, DSPACE, ALOC, BLOC, SPAN, ACC, TG, SLOC, WLAT, LAT
   CALL EVP_SOURCE_COVERAGE(N, LCOV)
   IF (LCOV < 0.01_EB) THEN
      WRITE(MESSAGE,'(A,A,A)') 'ERROR: EVHR ',TRIM(HR_ID(N)),': rectangle covers no segment links'
      CALL SHUTDOWN(MESSAGE)
   ENDIF
   DSPACE = LCOV/REAL(HR_N(N),EB)
   IPL = 1
   ACC = 0._EB
   DO K = 1, EVP_NLK
      IF (.NOT. EVP_Z_OVERLAP(K, HR_Z1(N), HR_Z2(N))) CYCLE   ! R33b: только свой уровень
      CALL EVP_CLIP_LINK(K, HR_X1(N), HR_X2(N), HR_Y1(N), HR_Y2(N), ALOC, BLOC)
      IF (BLOC <= ALOC) CYCLE
      ALOC = ALOC*LK_LEN(K)
      BLOC = BLOC*LK_LEN(K)
      SPAN = BLOC - ALOC
      DO WHILE (IPL <= HR_N(N))
         TG = (REAL(IPL,EB)-0.5_EB)*DSPACE - ACC
         IF (TG >= SPAN - 1.E-9_EB) EXIT
         SLOC = ALOC + MAX(TG, 0._EB)
         S = LK_SEG(K)
         IF (HR_IX(N) > 0) THEN
            IEX(1) = HR_IX(N)
         ELSE
            IEX = MINLOC(EVP_DEXIT(S,1:EVP_NEX))
         ENDIF
         WLAT = MAX(0._EB, LK_B(K)*0.5_EB - 0.2_EB)
         LAT = (REAL(MOD(IPL-1,5),EB)-2._EB)*0.25_EB*WLAT
         CALL EVP_FLOW_ADD_AGENT(K, SLOC, LAT, HR_IC(N), IEX(1), T, HR_SPD(N))
         FLW_NSEG(S) = FLW_NSEG(S) + 1
         IPL = IPL + 1
      ENDDO
      ACC = ACC + SPAN
      IF (IPL > HR_N(N)) EXIT
   ENDDO
   HR_ISTATE(N) = 1
END SUBROUTINE EVP_FLOW_PLACE

! Добавление человека в свободный слот (позиция вдоль участка AG_PS, множитель AG_SF)
SUBROUTINE EVP_FLOW_ADD_AGENT(K, SLOC, LAT, IC, IEX, T, SF)
   INTEGER, INTENT(IN) :: K, IC, IEX
   REAL(EB), INTENT(IN) :: SLOC, LAT, T, SF
   INTEGER :: ISLOT, S
   REAL(EB) :: LL
   IF (EVP_FREE == 0) CALL SHUTDOWN('ERROR: EVAC+ agent capacity exceeded')
   ISLOT = EVP_FREE
   EVP_FREE = AG_QNEXT(ISLOT)
   AG_LINK(ISLOT) = K
   AG_S(ISLOT) = MIN(SLOC, LK_LEN(K))
   AG_LAT(ISLOT) = LAT
   AG_CLASS(ISLOT) = IC
   AG_XIT(ISLOT) = IEX
   AG_STATE(ISLOT) = 0
   AG_V(ISLOT) = 0._EB
   AG_TOUT(ISLOT) = -1._EB
   AG_TW(ISLOT) = 0._EB
   AG_DIS(ISLOT) = 0
   AG_PEND(ISLOT) = 0
   AG_QNEXT(ISLOT) = 0
   AG_TNEXT(ISLOT) = T
   S = LK_SEG(K)
   LL = SG_LEN(S)/REAL(SG_NLINK(S),EB)
   AG_PS(ISLOT) = REAL(K-SG_LSTART(S),EB)*LL + AG_S(ISLOT)
   AG_PSO(ISLOT) = AG_PS(ISLOT)
   AG_SF(ISLOT) = SF
   SG_NPLACE(S) = SG_NPLACE(S) + 1
   EVP_CLSGEN(IC) = EVP_CLSGEN(IC) + 1
   EVP_ILABEL = EVP_ILABEL + 1
   AG_ID(ISLOT) = EVP_ILABEL
   EVP_NALIVE = EVP_NALIVE + 1
END SUBROUTINE EVP_FLOW_ADD_AGENT

! Шаг FLOW: 4 фазы, синхронное обновление
SUBROUTINE EVP_FLOW_STEP(T)
   REAL(EB), INTENT(IN) :: T
   INTEGER :: I, S, N, J, JJ, M, B, ITER, K1, NL, KL, ISEG, NRDY, PB, PP, P, P2, NSG2, IOLD, FOUND, IC, IT, ITB
   INTEGER :: TOTREQ
   INTEGER(8) :: CLK0, CLK1
   LOGICAL :: HANDOFF, IONLY
   REAL(EB) :: VT, GAP, SN, SA, LL, DEFF, WEFF, QT, FREE

   IF (EVP_OUTRUN) EVP_TSTEP = T
   IF (EVP_CLKRATE == 0) CALL SYSTEM_CLOCK(COUNT_RATE=EVP_CLKRATE)
   CALL SYSTEM_CLOCK(COUNT=CLK0)

   DO N = 1, EVP_NHR
      IF (HR_ISTATE(N) == 0 .AND. T >= HR_TPRE(N) - 1.E-10_EB) CALL EVP_FLOW_PLACE(N, T)
   ENDDO
   IF (EVP_NALIVE == 0) RETURN

   ! Фаза 0: плотность участков, чел/м2 (все находящиеся на участке)
   DO S = 1, EVP_NSGTOT
      IF (SG_LSTART(S) > 0 .AND. SG_LEN(S) > 0._EB) THEN
         FLW_DS(S) = REAL(FLW_NSEG(S),EB)/(SG_LEN(S)*SG_B(S))
      ELSE
         FLW_DS(S) = 0._EB
      ENDIF
   ENDDO

   ! Фаза 1: движение внутри участков, от головы к хвосту; позиция впереди
   ! идущего - по снимку на начало шага; дистанция до него не меньше f/W
   AG_PSO(1:EVP_NAG) = AG_PS(1:EVP_NAG)
   DO S = 1, EVP_NSG
      IF (SG_LSTART(S) == 0) CYCLE
      M = 0
      DO I = 1, EVP_NAG
         IF (AG_STATE(I) == 2 .OR. AG_STATE(I) == 5) CYCLE
         IF (LK_SEG(AG_LINK(I)) /= S) CYCLE
         M = M + 1
         FLW_ORD(M) = I
      ENDDO
      IF (M == 0) CYCLE
      DO J = 2, M
         I = FLW_ORD(J)
         JJ = J - 1
         DO WHILE (JJ >= 1)
            P = FLW_ORD(JJ)
            IF (AG_PSO(P) > AG_PSO(I)) EXIT
            IF (AG_PSO(P) == AG_PSO(I) .AND. P < I) EXIT
            FLW_ORD(JJ+1) = P
            JJ = JJ - 1
         ENDDO
         FLW_ORD(JJ+1) = I
      ENDDO
      IT = EVP_FLOW_IT(SG_KIND(S))
      VT = MAX(EVP_FLOW_VTAB(IT, FLW_DS(S)), FLW_VMIN(IT))
      GAP = FLW_CAP/SG_B(S)
      NL = SG_NLINK(S)
      LL = SG_LEN(S)/REAL(NL,EB)
      SA = 0._EB
      P2 = 0
      DO J = 1, M
         I = FLW_ORD(J)
         IF (AG_STATE(I) == 1) THEN
            AG_TW(I) = AG_TW(I) + EVP_DT   ! ожидание в очереди границы (t_з)
            CYCLE
         ENDIF
         AG_V(I) = AG_SF(I)*VT/60._EB
         SN = AG_PSO(I) + AG_V(I)*EVP_DT
         IF (P2 > 0) SN = MIN(SN, SA - GAP)
         SN = MAX(SN, AG_PSO(I))
         IF (SN >= SG_LEN(S) - 1.E-9_EB) THEN
            NSG2 = EVP_NH(S, AG_XIT(I))
            IF (NSG2 <= 0) CALL SHUTDOWN('ERROR: EVAC+ FLOW routing failure at segment end')
            AG_PS(I) = SG_LEN(S)
            CALL EVP_QUEUE_APPEND(NSG2, I, SN - SG_LEN(S), .TRUE.)
            AG_S(I) = LK_LEN(AG_LINK(I))
         ELSE
            AG_PS(I) = SN
            KL = MIN(INT(SN/LL)+1, NL)
            AG_LINK(I) = SG_LSTART(S) + KL - 1
            AG_S(I) = SN - REAL(KL-1,EB)*LL
         ENDIF
         SA = SN
         P2 = I
      ENDDO
   ENDDO

   ! Фазы 2-4: заявки границ, round-robin слияний, применение; каскадные
   ! передачи через сквозные проёмы - повторными проходами в том же шаге
   HANDOFF = .TRUE.
   ITER = 0
   DO WHILE (HANDOFF)
      HANDOFF = .FALSE.
      ITER = ITER + 1
      IF (ITER > EVP_NSGTOT + 2) CALL SHUTDOWN('ERROR: EVAC+ FLOW: boundary hand-off did not converge')
      ! Фаза 2: заявки
      FLW_REQ = 0
      DO B = 1, EVP_NSGTOT
         IF (SG_NPRE(B) == 0) CYCLE
         IF (BND_QLEN(B) == 0) THEN
            IF (ITER == 1) BND_CR(B,:) = 0._EB
            CYCLE
         ENDIF
         IF (SG_KIND(B) == EVP_KIND_EXIT) THEN
            IONLY = EX_IONLY(B-EVP_NSG)
            FREE = HUGE(1._EB)
            ITB = 2
         ELSE
            IONLY = .FALSE.
            FREE = FLW_NMAX(B) - REAL(FLW_NSEG(B),EB)
            ITB = EVP_FLOW_IT(SG_KIND(B))
         ENDIF
         DO J = 1, SG_NPRE(B)
            ISEG = SG_PRE(B,J)
            NRDY = 0
            P2 = BND_QHEAD(B)
            DO WHILE (P2 /= 0)
               IF (EVP_FLOW_UPSTREAM(ISEG, LK_SEG(AG_LINK(P2)), 0)) NRDY = NRDY + 1
               P2 = AG_QNEXT(P2)
            ENDDO
            IF (NRDY == 0) CYCLE
            IF (IONLY) THEN
               BND_CR(B,J) = 0._EB
               FLW_REQ(B,J) = NRDY
            ELSE
               IF (ITER == 1) THEN
                  IF (FREE <= 0._EB) THEN
                     BND_CR(B,J) = MIN(BND_CR(B,J) + 1._EB, 1._EB)
                  ELSE
                     WEFF = MIN(SG_B(ISEG), SG_B(B))
                     DEFF = MAX(EVP_FLOW_DUP(ISEG, 0), FLW_DS(B))
                     DEFF = MIN(MAX(DEFF, FLW_QLO), FLW_QHI)
                     QT = EVP_FLOW_QTAB(ITB, DEFF, WEFF)
                     BND_CR(B,J) = BND_CR(B,J) + QT*WEFF*EVP_DT/(60._EB*FLW_CAP)
                  ENDIF
               ENDIF
               IF (BND_CR(B,J) >= REAL(NRDY,EB)) THEN
                  FLW_REQ(B,J) = NRDY
               ELSE
                  FLW_REQ(B,J) = FLOOR(BND_CR(B,J))
               ENDIF
            ENDIF
         ENDDO
      ENDDO
      ! Фаза 3: конфликт-резолвер - очерёдность round-robin по входящим границам
      FLW_ALW = FLW_REQ
      DO B = 1, EVP_NSGTOT
         IF (SG_NPRE(B) == 0 .OR. BND_QLEN(B) == 0) CYCLE
         IF (SG_KIND(B) == EVP_KIND_EXIT .OR. SG_LSTART(B) == 0) CYCLE
         FREE = FLW_NMAX(B) - REAL(FLW_NSEG(B),EB)
         TOTREQ = SUM(FLW_REQ(B,1:SG_NPRE(B)))
         IF (REAL(TOTREQ,EB) <= FREE) CYCLE
         FLW_ALW(B,1:SG_NPRE(B)) = 0
         P = FLW_RR(B)
         DO WHILE (FREE >= 1._EB)
            FOUND = 0
            DO JJ = 1, SG_NPRE(B)
               K1 = P - 1 + JJ
               IF (K1 > SG_NPRE(B)) K1 = K1 - SG_NPRE(B)
               IF (FLW_REQ(B,K1) - FLW_ALW(B,K1) > 0) THEN
                  FOUND = K1
                  EXIT
               ENDIF
            ENDDO
            IF (FOUND == 0) EXIT
            FLW_ALW(B,FOUND) = FLW_ALW(B,FOUND) + 1
            FREE = FREE - 1._EB
            P = FOUND + 1
            IF (P > SG_NPRE(B)) P = 1
         ENDDO
         FLW_RR(B) = P
      ENDDO
      ! Фаза 4: применение
      DO B = 1, EVP_NSGTOT
         IF (SG_NPRE(B) == 0) CYCLE
         DO J = 1, SG_NPRE(B)
            ISEG = SG_PRE(B,J)
            NRDY = FLW_ALW(B,J)
            DO WHILE (NRDY > 0)
               PB = 0
               PP = 0
               P2 = BND_QHEAD(B)
               DO WHILE (P2 /= 0)
                  IF (EVP_FLOW_UPSTREAM(ISEG, LK_SEG(AG_LINK(P2)), 0)) THEN
                     PB = P2
                     EXIT
                  ENDIF
                  PP = P2
                  P2 = AG_QNEXT(P2)
               ENDDO
               IF (PB == 0) EXIT
               IF (PP == 0) THEN
                  BND_QHEAD(B) = AG_QNEXT(PB)
               ELSE
                  AG_QNEXT(PP) = AG_QNEXT(PB)
               ENDIF
               IF (BND_QTAIL(B) == PB) BND_QTAIL(B) = PP
               BND_QLEN(B) = BND_QLEN(B) - 1
               BND_CR(B,J) = BND_CR(B,J) - 1._EB
               IC = AG_CLASS(PB)
               BND_NPASS(B) = BND_NPASS(B) + 1
               BND_TWSUM(B) = BND_TWSUM(B) + AG_TW(PB)
               IF (AG_TW(PB) > BND_TMAXW(B)) BND_TMAXW(B) = AG_TW(PB)
               AG_TW(PB) = 0._EB
               NRDY = NRDY - 1
               IF (SG_KIND(B) == EVP_KIND_EXIT) THEN
                  IOLD = LK_SEG(AG_LINK(PB))
                  AG_STATE(PB) = 2
                  AG_TOUT(PB) = T
                  EVP_XCNT(AG_LINK(PB)) = EVP_XCNT(AG_LINK(PB)) + 1
                  EVP_NEVAC = EVP_NEVAC + 1
                  EVP_NALIVE = EVP_NALIVE - 1
                  EVP_CLSEVAC(IC) = EVP_CLSEVAC(IC) + 1
                  EVP_CLSTLAST(IC) = T
                  SG_NEXIT(IOLD) = SG_NEXIT(IOLD) + 1
                  EX_CNT(B-EVP_NSG) = EX_CNT(B-EVP_NSG) + 1
                  EX_TLAST(B-EVP_NSG) = T
                  EVP_TLAST = T
                  FLW_NSEG(IOLD) = FLW_NSEG(IOLD) - 1
                  AG_QNEXT(PB) = EVP_FREE
                  EVP_FREE = PB
               ELSEIF (SG_LSTART(B) == 0) THEN
                  NSG2 = EVP_NH(B, AG_XIT(PB))
                  IF (NSG2 <= 0) CALL SHUTDOWN('ERROR: EVAC+ FLOW routing failure at pass-through segment')
                  CALL EVP_QUEUE_APPEND(NSG2, PB, 0._EB, .FALSE.)
                  AG_PS(PB) = SG_LEN(ISEG)
                  AG_S(PB) = LK_LEN(AG_LINK(PB))
                  HANDOFF = .TRUE.
               ELSE
                  IOLD = LK_SEG(AG_LINK(PB))
                  K1 = SG_LSTART(B)
                  AG_LINK(PB) = K1
                  AG_S(PB) = 0._EB
                  AG_PS(PB) = 0._EB
                  AG_V(PB) = 0._EB
                  AG_STATE(PB) = 0
                  FLW_NSEG(IOLD) = FLW_NSEG(IOLD) - 1
                  FLW_NSEG(B) = FLW_NSEG(B) + 1
                  SG_NGONE(IOLD) = SG_NGONE(IOLD) + 1
                  SG_NIN(B) = SG_NIN(B) + 1
               ENDIF
            ENDDO
         ENDDO
         IF (BND_QHEAD(B) == 0) BND_QTAIL(B) = 0
      ENDDO
   ENDDO

   CALL EVP_REFRESH_LINK_COUNTS
   IF (EVP_OUTRUN .AND. EVP_PROTDT > 0._EB) THEN
      IF (T >= EVP_TPROT - 1.E-10_EB) THEN
         CALL EVP_PROTOCOL_WRITE(T)
         EVP_TPROT = (FLOOR(T/EVP_PROTDT)+1._EB)*EVP_PROTDT
      ENDIF
   ENDIF
   CALL SYSTEM_CLOCK(COUNT=CLK1)
   EVP_TWALL = EVP_TWALL + REAL(CLK1-CLK0,EB)/REAL(EVP_CLKRATE,EB)
   EVP_NSTEPS = EVP_NSTEPS + 1
END SUBROUTINE EVP_FLOW_STEP

END MODULE EVACPLUS


