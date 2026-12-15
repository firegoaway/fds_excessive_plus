@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
set PATH=D:\make\GnuWin32\bin;%PATH%
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
echo === Cleaning old objects ===
del *.obj *.mod 2>nul
echo === Running make_fds5.bat ===
call make_fds5.bat bot > build_make.log 2>&1
echo BUILD_EXIT_CODE=%ERRORLEVEL% >> build_make.log
echo === Checking output ===
if exist fds5_impi_intel_win.exe (
    echo SUCCESS: exe created
    copy /y fds5_impi_intel_win.exe ..\..\Source\test\R29\fdse.exe
) else (
    echo FAILED: exe not found
)
