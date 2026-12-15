@echo off
call "D:\Intel\oneAPI\setvars.bat" intel64 >nul 2>&1
cd /d "E:\FIREGOAWAY\GitHub\FDS_source\FIREMODELS\fds\Build\impi_intel_win_ng"
del *.obj *.mod 2>nul
for %%f in (..\..\Source\fds5ng\*.f90) do (
    echo Compiling %%~nxf
    ifx /c /D_WIN32 /O2 /I"D:\Intel\oneAPI\mpi\latest\include\mpi" /I"D:\Intel\oneAPI\mpi\latest\include" /wrap-margin- /F1000000000 "%%f" > build_%%~nf.log 2>&1
    if errorlevel 1 (
        echo FAILED: %%~nxf
        type build_%%~nf.log
        exit /b 1
    )
)
echo All compiled. Linking...
call LINK_MONOLITHIC_NO_IPO.bat > link.log 2>&1
if exist fds5_impi_intel_win.exe (
    echo SUCCESS
    copy /y fds5_impi_intel_win.exe ..\..\Source\test\R29\fdse.exe
) else (
    echo LINK FAILED
    type link.log
)
