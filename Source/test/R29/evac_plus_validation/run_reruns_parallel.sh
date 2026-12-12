#!/bin/bash
# Параллельный запуск повторных прогонов (по 4 одновременно), ожидание завершения всех.
cd "E:/FIREGOAWAY/GitHub/FDS_source/FIREMODELS/fds/Source/test/R29/evac_plus_validation/evacplus" || exit 1
n=0
for d in A_corridor__new B_hall__new B0_hall_single_route__new B2_hall_doors12__new C_hall_wander__new sweep/sw_*__new; do
  [ -f "$d/run.bat" ] || continue
  MSYS_NO_PATHCONV=1 cmd /c "$(cygpath -w "$PWD/$d/run.bat")" &
  n=$((n+1))
  if [ $((n % 4)) -eq 0 ]; then wait; fi
done
wait
echo "LAUNCHED $n runs"
