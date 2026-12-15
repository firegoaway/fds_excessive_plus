
@echo off
set PATH=D:\make\GnuWin32\bin;%PATH%
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
call make_fds5.bat bot
if errorlevel 1 (
    echo MAKE FAILED
    exit /b 1
)
echo MAKE SUCCESS
copy /y fds5_impi_intel_win.exe "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\54483d3d_detectors\run_fdse_fixed\fdse.exe"
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Source\test\R29\54483d3d_detectors\run_fdse_fixed"
del 54483d3d.out 2>nul
.\fdse.exe 54483d3d_finish.fds
findstr /C:"Numerical Instability" 54483d3d.out >nul
if errorlevel 1 (
    echo *** TEST PASSED ***
) else (
    echo !!! TEST FAILED !!!
)
