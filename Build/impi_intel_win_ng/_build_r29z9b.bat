@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
echo === R29z9-B compile evac_plus.f90 ===
set FFLAGS=/c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%"
ifx %FFLAGS% /object:"%CD%\evac_plus.obj" ..\..\Source\fds5ng\evac_plus.f90 > compile_r29z9b_evac_plus.log 2>&1
if errorlevel 1 (echo FAILED: evac_plus.f90 & type compile_r29z9b_evac_plus.log & exit /b 1)
echo === R29z9-B compile dump.f90 ===
ifx %FFLAGS% /object:"%CD%\dump.obj" ..\..\Source\fds5ng\dump.f90 > compile_r29z9b_dump.log 2>&1
if errorlevel 1 (echo FAILED: dump.f90 & type compile_r29z9b_dump.log & exit /b 1)
echo === R29z9-B link ===
call LINK_MONOLITHIC_NO_IPO.bat
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
echo BUILD_OK
