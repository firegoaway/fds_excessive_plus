@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
echo === R31 compile devc.f90 ===
set FFLAGS=/c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%"
ifx %FFLAGS% /object:"%CD%\devc.obj" ..\..\Source\fds5ng\devc.f90 > compile_r31_devc.log 2>&1
if errorlevel 1 (echo FAILED: devc.f90 & type compile_r31_devc.log & exit /b 1)
echo === R31 compile read.f90 ===
ifx %FFLAGS% /object:"%CD%\read.obj" ..\..\Source\fds5ng\read.f90 > compile_r31_read.log 2>&1
if errorlevel 1 (echo FAILED: read.f90 & type compile_r31_read.log & exit /b 1)
echo === R31 compile dump.f90 ===
ifx %FFLAGS% /object:"%CD%\dump.obj" ..\..\Source\fds5ng\dump.f90 > compile_r31_dump.log 2>&1
if errorlevel 1 (echo FAILED: dump.f90 & type compile_r31_dump.log & exit /b 1)
echo === R31 compile main.f90 ===
ifx %FFLAGS% /object:"%CD%\main.obj" ..\..\Source\fds5ng\main.f90 > compile_r31_main.log 2>&1
if errorlevel 1 (echo FAILED: main.f90 & type compile_r31_main.log & exit /b 1)
echo === R31 link ===
call "%~dp0LINK_MONOLITHIC_NO_IPO.bat"
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
echo BUILD_OK
