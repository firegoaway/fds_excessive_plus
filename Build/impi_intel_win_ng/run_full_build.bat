@echo off
set PATH=D:\make\GnuWin32\bin;%PATH%
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
rm -f *.obj *.mod
call make_fds5.bat bot > build_full.log 2>&1
echo BUILD_EXIT_CODE=%ERRORLEVEL% >> build_full.log
