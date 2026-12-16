@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "%~dp0"
echo === R31b compile read.f90 ===
set FFLAGS=/c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /module:"%CD%"
ifx %FFLAGS% /object:"%CD%\read.obj" ..\..\Source\fds5ng\read.f90 > compile_r31b_read.log 2>&1
if errorlevel 1 (echo FAILED: read.f90 & type compile_r31b_read.log & exit /b 1)
echo === R31b link ===
call "%~dp0LINK_MONOLITHIC_NO_IPO.bat"
if not exist fds5_impi_intel_win.exe (echo LINK FAILED & exit /b 1)
echo BUILD_OK
