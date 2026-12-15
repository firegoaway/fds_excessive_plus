@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /I. /wrap-margin- /F1000000000 ..\..\Source\fds5ng\dump.f90 > compile_dump_fixed.log 2>&1
echo EXIT_CODE=%ERRORLEVEL% >> compile_dump_fixed.log
