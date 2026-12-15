@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
echo === Compiling init.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /F1000000000 ..\..\Source\fds5ng\init.f90
if errorlevel 1 (
    echo COMPILE FAILED
    exit /b 1
)
echo === Linking ===
call LINK_MONOLITHIC_NO_IPO.bat
if exist fds5_impi_intel_win.exe (
    echo LINK SUCCESS
    copy /y fds5_impi_intel_win.exe ..\..\Source\test\R29\54483d3d_detectors\run_fdse_fixed\fdse.exe
) else (
    echo LINK FAILED
)
