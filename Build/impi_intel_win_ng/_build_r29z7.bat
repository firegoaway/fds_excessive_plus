@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
echo === R29z7 compile init.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%" /object:"%CD%\init.obj" ..\..\Source\fds5ng\init.f90 > compile_r29z7_init.log 2>&1
if errorlevel 1 (echo FAILED: init.f90 & exit /b 1)
echo === R29z7 compile evac.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%" /object:"%CD%\evac.obj" ..\..\Source\fds5ng\evac.f90 > compile_r29z7_evac.log 2>&1
if errorlevel 1 (echo FAILED: evac.f90 & exit /b 1)
echo === R29z7 compile read.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%" /object:"%CD%\read.obj" ..\..\Source\fds5ng\read.f90 > compile_r29z7_read.log 2>&1
if errorlevel 1 (echo FAILED: read.f90 & exit /b 1)
echo === R29z7 compile velo.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%" /object:"%CD%\velo.obj" ..\..\Source\fds5ng\velo.f90 > compile_r29z7_velo.log 2>&1
if errorlevel 1 (echo FAILED: velo.f90 & exit /b 1)
echo === R29z7 compile main.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%" /object:"%CD%\main.obj" ..\..\Source\fds5ng\main.f90 > compile_r29z7_main.log 2>&1
if errorlevel 1 (echo FAILED: main.f90 & exit /b 1)
echo === R29z7 link ===
call LINK_MONOLITHIC_NO_IPO.bat > link_r29z7.log 2>&1
if exist fds5_impi_intel_win.exe (echo R29Z7 BUILD OK) else (echo FAILED: link & exit /b 1)
