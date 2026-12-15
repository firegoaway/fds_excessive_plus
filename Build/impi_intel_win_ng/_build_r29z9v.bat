@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
echo === R29z9-V compile evac_plus.f90 (a=0.508 M0-2 horizontal) ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%" /object:"%CD%\evac_plus.obj" ..\..\Source\fds5ng\evac_plus.f90 > compile_r29z9v_evac_plus.log 2>&1
if errorlevel 1 (echo FAILED: evac_plus.f90 & type compile_r29z9v_evac_plus.log & exit /b 1)
echo === R29z9-V link ===
call LINK_MONOLITHIC_NO_IPO.bat
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
echo BUILD_OK
