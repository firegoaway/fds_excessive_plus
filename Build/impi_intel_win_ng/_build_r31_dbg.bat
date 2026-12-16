@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
echo === R31-dbg compile (traceback) ===
set FFLAGS=/c /D_WIN32 /O2 /traceback /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%"
ifx %FFLAGS% /object:"%CD%\read_dbg.obj" ..\..\Source\fds5ng\read.f90 > compile_r31dbg.log 2>&1
if errorlevel 1 (echo FAILED read & exit /b 1)
ifx %FFLAGS% /object:"%CD%\dump_dbg.obj" ..\..\Source\fds5ng\dump.f90 >> compile_r31dbg.log 2>&1
if errorlevel 1 (echo FAILED dump & exit /b 1)
ifx %FFLAGS% /object:"%CD%\main_dbg.obj" ..\..\Source\fds5ng\main.f90 >> compile_r31dbg.log 2>&1
if errorlevel 1 (echo FAILED main & exit /b 1)
echo === R31-dbg link ===
ifx -o fds5_r31_dbg.exe -D_WIN32 /O2 /traceback /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /F1000000000 prec.obj cons.obj type.obj mesh.obj func.obj pois.obj turb.obj irad.obj radi.obj scrc.obj smvv.obj mpip.obj isob.obj devc.obj cut_face.obj part.obj vege.obj ctrl.obj ieva.obj evac_pathfinder.obj evac_plus.obj hvac.obj mass.obj wall.obj fire.obj velo.obj pres.obj init.obj dump_dbg.obj read_dbg.obj divg.obj main_dbg.obj "D:\Intel\oneAPI\mpi\latest\lib\impi.lib" "D:\Intel\oneAPI\mkl\latest\lib\mkl_intel_lp64.lib" "D:\Intel\oneAPI\mkl\latest\lib\mkl_core.lib" "D:\Intel\oneAPI\mkl\latest\lib\mkl_sequential.lib" > link_r31dbg.log 2>&1
if not exist fds5_r31_dbg.exe (echo LINK FAILED & type link_r31dbg.log & exit /b 1)
echo DBG_BUILD_OK
