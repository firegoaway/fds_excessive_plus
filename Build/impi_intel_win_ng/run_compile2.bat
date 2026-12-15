@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
echo === COMPILE START ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /F1000000000 ../../Source/fds5ng/dump.f90
echo === COMPILE EXIT CODE: %ERRORLEVEL% ===
