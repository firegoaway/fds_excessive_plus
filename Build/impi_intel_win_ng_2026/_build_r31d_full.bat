@echo off
rem R31d: full rebuild (VENTS_TYPE changed) with oneAPI 2026.2.0.661 (compiler 2026.2.0 Build 20261001, MKL 2026.2),
rem the toolkit pinned by firemodels/fds master CI (windows.yml WINDOWS_TOOLKIT_URL).
rem Intel MPI stays 2021.17 (the stack shipped with fdse and present on Fenix+ machines).
rem Separate object directory: the 2023.2.1 objects of R31a/R31b in impi_intel_win_ng are kept intact.
call "D:\Intel\oneAPI\compiler\2026.2\env\vars.bat" intel64 >nul 2>&1
call "D:\Intel\oneAPI\mpi\2021.17\env\vars.bat" intel64 >nul 2>&1
call "D:\Intel\oneAPI\mkl\2026.2\env\vars.bat" intel64 >nul 2>&1
set "PATH=C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC\14.44.35207\bin\Hostx64\x64;%PATH%"
cd /d "%~dp0"
call "%~dp0make_version_inc.bat"
ifx /logo /help > compile_r31d.log 2>&1
echo === R31d full compile (ifx 2026.2) ===
set CFLAGS=-c -D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\2021.17\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\2021.17\env\..\include" /wrap-margin- -fpp -DWITH_MKL /I"D:\Intel\oneAPI\mkl\2026.2\include"
set ICX=D:\Intel\oneAPI\compiler\2026.2\bin\icx-cl.exe
%ICX% /nologo /O2 /D_WIN32 /Dpp_noappend /I"D:\Intel\oneAPI\mpi\2021.17\env\..\include\mpi" /I"D:\Intel\oneAPI\mpi\2021.17\env\..\include" -c ..\..\Source\fds5ng\isob.c /Fo:isob.obj >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED isob.c & exit /b 1)
%ICX% /nologo /O2 /D_WIN32 /std:c++17 /EHsc /MT /c ..\..\Source\fds5ng\evac_pathfinder.cpp /Fo:evac_pathfinder.obj >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED evac_pathfinder.cpp & exit /b 1)
echo module  1/30 prec
ifx %CFLAGS% ..\..\Source\fds5ng\prec.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED prec & exit /b 1)
echo module  2/30 cons
ifx %CFLAGS% ..\..\Source\fds5ng\cons.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED cons & exit /b 1)
echo module  3/30 type
ifx %CFLAGS% ..\..\Source\fds5ng\type.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED type & exit /b 1)
echo module  4/30 mesh
ifx %CFLAGS% ..\..\Source\fds5ng\mesh.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED mesh & exit /b 1)
echo module  5/30 devc
ifx %CFLAGS% ..\..\Source\fds5ng\devc.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED devc & exit /b 1)
echo module  6/30 func
ifx %CFLAGS% ..\..\Source\fds5ng\func.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED func & exit /b 1)
echo module  7/30 pois
ifx %CFLAGS% ..\..\Source\fds5ng\pois.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED pois & exit /b 1)
echo module  8/30 turb
ifx %CFLAGS% ..\..\Source\fds5ng\turb.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED turb & exit /b 1)
echo module  9/30 irad
ifx %CFLAGS% ..\..\Source\fds5ng\irad.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED irad & exit /b 1)
echo module 10/30 radi
ifx %CFLAGS% ..\..\Source\fds5ng\radi.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED radi & exit /b 1)
echo module 11/30 scrc
ifx %CFLAGS% ..\..\Source\fds5ng\scrc.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED scrc & exit /b 1)
echo module 12/30 smvv
ifx %CFLAGS% ..\..\Source\fds5ng\smvv.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED smvv & exit /b 1)
echo module 13/30 mpip
ifx %CFLAGS% ..\..\Source\fds5ng\mpip.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED mpip & exit /b 1)
echo module 14/30 cut_face
ifx %CFLAGS% ..\..\Source\fds5ng\cut_face.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED cut_face & exit /b 1)
echo module 15/30 part
ifx %CFLAGS% ..\..\Source\fds5ng\part.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED part & exit /b 1)
echo module 16/30 vege
ifx %CFLAGS% ..\..\Source\fds5ng\vege.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED vege & exit /b 1)
echo module 17/30 ctrl
ifx %CFLAGS% ..\..\Source\fds5ng\ctrl.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED ctrl & exit /b 1)
echo module 18/30 ieva
ifx %CFLAGS% ..\..\Source\fds5ng\ieva.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED ieva & exit /b 1)
echo module 19/30 evac_plus
ifx %CFLAGS% ..\..\Source\fds5ng\evac_plus.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED evac_plus & exit /b 1)
echo module 20/30 hvac
ifx %CFLAGS% ..\..\Source\fds5ng\hvac.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED hvac & exit /b 1)
echo module 21/30 mass
ifx %CFLAGS% ..\..\Source\fds5ng\mass.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED mass & exit /b 1)
echo module 22/30 wall
ifx %CFLAGS% ..\..\Source\fds5ng\wall.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED wall & exit /b 1)
echo module 23/30 fire
ifx %CFLAGS% ..\..\Source\fds5ng\fire.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED fire & exit /b 1)
echo module 24/30 velo
ifx %CFLAGS% ..\..\Source\fds5ng\velo.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED velo & exit /b 1)
echo module 25/30 pres
ifx %CFLAGS% ..\..\Source\fds5ng\pres.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED pres & exit /b 1)
echo module 26/30 init
ifx %CFLAGS% ..\..\Source\fds5ng\init.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED init & exit /b 1)
echo module 27/30 dump
ifx %CFLAGS% ..\..\Source\fds5ng\dump.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED dump & exit /b 1)
echo module 28/30 read
ifx %CFLAGS% ..\..\Source\fds5ng\read.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED read & exit /b 1)
echo module 29/30 divg
ifx %CFLAGS% ..\..\Source\fds5ng\divg.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED divg & exit /b 1)
echo module 30/30 main
ifx %CFLAGS% ..\..\Source\fds5ng\main.f90 >> compile_r31d.log 2>&1
if errorlevel 1 (echo FAILED main & exit /b 1)
echo === link ===
set I_MPI_ROOT=D:\Intel\oneAPI\mpi\2021.17
set MKLLIBDIR=D:\Intel\oneAPI\mkl\2026.2\lib
ifx -o fds5_impi_intel_win.exe -D_WIN32 /O2 /I"%I_MPI_ROOT%\include\mpi" /I"%I_MPI_ROOT%\include" /wrap-margin- /F1000000000 prec.obj cons.obj type.obj mesh.obj func.obj pois.obj turb.obj irad.obj radi.obj scrc.obj smvv.obj mpip.obj isob.obj devc.obj cut_face.obj part.obj vege.obj ctrl.obj ieva.obj evac_pathfinder.obj evac_plus.obj hvac.obj mass.obj wall.obj fire.obj velo.obj pres.obj init.obj dump.obj read.obj divg.obj main.obj "%I_MPI_ROOT%\lib\impi.lib" "%MKLLIBDIR%\mkl_intel_lp64.lib" "%MKLLIBDIR%\mkl_core.lib" "%MKLLIBDIR%\mkl_sequential.lib" >> compile_r31d.log 2>&1
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
echo BUILD_OK
certutil -hashfile fds5_impi_intel_win.exe MD5 | findstr /v ":"
