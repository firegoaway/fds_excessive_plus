@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"

echo === Recompiling init.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /F1000000000 ..\..\Source\fds5ng\init.f90
if errorlevel 1 (
    echo FAILED: init.f90 compilation
    exit /b 1
)

echo === Linking ===
call LINK_MONOLITHIC_NO_IPO.bat
if exist fds5_impi_intel_win.exe (
    echo SUCCESS: fds5_impi_intel_win.exe created
    copy /y fds5_impi_intel_win.exe ..\..\Source\test\R29\54483d3d_detectors\run_fdse_fixed\fdse.exe
) else (
    echo FAILED: Link
    exit /b 1
)
