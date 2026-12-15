@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
set I_MPI_ROOT=D:\Intel\oneAPI\mpi\latest
set MKLLIBDIR=D:\Intel\oneAPI\mkl\latest\lib
echo === DEBUG evac_plus.f90 (traceback) ===
ifx /c /D_WIN32 /Od /nologo /Z7 /traceback /check:all /warn:unused /I"%I_MPI_ROOT%\include\mpi" /I"%I_MPI_ROOT%\include" /wrap-margin- /module:"%CD%" /object:"%CD%\evac_plus.obj" ..\..\Source\fds5ng\evac_plus.f90 > compile_dbg_evac_plus.log 2>&1
if errorlevel 1 (echo COMPILE FAILED & type compile_dbg_evac_plus.log & exit /b 1)
echo === link dbg ===
ifx -o fds5_dbg.exe -D_WIN32 /Od /nologo /debug:all /Z7 /traceback /I"%I_MPI_ROOT%\include\mpi" /I"%I_MPI_ROOT%\include" /wrap-margin- /F1000000000 prec.obj cons.obj type.obj mesh.obj func.obj pois.obj turb.obj irad.obj radi.obj scrc.obj smvv.obj mpip.obj isob.obj devc.obj cut_face.obj part.obj vege.obj ctrl.obj ieva.obj evac_pathfinder.obj evac_plus.obj hvac.obj mass.obj wall.obj fire.obj velo.obj pres.obj init.obj dump.obj read.obj divg.obj main.obj "%I_MPI_ROOT%\lib\impi.lib" "%MKLLIBDIR%\mkl_intel_lp64.lib" "%MKLLIBDIR%\mkl_core.lib" "%MKLLIBDIR%\mkl_sequential.lib" > link_dbg.log 2>&1
if errorlevel 1 (echo LINK FAILED & type link_dbg.log & exit /b 1)
echo DBG_OK
