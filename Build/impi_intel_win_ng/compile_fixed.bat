@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"

echo === Compiling scrc.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /F1000000000 ..\..\Source\fds5ng\scrc.f90
if errorlevel 1 echo FAILED: scrc.f90

echo === Compiling dump.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /F1000000000 ..\..\Source\fds5ng\dump.f90
if errorlevel 1 echo FAILED: dump.f90

echo === Compiling main.f90 ===
ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /F1000000000 ..\..\Source\fds5ng\main.f90
if errorlevel 1 echo FAILED: main.f90

echo === Linking ===
call LINK_MONOLITHIC_NO_IPO.bat
if exist fds5_impi_intel_win.exe (
    echo SUCCESS: fds5_impi_intel_win.exe created
    copy /y fds5_impi_intel_win.exe ..\..\Source\test\R29\fdse.exe
) else (
    echo FAILED: Link
)
