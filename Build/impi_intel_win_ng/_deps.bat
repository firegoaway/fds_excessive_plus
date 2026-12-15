@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
dumpbin /NOLOGO /DEPENDENTS fds5_impi_intel_win.exe
