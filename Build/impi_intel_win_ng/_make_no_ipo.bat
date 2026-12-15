@echo off
set PATH=D:\make\GnuWin32\bin;%PATH%
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
del *.obj *.mod 2>nul
make SHELL="%ComSpec%" VPATH="../../Source/fds5ng" -f ..\makefile5ng fds5_impi_intel_win
echo MAKE_EXIT_CODE: %ERRORLEVEL%
